module OstMcp
  module Tools
    # An effort's change history: who linked it to which person, and when, even after it was destroyed.
    class GetEffortHistory < Tool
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
        this history, who holds that value now (held_by: person ids, with the kinds of record holding it and any
        effort ids). has_creation and may_have_gaps say how complete the history is, as get_person_history
        describes. Never an email, phone or birthdate.
      DESC
      input_schema(
        properties: {
          effort_id: { type: "integer", minimum: 1, description: "The effort's id." },
          person_id: {
            type: "integer", minimum: 1,
            description: "Number tokens as get_person_history numbers this person's. Default: within this response.",
          },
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

          effort = ::Effort.find_by(id: effort_id) || last_known(effort_id)
          unless effort
            return respond_with_error("There is no effort #{effort_id}, and PaperTrail has no record of one.")
          end

          tokens = tokens_for(person_id, effort, user)
          return respond_with_error("There is no person #{person_id}.") unless tokens

          history = ::DuplicatePeople::RecordHistory.new(
            "Effort", effort_id, tokens:, **::DuplicatePeople::RecordHistory.privacy(effort, user)
          )
          versions = history.entries
          respond_with(
            effort: summary(effort, user),
            has_creation: history.creation_recorded?,
            may_have_gaps: history.may_have_gaps?,
            versions:,
            tokens: tokens.describe(only: used_tokens(versions)),
          )
        end

        private

        # The effort as it was before PaperTrail recorded its destruction.
        def last_known(effort_id)
          ::PaperTrail::Version.where(item_type: "Effort", item_id: effort_id, event: "destroy")
                               .order(:created_at, :id).last&.reify
        end

        def tokens_for(person_id, effort, user)
          return ::DuplicatePeople::DetailTokens.new(last_name: effort.last_name) unless person_id

          person = ::Person.find_by(id: person_id)
          person && ::DuplicatePeople::PersonHistory.new(person, user).tokens
        end

        def summary(effort, user)
          {
            id: effort.id,
            exists: effort.persisted?,
            name: effort.display_full_name_conditionally_obscured(user),
            event_name: effort.event&.name,
            event_date: effort.event&.scheduled_start_time&.to_date,
            person_id: effort.persisted? ? effort.person_id : nil,
          }
        end

        def used_tokens(versions)
          fields = ::DuplicatePeople::DetailTokens::FIELDS.map(&:to_s)
          versions.flat_map do |version|
            version[:changes].slice(*fields).values.flat_map { |change| [change[:from], change[:to]] }
          end.compact.uniq
        end
      end
    end
  end
end
