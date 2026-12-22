# Blennix POS — The Offline Shop Server

### What we built, why, and how it works

> Everything described here lives in this folder. Nothing was published, uploaded
> or stored anywhere else.

---

# Part 1 — The short version

## The goal in one sentence

**When a restaurant's internet goes down, the shop keeps taking orders and
settling bills, and everything catches up with the cloud by itself when the
internet comes back.**

## The picture

```
 BEFORE                                  AFTER

  Phones / tills                          Phones / tills
       |                                       |   shop WiFi
       |  internet                             v
       v                                 +--------------------+
  +-----------+                          |  SHOP COMPUTER     |
  |  Cloud    |                          |  (local server)    |  <- always reachable
  | (Supabase)|                          +--------------------+
  +-----------+                                 |  internet
                                                v  (when it is there)
  Internet down = shop stops             +-----------+
                                         |  Cloud    |  <- catches up on its own
                                         +-----------+

                                         Internet down = shop keeps trading
```

## What got done

| # | Area | What we did | Status |
|---|------|-------------|--------|
| 1 | Safety first | Fixed dangerous bugs in the live system before building anything | ✅ Live |
| 2 | Offline app | Phone app opens and shows the menu even with no internet | ✅ Live |
| 3 | Shop server | A full copy of the system running on a computer in the shop | ✅ Working |
| 4 | Real data | Real menu, tables and staff copied onto the shop server | ✅ Working |
| 5 | Sync engine | Orders go up to the cloud; menu and staff come down — automatically | ✅ Working |
| 6 | Status line | Staff see "In step with the cloud" or an amber "Working offline" bar | ✅ Live |
| 7 | Security | Closed a leak where any manager could read every restaurant's staff PINs | ✅ Live |
| 8 | Audit names | Audit log shows who did what, without exposing PINs | ✅ Live |
| 9 | Offline billing | Settling a bill offline now takes ingredients off stock correctly | ✅ Working |
| 10 | Easy setup | Scan a QR code → till on the phone in 10 seconds. One command starts everything | ✅ Working |
| 11 | Live updates between devices | Device B now sees Device A's change instantly | ✅ Working |

## Proof it works

```
 Order taken on a phone with NO internet       Arrived in the cloud
 -----------------------------------------    ----------------------------
 local #2   Rs.525   2 items             ->    cloud #136   all items intact
 local #3   Rs.924   3 items             ->    cloud #137   all items intact
 local #4   Rs.441   3 items             ->    cloud #138   all items intact
 local #5   Rs.704   4 items             ->    cloud #139   all items intact
```

## Still to do

- **The real shop computer** — a mini-PC instead of the development laptop
- **Starts on its own at power-on**, plus backups
- **Change the shared cloud password** — it was used throughout development

## How to run it (three commands)

```powershell
cd D:\Dines\dinesmart-hub-main\demo-stack
.\start-local.ps1        # starts everything, opens two named windows
.\test-local.ps1         # health check - expect 21 passed
```

Then open `http://localhost:8080/connect` on the laptop and scan the QR code
with a phone.

---
---

# Part 2 — The full story, explained

## 1. Where we started

Blennix POS is a restaurant billing system already in daily use.

| Piece | What it is |
|---|---|
| **Built with** | Lovable (an AI app builder) |
| **Website hosted on** | Netlify — `possystemblennix.netlify.app` |
| **Database and logins** | Supabase (a cloud database) |
| **Used by** | 6 restaurants, each with branches |
| **Who can do what** | Decided inside the database by rules ("RLS"), by role: super admin → admin → owner → branch manager → employee |

**The problem:** every phone and till talks straight to the cloud. When the
internet drops, nothing works — no orders, no bills, no kitchen tickets.

---

## 2. The big decisions

### Decision A — Every device always talks to the shop computer

We considered letting each phone decide for itself: "cloud when the internet is
up, shop computer when it is down". We **rejected** that, because on a flaky
connection it causes chaos:

```
  Flaky internet, each device choosing for itself:

  Till A  -> on the cloud          -> issues bill #42
  Till B  -> on the shop computer  -> also issues bill #42   <- clash
  Kitchen -> sees only half the orders
  Table 5 -> seated twice
```

