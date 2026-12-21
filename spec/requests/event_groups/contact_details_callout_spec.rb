require "rails_helper"

RSpec.describe "EventGroups#entrants contact details callout" do
  include Warden::Test::Helpers

  subject(:make_request) { get entrants_event_group_path(event_group) }

  let(:event_group) { event_groups(:sum) }
  let(:efforts) { event_group.efforts }

  before { login_as users(:admin_user), scope: :user }

  after { Warden.test_reset! }

  context "when most entrants have no email, phone or birthdate" do
    before { efforts.update_all(email: nil, phone: "", birthdate: nil) }

    it "warns that returning runners will wait for confirmation" do
      make_request

      expect(response.body).to include("#{efforts.count} of #{efforts.count} entrants have no email, phone or birthdate")
      expect(response.body).to include("leaves returning runners for you to confirm on the Reconcile page")
    end
  end

  context "when most entrants give a contact detail" do
    before do
      efforts.update_all(email: nil, phone: nil, birthdate: "1985-04-12")
      efforts.first.update_columns(birthdate: nil)
    end

    it "shows no warning" do
      make_request

      expect(response.body).not_to include("have no email, phone or birthdate")
    end
  end
end
