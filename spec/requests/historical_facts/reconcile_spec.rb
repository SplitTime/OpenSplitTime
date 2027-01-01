require "rails_helper"

RSpec.describe "HistoricalFacts#reconcile" do
  include Warden::Test::Helpers

  subject(:make_request) do
    get reconcile_organization_historical_facts_path(organization, historical_fact_id: fact.id)
  end

  let(:organization) { organizations(:hardrock) }
  let(:owner) { users(:fourth_user) }
  let(:person) { people(:rachelle_eichmann) }
  let(:fact) do
    create(:historical_fact, organization:, first_name: person.first_name, last_name: person.last_name,
                             gender: person.gender, kind: :dns, year: 2018, email: "rachelle.applies@runners.test")
  end

  before do
    organization.update(created_by: owner.id)
    login_as owner, scope: :user
  end

  after { Warden.test_reset! }

  it "shows the runner's own email, and candidate people without theirs" do
    make_request

    expect(response.body).to include("Rachelle Eichmann", "rachelle.applies@runners.test")
    expect(response.body).not_to include("woodrow@runte.ca")
    expect(response.body).not_to include("7764262796")
  end

  it "lists every fact with the same personal details, each with its own email" do
    create(:historical_fact, organization:, first_name: person.first_name, last_name: person.last_name,
                             gender: person.gender, kind: :dns, year: 1987, email: "rachelle.1987@runners.test")
    make_request

    expect(response.body).to include("2 historical facts")
    expect(response.body).to include("1987", "rachelle.1987@runners.test", "2018", "rachelle.applies@runners.test")
  end

  it "shows each candidate's efforts in the organization" do
    effort = person.efforts.joins(event: :event_group).find_by(event_groups: { organization_id: organization.id })
    effort ||= create(:effort, person:, event: events(:hardrock_2015), started: true, finished: true)
    effort.update_columns(started: true, finished: true)
    make_request

    expect(response.body).to include("#{effort.event.event_group.name} finished")
  end

  it "never puts the hash of the personal details in the page or its links" do
    make_request

    hashes = organization.historical_facts.pluck(:personal_info_hash)
    expect(hashes).to include(fact.personal_info_hash)
    expect(hashes.select { |hash| response.body.include?(hash) }).to be_empty
  end

  it "shows only the runner asked for, with a way back to everyone" do
    other = create(:historical_fact, organization:, first_name: "Other", last_name: "Runner", gender: :male,
                                     kind: :dns, year: 2018)
    make_request

    expect(response.body).to include("reconcile_row_historical_fact_#{fact.id}")
    expect(response.body).not_to include("reconcile_row_historical_fact_#{other.id}")
    expect(response.body).to include("All runners to reconcile")
  end

  it "shows every runner who needs a person when none is asked for" do
    fact
    get reconcile_organization_historical_facts_path(organization)

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("reconcile_row_historical_fact_#{fact.id}")
  end

  it "shows one card for the facts of one runner" do
    same_runner = create(:historical_fact, organization:, first_name: person.first_name, last_name: person.last_name,
                                           gender: person.gender, kind: :finished, year: 2016)
    make_request

    cards = [fact, same_runner].select { |record| response.body.include?("reconcile_row_historical_fact_#{record.id}") }
    expect(cards.size).to eq(1)
  end

  it "doesn't open another organization's fact" do
    other_fact = create(:historical_fact, organization: organizations(:rattlesnake_ramble), kind: :dns, year: 2018)

    expect { get reconcile_organization_historical_facts_path(organization, historical_fact_id: other_fact.id) }
      .to raise_error(ActiveRecord::RecordNotFound)
  end

  describe "paging" do
    before do
      stub_const("OrganizationHistoricalFactsReconcilePresenter::PAGE_SIZE", 2)
      %w[Alpha Bravo Charlie].each do |last_name|
        create(:historical_fact, organization:, first_name: "Paging", last_name: "Zz#{last_name}", gender: :male,
                                 kind: :dns, year: 2018)
      end
    end

    it "loads the runners after the last of a page in a turbo frame" do
      get reconcile_organization_historical_facts_path(organization)
      after_id = response.body[/reconcile_after_(\d+)/, 1]
      expect(after_id).to be_present

      get reconcile_organization_historical_facts_path(organization, after: after_id),
          headers: { "Turbo-Frame" => "reconcile_after_#{after_id}" }

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("reconcile_after_#{after_id}")
    end
  end
end