Instead, **every device always talks to the shop computer**, and only the shop
computer talks to the cloud. One source of truth inside the shop. The "switch"
between online and offline happens inside that computer, so staff never notice.

### Decision B — Why the normal website link cannot switch to offline by itself

We were asked: *"Can the normal Netlify link just switch to offline mode?"* No,
for three reasons:

1. **The browser forbids it.** A secure page (`https://`) is not allowed to
   talk to a plain shop address (`http://192.168…`). There is no setting to
   change this.
2. **Names stop working first.** A friendly web address needs the internet to
   be looked up. A plain number address (like `192.168.1.6`) never does. So the
   "friendly" option is actually the fragile one during an outage.
3. **The clash problem above.**

So instead we **hid the address**: staff scan a QR code once, add an icon to the
home screen, and never see an address again (section 13).

### Decision C — Safety before features

Before building anything offline, we fixed problems in the live system that
would have made syncing dangerous (section 3).

---

## 3. Phase 0 — Making the live system safe

These were all done through Lovable, using step-by-step prompts with built-in
safety checks, and each was tested on the live site afterwards.

| Problem found | Why it mattered | Fix |
|---|---|---|
| **"Reset data" wiped every restaurant** | The owner's reset button deleted rows across *all six* restaurants, not just their own | Limited to the owner's own branch; added a "preview first" mode that deletes nothing |
| **Records with no branch label** | A shop server copies records by asking "is this mine?". Records with no branch can't be sorted | Every screen that creates records (26 places) now attaches the branch. A new helper picks the right branch or asks |
| **One unlabelled leftover row** | Would have confused syncing | Repaired; table seating records locked down by branch |
| **Settings only saved on one device** | Change a setting on one till, the others never knew | Settings moved into the database, shared per branch |
| **Manager PIN only checked on screen** | Anyone could skip the PIN check | PIN now checked by the server, with a limit on wrong guesses |

---

## 4. The offline phone app (first demo)

Before the shop server existed, we made the phone app survive being offline:

- **Installs like an app** and opens even in aeroplane mode
- **Remembers who you are** (your role) when offline
- **Remembers which branch** the till belongs to
- **Remembers the menu and tables**, so the billing screen still shows dishes

Limit, stated honestly at the time: the phone could *show* things offline but
could not *send* an order anywhere. That is what the shop server solves.

---

## 5. The shop server

A complete, private copy of the system that runs on one computer in the shop.
It lives in the `demo-stack/` folder.

```
                    THE SHOP COMPUTER
  +-------------------------------------------------------+
  |                                                       |
  |   App server  (port 8080)  -- the website staff use   |
  |        |                                              |
  |        v                                              |
  |   Gateway  (port 8000)  -- one front door             |
  |     |        |          |                             |
  |     v        v          v                             |
  |   Logins   Data API   Live updates                    |
  |     \        |          /                             |
  |      v       v         v                              |
  |        Database  (port 54322)                         |
  |                                                       |
  |   Sync worker  -- carries data to and from the cloud  |
  +-------------------------------------------------------+
```

**How it was built without a cloud database password:** Lovable manages the
cloud, so there was no password to copy the database. Instead we rebuilt it from
the project's own 41 setup files — the same instructions that built the real
one.

**Lessons learned building it:**

- One setup script ran before the database was ready and broke the whole build
  three times. It now runs at the right moment.
- The computer's network address changes whenever it moves to a different WiFi.
  The start-up script now detects the new address and updates everything.

---

## 6. Getting real data onto the shop server

```
  Live website  --(export, using your existing login)-->  a file
       file     --(load script)-->  shop server
```

- Real menu, categories, tables, ingredients, staff and roles were copied
  across. **Orders were not** — they flow through sync instead.
- Every staff member was recreated with **the same internal ID** as in the
  cloud. Without that, their roles and branches would not line up.
- On the shop server, everyone signs in with their **real email** and the local
  password `demo1234`.

**Bug found:** copied logins failed with a server error. Some empty fields were
stored as "nothing" where the login service expected "blank". Fixed for all 13
accounts and built into the load script.

---

## 7. The sync engine

A small program (the **sync worker**) that keeps the shop and the cloud in step.

