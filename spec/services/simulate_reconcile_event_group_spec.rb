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
