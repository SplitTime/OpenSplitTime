require "rails_helper"

RSpec.describe "MCP prompts" do
  let(:auth) { { "Authorization" => "Bearer ost_adminLaptopFixtureToken" } }
  let(:json) { response.parsed_body }

  before { host! "localhost" }

  def rpc(method, params = {})
    post "/mcp",
         params: { jsonrpc: "2.0", id: 1, method: method, params: params }.to_json,
         headers: { "Content-Type" => "application/json",
                    "Accept" => "application/json, text/event-stream",
                    "MCP-Protocol-Version" => "2025-11-25" }.merge(auth)
  end

  def prompt_text
    json.dig("result", "messages", 0, "content", "text")
  end

  it "offers the review_duplicate_pairs prompt, with an optional tier" do
    rpc("prompts/list")

    prompt = json.dig("result", "prompts").sole
    expect(prompt).to include("name" => "review_duplicate_pairs", "title" => "Review duplicate people")
    expect(prompt["arguments"]).to contain_exactly(include("name" => "tier", "required" => false))
  end

  it "gives the procedure as a user message, starting with every tier" do
    rpc("prompts/get", { name: "review_duplicate_pairs" })

    expect(json.dig("result", "messages", 0, "role")).to eq("user")
    expect(prompt_text).to start_with("Help me review OpenSplitTime's duplicate person pairs, starting with the " \
                                      "definitive tier, then strong, then possible.")
    expect(prompt_text).to include("## Procedure", "## Evidence", "## Choosing the survivor", "## Privacy")
  end

  it "starts with the tier asked for" do
    rpc("prompts/get", { name: "review_duplicate_pairs", arguments: { tier: "possible" } })

    expect(prompt_text).to start_with("Help me review OpenSplitTime's duplicate person pairs, starting with the " \
                                      "possible tier.")
  end

  it "ignores a tier it doesn't know" do
    rpc("prompts/get", { name: "review_duplicate_pairs", arguments: { tier: "maybe" } })

    expect(prompt_text).to include("starting with the definitive tier, then strong, then possible.")
  end

  it "needs a token like everything else" do
    auth.clear
    rpc("prompts/list")

    expect(response).to have_http_status(:unauthorized)
  end
end