```
  Every 20 seconds:
  +-----------------------------------------------------+
  |  1. Any new or changed orders?                      |
  |       yes -> send them up to the cloud              |
  |       no  -> check the internet is actually there   |
  |  2. Every 5 minutes: bring menu, prices, staff down  |
  |  3. Record "online / offline / N waiting"           |
  |       (this is what the status line on screen shows)|
  +-----------------------------------------------------+
  Internet down?  -> keep the orders safe, try again next round
```

**The rules that make it safe:**

| Rule | Why |
|---|---|
| An order keeps **the same ID** in both places | Sending it twice is harmless — the cloud recognises it |
| The **bill number is never sent** | The cloud gives its own, so an offline shop can never clash with live billing |
| **Only this shop's branch** is touched | One shop can never affect another |
| A round **only starts after the last one ends** | Slow rounds can never pile up |

**Bugs found and fixed along the way:**

| Bug | What went wrong | Fix |
|---|---|---|
| Rounds piling up | A fixed timer started new rounds before old ones finished | Each round now waits for the previous one |
| Frozen worker | Every database query went through a slow Docker command that got stuck | Connects to the database directly — much faster |
| Same order sent forever | The database keeps time to the microsecond; JavaScript only to the millisecond. The order always looked "changed" | The time is now taken straight from the database |
| Two app servers at once | An old one held the port; the new one quietly moved | Start-up now closes old copies first |
| **"Online" during an outage** | With nothing to send, the worker never checked the internet, so the screen kept saying "in step" | Every quiet round now checks the cloud is reachable |
| Near miss: permanent "offline" | The first version of that check was refused by the cloud and would have shown "offline" forever | Caught in testing before it went live |
| Fix that didn't take effect | The worker had been running for 43 hours on old code | New `start-worker.ps1` always restarts it cleanly |

---

## 8. The status line staff see

A small line at the top of every screen. On the normal cloud website it shows
nothing at all — the live site looks exactly as before.

| What staff see | What it means |
|---|---|
| grey ✓ *In step with the cloud — last sent 19:42* | Normal day |
| amber ☁ *Working offline — 3 orders saved here* | Internet is down; 3 orders are safe and waiting |
| *Sending 3 orders to the cloud…* | Internet is back; catching up |

---

## 9. Security fix — staff PINs were readable across restaurants

**Found** in the very first review; Lovable's own scanner later flagged it as
critical too.

**The problem:** a rule in the database let any manager or owner read **every**
staff profile on the platform — names, emails, phone numbers and **POS PINs** —
including other restaurants'. A second rule let them **change** those profiles.
Since signing in to the till is "email + 4-digit PIN", this was serious.

**The fix:** managers and owners now see only their own restaurant's staff.

| Who | Before | After |
|---|---|---|
| Super admin / admin | everyone | everyone (by design) |
| Owner | everyone on the platform | own restaurant only |
| Branch manager | everyone on the platform | own branch only |
| Employee | own profile | own profile |
| **Another restaurant's owner** | **all your staff and PINs** | **only themselves** |

Tested on the shop server first, then applied to the live system. Confirmed
live.

---

## 10. Follow-up — names in the Audit Log

**What the security fix broke:** two screens (Audit Log, Void & NC Log) looked
up staff names by reading the whole staff table. After the fix, a manager could
no longer see the owner's name, so an order the owner settled showed as
**"System"**. An audit log that names the wrong person is worse than useless.

**Why we didn't just undo it:** that table holds PINs. Letting a manager read
the owner's row would let them sign in as the owner.

**The fix:** a separate **names-only lookup** — name and email, never PIN or
phone, and only for people in your own restaurant. The internal software team is
hidden from restaurants.

```
  Audit Log, as a branch manager:
    before the follow-up:   Order #2  Staff: System
    after the follow-up:    Order #2  Staff: Restaurant Owner
```

**Something we discovered:** Lovable saves database changes in a folder called
`drizzle/migrations/`, not in `supabase/migrations/` where the rest of the
history lives. Our shop server is built from `supabase/migrations/`, so it would
have been rebuilt with the old leak. Both security changes were added to the
shop server's build file (`demo-stack/schema.sql`) so it stays in step.

---

## 11. Offline billing — stock now counts correctly

