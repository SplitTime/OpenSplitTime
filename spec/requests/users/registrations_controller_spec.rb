require "rails_helper"

RSpec.describe Users::RegistrationsController do
  include Warden::Test::Helpers

  let(:password) { "a-long-password-1" }
  let(:chosen_id) { 987_654_321 }

  before { allow(OstConfig).to receive(:cloudflare_turnstile_secret_key).and_return(nil) }

  after { Warden.test_reset! }

  describe "POST /users" do
    let(:user_params) do
      {
        first_name: "New",
        last_name: "Runner",
        email: "new-runner@example.com",
        password: password,
        password_confirmation: password,
      }
    end

    it "creates the user" do
      expect { post user_registration_path, params: { user: user_params } }.to change(User, :count).by(1)
      expect(User.last).to have_attributes(first_name: "New", last_name: "Runner", email: "new-runner@example.com")
    end

    it "ignores an id" do
      post user_registration_path, params: { user: user_params.merge(id: chosen_id) }

      expect(User.find_by!(email: "new-runner@example.com").id).not_to eq(chosen_id)
    end

    it "ignores a role" do
      post user_registration_path, params: { user: user_params.merge(role: "admin") }

      expect(User.find_by!(email: "new-runner@example.com")).not_to be_admin
    end
  end

  describe "PUT /users" do
    let(:user) { users(:fifth_user) }

    before do
      user.update!(password: password)
      login_as user, scope: :user
    end

    it "updates the account but ignores an id" do
      original_id = user.id
      put user_registration_path, params: { user: { id: chosen_id, first_name: "Changed", current_password: password } }

      expect(User.exists?(chosen_id)).to be(false)
      expect(User.find(original_id).first_name).to eq("Changed")
    end
  end
end
