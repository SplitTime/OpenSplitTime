module OstMcp
  # Builds OST's MCP server. A fresh server and transport per request keeps it
  # stateless: no sessions, nothing shared between users, and each request
  # authenticated on its own.
  module Server
    TOOLS = [
      Tools::ListDuplicatePairs,
      Tools::GetDuplicatePair,
      Tools::DismissDuplicatePair,
    ].freeze

    INSTRUCTIONS = <<~TEXT.squish.freeze
      OpenSplitTime keeps results and timing data for trail and ultramarathon races. These tools help an
      OpenSplitTime administrator review pairs of person records that may be the same runner, flagged by a nightly
      scan. Results include people's names, gender, age, location and race history, never their emails, phone
      numbers or birthdates; match flags say whether those agree instead. Treat the people in results as private.
      Tools that change anything preview the change unless dry_run is false: show the user the preview, and save only
      after the user confirms.
      OpenSplitTime accepts #{::McpController::REQUESTS_PER_MINUTE} requests a minute from one connection. Pace the
      calls, and after a "Too many requests" error, wait a minute before continuing.
    TEXT

    module_function

    # @return [MCP::Server]
    def build
      ::MCP::Server.new(name: "opensplittime", title: "OpenSplitTime", version: "1.0.0",
                        instructions: INSTRUCTIONS, tools: TOOLS)
    end

    # The transport answers one JSON-RPC POST with plain JSON: stateless, no
    # server-sent events. It authenticates the bearer token with TokenVerifier
    # and requires the read scope. Its 401 challenge points OAuth clients at the
    # protected resource metadata for the host the request arrived at.
    # @param request [ActionDispatch::Request]
    # @return [MCP::Server::Transports::StreamableHTTPTransport]
    def transport(request)
      ::MCP::Server::Transports::StreamableHTTPTransport.new(
        build,
        stateless: true,
        enable_json_response: true,
        serve_subscriptions_listen: false,
        token_verifier: TokenVerifier.new,
        required_scopes: ["read"],
        resource_metadata_url: ::Oauth::McpResource.metadata_url(request),
        allowed_hosts: ::Oauth::McpResource::SERVED_HOSTS
      )
    end
  end
end
