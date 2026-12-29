require "rails_helper"

RSpec.describe "Lottery entrants" do
  include Warden::Test::Helpers

  let(:owner) { create(:user) }
  let(:organization) { create(:organization, owner: owner) }
  let(:lottery) { create(:lottery, organization: organization) }
  let(:division) { create(:lottery_division, lottery: lottery) }
  let(:second_division) { create(:lottery_division, lottery: lottery, name: "Division B") }
  let(:other_division) { create(:lottery_division) }

  before { login_as owner, scope: :user }
  after { Warden.test_reset! }

  describe "POST /organizations/:organization_id/lotteries/:lottery_id/lottery_entrants" do
    def make_request(division_id)
      post organization_lottery_lottery_entrants_path(organization, lottery),
           params: { lottery_entrant: { first_name: "New", last_name: "Entrant", gender: "male", number_of_tickets: 1,
                                        lottery_division_id: division_id } }
    end

    it "creates an entrant in a division of the lottery" do
      expect { make_request(division.id) }.to change { division.entrants.count }.by(1)
    end

    it "does not accept a division of another lottery" do
      expect { make_request(other_division.id) }.to raise_error(ActiveRecord::RecordNotFound)
      expect(other_division.entrants).to be_empty
    end
  end

  describe "PATCH /organizations/:organization_id/lotteries/:lottery_id/lottery_entrants/:id" do
    let(:entrant) { create(:lottery_entrant, division: division) }

    def make_request(attributes)
      patch organization_lottery_lottery_entrant_path(organization, lottery, entrant),
            params: { lottery_entrant: attributes }, as: :turbo_stream
    end

    it "moves an entrant to another division of the lottery" do
      expect { make_request(lottery_division_id: second_division.id) }
        .to change { entrant.reload.division }.from(division).to(second_division)
    end

    it "does not accept a division of another lottery" do
      expect { make_request(lottery_division_id: other_division.id) }.to raise_error(ActiveRecord::RecordNotFound)
      expect(entrant.reload.division).to eq(division)
    end

    it "updates an entrant when no division is given" do
      expect { make_request(first_name: "Updated") }.to change { entrant.reload.first_name }.to("Updated")
    end
  end
end
