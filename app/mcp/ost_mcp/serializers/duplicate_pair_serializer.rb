module OstMcp
  module Serializers
    # A duplicate person pair: its tier, both people, and whether their contact
    # details and birthdates agree.
    module DuplicatePairSerializer
      # @param pair [DuplicatePersonPair]
      # @param person_a [Hash] person_a, already serialized
      # @param person_b [Hash] person_b, already serialized
      # @param flags [DuplicatePersonPairMatchFlags::Flags]
      # @return [Hash]
      def self.call(pair, person_a:, person_b:, flags:)
        {
          id: pair.id,
          tier: pair.tier,
          status: pair.status,
          person_a: person_a,
          person_b: person_b,
          same_email: flags.same_email,
          same_phone: flags.same_phone,
          same_birthdate: flags.same_birthdate,
        }
      end
    end
  end
end
