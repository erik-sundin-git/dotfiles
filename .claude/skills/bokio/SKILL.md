---
name: bokio
description: Help with the user's bookkeeping in Bokio (Swedish enskild firma) through the `bokio` command - look up journal entries (verifikat), accounts, invoices and receipts, upload a receipt, or work out how to book something. Use whenever the user mentions Bokio, bokföring, verifikat, moms, kvitton or fakturor to book, or asks if something is booked or paid.
---

# Bokio

`bokio` (`nix/packages/bokio/`, installed by `programs/desktop-apps.nix`) talks to Bokio's Company API. Before a rebuild has installed it, run `python3 -I nix/packages/bokio/bokio.py`.

- **Reads:** `bokio entries [--query 'title~hyrbil'] [--since D] [--until D] [--account N] [--amount X]`, `accounts [text]`, `invoices [--status draft]`, `uploads [--unlinked]`, and `get <path> [key=value]` for any other endpoint. The lists take `--json`.
- **Writes:** only `upload <file> [--description T] [--entry ID]`. It is a dry run without `--yes`: show the user the dry run and get a yes before sending. The user books journal entries in Bokio's web UI; tell them what to fill in.
- **Not in the API:** unbooked bank transactions. Ask for a screenshot (`~/Pictures/Screenshots`, newest file). A journal entry created through the API could leave its bank transaction unbooked, and so booked twice.
- **Credentials:** gnome-keyring, `service bokio` with `key token` and `key company-id`. Never print them. The token comes from a private integration in Bokio (Premium plan, 5000 requests a month); a 403 usually means it lacks a scope.
- **This repo is public:** no names, amounts, ids or other bookkeeping data in the skill, code or commits.

## Booking

Look at how the same kind of cost was booked before (`bokio entries --query`) and follow it, unless it was wrong. Say when a tax question is uncertain instead of guessing.

- The company is an enskild firma on the cash method (`bokio get fiscal-years`): book on the payment date. Private payments use 2018.
- The company account is 1932, and Bokio's templates put input VAT on 2640.
- Rental passenger car: half the VAT is deductible. The template "Hyrbil Inrikes" halves it itself, so enter the **full** VAT from the receipt and check the preview. Damage waiver (skadekostnadseliminering) has no VAT and belongs in the rental cost.
- Costs for VAT-exempt work (some artist fees) give no VAT deduction: enter 0.
- When re-invoicing a cost, start from the net amount, so VAT isn't charged on VAT.
- A receipt that someone else reimburses as an outlay (utlägg) isn't the company's cost.
