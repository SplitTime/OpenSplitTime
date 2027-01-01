# Candidates for the records of a reconcile page, for the partials in app/views/reconcile. A presenter that includes
# it gives:
#
# - page_records, the records of the page;
# - same_person_path and same_person_params(record, person), what links a record to a person;
# - new_person_path and new_person_params(record), what makes a new person for a record;
# - candidate_details(person), the facts about a candidate shown beside the name;
# - current_user.
#
# It may also give candidate_records, the records to find candidates for, and ranked_candidates(record), when a page
# record stands for several records.
module ReconcilingPresenter
  CANDIDATES_SHOWN = 3

  def candidates
    @candidates ||= DuplicatePeople::ReconcileCandidates.new(candidate_records)
  end

  # @return [Array<DuplicatePeople::ReconcileCandidates::Candidate>] best first
  def ranked_candidates(record)
    candidates.best(record)
  end

  def shown_candidates(record)
    ranked_candidates(record).first(CANDIDATES_SHOWN)
  end

  def more_candidates(record)
    ranked_candidates(record).drop(CANDIDATES_SHOWN)
  end

  def nobody_plausible?(record)
    ranked_candidates(record).all? { |candidate| candidate.level == "ruled_out" }
  end

  # Whether Auto Reconcile would decide any record of this page: one with a single sure match, which it links, or one
  # nobody could be, which becomes a new person. A first page with neither suggests it has nothing left to do.
  def auto_reconcile_would_act?
    page_records.any? do |record|
      next false if record.placeholder_name?

      ranked_candidates(record).one?(&:sure?) || nobody_plausible?(record)
    end
  end

  def candidate_name(record, person)
    person.display_full_name_as_match_for(record, current_user)
  end

  def candidate_age(person)
    person.current_age_conditionally_obscured(current_user)
  end

  private

  def candidate_records
    page_records.reject(&:placeholder_name?)
  end
end
