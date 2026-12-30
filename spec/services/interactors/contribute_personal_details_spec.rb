require "rails_helper"

RSpec.describe Interactors::ContributePersonalDetails do
  subject(:contribute) { described_class.perform(effort, person) }

  let(:person) do
    create(:person, birthdate: "1980-05-17", email: "old@trailmail.net", phone: "3034180001", city: "Ouray",
                    state_code: "CO", country_code: "US")
  end
  let(:effort) do
    build(:effort, event: events(:rufa_2016), birthdate: nil, email: "new@trailmail.net", phone: "7204182296",
                   city: "Moab", state_code: "UT", country_code: "US")
  end

  it "leaves the person alone when the record shares none of their details" do
    contribute

    expect(person).not_to be_changed
  end

  it "updates the person, except the email, when the birthdate is theirs" do
    effort.birthdate = "1980-05-17"
    contribute

    expect(person).to have_attributes(email: "old@trailmail.net", phone: "7204182296", city: "Moab")
  end

  it "updates the person when the email is theirs, whatever its case" do
    effort.email = "OLD@trailmail.net"
    contribute

    expect(person).to have_attributes(phone: "7204182296", city: "Moab")
  end

  it "updates the person, except the email, when the phone is theirs" do
    effort.phone = "+13034180001"
    contribute

    expect(person).to have_attributes(email: "old@trailmail.net", city: "Moab")
  end

  it "leaves a blank email blank when the birthdate is theirs, and fills in the rest" do
    person.update_columns(email: nil, phone: nil)
    effort.birthdate = "1980-05-17"
    contribute

    expect(person).to have_attributes(email: nil, phone: "7204182296")
  end

  it "takes no account of filler that many people share" do
    person.update_columns(birthdate: "1980-01-01", email: "none@none.com", phone: "3035550100")
    effort.assign_attributes(birthdate: "1980-01-01", email: "none@none.com", phone: "3035550100")
    contribute

    expect(person).not_to be_changed
  end

  it "takes no account of details that only the person's other efforts give" do
    create(:effort, event: events(:rufa_2017_24h), person: person, email: "new@trailmail.net")
    contribute

    expect(person).not_to be_changed
  end

  it "fills in a new person" do
    person = Person.new
    described_class.perform(effort, person)

    expect(person).to have_attributes(email: "new@trailmail.net", phone: "7204182296", city: "Moab")
  end

  it "skips the check for a trusted link" do
    described_class.perform(effort, person, trusted: true)

    expect(person).to have_attributes(email: "new@trailmail.net", phone: "7204182296", city: "Moab")
  end
end
