require "rails_helper"

RSpec.describe "MCP list_event_group_efforts" do
  let(:token) { "ost_adminLaptopFixtureToken" }
  let(:auth) { { "Authorization" => "Bearer #{token}" } }
  let(:event_group) { event_groups(:sum) }
  let(:event_100k) { events(:sum_100k) }
  let(:event_55k) { events(:sum_55k) }
  let(:group_efforts) { Effort.where(event_id: [event_100k.id, event_55k.id]) }
  let(:unlinked) { group_efforts.order(:id).first }
  let(:contact_effort) { group_efforts.order(:id).second }

  before do
    host! "localhost"
    unlinked.update_columns(person_id: nil, email: nil, phone: nil, birthdate: nil)
    contact_effort.update_columns(email: "sum.runner@trailmail.net", phone: "3034182296", birthdate: "1988-03-14")
  end

  def call_tool(**arguments)
    post "/mcp",
         params: { jsonrpc: "2.0", id: 1, method: "tools/call",
                   params: { name: "list_event_group_efforts", arguments: } }.to_json,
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

  it "gives the event group, its events, the counts and its efforts with their people" do
    call_tool(event_group_id: event_group.id, limit: 500)

    expect(tool_result["isError"]).to be(false)
    expect(content["event_group"]).to eq("id" => event_group.id, "name" => "SUM", "concealed" => false)
    expect(content["events"].pluck("id")).to contain_exactly(event_100k.id, event_55k.id)
    expect(content).to include("total" => group_efforts.count, "matching" => group_efforts.count,
                               "linked_count" => group_efforts.where.not(person_id: nil).count,
                               "unlinked_count" => group_efforts.where(person_id: nil).count)
    expect(content["efforts"].pluck("id")).to match_array(group_efforts.ids)
    expect(content["efforts"].find { |effort| effort["id"] == unlinked.id })
      .to include("person_id" => nil, "contact_given" => [], "event_id" => unlinked.event_id)
  end

  it "says which contact details an effort holds without showing them" do
    call_tool(event_group_id: event_group.id, limit: 500)

    effort = content["efforts"].find { |entry| entry["id"] == contact_effort.id }
    expect(effort["contact_given"]).to eq(%w[email phone birthdate])
    expect(effort.keys).to include("bib_number", "name", "gender", "age", "location", "status", "checked_in",
                                   "person_id", "created_on")
    expect(response.body).not_to include("trailmail", "3034182296", "1988-03-14")
  end

  it "filters by linked and by event, and pages" do
    call_tool(event_group_id: event_group.id, linked: false)
    expect(content["efforts"].pluck("id")).to eq([unlinked.id])
    expect(content["matching"]).to eq(1)

    call_tool(event_group_id: event_group.id, linked: true, limit: 500)
    expect(content["efforts"].pluck("person_id")).to all(be_present)

    call_tool(event_group_id: event_group.id, event_id: event_55k.id, limit: 500)
    expect(content["efforts"].pluck("event_id").uniq).to eq([event_55k.id])
    expect(content["total"]).to eq(event_55k.efforts.count)

    call_tool(event_group_id: event_group.id, limit: 2, offset: 1)
    expect(content["efforts"].size).to eq(2)
  end

  it "answers an unknown event group or an event from another group with a tool error" do
    call_tool(event_group_id: 999_999_999)
    expect(error_text).to eq("There is no event group 999999999.")

    call_tool(event_group_id: event_group.id, event_id: events(:hardrock_2014).id)
    expect(error_text).to eq("Event #{events(:hardrock_2014).id} is not in event group #{event_group.id}.")
  end

  context "with a user who isn't an admin" do
    let(:token) { "ost_thirdUserFixtureToken" }

    it "refuses" do
      call_tool(event_group_id: event_group.id)

      expect(response).to have_http_status(:unauthorized)
    end
  end
end
