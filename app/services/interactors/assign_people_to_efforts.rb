module Interactors
  class AssignPeopleToEfforts
    include Interactors::Errors

    PERSONAL_ATTRIBUTES = [:first_name, :last_name, :gender, :birthdate, :email, :phone, :photo].freeze

    # @param trusted [Boolean] see ContributePersonalDetails
    def self.perform!(id_hash, trusted: false)
      new(id_hash, trusted: trusted).perform!
    end

    def initialize(id_hash, trusted: false)
      @trusted = trusted
      @id_hash = id_hash.transform_keys(&:to_i).transform_values { |person_id| person_id&.to_i }
      @errors = []
      @resources = { saved: [], unsaved: [] }
    end

    def perform!
      id_hash.each do |effort_id, person_id|
        effort, person = find_and_pull_attributes(effort_id, person_id)
        save_and_categorize(effort: effort, person: person)
      end
      Interactors::Response.new(errors, response_message, resources)
    end

    private

    attr_reader :id_hash, :trusted, :errors, :resources

    def find_and_pull_attributes(effort_id, person_id)
      person = person_id ? people[person_id] : Person.new
      effort = efforts[effort_id]
      effort.person = person
      Interactors::ContributePersonalDetails.perform(effort, person, attributes: PERSONAL_ATTRIBUTES, trusted: trusted)
      [effort, person]
    end

    def people
      @people ||= Person.find(id_hash.values).index_by(&:id)
    end

    def efforts
      @efforts ||= Effort.find(id_hash.keys).index_by(&:id)
    end

    def save_and_categorize(modified_resources)
      ActiveRecord::Base.transaction do
        if modified_resources.values.all?(&:save)
          resources[:saved] << modified_resources
          broadcast_reconcile_removal(modified_resources[:effort])
        else
          resources[:unsaved] << modified_resources
          modified_resources.values.select(&:invalid?).each do |invalid_resource|
            errors << resource_error_object(invalid_resource)
          end
          raise ActiveRecord::Rollback
        end
      end
    end

    def broadcast_reconcile_removal(effort)
      event_group = effort.event_group

      Turbo::StreamsChannel.broadcast_action_to(
        event_group,
        action: "remove_tr_with_fade",
        target: ActionView::RecordIdentifier.dom_id(effort, :reconcile_row)
      )

      count = event_group.unreconciled_efforts.count
      Turbo::StreamsChannel.broadcast_replace_to(
        event_group,
        target: "unreconciled_efforts_count",
        html: "<h3 id=\"unreconciled_efforts_count\">" \
              "#{count} unreconciled #{'effort'.pluralize(count)} remaining for #{event_group.name}</h3>"
      )
    end

    def response_message
      if errors.present?
        [attempted_message, succeeded_message, failed_message].join
      elsif id_hash.empty?
        "No pairs were provided. "
      else
        succeeded_message
      end
    end

    def attempted_message
      id_hash.size > 2 ? "Attempted to reconcile #{id_hash.size} efforts. " : ""
    end

    def succeeded_message
      case resources[:saved].size
      when 0
        "No records were created. "
      when 1
        "Reconciled #{resources[:saved].first[:person].display_full_name} with " \
        "#{resources[:saved].first[:effort].full_name}. "
      else
        "Reconciled #{resources[:saved].size} efforts. "
      end
    end

    def failed_message
      case resources[:unsaved].size
      when 0
        "No records failed to reconcile. "
      when 1
        unsaved = resources[:unsaved].first
        "Could not reconcile #{unsaved[:person].display_full_name} with #{unsaved[:effort].full_name}. "
      else
        "#{resources[:unsaved].size} efforts could not be reconciled. "
      end
    end
  end
end
