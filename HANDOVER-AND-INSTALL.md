# Blennix in-store server — delivery and installation

Everything in this file stays on your own machines. Nothing here is uploaded or
published anywhere.

Two audiences, kept apart on purpose:

| Part | Who reads it |
|---|---|
| **Part 1 — The short answer** | you |
| **Part 2 — What the restaurant needs** | you, then the client |
| **Part 3 — Installing on a fresh machine** | you, or any engineer |
| **Part 4 — Making it survive** (boot, backups, fixed address) | you |
| **Part 5 — Proving it works, in front of them** | you + client together |
| **Part 6 — The wall card** | **the client** — print this |
| **Part 7 — Support runbook** | you |
| **Part 8 — Scope: what is delivered, what is not** | you + client |
| **Part 9 — Keys, passwords, access** | you only |

> The client never reads Part 3. If a restaurant manager has to install Docker,
> the delivery has already failed.

---
---

# Part 1 — The short answer

## Hand over a box, not a project

```
   WRONG                                 RIGHT
   ─────                                 ─────
   "Here is the folder,                  You arrive with a small computer
    install Node, then                   already running. You plug it in.
    Docker, then run                     You connect the shop's devices.
    these commands…"                     You hand over ONE printed card.

   Client is now your                    Client never sees a command
   unpaid sysadmin.                      in their life.
   Breaks in week two.
```

**The best way to hand this over is as an appliance.** You build it, you test
it, you deliver it working, and the client's entire operating manual is one
laminated card with four lines on it.

## The three ways you could do it

| Model | What the client does | Risk | Verdict |
|---|---|---|---|
| **A. Pre-built box (recommended)** | Plugs in power + network. Nothing else, ever. | Low | **Do this** |
| **B. You install on their machine on site** | Watches you. Nothing else. | Medium — their machine, their Windows, their updates | Acceptable if they insist on using a machine they already own |
| **C. Client installs from a guide** | Downloads, installs, edits settings | High — will fail, and you get blamed | **No** |

## The delivery, end to end

```
   0. MAKE THE KIT  MAKE-KIT.ps1 -To E:\KIT -WithImages      20 minutes
      │
      ▼
   1. BUILD        at your desk, not at the shop            2-3 hours
      │            run INSTALL.ps1 - section 3.0
      ▼
   2. BURN IN      leave it running 48 hours                2 days, unattended
      │            place test orders, pull the plug twice
      ▼
   3. INSTALL      on site: power, network, fixed address   45 minutes
      │            add the icon to every device
      ▼
   4. PROVE        Part 5, with the manager watching        20 minutes
      │            including the internet-off test
      ▼
   5. HAND OVER    the wall card + the 20-minute walkthrough 20 minutes
      │
      ▼
   6. SHADOW       you stay reachable, you check in daily    2 weeks
                   then weekly
```

**Never deliver on a Friday, and never during service.** Install mid-morning on
a quiet weekday, so a full lunch and a full dinner happen while you are still
reachable.

---
---

# Part 2 — What the restaurant needs

## The machine

One small computer that stays switched on in the back office. This is the "shop
server" — the box.

| | Minimum | Recommended | Why |
|---|---|---|---|
| Type | Any laptop | **Mini PC** (Intel N100 / i3) | A laptop's battery is a free UPS; a mini PC is tidier and cheaper |
| RAM | 8 GB | **16 GB** | The database and five services run in containers |
| Disk | 128 GB SSD | **256 GB SSD** | Orders are tiny; Docker images are not |
| OS | Windows 10/11 | Windows 11 Pro | Pro allows auto sign-in and remote desktop cleanly |
| Network | WiFi | **Ethernet cable to the router** | A cable never drops. This matters more than the CPU |
| Power | — | **Small UPS (~₹3,000)** | A 2-second power cut should not restart the shop's till |

**A laptop is genuinely fine.** Close the lid, set "do nothing on lid close",
and the battery covers power cuts. If they already have one spare, use it.

## The network

This is the part that actually decides whether the delivery succeeds.

```
                          ┌─────────────────┐
                          │     ROUTER      │  the shop's own WiFi
                          └────────┬────────┘
                                   │
        ┌──────────────┬───────────┼───────────┬──────────────┐
        │              │           │           │              │
   ┌────┴────┐   ┌─────┴────┐  ┌───┴───┐  ┌────┴────┐   ┌─────┴─────┐
   │ THE BOX │   │ Till PC  │  │ Phone │  │ Tablet  │   │  Kitchen  │
   │ (server)│   │          │  │       │  │         │   │  screen   │
   └─────────┘   └──────────┘  └───────┘  └─────────┘   └───────────┘
   fixed address   all of these open the box's address in a browser
```

You need from the client, **before install day**:

- [ ] The WiFi name and password
- [ ] **Router admin login** — to reserve a fixed address for the box. Without
      this the box's address changes and every device stops working one morning
