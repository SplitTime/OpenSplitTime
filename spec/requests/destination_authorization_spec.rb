require "rails_helper"

RSpec.describe "Authorization of the organization that a record is created in or moved to" do
  include Warden::Test::Helpers

  let(:owner) { create(:user) }
  let(:steward) { create(:user) }
  let(:outsider) { create(:user) }
  let(:admin) { users(:admin_user) }

  let(:organization) { create(:organization, owner: owner) }
  let(:event_group) { create(:event_group, organization: organization, concealed: false) }
  let(:course) { create(:course, organization: organization) }
  let!(:event) { create(:event, event_group: event_group, course: course) }

  before { Stewardship.create!(user: steward, organization: organization) }
  after { Warden.test_reset! }

  def api_request(verb, path, user, attributes)
    headers = { "Authorization" => "bearer #{JsonWebToken.encode({ sub: user.id })}" }
    send(verb, "/api/v1/#{path}", params: { data: { attributes: attributes } }, headers: headers)
  end

  shared_examples "a create limited to the destination organization" do
    it "is denied for a user who is not a steward" do
      expect { make_request(outsider) }.not_to(change(records, :count))
      expect(response).to have_http_status(denied_status)
    end

    it "is allowed for a steward, an owner, and an admin" do
      [steward, owner, admin].each do |user|
        expect { make_request(user) }.to change(records, :count).by(1)
      end
    end
  end

  describe "creating through the web" do
    let(:denied_status) { :redirect }
    let(:sequence) { (1..).each }

    def web_post(user, path, params, **)
      Warden.test_reset!
      login_as user, scope: :user
      post(path, params: params, **)
    end

    describe "an event group" do
      let(:records) { organization.event_groups }

      def make_request(user)
        web_post(user, organization_event_groups_path(organization),
                 { event_group: { name: "New Group #{sequence.next}", organization_id: organization.id, home_time_zone: "Arizona" } })
      end

      it_behaves_like "a create limited to the destination organization"
    end

    describe "an event" do
      let(:records) { event_group.events }

      def make_request(user)
        web_post(user, event_group_events_path(event_group),
                 { event: { course_id: course.id, short_name: "New #{sequence.next}", laps_required: 1,
                            scheduled_start_time_local: "2027-01-01 06:00" } })
      end

      it_behaves_like "a create limited to the destination organization"

      it "does not reveal a concealed event group" do
        event_group.update!(concealed: true)
        login_as outsider, scope: :user

        expect { get new_event_group_event_path(event_group) }.to raise_error(ActiveRecord::RecordNotFound)
      end
    end

    describe "a course" do
      let(:records) { organization.courses }

      def make_request(user)
        web_post(user, organization_courses_path(organization),
                 { event_group_id: event_group.id, course: { name: "New Course #{sequence.next}" } })
      end

      it_behaves_like "a create limited to the destination organization"
    end

    describe "a split" do
      let(:records) { course.splits }

      def make_request(user)
        number = sequence.next
        web_post(user, event_group_event_splits_path(event_group, event),
                 { split: { base_name: "New Split #{number}", distance_from_start: number * 1000, kind: "intermediate",
                            sub_split_bitmap: 1 } }, as: :turbo_stream)
      end

      it_behaves_like "a create limited to the destination organization"
    end

    describe "an effort" do
      let(:records) { event.efforts }

      def make_request(user)
        web_post(user, efforts_path,
                 { effort: { event_id: event.id, first_name: "New", last_name: "Runner", gender: "male" } })
      end

      it_behaves_like "a create limited to the destination organization"

      it "does not reveal a concealed event" do
        event_group.update!(concealed: true)
        login_as outsider, scope: :user

        expect { get new_effort_path(event_id: event.id) }.to raise_error(ActiveRecord::RecordNotFound)
      end
    end

    describe "an organization" do
      let(:records) { Organization }

      it "is allowed for any signed-in user" do
        expect { web_post(outsider, organizations_path, { organization: { name: "My New Organization" } }) }
          .to change { records.where(created_by: outsider.id).count }.by(1)
      end
    end
  end

  describe "creating through the API" do
    let(:denied_status) { :unauthorized }
    let(:sequence) { (1..).each }

    describe "an event group" do
      let(:records) { organization.event_groups }

      def make_request(user)
        api_request(:post, "event_groups", user,
                    { name: "New Group #{sequence.next}", organization_id: organization.id, home_time_zone: "Arizona" })
      end

      it_behaves_like "a create limited to the destination organization"
    end

    describe "an event" do
      let(:records) { event_group.events }

      def make_request(user)
        api_request(:post, "events", user,
                    { event_group_id: event_group.id, course_id: course.id, short_name: "New #{sequence.next}",
                      laps_required: 1, scheduled_start_time: "2027-01-01 06:00" })
      end

      it_behaves_like "a create limited to the destination organization"
    end

    describe "a course" do
      let(:records) { organization.courses }

      def make_request(user)
        api_request(:post, "courses", user, { name: "New Course #{sequence.next}", organization_id: organization.id })
      end

      it_behaves_like "a create limited to the destination organization"
    end

    describe "a split" do
      let(:records) { course.splits }

      def make_request(user)
        number = sequence.next
        api_request(:post, "splits", user,
                    { course_id: course.id, base_name: "New Split #{number}", distance_from_start: number * 1000,
                      kind: "intermediate", sub_split_bitmap: 1 })
      end

      it_behaves_like "a create limited to the destination organization"
    end

    describe "an effort" do
      let(:records) { event.efforts }

      def make_request(user)
        api_request(:post, "efforts", user, { event_id: event.id, first_name: "New", last_name: "Runner", gender: "male" })
      end

      it_behaves_like "a create limited to the destination organization"

      it "is denied when no event is given" do
        api_request(:post, "efforts", owner, { first_name: "New", last_name: "Runner", gender: "male" })

        expect(response).to have_http_status(:unauthorized)
      end
    end
  end

  describe "moving a record into another organization" do
    let(:own_organization) { create(:organization, owner: outsider) }
    let(:own_event_group) { create(:event_group, organization: own_organization) }
    let(:own_course) { create(:course, organization: own_organization) }
    let(:own_event) { create(:event, event_group: own_event_group, course: own_course) }
    let(:own_effort) { create(:effort, event: own_event) }

    shared_examples "a move limited to the destination organization" do
      it "is denied for a user who is not a steward of the destination" do
        expect { make_request }.not_to(change { record.reload.attributes.slice(*foreign_keys) })
        expect(response).to have_http_status(denied_status)
      end

      it "is allowed for a user who is a steward of both organizations" do
        Stewardship.create!(user: outsider, organization: organization)

        expect { make_request }.to(change { record.reload.attributes.slice(*foreign_keys) })
      end
    end

    describe "through the API" do
      let(:denied_status) { :unauthorized }

      describe "an event group" do
        let!(:record) { own_event_group }
        let(:foreign_keys) { %w[organization_id] }

        def make_request
          api_request(:put, "event_groups/#{record.id}", outsider, { organization_id: organization.id })
        end

        it_behaves_like "a move limited to the destination organization"
      end

      describe "an event" do
        let!(:record) { own_event }
        let(:foreign_keys) { %w[event_group_id course_id] }

        def make_request
          api_request(:put, "events/#{record.id}", outsider,
                      { event_group_id: event_group.id, course_id: course.id, short_name: "Moved" })
        end

        before { event.update!(short_name: "Original") }

        it_behaves_like "a move limited to the destination organization"
      end

      describe "a course" do
        let!(:record) { own_course }
        let(:foreign_keys) { %w[organization_id] }

        def make_request
          api_request(:put, "courses/#{record.id}", outsider, { organization_id: organization.id })
        end

        it_behaves_like "a move limited to the destination organization"
      end

      describe "a split" do
        let!(:record) { create(:split, course: own_course) }
        let(:foreign_keys) { %w[course_id] }

        def make_request
          api_request(:put, "splits/#{record.id}", outsider, { course_id: course.id })
        end

        it_behaves_like "a move limited to the destination organization"
      end

      describe "an effort" do
        let!(:record) { own_effort }
        let(:foreign_keys) { %w[event_id] }

        def make_request
          api_request(:put, "efforts/#{record.id}", outsider, { event_id: event.id })
        end

        it_behaves_like "a move limited to the destination organization"

        it "is denied when the event is blank" do
          api_request(:put, "efforts/#{record.id}", outsider, { event_id: "" })

          expect(response).to have_http_status(:unauthorized)
        end
      end

      describe "a split time" do
        let(:own_split) { create(:split, :start, course: own_course) }
        let(:split) { create(:split, :start, course: course) }
        let(:effort) { create(:effort, event: event) }
        let!(:record) { create(:split_time, effort: own_effort, split: own_split) }
        let(:foreign_keys) { %w[effort_id] }

        before do
          own_event.splits << own_split unless own_event.splits.include?(own_split)
          event.splits << split unless event.splits.include?(split)
        end

        def make_request
          api_request(:put, "split_times/#{record.id}", outsider, { effort_id: effort.id, split_id: split.id })
        end

        it_behaves_like "a move limited to the destination organization"
      end
    end

    describe "through the web" do
      let(:denied_status) { :redirect }

      before { login_as outsider, scope: :user }

      describe "an effort" do
        let!(:record) { own_effort }
        let(:foreign_keys) { %w[event_id] }

        def make_request
          patch effort_path(record), params: { effort: { event_id: event.id } }
        end

        it_behaves_like "a move limited to the destination organization"
      end

      describe "an event group" do
        let!(:record) { own_event_group }
        let(:foreign_keys) { %w[organization_id] }

        def make_request
          patch organization_event_group_path(own_organization, record),
                params: { event_group: { organization_id: organization.id } }
        end

        it_behaves_like "a move limited to the destination organization"
      end

      describe "a course group" do
        let!(:record) { CourseGroup.create!(name: "Own Course Group", organization: own_organization) }
        let(:foreign_keys) { %w[organization_id] }

        def make_request
          patch organization_course_group_path(own_organization, record),
                params: { course_group: { organization_id: organization.id } }
        end

        it_behaves_like "a move limited to the destination organization"

        it "leaves the courses as they were when the move is denied" do
          patch organization_course_group_path(own_organization, record),
                params: { course_group: { organization_id: organization.id, course_ids: [own_course.id] } }

          expect(record.reload.courses).to be_empty
        end
      end

      describe "a raw time" do
        let!(:record) { create(:raw_time, event_group: own_event_group) }
        let(:foreign_keys) { %w[event_group_id] }

        def make_request
          patch raw_time_path(record), params: { raw_time: { event_group_id: event_group.id } }
        end

        it_behaves_like "a move limited to the destination organization"
      end
    end
  end

  describe "moving a split time through its effort" do
    let(:own_organization) { create(:organization, owner: outsider) }
    let(:own_course) { create(:course, organization: own_organization) }
    let(:own_split) { create(:split, :start, course: own_course) }
    let(:own_event) do
      create(:event, event_group: create(:event_group, organization: own_organization), course: own_course)
    end
    let(:own_effort) { create(:effort, event: own_event) }
    let(:split) { create(:split, :start, course: course) }
    let(:effort) { create(:effort, event: event) }

    before do
      own_event.splits << own_split unless own_event.splits.include?(own_split)
      event.splits << split unless event.splits.include?(split)
    end

    it "is not allowed" do
      split_time = create(:split_time, effort: own_effort, split: own_split)
      attributes = { split_times_attributes: [{ id: split_time.id, effort_id: effort.id, split_id: split.id }] }

      expect { api_request(:put, "efforts/#{own_effort.id}", outsider, attributes) }
        .not_to(change { split_time.reload.effort_id })
      expect(response).to have_http_status(:unprocessable_content)
    end
  end

  describe "parent ids in nested attributes" do
    it "are not permitted" do
      expect(nested_attributes(EventGroupParameters, :events_attributes)).not_to include(:event_group_id)
      expect(nested_attributes(CourseParameters, :splits_attributes)).not_to include(:course_id)
    end

    def nested_attributes(parameters_class, key)
      parameters_class.permitted.grep(Hash).find { |hash| hash.key?(key) }.fetch(key)
    end
  end
end
