require "rails_helper"

RSpec.describe OstMcp::Serializers::EffortHistorySerializer do
  it "lists exactly these fields for a finish, with the overall place" do
    effort = Effort.where(person: people(:rachelle_eichmann), event: events(:hardrock_2015)).ranking_subquery.first

    expect(described_class.call(effort, users(:admin_user))).to eq(
      id: efforts(:hardrock_2015_rachelle_eichmann).id,
      event_name: "Hardrock 2015",
      event_date: "2015-07-10",
      age: 23,
      location: "Colorado",
      status: "finished",
      overall_place: 13,
    )
  end
end
