class DuplicatePersonPair < ApplicationRecord
  enum :tier, { definitive: 0, strong: 1, possible: 2 }
  enum :status, { pending: 0, dismissed: 1 }

  belongs_to :person_a, class_name: "Person"
  belongs_to :person_b, class_name: "Person"
  belongs_to :reviewed_by, class_name: "User", optional: true

  validates :tier, presence: true
  validate :people_in_id_order

  scope :ordered, -> { order(:tier, :person_a_id, :person_b_id) }

  def dismiss!(user)
    update!(status: :dismissed, reviewed_by: user, reviewed_at: Time.current)
  end

  private

  def people_in_id_order
    return if person_a_id.blank? || person_b_id.blank? || person_a_id < person_b_id

    errors.add(:person_b, "must have a higher id than person_a")
  end
end
