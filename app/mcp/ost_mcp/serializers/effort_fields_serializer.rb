module OstMcp
  module Serializers
    # The fields every tool gives for an effort, whatever else it lists with them: the age and location as entered,
    # and how the effort went.
    module EffortFieldsSerializer
      # @param effort [Effort] loaded with Effort.ranking_subquery for a finisher's place
      # @return [Hash]
      def self.call(effort)
        {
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
