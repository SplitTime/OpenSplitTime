module Oauth
  # OAuth 2.0 Protected Resource Metadata (RFC 9728) for the MCP endpoint. Clients
  # that don't get a pointer from a 401 probe /.well-known/oauth-protected-resource/mcp
  # and then the root path, so both serve it. offline_access is left out of
  # scopes_supported, as the MCP authorization spec asks.
  class ProtectedResourceMetadataController < ::ActionController::API
    def show
      render json: {
        resource: ::Oauth::McpResource.url(request),
        authorization_servers: [request.base_url],
        scopes_supported: ::Doorkeeper.config.scopes.to_a - ["offline_access"],
        bearer_methods_supported: ["header"],
        resource_name: "OpenSplitTime",
      }
    end
  end
end