- [ ] Permission to run a network cable from router to back office
- [ ] A list of the devices that will use it (how many phones, tills, screens)
- [ ] One cloud login for the box (see Part 9 — **make a new one, not the
      owner's personal account**)
- [ ] Which branch this shop is, by name, as it appears in the live app

## What runs where, after delivery

| Address | Used by | When |
|---|---|---|
| `http://<box address>:8080` | every device **in the shop** | all day, every day |
| `https://possystemblennix.netlify.app` | the owner, from anywhere | reports, menu changes, other branches |

Both show the same data. The shop's devices go through the box so they keep
working with no internet; the owner's phone at home goes through the cloud.

---
---

# Part 3 — Installing on a fresh machine

**Time: 2–3 hours, most of it waiting on downloads.** Do this at your desk on a
good connection, not at the shop.

---

## 3.0 — The automatic way: two scripts

Almost all of Part 3 is now done for you. Read the rest of it anyway — when
something fails at a shop, you need to know what the installer was doing.

### On the machine that already works: build the kit

```powershell
cd D:\Dines\dinesmart-hub-main
.\MAKE-KIT.ps1 -To E:\BLENNIX-KIT -WithImages
```

That gives you a USB stick holding everything, including the three settings
files that are deliberately kept out of version control and would be missing
from any download. `-WithImages` also packs the five server images, so the shop
machine needs **no internet at all** to install — which rather fits the product.
Without it, the kit is 3 MB and the shop needs internet for a 1.5 GB download;
with it, about 0.8 GB and the shop needs nothing.

### On the new machine: run the installer

1. Copy `dinesmart-hub-main` from the stick to **`C:\blennix\`**
2. Right-click `INSTALL.ps1` → **Run with PowerShell**
3. Approve the Administrator prompt
4. Answer its two or three questions (the cloud login, and which shop this is)

It then does, by itself: installs Node.js and Docker Desktop if missing, loads
the server images, installs the packages in **both** places, stops Windows
sleeping, opens the firewall and marks the network trusted, starts the database
and loads the structure, pulls the restaurant's real menu and staff down from
the cloud, locks the server to one branch, registers start-on-boot and nightly
backups, takes one backup to prove it works, makes two desktop shortcuts, and
finishes by running all 22 health checks.

**It is safe to run again, as often as you like.** Every step checks whether it
is already done and skips it. If Windows needs a restart part-way through — and
after installing Docker it will — restart and run it again; it carries on from
where it stopped.

```
   MAKE-KIT.ps1  ──►  USB stick  ──►  INSTALL.ps1  ──►  22 checks pass
   (your desk)                        (the shop)        (then Part 5)
```

Switches worth knowing:

| | |
|---|---|
| `-DemoData` | Use the built-in demo menu instead of pulling the real one. For a machine with no internet, or a test box |
| `-NoAutoStart` | Skip start-on-boot and backups. For a test box only — never a shop |
| `-Force` | Reinstall the packages even if they look fine |

### Then, afterwards: the two shortcuts

`INSTALL.ps1` puts these on the desktop, and they are all the client ever needs:

| | |
|---|---|
| **Start Blennix** | Starts everything. Only needed if someone closed the windows |
| **Check Blennix** | Runs the 22 checks. This is what you ask them to double-click when they phone you |

### What the installer deliberately does **not** do

Four things need a human, and the installer prints them at the end:

1. **Reserve the address in the router** — it has no business logging into
   someone's router (Step 11)
2. **Turn on automatic Windows sign-in** — it will not touch sign-in security
   for you (section 4.1)
3. **Add the app to each device's home screen** — physical work (Step 13)
4. **Test a real power cut** — the only test that counts (section 4.1)

---

## 3.1 — The same thing by hand

Everything below is what `INSTALL.ps1` does, in order. You need it when a step
fails, when the machine is unusual, or when you simply want to watch.

Every command runs in **PowerShell**. Where a command needs Administrator, it
says so.

## Step 0 — What to bring

- [ ] **The USB kit, built with `MAKE-KIT.ps1`** (section 3.0). It already
      contains the settings files that a plain download would be missing
- [ ] If you copied by hand instead: check `demo-stack\.env`,
      `demo-stack\.env.sync` and `demo-stack\schema.sql` really arrived
- [ ] The cloud login for the box
- [ ] The branch name
- [ ] A USB stick for the first backup

## Step 1 — Windows settings, before anything else

Doing this first saves an evening of "it stopped working overnight".

**Power — never sleep.** Settings → System → Power:

```powershell
# Never sleep, never turn the screen off, never hibernate (on mains power)
powercfg /change standby-timeout-ac 0
powercfg /change monitor-timeout-ac 0
powercfg /change hibernate-timeout-ac 0
```

**Laptop only — ignore the lid:**

```powershell
powercfg /setacvalueindex SCHEME_CURRENT 4f971e89-eebd-4455-a8de-9e59040e7347 5ca83367-6e45-459f-a27b-476b1d01c936 0
powercfg /setactive SCHEME_CURRENT
```

**Windows Update — set active hours** to the shop's opening hours, so it never
restarts during service. Settings → Windows Update → Advanced → Active hours.

**Do not put the project in OneDrive, Desktop or Documents** if those sync.
Containers and syncing folders corrupt each other. Use a plain folder:

```
C:\blennix\dinesmart-hub-main
```

## Step 2 — Install Node.js

Download the **LTS** build: <https://nodejs.org>

Take every default. Then check:

```powershell
node -v
npm -v
```

Two version numbers means done. (Built on `v24.22.3` / npm `11.19.1`; any
current LTS is fine.)

## Step 3 — Install Docker Desktop

Download: <https://www.docker.com/products/docker-desktop/>

- Keep **Use WSL 2** ticked
- Restart when asked
- Open Docker Desktop once, and in **Settings → General** tick
  **Start Docker Desktop when you sign in**

Check:

```powershell
docker version
docker info --format "{{.ServerVersion}}"
```

> **Licensing.** Docker Desktop is free for personal use and for small
> businesses — at the time of writing, under 250 employees **and** under $10M
> annual revenue. A single restaurant group is comfortably inside that, but
> check the current terms before you install it for a paying client. If the
> client ever outgrows it, the answer is to move the box to **Ubuntu + Docker
> Engine**, which has no such condition. Same containers, same files.

## Step 4 — Copy the project across

On your machine:

```powershell
robocopy D:\Dines\dinesmart-hub-main E:\dinesmart-hub-main /E /XD node_modules dist .lovable
```

On the new machine:

```powershell
robocopy E:\dinesmart-hub-main C:\blennix\dinesmart-hub-main /E
```

`node_modules` is excluded because it is large and gets rebuilt in Step 5.

**Then check these three files arrived** — they are deliberately excluded from
version control, so a `git clone` would not have them:

```powershell
cd C:\blennix\dinesmart-hub-main\demo-stack
Test-Path .env            # the local server's keys        -> True
Test-Path .env.sync       # the cloud login for syncing    -> True
Test-Path schema.sql      # the database structure         -> True
Test-Path init\99-roles.sql
```

Any `False` and nothing below will work. Copy them over by hand.

## Step 5 — Install the packages (two places)

```powershell
cd C:\blennix\dinesmart-hub-main
npm install

cd demo-stack
npm install
```

**Both.** The second one is easy to miss — it installs the database driver the
sync worker uses, and without it the worker exits immediately.

## Step 6 — Settings

### `demo-stack\.env` — the local server's own keys

Copied in Step 4. Leave it exactly as it is.

> One rule: **if you ever change `POSTGRES_PASSWORD` in this file, you must also
> change it in `demo-stack\init\99-roles.sql`, and you must wipe the database
> volume** (`docker compose down -v`). The passwords in `99-roles.sql` are
> applied once, on the database's very first boot, and never again. A mismatch
> here is the single most confusing failure in this whole stack: the containers
> start, and then nothing can log in.

### `demo-stack\.env.sync` — the cloud login

```ini
CLOUD_SUPABASE_URL=https://<your project>.supabase.co
CLOUD_ANON_KEY=<the public key>

# A cloud account dedicated to this box - NOT the owner's personal login
CLOUD_EMAIL=box.<shopname>@<yourdomain>
CLOUD_PASSWORD=<its password>

# The password every staff login will use ON THIS BOX ONLY
LOCAL_PASSWORD=<pick one>

# Filled in at Step 9
BRANCH_ID=
```

## Step 7 — First boot: database and logins only

Order matters here. The login service creates the tables that accounts live in,
and it has to do that before the schema is loaded.

```powershell
cd C:\blennix\dinesmart-hub-main\demo-stack
docker compose up -d db auth
docker compose ps
```

First run downloads about 1.5 GB. Wait until `db` shows **healthy** — up to a
couple of minutes.

## Step 8 — Load the database structure

```powershell
docker cp schema.sql blennix-demo-db:/tmp/schema.sql
docker cp grants.sql blennix-demo-db:/tmp/grants.sql

docker compose exec -T db psql -U postgres -d postgres -f /tmp/schema.sql
docker compose exec -T db psql -U postgres -d postgres -f /tmp/grants.sql
```

Red warnings during the schema load are normal — they are "this already
exists". What matters is the count:

```powershell
docker compose exec -T db psql -U postgres -d postgres -c "select count(*) from information_schema.tables where table_schema='public';"
```

**25 or more** and you are fine.

Now start the rest of the services:

```powershell
docker compose up -d
docker compose ps
```

Five containers running: `db`, `auth`, `rest`, `realtime`, `kong`.

## Step 9 — Load the restaurant's real data

This copies the menu, prices, staff, tables and recipes **down** from the cloud.
It only reads from the cloud — it cannot damage the live site no matter what
goes wrong here.

```powershell
node sync\pull-from-cloud.mjs
```

It creates a login on the box for every member of staff it finds, all using the
`LOCAL_PASSWORD` you set. It prints what it loaded.

Now find this shop's branch id:

```powershell
docker compose exec -T db psql -U postgres -d postgres -c "select id, name from public.branches;"
```

Copy the id of **this** shop's branch into `.env.sync`:

```ini
BRANCH_ID=d65c28f6-fcae-4de8-8834-e1d7dbe88a32
```

> **Do not skip this.** The sync worker only ever touches one branch — that is
> what stops a box in one shop writing over another shop's orders. Leave
> `BRANCH_ID` empty and it falls back to the demo branch, which means this box
> would push its orders into the wrong restaurant. Get it right, then read the
> worker's first line when it starts — it prints the branch it is using.

## Step 10 — Let the shop's devices through the firewall

Windows blocks incoming connections by default, so without this the box works
perfectly on its own screen and no phone can reach it.

In an **Administrator** PowerShell:

```powershell
New-NetFirewallRule -DisplayName "Blennix local 8000" -Direction Inbound -Action Allow -Protocol TCP -LocalPort 8000 -Profile Private
New-NetFirewallRule -DisplayName "Blennix local 8080" -Direction Inbound -Action Allow -Protocol TCP -LocalPort 8080 -Profile Private
```

Then make sure Windows files the shop's network as **Private**, because a rule
only applies to networks in its own profile:

```powershell
Get-NetConnectionProfile          # look at NetworkCategory
Set-NetConnectionProfile -InterfaceAlias 'Wi-Fi' -NetworkCategory Private
```

(Use `Ethernet` instead of `Wi-Fi` if the box is on a cable — which it should
be.)

**This is the most common cause of "the phone can't open it".** The health
check in Step 12 compares the rule's profile against the live network category
and warns you, specifically because this failure is invisible from the box
itself.

## Step 11 — Give the box a fixed address

Right now the router hands the box whatever address is free. One reboot and
every device in the shop is pointing at nothing.

Get the box's network card address:

```powershell
Get-NetAdapter | Select-Object Name, MacAddress, Status
ipconfig
```

Then, **in the router's admin page**: DHCP → Address Reservation (names vary:
"Static Lease", "DHCP Reservation", "Bind IP to MAC"). Bind the box's MAC
address to a fixed address outside the pool the router hands out, for example
`192.168.1.50`.

**Do the reservation in the router, not on the box.** A static address set on
Windows breaks the moment the shop changes its router.

Write the final address on the wall card.

## Step 12 — Start it and check all 22 checks

```powershell
powershell -ExecutionPolicy Bypass -File C:\blennix\dinesmart-hub-main\demo-stack\start-local.ps1
```

That one command: starts Docker Desktop if needed, brings up the five services,
works out the box's current address, writes the app's configuration to match,
checks the firewall, closes any leftover copies, opens the sync worker in its
own window, and starts the app. **Leave the window open.**

In a *second* PowerShell window:

```powershell
powershell -ExecutionPolicy Bypass -File C:\blennix\dinesmart-hub-main\demo-stack\test-local.ps1
```

**22 checks. Do not continue until it says `0 failed`.** It changes nothing — it
only reads. The last line prints the address to put on the devices.

```
  PASS  container: db                              Up 2 minutes (healthy)
  PASS  database schema                            41 tables
  PASS  menu data                                  12 dishes
  PASS  staff can sign in                          …
  PASS  devices see each other's changes           working
  PASS  firewall port 8000 open                    allowed on Private network
  …
  22 passed, 0 failed, 0 warnings
```

## Step 13 — Put the icon on every device

For each phone, tablet and till, on the shop WiFi:

1. Open the browser → type `http://<box address>:8080`
2. Sign in once, with that person's email and the `LOCAL_PASSWORD`
3. **Add to Home Screen** (Chrome: ⋮ menu → *Add to Home screen*. Safari: Share
   → *Add to Home Screen*)
4. Rename the icon **Blennix**
5. Move it to the dock / first screen, and put the real browser in a folder

Staff then tap an icon. They never see or type an address again — which was the
whole point.

> **An honest note on this.** Because the box serves plain `http` over the shop
> network, this is a home-screen *shortcut*, not a fully installed app. It opens
> in the browser, full screen, and behaves the same for a staff member. Full app
> install needs `https`, which needs a certificate, which needs a domain — not
> worth it on a closed shop network. The public cloud site still installs
> properly as an app for the owner.

---
---

# Part 4 — Making it survive without you

A box that needs a human to start it is not delivered. Three things to finish.

## 4.1 — Start by itself after a power cut

**`INSTALL.ps1` does part (b) below for you**, and prints a loud reminder about
part (a), which it will not do on your behalf. This section is what it set up,
and how to do it by hand.

Two pieces. Both required.

**a) Windows signs in by itself.** The scheduled task below runs at sign-in, and
Docker Desktop needs a signed-in desktop session. On the box's own account (give
it no password-expiry policy):

