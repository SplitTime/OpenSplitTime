module OstMcp
  module Serializers
    # One of a person's efforts, as their history lists it: which event, when, and how it went.
    module EffortHistorySerializer
      # @param effort [Effort] loaded with Effort.ranking_subquery and its event
      # @param user [User]
      # @return [Hash]
      def self.call(effort, user)
        {
          id: effort.id,
          event_name: effort.event.name,
          event_date: effort.event.scheduled_start_time_local.to_date.iso8601,
          age: EffortSerializer.age(effort, user),
          location: EffortSerializer.location(effort),
          status: EffortSerializer.status(effort),
          overall_place: EffortSerializer.overall_place(effort),
        }
      end
    end
  end
end
