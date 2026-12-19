module LotterySimulations
  class Runner
    include ::Interactors::Errors

    UPDATE_INTERVAL = 5

    # @param [::LotterySimulationRun] simulation_run
    # @return [Integer]
    def self.perform!(simulation_run)
      new(simulation_run).perform!
    end

    def initialize(simulation_run)
      @simulation_run = simulation_run
      @simulation = nil
      @errors = []
      @claimed = false
    end

    # @return [Integer]
    def perform!
      return requested_count if simulation_run.canceled_in_database?

      start_simulation_run
      claim_lottery
      run_simulations if claimed
      fail_and_report_errors! if errors.present?
      requested_count
    rescue StandardError => e
      errors << simulation_crashed_error(e)
      fail_and_report_errors!
      raise
    ensure
      delete_all_draws! if claimed
    end

    private

    attr_reader :simulation_run, :errors, :claimed
    attr_accessor :simulation

    delegate :lottery, :requested_count, to: :simulation_run
    delegate :divisions, :draws, :entrants, :tickets, to: :lottery

    def start_simulation_run
      simulation_run.start!
      simulation_run.set_context!
    end

    # The lock serializes runs starting at the same moment, so only one of them can claim the lottery's draws
    def claim_lottery
      lottery.with_lock do
        validate_lottery_state
        next if errors.present? || simulation_run.canceled_in_database?

        simulation_run.processing!
        @claimed = true
      end
    end

    def run_simulations
      PaperTrail.request(enabled: false) do
        requested_count.times do
          break if simulation_run.canceled_in_database?

          simulate_lottery
          save_simulation!
          delete_all_draws!
        end
      end

      simulation_run.finished! if errors.empty? && !simulation_run.canceled_in_database?
    end

    def fail_and_report_errors!
      simulation_run.update(status: :failed, error_message: errors.to_json)
    end

    def simulation_crashed_error(error)
      { title: "Simulation run failed", detail: { messages: ["#{error.class}: #{error.message}"] } }
    end

    def simulate_lottery
      simulate_lottery_draws!
      build_simulation_from_draws
    end

    def save_simulation!
      if simulation.save
        simulation_run.increment(:success_count)
      else
        simulation_run.increment(:failure_count)
        errors << simulation.errors.full_messages
      end

      simulation_run.set_elapsed_time!
    end

    def delete_all_draws!
      lottery.delete_all_draws!
    end

    def simulate_lottery_draws!
      draw_pre_selected_entrants
      draw_random_tickets
    end

    def build_simulation_from_draws
      self.simulation = simulation_run.simulations.new
      simulation.build
    end

    def draw_pre_selected_entrants
      lottery.entrants.pre_selected.each(&:draw_ticket!)
      simulation_run.set_elapsed_time!
    end

    def draw_random_tickets
      divisions.each do |division|
        slots_available = division.maximum_slots - division.draws.count
        undrawn_entrant_count = division.entrants.not_drawn.count
        ticket_count_needed = [slots_available, undrawn_entrant_count].min

        ticket_count_needed.times do |i|
          division.draw_ticket!
          simulation_run.set_elapsed_time! if (i % UPDATE_INTERVAL).zero?
        end
      end
    end

    def validate_lottery_state
      errors << lottery_entrants_not_created_error unless entrants.exists?
      errors << lottery_tickets_not_generated_error unless tickets.exists?
      errors << lottery_draws_exist_error if draws.exists?
      errors << simulation_in_progress_error if other_simulation_processing?
    end

    def other_simulation_processing?
      lottery.simulation_runs.processing.recently_updated.where.not(id: simulation_run.id).exists?
    end

    def simulation_in_progress_error
      { title: "Simulation already in progress",
        detail: { messages: ["Another simulation run is already in progress for this lottery"] } }
    end
  end
end
