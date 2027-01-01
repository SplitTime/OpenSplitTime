class HistoricalFactsController < ApplicationController
  before_action :authenticate_user!
  before_action :set_organization
  before_action :authorize_organization, policy: :historical_fact
  before_action :set_historical_fact, only: %i[edit update destroy]
  after_action :verify_authorized

  # GET /organizations/1/historical_facts
  def index
    @presenter = ::OrganizationHistoricalFactsPresenter.new(@organization, view_context)
  end

  # GET /organizations/1/historical_facts/new
  def new
    @historical_fact = @organization.historical_facts.new

    render :new, locals: { fact: @historical_fact }
  end

  # GET /organizations/1/historical_facts/1/edit
  def edit
    @historical_fact = @organization.historical_facts.find(params[:id])

    render :edit, locals: { fact: @historical_fact }
  end

  # POST /organizations/1/historical_facts/create
  def create
    @historical_fact = @organization.historical_facts.new(permitted_params)

    if @historical_fact.save
      presenter = ::OrganizationHistoricalFactsPresenter.new(@organization, view_context)
      render :create, locals: { fact: @historical_fact, presenter: presenter }
    else
      render turbo_stream: turbo_stream.replace(
        "form_modal",
        partial: "historical_facts/new_modal",
        locals: { fact: @historical_fact }
      ),
             status: :unprocessable_content
    end
  end

  # PATCH /organizations/1/historical_facts/1/update
  def update
    if @historical_fact.update(permitted_params)
      presenter = ::OrganizationHistoricalFactsPresenter.new(@organization, view_context)
      render :update, locals: { fact: @historical_fact, presenter: presenter }
    else
      render turbo_stream: turbo_stream.replace(
        "form_modal",
        partial: "historical_facts/edit_modal",
        locals: { fact: @historical_fact }
      ),
             status: :unprocessable_content
    end
  end

  # DELETE /organizations/1/historical_facts/1/destroy
  def destroy
    @historical_fact.destroy
  end

  # POST /organizations/1/historical_facts/export_async
  def export_async
    @presenter = ::OrganizationHistoricalFactsPresenter.new(@organization, view_context)
    uri = URI(request.referrer)
    source_url = [uri.path, uri.query].compact.join("?")
    sql_string = @presenter.filtered_historical_facts_unpaginated.to_sql

    export_job = current_user.export_jobs.new(
      controller_name: controller_name,
      resource_class_name: "HistoricalFact",
      source_url: source_url,
      sql_string: sql_string,
      status: :waiting,
    )

    if export_job.save
      ::ExportAsyncJob.perform_later(export_job.id)
      flash[:success] = "Export in progress."
      redirect_to export_jobs_path
    else
      flash[:danger] = "Unable to create export job: #{export_job.errors.full_messages.join(', ')}"
      redirect_to request.referrer || export_jobs_path, status: :unprocessable_content
    end
  end

  # PATCH /organizations/1/historical_facts/auto_reconcile
  def auto_reconcile
    HistoricalFactsAutoReconcileJob.perform_later(@organization, current_user: current_user)
    flash.now[:success] = "Auto reconcile has started."
  end

  # PATCH /organizations/1/historical_facts/associate_people, with ids: { fact_id => person_id }
  def associate_people
    fact_id, person_id = params.fetch(:ids, {}).to_unsafe_h.first
    reconcile_group(fact_id, person_id)
  end

  # POST /organizations/1/historical_facts/create_people, with fact_ids: [fact_id]
  def create_people
    reconcile_group(Array(params[:fact_ids]).first, HistoricalFactMatch::NEW_PERSON)
  end

  # GET /organizations/1/historical_facts/reconcile?historical_fact_id=1
  def reconcile
    fact_id = params[:historical_fact_id].presence
    fact_ids = fact_id && [@organization.historical_facts.find(fact_id).id]
    @presenter = OrganizationHistoricalFactsReconcilePresenter.new(@organization, view_context,
                                                                   after_id: params[:after]&.to_i, fact_ids:)
    render partial: "historical_facts/reconcile/next_page", locals: { presenter: @presenter } if turbo_frame_request?
  end

  private

  # Links the facts that share a fact's personal details to a person, or to a new person, as one group
  def reconcile_group(fact_id, person_id)
    fact = @organization.historical_facts.find_by(id: fact_id)
    match = HistoricalFactMatch.new(@organization, personal_info_hash: fact&.personal_info_hash, person_id: person_id)
    if match.valid?
      HistoricalFactReconciler.reconcile(@organization, personal_info_hash: fact.personal_info_hash,
                                                        person_id: person_id, trusted: current_user.admin?)
    end

    respond_to do |format|
      format.turbo_stream do
        flash.now[:danger] = match.error_message
        presenter = OrganizationHistoricalFactsReconcilePresenter.new(@organization, view_context,
                                                                      fact_ids: [fact&.id].compact)
        render "historical_facts/reconcile_result",
               locals: { presenter:, removed_id: fact_id.to_i, error: match.error_message },
               status: match.valid? ? :ok : :unprocessable_content
      end
      format.html do
        flash[:danger] = match.error_message
        redirect_to reconcile_organization_historical_facts_path(@organization)
      end
    end
  end

  def set_organization
    @organization = Organization.friendly.find(params[:organization_id])
  end

  def authorize_organization
    authorize @organization, policy_class: ::HistoricalFactPolicy
  end

  def set_historical_fact
    @historical_fact = @organization.historical_facts.find(params[:id])
  end
end
