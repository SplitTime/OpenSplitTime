require "rails_helper"

RSpec.describe Interactors::MergePeople do
  let(:test_attributes) { [:birthdate, :country_code, :state_code, :city] }
  let(:test_values) { [Time.zone.today - 30.years, "US", "CO", "Louisville"] }

  describe ".perform!" do
    let(:response) { described_class.perform!(survivor, target) }
    let!(:survivor) { people(:tuan_jacobs) }
    let!(:target) { people(:major_green) }
    let(:survivor_efforts) { survivor.efforts }
    let(:target_efforts) { target.efforts }

    it "assigns efforts associated with the target to the survivor" do
      expect(target.efforts.size).to eq(1)
      expect(survivor.efforts.size).to eq(1)
      response_efforts = response.resources[:survivor].efforts
      survivor.reload
      expect(survivor.efforts.size).to eq(2)
      expect(response_efforts).to match_array(survivor.efforts)
    end

    it "assigns the attributes of the target to the survivor" do
      target.update(test_attributes.zip(test_values).to_h)
      survivor.update(test_attributes.zip([nil]).to_h)
      Effort.where(person: [survivor, target]).update_all(country_code: nil, state_code: nil, city: nil)

      response
      survivor.reload

      test_attributes.each do |attr|
        expect(survivor[attr]).to be_present
        expect(survivor[attr]).to eq(target[attr])
      end
    end

    it "retains the survivor and destroys the target" do
      expect { response }.to change(Person, :count).by(-1)
      expect(Person.find_by(id: survivor.id)).to be_present
      expect(Person.find_by(id: target.id)).to be_nil
    end

    context "when both people have contact details only on their person records" do
      before do
        survivor.update!(email: "survivor.runner@gmail.com")
        target.update!(email: "target.runner@gmail.com")
        Effort.where(person: [survivor, target]).update_all(email: nil)
      end

      it "keeps the survivor's email when the survivor raced more recently" do
        response

        expect(survivor.reload.email).to eq("survivor.runner@gmail.com")
      end

      context "when the target raced more recently" do
        let!(:survivor) { people(:major_green) }
        let!(:target) { people(:tuan_jacobs) }

        it "takes the target's email" do
          response

          expect(survivor.reload.email).to eq("target.runner@gmail.com")
        end
      end
    end

    context "when the survivor's person record is stale but its own latest effort is current" do
      before do
        survivor.update!(email: "old.address@gmail.com")
        target.update!(email: "target.runner@gmail.com")
        Effort.where(person: target).update_all(email: nil)
        Effort.where(person: survivor).update_all(email: "new.address@gmail.com")
      end

      it "takes the email the survivor used most recently" do
        response

        expect(survivor.reload.email).to eq("new.address@gmail.com")
      end
    end

    context "when the efforts are in the same event" do
      before { target.efforts.first.update_columns(event_id: survivor.efforts.first.event_id) }

      it "merges nothing" do
        expect(response).not_to be_successful
        expect(response.errors.first.dig(:detail, :messages).first).to include("one runner can't enter an event twice")
        expect(Person.find_by(id: target.id)).to be_present
      end
    end

    context "when the target has historical facts and lottery entrants" do
      let(:target_fact_ids) { [historical_facts(:historical_fact_0003).id, historical_facts(:historical_fact_0004).id] }
      let(:target_entrant_ids) { [lottery_entrants(:lottery_entrant_0001).id, lottery_entrants(:lottery_entrant_0002).id] }

      before do
        HistoricalFact.where(id: target_fact_ids).update_all(person_id: target.id)
        LotteryEntrant.where(id: target_entrant_ids).update_all(person_id: target.id)
      end

      it "assigns them to the survivor" do
        expect(response).to be_successful
        expect(HistoricalFact.where(id: target_fact_ids).pluck(:person_id)).to all eq(survivor.id)
        expect(LotteryEntrant.where(id: target_entrant_ids).pluck(:person_id)).to all eq(survivor.id)
      end

      it "records each move in PaperTrail", :versioning do
        response
        moves = PaperTrail::Version.where(item_type: %w[HistoricalFact LotteryEntrant])
                                   .map { |version| [version.item_type, version.item_id, version.changeset["person_id"]] }

        expect(moves).to contain_exactly(
          *target_fact_ids.map { |id| ["HistoricalFact", id, [target.id, survivor.id]] },
          *target_entrant_ids.map { |id| ["LotteryEntrant", id, [target.id, survivor.id]] },
        )
      end

      it "moves records that fail a validation unrelated to the merge" do
        HistoricalFact.where(id: target_fact_ids.first).update_all(phone: "not a phone")
        target_effort = target.efforts.first
        Effort.where(id: target_effort.id).update_all(email: "not an email")

        expect(response).to be_successful
        expect(HistoricalFact.find(target_fact_ids.first).person_id).to eq(survivor.id)
        expect(target_effort.reload.person_id).to eq(survivor.id)
      end

      it "records each effort's move in PaperTrail", :versioning do
        target_effort_ids = target.efforts.ids
        response
        moves = PaperTrail::Version.where(item_type: "Effort", item_id: target_effort_ids)
                                   .map { |version| [version.item_id, version.changeset["person_id"]] }

        expect(moves).to eq(target_effort_ids.map { |id| [id, [target.id, survivor.id]] })
      end
    end

    context "when the target and survivor have the same unique historical fact" do
      let(:survivor_fact) { historical_facts(:historical_fact_0003) }
      let(:duplicate_fact) { historical_facts(:historical_fact_0012) }
      let(:distinct_fact) { historical_facts(:historical_fact_0004) }

      before do
        survivor_fact.update_columns(person_id: survivor.id)
        duplicate_fact.update_columns(person_id: target.id)
        distinct_fact.update_columns(person_id: target.id)
      end

      it "deletes the target's duplicate and moves the rest to the survivor" do
        expect(response).to be_successful
        expect(HistoricalFact.find_by(id: duplicate_fact.id)).to be_nil
        expect(survivor.reload.historical_facts).to contain_exactly(survivor_fact, distinct_fact)
      end
    end

    context "when the target has the simpler slug for the same name" do
      before do
        target.update!(first_name: "Jane", last_name: "Doe")
        survivor.update!(first_name: "Jane", last_name: "Doe")
      end

      it "gives the survivor the simpler slug and keeps both old slugs working" do
        expect(target.slug).to eq("jane-doe")
        survivor_old_slug = survivor.slug
        expect(survivor_old_slug).to start_with("jane-doe-")

        expect(response).to be_successful
        expect(survivor.reload.slug).to eq("jane-doe")
        expect(Person.friendly.find(survivor_old_slug)).to eq(survivor)
      end

      it "keeps the survivor's old slug working when it had no history row" do
        survivor_old_slug = survivor.slug
        survivor.slugs.delete_all

        expect(response).to be_successful
        expect(Person.friendly.find(survivor_old_slug)).to eq(survivor)
      end
    end

    context "when the target's slug is for a different name" do
      let!(:target_slug) { target.slug }
      let!(:survivor_slug) { survivor.slug }

      it "keeps the survivor's slug and redirects the target's to it" do
        expect(response).to be_successful
        expect(survivor.reload.slug).to eq(survivor_slug)
        expect(Person.friendly.find(target_slug)).to eq(survivor)
      end
    end

    context "when the survivor's name is obscured" do
      let!(:target_slug) { target.slug }

      before { survivor.update!(obscure_name: true) }

      it "does not let the target's slug resolve to the survivor" do
        expect(response).to be_successful
        expect { Person.friendly.find(target_slug) }.to raise_error(ActiveRecord::RecordNotFound)
      end
    end

    context "when only the target is claimed" do
      let(:user) { users(:third_user) }

      before { target.update_columns(user_id: user.id) }

      it "moves the claim to the survivor" do
        expect(response).to be_successful
        expect(survivor.reload.claimant).to eq(user)
      end
    end

    context "when only the survivor is claimed" do
      let(:user) { users(:third_user) }

      before { survivor.update_columns(user_id: user.id) }

      it "keeps the survivor's claim" do
        expect(response).to be_successful
        expect(survivor.reload.claimant).to eq(user)
      end
    end

    context "when the survivor and target are claimed by different users" do
      before do
        survivor.update_columns(user_id: users(:third_user).id)
        target.update_columns(user_id: users(:fourth_user).id)
      end

      it "merges nothing and keeps both claims" do
        expect(response).not_to be_successful
        expect(response.errors.first[:title]).to eq("People are claimed by different users")
        expect(target.reload.claimant).to eq(users(:fourth_user))
        expect(survivor.reload.claimant).to eq(users(:third_user))
        expect(target.efforts.size).to eq(1)
      end
    end

    context "when the target is claimed and cannot be deleted" do
      let(:user) { users(:third_user) }

      before do
        target.update_columns(user_id: user.id)
        allow(target).to receive(:destroy).and_return(false)
      end

      it "leaves the claim with the target" do
        expect(response).not_to be_successful
        expect(Person.find(target.id).claimant).to eq(user)
        expect(survivor.reload.claimant).to be_nil
      end
    end

    context "when the target cannot be deleted" do
      before { allow(target).to receive(:destroy).and_return(false) }

      it "merges nothing and keeps the target" do
        expect(response).not_to be_successful
        expect(Person.find_by(id: target.id)).to be_present
        expect(target.reload.efforts.size).to eq(1)
        expect(survivor.reload.efforts.size).to eq(1)
      end
    end

    context "when the two people are a duplicate pair", :versioning do
      let(:response) { described_class.perform!(survivor, target, user: admin) }
      let(:admin) { users(:admin_user) }
      let!(:pair) do
        person_a, person_b = [survivor, target].sort_by(&:id)
        DuplicatePersonPair.create!(person_a: person_a, person_b: person_b, tier: :possible)
      end

      it "deletes the pair, and its last version records the merge, the reviewer and the evidence" do
        expect(response).to be_successful
        expect(DuplicatePersonPair.find_by(id: pair.id)).to be_nil

        version = PaperTrail::Version.where(item_type: "DuplicatePersonPair", item_id: pair.id).last
        expect(version.whodunnit).to eq(admin.id.to_s)
        expect(version.changeset["status"]).to eq(["pending", "merged"])
        expect(version.changeset["reviewed_by_id"]).to eq([nil, admin.id])
        expect(version.changeset.dig("evidence_at_review", 1).keys)
          .to contain_exactly("email", "phone", "birthdate", "age", "surname", "location", "gender")
      end

      it "records the evidence from before the target's efforts moved" do
        target.update_columns(birthdate: nil)
        target.efforts.first.update_columns(age: 40, birthdate: nil)
        target_side = target.id < survivor.id ? "person_a" : "person_b"
        response

        version = PaperTrail::Version.where(item_type: "DuplicatePersonPair", item_id: pair.id).last
        expect(version.changeset.dig("evidence_at_review", 1, "age", target_side, "window_days")).to be_between(365, 366)
      end

      context "when the merge fails" do
        before { allow(target).to receive(:destroy).and_return(false) }

        it "leaves the pair pending and records no decision" do
          expect(response).not_to be_successful
          expect(pair.reload).to be_pending
          expect(pair.versions.where(event: "update")).to be_empty
        end
      end
    end
  end
end
