require "rails_helper"

RSpec.describe "Lottery draws while a simulation is running" do
  include ActiveJob::TestHelper
  include Warden::Test::Helpers

  let(:lottery) { lotteries(:lottery_with_tickets_and_draws) }
  let(:organization) { lottery.organization }
  let(:division) { lottery.divisions.first }
  let(:entrant) { lottery.entrants.not_drawn.first }
  let(:refusal) { "A simulation is running for this lottery. Wait for it to finish or cancel it, then try again." }

  before do
    login_as(users(:admin_user), scope: :user)
    lottery.delete_all_draws!
  end

  after do
    Warden.test_reset!
    clear_enqueued_jobs
  end

  context "when a simulation is in progress" do
    before { create(:lottery_simulation_run, lottery: lottery, status: :processing) }

    it "refuses to draw a ticket" do
      expect { post draw_organization_lottery_path(organization, lottery, division_id: division.id) }
        .not_to(change { lottery.draws.count })
      expect(flash[:danger]).to eq(refusal)
    end

    it "refuses to draw a pre-selected entrant" do
      expect { post draw_organization_lottery_lottery_entrant_path(organization, lottery, entrant) }
        .not_to(change { lottery.draws.count })
      expect(flash[:danger]).to eq(refusal)
    end

    it "refuses to draw all tickets" do
      expect { post draw_all_organization_lottery_path(organization, lottery, division_id: division.id) }
        .not_to have_enqueued_job(Lotteries::DrawAllTicketsJob)
      expect(flash[:danger]).to eq(refusal)
    end

    it "refuses to regenerate tickets" do
      expect { post generate_tickets_organization_lottery_path(organization, lottery) }
        .not_to(change { lottery.tickets.pluck(:id).sort })
      expect(flash[:danger]).to eq(refusal)
    end

    it "refuses to delete draws" do
      delete delete_draws_organization_lottery_path(organization, lottery)
      expect(flash[:danger]).to eq(refusal)
    end

    it "refuses to sync calculations" do
      expect { post sync_calculations_organization_lottery_path(organization, lottery) }
        .not_to have_enqueued_job(Lotteries::SyncCalculationsJob)
      expect(flash[:danger]).to eq(refusal)
    end
  end

  context "when the only simulation run has gone stale" do
    before { create(:lottery_simulation_run, lottery: lottery, status: :processing, updated_at: 11.minutes.ago) }

    it "draws a ticket" do
      expect { post draw_organization_lottery_path(organization, lottery, division_id: division.id) }
        .to change { lottery.draws.count }.by(1)
    end
  end
end
