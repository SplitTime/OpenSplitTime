module Lotteries
  class SyncCalculations
    class SetupError < ArgumentError; end

    Result = Data.define(:entrants_count, :tickets_count, :added_count, :removed_count)

    def self.perform!(lottery)
      new(lottery).perform!
    end

    # @return [String, nil]
    def self.setup_error(lottery)
      new(lottery)
      nil
    rescue SetupError => e
      e.message
    end

    def initialize(lottery)
      @lottery = lottery
      @added_count = 0
      @removed_count = 0

      validate_setup
    end

    # @return [Result]
    def perform!
      ActiveRecord::Base.transaction do
        upsert_lottery_entrants
        delete_obsolete_entrants
      end

      Result.new(
        entrants_count: entrants.count,
        tickets_count: entrants.sum(:number_of_tickets),
        added_count: added_count,
        removed_count: removed_count,
      )
    end

    private

    attr_reader :lottery
    attr_accessor :added_count, :removed_count

    delegate :calculation_class, :divisions, :entrants, :organization, to: :lottery, private: true

    def upsert_lottery_entrants
      lottery_calculation.find_each do |calc|
        person = calc.person
        application = indexed_applications[[calc.person_id, calc.external_id]]
        name_source = person.obscure_name? ? given_name_source(calc.person_id, application) : person
        location_source = application&.country_code.present? ? application : person
        entrant = entrants.find_or_initialize_by(person_id: calc.person_id)

        entrant.assign_attributes(
          division: indexed_divisions[calc.division],
          first_name: name_source.first_name,
          last_name: name_source.last_name,
          gender: person.gender,
          number_of_tickets: calc.ticket_count,
          birthdate: private_detail(:birthdate, calc.person_id, application),
          city: location_source.city,
          state_code: location_source.state_code,
          country_code: location_source.country_code,
          external_id: calc.external_id,
          email: private_detail(:email, calc.person_id, application),
          phone: private_detail(:phone, calc.person_id, application),
        )

        self.added_count += 1 if entrant.new_record?
        entrant.save!
      end
    end

    # Uses only what the organization itself was given. The person record holds details given to other organizations,
    # and an organization can link its facts to any person, so taking them from there would disclose them.
    def private_detail(attribute, person_id, application)
      given_facts(person_id, application).lazy.filter_map { |fact| fact[attribute].presence }.first
    end

    # A person who hides their name goes by the name the organization itself was given, for the same reason.
    def given_name_source(person_id, application)
      given_facts(person_id, application).first
    end

    # @return [Array<HistoricalFact>] what the organization was given about a person, the application first
    def given_facts(person_id, application)
      [application, *organization_facts.fetch(person_id, [])].compact
    end

    # @return [Hash<Integer, Array<HistoricalFact>>] each person's facts, the most recent first
    def organization_facts
      @organization_facts ||=
        organization.historical_facts
                    .where(person_id: calculation_person_ids)
                    .order(Arel.sql("year desc nulls last"), id: :desc)
                    .group_by(&:person_id)
    end

    # @return [Hash<Array(Integer, String), HistoricalFact>]
    def indexed_applications
      @indexed_applications ||=
        organization.historical_facts
                    .lottery_application
                    .where(external_id: lottery_calculation.where.not(external_id: nil).select(:external_id))
                    .order(:year, :id)
                    .index_by { |fact| [fact.person_id, fact.external_id] }
    end

    def delete_obsolete_entrants
      obsolete_person_ids = lottery_person_ids - calculation_person_ids

      entrants.where(person_id: obsolete_person_ids).find_each do |entrant|
        entrant.destroy!
        self.removed_count += 1
      end
    end

    # @return [Hash<String, LotteryDivision>]
    def indexed_divisions
      @indexed_divisions ||= divisions.index_by(&:name)
    end

    # @return [Array<String>]
    def calculated_division_names
      @calculated_division_names ||= lottery_calculation.group(:division).pluck(:division)
    end

    # @return [ActiveRecord::Relation]
    def lottery_calculation
      @lottery_calculation ||= lotteries_calculation_class.where(organization: organization).includes(:person)
    end

    # @return [Class, nil]
    def lotteries_calculation_class
      "Lotteries::Calculations::#{calculation_class}".safe_constantize
    end

    # @return [Array<Integer>]
    def calculation_person_ids
      @calculation_person_ids ||= lottery_calculation.pluck(:person_id)
    end

    # @return [Array<Integer>]
    def lottery_person_ids
      @lottery_person_ids ||= entrants.pluck(:person_id)
    end

    def validate_setup
      raise SetupError, "Lottery does not have a calculation class" unless calculation_class
      if lotteries_calculation_class.blank?
        raise SetupError, "Calculation class does not exist: Lotteries::Calculations::#{calculation_class}"
      end

      missing_names = calculated_division_names - indexed_divisions.keys
      raise SetupError, missing_divisions_message(missing_names) if missing_names.present?

      return unless lottery_calculation.where(person_id: nil).any?

      raise SetupError, "Some historical facts underlying the lottery calculation are not reconciled."
    end

    def missing_divisions_message(missing_names)
      existing_names = indexed_divisions.keys.sort
      existing = existing_names.present? ? existing_names.to_sentence : "none"

      "Calculated division names were not all found in the lottery. " \
        "The calculation expects #{missing_names.sort.to_sentence}; the lottery's divisions are #{existing}."
    end
  end
end