```
Win+R  →  netplwiz  →  untick "Users must enter a user name and password"
```

**b) The stack starts at sign-in.** In an **Administrator** PowerShell:

```powershell
$action  = New-ScheduledTaskAction -Execute "powershell.exe" `
           -Argument '-NoProfile -ExecutionPolicy Bypass -WindowStyle Minimized -File "C:\blennix\dinesmart-hub-main\demo-stack\start-local.ps1"'
$trigger = New-ScheduledTaskTrigger -AtLogOn -RandomDelay (New-TimeSpan -Seconds 45)
$set     = New-ScheduledTaskSettingsSet -ExecutionTimeLimit ([TimeSpan]::Zero) -RestartCount 3 -RestartInterval (New-TimeSpan -Minutes 2)
Register-ScheduledTask -TaskName "Blennix shop server" -Action $action -Trigger $trigger -Settings $set `
  -RunLevel Highest -Description "Starts the Blennix in-store server and sync worker"
```

**Then test it properly: hold the power button, boot it, and touch nothing.**
Wait three minutes, then open the app from a phone. If it does not come up by
itself, it is not finished.

> **Where this is weak, plainly.** A sign-in trigger plus auto sign-in is the
> pragmatic Windows answer, not the clean one. The clean one is a mini PC
> running Ubuntu, where the containers come up as a system service with no user
> signed in at all, no Docker Desktop and no licence question. That is the right
> move once there is more than one shop. For one box, this works — and you test
> it by cutting the power, which is the only test that counts.

