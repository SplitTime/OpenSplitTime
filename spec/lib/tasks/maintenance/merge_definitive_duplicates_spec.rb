require "rails_helper"
require "rake"

RSpec.describe "maintenance:merge_definitive_duplicates", type: :task do
  let(:task_name) { "maintenance:merge_definitive_duplicates" }
  let(:tuan) { people(:tuan_jacobs) }
  let(:major) { people(:major_green) }
  let(:person_ids) { [tuan.id, major.id].sort }

  before do
    Rails.application.load_tasks if Rake::Task.tasks.none? { |t| t.name == task_name }
    Rake::Task[task_name].reenable
    major.update_columns(birthdate: tuan.birthdate)
    DuplicatePersonPair.create!(person_a_id: person_ids.first, person_b_id: person_ids.last, tier: :definitive)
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
      stdout, _stderr = capture_output { Rake::Task[task_name].invoke }
      CSV.parse(stdout, headers: true)
    end
  end

  def capture_output
    original_stdout = $stdout
    original_stderr = $stderr
    $stdout = StringIO.new
    $stderr = StringIO.new
    yield
    [$stdout.string, $stderr.string]
  ensure
    $stdout = original_stdout
    $stderr = original_stderr
  end

  it "writes a CSV of what it would merge without merging" do
    rows = run_task

    expect(rows["action"]).to eq(["would_merge"])
    expect(Person.where(id: person_ids).count).to eq(2)
  end

  it "merges with COMMIT=true" do
    rows = run_task("COMMIT" => "true")

    expect(rows["action"]).to eq(["merged"])
    expect(Person.where(id: person_ids).count).to eq(1)
  end
end
