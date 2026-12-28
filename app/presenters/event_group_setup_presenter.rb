class EventGroupSetupPresenter < BasePresenter
  include PagyPresenter

  CANDIDATE_SEPARATION_LIMIT = 7.days
  MOSTLY_WITHOUT_CONTACT_SHARE = 0.5

  attr_reader :event_group

  delegate :available_live?,
           :connections,
           :concealed?,
           :first_event,
           :home_time_zone,
           :multiple_events?,
           :name,
           :organization,
           :partners,
           :to_param,
           :unreconciled_efforts,
           :webhook_token,
           :webhook_token?,
           to: :event_group

  def initialize(event_group, view_context)
    @event_group = event_group
    @view_context = view_context
    @params = view_context.prepared_params
  end

  def authorized_fully?
    @authorized_fully ||= current_user.authorized_fully?(event_group)
  end

  def available_courses
    organization.courses
  end

  def candidate_events
    return [] if events.blank?

    (organization.events.select_with_params("").order(scheduled_start_time: :desc) - events)
      .select do |event|
        (event.scheduled_start_time - events.first.scheduled_start_time).abs < CANDIDATE_SEPARATION_LIMIT
      end
  end

  def courses
    events.map(&:course).uniq
  end

  def event_group_efforts
    event_group.efforts.includes(:event)
  end

  def event_group_efforts_count
    @event_group_efforts_count ||= event_group_efforts.count
  end

  # Entrants with no email, phone or birthdate, which auto-reconcile needs to match returning runners
  def efforts_without_contact_count
    @efforts_without_contact_count ||=
      event_group.efforts.where(email: [nil, ""], phone: [nil, ""], birthdate: nil).count
  end

  # Warns only while there is reconciling left to do; an effort with a placeholder name is never reconciled
  def show_contact_details_callout?
    event_group_efforts_count.positive? &&
      efforts_without_contact_count >= event_group_efforts_count * MOSTLY_WITHOUT_CONTACT_SHARE &&
      unreconciled_efforts.select(:first_name, :last_name).any? { |effort| !effort.placeholder_name? }
  end

  # Deleting entrants also deletes their times, so re-importing is suggested only before any are recorded
  def suggest_reimport?
    !event_group.split_times.exists?
  end

  def filtered_efforts
    return @filtered_efforts if defined?(@filtered_efforts)

    scope = event_group_efforts
            .where(filter_hash)
            .search(search_text)
            .order(sort_hash.presence || { bib_number: :asc })

    @pagy, @filtered_efforts = pagy_from_scope(scope, limit: per_page, page: page)
    @filtered_efforts
  end

  def filtered_efforts_count
    @filtered_efforts_count ||= filtered_efforts.size
  end

  def filtered_efforts_total_count
    @filtered_efforts_total_count ||= pagy.count
  end

  def event_group_name
    event_group.name
  end

  def event_group_names
    events.map(&:name).to_sentence(two_words_connector: " and ", last_word_connector: ", and ")
  end

  def events
    @events ||= event_group.events.order(:scheduled_start_time)
  end

  def no_persisted_events?
    @no_persisted_events ||= events.none?(&:persisted?)
  end

  def next_page_url
    view_context.url_for(LinkParams.from(request).merge(page: pagy.next)) if pagy.next
  end

  def organization_name
    organization.name
  end

  def available_connection_services
    Connectors::Service.all
  end

  def existing_connection_services
    existing_service_identifiers.map { |service_identifier| Connectors::Service::BY_IDENTIFIER[service_identifier] }
  end

  def existing_service_identifiers
    @existing_service_identifiers ||=
      Connection.where(destination: event_group)
                .or(Connection.where(destination: event_group.events))
                .distinct.pluck(:service_identifier)
  end

  def service_identifier
    params[:service_identifier]
  end

  def active_event
    nil
  end

  def active_widget_card
    if controller_name == "event_groups" && action_name.in?(%w[setup new])
      :overview
    elsif action_name == "setup_summary"
      :status
    elsif controller_name == "events"
      :events_and_courses
    elsif controller_name == "partners"
      :partners
    elsif controller_name == "gating_locations"
      :gating_locations
    else
      :entrants
    end
  end

  def status
    available_live? ? "live" : "not_live"
  end

  private

  attr_reader :params, :view_context

  delegate :current_user, :request, to: :view_context, private: true

  def pagy
    filtered_efforts
    @pagy
  end
end
