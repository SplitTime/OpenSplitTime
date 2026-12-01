require "rails_helper"

RSpec.describe HistoricalFact, type: :model do
  it_behaves_like "matchable"
  it_behaves_like "state_country_syncable"

  it { is_expected.to capitalize_attribute(:first_name) }
  it { is_expected.to capitalize_attribute(:last_name) }
  it { is_expected.to capitalize_attribute(:city) }
  it { is_expected.to strip_attribute(:first_name).collapse_spaces }
  it { is_expected.to strip_attribute(:last_name).collapse_spaces }
  it { is_expected.to strip_attribute(:address).collapse_spaces }
  it { is_expected.to strip_attribute(:city).collapse_spaces }
  it { is_expected.to strip_attribute(:state_code).collapse_spaces }
  it { is_expected.to strip_attribute(:country_code).collapse_spaces }
  it { is_expected.to strip_attribute(:comments).collapse_spaces }

  it "ensures enum values are unique" do
    values = described_class.kinds.values
    duplicates = values.select { |value| values.count(value) > 1 }.uniq

    expect(duplicates).to be_empty, "Duplicate values found in `kind` enum: #{duplicates}"
  end

  describe "phone" do
    subject { historical_facts(:historical_fact_0001) }

    it "strips formatting characters, including pipes" do
      subject.phone = "(303) 555-1212|"
      subject.validate

      expect(subject.phone).to eq("3035551212")
    end

    it "rejects invalid phone numbers" do
      %w[818031+11 0+0 +++123].each do |phone|
        subject.phone = phone
        subject.validate

        expect(subject.errors[:phone]).to include("is invalid")
      end
    end

    it "accepts valid phone numbers" do
      %w[3035551212 +13035551212 ++442345678].each do |phone|
        subject.phone = phone
        subject.validate

        expect(subject.errors[:phone]).to be_empty
      end
    end
  end

  describe "callbacks" do
    subject { build(:historical_fact) }

    it "creates a personal_info_hash when a new record is created" do
      expect(subject.personal_info_hash).to be_nil
      subject.save!
      expect(subject.personal_info_hash).not_to be_nil
    end

    it "updates the personal_info_hash when an existing record is updated" do
      subject.save!
      subject.first_name = "#{subject.first_name}(updated)"
      expect { subject.save! }.to(change(subject, :personal_info_hash))
    end
  end

  describe "scopes" do
    describe ".by_kind" do
      subject { described_class.by_kind(kinds) }

      let(:kinds) { [] }

      context "when kinds is an empty array" do
        it "returns all historical facts" do
          expect(subject.count).to eq(described_class.count)
        end
      end

      context "when kinds is nil" do
        let(:kinds) { nil }

        it "returns all historical facts" do
          expect(subject.count).to eq(described_class.count)
        end
      end

      context "when kinds contains a single value" do
        let(:kinds) { [:dns] }

        it "returns historical facts having that kind" do
          expect(subject.pluck(:kind).uniq).to eq(%w[dns])
        end
      end

      context "when kinds contains more than one value" do
        let(:kinds) { [:dns, :dnf] }

        it "returns historical facts having those kinds" do
          expect(subject.pluck(:kind).uniq).to match_array(%w[dns dnf])
        end
      end

      context "when kinds contains all available values" do
        let(:kinds) { [:dns, :dnf, :finished] }

        it "returns all historical facts" do
          expect(subject.pluck(:kind).uniq).to match_array %w[dns dnf finished]
        end
      end
    end

    describe ".by_reconciled" do
      subject { described_class.by_reconciled(reconciled_booleans) }

      let(:reconciled_booleans) { nil }
      let(:unreconciled_historical_fact) { historical_facts(:historical_fact_0001) }

      before { unreconciled_historical_fact.update(person_id: nil) }

      context "when reconciled_booleans is nil" do
        it "returns all historical facts" do
          expect(subject.count).to eq(described_class.count)
        end
      end

      context "when reconciled_booleans is false" do
        let(:reconciled_booleans) { false }

        it "returns historical facts that are not reconciled" do
          expect(subject).to be_present
          expect(subject.pluck(:person_id).uniq).to eq([nil])
        end
      end

      context "when reconciled_booleans is true" do
        let(:reconciled_booleans) { true }

        it "returns historical facts that are reconciled" do
          expect(subject.count).not_to eq(described_class.count)
          expect(subject.pluck(:person_id)).to all be_present
        end
      end

      context "when reconciled_booleans is anything else" do
        let(:reconciled_booleans) { "nonsense" }

        it "returns all historical facts" do
          expect(subject.count).to eq(described_class.count)
        end
      end
    end

    describe "#related_facts" do
      let(:result) { subject.related_facts }

      context "when related facts exist" do
        subject { described_class.where(personal_info_hash: shared_hash).first }

        let(:shared_hash) do
          described_class.where.not(personal_info_hash: nil)
                         .group(:personal_info_hash)
                         .having("COUNT(*) > 1")
                         .count.keys.first
        end
        let(:expected_related_count) { described_class.where(personal_info_hash: shared_hash).count - 1 }

        it "returns all facts that have the same personal_info_hash" do
          expect(result.count).to eq(expected_related_count)
          expect(result.map(&:personal_info_hash)).to all be_present
          expect(result.map(&:personal_info_hash)).to all eq(subject.personal_info_hash)
        end

        it "does not include the subject" do
          expect(result.pluck(:id)).not_to include(subject.id)
        end
      end
    end
  end
end
