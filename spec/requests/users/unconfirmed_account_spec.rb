require "rails_helper"

RSpec.describe "An account started with someone else's email" do
  let(:first_password) { "typed-by-a-stranger" }
  let(:email) { "runner@trailmail.net" }
  let(:confirmed_at) { nil }
  let!(:account) do
    User.create!(first_name: "Someone", last_name: "Else", email: email, password: first_password,
                 phone: "3035551212", confirmed_at: confirmed_at)
  end

  before do
    OmniAuth.config.mock_auth[:google_oauth2] =
      OmniAuth::AuthHash.new(provider: "google_oauth2", uid: "123456",
                             info: { email: email, first_name: "Trail", last_name: "Runner" })
  end

  after { OmniAuth.config.mock_auth[:google_oauth2] = nil }

  def sign_in_with_google
    post user_google_oauth2_omniauth_authorize_path
    follow_redirect!
  end

  # In a new session, as from another browser
  def password_works?
    reset!
    post user_session_path(format: :turbo_stream), params: { user: { email: email, password: first_password } }
    get user_settings_preferences_path
    response.successful?
  end

  it "keeps the first password from working after the owner signs in with Google" do
    sign_in_with_google

    get user_settings_preferences_path
    expect(response).to be_successful
    expect(account.reload).to be_confirmed
    expect(password_works?).to be(false)
  end

  it "replaces the details typed in before with the owner's" do
    sign_in_with_google

    expect(account.reload).to have_attributes(first_name: "Trail", last_name: "Runner", phone: nil)
  end

  it "gives no API token until the email is confirmed" do
    post "/api/v1/auth", params: { user: { email: email, password: first_password } }

    expect(response).to have_http_status(:bad_request)
    expect(response.parsed_body).not_to have_key("token")
  end

  context "when the account's email was already confirmed" do
    let(:confirmed_at) { 1.day.ago }

    it "keeps the password and details when its owner signs in with Google" do
      sign_in_with_google

      expect(account.reload).to have_attributes(first_name: "Someone", last_name: "Else", phone: "+13035551212")
      expect(password_works?).to be(true)
    end
  end
end
