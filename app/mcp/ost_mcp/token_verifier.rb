module OstMcp
  # Lets the MCP SDK's transport accept OST's two kinds of bearer token: personal
  # API tokens, which start with ApiToken::PREFIX, and OAuth access tokens a user
  # authorized for a client such as Claude. The transport calls #verify on every
  # request and answers a rejection with 401 and a WWW-Authenticate challenge.
  # The returned AccessToken reaches tools as `server_context.auth_info`, with the
  # user's id as its subject.
  class TokenVerifier < ::MCP::Server::OAuth::TokenVerifier
    InvalidToken = ::MCP::Server::OAuth::InvalidTokenError

    # @param token [String] the raw bearer token
    # @return [MCP::Server::OAuth::AccessToken]
    # @raise [MCP::Server::OAuth::InvalidTokenError] for an unknown, revoked or expired
    #   token, or a user /mcp doesn't serve. The messages reach the client in a
    #   header, so they carry no token data.
    def verify(token)
      token.start_with?(::ApiToken::PREFIX) ? verify_api_token(token) : verify_oauth_token(token)
    end

    private

    def verify_api_token(token)
      api_token = ::ApiToken.authenticate(token)
      raise InvalidToken, "The API token is invalid, revoked or expired." unless api_token
      # Tokens limited to one event group are for posting raw times, not for MCP.
      raise InvalidToken, "This API token is limited to one event group." if api_token.event_group_id

      check_user!(api_token.user)
      api_token.touch_last_used!
      ::MCP::Server::OAuth::AccessToken.new(
        token: "api_token:#{api_token.id}",
        client_id: "api_token:#{api_token.id}",
        subject: api_token.user_id.to_s,
        scopes: api_token.scopes,
        expires_at: api_token.expires_at&.to_i
      )
    end

    # OST's authorization server issues tokens only for this endpoint, so every
    # live OAuth token's audience is /mcp.
    def verify_oauth_token(token)
      oauth_token = ::OauthAccessToken.by_token(token)
      raise InvalidToken, "The access token is invalid, revoked or expired." unless oauth_token&.accessible?

      user = ::User.find_by(id: oauth_token.resource_owner_id)
      raise InvalidToken, "The access token is invalid, revoked or expired." unless user

      check_user!(user)
      # As Doorkeeper's own resource protection does: once the client uses the
      # access token from its last refresh, the refresh token it exchanged stops working.
      oauth_token.revoke_previous_refresh_token!
      ::MCP::Server::OAuth::AccessToken.new(
        token: "oauth_token:#{oauth_token.id}",
        client_id: oauth_token.application.uid,
        subject: oauth_token.resource_owner_id.to_s,
        scopes: oauth_token.scopes.to_a,
        expires_at: (oauth_token.created_at + oauth_token.expires_in.seconds).to_i
      )
    end

    def check_user!(user)
      raise InvalidToken, "OpenSplitTime's MCP server is limited to administrators for now." unless user.admin?
    end
  end
end
