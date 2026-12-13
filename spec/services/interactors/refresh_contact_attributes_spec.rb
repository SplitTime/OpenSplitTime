require "rails_helper"

RSpec.describe Interactors::RefreshContactAttributes do
  subject { described_class.perform(source, person) }

  let(:person) { people(:antony_grady) }
  let(:latest_year) { person.historical_facts.maximum(:year) }
  let(:new_contact) do
    {
      email: "fresh@example.com",
      phone: "3035550100",
      city: "Oslo",
      state_code: nil,
      country_code: "NO",
    }
  end

  context "when the source is a historical fact" do
    let(:source) { HistoricalFact.new(year: year, **new_contact) }

    context "when the fact is newer than anything linked to the person" do
      let(:year) { latest_year + 1 }

      it "takes the fact's email, phone and location" do
        subject

        expect(person).to have_attributes(email: "fresh@example.com", phone: "3035550100", city: "Oslo", state_code: nil, country_code: "NO")
      end

      it "clears the old state name so it is not left behind" do
        subject
        person.save!

        expect(person.reload).to have_attributes(state_name: nil, country_name: "Norway")
      end

      context "when the fact leaves contact fields blank" do
        let(:source) { HistoricalFact.new(year: year, email: nil, phone: nil, country_code: nil, city: "Nowhere") }

        it "keeps the person's details" do
          subject

          expect(person).to have_attributes(email: "dominica@rau.info", phone: "7797152514", city: "Bednarshire", state_code: "VA")
        end
      end
    end

    context "when the fact is from the same year as the person's latest activity" do
      let(:year) { latest_year }

      it "takes the fact's details" do
        subject

        expect(person.email).to eq("fresh@example.com")
      end
    end

    context "when the fact is older than the person's latest activity" do
      let(:year) { latest_year - 1 }

      it "leaves the person unchanged" do
        subject

        expect(person).to have_attributes(email: "dominica@rau.info", phone: "7797152514", city: "Bednarshire")
      end
    end

    context "when the fact has no year" do
      let(:year) { nil }

      it "leaves the person unchanged" do
        subject

        expect(person.email).to eq("dominica@rau.info")
      end
    end

    context "when the person is claimed" do
      let(:year) { latest_year + 1 }

      before { person.update_columns(user_id: users(:third_user).id) }

      it "leaves the person unchanged" do
        subject

        expect(person.email).to eq("dominica@rau.info")
      end
    end
  end

  context "when the source is an effort" do
    let(:source) { Effort.new(event: event, **new_contact) }
    let(:event) { Event.new(scheduled_start_time: start_time) }

    context "when the effort is newer than anything linked to the person" do
      let(:start_time) { Time.zone.local(latest_year + 1, 6, 1) }

      it "takes the effort's details" do
        subject

        expect(person).to have_attributes(email: "fresh@example.com", country_code: "NO")
      end
    end

    context "when the effort is older than the person's latest activity" do
      let(:start_time) { Time.zone.local(latest_year - 1, 6, 1) }

      it "leaves the person unchanged" do
        subject

        expect(person.email).to eq("dominica@rau.info")
      end
    end
  end

  context "when the source is a person being merged in" do
    let(:source) { people(:beryl_kutch) }

    context "when the merged-in person has more recent activity" do
      before { source.historical_facts.first.update_column(:year, 2099) }

      it "takes the merged-in person's details" do
        subject

        expect(person).to have_attributes(email: "candra@thiel.name", phone: "4747239760", country_code: "NO")
      end
    end

    context "when the surviving person has more recent activity" do
      before { person.historical_facts.first.update_column(:year, 2099) }

      it "leaves the surviving person unchanged" do
        subject

        expect(person.email).to eq("dominica@rau.info")
      end
    end

    context "when the merged-in person is claimed" do
      before do
        person.historical_facts.first.update_column(:year, 2099)
        source.update_columns(user_id: users(:third_user).id)
      end

      it "takes the claimed person's details" do
        subject

        expect(person.email).to eq("candra@thiel.name")
      end
    end
  end
end
