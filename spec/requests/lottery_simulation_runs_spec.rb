require "rails_helper"

RSpec.describe "Lottery simulation runs" do
  include ActiveJob::TestHelper
  include Warden::Test::Helpers

  let(:lottery) { lotteries(:lottery_with_tickets_and_draws) }
  let(:organization) { lottery.organization }
  let(:runs_path) { organization_lottery_lottery_simulation_runs_path(organization, lottery) }

  before { login_as(users(:admin_user), scope: :user) }

  after do
    Warden.test_reset!
    clear_enqueued_jobs
  end

  describe "POST /organizations/:organization_id/lotteries/:lottery_id/lottery_simulation_runs" do
    subject(:make_request) { post runs_path, params: { lottery_simulation_run: { requested_count: 5 } } }

    context "when no simulation is in progress" do
      it "creates a waiting run and queues it" do
        expect { make_request }.to have_enqueued_job(LotterySimulations::RunnerJob)

        expect(lottery.simulation_runs.count).to eq(1)
        expect(lottery.simulation_runs.last).to be_waiting
        expect(response).to redirect_to(runs_path)
      end
    end

    context "when a simulation is already in progress" do
      before { create(:lottery_simulation_run, lottery: lottery, status: :processing) }

      it "refuses to create another run" do
        expect { make_request }.not_to have_enqueued_job(LotterySimulations::RunnerJob)

        expect(lottery.simulation_runs.count).to eq(1)
        expect(response).to have_http_status(:unprocessable_content)
        expect(response.body).to include("A simulation run is already in progress for this lottery")
      end
    end

    context "when more than the maximum is requested" do
      subject(:make_request) { post runs_path, params: { lottery_simulation_run: { requested_count: 26 } } }

      it "refuses to create the run" do
        expect { make_request }.not_to change(lottery.simulation_runs, :count)
        expect(response).to have_http_status(:unprocessable_content)
      end
    end
  end

  describe "PATCH /organizations/:organization_id/lotteries/:lottery_id/lottery_simulation_runs/:id/cancel" do
    subject(:make_request) { patch cancel_organization_lottery_lottery_simulation_run_path(organization, lottery, run) }

    context "when the run is processing" do
      let(:run) { create(:lottery_simulation_run, lottery: lottery, status: :processing) }

      it "cancels the run" do
        make_request

        expect(run.reload).to be_canceled
        expect(response).to redirect_to(runs_path)
        expect(flash[:success]).to eq("Simulation run canceled.")
      end
    end

    context "when the run asked for more simulations than are now allowed" do
      let(:run) do
        create(:lottery_simulation_run, lottery: lottery, status: :processing).tap do |run|
          run.update_column(:requested_count, 100)
        end
      end

      it "cancels the run" do
        make_request

        expect(run.reload).to be_canceled
        expect(flash[:success]).to eq("Simulation run canceled.")
      end
    end

    context "when the run is finished" do
      let(:run) { create(:lottery_simulation_run, lottery: lottery, status: :finished) }

      it "leaves the run alone" do
        make_request

        expect(run.reload).to be_finished
        expect(flash[:danger]).to eq("Only a waiting or processing simulation run can be canceled.")
      end
    end
  end

  describe "DELETE /organizations/:organization_id/lotteries/:lottery_id/lottery_simulation_runs/:id" do
    subject(:make_request) { delete organization_lottery_lottery_simulation_run_path(organization, lottery, run) }

    before { run }

    context "when the run is processing" do
      let(:run) { create(:lottery_simulation_run, lottery: lottery, status: :processing) }

      it "refuses to delete it" do
        expect { make_request }.not_to change(LotterySimulationRun, :count)
        expect(flash[:danger]).to eq("Cancel the simulation run before deleting it.")
      end
    end

    context "when the run is canceled" do
      let(:run) { create(:lottery_simulation_run, lottery: lottery, status: :canceled) }

      it "deletes it" do
        expect { make_request }.to change(LotterySimulationRun, :count).by(-1)
      end
    end
  end

  describe "GET /organizations/:organization_id/lotteries/:lottery_id/lottery_simulation_runs" do
    before do
      create(:lottery_simulation_run, lottery: lottery, status: :processing)
      create(:lottery_simulation_run, lottery: lottery, status: :finished)
    end

    it "offers a cancel button only for the active run" do
      get runs_path

      expect(response.body.scan(%r{/cancel"}).size).to eq(1)
    end
  end
end
