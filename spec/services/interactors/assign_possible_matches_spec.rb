require "rails_helper"

RSpec.describe Interactors::AssignPossibleMatches do
  subject(:response) { described_class.perform!(event_group, id_hash) }

  let(:event_group) { event_groups(:rufa_2016) }
  let(:effort) { efforts(:rufa_2016_finished_first) }
  let(:stranger) { efforts(:rufa_2016_finished_second) }
  let(:other_group_effort) { efforts(:hardrock_2015_rachelle_eichmann) }
  let(:person) { Person.create!(first_name: "Finished", last_name: "Firstly", gender: :male) }

  before { stranger.update_columns(first_name: "Nobody", last_name: "Atall", birthdate: nil) }

  context "when the person is a possible match" do
    let(:id_hash) { { effort.id.to_s => person.id.to_s } }

    it "links the effort" do
      expect(response).to be_successful
      expect(response.resources[:saved].pluck(:effort)).to eq([effort])
      expect(effort.reload.person).to eq(person)
    end
  end

  context "when one of the people is not a possible match" do
    let(:id_hash) { { effort.id => person.id, stranger.id => person.id } }

    it "links the rest and returns the refused effort as unsaved, with the reason" do
      expect(response).not_to be_successful
      expect(response.message).to include("Reconciled Finished Firstly")
      expect(response.errors).to contain_exactly(
        title: "Nobody Atall could not be linked", detail: { messages: ["The person is not a possible match"] },
      )
      expect(response.resources[:saved].pluck(:effort)).to eq([effort])
      expect(response.resources[:unsaved].pluck(:effort)).to eq([stranger])
      expect(stranger.reload.person_id).to be_nil
    end
  end

  context "when the effort has a placeholder name" do
    let(:id_hash) { { effort.id => person.id } }

    before do
      person.update_columns(email: "finished.firstly@runners.test")
      effort.update_columns(first_name: "Anonymous", last_name: "Participant", email: person.email)
    end

    it "refuses it, even for a person its email matches" do
      expect(response).not_to be_successful
      expect(response.errors).to contain_exactly(
        title: "Anonymous Participant could not be linked",
        detail: { messages: ["Placeholder names are not eligible to link to a Person record"] },
      )
      expect(response.resources[:unsaved].pluck(:effort)).to eq([effort])
      expect(effort.reload.person_id).to be_nil
    end
  end

  context "when the effort is in another event group" do
    let(:person) { people(:rachelle_eichmann) }
    let(:id_hash) { { other_group_effort.id => person.id } }

    before { other_group_effort.update_columns(person_id: nil) }

    it "links nothing and says so without naming the effort" do
      expect(response).not_to be_successful
      expect(response.message).to eq("No efforts were reconciled. ")
      expect(response.errors.pluck(:title)).to eq(["1 effort could not be linked"])
      expect(response.resources).to eq(saved: [], unsaved: [])
      expect(other_group_effort.reload.person_id).to be_nil
    end
  end

  context "when no efforts are given" do
    let(:id_hash) { {} }

    it "links nothing" do
      expect(response.message).to eq("No pairs were provided. ")
    end
  end
end
