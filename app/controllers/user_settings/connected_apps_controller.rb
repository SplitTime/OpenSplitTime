module UserSettings
  # Disconnecting revokes every token and authorization code the client holds for
  # the user, so its access ends at once and it has to ask for consent again.
  class ConnectedAppsController < ::ApplicationController
    before_action :authenticate_user!
    after_action :verify_authorized

    # GET /user_settings/connected_apps
    def index
      authorize :connected_app
      @connected_apps = ::OauthApplication.connected_for(current_user).order(:name)
    end

    # DELETE /user_settings/connected_apps/:id
    def destroy
      authorize :connected_app
      application = ::OauthApplication.connected_for(current_user).find(params[:id])

      ::OauthApplication.revoke_tokens_and_grants_for(application.id, current_user)
      redirect_to user_settings_connected_apps_path, notice: "Disconnected #{application.name}.", status: :see_other
    end
  end
end
