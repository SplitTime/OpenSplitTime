require "rails_helper"

RSpec.describe "Signing in to connect an OAuth app", :js do
  let(:user) { users(:admin_user) }
  let(:client_id) { "https://claude.ai/oauth/mcp-client-metadata" }
  let(:redirect_uri) { "https://claude.ai/api/mcp/auth_callback" }
  let(:authorize_path) do
    oauth_authorization_path(client_id: client_id,
                             redirect_uri: redirect_uri,
                             response_type: "code",
                             state: "xyz",
                             code_challenge: "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM",
                             code_challenge_method: "S256",
                             scope: "read")
  end

  before do
    allow(Oauth::ClientIdMetadataDocument::Fetcher).to receive(:call) do
      { client_id: client_id, client_name: "Claude", redirect_uris: [redirect_uri] }.to_json
    end
  end

  after { OmniAuth.config.mock_auth[:google_oauth2] = nil }

  scenario "a signed-out user signs in with email and returns to the consent screen" do
    visit authorize_path

    expect(page).to have_current_path(new_user_session_path(reason: "oauth"))
    expect(page).to have_text(I18n.t("users.sessions.oauth_sign_in_required"))

    fill_in "Email", with: user.email
    fill_in "Password", with: "password"
    click_button "Log in"

    expect(page).to have_text("Connect Claude to OpenSplitTime?")
    expect(page).to have_button("Allow")
  end

  scenario "a signed-out user signs in with Google and returns to the consent screen" do
    OmniAuth.config.mock_auth[:google_oauth2] =
      OmniAuth::AuthHash.new(provider: "google_oauth2",
                             uid: "123456",
                             info: { first_name: user.first_name, last_name: user.last_name, email: user.email })

    visit authorize_path
    click_button "Log in with Google"

    expect(page).to have_text("Connect Claude to OpenSplitTime?")
  end
end
