module OstMcp
  module Tools
    # Finds people by any part of their name, for questions the duplicate scan can't answer.
    class SearchPeople < Tool
      DEFAULT_LIMIT = 25
      MAX_LIMIT = 100
      MIN_QUERY_LENGTH = 2

      tool_name "search_people"
      title "Search people"
      description <<~DESC.squish
        Finds person records whose "first last" name contains the query as one piece of text, ignoring case: part
        of the first name, part of the last name, or the end of one running into the start of the other, so "smi",
        "john" and "hn smi" all find John Smith, but "jo smi" does not. Punctuation and unusual characters match
        literally, so a search can find a misspelling or a garbled character. Optionally narrows by gender and by
        state or province code. Gives the total number of matches and a page of person summaries ordered by last
        name, then first name: each person's id, name, gender, age, location, how many efforts, historical facts and
        lottery entries, and whether a user has claimed the record. Use it to look for a runner the nightly duplicate
        scan didn't pair, then compare two people with get_duplicate_pair's person_ids, or to check whether someone
        is already in OpenSplitTime.
      DESC
      input_schema(
        properties: {
          query: {
            type: "string", minLength: MIN_QUERY_LENGTH, maxLength: 100,
            description: "Part of the name to look for, at least #{MIN_QUERY_LENGTH} characters."
          },
          gender: {
            type: "string", enum: ::Person.genders.keys,
            description: "Only people of this gender. Default any."
          },
          state_code: {
            type: "string", pattern: "^[A-Za-z]{2}$",
            description: "Only people from this state or province, as its two-letter code, such as CO. Default any."
          },
          limit: {
            type: "integer", minimum: 1, maximum: MAX_LIMIT, default: DEFAULT_LIMIT,
            description: "How many people to return. Default #{DEFAULT_LIMIT}."
          },
          offset: {
            type: "integer", minimum: 0, default: 0,
            description: "How many people to skip, for paging through the matches. Default 0."
          },
        },
        required: ["query"],
        additionalProperties: false
      )
      annotations(read_only_hint: true, destructive_hint: false, idempotent_hint: true, open_world_hint: false)

      class << self
        def call(query:, server_context:, gender: nil, state_code: nil, limit: DEFAULT_LIMIT, offset: 0)
          state_code = state_code&.upcase
          log_call(server_context, { query: query, gender: gender, state_code: state_code, limit: limit,
                                     offset: offset })
          user = current_user(server_context)
          return not_authorized unless authorized?(user, ::Person, :search?)

          text = query.strip
          if text.length < MIN_QUERY_LENGTH
            return respond_with_error("Search for at least #{MIN_QUERY_LENGTH} characters of a name.")
          end

          scope = ::Person.name_contains(text)
          scope = scope.where(gender: gender) if gender
          scope = scope.where(state_code: state_code) if state_code
          ids = scope.order(:last_name, :first_name, :id).limit(limit).offset(offset).pluck(:id)
          people = load_people(ids)

          respond_with(
            query: text,
            gender: gender,
            state_code: state_code,
            limit: limit,
            offset: offset,
            total: scope.count,
            people: ids.map { |id| ::OstMcp::Serializers::PersonSummarySerializer.call(people.fetch(id), user) },
          )
        end
      end
    end
  end
end
