require "rails_helper"

RSpec.describe HistoricalFactsAutoReconcileJob do
  include ActiveJob::TestHelper

  subject(:job) { described_class.perform_later(organization, current_user: user) }

  let(:organization) { organizations(:hardrock) }
  let(:user) { users(:admin_user) }
  let(:report) { "Auto reconcile is done." }

  after do
    clear_enqueued_jobs
    clear_performed_jobs
  end

  it "queues the job" do
    expect { job }.to change(described_class.queue_adapter.enqueued_jobs, :size).by(1)
  end

  context "when performed" do
    before { allow(HistoricalFactAutoReconciler).to receive(:reconcile).and_return(report) }

    it "calls HistoricalFactAutoReconciler with the correct arguments" do
      perform_enqueued_jobs { job }
      expect(HistoricalFactAutoReconciler).to have_received(:reconcile).with(organization)
    end

    it "broadcasts the report as a flash message and refreshes the page" do
      allow(Turbo::StreamsChannel).to receive(:broadcast_replace_to)
      allow(Turbo::StreamsChannel).to receive(:broadcast_refresh_to)

      perform_enqueued_jobs { job }

      expect(Turbo::StreamsChannel).to have_received(:broadcast_replace_to).with(
        organization,
        target: "flash",
        partial: "layouts/broadcast_flash",
        locals: { level: :success, message: report }
      )
      expect(Turbo::StreamsChannel).to have_received(:broadcast_refresh_to).with(organization)
    end
  end
end