**The problem:** when a bill is settled, the system takes the ingredients off
stock (sell a biryani → chicken and rice come off). That only happens when an
order **changes** to "settled". An order taken *and* settled offline arrived in
the cloud **already settled** — so the stock never moved. Then the next sync
copied the cloud's wrong figure back down to the shop.

**In plain terms:** sell 20 biryanis during an outage, and afterwards the
system still thinks all the chicken is in the fridge.

**The fix — no change to the live database was needed:**

```
  BEFORE (stock never moved)          AFTER (stock moves exactly once)

  send order as "settled"  --X        1. send order as "new"
                                      2. send its dishes
                                      3. change it to "settled"
                                             |
                                             v
                                      cloud's own stock rule fires
```

The cloud now sees the order happen in the same order it really did, so its
existing stock rule works normally. And the sync no longer copies stock levels
down while orders are still waiting to go up.

**Tested 5 out of 5, twice:**

| Test | Stock moved | Result |
|---|---|---|
| Order arrives already settled (the old way) | 0 | ✅ confirms the bug existed |
| Order replayed: open → dishes → settle (the fix) | 20 | ✅ counted once |
| Same order sent again (a retry) | 0 | ✅ never counted twice |
| Normal online bill | 20 | ✅ unchanged |
| Order cancelled instead of settled | 0 | ✅ safe |

---

## 11b. Live updates between devices

**The problem:** two phones on the same shop WiFi could not see each other's
work. Device A took an order; device B's screen showed nothing until it was
refreshed by hand. On the cloud this had always worked.

**What was already right:** the app is built for this. Six screens listen for
live changes — Active Orders, Billing, Kitchen Display, Tables, Alerts and the
Employee Dashboard. The shop database was already set up to broadcast changes to
orders, tables, table seating and stock alerts. So nothing in the app needed
touching.

**The actual cause.** The live-updates service can serve many shops at once, so
it works out *which shop* a device belongs to from the web address it was called
on — it takes the first part of that address as the shop's name. Inside our shop
server, the registered shop is called `realtime-dev`, but the gateway was calling
the service by the plain name `realtime`. No shop by that name existed, so every
single device was turned away. Its own log said so plainly:

```
  external_id=realtime  error_code=TenantNotFound
  TenantNotFound: Tenant not found: realtime
```

```
  BEFORE                              AFTER

  phone -> gateway                    phone -> gateway
              |                                  |
              v  calls it "realtime"             v  calls it "realtime-dev..."
     live-updates service                live-updates service
     "no such shop" -> refused           "that's my shop" -> connected
```

**The fix:** we gave the service a second name on the shop server's internal
network, `realtime-dev.supabase-realtime`, and pointed the gateway at that name.
This is exactly how the official setup names it, and for this reason. Two lines
of shop-server settings changed. **Nothing in the app, the live website or the
cloud was touched.**

**Proved working**, over the same network address phones use:

| Check | Result |
|---|---|
| Device B's subscription accepted | ✅ (was refused before) |
| New order on A appears on B | ✅ |
| Order status change on A appears on B | ✅ |
| Table becoming occupied appears on B | ✅ |
| Still works after a restart | ✅ |

**And it can never fail silently again.** Every other check passed for weeks
while devices were completely unable to see each other. The health check now
connects like a real phone, makes a change, and waits to see it come back:

```
  PASS  devices see each other's changes          working
```

---

## 12. The tests we ran

| What | How | Result |
|---|---|---|
| Phone ↔ shop computer over WiFi | Order placed on phone, seen on laptop | ✅ |
| Full offline loop | Internet off, order taken, internet on, order in cloud | ✅ 4 orders |
| Status bar during an outage | Mobile data off on hotspot | ✅ amber bar in ~35 s |
| Offline billing stock | 5 cases on the shop server | ✅ 5/5, run twice |
| Security, every role | Real sign-in as each role | ✅ |
| Security on the live site | Read-only check after each fix | ✅ |
| Live updates between devices | Two clients over the LAN, 3 cases | ✅ 3/3 |
| Health check | `test-local.ps1`, 22 checks | ✅ 20 pass, 2 firewall warnings |
| Backup restores everything | Every row deleted and replayed inside a transaction, then rolled back | ✅ 33/33 tables byte for byte |
| The installer's own steps | Boot task, backup task, shortcuts, quoting, batch files | ✅ 17/17 |
| Recovery from cold | Laptop off two days, new WiFi | ✅ one command |

