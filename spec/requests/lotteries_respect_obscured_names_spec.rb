require "rails_helper"

RSpec.describe "Lottery views respect obscure_name" do
  include Warden::Test::Helpers

  let(:lottery) { lotteries(:lottery_with_tickets_and_draws) }
  let(:organization) { lottery.organization }
  let(:entrant) { lottery_entrants(:lottery_entrant_0009) }
  let(:person) { efforts(:hardrock_2014_finished_first).person }

  before do
    person.update!(first_name: "Distinct", last_name: "Surname", obscure_name: true)
    entrant.update!(first_name: "Distinct", last_name: "Surname", person: person)
  end

  after { Warden.test_reset! }

  shared_examples "obscures the entrant name" do
    it "renders initials and never the full name" do
      make_request

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("D. S.")
      expect(response.body).not_to include("Distinct")
      expect(response.body).not_to include("Surname")
    end
  end

  describe "GET the entrants list" do
    subject(:make_request) { get organization_lottery_path(organization, lottery, display_style: :entrants, entrant_id: entrant.id) }

    it_behaves_like "obscures the entrant name"

    context "when an admin is signed in" do
      before { login_as users(:admin_user), scope: :user }

      it "renders the full name" do
        make_request

        expect(response.body).to include("Distinct Surname")
      end
    end
  end

  describe "GET the results" do
    subject(:make_request) { get organization_lottery_path(organization, lottery, display_style: :results) }

    it_behaves_like "obscures the entrant name"
  end

  describe "GET the draws" do
    subject(:make_request) { get organization_lottery_path(organization, lottery, display_style: :draws) }

    it_behaves_like "obscures the entrant name"
  end

  describe "GET the entrant page" do
    subject(:make_request) { get organization_lottery_lottery_entrant_path(organization, lottery, entrant) }

    it_behaves_like "obscures the entrant name"
  end
end
