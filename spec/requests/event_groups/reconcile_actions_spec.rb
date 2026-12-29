require "rails_helper"

RSpec.describe "Reconciling efforts from the reconcile page" do
  include Warden::Test::Helpers
  include ActionView::RecordIdentifier

  let(:event_group) { event_groups(:rufa_2016) }
  let(:steward) { users(:fifth_user) }
  let(:effort) { efforts(:rufa_2016_finished_first) }
  let(:person) { people(:rachelle_eichmann) }
  let(:stream) { { "Accept" => "text/vnd.turbo-stream.html" } }

  before do
    event_group.organization.stewards << steward
    login_as steward, scope: :user
  end

  after { Warden.test_reset! }

  describe "PATCH associate_people" do
    it "links the effort and removes its row" do
      effort.update_columns(first_name: person.first_name, last_name: person.last_name)
      patch associate_people_event_group_path(event_group), params: { ids: { effort.id => person.id } }, headers: stream

      expect(effort.reload.person).to eq(person)
      expect(response).to have_http_status(:ok)
      expect(response.body).to include(%(action="remove" target="#{dom_id(effort, :reconcile_row)}"))
      expect(response.body).to include("3 unreconciled efforts for RUFA 2016")
    end

    it "leaves alone an effort of another event group" do
      other = efforts(:sum_100k_un_started)
      original_person_id = other.person_id

      patch associate_people_event_group_path(event_group), params: { ids: { other.id => person.id } }, headers: stream

      expect(other.reload.person_id).to eq(original_person_id)
    end

    it "leaves alone an effort someone already reconciled, and removes its row" do
      effort.update_columns(person_id: people(:bruno_fadel).id)

      patch associate_people_event_group_path(event_group), params: { ids: { effort.id => person.id } }, headers: stream

      expect(effort.reload.person).to eq(people(:bruno_fadel))
      expect(response.body).to include(%(action="remove" target="#{dom_id(effort, :reconcile_row)}"))
    end

    it "refuses a person who is no possible match, and shows the row again with the error" do
      patch associate_people_event_group_path(event_group), params: { ids: { effort.id => person.id } }, headers: stream

      expect(effort.reload.person_id).to be_nil
      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include(%(action="replace" target="#{dom_id(effort, :reconcile_row)}"))
      expect(response.body).to include("This change could not be saved")
    end

    it "shows the row again with the error when the link fails" do
      failed = Interactors::Response.new([{ title: "Person could not be saved", detail: { messages: ["invalid"] } }],
                                         "Could not reconcile.", { saved: [], unsaved: [{ effort:, person: }] })
      allow(Interactors::AssignPeopleToEfforts).to receive(:perform!).and_return(failed)
      effort.update_columns(first_name: person.first_name, last_name: person.last_name)

      patch associate_people_event_group_path(event_group), params: { ids: { effort.id => person.id } }, headers: stream

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include(%(action="replace" target="#{dom_id(effort, :reconcile_row)}"))
      expect(response.body).to include("This change could not be saved")
    end
  end

  describe "POST create_people" do
    it "creates a person for the effort and removes its row" do
      effort.update_columns(last_name: "Newcomer")

      expect do
        post create_people_event_group_path(event_group), params: { effort_ids: [effort.id] }, headers: stream
      end.to change(Person, :count).by(1)

      expect(effort.reload.person_id).to be_present
      expect(response.body).to include(%(action="remove" target="#{dom_id(effort, :reconcile_row)}"))
    end

    it "creates nobody for an effort of another event group" do
      other = efforts(:sum_100k_un_started)
      other.update_columns(person_id: nil)

      expect do
        post create_people_event_group_path(event_group), params: { effort_ids: [other.id] }, headers: stream
      end.not_to change(Person, :count)
      expect(other.reload.person_id).to be_nil
    end
  end

  describe "GET reconcile, for the next page" do
    before { stub_const("ReconcilePresenter::PAGE_SIZE", 2) }

    it "gives the efforts after the one named, in a frame of their own" do
      first_two = event_group.unreconciled_efforts.order(:last_name, :id).first(2)
      rest = event_group.unreconciled_efforts.order(:last_name, :id).drop(2)

      get reconcile_event_group_path(event_group, after: first_two.last.id),
          headers: { "Turbo-Frame" => "reconcile_after_#{first_two.last.id}" }

      expect(response.body).to include(%(<turbo-frame id="reconcile_after_#{first_two.last.id}"))
      rest.each { |effort| expect(response.body).to include(dom_id(effort, :reconcile_row)) }
      first_two.each { |effort| expect(response.body).not_to include(dom_id(effort, :reconcile_row)) }
    end
  end
end
