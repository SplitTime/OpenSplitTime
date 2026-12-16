require "rails_helper"

RSpec.describe OstMcp::Serializers::LotteryEntrySerializer do
  it "lists exactly these fields" do
    expect(described_class.call(lottery_entrants(:lottery_entrant_0001))).to eq(
      lottery_name: "Lottery With Tickets And Draws",
      division_name: "Veterans",
      lottery_date: "2020-11-11",
      withdrawn: false,
    )
  end
end
