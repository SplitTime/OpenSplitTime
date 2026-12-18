---
title: Creating a Lottery
parent: Lotteries
nav_order: 2
---

# Creating a Lottery

## Create the Lottery

1. Open your Organization from **My Stuff > My Organizations** and click the **Lotteries** tab.
1. Click **Add**.
1. Fill in the form and click **Create Lottery**.

The form asks for:

- **Name**: for example, "2027 Sufferfest Lottery". The name must be unique within your Organization.
- **Scheduled start date**: the day of the drawing.
- **Status**: leave this at **Preview** for now. See [Lottery Status](#lottery-status) below.
- **Calculation class**: leave this at **None** unless OpenSplitTime has set up a ticket calculation for your Lottery. See [Ticket Calculations](../entrants/#ticket-calculations).
- **Concealed (invisible to the public)?**: checked by default. Leave it checked while you set things up.

After you create the Lottery, OpenSplitTime takes you to its **Setup** page. That's where you'll do most of your work. You can return to it any time from the Lottery's public page by clicking **Admin**.

To change any of these details later, use **Lottery > Edit lottery details** on the Setup page.

## Add Divisions

Every Lottery needs at least one Division. In the **Divisions** card on the Setup page, click **Add** and enter:

- **Name**: for example, "Men", "Women", "Never Started", or "General Lottery". Each Division in a Lottery needs its own name.
- **Winner slots**: the number of entrants from this Division who will be accepted.
- **Wait list slots**: the number of entrants from this Division who will be placed on the wait list. Use `0` if you don't keep a wait list.

The Divisions card keeps a running summary for each Division and for the Lottery as a whole: slots, entrants, pre-selected entrants, and tickets allocated, generated, and drawn. Check it often while you set up.

If you plan to [sync entrants from a ticket calculation](../entrants/#sync-entrants-from-a-ticket-calculation), each Division name must exactly match the division names the calculation produces.

## Lottery Status

A Lottery is always in one of three statuses. Change the status from the Setup page using **Lottery > Set to Preview**, **Set to Live**, or **Set to Finished**.

1. **Preview:** Use this status while you set up. If the Lottery is public, applicants can find their names on the Entrants tab of the public page, but ticket numbers, draws, and results stay hidden.

1. **Live:** Use this status on draw day. Ticket numbers appear, and the public **Draws** tab updates live as you draw, so applicants can watch from anywhere.

1. **Finished:** Use this status once the drawing is over. The public page opens to the **Results** tab, and accepted and waitlisted entrants can download your [service form](../after-the-draw/#service-forms) if you have attached one.

## Going Public (or Private)

**A new Lottery is concealed**, so only you and your Lottery Managers can see it. When you're ready for applicants to look themselves up, use **Lottery > Make public** on the Setup page. Use **Lottery > Make private** to hide it again.

Making a Lottery public and setting it Live are separate steps. Many organizers make the Lottery public in Preview a week or two before the drawing so applicants can check their names and ticket counts.

## Deleting a Lottery

A Lottery and everything in it can be deleted from the **Edit lottery details** page. This permanently removes its Divisions, entrants, tickets, draws, and simulations. Historical Facts belong to your Organization, not to the Lottery, so they are not affected.
