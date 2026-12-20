require "rails_helper"

RSpec.describe DuplicatePeople::ReconcileCandidates do
  subject(:candidates) { described_class.new([record]) }

  let(:rachelle) { people(:rachelle_eichmann) }
  let(:effort) { Effort.includes(:event).find(efforts(:hardrock_2014_rachelle_eichmann).id) }
  let(:record) { effort }

  before do
    efforts(:hardrock_2014_rachelle_eichmann).update_columns(person_id: nil, email: nil, phone: nil)
    FriendlyId::Slug.create!(sluggable: rachelle, slug: rachelle.slug)
  end

  def candidate_for(person)
    candidates.best(record).find { |candidate| candidate.person.id == person.id }
  end

  context "when the effort gives the person's birthdate" do
    it "is sure of them, with the reasons and no values" do
      candidate = candidate_for(rachelle)

      expect(candidate.level).to eq("sure")
      expect(candidate.comparison).to include(birthdate: "same", first_name: "related", same_name: true,
                                              gender: "same")
      expect(candidates.sure_match(record)).to eq(rachelle)
    end
  end

  context "with namesakes of the same age" do
    let!(:other_birthdate) do
      Person.create!(first_name: "Rachelle", last_name: "Eichmann", gender: :female, birthdate: "1991-09-30")
    end
    let!(:no_details) { Person.create!(first_name: "Rachelle", last_name: "Eichmann", gender: :female) }

    it "rules out the one with another birthdate, leaves the other possible and puts the match first" do
      expect(candidate_for(other_birthdate).level).to eq("ruled_out")
      expect(candidate_for(no_details).level).to eq("possible")
      expect(candidates.best(record).first.person).to eq(rachelle)
      expect(candidates.sure_match(record)).to eq(rachelle)
    end
  end

  context "when only the name and age agree" do
    before { effort.update_columns(birthdate: nil) }

    it "is no more than possible, so nothing is sure" do
      expect(candidate_for(rachelle).level).to eq("possible")
      expect(candidates.sure_match(record)).to be_nil
    end
  end

  context "when the effort's phone is the person's with two digits transposed" do
    before { effort.update_columns(birthdate: nil, phone: "7764262769") }

    it "is likely" do
      expect(candidate_for(rachelle)).to have_attributes(level: "likely", phone: "digits_transposed")
    end
  end

  context "when a household member with another first name shares the effort's email" do
    let!(:household) do
      Person.create!(first_name: "Tobias", last_name: "Eichmann", gender: :male, email: "eichmann.home@trailmail.net")
    end

    before { effort.update_columns(email: "eichmann.home@trailmail.net") }

    it "finds them by the email but goes no further than possible" do
      expect(candidate_for(household)).to have_attributes(level: "possible", email: "same", first_name: "unrelated")
    end
  end

  context "when a person under another surname holds the effort's email on one of their efforts" do
    let!(:married) { Person.create!(first_name: "Rachelle", last_name: "Okafor", gender: :female) }

    before do
      effort.update_columns(birthdate: nil, email: "rachelle.okafor@trailmail.net")
      efforts(:hardrock_2016_brinda_fisher).update_columns(person_id: married.id, email: "rachelle.okafor@trailmail.net", age: 24)
    end

    it "finds them by the email, which the name rules miss, and is sure" do
      expect(candidate_for(married)).to have_attributes(level: "sure", email: "same", same_name: false)
    end
  end

  context "when the effort's email is shared by many people, as a race director's contact is" do
    let!(:holders) do
      %w[Alma Bruno Cora Dmitri].map do |first_name|
        Person.create!(first_name:, last_name: "Vantongeren", gender: :male, email: "race.director@trailmail.net")
      end
    end

    before { effort.update_columns(email: "race.director@trailmail.net") }

    it "doesn't count it toward finding candidates" do
      expect(candidates.best(record).map(&:person)).not_to include(*holders)
    end
  end

  context "when a namesake's efforts put their age more than a year away" do
    let!(:older) { Person.create!(first_name: "Rachelle", last_name: "Eichmann", gender: :female) }

    before do
      effort.update_columns(birthdate: nil)
      efforts(:hardrock_2016_brinda_fisher).update_columns(person_id: older.id, age: 55)
    end

    it "rules them out" do
      expect(candidate_for(older).level).to eq("ruled_out")
    end
  end

  context "with a historical fact" do
    let(:record) { historical_facts(:historical_fact_0003) }

    before do
      record.update_columns(person_id: nil, first_name: "Rachelle", last_name: "Eichmann", gender: :female,
                            birthdate: "1992-01-11", email: nil, phone: nil)
    end

    it "compares it the same way" do
      expect(candidate_for(rachelle)).to have_attributes(level: "sure", birthdate: "same")
    end
  end

  context "with a lottery entry" do
    let(:record) { lottery_entrants(:lottery_entrant_0001) }

    before do
      record.update_columns(person_id: nil, first_name: "Rachelle", last_name: "Eichmann", gender: :female,
                            birthdate: "1992-01-11", email: nil, phone: nil)
    end

    it "compares it the same way" do
      expect(candidate_for(rachelle)).to have_attributes(level: "sure", birthdate: "same")
    end
  end

  it "counts everyone in the pool" do
    expect(candidates.count(record)).to eq(candidates.best(record).size)
  end
end
