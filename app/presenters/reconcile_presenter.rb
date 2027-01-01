class ReconcilePresenter < BasePresenter
  include ReconcilingPresenter

  PAGE_SIZE = 20

  attr_reader :event_group, :view_context, :after_id

  delegate :available_live?,
           :concealed?,
           :efforts,
           :id,
           :name,
           :organization,
           :scheduled_start_time_local,
           :unreconciled_efforts,
           to: :event_group

  # @param after_id [Integer, nil] the last effort of the page before, for the pages after the first
  # @param only_ids [Array<Integer>, nil] just these efforts, such as those whose rows must be shown again
  def initialize(event_group, view_context, after_id: nil, only_ids: nil)
    @event_group = event_group
    @view_context = view_context
    @current_user = view_context.current_user
    @after_id = after_id
    @only_ids = only_ids
  end

  def active_event
    nil
  end

  def active_widget_card
    :entrants
  end

  def event_group_name
    event_group.name
  end

  def events
    @events ||= event_group.events
  end

  def multiple_events?
    events.size > 1
  end

  def no_persisted_events?
    @no_persisted_events ||= events.none?(&:persisted?)
  end

  def status
    available_live? ? "live" : "not_live"
  end

  # @return [Array<Integer>] efforts to link, and efforts with placeholder names, which stay unlinked
  def unreconciled_counts
    @unreconciled_counts ||= event_group.unreconciled_counts
  end

  def anything_unreconciled?
    unreconciled_counts.sum.positive?
  end

  # The efforts of this page, by last name, then id, each after the last of the page before
  def page_efforts
    @page_efforts ||= begin
      scope = unreconciled_efforts.includes(:event).order(:last_name, :id)
      scope = scope.where(id: only_ids) if only_ids
      scope = scope.where(after_condition) if after_effort
      scope.limit(PAGE_SIZE).to_a
    end
  end

  def next_after_id
    page_efforts.last.id if page_efforts.size == PAGE_SIZE
  end

  def page_records
    page_efforts
  end

  def same_person_path
    view_context.associate_people_event_group_path(event_group)
  end

  def same_person_params(effort, person)
    { ids: { effort.id => person.id } }
  end

  def new_person_path
    view_context.create_people_event_group_path(event_group)
  end

  def new_person_params(effort)
    { effort_ids: [effort.id] }
  end

  def candidate_details(person)
    [view_context.pluralize(person.effort_count.to_i, "effort")]
  end

  private

  attr_reader :current_user, :only_ids

  def after_effort
    return @after_effort if defined?(@after_effort)

    @after_effort = after_id && efforts.find_by(id: after_id)
  end

  def after_condition
    table = Effort.arel_table
    table[:last_name].gt(after_effort.last_name)
                     .or(table[:last_name].eq(after_effort.last_name).and(table[:id].gt(after_effort.id)))
  end
end
