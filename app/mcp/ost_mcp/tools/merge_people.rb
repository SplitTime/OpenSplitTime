module OstMcp
  module Tools
    # Merges two person records, as the Duplicate People page and a person's Merge with action do.
    class MergePeople < Tool
      KEEP_PROPERTIES = ::DuplicatePeople::MergePlan::FIELDS.index_with do |_field|
        { type: "string", enum: %w[survivor other] }
      end.freeze

      tool_name "merge_people"
      title "Merge two person records"
      description <<~DESC.squish
        Merges two person records found to be the same runner: everything on the other record (efforts, lottery
        entries, historical facts, and a user's claim) moves to the surviving record, and the other record is
        deleted. Give a duplicate pair's id, or two person_ids for a duplicate found with search_people. A merge can't
        be undone. With dry_run true (the default) nothing is saved and it answers with exactly what would happen:
        which record survives and why (kept_because: claimed, more_efforts, lower_id, or chosen with survivor_id),
        and for each of first_name, last_name, gender, birthdate, email, phone and location, which record's value is
        kept (from: survivor or other), why (kept, filled_blank, more_recent: the value used most recently on any
        record, from_claimed: a claimed other record's details, or override) and when it was last used. Names, gender
        and location show their values; email, phone and birthdate never do, only whether one is kept (present). It
        also gives what moves, and refusals that stop the merge, such as two claimed records or efforts in the same
        event. keep overrides a field's choice, for example keep: {"last_name": "other"} for the other record's
        correctly spelled name; a claimed survivor's details can't be replaced. Show the user the whole preview,
        including which value each field keeps, and call again with dry_run false, and the same arguments, only after
        they confirm.
      DESC
      input_schema(
        properties: {
          pair_id: {
            type: "integer", minimum: 1, description: "A duplicate pair's id, as list_duplicate_pairs gives it.",
          },
          person_ids: {
            type: "array", items: { type: "integer", minimum: 1 }, minItems: 2, maxItems: 2,
            description: "Two person ids, instead of pair_id, for a duplicate the scan didn't pair.",
          },
          survivor_id: {
            type: "integer", minimum: 1,
            description: "Which of the two records survives. Default: the claimed one, then the one with more " \
                         "efforts, then the lower id.",
          },
          keep: {
            type: "object", properties: KEEP_PROPERTIES, additionalProperties: false,
            description: "Fields to take from the survivor or the other record, overriding the default choice.",
          },
          dry_run: DRY_RUN_PROPERTY,
        },
        additionalProperties: false
      )
      annotations(read_only_hint: false, destructive_hint: true, idempotent_hint: false, open_world_hint: false)

      # Why the arguments don't name a merge, as a tool error the assistant can explain.
      class Refused < StandardError; end

      class << self
        def call(server_context:, pair_id: nil, person_ids: nil, survivor_id: nil, keep: nil, dry_run: true)
          log_call(server_context, { pair_id:, person_ids:, survivor_id:, keep:, dry_run: })
          return read_only unless write_access?(server_context)

          user = current_user(server_context)
          survivor, other, reason = people_to_merge(pair_id, person_ids, survivor_id)
          return not_authorized unless authorized?(user, survivor, :combine?)

          merge(survivor, other, reason, keep.to_h, user, dry_run)
        rescue Refused => e
          respond_with_error(e.message)
        end

        private

        # @return [Array(Person, Person, Symbol)] the survivor, the other record, and why that one survives
        def people_to_merge(pair_id, person_ids, survivor_id)
          ids = person_ids_for(pair_id, person_ids)
          people = load_people(ids)
          missing = ids - people.keys
          raise Refused, "There is no person #{missing.join(' or ')}." if missing.any?

          choose_survivor(people.fetch(ids.first), people.fetch(ids.last), survivor_id)
        end

        def person_ids_for(pair_id, person_ids)
          raise Refused, "Give either pair_id or person_ids, not both." if pair_id && person_ids
          return pair_person_ids(pair_id) if pair_id
          return person_ids if person_ids.to_a.uniq.size == 2

          raise Refused, "Give a duplicate pair's pair_id, or two different person_ids."
        end

        def pair_person_ids(pair_id)
          pair = ::DuplicatePersonPair.find_by(id: pair_id)
          raise Refused, "There is no duplicate pair #{pair_id}." if pair.nil?

          if pair.dismissed?
            raise Refused, "Duplicate pair #{pair_id} was dismissed as two different people. To merge them anyway, " \
                           "give their person_ids: #{pair.person_a_id} and #{pair.person_b_id}."
          end

          [pair.person_a_id, pair.person_b_id]
        end

        def choose_survivor(person_a, person_b, survivor_id)
          return ::DuplicatePeople::MergePlan.default_survivor(person_a, person_b) if survivor_id.nil?

          survivor, other = [person_a, person_b].partition { |person| person.id == survivor_id }.map(&:first)
          raise Refused, "survivor_id must be one of the two people being merged." unless survivor && other

          [survivor, other, :chosen]
        end

        def merge(survivor, other, reason, keep, user, dry_run)
          plan = ::DuplicatePeople::MergePlan.new(::Person.find(survivor.id), ::Person.find(other.id), keep: keep)
          preview = ::OstMcp::Serializers::MergePreviewSerializer.call(
            plan,
            survivor_summary: ::OstMcp::Serializers::PersonSummarySerializer.call(survivor, user),
            other_summary: ::OstMcp::Serializers::PersonSummarySerializer.call(other, user),
            survivor_reason: reason,
            user: user,
          )
          return respond_with(dry_run: true, **preview) if dry_run
          return respond_with_error("Nothing was merged: #{plan.errors.join(' ')}") if plan.errors.any?

          response = ::Interactors::MergePeople.perform!(plan.survivor, plan.other, user: user, plan: plan)
          return respond_with_error("Nothing was merged: #{failure(response)}") unless response.successful?

          respond_with(dry_run: false, merged: true, **preview)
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
