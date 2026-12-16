require "rails_helper"

RSpec.describe DuplicatePersonPairMatchFlags do
  let(:person_a) { people(:carmine_adams) }
  let(:person_b) { people(:alfreda_cruickshank) }

  def flags
    described_class.new([person_a, person_b]).for(person_a, person_b)
  end

  it "compares emails ignoring case and surrounding spaces" do
    person_a.update_columns(email: "Runner@Example.com")
    person_b.update_columns(email: " runner@example.com ")

    expect(flags.same_email).to be(true)
  end

  it "compares phones by their last ten digits" do
    person_a.update_columns(phone: "+13035551212")
    person_b.update_columns(phone: "3035551212")

    expect(flags.same_phone).to be(true)
  end

  it "reports different values as false" do
    person_a.update_columns(email: "one@example.com", phone: "3035551212", birthdate: "1980-01-01")
    person_b.update_columns(email: "two@example.com", phone: "7205551212", birthdate: "1981-01-01")

    expect(flags).to have_attributes(same_email: false, same_phone: false, same_birthdate: false)
  end

  it "reports nil when either value is missing" do
    person_a.update_columns(email: nil, phone: "12345", birthdate: nil)

    expect(flags).to have_attributes(same_email: nil, same_phone: nil, same_birthdate: nil)
  end

  it "reports nil for an email or phone shared by more people than the scan trusts" do
    shared_email = "director@example.com"
    shared_phone = "3035551212"
    others = Person.where.not(id: [person_a.id, person_b.id]).limit(DuplicatePersonPairQuery::MAX_PEOPLE_SHARING_CONTACT - 1)
    [person_a, person_b, *others].each { |person| person.update_columns(email: shared_email, phone: shared_phone) }

    expect(flags).to have_attributes(same_email: nil, same_phone: nil)
  end

  it "still matches an email or phone shared by as many people as the scan trusts" do
    shared_email = "family@example.com"
    others = Person.where.not(id: [person_a.id, person_b.id]).limit(DuplicatePersonPairQuery::MAX_PEOPLE_SHARING_CONTACT - 2)
    [person_a, person_b, *others].each { |person| person.update_columns(email: shared_email) }

    expect(flags.same_email).to be(true)
  end
end
