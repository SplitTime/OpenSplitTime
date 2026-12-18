require "rails_helper"

RSpec.describe "MCP check_lottery_entrants tool" do
  let(:auth) { { "Authorization" => "Bearer ost_adminLaptopFixtureToken" } }
  let(:lottery) { lotteries(:lottery_with_tickets_and_draws) }
  let(:rachelle) { people(:rachelle_eichmann) }
  let(:dorothy) { people(:dorothy_fahey) }
  let(:alfreda) { people(:alfreda_cruickshank) }
  let(:carmine) { people(:carmine_adams) }
  let(:humberto) { people(:humberto_adams) }
  let(:sherman) { people(:progress_sherman) }
  let(:sherman_colorado) { people(:progress_sherman_colorado_us) }
  let(:dorothy_fact) { dorothy.historical_facts.order(:id).first }
  let(:unreconciled_effort) do
    Effort.joins(event: :event_group).where(event_groups: { organization_id: lottery.organization_id }, person_id: nil)
          .order(:id).first
  end

  before do
    host! "localhost"
    link(:lottery_entrant_0001, rachelle)
    link(:lottery_entrant_0002, carmine)
    link(:lottery_entrant_0003, humberto)
    link(:lottery_entrant_0004, sherman)
    rachelle.update_columns(email: "rachelle.runs@trailmail.net")
    dorothy_fact.update_columns(email: "rachelle.runs@trailmail.net")
    humberto.update_columns(phone: "9526029499")
  end

  def link(fixture, person)
    lottery_entrants(fixture).update_columns(person_id: person.id)
  end

  def call_tool(**arguments)
    post "/mcp",
         params: { jsonrpc: "2.0", id: 1, method: "tools/call",
                   params: { name: "check_lottery_entrants", arguments: arguments } }.to_json,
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

  def finding_for(person)
    content["entrants"].find { |finding| finding.dig("entrant", "id") == person.id }
  end

  def match_in(finding, person)
    finding["matches"].find { |match| match.dig("person", "id") == person.id }
  end

  it "summarizes the lottery and what it checked" do
    call_tool(lottery: lottery.id.to_s)

    expect(tool_result["isError"]).to be(false)
    expect(content["lottery"]).to include("id" => lottery.id, "name" => "Lottery With Tickets And Draws",
                                          "organization_name" => "Hardrock", "entrant_count" => 15,
                                          "unlinked_entrant_count" => 11)
    expect(content["unlinked_entrants"].size).to eq(11)
    expect(content["unlinked_entrants"].first.keys).to eq(%w[name division_name number_of_tickets])
  end

  it "finds another person record holding the organization's records, by a shared email" do
    call_tool(lottery: lottery.id.to_s)

    finding = finding_for(rachelle)
    expect(finding["entrant"]).to include("name" => "Rachelle Eichmann", "division_name" => "Veterans")
    match = match_in(finding, dorothy)
    expect(match).to include("matched_on" => ["email"], "also_entrant" => nil, "pair" => nil, "efforts" => [])
    expect(match["historical_facts"].size).to eq(dorothy.historical_facts.count)
    expect(match.dig("evidence", "email", "relation")).to eq("same")
    expect(response.body).not_to include("trailmail", "rachelle.runs")
  end

  it "keeps a match by surname and first initial when nothing says they are different people" do
    alfreda.update_columns(first_name: "Rachel", last_name: "Eichmann")

    call_tool(lottery: lottery.id.to_s)

    expect(match_in(finding_for(rachelle), alfreda)).to include("matched_on" => [], "conflicts" => [])
  end

  it "leaves out a match by surname and first initial when the first names are unrelated" do
    alfreda.update_columns(first_name: "Rosa", last_name: "Eichmann")

    call_tool(lottery: lottery.id.to_s)

    expect(finding_for(rachelle).then { |finding| finding && match_in(finding, alfreda) }).to be_nil
  end

  # Gives the person another runner's effort in the event of one of the given person's own efforts.
  def give_effort_in_same_event(person, as_in:)
    event_id = as_in.efforts.order(:id).first.event_id
    Effort.where(event_id:).where.not(person_id: [as_in.id, person.id]).order(:id).first
          .update_columns(person_id: person.id)
  end

  it "leaves out a person who shares an email but ran in the same event, as a household does" do
    give_effort_in_same_event(dorothy, as_in: rachelle)

    call_tool(lottery: lottery.id.to_s)

    expect(finding_for(rachelle).then { |finding| finding && match_in(finding, dorothy) }).to be_nil
  end

  it "keeps two entrants sharing a phone who ran in the same event, as someone who applied twice" do
    give_effort_in_same_event(humberto, as_in: carmine)

    call_tool(lottery: lottery.id.to_s)

    first, second = [carmine, humberto].sort_by(&:id)
    expect(match_in(finding_for(first), second)).to include("matched_on" => ["phone"],
                                                            "conflicts" => include("same_event"))
  end

  context "when another person shares only a birthdate and first initial" do
    before do
      rachelle.update_columns(birthdate: "1985-03-14")
      alfreda.update_columns(first_name: "Rosa", birthdate: "1985-03-14", email: "rosa.c@peakpost.org")
    end

    def alfreda_match
      finding_for(rachelle).then { |finding| finding && match_in(finding, alfreda) }
    end

    it "leaves them out when the surnames have nothing in common and an email differs" do
      call_tool(lottery: lottery.id.to_s)

      expect(alfreda_match).to be_nil
    end

    it "keeps them when the surnames share a word" do
      alfreda.update_columns(last_name: "Cruickshank-Eichmann")
      call_tool(lottery: lottery.id.to_s)

      expect(alfreda_match).to include("matched_on" => ["birthdate"])
    end

    it "leaves them out when the gender differs, whatever the surnames" do
      other_gender = rachelle.male? ? :female : :male
      lottery_entrants(:lottery_entrant_0001).update_columns(gender: Person.genders.fetch(rachelle.gender))
      alfreda.update_columns(last_name: "Cruickshank-Eichmann", gender: other_gender)
      [alfreda.historical_facts, alfreda.efforts, alfreda.lottery_entrants].each do |records|
        records.update_all(gender: Person.genders.fetch(other_gender.to_s))
      end
      call_tool(lottery: lottery.id.to_s)

      expect(alfreda_match).to be_nil
    end
  end

  it "leaves out a match by name alone when the evidence says they are different people" do
    call_tool(lottery: lottery.id.to_s)

    finding = finding_for(sherman)
    expect(finding.nil? || match_in(finding, sherman_colorado).nil?).to be(true)
  end

  it "lists two entrants who may be one runner once, most urgent first" do
    call_tool(lottery: lottery.id.to_s)

    first, second = [carmine, humberto].sort_by(&:id)
    finding = content["entrants"].first
    expect(finding.dig("entrant", "id")).to eq(first.id)
    expect(match_in(finding, second)).to include("matched_on" => ["phone"],
                                                 "also_entrant" => include("division_name" => "Veterans"))
    expect(finding_for(second)).to be_nil
  end

  it "lists an unreconciled effort of the organization that may be the entrant's" do
    unreconciled_effort.update_columns(email: "rachelle.runs@trailmail.net")

    call_tool(lottery: lottery.id.to_s)

    expect(finding_for(rachelle)["unreconciled"]).to include(
      include("type" => "effort", "id" => unreconciled_effort.id, "matched_on" => ["email"])
    )
  end

  it "lists a historical fact of the organization linked to no one that may be the entrant's" do
    loose_fact = alfreda.historical_facts.order(:id).first
    loose_fact.update_columns(person_id: nil, email: "rachelle.runs@trailmail.net")

    call_tool(lottery: lottery.id.to_s)

    expect(finding_for(rachelle)["unreconciled"]).to include(
      include("type" => "historical_fact", "id" => loose_fact.id, "kind" => loose_fact.kind,
              "name" => "Alfreda Cruickshank", "matched_on" => ["email"])
    )
  end

  context "when a reviewer dismissed the pair" do
    before do
      a, b = [rachelle, dorothy].sort_by(&:id)
      DuplicatePersonPair.create!(person_a: a, person_b: b, tier: :possible).dismiss!(users(:admin_user))
    end

    it "leaves the person out unless asked" do
      call_tool(lottery: lottery.id.to_s)
      expect(finding_for(rachelle).then { |finding| finding && match_in(finding, dorothy) }).to be_nil

      call_tool(lottery: lottery.id.to_s, include_dismissed: true)
      expect(match_in(finding_for(rachelle), dorothy)["pair"]).to include("status" => "dismissed")
    end
  end

  it "finds the lottery by its slug or exact name, and says when there is none" do
    call_tool(lottery: lottery.slug)
    expect(content.dig("lottery", "id")).to eq(lottery.id)

    call_tool(lottery: lottery.name)
    expect(content.dig("lottery", "id")).to eq(lottery.id)

    call_tool(lottery: "no-such-lottery")
    expect(tool_result).to include("isError" => true)
    expect(tool_result.dig("content", 0, "text")).to eq("There is no lottery no-such-lottery.")
  end

  it "checks a page of entrants at a time, finding on the pages together what it finds at once" do
    call_tool(lottery: lottery.id.to_s)
    all_at_once = content["entrants"].map { |finding| finding.dig("entrant", "id") }

    paged = []
    offset = 0
    while offset
      call_tool(lottery: lottery.id.to_s, limit: 1, offset: offset)
      expect(content["page"]).to include("limit" => 1, "entrants_checked" => 1, "linked_entrant_count" => 4)
      expect(content["unlinked_entrants"]).to be_empty unless offset.zero?
      paged += content["entrants"].map { |finding| finding.dig("entrant", "id") }
      offset = content.dig("page", "next_offset")
    end

    expect(paged).to match_array(all_at_once)
  end
end
