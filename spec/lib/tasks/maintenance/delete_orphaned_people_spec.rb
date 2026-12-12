require "rails_helper"
require "rake"

RSpec.describe "maintenance:delete_orphaned_people", type: :task do
  let(:task_name) { "maintenance:delete_orphaned_people" }
  let(:orphan) { people(:alfreda_cruickshank) }
  let(:entrant_only) { people(:antony_grady) }
  let(:claimed_only) { people(:progress_aid4) }
  let(:with_efforts) { people(:tuan_jacobs) }

  before do
    Rails.application.load_tasks if Rake::Task.tasks.none? { |t| t.name == task_name }
    Rake::Task[task_name].reenable

    [orphan, entrant_only, claimed_only].each do |person|
      person.efforts.update_all(person_id: nil)
      person.historical_facts.update_all(person_id: nil)
      person.lottery_entrants.update_all(person_id: nil)
    end
    lottery_entrants(:lottery_entrant_0001).update_columns(person_id: entrant_only.id)
    claimed_only.update_columns(user_id: users(:third_user).id)
  end

  # The task interface is ENV-driven, so the spec must write ENV to exercise it.
  # rubocop:disable-next Rails/EnvironmentVariableAccess
  def with_env(values)
    values.each { |key, value| ENV[key] = value }
    yield
  ensure
    values.each_key { |key| ENV.delete(key) }
  end

  def run_task(env = {})
    with_env(env) do
      original_stdout = $stdout
      $stdout = StringIO.new
      Rake::Task[task_name].invoke
    ensure
      $stdout = original_stdout
    end
  end

  def remaining(*people)
    Person.where(id: people.map(&:id))
  end

  it "deletes nothing on a dry run" do
    expect { run_task }.not_to change(Person, :count)
  end

  context "with COMMIT=true" do
    before { run_task("COMMIT" => "true") }

    it "deletes a person with nothing attached" do
      expect(remaining(orphan)).to be_empty
    end

    it "keeps people with a lottery entrant, a claim or efforts" do
      expect(remaining(entrant_only, claimed_only, with_efforts).count).to eq(3)
    end
  end
end
