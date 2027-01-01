require "rails_helper"

RSpec.describe HistoricalFactMatch do
  subject(:match) { described_class.new(organization, personal_info_hash: hash, person_id: person_id) }

  let(:organization) { organizations(:hardrock) }
  let(:person) { people(:bruno_fadel) }
  let(:person_id) { person.id.to_s }
  let(:hash) { fact.personal_info_hash }
  let(:fact) do
    create(:historical_fact, organization: organization, first_name: person.first_name, last_name: person.last_name,
                             gender: person.gender, kind: :dns, year: 2018)
  end

  it "accepts a possible match" do
    expect(match).to be_valid
    expect(match.person_name).to eq("Bruno Fadel")
  end

  it "gives only the initials of a person who hides their name" do
    person.update!(obscure_name: true)

    expect(match.person_name).to eq("B. F.")
  end

  context "when the person is not a possible match" do
    let(:person_id) { people(:rachelle_eichmann).id.to_s }

    it "says so" do
      expect(match).not_to be_valid
      expect(match.error_message).to include("not a possible match")
    end
  end

  context "when a new person is asked for" do
    let(:person_id) { "new" }

    it "accepts it" do
      expect(match).to be_valid
      expect(match.person_name).to eq("new Person")
    end
  end

  ["0", "", nil].each do |missing_id|
    context "when the person id is #{missing_id.inspect}" do
      let(:person_id) { missing_id }

      it "says the person was not found" do
        expect(match).not_to be_valid
        expect(match.error_message).to include("person was not found")
      end
    end
  end

  ["none", "", nil].each do |missing_hash|
    context "when the facts' hash is #{missing_hash.inspect}" do
      let(:hash) { missing_hash }

      before { fact.update_columns(personal_info_hash: nil) }

      it "says the facts were not found" do
        expect(match).not_to be_valid
        expect(match.error_message).to include("facts were not found")
      end
    end
  end

  context "when the facts have already been reconciled" do
    before { fact.update_columns(person_id: people(:rachelle_eichmann).id) }

    it "says so, so a second click doesn't move them to someone else" do
      expect(match).not_to be_valid
      expect(match.error_message).to eq("Those historical facts have already been reconciled.")
    end
  end

  context "when the facts have a placeholder name" do
    let(:fact) do
      create(:historical_fact, organization: organization, first_name: "Anonymous", last_name: "Participant",
                               gender: person.gender, kind: :dns, year: 2018)
    end

    %w[existing new].each do |target|
      context "with #{target == 'new' ? 'a new person' : 'a person'}" do
        let(:person_id) { target == "new" ? "new" : person.id.to_s }

        it "refuses it" do
          expect(match).not_to be_valid
          expect(match.error_message).to eq("Placeholder names are not eligible to link to a Person record.")
        end
      end
    end
  end

  context "when the facts belong to another organization" do
    before { fact.update_columns(organization_id: organizations(:dirty_30_running).id) }

    it "says the facts were not found" do
      expect(match.error_message).to include("facts were not found")
    end
  end
end