All tests that created data ran on the shop server only, with the sync worker
stopped first so nothing test-related could reach the live system. Test rows
were deleted and stock levels restored afterwards.

---

## 13. Making it easy for staff

**The Connect screen** — open `http://localhost:8080/connect` on the shop
computer:

```
  +--------------------------------------------------+
  |          Put the till on your phone              |
  |                                                  |
  |   [ QR CODE ]    1. Join the shop WiFi           |
  |                  2. Scan the square              |
  |                  3. Add to Home screen           |
  |                                                  |
  |      If you'd rather type it: http://192.168…    |
  +--------------------------------------------------+
```

- Staff scan once, add the icon, and never see an address again
- The QR **updates itself** when the shop computer changes network

**One command starts everything.** `start-local.ps1` starts the database, the
app and the sync worker, and opens two clearly named windows:

| Window | What it is |
|---|---|
| `BLENNIX - APP SERVER (the website)` | the till software |
| `BLENNIX - SYNC WORKER (orders to cloud)` | sends orders up |

**An honest health check.** The old check said the firewall was "allowed" just
because a rule existed — even on networks where the rule didn't apply and the
phone was blocked. It now checks the network you are actually on and tells you
the exact command to fix it.

---

## 14. Running it day to day

### Start

```powershell
cd D:\Dines\dinesmart-hub-main\demo-stack
.\start-local.ps1
.\test-local.ps1
```

### If the health check warns "PHONE WILL BE BLOCKED"

Windows has marked the WiFi as **Public**. In **Terminal (Admin)**:

```powershell
Set-NetConnectionProfile -InterfaceAlias 'Wi-Fi' -NetworkCategory Private
```

### Moved to a different WiFi?

Run `.\start-local.ps1` again. It finds the new address and updates the QR.
Phones that already have the icon need to scan again.

### Testing an outage — pick the method for your network

| You are on | To cut the internet | Never do this |
|---|---|---|
| **Your phone's hotspot** | Turn **mobile data off**, keep the hotspot on | Aeroplane mode — it kills the hotspot |
| **A router** | Unplug the cable going **into** the router from the internet box | Unplug the router's power — it kills the WiFi |

Wait about 35 seconds for the amber bar.

### Restart only the sync worker

```powershell
.\start-worker.ps1
```

It closes any old copy first, so you can never end up with two.

---

## 15. Where everything lives

```
dinesmart-hub-main/
├── PROJECT-SUMMARY.md        <- this file
├── HANDOVER-AND-INSTALL.md   <- how to deliver it to a restaurant
├── SETUP-ON-A-NEW-COMPUTER.md <- the click-by-click walkthrough for a new box
├── INSTALL.ps1               <- sets up a whole shop box, start to finish
├── MAKE-KIT.ps1              <- builds the USB kit you carry to the shop
├── START-BLENNIX.bat         <- the client's "start" icon
├── CHECK-BLENNIX.bat         <- the client's "is it working?" icon
├── SHOW-TODAY.md             <- demo run sheet, with what to say
├── FOR-THE-RESTAURANT.md     <- hand-over page for the client
├── lovable-prompts/          <- every change sent to the live system, with undo steps
├── src/
│   ├── components/SyncStatus.tsx   <- the status line
│   └── pages/ConnectPage.tsx       <- the QR screen (shop copy only)
└── demo-stack/               <- the shop server
    ├── docker-compose.yml    <- the five services
    ├── kong/kong.yml         <- the gateway: which address serves what
    ├── schema.sql            <- builds the database
    ├── start-local.ps1       <- start everything
    ├── start-worker.ps1      <- start / restart the sync worker
    ├── test-local.ps1        <- health check
    ├── backup.ps1            <- one backup; runs nightly at 4am
    ├── .env.sync             <- cloud login + which branch (private, never shared)
    └── sync/
        ├── sync-worker.mjs   <- the sync engine
        ├── check-realtime.mjs <- proves devices see each other (used by the health check)
        ├── backup.mjs        <- the backup itself; cannot hang on Docker
        ├── restore-backup.mjs <- puts a backup back, or rehearses one
        ├── db.mjs            <- database connection
        └── load-cloud-export.mjs  <- loads real data
```

