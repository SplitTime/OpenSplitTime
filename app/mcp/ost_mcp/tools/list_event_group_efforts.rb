module OstMcp
  module Tools
    # An event group's efforts, as its roster lists them, with the person each is linked to.
    class ListEventGroupEfforts < Tool
      DEFAULT_LIMIT = 100
      MAX_LIMIT = 500
      CONTACT_FIELDS = %i[email phone birthdate].freeze

      tool_name "list_event_group_efforts"
      title "List an event group's efforts"
      description <<~DESC.squish
        Lists the efforts in one event group, by event and then by last name. Gives the event group's id, name and
        whether it is private (concealed), its events (id, name, start), how many efforts it has in all, linked to a
        person and not, and a page of efforts with each one's id, event_id, bib number, name, gender, age and
        location as entered, whether they finished (with their overall place), dropped, are still in progress or
        never started, whether they checked in, the id of the person record it is linked to (null when it waits on
        the reconcile page), the date it was created, and contact_given: which of email, phone and birthdate the
        effort holds, never the values (filler such as a 555 phone counts as given). Filter by event_id, or by linked
        (true for efforts linked to a person, false for those not). get_person gives a linked person's history,
        get_effort_history when and by whom an effort was linked, and list_unreconciled_efforts the likely people
        for one not yet linked. Never an email, phone or birthdate.
      DESC
      input_schema(
        properties: {
          event_group_id: { type: "integer", minimum: 1, description: "The event group's id." },
          event_id: { type: "integer", minimum: 1, description: "Only this event's efforts. Default: every event." },
          linked: {
            type: "boolean",
            description: "true for only efforts linked to a person, false for only those not. Default: both."
          },
          limit: {
            type: "integer", minimum: 1, maximum: MAX_LIMIT, default: DEFAULT_LIMIT,
            description: "How many efforts to return. Default #{DEFAULT_LIMIT}."
          },
          offset: {
            type: "integer", minimum: 0, default: 0,
            description: "How many efforts to skip, for paging. Default 0."
          },
        },
        required: ["event_group_id"],
        additionalProperties: false
      )
      annotations(read_only_hint: true, destructive_hint: false, idempotent_hint: true, open_world_hint: false)

      class << self
        def call(event_group_id:, server_context:, event_id: nil, linked: nil, limit: DEFAULT_LIMIT, offset: 0)
          log_call(server_context, { event_group_id:, event_id:, linked:, limit:, offset: })
          user = current_user(server_context)
          event_group = ::EventGroup.includes(:events).find_by(id: event_group_id)
          return respond_with_error("There is no event group #{event_group_id}.") unless event_group
          return not_authorized unless authorized?(user, event_group, :reconcile?)

          events = event_group.events.sort_by(&:scheduled_start_time)
          if event_id && events.none? { |event| event.id == event_id }
            return respond_with_error("Event #{event_id} is not in event group #{event_group_id}.")
          end

          all = ::Effort.where(event_id: event_id || events.map(&:id))
          scope = all
          scope = linked ? scope.where.not(person_id: nil) : scope.where(person_id: nil) unless linked.nil?

          respond_with(
            event_group: { id: event_group.id, name: event_group.name, concealed: event_group.concealed? },
            events: events.map { |event| serialize_event(event) },
            total: all.count,
            linked_count: all.where.not(person_id: nil).count,
            unlinked_count: all.where(person_id: nil).count,
            matching: scope.count,
            limit:,
            offset:,
            efforts: serialize_efforts(scope, limit, offset, user)
          )
        end

        private

        def serialize_event(event)
          { id: event.id, name: event.name, start: event.scheduled_start_time_local.iso8601 }
        end

        def serialize_efforts(scope, limit, offset, user)
          ids = scope.joins(:event)
                     .order(::Event.arel_table[:scheduled_start_time], :last_name, :first_name, :id)
                     .limit(limit).offset(offset).pluck(:id)
          efforts = ::Effort.where(id: ids).ranking_subquery.includes(:event).index_by(&:id)

          ids.map do |id|
            effort = efforts.fetch(id)
            history = ::OstMcp::Serializers::EffortHistorySerializer.call(effort)
            {
              id: effort.id,
              event_id: effort.event_id,
              bib_number: effort.bib_number,
              name: effort.display_full_name_conditionally_obscured(user),
              gender: effort.gender,
              **history.slice(:age, :location, :status, :overall_place),
              checked_in: effort.checked_in?,
              person_id: effort.person_id,
              created_on: effort.created_at.to_date.iso8601,
              contact_given: CONTACT_FIELDS.select { |field| effort[field].present? }.map(&:to_s),
            }
          end
        end
      end
    end
  end
end
