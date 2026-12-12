module Interactors
  class MergePeople
    include Interactors::Errors

    PERSONAL_ATTRIBUTES = [:first_name, :last_name, :gender, :birthdate, :email, :phone, :photo].freeze
    UNIQUE_FACT_KINDS = (HistoricalFact::UNIQUE_PER_PERSON_KINDS + HistoricalFact::UNIQUE_PER_PERSON_YEAR_KINDS).freeze

    def self.perform!(survivor, target)
      new(survivor, target).perform!
    end

    def initialize(survivor, target)
      @survivor = survivor
      @target = target
      @errors = []
    end

    def perform!
      if claimed_by_different_users?
        errors << people_claimed_by_different_users_error(survivor, target)
      else
        Interactors::PullAttributes.perform(target, survivor, PERSONAL_ATTRIBUTES)
        Interactors::PullGeoAttributes.perform(target, survivor)
        survivor.user_id ||= target.user_id
        save_changes
      end
      Interactors::Response.new(errors, response_message, { survivor: survivor })
    end

    private

    attr_reader :survivor, :target, :errors

    def claimed_by_different_users?
      survivor.user_id.present? && target.user_id.present?
    end

    def save_changes
      ActiveRecord::Base.transaction do
        # people.user_id is unique, so the target must let go of its claim before the survivor takes it.
        target.update_columns(user_id: nil) if target.user_id.present?
        if survivor.save
          move_efforts
          move_historical_facts
          target.lottery_entrants.update_all(person_id: survivor.id)
          errors << resource_error_object(target) if errors.empty? && !target.destroy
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
