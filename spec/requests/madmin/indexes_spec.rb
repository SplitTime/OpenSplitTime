require "rails_helper"

RSpec.describe "Madmin index pages" do
  include Warden::Test::Helpers

  let(:admin_user) { users(:admin_user) }

  before { login_as admin_user, scope: :user }
  after { Warden.test_reset! }

  madmin_index_routes = Rails.application.routes.routes.select do |route|
    route.defaults[:controller].to_s.start_with?("madmin/") && route.defaults[:action] == "index"
  end
  index_paths = madmin_index_routes.map { |route| route.path.spec.to_s.delete_suffix("(.:format)") }.sort

  index_paths.each do |path|
    it "renders #{path}" do
      get path

      expect(response).to have_http_status(:ok)
    end
  end

  it "has a resource for every versioned model, since the versions index links each version's item" do
    Rails.application.eager_load!
    versioned = ApplicationRecord.descendants.select { |model| model.try(:paper_trail_options).present? }

    expect(versioned.reject { |model| "#{model.name}Resource".safe_constantize }.map(&:name)).to be_empty
  end

  it "renders the versions index with a duplicate pair's version", :versioning do
    people = [people(:carmine_adams), people(:alfreda_cruickshank)].sort_by(&:id)
    DuplicatePersonPair.create!(person_a: people.first, person_b: people.last, tier: :possible).dismiss!(admin_user)

    get "/madmin/paper_trail/versions"

    expect(response).to have_http_status(:ok)
  end

  it "names a deleted record's type and id in the versions index", :versioning do
    people = [people(:carmine_adams), people(:alfreda_cruickshank)].sort_by(&:id)
    pair = DuplicatePersonPair.create!(person_a: people.first, person_b: people.last, tier: :possible)
    pair.dismiss!(admin_user)
    pair.delete

    get "/madmin/paper_trail/versions"

    expect(response.body).to match(/>\s*DuplicatePersonPair\s*</)
    expect(response.body).to match(/>\s*#{pair.id}\s*</)
  end

  it "renders association columns with display names rather than 'Model #N' labels" do
    get "/madmin/efforts"

    effort = efforts(:hardrock_2014_finished_first)
    expect(response.body).to include(effort.event.name)
    expect(response.body).not_to match(/Event #\d+/)
  end
end