## 4.2 — Backups

The data lives in a Docker volume. Volumes survive reboots and restarts, and do
**not** survive someone running `docker compose down -v`, a failing SSD, or a
stolen laptop.

**`INSTALL.ps1` sets this up**: it registers
[demo-stack/backup.ps1](demo-stack/backup.ps1) to run every night at 4am,
keeping the last 30 days in `C:\blennix-backups`, and it takes one backup
immediately so you can see it working before you leave.

To take one by hand at any time — it does not interrupt the shop, and it takes
about a second:

```powershell
powershell -ExecutionPolicy Bypass -File C:\blennix\dinesmart-hub-main\demo-stack\backup.ps1
Get-ChildItem C:\blennix-backups
```

### Why there is no pg_dump in it

The obvious way to back up a database in a container is `docker exec pg_dump`,
or a throwaway `docker run`. Both were measured on this project **hanging for
ever** — no error, no timeout, a container left sitting in `Created` — while the
five running containers served the app perfectly. Docker Desktop loses the
ability to *start* containers, and only restarting Docker Desktop brings it
back. It happened three times in one evening.

A nightly backup that silently never finishes is worse than no backup, because
nobody notices for months. So the work is done by
[demo-stack/sync/backup.mjs](demo-stack/sync/backup.mjs), which talks straight
to the running database on port 54322 — the connection the sync worker has used
reliably for weeks. Nothing in the backup path touches Docker, so nothing in it
can hang on Docker.

