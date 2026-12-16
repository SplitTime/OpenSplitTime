module OstMcp
  module Tools
    # Dismisses a duplicate pair as not the same runner, as the admin review page does.
    class DismissDuplicatePair < Tool
      tool_name "dismiss_duplicate_pair"
      title "Dismiss a duplicate pair"
      description <<~DESC.squish
        Dismisses one pending pair of person records as not the same runner, by the id list_duplicate_pairs gives, so
        it leaves the review list; the nightly scan won't flag the pair again. Nothing about either person changes.
        With dry_run true (the default) nothing is saved: show the user the pair, and call again with dry_run false
        only after the user confirms that these two are different people. It answers with the pair as it would be,
        or now is, after dismissal.
      DESC
      input_schema(
        properties: {
          id: { type: "integer", minimum: 1, description: "The pair's id, as list_duplicate_pairs gives it." },
          dry_run: DRY_RUN_PROPERTY,
        },
        required: ["id"],
        additionalProperties: false
      )
      annotations(read_only_hint: false, destructive_hint: false, idempotent_hint: true, open_world_hint: false)

      class << self
        def call(id:, server_context:, dry_run: true)
          log_call(server_context, { id: id, dry_run: dry_run })
          return read_only unless write_access?(server_context)

          user = current_user(server_context)
          pair = ::DuplicatePersonPair.find_by(id: id)
          return respond_with_error("There is no duplicate pair #{id}.") unless pair
          return not_authorized unless authorized?(user, pair, :dismiss?)
          return respond_with_error("Duplicate pair #{id} was already dismissed.") if pair.dismissed?

          dry_run ? pair.status = :dismissed : pair.dismiss!(user)
          respond_with(dry_run: dry_run, pair: serialize(pair, user))
        end

        private

        def serialize(pair, user)
          people = load_people([pair.person_a_id, pair.person_b_id])
          person_a = people.fetch(pair.person_a_id)
          person_b = people.fetch(pair.person_b_id)

          ::OstMcp::Serializers::DuplicatePairSerializer.call(
            pair,
            person_a: ::OstMcp::Serializers::PersonSummarySerializer.call(person_a, user),
            person_b: ::OstMcp::Serializers::PersonSummarySerializer.call(person_b, user),
            evidence: ::DuplicatePersonPairEvidence.summary(
              ::DuplicatePersonPairEvidence.new(people.values).for(person_a, person_b)
            ),
          )
        end
      end
    end
  end
end
