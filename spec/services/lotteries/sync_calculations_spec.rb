require "rails_helper"

RSpec.describe Lotteries::SyncCalculations do
  subject { described_class.new(lottery) }

  let(:lottery) { lotteries(:lottery_without_tickets) }
  let(:organization) { lottery.organization }

  context "when the lottery does not have a calculation_class" do
    it "raises an error" do
      expect { subject.perform! }.to raise_error ArgumentError, /Lottery does not have a calculation class/
    end
  end

  context "when the lottery calculation_class does not exist" do
    before { lottery.update(calculation_class: "nonexistent") }

    it "raises an error" do
      expect { subject.perform! }.to raise_error ArgumentError, /Calculation class does not exist/
    end
  end

  context "when the lottery calculation_class is valid" do
    before { lottery.update(calculation_class: "Hardrock2025") }

    context "when division names do not match" do
      it "raises a setup error naming the expected and existing divisions" do
        expect { subject.perform! }.to raise_error(
          described_class::SetupError,
          "Calculated division names were not all found in the lottery. The calculation expects " \
          "Female Finishers, Female Nevers, Male Finishers, and Male Nevers; " \
          "the lottery's divisions are Fast People and Slow People."
        )
      end

      it "is reported by setup_error without raising" do
        expect(described_class.setup_error(lottery)).to start_with("Calculated division names were not all found")
      end
    end

    context "when division names match" do
      let(:division_names) { ["Female Finishers", "Female Nevers", "Male Finishers", "Male Nevers"] }

      before do
        lottery.divisions.each(&:destroy)
        division_names.each { |name| lottery.divisions.create(name: name, maximum_entries: 5, maximum_wait_list: 5) }
      end

      context "when calculations are not all reconciled" do
        let(:fact) { organization.historical_facts.find_by(kind: :lottery_application, person: person) }
        let(:person) { people(:antony_grady) }
        before { fact.update!(person: nil) }

        it "raises an error" do
          expect { subject.perform! }.to raise_error ArgumentError, /Some historical facts underlying the lottery calculation are not reconciled/
        end
      end

      context "when calculations are all reconciled" do
        it "does not raise an error" do
          expect { subject.perform! }.not_to raise_error
        end

        it "creates lottery entrants" do
          expect { subject.perform! }.to change(LotteryEntrant, :count).by(10)
        end

        it "has no setup error" do
          expect(described_class.setup_error(lottery)).to be_nil
        end

        it "returns counts for the synced lottery" do
          expected_tickets = Lotteries::Calculations::Hardrock2025.where(organization: organization).sum(:ticket_count)

          expect(subject.perform!).to have_attributes(
            entrants_count: 10,
            tickets_count: expected_tickets,
            added_count: 10,
            removed_count: 0,
          )
        end

        context "when saving an entrant fails partway through" do
          let(:last_synced_person) do
            Lotteries::Calculations::Hardrock2025.where(organization: organization).find_each.to_a.last.person
          end

          before { last_synced_person.update_column(:last_name, "") }

          it "leaves the lottery's entrants unchanged" do
            expect { subject.perform! }.to raise_error(ActiveRecord::RecordInvalid)
              .and not_change(LotteryEntrant, :count)
          end
        end

        context "when lottery entrants exist and have a matching person_id" do
          let(:division) { lottery.divisions.find_by(name: "Female Finishers") }
          let(:person) { people(:antony_grady) }
          let!(:entrant) do
            division.entrants.create!(
              person: person,
              first_name: "Old Name",
              last_name: person.last_name,
              gender: person.gender,
              number_of_tickets: 1,
            )
          end

          it "updates lottery entrants using calculated data" do
            subject.perform!

            expect(entrant.reload).to have_attributes(first_name: "Antony", number_of_tickets: 2)
          end
        end

        context "when the application has newer contact details than the person" do
          let(:fact) { historical_facts(:historical_fact_0041) }
          let(:entrant) { lottery.entrants.find_by(person: people(:antony_grady)) }

          before do
            fact.update!(
              external_id: "123",
              email: "antony.new@example.com",
              phone: "3035551234",
              birthdate: "1980-02-03",
              city: "Salt Lake City",
              state_code: "UT",
              country_code: "US",
            )
          end

          it "takes contact details and location from the application" do
            subject.perform!

            expect(entrant).to have_attributes(
              first_name: "Antony",
              email: "antony.new@example.com",
              phone: "3035551234",
              city: "Salt Lake City",
              state_code: "UT",
              state_name: "Utah",
            )
            expect(entrant.birthdate.to_s).to eq("1980-02-03")
          end

          context "when the application leaves fields blank" do
            before { fact.update!(email: nil, phone: nil, birthdate: nil, country_code: nil, state_code: nil, city: nil) }

            it "falls back to the person" do
              subject.perform!

              expect(entrant).to have_attributes(
                email: "dominica@rau.info",
                phone: "7797152514",
                city: "Bednarshire",
                state_code: "VA",
              )
            end
          end
        end

        context "when lottery entrants exist and do not have a matching person_id" do
          let(:division) { lottery.divisions.find_by(name: "Female Finishers") }
          let(:person) { people(:bruno_fadel) }
          let!(:entrant) do
            division.entrants.create!(
              person: person,
              first_name: person.first_name,
              last_name: person.last_name,
              gender: person.gender,
              number_of_tickets: 1,
            )
          end

          it "deletes the entrants" do
            expect(division.entrants).to include(entrant)

            subject.perform!

            expect(division.entrants).not_to include(entrant)
          end
        end
      end
    end
  end
end
