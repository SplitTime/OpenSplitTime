require "rails_helper"

RSpec.describe "Authorization of API actions" do
  roles = %i[visitor outsider steward owner admin].freeze
  signed_in = %i[outsider steward owner admin].freeze
  editors = %i[steward owner admin].freeze
  owners = %i[owner admin].freeze
  admins = %i[admin].freeze

  let(:visitor) { nil }
  let(:outsider) { users(:third_user) }
  let(:steward) { users(:fourth_user) }
  let(:owner) { users(:fifth_user) }
  let(:admin) { users(:admin_user) }

  let(:organization) { organizations(:dirty_30_running) }
  let(:event_group) { event_groups(:sum) }
  let(:event) { events(:sum_55k) }
  let(:course) { event.course }
  let(:effort) { efforts(:sum_55k_series_finisher) }
  let(:split_time) { effort.ordered_split_times.last }
  let(:aid_station) { event.aid_stations.first }
  let(:split) { course.ordered_splits.second }
  let(:new_split) { create(:split, course: course, distance_from_start: 1234) }
  let(:raw_time) { event_group.raw_times.first }
  let(:raw_time_attributes) do
    { bib_number: effort.bib_number.to_s, split_name: split.base_name, sub_split_kind: "in",
      entered_time: "10:00:00", source: "ost-test" }
  end
  let(:raw_time_row) { { raw_time_row: { raw_times: [raw_time_attributes] } } }

  before do
    organization.update!(created_by: owner.id)
    Stewardship.create!(user: steward, organization: organization)
  end

  def attributes(values)
    { data: { attributes: values } }
  end

  def api_request(verb, path, user, params = {})
    headers = user ? { "Authorization" => "bearer #{JsonWebToken.encode({ sub: user.id })}" } : {}
    send(verb, "/api/v1/#{path}", params: params, headers: headers)
  end

  def tables_written(&)
    tables = []
    callback = lambda do |*, payload|
      table = payload[:sql][/\A\s*(?:INSERT INTO|UPDATE|DELETE FROM)\s+"?(\w+)/i, 1]
      tables << table if table
    end
    ActiveSupport::Notifications.subscribed(callback, "sql.active_record", &)
    tables
  end

  # The block returns the verb, path, and params of a request that succeeds for every role in `to`.
  define_singleton_method(:authorizes) do |action, to:, status: :ok, writes: true, &request|
    describe action, api_action: action do
      roles.each do |role|
        if to.include?(role)
          it "is allowed for #{role}" do
            verb, path, params = instance_exec(&request)
            tables = tables_written { api_request(verb, path, send(role), params || {}) }

            expect(response).to have_http_status(status)
            expect(tables).to writes ? be_present : be_empty
          end
        else
          it "is denied for #{role} and changes nothing" do
            verb, path, params = instance_exec(&request)
            tables = tables_written { api_request(verb, path, send(role), params || {}) }

            expect(response).to have_http_status(:unauthorized)
            expect(tables).to be_empty
          end
        end
      end
    end
  end

  define_singleton_method(:authorizes_reading) do |action, to:, &request|
    authorizes(action, to: to, writes: false) { [:get, *instance_exec(&request)] }
  end

  # Actions that change data

  authorizes("aid_stations#create", to: owners, status: :created) do
    [:post, "aid_stations", attributes(event_id: event.id, split_id: new_split.id)]
  end
  authorizes("aid_stations#update", to: admins) do
    [:patch, "aid_stations/#{aid_station.id}", attributes(split_id: new_split.id)]
  end
  authorizes("aid_stations#destroy", to: owners) { [:delete, "aid_stations/#{aid_station.id}"] }

  authorizes("courses#create", to: editors, status: :created) do
    [:post, "courses", attributes(name: "New Course", organization_id: organization.id)]
  end
  authorizes("courses#update", to: editors) { [:patch, "courses/#{course.id}", attributes(name: "New Name")] }
  authorizes("courses#destroy", to: owners) do
    [:delete, "courses/#{create(:course, organization: organization).id}"]
  end

  authorizes("efforts#create", to: editors, status: :created) do
    [:post, "efforts", attributes(event_id: event.id, first_name: "New", last_name: "Runner", gender: "male")]
  end
  authorizes("efforts#update", to: editors) { [:patch, "efforts/#{effort.id}", attributes(city: "Ouray")] }
  authorizes("efforts#destroy", to: editors) { [:delete, "efforts/#{effort.id}"] }

  authorizes("event_groups#create", to: editors, status: :created) do
    [:post, "event_groups",
     attributes(name: "New Group", organization_id: organization.id, home_time_zone: "Arizona")]
  end
  authorizes("event_groups#update", to: editors) do
    [:patch, "event_groups/#{event_group.id}", attributes(name: "New Name")]
  end
  authorizes("event_groups#destroy", to: owners) { [:delete, "event_groups/#{event_group.id}"] }
  authorizes("event_groups#import", to: editors, status: :created) do
    [:post, "event_groups/#{event_group.id}/import",
     { data_format: "jsonapi_batch", data: [{ type: "raw_time", attributes: raw_time_attributes }] }]
  end
  authorizes("event_groups#submit_raw_time_rows", to: editors, status: :created) do
    [:post, "event_groups/#{event_group.id}/submit_raw_time_rows", { data: [raw_time_row], force_submit: "true" }]
  end
  authorizes("event_groups#pull_raw_times", to: editors) do
    raw_time.update!(reviewed_by: nil, reviewed_at: nil)
    [:patch, "event_groups/#{event_group.id}/pull_raw_times"]
  end
  # Checks a row against the event group without saving it.
  authorizes("event_groups#enrich_raw_time_row", to: signed_in, writes: false) do
    [:post, "event_groups/#{event_group.id}/enrich_raw_time_row", { data: raw_time_row }]
  end

  authorizes("events#create", to: editors, status: :created) do
    [:post, "events",
     attributes(event_group_id: event_group.id, course_id: course.id, short_name: "New", laps_required: 1,
                scheduled_start_time: "2017-09-23 06:00")]
  end
  authorizes("events#update", to: editors) { [:patch, "events/#{event.id}", attributes(short_name: "New")] }
  authorizes("events#destroy", to: owners) { [:delete, "events/#{event.id}"] }
  authorizes("events#import", to: editors, status: :created) do
    [:post, "events/#{event.id}/import",
     { data_format: "csv_efforts", file: fixture_file_upload(file_fixture("test_efforts_utf_8.csv")) }]
  end

  authorizes("organizations#create", to: signed_in, status: :created) do
    [:post, "organizations", attributes(name: "New Organization")]
  end
  authorizes("organizations#update", to: editors) do
    [:patch, "organizations/#{organization.id}", attributes(description: "New description")]
  end
  # An organization can't be deleted while its courses have events.
  authorizes("organizations#destroy", to: owners) do
    empty_organization = create(:organization, owner: owner, concealed: false)
    Stewardship.create!(user: steward, organization: empty_organization)
    [:delete, "organizations/#{empty_organization.id}"]
  end

  authorizes("people#create", to: admins, status: :created) do
    [:post, "people", attributes(first_name: "New", last_name: "Runner", gender: "male")]
  end
  authorizes("people#update", to: admins) { [:patch, "people/#{effort.person_id}", attributes(city: "Ouray")] }
  authorizes("people#destroy", to: admins) { [:delete, "people/#{effort.person_id}"] }

  authorizes("split_times#create", to: admins, status: :created) do
    time = split_time.slice(:effort_id, :lap, :split_id, :sub_split_bitkey, :absolute_time)
    split_time.destroy!
    [:post, "split_times", attributes(time)]
  end
  authorizes("split_times#update", to: editors) do
    [:patch, "split_times/#{split_time.id}", attributes(data_status: "questionable")]
  end
  authorizes("split_times#destroy", to: editors) { [:delete, "split_times/#{split_time.id}"] }

  authorizes("splits#create", to: editors, status: :created) do
    [:post, "splits",
     attributes(course_id: course.id, base_name: "New Split", distance_from_start: 1234, kind: "intermediate",
                sub_split_bitmap: 1)]
  end
  authorizes("splits#update", to: editors) { [:patch, "splits/#{split.id}", attributes(base_name: "New Name")] }
  authorizes("splits#destroy", to: owners) { [:delete, "splits/#{new_split.id}"] }

  # Actions that only read data

  authorizes_reading("aid_stations#show", to: signed_in) { "aid_stations/#{aid_station.id}" }
  authorizes_reading("courses#index", to: signed_in) { "courses" }
  authorizes_reading("courses#show", to: roles) { "courses/#{course.id}" }
  authorizes_reading("efforts#show", to: signed_in) { "efforts/#{effort.id}" }
  authorizes_reading("efforts#with_times_row", to: signed_in) { "efforts/#{effort.id}/with_times_row" }
  authorizes_reading("event_groups#index", to: signed_in) { "event_groups" }
  authorizes_reading("event_groups#show", to: signed_in) { "event_groups/#{event_group.id}" }
  authorizes_reading("event_groups#not_expected", to: editors) do
    ["event_groups/#{event_group.id}/not_expected", { split_name: split.base_name }]
  end
  authorizes_reading("events#index", to: signed_in) { "events" }
  authorizes_reading("events#show", to: signed_in) { "events/#{event.id}" }
  authorizes_reading("events#spread", to: signed_in) { "events/#{event.id}/spread" }
  authorizes_reading("organizations#index", to: signed_in) { "organizations" }
  authorizes_reading("organizations#show", to: signed_in) { "organizations/#{organization.id}" }
  authorizes_reading("people#index", to: signed_in) { "people" }
  authorizes_reading("people#show", to: signed_in) { "people/#{effort.person_id}" }
  authorizes_reading("raw_times#index", to: signed_in) { "event_groups/#{event_group.id}/raw_times" }
  authorizes_reading("raw_times#show", to: signed_in) { "event_groups/#{event_group.id}/raw_times/#{raw_time.id}" }
  authorizes_reading("split_times#show", to: signed_in) { "split_times/#{split_time.id}" }
  authorizes_reading("splits#show", to: signed_in) { "splits/#{split.id}" }
  authorizes_reading("users#current", to: signed_in) { "users/current" }

  it "lets a user update a person record he or she has claimed" do
    person = effort.person
    person.update!(user_id: outsider.id)
    api_request(:patch, "people/#{person.id}", outsider, attributes(city: "Ouray"))

    expect(response).to have_http_status(:ok)
    expect(person.reload.city).to eq("Ouray")
  end

  it "covers every API route" do
    # Sign-in is covered by spec/controllers/api/v1/authentication_controller_spec.rb.
    covered_actions = ["authentication#create"] +
                      RSpec.world.all_example_groups.filter_map { |group| group.metadata[:api_action] }.uniq
    routed_actions = Rails.application.routes.routes.filter_map do |route|
      controller, action = route.defaults.values_at(:controller, :action)
      "#{controller.delete_prefix('api/v1/')}##{action}" if controller&.start_with?("api/")
    end

    expect(covered_actions).to match_array(routed_actions.uniq),
                               "Add each new API action to this spec, stating which roles may use it. " \
                               "Missing: #{routed_actions.uniq - covered_actions}. " \
                               "No longer routed: #{covered_actions - routed_actions}."
  end
end
