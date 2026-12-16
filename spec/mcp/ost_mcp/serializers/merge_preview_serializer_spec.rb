require "rails_helper"

RSpec.describe OstMcp::Serializers::MergePreviewSerializer do
  let(:admin) { users(:admin_user) }
  let(:carmine) { people(:carmine_adams) }
  let(:alfreda) { people(:alfreda_cruickshank) }
  let(:plan) { DuplicatePeople::MergePlan.new(carmine, alfreda) }

  # Carmine's only dated activity is his 2015 Hardrock effort, on 2015-07-10.
  before do
    carmine.historical_facts.delete_all
    carmine.update_columns(email: "carmine.adams@gmail.com", phone: nil, birthdate: "1996-07-11", user_id: nil,
                           city: "Boulder", state_code: "CO", country_code: "US")
    alfreda.update_columns(email: nil, phone: nil, birthdate: nil, user_id: nil, city: nil, state_code: nil,
                           country_code: nil)
    [carmine, alfreda].each do |person|
      blank = { email: nil, phone: nil, birthdate: nil, city: nil, state_code: nil, country_code: nil }
      person.efforts.update_all(blank)
      person.historical_facts.update_all(blank)
      person.lottery_entrants.update_all(blank)
    end
  end

  def serialize
    described_class.call(plan, survivor_summary: { id: carmine.id }, other_summary: { id: alfreda.id },
                               survivor_reason: :more_efforts, user: admin)
  end

  it "lists exactly these fields, showing names, gender and location and describing the rest" do
    expect(serialize).to eq(
      survivor: { id: carmine.id, kept_because: "more_efforts" },
      other: { id: alfreda.id },
      fields: {
        first_name: { from: "survivor", reason: "kept", last_used: nil, value: "Carmine" },
        last_name: { from: "survivor", reason: "kept", last_used: nil, value: "Adams" },
        gender: { from: "survivor", reason: "kept", last_used: nil, value: "male" },
        birthdate: { from: "survivor", reason: "kept", last_used: nil, present: true },
        email: { from: "survivor", reason: "kept", last_used: Date.new(2015, 7, 10), present: true },
        phone: { from: "survivor", reason: "kept", last_used: nil, present: false },
        location: { from: "survivor", reason: "kept", last_used: Date.new(2015, 7, 10), value: "Boulder, CO" },
      },
      moves: plan.moves,
      refusals: [],
    )
  end

  it "shows an obscured person's name as initials" do
    alfreda.update_columns(obscure_name: true)
    plan = DuplicatePeople::MergePlan.new(carmine, alfreda, keep: { first_name: :other, last_name: :other })
    fields = described_class.call(plan, survivor_summary: {}, other_summary: {}, survivor_reason: :chosen,
                                        user: users(:third_user))[:fields]

    expect(fields[:first_name][:value]).to eq("A.")
    expect(fields[:last_name][:value]).to eq("C.")
  end
end
