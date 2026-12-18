---
title: Adding Entrants
parent: Lotteries
nav_order: 4
---

# Adding Entrants

You can add Lottery Entrants in three ways, all from the **Entrants** menu on the Setup page:

1. [Sync entrants from a ticket calculation](#sync-entrants-from-a-ticket-calculation), if your tickets are figured from Historical Facts
1. [Import a CSV](#import-a-csv), if you've already worked out each entrant's Division and tickets
1. [Add entrants one at a time](#add-entrants-one-at-a-time)

Whichever you use, add your [Divisions](../setup/#add-divisions) first. Every entrant belongs to a Division.

## Ticket Calculations

A **ticket calculation** turns your [Historical Facts](../historical-facts/) and past results into a list of applicants, each with a Division and a number of tickets. Every lottery has its own ticket rules, so OpenSplitTime writes each calculation to match the published rules of one lottery for one year.

If you'd like your tickets calculated this way, [contact us](mailto:mark@opensplittime.org) well before your drawing with your ticket rules. Once your calculation is ready, choose it in the **Calculation class** dropdown under **Lottery > Edit lottery details**.

### Preview Calculations

When a Lottery has a calculation, a **Preview Calculations** tab appears. It shows, from your Historical Facts as they stand right now:

- each calculated Division, with its number of applicants and tickets
- a lookup where you can find any applicant and see how their tickets were figured

**Nothing on the Preview Calculations tab changes your Lottery.** Use it to check the numbers. Spot-check a few applicants you know: a past finisher, a longtime applicant, a volunteer. If something looks wrong, the cause is usually a missing fact or a fact matched to the wrong person. See [Reconciling Historical Facts](../historical-facts/#reconciling-historical-facts).

### Sync Entrants from a Ticket Calculation

When the preview looks right, click **Accept calculations** on the Preview Calculations tab, or use **Entrants > Sync entrants from Preview** on the Setup page. The sync runs in the background, and the Setup page shows a message when it's done.

The sync makes your entrant list match the calculation:

- Each applicant becomes a Lottery Entrant, in the Division and with the number of tickets the calculation gives.
- Entrants already in the Lottery are updated with their current Division and tickets.
- **Entrants who are not in the calculation are removed**, including any you added by hand or by CSV.

The sync won't start, and the Setup page tells you why, if:

- a Division in the calculation has no Division of the same name in your Lottery, or
- any of the Historical Facts behind the calculation are unreconciled.

You can sync as often as you like before the drawing. For example, sync once when applications close, then again after you fix any errors that applicants report. After each sync, [generate tickets](../tickets/) again.

## Import a CSV

1. On the Setup page, click **Entrants > Import entrants from CSV**.
1. Click **Download CSV Template** to get a blank template.
1. Fill in one row for each entrant. **First Name**, **Last Name**, **Gender**, **Division Name**, and **Number of Tickets** are required.
1. Save the file as CSV, drag it to the import page, and start the import.

The template's columns are **First Name**, **Last Name**, **Gender**, **Birthdate**, **Age**, **Email**, **Phone**, **City**, **State**, **Country**, **External ID**, **Division Name**, **Number of Tickets**, and **Pre-selected**.

- **Division Name** must match the name of one of your Divisions. Capitalization doesn't matter.
- **Pre-selected** is `true` for an entrant who is guaranteed a place. Leave it blank otherwise.
- **Email** matters more than it looks. It's how accepted and waitlisted entrants find their [service forms](../after-the-draw/#service-forms): they sign in to OpenSplitTime with the email address they gave you.

An entrant can be entered in a Lottery only once. A second row with the same first name, last name, and birthdate is rejected.

## Add Entrants One at a Time

In the **Entrant Lookup** card on the Setup page, click **Add**. The form has the same fields as the CSV template.

To change or delete an entrant, find them in the Entrant Lookup card by name, state, or country, and use the edit or delete buttons on their card.

## Pre-selected Entrants

A **pre-selected** entrant is guaranteed a place: think of a past champion, a sponsored athlete, or a runner whose place was deferred from last year. Set **Pre-selected** to **Yes** on the entrant's form, or `true` in your CSV.

Pre-selected entrants still need at least one ticket. They are listed in the **Pre-Selected Entrants** card on the Setup page, and on draw day you draw them by hand before the random drawing begins. See [Drawing Pre-selected Entrants](../drawing/#drawing-pre-selected-entrants).

## Trying Things Out

To experiment before you have real applicants, use **Entrants > Generate entrants**. OpenSplitTime adds between 5 and 14 made-up entrants, each with a random number of tickets, to every Division.

When you're done, clear them out with **Entrants > Delete all entrants**. This permanently deletes every entrant in the Lottery, along with all tickets and draws. To confirm, you'll type a phrase shown on the screen.
