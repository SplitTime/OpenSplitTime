module Oauth
  # Doorkeeper's sign-in and consent step, in OST's layout. After Doorkeeper's own
  # sign-in check, and before any consent is shown or recorded, it refuses:
  #
  # - an admin impersonating another user, whose consent would mint tokens owned by
  #   that user and outliving the impersonation;
  # - a user the MCP endpoint won't serve (non-admins, for now), so no token is
  #   issued that /mcp would only answer with 401, which a client takes as a cue to
  #   ask for consent again;
  # - any `resource` other than the MCP endpoint (RFC 8707).
  #
  # Then it resolves the client's Client ID Metadata Document. This signed-in step
  # is the only place OST fetches one: the public token and revoke endpoints only
  # look up clients already resolved here.
  #
  # The user, not the client, decides whether a connection can write: the consent
  # screen has a checkbox, ticked when the client asked for write, and the granted
  # scopes follow it. RFC 6749 lets the token carry scopes other than those
  # requested, and the token response names them.
  class AuthorizationsController < ::Doorkeeper::AuthorizationsController
    layout "application"

    before_action :refuse_impersonation, :refuse_unserved_user, :refuse_other_resources,
                  :resolve_client_metadata_document, only: [:new, :create]

    private

    # Adds the issuer to every redirect back to the client (RFC 9207), so a client
    # talking to several authorization servers can tell which one answered.
    def redirect_or_render(auth)
      return super unless auth.redirectable? && !pre_auth.form_post_response?

      uri = URI.parse(auth.redirect_uri)
      return super if uri.fragment.present?

      with_issuer = ::Doorkeeper::OAuth::Authorization::URIBuilder.uri_with_query(auth.redirect_uri,
                                                                                  "iss" => request.base_url)
      redirect_to with_issuer, allow_other_host: true
    end

    # Runs only on Allow, so Deny, the code exchange, and refreshes send nothing.
    def after_successful_authorization(context)
      super
      loopback = ::OauthApplication.loopback_redirect?(::URI.parse(pre_auth.redirect_uri))
      ::AccountSecurityMailer.app_connected(current_user, pre_auth.client.application,
                                            loopback: loopback, write: pre_auth.scopes.exists?("write")).deliver_later
    end

    # Doorkeeper builds the authorization from these, so on Allow the scope is the one the user chose.
    def pre_auth_params
      permitted = super
      permitted[:scope] = granted_scope(permitted[:scope]) if action_name == "create"
      permitted
    end

    # @param requested [String, nil] the scopes the consent form carried, space-separated
    # @return [String]
    def granted_scope(requested)
      scopes = requested.to_s.split - ["write"]
      scopes |= ["read"]
      scopes << "write" if params[:allow_write] == "1"
      scopes.join(" ")
    end

    def refuse_impersonation
      return if true_user == current_user

      render_unavailable "Stop impersonating to connect an app",
                         "Apps can only be connected by users signed in as themselves."
    end

    def refuse_unserved_user
      return if current_user.admin?

      render_unavailable "Connecting apps isn't available yet",
                         "Connecting apps to OpenSplitTime is limited to administrators for now."
    end

    def refuse_other_resources
      resource = params[:resource]
      return if resource.blank? || ::Oauth::McpResource.matches?(resource, request)

      render_unavailable "This connection can't be made",
                         "The app asked for access to something other than OpenSplitTime's MCP server. " \
                         "Try connecting again with #{::Oauth::McpResource.url(request)} as the server URL.",
                         status: :bad_request
    end

    # A document that can't be fetched right now gets a 503 so the user can retry.
    # One that was fetched but can't be used falls through to Doorkeeper, which
    # answers invalid_client because no such client exists.
    def resolve_client_metadata_document
      client_id = params[:client_id]
      return unless ::Oauth::ClientIdMetadataDocument.client_id?(client_id)

      document = ::Oauth::ClientIdMetadataDocument.new(client_id)
      return if document.application || document.failure != :unreachable

      render_unavailable "Couldn't reach #{URI.parse(client_id).host}",
                         "OpenSplitTime couldn't look up the app that's asking to connect. " \
                         "Please try again in a few minutes.",
                         status: :service_unavailable
    end

    def render_unavailable(title, message, status: :forbidden)
      render "oauth/authorizations/unavailable", locals: { title: title, message: message }, status: status
    end
  end
end
