require "rails_helper"

RSpec.describe "User settings API tokens" do
  include Warden::Test::Helpers

  let(:admin) { users(:admin_user) }
  let(:non_admin) { users(:third_user) }

  after { Warden.test_reset! }

  describe "GET /user_settings/api_tokens" do
    context "when the user is an admin" do
      before { login_as admin, scope: :user }

      it "lists only the user's own tokens" do
        get user_settings_api_tokens_path

        expect(response).to have_http_status(:ok)
        expect(response.body).to include("Admin laptop", "Old admin token", ">Revoke<")
        expect(response.body).not_to include("Third user laptop")
      end

      it "lists active tokens above revoked ones even when the revoked one is newer" do
        get user_settings_api_tokens_path

        expect(response.body.index("Admin laptop")).to be < response.body.index("Old admin token")
      end

      it "shows revoked and expired tokens without a revoke button" do
        api_tokens(:admin_laptop).update!(expires_at: 1.day.from_now)

        travel_to(2.days.from_now) { get user_settings_api_tokens_path }

        expect(response.body).to include("Revoked", "Expired")
        expect(response.body).not_to include(">Revoke<")
      end

      it "offers a choice of read only or read and write access" do
        get user_settings_api_tokens_path

        expect(response.body).to include("api_token[access]", ">Read only<", ">Read and write<")
      end
    end

    context "when the user is not an admin" do
      before { login_as non_admin, scope: :user }

      it "refuses access" do
        get user_settings_api_tokens_path

        expect(response).to redirect_to(root_path)
        expect(flash[:alert]).to eq("Access denied.")
      end
    end

    context "when no one is signed in" do
      it "sends the visitor away" do
        get user_settings_api_tokens_path

        expect(response).to redirect_to(root_path)
      end
    end
  end

  describe "POST /user_settings/api_tokens" do
    def make_request(name: "Claude Code", expires_in: "30d", access: "read")
      post user_settings_api_tokens_path, params: { api_token: { name: name, expires_in: expires_in, access: access } }
    end

    context "when the user is an admin" do
      before { login_as admin, scope: :user }

      it "creates a read only token and shows its plaintext once" do
        expect { make_request }.to change { admin.api_tokens.count }.by(1)

        token = admin.api_tokens.find_by!(name: "Claude Code")
        plaintext = response.body[/ost_[1-9A-HJ-NP-Za-km-z]{32}/]
        expect(response).to have_http_status(:created)
        expect(token.scopes).to eq(["read"])
        expect(ApiToken.authenticate(plaintext)).to eq(token)

        get user_settings_api_tokens_path
        expect(response.body).not_to include(plaintext)
      end

      it "does not put the plaintext token in the flash" do
        make_request
        expect(flash.to_hash.values.join).not_to include("ost_")
      end

      it "creates a read and write token when asked" do
        make_request(access: "read_write")

        expect(response).to have_http_status(:created)
        expect(admin.api_tokens.find_by!(name: "Claude Code").scopes).to eq(%w[read write])
      end

      it "sets the chosen expiry" do
        freeze_time do
          make_request(expires_in: "1y")
          expect(admin.api_tokens.find_by!(name: "Claude Code").expires_at).to eq(1.year.from_now)
        end
      end

      it "creates a token that never expires when asked" do
        make_request(expires_in: "never")
        expect(admin.api_tokens.find_by!(name: "Claude Code").expires_at).to be_nil
      end

      it "uses the default expiry when none is submitted" do
        freeze_time do
          post user_settings_api_tokens_path, params: { api_token: { name: "No expiry chosen" } }
          expect(admin.api_tokens.find_by!(name: "No expiry chosen").expires_at).to eq(90.days.from_now)
        end
      end

      it "rejects an unknown expiry choice" do
        expect { make_request(expires_in: "forever") }.not_to change(ApiToken, :count)
        expect(response).to have_http_status(:unprocessable_content)
        expect(response.body).to include("Expires in is not a valid choice")
      end

      it "keeps the chosen expiry selected when the form is shown again with errors" do
        make_request(name: "", expires_in: "1y")
        expect(response.body).to include('<option selected="selected" value="1y">1 year</option>')
      end

      it "shows errors and creates nothing when the name is missing" do
        expect { make_request(name: "") }.not_to change(ApiToken, :count)
        expect(response).to have_http_status(:unprocessable_content)
        expect(response.body).to include("Name can&#39;t be blank")
      end

      it "ignores attempts to set scopes, the owner, or an event group" do
        post user_settings_api_tokens_path,
             params: { api_token: { name: "Sneaky",
                                    scopes: ["write"],
                                    user_id: non_admin.id,
                                    event_group_id: event_groups(:sum).id } }

        token = ApiToken.find_by!(name: "Sneaky")
        expect(token.user).to eq(admin)
        expect(token.scopes).to eq(["read"])
        expect(token.event_group).to be_nil
      end
    end

    context "when the user is not an admin" do
      before { login_as non_admin, scope: :user }

      it "refuses and creates nothing" do
        expect { make_request }.not_to change(ApiToken, :count)
        expect(response).to redirect_to(root_path)
      end
    end
  end

  describe "PATCH /user_settings/api_tokens/:id/revoke" do
    context "when the token belongs to the user" do
      before { login_as admin, scope: :user }

      it "revokes it" do
        token = api_tokens(:admin_laptop)

        patch revoke_user_settings_api_token_path(token)

        expect(response).to redirect_to(user_settings_api_tokens_path)
        expect(token.reload).to be_revoked
      end
    end

    context "when the token belongs to another user" do
      before { login_as admin, scope: :user }

      it "cannot find it and leaves it active" do
        token = api_tokens(:third_user_laptop)

        expect { patch revoke_user_settings_api_token_path(token) }.to raise_error(ActiveRecord::RecordNotFound)
        expect(token.reload).to be_active
      end
    end

    context "when the owner is no longer an admin" do
      before { login_as non_admin, scope: :user }

      it "still lets the owner revoke the token" do
        token = api_tokens(:third_user_laptop)

        patch revoke_user_settings_api_token_path(token)

        expect(token.reload).to be_revoked
      end
    end
  end
end
