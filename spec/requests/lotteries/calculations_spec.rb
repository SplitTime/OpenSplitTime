require "rails_helper"

RSpec.describe "GET /organizations/:organization_id/lotteries/:id/calculations" do
  include Warden::Test::Helpers

  subject(:page_body) do
    get calculations_organization_lottery_path(organization, lottery, filter: { search: "Cruickshank" })
    response.body
  end

  let(:lottery) { lotteries(:lottery_without_tickets) }
  let(:organization) { lottery.organization }
  let(:other_organization) { Organization.where.not(id: organization.id).first }
  let(:person) { people(:alfreda_cruickshank) }

  before do
    lottery.update!(calculation_class: "SingleTicket2025")
    create_fact(organization, year: 2024, kind: :lottery_application, comments: "Applied to this lottery")
    login_as users(:admin_user), scope: :user
  end

  after { Warden.test_reset! }

  def create_fact(owner, **attributes)
    create(:historical_fact, organization: owner, person: person, first_name: person.first_name,
                             last_name: person.last_name, gender: person.gender, **attributes)
  end

  it "shows the applicant's facts from the lottery's organization" do
    expect(page_body).to include("Applied to this lottery")
  end

  it "leaves out the applicant's facts from other organizations" do
    create_fact(other_organization, year: 2020, kind: :emergency_contact, comments: "Told to someone else")

    expect(page_body).to include("Applied to this lottery")
    expect(page_body).not_to include("Told to someone else")
  end
end
