module DuplicatePeople
  class Evidence
    # Compares two people's emails, and says whether each person's emails contain their own surname, the other's,
    # or a surname belonging to neither, which can show a name change.
    class EmailComparison < ContactComparison
      RELATIONS = %w[same same_after_normalizing same_local_part one_or_two_edits different].freeze
      SAME_RELATIONS = %w[same same_after_normalizing].freeze
      MIN_LOCAL_PART_LENGTH = 4
      MIN_ADDRESS_LENGTH_FOR_EDITS = 8
      MIN_SURNAME_LENGTH = 3
      MIN_UNRELATED_SURNAME_LENGTH = 4

      # Letter runs from an email that might be a surname other than the person's own: each run with the person's
      # names taken out, and with one leading or trailing letter (an initial) also dropped.
      #
      # @param email [String] as Values.email gives it
      # @param history [ContactHistory] the person who gave it
      # @return [Array<String>]
      def self.surname_candidates(email, history)
        names = [history.first_name, history.last_name].select { |name| name.length >= MIN_SURNAME_LENGTH }
                                                       .sort_by { |name| -name.length }

        Values.letter_runs(email).flat_map do |run|
          rest = names.reduce(run) { |remaining, name| remaining.gsub(name, "") }
          [rest, rest[1..], rest[0...-1]].compact.select do |candidate|
            candidate.length >= MIN_UNRELATED_SURNAME_LENGTH
          end
        end.uniq
      end

      # @param email_a [String] as Values.email gives it
      # @param email_b [String]
      # @return [String] one of RELATIONS
      def self.relation(email_a, email_b)
        return "same" if email_a == email_b

        local_a, domain_a = Values.canonical_email(email_a)
        local_b, domain_b = Values.canonical_email(email_b)
        return "same_after_normalizing" if local_a == local_b && domain_a == domain_b
        return "same_local_part" if local_a == local_b && local_a.length >= MIN_LOCAL_PART_LENGTH

        address_a = "#{local_a}@#{domain_a}"
        address_b = "#{local_b}@#{domain_b}"
        if [address_a.length, address_b.length].min >= MIN_ADDRESS_LENGTH_FOR_EDITS &&
           EditDistance.distance(address_a, address_b) <= 2
          return "one_or_two_edits"
        end

        "different"
      end

      private

      def side(history, other, _matched_value)
        runs = usable(history).flat_map { |value| Values.letter_runs(value.key) }
        unrelated = usable(history).flat_map { |value| self.class.surname_candidates(value.key, history) }
        names = [history.first_name, history.last_name, other.first_name, other.last_name]

        super.merge(
          contains_own_surname: contains?(runs, history.last_name),
          contains_other_surname: other.last_name != history.last_name && contains?(runs, other.last_name),
          contains_unrelated_surname: unrelated.any? { |name| names.exclude?(name) && index.surname?(name) },
        )
      end

      # Whether a run of letters is the name, or starts or ends with it, so "josmith" contains "smith" but
      # "blacksmithing" does not.
      def contains?(runs, name)
        name.length >= MIN_SURNAME_LENGTH && runs.any? { |run| run.start_with?(name) || run.end_with?(name) }
      end

      def values(history)
        history.emails
      end

      def placeholder?(email)
        Values.placeholder_email?(email)
      end

      def count(email)
        index.email_count(email)
      end
    end
  end
end
