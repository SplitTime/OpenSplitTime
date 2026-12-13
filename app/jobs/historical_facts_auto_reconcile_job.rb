class HistoricalFactsAutoReconcileJob < ApplicationJob
  include FlashBroadcastable

  queue_as :default

  def perform(parent, current_user:)
    set_current_user(current_user: current_user)

    report = HistoricalFactAutoReconciler.reconcile(parent)
    broadcast_flash(parent, message: report)
    Turbo::StreamsChannel.broadcast_refresh_to(parent)
  end
end
