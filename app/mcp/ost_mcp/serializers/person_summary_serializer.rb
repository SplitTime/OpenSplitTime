module OstMcp
  module Serializers
    # A person as MCP tools list them. Never an email, phone or birthdate.
    module PersonSummarySerializer
      # @param person [Person] loaded with Person.with_age_and_effort_count
      # @param user [User] whose view of obscured names and ages applies
      # @return [Hash]
      def self.call(person, user)
        {
          id: person.id,
          name: person.display_full_name_conditionally_obscured(user),
          gender: person.gender,
          age: person.current_age_conditionally_obscured(user),
          location: person.flexible_geolocation.presence,
          effort_count: person.effort_count,
          claimed: person.user_id.present?,
        }
      end
    end
  end
end
