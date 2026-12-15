module UserSettings
  class ApiTokensController < ::ApplicationController
    before_action :authenticate_user!
    after_action :verify_authorized

    # GET /user_settings/api_tokens
    def index
      authorize ::ApiToken
      @api_token = new_api_token
      @api_tokens = current_user.api_tokens.active_first
    end

    # POST /user_settings/api_tokens
    # Renders rather than redirects so the plaintext token is shown once
    # without passing through the session cookie or flash.
    def create
      authorize ::ApiToken
      @api_token = new_api_token
      @api_token.assign_attributes(api_token_params)

      if @api_token.save
        @created_token = @api_token
        @api_token = new_api_token
        status = :created
      else
        status = :unprocessable_content
      end

      @api_tokens = current_user.api_tokens.active_first
      render :index, status: status
    end

    # PATCH /user_settings/api_tokens/:id/revoke
    def revoke
      api_token = current_user.api_tokens.find(params[:id])
      authorize api_token

      api_token.revoke!
      redirect_to user_settings_api_tokens_path, notice: "Revoked \"#{api_token.name}\".", status: :see_other
    end

    private

    def new_api_token
      ::ApiToken.new(user: current_user, expires_in: ::ApiToken::DEFAULT_EXPIRY)
    end

    def api_token_params
      params.expect(api_token: [:name, :expires_in, :access])
    end
  end
end
