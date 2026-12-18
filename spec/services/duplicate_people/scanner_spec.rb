require "rails_helper"

RSpec.describe DuplicatePeople::Scanner do
  subject(:result) { described_class.perform }

  let(:person_1) { people(:carmine_adams) }
  let(:person_2) { people(:alfreda_cruickshank) }

  def reshape(person, **attributes)
    person.update_columns({ gender: 0, email: nil, phone: nil, birthdate: nil, state_code: "CO" }.merge(attributes))
  end

  def pair_for(first, second)
    ids = [first.id, second.id].sort
    DuplicatePersonPair.find_by(person_a_id: ids.first, person_b_id: ids.last)
  end

  context "when two people share a last name, an overlapping first name and an email" do
    before do
      reshape(person_1, first_name: "Gregory", last_name: "Testerson", email: "greg@example.com")
      reshape(person_2, first_name: "Greg", last_name: "Testerson", email: "GREG@example.com")
    end

    it "flags them as a definitive pair" do
      result
      expect(pair_for(person_1, person_2)).to have_attributes(tier: "definitive", status: "pending")
    end
  end

  context "when two people share an exact name and their ages are close" do
    let(:person_1) { people(:tuan_jacobs) }
    let(:person_2) { people(:major_green) }

    before do
      reshape(person_1, first_name: "Jonathan", last_name: "Quartzwell", birthdate: "1980-01-01")
      reshape(person_2, first_name: "Jonathan", last_name: "Quartzwell")
      person_1_age = ((Time.current - Time.zone.parse("1980-01-01")) / 1.year).floor
      person_2.efforts.each do |effort|
        years_since = (Time.current - effort.event.scheduled_start_time) / 1.year
        effort.update_columns(age: (person_1_age - years_since).round)
      end
    end

    it "flags them as a strong pair" do
      result
      expect(pair_for(person_1, person_2)).to have_attributes(tier: "strong")
    end
  end

  context "when first names sound alike and nothing conflicts" do
    before do
      reshape(person_1, first_name: "Katherine", last_name: "Plimsoll", gender: 1, birthdate: "1975-01-01")
      reshape(person_2, first_name: "Catherine", last_name: "Plimsoll", gender: 1, birthdate: "1975-01-01")
    end

    it "flags them as a possible pair" do
      result
      expect(pair_for(person_1, person_2)).to have_attributes(tier: "possible")
    end
  end

  context "when a middle name is stored with the first name in one record and the last name in the other" do
    before do
      reshape(person_1, first_name: "Mary Ann", last_name: "Zorbitz", gender: 1, birthdate: "1985-03-03")
      reshape(person_2, first_name: "Mary", last_name: "Ann Zorbitz", gender: 1, birthdate: "1985-03-03")
    end

    it "flags them as a possible pair" do
      result
      expect(pair_for(person_1, person_2)).to have_attributes(tier: "possible")
    end
  end

  context "when two people share a name but have different birthdates" do
    before do
      reshape(person_1, first_name: "Sam", last_name: "Brightwater", birthdate: "1950-01-01")
      reshape(person_2, first_name: "Sam", last_name: "Brightwater", birthdate: "1990-01-01")
    end

    it "does not flag them" do
      result
      expect(pair_for(person_1, person_2)).to be_nil
    end
  end

  context "when two people share a name but have different emails" do
    before do
      reshape(person_1, first_name: "Sam", last_name: "Brightwater", email: "sam1@example.com")
      reshape(person_2, first_name: "Sam", last_name: "Brightwater", email: "sam2@example.com")
    end

    it "does not flag them" do
      result
      expect(pair_for(person_1, person_2)).to be_nil
    end
  end

  context "when a definitive pair has efforts in the same event" do
    let(:person_1) { people(:tuan_jacobs) }
    let(:person_2) { people(:major_green) }

    before do
      reshape(person_1, first_name: "Gregory", last_name: "Testerson", email: "greg@example.com")
      reshape(person_2, first_name: "Greg", last_name: "Testerson", email: "greg@example.com")
      person_2.efforts.first.update_columns(event_id: person_1.efforts.first.event_id)
    end

    it "does not flag them" do
      result
      expect(pair_for(person_1, person_2)).to be_nil
    end
  end

  context "when two short first names differ by a couple of letters" do
    before do
      reshape(person_1, first_name: "Al", last_name: "Vexmoor")
      reshape(person_2, first_name: "Jo", last_name: "Vexmoor")
    end

    it "does not flag them" do
      result
      expect(pair_for(person_1, person_2)).to be_nil
    end
  end

  context "when two people with unrelated names share an email" do
    before do
      reshape(person_1, first_name: "Ann", last_name: "Quillfeather", gender: 1, email: "family@example.com")
      reshape(person_2, first_name: "Bob", last_name: "Marrowby", email: "Family@Example.com")
    end

    it "flags them as a possible pair" do
      result
      expect(pair_for(person_1, person_2)).to have_attributes(tier: "possible")
    end
  end

  context "when two people with unrelated names share a phone written differently and have different emails" do
    before do
      reshape(person_1, first_name: "Ann", last_name: "Quillfeather", phone: "+1 (303) 555-0147", email: "ann@example.com")
      reshape(person_2, first_name: "Bob", last_name: "Marrowby", phone: "303.555.0147", email: "bob@example.com")
    end

    it "flags them as a possible pair" do
      result
      expect(pair_for(person_1, person_2)).to have_attributes(tier: "possible")
    end
  end

  context "when two people share a last name, a phone and a birthdate but not a first name" do
    before do
      reshape(person_1, first_name: "Katherine", last_name: "Quillfeather", phone: "3035550147", birthdate: "1980-06-14")
      reshape(person_2, first_name: "Katie", last_name: "Quillfeather", phone: "303-555-0147", birthdate: "1980-06-14")
    end

    it "flags them as a strong pair" do
      result
      expect(pair_for(person_1, person_2)).to have_attributes(tier: "strong")
    end
  end

  context "when two people share a last name, an email and a placeholder birthdate but not a first name" do
    before do
      reshape(person_1, first_name: "Katherine", last_name: "Quillfeather", email: "kq@trailmail.net",
                        birthdate: "1980-01-01")
      reshape(person_2, first_name: "Katie", last_name: "Quillfeather", email: "kq@trailmail.net",
                        birthdate: "1980-01-01")
    end

    it "flags them as a possible pair" do
      result
      expect(pair_for(person_1, person_2)).to have_attributes(tier: "possible")
    end
  end

  context "when two people share a last name, an email and a December 31 birthdate but not a first name" do
    before do
      reshape(person_1, first_name: "Katherine", last_name: "Quillfeather", email: "kq@trailmail.net",
                        birthdate: "1980-12-31")
      reshape(person_2, first_name: "Katie", last_name: "Quillfeather", email: "kq@trailmail.net",
                        birthdate: "1980-12-31")
    end

    it "counts the birthdate as real and flags them as a strong pair" do
      result
      expect(pair_for(person_1, person_2)).to have_attributes(tier: "strong")
    end
  end

  context "when two people share a last name and a phone but not a first name, with no birthdates" do
    before do
      reshape(person_1, first_name: "Katherine", last_name: "Quillfeather", phone: "3035550147")
      reshape(person_2, first_name: "Katie", last_name: "Quillfeather", phone: "3035550147")
    end

    it "flags them as a possible pair" do
      result
      expect(pair_for(person_1, person_2)).to have_attributes(tier: "possible")
    end
  end

  context "when two people share a phone but have different birthdates" do
    before do
      reshape(person_1, first_name: "Ann", last_name: "Quillfeather", phone: "3035550147", birthdate: "1970-01-01")
      reshape(person_2, first_name: "Bob", last_name: "Quillfeather", phone: "3035550147", birthdate: "2005-01-01")
    end

    it "does not flag them" do
      result
      expect(pair_for(person_1, person_2)).to be_nil
    end
  end

  context "when an email is shared by more people than the limit" do
    let(:others) { [people(:tuan_jacobs), people(:major_green)] }

    before do
      reshape(person_1, first_name: "Ann", last_name: "Quillfeather", email: "director@example.com")
      reshape(person_2, first_name: "Bob", last_name: "Marrowby", email: "director@example.com")
      reshape(others.first, first_name: "Cal", last_name: "Thistlewood", email: "director@example.com")
      reshape(others.last, first_name: "Dee", last_name: "Brackenridge", email: "director@example.com")
    end

    it "does not flag them" do
      result
      expect(pair_for(person_1, person_2)).to be_nil
    end
  end

  context "when the scan runs again" do
    before do
      reshape(person_1, first_name: "Gregory", last_name: "Testerson", email: "greg@example.com")
      reshape(person_2, first_name: "Greg", last_name: "Testerson", email: "greg@example.com")
      described_class.perform
    end

    it "does not add the same pair twice" do
      expect(result.added).to eq(0)
      expect(DuplicatePersonPair.where(person_a_id: [person_1.id, person_2.id]).count).to eq(1)
    end

    it "removes a pending pair that no longer matches" do
      person_2.update_columns(email: "someone.else@example.com")

      expect(result.removed).to eq(1)
      expect(pair_for(person_1, person_2)).to be_nil
    end

    it "keeps a dismissed pair that no longer matches" do
      pair_for(person_1, person_2).dismiss!(users(:admin_user))
      person_2.update_columns(email: "someone.else@example.com")

      result
      expect(pair_for(person_1, person_2)).to have_attributes(status: "dismissed")
    end

    it "updates the tier of a pending pair whose match changed" do
      person_2.update_columns(email: nil, first_name: "Gregory")

      result
      expect(pair_for(person_1, person_2).tier).not_to eq("definitive")
    end
  end

  context "when one person in a pair is deleted" do
    before do
      reshape(person_1, first_name: "Gregory", last_name: "Testerson", email: "greg@example.com")
      reshape(person_2, first_name: "Greg", last_name: "Testerson", email: "greg@example.com")
      described_class.perform
    end

    it "deletes the pair with the person" do
      Interactors::MergePeople.perform!(person_1, person_2)
      expect(DuplicatePersonPair.where(person_a_id: [person_1.id, person_2.id])).to be_empty
    end
  end
end
