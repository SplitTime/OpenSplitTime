class HistoricalFact < ApplicationRecord
  enum :kind, {
    dns: 0,
    dnf: 9,
    finished: 10,
    lottery_application: 11,
    volunteer_year: 1,
    volunteer_year_major: 2,
    volunteer_multi: 3,
    volunteer_multi_reported: 14,
    volunteer_points: 17,
    trail_work_hours: 18,
    qualifier_finish: 4,
    emergency_contact: 5,
    previous_email: 15,
    previous_name: 6,
    ever_finished: 12,
    dns_since_finish: 13,
    lottery_ticket_count_legacy: 7,
    lottery_division_legacy: 8,
    ticket_reset_legacy: 16,
    ticket_count_reported: 19
  }

  # These mirror the partial unique indexes on historical_facts
  UNIQUE_PER_PERSON_KINDS = %w[volunteer_multi].freeze
  UNIQUE_PER_PERSON_YEAR_KINDS = %w[
    dns
    dnf
    finished
    lottery_application
    volunteer_year
    volunteer_year_major
    lottery_ticket_count_legacy
    lottery_division_legacy
  ].freeze

  include CapitalizeAttributes
  include Matchable
  include PersonalInfo
  include Searchable
  include StateCountrySyncable

  strip_attributes collapse_spaces: true
  strip_attributes only: [:phone], regex: /[^0-9+]/
  capitalize_attributes :first_name, :last_name, :city, :emergency_contact
  has_paper_trail

  belongs_to :organization
  belongs_to :person, optional: true

  validates :first_name, presence: true
  validates :last_name, presence: true
  validates :gender, presence: true
  validates :kind, presence: true
  validates :phone, allow_blank: true, format: { with: VALID_PHONE_REGEX }

  before_save :fill_personal_info_hash

  scope :by_kind, ->(kinds) { where(kind: kinds) if kinds.present? }
  scope :by_reconciled, lambda { |reconciled_boolean|
    if reconciled_boolean == true
      where.not(person_id: nil)
    elsif reconciled_boolean == false
      where(person_id: nil)
    else
      all
    end
  }
  scope :ordered, -> { order(:last_name, :first_name, :state_code, :year, :kind) }
  scope :ordered_within_person, -> { order(:year, :kind) }
  scope :reconciled, -> { where.not(person_id: nil) }
  scope :unreconciled, -> { where(person_id: nil) }

  def self.search(search_text)
    return all if search_text.blank?

    search_names_and_locations(search_text)
  end

  def related_facts
    organization.historical_facts.where(personal_info_hash: personal_info_hash).where.not(id: id)
  end

  def reconciled?
    person_id.present?
  end

  def unreconciled?
    !reconciled?
  end

  private

  # Needed to keep PersonalInfo#bio from breaking
  def current_age_approximate
    nil
  end

  def fill_personal_info_hash
    string = [first_name, last_name, gender, birthdate, state_code].compact.join(",")
    self.personal_info_hash = Digest::MD5.hexdigest(string)
  end
end
