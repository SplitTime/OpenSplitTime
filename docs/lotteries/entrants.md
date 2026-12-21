---
title: Adding Entrants
parent: Lotteries
nav_order: 3
---

# Adding Entrants

Before you add entrants, add your [Divisions](../setup/#add-divisions). Every entrant belongs to a Division.

Each entrant needs a Division and a **Number of tickets**. Work these out however your ticket rules say. Most organizers keep a spreadsheet of applicants, add a column for the Division and a column for the ticket count, and import it.

You can add entrants two ways, both from the Setup page:

1. [Import a CSV](#import-a-csv), the usual way
1. [Add entrants one at a time](#add-entrants-one-at-a-time), for a handful of entrants or for corrections

## Import a CSV

1. On the Setup page, click **Entrants > Import entrants from CSV**.
1. Click **Download CSV Template** to get a blank template.
1. Fill in one row for each entrant. **First Name**, **Last Name**, **Gender**, **Division Name**, and **Number of Tickets** are required.
1. Save the file as CSV, drag it to the import page, and start the import.

The template's columns are **First Name**, **Last Name**, **Gender**, **Birthdate**, **Age**, **Email**, **Phone**, **City**, **State**, **Country**, **External ID**, **Division Name**, **Number of Tickets**, and **Pre-selected**.

- **Division Name** must match the name of one of your Divisions. Capitalization doesn't matter.
- **Number of Tickets** is the number of chances this entrant gets in the drawing. Use `1` if everyone gets the same chance.
- **Pre-selected** is `true` for an entrant who is guaranteed a place. Leave it blank otherwise. See [Pre-selected Entrants](#pre-selected-entrants).
- **Email** matters more than it looks. It's how accepted and waitlisted entrants find their [service forms](../after-the-draw/#service-forms): they sign in to OpenSplitTime with the email address they gave you.
- **Birthdate**, **Email** and **Phone** also help OpenSplitTime match entrants with their past results. These details are never shown on public pages; only you, your organization's trusted stewards, and OpenSplitTime administrators can see them (see [Profile Privacy](../../user-info/profile-privacy/)).
- **External ID** is optional. Use it for an identifier from your registration service, such as an UltraSignup order ID. It is included in the [UltraSignup exports](../after-the-draw/#exporting-results).

An entrant can be entered in a Lottery only once. A second row with the same first name, last name, and birthdate is rejected.

If you find a mistake after importing, fix it on the entrant's record, or delete all entrants and import a corrected file. See [Starting Over](#starting-over).

## Add Entrants One at a Time

In the **Entrant Lookup** card on the Setup page, click **Add**. The form has the same fields as the CSV template.

To change or delete an entrant, find them in the Entrant Lookup card by name, state, or country, and use the edit or delete buttons on their card.

## Pre-selected Entrants

A **pre-selected** entrant is guaranteed a place: think of a past champion, a sponsored athlete, or a runner whose place was deferred from last year. Set **Pre-selected** to **Yes** on the entrant's form, or `true` in your CSV.

Pre-selected entrants still need at least one ticket. They are listed in the **Pre-Selected Entrants** card on the Setup page, and on draw day you draw them by hand before the random drawing begins. See [Drawing Pre-selected Entrants](../drawing/#drawing-pre-selected-entrants).

## Letting Applicants Check Their Entries

Once your entrants are loaded, consider making the Lottery [public](../setup/#going-public-or-private) while it is still in Preview. Applicants can look themselves up on the public page and check their Division and ticket count, and tell you about mistakes before the drawing, while they are easy to fix.

## Trying Things Out

To experiment before you have real applicants, use **Entrants > Generate entrants**. OpenSplitTime adds between 5 and 14 made-up entrants, each with a random number of tickets, to every Division.

## Starting Over

**Entrants > Delete all entrants** permanently deletes every entrant in the Lottery, along with all tickets and draws. To confirm, you'll type a phrase shown on the screen. Use it to clear out made-up entrants, or to replace your entrants with a corrected import.
