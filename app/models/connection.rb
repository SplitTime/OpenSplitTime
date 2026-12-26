class Connection < ApplicationRecord
  has_paper_trail

  belongs_to :destination, polymorphic: true

  attribute :source_name, :string

  validate :lottery_matches_destination_organization, if: -> { service_identifier == "internal_lottery" }

  scope :from_service, ->(service_identifier) { where(service_identifier: service_identifier) }

  private

  def lottery_matches_destination_organization
    return if destination.nil? || destination.organization.lotteries.exists?(id: source_id)

    errors.add(:source_id, "must be a lottery of the same organization")
  end
end
