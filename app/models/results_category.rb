class ResultsCategory < ApplicationRecord
  extend FriendlyId

  INF = 1.0 / 0

  friendly_id :organization_genders_ages, use: [:sequentially_slugged, :history]
  has_paper_trail

  belongs_to :organization, optional: true
  has_many :template_categories, dependent: :destroy, class_name: "ResultsTemplateCategory"
  has_many :templates, through: :template_categories, class_name: "ResultsTemplate"

  validates :name, presence: true
  validates :name, uniqueness: { scope: :organization } # rubocop:disable Rails/UniqueValidationWithoutIndex
  validate :gender_present?

  attr_accessor :efforts

  attribute :invalid_efforts, :boolean

  # `position` and `fixed_position` are persisted on the results_template_categories
  # table, but can be set here for convenience, e.g., by ResultsTemplate#dup_with_categories
  attribute :position, :integer
  attribute :fixed_position, :boolean

  def self.invalid_category(attributes = {})
    standard_attributes = { name: "Invalid Efforts", male: true, female: true, invalid_efforts: true }
    new(standard_attributes.merge(attributes))
  end

  def best_performance
    return "0" if efforts.blank?

    efforts.first.overall_performance
  end

  def age_range
    (low_age || 0)..(high_age || INF)
  end

  def all_ages?
    age_range == (0..INF)
  end

  def genders
    %w[male female nonbinary].select(&method(:send))
  end

  def all_genders?
    male? && female?
  end

  def description
    "#{gender_description} #{age_description}"
  end

  def age_description
    if all_ages?
      "all ages"
    elsif age_range.begin.zero?
      "up to #{high_age}"
    elsif age_range.end == INF
      "#{low_age} and up"
    elsif low_age == high_age
      low_age.to_s
    else
      "#{low_age} to #{high_age}"
    end
  end

  def gender_description
    genders.map(&:titleize).to_sentence
  end

  private

  def gender_present?
    errors.add(:base, "must include male or female or nonbinary entrants") unless male? || female? || nonbinary?
  end

  def organization_genders_ages
    organization_component = organization ? [organization.name.parameterize] : []
    gender_component = all_genders? ? ["combined"] : genders
    age_component = all_ages? ? ["overall"] : [age_description]
    [*organization_component, *gender_component, *age_component].join("-").parameterize
  end
end
