namespace :simulate do
  desc "Duplicate an event group as an in-progress race (start time + elapsed H:MM)"
  task :in_progress, [:event_group_id, :start_time, :elapsed, :effort_count] => :environment do |_, args|
    if args.event_group_id.blank? || args.start_time.blank? || args.elapsed.blank?
      abort "Usage: rake simulate:in_progress[event_group_id, start_time, elapsed, effort_count]\n  " \
            "e.g. rake simulate:in_progress[high-lonesome-100, \"2026-07-01 06:00\", 6:30, 40]"
    end

    source_event_group =
      begin
        EventGroup.friendly.find(args.event_group_id)
      rescue ActiveRecord::RecordNotFound
        abort "Event group '#{args.event_group_id}' not found"
      end

    start_time = Time.use_zone(source_event_group.home_time_zone) { Time.zone.parse(args.start_time.to_s) }
    abort "Could not parse start time '#{args.start_time}'" if start_time.nil?

    unless args.elapsed.to_s.match?(/\A\d+(:\d+){0,2}\z/)
      abort "Could not parse elapsed '#{args.elapsed}' (use H:MM, e.g. 6:30)"
    end
    hours, minutes, seconds = args.elapsed.split(":").map(&:to_i)
    elapsed_seconds = hours.hours + minutes.to_i.minutes + seconds.to_i.seconds

    # Named effort_count, not count: Rake::TaskArguments includes Enumerable, so args.count would
    # return the number of arguments (Enumerable#count) rather than this value.
    effort_count = (args.effort_count || 40).to_i

    puts "Simulating '#{source_event_group.name}': start #{start_time}, #{args.elapsed} into the race, " \
         "#{effort_count} runners per event..."
    result = SimulateInProgressEventGroup.perform(source_event_group: source_event_group, start_time: start_time,
                                                  elapsed_seconds: elapsed_seconds, effort_count: effort_count)

    puts "Created '#{result.new_event_group.name}' with #{result.simulated_efforts_count} efforts."
    puts "Setup: #{Rails.application.routes.url_helpers.setup_event_group_path(result.new_event_group)}"
  end

  desc "Stage unreconciled entrants for testing the reconcile page (local only)"
  task :reconcile, [:event_group_id, :per_case] => :environment do |_, args|
    abort "simulate:reconcile runs only in development or test, not #{Rails.env}" unless Rails.env.local?

    if args.event_group_id.blank?
      abort "Usage: rake simulate:reconcile[event_group_id, per_case]\n  " \
            "e.g. rake simulate:reconcile[hardrock-2015, 2]"
    end

    source_event_group =
      begin
        EventGroup.friendly.find(args.event_group_id)
      rescue ActiveRecord::RecordNotFound
        abort "Event group '#{args.event_group_id}' not found"
      end

    result = SimulateReconcileEventGroup.perform(source_event_group:, per_case: (args.per_case || 2).to_i)

    puts "Created '#{result.new_event_group.name}' with #{result.entrants.values.sum(&:size)} unreconciled efforts:"
    result.entrants.each { |kase, names| puts "  #{kase.to_s.humanize}: #{names.join(', ')}" }
    puts "Reconcile: #{Rails.application.routes.url_helpers.reconcile_event_group_path(result.new_event_group)}"
  end

  desc "Add unreconciled historical facts for testing their reconcile page (local only)"
  task :reconcile_facts, [:organization_id, :per_case] => :environment do |_, args|
    abort "simulate:reconcile_facts runs only in development or test, not #{Rails.env}" unless Rails.env.local?

    if args.organization_id.blank?
      abort "Usage: rake simulate:reconcile_facts[organization_id, per_case]\n  " \
            "e.g. rake simulate:reconcile_facts[hardrock, 2]"
    end

    organization =
      begin
        Organization.friendly.find(args.organization_id)
      rescue ActiveRecord::RecordNotFound
        abort "Organization '#{args.organization_id}' not found"
      end

    result = SimulateReconcileHistoricalFacts.perform(organization:, per_case: (args.per_case || 2).to_i)

    puts "Added #{result.facts.size} unreconciled historical facts to '#{organization.name}' " \
         "(comments: \"#{SimulateReconcileHistoricalFacts::COMMENTS}\"):"
    result.runners.each { |kase, names| puts "  #{kase.to_s.humanize}: #{names.join(', ')}" }
    puts "Reconcile: #{Rails.application.routes.url_helpers.reconcile_organization_historical_facts_path(organization)}"
  end
end
