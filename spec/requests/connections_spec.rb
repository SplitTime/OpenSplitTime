require "rails_helper"

RSpec.describe "Connections" do
  include Warden::Test::Helpers

  let(:owner) { create(:user) }
  let(:organization) { create(:organization, owner: owner) }
  let(:event_group) { create(:event_group, organization: organization) }
  let(:event) { create(:event, event_group: event_group) }
  let(:other_event) { create(:event) }

  before { login_as owner, scope: :user }
  after { Warden.test_reset! }

  describe "POST /event_groups/:event_group_id/events/:event_id/connections" do
    def make_request(lottery)
      post event_group_event_connections_path(event_group, event),
           params: { connection: { service_identifier: "internal_lottery", source_id: lottery.id, source_name: "A Lottery" } },
           as: :turbo_stream
    end

    it "connects a lottery of the same organization" do
      lottery = create(:lottery, organization: organization)

      expect { make_request(lottery) }.to change { event.connections.count }.by(1)
    end

    it "does not connect a lottery of another organization" do
      lottery = create(:lottery)

      expect { make_request(lottery) }.not_to(change(Connection, :count))
    end
  end

  describe "syncing entrants from a connected lottery" do
    let(:lottery) { lotteries(:lottery_with_tickets_and_draws) }
    let!(:effort) { create(:effort, event: event) }

    before do
      event.connections.new(service_identifier: "internal_lottery", source_type: "Lottery", source_id: lottery.id)
           .save!(validate: false)
    end

    it "changes nothing when the lottery belongs to another organization" do
      post sync_event_connector_service_path(event, "internal_lottery"), as: :turbo_stream

      expect(response.body).to include("Connected lottery belongs to another organization")
      expect(event.efforts.reload).to contain_exactly(effort)
    end

    it "does not show the entrants in the preview" do
      get preview_sync_event_connector_service_path(event, "internal_lottery"), as: :turbo_stream

      expect(response).to have_http_status(:ok)
      entrant = lottery.divisions.flat_map(&:accepted_entrants).first
      expect(response.body).not_to include(entrant.last_name)
    end
  end

  describe "DELETE connections" do
    def connect(destination, source_type)
      destination.connections.create!(service_identifier: "runsignup", source_type: source_type, source_id: "123")
    end

    it "deletes a connection of the event group" do
      connection = connect(event_group, "Race")

      expect { delete event_group_connection_path(event_group, connection), as: :turbo_stream }
        .to change(Connection, :count).by(-1)
    end

    it "deletes a connection of the event" do
      connection = connect(event, "Event")

      expect { delete event_group_event_connection_path(event_group, event, connection), as: :turbo_stream }
        .to change(Connection, :count).by(-1)
    end

    it "does not delete a connection of another event group" do
      connection = connect(other_event.event_group, "Race")

      expect { delete event_group_connection_path(event_group, connection), as: :turbo_stream }
        .to raise_error(ActiveRecord::RecordNotFound)
      expect(Connection).to exist(connection.id)
    end

    it "does not delete a connection of another event" do
      connection = connect(other_event, "Event")

      expect { delete event_group_event_connection_path(event_group, event, connection), as: :turbo_stream }
        .to raise_error(ActiveRecord::RecordNotFound)
      expect(Connection).to exist(connection.id)
    end
  end
end
