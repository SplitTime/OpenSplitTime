module DuplicatePeople
  class Evidence
    # How far apart two strings are, by the typing mistakes that turn one into the other.
    module EditDistance
      module_function

      # @return [Integer] the optimal string alignment distance: insertions, deletions,
      #   substitutions and swaps of adjacent characters each count one
      def distance(first, second)
        rows = Array.new(first.length + 1) { Array.new(second.length + 1, 0) }
        (0..first.length).each { |i| rows[i][0] = i }
        (0..second.length).each { |j| rows[0][j] = j }

        (1..first.length).each do |i|
          (1..second.length).each do |j|
            cost = first[i - 1] == second[j - 1] ? 0 : 1
            rows[i][j] = [rows[i - 1][j] + 1, rows[i][j - 1] + 1, rows[i - 1][j - 1] + cost].min
            if i > 1 && j > 1 && first[i - 1] == second[j - 2] && first[i - 2] == second[j - 1]
              rows[i][j] = [rows[i][j], rows[i - 2][j - 2] + 1].min
            end
          end
        end

        rows[first.length][second.length]
      end

      # @return [Boolean] whether swapping one pair of adjacent characters turns one string into the other
      def transposed?(first, second)
        return false unless first.length == second.length

        differences = (0...first.length).reject { |i| first[i] == second[i] }
        differences.size == 2 && differences.last == differences.first + 1 &&
          first[differences.first] == second[differences.last] && first[differences.last] == second[differences.first]
      end

      # @return [Boolean] whether the strings differ in exactly one character, in the same place
      def one_character_off?(first, second)
        first.length == second.length && (0...first.length).one? { |i| first[i] != second[i] }
      end
    end
  end
end
