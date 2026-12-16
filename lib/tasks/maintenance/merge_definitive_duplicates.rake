namespace :maintenance do
  desc "Merges definitive duplicate people; dry run unless COMMIT=true, LIMIT=n"
  task merge_definitive_duplicates: :environment do
    commit = ENV["COMMIT"] == "true"
    limit = ENV["LIMIT"].presence&.to_i
    counts = Hash.new(0)
    csv = CSV.new($stdout)

    warn(commit ? "Merging definitive duplicate people" : "Dry run: nothing will be merged. Set COMMIT=true to merge.")
    csv << %w[pair_id action reason survivor_id survivor_name survivor_slug target_id target_name target_slug message]

    ActiveJob::Base.logger.silence do
      DuplicatePeople::DefinitiveMerger.perform(commit: commit, limit: limit) do |outcome|
        counts[[outcome.action, outcome.reason].compact.join(": ")] += 1
        csv << [outcome.pair_id, outcome.action, outcome.reason,
                outcome.survivor.id, outcome.survivor.full_name, outcome.survivor.slug,
                outcome.target.id, outcome.target.full_name, outcome.target.slug, outcome.message]
      end
    end

    counts.sort.each { |label, count| warn("#{label}: #{count}") }
  end
end
