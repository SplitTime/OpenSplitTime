module ReconcileHelper
  LEVEL_STATUSES = {
    "sure" => ["Sure", "circle-check", "text-success"],
    "likely" => ["Likely", "circle-dot", "text-primary"],
    "possible" => ["Possible", "circle-question", "text-secondary"],
    "ruled_out" => ["Ruled out", "circle-xmark", "text-danger"],
    "nobody" => ["Nobody", "circle-minus", "text-secondary"],
  }.freeze

  SYMBOLS = {
    same: ["✓", "text-success"],
    near: ["≈", "text-warning"],
    different: ["✗", "text-secondary"],
    ruling_out: ["✗", "text-danger"],
    unknown: ["–", "text-body-tertiary"],
  }.freeze

  CONTACT_EVIDENCE = {
    email: {
      "same" => [:same, "Same email"],
      "same_after_normalizing" => [:same, "Same email"],
      "same_local_part" => [:near, "Email nearly matches: same name before the @"],
      "one_or_two_edits" => [:near, "Email nearly matches: a typo"],
      "different" => [:different, "Different email"],
    },
    phone: {
      "same" => [:same, "Same phone"],
      "digits_transposed" => [:near, "Phone nearly matches: two digits swapped"],
      "one_digit_off" => [:near, "Phone nearly matches: one digit off"],
      "same_last_seven" => [:different, "Different phone, sharing only its last seven digits"],
      "different" => [:different, "Different phone"],
    },
    birthdate: {
      "same" => [:same, "Same birthdate"],
      "day_month_swapped" => [:near, "Birthdate nearly matches: day and month swapped"],
      "digits_transposed" => [:near, "Birthdate nearly matches: two digits swapped"],
      "one_digit_off" => [:near, "Birthdate nearly matches: one digit off"],
      "same_month_and_day" => [:ruling_out, "Different birthdate"],
      "same_year" => [:ruling_out, "Different birthdate"],
      "different" => [:ruling_out, "Different birthdate"],
    },
  }.freeze

  # @param level [String] a candidate's level, or "nobody" for an effort no candidate could be
  def reconcile_level_status(level)
    text, icon, color = LEVEL_STATUSES.fetch(level)
    tag.span(class: "text-nowrap #{color}") do
      safe_join([fa_icon(icon, type: :solid), " ", tag.span(text, class: "fw-semibold")])
    end
  end

  # What the evidence says about a candidate, one symbol per criterion, never giving the email, phone or birthdate
  def reconcile_scorecard(candidate)
    tag.span(class: "small text-muted") do
      safe_join(reconcile_evidence(candidate).map do |criterion, state, description|
        symbol, color = SYMBOLS.fetch(state)
        tag.span(class: "me-3 text-nowrap") do
          safe_join([criterion, " ",
                     tag.span(symbol, class: "fw-bold #{color}", aria: { hidden: true },
                                      data: { controller: "tooltip", bs_title: description }),
                     tag.span(description, class: "visually-hidden")])
        end
      end)
    end
  end

  def reconcile_symbol_legend
    tag.p(class: "small text-muted mb-2") do
      safe_join(%i[same near different unknown].zip(%w[same nearly different unknown]).map do |state, meaning|
        symbol, color = SYMBOLS.fetch(state)
        safe_join([tag.span(symbol, class: "fw-bold #{color}"), " #{meaning}"])
      end, " · ")
    end
  end

  # @return [Array<Array>] criterion, state and description for name, email, phone, birthdate and age
  def reconcile_evidence(candidate)
    [["Name", *name_evidence(candidate)]] +
      CONTACT_EVIDENCE.map do |field, evidence|
        relation = candidate.public_send(field)
        [field.to_s.titleize, *evidence.fetch(relation, [:unknown, "#{field.to_s.titleize}: not known on both sides"])]
      end +
      [["Age", *age_evidence(candidate)]]
  end

  private

  def name_evidence(candidate)
    if candidate.gender == "different" then [:different, "Different gender"]
    elsif candidate.first_name == "unrelated" then [:different, "Different first name"]
    elsif candidate.same_name then [:same, "Same name"]
    else [:near, "Related name: a nickname, an initial or a changed last name"]
    end
  end

  def age_evidence(candidate)
    days_apart = candidate.age[:days_apart]
    if days_apart.nil? then [:unknown, "Age: not known on both sides"]
    elsif days_apart.zero? then [:same, "Ages agree"]
    elsif days_apart > DuplicatePeople::ReconcileCandidates::MAX_AGE_DAYS_APART
      [:ruling_out, "Ages too far apart"]
    else [:near, "Ages nearly agree"]
    end
  end
end
