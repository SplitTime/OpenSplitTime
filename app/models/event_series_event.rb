class EventSeriesEvent < ApplicationRecord
  has_paper_trail

  belongs_to :event_series
  belongs_to :event
end
