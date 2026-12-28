class ApplicationController < ActionController::Base
  include ::Pundit::Authorization
  include ::Turbo::Redirection
  include Pagy::Method

  BOT_USER_AGENT_REGEX = /meta-externalagent|facebookexternalhit|WhatsApp|Twitterbot|Googlebot/i

  # Prevent CSRF attacks by raising an exception.
  # For APIs, you may want to use :null_session instead.
  protect_from_forgery with: :exception
  before_action :configure_permitted_parameters, if: :devise_controller?
  before_action :set_current_user
  before_action :set_paper_trail_whodunnit
  before_action :sample_requests_for_scout_apm
  before_action :skip_session_for_bots
  after_action :store_user_location!, if: :storable_location?
  helper_method :prepared_params

  rescue_from ::Pundit::NotAuthorizedError, with: :user_not_authorized
  rescue_from ::ActionController::UnknownFormat, with: :not_acceptable_head

  impersonates :user

  def process_action(*args)
    super
  rescue ::ActionDispatch::Http::MimeNegotiation::InvalidType
    head :not_acceptable
  end

  def record_file_download(attachment)
    ::Analytics::FileDownload.create(
      user: current_user,
      record: attachment.record,
      name: attachment.name,
      filename: attachment.filename,
      byte_size: attachment.byte_size,
    )
  end

  def route_not_found
    raise ::ActionController::RoutingError, "Route does not exist"
  end

  protected

  def after_sign_in_path_for(resource)
    (stored_location_for(resource) if pending_oauth_authorization_path) ||
      request.env["omniauth.origin"] ||
      stored_location_for(resource) ||
      (devise_controller? ? root_path : request.referrer) ||
      root_path
  end

  # The OAuth authorize step a signed-out user was sent away from, if that's where
  # they should return after signing in. Read without consuming it.
  def pending_oauth_authorization_path
    path = session["user_return_to"]
    path if path.is_a?(String) && path.start_with?("#{oauth_authorization_path}?")
  end

  def after_sign_out_path_for(resource)
    stored_location_for(resource) || request.referrer || root_path
  end

  private

  def configure_permitted_parameters
    devise_parameter_sanitizer.permit(:sign_up, keys: [:first_name, :last_name, :email])
    devise_parameter_sanitizer.permit(:account_update, keys: [:first_name, :last_name, :email])
  end

  # It's important that the location is NOT stored if:
  # - The request method is not GET (non idempotent)
  # - The request is handled by a Devise controller such as Devise::SessionsController as that could cause an
  #    infinite redirect loop.
  # - The request is an Ajax request as this can lead to very unexpected behaviour.
  def storable_location?
    request.get? && is_navigational_format? && !devise_controller? && !request.xhr?
  end

  def store_user_location!
    store_location_for(:user, request.fullpath)
  end

  def prepared_params
    @prepared_params ||= PreparedParams.new(params, params_class&.permitted, params_class&.permitted_query)
  end

  def permitted_params
    @permitted_params ||= params_class.strong_params(controller_class.model_name.param_key, params)
  end

  # Like record.update(attributes), but authorizes again once the attributes are assigned, so that
  # a changed parent id can't move the record somewhere the user isn't authorized to edit.
  def update_with_authorization(record, attributes)
    record.with_transaction_returning_status do
      record.assign_attributes(attributes)
      authorize record, :update?
      record.save
    end
  end

  def params_class
    @params_class ||= "#{controller_class}Parameters".safe_constantize
  end

  def policy_class
    @policy_class ||= "#{controller_class}Policy".safe_constantize
  end

  def controller_class
    controller_class_name.camelcase.safe_constantize || controller_class_full_name.camelcase.safe_constantize
  end

  def controller_class_name
    params[:controller].split("/").last.to_s.singularize
  end

  def controller_class_full_name
    params[:controller].to_s.singularize
  end

  def internal_server_error_json
    render json: { errors: ["internal server error"] }, status: :internal_server_error
  end

  def not_acceptable_head
    head :not_acceptable
  end

  def record_not_found_json
    render json: { errors: ["record not found"] }, status: :not_found
  end

  def unprocessable_content_json
    render json: { errors: ["unprocessable content"] }, status: :unprocessable_content
  end

  def user_not_authorized
    flash[:alert] = "Access denied."
    redirect_to(safe_referrer || root_path)
  end

  # Returns request.referrer only when it points at our own host, otherwise nil.
  # Prevents ActionController::Redirecting::OpenRedirectError (a 500) when a user
  # arrives from an external origin such as accounts.google.com after OAuth sign-in.
  def safe_referrer
    referrer = request.referrer
    return if referrer.blank?

    URI(referrer).host == request.host ? referrer : nil
  rescue URI::InvalidURIError
    nil
  end

  def set_current_url_options
    ::ActiveStorage::Current.url_options = { host: OstConfig.full_uri } if Rails.env.local?
  end

  def set_current_user
    User.current = current_user
  end

  def set_flash_message(response)
    if response.successful?
      flash[:success] = [flash[:success], response.message].compact.join("\n").presence
    else
      flash[:warning] = [flash[:warning], response.message_with_error_report].compact.join("\n").presence
    end
  end

  def set_flash_message_now(response)
    if response.successful?
      flash.now[:success] = [flash.now[:success], response.message].compact.join("\n").presence
    else
      flash.now[:warning] = [flash.now[:warning], response.message_with_error_report].compact.join("\n").presence
    end
  end

  def sample_requests_for_scout_apm
    return unless request.user_agent.to_s.match?(BOT_USER_AGENT_REGEX) || rand > ::OstConfig.scout_apm_sample_rate

    ::ScoutApm::Transaction.ignore!
  end

  def jsonapi_error_object(record)
    { title: "#{record.class} could not be #{past_tense[action_name]}",
      detail: { attributes: record.attributes.compact.transform_keys { |key| key.camelize(:lower) },
                messages: record.errors.full_messages } }
  end

  def child_records_error_object(record, child_record_model)
    klass = record.class
    child_records = record.send(child_record_model)
    human_child_model_name = child_record_model.to_s.humanize(capitalize: false)
    { title: "#{klass} could not be #{past_tense[action_name]}",
      detail: { messages: ["A #{klass} can be deleted only if it has no associated #{human_child_model_name}. " \
                           "This #{klass} has #{child_records.size} associated #{human_child_model_name}, including " \
                           "#{child_records.first(20).join(', ')}"] } }
  end

  def redirect_numeric_to_friendly(resource, id_param)
    return unless request.request_method_symbol == :get && resource.friendly_id != id_param

    redirect_to LinkParams.from(request).merge(id: resource.friendly_id), status: :moved_permanently
  end

  def skip_session_for_bots
    ua = request.user_agent.to_s
    request.session_options[:skip] = true if ua.match?(BOT_USER_AGENT_REGEX)
  end

  # This should really be a helper method
  def past_tense
    result = {
      create: :created,
      update: :updated,
      destroy: :destroyed
    }.with_indifferent_access
    result.default = :saved
    result
  end
end
