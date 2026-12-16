module OstMcp
  module Prompts
    # The duplicate review procedure, for clients that offer server prompts (as a
    # slash command, say). The rules an assistant can't do without are also in the
    # server's instructions and the tool descriptions, since not every client
    # shows prompts.
    class ReviewDuplicatePairs < ::MCP::Prompt
      prompt_name "review_duplicate_pairs"
      title "Review duplicate people"
      description "Work through the pending duplicate person pairs with an administrator, a batch at a time, " \
                  "recommending a merge or a dismissal for each."
      arguments [
        ::MCP::Prompt::Argument.new(
          name: "tier",
          description: "Start with this tier: definitive, strong or possible. Default definitive, then the others.",
          required: false
        ),
      ]

      PROCEDURE = <<~TEXT.freeze
        ## Procedure

        1. Call list_duplicate_pairs to see the pending counts, then work one tier at a time. Take a batch of about
           10 pairs.
        2. For each pair in the batch, call get_duplicate_pair and weigh the evidence below. If it hints at another
           record for the same runner, such as others_sharing on a matched email or phone, or the same runner under
           a different first name, which the scan never pairs, look for it with search_people and compare it with
           get_duplicate_pair's person_ids; merge_people takes person_ids too. If one record holds efforts whose ages
           imply different birth years, or that otherwise can't be the same runner, call get_person, sort its efforts
           into runners with compare_efforts, and suggest which to unlink with unlink_efforts before merging, then
           reconcile them with reconcile_efforts.
        3. Show me the batch as a short table: pair id, the two names, your recommendation (merge, dismiss or unsure)
           and the deciding evidence in a few words. Put the unsure ones last.
        4. Act only on what I confirm, a pair at a time or an approved batch:
           - Dismiss: call dismiss_duplicate_pair with dry_run left as true, show me the preview, then call it again
             with dry_run false. For an approved batch, preview one, then commit the rest without previewing each.
           - Merge: call merge_people with the pair_id and dry_run left as true, and show me the whole preview: the
             survivor and why, each field's kept value and why, what moves, and any refusals. If a field keeps the
             wrong value, such as a garbled name, suggest a keep override and preview again. Call it with dry_run
             false only after I confirm that preview; a merge can't be undone, so preview and confirm every merge,
             even in an approved batch.
        5. Move to the next batch. Stay under 60 requests a minute; after a "Too many requests" error, wait a minute,
           then repeat the refused call.

        ## Evidence

        Each pair's evidence compares every email, phone and birthdate the two people have given, on their person
        records and on their efforts, lottery entries and historical facts, without showing the values. A null
        relation means the two can't be compared (a value is missing, filler or shared by many people), not that
        they differ.

        The same runner, more likely:
        - An email, phone or birthdate relation of same, or a near miss: same_after_normalizing, one_or_two_edits,
          digits_transposed, one_digit_off or day_month_swapped. Discount a match on a placeholder value, and a phone
          or email that others_sharing shows other people also use (a household, or a team contact).
        - An effort, lottery entry or email giving the other person's surname (surname.other_surname, or the email's
          contains_other_surname), or a surname belonging to neither: often a name change.
        - A match on the email or phone of the user account that claimed a record (matched sources include user),
          which is the surest contact we have.
        - Age windows that overlap.
        - Two people's efforts that don't overlap and that join up: one record's efforts end where the other's begin,
          or they alternate across years.
        - Ages that agree: the age at each effort rises with the event dates, and current ages are within a year or
          two.
        - Name variants: a nickname (Rob and Robert), a middle name added or dropped, a hyphen or apostrophe moved, a
          married name with the same first name, age and location history, or a garbled character such as
          "Oâ€™Brien" for "O’Brien".
        - A location relation of same_city, especially on records from the same years (last_used), or a location
          change that fits a move: one state for older efforts, another for newer.
        - A record with no efforts but lottery entries or historical facts: often created by a lottery or a
          historical-fact import for someone who already had a record.

        Different people, more likely:
        - A birthdate relation of different, same_year or same_month_and_day. Birthdates rarely change; treat this as
          strong evidence against.
        - Age windows more than a year apart. Some events record age as of December 31 or at registration, so a gap of
          a few months is weak evidence.
        - Efforts on the same date in different events.
        - A common name with nothing else in common.
        - Matches found only on one side's person record (matched sources ["person"]), especially when that
          person's own ages aren't consistent: the details may have been copied from the other runner's effort.
          get_person_history shows when they arrived; suggest dismissing the pair and restoring the record with
          restore_person_details.
        - An email or phone relation of different on its own is weak evidence: people change both. Check
          last_used and person_record: an old address on one side and a new one on the other is expected.

        Look twice at a person whose own birthdates conflict, whose ages aren't consistent or whose genders aren't
        consistent: their record may already hold someone else's efforts. A gender relation of different, with each
        side consistent, is strong evidence against.

        When the evidence is thin either way, say "unsure" and leave the pair pending. A wrong merge is much harder to
        undo than a missed one.

        ## Choosing the survivor

        merge_people keeps the claimed record (a user has claimed it), then the one with more efforts, then the lower
        id; pass survivor_id only when there's a reason to keep the other. A claimed record's details are its user's
        to manage, so they never change except to fill blanks. If both records are claimed, they can't be merged:
        tell me, and I'll sort it out with the two users.

        ## Privacy

        The tools never return emails, phone numbers or birthdates; don't ask for them. Keep people's names and
        efforts within this conversation, and refer to a pair by its id.
      TEXT

      class << self
        def template(args)
          tier = args.with_indifferent_access[:tier].presence_in(::DuplicatePersonPair.tiers.keys)
          start = tier ? "the #{tier} tier" : "the definitive tier, then strong, then possible"
          text = "Help me review OpenSplitTime's duplicate person pairs, starting with #{start}.\n\n#{PROCEDURE}"

          ::MCP::Prompt::Result.new(
            description: description_value,
            messages: [::MCP::Prompt::Message.new(role: "user", content: ::MCP::Content::Text.new(text))]
          )
        end
      end
    end
  end
end
