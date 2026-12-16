module OstMcp
  module Tools
    # One duplicate pair, or any two people, with the evidence and both people's race histories.
    class GetDuplicatePair < Tool
      tool_name "get_duplicate_pair"
      title "Get a duplicate pair"
      description <<~DESC.squish
        Gets one pair of person records that the nightly scan flagged as possibly the same runner, by the id
        list_duplicate_pairs gives, or compares any two people by person_ids, such as a duplicate found with
        search_people that the scan didn't pair: status not_paired, with id and tier null, unless the scan paired
        them. It gives the pair's tier and status (pending or dismissed), evidence on whether they are one
        runner, and for each person their name, gender, age, location, whether a user has claimed the record, and,
        newest first, their race history (event, date, age then, and finished with overall place, dropped, in
        progress or not started), lottery entries and historical facts (imported by organizations for lottery ticket
        counts). A merge moves all of these to the surviving record. Two records with efforts in the same event are
        never flagged, and can't be merged.
        The evidence compares every email, phone and birthdate each person has given, on their person record, their
        efforts, lottery entries and historical facts, and the user account that claimed them, without showing the
        values. For each of the three it gives the closest relation between the two people's values (email: same,
        same_after_normalizing, same_local_part, one_or_two_edits or different; phone: same, digits_transposed,
        one_digit_off, same_last_seven or different; birthdate: same, day_month_swapped, digits_transposed,
        one_digit_off, same_month_and_day, same_year or different, with days_apart), or null when they can't be
        compared, and for each person a status: present, missing, shared (held by more than
        #{::DuplicatePersonPairQuery::MAX_PEOPLE_SHARING_CONTACT} people, likely a race director's contact;
        shared_with counts them) or placeholder (filler such as a January 1 or December 31 birthdate, a 555 phone or a
        none@ email), which is left out of the comparison. value_count is how many usable values a person has given;
        matched gives the kinds of record holding the matched value (person, effort, lottery_entrant, historical_fact,
        or user: the claiming account, the surest contact) and how many records in all (uses): a value given across
        many races is stronger than one on a single record. Email and phone also give when each matched value was last
        used, how many other people hold it (others_sharing) and whether each person record holds the most recent
        value (current, stale or unknown); email says whether each person's emails contain their own surname, the
        other person's (when it differs) or a surname belonging to neither, which can show a name change. Birthdate
        says whether a person's own records conflict. Age compares the birth dates each person's race ages allow:
        whether the two windows overlap, how many days apart they are if not, each window's width, and whether a
        person's own ages contradict each other, which suggests someone else's efforts on their record. Some races
        record age at year end or registration, so a gap of a few months is weak evidence; well over a year is
        strong. Surname says whether any of a person's records gives the other's surname (other_surname: where, how
        often) and how many give a surname belonging to neither: either can show a name change, such as a maiden
        name. Location gives the closest pair of places the two have given (same_city, same_state, same_country or
        different; null when none can be compared), when each was last used and where it appears: people move, so a
        different place is weak evidence, and a common name in the same city only modest evidence for. Gender says
        whether the two share a gender and whether each person's own records agree.
      DESC
      input_schema(
        properties: {
          id: { type: "integer", minimum: 1, description: "The pair's id, as list_duplicate_pairs gives it." },
          person_ids: {
            type: "array", items: { type: "integer", minimum: 1 }, minItems: 2, maxItems: 2,
            description: "Two person ids, instead of id, to compare two people whether or not the scan paired them.",
          },
        },
        additionalProperties: false
      )
      annotations(read_only_hint: true, destructive_hint: false, idempotent_hint: true, open_world_hint: false)

      class << self
        def call(server_context:, id: nil, person_ids: nil)
          log_call(server_context, { id:, person_ids: })
          user = current_user(server_context)
          return not_authorized unless authorized?(user, ::DuplicatePersonPair, :index?)
          return respond_with_error("Give either id or person_ids, not both.") if id && person_ids
          return pair_by_id(id, user) if id
          return people_by_ids(person_ids, user) if person_ids.to_a.uniq.size == 2

          respond_with_error("Give a duplicate pair's id, or two different person_ids.")
        end

        private

        def pair_by_id(id, user)
          pair = ::DuplicatePersonPair.find_by(id: id)
          return respond_with_error("There is no duplicate pair #{id}.") unless pair

          respond_with(serialize(pair, [pair.person_a_id, pair.person_b_id], user))
        end

        def people_by_ids(person_ids, user)
          ids = person_ids.sort
          found = ::Person.where(id: ids).pluck(:id)
          missing = ids - found
          return respond_with_error("There is no person #{missing.join(' or ')}.") if missing.any?

          pair = ::DuplicatePersonPair.find_by(person_a_id: ids.first, person_b_id: ids.last)
          respond_with(serialize(pair, ids, user))
        end

        # @param pair [DuplicatePersonPair, nil] nil when the scan never paired the two
        # @param ids [Array(Integer, Integer)] person_a's id, then person_b's
        def serialize(pair, ids, user)
          people = load_people(ids)
          records = {
            efforts: ::Effort.where(person_id: ids).ranking_subquery.includes(:event).group_by(&:person_id),
            lottery_entries: ::LotteryEntrant.where(person_id: ids).includes(division: :lottery).group_by(&:person_id),
            historical_facts: ::HistoricalFact.where(person_id: ids).includes(:organization).group_by(&:person_id),
          }
          person_a = people.fetch(ids.first)
          person_b = people.fetch(ids.last)

          ::OstMcp::Serializers::DuplicatePairSerializer.call(
            pair,
            person_a: person_with_history(person_a, records, user),
            person_b: person_with_history(person_b, records, user),
            evidence: ::DuplicatePeople::Evidence.new(people.values).for(person_a, person_b),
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
