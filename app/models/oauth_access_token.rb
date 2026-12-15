# Access tokens last an hour. Refresh tokens rotate on every refresh, so each is a
# new record, and one left unused for REFRESH_TOKEN_LIFETIME no longer works.
class OauthAccessToken < Doorkeeper::AccessToken
  REFRESH_TOKEN_LIFETIME = 30.days

  # Tokens whose access token is live or whose refresh token still works.
  # @param user [User]
  def self.working_for(user)
    where(resource_owner_id: user.id, revoked_at: nil).where(created_at: REFRESH_TOKEN_LIFETIME.ago..)
  end

  # Doorkeeper's lookup for the refresh grant. A refresh token past its lifetime is
  # treated as unknown, which Doorkeeper answers with invalid_grant.
  # @param refresh_token [String]
  # @return [OauthAccessToken, nil]
  def self.by_refresh_token(refresh_token)
    token = super
    token if token && token.created_at > REFRESH_TOKEN_LIFETIME.ago
  end
end
