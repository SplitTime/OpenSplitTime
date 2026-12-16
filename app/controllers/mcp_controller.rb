# OST's MCP endpoint, for AI assistants such as Claude. The MCP SDK's transport
# handles the protocol and the bearer token (see OstMcp::Server). Each POST is
# self-contained and answered with plain JSON.
class McpController < ActionController::API
  REQUESTS_PER_MINUTE = 60
  # Its length also appears in words, as "a minute", in the 429 message below and
  # in OstMcp::Server::INSTRUCTIONS; update those along with it.
  WINDOW = 1.minute

  # Counted per token (hashed), so one assistant's burst doesn't slow another's.
  rate_limit to: REQUESTS_PER_MINUTE,
             within: WINDOW,
             by: -> { ::Digest::SHA256.hexdigest(request.authorization.to_s) },
             with: -> { rate_limited },
             store: ::Rails.cache

  # GET, POST and DELETE /mcp. The transport answers GET and DELETE itself, since
  # a stateless server has no streams or sessions to open or end.
  def handle
    status, headers, body = ::OstMcp::Server.transport(request).handle_request(request)

    headers.each { |name, value| response.set_header(name, value) }
    self.status = status
    self.response_body = body
  end

  private

  # Retry-After is the whole window, the longest a client could have to wait.
  def rate_limited
    response.set_header("Retry-After", WINDOW.to_i.to_s)
    render status: :too_many_requests, json: {
      jsonrpc: "2.0", id: nil,
      error: { code: -32_000, message: "Too many requests. Wait a minute and try again." },
    }
  end
end
