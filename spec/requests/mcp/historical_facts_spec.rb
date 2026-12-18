require "rails_helper"

RSpec.describe "MCP get_historical_facts tool" do
  let(:auth) { { "Authorization" => "Bearer ost_adminLaptopFixtureToken" } }
  let(:carmine) { people(:carmine_adams) }
  let(:ever_finished) { historical_facts(:historical_fact_0003) }
  let(:previous_name) { historical_facts(:historical_fact_0004) }
  let(:emergency_contact) { historical_facts(:historical_fact_0007) }
  let(:legacy_division) { historical_facts(:historical_fact_0009) }

  before do
    host! "localhost"
    ever_finished.update_columns(kind: HistoricalFact.kinds[:ever_finished], comments: "no", year: 2025)
    previous_name.update_columns(kind: HistoricalFact.kinds[:previous_name], comments: "Carmine Adamson", year: 2025)
  end

  def call_tool(**arguments)
    post "/mcp",
         params: { jsonrpc: "2.0", id: 1, method: "tools/call",
                   params: { name: "get_historical_facts", arguments: arguments } }.to_json,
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

  def fact(record)
    content["historical_facts"].find { |entry| entry["id"] == record.id }
  end

  it "gives each fact with the name, gender and location it was given with, newest year first" do
    call_tool(person_id: carmine.id)

    expect(tool_result["isError"]).to be(false)
    expect(content["person"]).to include("id" => carmine.id, "name" => "Carmine Adams")
    expect(content["historical_facts"].pluck("year")).to eq(content["historical_facts"].pluck("year").sort.reverse)
    expect(fact(ever_finished)).to eq(
      "id" => ever_finished.id, "organization_name" => "Hardrock", "kind" => "ever_finished", "year" => 2025,
      "quantity" => nil, "first_name" => "Carmine", "last_name" => "Adams", "gender" => "male",
      "location" => "Kassulkemouth, WA", "comment" => "no", "comment_withheld" => false
    )
  end

  it "shows the comments of kinds on the allowlist" do
    call_tool(person_id: carmine.id)

    expect(fact(previous_name)).to include("comment" => "Carmine Adamson", "comment_withheld" => false)
    expect(fact(legacy_division)).to include("kind" => "lottery_division_legacy", "comment" => "Else")
  end

  it "withholds other comments, and never gives an email, phone, birthdate or address" do
    call_tool(person_id: carmine.id)

    expect(fact(emergency_contact)).to include("kind" => "emergency_contact", "comment" => nil,
                                               "comment_withheld" => true)
    expect(response.body).not_to include("Sarai Klein", "280-567-7592", "jarod@millermoore.com", "9526029499",
                                         "1997-05-25", "2575 Mariela Brook")
  end

  context "when the person's name is hidden from the user" do
    before do
      allow(DuplicatePeople::RecordHistory).to receive(:privacy).and_return(names_hidden: true, age_hidden: false)
    end

    it "leaves out the names and the previous names" do
      call_tool(person_id: carmine.id)

      expect(fact(ever_finished)).to include("first_name" => nil, "last_name" => nil, "comment" => "no")
      expect(fact(previous_name)).to include("first_name" => nil, "comment" => nil, "comment_withheld" => true)
      expect(response.body).not_to include("Adamson")
    end
  end

  it "says when there is no such person" do
    call_tool(person_id: 999_999_999)

    expect(tool_result).to include("isError" => true)
    expect(tool_result.dig("content", 0, "text")).to eq("There is no person 999999999.")
  end
end
