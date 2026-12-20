module OstMcp
  module Serializers
    # One effort's own fields, as an event group's list gives them. Never an email, phone, birthdate or emergency
    # contact: contact_given says only which of email, phone and birthdate the effort holds. The name and age are
    # hidden as the runner's privacy settings hide them from this user.
    module EffortSerializer
      CONTACT_FIELDS = %i[email phone birthdate].freeze

      # @param effort [Effort] loaded with Effort.ranking_subquery for a finisher's place
      # @param user [User]
      # @return [Hash]
      def self.call(effort, user)
        {
          id: effort.id,
          event_id: effort.event_id,
          bib_number: effort.bib_number,
          name: effort.display_full_name_conditionally_obscured(user),
          gender: effort.gender,
          age: age(effort, user),
          location: location(effort),
          status: status(effort),
          overall_place: overall_place(effort),
          checked_in: effort.checked_in?,
          person_id: effort.person_id,
          created_on: effort.created_at.to_date.iso8601,
          contact_given: CONTACT_FIELDS.select { |field| effort[field].present? }.map(&:to_s),
        }
      end

      # @return [Integer, nil] nil when the runner hides their age from this user
      def self.age(effort, user)
        effort.display_age_conditionally_obscured(user)
      end

      # @return [String, nil] as entered
      def self.location(effort)
        effort.flexible_geolocation.presence
      end

      # @return [String] finished, dropped, in_progress or not_started
      def self.status(effort)
        if effort.finished? then "finished"
        elsif effort.dropped? then "dropped"
        elsif effort.started? then "in_progress"
        else "not_started"
        end
      end

      # @return [Integer, nil] for a finisher only
      def self.overall_place(effort)
        effort.overall_rank if effort.finished?
      end
    end
  end
end
