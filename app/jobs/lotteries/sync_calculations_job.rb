module Lotteries
  class SyncCalculationsJob < ApplicationJob
    include FlashBroadcastable

    queue_as :default

    def perform(lottery, current_user:)
      set_current_user(current_user: current_user)

      result = Lotteries::SyncCalculations.perform!(lottery)
      broadcast_flash([lottery, :sync_calculations], message: success_message(result))
    rescue StandardError => e
      broadcast_flash([lottery, :sync_calculations], message: failure_message(e), level: :danger)
      raise
    end

    private

    def success_message(result)
      "Sync complete: #{entrants_and_tickets(result)} " \
        "(#{result.added_count} added, #{result.removed_count} removed)."
    end

    def entrants_and_tickets(result)
      "#{result.entrants_count.to_fs(:delimited)} #{'entrant'.pluralize(result.entrants_count)} with " \
        "#{result.tickets_count.to_fs(:delimited)} #{'ticket'.pluralize(result.tickets_count)}"
    end

    def failure_message(error)
      if error.is_a?(Lotteries::SyncCalculations::SetupError)
        "Sync failed: #{error.message}"
      else
        "Sync failed unexpectedly. No entrants were changed, and the error has been reported."
      end
    end
  end
end
