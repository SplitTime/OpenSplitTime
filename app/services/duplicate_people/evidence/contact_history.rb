module DuplicatePeople
  class Evidence
    # Everything a person has given OpenSplitTime about themselves: the email, phone, birthdate, surname, place and
    # gender on their person record and on each effort, lottery entry and historical fact linked to them, each with
    # the date of the activity it came from, the email and phone of the user account that claimed them, and their age
    # at each effort.
    # Activity dates are those Interactors::RefreshContactAttributes uses: an effort's event start, a lottery's date,
    # or the end of a historical fact's year.
    class ContactHistory
      # What every kind of record says about the person; a user account gives only its email and phone.
      FIELDS = %i[email phone birthdate last_name gender city state_code country_code].freeze
      Record = Data.define(:source, *FIELDS, :date)
      # One distinct value a person has given, with where they gave it, on how many records, and the latest activity
      # it came from. latest is the record of that activity (or the person record, when no use is dated), which holds
      # the value as given rather than as compared: never disclose it.
      Value = Data.define(:key, :sources, :uses, :last_used, :latest) do
        def on_person_record?
          sources.include?(:person)
        end

        # Where the value appears and on how many records, which never discloses the value itself.
        def provenance
          { sources: sources.map(&:to_s), uses: uses }
        end
      end

      attr_reader :person, :effort_ages

      # @param people [Enumerable<Person>]
      # @return [Hash{Integer => ContactHistory}] by person id
      def self.load(people)
        ids = people.map(&:id)
        records = Hash.new { |hash, id| hash[id] = [] }
        effort_ages = Hash.new { |hash, id| hash[id] = [] }

        ::Effort.joins(event: :event_group).where(person_id: ids)
                .pluck(:person_id, *FIELDS, :age, "events.scheduled_start_time", "event_groups.home_time_zone")
                .each do |person_id, *values, age, start_time, time_zone|
          date = (time_zone.present? ? start_time.in_time_zone(time_zone) : start_time).to_date
          records[person_id] << Record.new(source: :effort, **FIELDS.zip(values).to_h, date:)
          effort_ages[person_id] << [date, age] if age
        end

        ::LotteryEntrant.joins(division: :lottery).where(person_id: ids)
                        .pluck(:person_id, *FIELDS, "lotteries.scheduled_start_date")
                        .each do |person_id, *values, date|
          records[person_id] << Record.new(source: :lottery_entrant, **FIELDS.zip(values).to_h, date:)
        end

        ::HistoricalFact.where(person_id: ids).pluck(:person_id, *FIELDS, :year).each do |person_id, *values, year|
          date = Date.new(year).end_of_year if year
          records[person_id] << Record.new(source: :historical_fact, **FIELDS.zip(values).to_h, date:)
        end

        # The account that claimed the person: its sign-in email has been confirmed, so it is the surest contact.
        person_ids_by_user = people.select(&:user_id).to_h { |person| [person.user_id, person.id] }
        ::User.where(id: person_ids_by_user.keys).pluck(:id, :email, :phone).each do |user_id, email, phone|
          fields = FIELDS.index_with(nil).merge(email:, phone:)
          records[person_ids_by_user.fetch(user_id)] << Record.new(source: :user, **fields, date: nil)
        end

        people.to_h { |person| [person.id, new(person, records[person.id], effort_ages[person.id])] }
      end

      # @param person [Person]
      # @param linked_records [Array<Record>] from the person's efforts, lottery entries and historical facts
      # @param effort_ages [Array<Array(Date, Integer)>] each effort's event date and the person's age then
      def initialize(person, linked_records, effort_ages)
        @person = person
        @records = [person_record(person), *linked_records]
        @effort_ages = effort_ages
      end

      # @return [Array<Value>] keyed by the email as Values.email gives it
      def emails
        @emails ||= distinct { |record| Values.email(record.email) }
      end

      # @return [Array<Value>] keyed by the last ten digits, or all the digits when there are fewer
      def phones
        @phones ||= distinct do |record|
          digits = Values.phone_digits(record.phone)
          digits && (Values.phone(digits) || digits)
        end
      end

      # @return [Array<Value>] keyed by the date
      def birthdates
        @birthdates ||= distinct(&:birthdate)
      end

      # @return [Array<Value>] keyed by the surname as Values.name gives it
      def surnames
        @surnames ||= distinct { |record| Values.name(record.last_name).presence }
      end

      # @return [Array<Value>] keyed by Values.place: [country, state, city], any of which may be nil
      def places
        @places ||= distinct { |record| Values.place(record.country_code, record.state_code, record.city) }
      end

      # @return [Array<Value>] keyed by the gender's name
      def genders
        @genders ||= distinct(&:gender)
      end

      # @return [Value, nil] the value the person record holds
      def person_record_value(values)
        values.find(&:on_person_record?)
      end

      def event_dates
        @event_dates ||= records.select { |record| record.source == :effort }.map(&:date)
      end

      # @return [Date, nil] the date of the person's latest effort, lottery entry or historical fact
      def latest_activity
        @latest_activity ||= records.filter_map(&:date).max
      end

      def first_name
        @first_name ||= Values.name(person.first_name)
      end

      def last_name
        @last_name ||= Values.name(person.last_name)
      end

      private

      attr_reader :records

      def person_record(person)
        Record.new(source: :person, **FIELDS.index_with { |field| person.public_send(field) }, date: nil)
      end

      def distinct(&)
        records.group_by(&).except(nil).map do |key, group|
          latest = group.select(&:date).max_by(&:date) ||
                   group.find { |record| record.source == :person } || group.first
          Value.new(key: key, sources: group.map(&:source).uniq, uses: group.size, last_used: latest.date, latest:)
        end
      end
    end
  end
end
