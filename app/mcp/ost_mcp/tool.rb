module OstMcp
  # Base for OST's MCP tools. Each tool runs as the user who owns the token, is
  # authorized with OST's Pundit policies, and is logged with its arguments.
  # Tools that change anything also need the token's write scope.
  class Tool < ::MCP::Tool
    DRY_RUN_PROPERTY = {
      type: "boolean", default: true,
      description: "true to preview without saving (the default); false to save, only after the user confirms.",
    }.freeze

    class << self
      private

      # @return [User] the token's owner (TokenVerifier put their id in the subject)
      def current_user(server_context)
        ::User.find(server_context.auth_info.subject)
      end

      # Records who called which tool with what, but never the results, which hold people's data.
      def log_call(server_context, arguments)
        auth_info = server_context.auth_info
        ::Rails.logger.info(
          "[mcp] tool=#{tool_name} user_id=#{auth_info.subject} token=#{auth_info.client_id} " \
          "arguments=#{arguments.compact.to_json}"
        )
      end

      # @param ids [Array<Integer>]
      # @return [Hash{Integer => Person}] with the counts PersonSummarySerializer needs
      def load_people(ids)
        ::Person.where(id: ids)
                .with_age_and_effort_count
                .with_historical_fact_and_lottery_entrant_counts
                .index_by(&:id)
      end

      # @param user [User]
      # @param record [Object] what Pundit authorizes, e.g. ::DuplicatePersonPair
      # @param query [Symbol] the policy method, e.g. :index?
      def authorized?(user, record, query)
        ::Pundit.policy!(user, record).public_send(query)
      end

      # Answers with the data both as text, for clients that read only text, and as structured content.
      def respond_with(data)
        ::MCP::Tool::Response.new([{ type: "text", text: data.to_json }], structured_content: data)
      end

      def respond_with_error(message)
        ::MCP::Tool::Response.new([{ type: "text", text: message }], error: true)
      end

      def not_authorized
        respond_with_error("Your OpenSplitTime account does not have access to this.")
      end

      # Every token can read. A write tool checks this first and answers with
      # read_only when it is false, as a tool error the assistant can explain,
      # rather than failing the whole JSON-RPC request.
      def write_access?(server_context)
        server_context.auth_info.scope?("write")
      end

      def read_only
        respond_with_error(
          "This connection to OpenSplitTime is read-only, so it can't make changes. To allow changes, disconnect " \
          "this app under Settings > Connected Apps in OpenSplitTime, connect again and tick the box to let it " \
          "make changes, or, for a personal API token, create one with read and write access under Settings > " \
          "API Tokens."
        )
      end
    end
  end
end
