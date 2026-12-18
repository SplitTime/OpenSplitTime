module Interactors
  class MergePeople
    include Interactors::Errors

    # @param survivor [Person]
    # @param target [Person] merged into survivor and deleted
    # @param user [User, nil] who is merging, recorded on any duplicate pair between the two; nil in a rake task
    # @param plan [DuplicatePeople::MergePlan, nil] the plan a preview showed, to merge exactly as previewed
    def self.perform!(survivor, target, user: nil, plan: nil)
      new(survivor, target, user, plan).perform!
    end

    def initialize(survivor, target, user, plan)
      @survivor = survivor
      @target = target
      @user = user
      @plan = plan || DuplicatePeople::MergePlan.new(survivor, target)
      @errors = []
    end

    def perform!
      if plan.both_claimed?
        errors << people_claimed_by_different_users_error(survivor, target)
      elsif plan.errors.any?
        errors << merge_refused_error(survivor, target, plan.errors)
      else
        plan.apply!
        survivor.user_id ||= target.user_id
        save_changes
      end
      Interactors::Response.new(errors, response_message, { survivor: survivor })
    end

    private

    attr_reader :survivor, :target, :user, :plan, :errors

    def save_changes
      ActiveRecord::Base.transaction do
        # Before anything moves, so the pair's evidence is recorded as the reviewer saw it. Deleting the target
        # then deletes the pair row, and its PaperTrail versions keep the decision.
        DuplicatePersonPair.between(survivor, target)&.merge!(user)
        # people.user_id is unique, so the target must let go of its claim before the survivor takes it.
        target.update_columns(user_id: nil) if target.user_id.present?
        # A new name or location gives the survivor a new slug when it saves.
        survivor_slug = survivor.slug
        if survivor.save
          move_records(target.efforts.reload)
          move_historical_facts
          move_records(target.lottery_entrants.reload)
          move_slug_history(survivor_slug)
          errors << resource_error_object(target) if errors.empty? && !target.destroy
          adopt_simpler_slug if errors.empty?
        else
          errors << resource_error_object(survivor)
        end
        raise ActiveRecord::Rollback if errors.present?
      end
      survivor.efforts.reset
    end

    # The target's URLs keep working by redirecting to the survivor, and so do the survivor's own old URLs. Both
    # current slugs are recorded, since records older than slug history have no history row for theirs. Skipped
    # for an obscured survivor, so a slug revealing the full name never resolves to that person.
    def move_slug_history(survivor_slug)
      return if survivor.obscure_name?

      target.slugs.update_all(sluggable_id: survivor.id)
      [target.slug, survivor_slug].compact.each { |slug| survivor.slugs.find_or_create_by!(slug: slug) }
    end

    # When the target's slug was shorter (say "jane-doe" against "jane-doe-co-us"), the target is gone now,
    # so regenerating gives the survivor the simplest slug its name allows. Its old slug stays in history,
    # recorded by friendly_id when the survivor was saved above.
    def adopt_simpler_slug
      return unless target.slug.length < survivor.slug.length

      survivor.slug = nil
      errors << resource_error_object(survivor) unless survivor.save
    end

    def move_historical_facts
      plan.duplicate_facts.each(&:destroy!)
      move_records(target.historical_facts.reload)
    end

    # One at a time, so PaperTrail records each move. Validation is skipped because changing the person can't make
    # a record invalid, and an old import's stray detail shouldn't stop the merge: whether two people may be merged
    # at all, such as efforts in the same event, is MergePlan's to say.
    def move_records(records)
      records.each do |record|
        record.person = survivor
        errors << resource_error_object(record) unless record.save(validate: false)
      end
    end

    def response_message
      if errors.present?
        "#{target.full_name} could not be merged into #{survivor.full_name}"
      else
        "#{target.full_name} was merged into #{survivor.full_name}"
      end
    end
  end
end
