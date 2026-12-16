module DuplicatePeople
  class Evidence
    # Compares the genders two people have given on every record: whether they share one, and whether each person's
    # own records agree, since a record that disagrees may hold someone else's efforts or a data entry slip.
    class GenderComparison
      # @param history_a [ContactHistory]
      # @param history_b [ContactHistory]
      def initialize(history_a, history_b)
        @history_a = history_a
        @history_b = history_b
      end

      # @return [Hash]
      def to_h
        genders_a = history_a.genders.map(&:key)
        genders_b = history_b.genders.map(&:key)
        relation = if genders_a.empty? || genders_b.empty? then nil
                   elsif genders_a.intersect?(genders_b) then "same"
                   else "different"
                   end

        {
          relation: relation,
          person_a: { consistent: genders_a.size <= 1 },
          person_b: { consistent: genders_b.size <= 1 },
        }
      end

      private

      attr_reader :history_a, :history_b
    end
  end
end
