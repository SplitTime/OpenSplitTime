require "rails_helper"

RSpec.describe DuplicatePeople::FirstNames do
  describe ".related?" do
    it "relates names that share a word, an initial, a beginning or a nickname group" do
      expect(described_class.related?("Mary", "Mary Deane")).to be(true)
      expect(described_class.related?("E.R.", "Eric")).to be(true)
      expect(described_class.related?("Sam", "Samuel")).to be(true)
      expect(described_class.related?("Bob", "Robert")).to be(true)
      expect(described_class.related?("katie", "Katherine")).to be(true)
    end

    it "counts an unknown name as related" do
      expect(described_class.related?(nil, "Eric")).to be(true)
      expect(described_class.related?("", "Eric")).to be(true)
    end

    it "does not relate names with nothing in common" do
      expect(described_class.related?("James", "John")).to be(false)
      expect(described_class.related?("Sean", "Sam")).to be(false)
      expect(described_class.related?("Jonmark", "Joseph")).to be(false)
      expect(described_class.related?("E.R.", "Justin")).to be(false)
    end

    it "does not relate different names of the same length" do
      expect(described_class.related?("Janelle", "Melissa")).to be(false)
      expect(described_class.related?("Mark", "Anne")).to be(false)
      expect(described_class.related?("E", "J")).to be(false)
    end

    it "relates a name to itself" do
      expect(described_class.related?("Melissa", "melissa")).to be(true)
    end
  end
end
