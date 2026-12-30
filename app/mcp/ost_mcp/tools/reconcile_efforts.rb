module OstMcp
  module Tools
    # Links unreconciled efforts to a person, or to one new person, as an event group's reconcile page does.
    class ReconcileEfforts < Tool
      MAX_EFFORTS = 50
      LOCATION_FIELDS = %w[city state_code state_name country_code country_name].freeze
      DETAIL_FIELDS = %w[first_name last_name gender birthdate email phone].freeze

      tool_name "reconcile_efforts"
      title "Reconcile efforts"
      description <<~DESC.squish
        Links efforts that no person record holds yet, as list_unreconciled_efforts finds them, to the runner they
        belong to: to an existing person, given person_id, or without person_id to one new person record created for
        all of them, from the newest effort's name, gender and details. Use one call per runner. As on an event
        group's reconcile page, the person record takes each effort's details where its own are blank, and the
        email, phone and location of an effort newer than anything it already has, unless a user has claimed it.
        Refuses an effort that is already linked to a person (unlink it first with unlink_efforts), two efforts in
        the same event, since one runner can't enter an event twice, and an effort with a placeholder name such as
        "Anonymous Participant", since placeholder names are not eligible to link. With dry_run true (the default)
        nothing is saved: it answers with the person as they would be (id null for a new person), the efforts, and
        changed_fields, the person's fields that linking would fill or replace (first_name, last_name, gender,
        birthdate, email, phone, location), never the email, phone or birthdate values; and conflicts, each pair
        among these efforts, or between one of them and the person's own efforts, that compare_efforts finds can't
        be one runner, with why (birthdate, age, same_date, gender). Raise any conflict with the user before linking.
        Show the user the preview, and call again with dry_run false, and the same arguments, only after they
        confirm.
      DESC
      input_schema(
        properties: {
          effort_ids: {
            type: "array", items: { type: "integer", minimum: 1 }, minItems: 1, maxItems: MAX_EFFORTS,
            description: "The efforts to link, all for one runner, as list_unreconciled_efforts gives their ids.",
          },
          person_id: {
            type: "integer", minimum: 1,
            description: "The person to link them to. Leave out to create one new person for all of them.",
          },
          dry_run: DRY_RUN_PROPERTY,
        },
        required: ["effort_ids"],
        additionalProperties: false
      )
      annotations(read_only_hint: false, destructive_hint: false, idempotent_hint: false, open_world_hint: false)

      # Why the arguments can't be reconciled, as a tool error the assistant can explain.
      class Refused < StandardError; end

      class << self
        def call(effort_ids:, server_context:, person_id: nil, dry_run: true)
          log_call(server_context, { effort_ids:, person_id:, dry_run: })
          return read_only unless write_access?(server_context)

          user = current_user(server_context)
          efforts = efforts_to_link(effort_ids.uniq)
          person = person_to_link(person_id, efforts)
          event_groups = efforts.map(&:event_group).uniq
          return not_authorized unless event_groups.all? { |group| authorized?(user, group, :associate_people?) }

          check_possible_match(person, efforts) unless person.nil? || user.admin?
          reconcile(person, efforts, user, dry_run)
        rescue Refused => e
          respond_with_error(e.message)
        end

        private

        # @return [Array<Effort>] oldest first
        def efforts_to_link(ids)
          efforts = ::Effort.where(id: ids).ranking_subquery.includes(event: :event_group).to_a
          missing = ids - efforts.map(&:id)
          raise Refused, "There is no effort #{missing.join(' or ')}." if missing.any?

          linked = efforts.select(&:person_id)
          if linked.any?
            links = linked.map { |effort| "Effort #{effort.id} is linked to person #{effort.person_id}." }
            raise Refused, "#{links.join(' ')} Unlink it first with unlink_efforts. Nothing was reconciled."
          end

          shared = efforts.group_by(&:event_id).values.select(&:many?)
          if shared.any?
            raise Refused, "Efforts #{shared.first.map(&:id).join(' and ')} are in the same event, so they can't " \
                           "belong to one runner. Nothing was reconciled."
          end

          efforts.sort_by { |effort| effort.event.scheduled_start_time }
        end

        # @return [Person, nil] nil for a new person
        def person_to_link(person_id, efforts)
          placeholder = efforts.find(&:placeholder_name?)
          if placeholder
            raise Refused, "Effort #{placeholder.id} has a placeholder name, and placeholder names are not eligible " \
                           "to link to a person record. If you learn who the runner is, correct the name first; " \
                           "runners who want their names hidden can show only initials instead. Nothing was " \
                           "reconciled."
          end
          return if person_id.nil?

          person = load_people([person_id])[person_id]
          raise Refused, "There is no person #{person_id}." unless person

          clash = ::Effort.where(person_id: person.id, event_id: efforts.map(&:event_id)).pick(:id)
          if clash
            raise Refused, "Person #{person_id} already has effort #{clash} in the same event as one of these " \
                           "efforts. Nothing was reconciled."
          end

          person
        end

        # As on the reconcile pages, where only an admin's link is trusted without evidence.
        def check_possible_match(person, efforts)
          candidates = ::DuplicatePeople::ReconcileCandidates.new(efforts)
          others = efforts.reject { |effort| candidates.include?(effort, person.id) }
          return if others.empty?

          raise Refused, "Person #{person.id} is not a possible match for effort #{others.map(&:id).join(' or ')}. " \
                         "Nothing was reconciled."
        end

        def reconcile(person, efforts, user, dry_run)
          linked = ordered(person, efforts)
          preview = preview_person(person, linked, trusted: user.admin?)
          result = {
            dry_run:,
            person: summary(person, preview, efforts.size, user),
            efforts: efforts.reverse.map { |effort| ::OstMcp::Serializers::EffortHistorySerializer.call(effort, user) },
            changed_fields: changed_fields(preview),
            conflicts: conflicts(person, efforts),
          }
          return respond_with(result) if dry_run

          person_id, saved, failed = as_user(user) { link(person&.id, linked.map(&:id), trusted: user.admin?) }
          if failed
            return respond_with_error("#{saved} of #{efforts.size} efforts were reconciled" \
                                      "#{" to person #{person_id}" if person_id}. The rest failed: #{failure(failed)}")
          end

          reloaded = load_people([person_id]).fetch(person_id)
          respond_with(result.merge(person: ::OstMcp::Serializers::PersonSummarySerializer.call(reloaded, user)))
        end

        # The order AssignPeopleToEfforts takes them in. An existing person takes the oldest first, so the newest
        # effort's details come last and win; a new person is created from the newest effort, so the older ones
        # only fill blanks.
        def ordered(person, efforts)
          person ? efforts : [efforts.last, *efforts[0...-1]]
        end

        # The person with every effort's details applied, unsaved, as AssignPeopleToEfforts would apply them.
        def preview_person(person, efforts, trusted:)
          preview = person ? ::Person.find(person.id) : ::Person.new
          attributes = ::Interactors::AssignPeopleToEfforts::PERSONAL_ATTRIBUTES
          efforts.each do |effort|
            ::Interactors::ContributePersonalDetails.perform(effort, preview, attributes:, trusted:)
          end
          preview
        end

        def summary(person, preview, effort_count, user)
          if person
            ::OstMcp::Serializers::PersonSummarySerializer.call(person, user).merge(
              name: preview.display_full_name_conditionally_obscured(user),
              gender: preview.gender,
              location: preview.flexible_geolocation.presence,
              effort_count: person.effort_count + effort_count,
            )
          else
            {
              id: nil, name: preview.full_name, gender: preview.gender, age: nil,
              location: preview.flexible_geolocation.presence, effort_count:, historical_fact_count: 0,
              lottery_entrant_count: 0, claimed: false,
            }
          end
        end

        # The pairs among these efforts, and between them and the person's own, that can't be one runner.
        def conflicts(person, efforts)
          existing = person ? ::Effort.where(person_id: person.id).includes(event: :event_group).to_a : []
          ::DuplicatePeople::EffortComparison.new(efforts + existing)
                                             .pairs(efforts.map(&:id))
                                             .select { |pair| pair[:conflicts].any? }
                                             .map { |pair| pair.slice(:effort_ids, :conflicts) }
        end

        def changed_fields(preview)
          changed = preview.changed
          fields = DETAIL_FIELDS & changed
          fields << "location" if changed.intersect?(LOCATION_FIELDS)
          fields
        end

        # AssignPeopleToEfforts saves each effort on its own, so a failure can leave some linked.
        #
        # @return [Array(Integer, Integer, Interactors::Response)] the person's id (nil if none was created), how
        #   many efforts were linked, and the failed response, or nil when all were linked
        def link(person_id, effort_ids, trusted:)
          if person_id.nil?
            created = ::Interactors::AssignPeopleToEfforts.perform!({ effort_ids.first => nil })
            return [nil, 0, created] unless created.successful?

            person_id = created.resources[:saved].first[:person].id
            effort_ids = effort_ids.drop(1)
            already = 1
            # A new person takes the details of all of these efforts, not only the first
            trusted = true
          end
          return [person_id, already.to_i, nil] if effort_ids.empty?

          response = ::Interactors::AssignPeopleToEfforts.perform!(effort_ids.index_with(person_id), trusted:)
          saved = already.to_i + response.resources[:saved].size
          [person_id, saved, (response unless response.successful?)]
        end

        # The errors' titles and messages only: a record error's detail also holds the record's attributes, emails
        # and phones included.
        def failure(response)
          response.errors.flat_map { |error| [error[:title], *error.dig(:detail, :messages)] }.compact.join(". ")
        end
      end
    end
  end
end
