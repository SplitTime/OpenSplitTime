module OstMcp
  module Serializers
    # One of a person's efforts, as their history lists it.
    module EffortHistorySerializer
      # @param effort [Effort] loaded with Effort.ranking_subquery and its event
      # @return [Hash]
      def self.call(effort)
        {
          id: effort.id,
          event_name: effort.event.name,
          event_date: effort.event.scheduled_start_time_local.to_date.iso8601,
          age: effort.age,
          location: effort.flexible_geolocation.presence,
          status: status(effort),
          overall_place: (effort.overall_rank if effort.finished?),
        }
      end

      # @return [String] finished, dropped, in_progress or not_started
      def self.status(effort)
        if effort.finished? then "finished"
        elsif effort.dropped? then "dropped"
        elsif effort.started? then "in_progress"
        else "not_started"
        end
      end
    end
  end
end
