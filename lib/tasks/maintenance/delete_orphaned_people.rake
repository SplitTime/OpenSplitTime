namespace :maintenance do
  desc "Deletes people with no efforts, facts, entrants or claim (COMMIT=true)"
  task delete_orphaned_people: :environment do
    commit = ENV["COMMIT"] == "true"
    orphaned_people = ::Person.where.missing(:efforts, :historical_facts, :lottery_entrants).where(user_id: nil)
    orphan_count = orphaned_people.count

    puts "Found #{orphan_count} orphaned people"
    next puts("Dry run: nothing was deleted. Set COMMIT=true to delete them.") unless commit

    ActiveJob::Base.logger.silence do
      progress_bar = ::ProgressBar.new(orphan_count)

      orphaned_people.find_each do |person|
        progress_bar.increment!
        person.destroy
      rescue ActiveRecord::ActiveRecordError => e
        puts "Could not destroy person #{person.id}:"
        puts e
      end
    end
  end
end
