module OstMcp
  module Serializers
    # One historical fact about a person, without its comments, which can hold an
    # old email address or an emergency contact, or its contact details.
    module HistoricalFactSerializer
      # @param fact [HistoricalFact] loaded with its organization
      # @return [Hash]
      def self.call(fact)
        {
          organization_name: fact.organization.name,
          kind: fact.kind,
          year: fact.year,
          quantity: fact.quantity,
        }
      end
    end
  end
end
