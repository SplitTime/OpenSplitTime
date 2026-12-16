module DuplicatePeople
  class Evidence
    # Compares the emails or phones two people have given, across their whole contact histories. Values that look
    # like filler, or that more than DuplicatePersonPairQuery::MAX_PEOPLE_SHARING_CONTACT person records hold, as a
    # race director's contact entered for every entrant would be, are left out of the comparison.
    class ContactComparison
      Match = Data.define(:relation, :value_a, :value_b)

      # @param history_a [ContactHistory]
      # @param history_b [ContactHistory]
      # @param index [PeopleIndex]
      def initialize(history_a, history_b, index)
        @history_a = history_a
        @history_b = history_b
        @index = index
      end

      # @return [Hash]
      def to_h
        match = closest_match
        {
          relation: match&.relation,
          last_used: match && { person_a: match.value_a.last_used, person_b: match.value_b.last_used },
          others_sharing: match&.relation == "same" ? others_sharing(match.value_a.key) : nil,
          person_a: side(history_a, history_b, match&.value_a),
          person_b: side(history_b, history_a, match&.value_b),
        }
      end

      # @return [Array<ContactHistory::Value>] the person's values that are neither filler nor shared by many people
      def usable(history)
        values(history).select { |value| status(value) == :present }
      end

      private

      attr_reader :history_a, :history_b, :index

      def side(history, _other, matched_value)
        values = values(history)
        statuses = values.map { |value| status(value) }
        status = %i[present shared placeholder].find { |candidate| statuses.include?(candidate) } || :missing
        shared = values.select { |value| status(value) == :shared }

        {
          status: status.to_s,
          shared_with: status == :shared ? shared.map { |value| others_holding(value) }.min : nil,
          person_record: person_record_currency(history),
          value_count: usable(history).size,
          matched: matched_value&.provenance,
        }
      end

      # Whether the person record holds the value the person gave for their latest activity.
      def person_record_currency(history)
        record_value = history.person_record_value(values(history))
        return "unknown" unless record_value && status(record_value) == :present

        latest = usable(history).select(&:last_used).max_by { |value| [value.last_used, value == record_value ? 1 : 0] }
        return "unknown" unless latest

        relation(record_value.key, latest.key).in?(self.class::SAME_RELATIONS) ? "current" : "stale"
      end

      def closest_match
        relations = self.class::RELATIONS
        usable(history_a).product(usable(history_b))
                         .map { |value_a, value_b| Match.new(relation(value_a.key, value_b.key), value_a, value_b) }
                         .min_by do |match|
          [relations.index(match.relation), -([match.value_a.last_used, match.value_b.last_used].compact.max&.jd || 0)]
        end
      end

      def status(value)
        return :placeholder if placeholder?(value.key)
        return :shared if count(value.key) > ::DuplicatePersonPairQuery::MAX_PEOPLE_SHARING_CONTACT

        :present
      end

      def others_holding(value)
        count(value.key) - (value.on_person_record? ? 1 : 0)
      end

      def others_sharing(key)
        holders = [history_a, history_b].count { |history| history.person_record_value(values(history))&.key == key }
        count(key) - holders
      end
    end
  end
end
