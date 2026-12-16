require "rails_helper"

RSpec.describe "Madmin duplicate person pairs" do
  include Warden::Test::Helpers

  let(:admin_user) { users(:admin_user) }
  let(:pair) do
    people = [people(:carmine_adams), people(:alfreda_cruickshank)].sort_by(&:id)
    DuplicatePersonPair.create!(person_a: people.first, person_b: people.last, tier: :possible)
  end

  before do
    login_as admin_user, scope: :user
    pair.dismiss!(admin_user)
  end

  after { Warden.test_reset! }

  it "shows the evidence at review as indented JSON" do
    get "/madmin/duplicate_person_pairs/#{pair.id}"

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("<pre")
    expect(response.body).to include("&quot;windows_overlap&quot;:")
    expect(response.body).not_to include("=&gt;")
  end
end
