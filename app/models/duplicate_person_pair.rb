class DuplicatePersonPair < ApplicationRecord
  has_paper_trail

  enum :tier, { definitive: 0, strong: 1, possible: 2 }
  # A merged row lives only inside the merge's transaction; the cascade deletes it, and its version records the merge.
  enum :status, { pending: 0, dismissed: 1, merged: 2 }

  belongs_to :person_a, class_name: "Person"
  belongs_to :person_b, class_name: "Person"
  belongs_to :reviewed_by, class_name: "User", optional: true

  validates :tier, presence: true
  validate :people_in_id_order

  scope :ordered, -> { order(:tier, :person_a_id, :person_b_id) }

  # @param person [Person]
  # @param other [Person]
  # @return [DuplicatePersonPair, nil]
  def self.between(person, other)
    find_by(person_a_id: [person.id, other.id].min, person_b_id: [person.id, other.id].max)
  end

  # @param user [User]
  def dismiss!(user)
    review!(:dismissed, user)
  end

  # Called just before the people are merged. The merge then deletes this row, and its versions keep the decision.
  #
  # @param user [User, nil] nil when no one is signed in, as in a rake task
  def merge!(user)
    review!(:merged, user)
  end

  private

  # The evidence is recorded as it stood when the decision was made, since a merge leaves nothing to recompute it
  # from. People are reloaded, because ContactHistory reads the person records' own values.
  def review!(status, user)
    people = Person.where(id: [person_a_id, person_b_id]).index_by(&:id)
    evidence = DuplicatePeople::Evidence.new(people.values).for(people.fetch(person_a_id), people.fetch(person_b_id))

    PaperTrail.request(whodunnit: user&.id) do
      update!(status: status, reviewed_by: user, reviewed_at: Time.current, evidence_at_review: evidence)
    end
  end

  def people_in_id_order
    return if person_a_id.blank? || person_b_id.blank? || person_a_id < person_b_id

    errors.add(:person_b, "must have a higher id than person_a")
  end
end
