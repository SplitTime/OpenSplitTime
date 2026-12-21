class DeleteSimulatedLotteryDrawVersions < ActiveRecord::Migration[8.1]
  # Lottery simulations write real draws and remove them with delete_all after every round. From the day LotteryDraw
  # got PaperTrail until #2418, each simulated draw left a create version, with no whodunnit, for a draw that no longer
  # exists: about 600 versions per simulation on a large lottery. This deletes those versions, only within the time a
  # simulation run was drawing, and keeps every version whose draw still exists or that names who drew it.
  PAPER_TRAIL_ADDED_AT = Time.utc(2026, 12, 14)
  # elapsed_time is saved every few draws, so a run's last draws can come shortly after it
  MARGIN = 2.minutes
  BATCH_SIZE = 10_000

  def up
    windows = simulation_windows
    return say("No simulation runs since LotteryDraw got PaperTrail") if windows.empty?

    junk = windows.map { |window| orphaned_draw_versions.where(created_at: window) }.reduce(:or)
    count = junk.count
    junk.in_batches(of: BATCH_SIZE).delete_all
    say "Deleted #{count} simulated lottery draw versions from #{windows.size} simulation runs"
  end

  def down
    raise ActiveRecord::IrreversibleMigration
  end

  private

  def simulation_windows
    LotterySimulationRun.where(started_at: PAPER_TRAIL_ADDED_AT..).map do |run|
      run.started_at..(run.started_at + (run.elapsed_time || 0).seconds + MARGIN)
    end
  end

  def orphaned_draw_versions
    PaperTrail::Version.where(item_type: "LotteryDraw", event: "create", whodunnit: nil)
                       .where.not(item_id: LotteryDraw.select(:id))
  end
end
