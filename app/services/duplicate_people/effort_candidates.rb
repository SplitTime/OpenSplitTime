module DuplicatePeople
  # The people an unreconciled effort might belong to, best first. The pool is the reconcile page's own
  # (Matchable#possible_matching_people), plus people with the same name whatever their email or phone: the page
  # leaves out anyone whose email differs from the effort's, which drops a runner who has since changed email. This
  # ranks the pool by the email, phone and birthdate the effort and each person record give, compared as the duplicate
  # evidence compares them, then by exact name and by how far apart their current ages are. Like the evidence, it
  # never discloses a value: each comparison is same, different or unknown.
  class EffortCandidates
    MAX_POOL = 200
    FIELDS = %i[email phone birthdate].freeze

    Candidate = Data.define(:person, :email, :phone, :birthdate, :same_name, :age_gap) do
      def comparison
        { email:, phone:, birthdate:, same_name:, age_gap: }
      end

      def sort_key
        relations = [email, phone, birthdate]
        [-relations.count("same"), relations.count("different"), same_name ? 0 : 1, age_gap || Float::INFINITY,
         -person.effort_count.to_i, person.id]
      end
    end

    # @param effort [Effort] with its event loaded
    def initialize(effort)
      @effort = effort
    end

    # @return [Integer] how many people the reconcile page would suggest
    def count
      @count ||= pool_ids.size
    end

    # @param limit [Integer]
    # @return [Array<Candidate>] best first
    def best(limit)
      people = ::Person.where(id: pool_ids).with_age_and_effort_count
      people.map { |person| candidate(person) }.sort_by(&:sort_key).first(limit)
    end

    private

    attr_reader :effort

    def pool_ids
      @pool_ids ||= [
        effort.possible_matching_people,
        effort.people_with_same_name.or(effort.people_same_full_name),
      ].flat_map { |people| people.order(:id).limit(MAX_POOL).pluck(:id) }.uniq
    end

    def candidate(person)
      Candidate.new(
        person:,
        **FIELDS.index_with { |field| relation(key(field, effort[field]), key(field, person[field])) },
        same_name: Evidence::Values.name(person.full_name) == Evidence::Values.name(effort.full_name),
        age_gap: age_gap(person),
      )
    end

    def relation(effort_key, person_key)
      return "unknown" if effort_key.nil? || person_key.nil?

      effort_key == person_key ? "same" : "different"
    end

    # The value as the evidence compares it, or nil when it is missing or filler.
    def key(field, raw)
      return if raw.blank?

      case field
      when :email
        email = Evidence::Values.email(raw)
        Evidence::Values.canonical_email(email) unless Evidence::Values.placeholder_email?(email)
      when :phone
        digits = Evidence::Values.phone_digits(raw)
        Evidence::Values.phone(digits) unless digits.nil? || Evidence::Values.placeholder_phone?(digits)
      when :birthdate
        raw unless Evidence::Values.placeholder_birthdate?(raw, [])
      end
    end

    # @return [Integer, nil] years between the person's current age and the age the effort implies today
    def age_gap(person)
      effort_age = effort_current_age
      (person.current_age - effort_age).abs if effort_age && person.current_age
    end

    def effort_current_age
      return @effort_current_age if defined?(@effort_current_age)

      start = effort.event&.scheduled_start_time
      @effort_current_age = (effort.age + ((Time.current - start) / 1.year)).round if effort.age && start
    end
  end
end
