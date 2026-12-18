module OstMcp
  module Tools
    # A lottery entry's change history: who linked it to which person, and when its details arrived, even after it
    # was destroyed.
    class GetLotteryEntrantHistory < RecordHistoryTool
      tool_name "get_lottery_entrant_history"
      title "Get a lottery entry's history"
      description <<~DESC.squish
        Gets the change history of one lottery entry from PaperTrail, oldest first, even an entry since destroyed:
        when it was created and destroyed, every change of the person it is linked to (person_id from and to, with
        person ids), and changes to its division, tickets, withdrawn, name, gender, location, email, phone and
        birthdate. A lottery sync fills an entry's blank email, phone and birthdate from its person record, so this
        is how to tell whether an entry was created with a value or given it later, and by whom. Each version gives
        its version_id, when, the event, by_user_id (null for imports and the system), and each changed field from
        and to. Emails, phones and birthdates appear as tokens (email1, phone2, birthdate1), with the relation
        between two tokens as get_duplicate_pair names relations; other fields that changed are named only. Without
        person_id, tokens are numbered within this response; with person_id, as get_person_history numbers that
        person's. tokens gives, for each token in this history, who holds that value now. has_creation and
        may_have_gaps say how complete the history is, as get_person_history describes. get_person_history's
        related_lottery_entrants and held_by give entry ids. Never an email, phone or birthdate.
      DESC
      input_schema(
        properties: {
          lottery_entrant_id: { type: "integer", minimum: 1, description: "The lottery entry's id." },
          person_id: PERSON_ID_PROPERTY,
        },
        required: ["lottery_entrant_id"],
        additionalProperties: false
      )
      annotations(read_only_hint: true, destructive_hint: false, idempotent_hint: true, open_world_hint: false)

      class << self
        def call(lottery_entrant_id:, server_context:, person_id: nil)
          log_call(server_context, { lottery_entrant_id:, person_id: })
          user = current_user(server_context)
          return not_authorized unless authorized?(user, ::Person, :search?)

          history_response(::LotteryEntrant, lottery_entrant_id, person_id, user,
                           noun: "lottery entry", summary_key: :lottery_entrant) do |entrant|
            { lottery_name: entrant.lottery&.name, division_name: entrant.division&.name }
          end
        end
      end
    end
  end
end
