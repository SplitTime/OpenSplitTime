require "rails_helper"

RSpec.describe SimulateReconcileEventGroup do
  subject(:result) { described_class.perform(source_event_group: source, per_case: 1) }

  let(:source) { event_groups(:sum) }
  let(:efforts) { result.new_event_group.efforts.includes(:event).index_by(&:full_name) }
  let(:candidates) { DuplicatePeople::ReconcileCandidates.new(efforts.values) }

  def effort_for(kase)
    efforts.fetch(result.entrants.fetch(kase).first)
  end

  def levels(kase)
    candidates.best(effort_for(kase)).map(&:level)
  end

  it "stages one unreconciled effort per case in a new concealed event group" do
    expect(result.new_event_group).to be_concealed
    expect(result.new_event_group.id).not_to eq(source.id)
    expect(result.new_event_group.unreconciled_efforts.count).to eq(described_class::CASES.size)
  end

  it "names a second simulation of the same event group apart from the first" do
    first = described_class.perform(source_event_group: source, per_case: 1).new_event_group
    expect(result.new_event_group.name).to eq("#{first.name} 2")
  end

  it "builds entrants that Auto Reconcile links to one sure match" do
    %i[sure_email sure_phone sure_birthdate sure_nickname name_change common_name_one_sure].each do |kase|
      expect(candidates.sure_match(effort_for(kase))).to be_present, "expected a sure match for #{kase}"
    end
  end

  it "builds entrants that leave a likely match for a person to decide" do
    %i[likely_email_typo likely_phone_transposed likely_birthdate_swapped].each do |kase|
      expect(levels(kase).first).to eq("likely"), "expected a likely match for #{kase}, got #{levels(kase)}"
    end
  end

  it "builds entrants that leave only possible matches" do
    expect(levels(:possible_same_name).first).to eq("possible")
    expect(levels(:family_email).first).to eq("possible")
    expect(levels(:common_name_unknown).first(2)).to eq(%w[possible possible])
  end

  it "gives the people past efforts in earlier event groups" do
    people = candidates.best(effort_for(:sure_email)).map(&:person)

    expect(people.first.efforts.count).to be_between(1, 3)
    expect(people.first.efforts.map { |effort| effort.event.event_group_id }).not_to include(result.new_event_group.id)
  end

  it "gives nobody a past effort from when they were a small child" do
    allow(FFaker::Time).to receive(:between).and_return(Date.new(1998, 6, 15))
    existing_ids = Effort.ids
    result
    past_efforts = Effort.where.not(id: existing_ids).where.not(person_id: nil)

    expect(past_efforts).to be_present
    expect(past_efforts.pluck(:age)).to all(be >= 10)
  end

  it "gives nobody a birthdate or phone that the matching treats as filler" do
    allow(FFaker::Time).to receive(:between).and_return(Date.new(1980, 1, 1))
    values = DuplicatePeople::Evidence::Values

    expect(efforts.values.filter_map(&:birthdate)).to be_present
    expect(efforts.values.filter_map(&:birthdate)).to all(satisfy { |date| !values.placeholder_birthdate?(date, []) })
    expect(efforts.values.filter_map(&:phone)).to all(satisfy { |phone| !values.placeholder_phone?(phone) })
  end

  it "gives every entrant a different name" do
    allow(FFaker::Name).to receive_messages(first_name_male: "Quillon", first_name_female: "Quillon")

    expect(efforts.size).to eq(described_class::CASES.size)
  end

  it "builds people who hide their names, shown by initials unless the entrant gives the name" do
    nickname = effort_for(:hidden_name_nickname)
    hidden = candidates.sure_match(nickname)
    expect(hidden).to be_obscure_name
    expect(hidden.display_full_name_as_match_for(nickname, users(:third_user)))
      .to eq("#{hidden.first_name[0]}. #{hidden.last_name[0]}.")

    likely = effort_for(:hidden_name_likely)
    expect(levels(:hidden_name_likely).first).to eq("likely")
    expect(candidates.best(likely).first.person.display_full_name_as_match_for(likely, users(:third_user)))
      .to eq(likely.full_name)
  end

  it "builds entrants nobody could be" do
    expect(levels(:ruled_out)).to include("ruled_out")
    expect(candidates.anyone_plausible?(effort_for(:ruled_out))).to be(false)
    expect(candidates.anyone_plausible?(effort_for(:newcomer))).to be(false)
    expect(effort_for(:placeholder)).to be_placeholder_name
  end

  it "refuses to run outside development and test" do
    allow(Rails.env).to receive(:local?).and_return(false)

    expect { result }.to raise_error(/only in development or test/)
    expect(EventGroup.where("name LIKE ?", "%Reconcile Simulation%")).to be_empty
  end
end
