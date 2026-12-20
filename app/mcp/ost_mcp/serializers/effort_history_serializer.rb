module OstMcp
  module Serializers
    # One of a person's efforts, as their history lists it: which event, when, and the effort's own fields.
    module EffortHistorySerializer
      # @param effort [Effort] loaded with Effort.ranking_subquery and its event
      # @return [Hash]
      def self.call(effort)
        {
          id: effort.id,
          event_name: effort.event.name,
          event_date: effort.event.scheduled_start_time_local.to_date.iso8601,
          **EffortFieldsSerializer.call(effort),
        }
      end
    end
  end
end
