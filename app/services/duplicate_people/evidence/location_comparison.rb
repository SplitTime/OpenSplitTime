module DuplicatePeople
  class Evidence
    # Compares the places two people have given, on every record, by the closest pair: same city, same state, same
    # country or different. A record may give only a state or a country, and two places are compared only as far as
    # both go, so a pair with no comparable places has no relation.
    class LocationComparison
      RELATIONS = %w[same_city same_state same_country different].freeze

      Match = Data.define(:relation, :value_a, :value_b)

      # @param place_a [Array(String, String, String)] as Values.place gives it
      # @param place_b [Array(String, String, String)]
      # @return [String, nil]
      def self.relation(place_a, place_b)
        country_a, state_a, city_a = place_a
        country_b, state_b, city_b = place_b
        same_country = country_a && country_b && country_a == country_b
        return "different" if country_a && country_b && !same_country

        if state_a && state_b
          return same_country ? "same_country" : "different" if state_a != state_b
          return "same_city" if city_a && city_a == city_b

          return "same_state"
        end

        "same_country" if same_country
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
          last_used: match && { person_a: match.value_a.last_used, person_b: match.value_b.last_used },
          person_a: side(history_a, match&.value_a),
          person_b: side(history_b, match&.value_b),
        }
      end

      private

      attr_reader :history_a, :history_b

      def closest_match
        matches = history_a.places.product(history_b.places).filter_map do |value_a, value_b|
          relation = self.class.relation(value_a.key, value_b.key)
          Match.new(relation, value_a, value_b) if relation
        end

        matches.min_by do |match|
          [RELATIONS.index(match.relation), -([match.value_a.last_used, match.value_b.last_used].compact.max&.jd || 0)]
        end
      end

      def side(history, matched_value)
        { value_count: history.places.size, matched: matched_value&.provenance }
      end
    end
  end
end
