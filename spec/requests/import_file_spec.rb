require "rails_helper"

RSpec.describe "Importing a file through the API" do
  let(:owner) { create(:user) }
  let(:headers) { { "Authorization" => "bearer #{JsonWebToken.encode({ sub: owner.id })}" } }
  let(:organization) { create(:organization, owner: owner) }
  let(:event_group) { create(:event_group, organization: organization) }
  let(:event) { create(:event, event_group: event_group) }
  let(:file_path) { file_fixture("test_efforts_utf_8.csv").to_s }

  %w[csv_efforts csv_raw_times csv_splits].each do |data_format|
    it "ignores a file given as a string for #{data_format}" do
      [api_v1_event_path(event), api_v1_event_group_path(event_group)].each do |path|
        post "#{path}/import", params: { data_format: data_format, file: file_path }, headers: headers

        expect(response).to have_http_status(:unprocessable_content)
        expect(response.body).to include("File not found")
        expect(response.body).not_to include(File.read(file_path).lines.last.strip)
      end
    end
  end

  it "accepts an uploaded file" do
    file = Rack::Test::UploadedFile.new(file_path, "text/csv")

    make_request = -> { post "#{api_v1_event_path(event)}/import", params: { data_format: "csv_efforts", file: file }, headers: headers }
    expect(&make_request).to(change { event.efforts.count })
  end
end
