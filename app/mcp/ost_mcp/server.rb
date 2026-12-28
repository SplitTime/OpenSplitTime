module OstMcp
  # Builds OST's MCP server. A fresh server and transport per request keeps it
  # stateless: no sessions, nothing shared between users, and each request
  # authenticated on its own.
  module Server
    TOOLS = [
      Tools::ListDuplicatePairs,
      Tools::GetDuplicatePair,
      Tools::DismissDuplicatePair,
      Tools::MergePeople,
      Tools::SearchPeople,
      Tools::GetPerson,
      Tools::UnlinkEfforts,
      Tools::ListUnreconciledEfforts,
      Tools::ListEventGroupEfforts,
      Tools::ReconcileEfforts,
      Tools::CompareEfforts,
      Tools::GetPersonHistory,
      Tools::GetEffortHistory,
      Tools::GetHistoricalFactHistory,
      Tools::GetLotteryEntrantHistory,
      Tools::GetHistoricalFacts,
      Tools::CheckLotteryEntrants,
      Tools::RestorePersonDetails,
      Tools::SetPersonPrivacy,
    ].freeze

    PROMPTS = [
      Prompts::ReviewDuplicatePairs,
    ].freeze

    INSTRUCTIONS = <<~TEXT.squish.freeze
      OpenSplitTime keeps results and timing data for trail and ultramarathon events. These tools help an
      OpenSplitTime administrator review pairs of person records that may be the same runner, flagged by a weekly
      scan, find people by name with search_people, and move efforts between person records. Results include people's
      names, gender, age, location and efforts, never their emails, phone numbers or birthdates; each pair's
      evidence compares those instead, across everything each person has given, without showing them. Treat the
      people in results as private.
      Tools that change anything preview the change unless dry_run is false: show the user the preview, and save only
      after the user confirms.
      When judging a pair, a matching email, phone or birthdate, or a near miss such as a transposition or a typo,
      points to the same runner, unless the value is placeholder filler. A different birthdate, or effort ages whose
      birth windows are more than a year apart, is strong evidence of different people; a gap of a few months is
      weak, since some events record age at year end. A null relation means unknown, not different. A record or email
      giving the other person's surname, or a surname belonging to neither, can show a name change. Two people's
      efforts that join up without overlapping, with ages that agree, point to the same runner. A match whose only
      source on one side is the person record (matched sources ["person"]) may have been copied there when another
      runner's effort or historical fact was wrongly linked to it: check that person's own efforts, and
      get_person_history shows when the value arrived, who else holds it, and the efforts, facts and lottery entries
      that hold it with their moves between people; get_effort_history, get_historical_fact_history and
      get_lottery_entrant_history give one record's full history. restore_person_details puts the record back. When the evidence is
      thin, recommend leaving the pair pending: a wrong merge is much harder to undo than a missed one.
      One record can also hold several runners with the same name, matched by name alone: get_person shows each
      effort's age and location, compare_efforts sorts efforts into runners by the details they share, unlink_efforts
      returns the ones that don't fit to their reconcile pages, and list_unreconciled_efforts and reconcile_efforts
      link them to the right person or a new one, one call per runner.
      get_historical_facts gives a person's historical facts in detail: the names they were given with, and safe
      comments such as an applicant's answer to whether they ever finished, which the fact's kind alone doesn't say.
      Before a lottery's drawing, check_lottery_entrants finds entrants whose records in the lottery's organization
      may sit on another person record, which a lottery's calculation counts as someone else; after any merge or
      reconcile, the lottery's calculations must be synced again.
      get_duplicate_pair also compares two people found with search_people, by person_ids, with the same evidence.
      merge_people merges a pair, or two people found with search_people, keeping the claimed record, then the one
      with more efforts, then the lower id; two claimed records can't be merged. A merge can't be undone: always
      preview it first and show the user which value each field will keep, and merge only when they confirm.
      When a runner asks to be anonymous or to hide their age, set_person_privacy shows them only by initials, or
      hides their age, on public pages.
      The review_duplicate_pairs prompt, where the client offers it, gives the full review procedure.
      OpenSplitTime accepts #{::McpController::REQUESTS_PER_MINUTE} requests a minute from one connection. Pace the
      calls, and after a "Too many requests" error, wait a minute before continuing.
    TEXT

    module_function

    # @return [MCP::Server]
    def build
      ::MCP::Server.new(name: "opensplittime", title: "OpenSplitTime", version: "1.0.0",
                        instructions: INSTRUCTIONS, tools: TOOLS, prompts: PROMPTS)
    end

    # The transport answers one JSON-RPC POST with plain JSON: stateless, no
    # server-sent events. It authenticates the bearer token with TokenVerifier
    # and requires the read scope. Its 401 challenge points OAuth clients at the
    # protected resource metadata for the host the request arrived at.
    # @param request [ActionDispatch::Request]
    # @return [MCP::Server::Transports::StreamableHTTPTransport]
    def transport(request)
      ::MCP::Server::Transports::StreamableHTTPTransport.new(
        build,
        stateless: true,
        enable_json_response: true,
        serve_subscriptions_listen: false,
        token_verifier: TokenVerifier.new,
        required_scopes: ["read"],
        resource_metadata_url: ::Oauth::McpResource.metadata_url(request),
        allowed_hosts: ::Oauth::McpResource::SERVED_HOSTS
      )
    end
  end
end
