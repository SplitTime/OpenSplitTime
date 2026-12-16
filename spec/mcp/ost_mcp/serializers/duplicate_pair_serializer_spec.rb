require "rails_helper"

RSpec.describe OstMcp::Serializers::DuplicatePairSerializer do
  it "lists exactly these fields" do
    pair = DuplicatePersonPair.new(id: 7, tier: :strong, status: :pending)
    evidence = { email: { relation: "same" } }

    expect(described_class.call(pair, person_a: { id: 1 }, person_b: { id: 2 }, evidence: evidence)).to eq(
      id: 7,
      tier: "strong",
      status: "pending",
      person_a: { id: 1 },
      person_b: { id: 2 },
      evidence: { email: { relation: "same" } },
    )
  end
end
