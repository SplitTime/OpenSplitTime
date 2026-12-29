require "rails_helper"

RSpec.describe "The origin of API requests" do
  include Warden::Test::Helpers

  let(:organization) { organizations(:hardrock) }
  let(:owner) { users(:fourth_user) }
  let(:own_origin) { "http://www.example.com" }
  let(:other_origin) { "https://other.example.org" }
  let(:sibling_origin) { "http://docs.example.com" }
  let(:token) { { "Authorization" => "bearer #{JsonWebToken.encode({ sub: owner.id })}" } }

  before { organization.update!(created_by: owner.id) }
  after { Warden.test_reset! }

  def rename(headers)
    patch api_v1_organization_path(organization),
          params: { data: { type: "organizations", attributes: { name: "Renamed" } } },
          headers: headers
  end

  context "when signed in with the login cookie" do
    before { login_as owner, scope: :user }

    it "accepts a change from our own pages" do
      rename("Origin" => own_origin)

      expect(response).to have_http_status(:ok)
      expect(organization.reload.name).to eq("Renamed")
    end

    it "accepts a change that gives no origin" do
      rename({})

      expect(response).to have_http_status(:ok)
      expect(organization.reload.name).to eq("Renamed")
    end

    it "refuses a change from another site, a sibling subdomain or a hidden origin" do
      [other_origin, sibling_origin, "null"].each do |origin|
        expect { rename("Origin" => origin) }.not_to(change { organization.reload.name })

        expect(response).to have_http_status(:forbidden)
        expect(response.parsed_body).to eq("errors" => ["request origin not allowed"])
      end
    end

    it "accepts a change that the browser says came from our own pages" do
      rename("Sec-Fetch-Site" => "same-origin")

      expect(response).to have_http_status(:ok)
      expect(organization.reload.name).to eq("Renamed")
    end

    it "refuses a change that the browser says came from another site or a sibling subdomain" do
      %w[cross-site same-site].each do |relation|
        expect { rename("Sec-Fetch-Site" => relation) }.not_to(change { organization.reload.name })

        expect(response).to have_http_status(:forbidden)
      end
    end

    it "refuses to delete for another site" do
      expect { delete api_v1_organization_path(organization), headers: { "Origin" => other_origin } }
        .not_to change(Organization, :count)

      expect(response).to have_http_status(:forbidden)
    end

    it "refuses live entry requests from another site" do
      event_group = event_groups(:hardrock_2016)
      patch pull_raw_times_api_v1_event_group_path(event_group), headers: { "Origin" => other_origin }

      expect(response).to have_http_status(:forbidden)
    end

    it "still allows reading" do
      get api_v1_organization_path(organization), headers: { "Origin" => other_origin }

      expect(response).to have_http_status(:ok)
    end
  end

  it "accepts a change made with a token, whatever its origin" do
    rename(token.merge("Origin" => other_origin, "Sec-Fetch-Site" => "cross-site"))

    expect(response).to have_http_status(:ok)
    expect(organization.reload.name).to eq("Renamed")
  end

  it "gives a token whatever the origin" do
    post api_v1_auth_path, params: { user: { email: owner.email, password: "wrong" } }, headers: { "Origin" => other_origin }

    expect(response).to have_http_status(:bad_request)
    expect(response.parsed_body).to eq("errors" => ["Invalid email or password"])
  end
end
