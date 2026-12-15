require "rails_helper"

RSpec.describe "User settings connected apps" do
  include Warden::Test::Helpers

  let(:user) { users(:admin_user) }
  let(:other_user) { users(:third_user) }
  let(:claude) do
    OauthApplication.create!(name: "Claude",
                             uid: "https://claude.ai/oauth/mcp-client-metadata",
                             confidential: false,
                             redirect_uri: "https://claude.ai/api/mcp/auth_callback",
                             scopes: "read",
                             metadata_fetched_at: Time.current)
  end

  after { Warden.test_reset! }

  def issue_token(owner, scopes: "read")
    OauthAccessToken.create!(application: claude,
                             resource_owner_id: owner.id,
                             scopes: scopes,
                             expires_in: 1.hour.to_i,
                             use_refresh_token: true)
  end

  describe "GET /user_settings/connected_apps" do
    before { login_as user, scope: :user }

    it "lists the apps the user has connected, with where they're from" do
      issue_token(user)
      get user_settings_connected_apps_path

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Claude", "claude.ai", ">Disconnect<")
    end

    it "shows whether each app can make changes" do
      issue_token(user)
      get user_settings_connected_apps_path
      expect(response.parsed_body.at_css("#connected_apps tbody").text).to include("Read only")

      issue_token(user, scopes: "read write")
      get user_settings_connected_apps_path
      expect(response.parsed_body.at_css("#connected_apps tbody").text).to include("Read and write")
    end

    it "counts write access only from tokens that still work" do
      issue_token(user, scopes: "read write").revoke
      issue_token(user)
      get user_settings_connected_apps_path

      expect(response.parsed_body.at_css("#connected_apps tbody").text).to include("Read only")
    end

    it "says so when there are none, and never shows another user's connections" do
      issue_token(other_user)
      get user_settings_connected_apps_path

      expect(response.body).to include("You haven't connected any apps.")
    end

    it "leaves out an app whose access has been revoked or went unused for 30 days" do
      issue_token(user).revoke
      travel(-31.days) { issue_token(user) }

      get user_settings_connected_apps_path

      expect(response.body).to include("You haven't connected any apps.")
    end
  end

  describe "DELETE /user_settings/connected_apps/:id" do
    before { login_as user, scope: :user }

    it "revokes the app's tokens and codes for this user only" do
      token = issue_token(user)
      other_token = issue_token(other_user)
      grant = Doorkeeper::AccessGrant.create!(application: claude,
                                              resource_owner_id: user.id,
                                              expires_in: 600,
                                              redirect_uri: claude.redirect_uri,
                                              scopes: "read")

      delete user_settings_connected_app_path(claude)

      expect(response).to redirect_to(user_settings_connected_apps_path)
      expect(flash[:notice]).to eq("Disconnected Claude.")
      expect([token.reload, grant.reload]).to all(be_revoked)
      expect(other_token.reload).not_to be_revoked
    end

    it "cannot find an app the user hasn't connected, and leaves other users' access alone" do
      other_token = issue_token(other_user)

      expect { delete user_settings_connected_app_path(claude) }.to raise_error(ActiveRecord::RecordNotFound)
      expect(other_token.reload).not_to be_revoked
    end
  end

  context "when the user is not an admin" do
    before { login_as other_user, scope: :user }

    it "still lets them see and disconnect their own apps" do
      issue_token(other_user)

      get user_settings_connected_apps_path
      expect(response.body).to include("Claude")

      delete user_settings_connected_app_path(claude)
      expect(OauthApplication.connected_for(other_user)).to be_empty
    end
  end

  context "when signed out" do
    it "sends the visitor away" do
      get user_settings_connected_apps_path

      expect(response).to redirect_to(root_path)
    end
  end
end
