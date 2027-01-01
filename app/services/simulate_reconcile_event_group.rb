# Testing tool, for development and test only: duplicates an event group's events and fills them with unreconciled
# entrants built to land at each level of the reconcile page, alongside the people they could be: sure, likely and
# possible matches, a name change, a shared family email, runners sharing one name, people who hide their names,
# efforts nobody could be and placeholder names. The people have past efforts in earlier event groups. Every identity
# is fabricated.
class SimulateReconcileEventGroup
  include SimulatedReconcileCases

  def self.perform(**)
    new(**).perform
  end

  def initialize(source_event_group:, per_case: 2)
    @source_event_group = source_event_group
    @per_case = per_case
    @entrants = Hash.new { |hash, key| hash[key] = [] }
  end

  attr_reader :new_event_group, :entrants

  def perform
    raise "SimulateReconcileEventGroup runs only in development or test" unless Rails.env.local?

    ActiveRecord::Base.transaction do
      build_event_group
      CASES.each { |kase| per_case.times { add_entrant(kase, send(kase)) } }
    end
    self
  end

  private

  attr_reader :source_event_group, :per_case

  def build_event_group
    duplicate = DuplicateEventGroup.create(existing_id: source_event_group.id, new_name: new_name,
                                           new_start_date: 30.days.from_now.to_date)
    @new_event_group = duplicate.new_event_group
    return if new_event_group&.persisted?

    raise "Could not duplicate event group: #{duplicate.errors.full_messages.to_sentence}"
  end

  def new_name
    base = "#{source_event_group.name} (Reconcile Simulation)"
    names = EventGroup.where("name LIKE ?", "#{EventGroup.sanitize_sql_like(base)}%").pluck(:name)
    number = 1
    number += 1 while names.include?(number == 1 ? base : "#{base} #{number}")
    number == 1 ? base : "#{base} #{number}"
  end

  def add_entrant(kase, attributes)
    events = new_event_group.events.order(:id).to_a
    effort = events[entrants.values.sum(&:size) % events.size].efforts.create!(attributes.merge(bib_number: next_bib))
    entrants[kase] << effort.full_name
  end

  def next_bib
    @next_bib = (@next_bib || 0) + 1
  end
end
