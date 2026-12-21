require "rails_helper"

RSpec.describe PersonAgeQuery do
  describe ".birthdates" do
    subject(:birthdates) { described_class.birthdates(34, 36) }

    let(:now) { Time.zone.parse("2026-12-21 14:30") }

    around { |example| travel_to(now) { example.run } }

    it "holds exactly the birthdates that give an age of 34 through 36 today" do
      edges = [Date.new(1989, 12, 21), Date.new(1992, 12, 21)]
      dates = edges.flat_map { |edge| ((edge - 3)..(edge + 3)).to_a }

      dates.each do |date|
        age = ((now - date.in_time_zone) / 1.year).to_i
        expect(birthdates.cover?(date)).to eq(age.between?(34, 36)), "for #{date}, age #{age}"
      end
    end
  end

  describe ".matching" do
    it "finds nobody for no age" do
      expect(described_class.matching(nil)).to be_empty
    end
  end
end
