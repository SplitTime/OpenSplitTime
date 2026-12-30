require "rails_helper"

RSpec.describe "the unreconciled efforts callout" do
  let(:steward) { users(:fifth_user) }
  let(:event_group) { event_groups(:rufa_2016) }
  let(:callout_text) { "Unreconciled efforts exist; please reconcile when you have a moment" }

  before do
    event_group.organization.stewards << steward
    login_as steward, scope: :user
  end

  scenario "Asks the steward to reconcile on the entrants and roster pages" do
    visit entrants_event_group_path(event_group)
    expect(page).to have_content(callout_text)

    visit roster_event_group_path(event_group)
    expect(page).to have_content(callout_text)
  end

  scenario "Leaves it out on both pages when only placeholder names are unreconciled" do
    event_group.unreconciled_efforts.update_all(first_name: "Anonymous", last_name: "Participant")

    visit entrants_event_group_path(event_group)
    expect(page).to have_no_content(callout_text)

    visit roster_event_group_path(event_group)
    expect(page).to have_no_content(callout_text)
  end
end
