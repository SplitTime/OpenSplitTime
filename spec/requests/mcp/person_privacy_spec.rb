require "rails_helper"

RSpec.describe "MCP set_person_privacy tool", :versioning do
  let(:token) { "ost_adminLaptopFixtureToken" }
  let(:auth) { { "Authorization" => "Bearer #{token}" } }
  let(:admin) { users(:admin_user) }
  let(:person) { people(:rachelle_eichmann) }

  before do
    host! "localhost"
    api_tokens(:admin_laptop).update!(scopes: %w[read write])
    person.update_columns(email: "rachelle.runs@trailmail.net", phone: "3034180001")
  end

  def call_tool(**arguments)
    post "/mcp",
         params: { jsonrpc: "2.0", id: 1, method: "tools/call",
                   params: { name: "set_person_privacy", arguments: arguments } }.to_json,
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

  it "previews how public pages would show the person, changing nothing" do
    call_tool(person_id: person.id, obscure_name: true, hide_age: true)

    expect(content).to include(
      "dry_run" => true,
      "flags" => { "obscure_name" => { "from" => false, "to" => true }, "hide_age" => { "from" => false, "to" => true } },
      "public" => { "name" => "R. E.", "age_shown" => false }
    )
    expect(content.dig("person", "id")).to eq(person.id)
    expect(person.reload).to have_attributes(obscure_name: false, hide_age: false)
    expect(response.body).not_to include("trailmail", "3034180001")
  end

  it "sets the flags, records who did it and takes the name out of the slug" do
    call_tool(person_id: person.id, obscure_name: true, hide_age: true, dry_run: false)

    expect(content).to include("dry_run" => false, "public" => { "name" => "R. E.", "age_shown" => false })
    expect(person.reload).to have_attributes(obscure_name: true, hide_age: true)
    expect(person.slug).not_to include("rachelle")
    expect(person.versions.last.whodunnit).to eq(admin.id.to_s)
  end

  it "changes only the flag given" do
    call_tool(person_id: person.id, hide_age: true, dry_run: false)

    expect(content["flags"].keys).to eq(["hide_age"])
    expect(content["public"]).to eq("name" => "Rachelle Eichmann", "age_shown" => false)
    expect(person.reload).to have_attributes(obscure_name: false, hide_age: true)
  end

  context "when a user has claimed the person" do
    before { person.update_columns(user_id: users(:third_user).id, obscure_name: true) }

    it "turns a flag on" do
      call_tool(person_id: person.id, hide_age: true, dry_run: false)

      expect(person.reload.hide_age).to be(true)
    end

    it "refuses to turn one off" do
      call_tool(person_id: person.id, obscure_name: false, dry_run: false)

      expect(error_text).to include("claimed by a user", "obscure_name can't be turned off")
      expect(person.reload.obscure_name).to be(true)
    end
  end

  it "refuses a call with neither flag" do
    call_tool(person_id: person.id)

    expect(error_text).to include("Give obscure_name, hide_age or both")
  end

  it "refuses an unknown person" do
    call_tool(person_id: 999_999_999, obscure_name: true)

    expect(error_text).to include("There is no person 999999999")
  end

  it "changes nothing with a read-only token" do
    api_tokens(:admin_laptop).update!(scopes: ["read"])

    call_tool(person_id: person.id, obscure_name: true, dry_run: false)

    expect(error_text).to include("read-only")
    expect(person.reload.obscure_name).to be(false)
  end
end
