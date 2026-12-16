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

      # @param ids [Array<Integer>] person ids
      # @return [Hash{Symbol => Hash{Integer => Array}}] each person's efforts, lottery entries and historical facts
      def load_histories(ids)
        {
          efforts: ::Effort.where(person_id: ids).ranking_subquery.includes(:event).group_by(&:person_id),
          lottery_entries: ::LotteryEntrant.where(person_id: ids).includes(division: :lottery).group_by(&:person_id),
          historical_facts: ::HistoricalFact.where(person_id: ids).includes(:organization).group_by(&:person_id),
        }
      end

      # A person's summary with their efforts, lottery entries and historical facts, each newest first.
      #
      # @param person [Person] as load_people returns it
      # @param records [Hash] from load_histories
      # @param user [User]
      # @return [Hash]
      def person_with_history(person, records, user)
        efforts = records[:efforts].fetch(person.id, []).sort_by { |effort| effort.event.scheduled_start_time }
        entries = records[:lottery_entries].fetch(person.id, [])
                                           .sort_by { |entrant| entrant.division.lottery.scheduled_start_date }
        facts = records[:historical_facts].fetch(person.id, []).sort_by { |fact| [-fact.year.to_i, fact.kind] }

        ::OstMcp::Serializers::PersonSummarySerializer.call(person, user).merge(
          efforts: efforts.reverse.map { |effort| ::OstMcp::Serializers::EffortHistorySerializer.call(effort) },
          lottery_entries: entries.reverse.map do |entrant|
            ::OstMcp::Serializers::LotteryEntrySerializer.call(entrant)
          end,
          historical_facts: facts.map { |fact| ::OstMcp::Serializers::HistoricalFactSerializer.call(fact) },
        )
      end

      # Runs the block with PaperTrail recording the user as whodunnit, since McpController doesn't.
      def as_user(user, &)
        ::PaperTrail.request(whodunnit: user.id.to_s, &)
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
