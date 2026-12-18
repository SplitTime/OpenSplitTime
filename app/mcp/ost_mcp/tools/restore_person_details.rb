module OstMcp
  module Tools
    # Puts a person record's details back to what they were before one of its versions, such as before another
    # runner's details were copied onto it.
    class RestorePersonDetails < Tool
      FIELDS = {
        "email" => %w[email],
        "phone" => %w[phone],
        "birthdate" => %w[birthdate],
        "location" => %w[city state_code state_name country_code country_name],
      }.freeze
      TOKEN_FIELDS = %w[email phone birthdate].freeze

      tool_name "restore_person_details"
      title "Restore a person's details"
      description <<~DESC.squish
        Puts chosen fields of a person record (email, phone, birthdate, location) back to what they were just
        before one of its versions, as get_person_history gives version ids, such as before another runner's details
        were copied onto it. Only the fields named change, so a later change to anything else stands. A field that
        was blank before that version is cleared. Refuses a record a user has claimed: they manage their own
        details. With dry_run true (the default) nothing is saved: it answers with each field from and to, emails,
        phones and birthdates as get_person_history's tokens with their relation, given_by_own_records (the kinds
        of this person's own records that give the value it would have, empty when none do), and whether it would be
        blank. Show the user the preview, and call again with dry_run false, and the same arguments, only after they
        confirm. A lottery sync fills an entrant's email, phone and birthdate from the person record when the
        application lacks them, so a copied value can also sit on this person's lottery entries: lottery_entries
        names each entry holding a value being restored away (the person's current value, or the one that version
        brought in, even when the person record was already put right), with those fields, and
        clear_lottery_entries true also clears them there. Each entry's cleared is true only once its fields were
        cleared, so it is false in a preview, where would_clear says whether they would be. Never an email, phone or
        birthdate.
      DESC
      input_schema(
        properties: {
          person_id: { type: "integer", minimum: 1, description: "The person's id." },
          before_version: {
            type: "integer", minimum: 1,
            description: "The version_id, from get_person_history, to restore the fields to just before.",
          },
          fields: {
            type: "array", items: { type: "string", enum: FIELDS.keys }, minItems: 1, uniqueItems: true,
            description: "The fields to restore.",
          },
          clear_lottery_entries: {
            type: "boolean", default: false,
            description: "true to also clear, on this person's lottery entries, the emails, phones and birthdates " \
                         "being restored away. Default false.",
          },
          dry_run: DRY_RUN_PROPERTY,
        },
        required: %w[person_id before_version fields],
        additionalProperties: false
      )
      annotations(read_only_hint: false, destructive_hint: false, idempotent_hint: false, open_world_hint: false)

      class << self
        def call(person_id:, before_version:, fields:, server_context:, clear_lottery_entries: false, dry_run: true)
          log_call(server_context, { person_id:, before_version:, fields:, clear_lottery_entries:, dry_run: })
          return read_only unless write_access?(server_context)

          user = current_user(server_context)
          person = load_people([person_id])[person_id]
          return respond_with_error("There is no person #{person_id}.") unless person
          return not_authorized unless authorized?(user, person, :update?)
          if person.user_id
            return respond_with_error("Person #{person_id} has been claimed by a user, who manages their own " \
                                      "details. Nothing was restored.")
          end

          version = person.versions.find_by(id: before_version)
          unless version
            return respond_with_error("Version #{before_version} is not one of person #{person_id}'s versions. " \
                                      "get_person_history gives them.")
          end

          restore(person, version, fields.uniq, user, clear_lottery_entries:, dry_run:)
        end

        private

        def restore(person, version, fields, user, clear_lottery_entries:, dry_run:)
          before = version.event == "create" ? ::Person.new : version.reify
          attributes = fields.flat_map { |field| FIELDS.fetch(field) }.index_with { |attribute| before[attribute] }
          entries = entries_holding_removed_values(person, version, fields & TOKEN_FIELDS, attributes)
          history = ::DuplicatePeople::PersonHistory.new(person, user)
          (fields & TOKEN_FIELDS).each do |field|
            [person[field], attributes.fetch(field)].each { |value| history.tokens.token(field.to_sym, value) }
          end
          result = {
            dry_run:,
            person: ::OstMcp::Serializers::PersonSummarySerializer.call(person, user),
            before_version: version.id,
            version_at: version.created_at,
            fields: fields.index_with { |field| change(field, person, attributes, history) },
            lottery_entries: entries.map do |entrant, entry_fields|
              entry = ::OstMcp::Serializers::LotteryEntrySerializer.call(entrant)
              entry.merge!(fields: entry_fields, cleared: clear_lottery_entries && !dry_run)
              dry_run ? entry.merge(would_clear: clear_lottery_entries) : entry
            end,
          }
          return respond_with(result) if dry_run

          as_user(user) do
            ::Person.transaction do
              ::Person.find(person.id).update!(attributes)
              next unless clear_lottery_entries

              entries.each { |entrant, entry_fields| entrant.update!(entry_fields.index_with { nil }) }
            end
          end
          reloaded = load_people([person.id]).fetch(person.id)
          respond_with(result.merge(person: ::OstMcp::Serializers::PersonSummarySerializer.call(reloaded, user)))
        rescue ::ActiveRecord::RecordInvalid => e
          respond_with_error("Nothing was restored: #{e.record.errors.full_messages.join('. ')}.")
        end

        def change(field, person, attributes, history)
          return location_change(person, attributes) if field == "location"

          from = person[field]
          to = attributes.fetch(field)
          token = history.tokens.token(field.to_sym, to)
          {
            from: history.tokens.token(field.to_sym, from),
            to: token,
            relation: ::DuplicatePeople::DetailTokens.relation(field.to_sym, from, to),
            given_by_own_records: own_sources(history, token, person),
            blank_after: token.nil?,
          }
        end

        # The values a restore takes away: the person's current value and the one the version brought in, which differ
        # when the record was already put right but a lottery entry still holds the copy.
        #
        # @return [Array<Array(LotteryEntrant, Array<String>)>] each of the person's lottery entries holding one,
        #   with the fields that hold it
        def entries_holding_removed_values(person, version, token_fields, attributes)
          removed = token_fields.index_with do |field|
            taken = [person[field], version.changeset[field]&.last].filter_map { |value| key(field, value) }
            taken - [key(field, attributes.fetch(field))]
          end
          removed.select! { |_, keys| keys.any? }
          return [] if removed.empty?

          person.lottery_entrants.includes(:division, :lottery).order(:id).filter_map do |entrant|
            entry_fields = removed.select { |field, keys| keys.include?(key(field, entrant[field])) }.keys
            [entrant, entry_fields] if entry_fields.any?
          end
        end

        def key(field, value)
          ::DuplicatePeople::DetailTokens.key(field.to_sym, value)
        end

        def location_change(person, attributes)
          to = ::Person.new(attributes.slice(*FIELDS.fetch("location"))).flexible_geolocation.presence
          { from: person.flexible_geolocation.presence, to:, blank_after: to.nil? }
        end

        def own_sources(history, token, person)
          return [] unless token

          holder = history.described_tokens.fetch(token, { held_by: [] })[:held_by]
                          .find { |held| held[:person_id] == person.id }
          holder ? holder[:on] - ["person"] : []
        end
      end
    end
  end
end
