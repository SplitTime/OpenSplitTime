module Interactors
  class MergePeople
    include Interactors::Errors

    PERSONAL_ATTRIBUTES = [:first_name, :last_name, :gender, :birthdate, :email, :phone, :photo].freeze
    UNIQUE_FACT_KINDS = (HistoricalFact::UNIQUE_PER_PERSON_KINDS + HistoricalFact::UNIQUE_PER_PERSON_YEAR_KINDS).freeze

    # @param survivor [Person]
    # @param target [Person] merged into survivor and deleted
    # @param user [User, nil] who is merging, recorded on any duplicate pair between the two; nil in a rake task
    def self.perform!(survivor, target, user: nil)
      new(survivor, target, user).perform!
    end

    def initialize(survivor, target, user)
      @survivor = survivor
      @target = target
      @user = user
      @errors = []
    end

    def perform!
      if claimed_by_different_users?
        errors << people_claimed_by_different_users_error(survivor, target)
      else
        Interactors::PullAttributes.perform(target, survivor, PERSONAL_ATTRIBUTES)
        Interactors::PullGeoAttributes.perform(target, survivor)
        Interactors::RefreshContactAttributes.perform(target, survivor)
        survivor.user_id ||= target.user_id
        save_changes
      end
      Interactors::Response.new(errors, response_message, { survivor: survivor })
    end

    private

    attr_reader :survivor, :target, :user, :errors

    def claimed_by_different_users?
      survivor.user_id.present? && target.user_id.present?
    end

    def save_changes
      ActiveRecord::Base.transaction do
        # Before anything moves, so the pair's evidence is recorded as the reviewer saw it. Deleting the target
        # then deletes the pair row, and its PaperTrail versions keep the decision.
        DuplicatePersonPair.between(survivor, target)&.merge!(user)
        # people.user_id is unique, so the target must let go of its claim before the survivor takes it.
        target.update_columns(user_id: nil) if target.user_id.present?
        if survivor.save
          move_efforts
          move_historical_facts
          target.lottery_entrants.update_all(person_id: survivor.id)
          move_slug_history
          errors << resource_error_object(target) if errors.empty? && !target.destroy
          adopt_simpler_slug if errors.empty?
        else
          errors << resource_error_object(survivor)
        end
        raise ActiveRecord::Rollback if errors.present?
      end
      survivor.efforts.reset
    end

    def move_efforts
      target.efforts.each do |effort|
        errors << resource_error_object(effort) unless effort.update(person: survivor)
      end
    end

    # The target's URLs keep working by redirecting to the survivor. Its current slug is recorded too, since
    # records older than slug history have no history row for it. Skipped for an obscured survivor, so a slug
    # revealing the full name never resolves to that person.
    def move_slug_history
      return if survivor.obscure_name?

      target.slugs.update_all(sluggable_id: survivor.id)
      survivor.slugs.find_or_create_by!(slug: target.slug)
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
      duplicate_target_facts.each(&:destroy!)
      target.historical_facts.update_all(person_id: survivor.id)
    end

    def duplicate_target_facts
      survivor_keys = survivor.historical_facts.where(kind: UNIQUE_FACT_KINDS).to_set { |fact| uniqueness_key(fact) }
      target.historical_facts.where(kind: UNIQUE_FACT_KINDS).select { |fact| uniqueness_key(fact).in?(survivor_keys) }
    end

    def uniqueness_key(fact)
      year = fact.kind.in?(HistoricalFact::UNIQUE_PER_PERSON_YEAR_KINDS) ? fact.year : nil
      [fact.organization_id, fact.kind, year]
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
