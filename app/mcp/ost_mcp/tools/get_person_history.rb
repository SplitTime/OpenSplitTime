module OstMcp
  module Tools
    # A person record's change history, for tracing where its email, phone and birthdate came from.
    class GetPersonHistory < Tool
      tool_name "get_person_history"
      title "Get a person's history"
      description <<~DESC.squish
        Gets the change history of one person record from PaperTrail, oldest first, to trace where its email, phone
        or birthdate came from, such as details copied from another runner's effort that was linked to this record
        for a while. Emails, phones and birthdates appear as tokens (email1, phone2, birthdate1): each distinct value,
        compared as get_duplicate_pair compares them, gets one token, numbered as first seen in this history, so a
        token says only that two values are equal. Names, gender and location appear as they are. Each version gives
        its version_id, when, the event, by_user_id (null for imports and the system), and each changed field from
        and to, with the relation between two tokens (as get_duplicate_pair names relations). Other fields that
        changed are named only. PaperTrail keeps a record's creation and its latest #{::PaperTrail.config.version_limit}
        changes: has_creation is false when the record predates PaperTrail, so its early changes were never recorded,
        and may_have_gaps is true when older changes between the creation and the oldest one kept may have been
        deleted. The newest changes are always kept. current gives the token of each value the record holds now.
        tokens gives, for each token, who holds that value now (held_by: person ids, with the kinds of record holding
        it there and the ids of those efforts, lottery entries and historical facts; a birthdate only among records
        with this person's first name or surname, which finds their records under an earlier surname). A value on
        this record that none of its own records give, and that another person holds, was likely copied.
        related_efforts, related_historical_facts and related_lottery_entrants are the efforts, historical facts and
        lottery entries not linked to this person that hold one of its values, with every move of their person_id
        PaperTrail kept, those ever linked to this person first: reconciling an effort or a fact to a person copies its
        details onto the record, so one linked here for a while and moved away is the likeliest source of a copied
        value. get_effort_history gives one effort's full history;
        restore_person_details puts fields back to their values before a version. Never an email, phone or birthdate.
      DESC
      input_schema(
        properties: {
          person_id: { type: "integer", minimum: 1, description: "The person's id." },
        },
        required: ["person_id"],
        additionalProperties: false
      )
      annotations(read_only_hint: true, destructive_hint: false, idempotent_hint: true, open_world_hint: false)

      class << self
        def call(person_id:, server_context:)
          log_call(server_context, { person_id: })
          user = current_user(server_context)
          return not_authorized unless authorized?(user, ::Person, :search?)

          person = load_people([person_id])[person_id]
          return respond_with_error("There is no person #{person_id}.") unless person

          history = ::DuplicatePeople::PersonHistory.new(person, user)
          respond_with(
            person: ::OstMcp::Serializers::PersonSummarySerializer.call(person, user),
            has_creation: history.creation_recorded?,
            may_have_gaps: history.may_have_gaps?,
            versions: history.entries,
            current: history.current,
            tokens: history.described_tokens,
            related_efforts: history.related_efforts,
            related_historical_facts: history.related_historical_facts,
            related_lottery_entrants: history.related_lottery_entrants,
          )
        end
      end
    end
  end
end
