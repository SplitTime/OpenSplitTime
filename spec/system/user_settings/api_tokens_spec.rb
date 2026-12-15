require "rails_helper"

RSpec.describe "user settings API tokens", :js, type: :system do
  context "when the user is an admin" do
    let(:user) { users(:admin_user) }

    before { login_as user, scope: :user }

    scenario "creates a token, sees it once, and revokes it" do
      visit user_settings_preferences_path
      click_link "API Tokens"
      expect(page).to have_current_path(user_settings_api_tokens_path)

      fill_in "Name", with: "Claude Code"
      select "30 days", from: "Expires after"
      select "Read and write", from: "Access"
      click_button "Create Token"

      plaintext = find_field("created_api_token_value").value
      expect(plaintext).to start_with("ost_")
      token = user.api_tokens.find_by!(name: "Claude Code")
      expect(ApiToken.authenticate(plaintext)).to eq(token)
      within("##{ActionView::RecordIdentifier.dom_id(token)}") { expect(page).to have_text("Read and write") }

      visit user_settings_api_tokens_path
      expect(page).to have_no_css("#created_api_token")
      expect(page).to have_no_field("created_api_token_value")

      within("##{ActionView::RecordIdentifier.dom_id(token)}") do
        accept_confirm { click_button "Revoke" }
      end
      expect(page).to have_text("Revoked \"Claude Code\".")
      within("##{ActionView::RecordIdentifier.dom_id(token)}") do
        expect(page).to have_text("Revoked")
        expect(page).to have_no_button("Revoke")
      end
      expect(ApiToken.authenticate(plaintext)).to be_nil
    end
  end

  context "when the user is not an admin" do
    before { login_as users(:third_user), scope: :user }

    scenario "does not see API tokens in the settings sidebar" do
      visit user_settings_preferences_path

      expect(page).to have_link("Credentials")
      expect(page).to have_no_link("API Tokens")
    end
  end
end
