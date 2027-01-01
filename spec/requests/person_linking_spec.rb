require "rails_helper"

# Anyone can create an organization, so being able to edit one doesn't make its organizer trusted with other people's
# records.
RSpec.describe "Linking efforts and historical facts to people" do
  include Warden::Test::Helpers
  include ActiveJob::TestHelper

  let(:organizer) { users(:third_user) }
  let(:organization) { Organization.create!(name: "Outsider Org", created_by: organizer.id) }
  let(:event_group) do
    EventGroup.create!(name: "Outsider Group", organization: organization, home_time_zone: "UTC",
                       created_by: organizer.id)
  end
  let(:course) { create(:course, :with_splits, organization: organization) }
  let(:event) do
    create(:event, event_group: event_group, course: course, scheduled_start_time: "2024-06-01 06:00:00")
  end
  let(:person) do
    Person.create!(first_name: "Zebulon", last_name: "Hiddenname", gender: :male, birthdate: "1980-05-17",
                   email: "zeb@trailmail.net", phone: "3034180001", obscure_name: true)
  end
  let(:effort) { create_effort("Zebulon", "Hiddenname") }
  let(:stranger) { create_effort("Nobody", "Atall") }

  before { login_as organizer, scope: :user }
  after { Warden.test_reset! }

  def create_effort(first_name, last_name, **attributes)
    create(:effort, event: event, first_name: first_name, last_name: last_name, gender: :male, birthdate: nil,
                    email: "organizer@trailmail.net", phone: "7204182296", **attributes)
  end

  def contact_details
    person.reload.slice(:email, :phone, :birthdate, :city, :state_code)
  end

  describe "event group associate_people" do
    def associate(ids)
      patch associate_people_event_group_path(event_group), params: { ids: ids }
    end

    it "links a possible match without changing their details or showing a hidden name" do
      expect { associate(effort.id => person.id) }.not_to(change { contact_details })

      expect(effort.reload.person).to eq(person)
      expect(flash[:success]).to include("Reconciled Z. H.")
      expect(flash[:warning]).to be_nil
    end

    it "brings the person's details, except the email, up to date when the effort gives one they already have" do
      effort.update!(birthdate: person.birthdate)
      associate(effort.id => person.id)

      expect(person.reload).to have_attributes(email: "zeb@trailmail.net", phone: "7204182296")
    end

    it "leaves the email alone when efforts are matched automatically" do
      effort.update!(birthdate: person.birthdate)
      EffortAutoReconciler.reconcile(event_group)

      expect(effort.reload.person).to eq(person)
      expect(person.reload).to have_attributes(email: "zeb@trailmail.net", phone: "7204182296")
    end

    context "when an admin links them" do
      before { login_as users(:admin_user), scope: :user }

      it "brings the person's details up to date with only a name to go on" do
        associate(effort.id => person.id)

        expect(effort.reload.person).to eq(person)
        expect(person.reload).to have_attributes(email: "organizer@trailmail.net", phone: "7204182296")
      end

      it "still refuses someone who is not a possible match" do
        expect { associate(stranger.id => person.id) }.not_to(change { contact_details })
        expect(stranger.reload.person_id).to be_nil
      end
    end

    it "links a match whose name is different but whose email is the same" do
      stranger.update!(email: person.email)
      associate(stranger.id => person.id)

      expect(stranger.reload.person).to eq(person)
    end

    it "refuses someone who is not a possible match, and links the rest" do
      associate(stranger.id => person.id, effort.id => person.id)

      expect(stranger.reload.person_id).to be_nil
      expect(effort.reload.person).to eq(person)
      expect(flash[:warning]).to include("Reconciled Z. H.", "Nobody Atall could not be linked")
    end

    it "takes no wildcards in a name" do
      wildcard = create_effort("%", "%")
      associate(wildcard.id => person.id)

      expect(wildcard.reload.person_id).to be_nil
    end

    it "refuses an effort of another event group" do
      other = efforts(:rufa_2016_finished_first)
      match = Person.find_by!(first_name: other.first_name, last_name: other.last_name)
      event

      expect { associate(other.id => match.id) }.not_to(change { other.reload.person_id })
      expect(flash[:success]).to be_nil
      expect(flash[:warning]).to include("1 effort could not be linked")
    end

    it "refuses an effort that is already linked" do
      effort.update!(person: people(:bruno_fadel))

      expect { associate(effort.id => person.id) }.not_to(change { effort.reload.person_id })
    end
  end

  describe "historical facts associate_people and create_people" do
    let(:fact) do
      create(:historical_fact, organization: organization, first_name: "Zebulon", last_name: "Hiddenname",
                               gender: :male, kind: :dns, year: 2025, email: "organizer@trailmail.net")
    end
    let(:unrelated_fact) do
      create(:historical_fact, organization: organization, first_name: "Nobody", last_name: "Atall", gender: :male,
                               kind: :dns, year: 2025)
    end

    def match(fact, person_id)
      if person_id == "new"
        post create_people_organization_historical_facts_path(organization),
             params: { fact_ids: [fact.id] }, as: :turbo_stream
      else
        patch associate_people_organization_historical_facts_path(organization),
              params: { ids: { fact.id => person_id } }, as: :turbo_stream
      end
    end

    it "links a possible match without changing their details or showing a hidden name" do
      expect { match(fact, person.id) }.not_to(change { contact_details })

      expect(fact.reload.person).to eq(person)
      expect(response).to have_http_status(:ok)
      expect(response.body).to include(%(action="remove" target="reconcile_row_historical_fact_#{fact.id}"))
      expect(response.body).not_to include("Hiddenname")
    end

    [{ birthdate: "1980-05-17" }, { phone: "3034180001" }].each do |known|
      it "gives the organizer no way to claim a person whose #{known.keys.first} they know" do
        organizer.update!(first_name: "Zebulon")
        fact.update!(email: organizer.email, **known)
        match(fact, person.id)
        patch avatar_claim_person_path(person)

        expect(fact.reload.person).to eq(person)
        expect(person.reload).to have_attributes(email: "zeb@trailmail.net", claimant: nil)
      end
    end

    it "gives the organizer no way to claim a person who has no email" do
      person.update!(email: nil)
      organizer.update!(first_name: "Zebulon")
      fact.update!(email: organizer.email, birthdate: "1980-05-17")
      match(fact, person.id)
      patch avatar_claim_person_path(person)

      expect(fact.reload.person).to eq(person)
      expect(person.reload).to have_attributes(email: nil, claimant: nil)
    end

    it "refuses someone who is not a possible match, and shows the runner's card again" do
      match(unrelated_fact, person.id)

      expect(unrelated_fact.reload.person_id).to be_nil
      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include("not a possible match")
      expect(response.body).to include(%(action="replace" target="reconcile_row_historical_fact_#{unrelated_fact.id}"))
      expect(response.body).not_to include("Hiddenname")
    end

    it "refuses facts someone has already linked, and takes their card away" do
      fact.update_columns(person_id: people(:bruno_fadel).id)
      match(fact, person.id)

      expect(fact.reload.person_id).to eq(people(:bruno_fadel).id)
      expect(response.body).to include("already been reconciled")
      expect(response.body).to include(%(action="remove" target="reconcile_row_historical_fact_#{fact.id}"))
    end

    it "brings the person's details up to date when an admin links them with only a name to go on" do
      login_as users(:admin_user), scope: :user
      match(fact, person.id)

      expect(fact.reload.person).to eq(person)
      expect(person.reload.email).to eq("organizer@trailmail.net")
    end

    it "refuses facts that don't exist" do
      patch associate_people_organization_historical_facts_path(organization),
            params: { ids: { "0" => person.id } }, as: :turbo_stream

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include("Those historical facts were not found")
    end

    it "refuses another organization's fact" do
      other_fact = create(:historical_fact, organization: organizations(:rattlesnake_ramble), first_name: "Zebulon",
                                            last_name: "Hiddenname", gender: :male, kind: :dns, year: 2025)
      match(other_fact, person.id)

      expect(other_fact.reload.person_id).to be_nil
      expect(response.body).to include("Those historical facts were not found.")
    end

    it "links every fact with the same personal details" do
      same_runner = create(:historical_fact, organization: organization, first_name: "Zebulon", last_name: "Hiddenname",
                                             gender: :male, kind: :dnf, year: 2024)
      match(fact, person.id)

      expect([fact, same_runner].map { |record| record.reload.person }).to all eq(person)
    end

    it "returns to the reconcile page when asked for HTML" do
      patch associate_people_organization_historical_facts_path(organization),
            params: { ids: { fact.id => person.id } }

      expect(fact.reload.person).to eq(person)
      expect(response).to redirect_to(reconcile_organization_historical_facts_path(organization))
    end

    it "creates a new person" do
      expect { match(unrelated_fact, "new") }.to change(Person, :count).by(1)
      expect(unrelated_fact.reload.person).to have_attributes(first_name: "Nobody", last_name: "Atall")
    end

    it "makes no person for a placeholder name" do
      placeholder = create(:historical_fact, organization: organization, first_name: "Anonymous",
                                             last_name: "Participant", gender: :male, kind: :dns, year: 2025)

      expect { match(placeholder, "new") }.not_to change(Person, :count)
      expect(response.body).to include("Placeholder names are not eligible to link to a Person record.")
    end
  end

  describe "the effort form and imports" do
    it "ignores a person when creating an effort" do
      post efforts_path, params: { effort: { event_id: event.id, first_name: "Made", last_name: "Up", gender: "male",
                                             person_id: person.id, participant_id: person.id } }

      expect(event.efforts.reload.sole).to have_attributes(first_name: "Made", person_id: nil)
    end

    it "ignores a person when updating an effort" do
      patch effort_path(effort), params: { effort: { city: "Ouray", person_id: person.id } }

      expect(effort.reload).to have_attributes(city: "Ouray", person_id: nil)
    end

    it "ignores a person in an import" do
      event
      Tempfile.create(["entrants", ".csv"]) do |file|
        file.write("First Name,Last Name,Gender,Person ID\nMade,Up,M,#{person.id}\n")
        file.flush
        perform_enqueued_jobs(only: ImportAsyncJob) do
          post import_jobs_path,
               params: { import_job: { parent_type: "EventGroup", parent_id: event_group.id,
                                       format: "event_group_entrants",
                                       files: Rack::Test::UploadedFile.new(file.path, "text/csv") } }
        end
      end

      expect(event.efforts.reload.sole).to have_attributes(first_name: "Made", person_id: nil)
    end
  end

  describe "effort unlink_person" do
    before { effort.update!(person: person) }

    it "is refused to an organizer" do
      expect { patch unlink_person_effort_path(effort) }.not_to(change { effort.reload.person_id })
    end

    it "unlinks the effort for an admin, from the button on the person's page" do
      login_as users(:admin_user), scope: :user
      get person_path(person)
      expect(response.body).to include(unlink_person_effort_path(effort))

      patch unlink_person_effort_path(effort), headers: { "Referer" => person_url(person) }

      expect(effort.reload.person_id).to be_nil
      expect(response).to redirect_to(person_url(person))
    end
  end
end
