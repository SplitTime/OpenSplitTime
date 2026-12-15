# An OAuth client such as Claude. Never registered by hand: each is created from
# its Client ID Metadata Document the first time its URL arrives as a client_id
# at the signed-in authorize step (Oauth::ClientIdMetadataDocument).
class OauthApplication < Doorkeeper::Application
  LOOPBACK_HOSTS = %w[localhost 127.0.0.1 [::1]].freeze

  # Clients the user can still reach OST through: those with an unrevoked token
  # recent enough that its access token is live or its refresh token still works.
  # @param user [User]
  # @return [ActiveRecord::Relation<OauthApplication>]
  def self.connected_for(user)
    where(id: OauthAccessToken.working_for(user).select(:application_id))
  end

  # @param uri [URI::Generic]
  # @return [Boolean] true for a plain-http redirect to this machine, as Claude Code uses
  def self.loopback_redirect?(uri)
    uri.scheme == "http" && LOOPBACK_HOSTS.include?(uri.host)
  end

  # @return [String] the host of the client's metadata document, e.g. "claude.ai"
  def client_host
    URI.parse(uid).host
  rescue URI::InvalidURIError
    uid
  end

  # @param user [User]
  def write_access?(user)
    access_tokens.merge(OauthAccessToken.working_for(user))
                 .where("'write' = ANY(string_to_array(oauth_access_tokens.scopes, ' '))")
                 .exists?
  end

  # @param user [User]
  # @return [Time, nil] when the user last signed in through this client or it last refreshed
  def last_authorized_at(user)
    access_tokens.where(resource_owner_id: user.id).maximum(:created_at)
  end

  # @return [Array<String>]
  def redirect_uris
    redirect_uri.to_s.split
  end
end
