require "rails_helper"

RSpec.describe LotterySimulations::Runner do
  subject { described_class.new(simulation_run) }

  let(:simulation_run) { create(:lottery_simulation_run, lottery: lottery, requested_count: 2) }
  let(:lottery) { lotteries(:lottery_with_tickets_and_draws) }

  describe "#perform!" do
    context "when the simulation run is valid" do
      before do
        lottery.delete_all_draws!
        subject.perform!
      end

      let(:expected_results) do
        {
          "Elses" => {
            "accepted" => {
              "male" => anything,
              "male_entrant_ids" => anything,
              "female" => anything,
              "female_entrant_ids" => anything,
            },
            "wait_list" => {
              "male" => anything,
              "male_entrant_ids" => anything,
              "female" => anything,
              "female_entrant_ids" => anything,
            },
          },
          "Never Ever Evers" => {
            "accepted" => {
              "male" => anything,
              "male_entrant_ids" => anything,
              "female" => anything,
              "female_entrant_ids" => anything,
            },
            "wait_list" => {
              "male" => anything,
              "male_entrant_ids" => anything,
              "female" => anything,
              "female_entrant_ids" => anything,
            },
          },
          "Veterans" => {
            "accepted" => {
              "male" => anything,
              "male_entrant_ids" => anything,
              "female" => anything,
              "female_entrant_ids" => anything,
            },
            "wait_list" => {
              "male" => anything,
              "male_entrant_ids" => anything,
              "female" => anything,
              "female_entrant_ids" => anything,
            },
          },
        }
      end

      it "creates the requested number of simulations" do
        expect(simulation_run.simulations.count).to eq(2)
      end

      it "sets sets expected values" do
        simulation_run.simulations.each do |simulation|
          expect(simulation.ticket_ids).to be_present

          # Mysteriously, expect(simulation.results).to eq(expected_results) does not work here
          lottery.divisions.each do |division|
            expect(simulation.results[division.name].keys).to eq(expected_results[division.name].keys)
            expect(simulation.results.dig(division.name, "accepted").keys).to match_array(expected_results.dig(division.name, "accepted").keys)
            expect(simulation.results.dig(division.name, "wait_list").keys).to match_array(expected_results.dig(division.name, "wait_list").keys)
          end
        end
      end
    end

    context "when the run is valid", :versioning do
      before { lottery.delete_all_draws! }

      it "leaves the lottery with no draws and finishes" do
        subject.perform!

        expect(lottery.draws.count).to eq(0)
        expect(lottery.entrants.drawn.count).to eq(0)
        expect(simulation_run.reload).to be_finished
      end

      it "writes no draw versions" do
        expect { subject.perform! }.not_to(change { PaperTrail::Version.where(item_type: "LotteryDraw").count })
      end
    end

    context "when draws already exist" do
      let!(:draw_count) { lottery.draws.count }

      before { subject.perform! }

      it "does not create any simulations" do
        expect(simulation_run.simulations.count).to eq(0)
      end

      it "adds a descriptive error to the simulation run" do
        expect(simulation_run.error_message).to include("Lottery draws already exist")
      end

      it "leaves the existing draws alone" do
        expect(draw_count).to be_positive
        expect(lottery.draws.count).to eq(draw_count)
      end
    end

    context "when another simulation run is processing" do
      before do
        lottery.delete_all_draws!
        create(:lottery_simulation_run, lottery: lottery, status: :processing)
        subject.perform!
      end

      it "does not create any simulations" do
        expect(simulation_run.simulations.count).to eq(0)
      end

      it "fails with a descriptive error" do
        expect(simulation_run.reload).to be_failed
        expect(simulation_run.error_message).to include("Another simulation run is already in progress")
      end
    end

    context "when another simulation run is processing but has gone stale" do
      before do
        lottery.delete_all_draws!
        create(:lottery_simulation_run, lottery: lottery, status: :processing, updated_at: 11.minutes.ago)
        subject.perform!
      end

      it "runs the simulations" do
        expect(simulation_run.simulations.count).to eq(2)
        expect(simulation_run.reload).to be_finished
      end
    end

    context "when the run was canceled before it started" do
      before do
        lottery.delete_all_draws!
        simulation_run.canceled!
        subject.perform!
      end

      it "does not create any simulations" do
        expect(simulation_run.simulations.count).to eq(0)
        expect(simulation_run.reload).to be_canceled
      end
    end

    context "when the run is canceled partway through" do
      before do
        lottery.delete_all_draws!
        allow(simulation_run.simulations).to receive(:new).and_wrap_original do |new_simulation|
          new_simulation.call.tap do |simulation|
            allow(simulation).to receive(:save).and_wrap_original do |save|
              save.call.tap do
                LotterySimulationRun.where(id: simulation_run.id)
                                    .update_all(status: LotterySimulationRun.statuses[:canceled])
              end
            end
          end
        end
        subject.perform!
      end

      it "stops after the current simulation and leaves no draws" do
        expect(simulation_run.simulations.count).to eq(1)
        expect(simulation_run.reload).to be_canceled
        expect(lottery.draws.count).to eq(0)
      end
    end

    context "when a simulation crashes" do
      before do
        lottery.delete_all_draws!
        allow(simulation_run.simulations).to receive(:new).and_wrap_original do |new_simulation|
          new_simulation.call.tap { |simulation| allow(simulation).to receive(:build).and_raise(StandardError, "boom") }
        end
      end

      it "re-raises, marks the run failed, and deletes its draws" do
        expect { subject.perform! }.to raise_error(StandardError, "boom")

        expect(simulation_run.reload).to be_failed
        expect(simulation_run.error_message).to include("StandardError: boom")
        expect(lottery.draws.count).to eq(0)
        expect(lottery.entrants.drawn.count).to eq(0)
      end
    end

    context "when tickets have not been generated" do
      before do
        lottery.delete_all_draws!
        lottery.tickets.delete_all
        subject.perform!
      end

      it "does not create any simulations" do
        expect(simulation_run.simulations.count).to eq(0)
      end

      it "adds a descriptive error to the simulation run" do
        expect(simulation_run.error_message).to include("Tickets have not yet been generated for this lottery")
      end
    end

    context "when entrants have not been created" do
      before do
        lottery.delete_all_draws!
        lottery.tickets.delete_all
        lottery.divisions.each { |division| division.entrants.delete_all }
        subject.perform!
      end

      it "does not create any simulations" do
        expect(simulation_run.simulations.count).to eq(0)
      end

      it "adds a descriptive error to the simulation run" do
        expect(simulation_run.error_message).to include("No lottery entrants exist")
      end
    end
  end
end
