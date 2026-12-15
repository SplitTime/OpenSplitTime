# OAuth authorization server for MCP clients such as Claude (#2314). Only the
# authorization code flow with S256 PKCE is enabled. Clients identify themselves
# with a Client ID Metadata Document, resolved at the signed-in authorize step
# (Oauth::AuthorizationsController); there is no dynamic client registration.
Doorkeeper.configure do
  orm :active_record

  # OST's Devise failure app sends signed-out users to the home page, which would
  # strand them there. Send them to the full sign-in page instead, and remember
  # this step so signing in returns to it (Users::SessionsController,
  # ApplicationController#after_sign_in_path_for).
  resource_owner_authenticator do
    next current_user if current_user

    store_location_for(:user, request.fullpath)
    redirect_to new_user_session_path(reason: "oauth")
    nil
  end

  base_controller "ApplicationController"

  application_class "OauthApplication"
  access_token_class "OauthAccessToken"

  grant_flows %w[authorization_code]
  force_pkce
  pkce_code_challenge_methods %w[S256]

  access_token_expires_in 1.hour
  # Refresh tokens rotate on each use and stop working after 30 days unused
  # (OauthAccessToken::REFRESH_TOKEN_LIFETIME).
  use_refresh_token

  hash_token_secrets

  default_scopes :read
  # offline_access grants nothing extra: every client gets refresh tokens.
  # write is granted only when the user ticks it on the consent screen,
  # whatever the client asked for (Oauth::AuthorizationsController).
  optional_scopes :offline_access, :write
  enforce_configured_scopes

  allow_token_introspection false

  # Claude Code redirects to plain http on a loopback address, which RFC 8252 allows.
  force_ssl_in_redirect_uri { |uri| !OauthApplication.loopback_redirect?(uri) }
end

# RFC 8252 lets a native client pick any port on a loopback redirect. Doorkeeper
# ignores the port only for loopback IP addresses, but Claude Code registers
# http://localhost/callback as well as http://127.0.0.1/callback.
module LocalhostLoopbackRedirect
  def loopback_uri?(uri)
    super || uri.host == "localhost"
  end
end

Doorkeeper::OAuth::Helpers::URIChecker.singleton_class.prepend(LocalhostLoopbackRedirect)
