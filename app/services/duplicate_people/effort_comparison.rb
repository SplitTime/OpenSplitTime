module DuplicatePeople
  # Compares efforts with one another, as the duplicate evidence compares two people, to say which could be one runner:
  # their emails, phones and birthdates by the evidence's relations, never the values; their names, genders and
  # places; whether the birth dates their ages allow overlap; and whether two are in one event or on one date, which
  # one runner can't be. An email or phone that looks like filler, or that many person records hold, is left out.
  class EffortComparison
    CONTACT_FIELDS = %i[email phone birthdate].freeze
    MATCHING_RELATIONS = {
      email: Evidence::EmailComparison::SAME_RELATIONS,
      phone: Evidence::PhoneComparison::SAME_RELATIONS,
      birthdate: %w[same],
    }.freeze
    CONFLICTING_BIRTHDATES = %w[same_month_and_day same_year different].freeze
    MAX_DAYS_APART = 365

    Entry = Data.define(:effort, :date, :email, :phone, :birthdate, :place, :window, :statuses)

    # @param efforts [Enumerable<Effort>] with their events and event groups loaded
    def initialize(efforts)
      raw = efforts.map { |effort| [effort, keys(effort)] }
      @index = Evidence::PeopleIndex.new(emails: raw.filter_map { |_, keys| keys[:email] },
                                         phones: raw.filter_map { |_, keys| keys[:phone] })
      @entries = raw.to_h { |effort, keys| [effort.id, entry(effort, keys)] }
    end

    # @return [Hash{Symbol => String}] whether the effort gives a usable email, phone and birthdate: present,
    #   placeholder, shared (email and phone only) or missing
    def statuses(effort_id)
      entries.fetch(effort_id).statuses
    end

    # @param focus_ids [Array<Integer>, nil] only the pairs that include one of these efforts; nil for every pair
    # @return [Array<Hash>]
    def pairs(focus_ids = nil)
      @pairs ||= {}
      @pairs[focus_ids] ||= entries.values.combination(2).filter_map do |entry_a, entry_b|
        next if focus_ids && [entry_a, entry_b].none? { |entry| focus_ids.include?(entry.effort.id) }

        pair(entry_a, entry_b)
      end
    end

    # The efforts joined by a matching email, phone or birthdate, directly or through one another, with no conflict
    # between the two in any matching pair. Largest first; an effort that matches nothing stands alone.
    #
    # @return [Array<Array<Integer>>]
    def groups
      parents = entries.keys.index_with { |id| id }
      root = ->(id) { parents[id] == id ? id : (parents[id] = root.call(parents[id])) }
      pairs.each do |pair|
        next if pair[:matches].empty? || pair[:conflicts].any?

        parents[root.call(pair[:effort_ids].first)] = root.call(pair[:effort_ids].last)
      end

      entries.keys.group_by { |id| root.call(id) }.values.sort_by { |ids| [-ids.size, ids.first] }
    end

    private

    attr_reader :entries, :index

    def keys(effort)
      digits = Evidence::Values.phone_digits(effort.phone)
      {
        email: Evidence::Values.email(effort.email),
        phone: digits && (Evidence::Values.phone(digits) || digits),
      }
    end

    def entry(effort, keys)
      date = event_date(effort)
      email, email_status = contact(keys[:email], :email)
      phone, phone_status = contact(keys[:phone], :phone)
      birthdate, birthdate_status = birthdate(effort.birthdate, date)

      Entry.new(
        effort:, date:, email:, phone:, birthdate:,
        place: Evidence::Values.place(effort.country_code, effort.state_code, effort.city),
        window: effort.age && date && [date.prev_year(effort.age + 1) + 1, date.prev_year(effort.age)],
        statuses: { email: email_status, phone: phone_status, birthdate: birthdate_status },
      )
    end

    # @return [Array(String, String)] the usable key, or nil, and the status
    def contact(key, field)
      return [nil, "missing"] if key.nil?

      placeholder = field == :email ? Evidence::Values.placeholder_email?(key) : Evidence::Values.placeholder_phone?(key)
      return [nil, "placeholder"] if placeholder

      count = field == :email ? index.email_count(key) : index.phone_count(key)
      return [nil, "shared"] if count > ::DuplicatePersonPairQuery::MAX_PEOPLE_SHARING_CONTACT

      [key, "present"]
    end

    def birthdate(value, date)
      return [nil, "missing"] if value.nil?
      return [nil, "placeholder"] if Evidence::Values.placeholder_birthdate?(value, [date].compact)

      [value, "present"]
    end

    def event_date(effort)
      start = effort.event.scheduled_start_time
      time_zone = effort.event.home_time_zone
      start && (time_zone.present? ? start.in_time_zone(time_zone) : start).to_date
    end

    def pair(entry_a, entry_b)
      relations = {
        email: relation(entry_a.email, entry_b.email) { |a, b| Evidence::EmailComparison.relation(a, b) },
        phone: relation(entry_a.phone, entry_b.phone) { |a, b| Evidence::PhoneComparison.relation(a, b) },
        birthdate: relation(entry_a.birthdate, entry_b.birthdate) do |a, b|
          Evidence::BirthdateComparison.relation(a, b)
        end,
      }
      age = age(entry_a.window, entry_b.window)
      same_event = entry_a.effort.event_id == entry_b.effort.event_id
      same_date = !same_event && entry_a.date.present? && entry_a.date == entry_b.date
      gender = entry_a.effort.gender == entry_b.effort.gender ? "same" : "different"

      {
        effort_ids: [entry_a.effort.id, entry_b.effort.id],
        **relations,
        same_name: name(entry_a.effort) == name(entry_b.effort),
        gender:,
        location: entry_a.place && entry_b.place && Evidence::LocationComparison.relation(entry_a.place, entry_b.place),
        age:,
        same_event:,
        same_date:,
        matches: CONTACT_FIELDS.select { |field| MATCHING_RELATIONS.fetch(field).include?(relations[field]) },
        conflicts: conflicts(relations, age, same_event, same_date, gender),
      }
    end

    def relation(key_a, key_b)
      key_a && key_b && yield(key_a, key_b)
    end

    def age(window_a, window_b)
      return { windows_overlap: nil, days_apart: nil } unless window_a && window_b

      days_apart = [(window_b.first - window_a.last).to_i, (window_a.first - window_b.last).to_i, 0].max
      { windows_overlap: days_apart.zero?, days_apart: }
    end

    def conflicts(relations, age, same_event, same_date, gender)
      conflicts = []
      conflicts << "birthdate" if CONFLICTING_BIRTHDATES.include?(relations[:birthdate])
      conflicts << "age" if age[:days_apart].to_i > MAX_DAYS_APART
      conflicts << "same_event" if same_event
      conflicts << "same_date" if same_date
      conflicts << "gender" if gender == "different"
      conflicts
    end

    def name(effort)
      Evidence::Values.name(effort.full_name)
    end
  end
end
