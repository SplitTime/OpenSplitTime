require "rails_helper"

RSpec.describe "Claiming a person" do
  include Warden::Test::Helpers

  subject(:make_request) { patch avatar_claim_person_path(person) }

  let(:user) { users(:third_user) }
  let(:claimant) { users(:fourth_user) }
  let(:person) { people(:alfreda_cruickshank) }

  before do
    user.update!(first_name: person.first_name, last_name: person.last_name)
    person.update!(email: user.email)
    login_as user, scope: :user
  end

  after { Warden.test_reset! }

  shared_examples "refuses the claim" do
    it "refuses the claim" do
      make_request

      expect(person.reload.claimant).to be_nil
      expect(flash[:alert]).to eq("Access denied.")
    end
  end

  it "claims a person who has the user's name and email" do
    make_request

    expect(person.reload.claimant).to eq(user)
  end

  context "when the emails differ only in case" do
    before { person.update!(email: user.email.upcase) }

    it "claims the person" do
      make_request

      expect(person.reload.claimant).to eq(user)
    end
  end

  context "when only the last name matches" do
    before { user.update!(first_name: "Someone") }

    it "claims the person" do
      make_request

      expect(person.reload.claimant).to eq(user)
    end
  end

  context "when the person has a different email" do
    before { person.update!(email: "runner@trailmail.net") }

    it_behaves_like "refuses the claim"
  end

  context "when the person has no email" do
    before { person.update!(email: nil) }

    it_behaves_like "refuses the claim"
  end

  context "when the user has asked to change to the person's email but has not confirmed it" do
    before do
      person.update!(email: "runner@trailmail.net")
      user.update!(email: "runner@trailmail.net")
    end

    it_behaves_like "refuses the claim"
  end

  context "when neither name matches" do
    before { user.update!(first_name: "Someone", last_name: "Else") }

    it_behaves_like "refuses the claim"
  end

  context "when the user has already claimed someone" do
    before { people(:finished_first_utah_us).update!(claimant: user) }

    it_behaves_like "refuses the claim"
  end

  context "when an admin claims a person with a different name and email" do
    let(:admin) { users(:admin_user) }

    before { login_as admin, scope: :user }

    it "claims the person" do
      make_request

      expect(person.reload.claimant).to eq(admin)
    end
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

  describe "the person page" do
    subject(:page_body) do
      get person_path(person)
      response.body
    end

    let(:help) { "Is this you?" }

    it "offers the button when the emails match" do
      expect(page_body).to include("This is me")
      expect(page_body).not_to include(help)
    end

    context "when the emails do not match" do
      before { person.update!(email: "runner@trailmail.net") }

      it "explains why there is no button without showing the email" do
        expect(page_body).to include(help, "mailto:mark@opensplittime.org")
        expect(page_body).not_to include("This is me")
        expect(page_body).not_to include("runner@trailmail.net")
        expect(page_body).not_to include("translation missing")
      end

      it "does not confirm a guess at a hidden name" do
        person.update!(obscure_name: true)

        expect(page_body).not_to include(help)
      end

      it "leaves the explanation out for someone with another name" do
        user.update!(first_name: "Someone", last_name: "Else")

        expect(page_body).not_to include(help)
      end

      it "leaves the explanation out when the person is claimed" do
        person.update!(claimant: claimant)

        expect(page_body).not_to include(help)
      end

      it "leaves the explanation out for visitors" do
        logout(:user)

        expect(page_body).not_to include(help)
      end
    end
  end
end
