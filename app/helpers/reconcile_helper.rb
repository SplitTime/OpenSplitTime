module ReconcileHelper
  LEVEL_BADGES = {
    "sure" => ["Sure match", "bg-success"],
    "likely" => ["Likely match", "bg-primary"],
    "possible" => ["Possible match", "bg-secondary"],
    "ruled_out" => ["Ruled out", "bg-danger"],
  }.freeze

  EVIDENCE_LABELS = {
    email: {
      "same" => "Same email",
      "same_after_normalizing" => "Same email",
      "same_local_part" => "Email nearly matches",
      "one_or_two_edits" => "Email nearly matches",
      "different" => "Different email",
    },
    phone: {
      "same" => "Same phone",
      "digits_transposed" => "Phone nearly matches",
      "one_digit_off" => "Phone nearly matches",
      "same_last_seven" => "Phone partly matches",
      "different" => "Different phone",
    },
    birthdate: {
      "same" => "Same birthdate",
      "day_month_swapped" => "Birthdate nearly matches",
      "digits_transposed" => "Birthdate nearly matches",
      "one_digit_off" => "Birthdate nearly matches",
      "same_month_and_day" => "Different birthdate",
      "same_year" => "Different birthdate",
      "different" => "Different birthdate",
    },
  }.freeze

  def reconcile_level_badge(candidate)
    text, color = LEVEL_BADGES.fetch(candidate.level)
    tag.span(text, class: "badge #{color}")
  end

  # What the evidence says about a candidate, as labels that never give the email, phone or birthdate themselves
  def reconcile_evidence_chips(candidate)
    safe_join(reconcile_evidence(candidate).map do |text, tone|
      tag.span(text, class: "badge rounded-pill text-bg-#{tone} fw-normal me-1")
    end)
  end

  def reconcile_evidence(candidate)
    contact = EVIDENCE_LABELS.filter_map do |field, labels|
      relation = candidate.public_send(field)
      label = labels[relation]
      label && [label, evidence_tone(field, relation)]
    end
    contact + name_evidence(candidate) + age_evidence(candidate)
  end

  private

  def evidence_tone(field, relation)
    if relation.in?(DuplicatePeople::ReconcileCandidates::NEAR_MISS[field]) then "warning"
    elsif relation.in?(%w[same same_after_normalizing]) then "success"
    elsif field == :birthdate then "danger"
    else "light"
    end
  end

  def name_evidence(candidate)
    evidence = []
    evidence << ["Different first name", "warning"] if candidate.first_name == "unrelated"
    evidence << ["Different gender", "warning"] if candidate.gender == "different"
    evidence
  end

  def age_evidence(candidate)
    days_apart = candidate.age[:days_apart]
    return [] if days_apart.nil?
    return [["Ages agree", "light"]] if days_apart.zero?
    return [["Ages too far apart", "danger"]] if days_apart > DuplicatePeople::ReconcileCandidates::MAX_AGE_DAYS_APART

    [["Ages nearly agree", "light"]]
  end
end
