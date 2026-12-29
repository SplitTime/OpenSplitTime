module DuplicatePeople
  # The people each record in a batch of unreconciled efforts, historical facts or lottery entries might belong to,
  # best first, each with a level saying how far the evidence goes. The pool is everyone the record's name could
  # belong to, by the reconcile page's name rules whatever their contact details, and everyone holding the record's
  # email or phone on any record. Each candidate is compared with the record as the duplicate evidence compares two
  # people, across everything the candidate has given: their person record, efforts, lottery entries, historical facts
  # and claiming account. Like the evidence, it never discloses an email, phone or birthdate.
  #
  # Levels, best first:
  # - sure: a same email, phone or birthdate, a related first name, and nothing that rules them out
  # - likely: a near miss on one of those (a typo, a transposition), a related first name, and nothing that rules
  #   them out
  # - possible: neither, and nothing that rules them out
  # - ruled_out: a birthdate that is no near miss, or ages more than a year apart
  # A different gender keeps a candidate from sure or likely, as it may be someone else as easily as a slip.
  class ReconcileCandidates
    LEVELS = %w[sure likely possible ruled_out].freeze
    MAX_POOL = 200
    MAX_AGE_DAYS_APART = 365
    MAX_PEOPLE_SHARING_CONTACT = ::DuplicatePersonPairQuery::MAX_PEOPLE_SHARING_CONTACT
    NEAR_MISS = {
      email: %w[same_local_part one_or_two_edits],
      phone: %w[digits_transposed one_digit_off],
      birthdate: %w[day_month_swapped digits_transposed one_digit_off],
    }.freeze

    Candidate = Data.define(:person, :level, :email, :phone, :birthdate, :first_name, :same_name, :gender, :age) do
      def comparison
        { email:, phone:, birthdate:, first_name:, same_name:, gender:, age: }
      end

      def sure?
        level == "sure"
      end

      def sort_key
        relations = [email, phone, birthdate]
        [LEVELS.index(level), -relations.count { |relation| relation.in?(%w[same same_after_normalizing]) },
         -NEAR_MISS.values.flatten.intersection(relations).size, same_name ? 0 : 1, age[:days_apart] || Float::INFINITY,
         -person.effort_count.to_i, person.id]
      end
    end

    # @param records [Enumerable<Effort, HistoricalFact, LotteryEntrant>] unreconciled; efforts with their event loaded
    def initialize(records)
      @records = records.to_a
    end

    # @param record [Effort, HistoricalFact, LotteryEntrant] one of the batch
    # @return [Integer] how many people might be this runner
    def count(record)
      pool_ids.fetch(record).size
    end

    # @param record [Effort, HistoricalFact, LotteryEntrant] one of the batch
    # @param limit [Integer, nil] nil for all of them
    # @return [Array<Candidate>] best first
    def best(record, limit = nil)
      ranked = rankings[record] ||= pool_ids.fetch(record).map { |id| candidate(record, people.fetch(id)) }
                                            .sort_by(&:sort_key)
      limit ? ranked.first(limit) : ranked
    end

    # @param record [Effort, HistoricalFact, LotteryEntrant] one of the batch
    # @return [Person, nil] the one sure candidate, when there is exactly one
    def sure_match(record)
      sure = best(record).select(&:sure?)
      sure.one? ? sure.first.person : nil
    end

    # @param record [Effort, HistoricalFact, LotteryEntrant] one of the batch
    # @return [Boolean] whether an organizer may link the record to this person: anyone in the pool, however unlikely,
    #   and anyone the reconcile pages suggest, who with a common name may be beyond the pool's limit
    def include?(record, person_id)
      pool_ids.fetch(record).include?(person_id) || record.possible_matching_people.exists?(id: person_id)
    end

    # @param record [Effort, HistoricalFact, LotteryEntrant] one of the batch
    # @return [Boolean] whether anyone could be this runner: a candidate not ruled out
    def anyone_plausible?(record)
      best(record).any? { |candidate| candidate.level != "ruled_out" }
    end

    private

    attr_reader :records

    def rankings
      @rankings ||= {}
    end

    # @return [Hash{Object => Array<Integer>}] by record
    def pool_ids
      @pool_ids ||= records.index_with do |record|
        (name_pool_ids(record) + contact_holder_ids(record)).uniq
      end
    end

    # The reconcile page's name rules (Matchable#possible_matching_people), without its email filter.
    def name_pool_ids(record)
      age = record.current_age
      pools = [::Person.last_name_matches(record.last_name).first_name_matches(record.first_name),
               ::Person.full_name_matches(record.full_name),
               ::Person.last_name_matches_exact(record.last_name).gender_matches(record.gender).age_matches(age)]
      unless record.male?
        pools << ::Person.female.first_name_matches_exact(record.first_name).state_matches(record.state_code)
                         .age_matches(age)
      end
      pools.flat_map { |people| people.order(:id).limit(MAX_POOL).pluck(:id) }
    end

    # People holding the record's email or phone on any of their records, unless so many do that it is likely a race
    # director's contact.
    def contact_holder_ids(record)
      %i[email phone].flat_map do |field|
        token = contact_tokens.token(field, record[field])
        holders = token && holder_summaries[token]
        next [] if holders.nil? || holders[:holder_count] > MAX_PEOPLE_SHARING_CONTACT

        holders[:held_by].filter_map { |holder| holder[:person_id] }
      end
    end

    def contact_tokens
      @contact_tokens ||= DetailTokens.new(first_name: nil, last_name: nil)
    end

    def holder_summaries
      @holder_summaries ||= begin
        records.each { |record| %i[email phone].each { |field| contact_tokens.token(field, record[field]) } }
        contact_tokens.describe
      end
    end

    def people
      @people ||= ::Person.where(id: pool_ids.values.flatten.uniq).with_age_and_effort_count.index_by(&:id)
    end

    def histories
      @histories ||= Evidence::ContactHistory.load(people.values)
    end

    def record_histories
      @record_histories ||= records.index_with do |record|
        Evidence::ContactHistory.new(record, [], record_ages(record))
      end
    end

    def record_ages(record)
      return [] unless record.is_a?(::Effort) && record.age && record.event&.scheduled_start_time

      [[record.event.scheduled_start_time_local.to_date, record.age]]
    end

    def index
      @index ||= begin
        all = record_histories.values + histories.values
        Evidence::PeopleIndex.new(emails: all.flat_map { |history| history.emails.map(&:key) },
                                  phones: all.flat_map { |history| history.phones.map(&:key) })
      end
    end

    def candidate(record, person)
      record_history = record_histories.fetch(record)
      history = histories.fetch(person.id)
      relations = {
        email: Evidence::EmailComparison.new(record_history, history, index).to_h[:relation],
        phone: Evidence::PhoneComparison.new(record_history, history, index).to_h[:relation],
        birthdate: Evidence::BirthdateComparison.new(record_history, history).to_h[:relation],
      }
      first_name = FirstNames.related?(record.first_name, person.first_name) ? "related" : "unrelated"
      gender = Evidence::GenderComparison.new(record_history, history).to_h[:relation]
      age = Evidence::AgeComparison.new(record_history, history).to_h.slice(:windows_overlap, :days_apart)

      Candidate.new(person:, level: level(relations, first_name, gender, age), **relations, first_name:,
                    same_name: Evidence::Values.name(person.full_name) == Evidence::Values.name(record.full_name),
                    gender:, age:)
    end

    def level(relations, first_name, gender, age)
      return "ruled_out" if ruled_out?(relations[:birthdate], age)
      return "possible" if first_name == "unrelated" || gender == "different"
      return "sure" if same?(relations)
      return "likely" if NEAR_MISS.any? { |field, near| relations[field].in?(near) }

      "possible"
    end

    def ruled_out?(birthdate, age)
      (birthdate && Evidence::BirthdateComparison::NEAR_MISS_RELATIONS.exclude?(birthdate)) ||
        age[:days_apart].to_i > MAX_AGE_DAYS_APART
    end

    def same?(relations)
      relations[:email].in?(Evidence::EmailComparison::SAME_RELATIONS) ||
        relations[:phone].in?(Evidence::PhoneComparison::SAME_RELATIONS) ||
        relations[:birthdate] == "same"
    end
  end
end
