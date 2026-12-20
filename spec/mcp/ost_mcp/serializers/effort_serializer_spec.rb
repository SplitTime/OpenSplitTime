require "rails_helper"

RSpec.describe OstMcp::Serializers::EffortSerializer do
  let(:admin) { users(:admin_user) }
  let(:other_user) { users(:third_user) }
  let(:rachelle) { people(:rachelle_eichmann) }
  let(:finish) { Effort.where(person: rachelle, event: events(:hardrock_2015)).ranking_subquery.first }

  it "lists exactly these fields for a finish, with no contact values" do
    finish.update_columns(email: "rachelle.runs@trailmail.net", phone: nil, birthdate: "1992-01-11")

    expect(described_class.call(finish, admin)).to eq(
      id: finish.id,
      event_id: events(:hardrock_2015).id,
      bib_number: finish.bib_number,
      name: "Rachelle Eichmann",
      gender: "female",
      age: 23,
      location: "Colorado",
      status: "finished",
      overall_place: 13,
      checked_in: finish.checked_in?,
      person_id: rachelle.id,
      created_on: finish.created_at.to_date.iso8601,
      contact_given: %w[email birthdate],
    )
  end

  it "hides the age and name from a user who can't edit the effort, when the runner asks" do
    rachelle.update_columns(hide_age: true, obscure_name: true)

    expect(described_class.call(finish, other_user)).to include(age: nil, name: "R. E.")
    expect(described_class.call(finish, admin)).to include(age: 23, name: "Rachelle Eichmann")
  end

  it "gives the location as entered, or none" do
    effort = Effort.new(event: events(:sum_55k), city: "Cheyenne", state_code: "WY", country_code: "US")

    expect(described_class.location(effort)).to eq("Cheyenne, WY")
    expect(described_class.location(Effort.new(event: events(:sum_55k)))).to be_nil
  end

  it "gives no place for a drop" do
    effort = Effort.new(event: events(:sum_55k), age: 40, started: true, dropped: true, finished: false)

    expect(described_class.status(effort)).to eq("dropped")
    expect(described_class.overall_place(effort)).to be_nil
  end

  it "tells in-progress from not-started efforts" do
    in_progress = Effort.new(event: events(:sum_55k), started: true, dropped: false, finished: false)
    not_started = Effort.new(event: events(:sum_55k), started: false, dropped: false, finished: false)

    expect(described_class.status(in_progress)).to eq("in_progress")
    expect(described_class.status(not_started)).to eq("not_started")
  end
end
