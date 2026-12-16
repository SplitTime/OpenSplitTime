require "rails_helper"

RSpec.describe OstMcp::Serializers::DuplicatePairSerializer do
  it "lists exactly these fields" do
    pair = DuplicatePersonPair.new(id: 7, tier: :strong, status: :pending)
    flags = DuplicatePersonPairMatchFlags::Flags.new(same_email: true, same_phone: nil, same_birthdate: false)

    expect(described_class.call(pair, person_a: { id: 1 }, person_b: { id: 2 }, flags: flags)).to eq(
      id: 7,
      tier: "strong",
      status: "pending",
      person_a: { id: 1 },
      person_b: { id: 2 },
      same_email: true,
      same_phone: nil,
      same_birthdate: false,
    )
  end
end
