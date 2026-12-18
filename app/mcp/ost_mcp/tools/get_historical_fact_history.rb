module OstMcp
  module Tools
    # A historical fact's change history: who linked it to which person, and what it held, even after it was
    # destroyed.
    class GetHistoricalFactHistory < RecordHistoryTool
      tool_name "get_historical_fact_history"
      title "Get a historical fact's history"
      description <<~DESC.squish
        Gets the change history of one historical fact from PaperTrail, oldest first, even a fact since destroyed:
        when it was created and destroyed, every change of the person it is linked to (person_id from and to, with
        person ids), and changes to its kind, year, quantity, name, gender, location, email, phone and birthdate.
        Reconciling a fact to a person copies its details onto the person record as an effort does, so this is how
        to tell whether a fact brought a value in. Each version gives its version_id, when, the event, by_user_id
        (null for imports and the system), and each changed field from and to. Emails, phones and birthdates appear
        as tokens (email1, phone2, birthdate1), with the relation between two tokens as get_duplicate_pair names
        relations; other fields that changed, such as comments, an address or an emergency contact, are named only.
        Without person_id, tokens are numbered within this response; with person_id, as get_person_history numbers
        that person's. tokens gives, for each token in this history, who holds that value now. has_creation and
        may_have_gaps say how complete the history is, as get_person_history describes. get_person_history's
        related_historical_facts and held_by give fact ids. Never an email, phone or birthdate.
      DESC
      input_schema(
        properties: {
          historical_fact_id: { type: "integer", minimum: 1, description: "The historical fact's id." },
          person_id: PERSON_ID_PROPERTY,
        },
        required: ["historical_fact_id"],
        additionalProperties: false
      )
      annotations(read_only_hint: true, destructive_hint: false, idempotent_hint: true, open_world_hint: false)

      class << self
        def call(historical_fact_id:, server_context:, person_id: nil)
          log_call(server_context, { historical_fact_id:, person_id: })
          user = current_user(server_context)
          return not_authorized unless authorized?(user, ::Person, :search?)

          history_response(::HistoricalFact, historical_fact_id, person_id, user,
                           noun: "historical fact", summary_key: :historical_fact) do |fact|
            { organization_name: fact.organization&.name, kind: fact.kind, year: fact.year }
          end
        end
      end
    end
  end
end
