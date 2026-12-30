require "rails_helper"

RSpec.describe HistoricalFactReconciler do
  subject do
    described_class.new(parent, personal_info_hash: personal_info_hash, person_id: person_id, trusted: trusted)
  end

  let(:trusted) { false }

  let(:parent) { organizations(:hardrock) }
  let(:personal_info_hash) { fact_1.personal_info_hash }
  let(:person_id) { person.id }
  let(:person) { people(:brinda_fisher) }
  let(:birthdate) { person.birthdate }
  let!(:fact_1) { create(:historical_fact, organization: parent, first_name: person.first_name, last_name: person.last_name, gender: person.gender, birthdate: birthdate, email: "bruno@enchanted.com", kind: :dnf, year: 2016) }
  let!(:fact_2) { create(:historical_fact, organization: parent, first_name: person.first_name, last_name: person.last_name, gender: person.gender, birthdate: birthdate, phone: "3035551212", kind: :finished, year: 2016) }

  describe "#reconcile" do
    context "when the person exists" do
      it "assigns the relevant facts to the person_id in the effort" do
        expect(fact_1.reload.person_id).to be_nil
        expect(fact_2.reload.person_id).to be_nil

        subject.reconcile

        expect(fact_1.reload.person_id).to eq(person_id)
        expect(fact_2.reload.person_id).to eq(person_id)
      end

      it "contributes the phone, but not the email, to the matched person" do
        person.update!(email: nil, phone: nil)
        subject.reconcile

        expect(person.reload).to have_attributes(email: nil, phone: "3035551212")
      end

      context "when the link is trusted" do
        let(:trusted) { true }

        it "contributes email and phone to the matched person" do
          person.update!(email: nil, phone: nil)
          subject.reconcile

          expect(person.reload).to have_attributes(email: "bruno@enchanted.com", phone: "3035551212")
        end
      end
    end

    context "when only the name ties the facts to the person" do
      let(:birthdate) { nil }

      it "links the facts without changing the person" do
        expect { subject.reconcile }.not_to(change { person.reload.attributes.except("updated_at") })
        expect(fact_1.reload.person_id).to eq(person_id)
        expect(fact_2.reload.person_id).to eq(person_id)
      end
    end

    context "when the person does not exist" do
      let(:person_id) { 0 }

      it "returns without assigning a person_id" do
        subject.reconcile

        expect(fact_1.reload.person_id).to be_nil
        expect(fact_2.reload.person_id).to be_nil
      end
    end

    context "when the person_id is 'new'" do
      let(:person_id) { "new" }
      # New person slug is colliding with existing person slug and causing the spec to fail
      before { person.update(slug: "bruno-fadel-1") }

      it "creates a new Person record and backfills information from historical facts" do
        expect { subject.reconcile }.to change(Person, :count).by(1)
        expect(fact_1.reload.person).to have_attributes(email: "bruno@enchanted.com", phone: "3035551212")
      end
    end
  end
end
