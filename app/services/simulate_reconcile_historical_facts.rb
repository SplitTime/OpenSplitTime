# Testing tool, for development and test only: adds unreconciled historical facts to an organization, one runner for
# each case of SimulatedReconcileCases and one more, a runner whose older application gives the email the person has
# while this year's gives a new one. Each runner applies to this year's lottery, and some also have earlier facts.
# The people they could be have past efforts in the organization's events where it has any. Every fact's comments
# mark it as simulated.
class SimulateReconcileHistoricalFacts
  include SimulatedReconcileCases

  FACTS_CASES = [*CASES, :several_years].freeze
  COMMENTS = "Reconcile simulation".freeze
  EARLIER_KINDS = %w[finished dns volunteer_year].freeze

  def self.perform(**)
    new(**).perform
  end

  def initialize(organization:, per_case: 2)
    @organization = organization
    @per_case = per_case
    @runners = Hash.new { |hash, key| hash[key] = [] }
  end

  attr_reader :organization, :runners

  def perform
    raise "SimulateReconcileHistoricalFacts runs only in development or test" unless Rails.env.local?

    ActiveRecord::Base.transaction do
      FACTS_CASES.each { |kase| per_case.times { add_runner(kase, send(kase)) } }
    end
    self
  end

  # @return [Array<HistoricalFact>] the facts this run added
  def facts
    @facts ||= []
  end

  private

  attr_reader :per_case

  def add_runner(kase, attributes, earlier: rand(0..2))
    create_fact(attributes, kind: "lottery_application", year: this_year)
    EARLIER_KINDS.sample(earlier).each do |kind|
      create_fact(attributes, kind:, year: this_year - rand(1..6))
    end
    runners[kase] << [attributes[:first_name], attributes[:last_name]].join(" ")
  end

  def create_fact(attributes, kind:, year:)
    facts << organization.historical_facts.create!(attributes.merge(kind:, year:, comments: COMMENTS))
  end

  # This year's application gives a new email, and an older one the email the person has, so the runner is sure only
  # across their facts
  def several_years
    runner = identity
    create_person(runner.except(:birthdate, :phone), born: runner[:birthdate])
    create_fact(runner.except(:birthdate, :phone), kind: "lottery_application", year: this_year - 2)
    runner.except(:birthdate, :phone).merge(email: fake_email(runner[:first_name], runner[:last_name]))
  end

  def this_year
    Time.zone.today.year
  end

  # The organization's events over a month old, one for each event group, or everyone's when it has none
  def history_events
    @history_events ||= begin
      events = Event.joins(:event_group).where(event_groups: { organization_id: organization.id })
      events = Event.all unless events.exists?
      events.where(scheduled_start_time: ...1.month.ago).order(:scheduled_start_time).to_a.uniq(&:event_group_id)
    end
  end
end
