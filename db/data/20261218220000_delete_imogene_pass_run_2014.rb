class DeleteImogenePassRun2014 < ActiveRecord::Migration[8.1]
  # Imogene Pass Run 2014 was uploaded long ago: one year of a decades-old race that publishes its own results, with
  # no contact details on any effort. Its runners, matched to others by name alone, made up a third of the pending
  # duplicate pairs. This removes the event group, its organization, which holds nothing else, and the people it
  # leaves with no efforts, historical facts, lottery entries or claim.
  EVENT_GROUP_ID = 114
  ORGANIZATION_ID = 9

  def up
    # Other databases, such as staging's, number their records differently.
    event_group = EventGroup.find_by(id: EVENT_GROUP_ID)
    return say("Event group #{EVENT_GROUP_ID} is not Imogene here") unless event_group&.name&.match?(/imogene/i)

    organization = Organization.find(ORGANIZATION_ID)
    check_organization(event_group, organization)
    person_ids = event_group.efforts.where.not(person_id: nil).distinct.pluck(:person_id)

    ActiveRecord::Base.transaction do
      event_group.destroy!
      organization.reload.destroy!
      orphans = Person.where(id: person_ids, user_id: nil).where.missing(:efforts, :historical_facts, :lottery_entrants)
      orphan_count = orphans.count
      orphans.find_each(&:destroy!)
      say "Deleted event group #{EVENT_GROUP_ID}, organization #{ORGANIZATION_ID} and #{orphan_count} of " \
          "#{person_ids.size} people"
    end
  end

  def down
    raise ActiveRecord::IrreversibleMigration
  end

  private

  def check_organization(event_group, organization)
    raise "Event group #{EVENT_GROUP_ID} is not in organization #{ORGANIZATION_ID}" \
      unless event_group.organization_id == organization.id
    return unless organization.event_groups.where.not(id: event_group.id).exists? ||
                  organization.historical_facts.exists? || organization.lotteries.exists?

    raise "Organization #{ORGANIZATION_ID} holds more than event group #{EVENT_GROUP_ID}"
  end
end
