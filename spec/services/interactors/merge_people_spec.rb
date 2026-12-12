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

    context "when the target is claimed and an effort cannot be moved" do
      let(:user) { users(:third_user) }

      before do
        target.update_columns(user_id: user.id)
        target.efforts.first.update_columns(first_name: nil)
      end

      it "leaves the claim with the target" do
        expect(response).not_to be_successful
        expect(Person.find(target.id).claimant).to eq(user)
        expect(survivor.reload.claimant).to be_nil
      end
    end

    context "when an effort cannot be moved" do
      before { target.efforts.first.update_columns(first_name: nil) }

      it "merges nothing and keeps the target" do
        expect(response).not_to be_successful
        expect(Person.find_by(id: target.id)).to be_present
        expect(target.reload.efforts.size).to eq(1)
        expect(survivor.reload.efforts.size).to eq(1)
      end
    end
  end
end
