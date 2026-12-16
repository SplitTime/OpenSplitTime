module OstMcp
  module Tools
    # One duplicate pair, with both people's race histories.
    class GetDuplicatePair < Tool
      tool_name "get_duplicate_pair"
      title "Get a duplicate pair"
      description <<~DESC.squish
        Gets one pair of person records that the nightly scan flagged as possibly the same runner, by the id
        list_duplicate_pairs gives. It gives the pair's tier and status (pending, or dismissed as not a duplicate),
        evidence on whether they are one runner, and for each person their name, gender, age, location, whether a
        user has claimed the record, and their race history, newest first: each event's name and date, their age
        then, and whether they finished (with their overall place), dropped, are still in progress or never started.
        It also gives each person's lottery entries, newest first (lottery and division name, the lottery's date, and
        whether they withdrew), and their historical facts, newest first (the organization, the kind of fact, such
        as finished, dns, volunteer_year or lottery_application, its year and any quantity), which organizations
        import for lottery ticket counts. A person with no efforts may still have these, and a merge moves them to the
        surviving record. Two records with efforts in the same event are never flagged, since one runner can't enter
        an event twice.
        The evidence compares every email, phone and birthdate each person has given, on their person record, on
        their efforts, lottery entries and historical facts, and on the user account that claimed them, without ever
        showing the values. For each of email, phone and birthdate it gives the closest relation between the two
        people's values (email: same, same_after_normalizing, same_local_part, one_or_two_edits or different; phone:
        same, digits_transposed, one_digit_off, same_last_seven or different; birthdate: same, day_month_swapped,
        digits_transposed, one_digit_off, same_month_and_day, same_year or different, with days_apart), or null when
        they can't be compared, and for each person a status: present, missing, shared (held by more than
        #{::DuplicatePersonPairQuery::MAX_PEOPLE_SHARING_CONTACT} people, likely a race director's contact; shared_with
        says how many others) or placeholder (filler such as a January 1 or December 31 birthdate, a 555 phone number
        or a none@ email). Placeholder and shared values are left out of the comparison. For each of the three, each
        person's value_count says how many different usable values they have given, and matched says which kinds of
        record the matched value appears on (person, effort, lottery_entrant, historical_fact, or user: the claiming
        account, the surest contact) and on how many records in all (uses): a value given across many races is
        stronger evidence than one on a single record. For
        email and phone it gives the date each matched value was last used, how many other people's records hold the
        same value (others_sharing), and whether each person record holds the value used most recently (current, stale
        or unknown); for email, whether each person's emails contain their own surname, the other person's (only when
        it differs from their own), or a surname belonging to neither, which can show a name change. For birthdate it
        gives whether a person's own records give conflicting birthdates. Age compares the birth dates each person's
        ages at races allow, with any birthdates: whether the two windows overlap, how many days apart they are if
        not, each window's width in days, and whether a person's own ages contradict each other, which suggests
        someone else's efforts on their record. Some races record age as of December 31 or at registration, so a gap
        of a few months is weak evidence; a gap of well over a year is strong. Surname says, for each person, whether
        any of their records gives the other person's surname (other_surname: where, and how often) and how many give
        a surname belonging to neither, either of which can show a name change, such as a race entered under a maiden
        name. Location gives the closest pair of places the two have given on any record (same_city, same_state,
        same_country or different; null when no two places can be compared), with when each was last used and where
        it appears: people move, so different places are weak evidence on their own, and a common name in the same
        city is only modest evidence for. Gender says whether the two share a gender on any record, and whether each
        person's own records agree.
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
