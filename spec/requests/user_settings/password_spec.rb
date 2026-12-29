require "rails_helper"

RSpec.describe "User settings password page" do
  include Warden::Test::Helpers

  after { Warden.test_reset! }

  let(:user) { users(:third_user) }

  def password_link_shown?
    login_as user, scope: :user
    get user_settings_preferences_path

    Capybara.string(response.body).has_link?("Password", href: user_settings_password_path)
  end

  it "is linked for a user who signs in with a password" do
    expect(password_link_shown?).to be(true)
  end

  it "is linked for a user who used to sign in with Facebook" do
    user.update!(provider: "facebook", uid: "123")
    expect(password_link_shown?).to be(true)
  end

  it "is not linked for a user who signs in with Google" do
    user.update!(provider: "google_oauth2", uid: "123")
    expect(password_link_shown?).to be(false)
  end
end
