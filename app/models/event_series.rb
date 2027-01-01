class EventSeries < ApplicationRecord
  include MultiEventable
  include DelegatedConcealable
  include Delegable
  extend FriendlyId

  enum :scoring_method, { time: 0, rank: 1, points: 2 }
  friendly_id :name, use: [:slugged, :history]
  has_paper_trail

  belongs_to :organization
  belongs_to :results_template
  has_many :event_series_events, dependent: :destroy
  has_many :events, through: :event_series_events
  has_many :efforts, through: :events

  delegate :home_time_zone, to: :first_event

  validates :name, :scoring_method, presence: true
  validate :point_system_present, if: :points?
  validate :events_match_organization

  scope :with_policy_scope_attributes, -> { from(select("event_series.*, false as concealed"), :event_series) }

  private

  def events_match_organization
    return unless EventGroup.where(id: events.map(&:event_group_id)).where.not(organization_id: organization_id).exists?

    errors.add(:events, "must belong to the same organization as the series")
  end

  def point_system_present
    return if results_template.point_system.present?

    errors.add(:base, "Points scoring method is permitted only if the template has a point system")
  end
end
