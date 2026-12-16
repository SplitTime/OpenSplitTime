class AccountSecurityMailer < ApplicationMailer
  # @param api_token [ApiToken] the token just created
  def api_token_created(api_token)
    @api_token = api_token
    @user = api_token.user
    mail(to: @user.email, subject: "New API token on your OpenSplitTime account")
  end

  # @param user [User] the user who chose Allow on the OAuth consent screen
  # @param application [OauthApplication] the client the user allowed
  # @param loopback [Boolean] whether the client finished connecting on the user's own computer, as Claude Code does
  # @param write [Boolean] whether the user let the client make changes
  def app_connected(user, application, loopback:, write: false)
    @user = user
    @application = application
    @loopback = loopback
    @write = write
    mail(to: @user.email, subject: "New app connected to your OpenSplitTime account")
  end
end
