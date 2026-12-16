module OstMcp
  module Tools
    # The pending pairs on the duplicate people review page, in its order.
    class ListDuplicatePairs < Tool
      DEFAULT_LIMIT = 25
      MAX_LIMIT = 100

      tool_name "list_duplicate_pairs"
      title "List duplicate pairs"
      description <<~DESC.squish
        Lists pairs of person records that the nightly scan flagged as possibly the same runner and that no one has
        reviewed yet, ordered by tier (definitive, then strong, then possible) and then by the people's ids. Each pair
        gives its id, its tier, a summary of each person (name, gender, age, location, how many efforts, historical
        facts and lottery entries, and whether a user has claimed the record), and a summary of the evidence: for email,
        phone and birthdate, the closest relation between the two people's values (such as same, a typo or
        transposition, or different; null when they can't be compared) and whether each person has a usable value
        (present, missing, shared by many people, or placeholder filler), and whether the birth dates their race ages
        allow overlap, with how many days apart they are if not. Also gives how many pairs are pending in each tier.
        Use get_duplicate_pair for the full evidence and both people's race histories.
      DESC
      input_schema(
        properties: {
          tier: {
            type: "string", enum: ::DuplicatePersonPair.tiers.keys,
            description: "Only pairs in this tier. Default all tiers."
          },
          limit: {
            type: "integer", minimum: 1, maximum: MAX_LIMIT, default: DEFAULT_LIMIT,
            description: "How many pairs to return. Default #{DEFAULT_LIMIT}."
          },
          offset: {
            type: "integer", minimum: 0, default: 0,
            description: "How many pairs to skip, for paging through the list. Default 0."
          },
        },
        additionalProperties: false
      )
      annotations(read_only_hint: true, destructive_hint: false, idempotent_hint: true, open_world_hint: false)

      class << self
        def call(server_context:, tier: nil, limit: DEFAULT_LIMIT, offset: 0)
          log_call(server_context, { tier: tier, limit: limit, offset: offset })
          user = current_user(server_context)
          return not_authorized unless authorized?(user, ::DuplicatePersonPair, :index?)

          pending = ::DuplicatePersonPair.pending
          scope = tier ? pending.where(tier: tier) : pending
          pairs = scope.ordered.limit(limit).offset(offset).to_a

          respond_with(
            tier: tier,
            limit: limit,
            offset: offset,
            pending_counts: ::DuplicatePersonPair.tiers.keys.index_with(0).merge(pending.group(:tier).count),
            pairs: serialize(pairs, user),
          )
        end

        private

        def serialize(pairs, user)
          people = load_people(pairs.flat_map { |pair| [pair.person_a_id, pair.person_b_id] })
          evidence = ::DuplicatePersonPairEvidence.new(people.values)

          pairs.map do |pair|
            person_a = people.fetch(pair.person_a_id)
            person_b = people.fetch(pair.person_b_id)
            ::OstMcp::Serializers::DuplicatePairSerializer.call(
              pair,
              person_a: ::OstMcp::Serializers::PersonSummarySerializer.call(person_a, user),
              person_b: ::OstMcp::Serializers::PersonSummarySerializer.call(person_b, user),
              evidence: ::DuplicatePersonPairEvidence.summary(evidence.for(person_a, person_b)),
            )
          end
        end
      end
    end
  end
end
