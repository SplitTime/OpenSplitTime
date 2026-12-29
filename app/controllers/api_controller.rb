class ApiController < ::ApplicationController
  include Rails::Pagination

  # Clients with a token have no CSRF token to send, and one from a page left open can go stale during a race, so
  # changes made with the login cookie are checked by where they come from.
  skip_forgery_protection
  before_action :verify_request_origin
  before_action :authenticate_user!
  after_action :verify_authorized
  rescue_from ActiveRecord::RecordNotFound, with: :record_not_found_json
  rescue_from JSONAPI::Serializer::UnsupportedIncludeError, with: :unsupported_include

  private

  def permitted_params
    @permitted_params ||= prepared_params[:data]
  end

  def verify_request_origin
    return if request.get? || request.head? || request.authorization.present? || request_from_own_site?

    render json: { errors: ["request origin not allowed"] }, status: :forbidden
  end

  # Browsers say how the site that sent a request relates to ours or, if they are older, only where it came from.
  # Other clients usually say neither.
  def request_from_own_site?
    relation = request.headers["Sec-Fetch-Site"]
    return %w[same-origin none].include?(relation) if relation.present?

    request.origin.nil? || request.origin == request.base_url
  end

  def user_not_authorized
    render json: { errors: ["not authorized"] }, status: :unauthorized
  end

  def unsupported_include(exception)
    render json: {
      errors: [{
        status: "422",
        title: "Unsupported Include",
        detail: exception.message,
        source: { parameter: "include" }
      }]
    }, status: :unprocessable_content
  end

  def live_entry_unavailable(resource)
    { reportText: "Live entry for #{resource.name} is currently unavailable. " \
                  "Please enable live entry access through the admin/settings page." }
  end
end
