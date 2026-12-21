require "rails_helper"

RSpec.describe "EventGroups#entrants contact details callout" do
  include Warden::Test::Helpers

  subject(:make_request) { get entrants_event_group_path(event_group) }

  let(:event_group) { event_groups(:sum) }
  let(:efforts) { event_group.efforts }
  let(:warning) { "have no email, phone or birthdate" }
  let(:reimport) { "consider deleting these entrants" }

  before do
    login_as users(:admin_user), scope: :user
    efforts.update_all(email: nil, phone: "", birthdate: nil)
    efforts.first.update_columns(person_id: nil)
  end

  after { Warden.test_reset! }

  context "when most entrants have no contact details and some are unreconciled" do
    it "warns that reconciling them will be harder" do
      make_request

      expect(response.body).to include("#{efforts.count} of #{efforts.count} entrants #{warning}")
      expect(response.body).to include("much more difficult, and sometimes impossible")
    end

    it "suggests importing them again before any times are recorded" do
      RawTime.where(event_group: event_group).delete_all
      SplitTime.where(effort: efforts).delete_all
      make_request

      expect(response.body).to include(reimport)
    end

    it "doesn't suggest deleting entrants once times are recorded" do
      make_request

      expect(response.body).to include(warning)
      expect(response.body).not_to include(reimport)
    end
  end

  context "when every entrant is reconciled" do
    before { efforts.first.update_columns(person_id: people(:rachelle_eichmann).id) }

    it "shows no warning" do
      make_request

      expect(response.body).not_to include(warning)
    end
  end

  context "when the only unreconciled entrant has a placeholder name" do
    before { efforts.first.update_columns(first_name: "Anonymous", last_name: "Participant") }

    it "shows no warning" do
      make_request

      expect(response.body).not_to include(warning)
    end
  end

  context "when most entrants give a contact detail" do
    before do
      efforts.update_all(birthdate: "1985-04-12")
      efforts.second.update_columns(birthdate: nil)
    end

    it "shows no warning" do
      make_request

      expect(response.body).not_to include(warning)
    end
  end
end
