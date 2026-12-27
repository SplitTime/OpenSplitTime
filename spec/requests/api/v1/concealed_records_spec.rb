require "rails_helper"

RSpec.describe "Concealed records in the API" do
  let(:outsider) { users(:third_user) }
  let(:steward) { users(:fourth_user) }
  let(:owner) { users(:fifth_user) }
  let(:admin) { users(:admin_user) }

  let(:organization) { organizations(:dirty_30_running) }
  let(:event_group) { event_groups(:sum) }
  let(:event) { events(:sum_55k) }
  let(:effort) { efforts(:sum_55k_series_finisher) }
  let(:split_time) { effort.split_times.first }
  let(:aid_station) { event.aid_stations.first }
  let(:split) { event.splits.first }
  let(:course) { event.course }
  let(:raw_time) { event_group.raw_times.first }

  let(:record_paths) do
    {
      "event group" => "event_groups/#{event_group.id}",
      "event group by slug" => "event_groups/#{event_group.slug}",
      "event" => "events/#{event.id}",
      "event spread" => "events/#{event.id}/spread",
      "effort" => "efforts/#{effort.id}",
      "effort with times row" => "efforts/#{effort.id}/with_times_row",
      "split time" => "split_times/#{split_time.id}",
      "aid station" => "aid_stations/#{aid_station.id}",
      "split" => "splits/#{split.id}",
      "course" => "courses/#{course.id}",
      "raw times" => "event_groups/#{event_group.id}/raw_times",
      "raw time" => "event_groups/#{event_group.id}/raw_times/#{raw_time.id}",
    }
  end

  before do
    organization.update!(created_by: owner.id)
    Stewardship.create!(user: steward, organization: organization)
  end

  def api_request(verb, path, user, params = {})
    headers = user ? { "Authorization" => "bearer #{JsonWebToken.encode({ sub: user.id })}" } : {}
    send(verb, "/api/v1/#{path}", params: params, headers: headers)
  end

  def statuses_for(user)
    record_paths.transform_values do |path|
      api_request(:get, path, user)
      response.status
    end
  end

  def related_effort_ids
    response.parsed_body.dig("data", "relationships", "efforts", "data").map { |item| item["id"].to_i }
  end

  context "when the event group is visible" do
    it "shows every record to any signed-in user" do
      expect(statuses_for(outsider).values).to all(eq(200))
    end

    it "shows the course to a visitor who is not signed in" do
      api_request(:get, "courses/#{course.id}", nil)
      expect(response).to have_http_status(:ok)
    end
  end

  context "when the event group is concealed" do
    before { event_group.update!(concealed: true) }

    it "finds none of its records for a user outside the organization" do
      expect(statuses_for(outsider).values).to all(eq(404))
    end

    it "shows every record to a steward, the owner, and an admin" do
      [steward, owner, admin].each { |user| expect(statuses_for(user).values).to all(eq(200)) }
    end

    it "does not show the course to a visitor who is not signed in" do
      api_request(:get, "courses/#{course.id}", nil)
      expect(response).to have_http_status(:not_found)
    end

    it "does not let a user outside the organization look up entrants by bib number" do
      row = { raw_time_row: { raw_times: [{ bib_number: effort.bib_number.to_s, split_name: split.base_name,
                                            sub_split_kind: "in", entered_time: "08:00:00" }] } }
      api_request(:post, "event_groups/#{event_group.id}/enrich_raw_time_row", outsider, { data: row })

      expect(response).to have_http_status(:not_found)
    end

    it "saves only the record's own columns in its history", :versioning do
      expect do
        api_request(:patch, "efforts/#{effort.id}", steward, { data: { attributes: { city: "Ouray" } } })
      end.to change { effort.versions.count }.by(1)
      expect(effort.versions.last.object.keys).to match_array(Effort.column_names)
    end

    it "still lets a steward change and delete its records" do
      api_request(:patch, "efforts/#{effort.id}", steward, { data: { attributes: { city: "Ouray" } } })
      expect(response).to have_http_status(:ok)
      expect(effort.reload.city).to eq("Ouray")

      api_request(:patch, "split_times/#{split_time.id}", steward, { data: { attributes: { data_status: "questionable" } } })
      expect(response).to have_http_status(:ok)
      expect(split_time.reload).to be_questionable

      api_request(:delete, "split_times/#{effort.split_times.last.id}", steward)
      expect(response).to have_http_status(:ok)
    end

    describe "a visible person who took part in it" do
      let(:person) { effort.person }
      let(:visible_effort) { efforts(:ggd30_12m_series_finisher) }

      it "lists only efforts in visible events for a user outside the organization" do
        api_request(:get, "people/#{person.id}", outsider, { include: "efforts" })

        expect(response).to have_http_status(:ok)
        expect(related_effort_ids).to contain_exactly(visible_effort.id)
        expect(response.parsed_body["included"].map { |item| item["id"].to_i }).to contain_exactly(visible_effort.id)
      end

      it "leaves those efforts out of the list of people" do
        api_request(:get, "people", outsider, { filter: { id: person.id }, include: "efforts" })

        expect(response).to have_http_status(:ok)
        expect(response.parsed_body["included"].map { |item| item["id"].to_i }).to contain_exactly(visible_effort.id)
      end

      it "lists every effort for a steward and an admin" do
        [steward, admin].each do |user|
          api_request(:get, "people/#{person.id}", user)
          expect(related_effort_ids).to contain_exactly(visible_effort.id, effort.id)
        end
      end
    end
  end

  context "when everything in an organization is concealed" do
    let(:event_group) { event_groups(:ramble) }
    let(:organization) { organizations(:rattlesnake_ramble) }
    let(:person) { event_group.efforts.where.not(person_id: nil).first.person }

    before { event_group.update!(concealed: true) }

    it "does not show the organization or its people to a user outside it" do
      expect([organization.reload, person.reload]).to all(be_concealed)

      ["organizations/#{organization.id}", "people/#{person.id}"].each do |path|
        api_request(:get, path, outsider)
        expect(response).to have_http_status(:not_found)
      end
    end

    it "shows the organization to a steward" do
      api_request(:get, "organizations/#{organization.id}", steward)
      expect(response).to have_http_status(:ok)
    end
  end
end
