module Interactors
  # Gives a person the details of an effort or historical fact being linked to them. Any organizer can enter a runner
  # with someone's name and link it to them, so an existing person's details change only when the record gives the
  # email, phone or birthdate already on the person record. Details on the person's other efforts and facts don't
  # count, since those may have been linked the same way.
  #
  # Even then the email stays as it is, blank or not. An organizer may simply know a runner's birthdate or phone, and
  # the email on a person record is what lets a user claim it (User#authorized_to_claim?).
  class ContributePersonalDetails
    ATTRIBUTES = [:first_name, :last_name, :gender, :birthdate, :email, :phone].freeze

    # @param source [Effort, HistoricalFact]
    # @param person [Person] changed but not saved
    # @param trusted [Boolean] true to skip the check: an admin judged the link, or the person was just made from it
    def self.perform(source, person, attributes: ATTRIBUTES, trusted: false)
      email_allowed = trusted || person.new_record?
      return unless email_allowed || same_detail?(source, person)

      except = email_allowed ? [] : [:email]
      PullAttributes.perform(source, person, attributes - except)
      PullGeoAttributes.perform(source, person)
      RefreshContactAttributes.perform(source, person, except: except)
    end

    # @return [Boolean]
    def self.same_detail?(source, person)
      details(source).zip(details(person)).any? { |given, known| given.present? && given == known }
    end

    # Filler, such as a 555 phone or a January 1 birthdate, is left out because many people share it.
    def self.details(record)
      values = ::DuplicatePeople::Evidence::Values
      email = values.email(record.email)
      digits = values.phone_digits(record.phone)
      birthdate = record.birthdate&.to_date

      [
        (email unless email.nil? || values.placeholder_email?(email)),
        (values.phone(digits) unless digits.nil? || values.placeholder_phone?(digits)),
        (birthdate unless birthdate.nil? || values.placeholder_birthdate?(birthdate, [])),
      ]
    end
    private_class_method :details
  end
end
