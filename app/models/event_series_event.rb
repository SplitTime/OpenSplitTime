class EventSeriesEvent < ApplicationRecord
  has_paper_trail

  belongs_to :event_series, optional: false
  belongs_to :event, optional: false
end
