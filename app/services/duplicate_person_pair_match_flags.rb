# Whether the two people in a duplicate pair share an email, phone or birthdate,
# without exposing the values. Emails and phones are normalized as
# DuplicatePersonPairQuery normalizes them, and one shared by more than
# DuplicatePersonPairQuery::MAX_PEOPLE_SHARING_CONTACT people counts as unknown,
# as it does in the scan. Each flag is true, false, or nil when either value is
# missing or unknown.
class DuplicatePersonPairMatchFlags
  Flags = Data.define(:same_email, :same_phone, :same_birthdate)

  EMAIL_SQL = "LOWER(TRIM(email))".freeze
  PHONE_SQL = "RIGHT(REGEXP_REPLACE(phone, '[^0-9]+', '', 'g'), 10)".freeze

  # @param people [Enumerable<Person>] everyone in the pairs to be compared
  def initialize(people)
    @people = people
  end

  # @param person_a [Person]
  # @param person_b [Person]
  # @return [Flags]
  def for(person_a, person_b)
    Flags.new(
      same_email: compare(usable_email(person_a), usable_email(person_b)),
      same_phone: compare(usable_phone(person_a), usable_phone(person_b)),
      same_birthdate: compare(person_a.birthdate, person_b.birthdate),
    )
  end

  private

  attr_reader :people

  def compare(value_a, value_b)
    value_a == value_b unless value_a.nil? || value_b.nil?
  end

  def usable_email(person)
    email = self.class.email(person)
    email unless widely_shared_emails.include?(email)
  end

  def usable_phone(person)
    phone = self.class.phone(person)
    phone unless widely_shared_phones.include?(phone)
  end

  def widely_shared_emails
    @widely_shared_emails ||= widely_shared(EMAIL_SQL, people.filter_map { |person| self.class.email(person) })
  end

  def widely_shared_phones
    @widely_shared_phones ||= widely_shared(PHONE_SQL, people.filter_map { |person| self.class.phone(person) })
  end

  def widely_shared(sql, values)
    return [] if values.empty?

    Person.where("#{sql} IN (?)", values.uniq)
          .group(Arel.sql(sql))
          .having("COUNT(*) > ?", DuplicatePersonPairQuery::MAX_PEOPLE_SHARING_CONTACT)
          .pluck(Arel.sql(sql))
  end

  class << self
    # @return [String, nil]
    def email(person)
      person.email.to_s.strip.downcase.presence
    end

    # @return [String, nil] the last ten digits, or nil when there are fewer than ten
    def phone(person)
      digits = person.phone.to_s.gsub(/\D/, "")
      digits.last(10) if digits.length >= 10
    end
  end
end
