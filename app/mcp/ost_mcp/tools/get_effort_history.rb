module OstMcp
  module Tools
    # An effort's change history: who linked it to which person, and when, even after it was destroyed.
    class GetEffortHistory < RecordHistoryTool
      tool_name "get_effort_history"
      title "Get an effort's history"
      description <<~DESC.squish
        Gets the change history of one effort from PaperTrail, oldest first, even an effort since destroyed: when it
        was created and destroyed, every change of the person it is linked to (person_id from and to, with person
        ids), and changes to its name, gender, age, bib number, location, email, phone and birthdate. Each version
        gives its version_id, when, the event, by_user_id (null for imports and the system), and each changed field
        from and to. Emails, phones and birthdates appear as tokens (email1, phone2, birthdate1), with the relation
        between two tokens as get_duplicate_pair names relations; other fields that changed are named only. Without
        person_id, tokens are numbered within this response. With person_id, they are numbered as
        get_person_history numbers that person's, so email2 here is email2 there. tokens gives, for each token in
        this history, who holds that value now (held_by: person ids, with the kinds of record holding it and their
        ids). has_creation and may_have_gaps say how complete the history is, as get_person_history describes. Never
        an email, phone or birthdate.
      DESC
      input_schema(
        properties: {
          effort_id: { type: "integer", minimum: 1, description: "The effort's id." },
          person_id: PERSON_ID_PROPERTY,
        },
        required: ["effort_id"],
        additionalProperties: false
      )
      annotations(read_only_hint: true, destructive_hint: false, idempotent_hint: true, open_world_hint: false)

      class << self
        def call(effort_id:, server_context:, person_id: nil)
          log_call(server_context, { effort_id:, person_id: })
          user = current_user(server_context)
          return not_authorized unless authorized?(user, ::Person, :search?)

          history_response(::Effort, effort_id, person_id, user, noun: "effort", summary_key: :effort) do |effort|
            {
              name: effort.display_full_name_conditionally_obscured(user),
              event_name: effort.event&.name,
              event_date: effort.event&.scheduled_start_time&.to_date,
            }
          end
        end
      end
    end
  end
end
