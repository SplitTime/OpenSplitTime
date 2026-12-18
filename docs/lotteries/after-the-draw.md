---
title: After the Draw
parent: Lotteries
nav_order: 6
---

# After the Draw

## Finishing the Lottery

When the drawing is over, set the Lottery to Finished with **Lottery > Set to Finished** on the Setup page. The public page then opens to the **Results** tab, which lists the accepted and waitlisted entrants in each Division, in draw order. If you've attached a [service form](#service-forms), accepted and waitlisted entrants can now download it.

## Withdrawals and the Wait List

Some accepted entrants will drop out before race day. Record each withdrawal on the **Manage Entrants** tab of the Lottery's admin pages.

The Manage Entrants tab lists each Division's **Accepted** entrants, its **Wait List**, and anyone who has **Withdrawn**, along with each entrant's service form status. To withdraw an entrant, check the **Withdrawn?** box on their row. To reinstate them, uncheck it.

A withdrawn entrant moves to the end of the Division's order, and everyone drawn after them moves up one place. If an accepted entrant withdraws, the first person on the wait list becomes accepted. You don't need to do anything else.

## Exporting Results

The **Results** menu on the Setup page offers four CSV exports:

- **Export in divisions**: a readable list of each Division's accepted entrants and wait list, in draw order, with names and locations.
- **Export to ultrasignup**: the accepted entrants, with names, genders, and birthdates, for admitting them to your race on UltraSignup. Each entrant's **External ID** goes in the Order ID column, so for this export, load your applicants with their UltraSignup order IDs as External IDs.
- **Export to ultrasignup with waitlist**: the same, followed by the wait list, in draw order.
- **Export with non-drawn entrants**: every entrant, drawn or not, with contact details, ticket count, and result.

## Bringing Entrants into Your Event Group

Accepted entrants can flow straight into the Event Group for your race, so you don't have to import them again.

1. Set up your Event Group and its Events. See [Event Construction](../../getting-started/event-construction/).
1. From the Event Group, go to **Admin > Construction > Entrants > Connections**.
1. Choose **OpenSplitTime Lottery** from the service dropdown.
1. Connect each Event to its Lottery. Lotteries from your Organization within a year of the Event are offered.
1. Click **Preview sync** to see which entrants will be added, updated, and removed, then click **Sync**.

The sync brings over the **accepted** entrants from the connected Lottery, with their names, genders, birthdates, and locations. **Wait list entrants are not brought over.** When someone comes off the wait list, they become accepted, and the next sync adds them.

**The sync also removes from the Event every entrant who is not an accepted entrant in the Lottery**, including withdrawn entrants and anyone you added another way. Always preview first.

Sync again whenever withdrawals change your field. A final sync shortly before race day keeps your Event and your Lottery in step.

## Service Forms

Many races require entrants to perform volunteer service or trail work before race day. OpenSplitTime can collect and track a signed form from each accepted and waitlisted entrant.

### Attaching the Blank Form

In the **Service Form** card on the Setup page, drag in your blank form and click **Attach**. The form must be a PDF of 2 MB or less. Use **Remove** to replace it with an updated form.

Entrants can download the form once the Lottery is [Finished](../setup/#lottery-status) and the form is attached.

### What Entrants Do

Entrants download the form, complete it, gather any required signatures, and upload it from their **Manage Service** page. They reach that page from **My Stuff** after signing in to OpenSplitTime with the email address they used to apply. Send your entrants to [Lotteries](../../user-info/lotteries/) in the User Information section for step-by-step instructions.

### Reviewing Completed Forms

When completed forms are waiting, the Manage Entrants tab shows a **Review service forms** button. It opens the first form waiting for review. Use **Previous** and **Next** to move between entrants.

For each form, choose a status from the review dropdown:

- **Accepted**: enter the **Completed date**, the date the service was performed, and optional comments, then click **Accept**.
- **Rejected**: enter comments explaining what's wrong, then click **Reject**. The entrant sees your comments and can remove the form, fix it, and upload a corrected one.
- **Under review**: the status of a form that has been uploaded but not yet accepted or rejected. Choose it to undo an earlier decision.

The **Service Status** column on the Manage Entrants tab shows where every entrant stands.
