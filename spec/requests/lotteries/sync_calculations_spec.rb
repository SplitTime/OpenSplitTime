require "rails_helper"

RSpec.describe "POST /organizations/:organization_id/lotteries/:id/sync_calculations" do
  include ActiveJob::TestHelper
  include Warden::Test::Helpers

  subject(:make_request) { post sync_calculations_organization_lottery_path(organization, lottery) }

  let(:lottery) { lotteries(:lottery_without_tickets) }
  let(:organization) { lottery.organization }

  before { login_as(users(:admin_user), scope: :user) }

  after do
    Warden.test_reset!
    clear_enqueued_jobs
  end

  context "when the lottery setup is invalid" do
    before { lottery.update!(calculation_class: "Hardrock2025") }

    it "does not queue a sync and shows the setup error" do
      expect { make_request }.not_to have_enqueued_job(Lotteries::SyncCalculationsJob)

      expect(response).to redirect_to(setup_organization_lottery_path(organization, lottery))
      expect(flash[:danger]).to start_with("Sync could not start: Calculated division names were not all found")
    end
  end

  context "when the lottery setup is valid" do
    before do
      lottery.update!(calculation_class: "Hardrock2025")
      lottery.divisions.each(&:destroy)
      ["Female Finishers", "Female Nevers", "Male Finishers", "Male Nevers"].each do |name|
        lottery.divisions.create!(name: name, maximum_entries: 5, maximum_wait_list: 5)
      end
    end

    it "queues a sync and says so" do
      expect { make_request }.to have_enqueued_job(Lotteries::SyncCalculationsJob)

      expect(response).to redirect_to(setup_organization_lottery_path(organization, lottery))
      expect(flash[:success]).to start_with("Sync in progress")
    end
  end

  describe "the setup page" do
    it "subscribes to sync results" do
      get setup_organization_lottery_path(organization, lottery)

      stream = Turbo::StreamsChannel.signed_stream_name([lottery, :sync_calculations])
      expect(response.body).to include(%(signed-stream-name="#{stream}"))
    end
  end
end
