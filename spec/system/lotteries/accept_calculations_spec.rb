require "rails_helper"

RSpec.describe "accept calculations from the lottery calculations page", :js do
  include ActiveJob::TestHelper

  let(:admin) { users(:admin_user) }
  let(:lottery) { lotteries(:lottery_without_tickets) }
  let(:organization) { lottery.organization }

  before { lottery.update!(calculation_class: "Hardrock2026") }

  scenario "An admin clicks Accept calculations and confirms" do
    login_as admin, scope: :user
    visit calculations_organization_lottery_path(organization, lottery)

    accept_confirm do
      click_button "Accept calculations"
    end

    expect(page).to have_content("Sync in progress")
    expect(page).to have_current_path(setup_organization_lottery_path(organization, lottery))
    expect(Lotteries::SyncCalculationsJob).to have_been_enqueued.with(lottery, current_user: admin)
  end

  scenario "An admin clicks Accept calculations and dismisses the confirmation" do
    login_as admin, scope: :user
    visit calculations_organization_lottery_path(organization, lottery)

    dismiss_confirm do
      click_button "Accept calculations"
    end

    expect(page).to have_current_path(calculations_organization_lottery_path(organization, lottery))
    expect(Lotteries::SyncCalculationsJob).not_to have_been_enqueued
  end
end
