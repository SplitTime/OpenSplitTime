require "rails_helper"

RSpec.describe ReconcileHelper do
  def candidate(**relations)
    DuplicatePeople::ReconcileCandidates::Candidate.new(
      person: people(:rachelle_eichmann), level: "likely", email: nil, phone: nil, birthdate: nil,
      first_name: "related", same_name: true, gender: "same", age: { windows_overlap: true, days_apart: 0 },
      **relations
    )
  end

  describe "#reconcile_evidence" do
    def states(evidence)
      evidence.map { |criterion, state, _description| [criterion, state] }
    end

    it "gives every criterion, in order, with its state" do
      evidence = helper.reconcile_evidence(candidate(email: "same_after_normalizing", phone: "one_digit_off",
                                                     birthdate: "same_year"))

      expect(states(evidence)).to eq([["Name", :same], ["Email", :same], ["Phone", :near],
                                      ["Birthdate", :ruling_out], ["Age", :same]])
    end

    it "describes each state" do
      evidence = helper.reconcile_evidence(candidate(phone: "digits_transposed"))

      expect(evidence[2]).to eq(["Phone", :near, "Phone nearly matches: two digits swapped"])
    end

    it "marks details not known on both sides as unknown" do
      evidence = helper.reconcile_evidence(candidate(age: { windows_overlap: nil, days_apart: nil }))

      expect(states(evidence).drop(1)).to eq([["Email", :unknown], ["Phone", :unknown], ["Birthdate", :unknown],
                                              ["Age", :unknown]])
    end

    it "tells a different email from one that rules a candidate out" do
      evidence = helper.reconcile_evidence(candidate(email: "different",
                                                     age: { windows_overlap: false, days_apart: 400 }))

      expect(states(evidence).values_at(1, 4)).to eq([["Email", :different], ["Age", :ruling_out]])
    end

    it "calls a related name near, and a different first name or gender different" do
      expect(states(helper.reconcile_evidence(candidate(same_name: false))).first).to eq(["Name", :near])
      expect(states(helper.reconcile_evidence(candidate(first_name: "unrelated"))).first)
        .to eq(["Name", :different])
      expect(helper.reconcile_evidence(candidate(gender: "different")).first)
        .to eq(["Name", :different, "Different gender"])
    end
  end

  describe "#reconcile_scorecard" do
    it "shows a symbol for each criterion, with its description as a tooltip and for screen readers" do
      html = Capybara.string(helper.reconcile_scorecard(candidate(email: "one_or_two_edits")))

      expect(html).to have_css("[data-bs-title='Email nearly matches: a typo'][aria-hidden='true']", text: "≈")
      expect(html).to have_css(".visually-hidden", text: "Email nearly matches: a typo")
      expect(html).to have_text("Name")
      expect(html).to have_text("Age")
    end
  end

  describe "#reconcile_level_status" do
    it "shows the level as a word beside its icon" do
      expect(helper.reconcile_level_status("likely")).to include("Likely", "text-primary")
      expect(helper.reconcile_level_status("nobody")).to include("Nobody")
    end
  end
end
