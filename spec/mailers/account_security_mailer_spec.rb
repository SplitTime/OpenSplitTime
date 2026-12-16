require "rails_helper"

RSpec.describe AccountSecurityMailer do
  let(:user) { users(:admin_user) }

  def bodies(mail)
    [mail.html_part.body.decoded, mail.text_part.body.decoded]
  end

  describe "#api_token_created" do
    let(:api_token) do
      travel_to(Time.utc(2026, 12, 16, 18, 42)) do
        ApiToken.create!(user: user, name: "Laptop CLI", expires_at: Time.zone.local(2027, 2, 21, 12))
      end
    end
    let(:mail) { described_class.api_token_created(api_token) }

    it "tells the user what was created and what to do if it wasn't them" do
      expect(mail.to).to eq([user.email])
      expect(mail.subject).to eq("New API token on your OpenSplitTime account")
      expect(bodies(mail)).to all(include("Laptop CLI",
                                          "Read only",
                                          "December 16, 2026 at 18:42 UTC",
                                          "February 21, 2027",
                                          "/user_settings/api_tokens",
                                          "/users/password/new"))
    end

    it "says when the token can also write" do
      api_token.update!(scopes: %w[read write])

      expect(bodies(mail)).to all(include("Read and write"))
    end

    it "says a token without an expiry never expires" do
      api_token.update!(expires_at: nil)

      expect(bodies(mail)).to all(include("Expires: Never"))
    end

    it "never includes the token or its digest" do
      bodies(mail).each do |body|
        expect(body).not_to include(api_token.plaintext_token, api_token.token_digest)
      end
    end
  end

  describe "#app_connected" do
    let(:claude) do
      OauthApplication.create!(name: "Claude", uid: "https://claude.ai/oauth/mcp-client-metadata",
                               confidential: false, redirect_uri: "https://claude.ai/api/mcp/auth_callback",
                               scopes: "read", metadata_fetched_at: Time.current)
    end

    it "names the app and where to disconnect it" do
      mail = described_class.app_connected(user, claude, loopback: false)

      expect(mail.to).to eq([user.email])
      expect(mail.subject).to eq("New app connected to your OpenSplitTime account")
      bodies(mail).each do |body|
        expect(body).to include("Claude", "claude.ai", "/user_settings/connected_apps", "/users/password/new")
        expect(body).not_to include("Claude Code")
      end
    end

    it "says it can only read unless the user allowed changes" do
      expect(bodies(described_class.app_connected(user, claude, loopback: false)))
        .to all(satisfy { |body| body.exclude?("can also make changes") })
      expect(bodies(described_class.app_connected(user, claude, loopback: false, write: true)))
        .to all(include("can also make changes"))
    end

    it "says when the app connected through a program on someone's computer" do
      mail = described_class.app_connected(user, claude, loopback: true)

      expect(bodies(mail)).to all(include("such as Claude Code"))
    end
  end
end
