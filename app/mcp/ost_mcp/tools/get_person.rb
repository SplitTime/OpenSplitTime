module OstMcp
  module Tools
    # One person with their whole history, as their person page shows it.
    class GetPerson < Tool
      tool_name "get_person"
      title "Get a person"
      description <<~DESC.squish
        Gets one person record by id, as search_people, list_duplicate_pairs or get_duplicate_pair give it: their
        name, gender, age, location, whether a user has claimed the record, and, newest first, their race history
        (each effort's id, event name and date, their age and location then, and whether they finished, with their
        overall place, dropped, are still in progress or never started), lottery entries and historical facts. Never
        an email, phone or birthdate. Use it to check whether one record holds more than one runner: ages that imply
        different birth years, or locations and kinds of race that don't fit together, point to efforts matched to
        this record by name alone. unlink_efforts takes the ids of efforts that belong to someone else.
      DESC
      input_schema(
        properties: {
          id: { type: "integer", minimum: 1, description: "The person's id." },
        },
        required: ["id"],
        additionalProperties: false
      )
      annotations(read_only_hint: true, destructive_hint: false, idempotent_hint: true, open_world_hint: false)

      class << self
        def call(id:, server_context:)
          log_call(server_context, { id: })
          user = current_user(server_context)
          person = load_people([id])[id]
          return respond_with_error("There is no person #{id}.") unless person
          return not_authorized unless authorized?(user, person, :show?)

          respond_with(person_with_history(person, load_histories([id]), user))
        end
      end
    end
  end
end
