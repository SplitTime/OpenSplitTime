require "rails_helper"

RSpec.describe ProcessImportedRawTimesJob do
  include BitkeyDefinitions

  subject { described_class.new }

  let(:perform_process) { subject.perform(event_group, raw_times) }

  let(:course) { courses(:hardrock_cw) }
  let(:ordered_splits) { course.ordered_splits }
  let(:event_group) { event.event_group }
  let(:event) { events(:hardrock_2016) }
  let(:time_zone) { ActiveSupport::TimeZone[event.home_time_zone] }
  let(:absolute_time_in) { time_zone.parse("2016-07-15 17:00:00") }
  let(:absolute_time_out) { time_zone.parse("2016-07-15 17:20:00") }
  let(:effort) { efforts(:hardrock_2016_start_only) }
  let(:bib_number) { effort.bib_number.to_s }
  let(:split_name) { ordered_splits.second.base_name }
  let(:source) { "ost-remote-1234" }

  let(:raw_times) { [raw_time_in, raw_time_out] }

  describe "#perform" do
    shared_examples "processes raw times as expected" do
      context "when there is a matching split_time in the database" do
        let(:split) { ordered_splits.second }
        let!(:split_time) { create(:split_time, effort: effort, split: split, bitkey: in_bitkey, absolute_time_local: absolute_time_in, pacer: true, stopped_here: false) }

        it "saves the raw_times to the database, matches the duplicate raw_time with the existing split_time, and creates a new split_time" do
          expect { perform_process }.to change(SplitTime, :count).by(1)
          new_split_time = SplitTime.last
          raw_times.each(&:reload)

          expect(raw_times.map(&:split_time_id)).to contain_exactly(split_time.id, new_split_time.id)
        end
      end

      context "when there is a non-duplicate split_time in the database" do
        let(:effort) { create(:effort, bib_number: 333, event: event) }
        let(:split) { ordered_splits.first }
        let(:absolute_time_local) { time_zone.parse(absolute_time_in) }
        before { create(:split_time, effort: effort, split: split, bitkey: in_bitkey, absolute_time_local: absolute_time_in + 2.minutes, pacer: true, stopped_here: false) }

        it "does not match any raw_time with the existing split_time" do
          expect { perform_process }.not_to(change(SplitTime, :count))
          raw_times.each(&:reload)

          expect(raw_times.map(&:split_time_id)).to all be_nil
        end
      end

      context "when push notifications are permitted and raw_times do not create new split_times" do
        let(:bib_number) { "*" } # Invalid bib numbers never automatically create split_times

        before { event_group.update(available_live: true, concealed: false) }

        it "sends a push notification that includes the count of available times" do
          skip "the expectation in this test conflicts with the broadcast that occurs directly in the RawTime model"

          expect(event.permit_notifications?).to be(true)

          expected_rt_args = ["event_groups:#{event_group.id}",
                              { event: "raw_times_available",
                                detail: { unreviewed: 2, unmatched: 2 } }]
          expect(::ActionCable.server).to receive(:broadcast).with(*expected_rt_args)
          perform_process
        end
      end

      context "when event_group.permit_notifications? is true" do
        before { event_group.update(available_live: true, concealed: false) }

        it "creates new split_times matching the raw_times" do
          expect { perform_process }.to change(SplitTime, :count).by(2)
          split_times = SplitTime.last(2)
          raw_times.each(&:reload)

          expect(split_times.map(&:absolute_time_local)).to contain_exactly(absolute_time_in, absolute_time_out)
          expect(split_times.map(&:bitkey)).to contain_exactly(in_bitkey, out_bitkey)

          expect(raw_times.map(&:split_time_id)).to match_array(split_times.map(&:id))
        end

        it "sends a message to NotifyProgressJob with relevant person and split_time data" do
          allow(NotifyProgressJob).to receive(:perform_later) do |_, split_time_ids|
            split_time_ids.sort!
          end

          perform_process
          split_times = SplitTime.last(2)
          split_time_ids = split_times.map(&:id)
          effort_id = split_times.first.effort_id

          expect(NotifyProgressJob).to have_received(:perform_later).with(effort_id, split_time_ids.sort)
        end

        it "sends messages to Interactors::SetEffortStatus with the efforts associated with the modified split_times" do
          allow(Interactors::SetEffortStatus).to receive(:perform).and_return(Interactors::Response.new([], "", {}))
          perform_process

          expect(Interactors::SetEffortStatus).to have_received(:perform).at_least(2).times
        end
      end
    end

    context "when raw times have entered times but no absolute times" do
      let(:raw_time_in) do
        create(:raw_time, event_group: event_group, bib_number: bib_number, split_name: split_name, sub_split_kind: "in",
                          absolute_time: nil, entered_time: absolute_time_in, with_pacer: "true", stopped_here: "false", source: source)
      end
      let(:raw_time_out) do
        create(:raw_time, event_group: event_group, bib_number: bib_number, split_name: split_name, sub_split_kind: "out",
                          absolute_time: nil, entered_time: absolute_time_out, with_pacer: "true", stopped_here: "true", source: source)
      end

      it_behaves_like "processes raw times as expected"

      it "sets absolute times without changing entered times" do
        perform_process
        raw_times.each(&:reload)

        expect(raw_times.map(&:absolute_time)).to eq([absolute_time_in, absolute_time_out])
        expect(raw_times.map { |rt| time_zone.parse(rt.entered_time) }).to eq([absolute_time_in, absolute_time_out])
      end
    end

    context "when in and out raw times arrive at an in-only split with a stop" do
      let(:event) { events(:ggd30_50k) }
      let(:effort) { efforts(:ggd30_50k_start_only) }
      let(:split) { splits(:d30_50k_course_aid_1) }
      let(:split_name) { split.base_name }
      let(:absolute_time_in) { effort.actual_start_time + 1.hour }
      let(:absolute_time_out) { absolute_time_in + 5.minutes }

      let(:raw_time_in) do
        create(:raw_time, event_group: event_group, bib_number: bib_number, split_name: split_name, sub_split_kind: "in",
                          absolute_time: absolute_time_in, stopped_here: in_stop, source: source)
      end
      let(:raw_time_out) do
        create(:raw_time, event_group: event_group, bib_number: bib_number, split_name: split_name, sub_split_kind: "out",
                          absolute_time: absolute_time_out, stopped_here: out_stop, source: source)
      end

      shared_examples "stops the effort at the in-only split" do
        it "creates the in split time with the stop and marks the effort stopped" do
          expect { perform_process }.to change(SplitTime, :count).by(1)

          split_time = effort.split_times.find_by(split: split)
          expect(split_time.bitkey).to eq(in_bitkey)
          expect(split_time.stopped_here).to be(true)
          expect(effort.reload.stopped?).to be(true)
        end
      end

      context "when the stop is on the in raw time" do
        let(:in_stop) { true }
        let(:out_stop) { false }

        it_behaves_like "stops the effort at the in-only split"
      end

      context "when the stop is on the out raw time" do
        let(:in_stop) { false }
        let(:out_stop) { true }

        it_behaves_like "stops the effort at the in-only split"
      end
    end
  end
end
