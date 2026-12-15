module OstMcp
  module Tools
    # One duplicate pair, with both people's race histories.
    class GetDuplicatePair < Tool
      tool_name "get_duplicate_pair"
      title "Get a duplicate pair"
      description <<~DESC.squish
        Gets one pair of person records that the nightly scan flagged as possibly the same runner, by the id
        list_duplicate_pairs gives. It gives the pair's tier and status (pending, or dismissed as not a duplicate),
        whether the two share an email, a phone number or a birthdate (true, false, or null when unknown), and for each
        person their name, gender, age, location, whether a user has claimed the record, and their race history,
        newest first: each event's name and date, their age then, and whether they finished (with their overall place),
        dropped, are still in progress or never started. Two records with efforts in the same event are never flagged,
        since one runner can't enter an event twice.
      DESC
      input_schema(
        properties: {
          id: { type: "integer", minimum: 1, description: "The pair's id, as list_duplicate_pairs gives it." },
        },
        required: ["id"],
        additionalProperties: false
      )
      annotations(read_only_hint: true, destructive_hint: false, idempotent_hint: true, open_world_hint: false)

      class << self
        def call(id:, server_context:)
          log_call(server_context, { id: id })
          user = current_user(server_context)
          return not_authorized unless authorized?(user, ::DuplicatePersonPair, :index?)

          pair = ::DuplicatePersonPair.find_by(id: id)
          return respond_with_error("There is no duplicate pair #{id}.") unless pair

          respond_with(serialize(pair, user))
        end

        private

        def serialize(pair, user)
          ids = [pair.person_a_id, pair.person_b_id]
          people = ::Person.where(id: ids).with_age_and_effort_count.index_by(&:id)
          efforts = ::Effort.where(person_id: ids).ranking_subquery.includes(:event).group_by(&:person_id)
          person_a = people.fetch(pair.person_a_id)
          person_b = people.fetch(pair.person_b_id)

          ::OstMcp::Serializers::DuplicatePairSerializer.call(
            pair,
            person_a: person_with_history(person_a, efforts, user),
            person_b: person_with_history(person_b, efforts, user),
            flags: ::DuplicatePersonPairMatchFlags.new(people.values).for(person_a, person_b),
          )
        end

        def person_with_history(person, efforts, user)
          history = efforts.fetch(person.id, []).sort_by { |effort| effort.event.scheduled_start_time }.reverse
          ::OstMcp::Serializers::PersonSummarySerializer.call(person, user).merge(
            efforts: history.map { |effort| ::OstMcp::Serializers::EffortHistorySerializer.call(effort) }
          )
        end
      end
    end
  end
end
