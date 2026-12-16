module DuplicatePeople
  # What merging one person record into another will do, worked out before anything changes, so a merge can be
  # previewed and then carried out exactly as previewed: which value each personal field keeps and why, what moves to
  # the survivor, and anything that stops the merge.
  #
  # Each field keeps the survivor's value, or fills a blank from the other record, except email, phone and location,
  # which take the most recently used value either person has given on any record. A value on a person record is
  # taken as current at that person's latest activity, but loses a tie to a value actually used then. A claimed
  # survivor's details never change except to fill a blank, since its user manages them; a claimed other record's
  # email, phone and location replace an unclaimed survivor's. keep overrides any of this, field by field.
  class MergePlan
    FIELDS = %i[first_name last_name gender birthdate email phone location].freeze
    LATEST_WINS = %i[email phone location].freeze
    LOCATION_ATTRIBUTES = %i[city state_code country_code].freeze
    SOURCES = %i[survivor other].freeze

    # source: whose value the field keeps; reason: kept, filled_blank, more_recent, from_claimed or override;
    # last_used: the activity date that decided it, if one did. value is the value itself: never disclose an email,
    # phone or birthdate.
    Choice = Data.define(:source, :reason, :last_used, :value)

    # The claimed record survives, then the one with more efforts, then the lower id.
    #
    # @param person_a [Person]
    # @param person_b [Person]
    # @return [Array(Person, Person, Symbol)] the survivor, the other record, and why: claimed, more_efforts or
    #   lower_id
    def self.default_survivor(person_a, person_b)
      survivor, other = [person_a, person_b].sort_by do |person|
        [person.user_id ? 0 : 1, -effort_count(person), person.id]
      end
      reason = if survivor.user_id && other.user_id.nil? then :claimed
               elsif effort_count(survivor) > effort_count(other) then :more_efforts
               else :lower_id
               end
      [survivor, other, reason]
    end

    def self.effort_count(person)
      person.has_attribute?(:effort_count) ? person[:effort_count] : person.efforts.size
    end

    attr_reader :survivor, :other, :keep

    # @param survivor [Person]
    # @param other [Person] merged into the survivor and deleted
    # @param keep [Hash{Symbol => Symbol}] fields to take from :survivor or :other regardless of the defaults
    def initialize(survivor, other, keep: {})
      @survivor = survivor
      @other = other
      @keep = keep.to_h { |field, source| [field.to_sym, source.to_sym] }
    end

    # @return [Hash{Symbol => Choice}] by field
    def choices
      @choices ||= FIELDS.index_with { |field| choose(field) }
    end

    # @return [Array<String>] why the merge can't go ahead; empty when it can
    def errors
      @errors ||= [*claim_errors, *keep_errors, *shared_event_errors]
    end

    def both_claimed?
      survivor.user_id.present? && other.user_id.present?
    end

    def takes_claim?
      survivor.user_id.nil? && other.user_id.present?
    end

    # @return [Array<HistoricalFact>] the other record's facts that would duplicate one the survivor already has
    #   of a kind a person may hold only once (or once a year); these are deleted rather than moved
    def duplicate_facts
      @duplicate_facts ||= begin
        kinds = ::HistoricalFact::UNIQUE_PER_PERSON_KINDS + ::HistoricalFact::UNIQUE_PER_PERSON_YEAR_KINDS
        survivor_keys = survivor.historical_facts.where(kind: kinds).to_set { |fact| fact_key(fact) }
        other.historical_facts.where(kind: kinds).select { |fact| fact_key(fact).in?(survivor_keys) }
      end
    end

    # @return [Hash] how much of the other record moves to the survivor
    def moves
      {
        efforts: other.efforts.count,
        historical_facts: other.historical_facts.count - duplicate_facts.size,
        duplicate_historical_facts_dropped: duplicate_facts.size,
        lottery_entries: other.lottery_entrants.count,
        claim: takes_claim?,
      }
    end

    # Gives the survivor every field's chosen value, and the other record's photo if it has none. Saves nothing.
    def apply!
      choices.each do |field, choice|
        next if choice.reason == :kept

        if field == :location
          survivor.assign_attributes(**choice.value, state_name: nil, country_name: nil)
        else
          survivor[field] = choice.value
        end
      end
      ::Interactors::PullAttributes.perform(other, survivor, [:photo])
    end

    private

    def evidence
      @evidence ||= Evidence.new([survivor, other])
    end

    def choose(field)
      if keep.key?(field)
        Choice.new(source: keep[field], reason: :override, last_used: nil, value: value(person_for(keep[field]), field))
      elsif LATEST_WINS.include?(field) && survivor.user_id.nil?
        other.user_id && present?(other, field) ? from_claimed(field) : most_recent(field)
      else
        kept_or_filled(field)
      end
    end

    def from_claimed(field)
      Choice.new(source: :other, reason: :from_claimed, last_used: nil, value: value(other, field))
    end

    def most_recent(field)
      candidates = [survivor, other].flat_map do |person|
        evidence.usable(person, field).map { |candidate| [person, candidate, effective_date(person, candidate)] }
      end
      person, candidate, date = candidates.select(&:last).max_by do |person, candidate, date|
        [date, candidate.last_used == date ? 1 : 0, person == survivor ? 1 : 0]
      end
      return kept_or_filled(field) unless candidate

      if candidate.key == evidence.usable(survivor, field).find(&:on_person_record?)&.key
        Choice.new(source: :survivor, reason: :kept, last_used: date, value: value(survivor, field))
      else
        source = person == survivor ? :survivor : :other
        Choice.new(source: source, reason: :more_recent, last_used: date, value: given(field, candidate.latest))
      end
    end

    # A person record's value is as current as that person's latest activity.
    def effective_date(person, candidate)
      inferred = evidence.history(person).latest_activity if candidate.on_person_record?
      [candidate.last_used, inferred].compact.max
    end

    def kept_or_filled(field)
      return kept_or_filled_location if field == :location

      if survivor[field].blank? && other[field].present?
        Choice.new(source: :other, reason: :filled_blank, last_used: nil, value: other[field])
      else
        Choice.new(source: :survivor, reason: :kept, last_used: nil, value: survivor[field])
      end
    end

    # Filled the way Interactors::PullGeoAttributes fills a location: part by part, where the parts agree.
    def kept_or_filled_location
      original = value(survivor, :location)
      scratch = ::Person.new(original)
      ::Interactors::PullGeoAttributes.perform(other, scratch)
      filled = value(scratch, :location)
      return Choice.new(source: :survivor, reason: :kept, last_used: nil, value: original) if filled == original

      Choice.new(source: :other, reason: :filled_blank, last_used: nil, value: filled)
    end

    def value(person, field)
      field == :location ? person.slice(*LOCATION_ATTRIBUTES).symbolize_keys : person[field]
    end

    # The value as the record gave it.
    def given(field, record)
      field == :location ? record.to_h.slice(*LOCATION_ATTRIBUTES) : record.public_send(field)
    end

    def present?(person, field)
      field == :location ? person.country_code.present? : person[field].present?
    end

    def person_for(source)
      source == :other ? other : survivor
    end

    def claim_errors
      return [] unless both_claimed?

      ["#{survivor.full_name} and #{other.full_name} are claimed by different users and can't be merged."]
    end

    def keep_errors
      keep.filter_map do |field, source|
        if FIELDS.exclude?(field) then "#{field} isn't a field a merge can keep."
        elsif SOURCES.exclude?(source) then "Keep #{field} from survivor or other, not #{source}."
        elsif source == :other && survivor.user_id
          "#{survivor.full_name} is claimed by a user, who manages its details, so its #{label(field)} can't be " \
            "replaced."
        elsif source == :other && !present?(other, field)
          "The other record has no #{label(field)} to keep."
        end
      end
    end

    def shared_event_errors
      ::Event.where(id: survivor.efforts.select(:event_id)).where(id: other.efforts.select(:event_id)).map do |event|
        "Both people have an effort in #{event.name}, and one runner can't enter an event twice."
      end
    end

    def label(field)
      field.to_s.humanize(capitalize: false)
    end

    def fact_key(fact)
      year = fact.kind.in?(::HistoricalFact::UNIQUE_PER_PERSON_YEAR_KINDS) ? fact.year : nil
      [fact.organization_id, fact.kind, year]
    end
  end
end
