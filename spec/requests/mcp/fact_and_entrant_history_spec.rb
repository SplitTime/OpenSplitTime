require "rails_helper"

RSpec.describe "MCP historical fact and lottery entry history tools", :versioning do
  let(:token) { "ost_adminLaptopFixtureToken" }
  let(:auth) { { "Authorization" => "Bearer #{token}" } }
  let(:admin) { users(:admin_user) }
  let(:rachelle) { people(:rachelle_eichmann) }
  let(:brinda) { people(:brinda_fisher) }
  let(:fact) { historical_facts(:historical_fact_0003) }
  let(:entrant) { lottery_entrants(:lottery_entrant_0001) }

  before do
    host! "localhost"
    rachelle.update_columns(email: "brinda.f@peakpost.org", phone: nil, birthdate: "1983-02-17")
    fact.update_columns(person_id: brinda.id, email: "old.brinda@peakpost.org", phone: nil, birthdate: "1983-02-17",
                        comments: nil)
  end

  def call_tool(name, **arguments)
    post "/mcp",
         params: { jsonrpc: "2.0", id: 1, method: "tools/call", params: { name: name, arguments: arguments } }.to_json,
         headers: { "Content-Type" => "application/json",
                    "Accept" => "application/json, text/event-stream",
                    "MCP-Protocol-Version" => "2025-11-25" }.merge(auth)
  end

  def tool_result
    response.parsed_body.fetch("result") { raise "No result: #{response.body}" }
  end

  def content
    tool_result.fetch("structuredContent")
  end

  def error_text
    expect(tool_result).to include("isError" => true)
    tool_result.dig("content", 0, "text")
  end

  def expect_no_private_values
    expect(response.body).not_to include("peakpost", "1983-02-17", "Jane Fisher", "5550199")
  end

  describe "get_historical_fact_history" do
    # Brinda's fact is reconciled to Rachelle for a while and given a new email and an emergency contact on the way.
    before do
      PaperTrail.request(whodunnit: admin.id.to_s) do
        fact.update!(person: rachelle)
        fact.update!(email: "brinda.f@peakpost.org", comments: "Jane Fisher 303-555-0199")
        fact.update!(person: brinda)
      end
    end

    it "shows the fact's moves between people and its detail changes as tokens, naming its comments only" do
      call_tool("get_historical_fact_history", historical_fact_id: fact.id)

      expect(tool_result["isError"]).to be(false)
      expect(content["historical_fact"]).to eq(
        "id" => fact.id, "exists" => true, "organization_name" => fact.organization.name, "kind" => fact.kind,
        "year" => fact.year, "person_id" => brinda.id,
      )
      expect(content).to include("has_creation" => false, "may_have_gaps" => false)
      expect(content["versions"].pluck("changes").pluck("person_id").compact.pluck("from", "to"))
        .to eq([[brinda.id, rachelle.id], [rachelle.id, brinda.id]])
      expect(content["versions"].pluck("by_user_id")).to all(eq(admin.id))

      detail_change = content["versions"].second
      expect(detail_change["changes"]).to eq(
        "email" => { "from" => "email1", "to" => "email2", "relation" => "different" },
      )
      expect(detail_change["other_fields_changed"]).to eq(["comments"])
      expect(content["tokens"]["email2"]["held_by"]).to include(
        include("person_id" => rachelle.id, "on" => ["person"]),
        include("person_id" => brinda.id, "historical_fact_ids" => [fact.id]),
      )
      expect_no_private_values
    end

    it "numbers tokens as the person's history does, given a person" do
      call_tool("get_person_history", person_id: rachelle.id)
      person_token = content["current"]["email"]

      call_tool("get_historical_fact_history", historical_fact_id: fact.id, person_id: rachelle.id)

      expect(content["versions"].second["changes"]["email"]["to"]).to eq(person_token)
    end

    it "still answers for a fact that has been destroyed" do
      PaperTrail.request(whodunnit: admin.id.to_s) { fact.destroy! }
      call_tool("get_historical_fact_history", historical_fact_id: fact.id)

      expect(content["historical_fact"]).to include("exists" => false, "kind" => fact.kind, "person_id" => nil)
      expect(content["versions"].last).to include("event" => "destroy", "by_user_id" => admin.id)
      expect_no_private_values
    end

    it "answers a fact PaperTrail never saw with a tool error" do
      call_tool("get_historical_fact_history", historical_fact_id: 999_999_999)

      expect(error_text).to eq("There is no historical fact 999999999, and PaperTrail has no record of one.")
    end
  end

  describe "get_lottery_entrant_history" do
    # A sync with no user fills the entry's blank birthdate from Rachelle's record.
    before do
      entrant.update_columns(person_id: rachelle.id, first_name: rachelle.first_name, last_name: rachelle.last_name,
                             birthdate: nil, email: nil, phone: nil)
      entrant.update!(birthdate: rachelle.birthdate)
    end

    it "shows that the entry was given the value later, by no user" do
      call_tool("get_lottery_entrant_history", lottery_entrant_id: entrant.id)

      expect(tool_result["isError"]).to be(false)
      expect(content["lottery_entrant"]).to eq(
        "id" => entrant.id, "exists" => true, "lottery_name" => entrant.lottery.name,
        "division_name" => entrant.division.name, "person_id" => rachelle.id,
      )
      expect(content["versions"].last).to include("event" => "update", "by_user_id" => nil)
      expect(content["versions"].last["changes"]).to eq(
        "birthdate" => { "from" => nil, "to" => "birthdate1", "relation" => nil },
      )
      expect(content["tokens"]["birthdate1"]["held_by"]).to include(
        include("person_id" => rachelle.id, "on" => %w[person lottery_entrant], "lottery_entrant_ids" => [entrant.id]),
      )
      expect_no_private_values
    end

    it "answers an entry PaperTrail never saw with a tool error" do
      call_tool("get_lottery_entrant_history", lottery_entrant_id: 999_999_999)

      expect(error_text).to eq("There is no lottery entry 999999999, and PaperTrail has no record of one.")
    end
  end
end
