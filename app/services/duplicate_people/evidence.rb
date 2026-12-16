module DuplicatePeople
  # Evidence on whether the two people in a duplicate pair are one runner, from the emails, phones, birthdates,
  # surnames, places and genders they have given, on their person records, on every effort, lottery entry and
  # historical fact linked to them and on the user account that claimed them, and from their ages at efforts. It never
  # discloses an email, phone or birthdate, or any part of one: only categories, yes-or-no answers, counts, distances
  # and dates of activity.
  class Evidence
    # @param people [Enumerable<Person>] everyone in the pairs to be compared
    def initialize(people)
      @histories = ContactHistory.load(people.to_a)
      candidates = histories.values.flat_map do |history|
        history.emails.reject { |value| Values.placeholder_email?(value.key) }
               .flat_map { |value| EmailComparison.surname_candidates(value.key, history) }
      end
      @index = PeopleIndex.new(
        emails: histories.values.flat_map { |history| history.emails.map(&:key) },
        phones: histories.values.flat_map { |history| history.phones.map(&:key) },
        surname_candidates: candidates,
      )
    end

    # @param person_a [Person]
    # @param person_b [Person]
    # @return [Hash]
    def for(person_a, person_b)
      history_a = histories.fetch(person_a.id)
      history_b = histories.fetch(person_b.id)

      {
        email: EmailComparison.new(history_a, history_b, index).to_h,
        phone: PhoneComparison.new(history_a, history_b, index).to_h,
        birthdate: BirthdateComparison.new(history_a, history_b).to_h,
        age: AgeComparison.new(history_a, history_b).to_h,
        surname: SurnameComparison.new(history_a, history_b).to_h,
        location: LocationComparison.new(history_a, history_b).to_h,
        gender: GenderComparison.new(history_a, history_b).to_h,
      }
    end

    # What a merge may take from a person: the emails and phones they have given that are neither filler nor shared
    # by many people, and the places that give at least a country.
    #
    # @param person [Person]
    # @param field [Symbol] :email, :phone or :location
    # @return [Array<ContactHistory::Value>]
    def usable(person, field)
      history = history(person)
      case field
      when :email then EmailComparison.new(history, history, index).usable(history)
      when :phone then PhoneComparison.new(history, history, index).usable(history)
      when :location then history.places.select { |value| value.key.first }
      else raise ArgumentError, "no usable values for #{field}"
      end
    end

    # @return [ContactHistory]
    def history(person)
      histories.fetch(person.id)
    end

    # The part of the evidence that fits in a list of many pairs: each field's closest relation and whether each
    # person has a usable value, and whether their ages fit.
    #
    # @param evidence [Hash] as #for gives it
    # @return [Hash]
    def self.summary(evidence)
      fields = evidence.slice(:email, :phone, :birthdate).transform_values do |field|
        { relation: field[:relation], person_a: field.dig(:person_a, :status), person_b: field.dig(:person_b, :status) }
      end
      fields.merge(age: evidence[:age].slice(:windows_overlap, :days_apart))
    end

    private

    attr_reader :histories, :index
  end
end
