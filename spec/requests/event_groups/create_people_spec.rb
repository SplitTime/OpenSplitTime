require "rails_helper"

RSpec.describe "EventGroups#create_people" do
  include Warden::Test::Helpers

  subject(:make_request) { post create_people_event_group_path(event_group, effort_ids: [placeholder.id, named.id]) }

  let(:event_group) { event_groups(:rufa_2016) }
  let(:steward) { users(:fifth_user) }
  let(:placeholder) { efforts(:rufa_2016_finished_first) }
  let(:named) { efforts(:rufa_2016_finished_second) }

  before do
    event_group.organization.stewards << steward
    placeholder.update_columns(first_name: "Anonymous", last_name: "Participant")
    login_as steward, scope: :user
  end

  after { Warden.test_reset! }

  it "creates a person for each named effort, none for a placeholder name, and says so" do
    expect { make_request }.to change(Person, :count).by(1)

    expect(named.reload.person_id).to be_present
    expect(placeholder.reload.person_id).to be_nil
    expect(flash[:warning]).to include("No person was created for 1 effort with a placeholder name")
    expect(response).to redirect_to(reconcile_event_group_path(event_group))
  end
end
