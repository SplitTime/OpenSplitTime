require "rails_helper"

RSpec.describe DuplicatePeople::Evidence do
  let(:person_a) { people(:carmine_adams) }
  let(:person_b) { people(:alfreda_cruickshank) }
  let(:effort_a) { person_a.efforts.sole }

  # Carmine has one effort, at the 2015 Hardrock on 2015-07-10, aged 18. Alfreda has none, and historical facts from
  # 2015 and 2016. Every fixture value is cleared so each example sets only what it compares.
  before do
    [person_a, person_b].each do |person|
      person.update_columns(email: nil, phone: nil, birthdate: nil)
      person.efforts.update_all(email: nil, phone: nil, birthdate: nil)
      person.historical_facts.update_all(email: nil, phone: nil, birthdate: nil)
      person.lottery_entrants.update_all(email: nil, phone: nil, birthdate: nil)
    end
  end

  def evidence
    described_class.new([person_a, person_b]).for(person_a, person_b)
  end

  def other_people(count)
    Person.where.not(id: [person_a.id, person_b.id]).limit(count)
  end

  describe "emails" do
    def email_relation(email_a, email_b)
      person_a.update_columns(email: email_a)
      person_b.update_columns(email: email_b)
      evidence.dig(:email, :relation)
    end

    it "relates emails by the closest kind of match" do
      expect(email_relation("Runner@Trails.org", " runner@trails.org ")).to eq("same")
      expect(email_relation("jo.runner+races@gmail.com", "jorunner@googlemail.com")).to eq("same_after_normalizing")
      expect(email_relation("jorunner@gmail.com", "jorunner@yahoo.com")).to eq("same_local_part")
      expect(email_relation("jorunner@gmail.com", "jornuner@gmail.com")).to eq("one_or_two_edits")
      expect(email_relation("jorunner@gmail.com", "kim.walker@yahoo.com")).to eq("different")
    end

    it "doesn't relate short local parts on different domains" do
      expect(email_relation("jo@gmail.com", "jo@yahoo.com")).to eq("different")
    end

    it "compares the emails on linked records too, with when each was last used" do
      person_a.update_columns(email: "old.address@yahoo.com")
      effort_a.update_columns(email: "jorunner@gmail.com")
      person_b.historical_facts.where(year: 2016).update_all(email: "jorunner@gmail.com")

      expect(evidence[:email]).to include(relation: "same",
                                          last_used: { person_a: Date.new(2015, 7, 10),
                                                       person_b: Date.new(2016, 12, 31) })
    end

    it "says where the matched email appears and on how many records, and how many emails each person has used" do
      person_a.update_columns(email: "jorunner@gmail.com")
      effort_a.update_columns(email: "jorunner@gmail.com")
      person_b.update_columns(email: "kim.walker@yahoo.com")
      person_b.historical_facts.update_all(email: "jorunner@gmail.com")

      expect(evidence.dig(:email, :person_a)).to include(
        value_count: 1, matched: { sources: %w[person effort], uses: 2 }
      )
      expect(evidence.dig(:email, :person_b)).to include(
        value_count: 2, matched: { sources: ["historical_fact"], uses: person_b.historical_facts.count }
      )
    end

    it "gives no match provenance when there is nothing to match" do
      person_a.update_columns(email: "jorunner@gmail.com")

      expect(evidence.dig(:email, :person_a)).to include(value_count: 1, matched: nil)
      expect(evidence.dig(:email, :person_b)).to include(value_count: 0, matched: nil)
    end

    it "says whether the person record holds the email used most recently" do
      person_a.update_columns(email: "old.address@yahoo.com")
      effort_a.update_columns(email: "jorunner@gmail.com")
      person_b.update_columns(email: "kim.walker@yahoo.com")
      person_b.historical_facts.update_all(email: "kim.walker@yahoo.com")

      expect(evidence.dig(:email, :person_a, :person_record)).to eq("stale")
      expect(evidence.dig(:email, :person_b, :person_record)).to eq("current")
    end

    it "calls the person record unknown with no dated email to compare it with" do
      person_a.update_columns(email: "jorunner@gmail.com")

      expect(evidence.dig(:email, :person_a, :person_record)).to eq("unknown")
      expect(evidence.dig(:email, :person_b, :person_record)).to eq("unknown")
    end

    it "leaves placeholders out of the comparison" do
      expect(email_relation("none@gmail.com", "none@gmail.com")).to be_nil
      expect(evidence.dig(:email, :person_a, :status)).to eq("placeholder")

      expect(email_relation("jorunner@example.com", "not an email")).to be_nil
      expect(evidence[:email].values_at(:person_a, :person_b).pluck(:status)).to all(eq("placeholder"))
    end

    it "reports a missing email" do
      expect(email_relation(nil, "jorunner@gmail.com")).to be_nil
      expect(evidence.dig(:email, :person_a, :status)).to eq("missing")
      expect(evidence.dig(:email, :person_b, :status)).to eq("present")
    end

    it "leaves out an email more people hold than the scan trusts, saying how many others hold it" do
      shared = "director@race.org"
      others = other_people(DuplicatePersonPairQuery::MAX_PEOPLE_SHARING_CONTACT - 1)
      [person_a, person_b, *others].each { |person| person.update_columns(email: shared) }

      expect(evidence[:email]).to include(relation: nil)
      expect(evidence.dig(:email, :person_a)).to include(status: "shared",
                                                         shared_with: DuplicatePersonPairQuery::MAX_PEOPLE_SHARING_CONTACT)
    end

    it "counts the other people who hold a matching email" do
      [person_a, person_b, *other_people(1)].each { |person| person.update_columns(email: "family@gmail.com") }

      expect(evidence[:email]).to include(relation: "same", others_sharing: 1)
    end

    it "finds surnames in emails" do
      person_a.update_columns(email: "cadams83@gmail.com")
      person_b.update_columns(email: "alfreda.adams@yahoo.com")

      expect(evidence.dig(:email, :person_a)).to include(contains_own_surname: true, contains_other_surname: false)
      expect(evidence.dig(:email, :person_b)).to include(contains_own_surname: false, contains_other_surname: true)
    end

    it "never finds the other person's surname when the two share a surname" do
      person_b.update_columns(last_name: "Adams")
      person_a.update_columns(email: "cadams83@gmail.com")
      person_b.update_columns(email: "alfreda.adams@yahoo.com")

      expect(evidence.dig(:email, :person_a)).to include(contains_own_surname: true, contains_other_surname: false)
      expect(evidence.dig(:email, :person_b)).to include(contains_own_surname: true, contains_other_surname: false)
    end

    it "finds a surname belonging to neither person" do
      other_people(1).first.update_columns(last_name: "Zylstra")
      person_b.update_columns(email: "alfredazylstra@gmail.com")

      expect(evidence.dig(:email, :person_b)).to include(contains_unrelated_surname: true)
      expect(evidence.dig(:email, :person_a)).to include(contains_unrelated_surname: false)
    end

    it "finds surnames only at the start or end of a run of letters" do
      other_people(1).first.update_columns(last_name: "Smith")
      person_a.update_columns(email: "blacksmithing@gmail.com", last_name: "Smith")

      expect(evidence.dig(:email, :person_a)).to include(contains_own_surname: false,
                                                         contains_unrelated_surname: false)
    end

    it "doesn't take a person's own first name for another surname" do
      other_people(1).first.update_columns(last_name: "Carmine")
      person_a.update_columns(email: "carmine.adams@gmail.com")

      expect(evidence.dig(:email, :person_a)).to include(contains_unrelated_surname: false)
    end
  end

  describe "phones" do
    def phone_relation(phone_a, phone_b)
      person_a.update_columns(phone: phone_a)
      person_b.update_columns(phone: phone_b)
      evidence.dig(:phone, :relation)
    end

    it "relates phones by their last ten digits" do
      expect(phone_relation("+1 (303) 867-5309", "3038675309")).to eq("same")
      expect(phone_relation("3038675309", "3038673509")).to eq("digits_transposed")
      expect(phone_relation("3038675309", "3038675308")).to eq("one_digit_off")
      expect(phone_relation("3038675309", "7208675309")).to eq("same_last_seven")
      expect(phone_relation("3038675309", "7204412288")).to eq("different")
    end

    it "says where the matched phone appears, and how many phones each person has used" do
      person_a.update_columns(phone: "3038675309")
      effort_a.update_columns(phone: "7204412288")
      person_b.update_columns(phone: "(303) 867-5309")

      expect(evidence.dig(:phone, :person_a)).to include(value_count: 2, matched: { sources: ["person"], uses: 1 })
      expect(evidence.dig(:phone, :person_b)).to include(value_count: 1, matched: { sources: ["person"], uses: 1 })
    end

    it "treats filler and incomplete numbers as placeholders" do
      %w[3035551212 3333333333 1234567890 8675309].each do |filler|
        expect(phone_relation(filler, filler)).to be_nil
        expect(evidence.dig(:phone, :person_a, :status)).to eq("placeholder")
      end
    end
  end

  describe "birthdates" do
    def birthdate_relation(date_a, date_b)
      person_a.update_columns(birthdate: date_a)
      person_b.update_columns(birthdate: date_b)
      evidence[:birthdate]
    end

    it "relates birthdates by the closest kind of match, with how many days apart they are" do
      expect(birthdate_relation("1997-05-25", "1997-05-25")).to include(relation: "same", days_apart: 0)
      expect(birthdate_relation("1997-05-04", "1997-04-05")).to include(relation: "day_month_swapped")
      expect(birthdate_relation("1979-05-25", "1997-05-25")).to include(relation: "digits_transposed")
      expect(birthdate_relation("1997-05-25", "1997-05-28")).to include(relation: "one_digit_off", days_apart: 3)
      expect(birthdate_relation("1997-05-25", "1985-05-25")).to include(relation: "same_month_and_day")
      expect(birthdate_relation("1997-05-25", "1997-11-02")).to include(relation: "same_year")
      expect(birthdate_relation("1997-05-25", "1985-11-02")).to include(relation: "different")
    end

    it "treats January 1 and impossible dates as placeholders" do
      ["1997-01-01", 1.year.from_now.to_date.iso8601, "1899-06-15", "2014-06-15"].each do |filler|
        expect(birthdate_relation(filler, filler)).to include(relation: nil)
        expect(evidence.dig(:birthdate, :person_a, :status)).to eq("placeholder")
      end
    end

    it "treats December 31 as a real birthday" do
      expect(birthdate_relation("1997-12-31", "1997-12-31")).to include(relation: "same", days_apart: 0)
      expect(evidence.dig(:birthdate, :person_a, :status)).to eq("present")
    end

    it "uses a birthdate from a linked record, saying where it came from" do
      effort_a.update_columns(birthdate: "1997-05-25")
      person_b.historical_facts.where(year: 2015).update_all(birthdate: "1997-05-25")

      expect(evidence[:birthdate]).to include(relation: "same")
      expect(evidence.dig(:birthdate, :person_a)).to include(value_count: 1, matched: { sources: ["effort"], uses: 1 })
      expect(evidence.dig(:birthdate, :person_b, :matched, :sources)).to eq(["historical_fact"])
    end

    it "flags a person whose own records give different birthdates" do
      person_a.update_columns(birthdate: "1997-05-25")
      effort_a.update_columns(birthdate: "1996-11-02")
      person_b.update_columns(birthdate: "1990-03-14")
      person_b.historical_facts.update_all(birthdate: "1990-03-14")

      expect(evidence.dig(:birthdate, :person_a, :conflicting)).to be(true)
      expect(evidence.dig(:birthdate, :person_b, :conflicting)).to be(false)
    end

    it "doesn't count a near miss within one person's records as a conflict" do
      person_a.update_columns(birthdate: "1997-05-25")
      effort_a.update_columns(birthdate: "1997-05-28")

      expect(evidence.dig(:birthdate, :person_a, :conflicting)).to be(false)
    end
  end

  describe "ages" do
    let(:person_b) { people(:rachelle_eichmann) }

    it "finds when each person could have been born from their race ages alone" do
      # Carmine was 18 on 2015-07-10, so born from 1996-07-11 to 1997-07-10. Rachelle was 22 on 2014-07-11 and
      # 23 on 2015-07-10, so born from 1991-07-12 to 1992-07-10.
      expect(evidence[:age]).to eq(
        windows_overlap: false,
        days_apart: 1462,
        person_a: { consistent: true, window_days: 365 },
        person_b: { consistent: true, window_days: 365 },
      )
    end

    it "narrows a window with a birthdate" do
      person_a.update_columns(birthdate: "1997-05-25")

      expect(evidence.dig(:age, :person_a)).to eq(consistent: true, window_days: 1)
    end

    it "flags ages that contradict each other" do
      person_b.efforts.joins(:event).where(events: { scheduled_start_time: ..Date.new(2015, 1, 1) })
              .update_all(age: 30)

      expect(evidence.dig(:age, :person_b, :consistent)).to be(false)
    end

    it "overlaps windows that share a possible birth date" do
      person_b.efforts.update_all(age: nil)
      person_b.update_columns(birthdate: "1997-05-25")

      expect(evidence[:age]).to include(windows_overlap: true, days_apart: 0)
    end

    it "says nothing about a person with no ages or birthdates" do
      person_b.efforts.update_all(age: nil)

      expect(evidence[:age]).to include(windows_overlap: nil, days_apart: nil,
                                        person_b: { consistent: nil, window_days: nil })
    end
  end

  describe "the user account that claimed a person" do
    let(:user) { users(:third_user) }

    before do
      user.update_columns(email: "claimed.runner@trails.org", phone: "3034718206")
      person_b.update_columns(user_id: user.id)
    end

    it "compares its email and phone as a source of their own" do
      person_a.update_columns(email: "claimed.runner@trails.org")
      effort_a.update_columns(phone: "(303) 471-8206")

      expect(evidence[:email]).to include(relation: "same")
      expect(evidence.dig(:email, :person_b, :matched)).to eq(sources: ["user"], uses: 1)
      expect(evidence[:phone]).to include(relation: "same")
      expect(evidence.dig(:phone, :person_b, :matched, :sources)).to eq(["user"])
    end

    it "never discloses them" do
      person_a.update_columns(email: "claimed.runner@trails.org")

      expect(evidence.to_s).not_to include("claimed", "trails.org", "4718206")
    end
  end

  describe "surnames" do
    it "finds the other person's surname on a linked record, and counts surnames belonging to neither" do
      effort_a.update_columns(last_name: "Cruickshank")
      person_b.historical_facts.update_all(last_name: "Hollister")

      expect(evidence.dig(:surname, :person_a)).to eq(
        other_surname: { sources: ["effort"], uses: 1 }, unrelated_surname_count: 0
      )
      expect(evidence.dig(:surname, :person_b)).to eq(other_surname: nil, unrelated_surname_count: 1)
    end

    it "treats a hyphenated surname that starts or ends with the person's own as their own" do
      effort_a.update_columns(last_name: "Adams-Whitfield")
      person_b.historical_facts.update_all(last_name: "Lowe-Cruickshank")

      expect(evidence.dig(:surname, :person_a, :unrelated_surname_count)).to eq(0)
      expect(evidence.dig(:surname, :person_b, :unrelated_surname_count)).to eq(0)
    end

    it "finds nothing when every record has the person's own surname" do
      expect(evidence[:surname]).to eq(
        person_a: { other_surname: nil, unrelated_surname_count: 0 },
        person_b: { other_surname: nil, unrelated_surname_count: 0 },
      )
    end
  end

  describe "places" do
    def place(record, country, state, city)
      record.update_columns(country_code: country, state_code: state, city: city)
    end

    before do
      [person_a, person_b].each do |person|
        place(person, nil, nil, nil)
        person.efforts.update_all(country_code: nil, state_code: nil, city: nil)
        person.historical_facts.update_all(country_code: nil, state_code: nil, city: nil)
        person.lottery_entrants.update_all(country_code: nil, state_code: nil, city: nil)
      end
    end

    it "relates places by the closest match, as far as both records go" do
      {
        [%w[US CO Louisville], %w[US CO Louisville]] => "same_city",
        [["US", "CO", "Ft. Collins"], ["US", "CO", "Fort Collins"]] => "same_city",
        [%w[US CO Louisville], %w[US CO Boulder]] => "same_state",
        [["US", "CO", nil], %w[US CO Boulder]] => "same_state",
        [[nil, "CO", "Boulder"], %w[US CO Boulder]] => "same_city",
        [%w[US CO Boulder], %w[US UT Moab]] => "same_country",
        [%w[US KY Louisville], %w[CA ON Toronto]] => "different",
        [["US", nil, nil], [nil, "CO", "Boulder"]] => nil,
      }.each do |(place_a, place_b), relation|
        place(person_a, *place_a)
        place(person_b, *place_b)
        expect(evidence.dig(:location, :relation)).to eq(relation), "#{place_a} vs #{place_b}"
      end
    end

    it "compares the places on linked records, saying where the matched place appears" do
      place(person_a, "US", "CO", "Denver")
      effort_a.update_columns(country_code: "US", state_code: "UT", city: "Moab")
      person_b.historical_facts.update_all(country_code: "US", state_code: "UT", city: "Moab")

      expect(evidence[:location]).to include(relation: "same_city")
      expect(evidence.dig(:location, :person_a)).to eq(value_count: 2, matched: { sources: ["effort"], uses: 1 })
      expect(evidence.dig(:location, :person_b, :matched, :sources)).to eq(["historical_fact"])
    end
  end

  describe "genders" do
    def gender_everywhere(person, gender)
      person.update_columns(gender: gender)
      [person.efforts, person.historical_facts, person.lottery_entrants].each { |records| records.update_all(gender: gender) }
    end

    it "says whether the two share a gender and whether each person's records agree" do
      gender_everywhere(person_a, :female)
      gender_everywhere(person_b, :female)

      expect(evidence[:gender]).to eq(relation: "same", person_a: { consistent: true },
                                      person_b: { consistent: true })
    end

    it "flags records that disagree" do
      gender_everywhere(person_a, :female)
      effort_a.update_columns(gender: :male)
      gender_everywhere(person_b, :male)

      expect(evidence[:gender]).to eq(relation: "same", person_a: { consistent: false },
                                      person_b: { consistent: true })
    end

    it "says when the two never share a gender" do
      gender_everywhere(person_a, :female)
      gender_everywhere(person_b, :male)

      expect(evidence.dig(:gender, :relation)).to eq("different")
    end
  end

  describe ".summary" do
    it "keeps each field's relation and both statuses, and whether the ages fit" do
      person_a.update_columns(email: "jorunner@gmail.com")
      person_b.update_columns(email: "jorunner@gmail.com")

      expect(described_class.summary(evidence)).to eq(
        email: { relation: "same", person_a: "present", person_b: "present" },
        phone: { relation: nil, person_a: "missing", person_b: "missing" },
        birthdate: { relation: nil, person_a: "missing", person_b: "missing" },
        age: { windows_overlap: nil, days_apart: nil },
      )
    end
  end
end
