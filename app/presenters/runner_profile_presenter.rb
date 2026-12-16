# The person record a user has claimed, shown back to them on My Stuff, with where their most recent race or lottery
# entry gave different contact details. A claimed person is never refreshed from entries
# (Interactors::RefreshContactAttributes), so this is the only way a runner learns their record has drifted.
class RunnerProfilePresenter
  Difference = Struct.new(:label, :value)
  LOCATION_ATTRIBUTES = [:city, :state_code, :country_code].freeze

  attr_reader :person, :user

  delegate :full_name, :flexible_geolocation, :email, :phone, :birthdate, to: :person

  # @param user [User]
  def initialize(user)
    @user = user
    @person = user.avatar
  end

  # @return [Effort, LotteryEntrant, nil] whichever of the runner's latest effort and latest lottery entry is newer
  def latest_entry
    return @latest_entry if defined?(@latest_entry)

    @latest_entry = [latest_effort, latest_lottery_entrant].compact.max_by { |entry| entry_date(entry) }
  end

  # @return [String] e.g. "Hardrock 100 (July 10, 2026)"
  def latest_entry_description
    name = latest_entry.is_a?(Effort) ? latest_entry.event_name : latest_entry.division.lottery.name
    "#{name} (#{I18n.l(entry_date(latest_entry), format: :long)})"
  end

  # @return [Array<Difference>] what the latest entry gave that the person record doesn't hold
  def differences
    return [] if latest_entry.nil?

    @differences ||= [location_difference, email_difference, phone_difference].compact
  end

  private

  def latest_effort
    person.efforts.joins(:event).includes(:event).order("events.scheduled_start_time desc").first
  end

  def latest_lottery_entrant
    ::LotteryEntrant.belonging_to_user(user)
                    .joins(division: :lottery).includes(division: :lottery)
                    .order("lotteries.scheduled_start_date desc").first
  end

  def entry_date(entry)
    entry.is_a?(Effort) ? entry.event.scheduled_start_time.to_date : entry.division.lottery.scheduled_start_date
  end

  # Compares only what the entry gave, so an entry with just a country doesn't contradict a record with a city.
  def location_difference
    given = LOCATION_ATTRIBUTES.select { |attribute| latest_entry[attribute].present? }
    return if given.none? { |attribute| location_part(latest_entry, attribute) != location_part(person, attribute) }

    Difference.new("Location", latest_entry.flexible_geolocation)
  end

  def email_difference
    return if latest_entry.email.blank?
    return if latest_entry.email.strip.casecmp?(person.email.to_s.strip)

    Difference.new("Email", latest_entry.email)
  end

  def phone_difference
    return if latest_entry.phone.blank?
    return if phone_key(latest_entry.phone) == phone_key(person.phone)

    Difference.new("Phone", latest_entry.phone)
  end

  def location_part(record, attribute)
    record[attribute].to_s.strip.downcase
  end

  # "+13035551212" and "3035551212" are the same US number.
  def phone_key(phone)
    digits = phone.to_s.gsub(/\D/, "")
    digits.length == 11 && digits.start_with?("1") ? digits[1..] : digits
  end
end
