require "rails_helper"

RSpec.describe "MCP endpoint" do
  let(:admin) { users(:admin_user) }
  let(:api_token) { api_tokens(:admin_laptop) }
  let(:auth) { { "Authorization" => "Bearer ost_adminLaptopFixtureToken" } }
  let(:json) { response.parsed_body }

  let(:claude) do
    OauthApplication.create!(name: "Claude",
                             uid: "https://claude.ai/oauth/mcp-client-metadata",
                             confidential: false,
                             redirect_uri: "https://claude.ai/api/mcp/auth_callback",
                             scopes: "read",
                             metadata_fetched_at: Time.current)
  end

  before { host! "localhost" }

  def issue_oauth_token(owner = admin)
    OauthAccessToken.create!(application: claude,
                             resource_owner_id: owner.id,
                             scopes: "read",
                             expires_in: 1.hour.to_i,
                             use_refresh_token: true)
  end

  def rpc(method, params = {}, headers: auth)
    post "/mcp",
         params: { jsonrpc: "2.0", id: 1, method: method, params: params }.to_json,
         headers: { "Content-Type" => "application/json",
                    "Accept" => "application/json, text/event-stream",
                    "MCP-Protocol-Version" => "2025-11-25" }.merge(headers)
  end

  def expect_unauthorized(message = nil)
    expect(response).to have_http_status(:unauthorized)
    expect(response.headers["WWW-Authenticate"]).to start_with("Bearer")
    expect(response.headers["WWW-Authenticate"]).to include(message) if message
  end

  describe "the protocol" do
    it "initializes without a session, with instructions about privacy and pacing" do
      rpc("initialize", { protocolVersion: "2025-11-25", capabilities: {}, clientInfo: { name: "spec", version: "1" } })

      expect(response).to have_http_status(:ok)
      expect(response.headers["Mcp-Session-Id"]).to be_nil
      expect(json.dig("result", "serverInfo", "name")).to eq("opensplittime")
      expect(json.dig("result", "instructions"))
        .to include("never their emails, phone numbers or birthdates", "accepts 60 requests a minute", "wait a minute")
    end

    it "lists every tool, marking writes and the one destructive write, closed to unknown arguments" do
      rpc("tools/list")

      tools = json.dig("result", "tools")
      expect(tools.to_h { |tool| [tool["name"], tool.dig("annotations", "readOnlyHint")] })
        .to eq("list_duplicate_pairs" => true, "get_duplicate_pair" => true, "dismiss_duplicate_pair" => false,
               "merge_people" => false, "search_people" => true, "get_person" => true, "unlink_efforts" => false,
               "list_unreconciled_efforts" => true, "list_event_group_efforts" => true, "reconcile_efforts" => false,
               "compare_efforts" => true, "get_person_history" => true, "get_effort_history" => true,
               "get_historical_fact_history" => true, "get_lottery_entrant_history" => true,
               "get_historical_facts" => true, "check_lottery_entrants" => true,
               "restore_person_details" => false, "set_person_privacy" => false)
      expect(tools.select { |tool| tool.dig("annotations", "destructiveHint") }.pluck("name")).to eq(["merge_people"])
      expect(tools.map { |tool| tool.dig("inputSchema", "additionalProperties") }).to all(be(false))
    end

    it "does not open streams" do
      get "/mcp", headers: auth.merge("Accept" => "text/event-stream")

      expect(response).to have_http_status(:method_not_allowed)
    end
  end

  describe "a personal API token" do
    it "is accepted and records when it was used" do
      expect { rpc("tools/list") }.to change { api_token.reload.last_used_at }.from(nil)
      expect(response).to have_http_status(:ok)
    end

    it "is refused when unknown" do
      rpc("tools/list", headers: { "Authorization" => "Bearer ost_notARealToken" })

      expect_unauthorized("invalid, revoked or expired")
    end

    it "is refused when revoked" do
      rpc("tools/list", headers: { "Authorization" => "Bearer ost_adminRevokedFixtureToken" })

      expect_unauthorized("invalid, revoked or expired")
    end

    it "is refused when expired" do
      api_token.update!(expires_at: 1.day.from_now)
      travel_to(2.days.from_now) { rpc("tools/list") }

      expect_unauthorized("invalid, revoked or expired")
    end

    it "is refused when limited to one event group" do
      api_token.update!(event_group: event_groups(:sum))
      rpc("tools/list")

      expect_unauthorized("limited to one event group")
    end

    it "is refused without read access" do
      api_token.update!(scopes: ["write"])
      rpc("tools/list")

      expect(response).to have_http_status(:forbidden)
      expect(response.headers["WWW-Authenticate"]).to include("insufficient_scope")
    end

    it "is refused for a user who isn't an admin" do
      rpc("tools/list", headers: { "Authorization" => "Bearer ost_thirdUserFixtureToken" })

      expect_unauthorized("limited to administrators")
    end
  end

  describe "an OAuth access token" do
    let(:oauth_token) { issue_oauth_token }
    let(:bearer) { { "Authorization" => "Bearer #{oauth_token.plaintext_token}" } }

    it "is accepted" do
      rpc("tools/list", headers: bearer)

      expect(response).to have_http_status(:ok)
      expect(json.dig("result", "tools").pluck("name")).to include("list_duplicate_pairs")
    end

    it "is refused once expired" do
      bearer
      travel(61.minutes) { rpc("tools/list", headers: bearer) }

      expect_unauthorized("invalid_token")
    end

    it "is refused once revoked" do
      oauth_token.revoke
      rpc("tools/list", headers: bearer)

      expect_unauthorized
    end

    it "is refused for a user who isn't an admin" do
      token = issue_oauth_token(users(:third_user))
      rpc("tools/list", headers: { "Authorization" => "Bearer #{token.plaintext_token}" })

      expect_unauthorized("limited to administrators")
    end

    it "revokes the refresh token it replaced, once it is first used" do
      previous = issue_oauth_token
      oauth_token.update!(previous_refresh_token: previous.refresh_token)

      rpc("tools/list", headers: bearer)

      expect(previous.reload).to be_revoked
    end

    it "is refused when it is neither kind of token, such as an OST Remote JWT" do
      jwt = JsonWebToken.encode({ sub: admin.id })
      rpc("tools/list", headers: { "Authorization" => "Bearer #{jwt}" })

      expect_unauthorized
    end
  end

  describe "discovery" do
    it "answers a request without a token with 401 pointing at the protected resource metadata, with the scope" do
      rpc("tools/list", headers: {})

      expect_unauthorized
      challenge = response.headers["WWW-Authenticate"]
      expect(challenge).to include('resource_metadata="http://localhost/.well-known/oauth-protected-resource/mcp"')
      expect(challenge).to include('scope="read"')
    end
  end

  describe "hosts" do
    it "answers on the production and staging hosts" do
      %w[www.opensplittime.org opensplittime.org staging.opensplittime.org].each do |host|
        host! host
        rpc("tools/list")

        expect(response).to have_http_status(:ok), host
      end
    end

    it "refuses any other host, against DNS rebinding" do
      host! "attacker.example"
      rpc("tools/list")

      expect(response).to have_http_status(:forbidden)
    end
  end

  describe "rate limiting" do
    it "answers 429 once a token passes the limit" do
      allow(Rails.cache).to receive(:increment).and_return(McpController::REQUESTS_PER_MINUTE + 1)

      rpc("tools/list")

      expect(response).to have_http_status(:too_many_requests)
      expect(response.headers["Retry-After"]).to eq("60")
      expect(json.dig("error", "message")).to include("Too many requests")
    end
  end
end
