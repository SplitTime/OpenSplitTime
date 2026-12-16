class ApiToken < ApplicationRecord
  PREFIX = "ost_".freeze
  SCOPES = %w[read write].freeze
  LAST_USED_THROTTLE = 5.minutes
  EXPIRY_CHOICES = {
    "30d" => 30.days,
    "90d" => 90.days,
    "1y" => 1.year,
    "never" => nil,
  }.freeze
  DEFAULT_EXPIRY = "90d".freeze
  ACCESS_CHOICES = {
    "read" => %w[read],
    "read_write" => %w[read write],
  }.freeze

  belongs_to :user
  belongs_to :event_group, optional: true

  attribute :expires_in, :string
  attribute :access, :string

  attr_reader :plaintext_token

  before_validation :assign_token, on: :create
  after_create_commit :send_created_email

  validates :name, presence: true, length: { maximum: 100 }
  validates :token_digest, presence: true, uniqueness: true
  validates :expires_in, inclusion: { in: EXPIRY_CHOICES.keys, message: "is not a valid choice" }, allow_nil: true
  validates :access, inclusion: { in: ACCESS_CHOICES.keys, message: "is not a valid choice" }, allow_nil: true
  validate :scopes_are_known
  validate :expires_in_the_future, on: :create

  strip_attributes only: :name

  scope :active, -> { where(revoked_at: nil).where("expires_at IS NULL OR expires_at > ?", Time.current) }

  ACTIVE_FIRST_SQL = "CASE WHEN revoked_at IS NULL AND (expires_at IS NULL OR expires_at > ?) THEN 0 ELSE 1 END".freeze
  scope :active_first, lambda {
    order(Arel.sql(sanitize_sql_array([ACTIVE_FIRST_SQL, Time.current]))).order(created_at: :desc)
  }

  # @param [String, nil] token the plaintext token from an Authorization header
  # @return [ApiToken, nil] the matching token, or nil if it is unknown, revoked, or expired
  def self.authenticate(token)
    return if token.blank?

    active.find_by(token_digest: digest(token))
  end

  # @param [String] token
  # @return [String]
  def self.digest(token)
    ::OpenSSL::Digest::SHA256.hexdigest(token)
  end

  def access=(code)
    super
    self.scopes = ACCESS_CHOICES[code] if ACCESS_CHOICES.key?(code)
  end

  def expires_in=(code)
    super
    self.expires_at = EXPIRY_CHOICES[code]&.from_now if EXPIRY_CHOICES.key?(code)
  end

  def active?
    !revoked? && !expired?
  end

  def expired?
    expires_at.present? && expires_at <= Time.current
  end

  def revoked?
    revoked_at.present?
  end

  def revoke!
    update!(revoked_at: Time.current) unless revoked?
  end

  # @param [String, Symbol] scope
  def scope?(scope)
    scopes.include?(scope.to_s)
  end

  # Throttled so that authenticating a request is not a write on every call.
  def touch_last_used!
    return if last_used_at.present? && last_used_at > LAST_USED_THROTTLE.ago

    update_column(:last_used_at, Time.current)
  end

  private

  attr_writer :plaintext_token

  def assign_token
    return if token_digest.present?

    self.plaintext_token = "#{PREFIX}#{::SecureRandom.base58(32)}"
    self.token_digest = self.class.digest(plaintext_token)
  end

  def send_created_email
    ::AccountSecurityMailer.api_token_created(self).deliver_later
  end

  def expires_in_the_future
    return if expires_at.nil? || expires_at > Time.current

    errors.add(:expires_at, "must be in the future")
  end

  def scopes_are_known
    if scopes.blank?
      errors.add(:scopes, "must include at least one scope")
    elsif (unknown = scopes - SCOPES).any?
      errors.add(:scopes, "include unknown scopes: #{unknown.join(', ')}")
    end
  end
end
