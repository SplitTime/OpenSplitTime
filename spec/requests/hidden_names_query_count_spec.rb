require "rails_helper"

# Whether a name is hidden depends on the person, so lists that show names must load their people together.
RSpec.describe "Loading the people behind a list of names" do
  include Warden::Test::Helpers

  let(:event) { events(:hardrock_2014) }
  let(:lottery) { lotteries(:lottery_with_tickets_and_draws) }

  before do
    people = Person.order(:id).ids.cycle
    lottery.entrants.each { |entrant| entrant.update!(person_id: people.next) }
    login_as users(:admin_user), scope: :user
  end

  after { Warden.test_reset! }

  def person_queries(&)
    count = 0
    counter = lambda do |*, payload|
      count += 1 if payload[:sql].include?('FROM "people"') && !payload[:cached]
    end
    ActiveSupport::Notifications.subscribed(counter, "sql.active_record", &)
    expect(response).to have_http_status(:ok)
    count
  end

  it "takes one query for an event group's efforts in the API" do
    expect(person_queries { get api_v1_event_group_path(event.event_group, include: "events.efforts") }).to eq(1)
  end

  it "takes one query for an event's efforts in the API" do
    expect(person_queries { get api_v1_event_path(event, include: "efforts") }).to eq(1)
  end

  it "takes one query for the mini table" do
    expect(person_queries do
      post mini_table_efforts_path, params: { effort_ids: event.efforts.ids, target: "x" }, as: :turbo_stream
    end).to eq(1)
  end

  it "takes one query for a lottery's entrants" do
    expect(person_queries { get organization_lottery_path(lottery.organization, lottery, display_style: "entrants") }).to eq(1)
  end

  it "takes one query for each list of a lottery's results" do
    lists = lottery.divisions.count * 3
    expect(person_queries { get organization_lottery_path(lottery.organization, lottery, display_style: "results") }).to be <= lists
  end
end
