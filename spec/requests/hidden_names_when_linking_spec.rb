require "rails_helper"

# Anyone can create an organization, enter a hidden person's public initials and have them suggested as a match.
RSpec.describe "Hidden names when linking people" do
  include Warden::Test::Helpers
  include ActiveJob::TestHelper

  let(:organizer) { users(:third_user) }
  let(:organization) { Organization.create!(name: "Outsider Org", created_by: organizer.id) }
  let(:person) do
    Person.create!(first_name: "Zebulon", last_name: "Hiddenname", gender: :male, city: "Ouray", state_code: "CO",
                   country_code: "US", obscure_name: hidden)
  end
  let(:hidden) { true }

  before do
    person
    login_as organizer, scope: :user
  end

  after { Warden.test_reset! }

  def create_fact(first_name, last_name, **attributes)
    create(:historical_fact, organization: organization, first_name: first_name, last_name: last_name, gender: :male,
                             kind: :lottery_application, year: 2024, **attributes)
  end

  describe "historical facts reconcile" do
    def reconcile_page(fact)
      get reconcile_organization_historical_facts_path(organization, personal_info_hash: fact.personal_info_hash)
      response.body
    end

    it "shows only the initials of someone found by their initials" do
      expect(reconcile_page(create_fact("Z", "H"))).to include("Z. H.").and exclude("Hiddenname")
    end

    it "still shows only the initials once the organization has a record linked to them" do
      create_fact("Z", "H", person: person)

      expect(reconcile_page(create_fact("Z", "Hi"))).to include("Z. H.").and exclude("Hiddenname")
    end

    it "shows the name when the fact already gives it" do
      expect(reconcile_page(create_fact("zebulon", "hiddenname"))).to include("Zebulon Hiddenname")
    end

    it "shows the name to an admin" do
      login_as users(:admin_user), scope: :user

      expect(reconcile_page(create_fact("Z", "H"))).to include("Zebulon Hiddenname")
    end

    context "when the person doesn't hide their name" do
      let(:hidden) { false }

      it "shows the name" do
        expect(reconcile_page(create_fact("Z", "H"))).to include("Zebulon Hiddenname")
      end
    end
  end

  describe "event group reconcile" do
    let(:event_group) do
      EventGroup.create!(name: "Outsider Group", organization: organization, home_time_zone: "UTC",
                         created_by: organizer.id)
    end
    let(:event) do
      create(:event, event_group: event_group, course: create(:course, :with_splits, organization: organization))
    end

    def reconcile_page(first_name, last_name)
      create(:effort, event: event, first_name: first_name, last_name: last_name, gender: :male)
      get reconcile_event_group_path(event_group)
      response.body
    end

    it "shows only the initials of someone found by their initials" do
      expect(reconcile_page("Z", "H")).to include("Z. H.", "Ouray").and exclude("Hiddenname")
    end

    it "shows the name when the effort already gives it" do
      expect(reconcile_page("Zebulon", "Hiddenname").scan("Zebulon Hiddenname").size).to eq(2)
    end
  end

  describe "lottery entrants export" do
    let(:lottery) do
      organization.lotteries.create!(name: "Outsider Lottery", scheduled_start_date: "2027-01-01",
                                     calculation_class: "SingleTicket2025")
    end

    def export
      lottery.divisions.create!(name: "Male", maximum_entries: 1, maximum_wait_list: 1)
      Lotteries::SyncCalculations.perform!(lottery)
      get export_entrants_organization_lottery_path(organization, lottery, format: :csv)
      response.body
    end

    it "holds the name the organization was given, not the hidden one" do
      create_fact("Z", "H", person: person)

      expect(export).to include("Male,Z,H,").and exclude("Hiddenname")
    end

    context "when the person doesn't hide their name" do
      let(:hidden) { false }

      it "holds the name on the person record" do
        create_fact("Zeb", "Hiddenname", person: person)

        expect(export).to include("Male,Zebulon,Hiddenname,")
      end
    end
  end
end
