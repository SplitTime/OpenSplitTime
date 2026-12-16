require "rails_helper"

RSpec.describe OstMcp::Serializers::PersonSummarySerializer do
  let(:admin) { users(:admin_user) }
  let(:scope) { Person.with_age_and_effort_count.with_historical_fact_and_lottery_entrant_counts }
  let(:rachelle) { scope.find(people(:rachelle_eichmann).id) }

  it "lists exactly these fields" do
    travel_to(Time.zone.local(2026, 12, 15)) do
      expect(described_class.call(rachelle, admin)).to eq(
        id: rachelle.id,
        name: "Rachelle Eichmann",
        gender: "female",
        age: 34,
        location: rachelle.flexible_geolocation,
        effort_count: 2,
        historical_fact_count: 13,
        lottery_entrant_count: 0,
        claimed: false,
      )
    end
  end

  it "counts historical facts and lottery entries" do
    lottery_entrants(:lottery_entrant_0001).update!(person: people(:carmine_adams))
    carmine = scope.find(people(:carmine_adams).id)

    expect(described_class.call(carmine, admin)).to include(historical_fact_count: 10, lottery_entrant_count: 1)
  end

  it "reports a claimed person without saying who claimed them" do
    rachelle.user_id = users(:third_user).id

    expect(described_class.call(rachelle, admin)).to include(claimed: true)
  end
end