What the file holds is the **data**. The structure is `schema.sql`, which ships
in the install kit and changes only when the app changes. So a rebuild is:
`INSTALL.ps1` (it starts the database and the login service, then loads the
structure), then the newest data file.

### Rehearse it — this is not optional

**A backup you have never restored is not a backup.** There is a rehearsal mode
that applies every row to the real database and then rolls the whole thing
back, so it proves the file is sound and changes nothing:

```powershell
cd C:\blennix\dinesmart-hub-main\demo-stack
node sync\restore-backup.mjs C:\blennix-backups\blennix-<stamp>.sql --dry-run
```

```
  178 statements all applied cleanly, then rolled back
  this backup is sound, and nothing was changed
```

Do this before you hand the box over, and any time you are worried. It is the
cheapest reassurance in the whole system.

> **It earns its keep.** The first rehearsal failed: `auth.users.confirmed_at`
> is a column Postgres computes for itself, and handing it back on restore is
> rejected. Every one of the 13 staff logins would have failed to come back,
> and nobody would have found out until the day they were needed. The dump now
> names the columns it may write. Three more such columns exist on other
> tables.

### Putting one back for real

```powershell
node sync\restore-backup.mjs C:\blennix-backups\blennix-<stamp>.sql
```

It loads inside one transaction: either every row goes back, or nothing
changes. Rows that are already there are left alone, so running it twice is
safe, and restoring onto a half-working shop does not duplicate anything. The
bill-number counter is restored too — without that, the next order reuses a
number that is already on a printed bill.

Also tell the client, in plain words: *the cloud is your real backup.* Every
order reaches it within seconds of the internet being up. The box's backup
covers the window where the internet was down — and the day the box itself dies.

## 4.3 — A way in, when you are not there

You cannot fix what you cannot reach. Before you leave, install **one** remote
access tool on the box — AnyDesk or TeamViewer is enough — set it to start with
Windows, and write the ID in your own notes.

Agree it explicitly with the client: *"this is so I can fix the box without
driving over. I will tell you before I connect."* Get that in writing in the
handover email. Do not install it quietly.

---
---

# Part 5 — Proving it works, in front of them

Do this with the manager standing next to you, on their devices, with their
menu. Twenty minutes. If any step fails, you have not delivered yet.

```
  1. NORMAL DAY
     Phone A, Billing → add two items → place order
     Phone B, Active Orders → the order is there, no refresh      ← live updates
     Laptop, Kitchen screen → the order is there

  2. THE WHOLE POINT: no internet
     Unplug the internet cable from the router. Leave WiFi on.
     (NOT aeroplane mode on the phone - that kills WiFi, which is
      the thing the box runs on.)
     Place three more orders. Take payment. Print a bill.
     Everything works. An amber bar appears: "saved here, will sync"

  3. IT CATCHES UP
     Plug the internet back in.
     Within a minute the amber bar clears.
     Open the live website on YOUR phone, on mobile data:
     all three orders are there, with the right items and totals.

  4. POWER CUT
     Hold the power button on the box. Boot it. Touch nothing.
     Three minutes later, the phone works again.

  5. STOCK
     Check an ingredient's stock before and after an offline order.
     It went down by the right amount.
```

Say the honest sentence out loud at the end, so nobody is surprised later:

