module OstMcp
  module Tools
    # Unlinks efforts from a person, as a person page's Disassociate button does, so they wait to be reconciled again.
    class UnlinkEfforts < Tool
      MAX_EFFORTS = 50
      DETAIL_FIELDS = %i[email phone birthdate].freeze

      tool_name "unlink_efforts"
      title "Unlink efforts from a person"
      description <<~DESC.squish
        Unlinks efforts from a person record when they belong to someone else, such as another runner with the same
        name matched to this record. Give the person's id and the effort ids, as get_person gives them. Each effort
        keeps its results and goes back to its event group's reconcile page, where list_unreconciled_efforts finds it
        and reconcile_efforts links it to the right person or a new one. Nothing is deleted. The person record keeps
        any email, phone or birthdate it took from those efforts: details_only_from_unlinked names each one the
        person record holds that only the efforts being unlinked gave, which likely belongs to the other runner.
        clear_details true also clears those on the person record, unless a user has claimed it. With dry_run true
        (the default) nothing is saved: show the user the efforts and details_only_from_unlinked, and call again with
        dry_run false, and the same arguments, only after they confirm.
      DESC
      input_schema(
        properties: {
          person_id: { type: "integer", minimum: 1, description: "The person the efforts are linked to." },
          effort_ids: {
            type: "array", items: { type: "integer", minimum: 1 }, minItems: 1, maxItems: MAX_EFFORTS,
            description: "The efforts to unlink, as get_person gives their ids.",
          },
          clear_details: {
            type: "boolean", default: false,
            description: "true to also clear details_only_from_unlinked on the person record. Default false.",
          },
          dry_run: DRY_RUN_PROPERTY,
        },
        required: %w[person_id effort_ids],
        additionalProperties: false
      )
      annotations(read_only_hint: false, destructive_hint: false, idempotent_hint: false, open_world_hint: false)

      class << self
        def call(person_id:, effort_ids:, server_context:, clear_details: false, dry_run: true)
          log_call(server_context, { person_id:, effort_ids:, clear_details:, dry_run: })
          return read_only unless write_access?(server_context)

          user = current_user(server_context)
          person = load_people([person_id])[person_id]
          return respond_with_error("There is no person #{person_id}.") unless person

          ids = effort_ids.uniq
          efforts = ::Effort.where(id: ids, person_id: person.id).ranking_subquery.includes(:event).to_a
          missing = ids - efforts.map(&:id)
          if missing.any?
            return respond_with_error("Effort #{missing.join(', ')} is not linked to person #{person_id}. " \
                                      "Nothing was unlinked.")
          end
          return not_authorized unless efforts.all? { |effort| authorized?(user, effort, :update?) }
          return not_authorized if clear_details && !authorized?(user, person, :update?)

          unlink(person, efforts, clear_details, user, dry_run)
        end

        private

        def unlink(person, efforts, clear_details, user, dry_run)
          details = details_only_from(person, efforts)
          cleared = clear_details && person.user_id.nil? ? details : []
          summary = ::OstMcp::Serializers::PersonSummarySerializer.call(person, user)
          result = {
            dry_run:,
            person: summary.merge(effort_count: person.effort_count - efforts.size),
            efforts: efforts.sort_by { |effort| effort.event.scheduled_start_time }.reverse
                            .map { |effort| ::OstMcp::Serializers::EffortHistorySerializer.call(effort, user) },
            details_only_from_unlinked: details.map(&:to_s),
            cleared_details: cleared.map(&:to_s),
          }
          return respond_with(result) if dry_run

          as_user(user) do
            ::ActiveRecord::Base.transaction do
              ::Effort.where(id: efforts.map(&:id)).find_each { |effort| effort.update!(person: nil) }
              ::Person.find(person.id).update!(cleared.index_with(nil)) if cleared.any?
            end
          end
          respond_with(result)
        end

        # The email, phone and birthdate the person record holds that only the given efforts gave: nothing that
        # stays linked to the person, nor the account that claimed them, gives the same value.
        #
        # @return [Array<Symbol>]
        def details_only_from(person, efforts)
          remaining = remaining_details(person, efforts.map(&:id))

          DETAIL_FIELDS.select do |field|
            key = detail_key(field, person[field])
            key && efforts.any? { |effort| detail_key(field, effort[field]) == key } &&
              remaining.none? { |values| detail_key(field, values[field]) == key }
          end
        end

        # @return [Array<Hash>] the details on everything still linked to the person, and on the claiming account
        def remaining_details(person, effort_ids)
          rows = [
            ::Effort.where(person_id: person.id).where.not(id: effort_ids),
            ::LotteryEntrant.where(person_id: person.id),
            ::HistoricalFact.where(person_id: person.id),
          ].flat_map { |scope| scope.pluck(*DETAIL_FIELDS) }
          rows << [person.claimant.email, person.claimant.phone, nil] if person.claimant
          rows.map { |values| DETAIL_FIELDS.zip(values).to_h }
        end

        # The value as the duplicate evidence compares it, so a different spelling of the same email still counts.
        def detail_key(field, raw)
          values = ::DuplicatePeople::Evidence::Values
          case field
          when :email then values.email(raw)
          when :phone
            digits = values.phone_digits(raw)
            digits && (values.phone(digits) || digits)
          else raw
          end
        end
      end
    end
  end
end
