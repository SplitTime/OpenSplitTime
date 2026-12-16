module DuplicatePeople
  class Evidence
    # Compares when two people could have been born, judging from their ages at their efforts and any birthdates
    # they gave. Each effort bounds a birth date to a year-long window; a person's windows should all overlap.
    class AgeComparison
      Window = Data.define(:from, :to, :consistent) do
        def days
          (to - from).to_i + 1
        end
      end

      # @param history_a [ContactHistory]
      # @param history_b [ContactHistory]
      def initialize(history_a, history_b)
        @window_a = window(history_a)
        @window_b = window(history_b)
      end

      # @return [Hash]
      def to_h
        {
          windows_overlap: window_a && window_b && overlap?,
          days_apart: window_a && window_b && days_apart,
          person_a: side(window_a),
          person_b: side(window_b),
        }
      end

      private

      attr_reader :window_a, :window_b

      def overlap?
        window_a.from <= window_b.to && window_b.from <= window_a.to
      end

      def days_apart
        overlap? ? 0 : [(window_b.from - window_a.to).to_i, (window_a.from - window_b.to).to_i].max
      end

      def side(window)
        { consistent: window&.consistent, window_days: window&.days }
      end

      # The dates the person could have been born on to be every age they gave. When the ages contradict each
      # other, the span from the earliest to the latest possible birth date.
      def window(history)
        bounds = history.effort_ages.map { |date, age| [date.prev_year(age + 1) + 1, date.prev_year(age)] } +
                 BirthdateComparison.usable(history).map { |value| [value.key, value.key] }
        return if bounds.empty?

        from = bounds.map(&:first).max
        to = bounds.map(&:last).min
        return Window.new(from:, to:, consistent: true) if from <= to

        Window.new(from: bounds.map(&:first).min, to: bounds.map(&:last).max, consistent: false)
      end
    end
  end
end
