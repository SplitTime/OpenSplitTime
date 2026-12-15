require "rails_helper"

RSpec.describe FontAwesomeSubsetScanner do
  it "finds every icon the app uses in the vendored subset" do
    missing = described_class.missing_names
    listing = missing.sort.map { |name, locations| ["  #{name}", *locations.uniq.map { |l| "    #{l}" }] }

    message = <<~MESSAGE
      These icons are used but missing from the vendored Font Awesome subset, so they render blank:

      #{listing.flatten.join("\n")}

      Regenerate the subset (solid and regular) with these icons added, and replace
      app/assets/fonts/fa-* and #{described_class::VARIABLES_PATH}.
    MESSAGE

    expect(missing).to be_empty, message
  end
end
