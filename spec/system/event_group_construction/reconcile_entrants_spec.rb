require "rails_helper"

RSpec.describe "reconcile entrants from the reconcile view" do
  include ActionView::RecordIdentifier
  include ActiveJob::TestHelper

  let(:steward) { users(:fifth_user) }
  let(:event_group) { event_groups(:rufa_2016) }
  let(:organization) { event_group.organization }
  let(:entrant) { efforts(:rufa_2016_finished_first) }
  let(:row) { "##{dom_id(entrant, :reconcile_row)}" }

  before do
    organization.stewards << steward
    login_as steward, scope: :user
  end

  scenario "Auto reconcile" do
    visit_page

    expect(page).to have_content("Start with Auto Reconcile")
    expect(page).to have_button("Auto Reconcile", count: 1)
    click_button "Auto Reconcile"
    expect(page).to have_current_path(reconcile_event_group_path(event_group))
    expect(page).to have_content("Automatic reconcile has started.")
  end

  scenario "Leave out Auto Reconcile once only a person can decide" do
    others = event_group.unreconciled_efforts.where.not(id: entrant.id)
    others.update_all(person_id: people(:bruno_fadel).id)
    person = people(:rachelle_eichmann)
    entrant.update_columns(first_name: person.first_name, last_name: person.last_name, gender: "female",
                           birthdate: nil, email: nil, phone: nil, age: nil)
    visit_page

    within(row) { expect(page).to have_content("Possible") }
    expect(page).to have_no_content("Start with Auto Reconcile")
    expect(page).to have_no_button("Auto Reconcile")
  end

  scenario "Leave out Auto Reconcile when every effort has a placeholder name" do
    event_group.unreconciled_efforts.update_all(first_name: "Anonymous", last_name: "Participant")
    visit_page

    expect(page).to have_content("All entrants have been reconciled · 4 placeholder names left unlinked")
    expect(page).to have_css("[data-reconcile-row]", count: 4)
    expect(page).to have_no_button("Auto Reconcile")
  end

  scenario "Auto reconcile", :js do
    visit_page

    click_button "Auto Reconcile"
    expect(page).to have_content("Automatic reconcile has started.")
  end

  scenario "Keep Auto Reconcile's report on screen when the page refreshes", :js do
    give_newcomer_names
    visit_page
    click_button "Auto Reconcile"
    expect(page).to have_content("Automatic reconcile has started.")

    perform_enqueued_jobs(only: EffortsAutoReconcileJob)

    expect(page).to have_no_content("Start with Auto Reconcile")
    expect(page).to have_content("All entrants have been reconciled")
    expect(page).to have_css("#flash .alert", text: "We created 4 people from efforts that had no close matches.")
    expect(page).to have_no_content("Automatic reconcile has started.")
  end

  scenario "Create a person", :js do
    give_newcomer_names
    visit_page

    within(row) { expect(page).to have_content("Nobody") }
    within(row) { click_button "New person" }

    expect(page).to have_no_css(row, visible: :all)
    expect(page).to have_content("3 unreconciled efforts for RUFA 2016")
    expect(entrant.reload.person_id).to be_present
  end

  context "when someone already in OpenSplitTime is the runner" do
    let(:person) { people(:rachelle_eichmann) }

    before do
      entrant.update_columns(first_name: person.first_name, last_name: person.last_name, gender: "female",
                             birthdate: person.birthdate, age: nil)
    end

    scenario "Show them as a sure match" do
      visit_page

      within(row) do
        expect(page).to have_link(person.full_name)
        expect(page).to have_content("Sure")
        expect(page).to have_content("Same birthdate")
        expect(page).to have_no_content("1992")
        expect(page).to have_css("button.btn-outline-primary", text: "Same person")
        expect(page).to have_content("Not this runner")
        expect(page).to have_css("button.btn-outline-primary", text: "New person")
      end
    end

    scenario "Say nobody could be the runner when the only candidate is ruled out" do
      entrant.update_columns(birthdate: person.birthdate - 10.years)
      visit_page

      within(row) do
        expect(page).to have_content("Nobody already in OpenSplitTime could be this runner")
        expect(page).to have_content("Ruled out")
        expect(page).to have_link(person.full_name)
        expect(page).to have_css("button.btn-outline-primary", text: "New person")
      end
    end

    scenario "Match the person", :js do
      visit_page

      within(row) { click_button "Same person" }

      expect(page).to have_no_css(row, visible: :all)
      expect(entrant.reload.person).to eq(person)
    end
  end

  scenario "Offer a new person as none of several candidates" do
    entrant.update_columns(first_name: "Progress", last_name: "Sherman", gender: "male", birthdate: nil, age: nil)
    visit_page

    within(row) do
      expect(page).to have_link("Progress Sherman", count: 2)
      expect(page).to have_content("None of these runners")
    end
  end

  scenario "Leave a placeholder name unlinked, even when its email matches someone" do
    person = people(:rachelle_eichmann)
    person.update_columns(email: "rachelle.runs@runners.test")
    entrant.update_columns(first_name: "Anonymous", last_name: "Participant", gender: "female", email: person.email,
                           phone: nil, birthdate: nil, age: nil)
    visit_page

    expect(page).to have_content("3 unreconciled efforts for RUFA 2016 · 1 placeholder name left unlinked")
    within(row) do
      expect(page).to have_content("Placeholder names are not eligible to link to a Person record.")
      expect(page).to have_link("Profile Privacy", href: %r{user-info/profile-privacy})
      expect(page).to have_link("edit the entrant", href: edit_effort_path(entrant))
      expect(page).to have_no_link(person.full_name)
      expect(page).to have_no_button("Same person")
      expect(page).to have_no_button("New person")
    end
  end

  scenario "Load the next efforts as the page scrolls", :js do
    stub_const("ReconcilePresenter::PAGE_SIZE", 2)
    visit_page

    expect(page).to have_css("[data-reconcile-row]", count: 2)
    scroll_to(find("turbo-frame", text: "Loading more efforts"))
    expect(page).to have_css("[data-reconcile-row]", count: 4)
  end

  def visit_page
    visit reconcile_event_group_path(event_group)
  end

  # Fixture people have no friendly_id slug history, so a new person named like one would take their slug
  def give_newcomer_names
    event_group.unreconciled_efforts.each_with_index do |effort, index|
      effort.update_columns(last_name: "Newcomer#{%w[Alpha Bravo Charlie Delta][index]}")
    end
  end
end
