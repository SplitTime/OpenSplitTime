# This file is copied to spec/ when you run 'rails generate rspec:install'
ENV["RAILS_ENV"] ||= "test"
require File.expand_path("../config/environment", __dir__)
# Prevent database truncation if the environment is production
abort("The Rails environment is running in production mode!") if Rails.env.production?
require "spec_helper"
require "rspec/rails"

# Add additional requires below this line. Rails is not loaded until this point!

require "devise"
require "pundit/rspec"
require "factory_bot_rails"
require "capybara/rspec"
require "strip_attributes/matchers"
require "capitalize_attributes/matchers"
require "json"
require "active_support/core_ext/hash/keys"
require "active_support/inflector"
require "rack/test"
require "webmock/rspec"
require "aws-sdk-s3"
require "aws-sdk-sns"
require "paper_trail/frameworks/rspec"
require "open-uri"

WebMock.disable_net_connect!(allow_localhost: true)

# Requires supporting ruby files with custom matchers and macros, etc, in
# spec/support/ and its subdirectories. Files matching `spec/**/*_spec.rb` are
# run as spec files by default. This means that files in spec/support that end
# in _spec.rb will both be required and run as specs, causing the specs to be
# run twice. It is recommended that you do not name files matching this glob to
# end with _spec.rb. You can configure this pattern with the --pattern
# option on the command line or in ~/.rspec, .rspec or `.rspec-local`.
#
# The following line is provided for convenience purposes. It has the downside
# of increasing the boot-up time by auto-requiring all files in the support
# directory. Alternatively, in the individual `*_spec.rb` files, manually
# require only the support files necessary.
#

Rails.root.glob("spec/support/**/*.rb").each { |f| require f }

# Checks for pending migration and applies them before tests are run.
# If you are not using ActiveRecord, you can remove this line.
ActiveRecord::Migration.maintain_test_schema!

FactoryBot::SyntaxRunner.class_eval do
  include ActionDispatch::TestProcess
end

RSpec.configure do |config|
  config.global_fixtures = [
    :aid_stations,
    :api_tokens,
    :async_tasks,
    :connections,
    :course_groups,
    :crew_passages,
    :course_group_courses,
    :courses,
    :credentials,
    :efforts,
    :event_groups,
    :event_series,
    :event_series_events,
    :events,
    :gating_locations,
    :gating_location_events,
    :historical_facts,
    :lotteries,
    :lottery_divisions,
    :lottery_draws,
    :lottery_entrants,
    :lottery_simulation_runs,
    :lottery_tickets,
    :monetary_donations,
    :notifications,
    :organizations,
    :partners,
    :people,
    :projection_assessment_runs,
    :raw_times,
    :results_categories,
    :results_template_categories,
    :results_templates,
    :split_times,
    :splits,
    :stewardships,
    :subscriptions,
    :users,
  ]

  config.fixture_paths = [Rails.root.join("spec/fixtures").to_s]

  # If you're not using ActiveRecord, or you'd prefer not to run each of your
  # examples within a transaction, remove the following line or assign false
  # instead of true.
  config.use_transactional_fixtures = true

  Warden.test_mode!

  config.after do
    Warden.test_reset!
  end

  # RSpec Rails can automatically mix in different behaviours to your tests
  # based on their file location, for example enabling you to call `get` and
  # `post` in specs under `spec/controllers`.
  #
  # You can disable this behaviour by removing the line below, and instead
  # explicitly tag your specs with their type, e.g.:
  #
  #     RSpec.describe UsersController, :type => :controller do
  #       # ...
  #     end
  #
  # The different available types are documented in the features, such as in
  # https://relishapp.com/rspec/rspec-rails/docs
  config.infer_spec_type_from_file_location!

  # Filter lines from Rails gems in backtraces.
  config.filter_rails_from_backtrace!
  # arbitrary gems may also be filtered via:
  # config.filter_gems_from_backtrace("gem name")

  config.include ActiveSupport::Testing::Assertions
  config.include ActiveSupport::Testing::TimeHelpers

  config.include Capybara::DSL

  config.include FactoryBot::Syntax::Methods

  config.include Devise::Test::ControllerHelpers, type: :controller
  config.include Devise::Test::IntegrationHelpers, type: :system

  config.extend ControllerMacros, type: :controller
  config.include CapybaraLinkHelpers, type: :system

  config.include StripAttributes::Matchers
  config.include CapitalizeAttributes::Matchers
  config.include ::Turbo::FramesHelper

  config.run_all_when_everything_filtered = true

  Aws.config.update(stub_responses: true)
end
