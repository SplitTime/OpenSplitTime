require "rails_helper"

# The server serves only admins for now, so a race director's rights are checked on the tool itself.
RSpec.describe OstMcp::Tools::ReconcileEfforts do
  let(:race_director) { users(:third_user) }
  let(:admin) { users(:admin_user) }
  let(:effort) { efforts(:hardrock_2015_rachelle_eichmann) }
  let(:older_effort) { efforts(:hardrock_2014_rachelle_eichmann) }
  let(:rachelle) { people(:rachelle_eichmann) }
  let(:stranger) { Person.create!(first_name: "Zebulon", last_name: "Atall", gender: :male) }

  before do
    # Fixtures hold a slug without its history, which a new person of the same name would collide with
    FriendlyId::Slug.create!(sluggable: rachelle, slug: rachelle.slug)
    organizations(:hardrock).update_columns(created_by: race_director.id)
    rachelle.update_columns(email: nil, phone: nil, birthdate: "1992-06-14")
    effort.update_columns(person_id: nil, email: nil, phone: "7204182296", birthdate: nil)
    older_effort.update_columns(person_id: nil, email: "rachelle.runs@trailmail.net", phone: nil, birthdate: nil)
  end

  def reconcile(user, **arguments)
    auth_info = MCP::Server::OAuth::AccessToken.new(token: "test", client_id: "test", subject: user.id.to_s,
                                                    scopes: %w[read write])
    described_class.call(server_context: Struct.new(:auth_info).new(auth_info), effort_ids: [effort.id], **arguments)
  end

  context "when a race director links with only a name to go on" do
    it "previews and saves the link without changing the person's details" do
      preview = reconcile(race_director, person_id: rachelle.id)
      expect(preview.structured_content[:changed_fields]).to be_empty

      reconcile(race_director, person_id: rachelle.id, dry_run: false)
      expect(effort.reload.person).to eq(rachelle)
      expect(rachelle.reload.phone).to be_nil
    end
  end

  context "when a race director links an effort that gives the person's birthdate" do
    before { effort.update_columns(birthdate: "1992-06-14") }

    it "previews and saves the person's new details" do
      preview = reconcile(race_director, person_id: rachelle.id)
      expect(preview.structured_content[:changed_fields]).to include("phone")

      reconcile(race_director, person_id: rachelle.id, dry_run: false)
      expect(rachelle.reload.phone).to eq("7204182296")
    end
  end

  it "refuses a race director's link to someone who is not a possible match" do
    result = reconcile(race_director, person_id: stranger.id, dry_run: false)

    expect(result).to be_error
    expect(result.content.first[:text]).to include("not a possible match for effort #{effort.id}")
    expect(effort.reload.person_id).to be_nil
  end

  it "gives a race director's new person the details of every effort" do
    result = reconcile(race_director, effort_ids: [effort.id, older_effort.id], dry_run: false)

    expect(result).not_to be_error
    expect(effort.reload.person).to have_attributes(email: "rachelle.runs@trailmail.net", phone: "7204182296")
    expect(older_effort.reload.person_id).to eq(effort.person_id)
  end

  it "previews and saves an admin's link to anyone, with the effort's details" do
    preview = reconcile(admin, person_id: stranger.id)
    expect(preview.structured_content[:changed_fields]).to include("phone")

    reconcile(admin, person_id: stranger.id, dry_run: false)
    expect(effort.reload.person).to eq(stranger)
    expect(stranger.reload.phone).to eq("7204182296")
  end
end
