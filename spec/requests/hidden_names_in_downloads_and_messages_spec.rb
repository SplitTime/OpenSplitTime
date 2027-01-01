require "rails_helper"

RSpec.describe "Hidden names and ages in downloads and subscription messages" do
  include Warden::Test::Helpers
  include ActiveJob::TestHelper

  let(:effort) { efforts(:hardrock_2014_keith_metz) }
  let(:event) { effort.event }
  let(:course_group) { course_groups(:both_directions) }
  let(:user) { users(:third_user) }

  before do
    effort.set_effort_segments
    effort.update!(topic_resource_key: "arn:aws:sns:us-west-2:123:fake-effort-topic")
    effort.person.update!(obscure_name: true, hide_age: true)
    effort.reload # hiding the name changes the slug
    login_as user, scope: :user
  end

  after { Warden.test_reset! }

  describe "the spread as CSV" do
    let(:rows) { CSV.parse(response.body, headers: true) }
    let(:row) { rows.find { |candidate| candidate["Bib number"] == "159" } }

    it "gives a user with no role the initials and no age" do
      get spread_event_path(event, format: :csv)

      expect(row.values_at("First name", "Last name", "Gender", "Age")).to eq(["K.", "M.", "male", nil])
      expect(response.body).not_to include("Metz")
      expect(rows.count { |other| other["Last name"].length > 2 && other["Age"].present? }).to eq(rows.size - 1)
    end

    it "gives a steward the real name and age" do
      event.organization.stewards << user
      get spread_event_path(event, format: :csv)

      expect(row.values_at("First name", "Last name", "Gender", "Age")).to eq(%w[Keith Metz male 42])
    end
  end

  describe "the API's times rows" do
    let(:row) { response.parsed_body["included"].find { |item| item["id"] == effort.id.to_s }["attributes"] }

    { "a spread" => -> { spread_api_v1_event_path(event) },
      "an effort" => -> { with_times_row_api_v1_effort_path(effort) } }.each do |name, path|
      it "give a user with no role the initials and no age for #{name}" do
        get instance_exec(&path)

        expect(row.values_at("firstName", "lastName", "age")).to eq(["K.", "M.", nil])
        expect(response.body).not_to include("Metz")
      end

      it "give a steward the real name and age for #{name}" do
        event.organization.stewards << user
        get instance_exec(&path)

        expect(row.values_at("firstName", "lastName", "age")).to eq(["Keith", "Metz", 42])
      end
    end
  end

  describe "the course group exports" do
    let(:rows) { CSV.parse(user.export_jobs.last.file.download, headers: true) }

    def export(path)
      perform_enqueued_jobs(only: ExportAsyncJob) do
        post path, headers: { "Referer" => "http://www.example.com/export" }
      end
    end

    it "give the initials, and nothing that tells the age, for best efforts" do
      export(export_async_organization_course_group_best_efforts_path(course_group.organization, course_group))
      row = rows.find { |candidate| candidate["Last name"] == "M." }

      expect(row.values_at("First name", "Gender", "Age", "Age group", "Age group rank")).to eq(["K.", "male", nil, nil, nil])
      expect(rows.to_s).not_to include("Metz")
    end

    it "give everything for best efforts when nothing is hidden" do
      effort.person.update!(obscure_name: false, hide_age: false)
      export(export_async_organization_course_group_best_efforts_path(course_group.organization, course_group))
      row = rows.find { |candidate| candidate["Last name"] == "Metz" }

      expect(row.values_at("First name", "Age", "Age group")).to eq(%w[Keith 42 M40-49])
      expect(row["Age group rank"]).to be_present
    end

    it "give the initials for finishers" do
      export(export_async_organization_course_group_finishers_path(course_group.organization, course_group))

      expect(rows.find { |row| row["Last name"] == "M." }["First name"]).to eq("K.")
      expect(rows.to_s).not_to include("Metz")
    end
  end

  describe "the best efforts pages" do
    before { logout }

    it "leave out the age" do
      [organization_course_group_best_efforts_path(course_group.organization, course_group),
       organization_course_best_efforts_path(event.organization, event.course)].each do |path|
        get path
        row = response.parsed_body.css("tr").find { |tr| tr.text.include?("K. M.") }

        expect(row.text).to include("Male")
        expect(row.text).not_to include("42")
      end
    end
  end

  describe "the subscription messages" do
    let(:signed_id) { effort.to_signed_global_id(for: purpose).to_s }

    it "use the initials in the button's question" do
      get effort_subscription_button_path(effort, notification_protocol: "email")

      expect(response.body).to include("updates for K. M.?")
      expect(response.body).not_to include("Metz")
    end

    it "use the initials after subscribing" do
      post effort_subscriptions_path(effort.id), params: { subscription: { protocol: "email" } }, as: :turbo_stream

      expect(flash[:success]).to include("notifications for K. M.")
      expect(response.body).not_to include("Metz")
    end

    context "when signing in to subscribe" do
      let(:purpose) { Users::SessionsController::SUBSCRIBE_GID_PURPOSE }

      it "use the initials" do
        logout
        post user_session_path, as: :turbo_stream,
                                params: { user: { email: user.email, password: "password" }, subscribe_to: signed_id,
                                          notification_protocol: "email" }

        expect(flash[:success]).to include("notifications for K. M.")
      end
    end

    context "when texts are not turned on" do
      let(:purpose) { UserSettingsController::SUBSCRIBE_GID_PURPOSE }

      it "use the initials" do
        user.update!(phone: nil, phone_confirmed_at: nil)
        get user_settings_sms_messaging_path(subscribe_to: signed_id)

        expect(flash[:warning]).to include("K. M.")
        expect(response.body).not_to include("Metz")
      end
    end
  end
end
