module OstMcp
  module Serializers
    # One lottery a person entered. Never the entrant's contact details or birthdate.
    module LotteryEntrySerializer
      # @param entrant [LotteryEntrant] loaded with its division and lottery
      # @return [Hash]
      def self.call(entrant)
        lottery = entrant.division.lottery
        {
          lottery_name: lottery.name,
          division_name: entrant.division.name,
          lottery_date: lottery.scheduled_start_date&.iso8601,
          withdrawn: entrant.withdrawn,
        }
      end
    end
  end
end
