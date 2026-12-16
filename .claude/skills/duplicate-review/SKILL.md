---
name: duplicate-review
description: Review OpenSplitTime's duplicate person pairs with an administrator through the OpenSplitTime MCP tools (list_duplicate_pairs, get_duplicate_pair, dismiss_duplicate_pair). Use when an admin asks to review, triage or clear duplicate people, or asks whether two runners are the same person.
---

# Reviewing duplicate people

A nightly scan flags pairs of person records that may be the same runner, in three tiers: `definitive` (contact
details and birthdate agree), `strong` and `possible` (name and age only). The admin decides each pair. Your job is to
gather the evidence, recommend, and act only on what the admin confirms.

## Procedure

1. Call `list_duplicate_pairs` to see the pending counts, then work one tier at a time, `definitive` first. Take a
   batch of about 10 pairs.
2. For each pair in the batch, call `get_duplicate_pair` and weigh the evidence below.
3. Present the batch as a short table: pair id, the two names, your recommendation (merge, dismiss or unsure) and
   the deciding evidence in a few words. Put the unsure ones last.
4. Act only on what the admin confirms, a pair at a time or an approved batch:
   - **Dismiss:** call `dismiss_duplicate_pair` with `dry_run` left as true, show the preview, then call it again
     with `dry_run: false`. For an approved batch, preview one, then commit the rest without previewing each.
   - **Merge:** there is no merge tool yet. Give the admin the survivor and the target (see below); they merge on the
     review page at `/admin/duplicate_person_pairs`, which has a button for each direction.
5. Move to the next batch. Stay under 60 requests a minute; after a "Too many requests" error, wait a minute, then
   repeat the refused call.

## Evidence

The same runner, more likely:
- `same_birthdate: true`, or `same_email` / `same_phone` true. (`null` means unknown, not different.)
- Race histories that don't overlap and that join up: one record's efforts end where the other's begin, or they
  alternate across years.
- Ages that agree: their age at each effort rises with the event dates, and their current ages are within a year or
  two.
- Name variants: a nickname (Rob / Robert), a middle name added or dropped, a hyphen or apostrophe moved, a married
  name with the same first name, age and location history, or a garbled character such as `Oâ€™Brien` for
  `O’Brien`.
- A location change that fits a move (one state for older efforts, another for newer).
- A record with no efforts but lottery entries or historical facts: often created by a lottery or a historical-fact
  import for someone who already had a record.

Different people, more likely:
- `same_birthdate: false`. Birthdates rarely change; treat this as strong evidence against.
- Efforts on the same date in different events, or current ages more than 2 years apart.
- A common name (several records named the same) with nothing else in common.
- `same_email: false` alone is weak evidence: people change email addresses.

When the evidence is thin either way, say "unsure" and leave the pair pending. A wrong merge is much harder to undo
than a missed one.

## Choosing the survivor

The claimed person survives (a user has claimed the record), then the one with more efforts, then the lower id. If
both records are claimed, they can't be merged: tell the admin, who has to sort it out with the two users.

## Privacy

The tools never return emails, phone numbers or birthdates, and you shouldn't ask for them. People's names and race
histories are private to this conversation: don't repeat them outside it, and refer to a pair by its id.
