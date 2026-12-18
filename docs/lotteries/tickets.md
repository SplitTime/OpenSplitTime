---
title: Tickets and Simulations
parent: Lotteries
nav_order: 4
---

# Tickets and Simulations

## Generating Tickets

Each entrant's **Number of tickets** says how many tickets they should hold, but no tickets exist until you generate them. You must generate tickets before the drawing.

When your entrants and ticket counts are final, click **Generate tickets** on the Setup page. OpenSplitTime creates the right number of tickets for every entrant and gives each ticket a reference number, starting at 10000. Reference numbers are assigned in random order, so an entrant's tickets are scattered through the range, not grouped together.

Until you generate tickets, the Setup page shows a reminder: **Tickets have not been generated**.

Once tickets exist, entrants can see their own ticket numbers on the Lottery's public page, as soon as the Lottery is [Live](../setup/#lottery-status).

## Checking Your Tickets

The **Divisions** card on the Setup page compares **Tickets Allocated** (the total of everyone's Number of tickets) with **Tickets Generated** for each Division. A green check mark beside the total means they match.

If you change an entrant's tickets after generating, or add or remove entrants, the two no longer match. The Setup page then shows **One or more entrants have mismatched tickets**, with a **Mismatched Entrants** table listing each entrant whose allocated and generated tickets differ.

- If the **generated** count is correct, edit the entrant and change their Number of tickets.
- If the **allocated** count is correct, delete the tickets and generate them again.

**Fix every mismatch before you draw.**

## Deleting and Regenerating Tickets

When tickets exist, the **Generate tickets** button becomes **Delete tickets**. Deleting tickets also deletes any draws. To confirm, you'll type `DELETE TICKETS`. Then click **Generate tickets** to create a fresh set.

Regenerating gives every ticket a new reference number. If you've already published ticket numbers, regenerate only if you have to, and let your applicants know their numbers have changed.

## Running Simulations

A simulation runs your drawing in full, at random, many times over, and reports what happened on average. Use it to answer questions such as "With these ticket rules, what are a first-time applicant's chances?" or "How many women can we expect in the field?" before you commit to Divisions and slot counts.

Simulations work only when tickets have been generated and no draws exist yet.

1. On the Setup page, click **Lottery > Run simulations**.
1. Enter **How many simulations?** and start the run. A few hundred is usually plenty.
1. The run continues in the background. Follow its progress, or come back later, from **Lottery > View simulations**.

Each simulation draws pre-selected entrants first, then draws tickets in every Division until its winner and wait list slots are full, just as on draw day. A finished run shows:

- **Simulation Context**: each Division's slots, wait list, and entrants by gender, as they stood when the run began
- **Results Summary**: the average number of men and women accepted and waitlisted in each Division, as a count and as a percentage

**Run simulations before draw day, and never while you're drawing.** Simulations make their draws in the Lottery itself and delete them after each round. A simulation running on draw day would collide with your real draws.

You can delete old simulation runs from the View simulations page.
