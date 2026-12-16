module DuplicatePeople
  class Evidence
    # Says whether each person gave the other person's surname, or a surname belonging to neither, on any of their
    # records: an effort entered under a maiden name is the usual way one runner ends up with two surnames.
    class SurnameComparison
      MIN_SURNAME_LENGTH = EmailComparison::MIN_SURNAME_LENGTH

      # @param history_a [ContactHistory]
      # @param history_b [ContactHistory]
      def initialize(history_a, history_b)
        @history_a = history_a
        @history_b = history_b
      end

      # @return [Hash]
      def to_h
        {
          person_a: side(history_a, history_b),
          person_b: side(history_b, history_a),
        }
      end

      private

      attr_reader :history_a, :history_b

      # A surname counts as a person's own, or the other's, when it is that name or starts or ends with it, so a
      # hyphenated "smithjones" is Smith's own.
      def side(history, other)
        not_own = history.surnames.reject { |value| contains?(value.key, history.last_name) }
        others, unrelated = not_own.partition { |value| contains?(value.key, other.last_name) }

        {
          other_surname: others.max_by(&:uses)&.provenance,
          unrelated_surname_count: unrelated.count,
        }
      end

      def contains?(surname, name)
        return surname == name if name.length < MIN_SURNAME_LENGTH

        surname.start_with?(name) || surname.end_with?(name)
      end
    end
  end
end
