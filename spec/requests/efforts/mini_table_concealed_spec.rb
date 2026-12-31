require "rails_helper"

RSpec.describe "Efforts#mini_table with a concealed event" do
  include Warden::Test::Helpers

  subject(:make_request) do
    post mini_table_efforts_path,
         params: { effort_ids: [concealed_effort.id, visible_effort.id], target: "popover_target" },
         as: :json,
         headers: { "Accept" => "text/vnd.turbo-stream.html" }
  end

  let(:concealed_effort) { efforts(:hardrock_2014_keith_metz) }
  let(:visible_effort) { efforts(:sum_100k_drop_anvil) }
  let(:organization) { concealed_effort.event_group.organization }
  let(:other_user) { users(:third_user) }

  before { concealed_effort.event_group.update!(concealed: true) }

  after { Warden.test_reset! }

  shared_examples "lists only the visible effort" do
    it "lists only the visible effort" do
      make_request

      expect(response).to have_http_status(:ok)
      expect(response.body).to include(effort_path(visible_effort))
      expect(response.body).not_to include("Metz")
      expect(response.body).not_to include(effort_path(concealed_effort))
    end
  end

  shared_examples "lists both efforts" do
    it "lists both efforts" do
      make_request

      expect(response.body).to include(effort_path(visible_effort))
      expect(response.body).to include("Keith Metz")
    end
  end

  context "when the viewer is not signed in" do
    it_behaves_like "lists only the visible effort"
  end

  context "when the viewer has no role in the organization" do
    before { login_as other_user, scope: :user }

    it_behaves_like "lists only the visible effort"
  end

  context "when the viewer is a steward of the organization" do
    before do
      organization.stewards << other_user
      login_as other_user, scope: :user
    end

    it_behaves_like "lists both efforts"
  end

  context "when the viewer is an admin" do
    before { login_as users(:admin_user), scope: :user }

    it_behaves_like "lists both efforts"
  end
end
