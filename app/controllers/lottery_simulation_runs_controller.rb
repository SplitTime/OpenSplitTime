class LotterySimulationRunsController < ApplicationController
  before_action :authenticate_user!
  before_action :set_organization
  before_action :authorize_organization
  before_action :set_lottery
  before_action :set_lottery_simulation_run, only: [:show, :destroy, :cancel]
  after_action :verify_authorized

  # GET /organizations/:organization_id/lotteries/:lottery_id/lottery_simulation_runs
  def index
  end

  # GET /organizations/:organization_id/lotteries/:lottery_id/lottery_simulation_runs/:id
  def show
  end

  # GET /organizations/:organization_id/lotteries/:lottery_id/lottery_simulation_runs/new
  def new
    @lottery_simulation_run = @lottery.simulation_runs.new
  end

  # POST /organizations/:organization_id/lotteries/:lottery_id/lottery_simulation_runs
  def create
    @lottery_simulation_run = @lottery.simulation_runs.new(permitted_params)
    @lottery_simulation_run.status = :waiting

    # The row lock makes a double submit wait for the first request, which then counts as in progress
    @lottery.with_lock do
      if @lottery.simulation_in_progress?
        @lottery_simulation_run.errors.add(:base, "A simulation run is already in progress for this lottery")
      else
        @lottery_simulation_run.save
      end
    end

    if @lottery_simulation_run.persisted?
      ::LotterySimulations::RunnerJob.perform_later(@lottery_simulation_run.id)
      flash[:success] = "Simulation run in progress."
      redirect_to organization_lottery_lottery_simulation_runs_path(@organization, @lottery)
    else
      render "new", status: :unprocessable_content
    end
  end

  # PATCH /organizations/:organization_id/lotteries/:lottery_id/lottery_simulation_runs/:id/cancel
  def cancel
    if @lottery_simulation_run.cancelable?
      @lottery_simulation_run.canceled!
      flash[:success] = "Simulation run canceled."
    else
      flash[:danger] = "Only a waiting or processing simulation run can be canceled."
    end

    redirect_to organization_lottery_lottery_simulation_runs_path(@organization, @lottery)
  end

  # DELETE /organizations/:organization_id/lotteries/:lottery_id/lottery_simulation_runs/:id
  def destroy
    if @lottery_simulation_run.cancelable?
      flash[:danger] = "Cancel the simulation run before deleting it."
    elsif !@lottery_simulation_run.destroy
      flash[:danger] = "Unable to delete simulation run: #{@lottery_simulation_run.errors.full_messages.join(', ')}"
    end

    redirect_to organization_lottery_lottery_simulation_runs_path(@organization, @lottery)
  end

  private

  def authorize_organization
    authorize @organization, policy_class: ::LotterySimulationRunPolicy
  end

  def set_lottery
    @lottery = policy_scope(@organization.lotteries).friendly.find(params[:lottery_id])
  end

  def set_lottery_simulation_run
    @lottery_simulation_run = @lottery.simulation_runs.find(params[:id])
  end

  def set_organization
    @organization = policy_scope(::Organization).friendly.find(params[:organization_id])
  end
end
