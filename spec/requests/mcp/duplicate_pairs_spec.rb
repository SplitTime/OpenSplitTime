require "rails_helper"

RSpec.describe "MCP duplicate pair tools" do
  let(:auth) { { "Authorization" => "Bearer ost_adminLaptopFixtureToken" } }
  let(:rachelle) { people(:rachelle_eichmann) }
  let(:finished_first) { people(:finished_first) }
  let(:slow_finisher) { people(:slow_finisher) }
  let(:not_started) { people(:not_started) }
  let(:people_in_pair) { [rachelle, finished_first].sort_by(&:id) }
  let!(:definitive_pair) do
    DuplicatePersonPair.create!(person_a: people_in_pair.first, person_b: people_in_pair.last, tier: :definitive)
  end
  let!(:possible_pair) do
    a, b = [slow_finisher, not_started].sort_by(&:id)
    DuplicatePersonPair.create!(person_a: a, person_b: b, tier: :possible)
  end

  before { host! "localhost" }

  def call_tool(name, **arguments)
    post "/mcp",
         params: { jsonrpc: "2.0", id: 1, method: "tools/call", params: { name: name, arguments: arguments } }.to_json,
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

  describe "list_duplicate_pairs" do
    it "lists pending pairs in review order, with counts by tier" do
      a, b = [people(:alfreda_cruickshank), people(:carmine_adams)].sort_by(&:id)
      DuplicatePersonPair.create!(person_a: a, person_b: b, tier: :strong).dismiss!(users(:admin_user))
      call_tool("list_duplicate_pairs")

      expect(tool_result["isError"]).to be(false)
      expect(content).to include("tier" => nil, "limit" => 25, "offset" => 0,
                                 "pending_counts" => { "definitive" => 1, "strong" => 0, "possible" => 1 })
      expect(content["pairs"].pluck("id")).to eq([definitive_pair.id, possible_pair.id])
      expect(JSON.parse(tool_result.dig("content", 0, "text"))).to eq(content)
    end

    it "describes each pair with a summary of both people and the match flags" do
      call_tool("list_duplicate_pairs", tier: "definitive")

      pair = content["pairs"].sole
      expect(pair.keys).to eq(%w[id tier status person_a person_b same_email same_phone same_birthdate])
      expect(pair["person_a"].keys).to eq(%w[id name gender age location effort_count claimed])
      expect(pair.dig("person_a", "id")).to eq(definitive_pair.person_a_id)
    end

    it "filters by tier and pages with limit and offset" do
      call_tool("list_duplicate_pairs", tier: "possible")
      expect(content["pairs"].pluck("id")).to eq([possible_pair.id])

      call_tool("list_duplicate_pairs", limit: 1, offset: 1)
      expect(content["pairs"].pluck("id")).to eq([possible_pair.id])
    end

    it "leaves out dismissed pairs" do
      possible_pair.dismiss!(users(:admin_user))
      call_tool("list_duplicate_pairs")

      expect(content["pairs"].pluck("id")).to eq([definitive_pair.id])
    end

    it "never includes emails, phone numbers or birthdates" do
      call_tool("list_duplicate_pairs")

      expect(response.body).not_to include(rachelle.email, rachelle.phone, rachelle.birthdate.iso8601,
                                           finished_first.birthdate.iso8601)
    end

    it "refuses arguments outside the schema" do
      call_tool("list_duplicate_pairs", limit: 101)
      expect(tool_result).to include("isError" => true)

      call_tool("list_duplicate_pairs", tier: "likely")
      expect(tool_result).to include("isError" => true)

      call_tool("list_duplicate_pairs", status: "dismissed")
      expect(tool_result).to include("isError" => true)
      expect(tool_result.dig("content", 0, "text")).to include("disallowed additional property")
    end

    it "logs the user, tool and arguments, but no people's data" do
      allow(Rails.logger).to receive(:info)

      call_tool("list_duplicate_pairs", tier: "possible")

      expect(Rails.logger).to have_received(:info).with(
        /\[mcp\] tool=list_duplicate_pairs user_id=#{users(:admin_user).id} token=api_token:\d+ arguments=\{"tier":"possible","limit":25,"offset":0\}/
      )
      expect(Rails.logger).not_to have_received(:info).with(/#{slow_finisher.full_name}/)
    end
  end

  describe "get_duplicate_pair" do
    it "gives both people with their race histories, newest first" do
      call_tool("get_duplicate_pair", id: definitive_pair.id)

      expect(tool_result["isError"]).to be(false)
      expect(content).to include("id" => definitive_pair.id, "tier" => "definitive", "status" => "pending")
      person = content.values_at("person_a", "person_b").find { |entry| entry["id"] == rachelle.id }
      expect(person).to include("name" => "Rachelle Eichmann", "effort_count" => 2, "claimed" => false)
      expect(person["efforts"]).to eq(
        [
          { "event_name" => "Hardrock 2015", "event_date" => "2015-07-10", "age" => 23, "status" => "finished",
            "overall_place" => 13 },
          { "event_name" => "Hardrock 2014", "event_date" => "2014-07-11", "age" => 22, "status" => "finished",
            "overall_place" => 5 },
        ]
      )
    end

    it "gives statuses other than finished without a place" do
      call_tool("get_duplicate_pair", id: possible_pair.id)

      person = content.values_at("person_a", "person_b").find { |entry| entry["id"] == not_started.id }
      expect(person["efforts"].pluck("status")).to all(eq("not_started"))
      expect(person["efforts"].pluck("overall_place")).to all(be_nil)
    end

    it "gives a dismissed pair too" do
      definitive_pair.dismiss!(users(:admin_user))
      call_tool("get_duplicate_pair", id: definitive_pair.id)

      expect(content["status"]).to eq("dismissed")
    end

    it "never includes emails, phone numbers or birthdates" do
      call_tool("get_duplicate_pair", id: definitive_pair.id)

      expect(response.body).not_to include(rachelle.email, rachelle.phone, rachelle.birthdate.iso8601,
                                           finished_first.birthdate.iso8601)
    end

    it "answers an unknown id with a tool error" do
      call_tool("get_duplicate_pair", id: 999_999_999)

      expect(tool_result).to include("isError" => true)
      expect(tool_result.dig("content", 0, "text")).to eq("There is no duplicate pair 999999999.")
    end
  end
end
