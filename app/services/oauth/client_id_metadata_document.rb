module Oauth
  # Resolves an OAuth client that identifies itself with a Client ID Metadata
  # Document: its client_id is an HTTPS URL, and the JSON there names the client
  # and lists its redirect URIs. Every client is treated as public (PKCE, no client
  # authentication at the token endpoint), even when its document prefers another
  # method, as ChatGPT's prefers private_key_jwt: it also supports none, which is
  # all OST's metadata advertises.
  #
  # Only client_ids on TRUSTED_HOSTS are accepted, which also bounds what OST ever
  # fetches. Documents are fetched only at the signed-in authorize step, the first
  # time a client_id arrives and again once REFRESH_AFTER has passed. If a refresh
  # fails, the last valid copy keeps working.
  #
  # @see https://datatracker.ietf.org/doc/draft-ietf-oauth-client-id-metadata-document/
  class ClientIdMetadataDocument
    TRUSTED_HOSTS = %w[claude.ai chatgpt.com].freeze
    REFRESH_AFTER = 1.day
    MAX_NAME_LENGTH = 100

    # Fetches over HTTPS with no redirects, short timeouts, and a size limit.
    # Separate so specs can stub the network.
    module Fetcher
      MAX_BYTES = 5_120
      TIMEOUT_SECONDS = 3

      class Error < StandardError
      end

      # @param uri [URI::HTTPS]
      # @return [String] the response body
      # @raise [Error] on a non-200 response, an oversized body, or a network failure
      def self.call(uri)
        Net::HTTP.start(uri.host, uri.port, use_ssl: true,
                                            open_timeout: TIMEOUT_SECONDS,
                                            read_timeout: TIMEOUT_SECONDS) do |http|
          read(http, uri)
        end
      rescue Timeout::Error, SystemCallError, SocketError, IOError, OpenSSL::SSL::SSLError,
             Net::HTTPBadResponse, Net::ProtocolError => e
        raise Error, "#{e.class}: #{e.message}"
      end

      def self.read(http, uri)
        body = +""
        http.request(Net::HTTP::Get.new(uri, "Accept" => "application/json")) do |response|
          raise Error, "HTTP #{response.code}" unless response.is_a?(Net::HTTPOK)

          response.read_body do |chunk|
            body << chunk
            raise Error, "larger than #{MAX_BYTES} bytes" if body.bytesize > MAX_BYTES
          end
        end
        body
      end
      private_class_method :read
    end

    # @param uid [#to_s] a client_id as the client sent it
    # @return [Boolean] true for an https URL with a path on a trusted host, without credentials, a port, or a fragment
    def self.client_id?(uid)
      uri = URI.parse(uid.to_s)
      uri.is_a?(URI::HTTPS) && TRUSTED_HOSTS.include?(uri.host) && uri.port == 443 && uri.path.length > 1 &&
        uri.userinfo.nil? && uri.fragment.nil?
    rescue URI::InvalidURIError
      false
    end

    # :unreachable when the document could not be fetched (worth retrying), or
    # :invalid when it was fetched but can't be used. Nil after a success.
    attr_reader :client_id, :failure

    # @param client_id [String] a URL for which .client_id? is true
    def initialize(client_id)
      @client_id = client_id
    end

    # @return [OauthApplication, nil] the client, created or refreshed from its
    #   document as needed, or nil when it has never been fetched successfully
    def application
      existing = OauthApplication.find_by(uid: client_id)
      return existing if existing && !stale?(existing)

      save_from_document(existing || OauthApplication.new(uid: client_id)) || existing
    rescue ActiveRecord::RecordNotUnique
      OauthApplication.find_by(uid: client_id)
    end

    private

    # A client saved before a scope was added is refreshed at once, so it may ask for that scope.
    def stale?(application)
      application.metadata_fetched_at.nil? || application.metadata_fetched_at < REFRESH_AFTER.ago ||
        application.scopes.to_s != Doorkeeper.config.scopes.to_s
    end

    # @return [OauthApplication, nil]
    def save_from_document(application)
      metadata = fetch_metadata
      return unless metadata

      application.assign_attributes(
        name: metadata.fetch("client_name").strip.truncate(MAX_NAME_LENGTH),
        redirect_uri: metadata.fetch("redirect_uris").join("\n"),
        confidential: false,
        scopes: Doorkeeper.config.scopes.to_s,
        metadata_fetched_at: Time.current,
      )
      return application if application.save

      # Doorkeeper rejected its redirect URIs. The caller falls back to the last
      # good copy, so it must not keep the rejected values.
      @failure = :invalid
      application.reload if application.persisted?
      nil
    end

    # @return [Hash, nil]
    def fetch_metadata
      metadata = JSON.parse(Fetcher.call(URI.parse(client_id)))
      return metadata if usable?(metadata)

      @failure = :invalid
      nil
    rescue JSON::ParserError
      @failure = :invalid
      nil
    rescue Fetcher::Error
      @failure = :unreachable
      nil
    end

    def usable?(metadata)
      return false unless metadata.is_a?(Hash) && metadata["client_id"] == client_id
      return false unless metadata["client_name"].is_a?(String) && metadata["client_name"].present?

      redirect_uris = metadata["redirect_uris"]
      redirect_uris.is_a?(Array) && redirect_uris.any? && redirect_uris.all?(String)
    end
  end
end