> *"Orders, payments and the kitchen keep working with no internet. Anything
> that needs the internet by its nature — card machines, delivery apps, online
> orders — still needs the internet."*

---
---

# Part 6 — The wall card

**Print this. Laminate it. Stick it next to the box.** Nothing else goes to the
client.

```
 ┌───────────────────────────────────────────────────────────────┐
 │                                                               │
 │   BLENNIX  —  SHOP SERVER                                     │
 │                                                               │
 │   The app on the tills and phones:  the BLENNIX icon          │
 │   The address, if the icon is lost:  http://192.168.1.50:8080 │
 │                                                               │
 │ ───────────────────────────────────────────────────────────── │
 │                                                               │
 │   THREE RULES                                                 │
 │                                                               │
 │   1.  Leave this computer switched on. Always.                │
 │   2.  Leave the two windows on its screen open.               │
 │   3.  Leave the network cable plugged in.                     │
 │                                                               │
 │ ───────────────────────────────────────────────────────────── │
 │                                                               │
 │   AN AMBER BAR IN THE APP                                     │
 │   = the internet is down. Keep taking orders, nothing is      │
 │     lost. It clears by itself when the internet returns.      │
 │                                                               │
 │   A DEVICE CANNOT OPEN THE APP                                │
 │   = check that device is on the shop WiFi. Then restart       │
 │     this computer and wait 3 minutes.                         │
 │                                                               │
 │   STILL STUCK                                                 │
 │   = call <your name>  <your number>                           │
 │     The shop can keep trading on paper meanwhile.             │
 │                                                               │
 └───────────────────────────────────────────────────────────────┘
```

Replace the address and your number before printing. There is a longer, friendly
version for the client in [FOR-THE-RESTAURANT.md](FOR-THE-RESTAURANT.md).

## The 20-minute walkthrough

With the manager, in this order:

1. **Show them the box.** "This is it. It stays on. Don't move it."
2. **Show the two windows** on its screen, and say: these mean it is working.
   Don't close them.
3. **Show the amber bar** — by unplugging the internet for a minute. This is the
   moment they understand what they bought. Let *them* unplug it.
4. **Show the icon** on their own phone. Place an order on it.
5. **Give them the card.** Read the three rules out loud with them.
6. **Tell them what to call you about** — and what not to. "Anything on this
   card, try first. Anything else, call me."

Make them do steps 4 and 5 themselves, with their hands. Watching is not
learning.

---
---

# Part 7 — Support runbook

Checks first, always. Ask whoever is there to double-click **Check Blennix** on
the desktop, or run it yourself:

```powershell
powershell -ExecutionPolicy Bypass -File C:\blennix\dinesmart-hub-main\demo-stack\test-local.ps1
```

22 checks, read-only, and it names what is broken. Start here every time.

| What they report | What it usually is | Fix |
|---|---|---|
| "Phones can't open the app" | The box's address changed, or the network is filed as Public | Re-run `start-local.ps1`. Then `Get-NetConnectionProfile` → set the shop network to Private. Check the router reservation from Step 11 survived |
| "One device can't, the others can" | That device is on guest WiFi or mobile data | Reconnect it to the shop WiFi |
| "Amber bar won't go away" | Internet genuinely down, or the sync worker window was closed | Check the internet. Then re-run `start-worker.ps1` — it closes any old copy first |
| "Orders aren't reaching the cloud" | Worker not running, or `BRANCH_ID` wrong, or the cloud password was changed | Look at the worker window's first line — it prints the branch. Check `.env.sync` |
| "Devices don't see each other's changes" | The live-updates service is refusing devices | `node demo-stack\sync\check-realtime.mjs` — it says exactly why. See section 11b of [PROJECT-SUMMARY.md](PROJECT-SUMMARY.md) |
| "Nothing works at all" | Docker not running after a reboot | Open Docker Desktop, wait, then `start-local.ps1`. If that fails: `docker compose down` then `start-local.ps1` |
| "The app has no menu" | The data load never happened, or it is pointed at the wrong place | `test-local.ps1` → look at `menu data` and `app points at this network` |
| "Everything is slow" | Disk full, or Docker eating memory | `docker system df`, then `docker system prune` (safe — it does not touch named volumes) |
| "The check just sits there and never finishes" | Docker's command channel has jammed. The shop is probably still trading fine — this is Docker, not the database | Quit Docker Desktop from the tray icon, open it again, wait for "Engine running", run the check again. No data is lost. The health check now gives up after 25 seconds and says this itself |
| "I double-clicked Start Blennix and it just sat there" | Docker lost the ability to start containers | It fixes itself now: `start-local.ps1` gives Docker 150 seconds, then restarts Docker Desktop and tries once more. If it still fails it says to restart the computer |
| Nightly backups stopped appearing | The same jam, or the backup task was removed | `Get-ScheduledTask "Blennix backup"`, then run `backup.ps1` by hand and read the error |

**Two things never to type on a shop box:**

```
docker compose down -v        ← the -v deletes the shop's data
docker volume rm blennix-demo-db
```

## When it is truly stuck, mid-service

Tell the manager this before it ever happens, so it is not a crisis:

> Take orders on paper for now. Nothing on the tills is lost — it is all on the
> box. Call me and keep serving.

