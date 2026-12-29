class HistoricalFactsReconcileJob < ApplicationJob
  queue_as :default

  # The hash is made from personal details, so it stays out of the logs.
  self.log_arguments = false

  def perform(parent, current_user:, personal_info_hash:, person_id:)
    set_current_user(current_user: current_user)

    HistoricalFactReconciler.reconcile(parent, personal_info_hash: personal_info_hash, person_id: person_id,
                                               trusted: current_user.admin?)
  end
end
