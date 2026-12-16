require "rails_helper"

RSpec.describe DuplicatePeople::DefinitiveMerger do
  subject(:outcomes) { described_class.perform(commit: commit, limit: limit) }

  let(:commit) { false }
  let(:limit) { nil }
  let(:tuan) { people(:tuan_jacobs) }
  let(:carmine) { people(:carmine_adams) }

  def create_pair(first, second, tier: :definitive)
    person_a, person_b = [first, second].sort_by(&:id)
    DuplicatePersonPair.create!(person_a: person_a, person_b: person_b, tier: tier)
  end

  def outcome_for(pair)
    outcomes.find { |outcome| outcome.pair_id == pair.id }
  end

  context "with a clean definitive pair on a dry run" do
    let!(:pair) { create_pair(tuan, carmine) }

    it "reports the merge it would make, keeping the lower id when nothing else decides" do
      survivor, target = [tuan, carmine].sort_by(&:id)

      expect(outcome_for(pair)).to have_attributes(action: "would_merge", survivor: survivor, target: target)
      expect(Person.where(id: [tuan.id, carmine.id]).count).to eq(2)
    end
  end

  context "with a clean definitive pair on a committed run" do
    let(:commit) { true }
    let(:major) { people(:major_green) }
    let!(:pair) { create_pair(tuan, major) }

    before { major.update_columns(birthdate: tuan.birthdate) }

    it "merges the pair" do
      survivor, target = [tuan, major].sort_by(&:id)

      expect(outcome_for(pair)).to have_attributes(action: "merged")
      expect(Person.find_by(id: target.id)).to be_nil
      expect(survivor.reload.efforts.count).to eq(2)
    end
  end

  context "when one person is claimed" do
    let!(:pair) { create_pair(tuan, carmine) }
    let(:claimed) { [tuan, carmine].max_by(&:id) }

    before { claimed.update_columns(user_id: users(:third_user).id) }

    it "keeps the claimed person" do
      expect(outcome_for(pair).survivor).to eq(claimed)
    end
  end

  context "when one person has more efforts" do
    let(:alfreda) { people(:alfreda_cruickshank) }
    let!(:pair) { create_pair(alfreda, carmine) }

    before { alfreda.update_columns(email: nil) }

    it "keeps the person with more efforts" do
      expect(outcome_for(pair).survivor).to eq(carmine)
    end
  end

  context "when both emails are present and differ" do
    let!(:pair) { create_pair(tuan, carmine) }

    before do
      tuan.update_columns(email: "tuan@example.com")
      carmine.update_columns(email: "carmine@example.com")
    end

    it "skips the pair" do
      expect(outcome_for(pair)).to have_attributes(action: "skipped", reason: "different_emails")
    end
  end

  context "when the ages are far apart" do
    let!(:pair) { create_pair(tuan, people(:major_green)) }

    it "skips the pair" do
      expect(outcome_for(pair)).to have_attributes(action: "skipped", reason: "age_gap")
    end
  end

  context "when both people are claimed" do
    let!(:pair) { create_pair(tuan, carmine) }

    before do
      tuan.update_columns(user_id: users(:third_user).id)
      carmine.update_columns(user_id: users(:fourth_user).id)
    end

    it "skips the pair" do
      expect(outcome_for(pair)).to have_attributes(action: "skipped", reason: "both_claimed")
    end
  end

  context "when a person is in two pairs" do
    let(:major) { people(:major_green) }

    before do
      create_pair(tuan, major)
      create_pair(tuan, carmine)
      major.update_columns(birthdate: tuan.birthdate)
    end

    it "merges the first and leaves the second for the next scan" do
      expect(outcomes.map(&:action)).to eq(%w[would_merge skipped])
      expect(outcomes.last.reason).to eq("already_in_this_run")
    end
  end

  context "with a limit" do
    let(:limit) { 1 }

    before do
      create_pair(tuan, carmine)
      create_pair(people(:progress_aid4), people(:bad_finish))
      people(:bad_finish).update_columns(birthdate: people(:progress_aid4).birthdate)
    end

    it "stops merging at the limit" do
      expect(outcomes.map(&:action)).to eq(%w[would_merge skipped])
      expect(outcomes.last.reason).to eq("limit_reached")
    end
  end

  context "with pairs that are not definitive" do
    before { create_pair(tuan, carmine, tier: :strong) }

    it "leaves them alone" do
      expect(outcomes).to be_empty
    end
  end
end
