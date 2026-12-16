require "rails_helper"

RSpec.describe "MCP merge_people tool" do
  let(:token) { "ost_adminLaptopFixtureToken" }
  let(:auth) { { "Authorization" => "Bearer #{token}" } }
  # Carmine has one effort, at the 2015 Hardrock; Alfreda has none, so Carmine survives by default.
  let(:carmine) { people(:carmine_adams) }
  let(:alfreda) { people(:alfreda_cruickshank) }
  let!(:pair) do
    a, b = [carmine, alfreda].sort_by(&:id)
    DuplicatePersonPair.create!(person_a: a, person_b: b, tier: :strong)
  end

  before do
    host! "localhost"
    api_tokens(:admin_laptop).update!(scopes: %w[read write])
    carmine.update_columns(email: "carmine.adams@gmail.com", phone: "3034417700", birthdate: "1996-07-11")
    alfreda.update_columns(email: "alfreda.c@yahoo.com", phone: "7205182230", birthdate: nil)
  end

  def call_tool(**arguments)
    post "/mcp",
         params: { jsonrpc: "2.0", id: 1, method: "tools/call",
                   params: { name: "merge_people", arguments: arguments } }.to_json,
         headers: { "Content-Type" => "application/json",
                    "Accept" => "application/json, text/event-stream",
                    "MCP-Protocol-Version" => "2025-11-25" }.merge(auth)
  end

  def tool_result
    response.parsed_body.fetch("result")
  end

  def content
    tool_result.fetch("structuredContent")
  end

  def error_text
    expect(tool_result).to include("isError" => true)
    tool_result.dig("content", 0, "text")
  end

  it "previews by default, changing nothing" do
    call_tool(pair_id: pair.id)

    expect(tool_result["isError"]).to be(false)
    expect(content.keys).to eq(%w[dry_run survivor other fields moves refusals])
    expect(content).to include("dry_run" => true, "refusals" => [])
    expect(content["survivor"]).to include("id" => carmine.id, "kept_because" => "more_efforts")
    expect(content.dig("other", "id")).to eq(alfreda.id)
    expect(content["fields"].keys).to eq(%w[first_name last_name gender birthdate email phone location])
    expect(content.dig("fields", "first_name")).to include("from" => "survivor", "reason" => "kept", "value" => "Carmine")
    expect(content["moves"]).to include("efforts" => 0, "claim" => false)
    expect(Person.where(id: [carmine.id, alfreda.id]).count).to eq(2)
    expect(pair.reload).to be_pending
  end

  it "describes emails, phones and birthdates without disclosing them" do
    call_tool(pair_id: pair.id)

    expect(content.dig("fields", "email").keys).to eq(%w[from reason last_used present])
    expect(content.dig("fields", "birthdate")).to include("from" => "survivor", "reason" => "kept", "present" => true)
    %w[carmine.adams@gmail.com alfreda.c@yahoo.com 3034417700 7205182230 1996-07-11 gmail yahoo 303 720]
      .each { |private_value| expect(response.body).not_to include(private_value) }
  end

  it "merges with dry_run false, recording the merge on the pair", :versioning do
    call_tool(pair_id: pair.id, dry_run: false)

    expect(content).to include("dry_run" => false, "merged" => true)
    expect(Person.find_by(id: alfreda.id)).to be_nil
    expect(DuplicatePersonPair.find_by(id: pair.id)).to be_nil

    version = PaperTrail::Version.where(item_type: "DuplicatePersonPair", item_id: pair.id).last
    expect(version.changeset["status"]).to eq(%w[pending merged])
    expect(version.whodunnit).to eq(users(:admin_user).id.to_s)
  end

  it "merges two people named by id" do
    call_tool(person_ids: [alfreda.id, carmine.id], dry_run: false)

    expect(content).to include("merged" => true)
    expect(Person.find_by(id: alfreda.id)).to be_nil
  end

  it "keeps the survivor named by survivor_id" do
    call_tool(pair_id: pair.id, survivor_id: alfreda.id, dry_run: false)

    expect(content["survivor"]).to include("id" => alfreda.id, "kept_because" => "chosen")
    expect(Person.find_by(id: carmine.id)).to be_nil
    expect(alfreda.reload.efforts.size).to eq(1)
  end

  it "keeps a field from the record keep names" do
    call_tool(pair_id: pair.id, keep: { last_name: "other" }, dry_run: false)

    expect(content.dig("fields", "last_name")).to include("from" => "other", "reason" => "override",
                                                          "value" => "Cruickshank")
    expect(carmine.reload.last_name).to eq("Cruickshank")
  end

  it "lists refusals in the preview and refuses the merge" do
    carmine.update_columns(user_id: users(:third_user).id)
    alfreda.update_columns(user_id: users(:fourth_user).id)

    call_tool(pair_id: pair.id)
    expect(content["refusals"].sole).to include("are claimed by different users")

    call_tool(pair_id: pair.id, dry_run: false)
    expect(error_text).to start_with("Nothing was merged:")
    expect(Person.where(id: [carmine.id, alfreda.id]).count).to eq(2)
  end

  it "refuses a dismissed pair, giving the person ids to merge them anyway" do
    pair.dismiss!(users(:admin_user))
    call_tool(pair_id: pair.id, dry_run: false)

    expect(error_text).to eq("Duplicate pair #{pair.id} was dismissed as two different people. To merge them " \
                             "anyway, give their person_ids: #{pair.person_a_id} and #{pair.person_b_id}.")
  end

  it "refuses a survivor_id that isn't one of the two" do
    call_tool(pair_id: pair.id, survivor_id: people(:tuan_jacobs).id)

    expect(error_text).to eq("survivor_id must be one of the two people being merged.")
  end

  it "refuses unknown ids and ambiguous arguments" do
    call_tool(pair_id: 999_999_999)
    expect(error_text).to eq("There is no duplicate pair 999999999.")

    call_tool(person_ids: [carmine.id, 999_999_999])
    expect(error_text).to eq("There is no person 999999999.")

    call_tool(pair_id: pair.id, person_ids: [carmine.id, alfreda.id])
    expect(error_text).to eq("Give either pair_id or person_ids, not both.")

    call_tool(person_ids: [carmine.id, carmine.id])
    expect(error_text).to eq("Give a duplicate pair's pair_id, or two different person_ids.")
  end

  context "with a read-only token" do
    before { api_tokens(:admin_laptop).update!(scopes: ["read"]) }

    it "changes nothing and explains how to allow changes" do
      call_tool(pair_id: pair.id, dry_run: false)

      expect(error_text).to start_with("This connection to OpenSplitTime is read-only")
      expect(Person.where(id: [carmine.id, alfreda.id]).count).to eq(2)
    end
  end

  context "with a user who isn't an admin" do
    let(:token) { "ost_thirdUserFixtureToken" }

    before { api_tokens(:third_user_laptop).update!(scopes: %w[read write]) }

    it "refuses" do
      call_tool(pair_id: pair.id, dry_run: false)

      expect(response).to have_http_status(:unauthorized)
      expect(Person.where(id: [carmine.id, alfreda.id]).count).to eq(2)
    end
  end
end
