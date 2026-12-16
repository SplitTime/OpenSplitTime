require "rails_helper"

RSpec.describe "OAuth sign-in for MCP clients" do
  include Warden::Test::Helpers

  let(:user) { users(:admin_user) }
  let(:client_id) { "https://claude.ai/oauth/mcp-client-metadata" }
  let(:redirect_uri) { "https://claude.ai/api/mcp/auth_callback" }
  let(:redirect_uris) { [redirect_uri] }
  let(:resource) { "http://www.example.com/mcp" }
  let(:code_verifier) { SecureRandom.urlsafe_base64(48) }
  let(:code_challenge) { Base64.urlsafe_encode64(Digest::SHA256.digest(code_verifier), padding: false) }

  before do
    allow(Oauth::ClientIdMetadataDocument::Fetcher).to receive(:call) do
      { client_id: client_id, client_name: "Claude", redirect_uris: redirect_uris }.to_json
    end
  end

  after { Warden.test_reset! }

  def authorize_params(**overrides)
    { client_id: client_id,
      redirect_uri: redirect_uri,
      response_type: "code",
      state: "xyz",
      code_challenge: code_challenge,
      code_challenge_method: "S256",
      scope: "read",
      resource: resource,
      **overrides }
  end

  def redirect_params
    Rack::Utils.parse_query(URI.parse(response.location).query)
  end

  # Signs in, consents, and returns the authorization code from the redirect.
  def authorization_code(**overrides)
    login_as user, scope: :user
    post oauth_authorization_path, params: authorize_params(**overrides)
    expect(response).to have_http_status(:redirect)
    redirect_params.fetch("code")
  end

  def exchange(code, **overrides)
    post oauth_token_path, params: { grant_type: "authorization_code",
                                     code: code,
                                     client_id: client_id,
                                     redirect_uri: redirect_uri,
                                     code_verifier: code_verifier,
                                     resource: resource,
                                     **overrides }
  end

  def refresh(refresh_token)
    post oauth_token_path, params: { grant_type: "refresh_token",
                                     refresh_token: refresh_token,
                                     client_id: client_id,
                                     resource: resource }
  end

  describe "GET /.well-known/oauth-authorization-server" do
    it "describes the authorization server as MCP clients need" do
      get oauth_authorization_server_metadata_path

      expect(response.parsed_body).to include(
        "issuer" => "http://www.example.com",
        "authorization_endpoint" => "http://www.example.com/oauth/authorize",
        "token_endpoint" => "http://www.example.com/oauth/token",
        "revocation_endpoint" => "http://www.example.com/oauth/revoke",
        "code_challenge_methods_supported" => ["S256"],
        "token_endpoint_auth_methods_supported" => ["none"],
        "grant_types_supported" => %w[authorization_code refresh_token],
        "scopes_supported" => %w[read offline_access write],
        "client_id_metadata_document_supported" => true,
        "authorization_response_iss_parameter_supported" => true,
      )
      expect(response.parsed_body).not_to have_key("registration_endpoint")
    end
  end

  describe "GET /.well-known/oauth-protected-resource" do
    it "describes the MCP endpoint at the path-inserted and root well-known URLs" do
      [mcp_protected_resource_metadata_path, "/.well-known/oauth-protected-resource"].each do |path|
        get path

        expect(response.parsed_body).to eq(
          "resource" => "http://www.example.com/mcp",
          "authorization_servers" => ["http://www.example.com"],
          "scopes_supported" => %w[read write],
          "bearer_methods_supported" => ["header"],
          "resource_name" => "OpenSplitTime",
        )
      end
    end
  end

  describe "GET /oauth/authorize" do
    it "sends a signed-out user to the full sign-in page, remembering where to return" do
      get oauth_authorization_path, params: authorize_params

      expect(response).to redirect_to(new_user_session_path(reason: "oauth"))
      expect(session["user_return_to"]).to start_with("/oauth/authorize?")
    end

    it "asks a signed-in admin to consent, naming the client and where the user will be sent" do
      login_as user, scope: :user
      get oauth_authorization_path, params: authorize_params

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Connect Claude to OpenSplitTime?", "claude.ai", "See OpenSplitTime information")
      expect(response.body).to include("If someone sent you this link, choose Deny")
      expect(response.body).not_to include("finishes on your own computer")
    end

    it "submits Allow and Deny as ordinary forms, so the browser follows the redirect to the client itself" do
      login_as user, scope: :user
      get oauth_authorization_path, params: authorize_params

      forms = response.parsed_body.css("form[action=\"/oauth/authorize\"]")
      expect(forms.size).to eq(2)
      expect(forms.pluck("data-turbo")).to all(eq("false"))
    end

    it "requires PKCE" do
      login_as user, scope: :user
      get oauth_authorization_path, params: authorize_params.except(:code_challenge, :code_challenge_method)

      expect(response.body).not_to include("Connect Claude to OpenSplitTime?")
    end

    it "refuses a resource other than the MCP endpoint" do
      login_as user, scope: :user
      get oauth_authorization_path, params: authorize_params(resource: "https://elsewhere.example/mcp")

      expect(response).to have_http_status(:bad_request)
      expect(response.body).to include("This connection can&#39;t be made")
    end

    it "accepts production's MCP URL as the resource" do
      login_as user, scope: :user
      get oauth_authorization_path, params: authorize_params(resource: "https://www.opensplittime.org/mcp")

      expect(response).to have_http_status(:ok)
    end

    it "answers a malformed resource with 400, not an error" do
      login_as user, scope: :user
      get oauth_authorization_path, params: authorize_params(resource: "//www.example.com/mcp")

      expect(response).to have_http_status(:bad_request)
    end

    it "never fetches a client_id from an untrusted host" do
      login_as user, scope: :user
      get oauth_authorization_path, params: authorize_params(client_id: "https://evil.example/client.json")

      expect(response.body).not_to include("Connect")
      expect(Oauth::ClientIdMetadataDocument::Fetcher).not_to have_received(:call)
    end

    it "asks the user to try again when the client's document can't be fetched" do
      allow(Oauth::ClientIdMetadataDocument::Fetcher)
        .to receive(:call).and_raise(Oauth::ClientIdMetadataDocument::Fetcher::Error, "timeout")
      login_as user, scope: :user
      get oauth_authorization_path, params: authorize_params

      expect(response).to have_http_status(:service_unavailable)
      expect(response.body).to include("Couldn&#39;t reach claude.ai")
    end

    it "refuses a client whose document is invalid" do
      allow(Oauth::ClientIdMetadataDocument::Fetcher).to receive(:call).and_return("<html>")
      login_as user, scope: :user
      get oauth_authorization_path, params: authorize_params

      expect(response).to have_http_status(:unauthorized)
      expect(response.body).not_to include("Connect Claude")
    end

    it "refuses an admin who is impersonating another user, before fetching anything" do
      login_as user, scope: :user
      post admin_impersonate_start_path(users(:third_user))

      get oauth_authorization_path, params: authorize_params

      expect(response).to have_http_status(:forbidden)
      expect(response.body).to include("Stop impersonating to connect an app")
      expect(Oauth::ClientIdMetadataDocument::Fetcher).not_to have_received(:call)
    end

    it "refuses a non-admin, issuing no code" do
      login_as users(:third_user), scope: :user
      get oauth_authorization_path, params: authorize_params

      expect(response).to have_http_status(:forbidden)
      expect(response.body).to include("limited to administrators")

      post oauth_authorization_path, params: authorize_params
      expect(response).to have_http_status(:forbidden)
      expect(Doorkeeper::AccessGrant.count).to eq(0)
    end

    context "with write access" do
      def granted_scope(**overrides)
        exchange(authorization_code(**overrides))
        response.parsed_body.fetch("scope")
      end

      it "offers the choice, unticked when the client asked only to read" do
        login_as user, scope: :user
        get oauth_authorization_path, params: authorize_params

        checkbox = response.parsed_body.at_css("input[type=checkbox][name=allow_write]")
        expect(checkbox["form"]).to eq("allow_form")
        expect(checkbox["checked"]).to be_nil
        expect(checkbox.parent.text.squish).to include("Also let it make changes in OpenSplitTime")
      end

      it "ticks the choice when the client asked to write" do
        login_as user, scope: :user
        get oauth_authorization_path, params: authorize_params(scope: "read write")

        expect(response.parsed_body.at_css("input[name=allow_write]")["checked"]).to eq("checked")
      end

      it "grants write when the user ticks the box, even if the client asked only to read" do
        expect(granted_scope(allow_write: "1")).to eq("read write")
      end

      it "withholds write when the user leaves the box unticked, even if the client asked for it" do
        expect(granted_scope(scope: "read write offline_access")).to eq("read offline_access")
      end

      it "keeps write through a refresh" do
        exchange(authorization_code(allow_write: "1"))
        refresh(response.parsed_body.fetch("refresh_token"))

        expect(response.parsed_body.fetch("scope")).to eq("read write")
      end
    end

    context "with Claude Code's loopback redirect on a port it picked" do
      let(:redirect_uris) { ["http://localhost/callback", "http://127.0.0.1/callback"] }
      let(:redirect_uri) { "http://localhost:43117/callback" }

      it "accepts it and warns that the connection finishes on this computer" do
        login_as user, scope: :user
        get oauth_authorization_path, params: authorize_params

        expect(response.body).to include("Connect Claude to OpenSplitTime?", "finishes on your own computer")
      end
    end

    context "with a client that lists both an https and a loopback redirect" do
      let(:redirect_uris) { ["https://claude.ai/api/mcp/auth_callback", "http://localhost/callback"] }

      it "warns only when this request's redirect is the loopback one" do
        login_as user, scope: :user
        get oauth_authorization_path, params: authorize_params
        expect(response.body).not_to include("finishes on your own computer")

        get oauth_authorization_path, params: authorize_params(redirect_uri: "http://localhost:5555/callback")
        expect(response.body).to include("finishes on your own computer")
      end
    end
  end

  describe "the redirect back to the client" do
    it "carries the code, the state, and the issuer (RFC 9207)" do
      authorization_code

      expect(response.location).to start_with(redirect_uri)
      expect(redirect_params).to include("state" => "xyz", "iss" => "http://www.example.com")
    end

    it "carries the issuer when the user denies, too" do
      login_as user, scope: :user
      get oauth_authorization_path, params: authorize_params
      delete oauth_authorization_path, params: authorize_params

      expect(redirect_params).to include("error" => "access_denied", "iss" => "http://www.example.com")
    end
  end

  describe "the app-connected email" do
    def connected_mail_args
      job = enqueued_jobs.find { |j| j["arguments"][0..1] == ["AccountSecurityMailer", "app_connected"] }
      ActiveJob::Arguments.deserialize(job["arguments"]).last.fetch(:args)
    end

    it "emails the user when they allow the app, naming it and the access granted" do
      expect { authorization_code(allow_write: "1") }
        .to have_enqueued_mail(AccountSecurityMailer, :app_connected).once

      connected_user, application, options = connected_mail_args
      expect(connected_user).to eq(user)
      expect(application.uid).to eq(client_id)
      expect(options).to eq(loopback: false, write: true)
    end

    it "says the app can only read when the user leaves write unticked" do
      authorization_code(scope: "read write")

      expect(connected_mail_args.last).to include(write: false)
    end

    context "with Claude Code's loopback redirect" do
      let(:redirect_uris) { ["http://localhost/callback"] }
      let(:redirect_uri) { "http://localhost:43117/callback" }

      it "says the app connected on the user's own computer" do
        authorization_code

        expect(connected_mail_args.last).to include(loopback: true)
      end
    end

    it "sends nothing when the user denies, or on the code exchange and refresh" do
      login_as user, scope: :user
      expect { delete oauth_authorization_path, params: authorize_params }
        .not_to have_enqueued_mail(AccountSecurityMailer, :app_connected)

      code = authorization_code
      expect do
        exchange(code)
        refresh(response.parsed_body.fetch("refresh_token"))
      end.not_to have_enqueued_mail(AccountSecurityMailer, :app_connected)
    end
  end

  describe "signing in from the authorize step" do
    let(:credentials) { { user: { email: user.email, password: "password" } } }

    it "explains why the user is being asked to sign in" do
      get new_user_session_path(reason: "oauth")

      expect(response.body).to include(I18n.t("users.sessions.oauth_sign_in_required"))
    end

    it "returns an email sign-in to the consent screen" do
      get oauth_authorization_path, params: authorize_params
      post user_session_path, params: credentials

      expect(response.media_type).to eq("text/vnd.turbo-stream.html")
      visit = Nokogiri::HTML.fragment(response.body).at_css("turbo-stream[action=visit]")
      expect(visit["href"]).to start_with("/oauth/authorize?")
      expect(Rack::Utils.parse_query(URI.parse(visit["href"]).query)).to include("client_id" => client_id)
      expect(session["user_return_to"]).to be_nil
    end

    it "leaves an ordinary sign-in alone" do
      post user_session_path, params: credentials

      expect(response.body).not_to include("action=\"visit\"")
    end
  end

  describe "the code exchange and refresh" do
    it "issues an hour-long access token and a refresh token for the signed-in user" do
      exchange(authorization_code)

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body).to include("token_type" => "Bearer", "expires_in" => 3600, "scope" => "read")
      token = OauthAccessToken.by_token(response.parsed_body.fetch("access_token"))
      expect(token.resource_owner_id).to eq(user.id)
    end

    it "stores tokens only as digests" do
      exchange(authorization_code)
      plaintext = response.parsed_body.fetch("access_token")

      expect(OauthAccessToken.where(token: plaintext)).to be_empty
    end

    it "keeps the authorization code and PKCE verifier out of the request log" do
      log = StringIO.new
      original = ActionController::Base.logger
      ActionController::Base.logger = ActiveSupport::Logger.new(log)
      begin
        code = authorization_code
        exchange(code)
      ensure
        ActionController::Base.logger = original
      end

      expect(response).to have_http_status(:ok)
      expect(log.string).to include("Redirected to [FILTERED]")
      expect(log.string).not_to include(code, code_verifier)
    end

    it "refuses the exchange without the right code_verifier" do
      exchange(authorization_code, code_verifier: "wrong")

      expect(response.parsed_body["error"]).to eq("invalid_grant")
    end

    it "never fetches a client document at the public token endpoint" do
      post oauth_token_path, params: { grant_type: "authorization_code",
                                       code: "x",
                                       code_verifier: code_verifier,
                                       client_id: "https://claude.ai/oauth/never-seen",
                                       redirect_uri: redirect_uri }

      expect(response.parsed_body["error"]).to eq("invalid_client")
      expect(Oauth::ClientIdMetadataDocument::Fetcher).not_to have_received(:call)
    end

    it "refuses the exchange for another resource" do
      exchange(authorization_code, resource: "https://elsewhere.example/mcp")

      expect(response).to have_http_status(:bad_request)
      expect(response.parsed_body["error"]).to eq("invalid_target")
    end

    it "rotates the refresh token" do
      exchange(authorization_code)
      first_refresh = response.parsed_body.fetch("refresh_token")

      refresh(first_refresh)

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body.fetch("refresh_token")).not_to eq(first_refresh)
    end

    it "stops refreshing after 30 days without use" do
      exchange(authorization_code)
      refresh_token = response.parsed_body.fetch("refresh_token")

      travel(31.days) { refresh(refresh_token) }

      expect(response.parsed_body["error"]).to eq("invalid_grant")
    end
  end

  describe "ChatGPT" do
    # ChatGPT's real document, as served at its client_id URL. It prefers private_key_jwt but also supports none,
    # which is all OST advertises.
    let(:client_id) { "https://chatgpt.com/oauth/client.json" }
    let(:redirect_uri) { "https://chatgpt.com/connector_platform_oauth_redirect" }

    before do
      allow(Oauth::ClientIdMetadataDocument::Fetcher).to receive(:call) do
        { client_id: client_id, client_uri: "https://chatgpt.com/", redirect_uris: [redirect_uri],
          token_endpoint_auth_method: "private_key_jwt", token_endpoint_auth_methods_supported: %w[none private_key_jwt],
          grant_types: %w[authorization_code refresh_token urn:ietf:params:oauth:grant-type:jwt-bearer],
          response_types: ["code"], client_name: "ChatGPT", token_endpoint_auth_signing_alg: "RS256",
          jwks_uri: "https://chatgpt.com/oauth/jwks.json" }.to_json
      end
    end

    it "asks for consent, listing read access even when ChatGPT asks only for offline_access" do
      login_as user, scope: :user
      get oauth_authorization_path, params: authorize_params(scope: "offline_access")

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Connect ChatGPT to OpenSplitTime?", "chatgpt.com",
                                       "See OpenSplitTime information", "Stay connected until you disconnect it")
    end

    it "saves ChatGPT as a public client" do
      authorization_code

      expect(OauthApplication.find_by(uid: client_id))
        .to have_attributes(name: "ChatGPT", confidential: false, redirect_uris: [redirect_uri])
    end

    it "issues tokens for read and offline_access, and refreshes them" do
      exchange(authorization_code(scope: "read offline_access"))
      expect(response).to have_http_status(:ok)
      expect(response.parsed_body).to include("scope" => "read offline_access")

      refresh(response.parsed_body.fetch("refresh_token"))
      expect(response).to have_http_status(:ok)
      expect(response.parsed_body.fetch("access_token")).to be_present
    end
  end

  describe "log filtering" do
    let(:filter) { ActiveSupport::ParameterFilter.new(Rails.application.config.filter_parameters) }

    it "filters OAuth codes and PKCE verifiers, but not other names containing code" do
      filtered = filter.filter("code" => "abc", "code_verifier" => "def", "zip_code" => "84101", "code_challenge" => "x")

      expect(filtered).to eq("code" => "[FILTERED]",
                             "code_verifier" => "[FILTERED]",
                             "zip_code" => "84101",
                             "code_challenge" => "x")
    end
  end
end
