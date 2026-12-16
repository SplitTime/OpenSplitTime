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
        dropped, are still in progress or never started. It also gives each person's lottery entries, newest first
        (lottery and division name, the lottery's date, and whether they withdrew), and their historical facts, newest
        first (the organization, the kind of fact, such as finished, dns, volunteer_year or lottery_application, its
        year and any quantity), which organizations import for lottery ticket counts. A person with no efforts may
        still have these, and a merge moves them to the surviving record. Two records with efforts in the same event
        are never flagged, since one runner can't enter an event twice.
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
          people = load_people(ids)
          records = {
            efforts: ::Effort.where(person_id: ids).ranking_subquery.includes(:event).group_by(&:person_id),
            lottery_entries: ::LotteryEntrant.where(person_id: ids).includes(division: :lottery).group_by(&:person_id),
            historical_facts: ::HistoricalFact.where(person_id: ids).includes(:organization).group_by(&:person_id),
          }
          person_a = people.fetch(pair.person_a_id)
          person_b = people.fetch(pair.person_b_id)

          ::OstMcp::Serializers::DuplicatePairSerializer.call(
            pair,
            person_a: person_with_history(person_a, records, user),
            person_b: person_with_history(person_b, records, user),
            flags: ::DuplicatePersonPairMatchFlags.new(people.values).for(person_a, person_b),
          )
        end

        def person_with_history(person, records, user)
          efforts = records[:efforts].fetch(person.id, []).sort_by { |effort| effort.event.scheduled_start_time }
          entries = records[:lottery_entries].fetch(person.id, [])
                                             .sort_by { |entrant| entrant.division.lottery.scheduled_start_date }
          facts = records[:historical_facts].fetch(person.id, []).sort_by { |fact| [-fact.year.to_i, fact.kind] }

          ::OstMcp::Serializers::PersonSummarySerializer.call(person, user).merge(
            efforts: efforts.reverse.map { |effort| Serializers::EffortHistorySerializer.call(effort) },
            lottery_entries: entries.reverse.map { |entrant| Serializers::LotteryEntrySerializer.call(entrant) },
            historical_facts: facts.map { |fact| Serializers::HistoricalFactSerializer.call(fact) },
          )
        end
      end
    end
  end
end
