require "rails_helper"

RSpec.describe DuplicatePeople::Evidence::Values do
  describe ".placeholder_name?" do
    it "recognizes a name that stands in for a runner" do
      expect(described_class.placeholder_name?("Anonymous", "Participant")).to be(true)
      expect(described_class.placeholder_name?("anonymous", nil)).to be(true)
      expect(described_class.placeholder_name?("Annie", "Unknown")).to be(true)
      expect(described_class.placeholder_name?("TBD", "TBD")).to be(true)
      expect(described_class.placeholder_name?("", " ")).to be(true)
      expect(described_class.placeholder_name?("?", "-")).to be(true)
    end

    it "accepts real names, including ones that contain a placeholder word" do
      expect(described_class.placeholder_name?("Rachelle", "Eichmann")).to be(false)
      expect(described_class.placeholder_name?("Na", "Kim")).to be(false)
      expect(described_class.placeholder_name?("Tobias", "Unknownson")).to be(false)
      expect(described_class.placeholder_name?("Cher", nil)).to be(false)
    end
  end
end
