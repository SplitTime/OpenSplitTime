require "rails_helper"

RSpec.describe "MCP search_people tool" do
  let(:auth) { { "Authorization" => "Bearer ost_adminLaptopFixtureToken" } }
  let(:carmine) { people(:carmine_adams) }
  let(:humberto) { people(:humberto_adams) }

  before { host! "localhost" }

  def call_tool(**arguments)
    post "/mcp",
         params: { jsonrpc: "2.0", id: 1, method: "tools/call",
                   params: { name: "search_people", arguments: arguments } }.to_json,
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

  it "finds people whose name contains the query, ordered by name, with the total" do
    call_tool(query: "adams")

    expect(tool_result["isError"]).to be(false)
    expect(content).to include("query" => "adams", "gender" => nil, "state_code" => nil, "limit" => 25,
                               "offset" => 0, "total" => 2)
    expect(content["people"].pluck("name")).to eq(["Carmine Adams", "Humberto Adams"])
    expect(content["people"].first.keys).to eq(
      %w[id name gender age location effort_count historical_fact_count lottery_entrant_count claimed]
    )
  end

  it "narrows by gender and state code" do
    call_tool(query: "adams", state_code: "nm")

    expect(content).to include("state_code" => "NM", "total" => 1)
    expect(content["people"].pluck("id")).to eq([humberto.id])

    call_tool(query: "adams", gender: "female")
    expect(content).to include("total" => 0, "people" => [])
  end

  it "pages with limit and offset, keeping the full total" do
    call_tool(query: "adams", limit: 1, offset: 1)

    expect(content).to include("total" => 2)
    expect(content["people"].pluck("id")).to eq([humberto.id])
  end

  it "finds a garbled name by its characters" do
    carmine.update!(last_name: "Oâ€™Adams")
    call_tool(query: "â€")

    expect(content["people"].pluck("id")).to eq([carmine.id])
  end

  it "refuses a query that is too short once trimmed" do
    call_tool(query: " a ")

    expect(tool_result).to include("isError" => true)
    expect(tool_result.dig("content", 0, "text")).to eq("Search for at least 2 characters of a name.")
  end

  it "never includes emails, phone numbers or birthdates" do
    carmine.update!(email: "carmine@example.com", phone: "3035551234", birthdate: "1980-05-06")
    call_tool(query: "carmine")

    expect(response.body).not_to include("carmine@example.com", "3035551234", "1980-05-06")
  end

  it "logs the call" do
    allow(Rails.logger).to receive(:info).and_call_original
    call_tool(query: "adams", state_code: "nm")

    expect(Rails.logger).to have_received(:info).with(
      /\[mcp\] tool=search_people user_id=#{users(:admin_user).id} token=api_token:\d+ arguments=\{"query":"adams","state_code":"NM","limit":25,"offset":0\}/
    )
  end
end
