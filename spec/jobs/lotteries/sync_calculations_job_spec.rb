require "rails_helper"

RSpec.describe Lotteries::SyncCalculationsJob do
  include ActiveJob::TestHelper

  subject(:job) { described_class.perform_later(lottery, current_user: user) }

  let(:lottery) { lotteries(:lottery_without_tickets) }
  let(:user) { users(:admin_user) }
  let(:result) do
    Lotteries::SyncCalculations::Result.new(entrants_count: 1_234, tickets_count: 1, added_count: 3, removed_count: 0)
  end

  after do
    clear_enqueued_jobs
    clear_performed_jobs
  end

  def perform_now
    described_class.perform_now(lottery, current_user: user)
  end

  def expect_flash(level, message)
    expect(Turbo::StreamsChannel).to receive(:broadcast_replace_to).with(
      [lottery, :sync_calculations],
      target: "flash",
      partial: "layouts/broadcast_flash",
      locals: { level: level, message: message }
    )
  end

  it "queues the job" do
    expect { job }.to change(described_class.queue_adapter.enqueued_jobs, :size).by(1)
  end

  it "calls Lotteries::SyncCalculations with the correct arguments" do
    allow(Lotteries::SyncCalculations).to receive(:perform!).and_return(result)
    perform_enqueued_jobs { job }

    expect(Lotteries::SyncCalculations).to have_received(:perform!).with(lottery)
  end

  context "when the sync succeeds" do
    before { allow(Lotteries::SyncCalculations).to receive(:perform!).with(lottery).and_return(result) }

    it "broadcasts a success flash with counts" do
      expect_flash(:success, "Sync complete: 1,234 entrants with 1 ticket (3 added, 0 removed).")
      perform_enqueued_jobs { job }
    end
  end

  context "when the lottery setup is invalid" do
    it "broadcasts the setup error and re-raises" do
      expect_flash(:danger, "Sync failed: Lottery does not have a calculation class")
      expect { perform_now }.to raise_error(Lotteries::SyncCalculations::SetupError)
    end
  end

  context "when the sync fails unexpectedly" do
    before { allow(Lotteries::SyncCalculations).to receive(:perform!).and_raise(ActiveRecord::RecordInvalid) }

    it "broadcasts a generic failure and re-raises" do
      expect_flash(:danger, "Sync failed unexpectedly. No entrants were changed, and the error has been reported.")
      expect { perform_now }.to raise_error(ActiveRecord::RecordInvalid)
    end
  end
end
