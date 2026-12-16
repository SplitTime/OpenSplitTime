require "rails_helper"

RSpec.describe RunnerProfilePresenter do
  subject(:profile) { described_class.new(user.reload) }

  let(:user) { users(:third_user) }
  let(:person) { people(:tuan_jacobs) }
  let(:effort) { efforts(:hardrock_2015_tuan_jacobs) }
  let(:lottery_entrant) { lottery_entrants(:lottery_entrant_0001) }

  before do
    person.update!(claimant: user, city: "Boulder", state_code: "CO", country_code: "US",
                   email: "tuan@example.com", phone: "3035551212")
    effort.update!(city: "Boulder", state_code: "CO", country_code: "US",
                   email: "tuan@example.com", phone: "3035551212")
  end

  describe "#latest_entry" do
    it "is the runner's effort when they have no lottery entries" do
      expect(profile.latest_entry).to eq(effort)
      expect(profile.latest_entry_description).to eq("Hardrock 2015 (July 10, 2015)")
    end

    it "is a lottery entry linked to the runner when its lottery is newer" do
      lottery_entrant.update!(person: person)

      expect(profile.latest_entry).to eq(lottery_entrant)
      expect(profile.latest_entry_description).to eq("Lottery With Tickets And Draws (November 11, 2020)")
    end

    it "is a lottery entry given with the user's email" do
      lottery_entrant.update!(email: user.email)

      expect(profile.latest_entry).to eq(lottery_entrant)
    end

    it "ignores other people's lottery entries" do
      expect(profile.latest_entry).to eq(effort)
    end

    it "is the effort when it is newer than the lottery" do
      lottery_entrant.update!(person: person)
      lottery_entrant.division.lottery.update_column(:scheduled_start_date, Date.new(2015, 1, 1))

      expect(profile.latest_entry).to eq(effort)
    end
  end

  describe "#differences" do
    it "is empty when the latest entry agrees with the record" do
      expect(profile.differences).to be_empty
    end

    it "ignores case, whitespace and a US country code" do
      effort.update!(city: "boulder", email: " Tuan@Example.com", phone: "+13035551212")

      expect(profile.differences).to be_empty
    end

    it "lists a different location, email and phone" do
      effort.update!(city: "Ouray", email: "tuan@new.example.com", phone: "9705550000")

      expected = [["Location", "Ouray, CO"], ["Email", "tuan@new.example.com"], ["Phone", "9705550000"]]
      expect(profile.differences.map(&:to_a)).to eq(expected)
    end

    it "lists details the record is missing" do
      person.update!(email: nil, phone: nil)

      expect(profile.differences.map(&:label)).to eq(%w[Email Phone])
    end

    it "ignores what the entry left blank" do
      effort.update!(city: nil, state_code: nil, email: nil, phone: nil)

      expect(profile.differences).to be_empty
    end

    it "is empty when the runner has no entries" do
      effort.update_column(:person_id, nil)

      expect(profile.latest_entry).to be_nil
      expect(profile.differences).to be_empty
    end
  end
end
