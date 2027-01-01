require "rails_helper"

RSpec.describe "reconcile an organization's historical facts" do
  include ActionView::RecordIdentifier
  include ActiveJob::TestHelper

  let(:organization) { organizations(:hardrock) }
  let(:owner) { users(:fourth_user) }
  let(:person) { people(:rachelle_eichmann) }
  let!(:known_fact) do
    create(:historical_fact, organization:, first_name: person.first_name, last_name: person.last_name,
                             gender: person.gender, birthdate: person.birthdate, state_code: person.state_code,
                             kind: :lottery_application, year: 2026)
  end
  let!(:newcomer_fact) do
    create(:historical_fact, organization:, first_name: "Zelda", last_name: "Newcomer", gender: :female,
                             kind: :lottery_application, year: 2026)
  end
  let(:known_row) { "##{dom_id(known_fact, :reconcile_row)}" }
  let(:newcomer_row) { "##{dom_id(newcomer_fact, :reconcile_row)}" }

  before do
    organization.update(created_by: owner.id)
    login_as owner, scope: :user
  end

  scenario "List each runner's facts and their candidates" do
    create(:historical_fact, organization:, first_name: person.first_name, last_name: person.last_name,
                             gender: person.gender, birthdate: person.birthdate, state_code: person.state_code,
                             kind: :finished, year: 2019)
    visit_page

    expect(page).to have_content("2 runners with historical facts to reconcile")
    fact_count = organization.historical_facts.where(personal_info_hash: known_fact.personal_info_hash).count
    within(known_row) do
      expect(page).to have_content("#{fact_count} historical facts")
      expect(page).to have_css("tr", text: /Lottery application\s+2026/)
      expect(page).to have_content("Show #{fact_count - 3} more")
      expect(page).to have_content("Hardrock 2014 finished, Hardrock 2015 finished")
      expect(page).to have_content("Sure")
      expect(page).to have_link(person.full_name)
      expect(page).to have_button("Same person")
    end
    within(newcomer_row) do
      expect(page).to have_content("Nobody already in OpenSplitTime could be this runner.")
      expect(page).to have_button("New person")
    end
  end

  scenario "Link a runner's facts to the person they belong to", :js do
    visit_page
    within(known_row) { click_button "Same person" }

    expect(page).to have_no_css(known_row, visible: :all)
    expect(page).to have_content("1 runner with historical facts to reconcile")
    expect(known_fact.reload.person).to eq(person)
  end

  scenario "Make a new person for a runner nobody could be", :js do
    visit_page
    within(newcomer_row) { click_button "New person" }

    expect(page).to have_no_css(newcomer_row, visible: :all)
    expect(newcomer_fact.reload.person).to have_attributes(first_name: "Zelda", last_name: "Newcomer")
  end

  scenario "Leave a placeholder name unlinked" do
    placeholder = create(:historical_fact, organization:, first_name: "Anonymous", last_name: "Participant",
                                           gender: :female, kind: :lottery_application, year: 2026)
    visit_page

    expect(page).to have_content("· 1 placeholder name left unlinked")
    within("##{dom_id(placeholder, :reconcile_row)}") do
      expect(page).to have_content("Placeholder names are not eligible to link to a Person record.")
      expect(page).to have_link("edit the historical facts")
      expect(page).to have_no_button("Same person")
      expect(page).to have_no_button("New person")
    end
  end

  scenario "Open one runner from the facts list" do
    visit reconcile_organization_historical_facts_path(organization, historical_fact_id: newcomer_fact.id)

    expect(page).to have_css(newcomer_row)
    expect(page).to have_no_css(known_row)
    expect(page).to have_no_content("Start with Auto Reconcile")
    expect(page).to have_link("All runners to reconcile")
  end

  scenario "Auto Reconcile, and keep its report on screen when the page refreshes", :js do
    visit_page
    expect(page).to have_content("Start with Auto Reconcile")
    click_button "Auto Reconcile"
    expect(page).to have_content("Auto reconcile has started.")

    perform_enqueued_jobs(only: HistoricalFactsAutoReconcileJob)

    expect(page).to have_content("All historical facts have been reconciled")
    expect(page).to have_css("#flash .alert", text: "Auto reconcile is done. Reconciled 2 historical facts.")
    expect(known_fact.reload.person).to eq(person)
  end

  def visit_page
    visit reconcile_organization_historical_facts_path(organization)
  end
end
