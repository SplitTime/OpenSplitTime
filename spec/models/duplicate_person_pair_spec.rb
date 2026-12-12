require "rails_helper"

RSpec.describe DuplicatePersonPair do
  let(:lower_person) { people(:carmine_adams) }
  let(:higher_person) { people(:alfreda_cruickshank) }
  let(:person_a) { [lower_person, higher_person].min_by(&:id) }
  let(:person_b) { [lower_person, higher_person].max_by(&:id) }

  describe "validations" do
    it "is valid when person_a has the lower id" do
      pair = described_class.new(person_a: person_a, person_b: person_b, tier: :possible)
      expect(pair).to be_valid
    end

    it "is invalid when person_a has the higher id" do
      pair = described_class.new(person_a: person_b, person_b: person_a, tier: :possible)
      expect(pair).not_to be_valid
      expect(pair.errors[:person_b]).to include("must have a higher id than person_a")
    end

    it "is invalid without a tier" do
      pair = described_class.new(person_a: person_a, person_b: person_b)
      expect(pair).not_to be_valid
    end
  end

  describe "#dismiss!" do
    let(:pair) { described_class.create!(person_a: person_a, person_b: person_b, tier: :strong) }
    let(:admin) { users(:admin_user) }

    it "marks the pair dismissed and records who dismissed it and when" do
      freeze_time do
        pair.dismiss!(admin)
        expect(pair.reload).to have_attributes(status: "dismissed", reviewed_by: admin, reviewed_at: Time.current)
      end
    end
  end
end
