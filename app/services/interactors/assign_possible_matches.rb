module Interactors
  # Links an event group's own unreconciled efforts to people who are a possible match, as its reconcile page asks,
  # and reports the rest as errors.
  class AssignPossibleMatches
    include Interactors::Errors

    # @param event_group [EventGroup]
    # @param id_hash [Hash] person ids by effort id, as the request gives them
    # @param trusted [Boolean] see ContributePersonalDetails
    # @return [Interactors::Response]
    def self.perform!(event_group, id_hash, trusted: false)
      new(event_group, id_hash, trusted: trusted).perform!
    end

    def initialize(event_group, id_hash, trusted: false)
      @event_group = event_group
      @id_hash = id_hash.to_h { |effort_id, person_id| [effort_id.to_i, person_id.to_i] }
      @trusted = trusted
    end

    def perform!
      response = AssignPeopleToEfforts.perform!(id_hash.slice(*matched_efforts.map(&:id)), trusted: trusted)
      return response if refusals.empty?

      message = matched_efforts.any? ? response.message : "No efforts were reconciled. "
      unsaved = response.resources[:unsaved] + mismatched_efforts.map { |effort| { effort: effort, person: nil } }
      Response.new(response.errors + refusals, message, response.resources.merge(unsaved: unsaved))
    end

    private

    attr_reader :event_group, :id_hash, :trusted

    def efforts
      @efforts ||= event_group.unreconciled_efforts.where(id: id_hash.keys).includes(:event).to_a
    end

    def matched_efforts
      partitioned_efforts.first
    end

    def mismatched_efforts
      partitioned_efforts.last
    end

    def partitioned_efforts
      @partitioned_efforts ||= begin
        candidates = ::DuplicatePeople::ReconcileCandidates.new(efforts)
        efforts.partition do |effort|
          !effort.placeholder_name? && candidates.include?(effort, id_hash[effort.id])
        end
      end
    end

    def refusals
      @refusals ||= begin
        unavailable_count = id_hash.size - efforts.size
        errors = mismatched_efforts.map do |effort|
          effort.placeholder_name? ? placeholder_name_error(effort) : not_a_possible_match_error(effort)
        end
        errors << efforts_not_available_error(unavailable_count) if unavailable_count.positive?
        errors
      end
    end
  end
end
