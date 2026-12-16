require "rails_helper"

RSpec.describe "MCP duplicate pair tools" do
  let(:auth) { { "Authorization" => "Bearer ost_adminLaptopFixtureToken" } }
  let(:rachelle) { people(:rachelle_eichmann) }
  let(:finished_first) { people(:finished_first) }
  let(:slow_finisher) { people(:slow_finisher) }
  let(:not_started) { people(:not_started) }
  let(:people_in_pair) { [rachelle, finished_first].sort_by(&:id) }
  let(:summary_keys) do
    %w[id name gender age location effort_count historical_fact_count lottery_entrant_count claimed]
  end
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
      expect(content).to include("tier" => nil, "limit" => 10, "offset" => 0,
                                 "pending_counts" => { "definitive" => 1, "strong" => 0, "possible" => 1 })
      expect(content["pairs"].pluck("id")).to eq([definitive_pair.id, possible_pair.id])
      expect(JSON.parse(tool_result.dig("content", 0, "text"))).to eq(content)
    end

    it "describes each pair with a summary of both people and of the evidence" do
      call_tool("list_duplicate_pairs", tier: "definitive")

      pair = content["pairs"].sole
      expect(pair.keys).to eq(%w[id tier status person_a person_b evidence])
      expect(pair["person_a"].keys).to eq(summary_keys)
      expect(pair.dig("person_a", "id")).to eq(definitive_pair.person_a_id)
      expect(pair["evidence"].keys).to eq(%w[email phone birthdate age])
      expect(pair.dig("evidence", "email").keys).to eq(%w[relation person_a person_b])
      expect(pair.dig("evidence", "age").keys).to eq(%w[windows_overlap days_apart])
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
        /\[mcp\] tool=list_duplicate_pairs user_id=#{users(:admin_user).id} token=api_token:\d+ arguments=\{"tier":"possible","limit":10,"offset":0\}/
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
      expect(person["efforts"].map { |effort| effort.except("id", "location") }).to eq(
        [
          { "event_name" => "Hardrock 2015", "event_date" => "2015-07-10", "age" => 23, "status" => "finished",
            "overall_place" => 13 },
          { "event_name" => "Hardrock 2014", "event_date" => "2014-07-11", "age" => 22, "status" => "finished",
            "overall_place" => 5 },
        ]
      )
      expect(person["efforts"].pluck("id")).to all(be_a(Integer))
    end

    it "gives each person's lottery entries and historical facts, newest first" do
      lottery_entrants(:lottery_entrant_0001).update!(person: people(:carmine_adams))
      a, b = [people(:carmine_adams), people(:alfreda_cruickshank)].sort_by(&:id)
      pair = DuplicatePersonPair.create!(person_a: a, person_b: b, tier: :possible)
      call_tool("get_duplicate_pair", id: pair.id)

      person = content.values_at("person_a", "person_b").find { |entry| entry["id"] == people(:carmine_adams).id }
      expect(person).to include("effort_count" => 1, "historical_fact_count" => 10, "lottery_entrant_count" => 1)
      expect(person["lottery_entries"]).to eq(
        [{ "lottery_name" => "Lottery With Tickets And Draws", "division_name" => "Veterans",
           "lottery_date" => "2020-11-11", "withdrawn" => false }]
      )
      expect(person["historical_facts"].first(4).map { |fact| fact.values_at("kind", "year") }).to eq(
        [["lottery_application", 2024], ["emergency_contact", 2023], ["lottery_division_legacy", 2023],
         ["lottery_ticket_count_legacy", 2023]]
      )
      expect(person["historical_facts"].first).to eq(
        "organization_name" => "Hardrock", "kind" => "lottery_application", "year" => 2024, "quantity" => nil
      )
      expect(response.body).not_to include("Sarai Klein", "280-567-7592")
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

    it "gives the full evidence without any email, phone number or birthdate, or any part of one" do
      rachelle.update_columns(email: "rachelle.runs@trailmail.net", phone: "303-867-5309", birthdate: "1992-01-11")
      rachelle.efforts.update_all(email: "r.eichmann@oldmail.org", phone: "720-441-2288", birthdate: "1992-01-11")
      finished_first.update_columns(email: "rachelle.runs@trailmail.net", phone: "(720) 441-2288")
      call_tool("get_duplicate_pair", id: definitive_pair.id)

      expect(content["evidence"].keys).to eq(%w[email phone birthdate age surname location gender])
      expect(content.dig("evidence", "email", "relation")).to eq("same")
      expect(content.dig("evidence", "phone", "relation")).to eq("same")
      expect(response.body).not_to include("rachelle.runs", "trailmail", "eichmann@", "oldmail", "8675309", "4412288",
                                           "441-2288", "1992-01-11", "1992")
    end

    it "answers an unknown id with a tool error" do
      call_tool("get_duplicate_pair", id: 999_999_999)

      expect(tool_result).to include("isError" => true)
      expect(tool_result.dig("content", 0, "text")).to eq("There is no duplicate pair 999999999.")
    end

    context "with person_ids" do
      let(:alfreda) { people(:alfreda_cruickshank) }
      let(:carmine) { people(:carmine_adams) }

      it "compares two people the scan never paired, with the full evidence and histories" do
        call_tool("get_duplicate_pair", person_ids: [carmine.id, alfreda.id])

        expect(tool_result["isError"]).to be(false)
        expect(content).to include("id" => nil, "tier" => nil, "status" => "not_paired")
        expect(content.dig("person_a", "id")).to eq([carmine.id, alfreda.id].min)
        expect(content.dig("person_b", "id")).to eq([carmine.id, alfreda.id].max)
        person = content.values_at("person_a", "person_b").find { |entry| entry["id"] == carmine.id }
        expect(person.keys).to include("efforts", "lottery_entries", "historical_facts")
        expect(person["effort_count"]).to eq(1)
        expect(content["evidence"].keys).to eq(%w[email phone birthdate age surname location gender])
      end

      it "gives the scan's pair when there is one, in either order" do
        call_tool("get_duplicate_pair", person_ids: people_in_pair.map(&:id).reverse)

        expect(content).to include("id" => definitive_pair.id, "tier" => "definitive", "status" => "pending")
        expect(content.dig("person_a", "id")).to eq(definitive_pair.person_a_id)
      end

      it "never includes emails, phone numbers or birthdates" do
        alfreda.update_columns(email: "alfreda.runs@trailmail.net", phone: "303-867-5309", birthdate: "1990-04-17")
        carmine.update_columns(email: "alfreda.runs@trailmail.net", phone: "303-867-5309", birthdate: "1990-04-17")
        call_tool("get_duplicate_pair", person_ids: [alfreda.id, carmine.id])

        expect(content.dig("evidence", "email", "relation")).to eq("same")
        expect(response.body).not_to include("alfreda.runs", "trailmail", "8675309", "867-5309", "1990-04-17")
      end

      it "refuses an unknown person" do
        call_tool("get_duplicate_pair", person_ids: [alfreda.id, 999_999_999])

        expect(tool_result).to include("isError" => true)
        expect(tool_result.dig("content", 0, "text")).to eq("There is no person 999999999.")
      end

      it "refuses the same person twice" do
        call_tool("get_duplicate_pair", person_ids: [alfreda.id, alfreda.id])

        expect(tool_result).to include("isError" => true)
        expect(tool_result.dig("content", 0, "text")).to eq("Give a duplicate pair's id, or two different person_ids.")
      end

      it "refuses both id and person_ids" do
        call_tool("get_duplicate_pair", id: definitive_pair.id, person_ids: [alfreda.id, carmine.id])

        expect(tool_result).to include("isError" => true)
        expect(tool_result.dig("content", 0, "text")).to eq("Give either id or person_ids, not both.")
      end

      it "refuses neither" do
        call_tool("get_duplicate_pair")

        expect(tool_result).to include("isError" => true)
        expect(tool_result.dig("content", 0, "text")).to eq("Give a duplicate pair's id, or two different person_ids.")
      end
    end
  end

  describe "dismiss_duplicate_pair" do
    before { api_tokens(:admin_laptop).update!(scopes: %w[read write]) }

    it "previews by default, saving nothing" do
      call_tool("dismiss_duplicate_pair", id: definitive_pair.id)

      expect(tool_result["isError"]).to be(false)
      expect(content).to include("dry_run" => true)
      expect(content["pair"]).to include("id" => definitive_pair.id, "status" => "dismissed")
      expect(content.dig("pair", "person_a").keys).to eq(summary_keys)
      expect(definitive_pair.reload).to be_pending
    end

    it "dismisses the pair with dry_run false, recording who reviewed it" do
      freeze_time do
        call_tool("dismiss_duplicate_pair", id: definitive_pair.id, dry_run: false)

        expect(content).to include("dry_run" => false)
        expect(content.dig("pair", "status")).to eq("dismissed")
        expect(definitive_pair.reload).to have_attributes(status: "dismissed",
                                                          reviewed_by: users(:admin_user),
                                                          reviewed_at: Time.current)
        expect(definitive_pair.evidence_at_review.keys).to contain_exactly("email", "phone", "birthdate", "age",
                                                                           "surname", "location", "gender")
      end
    end

    it "names the admin as the version's whodunnit", :versioning do
      call_tool("dismiss_duplicate_pair", id: definitive_pair.id, dry_run: false)

      expect(definitive_pair.versions.last.whodunnit).to eq(users(:admin_user).id.to_s)
    end

    it "writes no version on a dry run", :versioning do
      expect { call_tool("dismiss_duplicate_pair", id: definitive_pair.id) }
        .not_to(change { definitive_pair.versions.count })
    end

    it "logs the call, with dry_run" do
      allow(Rails.logger).to receive(:info).and_call_original
      call_tool("dismiss_duplicate_pair", id: definitive_pair.id, dry_run: false)

      expect(Rails.logger).to have_received(:info).with(
        /\[mcp\] tool=dismiss_duplicate_pair user_id=#{users(:admin_user).id} token=api_token:\d+ arguments=\{"id":#{definitive_pair.id},"dry_run":false\}/
      )
    end

    it "refuses a pair already dismissed" do
      definitive_pair.dismiss!(users(:admin_user))
      call_tool("dismiss_duplicate_pair", id: definitive_pair.id, dry_run: false)

      expect(tool_result).to include("isError" => true)
      expect(tool_result.dig("content", 0, "text")).to eq("Duplicate pair #{definitive_pair.id} was already dismissed.")
    end

    it "answers an unknown id with a tool error" do
      call_tool("dismiss_duplicate_pair", id: 999_999_999, dry_run: false)

      expect(tool_result).to include("isError" => true)
      expect(tool_result.dig("content", 0, "text")).to eq("There is no duplicate pair 999999999.")
    end

    context "with a read-only token" do
      before { api_tokens(:admin_laptop).update!(scopes: ["read"]) }

      it "changes nothing and explains how to allow changes" do
        call_tool("dismiss_duplicate_pair", id: definitive_pair.id, dry_run: false)

        expect(tool_result).to include("isError" => true)
        expect(tool_result.dig("content", 0, "text")).to start_with("This connection to OpenSplitTime is read-only")
        expect(definitive_pair.reload).to be_pending
      end
    end

    context "with an OAuth token" do
      let(:claude) do
        OauthApplication.create!(name: "Claude",
                                 uid: "https://claude.ai/oauth/mcp-client-metadata",
                                 confidential: false,
                                 redirect_uri: "https://claude.ai/api/mcp/auth_callback",
                                 scopes: "read write",
                                 metadata_fetched_at: Time.current)
      end

      let(:oauth_token) do
        OauthAccessToken.create!(application: claude, resource_owner_id: users(:admin_user).id,
                                 scopes: scopes, expires_in: 1.hour.to_i)
      end
      let(:auth) { { "Authorization" => "Bearer #{oauth_token.plaintext_token}" } }

      context "with the write scope" do
        let(:scopes) { "read write" }

        it "dismisses the pair" do
          call_tool("dismiss_duplicate_pair", id: definitive_pair.id, dry_run: false)

          expect(definitive_pair.reload).to be_dismissed
        end
      end

      context "without the write scope" do
        let(:scopes) { "read" }

        it "refuses" do
          call_tool("dismiss_duplicate_pair", id: definitive_pair.id, dry_run: false)

          expect(tool_result.dig("content", 0, "text")).to start_with("This connection to OpenSplitTime is read-only")
          expect(definitive_pair.reload).to be_pending
        end
      end
    end
  end
end