A shop that knows the fallback does not panic. That one sentence is worth more
to the client than any uptime figure.

---
---

# Part 8 — Scope: what is delivered, and what is not

Put this in the handover email, in these words. Managed expectations are the
difference between a happy client and an argument in month two.

## Delivered and proven

| | |
|---|---|
| The full POS running on a server inside the shop | ✅ |
| Orders, payments, bills, kitchen screen all work with **no internet** | ✅ |
| Nothing is lost offline — everything reaches the cloud when it returns | ✅ |
| Stock reduces correctly on offline orders | ✅ proven 5/5, twice |
| Every device in the shop sees every other device's changes, live | ✅ proven 3/3 |
| Bill numbers never clash between the box and the cloud | ✅ by design — the cloud assigns its own |
| One shop's box can never touch another shop's orders | ✅ it is locked to one branch |
| The owner still uses the normal website from anywhere | ✅ unchanged |
| A health check that catches silent failures | ✅ 22 checks |
| Starts by itself after a power cut | ✅ once Part 4.1 is done and tested |
| Nightly backups, 30 days | ✅ set up by the installer, Docker-free |
| A backup proven to restore everything | ✅ 33/33 tables byte for byte, bill numbers included |

## Not delivered — be explicit

| | Why |
|---|---|
| Card machines working offline | They talk to the bank, not to us. Nothing can change that |
| Delivery apps (Swiggy / Zomato) offline | Their servers are on the internet |
| Online customer ordering offline | Customers are not on the shop's WiFi |
| A second box as a hot spare | One box is a single point of failure. The fallbacks are: the cloud site on mobile data, and paper |
| More than one shop on one box | Each shop needs its own box, locked to its own branch |
| HTTPS / full app install on the shop network | Needs a certificate and a domain. Not worth it on a closed network |
| Automatic Windows updating of the box | Deliberately restricted to out-of-hours |

## Known limits, worth saying once

- **The box is one computer.** If it dies, the shop falls back to the cloud site
  on mobile data, or paper. A spare box is a separate conversation.
- **Keys are shared between boxes** as things stand. They are only reachable from
  inside each shop's own network, and the data rules still apply per user — but
  generating a fresh set per shop is the correct hardening, and is an hour's work
  when there are several shops.
- **Auto-start relies on Windows signing in by itself.** Ubuntu removes that.
- **The sync worker must be running** for orders to reach the cloud. It starts
  automatically and closes old copies of itself, but its window must stay open.

---
---

# Part 9 — Keys, passwords, access

Read this part before install day, not after.

## Make a dedicated cloud account for the box

**Do not put the owner's personal login in `.env.sync`.** The day they change
their password — and they will — every box stops syncing, and nobody connects
the two events.

Create one cloud account per box, as a manager on that branch:

```
box.andheri@<yourdomain>
box.bandra@<yourdomain>
```

That way: rotating a human's password breaks nothing; you can see in the audit
log which activity came from the box; and if a box is stolen you disable exactly
one account.

## What is secret, and where it lives

| File | Holds | Rule |
|---|---|---|
| `demo-stack\.env` | the local server's keys and database password | Never leaves the box and your own machine |
| `demo-stack\.env.sync` | **the cloud login** | The sensitive one. Never in version control, never in email, never in chat |
| `demo-stack\init\99-roles.sql` | the same database password | Must always match `.env` |
| `.env.local` (project root) | the box's address + public key | Rewritten automatically by `start-local.ps1` |

Hand the cloud password over on paper or by phone, and nowhere else.

## Before you call it done

- [ ] Change the cloud password that was used during building and testing
- [ ] Confirm the box's cloud account is a manager on **one** branch only
- [ ] Confirm `BRANCH_ID` in `.env.sync` is this shop's branch
- [ ] Remote access tool installed, its ID in your notes, agreed in writing
- [ ] The Windows account on the box has a password (even with auto sign-in on)
- [ ] One backup restored successfully somewhere else
- [ ] The box is physically where nobody will unplug it to charge a phone

---
---

# Appendix A — How it fits together

## A normal day

```
   Phone        Till         Kitchen
     │            │             │
     └────────────┼─────────────┘      shop WiFi
                  │
            ┌─────▼──────┐
            │  THE BOX   │   the app + the database + live updates
            │            │
            │  ┌──────┐  │
            │  │ sync │──┼──────────────►  internet  ──────►  CLOUD
            │  │worker│  │   every 20s: orders up                │
            │  └──────┘  │   every 5m:  menu & staff down        │
            └────────────┘                                       │
                                                                 ▼
                                                         Owner's phone,
                                                         anywhere
```

## The internet goes down

```
   Phone        Till         Kitchen
     │            │             │
     └────────────┼─────────────┘      shop WiFi  — still fine
                  │
            ┌─────▼──────┐
            │  THE BOX   │   orders, payments, bills, kitchen: ALL WORKING
            │            │
            │  ┌──────┐  │
            │  │ sync │──┼───X   no internet
            │  │worker│  │       "orders are safe here" — it keeps counting
            │  └──────┘  │
            └────────────┘

   The app shows an amber bar. Nothing is lost. Nobody stops working.
```

## The internet comes back

