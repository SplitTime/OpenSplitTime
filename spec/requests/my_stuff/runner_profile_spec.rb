require "rails_helper"

RSpec.describe "My Stuff runner profile card" do
  include Warden::Test::Helpers

  let(:user) { users(:third_user) }
  let(:person) { people(:tuan_jacobs) }
  let(:effort) { efforts(:hardrock_2015_tuan_jacobs) }

  after { Warden.test_reset! }

  context "when the user has claimed a person" do
    before do
      person.update!(claimant: user, city: "Boulder", state_code: "CO", country_code: "US",
                     email: "tuan@example.com", phone: "3035551212", birthdate: Date.new(1998, 3, 19))
      login_as user, scope: :user
    end

    it "shows the record's details and links to the person page and its edit form" do
      get my_stuff_path

      card = response.parsed_body.css(".card").find { |c| c.text.include?("My Runner Profile") }
      expect(card.text.squish).to include(person.full_name, "Boulder, CO", "tuan@example.com", "3035551212",
                                          "March 19, 1998")
      expect(card.css("a").pluck("href")).to include(person_path(person), edit_person_path(person))
      expect(response.body).not_to include("not yet linked to a Person")
    end

    it "notes where the most recent entry differs" do
      effort.update!(city: "Ouray", state_code: "CO", country_code: "US")

      get my_stuff_path

      expect(response.body).to include("Your most recent entry, Hardrock 2015 (July 10, 2015), listed something different")
      expect(response.body).to include("Location: Ouray, CO")
    end

    it "says nothing about differences when the entry agrees" do
      effort.update!(city: "Boulder", state_code: "CO", country_code: "US")

      get my_stuff_path

      expect(response.body).not_to include("listed something different")
    end
  end

  context "when the user has not claimed a person" do
    before { login_as user, scope: :user }

    it "shows the callout instead of the card" do
      get my_stuff_path

      expect(response.body).to include("not yet linked to a Person")
      expect(response.body).not_to include("My Runner Profile")
    end
  end
end
