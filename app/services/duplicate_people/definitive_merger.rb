module DuplicatePeople
  class DefinitiveMerger
    Outcome = Data.define(:pair_id, :action, :reason, :survivor, :target, :message)

    MIN_AGE_GAP = 2

    def self.perform(commit: false, limit: nil, &)
      new(commit: commit, limit: limit).perform(&)
    end

    def initialize(commit:, limit:)
      @commit = commit
      @limit = limit
      @merge_count = 0
      @people_in_run = Set.new
    end

    # Yields each Outcome as it happens, so a long run can report progress, and returns them all.
    def perform
      pairs.map do |pair|
        outcome = outcome_for(pair)
        yield outcome if block_given?
        outcome
      end
    end

    private

    attr_reader :commit, :limit, :people_in_run
    attr_accessor :merge_count

    def pairs
      DuplicatePersonPair.pending.definitive.ordered.to_a
    end

    def people_by_id
      @people_by_id ||= Person.where(id: pairs.flat_map { |pair| [pair.person_a_id, pair.person_b_id] })
                              .with_age_and_effort_count
                              .index_by(&:id)
    end

    def outcome_for(pair)
      survivor, target = survivor_and_target(people_by_id[pair.person_a_id], people_by_id[pair.person_b_id])
      reason = skip_reason(survivor, target)
      return Outcome.new(pair.id, "skipped", reason, survivor, target, nil) if reason

      people_in_run.merge([survivor.id, target.id])
      self.merge_count += 1
      return Outcome.new(pair.id, "would_merge", nil, survivor, target, nil) unless commit

      merge(pair, survivor, target)
    end

    # The claimed person survives, then the one with more efforts, then the lower id.
    def survivor_and_target(person_a, person_b)
      [person_a, person_b].sort_by { |person| [person.user_id ? 0 : 1, -person.effort_count, person.id] }
    end

    # Each person is merged at most once a run. A person in a second pair is picked up after the next scan.
    def skip_reason(survivor, target)
      if survivor.user_id && target.user_id then "both_claimed"
      elsif emails_differ?(survivor, target) then "different_emails"
      elsif ages_far_apart?(survivor, target) then "age_gap"
      elsif people_in_run.intersect?([survivor.id, target.id]) then "already_in_this_run"
      elsif limit && merge_count >= limit then "limit_reached"
      end
    end

    def emails_differ?(survivor, target)
      survivor.email.present? && target.email.present? &&
        survivor.email.strip.casecmp?(target.email.strip) == false
    end

    def ages_far_apart?(survivor, target)
      ages = [survivor.current_age_non_obscured, target.current_age_non_obscured]
      ages.none?(&:nil?) && (ages.first - ages.last).abs >= MIN_AGE_GAP
    end

    def merge(pair, survivor, target)
      response = Interactors::MergePeople.perform!(Person.find(survivor.id), Person.find(target.id))
      action = response.successful? ? "merged" : "failed"
      Outcome.new(pair.id, action, nil, survivor, target, response.message_with_error_report)
    end
  end
end
