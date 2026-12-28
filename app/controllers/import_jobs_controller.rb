require "etl"

class ImportJobsController < ApplicationController
  before_action :authenticate_user!
  before_action :set_import_job, only: [:show, :destroy]
  after_action :verify_authorized, only: [:new, :create, :csv_templates]

  # GET /import_jobs
  def index
    render locals: { import_jobs: current_user.import_jobs.most_recent_first.with_attached_files }
  end

  # GET /import_jobs/:id
  def show
  end

  # GET /import_jobs/new
  def new
    @import_job = current_user.import_jobs.new(permitted_params)
    @parent_resource = @import_job.parent # If not found, return 404 before authorization

    authorize @import_job
  end

  # POST /import_jobs
  def create
    @import_job = current_user.import_jobs.new(permitted_params)
    @import_job.status = :waiting
    @parent_resource = @import_job.parent # If not found, return 404 before authorization

    authorize @import_job

    unless @import_job.files.attached?
      flash.now[:danger] = "No file was uploaded. The upload may have failed; please try again."
      render "new", status: :unprocessable_content
      return
    end

    begin
      if @import_job.save
        ::ImportAsyncJob.perform_later(@import_job.id)
        flash[:success] = "Import in progress."
        redirect_to import_jobs_path
      else
        flash.now[:danger] = "Unable to create import job: #{@import_job.errors.full_messages.join(', ')}"
        render "new", status: :unprocessable_content
      end
    rescue Aws::Errors::NoSuchEndpointError => e
      flash.now[:danger] = "Unable to create import job: #{e}"
      @import_job.failed!
      render "new", status: :unprocessable_content
    end
  end

  # DELETE /import_jobs/:id
  def destroy
    unless @import_job.destroy
      flash[:danger] = "Unable to delete import job: #{@import_job.errors.full_messages.join(', ')}"
    end

    redirect_to import_jobs_path(user_id: @user.id)
  end

  # GET /import_jobs/csv_templates
  def csv_templates
    import_job_format = params[:import_job_format].to_sym
    import_job = current_user.import_jobs.new(parent_type: params[:parent_type], parent_id: params[:parent_id],
                                              format: import_job_format)
    parent = import_job.parent || raise(ActiveRecord::RecordNotFound)
    authorize import_job, :new?

    respond_to do |format|
      format.csv do
        csv_template_headers = ::Etl::CsvTemplates.headers(import_job_format, parent)
        csv_template = "#{csv_template_headers.join(',')}\n"
        filename_components = [import_job_format, parent.class.name.underscore, parent.id, "template.csv"]
        filename = filename_components.join("_")

        send_data csv_template, type: "text/csv", filename: filename
      end
    end
  end

  private

  def set_import_job
    @import_job = current_user.import_jobs.find(params[:id])
  end
end
