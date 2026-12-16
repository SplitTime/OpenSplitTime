require "rails_helper"

RSpec.describe DuplicatePeople::MergePlan do
  subject(:plan) { described_class.new(survivor, other, keep: keep) }

  let(:survivor) { people(:carmine_adams) }
  let(:other) { people(:alfreda_cruickshank) }
  let(:keep) { {} }

  # Carmine has one effort, at the 2015 Hardrock on 2015-07-10, and no historical facts. Alfreda has no efforts, and
  # historical facts from 2015 and 2016, so her latest activity is 2016-12-31. Every fixture contact value and place
  # is cleared so each example sets only what it compares.
  before do
    survivor.historical_facts.delete_all
    other.historical_facts.where(year: 2017..).delete_all
    blank = { email: nil, phone: nil, birthdate: nil, city: nil, state_code: nil, country_code: nil }
    [survivor, other].each do |person|
      person.update_columns(**blank, user_id: nil)
      person.efforts.update_all(blank)
      person.historical_facts.update_all(blank)
      person.lottery_entrants.update_all(blank)
    end
  end

  def choice(field)
    plan.choices.fetch(field)
  end

  describe ".default_survivor" do
    it "keeps the claimed record" do
      other.update_columns(user_id: users(:third_user).id)

      expect(described_class.default_survivor(survivor, other)).to eq([other, survivor, :claimed])
    end

    it "keeps the record with more efforts when neither is claimed" do
      expect(described_class.default_survivor(other, survivor)).to eq([survivor, other, :more_efforts])
    end

    it "keeps the lower id when nothing else decides" do
      survivor.efforts.update_all(person_id: people(:tuan_jacobs).id)
      lower, higher = [survivor, other].sort_by(&:id)

      expect(described_class.default_survivor(higher, lower)).to eq([lower, higher, :lower_id])
    end
  end

  describe "email, phone and location" do
    it "keeps the survivor's value when it was used most recently" do
      survivor.update_columns(email: "carmine.adams@gmail.com")
      survivor.efforts.update_all(email: "carmine.adams@gmail.com")

      expect(choice(:email)).to have_attributes(source: :survivor, reason: :kept, last_used: Date.new(2015, 7, 10))
    end

    it "takes the other record's value when the other was active more recently" do
      survivor.update_columns(email: "carmine.adams@gmail.com")
      survivor.efforts.update_all(email: "carmine.adams@gmail.com")
      other.update_columns(email: "alfreda.c@yahoo.com")

      expect(choice(:email)).to have_attributes(source: :other, reason: :more_recent, last_used: Date.new(2016, 12, 31),
                                                value: "alfreda.c@yahoo.com")
    end

    it "takes the value the survivor's own latest effort gave over a stale person record" do
      survivor.update_columns(phone: "3034417700")
      survivor.efforts.update_all(phone: "7205182230")

      expect(choice(:phone)).to have_attributes(source: :survivor, reason: :more_recent, value: "7205182230")
    end

    it "takes a value given on a linked record as given" do
      other.historical_facts.where(year: 2016).update_all(country_code: "US", state_code: "CO", city: "Ft. Collins")

      expect(choice(:location)).to have_attributes(
        source: :other, reason: :more_recent, last_used: Date.new(2016, 12, 31),
        value: { city: "Ft. Collins", state_code: "CO", country_code: "US" }
      )
    end

    it "never takes filler" do
      survivor.update_columns(email: "carmine.adams@gmail.com")
      other.update_columns(email: "none@gmail.com")

      expect(choice(:email)).to have_attributes(source: :survivor, reason: :kept, value: "carmine.adams@gmail.com")
    end

    it "never takes a value many other people hold" do
      survivor.update_columns(email: "carmine.adams@gmail.com")
      other.update_columns(email: "results@raceoffice.com")
      Person.where.not(id: [survivor.id, other.id]).limit(4).update_all(email: "results@raceoffice.com")

      expect(choice(:email)).to have_attributes(source: :survivor, reason: :kept, value: "carmine.adams@gmail.com")
    end

    it "takes a claimed other record's value" do
      survivor.update_columns(email: "carmine.adams@gmail.com")
      survivor.efforts.update_all(email: "carmine.adams@gmail.com", event_id: survivor.efforts.first.event_id)
      other.update_columns(email: "alfreda.c@yahoo.com", user_id: users(:third_user).id)

      expect(choice(:email)).to have_attributes(source: :other, reason: :from_claimed, value: "alfreda.c@yahoo.com")
    end

    it "never replaces a claimed survivor's value" do
      survivor.update_columns(email: "carmine.adams@gmail.com", user_id: users(:third_user).id)
      other.update_columns(email: "alfreda.c@yahoo.com")

      expect(choice(:email)).to have_attributes(source: :survivor, reason: :kept, value: "carmine.adams@gmail.com")
    end
  end

  describe "other fields" do
    it "keeps the survivor's value" do
      expect(choice(:first_name)).to have_attributes(source: :survivor, reason: :kept, value: survivor.first_name)
    end

    it "fills a blank from the other record" do
      other.update_columns(birthdate: Date.new(1990, 4, 12))

      expect(choice(:birthdate)).to have_attributes(source: :other, reason: :filled_blank, value: Date.new(1990, 4, 12))
    end

    it "fills a claimed survivor's blank" do
      survivor.update_columns(user_id: users(:third_user).id)
      other.update_columns(birthdate: Date.new(1990, 4, 12))

      expect(choice(:birthdate)).to have_attributes(source: :other, reason: :filled_blank)
    end
  end

  describe "keep" do
    let(:keep) { { first_name: "other", email: :survivor } }

    it "takes each field from the record named" do
      survivor.update_columns(email: "carmine.adams@gmail.com")
      other.update_columns(email: "alfreda.c@yahoo.com")

      expect(choice(:first_name)).to have_attributes(source: :other, reason: :override, value: other.first_name)
      expect(choice(:email)).to have_attributes(source: :survivor, reason: :override, value: "carmine.adams@gmail.com")
      expect(plan.errors).to be_empty
    end

    context "when the other record has no value" do
      let(:keep) { { phone: :other } }

      it "refuses" do
        expect(plan.errors).to contain_exactly("The other record has no phone to keep.")
      end
    end

    context "when the survivor is claimed" do
      let(:keep) { { first_name: :other } }

      it "refuses to replace its details" do
        survivor.update_columns(user_id: users(:third_user).id)

        expect(plan.errors.sole).to include("is claimed by a user, who manages its details")
      end
    end
  end

  describe "#errors" do
    it "is empty for a merge that can go ahead" do
      expect(plan.errors).to be_empty
    end

    it "refuses two claimed records" do
      survivor.update_columns(user_id: users(:third_user).id)
      other.update_columns(user_id: users(:fourth_user).id)

      expect(plan).to be_both_claimed
      expect(plan.errors.sole).to include("are claimed by different users")
    end

    it "refuses two records with efforts in the same event" do
      people(:tuan_jacobs).efforts.first.update_columns(event_id: survivor.efforts.first.event_id)
      plan = described_class.new(survivor, people(:tuan_jacobs))

      expect(plan.errors.sole).to include("one runner can't enter an event twice")
    end
  end

  describe "#moves" do
    it "counts what moves to the survivor" do
      expect(plan.moves).to eq(efforts: 0, historical_facts: other.historical_facts.count,
                               duplicate_historical_facts_dropped: 0, lottery_entries: other.lottery_entrants.count,
                               claim: false)
    end

    it "says when the survivor takes over a claim" do
      other.update_columns(user_id: users(:third_user).id)

      expect(plan.moves[:claim]).to be(true)
    end
  end

  describe "#apply!" do
    it "gives the survivor the chosen values without saving them" do
      other.update_columns(birthdate: Date.new(1990, 4, 12))
      plan.apply!

      expect(survivor.birthdate).to eq(Date.new(1990, 4, 12))
      expect(survivor.reload.birthdate).to be_nil
    end
  end
end
