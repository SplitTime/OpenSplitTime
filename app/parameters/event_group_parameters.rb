class EventGroupParameters < BaseParameters
  def self.permitted
    [
      :id,
      :slug,
      :name,
      :organization_id,
      :concealed,
      :available_live,
      :monitor_pacers,
      :data_entry_grouping_strategy,
      :home_time_zone,
      {
        entrant_photos: [],
        events_attributes: EventParameters.permitted - [:event_group_id]
      }
    ]
  end

  def self.permitted_query
    permitted + EffortParameters.permitted_query + RawTimeParameters.permitted_query
  end
end
