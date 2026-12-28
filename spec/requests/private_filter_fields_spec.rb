require "rails_helper"

RSpec.describe "Filtering and sorting by private fields" do
  include Warden::Test::Helpers

  after { Warden.test_reset! }

  describe "public pages that list efforts" do
    let(:event) { events(:hardrock_2014) }
    let(:effort) { efforts(:hardrock_2014_keith_metz) }
    let(:all_paths) do
      {
        spread: ->(params) { spread_event_path(event, params) },
        summary: ->(params) { summary_event_path(event, params) },
      }
    end

    [:spread, :summary].each do |page|
      it "ignores a birthdate filter on the #{page} page" do
        get all_paths[page].call(filter: { birthdate: "1900-01-01" })

        expect(response).to have_http_status(:ok)
        expect(response.body).to include("Keith Metz")
      end

      it "ignores an age filter on the #{page} page" do
        get all_paths[page].call(filter: { age: "1" })

        expect(response).to have_http_status(:ok)
        expect(response.body).to include("Keith Metz")
      end
    end

    it "still filters by gender" do
      get spread_event_path(event, filter: { gender: "female" })

      expect(response.body).not_to include("Keith Metz")
    end
  end

  describe "sorting the spread page" do
    let(:event) { events(:hardrock_2015) }
    let(:chosen) { event.efforts.where.not(person_id: nil).order(:id).first(3) }

    before do
      event.efforts.where.not(id: chosen).destroy_all
      chosen.zip([40, 60, 50], %w[1975-01-01 1955-01-01 1965-01-01]) do |effort, age, birthdate|
        effort.update_columns(age: age, birthdate: birthdate, gender: 0)
      end
    end

    def positions(sort)
      get spread_event_path(event, sort: sort)
      expect(response).to have_http_status(:ok)

      chosen.each_index.sort_by { |index| response.body.index("/efforts/#{chosen[index].slug}\"") }
    end

    it "ignores a birthdate sort" do
      expect(positions("birthdate")).to eq(positions(nil))
      expect(positions("-birthdate")).to eq(positions(nil))
    end

    it "sorts by age" do
      expect(positions("gender,age")).to eq([0, 2, 1])
      expect(positions("gender,-age")).to eq([1, 2, 0])
    end

    it "puts a person with a hidden age last in either direction" do
      chosen[2].person.update!(hide_age: true)

      expect(positions("age")).to eq([0, 1, 2])
      expect(positions("-age")).to eq([1, 0, 2])
    end
  end

  describe "GET /api/v1/people" do
    let(:person) { people(:bruno_fadel) }

    before do
      person.update!(birthdate: "1981-02-03", email: "private@example.com", phone: "3035550199")
      login_as users(:third_user), scope: :user
    end

    { birthdate: "1900-01-01", email: "nobody@example.com", phone: "3035550000" }.each do |field, value|
      it "ignores a filter by #{field}" do
        get "/api/v1/people", params: { filter: { field => value, last_name: person.last_name } }

        expect(response).to have_http_status(:ok)
        expect(response.parsed_body["data"].pluck("id")).to include(person.id.to_s)
      end
    end

    %w[birthdate email phone].each do |field|
      it "ignores a sort by #{field}" do
        runners = [["Aaa", "1981-05-05", "b@example.com", "3035550102"], ["Bbb", "1980-05-05", "a@example.com", "3035550101"]]
        runners.each do |first_name, birthdate, email, phone|
          Person.create!(first_name: first_name, last_name: "Sortable", gender: :male, birthdate: birthdate,
                         email: email, phone: phone)
        end
        ascending, descending = [field, "-#{field}"].map do |sort|
          get "/api/v1/people", params: { filter: { last_name: "Sortable" }, sort: sort }
          response.parsed_body["data"].pluck("id")
        end

        expect(ascending.size).to eq(2)
        expect(ascending).to eq(descending)
      end
    end
  end
end
