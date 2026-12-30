require "rails_helper"

RSpec.describe EffortAutoReconciler do
  subject { described_class.new(event, options: options) }

  let!(:event) { create(:event) }

  let!(:effort1) { create(:effort, :female, event: event, person: nil, first_name: "Jen", last_name: "Abelman", birthdate: "2004-10-10", state_code: "CO", country_code: "US") }
  let!(:effort2) { create(:effort, :male, event: event, person: nil, first_name: "John", last_name: "Benenson", birthdate: "2005-11-11", state_code: "TX", country_code: "US") }
  let!(:effort3) { create(:effort, :male, event: event, person: nil, first_name: "Jim", last_name: "Carlson") }
  let!(:effort4) { create(:effort, :female, event: event, person: nil, first_name: "Jane", last_name: "Danielson") }
  let!(:effort5) { create(:effort, :male, event: event, person: nil, first_name: "Joel", last_name: "Eagleston") }
  let!(:effort6) { create(:effort, :female, event: event, person: nil, first_name: "Julie", last_name: "Fredrickson") }
  let!(:effort7) { create(:effort, :male, event: event, person: nil, first_name: "Jerry", last_name: "Gottfredson") }
  let!(:effort8) { create(:effort, :male, event: event, person: nil, first_name: "Joe", last_name: "Hendrickson") }
  let!(:effort9) { create(:effort, :female, event: event, person: nil, first_name: "Jill", last_name: "Isaacson") }

  let!(:person1) { create(:person, :female, first_name: "Jen", last_name: "Abelman", birthdate: "2004-10-10", state_code: "CO", country_code: "US") }
  let!(:person2) { create(:person, :male, first_name: "John", last_name: "Benenson", birthdate: "2005-11-11", state_code: "TX", country_code: "US") }
  let(:options) { nil }

  before do
    create(:person, :male, first_name: "Jimmy", last_name: "Carlson")
    create(:person, :female, first_name: "Janey", last_name: "Danielson")
    create(:person, :male, first_name: "Joel", last_name: "Eagleston")
  end

  describe "#reconcile" do
    it "creates new people for unmatched efforts, properly assigns efforts to people, and produces an accurate report" do
      expect { subject.reconcile }.to change(Person, :count).by(4)

      person6 = Person.find_by(last_name: "Fredrickson")
      person7 = Person.find_by(last_name: "Gottfredson")
      person8 = Person.find_by(last_name: "Hendrickson")
      person9 = Person.find_by(last_name: "Isaacson")

      [effort1, effort2, effort3, effort4, effort6, effort6, effort7, effort8, effort9].each(&:reload)

      expect(effort1.person).to eq(person1)
      expect(effort2.person).to eq(person2)

      expect(effort3.person).to be_nil
      expect(effort4.person).to be_nil
      expect(effort5.person).to be_nil

      expect(effort6.person).to eq(person6)
      expect(effort7.person).to eq(person7)
      expect(effort8.person).to eq(person8)
      expect(effort9.person).to eq(person9)

      expect(subject.report).to include("We found 2 people that matched our database.")
      expect(subject.report).to include("We created 4 people from efforts that had no close matches.")
      expect(subject.report).to include("We found 3 people that may or may not match our database.")
    end

    context "with two people of the same name and age" do
      let!(:effort10) do
        create(:effort, :female, event: event, person: nil, first_name: "Kara", last_name: "Lindqvist",
                                 birthdate: "1990-04-04")
      end
      let!(:same_birthdate) { create(:person, :female, first_name: "Kara", last_name: "Lindqvist", birthdate: "1990-04-04") }

      before { create(:person, :female, first_name: "Kara", last_name: "Lindqvist", birthdate: "1990-08-21") }

      it "links the effort to the one whose birthdate matches" do
        subject.reconcile

        expect(effort10.reload.person).to eq(same_birthdate)
      end
    end

    context "when only the name and age agree" do
      let!(:effort10) { create(:effort, :male, event: event, person: nil, first_name: "Milo", last_name: "Ostrander", age: 40) }
      before do
        create(:person, :male, first_name: "Milo", last_name: "Ostrander",
                               birthdate: event.scheduled_start_time.to_date.prev_year(40) - 30)
      end

      it "leaves the effort for review rather than linking or creating" do
        expect { subject.reconcile }.to change(Person, :count).by(4)

        expect(effort10.reload.person).to be_nil
        expect(subject.report).to include("We found 4 people that may or may not match our database.")
      end
    end

    context "when a household member with another first name shares the effort's email" do
      let!(:effort10) do
        create(:effort, :male, event: event, person: nil, first_name: "Nils", last_name: "Pettersen",
                               email: "pettersen.family@trailmail.net")
      end
      before do
        create(:person, :female, first_name: "Greta", last_name: "Pettersen", email: "pettersen.family@trailmail.net")
      end

      it "neither links the effort to them nor creates a person" do
        subject.reconcile

        expect(effort10.reload.person).to be_nil
      end
    end

    context "with an effort under a placeholder name" do
      let!(:effort10) do
        create(:effort, :female, event: event, person: nil, first_name: "Anonymous", last_name: "Participant")
      end

      it "neither links it nor creates a person for it, and says so" do
        expect { subject.reconcile }.to change(Person, :count).by(4)

        expect(effort10.reload.person).to be_nil
        expect(subject.report).to include(
          "We left 1 effort with a placeholder name, such as \"Anonymous Participant\", unlinked, since " \
          "placeholder names are not eligible to link to a Person record.",
        )
        expect(subject.report).to include("We found 3 people that may or may not match our database.")
      end
    end

    context "when the only namesake is ruled out by birthdate" do
      let!(:effort10) do
        create(:effort, :female, event: event, person: nil, first_name: "Odile", last_name: "Quarrington",
                                 birthdate: "1985-02-02")
      end
      let!(:namesake) { create(:person, :female, first_name: "Odile", last_name: "Quarrington", birthdate: "1962-11-30") }

      it "creates a new person, since nobody could be this runner" do
        subject.reconcile

        expect(effort10.reload.person).to be_present
        expect(effort10.person).not_to eq(namesake)
      end
    end
  end
end
