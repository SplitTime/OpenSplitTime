require "rails_helper"

RSpec.describe "MCP person and effort history tools", :versioning do
  let(:token) { "ost_adminLaptopFixtureToken" }
  let(:auth) { { "Authorization" => "Bearer #{token}" } }
  let(:admin) { users(:admin_user) }
  let(:rachelle) { people(:rachelle_eichmann) }
  let(:brinda) { people(:brinda_fisher) }
  let(:effort_2014) { efforts(:hardrock_2014_rachelle_eichmann) }
  let(:source) { efforts(:hardrock_2016_brinda_fisher) }
  let(:copy_version) { rachelle.versions.where(event: "update").last }

  # Brinda's effort is linked to Rachelle for a while, her details are copied onto Rachelle's record, and the effort
  # goes back to Brinda: the history the tools exist to untangle.
  before do
    host! "localhost"
    api_tokens(:admin_laptop).update!(scopes: %w[read write])
    rachelle.update_columns(email: "rachelle.runs@trailmail.net", phone: "3034180001", birthdate: "1992-06-14")
    effort_2014.update_columns(email: "rachelle.runs@trailmail.net", phone: "3034180001", birthdate: "1992-06-14")
    source.update_columns(email: "old.brinda@peakpost.org", phone: "7204182296", birthdate: "1983-02-17")

    PaperTrail.request(whodunnit: admin.id.to_s) do
      source.update!(email: "brinda.f@peakpost.org")
      source.update!(person: rachelle)
      rachelle.update!(email: "brinda.f@peakpost.org", phone: "7204182296", birthdate: "1983-02-17")
      source.update!(person: brinda)
    end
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
    expect(response.body).not_to include("trailmail", "rachelle.runs", "peakpost", "3034180001", "7204182296",
                                         "1992-06-14", "1983-02-17")
  end

  def holder(person_id, on, effort_ids: [], lottery_entrant_ids: [], historical_fact_ids: [])
    { "person_id" => person_id, "on" => on, "effort_ids" => effort_ids, "lottery_entrant_ids" => lottery_entrant_ids,
      "historical_fact_ids" => historical_fact_ids }
  end

  describe "get_person_history" do
    it "shows the copied details as tokens, who made the change, and where the values are held now" do
      call_tool("get_person_history", person_id: rachelle.id)

      expect(tool_result["isError"]).to be(false)
      expect(content).to include("has_creation" => false, "may_have_gaps" => false)
      expect(content["versions"].last).to include(
        "version_id" => copy_version.id, "event" => "update", "by_user_id" => admin.id, "recorded" => true,
      )
      expect(content["versions"].last["changes"]).to include(
        "email" => { "from" => "email1", "to" => "email2", "relation" => "different" },
        "birthdate" => { "from" => "birthdate1", "to" => "birthdate2", "relation" => "different" },
      )
      expect(content["current"]).to eq("email" => "email2", "phone" => "phone2", "birthdate" => "birthdate2")
      expect(content["tokens"]["email2"]["held_by"]).to contain_exactly(
        holder(rachelle.id, ["person"]),
        holder(brinda.id, ["effort"], effort_ids: [source.id]),
      )
      expect(content["tokens"]["email1"]["held_by"]).to contain_exactly(
        holder(rachelle.id, ["effort"], effort_ids: [effort_2014.id]),
      )
      expect_no_private_values
    end

    context "when other records hold the birthdate" do
      let(:other_efforts) { Effort.where.not(person_id: [rachelle.id, brinda.id]).order(:id).first(2) }
      let(:earlier_surname) { other_efforts.first }
      let(:stranger) { other_efforts.second }

      before do
        earlier_surname.update_columns(first_name: "Rachelle", last_name: "Okafor", birthdate: "1983-02-17")
        stranger.update_columns(first_name: "Tamsin", last_name: "Okafor", birthdate: "1983-02-17")
      end

      it "names those given with this person's first name or surname, so an earlier surname is found" do
        call_tool("get_person_history", person_id: rachelle.id)

        expect(content["tokens"]["birthdate2"]["held_by"]).to contain_exactly(
          holder(rachelle.id, ["person"]),
          holder(earlier_surname.person_id, ["effort"], effort_ids: [earlier_surname.id]),
        )
        expect_no_private_values
      end
    end

    it "lists the efforts that hold its values, with their moves between people" do
      call_tool("get_person_history", person_id: rachelle.id)

      related = content["related_efforts"].find { |effort| effort["id"] == source.id }
      expect(related).to include("person_id" => brinda.id, "ever_linked_to_this_person" => true)
      expect(related["person_moves"].pluck("from", "to")).to eq([[brinda.id, rachelle.id], [rachelle.id, brinda.id]])
      expect(related["person_moves"].pluck("by_user_id")).to all(eq(admin.id))
    end

    context "when a historical fact and a lottery entry hold the copied values" do
      let(:fact) { historical_facts(:historical_fact_0003) }
      let(:entrant) { lottery_entrants(:lottery_entrant_0001) }

      # Brinda's fact is reconciled to Rachelle for a while, as her effort was; an entry no one is linked to holds
      # her email too.
      before do
        fact.update_columns(person_id: brinda.id, email: "brinda.f@peakpost.org", phone: nil, birthdate: nil)
        entrant.update_columns(person_id: nil, email: "brinda.f@peakpost.org", phone: nil, birthdate: nil)
        PaperTrail.request(whodunnit: admin.id.to_s) do
          fact.update!(person: rachelle)
          fact.update!(person: brinda)
        end
      end

      it "names them among the holders and lists them with their moves, those once linked here first" do
        call_tool("get_person_history", person_id: rachelle.id)

        expect(content["tokens"]["email2"]["held_by"]).to include(
          holder(brinda.id, %w[effort historical_fact], effort_ids: [source.id], historical_fact_ids: [fact.id]),
          holder(nil, ["lottery_entrant"], lottery_entrant_ids: [entrant.id]),
        )

        related_fact = content["related_historical_facts"].first
        expect(related_fact).to include("id" => fact.id, "organization_name" => fact.organization.name,
                                        "kind" => fact.kind, "year" => fact.year, "person_id" => brinda.id,
                                        "ever_linked_to_this_person" => true)
        expect(related_fact["person_moves"].pluck("from", "to")).to eq([[brinda.id, rachelle.id],
                                                                        [rachelle.id, brinda.id]])

        expect(content["related_lottery_entrants"]).to contain_exactly(
          include("id" => entrant.id, "lottery_name" => entrant.lottery.name,
                  "division_name" => entrant.division.name, "person_id" => nil,
                  "ever_linked_to_this_person" => false, "person_moves" => []),
        )
        expect_no_private_values
      end
    end

    it "says when PaperTrail may have deleted older changes, keeping the creation and the newest" do
      created = Person.create!(first_name: "Odalys", last_name: "Quist", gender: :female)
      12.times { |n| created.update!(city: "Town #{n}") }
      call_tool("get_person_history", person_id: created.id)

      expect(content).to include("has_creation" => true, "may_have_gaps" => true)
      expect(content["versions"].first["event"]).to eq("create")
      expect(content["versions"].last["changes"]["city"]).to eq("from" => "Town 10", "to" => "Town 11")
    end

    it "answers an unknown id with a tool error" do
      call_tool("get_person_history", person_id: 999_999_999)

      expect(error_text).to eq("There is no person 999999999.")
    end
  end

  describe "get_effort_history" do
    it "shows the effort's moves and detail changes, numbering tokens within the response" do
      call_tool("get_effort_history", effort_id: source.id)

      expect(content["effort"]).to include("id" => source.id, "exists" => true, "person_id" => brinda.id)
      changes = content["versions"].pluck("changes")
      expect(changes.first).to include("email" => { "from" => "email1", "to" => "email2", "relation" => "different" })
      expect(changes.filter_map { |change| change["person_id"]&.values_at("from", "to") })
        .to eq([[brinda.id, rachelle.id], [rachelle.id, brinda.id]])
      expect(content["tokens"].keys).to contain_exactly("email1", "email2")
      expect_no_private_values
    end

    it "numbers tokens as the person's history does, given a person" do
      call_tool("get_person_history", person_id: rachelle.id)
      person_tokens = content["tokens"].keys
      call_tool("get_effort_history", effort_id: source.id, person_id: rachelle.id)

      change = content["versions"].first["changes"]["email"]
      expect(change["to"]).to eq("email2")
      expect(person_tokens).not_to include(change["from"])
    end

    it "still answers for an effort that has been destroyed" do
      PaperTrail.request(whodunnit: admin.id.to_s) { source.destroy! }
      call_tool("get_effort_history", effort_id: source.id)

      expect(content["effort"]).to include("id" => source.id, "exists" => false, "person_id" => nil)
      expect(content["versions"].last).to include("event" => "destroy", "by_user_id" => admin.id)
    end

    it "answers an effort PaperTrail never saw with a tool error" do
      call_tool("get_effort_history", effort_id: 999_999_999)

      expect(error_text).to start_with("There is no effort 999999999")
    end
  end

  describe "restore_person_details" do
    let(:arguments) { { person_id: rachelle.id, before_version: copy_version.id, fields: %w[email phone birthdate] } }

    it "previews the restore with tokens, changing nothing" do
      call_tool("restore_person_details", **arguments)

      expect(content["dry_run"]).to be(true)
      expect(content["fields"]["email"]).to eq(
        "from" => "email2", "to" => "email1", "relation" => "different", "given_by_own_records" => ["effort"],
        "blank_after" => false,
      )
      expect(rachelle.reload.email).to eq("brinda.f@peakpost.org")
      expect_no_private_values
    end

    it "restores only the fields named, recording who did it" do
      call_tool("restore_person_details", **arguments, dry_run: false)

      rachelle.reload
      expect(rachelle.slice(:email, :phone)).to eq("email" => "rachelle.runs@trailmail.net", "phone" => "3034180001")
      expect(rachelle.birthdate).to eq(Date.new(1992, 6, 14))
      expect(rachelle.versions.last.whodunnit).to eq(admin.id.to_s)
      expect_no_private_values
    end

    context "when a lottery sync copied the values onto the person's lottery entry" do
      let(:entrant) { lottery_entrants(:lottery_entrant_0001) }

      before do
        entrant.update_columns(person_id: rachelle.id, email: "blythe.h@example.org", phone: "7204182296",
                               birthdate: "1983-02-17")
      end

      it "names the entry and the fields holding them, changing nothing unless asked" do
        call_tool("restore_person_details", **arguments, dry_run: false)

        expect(content["lottery_entries"]).to eq(
          [{ "lottery_name" => entrant.lottery.name, "division_name" => "Veterans",
             "lottery_date" => entrant.lottery.scheduled_start_date.iso8601, "withdrawn" => false,
             "fields" => %w[phone birthdate], "cleared" => false }]
        )
        expect(entrant.reload.phone).to eq("7204182296")
        expect_no_private_values
      end

      it "clears those fields on the entry when asked, leaving its others" do
        call_tool("restore_person_details", **arguments, clear_lottery_entries: true, dry_run: false)

        expect(content["lottery_entries"].first).to include("cleared" => true)
        entrant.reload
        expect(entrant.slice(:phone, :birthdate, :email))
          .to eq("phone" => nil, "birthdate" => nil, "email" => "blythe.h@example.org")
        expect(entrant.versions.last.whodunnit).to eq(admin.id.to_s)
      end

      it "finds the copy on the entry after the person record was already put right" do
        rachelle.update_columns(phone: "3034180001", birthdate: "1992-06-14")
        call_tool("restore_person_details", **arguments, clear_lottery_entries: true, dry_run: false)

        expect(content["lottery_entries"].first).to include("fields" => %w[phone birthdate], "cleared" => true)
        expect(entrant.reload.slice(:phone, :birthdate)).to eq("phone" => nil, "birthdate" => nil)
      end

      it "clears nothing on the entry in a dry run" do
        call_tool("restore_person_details", **arguments, clear_lottery_entries: true)

        expect(content["lottery_entries"].first).to include("cleared" => false, "would_clear" => true)
        expect(entrant.reload.phone).to eq("7204182296")
      end

      it "says in a preview that the entry would not be cleared unless asked" do
        call_tool("restore_person_details", **arguments)

        expect(content["lottery_entries"].first).to include("cleared" => false, "would_clear" => false)
      end
    end

    it "refuses a claimed person" do
      rachelle.update_columns(user_id: users(:third_user).id)
      call_tool("restore_person_details", **arguments, dry_run: false)

      expect(error_text).to include("claimed by a user")
      expect(rachelle.reload.email).to eq("brinda.f@peakpost.org")
    end

    it "refuses a version that belongs to another record" do
      call_tool("restore_person_details", **arguments, before_version: source.versions.last.id)

      expect(error_text).to start_with("Version #{source.versions.last.id} is not one of person #{rachelle.id}'s")
    end

    it "changes nothing with a read-only token" do
      api_tokens(:admin_laptop).update!(scopes: ["read"])
      call_tool("restore_person_details", **arguments, dry_run: false)

      expect(tool_result["isError"]).to be(true)
      expect(rachelle.reload.email).to eq("brinda.f@peakpost.org")
    end
  end
end
