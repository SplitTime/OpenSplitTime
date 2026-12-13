module Lotteries
  class SyncCalculations
    def self.perform!(lottery)
      new(lottery).perform!
    end

    def initialize(lottery)
      @lottery = lottery
      @errors = []

      validate_setup
    end

    def perform!
      upsert_lottery_entrants
      delete_obsolete_entrants
    end

    private

    attr_reader :errors, :lottery

    delegate :calculation_class, :divisions, :entrants, :organization, to: :lottery, private: true

    def upsert_lottery_entrants
      lottery_calculation.find_each do |calc|
        person = calc.person
        application = indexed_applications[[calc.person_id, calc.external_id]]
        location_source = application&.country_code.present? ? application : person
        entrant = entrants.find_or_initialize_by(person_id: calc.person_id)

        entrant.assign_attributes(
          division: indexed_divisions[calc.division],
          first_name: person.first_name,
          last_name: person.last_name,
          gender: person.gender,
          number_of_tickets: calc.ticket_count,
          birthdate: application&.birthdate.presence || person.birthdate,
          city: location_source.city,
          state_code: location_source.state_code,
          country_code: location_source.country_code,
          external_id: calc.external_id,
          email: application&.email.presence || person.email,
          phone: application&.phone.presence || person.phone,
        )

        entrant.save!
      end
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

      entrants.where(person_id: obsolete_person_ids).find_each(&:destroy)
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
      raise ArgumentError, "Lottery does not have a calculation class" unless calculation_class
      if lotteries_calculation_class.blank?
        raise ArgumentError,
              "Calculation class does not exist: Lotteries::Calculations::#{calculation_class}"
      end

      non_existent_names = (calculated_division_names - indexed_divisions.keys)

      if non_existent_names.present?
        raise ArgumentError, "Calculated division names were not all found in the lottery: #{non_existent_names}"
      end

      return unless lottery_calculation.where(person_id: nil).any?

      raise ArgumentError, "Some historical facts underlying the lottery calculation are not reconciled."
    end
  end
end
