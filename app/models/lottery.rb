class Lottery < ApplicationRecord
  extend FriendlyId
  include Delegable
  include Concealable
  include CapitalizeAttributes
  include Partnerable

  has_paper_trail

  SIMULATION_IN_PROGRESS_MESSAGE = "A simulation is running for this lottery. Wait for it to finish or cancel it, " \
                                   "then try again.".freeze

  belongs_to :organization
  has_many :divisions, class_name: "LotteryDivision", dependent: :destroy
  has_many :entrants, through: :divisions
  has_many :entrant_service_details, through: :entrants, class_name: "Lotteries::EntrantServiceDetail",
                                     source: :service_detail
  has_many :tickets, class_name: "LotteryTicket", dependent: :destroy
  has_many :simulation_runs, class_name: "LotterySimulationRun", dependent: :destroy

  has_one_attached :service_form

  strip_attributes collapse_spaces: true
  capitalize_attributes :name
  friendly_id :name, use: [:slugged, :history]

  attribute :concealed, default: -> { true }
  enum :status, { :preview => 0, :live => 1, :finished => 2 }, default: :preview

  validates :name, :scheduled_start_date, presence: true
  validates :name, uniqueness: { case_sensitive: false, scope: :organization } # rubocop:disable Rails/UniqueValidationWithoutIndex
  validates :service_form,
            content_type: { in: %w[application/pdf], message: "must be a pdf file" },
            size: { less_than: 2.megabytes, message: "must be less than 2 MB" }

  scope :with_policy_scope_attributes, -> { all }

  # A running simulation writes and deletes real draws in this lottery, so nothing else may draw meanwhile
  def simulation_in_progress?
    simulation_runs.active.exists?
  end

  def delete_all_draws!
    draws.delete_all
    entrants.update_all(drawn_at: nil)
  end

  # Cannot create this relationship using has_many because Rails gives a
  # ActiveRecord::HasManyThroughCantAssociateThroughHasOneOrManyReflection
  def draws
    LotteryDraw.where(division: divisions)
  end

  def generate_entrants!
    divisions.each do |division|
      entrant_count = rand(5..14)

      entrant_count.times do
        attributes = {
          first_name: FFaker::Name.first_name,
          last_name: FFaker::Name.last_name,
          gender: [:male, :female].sample,
          birthdate: 65.years.ago.to_date + rand(45 * 365),
          city: FFaker::AddressUS.city,
          state_code: FFaker::AddressUS.state_abbr,
          country_code: "US",
          number_of_tickets: rand(1..10)
        }

        division.entrants.create!(attributes)
      end
    end
  end

  def delete_and_insert_tickets!(beginning_reference_number: 10_000)
    delete_all_draws!
    tickets.delete_all

    sql = LotteryTicketQuery.insert_lottery_tickets
    sanitized_sql = ActiveRecord::Base.sanitize_sql([sql,
                                                     { lottery_id: id,
                                                       beginning_reference_number: beginning_reference_number }])
    ActiveRecord::Base.connection.execute(sanitized_sql, "LotteryTicket Bulk Insert")
  end

  def start_time
    scheduled_start_date&.in_time_zone("UTC")
  end

  def ticket_calculations
    return unless calculations_available?

    calculation_class_full.all
  end

  def calculations_available?
    calculation_class_full.present?
  end

  def calculation_class_full
    "Lotteries::Calculations::#{calculation_class}".safe_constantize
  end
end
