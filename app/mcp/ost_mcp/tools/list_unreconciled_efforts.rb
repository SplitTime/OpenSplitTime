module OstMcp
  module Tools
    # Efforts not yet linked to a person, as an event group's reconcile page lists them, found by name.
    class ListUnreconciledEfforts < Tool
      MIN_QUERY_LENGTH = 2
      DEFAULT_LIMIT = 25
      MAX_LIMIT = 100
      MAX_MATCHES = 5

      tool_name "list_unreconciled_efforts"
      title "List unreconciled efforts"
      description <<~DESC.squish
        Finds efforts not linked to any person record, whose "first last" name contains the query as one piece of
        text, ignoring case, as search_people matches names. These are entries waiting on an event group's reconcile
        page, including efforts unlinked with unlink_efforts. Gives the total number of matches and a page of
        efforts, newest first: each effort's id, name, gender, age and location as entered, the event's name and
        date, whether they finished (with their overall place), dropped, are still in progress or never started, how many
        person records might be this runner (candidate_count: those the reconcile page would suggest, plus anyone
        with the same name whatever their email or phone), and the best #{MAX_MATCHES} of them as person summaries.
        Each has a match comparing the effort with that person record, without the values: email, phone and
        birthdate each same, different or unknown (missing or placeholder on either side), compared as
        get_duplicate_pair compares them; same_name, whether the full names agree ignoring case and punctuation; and
        age_gap, the years between the person's current age and the age the effort implies today (null when either
        is unknown). They are ranked by matches, then fewest differences, then same name, then age_gap, then most
        efforts. A candidate with no same and an age_gap of a few years is weak; when none fits, reconcile_efforts
        without a person_id makes a new person. Never an email, phone or birthdate.
      DESC
      input_schema(
        properties: {
          query: {
            type: "string", minLength: MIN_QUERY_LENGTH, maxLength: 100,
            description: "Part of the name to look for, at least #{MIN_QUERY_LENGTH} characters."
          },
          limit: {
            type: "integer", minimum: 1, maximum: MAX_LIMIT, default: DEFAULT_LIMIT,
            description: "How many efforts to return. Default #{DEFAULT_LIMIT}."
          },
          offset: {
            type: "integer", minimum: 0, default: 0,
            description: "How many efforts to skip, for paging through the matches. Default 0."
          },
        },
        required: ["query"],
        additionalProperties: false
      )
      annotations(read_only_hint: true, destructive_hint: false, idempotent_hint: true, open_world_hint: false)

      class << self
        def call(query:, server_context:, limit: DEFAULT_LIMIT, offset: 0)
          log_call(server_context, { query:, limit:, offset: })
          user = current_user(server_context)
          return not_authorized unless authorized?(user, ::Person, :search?)

          text = query.strip
          if text.length < MIN_QUERY_LENGTH
            return respond_with_error("Search for at least #{MIN_QUERY_LENGTH} characters of a name.")
          end

          scope = ::Effort.unreconciled.name_contains(text)
          ids = scope.joins(:event).order(::Event.arel_table[:scheduled_start_time].desc, :id)
                     .limit(limit).offset(offset).pluck(:id)

          respond_with(query: text, limit:, offset:, total: scope.count, efforts: serialize(ids, user))
        end

        private

        def serialize(ids, user)
          efforts = ::Effort.where(id: ids).ranking_subquery.includes(:event).index_by(&:id)
          candidates = ids.index_with { |id| ::DuplicatePeople::EffortCandidates.new(efforts.fetch(id)) }
          best = candidates.transform_values { |pool| pool.best(MAX_MATCHES) }
          people = load_people(best.values.flatten.map { |candidate| candidate.person.id }.uniq)

          ids.map do |id|
            effort = efforts.fetch(id)
            {
              id: effort.id,
              name: effort.display_full_name_conditionally_obscured(user),
              gender: effort.gender,
              **::OstMcp::Serializers::EffortHistorySerializer.call(effort).except(:id),
              candidate_count: candidates.fetch(id).count,
              possible_matches: best.fetch(id).map do |candidate|
                ::OstMcp::Serializers::PersonSummarySerializer.call(people.fetch(candidate.person.id), user)
                                                              .merge(match: candidate.comparison)
              end,
            }
          end
        end
      end
    end
  end
end
