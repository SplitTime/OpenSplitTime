class EventGroupsController < ApplicationController
  before_action :authenticate_user!, except: [:index, :show, :follow, :traffic]
  before_action :set_event_group, except: [:index, :new, :create]
  before_action :redirect_if_no_events,
                only: [:roster, :raw_times, :split_raw_times, :finish_line, :stats, :drop_list, :follow, :traffic]
  after_action :verify_authorized, except: [:index, :show, :follow, :traffic]

  # GET /event_groups
  def index
    @presenter = EventGroupsCollectionPresenter.new(view_context)
    session[:return_to] = event_groups_path

    respond_to do |format|
      format.html
      format.turbo_stream if prepared_params[:page].to_i > 1
    end
  end

  # GET /event_groups/1
  def show
    event = @event_group.first_event

    if event.present?
      redirect_to spread_event_path(event)
    else
      redirect_to setup_event_group_path(@event_group)
    end
  end

  # GET /event_groups/new
  def new
    organization = Organization.friendly.find(params[:organization_id])

    event_group = organization.event_groups.new(home_time_zone: organization.default_home_time_zone)
    authorize event_group

    @presenter = ::EventGroupSetupPresenter.new(event_group, view_context)
  end

  # GET /organizations/1/event_groups/1/edit
  def edit
    organization = Organization.friendly.find(params[:organization_id])

    event_group = organization.event_groups.friendly.find(params[:id])
    authorize event_group

    @presenter = ::EventGroupSetupPresenter.new(event_group, view_context)
  end

  # POST /organizations/1/event_groups
  def create
    @event_group = EventGroup.new(permitted_params)
    authorize @event_group

    if @event_group.save
      redirect_to setup_event_group_path(@event_group)
    else
      @presenter = ::EventGroupSetupPresenter.new(@event_group, view_context)
      render "new", status: :unprocessable_content
    end
  end

  # PATCH /organizations/1/event_groups/1
  def update
    authorize @event_group

    update_with_authorization(@event_group, permitted_params)

    respond_to do |format|
      format.html { redirect_to setup_event_group_path(@event_group) }
      format.turbo_stream { @presenter = EventGroupSetupPresenter.new(@event_group, view_context) }
    end
  end

  # DELETE /organizations/1/event_groups/1
  def destroy
    authorize @event_group

    @event_group.destroy
    flash[:success] = "Event group deleted."
    redirect_to organization_path(@event_group.organization)
  end

  # GET /event_groups/1/setup
  def setup
    authorize @event_group
    @presenter = ::EventGroupSetupPresenter.new(@event_group, view_context)
  end

  # GET /event_groups/1/entrants
  def entrants
    authorize @event_group
    @presenter = ::EventGroupSetupPresenter.new(@event_group, view_context)

    respond_to do |format|
      format.html
      format.turbo_stream { render "entrants", locals: { presenter: @presenter } }
    end
  end

  # GET /event_groups/1/setup_summary
  def setup_summary
    authorize @event_group
    @presenter = ::EventGroupSetupPresenter.new(@event_group, view_context)

    respond_to do |format|
      format.html
      format.turbo_stream
    end
  end

  # GET /event_groups/1/efforts
  def efforts
    authorize @event_group
    @efforts = policy_scope(@event_group.efforts)
               .order(prepared_params[:sort] || :bib_number, :last_name, :first_name)
               .where(prepared_params[:filter])
               .finish_info_subquery

    render partial: "event_groups/finish_line_effort", locals: { efforts: @efforts }
  end

  # GET /event_groups/1/raw_times
  def raw_times
    authorize @event_group
    params[:sort] ||= "-created_at"

    event_group = EventGroup.where(id: @event_group).includes(:efforts, organization: :stewards, events: :splits).first
    @presenter = EventGroupRawTimesPresenter.new(event_group, view_context)
  end

  # GET /event_groups/1/split_raw_times
  def split_raw_times
    authorize @event_group

    event_group = EventGroup.where(id: @event_group).includes(events: :splits).references(events: :splits).first
    @presenter = SplitRawTimesPresenter.new(event_group, prepared_params, current_user)
  end

  # GET /event_groups/1/roster
  def roster
    authorize @event_group

    event_group = EventGroup.where(id: @event_group).includes(organization: :stewards, events: :splits).first
    @presenter = EventGroupRosterPresenter.new(event_group, view_context)
  end

  # GET /event_groups/1/stats
  def stats
    authorize @event_group

    @presenter = EventGroupStatsPresenter.new(@event_group)
  end

  # GET /event_groups/1/drop_list
  def drop_list
    authorize @event_group

    event_group = EventGroup.where(id: @event_group).includes(:organization, events: :efforts).first
    @presenter = EventGroupPresenter.new(event_group, prepared_params, current_user)
  end

  # GET /event_groups/1/finish_line
  def finish_line
    authorize @event_group

    @presenter = EventGroupPresenter.new(@event_group, prepared_params, current_user)
  end

  # GET /event_groups/1/follow
  def follow
    @presenter = EventGroupFollowPresenter.new(@event_group, view_context)

    return unless @presenter.event_group_finished?

    flash[:success] = "#{@presenter.name} is completed."
    redirect_to event_group_path(@event_group)
  end

  # GET /event_groups/1/traffic
  def traffic
    if params[:split_name]
      redirect_to LinkParams.from(request).merge(split_name: nil, parameterized_split_name: params[:split_name]),
                  status: :moved_permanently
    else
      band_width = params[:band_width].present? ? params.delete(:band_width).to_i : nil
      event_group = EventGroup.where(id: @event_group).includes(events: :splits).references(events: :splits).first
      @presenter = EventGroupTrafficPresenter.new(event_group, prepared_params, band_width)
    end
  end

  # GET /event_groups/1/webhooks
  def webhooks
    authorize @event_group

    @presenter = EventGroupWebhooksPresenter.new(@event_group, view_context)
  end

  # PATCH /event_groups/1/generate_webhook_token
  def generate_webhook_token
    authorize @event_group

    @event_group.regenerate_webhook_token

    respond_to do |format|
      format.html { redirect_to setup_summary_event_group_path(@event_group) }
      format.turbo_stream { @presenter = EventGroupSetupPresenter.new(@event_group, view_context) }
    end
  end

  # GET /event_groups/1/reconcile
  def reconcile
    authorize @event_group

    @presenter = ReconcilePresenter.new(@event_group, view_context, after_id: params[:after]&.to_i)
    render partial: "event_groups/reconcile/next_page", locals: { presenter: @presenter } if turbo_frame_request?
  end

  # PATCH /event_groups/1/auto_reconcile
  def auto_reconcile
    authorize @event_group

    EffortsAutoReconcileJob.perform_later(@event_group, current_user: current_user)

    respond_to do |format|
      format.html do
        flash[:success] = "Automatic reconcile has started."
        redirect_to reconcile_event_group_path(@event_group)
      end
      format.turbo_stream do
        flash.now[:success] = "Automatic reconcile has started."
      end
    end
  end

  # PATCH /event_groups/1/associate_people
  def associate_people
    authorize @event_group

    requested = params.fetch(:ids, {}).to_unsafe_h.transform_keys(&:to_i)
    effort_ids = @event_group.unreconciled_efforts.where(id: requested.keys).ids
    response = Interactors::AssignPeopleToEfforts.perform!(requested.slice(*effort_ids))
    respond_to_reconcile(response, requested.keys)
  end

  # POST /event_groups/1/create_people
  def create_people
    authorize @event_group

    requested = Array(params[:effort_ids]).map(&:to_i)
    placeholders, efforts = @event_group.unreconciled_efforts.where(id: requested).partition(&:placeholder_name?)
    response = Interactors::CreatePeopleFromEfforts.perform!(efforts.map(&:id))
    if placeholders.any?
      warning = "No person was created for #{helpers.pluralize(placeholders.size, 'effort')} with a placeholder " \
                "name, such as \"Anonymous Participant\"."
    end
    respond_to_reconcile(response, requested - placeholders.map(&:id), warning:, batch_id: params[:batch_id])
  end

  def connect_service
    authorize @event_group

    @presenter = ::EventGroupSetupPresenter.new(@event_group, view_context)
  end

  # GET /event_groups/1/assign_bibs
  def assign_bibs
    authorize @event_group

    @presenter = ::EventGroupSetupPresenter.new(@event_group, view_context)
  end

  # PATCH /event_groups/1/auto_assign_bibs
  def auto_assign_bibs
    authorize @event_group

    event = @event_group.first_event
    strategy = params[:strategy]
    bib_assignments = ::ComputeBibAssignments.perform(event, strategy)
    response = ::Interactors::BulkSetBibNumbers.perform!(@event_group, bib_assignments)

    set_flash_message(response)
    redirect_to assign_bibs_event_group_path(@event_group)
  end

  # PATCH /event_groups/1/update_bibs
  def update_bibs
    authorize @event_group
    bib_assignments = bib_assignment_hash(params[:event_group])
    response = ::Interactors::BulkSetBibNumbers.perform!(@event_group, bib_assignments)

    if response.successful?
      redirect_to entrants_event_group_path(@event_group)
    else
      set_flash_message(response)
      redirect_to assign_bibs_event_group_path(@event_group)
    end
  end

  # GET /event_groups/1/manage_entrant_photos
  def manage_entrant_photos
    authorize @event_group

    @presenter = ::EventGroupSetupPresenter.new(@event_group, view_context)
  end

  # PATCH /event_groups/1/update_entrant_photos
  def update_entrant_photos
    authorize @event_group

    if update_with_authorization(@event_group, permitted_params)
      flash[:success] = "Photos were attached"
    else
      flash[:danger] = "Photos could not be attached: #{@event_group.errors.full_messages}"
    end

    redirect_to manage_entrant_photos_event_group_path(@event_group)
  end

  # PATCH /event_groups/1/assign_entrant_photos
  def assign_entrant_photos
    authorize @event_group

    response = ::Interactors::AssignEntrantPhotos.perform!(@event_group)
    set_flash_message(response)
    redirect_to manage_entrant_photos_event_group_path(@event_group)
  end

  # DELETE /event_groups/1/delete_entrant_photos?entrant_photo_id=1
  def delete_entrant_photos
    authorize @event_group

    @event_group.entrant_photos.find(params[:entrant_photo_id]).purge_later
    redirect_to manage_entrant_photos_event_group_path(@event_group)
  end

  # DELETE /event_groups/1/delete_photos_from_entrants
  def delete_photos_from_entrants
    authorize @event_group

    @event_group.efforts.photo_assigned.find_each do |effort|
      effort.photo.purge_later
    end

    redirect_to manage_entrant_photos_event_group_path(@event_group)
  end

  # GET /event_groups/1/manage_start_times
  def manage_start_times
    authorize @event_group

    @presenter = ::EventGroupSetupPresenter.new(@event_group, view_context)
  end

  # GET /event_groups/1/manage_start_times_edit_actual
  def manage_start_times_edit_actual
    authorize @event_group

    render partial: "form_start_time_actual", locals: {
      event_id: params[:event_id],
      actual_start_time: params[:actual_start_time]&.to_datetime,
    }
  end

  # PATCH /event_groups/1/set_data_status
  def set_data_status
    authorize @event_group

    UpdateEffortsStatusJob.perform_later(@event_group, current_user: current_user)
    flash.now[:success] = "Data status update has started. This may take a minute for large events."

    respond_to do |format|
      format.html { redirect_to roster_event_group_path(@event_group) }
      format.turbo_stream
    end
  end

  # GET /event_groups/1/start_efforts_form
  def start_efforts_form
    authorize @event_group

    render "start_efforts_form",
           locals: {
             event_group: @event_group,
             effort_count: params[:effort_count],
             scheduled_start_time_local: params[:scheduled_start_time_local].in_time_zone(@event_group.home_time_zone)
           }
  end

  # PATCH /event_groups/1/start_efforts
  def start_efforts
    authorize @event_group

    response = ::Interactors::EnqueueStartEfforts.perform!(
      event_group: @event_group,
      filter: prepared_params[:filter],
      start_time: params[:actual_start_time],
      current_user: current_user,
    )
    level = response.successful? ? :success : :warning

    respond_to do |format|
      format.html do
        flash[level] = response.message
        redirect_to request.referrer
      end
      format.turbo_stream do
        flash.now[level] = response.message
        @presenter = EventGroupRosterPresenter.new(@event_group, view_context)
      end
    end
  end

  # PATCH /event_groups/1/update_all_efforts
  def update_all_efforts
    authorize @event_group

    checked_in = params.expect(efforts: [:checked_in])[:checked_in].to_boolean
    efforts = checked_in ? @event_group.efforts : @event_group.efforts.unstarted
    efforts.bulk_set_checked_in(checked_in)

    redirect_to roster_event_group_path(@event_group)
  end

  # DELETE /event_groups/1/delete_all_efforts
  def delete_all_efforts
    authorize @event_group

    response = Interactors::BulkDestroyEfforts.perform!(::Effort.where(event: @event_group.events))
    set_flash_message(response) unless response.successful?
    redirect_to entrants_event_group_path(@event_group)
  end

  # DELETE /event_groups/1/delete_all_times
  def delete_all_times
    authorize @event_group
    response = Interactors::BulkDeleteEventGroupTimes.perform!(@event_group)
    set_flash_message(response)
    redirect_to setup_event_group_path(@event_group)
  end

  # GET /event_groups/1/export_entrants
  def export_entrants
    authorize @event_group
    efforts = @event_group.efforts.order(:bib_number, :last_name, :first_name)
    builder = CsvBuilder.new(Effort, efforts)

    respond_to do |format|
      format.csv do
        send_data(builder.full_string, type: "text/csv",
                                       filename: "#{@event_group.name.parameterize}-entrants-#{Time.zone.today}.csv")
      end
    end
  end

  # GET /event_groups/1/export_raw_times
  def export_raw_times
    authorize @event_group
    split_name = params[:split_name].to_s.parameterize
    csv_template = params[:csv_template]
    @raw_times = @event_group.raw_times.where(parameterized_split_name: split_name)

    respond_to do |format|
      format.csv do
        csv_stream = render_to_string(partial: csv_template, formats: :csv)
        send_data(csv_stream, type: "text/csv",
                              filename: "#{@event_group.name}-#{split_name}-#{csv_template}-#{Time.zone.today}.csv")
      end
    end
  end

  # DELETE /event_groups/1/delete_duplicate_raw_times
  def delete_duplicate_raw_times
    authorize @event_group

    response = Interactors::DeleteDuplicateRawTimes.perform!(@event_group)
    set_flash_message(response)
    redirect_to raw_times_event_group_path(@event_group)
  end

  private

  # The rows of the efforts asked about go, whether this request or someone else reconciled them; an effort that
  # failed comes back with the error.
  def respond_to_reconcile(response, effort_ids, warning: nil, batch_id: nil)
    unsaved_ids = response.resources[:unsaved].map { |resources| resources[:effort].id }

    respond_to do |format|
      format.turbo_stream do
        flash.now[:warning] = warning
        set_flash_message_now(response) if unsaved_ids.any? || batch_id
        presenter = ReconcilePresenter.new(@event_group, view_context, only_ids: unsaved_ids)
        render "event_groups/reconcile_result",
               locals: { presenter:, removed_ids: effort_ids - unsaved_ids, batch_id: },
               status: unsaved_ids.any? ? :unprocessable_content : :ok
      end
      format.html do
        set_flash_message(response)
        flash[:warning] = [flash[:warning], warning].compact.join("\n") if warning
        redirect_to reconcile_event_group_path(@event_group)
      end
    end
  end

  def bib_assignment_hash(event_group_params)
    event_group_params.to_unsafe_h
                      .select { |key, _| key.include?("bib_for") }
                      .transform_keys { |key| key.delete("^0-9").to_i }
  end

  def redirect_if_no_events
    return unless @event_group.events.none?

    redirect_to setup_event_group_path(@event_group), alert: "No events exist for this event group."
  end

  def set_event_group
    @event_group = policy_scope(EventGroup).friendly.find(params[:id])
    redirect_numeric_to_friendly(@event_group, params[:id])
  rescue ::ActiveRecord::RecordNotFound
    redirect_to "/404"
  end
end
