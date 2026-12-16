class PeopleController < ApplicationController
  before_action :authenticate_user!, except: [:index, :show]
  before_action :set_person, except: [:index]
  after_action :verify_authorized, except: [:index, :show]

  def index
    # Sort will destroy fuzzy match ranking, so don't automatically
    # set it if a search param exists
    params[:sort] ||= "last_name,first_name" if prepared_params[:search].blank?

    people_scope = policy_class::Scope.new(current_user, controller_class).viewable.with_age_and_effort_count
    people_scope = people_scope.search(prepared_params[:search])
    people_scope = people_scope.order(prepared_params[:sort_text]) if prepared_params[:sort_text].present?

    @presenter = PeopleCollectionPresenter.new(people_scope, view_context)
    session[:return_to] = people_path

    respond_to do |format|
      format.html
      # Only the "Show More" pager (which carries a page param) wants the append-rows stream. A Turbo
      # request without a page — e.g. the GET that follows a delete redirect, which inherits the
      # turbo-stream Accept header — falls through to the full HTML page so Turbo does a real navigation.
      format.turbo_stream if params[:page].present?
    end
  end

  def show
    @presenter = PersonPresenter.new(@person, view_context)
  end

  def edit
    authorize @person
  end

  def update
    authorize @person

    if @person.update(permitted_params)
      redirect_to @person
    else
      render "edit", status: :unprocessable_content
    end
  end

  def destroy
    authorize @person
    @person.destroy

    # 303 See Other so Turbo follows the redirect with a GET after the DELETE (a 302 is refetched as DELETE).
    redirect_to people_path, status: :see_other
  end

  def avatar_claim
    authorize @person

    @person.update(claimant: current_user)
    redirect_to @person
  end

  def merge
    authorize @person
    @person_merge = PersonMergeView.new(@person, params[:proposed_match])
    return unless @person_merge.proposed_match.nil?

    flash[:success] = "No potential matches detected."
    redirect_to person_path(@person)
  end

  def combine
    authorize @person
    target = Person.friendly.find(params[:target_id])
    response = Interactors::MergePeople.perform!(@person, target, user: current_user)
    set_flash_message(response)
    redirect_to url_from(params[:return_to]) || person_path(@person)
  end

  private

  def set_person
    @person = policy_scope(Person).friendly.find(params[:id])
    redirect_numeric_to_friendly(@person, params[:id])
  end
end
