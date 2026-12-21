class Person < ApplicationRecord
  include UrlAccessible
  include Matchable
  include StateCountrySyncable
  include Searchable
  include PersonalInfo
  include Concealable
  include CapitalizeAttributes
  extend FriendlyId

  strip_attributes collapse_spaces: true
  strip_attributes only: [:phone], regex: /[^0-9+]/
  capitalize_attributes :first_name, :last_name, :city
  friendly_id :slug_candidates, use: [:slugged, :history]
  has_paper_trail

  has_many :efforts, dependent: :nullify
  has_many :historical_facts, dependent: :nullify
  has_many :lottery_entrants, dependent: :nullify
  belongs_to :claimant, class_name: "User", foreign_key: "user_id", optional: true
  has_one_attached :photo do |photo|
    photo.variant :thumbnail, resize_to_limit: [50, 50]
    photo.variant :small, resize_to_limit: [150, 150]
    photo.variant :medium, resize_to_limit: [500, 500]
  end

  attr_accessor :suggested_match

  scope :with_age_and_effort_count, lambda {
    from(select(SQL[:age_and_effort_count]).left_joins(efforts: :event).group("people.id"), :people)
  }
  scope :standard_includes, -> { includes(efforts: :person).with_age_and_effort_count }
  scope :with_historical_fact_and_lottery_entrant_counts, lambda {
    counts = [HistoricalFact, LotteryEntrant].map do |model|
      model.where(model.arel_table[:person_id].eq(arel_table[:id]))
           .select(Arel.star.count)
           .arel
           .as("#{model.model_name.singular}_count")
    end
    select(arel_table[Arel.star], *counts)
  }

  SQL = {
    age_and_effort_count: "people.*, COUNT(efforts.id) as effort_count, " \
                          "ROUND(AVG((extract(epoch from(current_date - events.scheduled_start_time))" \
                          "/60/60/24/365.25) + efforts.age)) " \
                          "as current_age_from_efforts"
  }.freeze

  validates :first_name, :last_name, :gender, presence: true
  validates :email, allow_blank: true, length: { maximum: 105 },
                    format: { with: VALID_EMAIL_REGEX }
  validates :phone, allow_blank: true, format: { with: VALID_PHONE_REGEX }
  validates :user_id, uniqueness: true, allow_blank: true
  validates_with BirthdateValidator

  after_update_commit :touch_related_events, if: :visibility_flags_changed?
  after_update_commit :regenerate_slugs_for_obscure_name, if: :saved_change_to_obscure_name?

  # This method needs to extract ids and run a new search to remain compatible
  # with the scope `.with_age_and_effort_count`.
  def self.search(param)
    return none unless param && param.size > 2

    search_names_and_locations(param)
  end

  # People whose age, as current_age_non_obscured gives it, is within threshold - 1 years of age_param: from the
  # birthdate, else from their efforts. A hidden age still counts, as it is only compared here, never shown.
  def self.age_matches(age_param, threshold = 2)
    return none unless age_param

    youngest = age_param - threshold + 1
    oldest = age_param + threshold - 1
    where(birthdate: birthdates_for_ages(youngest, oldest))
      .or(where(birthdate: nil).where(Effort.giving_person_ages(youngest, oldest).arel.exists))
  end

  # The birthdates current_age_from_birthdate makes youngest through oldest today
  def self.birthdates_for_ages(youngest, oldest)
    now = Time.current
    too_old = now - ((oldest + 1) * 1.year.to_i)
    earliest = too_old.to_date
    earliest += 1 unless earliest.in_time_zone > too_old
    earliest..(now - (youngest * 1.year.to_i)).to_date
  end

  def self.columns_to_pull_from_model
    [:first_name, :last_name, :gender, :birthdate, :email, :phone, :photo]
  end

  def to_s
    slug
  end

  def slug_candidates
    [:name_for_slug,
     [:name_for_slug, :state_and_country],
     [:name_for_slug, :state_and_country, Time.zone.today.to_s],
     [:name_for_slug, :state_and_country, Time.zone.today.to_s, Time.current.strftime("%H:%M:%S")]]
  end

  def should_generate_new_friendly_id?
    slug.blank? || first_name_changed? || last_name_changed? || state_code_changed? ||
      country_code_changed? || obscure_name_changed?
  end

  def current_age_approximate
    Person.where(id: id).with_age_and_effort_count.order(:id).first&.current_age_from_efforts
  end

  def current_age
    hide_age? ? nil : current_age_non_obscured
  end

  def current_age_conditionally_obscured(user)
    hide_age_applied_for?(user) ? nil : current_age_non_obscured
  end

  def unclaimed?
    claimant.nil?
  end

  def claimed?
    claimant.present?
  end

  def most_likely_duplicate
    possible_matching_people.first
  end

  private

  # Invalidate cached public views (e.g. events/spread) that key on event.
  # Touch events directly rather than efforts because Effort#after_touch
  # triggers an expensive performance-data recalc we don't need here.
  def touch_related_events
    Event.where(id: efforts.select(:event_id)).touch_all
  end

  def visibility_flags_changed?
    saved_change_to_hide_age? || saved_change_to_obscure_name?
  end

  # When obscure_name toggles, the slug built from full_name becomes
  # privacy-sensitive (enabling) or outdated (disabling). Regenerate the
  # person's slug and all linked effort slugs. When enabling, also purge
  # friendly_id history so the previous revealing slug no longer resolves.
  def regenerate_slugs_for_obscure_name
    slugs.delete_all if obscure_name?
    self.slug = nil
    save!

    efforts.find_each do |effort|
      effort.slugs.delete_all if obscure_name?
      effort.slug = nil
      effort.save!
    end
  end
end
