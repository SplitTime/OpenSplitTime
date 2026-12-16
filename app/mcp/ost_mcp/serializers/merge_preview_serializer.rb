module OstMcp
  module Serializers
    # What a merge will do, or did, as merge_people answers. Names, gender and location are shown, through the
    # privacy helpers; an email, phone or birthdate is only described: where it comes from, why and when it was last
    # used, never the value.
    module MergePreviewSerializer
      HIDDEN_FIELDS = %i[email phone birthdate].freeze

      # @param plan [DuplicatePeople::MergePlan]
      # @param survivor_summary [Hash] from PersonSummarySerializer
      # @param other_summary [Hash] from PersonSummarySerializer
      # @param survivor_reason [Symbol] claimed, more_efforts, lower_id or chosen
      # @param user [User] whose view of obscured names applies
      # @return [Hash]
      def self.call(plan, survivor_summary:, other_summary:, survivor_reason:, user:)
        {
          survivor: survivor_summary.merge(kept_because: survivor_reason.to_s),
          other: other_summary,
          fields: plan.choices.to_h { |field, choice| [field, field_entry(plan, field, choice, user)] },
          moves: plan.moves,
          refusals: plan.errors,
        }
      end

      def self.field_entry(plan, field, choice, user)
        entry = { from: choice.source.to_s, reason: choice.reason.to_s, last_used: choice.last_used }
        return entry.merge(present: !choice.value.nil?) if HIDDEN_FIELDS.include?(field)

        entry.merge(value: shown_value(plan, field, choice, user))
      end

      def self.shown_value(plan, field, choice, user)
        person = choice.source == :other ? plan.other : plan.survivor
        case field
        when :first_name then person.display_first_name_conditionally_obscured(user).presence
        when :last_name then person.display_last_name_conditionally_obscured(user).presence
        when :location then ::Person.new(choice.value).flexible_geolocation.presence
        else choice.value
        end
      end

      private_class_method :field_entry, :shown_value
    end
  end
end
