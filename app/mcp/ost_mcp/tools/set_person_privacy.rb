module OstMcp
  module Tools
    # Sets whether public pages show a person only by initials, and whether they hide the person's age, as the person
    # edit page does.
    class SetPersonPrivacy < Tool
      FLAGS = %w[obscure_name hide_age].freeze

      tool_name "set_person_privacy"
      title "Set a person's privacy"
      description <<~DESC.squish
        Sets a person record's privacy as the person edit page does: obscure_name true shows them on public pages
        only by initials (their efforts too, and their name leaves the URLs of their record and efforts), and hide_age
        true hides their age on public pages. Use it when a runner asks to be anonymous or to hide their age. Give at
        least one of the two. Turning one on works for any record; turning one off is refused on a record a user has
        claimed, since they set their own privacy. Searching by their real name still finds their record, shown by
        initials. With dry_run true (the default) nothing is saved: it answers with each flag from and to, and public,
        how public pages would show their name and whether their age. Show the user the preview, and call again with
        dry_run false, and the same arguments, only after they confirm.
      DESC
      input_schema(
        properties: {
          person_id: { type: "integer", minimum: 1, description: "The person's id." },
          obscure_name: {
            type: "boolean", description: "true to show only their initials on public pages, false to show their name.",
          },
          hide_age: { type: "boolean", description: "true to hide their age on public pages, false to show it." },
          dry_run: DRY_RUN_PROPERTY,
        },
        required: %w[person_id],
        additionalProperties: false
      )
      annotations(read_only_hint: false, destructive_hint: false, idempotent_hint: true, open_world_hint: false)

      class << self
        def call(person_id:, server_context:, obscure_name: nil, hide_age: nil, dry_run: true)
          log_call(server_context, { person_id:, obscure_name:, hide_age:, dry_run: })
          return read_only unless write_access?(server_context)

          flags = { "obscure_name" => obscure_name, "hide_age" => hide_age }.compact
          return respond_with_error("Give obscure_name, hide_age or both. Nothing was changed.") if flags.empty?

          user = current_user(server_context)
          person = load_people([person_id])[person_id]
          return respond_with_error("There is no person #{person_id}.") unless person
          return not_authorized unless authorized?(user, person, :update?)

          turned_off = flags.select { |flag, value| !value && person[flag] }.keys
          if person.user_id && turned_off.any?
            return respond_with_error("Person #{person_id} has been claimed by a user, who sets their own privacy, " \
                                      "so #{turned_off.join(' and ')} can't be turned off here. Nothing was changed.")
          end

          apply(person, flags, user, dry_run:)
        end

        private

        def apply(person, flags, user, dry_run:)
          changes = flags.to_h { |flag, value| [flag, { from: person[flag], to: value }] }
          unless dry_run
            as_user(user) { ::Person.find(person.id).update!(flags) }
            person = load_people([person.id]).fetch(person.id)
          end
          person.assign_attributes(flags)

          respond_with(
            dry_run:,
            person: ::OstMcp::Serializers::PersonSummarySerializer.call(person, user),
            flags: changes,
            public: {
              name: person.display_full_name_conditionally_obscured(nil),
              age_shown: !person.hide_age?,
            },
          )
        rescue ::ActiveRecord::RecordInvalid => e
          respond_with_error("Nothing was changed: #{e.record.errors.full_messages.join('. ')}.")
        end
      end
    end
  end
end
