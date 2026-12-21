require "rails_helper"

RSpec.describe "HistoricalFacts#reconcile" do
  include Warden::Test::Helpers

  subject(:make_request) do
    get reconcile_organization_historical_facts_path(organization, personal_info_hash: fact.reload.personal_info_hash)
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
end
