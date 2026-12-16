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

    it "records the evidence as it stood, without any email, phone or birthdate" do
      person_a.update!(email: "trailfan.runs@mountainmail.net", phone: "3034718206", birthdate: "1984-06-17")
      person_b.update!(email: "trailfan.runs@mountainmail.net", phone: "7208835913", birthdate: "1984-06-17")

      pair.dismiss!(admin)
      evidence = pair.reload.evidence_at_review

      expect(evidence.keys).to contain_exactly("email", "phone", "birthdate", "age", "surname", "location", "gender")
      expect(evidence.dig("email", "relation")).to eq("same")
      expect(evidence.dig("birthdate", "relation")).to eq("same")
      expect(evidence.to_json).not_to include("trailfan", "mountainmail", "4718206", "8835913", "1984")
    end

    it "writes a version naming the reviewer", :versioning do
      pair.dismiss!(admin)

      version = pair.versions.last
      expect(version.whodunnit).to eq(admin.id.to_s)
      expect(version.changeset["status"]).to eq(["pending", "dismissed"])
      expect(version.changeset["evidence_at_review"].last).to be_present
    end
  end

  describe ".between" do
    let!(:pair) { described_class.create!(person_a: person_a, person_b: person_b, tier: :strong) }

    it "finds the pair whichever order the people are given in" do
      expect(described_class.between(person_b, person_a)).to eq(pair)
      expect(described_class.between(person_a, person_b)).to eq(pair)
    end
  end
end
