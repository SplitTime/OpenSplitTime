module DuplicatePeople
  class Evidence
    # Compares the birthdates two people have given, across their whole histories, so a birthdate on an effort or a
    # lottery entry counts when the person record has none. Filler dates are left out of the comparison.
    class BirthdateComparison
      RELATIONS = %w[
        same day_month_swapped digits_transposed one_digit_off same_month_and_day same_year different
      ].freeze
      NEAR_MISS_RELATIONS = %w[same day_month_swapped digits_transposed one_digit_off].freeze

      Match = Data.define(:relation, :value_a, :value_b)

      # @param history [ContactHistory]
      # @return [Array<ContactHistory::Value>] the person's birthdates that don't look like filler
      def self.usable(history)
        history.birthdates.reject { |value| Values.placeholder_birthdate?(value.key, history.event_dates) }
      end

      def self.relation(date_a, date_b)
        return "same" if date_a == date_b
        if date_a.year == date_b.year && date_a.month == date_b.day && date_a.day == date_b.month
          return "day_month_swapped"
        end

        digits_a = date_a.strftime("%Y%m%d")
        digits_b = date_b.strftime("%Y%m%d")
        return "digits_transposed" if EditDistance.transposed?(digits_a, digits_b)
        return "one_digit_off" if EditDistance.one_character_off?(digits_a, digits_b)
        return "same_month_and_day" if date_a.month == date_b.month && date_a.day == date_b.day
        return "same_year" if date_a.year == date_b.year

        "different"
      end

      # @param history_a [ContactHistory]
      # @param history_b [ContactHistory]
      def initialize(history_a, history_b)
        @history_a = history_a
        @history_b = history_b
      end

      # @return [Hash]
      def to_h
        match = closest_match
        {
          relation: match&.relation,
          days_apart: match && (match.value_a.key - match.value_b.key).abs.to_i,
          person_a: side(history_a, match&.value_a),
          person_b: side(history_b, match&.value_b),
        }
      end

      private

      attr_reader :history_a, :history_b

      def closest_match
        self.class.usable(history_a).product(self.class.usable(history_b))
            .map { |value_a, value_b| Match.new(self.class.relation(value_a.key, value_b.key), value_a, value_b) }
            .min_by { |match| RELATIONS.index(match.relation) }
      end

      def side(history, matched_value)
        usable = self.class.usable(history)
        status = if usable.any? then "present"
                 elsif history.birthdates.any? then "placeholder"
                 else "missing"
                 end

        {
          status: status,
          source: matched_value && (matched_value.on_person_record? ? "person" : matched_value.sources.first.to_s),
          conflicting: usable.map(&:key).combination(2).any? do |date_a, date_b|
            NEAR_MISS_RELATIONS.exclude?(self.class.relation(date_a, date_b))
          end,
        }
      end
    end
  end
end
