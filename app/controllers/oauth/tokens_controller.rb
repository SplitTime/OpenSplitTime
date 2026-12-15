module Oauth
  # Doorkeeper's token endpoint, refusing any `resource` other than the MCP
  # endpoint (RFC 8707). Clients send `resource` on the code exchange and refreshes.
  class TokensController < ::Doorkeeper::TokensController
    before_action :refuse_other_resources, only: :create

    private

    def refuse_other_resources
      resource = params[:resource]
      return if resource.blank? || ::Oauth::McpResource.matches?(resource, request)

      render json: { error: "invalid_target",
                     error_description: "OpenSplitTime issues tokens only for its MCP endpoint." },
             status: :bad_request
    end
  end
end
