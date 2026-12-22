# Demo talk track

---

## Part 1 — Why the in-store server is not live yet

All five of these are real, and they are the actual reasons the sequence ran
this way.

### 1. Records were not tagged to a restaurant

An in-store server copies records by asking "is this mine?" — it reads the
branch tag on each record. We found **11 places in the app creating records with
no branch tag at all**: orders, menu items, tables, stock, purchase orders,
payment methods.

If we had installed servers first, those records would have been copied into the
wrong restaurant, or vanished. Every one of those is now fixed and live.

> "We had to make sure every record knows which restaurant it belongs to before
> any of it could be copied between locations."

### 2. One button could delete every restaurant's data

The Reset function deleted orders, stock and purchase history **across the whole
platform**, not just the restaurant that pressed it.

With servers in place, that would have replicated outwards. It now only ever
touches the branches that user owns.

> "We found and closed a fault that could have wiped every restaurant on the
> platform. That had to be fixed before anything was replicated."

### 3. Tax settings lived in each device's browser

Tax rate, tax label and service charge were stored **per device**. Two tills in
the same restaurant could bill at different rates, and clearing browser data
reset them silently.

A server cannot be the source of truth for billing while that is true. Settings
are now shared across every device in a branch.

### 4. Stock is stored as a total, not as movements

Stock is currently a single number per ingredient. When two databases merge,
totals overwrite each other and deductions are silently lost — a restaurant
would think it had stock it had already used.

Stock has to be recorded as individual movements (+5 received, −2 sold) so the
two sides can be merged without losing anything. **This is the next piece of
work.**

> "Stock has to be recorded as movements rather than totals, otherwise merging
> two databases loses sales. That is the next change."

### 5. Order numbers come from one shared counter

Bill numbers come from a single counter. A local server and the cloud would both
issue the same bill number — a serious problem for accounting and GST.

Each branch needs its own numbering first. **Also next.**

### If asked about hardware

> "Each location needs a small always-on machine, around ₹15–20,000, on a UPS.
> The setup is already written and scripted; it is a one-hour install per
> branch. We did not want to put hardware into restaurants before the data
> groundwork was finished."

---

## Part 2 — The demo script

### Opening (30 seconds)

> "The goal is simple: when the internet goes down, the restaurant keeps
> trading. I'll show you what's working today, then where we are on the rest.
>
> The work has run in a deliberate order — data correctness first, then the
> app on the device, then the in-store server. I'll explain why that order
> matters, because it's the reason some of this looks invisible from outside."

### Demo 1 — Settings shared across devices

Change the tax label on the laptop, open the phone, show it matching.

> "Settings used to live in each device's browser, so two tills could bill
> differently. They're now shared across every device in a branch, which is
> what lets a server be the single source of truth later."

### Demo 2 — Manager approval is now real

Cancel an item, enter `0000` → refused. Enter the real PIN → it works.

> "The manager PIN was being asked for but never checked — any four digits
> worked. It's now verified on the server, and every attempt is recorded in the
> audit log."

### Demo 3 — The app runs on the device *(the main one)*

Show aeroplane mode in the status bar. Open the app.

> "No internet at all. The app opens, knows who I am, remembers which branch
> this till is working in, and shows the full menu."

Tap two items into the cart.

> "I can take the order. What I can't do yet is send it — that's the in-store
> server, and it's the next milestone."

**Say that last line yourself, before anyone asks.** It turns the one gap into
evidence that you know exactly where you are.

### Closing

> "So: the device side is done. The data is correct, settings are centralised,
> approvals are enforced, and the app runs offline.
>
> What's left is the in-store server and syncing it with the cloud. Two short
> app changes come first — stock as movements, and per-branch bill numbers —
> both because merging two databases without them loses data.
>
> We're targeting a working pilot in one branch, then a rollout once it's run
> clean for two weeks."

---

## Part 3 — Hard questions

**"Why isn't the server done? It sounds like the main thing."**

> "It is the main thing, and it's also the most destructive to get wrong. A
> server that copies data outwards will faithfully copy mistakes too. We found
> three of those — unlabelled records, a reset that hit every restaurant, and
> per-device tax rates. Fixing them first means the server can be switched on
> without risking live data."

**"Can we take orders offline today?"**

> "Not yet. The app runs and the menu is there, but sending the order needs the
> in-store server. That's the next milestone."

**"How long?"**

> "Two short app changes, then the server install, then the sync engine. The
> sync engine is the substantial piece — that's where the real engineering is.
> I'd rather give you a date once the first branch is running than guess now."

*(Give a range only if pushed, and err long. A missed date costs more than a
cautious one.)*

**"What if the shop's machine fails?"**

> "A manager switches that store to the cloud with one action, and service
> continues. It's deliberately a manual, store-wide switch — if tills failed
> over individually you'd get two tills writing to two different databases, with
> duplicate bill numbers and orders the kitchen never sees."

**"Is any of this live in restaurants now?"**

> "Yes. Everything I've shown is live on the production system today."

---

## Part 4 — Before you walk in

- [ ] Open the app on the phone **while online**, shortly before — offline it
      cannot renew an expired login
- [ ] Have the recorded video ready as a fallback
- [ ] Aeroplane mode, not the venue WiFi — instant, and visibly not your fault
- [ ] Have the laptop on the same screen share for the settings demo

**Do not claim** orders sync offline, or that devices share data offline. Neither
is true yet, and both are the first thing someone will test.
