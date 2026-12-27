module Users
  class OmniauthCallbacksController < Devise::OmniauthCallbacksController
    def google_oauth2
      @user = User.from_omniauth(request.env["omniauth.auth"])

      if @user.persisted?
        sign_in_and_redirect @user, event: :authentication
        set_flash_message(:success, :success, kind: "Google") if is_navigational_format?
      else
        # Removing extra as it can overflow some session stores
        session["devise.google_data"] = request.env["omniauth.auth"].except(:extra)
        redirect_to new_user_registration_url
      end
    end

    def failure
      if params[:strategy] == "google_oauth2" || request.referrer&.include?("google_oauth2")
        kind = "Google"
        reason = params[:error_description]
      else
        kind = "Unknown"
        reason = params[:error_description] || "Unknown Error"
      end

      set_flash_message(:danger, :failure, kind: kind, reason: reason)
      redirect_to new_user_registration_url
    end
  end
end