```
            ┌────────────┐
            │  THE BOX   │
            │  ┌──────┐  │   every held order goes up, in order,
            │  │ sync │──┼──────►  CLOUD   each keeping the same id,
            │  │worker│  │                 so none can arrive twice
            │  └──────┘  │
            └────────────┘

   Amber bar clears. The cloud now shows every offline order,
   with its items, its totals and its own bill number.
```

## Why every device sees every change

```
   Phone A places an order
        │
        ▼
   ┌──────────────────────────────────────────┐
   │  THE BOX                                 │
   │                                          │
   │   database ──► live-updates service ──┐  │
   │                                       │  │
   └───────────────────────────────────────┼──┘
                                           │
              ┌────────────────┬───────────┴────┐
              ▼                ▼                ▼
          Phone B          Kitchen           Till
       Active Orders       screen          Tables screen
       updates itself    updates itself   updates itself
```

This is the part that was broken until the fix in section 11b of
[PROJECT-SUMMARY.md](PROJECT-SUMMARY.md): the gateway was calling the
live-updates service by a name it did not recognise, so it refused every device.

---

# Appendix B — The files that matter

| File | What it does |
|---|---|
| [SETUP-ON-A-NEW-COMPUTER.md](SETUP-ON-A-NEW-COMPUTER.md) | **The click-by-click walkthrough.** Every download, every command, what to hand over |
| [INSTALL.ps1](INSTALL.ps1) | **The installer.** Sets up a whole shop box from nothing. Safe to run again |
| [MAKE-KIT.ps1](MAKE-KIT.ps1) | Builds the USB kit you carry to the shop, images included |
| [START-BLENNIX.bat](START-BLENNIX.bat) | Double-click to start. The desktop shortcut points here |
| [CHECK-BLENNIX.bat](CHECK-BLENNIX.bat) | Double-click to run the 22 checks |
| [demo-stack/backup.ps1](demo-stack/backup.ps1) | One backup. Runs nightly at 4am, keeps 30 days |
| [demo-stack/sync/backup.mjs](demo-stack/sync/backup.mjs) | The backup itself. Talks to the database directly, so it cannot hang on Docker |
| [demo-stack/sync/restore-backup.mjs](demo-stack/sync/restore-backup.mjs) | Puts a backup back, or rehearses one with `--dry-run` |
| [demo-stack/start-local.ps1](demo-stack/start-local.ps1) | **The one command.** Starts everything, adapts to the current network |
| [demo-stack/start-worker.ps1](demo-stack/start-worker.ps1) | Starts the sync worker, closing any old copy first |
| [demo-stack/test-local.ps1](demo-stack/test-local.ps1) | 22 read-only checks. Run this before anything else |
| [demo-stack/docker-compose.yml](demo-stack/docker-compose.yml) | The five services that make up the box |
| [demo-stack/kong/kong.yml](demo-stack/kong/kong.yml) | The gateway all devices talk to |
| [demo-stack/schema.sql](demo-stack/schema.sql) | The database structure, copied from the cloud |
| [demo-stack/sync/sync-worker.mjs](demo-stack/sync/sync-worker.mjs) | Orders up, menu down, on a loop |
| [demo-stack/sync/pull-from-cloud.mjs](demo-stack/sync/pull-from-cloud.mjs) | First load of a shop's real data. Read-only against the cloud |
| [demo-stack/sync/check-realtime.mjs](demo-stack/sync/check-realtime.mjs) | Connects like a phone and proves live updates work |
| [demo-stack/.env](demo-stack/.env) | The box's own keys. Secret |
| [demo-stack/.env.sync](demo-stack/.env.sync) | The cloud login and `BRANCH_ID`. Secret |
| [PROJECT-SUMMARY.md](PROJECT-SUMMARY.md) | What was built and why, in full |
| [FOR-THE-RESTAURANT.md](FOR-THE-RESTAURANT.md) | The friendly version, for the client |
| [SHOW-TODAY.md](SHOW-TODAY.md) | The demo run sheet |

---

# Appendix C — Time and money

## Your time, per shop

| | |
|---|---|
| Build the kit (`MAKE-KIT.ps1`, once per batch) | 20 min |
| Build the box at your desk (`INSTALL.ps1` does the work) | 1–2 h, mostly waiting |
| Burn-in (unattended) | 48 h |
| On-site install | 45 min |
| Acceptance test + walkthrough | 40 min |
| **Total hands-on** | **about 4–5 hours** |

Plus a two-week shadow period: a daily check for the first week, weekly after.

## The client's cost, per shop, one time

| | |
|---|---|
| Mini PC (N100, 16 GB, 256 GB SSD) | ₹18,000 – ₹25,000 |
| Small UPS | ₹3,000 |
| Network cable + fittings | ₹500 |
| **Hardware total** | **about ₹22,000 – ₹29,000** |

No new monthly cost — the box uses the Supabase project they already pay for,
and the software is theirs.

## Order to roll out

1. **One shop first.** The busiest, or the one with the worst internet — the one
   where the benefit is obvious.
2. **Let it run a full month.** Fix what the real world finds.
3. **Then the remaining five**, a week apart. By the third you will have the
   install down to half an hour.

Do not install all six in one week. The first shop will teach you something, and
you want to learn it once, not six times.
