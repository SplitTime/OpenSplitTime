require "rails_helper"

RSpec.describe "Import jobs CSV templates" do
  include Warden::Test::Helpers

  subject(:download) do
    get csv_templates_import_jobs_path(format: :csv),
        params: { import_job_format: import_job_format, parent_type: "Event", parent_id: parent_id }
  end

  let(:event) { events(:hardrock_2014) }
  let(:parent_id) { event.id }
  let(:import_job_format) { "event_entrants_with_elapsed_times" }
  let(:user) { users(:third_user) }

  before { login_as user, scope: :user }
  after { Warden.test_reset! }

  context "when the user is an admin" do
    let(:user) { users(:admin_user) }

    it "sends the template with the event's split names" do
      download

      expect(response).to have_http_status(:ok)
      expect(response.media_type).to eq("text/csv")
      expect(response.body).to include("First Name", "Telluride In", "Finish")
    end

    context "when the event does not exist" do
      let(:parent_id) { 0 }

      it "raises a not found error" do
        expect { download }.to raise_error(ActiveRecord::RecordNotFound)
      end
    end
  end

  context "when the user owns the event's organization" do
    before { event.organization.update_columns(created_by: user.id) }

    it "sends the template" do
      download
      expect(response).to have_http_status(:ok)
    end
  end

  context "when the user may not import into the event" do
    before { event.organization.update_columns(created_by: users(:admin_user).id) }

    it "denies access" do
      download

      expect(response).to redirect_to(root_path)
      expect(response.body).not_to include("Telluride")
    end
  end
end
