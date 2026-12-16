require "rails_helper"

RSpec.describe OstMcp::Serializers::PersonSummarySerializer do
  let(:admin) { users(:admin_user) }
  let(:rachelle) { Person.with_age_and_effort_count.find(people(:rachelle_eichmann).id) }

  it "lists exactly these fields" do
    travel_to(Time.zone.local(2026, 12, 15)) do
      expect(described_class.call(rachelle, admin)).to eq(
        id: rachelle.id,
        name: "Rachelle Eichmann",
        gender: "female",
        age: 34,
        location: rachelle.flexible_geolocation,
        effort_count: 2,
        claimed: false,
      )
    end
  end

  it "reports a claimed person without saying who claimed them" do
    rachelle.user_id = users(:third_user).id

    expect(described_class.call(rachelle, admin)).to include(claimed: true)
  end
end
