module OstMcp
  module Tools
    # A lottery's entrants whose records in its organization may be split across person records.
    class CheckLotteryEntrants < Tool
      DEFAULT_LIMIT = 100
      MAX_LIMIT = 250
      MAX_UNLINKED = 100

      tool_name "check_lottery_entrants"
      title "Check a lottery's entrants"
      description <<~DESC.squish
        Checks one lottery's entrants for records that could skew its entries or tickets, best run before a drawing.
        A lottery's calculation counts, for each person, the organization's efforts and historical facts linked to
        them, so one runner's records split across person records count as two people: a finish, start or
        application on the other record is missed, and two applications become two entries. For each entrant it
        looks among the organization's efforts and historical facts for other person records that may be the same
        runner, found by a shared email or phone, a birthdate and first initial, or surname and first initial (the
        last word of the surname, so a compound surname split differently still matches), and leaves out those found
        by name alone whose evidence says they are someone else (conflicts: a different birthdate, ages more than a
        year apart, a different gender, first names with nothing in common, not even a nickname, or efforts in the
        same event). Those found by a birthdate and first initial alone are left out when the gender differs, or
        when the surnames have nothing in common and an email or phone differs, since the organization's thousands
        of runners make such a match likely by chance. People with efforts in the same event as the entrant, often
        a household sharing a phone or email, are left out whatever they share, as the weekly scan and a merge treat
        them as different people, unless both are entrants sharing an email or phone, which could be someone who
        applied twice. It checks the entrants linked to a person in
        name order, limit of them from offset, and answers with those that have something to look at, most urgent
        first within the page: another entrant who may be the same runner (two entries), then matches on an email,
        phone or birthdate (matched_on), then names alone. Many pages have few findings or none: keep calling with
        page.next_offset until it is null to check the whole lottery. Each match gives the other
        person, whether they are an entrant too, the evidence summary (person_a is the entrant), any duplicate pair
        the weekly scan made, and the organization's efforts and historical facts they hold, which are what a merge
        would add to the entrant's calculation. unreconciled lists the organization's efforts and historical facts
        linked to no one that may be the entrant's. unlinked_entrants, on the first page only, lists entrants linked
        to no person, whom the calculation can't see. Pairs already dismissed are left out unless include_dismissed
        is true. Judge each with get_duplicate_pair (person_ids) and get_historical_facts; after a merge or
        reconcile, the lottery's calculations must be synced again for the tickets to change. Never an email, phone
        or birthdate.
      DESC
      input_schema(
        properties: {
          lottery: {
            type: "string", minLength: 1,
            description: "The lottery's id, the slug from its URL, or its exact name.",
          },
          include_dismissed: {
            type: "boolean", default: false,
            description: "true to also list people already dismissed as a duplicate pair with the entrant.",
          },
          limit: { type: "integer", minimum: 1, maximum: MAX_LIMIT, default: DEFAULT_LIMIT,
                   description: "How many entrants to check. Default #{DEFAULT_LIMIT}." },
          offset: { type: "integer", minimum: 0, default: 0,
                    description: "How many entrants to skip, as the last page's next_offset gives it. Default 0." },
        },
        required: ["lottery"],
        additionalProperties: false
      )
      annotations(read_only_hint: true, destructive_hint: false, idempotent_hint: true, open_world_hint: false)

      class << self
        def call(lottery:, server_context:, include_dismissed: false, limit: DEFAULT_LIMIT, offset: 0)
          log_call(server_context, { lottery:, include_dismissed:, limit:, offset: })
          user = current_user(server_context)
          return not_authorized unless authorized?(user, ::DuplicatePersonPair, :index?)

          record = find_lottery(lottery)
          return respond_with_error("There is no lottery #{lottery}.") unless record

          check = ::DuplicatePeople::LotteryCheck.new(record, include_dismissed:)
          page = check.linked_entrants.drop(offset).first(limit.clamp(1, MAX_LIMIT))
          respond_with(
            lottery: lottery_summary(record, check),
            page: page_summary(check, page, offset, limit),
            entrants: serialize_findings(check.findings(page), record, user),
            unlinked_entrants: offset.zero? ? check.unlinked_entrants.first(MAX_UNLINKED).map { |e| unlinked(e) } : [],
          )
        end

        private

        def find_lottery(param)
          ::Lottery.friendly.find(param)
        rescue ActiveRecord::RecordNotFound
          ::Lottery.find_by(name: param)
        end

        def page_summary(check, page, offset, limit)
          checked_through = offset + page.size
          {
            offset:, limit:,
            entrants_checked: page.size,
            linked_entrant_count: check.linked_entrants.size,
            next_offset: (checked_through if checked_through < check.linked_entrants.size),
          }
        end

        def unlinked(entrant)
          { name: entrant.full_name, division_name: entrant.division.name,
            number_of_tickets: entrant.number_of_tickets }
        end

        def lottery_summary(lottery, check)
          {
            id: lottery.id,
            name: lottery.name,
            organization_name: lottery.organization.name,
            lottery_date: lottery.scheduled_start_date&.iso8601,
            entrant_count: check.entrants.size,
            unlinked_entrant_count: check.unlinked_entrants.size,
            organization_efforts: check.organization_records.count { |record| record.type == :effort },
            organization_historical_facts: lottery.organization.historical_facts.count,
          }
        end

        def serialize_findings(findings, lottery, user)
          matches = findings.flat_map(&:matches)
          loose = findings.flat_map(&:loose_records)
          people = load_people((findings.map { |finding| finding.entrant.person_id } + matches.map(&:person_id)).uniq)
          effort_ids = matches.flat_map(&:effort_ids) + loose_ids(loose, :effort)
          efforts = ::Effort.where(id: effort_ids).ranking_subquery.includes(:event).index_by(&:id)
          facts = lottery.organization.historical_facts
                         .where(person_id: matches.map(&:person_id))
                         .or(lottery.organization.historical_facts.where(id: loose_ids(loose, :historical_fact)))
                         .ordered_within_person.to_a
          facts_by_person = facts.group_by(&:person_id)
          facts_by_id = facts.index_by(&:id)

          findings.map do |finding|
            {
              entrant: entrant_summary(finding.entrant, people.fetch(finding.entrant.person_id), user),
              matches: finding.matches.map { |match| serialize_match(match, people, efforts, facts_by_person, user) },
              unreconciled: finding.loose_records.map { |record| serialize_loose(record, efforts, facts_by_id, user) },
            }
          end
        end

        def loose_ids(loose, type)
          loose.select { |record| record.type == type }.map(&:id)
        end

        def entrant_summary(entrant, person, user)
          ::OstMcp::Serializers::PersonSummarySerializer.call(person, user).merge(
            division_name: entrant.division.name,
            number_of_tickets: entrant.number_of_tickets,
            withdrawn: entrant.withdrawn,
          )
        end

        def serialize_match(match, people, efforts, facts_by_person, user)
          evidence = match.evidence
          {
            person: ::OstMcp::Serializers::PersonSummarySerializer.call(people.fetch(match.person_id), user),
            also_entrant: match.entrant && { division_name: match.entrant.division.name,
                                             number_of_tickets: match.entrant.number_of_tickets },
            matched_on: match.matched_on.map(&:to_s),
            conflicts: match.conflicts,
            evidence: ::DuplicatePeople::Evidence.summary(evidence).merge(
              gender: evidence.dig(:gender, :relation),
              location: evidence.dig(:location, :relation),
              surname: evidence[:surname],
            ),
            pair: match.pair && { id: match.pair.id, tier: match.pair.tier, status: match.pair.status },
            efforts: match.effort_ids.map { |id| effort_summary(efforts.fetch(id), user) },
            historical_facts: facts_by_person.fetch(match.person_id, []).map { |fact| fact_summary(fact) },
          }
        end

        def serialize_loose(record, efforts, facts_by_id, user)
          base = { type: record.type.to_s, id: record.id, matched_on: record.matched_on.map(&:to_s),
                   conflicts: record.conflicts }
          if record.type == :effort
            effort = efforts.fetch(record.id)
            base.merge(name: effort.full_name, **effort_summary(effort, user).except(:id))
          else
            fact = facts_by_id.fetch(record.id)
            base.merge(name: fact.full_name, **fact_summary(fact))
          end
        end

        def effort_summary(effort, user)
          ::OstMcp::Serializers::EffortHistorySerializer.call(effort, user)
        end

        def fact_summary(fact)
          { kind: fact.kind, year: fact.year, quantity: fact.quantity }
        end
      end
    end
  end
end
