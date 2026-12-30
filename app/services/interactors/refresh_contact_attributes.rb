module Interactors
  # Gives a person the email, phone and location of a record being linked to them (an effort, a historical fact,
  # or a person being merged in) when that record is the most recent thing known about them. Filling blanks is
  # left to PullAttributes and PullGeoAttributes; this only replaces values that are present but stale.
  #
  # Recency is the record's activity date: an effort's event start, or the end of a historical fact's year
  # (a fact's created_at is only its import time). A claimed person manages their own details and is never changed.
  class RefreshContactAttributes
    CONTACT_ATTRIBUTES = [:email, :phone].freeze

    # @param except [Array<Symbol>] contact attributes to leave as they are
    def self.perform(source, person, except: [])
      new(source, person, except: except).perform
    end

    def initialize(source, person, except: [])
      @source = source
      @person = person
      @except = except
    end

    def perform
      return unless refresh?

      (CONTACT_ATTRIBUTES - except).each do |attribute|
        person[attribute] = source[attribute] if source[attribute].present?
      end
      refresh_location if source.country_code.present?
    end

    private

    attr_reader :source, :person, :except

    def refresh?
      return false if person.user_id.present?
      return source.user_id.present? || newer_than_person?(strictly: true) if source.is_a?(Person)

      newer_than_person?(strictly: false)
    end

    # A merge keeps the survivor's details on a tie; a reconciled record wins a tie with the person's own activity.
    def newer_than_person?(strictly:)
      source_date = activity_date(source)
      return false if source_date.nil?

      person_date = latest_activity_date(person)
      return true if person_date.nil?

      strictly ? source_date > person_date : source_date >= person_date
    end

    def refresh_location
      person.assign_attributes(
        city: source.city,
        state_code: source.state_code,
        country_code: source.country_code,
        state_name: nil,
        country_name: nil,
      )
    end

    def activity_date(record)
      case record
      when Effort then record.event&.scheduled_start_time&.to_date
      when HistoricalFact then record.year && Date.new(record.year).end_of_year
      when Person then latest_activity_date(record)
      end
    end

    # The source is excluded in case it is already linked to the person.
    def latest_activity_date(record)
      return if record.new_record?

      efforts = record.efforts.where.not(id: source.is_a?(Effort) ? source.id : nil)
      facts = record.historical_facts.where.not(id: source.is_a?(HistoricalFact) ? source.id : nil)
      effort_date = efforts.joins(:event).maximum("events.scheduled_start_time")&.to_date
      fact_year = facts.maximum(:year)

      [effort_date, fact_year && Date.new(fact_year).end_of_year].compact.max
    end
  end
end
