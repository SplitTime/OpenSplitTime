module Webhooks
  class RaceresultController < ApplicationController
    skip_before_action :verify_authenticity_token

    def receive
      @event_group = EventGroup.friendly.find(params[:event_group_name])
      return head :unauthorized unless valid_token?

      record = JSON.parse(request.raw_post)
      return render json: { error: "No data" }, status: :bad_request if record.blank?

      response = Interactors::Webhooks::ProcessRaceresultWebhook.call(
        event_group: @event_group, record: record
      )

      if response.successful?
        head :created
      else
        render json: { errors: response.errors }, status: :unprocessable_content
      end
    rescue JSON::ParserError
      render json: { error: "Invalid JSON" }, status: :unprocessable_content
    end

    private

    # Without the presence check, a request with no token would match an event group that has none.
    def valid_token?
      token = @event_group.webhook_token
      token.present? && ActiveSupport::SecurityUtils.secure_compare(token, params[:token].to_s)
    end
  end
end
