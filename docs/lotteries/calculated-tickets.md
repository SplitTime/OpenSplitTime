---
title: Calculated Tickets
parent: Lotteries
nav_order: 7
---

# Calculated Tickets

The usual way to run a Lottery is to work out ticket counts yourself and [import them](../entrants/#import-a-csv). This page describes an alternative: OpenSplitTime works out ticket counts from history it keeps for your Organization. Most lotteries don't need it. If you're happy working out ticket counts in a spreadsheet, you can skip this page.

## Historical Facts Need Code to Mean Anything

OpenSplitTime keeps lottery history as **Historical Facts**, such as "Jane Doe applied to the lottery in 2024" or "Jane Doe did 12 hours of trail work in 2025". **By themselves, Historical Facts do nothing.** They don't add tickets, choose Divisions, or change your Lottery in any way. They are only a record.

Facts count toward tickets only when a **ticket calculation** reads them. A ticket calculation is code, written by OpenSplitTime to match one lottery's published rules for one year: for example, "one ticket, doubled for each year you applied and weren't drawn, plus one for each year you volunteered". The calculation combines your Historical Facts with your past results in OpenSplitTime and produces a list of applicants, each with a Division and a ticket count.

So unless a ticket calculation has been written for your Lottery, there's no reason to load Historical Facts. Talk to us first.

## Is It Worth It?

Calculated tickets can make sense when:

- your ticket rules depend on many years of history, such as consecutive applications, past finishes, or volunteer service
- most of that history is already in OpenSplitTime, or you're willing to load it
- you run the same lottery year after year and want the history kept in one place

It is more work than importing your own counts. Every fact has to be loaded and matched to the right person, and the calculation has to be written, and updated whenever your rules change. If your rules are simple, or you already track history in your own spreadsheet, [import your own counts](../entrants/#import-a-csv).

## The Steps

1. [Contact us](mailto:mark@opensplittime.org) with your ticket rules, well before applications close, so we have time to write and test your calculation.
1. [Load Historical Facts](#adding-historical-facts) for everything your rules depend on that isn't already in OpenSplitTime, including this year's applications.
1. [Reconcile](#reconciling-historical-facts) every fact to a person.
1. [Create your Lottery](../setup/) and its Divisions, named exactly as the calculation names them.
1. When we tell you your calculation is ready, choose it in the **Calculation class** dropdown under **Lottery > Edit lottery details**.
1. [Preview the calculation](#preview-calculations) and check it.
1. [Sync entrants](#sync-entrants-from-the-calculation) into your Lottery.

From there, the process is the same as any Lottery: [generate tickets](../tickets/), [draw](../drawing/), and [wrap up](../after-the-draw/).

## What a Historical Fact Is

A Historical Fact records one thing one person did, in one year, for your Organization. Each fact has:

- **Kind**: what happened. See [Kinds of Facts](#kinds-of-facts) below.
- **Year**: the year it happened.
- **Quantity**: an optional number, for kinds that need one, such as hours of trail work.
- **Comments**: optional notes.
- **External ID**: an optional identifier from another system, such as a registration order number.
- The person's details: **First Name**, **Last Name**, and **Gender** are required. Birthdate, email, phone, and location are optional, but each one makes it easier to match the fact to the right person. These details are never shown on public pages; only you, your organization's trusted stewards, and OpenSplitTime administrators can see them (see [Profile Privacy](../../user-info/profile-privacy/)).

Historical Facts belong to your Organization, not to any one Lottery, so the same facts can count toward this year's Lottery and next year's. Deleting a Lottery doesn't affect them.

You don't need Historical Facts for race results already in OpenSplitTime. A calculation can count starts and finishes directly from your past Events. Use Historical Facts for everything else: lottery applications, volunteering, results from years before you used OpenSplitTime, and anything else your rules depend on.

## Kinds of Facts

The **Kind** dropdown on the fact form lists every kind. These are the ones most often used:

| Kind | Use it for |
|---|---|
| Lottery Application | A person applied to your lottery in that year. Usually the most important kind, because it says who is applying this year and who applied in past years. |
| Finished, Dnf, Dns | A race result in that year that isn't already recorded in OpenSplitTime. |
| Volunteer Year | A year in which the person volunteered. |
| Volunteer Points | Volunteer credit measured in points, using Quantity. |
| Trail Work Hours | Hours of trail work, using Quantity. |
| Qualifier Finish | A finish at a qualifying race. Put the race in Comments. |
| Emergency Contact, Previous Email, Previous Name | Information that helps identify the person. These don't usually count toward tickets. |

Some kinds, including those ending in "Legacy", were created for particular lotteries. Which kinds count, and how much, depends entirely on your calculation. A kind your calculation doesn't read has no effect.

## Viewing Historical Facts

Owners and Lottery Managers see a **Historical facts** tab on the Organization page. From there you can:

- Search by name.
- Filter by kind, or by whether facts are reconciled.
- Add, edit, or delete individual facts.
- Click **Export CSV** to download the facts you're viewing as a CSV. The export runs in the background. When it's done, download it from your Export Jobs page.

## Adding Historical Facts

### One at a Time

Click **Add** on the Historical facts page and fill in the form.

### Importing a CSV

1. On the Historical facts page, click **Import > Standard format**.
1. Click **Download CSV Template** to get a blank template.
1. Fill in one row for each fact. The columns are **First Name**, **Last Name**, **Gender**, **Birthdate**, **Age**, **Email**, **Phone**, **City**, **State**, **Country**, **Address**, **Kind**, **Quantity**, **Comments**, **Year**, and **External ID**.
1. Save the file as CSV, drag it to the import page, and start the import.

In the **Kind** column, use the kind's name in lower case, with underscores in place of spaces, for example `lottery_application`, `finished`, `volunteer_year`, or `trail_work_hours`.

The import runs in the background. When it finishes, the new facts appear on the Historical facts page, unreconciled.

### Other Import Formats

The **Import** menu also offers formats built for specific lotteries and registration exports, such as **Ultrasignup format**. [Contact us](mailto:mark@opensplittime.org) before using one of these formats so we can confirm it fits your export.

## Reconciling Historical Facts

A fact counts toward a person's tickets only once it is **reconciled**, that is, linked to a person in OpenSplitTime. Reconciling is what lets OpenSplitTime see that the "Jane Doe" who applied in 2024, the "Jane Doe" who volunteered in 2025, and the "Jane Doe" who finished your race in 2022 are the same runner.

### Auto Reconcile

Start with **Auto reconcile** on the Historical facts page. It runs in the background and handles the clear cases:

- A fact that shares an email, phone, or birthdate with exactly one person whose first name fits, and nothing about them rules the match out, is linked to that person. A name and age alone are not enough; those facts wait for your review.
- A race result fact that matches an effort in one of your Events, by name, year, and outcome, is linked to the person who made that effort.
- A fact whose person details match another fact that is already reconciled is linked to the same person.
- A fact with no possible match at all gets a new person, unless its name is a placeholder such as "Anonymous Participant", which is left unreconciled.

When it's done, a message tells you how many facts were reconciled and how many still need review.

### Reconciling by Hand

Click **Reconcile** to work through the rest. The Reconcile page lists one card for each runner whose facts need a person, with more loading as you scroll. Facts with the same name, gender, birthdate, and state belong to one runner and are linked together. Each card shows the runner's contact details and a summary of their facts, such as "Lottery application 2025, 2026 · Finished 2019".

Below that are the people the runner might be, best first, each with:

- a status: **Sure**, **Likely**, **Possible**, or **Ruled out**;
- their past efforts in your organization, such as "Hardrock 2019 finished";
- a row of symbols comparing their name, email, phone, birthdate, and age with the runner's. Hover over a symbol for what it means.

Then:

- If one of the people is the runner, click **Same person**.
- If none of them is, click **New person**. When nobody in OpenSplitTime could be the runner, the card says so and offers only **New person**.

Each card disappears as soon as you click, so you can move straight on to the next. To reconcile one runner from the Historical facts page, choose **Reconcile** from that fact's menu.

Facts with a placeholder name, such as "Anonymous Participant", are not eligible to link to a person; see [Profile Privacy](../../user-info/profile-privacy/) for how runners can hide their names instead.

When nothing is left to reconcile, the page says so.

**Take care when matching.** A fact linked to the wrong person gives that person someone else's history, and possibly someone else's tickets. If you aren't sure, compare birthdates, locations, and past efforts, and when in doubt, create a new person.

**Reconcile again after every import.** The calculation won't sync while any of the facts it depends on are unreconciled.

## Preview Calculations

When a Lottery has a calculation, a **Preview Calculations** tab appears among its admin pages. It shows, from your Historical Facts as they stand right now:

- each calculated Division, with its number of applicants and tickets
- a lookup where you can find any applicant and see how their tickets were figured

**Nothing on the Preview Calculations tab changes your Lottery.** Use it to check the numbers. Spot-check a few applicants you know: a past finisher, a longtime applicant, a volunteer. If something looks wrong, the cause is usually a missing fact or a fact matched to the wrong person.

## Sync Entrants from the Calculation

When the preview looks right, click **Accept calculations** on the Preview Calculations tab, or use **Entrants > Sync entrants from Preview** on the Setup page. The sync runs in the background, and the Setup page shows a message when it's done.

The sync makes your entrant list match the calculation:

- Each applicant becomes a Lottery Entrant, in the Division and with the number of tickets the calculation gives.
- Entrants already in the Lottery are updated with their current Division and tickets.
- **Entrants who are not in the calculation are removed**, including any you added by hand or by CSV. Don't mix calculated tickets with imported or hand-entered entrants.

The sync won't start, and the Setup page tells you why, if:

- a Division in the calculation has no Division of the same name in your Lottery, or
- any of the Historical Facts behind the calculation are unreconciled.

You can sync as often as you like before the drawing. For example, sync once when applications close, then again after you fix any errors applicants report. After each sync, [generate tickets](../tickets/) again.
