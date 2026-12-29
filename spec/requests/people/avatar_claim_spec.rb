require "rails_helper"

RSpec.describe "People#avatar_claim" do
  include Warden::Test::Helpers

  subject(:make_request) { patch avatar_claim_person_path(person) }

  let(:user) { users(:third_user) }
  let(:claimant) { users(:fourth_user) }
  let(:person) { people(:alfreda_cruickshank) }

  before do
    user.update!(first_name: person.first_name, last_name: person.last_name)
    login_as user, scope: :user
  end

  after { Warden.test_reset! }

  it "claims a person nobody has claimed" do
    make_request

    expect(person.reload.claimant).to eq(user)
  end

  context "when another user has claimed the person" do
    before { person.update!(claimant: claimant) }

    it "leaves the claim alone" do
      make_request

      expect(person.reload.claimant).to eq(claimant)
      expect(flash[:alert]).to eq("Access denied.")
    end

    it "leaves the claim alone when an admin tries" do
      login_as users(:admin_user), scope: :user
      make_request

      expect(person.reload.claimant).to eq(claimant)
    end
  end
end
