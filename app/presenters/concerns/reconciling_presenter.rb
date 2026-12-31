# Candidates for the records of a reconcile page, for the partials in app/views/reconcile. A presenter that includes
# it gives:
#
# - page_records, the records of the page;
# - same_person_path and same_person_params(record, person), what links a record to a person;
# - new_person_path and new_person_params(record), what makes a new person for a record;
# - candidate_details(person), the facts about a candidate shown beside the name;
# - current_user.
module ReconcilingPresenter
  CANDIDATES_SHOWN = 3

  def candidates
    @candidates ||= DuplicatePeople::ReconcileCandidates.new(page_records.reject(&:placeholder_name?))
  end

  def shown_candidates(record)
    candidates.best(record, CANDIDATES_SHOWN)
  end

  def more_candidates(record)
    candidates.best(record).drop(CANDIDATES_SHOWN)
  end

  def nobody_plausible?(record)
    !candidates.anyone_plausible?(record)
  end

  # Whether Auto Reconcile would decide any record of this page: one with a single sure match, which it links, or one
  # nobody could be, which becomes a new person. A first page with neither suggests it has nothing left to do.
  def auto_reconcile_would_act?
    page_records.any? do |record|
      next false if record.placeholder_name?

      candidates.sure_match(record) || !candidates.anyone_plausible?(record)
    end
  end

  def candidate_name(record, person)
    person.display_full_name_as_match_for(record, current_user)
  end

  def candidate_age(person)
    person.current_age_conditionally_obscured(current_user)
  end
end
