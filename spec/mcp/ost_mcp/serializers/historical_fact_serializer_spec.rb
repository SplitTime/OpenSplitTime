require "rails_helper"

RSpec.describe OstMcp::Serializers::HistoricalFactSerializer do
  it "lists exactly these fields" do
    expect(described_class.call(historical_facts(:historical_fact_0002))).to eq(
      organization_name: "Hardrock",
      kind: "finished",
      year: 2015,
      quantity: nil,
    )
  end

  it "leaves out an emergency contact's comments" do
    expect(described_class.call(historical_facts(:historical_fact_0007)).values)
      .not_to include(a_string_including("Sarai Klein"))
  end
end
