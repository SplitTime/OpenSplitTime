module OstMcp
  module Tools
    # One person's historical facts in detail, as organizations imported them.
    class GetHistoricalFacts < Tool
      tool_name "get_historical_facts"
      title "Get a person's historical facts"
      description <<~DESC.squish
        Gets one person's historical facts in detail: the records organizations import from lottery applications and
        past results for ticket counts, newest year first. Each fact gives its organization, kind, year and quantity,
        the first and last name, gender and location it was given with (names are null when the person's name is
        hidden from this user), and its comment for kinds whose comment is safe to show:
        ever_finished (the applicant's own answer, such as "yes" or "no": a fact of that kind exists whatever the
        answer), previous_name, qualifier_finish, lottery_application and lottery_division_legacy. Other comments,
        such as an emergency contact, an old email or a volunteer's free text, are never shown: comment_withheld
        says one exists. A fact's first and last name show how the person gave their name, such as where a compound
        name was split. Never an email, phone, birthdate or address.
      DESC
      input_schema(
        properties: {
          person_id: { type: "integer", minimum: 1, description: "The person's id." },
        },
        required: ["person_id"],
        additionalProperties: false
      )
      annotations(read_only_hint: true, destructive_hint: false, idempotent_hint: true, open_world_hint: false)

      COMMENT_KINDS = %w[
        ever_finished previous_name qualifier_finish lottery_application lottery_division_legacy
      ].freeze
      NAME_KINDS = %w[previous_name].freeze

      class << self
        def call(person_id:, server_context:)
          log_call(server_context, { person_id: })
          user = current_user(server_context)
          person = load_people([person_id])[person_id]
          return respond_with_error("There is no person #{person_id}.") unless person
          return not_authorized unless authorized?(user, person, :show?)

          names_hidden = ::DuplicatePeople::RecordHistory.privacy(person, user)[:names_hidden]
          facts = person.historical_facts.includes(:organization).sort_by { |fact| [-fact.year.to_i, fact.kind] }

          respond_with(
            person: ::OstMcp::Serializers::PersonSummarySerializer.call(person, user),
            historical_facts: facts.map { |fact| fact_detail(fact, names_hidden) },
          )
        end

        private

        def fact_detail(fact, names_hidden)
          comment = shown_comment(fact, names_hidden)
          {
            id: fact.id,
            organization_name: fact.organization.name,
            kind: fact.kind,
            year: fact.year,
            quantity: fact.quantity,
            first_name: names_hidden ? nil : fact.first_name,
            last_name: names_hidden ? nil : fact.last_name,
            gender: fact.gender,
            location: fact.flexible_geolocation.presence,
            comment: comment,
            comment_withheld: fact.comments.present? && comment.nil?,
          }
        end

        def shown_comment(fact, names_hidden)
          return unless fact.kind.in?(COMMENT_KINDS)
          return if names_hidden && fact.kind.in?(NAME_KINDS)

          fact.comments.presence
        end
      end
    end
  end
end
