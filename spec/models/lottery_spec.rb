require "rails_helper"

RSpec.describe Lottery, type: :model do
  subject { lotteries(:lottery_without_tickets) }

  it { is_expected.to strip_attribute(:name) }
  it { is_expected.to capitalize_attribute(:name) }

  describe "#simulation_in_progress?" do
    let(:result) { subject.simulation_in_progress? }

    context "when no run exists" do
      it { expect(result).to eq(false) }
    end

    [:waiting, :processing].each do |status|
      context "when a recently updated run is #{status}" do
        before { create(:lottery_simulation_run, lottery: subject, status: status) }

        it { expect(result).to eq(true) }
      end

      context "when a #{status} run has not been updated for over 10 minutes" do
        before { create(:lottery_simulation_run, lottery: subject, status: status, updated_at: 11.minutes.ago) }

        it { expect(result).to eq(false) }
      end
    end

    [:finished, :failed, :canceled].each do |status|
      context "when the only run is #{status}" do
        before { create(:lottery_simulation_run, lottery: subject, status: status) }

        it { expect(result).to eq(false) }
      end
    end
  end

  describe "#delete_all_draws!" do
    let(:execute_method) { subject.delete_all_draws! }

    context "when no draws exist" do
      it "does nothing" do
        expect { execute_method }.not_to(change { subject.draws.count })
      end
    end

    context "when draws exist" do
      subject { lotteries(:lottery_with_tickets_and_draws) }

      it "deletes all draws" do
        initial_count = subject.draws.count
        expect(initial_count).to be_positive
        expect(subject.entrants.pluck(:drawn_at).compact).to be_present

        expect { execute_method }.to change { subject.draws.count }.from(initial_count).to(0)
        expect(subject.entrants.pluck(:drawn_at).compact).to be_empty
      end
    end
  end

  describe "#delete_and_insert_tickets!" do
    let(:execute_method) { subject.delete_and_insert_tickets! }

    context "when no tickets exist" do
      it "creates the expected number of tickets" do
        expect(subject.tickets.count).to eq(0)
        expected_ticket_count = subject.entrants.sum(:number_of_tickets)
        execute_method
        expect(subject.tickets.count).to eq(expected_ticket_count)
      end
    end

    context "when tickets exist" do
      before { execute_method }

      it "deletes existing tickets" do
        existing_tickets = subject.tickets.to_a
        execute_method
        subject.reload
        existing_tickets.each { |ticket| expect(subject.tickets).not_to include(ticket) }
      end

      it "creates new tickets" do
        expected_ticket_count = subject.entrants.sum(:number_of_tickets)
        execute_method
        expect(subject.tickets.count).to eq(expected_ticket_count)
      end
    end
  end
end
