require "rails_helper"

RSpec.describe OstMcp::Serializers::EffortHistorySerializer do
  it "lists exactly these fields for a finish, with the overall place" do
    effort = Effort.where(person: people(:rachelle_eichmann), event: events(:hardrock_2015)).ranking_subquery.first

    expect(described_class.call(effort)).to eq(
      id: efforts(:hardrock_2015_rachelle_eichmann).id,
      event_name: "Hardrock 2015",
      event_date: "2015-07-10",
      age: 23,
      location: "Colorado",
      status: "finished",
      overall_place: 13,
    )
  end

  it "gives the location as entered, or none" do
    effort = Effort.new(event: events(:sum_55k), city: "Cheyenne", state_code: "WY", country_code: "US")

    expect(described_class.call(effort)).to include(location: "Cheyenne, WY")
    expect(described_class.call(Effort.new(event: events(:sum_55k)))).to include(location: nil)
  end

  it "gives no place for a drop" do
    effort = Effort.new(event: events(:sum_55k), age: 40, started: true, dropped: true, finished: false)

    expect(described_class.call(effort)).to include(status: "dropped", overall_place: nil)
  end

  it "tells in-progress from not-started efforts" do
    in_progress = Effort.new(event: events(:sum_55k), started: true, dropped: false, finished: false)
    not_started = Effort.new(event: events(:sum_55k), started: false, dropped: false, finished: false)

    expect(described_class.status(in_progress)).to eq("in_progress")
    expect(described_class.status(not_started)).to eq("not_started")
  end
end
