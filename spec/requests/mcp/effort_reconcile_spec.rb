require "rails_helper"

RSpec.describe "MCP person and effort reconcile tools" do
  let(:token) { "ost_adminLaptopFixtureToken" }
  let(:auth) { { "Authorization" => "Bearer #{token}" } }
  let(:rachelle) { people(:rachelle_eichmann) }
  let(:effort_2014) { efforts(:hardrock_2014_rachelle_eichmann) }
  let(:effort_2015) { efforts(:hardrock_2015_rachelle_eichmann) }

  before do
    host! "localhost"
    api_tokens(:admin_laptop).update!(scopes: %w[read write])
    rachelle.update_columns(email: "rachelle.runs@trailmail.net", phone: "3035550199", birthdate: "1992-06-14")
    effort_2014.update_columns(email: "rachelle.runs@trailmail.net", phone: nil, birthdate: nil)
    effort_2015.update_columns(email: nil, phone: "3035550199", birthdate: "1992-06-14")
  end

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

  def error_text
    expect(tool_result).to include("isError" => true)
    tool_result.dig("content", 0, "text")
  end

  def expect_no_private_values
    expect(response.body).not_to include("trailmail", "rachelle.runs", "5550199", "555-0199", "1992-06-14")
  end

  describe "get_person" do
    it "gives the person with their efforts, newest first, with ids" do
      call_tool("get_person", id: rachelle.id)

      expect(tool_result["isError"]).to be(false)
      expect(content).to include("id" => rachelle.id, "name" => "Rachelle Eichmann", "effort_count" => 2)
      expect(content["efforts"].pluck("id")).to eq([effort_2015.id, effort_2014.id])
      expect(content.keys).to include("lottery_entries", "historical_facts")
      expect_no_private_values
    end

    it "answers an unknown id with a tool error" do
      call_tool("get_person", id: 999_999_999)

      expect(error_text).to eq("There is no person 999999999.")
    end
  end

  describe "unlink_efforts" do
    it "previews by default, changing nothing, and names the details only those efforts gave" do
      call_tool("unlink_efforts", person_id: rachelle.id, effort_ids: [effort_2015.id])

      expect(tool_result["isError"]).to be(false)
      expect(content).to include("dry_run" => true, "details_only_from_unlinked" => %w[phone birthdate],
                                 "cleared_details" => [])
      expect(content.dig("person", "effort_count")).to eq(1)
      expect(content["efforts"].pluck("id")).to eq([effort_2015.id])
      expect(effort_2015.reload.person_id).to eq(rachelle.id)
      expect_no_private_values
    end

    it "doesn't name a detail that something still linked also gives" do
      effort_2014.update_columns(phone: "(303) 555-0199")
      call_tool("unlink_efforts", person_id: rachelle.id, effort_ids: [effort_2015.id])

      expect(content["details_only_from_unlinked"]).to eq(["birthdate"])
    end

    it "unlinks the efforts, recording who did it, and leaves the person's details unless asked", :versioning do
      call_tool("unlink_efforts", person_id: rachelle.id, effort_ids: [effort_2015.id], dry_run: false)

      expect(content).to include("dry_run" => false, "cleared_details" => [])
      expect(effort_2015.reload.person_id).to be_nil
      expect(effort_2015.versions.last.whodunnit).to eq(users(:admin_user).id.to_s)
      expect(rachelle.reload.phone).to eq("3035550199")
    end

    it "clears the details only those efforts gave, when asked" do
      call_tool("unlink_efforts", person_id: rachelle.id, effort_ids: [effort_2015.id], clear_details: true,
                                  dry_run: false)

      expect(content["cleared_details"]).to eq(%w[phone birthdate])
      expect(rachelle.reload).to have_attributes(phone: nil, birthdate: nil, email: "rachelle.runs@trailmail.net")
    end

    it "never clears a claimed person's details" do
      rachelle.update_columns(user_id: users(:third_user).id)
      call_tool("unlink_efforts", person_id: rachelle.id, effort_ids: [effort_2015.id], clear_details: true,
                                  dry_run: false)

      expect(content["cleared_details"]).to eq([])
      expect(rachelle.reload.phone).to eq("3035550199")
    end

    it "refuses an effort linked to someone else, unlinking nothing" do
      other = efforts(:hardrock_2015_benedict_davis)
      call_tool("unlink_efforts", person_id: rachelle.id, effort_ids: [effort_2015.id, other.id], dry_run: false)

      expect(error_text).to eq("Effort #{other.id} is not linked to person #{rachelle.id}. Nothing was unlinked.")
      expect(effort_2015.reload.person_id).to eq(rachelle.id)
    end

    it "changes nothing with a read-only token" do
      api_tokens(:admin_laptop).update!(scopes: ["read"])
      call_tool("unlink_efforts", person_id: rachelle.id, effort_ids: [effort_2015.id], dry_run: false)

      expect(error_text).to start_with("This connection to OpenSplitTime is read-only")
      expect(effort_2015.reload.person_id).to eq(rachelle.id)
    end
  end

  describe "compare_efforts" do
    let(:benedict_2015) { efforts(:hardrock_2015_benedict_davis) }

    before do
      effort_2014.update_columns(birthdate: "1992-06-14")
      effort_2015.update_columns(email: "Rachelle.Runs@TrailMail.net ")
    end

    def pair_for(id_a, id_b)
      content["pairs"].find { |pair| pair["effort_ids"].sort == [id_a, id_b].sort }
    end

    it "compares the efforts pair by pair and groups those that share a detail, without the values" do
      call_tool("compare_efforts", effort_ids: [effort_2015.id, effort_2014.id, benedict_2015.id])

      expect(tool_result["isError"]).to be(false)
      expect(content["efforts"].pluck("id")).to eq([effort_2015.id, effort_2014.id, benedict_2015.id])
      expect(content["efforts"].first).to include(
        "name" => "Rachelle Eichmann", "person_id" => rachelle.id, "event_name" => "Hardrock 2015",
        "details" => { "email" => "present", "phone" => "placeholder", "birthdate" => "present" },
      )
      expect(pair_for(effort_2014.id, effort_2015.id)).to include(
        "email" => "same", "phone" => nil, "birthdate" => "same", "same_name" => true, "gender" => "same",
        "location" => "same_state", "age" => { "windows_overlap" => true, "days_apart" => 0 },
        "same_event" => false, "same_date" => false, "matches" => %w[email birthdate], "conflicts" => [],
      )
      expect(content["groups"]).to eq([[effort_2015.id, effort_2014.id], [benedict_2015.id]])
      expect_no_private_values
    end

    it "names what keeps two efforts from being one runner" do
      call_tool("compare_efforts", effort_ids: [effort_2015.id, benedict_2015.id])

      expect(pair_for(effort_2015.id, benedict_2015.id)).to include(
        "same_name" => false, "gender" => "different", "same_event" => true,
        "conflicts" => contain_exactly("age", "same_event", "gender"),
      )
    end

    it "flags birthdates that can't be one runner's" do
      effort_2014.update_columns(birthdate: "1980-03-02")
      call_tool("compare_efforts", effort_ids: [effort_2014.id, effort_2015.id])

      expect(pair_for(effort_2014.id, effort_2015.id)).to include("birthdate" => "different", "matches" => ["email"])
      expect(pair_for(effort_2014.id, effort_2015.id)["conflicts"]).to include("birthdate")
      expect(content["groups"]).to contain_exactly([effort_2014.id], [effort_2015.id])
    end

    it "answers an unknown effort, or fewer than two, with a tool error" do
      call_tool("compare_efforts", effort_ids: [effort_2014.id, 999_999_999])
      expect(error_text).to eq("There is no effort 999999999.")

      call_tool("compare_efforts", effort_ids: [effort_2014.id, effort_2014.id])
      expect(error_text).to eq("Give at least two different efforts.")
    end
  end

  context "with Rachelle's efforts unreconciled" do
    before do
      Effort.where(id: [effort_2014.id, effort_2015.id]).update_all(person_id: nil)
      # Fixtures skip friendly_id's slug history, which is what keeps a new namesake's slug unique.
      FriendlyId::Slug.create!(sluggable: rachelle, slug: rachelle.slug)
    end

    describe "list_unreconciled_efforts" do
      it "finds unreconciled efforts by name, newest first, with the people the reconcile page would suggest" do
        call_tool("list_unreconciled_efforts", query: "chelle eich")

        expect(tool_result["isError"]).to be(false)
        expect(content).to include("query" => "chelle eich", "total" => 2)
        expect(content["efforts"].pluck("id")).to eq([effort_2015.id, effort_2014.id])
        expect(content["efforts"].first).to include("name" => "Rachelle Eichmann", "gender" => "female",
                                                    "event_name" => "Hardrock 2015", "status" => "finished")
        expect(content["efforts"].first["possible_matches"].pluck("id")).to include(rachelle.id)
        expect_no_private_values
      end

      it "compares each suggested person with the effort, without the values" do
        call_tool("list_unreconciled_efforts", query: "chelle eich")

        effort = content["efforts"].first
        suggestion = effort["possible_matches"].find { |person| person["id"] == rachelle.id }
        expect(effort["candidate_count"]).to be >= 1
        expect(suggestion["level"]).to eq("sure")
        expect(suggestion["match"]).to eq("email" => nil, "phone" => nil, "birthdate" => "same",
                                          "first_name" => "related", "same_name" => true, "gender" => "same",
                                          "age" => { "windows_overlap" => true, "days_apart" => 0 })
        expect_no_private_values
      end

      context "with a namesake who has the effort's birthdate" do
        let!(:namesake) do
          Person.create!(first_name: "Rachelle", last_name: "Eichmann", gender: :female,
                         birthdate: "1992-06-14", email: "chelle.e@peakpost.org")
        end

        before { rachelle.update_columns(birthdate: "1980-03-02") }

        it "ranks the person whose details match ahead of the one with the lower id" do
          call_tool("list_unreconciled_efforts", query: "chelle eich")

          effort = content["efforts"].first
          expect(effort["candidate_count"]).to eq(2)
          expect(effort["possible_matches"].pluck("id")).to eq([namesake.id, rachelle.id])
          expect(effort["possible_matches"].pluck("level")).to eq(%w[sure ruled_out])
          expect(effort["possible_matches"].first["match"]["birthdate"]).to eq("same")
        end

        it "suggests a person whose email differs from the effort's, which the reconcile page leaves out" do
          call_tool("list_unreconciled_efforts", query: "chelle eich")

          older = content["efforts"].find { |effort| effort["id"] == effort_2014.id }
          expect(effort_2014.possible_matching_people).not_to include(namesake)
          expect(older["possible_matches"].pluck("id")).to include(namesake.id)
          expect(older["possible_matches"].find { |person| person["id"] == namesake.id }["match"])
            .to include("email" => "different")
          expect(response.body).not_to include("peakpost")
        end
      end

      it "leaves out efforts linked to a person" do
        call_tool("list_unreconciled_efforts", query: "benedict davis")

        expect(content).to include("total" => 0, "efforts" => [])
      end
    end

    describe "reconcile_efforts" do
      it "previews linking to an existing person, changing nothing" do
        call_tool("reconcile_efforts", effort_ids: [effort_2014.id, effort_2015.id], person_id: rachelle.id)

        expect(tool_result["isError"]).to be(false)
        expect(content).to include("dry_run" => true)
        expect(content["person"]).to include("id" => rachelle.id, "effort_count" => 2)
        expect(content["efforts"].pluck("id")).to eq([effort_2015.id, effort_2014.id])
        expect(effort_2015.reload.person_id).to be_nil
        expect_no_private_values
      end

      it "links the efforts to the person, recording who did it", :versioning do
        call_tool("reconcile_efforts", effort_ids: [effort_2014.id, effort_2015.id], person_id: rachelle.id,
                                       dry_run: false)

        expect(content).to include("dry_run" => false)
        expect(content["person"]).to include("id" => rachelle.id, "effort_count" => 2)
        expect(Effort.where(id: [effort_2014.id, effort_2015.id]).pluck(:person_id)).to all(eq(rachelle.id))
        expect(effort_2015.versions.last.whodunnit).to eq(users(:admin_user).id.to_s)
      end

      it "names the fields linking would fill, without their values" do
        rachelle.update_columns(birthdate: nil)
        call_tool("reconcile_efforts", effort_ids: [effort_2015.id], person_id: rachelle.id)

        expect(content["changed_fields"]).to include("birthdate")
        expect_no_private_values
      end

      it "creates one new person for all the efforts when no person is given" do
        expect do
          call_tool("reconcile_efforts", effort_ids: [effort_2014.id, effort_2015.id], dry_run: false)
        end.to change(Person, :count).by(1)

        new_person = Person.order(:id).last
        expect(content["person"]).to include("id" => new_person.id, "name" => "Rachelle Eichmann", "effort_count" => 2)
        expect(Effort.where(id: [effort_2014.id, effort_2015.id]).pluck(:person_id)).to all(eq(new_person.id))
      end

      it "refuses a new person from an effort with a placeholder name" do
        effort_2015.update_columns(first_name: "Anonymous", last_name: "Participant")

        expect do
          call_tool("reconcile_efforts", effort_ids: [effort_2015.id], dry_run: false)
        end.not_to change(Person, :count)

        expect(error_text).to include("Effort #{effort_2015.id} has a placeholder name, and placeholder names are not eligible")
      end

      it "refuses to link an effort with a placeholder name to a person, even one its phone matches" do
        effort_2015.update_columns(first_name: "Anonymous", last_name: "Participant")

        call_tool("reconcile_efforts", effort_ids: [effort_2015.id], person_id: rachelle.id, dry_run: false)

        expect(error_text).to include("Effort #{effort_2015.id} has a placeholder name, and placeholder names are not eligible")
        expect(effort_2015.reload.person_id).to be_nil
      end

      it "previews a new person with no id" do
        call_tool("reconcile_efforts", effort_ids: [effort_2014.id, effort_2015.id])

        expect(content["person"]).to include("id" => nil, "name" => "Rachelle Eichmann", "effort_count" => 2)
        expect(content["changed_fields"]).to include("first_name", "last_name", "email", "phone", "birthdate")
      end

      it "finds no conflicts among efforts that can be one runner" do
        call_tool("reconcile_efforts", effort_ids: [effort_2014.id, effort_2015.id])

        expect(content["conflicts"]).to eq([])
      end

      it "flags efforts that can't be one runner, without the values" do
        effort_2014.update_columns(birthdate: "1980-03-02")
        call_tool("reconcile_efforts", effort_ids: [effort_2014.id, effort_2015.id])

        expect(content["conflicts"]).to contain_exactly(
          "effort_ids" => contain_exactly(effort_2014.id, effort_2015.id), "conflicts" => ["birthdate"],
        )
        expect(response.body).not_to include("1980-03-02")
      end

      it "flags a conflict with the person's own efforts" do
        benedict = people(:benedict_davis)
        call_tool("reconcile_efforts", effort_ids: [effort_2014.id], person_id: benedict.id)

        own = Effort.where(person_id: benedict.id).pluck(:id)
        expect(content["conflicts"]).not_to be_empty
        expect(content["conflicts"].pluck("effort_ids")).to all(include(effort_2014.id))
        expect(content["conflicts"].pluck("effort_ids").flatten - [effort_2014.id]).to all(be_in(own))
        expect(content["conflicts"].pluck("conflicts")).to all(include("gender"))
      end

      it "refuses an effort already linked to a person" do
        other = efforts(:hardrock_2015_benedict_davis)
        call_tool("reconcile_efforts", effort_ids: [effort_2014.id, other.id], person_id: rachelle.id)

        expect(error_text).to start_with("Effort #{other.id} is linked to person #{other.person_id}.")
      end

      it "refuses two efforts in the same event" do
        other = efforts(:hardrock_2015_benedict_davis)
        other.update_columns(person_id: nil)
        call_tool("reconcile_efforts", effort_ids: [effort_2015.id, other.id])

        expect(error_text).to include("are in the same event")
      end

      it "refuses a person who already has an effort in the same event" do
        benedict = people(:benedict_davis)
        call_tool("reconcile_efforts", effort_ids: [effort_2015.id], person_id: benedict.id, dry_run: false)

        expect(error_text).to start_with("Person #{benedict.id} already has effort")
        expect(effort_2015.reload.person_id).to be_nil
      end

      it "changes nothing with a read-only token" do
        api_tokens(:admin_laptop).update!(scopes: ["read"])
        call_tool("reconcile_efforts", effort_ids: [effort_2015.id], person_id: rachelle.id, dry_run: false)

        expect(error_text).to start_with("This connection to OpenSplitTime is read-only")
        expect(effort_2015.reload.person_id).to be_nil
      end
    end
  end
end
