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
                             gender: person.gender, kind: :dns, year: 2018)
  end

  before do
    organization.update(created_by: owner.id)
    login_as owner, scope: :user
  end

  after { Warden.test_reset! }

  it "shows candidate people without their email or phone" do
    make_request

    expect(response.body).to include("Rachelle Eichmann")
    expect(response.body).not_to include("woodrow@runte.ca")
    expect(response.body).not_to include("7764262796")
  end

  it "shows every fact with the same personal details" do
    create(:historical_fact, organization:, first_name: person.first_name, last_name: person.last_name,
                             gender: person.gender, kind: :dns, year: 1987)
    make_request

    expect(response.body).to include("2018", "1987")
  end

  it "never puts the hash of the personal details in the page or its links" do
    make_request

    hashes = organization.historical_facts.pluck(:personal_info_hash)
    expect(hashes).to include(fact.personal_info_hash)
    expect(hashes.select { |hash| response.body.include?(hash) }).to be_empty

    get organization_historical_facts_path(organization)
    expect(response.body).to include(reconcile_organization_historical_facts_path(organization, historical_fact_id: ""))
    expect(hashes.select { |hash| response.body.include?(hash) }).to be_empty
  end

  it "opens the first fact that needs a person when none is asked for" do
    first_fact = organization.historical_facts.unreconciled.order(:id).first || fact
    get reconcile_organization_historical_facts_path(organization)

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("historical_fact_id=#{first_fact.id}&amp;")
  end

  it "doesn't open another organization's fact" do
    other_fact = create(:historical_fact, organization: organizations(:rattlesnake_ramble), kind: :dns, year: 2018)

    expect { get reconcile_organization_historical_facts_path(organization, historical_fact_id: other_fact.id) }
      .to raise_error(ActiveRecord::RecordNotFound)
  end
end
