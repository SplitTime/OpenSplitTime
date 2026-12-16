require "rails_helper"

RSpec.describe OstMcp::Server do
  # Some clients pass a model only the first 4,096 characters of a tool's description, so stay well under that.
  describe "tool descriptions" do
    described_class::TOOLS.each do |tool|
      it "keeps #{tool.tool_name}'s description under 4,000 characters" do
        expect(tool.description.length).to be < 4000
      end
    end
  end
end
