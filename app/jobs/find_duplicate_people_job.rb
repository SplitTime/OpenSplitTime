class FindDuplicatePeopleJob < ApplicationJob
  queue_as :default

  def perform
    DuplicatePersonPairScanner.perform
  end
end
