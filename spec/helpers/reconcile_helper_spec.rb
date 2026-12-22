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
    it "names each contact detail's relation" do
      evidence = helper.reconcile_evidence(candidate(email: "same_after_normalizing", phone: "one_digit_off",
                                                     birthdate: "same_year"))

      expect(evidence).to eq([["Same email", "success"], ["Phone nearly matches", "warning"],
                              ["Different birthdate", "danger"], ["Ages agree", "light"]])
    end

    it "flags a different first name, a different gender, and ages too far apart" do
      evidence = helper.reconcile_evidence(candidate(first_name: "unrelated", gender: "different",
                                                     age: { windows_overlap: false, days_apart: 400 }))

      expect(evidence).to eq([["Different first name", "warning"], ["Different gender", "warning"],
                              ["Ages too far apart", "danger"]])
    end

    it "says nothing of details that are missing" do
      expect(helper.reconcile_evidence(candidate(age: { windows_overlap: nil, days_apart: nil }))).to eq([])
    end
  end
end
