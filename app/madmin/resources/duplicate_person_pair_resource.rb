class DuplicatePersonPairResource < Madmin::Resource
  # Attributes
  attribute :id, form: false
  attribute :tier, index: true, form: false
  attribute :status, index: true, form: false
  attribute :reviewed_at, index: true, form: false
  attribute :evidence_at_review, form: false
  attribute :created_at, form: false
  attribute :updated_at, form: false

  # Associations
  attribute :person_a, index: true, form: false
  attribute :person_b, index: true, form: false
  attribute :reviewed_by, form: false
  attribute :versions, form: false

  def self.default_sort_column
    "id"
  end

  def self.default_sort_direction
    "desc"
  end
end
