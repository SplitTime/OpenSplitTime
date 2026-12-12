class FindDuplicatePeopleJob < ApplicationJob
  queue_as :default

  def perform
    result = DuplicatePersonPairScanner.perform
    return if result.added.zero?

    AdminMailer.job_report(self.class.name, report_text(result)).deliver_later
  end

  private

  def report_text(result)
    pending_counts = DuplicatePersonPair.pending.group(:tier).count

    <<~TEXT
      The duplicate people scan found #{result.added} new possible duplicate #{'pair'.pluralize(result.added)}.

      Waiting for review:
      #{DuplicatePersonPair.tiers.keys.map { |tier| "#{tier.titleize}: #{pending_counts.fetch(tier, 0)}" }.join("\n")}

      Review them at #{Rails.application.routes.url_helpers.admin_duplicate_person_pairs_url(**ActionMailer::Base.default_url_options)}
    TEXT
  end
end
