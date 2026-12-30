class User < ApplicationRecord
  include PgSearch::Model
  include ::CapitalizeAttributes
  extend FriendlyId

  devise :database_authenticatable, :registerable, :confirmable,
         :recoverable, :rememberable, :trackable, :validatable
  devise :omniauthable, omniauth_providers: [:google_oauth2]

  # skip keeps secrets out of versions.object, which stores every other column
  has_paper_trail on: %i[update destroy],
                  only: [:role],
                  skip: %i[encrypted_password reset_password_token confirmation_token phone_confirmation_token
                           current_sign_in_ip last_sign_in_ip]

  enum :role, { :user => 0, :admin => 1 }
  enum :pref_distance_unit, { :miles => 0, :kilometers => 1 }
  enum :pref_elevation_unit, { :feet => 0, :meters => 1 }

  strip_attributes collapse_spaces: true
  capitalize_attributes :first_name, :last_name
  friendly_id :slug_candidates, use: [:slugged, :history]

  has_many :subscriptions, dependent: :destroy
  has_many :watch_efforts, through: :subscriptions, source: :subscribable, source_type: "Effort"
  has_many :stewardships, dependent: :destroy
  has_many :organizations, through: :stewardships
  has_many :export_jobs, dependent: :destroy
  has_many :import_jobs, dependent: :destroy
  has_many :credentials, dependent: :destroy
  has_many :api_tokens, dependent: :destroy
  has_many_attached :exports
  has_one :avatar, class_name: "Person", dependent: :nullify
  alias_attribute :sms, :phone
  alias_attribute :http, :http_endpoint
  alias_attribute :https, :https_endpoint

  scope :with_avatar_names, lambda {
    from(select("users.*, people.first_name as avatar_first_name, people.last_name as avatar_last_name")
                  .left_joins(:avatar), :users)
  }

  attr_accessor :sms_consent

  validates :first_name, :last_name, presence: true, length: { maximum: 64 }
  validates :phone, format: { with: /\A\+1\d{10}\z/, message: "must be a valid US or Canada phone number" }, if: :phone?

  after_initialize :set_default_role, if: :new_record?
  before_validation :normalize_phone, if: :phone?
  before_save :update_sms_consent_timestamp, if: :sms_consent
  before_save :clear_sms_consent_on_phone_change, if: :phone_changed?

  def set_default_role
    self.role ||= :user
  end

  def self.current
    Thread.current[:current_user]
  end

  def self.current=(user)
    Thread.current[:current_user] = user
  end

  def self.from_omniauth(auth)
    existing_user = find_by(email: auth.info.email)

    if existing_user
      existing_user.discard_unproven_details(auth) unless existing_user.confirmed?
      existing_user.update(provider: auth.provider, uid: auth.uid)
      existing_user.skip_confirmation!
      return existing_user
    end

    where(provider: auth.provider, uid: auth.uid).first_or_create do |user|
      user.first_name = auth.info.first_name&.first(64)
      user.last_name = auth.info.last_name&.first(64)
      user.email = auth.info.email
      user.password = ::Devise.friendly_token[0, 20]
      user.skip_confirmation!
    end
  end

  def self.search(search_param)
    search_param.present? ? search_name_email(search_param) : all
  end

  def self.search_name_email(search_param)
    where("users.first_name ilike ? or users.last_name ilike ? or users.email ilike ?",
          "#{search_param}%", "#{search_param}%", "%#{search_param}%")
  end

  # @return [String]
  def to_s
    slug
  end

  # @return [[Symbol, [Symbol, Date], [Symbol, Date, String]]]
  def slug_candidates
    [:full_name, [:full_name, Time.zone.today], [:full_name, Time.zone.today, Time.current.strftime("%H:%M:%S")]]
  end

  # @return [Boolean]
  def should_generate_new_friendly_id?
    slug.blank? || first_name_changed? || last_name_changed?
  end

  # Anyone can start an account with someone else's email. When the email's owner first signs in with Google, nothing
  # typed in before then is known to be theirs, including the password.
  #
  # @param auth [OmniAuth::AuthHash]
  def discard_unproven_details(auth)
    self.password = ::Devise.friendly_token[0, 20]
    self.first_name = auth.info.first_name&.first(64).presence || first_name
    self.last_name = auth.info.last_name&.first(64).presence || last_name
    assign_attributes(phone: nil, phone_confirmed_at: nil, http_endpoint: nil, https_endpoint: nil)
  end

  # @return [Boolean]
  def associated_with_entrant?(lottery_entrant)
    ::LotteryEntrant.belonging_to_user(self).include?(lottery_entrant)
  end

  # @return [Boolean]
  def authorized_for_lotteries?(resource)
    admin? || owner_of?(resource) || lottery_steward_of?(resource)
  end

  # @return [Boolean]
  def authorized_fully?(resource)
    admin? || resource.new_record? || owner_of?(resource)
  end

  # @return [Boolean]
  def authorized_to_edit?(resource)
    authorized_fully?(resource) || steward_of?(resource)
  end

  # @return [Boolean]
  def authorized_to_claim?(person)
    return false if avatar? || person.claimed?

    admin? || (shares_name_with?(person) && owns_email_of?(person))
  end

  # Users can change their own names, so a shared name alone isn't enough to claim a person.
  #
  # @return [Boolean]
  def shares_name_with?(person)
    last_name == person.last_name || first_name == person.first_name
  end

  # @return [Boolean]
  def authorized_to_edit_personal?(effort)
    admin? || (effort.person ? (avatar == effort.person) : authorized_to_edit?(effort))
  end

  # @return [Boolean]
  def authorized_to_manage_service?(organization, lottery_entrant)
    admin? || owner_of?(organization) || steward_of?(organization) || associated_with_entrant?(lottery_entrant)
  end

  # @return [Boolean]
  def lottery_steward_of?(resource)
    return false unless resource.respond_to?(:stewards)

    resource.stewards.where(stewardships: { level: :lottery_manager }).include?(self)
  end

  # @return [Boolean]
  def owner_of?(resource)
    resource.respond_to?(:owner_id) ? resource.owner_id == id : false
  end

  # @return [Boolean]
  def steward_of?(resource)
    resource.respond_to?(:stewards) ? resource.stewards.include?(self) : false
  end

  # @return [Array<Integer>]
  def delegated_organization_ids
    Organization.authorized_for(self).pluck(:id)
  end

  # @return [Array<Integer>]
  def owned_organization_ids
    Organization.owned_by(self).pluck(:id)
  end

  # @return [String]
  def full_name
    [first_name, last_name].join(" ")
  end

  # @return [Boolean]
  def avatar?
    avatar.present?
  end

  # @return [Boolean]
  def credentials_for?(service_identifier)
    credentials.for_service(service_identifier).exists?
  end

  # @return [Boolean]
  def all_credentials_for?(service_identifier)
    service = Connectors::Service::BY_IDENTIFIER[service_identifier]
    return false if service.blank?

    credentials.for_service(service_identifier).pluck(:key).sort == service.credential_keys.sort
  end

  # @return [Boolean]
  def sms_opted_in?
    phone_confirmed_at.present? && phone.present? && sms_carrier_opted_out_at.nil?
  end

  # @return [Boolean]
  def sms_carrier_opted_out?
    sms_carrier_opted_out_at.present?
  end

  # False for a provider that is no longer offered, because the user now needs a password.
  # @return [Boolean]
  def from_omniauth?
    uid? && self.class.omniauth_providers.map(&:to_s).include?(provider)
  end

  private

  # Only a confirmed email counts, since anyone can type one in.
  def owns_email_of?(person)
    confirmed? && person.email.present? && email.casecmp?(person.email.strip)
  end

  def normalize_phone
    phone.gsub!(/[^+\d]/, "")
    phone.gsub!(/\A\+?1?/, "")
    self.phone = "+1#{phone}" if phone.length == 10
    self.phone = phone.presence
  end

  def update_sms_consent_timestamp
    if sms_consent == "1" && phone.present?
      self.phone_confirmed_at ||= Time.current
    elsif sms_consent == "0"
      self.phone_confirmed_at = nil
    end
  end

  def clear_sms_consent_on_phone_change
    return if phone_was.blank?

    self.phone_confirmed_at = nil
    self.sms_carrier_opted_out_at = nil
  end
end
