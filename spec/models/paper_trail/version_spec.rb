require "rails_helper"

RSpec.describe PaperTrail::Version, :versioning do
  let(:whodunnit_user) { users(:third_user) }

  before { PaperTrail.request.whodunnit = whodunnit_user.id }

  shared_examples "a versioned change" do |event|
    it "records a #{event} version with whodunnit" do
      expect { change_record }.to change { record.versions.count }.by(1)

      version = record.versions.last
      expect(version.event).to eq(event)
      expect(version.whodunnit).to eq(whodunnit_user.id.to_s)
    end
  end

  describe Lottery do
    let(:record) { lotteries(:lottery_with_tickets_and_draws) }
    let(:change_record) { record.update!(name: "Renamed Lottery") }

    it_behaves_like "a versioned change", "update"
  end

  describe LotteryDivision do
    let(:record) { lottery_divisions(:lottery_division_0001) }
    let(:change_record) { record.update!(name: "Renamed Division") }

    it_behaves_like "a versioned change", "update"
  end

  describe LotteryEntrant do
    let(:record) { lottery_entrants(:lottery_entrant_0001) }
    let(:change_record) { record.update!(number_of_tickets: record.number_of_tickets + 1) }

    it_behaves_like "a versioned change", "update"

    it "records no version for a save without changes" do
      expect { record.save! }.not_to(change { record.versions.count })
    end
  end

  describe LotteryDraw do
    let(:record) { lottery_draws(:lottery_draw_0001) }
    let(:change_record) { record.destroy! }

    it_behaves_like "a versioned change", "destroy"
  end

  describe ResultsTemplate do
    let(:record) { results_templates(:masters_and_decades) }
    let(:change_record) { record.update!(podium_size: 5) }

    it_behaves_like "a versioned change", "update"
  end

  describe ResultsCategory do
    let(:record) { results_categories(:combined_overall) }
    let(:change_record) { record.update!(name: "Renamed Category") }

    it_behaves_like "a versioned change", "update"
  end

  describe ResultsTemplateCategory do
    let(:record) { results_template_categories(:results_template_category_0001) }
    let(:change_record) { record.update!(fixed_position: true) }

    it_behaves_like "a versioned change", "update"
  end

  describe AidStation do
    let(:record) { aid_stations(:aid_station_0001) }
    let(:change_record) { record.destroy! }

    it_behaves_like "a versioned change", "destroy"
  end

  describe GatingLocation do
    let(:record) { gating_locations(:sum_bandera_gate) }
    let(:change_record) { record.update!(name: "Renamed Gate") }

    it_behaves_like "a versioned change", "update"
  end

  describe GatingLocationEvent do
    let(:record) { gating_location_events(:sum_bandera_gate_100k) }
    let(:change_record) { record.update!(default_travel_buffer: 60) }

    it_behaves_like "a versioned change", "update"
  end

  describe EventSeriesEvent do
    let(:record) { event_series_events(:event_series_event_0001) }
    let(:change_record) { record.destroy! }

    it_behaves_like "a versioned change", "destroy"
  end

  describe CourseGroupCourse do
    let(:record) { course_group_courses(:course_group_course_0001) }
    let(:change_record) { record.destroy! }

    it_behaves_like "a versioned change", "destroy"
  end

  describe Connection do
    let(:record) { connections(:connection_0001) }
    let(:change_record) { record.update!(source_id: "99") }

    it_behaves_like "a versioned change", "update"
  end

  describe User do
    let(:record) { users(:third_user) }
    let(:change_record) { record.update!(role: :admin) }

    it_behaves_like "a versioned change", "update"

    it "records only the role in object_changes" do
      record.update!(role: :admin, first_name: "Renamed")

      expect(record.versions.last.object_changes.keys).to eq(["role"])
    end

    it "keeps secrets out of the version object" do
      record.update!(role: :admin)

      expect(record.versions.last.object.keys).not_to include("encrypted_password", "reset_password_token",
                                                              "confirmation_token", "phone_confirmation_token",
                                                              "current_sign_in_ip", "last_sign_in_ip")
    end

    it "records no version for sign-in tracking" do
      expect { record.update!(sign_in_count: record.sign_in_count + 1, last_sign_in_at: Time.current) }
        .not_to(change { record.versions.count })
    end
  end
end
