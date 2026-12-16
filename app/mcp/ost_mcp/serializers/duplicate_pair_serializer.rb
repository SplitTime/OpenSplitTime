module OstMcp
  module Serializers
    # A duplicate person pair: its tier, both people, and the evidence on whether they are one runner.
    module DuplicatePairSerializer
      NOT_PAIRED = "not_paired".freeze

      # @param pair [DuplicatePersonPair, nil] nil for two people the scan never paired
      # @param person_a [Hash] person_a, already serialized
      # @param person_b [Hash] person_b, already serialized
      # @param evidence [Hash] from DuplicatePeople::Evidence, in full or as its summary
      # @return [Hash]
      def self.call(pair, person_a:, person_b:, evidence:)
        {
          id: pair&.id,
          tier: pair&.tier,
          status: pair&.status || NOT_PAIRED,
          person_a: person_a,
          person_b: person_b,
          evidence: evidence,
        }
      end
    end
  end
end
