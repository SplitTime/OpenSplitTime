module DuplicatePeople
  # Finds what could skew a lottery's entries or tickets. A lottery's calculation counts, for each person, the efforts
  # and historical facts of the lottery's organization linked to them, so one runner's records split across person
  # records count as two people: a finish, start or application on the other record is missed, and two applications
  # become two entries.
  #
  # For each entrant it looks among the organization's records for others that may be the entrant's: other person
  # records holding them, and efforts and historical facts linked to no one. Candidates share an email or phone (one
  # held by more people than a race director's contact is skipped), a birthdate and first initial, or the last word of
  # the surname and first initial, which joins "Mary Deane" Davis and Mary "Deane Davis". A person found by name alone
  # is left out when the evidence says they are someone else: a different birthdate, ages more than a year apart, a
  # different gender, unrelated first names (FirstNames) or efforts in the same event. One found by a birthdate and
  # first initial alone is left out when the gender differs, or the surnames have nothing in common and an email or
  # phone differs: thousands of runners make such a match likely by chance. One with efforts in the same event as the
  # entrant is left out whatever it shares, unless both are entrants sharing an email or phone. Like the evidence, it
  # never discloses an email, phone or birthdate.
  class LotteryCheck
    MAX_AGE_GAP_DAYS = 365
    MATCHING_RELATIONS = { email: %w[same same_after_normalizing], phone: %w[same], birthdate: %w[same] }.freeze
    CONTACT_FIELDS = %i[email phone].freeze
    MAX_PEOPLE_SHARING_CONTACT = ::DuplicatePersonPairQuery::MAX_PEOPLE_SHARING_CONTACT
    DETAILS = %i[first_name last_name email phone birthdate].freeze

    Record = Data.define(:type, :id, :person_id, :first_name, :last_name, :email, :phone, :birthdate, :event_id) do
      def holder
        person_id || [type, id]
      end
    end

    # Another person record that may hold the entrant's records.
    Match = Data.define(:person_id, :entrant, :matched_on, :conflicts, :evidence, :pair, :effort_ids)
    # An effort or historical fact linked to no one that may be the entrant's.
    Loose = Data.define(:type, :id, :matched_on, :conflicts)
    # One entrant with what to look at, most urgent first: another entrant, then matches on a detail, then names.
    Finding = Data.define(:entrant, :matches, :loose_records) do
      def sort_key
        [matches.any?(&:entrant) ? 0 : 1, (matches + loose_records).any? { |m| m.matched_on.any? } ? 0 : 1]
      end
    end

    attr_reader :lottery

    # @param lottery [Lottery]
    # @param include_dismissed [Boolean] whether to list people a reviewer already dismissed as a duplicate pair
    def initialize(lottery, include_dismissed: false)
      @lottery = lottery
      @include_dismissed = include_dismissed
    end

    # The candidates come from the whole organization, but the evidence, the costly part, is weighed only for the
    # entrants asked about, so a large lottery can be checked a page of entrants at a time.
    #
    # @param page [Array<LotteryEntrant>] some of #linked_entrants; all of them by default
    # @return [Array<Finding>] those entrants with something to look at, most urgent first
    def findings(page = linked_entrants)
      @page_person_ids = page.map(&:person_id)
      @people = @evidence = @pairs = nil
      page.filter_map { |entrant| finding(entrant) }.sort_by.with_index { |finding, index| [*finding.sort_key, index] }
    end

    # @return [Array<LotteryEntrant>] one entrant per linked person, by name: the order pages are taken in
    def linked_entrants
      @linked_entrants ||= entrants.select(&:person_id).uniq(&:person_id)
    end

    # @return [Array<LotteryEntrant>] entrants no person record is linked to, whose records the calculation can't see
    def unlinked_entrants
      entrants.reject(&:person_id)
    end

    # @return [Array<LotteryEntrant>]
    def entrants
      @entrants ||= lottery.entrants.includes(:division).order(:last_name, :first_name, :id).to_a
    end

    # @return [Array<Record>] the organization's efforts and, once per distinct set of details, historical facts
    def organization_records
      @organization_records ||= organization_efforts + organization_facts
    end

    private

    attr_reader :include_dismissed, :page_person_ids

    def entrant_by_person_id
      @entrant_by_person_id ||= entrants.select(&:person_id).index_by(&:person_id)
    end

    def finding(entrant)
      person_id = entrant.person_id
      others = candidates.fetch(person_id, Set.new)
      matches = others.grep(Integer).filter_map { |other| match(person_id, other) }
      loose = others.grep_v(Integer).filter_map { |holder| loose_record(person_id, holder) }
      return if matches.empty? && loose.empty?

      Finding.new(entrant:, matches: matches.sort_by { |m| [m.entrant ? 0 : 1, -m.matched_on.size, m.person_id] },
                  loose_records: loose)
    end

    def match(person_id, other_id)
      return if duplicate_entrant_seen_from_other_side?(person_id, other_id)

      pair = pairs[[person_id, other_id].minmax]
      return if pair&.dismissed? && !include_dismissed

      evidence = evidence_for(person_id, other_id)
      matched_on = MATCHING_RELATIONS.select { |field, relations| relations.include?(evidence.dig(field, :relation)) }
                                     .keys
      conflicts = conflicts(evidence, person_id, other_id)
      return if matched_on.empty? && conflicts.any?
      return if matched_on == [:birthdate] && chance_birthdate?(evidence, conflicts, person_id, other_id)
      return if conflicts.include?("same_event") && !possible_double_entry?(other_id, matched_on)

      effort_ids = records_by_holder.fetch(other_id, []).select { |record| record.type == :effort }.map(&:id)
      Match.new(person_id: other_id, entrant: entrant_by_person_id[other_id], matched_on:, conflicts:, evidence:,
                pair:, effort_ids:)
    end

    # People with efforts in the same event are never one runner to the weekly scan or a merge, so such a match, often
    # a household sharing a phone or email, is dropped. It is kept when both are entrants sharing a contact: someone
    # who applied twice, whose earlier race was also entered twice.
    def possible_double_entry?(other_id, matched_on)
      entrant_by_person_id.key?(other_id) && matched_on.intersect?(CONTACT_FIELDS)
    end

    # Two entrants who may be one runner are listed once, under the first of them.
    def duplicate_entrant_seen_from_other_side?(person_id, other_id)
      entrant_by_person_id.key?(other_id) && other_id < person_id
    end

    def conflicts(evidence, person_id, other_id)
      conflicts = []
      conflicts << "birthdate" if evidence.dig(:birthdate, :relation) == "different"
      if evidence.dig(:age, :windows_overlap) == false && evidence.dig(:age, :days_apart).to_i > MAX_AGE_GAP_DAYS
        conflicts << "age"
      end
      conflicts << "gender" if evidence.dig(:gender, :relation) == "different"
      conflicts << "first_name" unless FirstNames.related?(first_name(person_id), first_name(other_id))
      conflicts << "same_event" if event_ids(person_id).intersect?(event_ids(other_id))
      conflicts
    end

    # A birthdate and first initial are shared by chance among an organization's thousands of runners, so a match on
    # nothing else is dropped when the gender differs, or when the surnames have nothing in common and an email or
    # phone differs, unless either person's records give the other's surname, as after a name change.
    def chance_birthdate?(evidence, conflicts, person_id, other_id)
      return true if conflicts.include?("gender")

      surname_linked = %i[person_a person_b].any? { |side| evidence.dig(:surname, side, :other_surname) }
      contact_differs = CONTACT_FIELDS.any? { |field| evidence.dig(field, :relation) == "different" }
      !surname_linked && contact_differs && !surnames_related?(last_name(person_id), last_name(other_id))
    end

    def surnames_related?(last_a, last_b)
      words_a = FirstNames.words(last_a)
      words_b = FirstNames.words(last_b)
      words_a.empty? || words_b.empty? || words_a.intersect?(words_b)
    end

    def first_name(person_id)
      people.fetch(person_id).first_name
    end

    def last_name(person_id)
      people.fetch(person_id).last_name
    end

    def loose_record(person_id, holder)
      record = records_by_holder.fetch(holder).first
      entrant_keys = keys_by_holder.fetch(person_id)
      record_keys = keys_by_holder.fetch(holder)
      matched_on = %i[email phone birthdate].select do |field|
        record_keys.any? { |key| key.first == field && entrant_keys.include?(key) }
      end
      conflicts = []
      if birthdates(record_keys).any? && birthdates(entrant_keys).any? &&
         !birthdates(record_keys).intersect?(birthdates(entrant_keys))
        conflicts << "birthdate"
      end
      conflicts << "first_name" unless FirstNames.related?(record.first_name, first_name(person_id))
      return if matched_on.empty? && conflicts.any?
      return if matched_on == [:birthdate] && chance_loose_birthdate?(record, record_keys, entrant_keys, person_id)

      Loose.new(type: record.type, id: record.id, matched_on:, conflicts:)
    end

    # As chance_birthdate?, from the keys alone: such a record has no evidence of its own.
    def chance_loose_birthdate?(record, record_keys, entrant_keys, person_id)
      contact_differs = CONTACT_FIELDS.any? do |field|
        theirs = record_keys.select { |key| key.first == field }
        ours = entrant_keys.select { |key| key.first == field }
        theirs.any? && ours.any? && !theirs.intersect?(ours)
      end
      contact_differs && !surnames_related?(record.last_name, last_name(person_id))
    end

    def birthdates(keys)
      keys.select { |key| key.first == :birthdate }.map(&:second)
    end

    # @return [Hash{Integer => Set}] each entrant's person id to the holders sharing a key with them
    def candidates
      @candidates ||= entrant_by_person_id.keys.to_h do |person_id|
        holders = keys_by_holder.fetch(person_id, Set.new).each_with_object(Set.new) do |key, found|
          sharing = holders_by_key.fetch(key)
          next if CONTACT_FIELDS.include?(key.first) && sharing.size > MAX_PEOPLE_SHARING_CONTACT

          found.merge(sharing)
        end
        [person_id, holders.delete(person_id)]
      end
    end

    def holders_by_key
      @holders_by_key ||= begin
        index = Hash.new { |hash, key| hash[key] = Set.new }
        keys_by_holder.each { |holder, keys| keys.each { |key| index[key] << holder } }
        index
      end
    end

    # Each holder's matching keys, from the organization's records, the person record and this lottery's entry.
    def keys_by_holder
      @keys_by_holder ||= begin
        keys = Hash.new { |hash, holder| hash[holder] = Set.new }
        organization_records.each { |record| keys[record.holder].merge(keys_for(*record.to_h.values_at(*DETAILS))) }
        ::Person.where(id: person_ids).pluck(:id, *DETAILS).each { |id, *fields| keys[id].merge(keys_for(*fields)) }
        entrants.select(&:person_id).each do |entrant|
          keys[entrant.person_id].merge(keys_for(*entrant.slice(*DETAILS).values))
        end
        keys
      end
    end

    def person_ids
      (organization_records.filter_map(&:person_id) + entrant_by_person_id.keys).uniq
    end

    def keys_for(first_name, last_name, email, phone, birthdate)
      initial = Evidence::Values.name(first_name)[0]
      surname = Evidence::Values.name(last_name.to_s.split(/[\s-]+/).last)
      [email_key(email), phone_key(phone), birthdate_key(birthdate, initial),
       ([:name, surname, initial] if surname.present? && initial)].compact
    end

    def email_key(raw)
      key = Evidence::Values.email(raw)
      [:email, key] if key && !Evidence::Values.placeholder_email?(key)
    end

    def phone_key(raw)
      digits = Evidence::Values.phone_digits(raw)
      key = digits && Evidence::Values.phone(digits)
      [:phone, key] if key && !Evidence::Values.placeholder_phone?(digits)
    end

    def birthdate_key(raw, initial)
      date = DetailTokens.key(:birthdate, raw)
      [:birthdate, date, initial] if date && initial && !Evidence::Values.placeholder_birthdate?(date, [])
    end

    def records_by_holder
      @records_by_holder ||= organization_records.group_by(&:holder)
    end

    def event_ids(holder)
      @event_ids ||= organization_efforts.group_by(&:holder).transform_values { |records| records.map(&:event_id) }
      @event_ids.fetch(holder, [])
    end

    def evidence_for(person_id, other_id)
      evidence.for(people.fetch(person_id), people.fetch(other_id))
    end

    def evidence
      @evidence ||= Evidence.new(people.values)
    end

    # Everyone in a pair to compare: the page's entrants and the people found for them.
    def people
      @people ||= begin
        ids = page_person_ids.flat_map { |person_id| [person_id, *candidates.fetch(person_id).grep(Integer)] }.uniq
        ::Person.where(id: ids).index_by(&:id)
      end
    end

    def pairs
      @pairs ||= ::DuplicatePersonPair.where(person_a_id: people.keys, person_b_id: people.keys)
                                      .index_by { |pair| [pair.person_a_id, pair.person_b_id] }
    end

    def organization_efforts
      @organization_efforts ||= ::Effort.joins(event: :event_group)
                                        .where(event_groups: { organization_id: lottery.organization_id })
                                        .pluck(:id, :person_id, :first_name, :last_name, :email, :phone, :birthdate,
                                               :event_id)
                                        .map { |id, *fields| Record.new(:effort, id, *fields) }
    end

    # An application imports several facts a year, each repeating the applicant's details, so a linked person's
    # facts load once per distinct set of details, without ids. Facts linked to no one keep their ids: each can be
    # a finding of its own.
    def organization_facts
      @organization_facts ||= begin
        facts = lottery.organization.historical_facts
        linked = facts.where.not(person_id: nil).distinct.pluck(:person_id, *DETAILS)
                      .map { |person_id, *fields| Record.new(:historical_fact, nil, person_id, *fields, nil) }
        unlinked = facts.where(person_id: nil).pluck(:id, *DETAILS)
                        .map { |id, *fields| Record.new(:historical_fact, id, nil, *fields, nil) }
        linked + unlinked
      end
    end
  end
end
