require "rails_helper"

RSpec.describe SimulateReconcileHistoricalFacts do
  subject(:result) { described_class.perform(organization:, per_case: 1) }

  let(:organization) { organizations(:hardrock) }
  let(:candidates) { DuplicatePeople::ReconcileCandidates.new(result.facts.reject(&:placeholder_name?)) }

  def facts_for(kase)
    name = result.runners.fetch(kase).first
    result.facts.select { |fact| fact.full_name == name }
  end

  # A runner's candidates across all their facts, each person at their best, as the reconcile page ranks them
  def ranked(kase)
    facts_for(kase).flat_map { |fact| candidates.best(fact) }
                   .group_by { |candidate| candidate.person.id }
                   .map { |_id, person_candidates| person_candidates.min_by(&:sort_key) }
                   .sort_by(&:sort_key)
  end

  def levels(kase)
    ranked(kase).map(&:level)
  end

  it "adds unreconciled facts, this year's lottery application for every runner, marked as simulated" do
    expect(result.runners.keys).to eq(described_class::FACTS_CASES)
    expect(result.facts).to all(be_unreconciled)
    expect(result.facts.map(&:comments).uniq).to eq([described_class::COMMENTS])
    described_class::FACTS_CASES.each do |kase|
      expect(facts_for(kase).map(&:kind)).to include("lottery_application"), "expected an application for #{kase}"
    end
  end

  it "gives each runner's facts the same personal details, so the page shows one card for each" do
    described_class::FACTS_CASES.excluding(:placeholder).each do |kase|
      expect(facts_for(kase).map(&:personal_info_hash).uniq.size).to eq(1), "expected one card for #{kase}"
    end
  end

  it "builds runners with one sure match" do
    %i[sure_email sure_phone sure_birthdate sure_nickname name_change common_name_one_sure
       several_years].each do |kase|
      expect(ranked(kase).count(&:sure?)).to eq(1), "expected one sure match for #{kase}, got #{levels(kase)}"
    end
  end

  it "builds a runner who is sure only across their facts" do
    this_year = facts_for(:several_years).find { |fact| fact.year == Time.zone.today.year }

    expect(candidates.best(this_year).none?(&:sure?)).to be(true)
    expect(levels(:several_years).first).to eq("sure")
  end

  it "builds runners that leave a likely match for a person to decide" do
    %i[likely_email_typo likely_phone_transposed likely_birthdate_swapped hidden_name_likely].each do |kase|
      expect(levels(kase).first).to eq("likely"), "expected a likely match for #{kase}, got #{levels(kase)}"
    end
  end

  it "builds runners nobody could be, and a placeholder name" do
    expect(levels(:ruled_out)).to include("ruled_out")
    expect(levels(:ruled_out)).to all(eq("ruled_out"))
    expect(levels(:newcomer)).to all(eq("ruled_out"))
    expect(facts_for(:placeholder)).to all(be_placeholder_name)
  end

  it "gives the people past efforts in the organization's events" do
    person = ranked(:sure_email).first.person
    organization_ids = person.efforts.joins(event: :event_group).pluck("event_groups.organization_id")

    expect(organization_ids).to all(eq(organization.id))
  end

  it "refuses to run outside development and test" do
    allow(Rails.env).to receive(:local?).and_return(false)

    expect { described_class.perform(organization:, per_case: 1) }.to raise_error(/only in development or test/)
  end
end
