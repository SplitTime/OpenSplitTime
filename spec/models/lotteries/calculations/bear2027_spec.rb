require "rails_helper"

RSpec.describe Lotteries::Calculations::Bear2027 do
  subject(:calculations) { described_class.where(organization: organizations(:dirty_30_running)) }

  before do
    event = events(:ggd30_50k)
    event.update_column(:scheduled_start_time, event.scheduled_start_time.change(year: 2026))
  end

  def calculation_for(person_label)
    calculations.find_by(person: people(person_label))
  end

  it "includes only 2026 applicants" do
    expect(calculations.count).to eq(7)
    expect(calculation_for(:beryl_kutch)).to be_nil
  end

  it "gives a first-year applicant with no finish 1 ticket" do
    expect(calculation_for(:alfreda_cruickshank).ticket_count).to eq(1)
  end

  it "gives a 2025 applicant who did not enter in 2026 2 tickets" do
    expect(calculation_for(:antony_grady).ticket_count).to eq(2)
  end

  it "gives a 2025 applicant who did not finish in 2026 1 ticket" do
    expect(calculation_for(:progress_aid4).ticket_count).to eq(1)
  end

  it "gives a 2025 applicant who entered but did not start in 2026 2 tickets" do
    expect(calculation_for(:not_started).ticket_count).to eq(2)
  end

  it "gives a first-year applicant with a prior finish 2 tickets" do
    expect(calculation_for(:slow_finisher).ticket_count).to eq(2)
  end

  it "gives a 2025 applicant with a prior finish who did not enter in 2026 4 tickets" do
    expect(calculation_for(:series_finisher).ticket_count).to eq(4)
  end

  it "gives a 2025 applicant who finished in 2026 2 tickets" do
    expect(calculation_for(:bad_finish).ticket_count).to eq(2)
  end

  it "places everyone in the General Lottery division and keeps the 2026 external id" do
    calculation = calculation_for(:series_finisher)

    expect(calculation.division).to eq("General Lottery")
    expect(calculation.external_id).to eq("900006")
  end
end
