require "rails_helper"

RSpec.describe ApplicationJob, :versioning do
  let(:job_class) do
    Class.new(described_class) do
      def self.name
        "RenameDivisionTestJob"
      end

      def perform(division, name, current_user: nil)
        set_current_user(current_user: current_user)
        division.update!(name: name)
      end
    end
  end

  let(:division) { lottery_divisions(:lottery_division_0001) }
  let(:first_user) { users(:third_user) }
  let(:second_user) { users(:fourth_user) }

  after { User.current = nil }

  it "records the current user as whodunnit" do
    job_class.perform_now(division, "Renamed Division", current_user: first_user)

    expect(division.versions.last.whodunnit).to eq(first_user.id.to_s)
  end

  it "restores User.current and whodunnit after the job" do
    job_class.perform_now(division, "Renamed Division", current_user: first_user)

    expect(User.current).to be_nil
    expect(PaperTrail.request.whodunnit).to be_nil
  end

  it "does not carry one job's user into the next job on the same thread" do
    job_class.perform_now(division, "First Rename", current_user: first_user)
    job_class.perform_now(division, "Second Rename", current_user: second_user)

    expect(division.versions.last.whodunnit).to eq(second_user.id.to_s)
  end

  it "records no whodunnit for a job without a current user" do
    job_class.perform_now(division, "Renamed Division")

    expect(division.versions.last.whodunnit).to be_nil
  end
end
