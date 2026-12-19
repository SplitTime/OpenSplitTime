class LotteriesController < ApplicationController
  # Rails 7.0 is unable to generate a local URL for ActiveStorage using Disk service
  # unless ActiveStorage::Current.url_options is set
  before_action :set_current_url_options, only: [:download_service_form]
  before_action :authenticate_user!, except: [:index, :show, :download_service_form]
  before_action :set_organization
  before_action :authorize_organization, except: [:index, :show, :download_service_form]
  before_action :set_lottery, except: [:index, :new, :create]
  before_action :refuse_during_simulation, only: [:draw, :draw_all, :delete_draws, :delete_entrants, :delete_tickets,
                                                  :generate_entrants, :generate_tickets, :sync_calculations]
  after_action :verify_authorized, except: [:index, :show, :download_service_form]

  # GET /organizations/:organization_id/lotteries
  def index
    @presenter = ::OrganizationPresenter.new(@organization, view_context)
  end

  # GET /organizations/:organization_id/lotteries/:id
  def show
    @presenter = ::LotteryPresenter.new(@lottery, view_context)

    respond_to do |format|
      format.html
      format.turbo_stream
    end
  end

  # GET /organizations/:organization_id/lotteries/new
  def new
    @lottery = @organization.lotteries.new
  end

  # GET /organizations/:organization_id/lotteries/:id/edit
  def edit
  end

  # POST /organizations/:organization_id/lotteries
  def create
    @lottery = @organization.lotteries.new(permitted_params)

    if @lottery.save
      redirect_to setup_organization_lottery_path(@organization, @lottery)
    else
      render "new", status: :unprocessable_content
    end
  end

  # PUT /organizations/:organization_id/lotteries/:id
  # PATCH /organizations/:organization_id/lotteries/:id
  def update
    if @lottery.update(permitted_params)
      redirect_to setup_organization_lottery_path(@organization, @lottery), notice: "Lottery updated"
    else
      render "edit", status: :unprocessable_content
    end
  end

  # DELETE /organizations/:organization_id/lotteries/:id
  def destroy
    if @lottery.destroy
      flash[:success] = "Lottery deleted."
      redirect_to organization_lotteries_path
    else
      flash[:danger] = @lottery.errors.full_messages.join("\n")
      redirect_to organization_lottery_path(@organization, @lottery)
    end
  end

  # GET /organizations/:organization_id/lotteries/:id/calculations
  def calculations
    @presenter = Lotteries::CalculationsPresenter.new(@lottery, view_context)
  end

  # POST /organizations/:organization_id/lotteries/:id/sync_calculations
  def sync_calculations
    setup_error = Lotteries::SyncCalculations.setup_error(@lottery)

    if setup_error
      flash[:danger] = "Sync could not start: #{setup_error}"
    else
      Lotteries::SyncCalculationsJob.perform_later(@lottery, current_user: current_user)
      flash[:success] = "Sync in progress. This page will show a message when it finishes."
    end

    redirect_to setup_organization_lottery_path(@organization, @lottery)
  end

  # GET /organizations/:organization_id/lotteries/:id/draw_tickets
  def draw_tickets
    @presenter = LotteryPresenter.new(@lottery, view_context)
  end

  # GET /organizations/:organization_id/lotteries/:id/setup
  def setup
    @presenter = LotteryPresenter.new(@lottery, view_context)
  end

  # GET /organizations/:organization_id/lotteries/:id/manage_entrants
  def manage_entrants
    @presenter = LotteryPresenter.new(@lottery, view_context)
  end

  # GET /organizations/:organization_id/lotteries/:id/export_entrants
  def export_entrants
    respond_to do |format|
      format.csv do
        export_format = params[:export_format]&.to_sym

        case export_format
        when :all_entrants
          entrants = @lottery.entrants.includes(:division_ranking)
          filename = "#{@lottery.name}-export-all-entrants-#{Time.zone.now.strftime('%Y-%m-%d')}.csv"
          csv_stream = render_to_string(partial: "lotteries/results/all_entrants", formats: :csv,
                                        locals: { records: entrants })

          send_data(csv_stream, type: "text/csv", filename: filename)
        when :in_divisions
          filename = "#{@lottery.name}-export-in-divisions-#{Time.zone.now.strftime('%Y-%m-%d')}.csv"
          csv_stream = render_to_string(partial: "lotteries/results/in_divisions", formats: :csv,
                                        locals: { lottery: @lottery })

          send_data(csv_stream, type: "text/csv", filename: filename)
        when :ultrasignup
          entrants = @lottery.divisions.flat_map(&:accepted_entrants)
          filename = "#{@lottery.name}-export-for-ultrasignup-#{Time.zone.now.strftime('%Y-%m-%d')}.csv"
          csv_stream = render_to_string(partial: "lotteries/results/ultrasignup", formats: :csv,
                                        locals: { records: entrants })

          send_data(csv_stream, type: "text/csv", filename: filename)
        when :ultrasignup_with_waitlist
          # Get accepted and waitlisted entrants in true draw order (by division_rank)
          entrants = @lottery.entrants
                             .includes(:division_ranking)
                             .where(lotteries_division_rankings: { draw_status: [:accepted, :waitlisted] })
                             .ordered
          filename = "#{@lottery.name}-export-for-ultrasignup-with-waitlist-#{Time.zone.now.strftime('%Y-%m-%d')}.csv"
          csv_stream = render_to_string(partial: "lotteries/results/ultrasignup_with_waitlist", formats: :csv,
                                        locals: { records: entrants })

          send_data(csv_stream, type: "text/csv", filename: filename)
        else
          entrants = @lottery.entrants.ordered_for_export.where(prepared_params[:filter])
          builder = ::CsvBuilder.new(::LotteryEntrant, entrants)
          filename = if prepared_params[:filter] == { "id" => "0" }
                       "lottery-entrants-template.csv"
                     else
                       filter_param = prepared_params[:filter].to_param
                       "#{filter_param}-#{builder.model_class_name}-#{Time.zone.now.strftime('%Y-%m-%d')}.csv"
                     end

          send_data(builder.full_string, type: "text/csv", filename: filename)
        end
      end
    end
  end

  # POST /organizations/:organization_id/lotteries/:id/draw
  def draw
    division = @lottery.divisions.find(params[:division_id])
    lottery_draw = division.draw_ticket!

    if lottery_draw.present?
      head :created
    else
      head :no_content
    end
  end

  # POST /organizations/:organization_id/lotteries/:id/draw_all
  def draw_all
    division = @lottery.divisions.find(params[:division_id])
    Lotteries::DrawAllTicketsJob.perform_later(division, current_user: current_user)

    redirect_to draw_tickets_organization_lottery_path(@organization, @lottery),
                notice: "Drawing all remaining tickets for #{division.name}..."
  end

  # DELETE /organizations/:organization_id/lotteries/:id/delete_draws
  def delete_draws
    if @lottery.delete_all_draws! && @lottery.entrants.update_all(withdrawn: false)
      flash[:success] = "Deleted all lottery draws"
    else
      flash[:danger] = "Unable to delete all lottery draws"
    end

    redirect_to setup_organization_lottery_path(@organization, @lottery)
  end

  # DELETE /organizations/:organization_id/lotteries/:id/delete_entrants
  def delete_entrants
    begin
      if @lottery.delete_all_draws! &&
         @lottery.tickets.delete_all &&
         @lottery.divisions.each { |division| division.entrants.delete_all }
        flash[:success] = "Deleted all lottery entrants, tickets, and draws"
      else
        flash[:danger] = "Unable to delete all lottery entrants, tickets, and draws"
      end
    rescue ::ActiveRecord::ActiveRecordError => e
      flash[:danger] = "Unable to delete entrants, tickets, and draws: #{e}"
    end

    redirect_to setup_organization_lottery_path(@organization, @lottery)
  end

  # PATCH /organizations/:organization_id/lotteries/:id/attach_service_form
  def attach_service_form
    service_form = params.dig(:lottery, :service_form)

    if service_form.present?
      if @lottery.service_form.attach(service_form)
        flash[:success] = "Service form was attached"
      else
        flash[:danger] = "An error occurred while attaching service form: #{@lottery_entrant.errors.full_messages}"
      end

      redirect_to setup_organization_lottery_path(@organization, @lottery)
    else
      redirect_to setup_organization_lottery_path(@organization, @lottery),
                  notice: "No service form was specified"
    end
  end

  # GET /organizations/:organization_id/lotteries/:id/download_service_form
  def download_service_form
    if @lottery.service_form.attached?
      redirect_to @lottery.service_form.url(disposition: :attachment), allow_other_host: true
      record_file_download(@lottery.service_form)
    else
      redirect_to setup_organization_lottery_path(@organization, @lottery), notice: "No service form is attached"
    end
  end

  # DELETE /organizations/:organization_id/lotteries/:id/remove_service_form
  def remove_service_form
    @lottery.service_form.purge_later

    redirect_to setup_organization_lottery_path(@organization, @lottery), notice: "Service form was removed"
  end

  # DELETE /organizations/:organization_id/lotteries/:id/delete_tickets
  def delete_tickets
    if @lottery.delete_all_draws! && @lottery.tickets.delete_all
      flash[:success] = "Deleted all lottery tickets and draws"
    else
      flash[:danger] = "Unable to delete all lottery tickets and draws"
    end

    redirect_to setup_organization_lottery_path(@organization, @lottery)
  end

  # POST /organizations/:organization_id/lotteries/:id/generate_entrants
  def generate_entrants
    if @lottery.divisions.present?
      if @lottery.generate_entrants!
        flash[:success] = "Generated lottery entrants"
      else
        flash[:danger] = "Unable to generate lottery entrants"
      end
    else
      flash[:danger] = "Add at least one division first"
    end

    redirect_to setup_organization_lottery_path(@organization, @lottery)
  end

  # POST /organizations/:organization_id/lotteries/:id/generate_tickets
  def generate_tickets
    if @lottery.entrants.present?
      if @lottery.delete_and_insert_tickets!
        flash[:success] = "Generated lottery tickets"
      else
        flash[:danger] = "Unable to generate lottery tickets"
      end
    else
      flash[:danger] = "You need to add entrants first"
    end

    redirect_to setup_organization_lottery_path(@organization, @lottery)
  end

  private

  def authorize_organization
    authorize @organization, policy_class: ::LotteryPolicy
  end

  def set_lottery
    @lottery = policy_scope(@organization.lotteries).friendly.find(params[:id])
  end

  def refuse_during_simulation
    return unless @lottery.simulation_in_progress?

    flash[:danger] = Lottery::SIMULATION_IN_PROGRESS_MESSAGE
    redirect_back_or_to setup_organization_lottery_path(@organization, @lottery)
  end

  def set_organization
    @organization = policy_scope(::Organization).friendly.find(params[:organization_id])
  end
end
