---
title: Historical Facts
parent: Lotteries
nav_order: 3
---

# Historical Facts

Many lotteries give extra tickets for history: one more ticket for each year a person applied and wasn't drawn, extra tickets for volunteering or trail work, or a separate Division for past finishers. OpenSplitTime keeps that history as **Historical Facts**.

If every applicant in your Lottery gets the same number of tickets, you can skip this page and go straight to [Adding Entrants](../entrants/).

## What a Historical Fact Is

A Historical Fact records one thing one person did, in one year, for your Organization. Each fact has:

- **Kind**: what happened. See [Kinds of Facts](#kinds-of-facts) below.
- **Year**: the year it happened.
- **Quantity**: an optional number, for kinds that need one, such as hours of trail work or years of volunteering.
- **Comments**: optional notes.
- **External ID**: an optional identifier from another system, such as a registration order number.
- The person's details: **First Name**, **Last Name**, and **Gender** are required. Birthdate, email, phone, and location are optional, but each one makes it easier to match the fact to the right person.

Historical Facts belong to your Organization, not to any one Lottery, so the same facts can count toward this year's Lottery and next year's.

You don't need Historical Facts for race results that are already in OpenSplitTime. A ticket calculation can count starts and finishes directly from your past Events. Use Historical Facts for everything else: lottery applications, volunteering, results from years before you used OpenSplitTime, and anything else your ticket rules depend on.

## Kinds of Facts

The **Kind** dropdown on the fact form lists every kind. These are the ones most lotteries use:

| Kind | Use it for |
|---|---|
| Lottery Application | A person applied to your lottery in that year. Usually the most important kind, because it says who is applying this year and who applied in past years. |
| Finished, Dnf, Dns | A race result in that year that isn't already recorded in OpenSplitTime. |
| Volunteer Year | A year in which the person volunteered. |
| Volunteer Points | Volunteer credit measured in points, using Quantity. |
| Trail Work Hours | Hours of trail work, using Quantity. |
| Qualifier Finish | A finish at a qualifying race. Put the race in Comments. |
| Emergency Contact, Previous Email, Previous Name | Information that helps identify the person. These don't usually count toward tickets. |

Some kinds, including those ending in "Legacy", were created for particular lotteries. How each kind counts toward tickets depends entirely on your Lottery's [ticket calculation](../entrants/#ticket-calculations).

## Viewing Historical Facts

From your Organization, click the **Historical facts** tab. You can:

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

The **Import** menu also offers formats built for specific lotteries and registration exports, such as **Ultrasignup format**. If your applications come from a registration service and you'd like to load them directly, [contact us](mailto:mark@opensplittime.org) before using one of these formats so we can confirm it fits your export.

## Reconciling Historical Facts

A fact counts toward a person's tickets only once it is **reconciled**, that is, linked to a person in OpenSplitTime. Reconciling is what lets OpenSplitTime see that the "Jane Doe" who applied in 2024, the "Jane Doe" who volunteered in 2025, and the "Jane Doe" who finished your race in 2022 are the same runner.

### Auto Reconcile

Start with **Auto reconcile** on the Historical facts page. It runs in the background and handles the clear cases:

- A fact that matches a person on email, phone, or birthdate, or matches a person exactly, is linked to that person.
- A race result fact that matches an effort in one of your Events, by name, year, and outcome, is linked to the person who made that effort.
- A fact whose person details match another fact that is already reconciled is linked to the same person.
- A fact with no possible match at all gets a new person.

When it's done, a message tells you how many facts were reconciled and how many still need review.

### Reconciling by Hand

Click **Reconcile** to work through the rest. The Reconcile page shows one person's facts at a time. Facts with the same name, gender, birthdate, and state are grouped together. Beside them, OpenSplitTime lists **Possible Matching People**, with each person's location, contact details, and past efforts.

- If one of the people is a match, click **Match** on that person's card.
- If none of them is a match, click **Create new person**.
- Use **Previous** and **Next** to move between groups.

When nothing is left to reconcile, the page says so.

**Take care when matching.** A fact linked to the wrong person gives that person someone else's history, and possibly someone else's tickets. If you aren't sure, compare birthdates, locations, and past efforts, and when in doubt, create a new person.

**Reconcile again after every import.** A [ticket calculation](../entrants/#ticket-calculations) won't sync while any of the facts it depends on are unreconciled.