---

## 16. What is still open

### Before a real restaurant goes live

| Item | Notes |
|---|---|
| **The shop computer** | A small mini-PC (about ₹15,000–25,000) running Ubuntu, instead of the development laptop |
| **Starts on its own** | ✅ Done by `INSTALL.ps1`. One manual step is left on each box: turn on automatic Windows sign-in (`netplwiz`) |
| **Backups** | ✅ Done by `INSTALL.ps1`. Nightly at 4am, 30 days kept, proven to restore |
| **Fixed address** | Reserve the computer's address on the shop router so the icons never break |
| **Change the cloud password** | The account used by the sync worker was shared during development |
| **Connect screen into the live app** | It currently lives only in the shop copy |

### Known items, not part of this work

- Public QR table ordering does not work for customers who aren't signed in
- Daily summary records are never written
- Deactivated users still pass some permission checks
- Orders placed with the local test account show as "System" in the cloud,
  because that account doesn't exist there. Real staff accounts are unaffected.

---

## 17. Delivering it to a restaurant

Two scripts turn all of the above into something you can hand over.

| | |
|---|---|
| `MAKE-KIT.ps1 -To E:\KIT -WithImages` | Builds the USB stick. Carries the three settings files that are kept out of version control, blanks the cloud login and branch so they are typed in at the shop, and packs the five server images so the shop needs **no internet at all** to install |
| `INSTALL.ps1` | Run once on the new machine. Installs Node and Docker if missing, builds the server, loads the structure, pulls the restaurant's real menu and staff, opens the firewall, locks the box to one branch, sets up start-on-boot and nightly backups, makes two desktop shortcuts, and finishes by running the 22 health checks. Safe to run again as often as you like |

The client's whole interface is two desktop icons - **Start Blennix** and
**Check Blennix** - and one printed card. Full detail, including what the
installer deliberately leaves to a human, is in
[HANDOVER-AND-INSTALL.md](HANDOVER-AND-INSTALL.md).

### What building this found

**Docker Desktop loses the ability to start containers.** Three times in one
evening, `docker exec` and `docker run` hung for ever - no error, no timeout, a
container left sitting in `Created` - while the five running containers served
the app perfectly. Only restarting Docker Desktop brought it back.

That mattered in three places, all now fixed:

| Where | What would have happened | Now |
|---|---|---|
| The nightly backup | Hung silently, for months, unnoticed | Talks straight to the database on port 54322. Nothing in the backup path touches Docker |
| The health check | Hung instead of reporting | Gives up after 25 seconds and names the fix |
| **Start Blennix** | Sat there looking dead | Gives Docker 150 seconds, then restarts Docker Desktop and tries again by itself |

**And a backup bug that only a rehearsal could find.** `auth.users.confirmed_at`
is a column Postgres computes for itself, and handing it back on restore is
rejected. All 13 staff logins would have failed to come back, and nobody would
have known until the day they were needed. There are three more such columns on
other tables. The dump now names the columns it may write - and the proof is a
rehearsal that deletes every row, replays the backup and compares the result
against a fingerprint of the original: **33 of 33 tables identical, bill-number
counter included**, then rolls back so nothing is touched.

---

## 18. Words used in this document

| Word | Meaning |
|---|---|
| **Cloud** | The main online system (Supabase), shared by all restaurants |
| **Shop computer / shop server / local server** | The computer in the restaurant that keeps working offline |
| **Sync / sync worker** | The program that keeps shop and cloud in step |
| **Push** | Sending orders from the shop up to the cloud |
| **Pull** | Bringing menu, prices and staff down from the cloud |
| **Branch** | One location of a restaurant |
| **RLS / rules** | Database rules deciding who can see and change what |
| **Lovable** | The AI tool used to build and change the live app |
| **Migration** | A saved change to the database's structure or rules |
| **QR code** | The square you scan with a phone camera |
| **Hotspot** | Sharing your phone's mobile internet over WiFi |
