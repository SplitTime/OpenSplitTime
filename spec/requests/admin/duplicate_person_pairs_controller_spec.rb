require "rails_helper"

RSpec.describe "Admin::DuplicatePersonPairsController" do
  include Warden::Test::Helpers
  include ActiveJob::TestHelper

  let(:admin) { users(:admin_user) }
  let(:non_admin) { users(:third_user) }
  let(:people_in_pair) { [people(:carmine_adams), people(:alfreda_cruickshank)].sort_by(&:id) }
  let(:person_a) { people_in_pair.first }
  let(:person_b) { people_in_pair.last }
  let!(:pair) { DuplicatePersonPair.create!(person_a: person_a, person_b: person_b, tier: :definitive) }

  after { Warden.test_reset! }

  describe "GET /admin/duplicate_person_pairs" do
    it "shows pending pairs to an admin" do
      login_as admin, scope: :user
      get admin_duplicate_person_pairs_path

      expect(response).to have_http_status(:ok)
      expect(response.body).to include(person_a.full_name, person_b.full_name)
    end

    it "leaves out dismissed pairs" do
      pair.dismiss!(admin)
      login_as admin, scope: :user
      get admin_duplicate_person_pairs_path

      expect(response.body).not_to include("dismiss_pair_#{pair.id}")
    end

    it "filters by tier" do
      login_as admin, scope: :user
      get admin_duplicate_person_pairs_path(tier: "possible")

      expect(response.body).not_to include("dismiss_pair_#{pair.id}")
    end

    it "shows a pending count badge in the nav" do
      login_as admin, scope: :user
      get admin_duplicate_person_pairs_path

      expect(response.body).to include("Possible duplicate people waiting for review")
    end

    it "shows no badge when nothing is pending" do
      pair.dismiss!(admin)
      login_as admin, scope: :user
      get admin_duplicate_person_pairs_path

      expect(response.body).not_to include("Possible duplicate people waiting for review")
    end

    it "denies a non-admin" do
      login_as non_admin, scope: :user
      get admin_duplicate_person_pairs_path

      expect(response).to redirect_to(root_path)
      expect(flash[:alert]).to eq("Access denied.")
    end
  end

  describe "PATCH /admin/duplicate_person_pairs/:id/dismiss" do
    it "dismisses the pair for an admin" do
      login_as admin, scope: :user
      patch dismiss_admin_duplicate_person_pair_path(pair)

      expect(response).to redirect_to(admin_duplicate_person_pairs_path)
      expect(pair.reload).to have_attributes(status: "dismissed", reviewed_by: admin)
      expect(pair.evidence_at_review).to be_present
    end

    it "denies a non-admin" do
      login_as non_admin, scope: :user
      patch dismiss_admin_duplicate_person_pair_path(pair)

      expect(pair.reload).to be_pending
    end
  end

  describe "POST /admin/duplicate_person_pairs/scan" do
    it "enqueues a scan for an admin" do
      login_as admin, scope: :user

      expect { post scan_admin_duplicate_person_pairs_path }.to have_enqueued_job(FindDuplicatePeopleJob)
      expect(response).to redirect_to(admin_duplicate_person_pairs_path)
    end

    it "denies a non-admin" do
      login_as non_admin, scope: :user

      expect { post scan_admin_duplicate_person_pairs_path }.not_to have_enqueued_job(FindDuplicatePeopleJob)
    end
  end

  describe "merging a pair from the review page" do
    before { login_as admin, scope: :user }

    it "returns to the review page and removes the pair" do
      return_to = admin_duplicate_person_pairs_path
      put combine_person_path(person_a, target_id: person_b, return_to: return_to)

      expect(response).to redirect_to(return_to)
      expect(Person.find_by(id: person_b.id)).to be_nil
      expect(DuplicatePersonPair.find_by(id: pair.id)).to be_nil
    end

    it "records the merge in the pair's versions, with the admin as reviewer", :versioning do
      put combine_person_path(person_a, target_id: person_b)

      version = PaperTrail::Version.where(item_type: "DuplicatePersonPair", item_id: pair.id).last
      expect(version.changeset["status"]).to eq(["pending", "merged"])
      expect(version.changeset["reviewed_by_id"]).to eq([nil, admin.id])
      expect(version.whodunnit).to eq(admin.id.to_s)
    end

    it "ignores a return_to on another host" do
      put combine_person_path(person_a, target_id: person_b, return_to: "https://example.org/elsewhere")

      expect(response).to redirect_to(person_path(person_a))
    end
  end
end
