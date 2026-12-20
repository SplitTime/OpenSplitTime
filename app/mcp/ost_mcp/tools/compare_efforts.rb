module OstMcp
  module Tools
    # Compares efforts with one another, linked or not, to sort them into runners.
    class CompareEfforts < Tool
      MAX_EFFORTS = 25

      tool_name "compare_efforts"
      title "Compare efforts"
      description <<~DESC.squish
        Compares 2 to #{MAX_EFFORTS} efforts with one another, linked to a person or not, as get_person and
        list_unreconciled_efforts give their ids, to say which could be one runner. Use it before unlink_efforts, to
        see which of a record's efforts belong together, and before reconcile_efforts, when no person record has
        details to compare. Gives each effort (id, name, gender, the person it is linked to or null, event, date, age
        and location as entered, and whether it gives a usable email, phone and birthdate: present, placeholder,
        shared by many people, or missing), and every pair: email, phone and birthdate relations as
        get_duplicate_pair names them (null when either side has no usable value), same_name, gender, location
        (same_city, same_state, same_country or different), age (whether the birth dates their ages allow overlap,
        and how many days apart if not), same_event and same_date, matches (the details that are the same) and
        conflicts (birthdate, age more than a year apart, same_event, same_date, gender). groups joins the efforts
        that match on a detail, directly or through each other, with no conflict between them. A group is strong
        evidence of one runner; efforts outside any group may still be one runner, judged by age and place. Never an
        email, phone or birthdate.
      DESC
      input_schema(
        properties: {
          effort_ids: {
            type: "array", items: { type: "integer", minimum: 1 }, minItems: 2, maxItems: MAX_EFFORTS,
            description: "The efforts to compare, as get_person or list_unreconciled_efforts gives their ids.",
          },
        },
        required: ["effort_ids"],
        additionalProperties: false
      )
      annotations(read_only_hint: true, destructive_hint: false, idempotent_hint: true, open_world_hint: false)

      class << self
        def call(effort_ids:, server_context:)
          log_call(server_context, { effort_ids: })
          user = current_user(server_context)
          return not_authorized unless authorized?(user, ::Person, :search?)

          ids = effort_ids.uniq
          return respond_with_error("Give at least two different efforts.") if ids.size < 2

          efforts = ::Effort.where(id: ids).ranking_subquery.includes(event: :event_group).index_by(&:id)
          missing = ids - efforts.keys
          return respond_with_error("There is no effort #{missing.join(' or ')}.") if missing.any?

          comparison = ::DuplicatePeople::EffortComparison.new(ids.map { |id| efforts.fetch(id) })
          respond_with(
            efforts: ids.map { |id| serialize(efforts.fetch(id), comparison, user) },
            pairs: comparison.pairs,
            groups: comparison.groups,
          )
        end

        private

        def serialize(effort, comparison, user)
          {
            id: effort.id,
            name: effort.display_full_name_conditionally_obscured(user),
            gender: effort.gender,
            person_id: effort.person_id,
            **::OstMcp::Serializers::EffortHistorySerializer.call(effort, user).except(:id),
            details: comparison.statuses(effort.id),
          }
        end
      end
    end
  end
end
