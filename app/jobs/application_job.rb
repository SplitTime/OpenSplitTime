class ApplicationJob < ActiveJob::Base
  # Worker threads run many jobs; without this, one job's user would leak into the next
  around_perform do |_job, block|
    previous_user = User.current
    PaperTrail.request(whodunnit: PaperTrail.request.whodunnit) { block.call }
  ensure
    User.current = previous_user
  end

  private

  def set_current_user(options)
    # Do not inline 'user' otherwise the :current_user key
    # will not be removed from the options hash if User.current exists.
    # And this may break objects that test for exclusivity of arguments.
    user = options.delete(:current_user)
    User.current ||= user
    PaperTrail.request.whodunnit ||= User.current&.id
  end
end
