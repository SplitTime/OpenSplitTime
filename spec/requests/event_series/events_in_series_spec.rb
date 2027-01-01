require "rails_helper"

RSpec.describe "The events in an event series" do
  include Warden::Test::Helpers

  let(:organization) { organizations(:dirty_30_running) }
  let(:steward) { users(:fifth_user) }
  let(:own_event) { events(:ggd30_12m) }
  let(:foreign_event) { events(:hardrock_2014) }
  let(:series) { event_series(:d30_short_series) }

  before { organization.stewards << steward }

  after { Warden.test_reset! }

  describe "choosing them" do
    before { login_as steward, scope: :user }

    def series_params(events)
      { event_series: { name: "New Series", scoring_method: "time", results_template_id: results_templates(:simple).id,
                        event_ids: events.map(&:id) } }
    end

    it "creates a series from the organization's own events" do
      post organization_event_series_index_path(organization), params: series_params([own_event])

      expect(organization.event_series.find_by!(name: "New Series").events).to eq([own_event])
    end

    it "refuses to create a series with another organization's event" do
      expect do
        post organization_event_series_index_path(organization), params: series_params([own_event, foreign_event])
      end.not_to change(EventSeries, :count)

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include("must belong to the same organization as the series")
      expect(response.body).not_to include(foreign_event.name)
    end

    it "refuses to add another organization's event to a series, and keeps the events it had" do
      original_ids = series.event_ids
      patch organization_event_series_path(organization, series), params: series_params([foreign_event])

      expect(response).to have_http_status(:unprocessable_content)
      expect(EventSeries.find(series.id).event_ids).to match_array(original_ids)
    end

    it "refuses another organization's event sent as a checkbox" do
      params = series_params([]).deep_merge(event_series: { event_ids: { foreign_event.id.to_s => "1" } })
      patch organization_event_series_path(organization, series), params: params

      expect(response).to have_http_status(:unprocessable_content)
      expect(EventSeries.find(series.id).events).not_to include(foreign_event)
    end
  end

  describe "showing them" do
    let(:concealed_event) { own_event }
    let(:visible_event) { events(:sum_55k) }

    before(:all) { EffortSegment.set_all } # rubocop:disable RSpec/BeforeAfterAll
    after(:all) { EffortSegment.delete_all } # rubocop:disable RSpec/BeforeAfterAll

    def table
      response.parsed_body.at_css("table.podium")
    end

    it "shows every event when all are visible" do
      get organization_event_series_path(organization, series)

      expect(table.text).to include(concealed_event.name, visible_event.name, "Series Finisher")
    end

    context "when one is concealed" do
      before { concealed_event.event_group.update_column(:concealed, true) }

      it "leaves it out for a visitor and scores the others" do
        get organization_event_series_path(organization, series)

        expect(table.text).to include(visible_event.name, "Series Finisher")
        expect(table.text).not_to include(concealed_event.name)
        finisher = table.css("tr").find { |row| row.text.include?("Series Finisher") }
        event_time, total = finisher.css("td").to_a.last(2).map { |cell| cell.text.strip }
        expect(event_time).to match(/\d+:\d\d:\d\d/)
        expect(total).to eq(event_time)
      end

      it "leaves it out for a user of another organization" do
        login_as users(:third_user), scope: :user
        get organization_event_series_path(organization, series)

        expect(table.text).not_to include(concealed_event.name)
      end

      it "shows it to a steward and an admin" do
        [steward, users(:admin_user)].each do |user|
          login_as user, scope: :user
          get organization_event_series_path(organization, series)

          expect(table.text).to include(concealed_event.name, "Series Finisher")
        end
      end
    end

    it "shows no results when every event is concealed" do
      series.events.each { |event| event.event_group.update_column(:concealed, true) }
      get organization_event_series_path(organization, series)

      expect(response).to have_http_status(:ok)
      expect(table.text).not_to include(concealed_event.name)
      expect(table.text).not_to include("Series Finisher")
    end

    it "leaves out another organization's concealed event that is already in a series" do
      series.event_series_events.create!(event: foreign_event)
      foreign_event.event_group.update_column(:concealed, true)
      login_as steward, scope: :user
      get organization_event_series_path(organization, series)

      expect(table.text).to include(visible_event.name)
      expect(table.text).not_to include(foreign_event.name)
    end
  end
end
