---
title: Profile Privacy
parent: User Information
nav_order: 2
---

# Profile Privacy

OpenSplitTime publishes most event participation data on public pages and through its API. This page describes the controls you have over what appears publicly.

## Hiding your age

If you have claimed your person record, you can suppress your age on public pages:

1. Sign in and go to your profile.
2. Click **Edit**.
3. Check **Hide my age on public pages** and save.

When enabled, your age is omitted from:

- Your public person profile and bio line
- Your effort history and event results pages
- The `currentAge` and `age` fields in API responses

Your birthdate is still stored and is used internally for age-group scoring.

### What remains visible

- **Age-group categories.** If an event places you in an age-group category (for example `M40-49`), that category is still visible on public results pages. Hiding your age does not move you out of your age group or remove you from age-group awards.
- **Other profile fields.** Your name, gender, location, and event history remain public unless the event itself is concealed.

### Who can still see your age

Administrators and event organizers authorized to edit your person record still see your real age in the admin UI and through the API. This is intentional — race directors need that information to run their events.

## Showing only your initials

If you have claimed your person record, you can replace your full name with initials on public pages:

1. Sign in and go to your profile.
2. Click **Edit**.
3. Check **Show only my initials on public pages** and save.

When enabled, your name is displayed as initials (for example, "Mark Oveson" becomes "M. O.") on:

- Your public person profile and the people index
- Effort history and event results listings
- CSV exports of event results
- `firstName` and `lastName` fields in API responses

Your first and last name are still stored in the database so that results remain correctly attributed to you. Only the display is obscured.

### If you asked an event organizer to keep you anonymous

An organizer may have entered you under your real name, or under a placeholder such as "Anonymous Participant".

- **Under your real name:** claim your person record, then choose **Show only my initials** and **Hide my age** as described above, or ask OpenSplitTime to do it for you. Your name is public until one of these is done.
- **Under a placeholder:** those results are anonymous, and they stay out of your person record and your effort history.

### Who can still see your full name

Administrators and event organizers authorized to edit your person record still see your real name in the admin UI and through the API. Race directors need that information to run their events.

## Hiding private contact information

Email address, phone number, birthdate, and emergency contact information are never shown on public pages. They are only exposed through the API to administrators and event organizers authorized to edit your record.

## Claiming your person record

To use any of these controls, you need to claim your person record first. Sign in, open your person page, and click **This is me**. Once claimed, you can edit your own profile directly.

You will see the button when both of these are true:

- The email you sign in with is the email on your person record.
- Your first or last name is the same as the one on your person record.

If the emails don't match, or your record has no email, [contact us](mailto:mark@opensplittime.org) and we'll help you link it.

Claim only your own record. To follow a friend or family member, you don't need to claim theirs: open their entry in a race and use the **Notify me** buttons to get updates by email or text.

## Keeping your details current

Once you've claimed your person record, OpenSplitTime leaves its location, email and phone to you: signing up for a race or a lottery doesn't change them. To see what your record holds, click **My Stuff** in the navigation. The **My Runner Profile** card shows your location, email, phone and birthdate, with links to your public person page and to **Edit**.

If your most recent race or lottery entry gave a different location, email or phone, the card says so. Nothing changes unless you edit your profile.
