module Lotteries
  class DrawAllTicketsJob < ApplicationJob
    queue_as :default

    def perform(division, current_user: nil)
      set_current_user(current_user: current_user)
      if division.lottery.simulation_in_progress?
        return broadcast_flash(division, :danger,
                               Lottery::SIMULATION_IN_PROGRESS_MESSAGE)
      end

      loop do
        break if division.full? || division.all_entrants_drawn?

        result = division.draw_ticket!
        break if result.nil?
      end

      broadcast_completion_flash(division)
    end

    private

    def broadcast_completion_flash(division)
      message = if division.full?
                  "All accepted and waitlisted slots have been filled for #{division.name}."
                else
                  "No more eligible entrants to draw for #{division.name}."
                end

      broadcast_flash(division, :success, message)
    end

    def broadcast_flash(division, level, message)
      Turbo::StreamsChannel.broadcast_replace_to(
        division, :lottery_draws_admin,
        target: "flash",
        partial: "layouts/broadcast_flash",
        locals: { level: level, message: message }
      )
    end
  end
end
