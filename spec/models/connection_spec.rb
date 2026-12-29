require "rails_helper"

RSpec.describe Connection do
  let(:organization) { create(:organization) }
  let(:event_group) { create(:event_group, organization: organization) }
  let(:event) { create(:event, event_group: event_group) }
  let(:connection) do
    event.connections.new(service_identifier: "internal_lottery", source_type: "Lottery", source_id: lottery.id)
  end

  context "when the lottery belongs to the organization of the event" do
    let(:lottery) { create(:lottery, organization: organization) }

    it { expect(connection).to be_valid }
  end

  context "when the lottery belongs to another organization" do
    let(:lottery) { create(:lottery) }

    it "is invalid" do
      expect(connection).not_to be_valid
      expect(connection.errors[:source_id]).to include("must be a lottery of the same organization")
    end
  end

  context "when the service is external" do
    it "does not look for a lottery" do
      connection = event.connections.new(service_identifier: "runsignup", source_type: "Event", source_id: "0")

      expect(connection).to be_valid
    end
  end
end
