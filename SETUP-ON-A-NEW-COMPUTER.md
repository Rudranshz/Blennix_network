# Setting up Blennix on a new computer — the complete walkthrough

Nothing here is assumed. Every click, every download, every command, every
screen you should see.

**Read this first:** there are two people in this document.

| | Who | What they do |
|---|---|---|
| **You** | the person delivering it | Parts A and B at your own desk, then Part C at the shop |
| **The shop** | manager and staff | Nothing from this document. They get Part F — two icons and a printed card |

> The restaurant must never run a command. If a manager has to open PowerShell,
> the delivery has failed. Everything below Part C is your job, done once.

**Timing:** about 2 hours at your desk, 45 minutes at the shop. Most of the
desk time is downloads, and the computer restarts once in the middle.

---

## Contents

- **Part A** — What you hand over, exactly: the stick, the papers, the hardware
- **Part B** — Build the USB stick at your desk (your side)
- **Part C** — Setting up the new computer, click by click
  — start at **C0**: one file, double-clicked, does nearly all of it
- **Part D** — The four things the installer cannot do for you
- **Part E** — Prove it works before you leave
- **Part F** — What the shop actually gets
- **Part G** — When something goes wrong
- **Part H** — Every command on one page

---
---

# Part A — What you hand over, exactly

## A1. One USB stick

**Minimum 8 GB.** Part B builds it. When it is finished the stick looks like
this, and this is the whole software delivery:

```
E:\  (the USB stick)
|
+-- READ-ME-FIRST.txt                four lines, for whoever installs it
|
+-- dinesmart-hub-main\              THE PROJECT - copy this one folder across
    |
    +-- SETUP.bat                    DOUBLE-CLICK THIS. The only thing you run
    +-- SETUP.ps1                    what SETUP.bat runs; does the whole job
    +-- INSTALL.ps1                  the installer itself, which SETUP drives
    +-- START-BLENNIX.bat            becomes the shop's "Start" icon
    +-- CHECK-BLENNIX.bat            becomes the shop's "Check" icon
    +-- SETUP-ON-A-NEW-COMPUTER.md   this file
    +-- HANDOVER-AND-INSTALL.md      the reference, if something is unusual
    +-- FOR-THE-RESTAURANT.md        the friendly page, for the client
    +-- src\                         the app itself
    |
    +-- demo-stack\                  the shop server
    |   +-- docker-compose.yml       the five services
    |   +-- schema.sql               builds the database    <- NOT on GitHub
    |   +-- .env                     the server's own keys  <- NOT on GitHub
    |   +-- .env.sync                cloud login + branch   <- NOT on GitHub
    |   +-- init\99-roles.sql        first-boot passwords   <- NOT on GitHub
    |   +-- kong\kong.yml            the gateway
    |   +-- backup.ps1               nightly backup
    |   +-- test-local.ps1           the 22 health checks
    |   +-- start-local.ps1          starts everything
    |   +-- sync\                    the sync engine and the backup tools
    |
    +-- docker-images\               only if you built it with -WithImages
        +-- blennix-images.tar       0.8 GB. Lets you install with NO internet.
                                     Inside the project folder on purpose, so
                                     there is one folder to copy and nothing
                                     to forget.
```

**Size:** 3 MB without the images, about 0.8 GB with them.

> **The four files marked "NOT on GitHub" are the whole reason you carry a
> stick.** They are deliberately kept out of version control because they hold
> keys. A download of the project does not contain them, and the installer will
> stop at step 2 and tell you so. `MAKE-KIT.ps1` copies them for you — this is
> exactly why you build the stick with that script instead of zipping a folder.

## A1b. Sending it as a zip instead of carrying a stick

It works, and there is a switch for it:

```powershell
cd D:\Dines\dinesmart-hub-main
.\MAKE-KIT.ps1 -To .\BLENNIX-KIT -Zip
```

That builds the kit inside your project folder and wraps it in one file:

```
D:\Dines\dinesmart-hub-main\BLENNIX-KIT\BLENNIX-KIT.zip      about 1 MB
```

**1 MB** without the server images, because the project itself is small. With
`-WithImages` it is about 0.8 GB, which most chat apps and mail servers will
refuse — that version belongs on a stick.

The script checks inside the finished zip and tells you whether the settings
files really made it in, rather than leaving you to find out at the shop:

```
  compressing into one file...
  BLENNIX-KIT.zip  (1 MB)
  checked inside the zip: the settings files really are in there
```

If that last line is missing, it says **do not send this zip** and why.

### Before you send it, know what is in it

| | |
|---|---|
| **Blanked for you** | the cloud login and the branch id — the installer asks for them at the shop |
| **NOT blanked** | `demo-stack\.env` and `init\99-roles.sql`, which hold this server's **database password and signing keys** |

Those keys are what the shop server is built from, so they have to travel with
it. A stick handed over in person keeps them under your control. Email,
WhatsApp and shared drives keep a copy on someone else's servers, possibly
indexed, possibly after you delete it.

**My recommendation:** stick for the shop's own box, zip only when you are
sending it to yourself or to someone you would already trust with the database
password. If you do send a zip, send it as a password-protected archive, and
give the password by phone. The script prints this warning every time, so you
cannot do it absent-mindedly.

### What the person at the other end does

1. **Right-click the .zip → Properties → tick Unblock → Apply → OK**, *then*
   extract. Optional, but it saves a "Security Warning" box on every file
2. Right-click the .zip → **Extract All...** → extract anywhere, Downloads is fine
3. Open the extracted folder. Inside is **`dinesmart-hub-main`** and
   **`READ-ME-FIRST.txt`**
4. Copy the **`dinesmart-hub-main`** folder to **`C:\blennix\`** — Part C3
5. Carry on from Part C4

`READ-ME-FIRST.txt` sits at the top of the zip and says exactly this in four
steps, so the zip explains itself without this document.

## A2. One sheet of paper, handwritten or printed

The stick is deliberately missing two passwords. Carry them separately and type
them in at the shop.

```
 ┌─────────────────────────────────────────────────────────────┐
 │  BLENNIX — <SHOP NAME>            installed ____________    │
 │                                                             │
 │  THE BOX'S CLOUD ACCOUNT  (not the owner's login)           │
 │     email    : box.<shop>@<yourdomain>                      │
 │     password : ____________________                         │
 │                                                             │
 │  STAFF PASSWORD ON THE BOX  (all staff use this)            │
 │                : ____________________                       │
 │                                                             │
 │  MANAGER PIN   : ______                                     │
 │                                                             │
 │  THE BOX'S ADDRESS (filled in during setup)                 │
 │     http://________________:8080                            │
 │                                                             │
 │  WINDOWS SIGN-IN ON THE BOX                                 │
 │     user     : ____________  password: ____________         │
 │                                                             │
 │  REMOTE SUPPORT (AnyDesk / TeamViewer) id: ____________      │
 └─────────────────────────────────────────────────────────────┘
```

**You keep this.** The shop gets the wall card in Part F, which has no
passwords on it at all.

## A3. The hardware

| | What | Why |
|---|---|---|
| 1 | **Mini PC** — Intel N100 or i3, **16 GB RAM**, 256 GB SSD, Windows 11 | ₹18,000–25,000. A spare laptop also works: its battery is a free power-cut backup |
| 2 | **Network cable**, long enough to reach the router | A cable never drops. This matters more than the processor |
| 3 | **Small UPS**, ~₹3,000 | A two-second power cut should not restart the shop's till |
| 4 | A monitor, keyboard and mouse **for the setup only** | Afterwards the box runs with nothing attached |

## A4. What you need **from them**, before you go

Chase these a week early. Every one of them has stalled an install.

- [ ] **WiFi name and password**
- [ ] **The router's admin login** — for the fixed address in Part D2. Without
      it, the box's address changes one morning and every device stops working
- [ ] Permission to run a cable from the router to wherever the box will live
- [ ] **A plug that will not be unplugged** to charge someone's phone
- [ ] The **branch name** of this shop, exactly as it appears in the live app
- [ ] How many phones, tablets and tills will use it, and who owns each
- [ ] An hour of the manager's time, mid-morning on a quiet weekday

## A5. What you hand to the client at the end

Only these. Nothing else.

1. **The printed wall card** (Part F) — taped next to the box
2. **FOR-THE-RESTAURANT.md**, printed — the friendly explanation
3. **Your phone number**, on the card
4. A 20-minute walkthrough, in person (Part F)

**Not** the USB stick. **Not** the passwords. **Not** this document.

---
---

# Part B — Build the USB stick (at your desk)

## B1. Check the machine you are building from is healthy

Plug the USB stick in. Then press the **Windows key**, type `powershell`, and
press **Enter**.

Type this and press Enter:

```powershell
powershell -ExecutionPolicy Bypass -File D:\Dines\dinesmart-hub-main\demo-stack\test-local.ps1
```

You want to see `0 failed` near the bottom. If it says anything is failing, fix
that before you copy a broken setup onto a stick.

## B2. Set the staff password before you build

Staff will sign in on the box with their normal email and **one shared
password** that you choose. The default is `demo1234`, which is fine for a demo
and not fine for a shop.

Press **Windows key**, type `notepad`, press Enter. In Notepad: **File → Open**,
paste this into the filename box and press Enter:

```
D:\Dines\dinesmart-hub-main\demo-stack\.env.sync
```

Find the line `LOCAL_PASSWORD=demo1234` and change it to something real:

```
LOCAL_PASSWORD=Blennix@Andheri2026
```

**File → Save**, then close Notepad. Write that password on your sheet (A2).

## B3. Build the stick

Find the stick's drive letter: open **File Explorer** (Windows key + E) and look
under **This PC**. Say it is `E:`.

Back in PowerShell:

```powershell
cd D:\Dines\dinesmart-hub-main
.\MAKE-KIT.ps1 -To E:\BLENNIX-KIT -WithImages
```

**`-WithImages` costs you about 15 seconds and 0.8 GB.** It packs the five server components
onto the stick, so the shop needs **no internet at all** to install. Leave it
off and the shop must download 1.5 GB during setup — which is a poor look for a
product sold on working without internet.

What you should see:

```
  BUILDING THE BLENNIX USB KIT
  ----------------------------

  all required files present
  copying the project to E:\BLENNIX-KIT\dinesmart-hub-main ...
  (node_modules, dist and .git are left out - they get rebuilt)

  project copied
  carried across: demo-stack\.env
  carried across: demo-stack\schema.sql
  carried across: demo-stack\init\99-roles.sql
  carried across: demo-stack\.env.sync (login and branch blanked)
      the installer asks for them at the shop - as it should, since
      each shop server needs its own cloud account and its own branch
  saving the five server images (about 0.8 GB, under a minute)...
  saved: dinesmart-hub-main\docker-images\blennix-images.tar (0.77 GB)
  wrote READ-ME-FIRST.txt

   KIT READY:  E:\BLENNIX-KIT
   Size:       789 MB
```

If any line says **MISSING** or **DID NOT COPY**, stop and fix it. A kit with a
missing `schema.sql` cannot build a database.

## B4. Make the box its own cloud account

Do this once per shop, in the live app, as the owner.

1. Open the live site and sign in as the owner
2. Add a staff member: **Settings → Staff → Add**
3. Email: `box.andheri@yourdomain.com` (one per shop, name it after the shop)
4. Role: **manager**, on **this shop's branch only**
5. Save the password on your sheet (A2)

> **Never put the owner's personal login in `.env.sync`.** The day they change
> their password — and they will — every box stops syncing at once, and nobody
> connects the two events. A box account also shows up clearly in the audit log,
> and if a box is stolen you disable exactly one account.

## B5. Pack the bag

- [ ] The USB stick
- [ ] Your sheet from A2, filled in as far as you can
- [ ] The mini PC, its power supply, the network cable, the UPS
- [ ] A monitor, keyboard and mouse
- [ ] A printed wall card and a printed FOR-THE-RESTAURANT.md
- [ ] Your phone, with mobile data, for checking the cloud at the end

---
---

# Part C — Setting up the new computer, click by click

**Where:** at the shop, or at your desk first if you prefer to arrive with it
already working. Doing it at your desk is better — see note at the end of C1.

## C0. The short way: one file, double-clicked

Everything from C3 to C8, and two of the four jobs in Part D, are done for you
by one file. Unless you have a reason to drive it by hand, do this instead:

1. Extract the kit anywhere — **Downloads is fine**, it does not have to be
   `C:\blennix` yet
2. Open the `dinesmart-hub-main` folder
3. **Double-click `SETUP.bat`**
4. Click **Yes** when Windows asks for permission
5. Answer its three questions in the first minute, then walk away

It asks **eight questions in the first minute**, reads your answers back, waits
for a yes — and then needs nothing else. Everything in [Part D](#part-d--the-four-things-the-installer-will-not-do-for-you)
except the router reservation and the per-device home-screen icons is done for
you.

| | By hand (C1–C9 + D) | `SETUP.bat` |
|---|---|---|
| Make `C:\blennix` and copy the folder | you | done for you |
| Open an Administrator PowerShell, type a command | you | double-click |
| Restart for Docker, then **run it again** | you | continues on its own |
| When it asks you things | spread over 30+ minutes | all in the first minute |
| Staff/till password | edit `.env.sync` by hand | asked |
| Backup folder and retention | hardcoded | asked |
| Automatic Windows sign-in (`netplwiz`) | you, D1 | asked, trade-off explained |
| Docker's start-with-Windows tick | you, C6 step 7 | done for you |
| Fixing the network address | you, D2 | offered, with a safety net |
| The printed wall card | you type it out | written, filled in, on the desktop |
| Router address reservation | you, D2 | **still you** — needs the router password |
| Home-screen icon on each phone | you, D4 | **still you** — it is per device |

The eight questions are: where to install, the cloud address, the cloud email
and password for this shop server, the staff password, which restaurant this
is, where backups go and for how long, whether to turn on automatic Windows
sign-in, whether to fix the network address, and the name for the wall card.
Every one has a sensible default — Enter accepts it.

**The rest of Part C is still worth reading**, because it shows you what the
screens look like and what each stage is doing. If `SETUP.bat` stops with a
message, Part G tells you what it means.

> **Why `SETUP.bat` moves the files for you.** Windows file-syncing — OneDrive,
> Documents, Desktop — and a database running in containers corrupt each other.
> It is the single most common way one of these installs goes wrong weeks later,
> and nobody connects the two. So setup does not ask nicely; it puts the project
> in `C:\blennix` and installs from there.

---

## C1. Plug it in

1. Put the box where it will live. Back office, on a shelf, not on the floor,
   not where it will be unplugged
2. Plug the **UPS** into the wall. Plug the **box** into the UPS
3. Plug the **network cable** from the box into a spare socket on the router
4. Plug in the monitor, keyboard and mouse — only needed today
5. Press the power button

> **Better still: do Parts C and D at your desk**, on your own WiFi, then carry
> the finished box to the shop and only redo C8 (the router reservation) and
> C10 (the device icons). Fewer surprises in front of a client.

## C2. Get through Windows setup

If the machine is brand new, Windows asks its first-run questions.

1. Pick language and region, press **Next**
2. Connect to the shop's WiFi when asked — **or** skip it, since the cable is
   already in
3. When it asks you to sign in with a Microsoft account, prefer a **local
   account**: look for **Sign-in options → Offline account**, or **Domain
   join instead**. A local account makes the automatic sign-in in Part D1 far
   simpler
4. Username: `blennix`. **Give it a password** and write it on your sheet
5. Say **No** to every optional extra: location, advertising ID, Cortana,
   OneDrive backup. Especially **OneDrive** — files that sync corrupt the
   database

## C3. Copy the project onto the computer

1. Plug in the USB stick
2. Press **Windows key + E** to open File Explorer
3. In the left-hand list click **This PC**
4. Double-click **Local Disk (C:)**
5. Right-click any empty white space → **New** → **Folder**
6. Type `blennix` and press Enter. You now have `C:\blennix`
7. In the left-hand list click the **USB stick** (it may be called BLENNIX-KIT
   or USB Drive)
8. Open the **BLENNIX-KIT** folder if there is one
9. Click once on the folder **`dinesmart-hub-main`** to select it, then press
   **Ctrl + C**
10. Click back to **Local Disk (C:) → blennix**, then press **Ctrl + V**
11. Wait for the copy. 3 MB is instant; 0.8 GB takes a minute or two

You should now have exactly this:

```
C:\blennix\dinesmart-hub-main\INSTALL.ps1
```

**That is the whole copy.** If you built the stick with `-WithImages`, the
0.8 GB bundle is already inside that folder, at
`C:\blennix\dinesmart-hub-main\docker-images\blennix-images.tar`, which is exactly
where the installer looks. There is no second folder to remember.

> **Do not put this in Desktop, Documents, Downloads or OneDrive.** Those
> folders sync to the cloud on many machines, and a syncing folder plus a
> database equals corruption. `C:\blennix` is a plain folder. That is the point.

## C4. Start the installer

Do it this way. It works on every machine.

1. Press the **Windows key**
2. Type `powershell`
3. In the results, **right-click** "Windows PowerShell"
4. Click **Run as administrator**
5. Windows shows a **User Account Control** box — click **Yes**
6. A blue window opens. Type this one line and press **Enter**:

```powershell
powershell -ExecutionPolicy Bypass -File C:\blennix\dinesmart-hub-main\INSTALL.ps1
```

> **There is a shortcut, but do not rely on it.** Right-clicking `INSTALL.ps1`
> and choosing **Run with PowerShell** does the same thing — on Windows 11 you
> may have to click **Show more options** first to see it. But that menu entry
> depends on `.ps1` files being associated with PowerShell, and **on some
> machines they are not** — I have one in front of me where `.ps1` has no
> association at all and the entry is simply absent. The typed line above never
> has that problem, so that is what this guide uses.

> **If it came as a zip**, you can save yourself some "Security Warning" boxes:
> right-click the **.zip** → **Properties** → tick **Unblock** at the bottom →
> **Apply** → **OK**, and *then* extract it. The line above runs the installer
> either way, so this is a convenience, not a requirement. One tick clears the
> whole kit; doing it per-file afterwards is tedious.

You should see:

```
  ============================================================
   BLENNIX SHOP SERVER - INSTALLER
  ============================================================

   Installing into: C:\blennix\dinesmart-hub-main
   This takes 20-40 minutes, mostly waiting on downloads.
   You can run it again at any time.

  [1/14]  Checking permissions
  ----------------------------------------------------------------------
         running as Administrator
```

**The single most important thing to know about this installer: it is safe to
run again, as many times as you like.** Every step checks whether it is already
done and skips it. If anything interrupts it, run it again.

## C5. What it does, step by step, and what you should see

It prints `[n/14]` as it goes.

| Step | What it is doing | How long |
|---|---|---|
| 1 | Checks it has Administrator rights | instant |
| 2 | Checks the four not-on-GitHub files arrived | instant |
| 3 | **Installs Node.js** if missing | 5 min |
| 4 | **Installs Docker Desktop** if missing → **stops, see C6** | 15 min |
| 5 | Loads the five server components, from the stick or the internet | 1–20 min |
| 6 | Installs the app's packages, in both places | 3–5 min |
| 7 | Stops Windows sleeping; makes a laptop ignore its lid | instant |
| 8 | Opens the firewall for the phones, marks the network trusted | instant |
| 9 | **Asks you for the cloud login — see C7** | you type |
| 10 | Starts the database, loads the structure | 2–3 min |
| 11 | Copies the real menu, prices, staff and tables down from the cloud | 1 min |
| 12 | **Asks which shop this is — see C7** | you choose |
| 13 | Sets up start-on-boot and nightly backups, takes one backup | 1 min |
| 14 | Makes the two desktop icons, starts everything, runs 22 checks | 2 min |

Red text is not necessarily bad — step 10 prints warnings from the database
about things that already exist, which is normal. What matters is the final
screen.

## C6. The restart in the middle (only on a fresh machine)

After installing Docker Desktop, the installer stops on purpose:

```
  ============================================================
   STOPPED: Docker Desktop is installed. Windows needs a restart now.
  ============================================================

   What to do:
     1. Restart this computer.
     2. Open Docker Desktop once, accept the terms, and wait for it to start.
     3. In Docker Desktop: Settings - General - tick
        'Start Docker Desktop when you sign in'.
     4. Run INSTALL.ps1 again. It will carry on from here.
```

Do exactly that:

1. **Restart**: Windows key → power icon → **Restart**
2. After it comes back, press the **Windows key**, type `docker`, click
   **Docker Desktop**
3. First run shows a **Docker Subscription Service Agreement** — click
   **Accept**
4. It may offer **Use recommended settings** — click **Finish** / **OK**
5. It may ask you to sign in or create an account — **you do not need one**.
   Click **Continue without signing in**, or **Skip**
6. Wait. Bottom-left of the Docker window shows a whale and the words
   **Engine running** when it is ready. First start can take 3 minutes
7. Click the **gear icon** (Settings) → **General** → tick
   **Start Docker Desktop when you sign in** → **Apply & restart**
8. Now run the installer again: right-click `INSTALL.ps1` → **Show more
   options** → **Run with PowerShell** → **Yes**

> **If Docker complains about WSL** ("WSL 2 installation is incomplete" or
> similar), click the link it offers and install the update, or open an
> Administrator PowerShell and run `wsl --install`, restart, and try again.
> On a home or shop network this works; it is only corporate security software
> that blocks it.

## C7. The questions it asks you

Only three or four, and only the first time.

**Cloud address** — only if `.env.sync` has none:

```
         Cloud address (https://xxxx.supabase.co): 
```
Type the project address from your sheet, press Enter.

**Cloud email**:

```
         This shop server needs its OWN cloud login - not the owner's
         personal account. If the owner later changes their password,
         a shared login would stop every shop syncing at once.

         Cloud email for this shop server: 
```
Type `box.andheri@yourdomain.com` from your sheet, press Enter.

**Its password**:

```
         Its password: 
```
Type it and press Enter. **Nothing appears as you type** — that is deliberate,
not a stuck keyboard.

**Which shop**:

```
         This server must be locked to ONE shop. That is what stops it
         writing over another shop's orders. Pick this shop:

           1)  Andheri
           2)  Bandra
           3)  Powai

         Which shop is this? (1-3): 
```
Type the number and press Enter. **Get this right.** It is the single setting
that stops this box writing into another restaurant's orders. If there is only
one shop in the account, it picks it for you and says so.

## C8. The final screen

```
  [14/14]  Shortcuts, and the final check
  ----------------------------------------------------------------------
         desktop shortcut: Start Blennix
         desktop shortcut: Check Blennix
         starting everything now...

  BLENNIX LOCAL SERVER - HEALTH CHECK

  PASS  Docker engine                             v29.9.3
  PASS  container: db                             Up 31 seconds (healthy)
  PASS  container: auth                           Up 25 seconds
  PASS  container: rest                           Up About a minute
  PASS  container: realtime                       Up 30 seconds
  PASS  container: kong                           Up 26 seconds (healthy)
  PASS  database schema                           31 tables
  PASS  menu data                                 13 dishes
  PASS  login accounts                            13 account(s)
  PASS  staff roles assigned                      7 role(s)
  PASS  network address                           192.168.1.50
  PASS  app points at this network                http://192.168.1.50:8000
  PASS  data API (localhost)                      port 8000
  PASS  login API (localhost)                     port 8000
  PASS  data API (from network)                   http://192.168.1.50:8000
  PASS  staff can sign in                         ...
  PASS  signed-in user sees the menu              5 items visible
  PASS  app server (localhost)                    port 8080
  PASS  app server (from network)                 http://192.168.1.50:8080
  PASS  devices see each other's changes          working
  PASS  firewall port 8000 open                   allowed on Private network
  PASS  firewall port 8080 open                   allowed on Private network

  22 passed, 0 failed, 0 warnings

  ============================================================
   INSTALLED
  ============================================================

   The address for every phone, tablet and till in the shop:

        http://192.168.1.50:8080

   Still to do by hand - see HANDOVER-AND-INSTALL.md:
     1. Reserve this address in the router, so it never changes
     2. Turn on automatic Windows sign-in (netplwiz)
     3. Add the app to the home screen of every device
     4. Test a real power cut before you leave
```

**Write that address on your sheet.** It is what goes on the wall card and onto
every device.

**Do not continue until it says `0 failed`.** If something failed, go to Part G.

## C9. Two windows must stay open

Look at the taskbar. Two blue windows are now running:

| Window title | What it is | If closed |
|---|---|---|
| **BLENNIX - APP SERVER (the website)** | The app the devices open | The devices get a blank page |
| **BLENNIX - SYNC WORKER (orders to cloud)** | Carries orders up to the cloud | Orders stay safe on the box but stop reaching the cloud |

Minimise them. Do not close them. This is rule 2 on the wall card, and after
Part D1 they come back by themselves anyway.

---
---

# Part D — The four things the installer will not do for you

These are deliberate. The installer does not log into anyone's router, and it
does not weaken sign-in security behind your back.

## D1. Make Windows sign in by itself

Without this, nothing starts after a power cut — the box sits on the sign-in
screen and the shop has no till.

> **`SETUP.bat` offers to do this for you** (stage 4 of 5), and that is the
> easy route: it asks for the machine's Windows password and sets it directly,
> which also sidesteps the missing-tick-box problem described below. Say **n**
> there if you would rather do it by hand, and follow the steps here.
>
> Either way the trade-off is the same: the machine's Windows password ends up
> stored on the machine, and anyone who sits at it is already signed in. For a
> till in a back office that is the right call. Do not do it on a laptop that
> leaves the shop.

1. Press **Windows key + R**
2. Type `netplwiz` and press **Enter**
3. **Untick** "Users must enter a user name and password to use this computer"
4. Click **Apply**
5. A box appears asking for the password **twice** — type the box's Windows
   password from your sheet, in both fields
6. Click **OK**, then **OK**

> **If that tick-box is not there** — common on newer Windows 11 — turn off
> Windows Hello first:
> **Windows key → Settings → Accounts → Sign-in options**, find
> **"For improved security, only allow Windows Hello sign-in for Microsoft
> accounts"** and switch it **Off**. Close Settings, then start this step again.
> If it is still missing, the machine is on a Microsoft account: create a local
> account (**Settings → Accounts → Other users**) and use that instead.

## D2. Give the box a permanent address

Right now the router hands the box whatever address is free. One reboot and
every icon in the shop points at nothing.

**First, get the box's hardware address.** Press **Windows key**, type
`powershell`, press Enter, then:

```powershell
Get-NetAdapter | Select-Object Name, MacAddress, Status
ipconfig
```

Write down two things:
- the **MacAddress** of the adapter whose Status is **Up** (looks like
  `A1-B2-C3-D4-E5-F6`)
- the **Default Gateway** from `ipconfig` (looks like `192.168.1.1`) — that is
  the router

**Then, in the router:**

1. Open a web browser on the box
2. Type the Default Gateway address into the address bar and press Enter
3. Sign in with the router admin login from the client
4. Find the setting. It is called different things by different makers:
   - **DHCP → Address Reservation** (TP-Link)
   - **LAN → DHCP Server → Manually Assigned IP** (Asus)
   - **Advanced → Setup → LAN Setup → Address Reservation** (Netgear)
   - **Network → DHCP → Static Lease** (many others)
5. Add an entry: the **MAC address** you wrote down, and an address outside the
   range the router hands out automatically — for example `192.168.1.50`
6. Save. Restart the box
7. Run `ipconfig` again and check the address is now the one you chose

**Do it in the router, not on the box.** A static address typed into Windows
breaks the day the shop changes its router, and nobody will remember why.

If the address you reserved is different from the one on the final screen, run
**Start Blennix** again — it re-detects the address and reconfigures itself —
then re-read the new address from the window.

## D3. Check the network is marked "Private"

The installer tries this and says so if it could not. A firewall rule only
applies to networks in its own category, so if Windows has filed the shop WiFi
as **Public**, every phone is blocked while the box itself looks perfectly fine.

Run the health check — double-click **Check Blennix** on the desktop. If you see:

```
  WARN  firewall port 8000 open   rule covers Private but this network is Public
                                  - PHONE WILL BE BLOCKED
```

then fix it by hand:

1. Press **Windows key → Settings**
2. **Network & internet**
3. Click **Ethernet** (or **Wi-Fi** → then the network's name)
4. Under **Network profile type**, choose **Private**
5. Run **Check Blennix** again. It should now say `allowed on Private network`

Or, in an Administrator PowerShell:

```powershell
Set-NetConnectionProfile -InterfaceAlias 'Ethernet' -NetworkCategory Private
```

## D4. Put the app on every device

Do this with each phone, tablet and till, with the device **on the shop's
WiFi**. Five minutes per device, and it is the step staff actually notice.

**On an iPhone or iPad:**

1. Open **Safari** (it must be Safari, not Chrome)
2. Type the address in: `http://192.168.1.50:8080`
3. Sign in: that person's email, and the staff password from your sheet
4. Tap the **Share** button — the square with an arrow pointing up
5. Scroll down the list, tap **Add to Home Screen**
6. Change the name to **Blennix**, tap **Add**

**On Android:**

1. Open **Chrome**
2. Type the address in: `http://192.168.1.50:8080`
3. Sign in: email and the staff password
4. Tap the **⋮** (three dots) at the top right
5. Tap **Add to Home screen** (it may be under **Save and share**)
6. Name it **Blennix**, tap **Add**

**On the till PC:**

1. Open Chrome or Edge, go to the address, sign in
2. Click **⋮** → **Cast, save and share** → **Install page as app**, or
   **Create shortcut** and tick **Open as window**
3. Drag the new icon onto the taskbar

**Then, on every device:** drag the Blennix icon to the first screen or the
dock, and move the browser itself into a folder. Staff should tap an icon and
never see an address again — that was the whole point of this step.

> **An honest note.** Because the box serves plain `http` over the shop
> network, this is a home-screen *shortcut*, not a fully installed app. It
> opens full screen and behaves identically for a staff member. A true install
> needs `https`, which needs a certificate and a domain — not worth it on a
> closed shop network. The public cloud site still installs properly as an app
> for the owner.

---
---

# Part E — Prove it works before you leave

Do all five, with the manager watching. Twenty minutes. If any step fails, you
have not finished.

## E1. A normal order

1. On **phone A**: open Blennix → **Billing** → add two items → place the order
2. On **phone B**: open Blennix → **Active Orders**
3. The order appears **without anyone refreshing anything**
4. On the till: the **Kitchen** screen shows it too

## E2. The whole point — no internet

1. **Unplug the internet cable from the router.** Leave the router powered on,
   so the shop WiFi keeps working
2. **Do not use aeroplane mode on a phone** — that turns off WiFi, which is the
   thing the box runs on, and the test then proves nothing
3. Take three more orders. Take payment. Print a bill
4. Everything works. An **amber bar** appears in the app within about 35
   seconds: saved here, will sync

## E3. It catches up

1. Plug the internet cable back in
2. Within a minute the amber bar clears by itself
3. On **your own phone, on mobile data**, open the live website
4. All three offline orders are there, with the right items and totals, each
   with its own bill number

## E4. A real power cut

This is the only test that counts, and the one people skip.

1. **Hold the power button** on the box for 10 seconds, until it switches off
2. Press the power button to switch it on
3. **Touch nothing.** Do not sign in, do not open anything
4. Wait three minutes
5. Open Blennix on a phone. It works

If it does not come back by itself, Part D1 is not done properly. Go back and
do it.

## E5. The backup

1. Double-click **Check Blennix** → `0 failed`
2. Then press **Windows key**, type `powershell`, Enter, and rehearse a restore:

```powershell
cd C:\blennix\dinesmart-hub-main\demo-stack
Get-ChildItem C:\blennix-backups
node sync\restore-backup.mjs C:\blennix-backups\blennix-<the newest name>.sql --dry-run
```

You want:

```
  178 statements all applied cleanly, then rolled back
  this backup is sound, and nothing was changed
```

That applies every row to the real database and then rolls it back, so it
proves the backup is good and changes nothing. Do this before you leave, and
any time you are worried.

---
---

# Part F — What the shop actually gets

## F1. Two icons on the box's desktop

| Icon | What it does | When they use it |
|---|---|---|
| **Start Blennix** | Starts everything | Only if someone closed the windows |
| **Check Blennix** | Runs 22 checks and says what is wrong | When they phone you, before you ask anything else |

## F2. The wall card — print it, laminate it, tape it next to the box

Fill in the address and your number first.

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
 │   = call ______________   ______________                      │
 │     The shop can keep trading on paper meanwhile.             │
 │                                                               │
 └───────────────────────────────────────────────────────────────┘
```

## F3. The 20-minute walkthrough

With the manager, in this order. Make them do steps 4 and 5 with their own
hands — watching is not learning.

1. **Show them the box.** "This is it. It stays on. Don't move it."
2. **Show the two windows** on its screen: these mean it is working, don't close
   them
3. **Show the amber bar** — let *them* unplug the internet for a minute. This is
   the moment they understand what they bought
4. **Show the icon on their own phone.** Have them place an order on it
5. **Give them the card.** Read the three rules out loud, together
6. **Set expectations:** "Anything on this card, try it first. Anything else,
   call me."

Then say the honest sentence, so nobody is surprised in month two:

> *"Orders, payments and the kitchen keep working with no internet. Anything
> that needs the internet by its nature — card machines, delivery apps, online
> ordering — still needs the internet."*

---
---

# Part G — When something goes wrong

**Always start here.** Double-click **Check Blennix**, or:

```powershell
powershell -ExecutionPolicy Bypass -File C:\blennix\dinesmart-hub-main\demo-stack\test-local.ps1
```

22 checks, read-only, and it names what is broken.

| What you see | What it means | What to do |
|---|---|---|
| Installer stops: "Some files did not come across" | The four not-on-GitHub files are missing — someone copied from a download instead of the kit | Copy `dinesmart-hub-main` from the USB kit again. Build the kit with `MAKE-KIT.ps1`, never a zip of GitHub |
| Installer stops: "Node.js was installed but this window cannot see it yet" | Normal. A new window is needed to find it | Close the window, run `INSTALL.ps1` again |
| Installer stops: "Docker Desktop is installed. Windows needs a restart" | Normal, expected once | Follow C6 exactly |
| Installer stops: "Docker is not responding" | Docker Desktop has not finished starting, or the terms are unaccepted | Open Docker Desktop, wait for **Engine running**, then run `INSTALL.ps1` again |
| Installer stops: "The database is not answering commands" | Docker's command channel has jammed — a known Docker Desktop fault | Right-click the whale in the tray → **Quit Docker Desktop**. Open it again, wait for **Engine running**. Run `INSTALL.ps1` again. No data is lost |
| Installer stops: "No menu came down from the cloud" | Wrong cloud email or password, or no internet right now | Fix `demo-stack\.env.sync` in Notepad and run again. With no internet at all, use `.\INSTALL.ps1 -DemoData` and load the real menu later |
| `WARN ... PHONE WILL BE BLOCKED` | The network is marked Public | Part D3 |
| `FAIL app server (localhost)` | The app window was closed | Double-click **Start Blennix** |
| Phones cannot open the app | The box's address changed, or the device is on guest WiFi | Double-click **Start Blennix** (it re-detects the address), check the device's WiFi, then confirm the router reservation from D2 survived |
| One device cannot, the others can | That device is on mobile data or guest WiFi | Reconnect it to the shop WiFi |
| Amber bar will not clear | Internet is genuinely down, or the sync worker window was closed | Check the internet, then double-click **Start Blennix** |
| Orders not reaching the cloud | Worker stopped, wrong branch, or the cloud password changed | Look at the first lines in the **SYNC WORKER** window — it prints the branch it is using. Check `demo-stack\.env.sync` |
| "I double-clicked Start Blennix and it just sat there" | Docker lost the ability to start containers | It fixes itself: the script gives Docker 150 seconds, restarts Docker Desktop, and tries again. If it still fails, restart the computer |
| Devices don't see each other's changes | The live-updates service is refusing devices | `cd C:\blennix\dinesmart-hub-main\demo-stack` then `node sync\check-realtime.mjs` — it says exactly why |
| Everything is slow | Disk full, or Docker using too much memory | `docker system df`, then `docker system prune`. Safe — it does not touch the shop's data |
| Nothing works at all | Docker is not running after a reboot | Open Docker Desktop, wait, then **Start Blennix** |

## Two commands never to type on a shop box

```
docker compose down -v          <- the -v deletes the shop's data
docker volume rm blennix-demo-db
```

## When it is truly stuck, mid-service

Tell the manager this **before** it ever happens, so it is not a crisis:

> Take orders on paper for now. Nothing on the tills is lost — it is all on the
> box. Call me and keep serving.

A shop that knows the fallback does not panic. That one sentence is worth more
to a client than any uptime figure.

---
---

# Part H — Every command on one page

**At your desk, building the kit:**

```powershell
# check the source machine is healthy
powershell -ExecutionPolicy Bypass -File D:\Dines\dinesmart-hub-main\demo-stack\test-local.ps1

# build the USB kit, images included (works with no internet at the shop)
cd D:\Dines\dinesmart-hub-main
.\MAKE-KIT.ps1 -To E:\BLENNIX-KIT -WithImages
```

**On the new computer:**

```powershell
# THE WHOLE JOB, one file: double-click SETUP.bat in the extracted folder.
# From a command line it is:
powershell -ExecutionPolicy Bypass -File .\SETUP.ps1

# Any answer can be given up front, which skips that question:
.\SETUP.ps1 -Dest "D:\blennix" -CloudEmail "box.andheri@yourdomain.com" `
            -CloudPassword "..." -StaffPassword "Till2026x" `
            -BranchName "Andheri" -ShopLabel "Andheri Road" `
            -BackupDir "D:\blennix-backups" -KeepDays 60

# variations
.\SETUP.ps1 -DemoData              # demo menu, no cloud login, no internet needed
.\SETUP.ps1 -Quiet                 # ask nothing, accept every default
.\SETUP.ps1 -NoReboot              # never restart Windows. Test machines only
.\SETUP.ps1 -SkipMachineSettings   # leave auto sign-in, Docker startup and the
                                   # network address to whoever owns the machine
```

**Installing the fifth and sixth shop**, once you have done one by hand, is a
single line — every question is already answered, so it runs start to finish
without stopping:

```powershell
.\SETUP.ps1 -CloudEmail "box.powai@yourdomain.com" -CloudPassword "..." `
            -StaffPassword "Till2026x" -BranchName "Powai" -KeepDays 30
```

**Driving the installer yourself instead** (SETUP calls this; you can too):

```powershell
powershell -ExecutionPolicy Bypass -File C:\blennix\dinesmart-hub-main\INSTALL.ps1

# variations
.\INSTALL.ps1 -DemoData      # demo menu instead of pulling the real one; no internet needed
.\INSTALL.ps1 -NoAutoStart   # skip start-on-boot and backups. Test machines only
.\INSTALL.ps1 -Force         # reinstall the packages even if they look fine
```

Done this way, **you** handle the restart after Docker installs, and run the
same line again afterwards. That is the only real difference.

**What the installer's exit codes mean**, if you ever script around it:

| Code | Meaning |
|---|---|
| 0 | finished |
| 10 | Docker Desktop installed, Windows needs a restart |
| 11 | Node.js installed, this window cannot see it yet — run again |
| 12 | the project is in a folder Windows keeps syncing |
| 13 | the cloud login in `.env.sync` is not filled in |
| 14 | nobody answered which shop this is |
| 1 | anything else — it printed the reason |

**Day to day:**

```powershell
# start everything (same as the Start Blennix icon)
powershell -ExecutionPolicy Bypass -File C:\blennix\dinesmart-hub-main\demo-stack\start-local.ps1

# 22 checks (same as the Check Blennix icon)
powershell -ExecutionPolicy Bypass -File C:\blennix\dinesmart-hub-main\demo-stack\test-local.ps1

# restart only the sync worker
powershell -ExecutionPolicy Bypass -File C:\blennix\dinesmart-hub-main\demo-stack\start-worker.ps1

# prove devices can see each other's changes
cd C:\blennix\dinesmart-hub-main\demo-stack
node sync\check-realtime.mjs
```

**Backups:**

```powershell
cd C:\blennix\dinesmart-hub-main\demo-stack

# take one now (it runs nightly at 4am by itself)
powershell -ExecutionPolicy Bypass -File .\backup.ps1

# see what is there
Get-ChildItem C:\blennix-backups

# rehearse a restore - applies everything, then rolls back. Changes nothing
node sync\restore-backup.mjs C:\blennix-backups\blennix-<stamp>.sql --dry-run

# put one back for real
node sync\restore-backup.mjs C:\blennix-backups\blennix-<stamp>.sql
```

**Network and firewall:**

```powershell
ipconfig                                       # this box's address and the router's
Get-NetAdapter | Select Name, MacAddress, Status   # for the router reservation
Get-NetConnectionProfile                       # Public or Private?
Set-NetConnectionProfile -InterfaceAlias 'Ethernet' -NetworkCategory Private
```

**Scheduled jobs, to check they exist:**

```powershell
Get-ScheduledTask | Where-Object { $_.TaskName -like "Blennix*" }
```

---

## The addresses, once and for all

| Address | Who uses it | When |
|---|---|---|
| `http://<box address>:8080` | every device **in the shop** | all day, every day |
| `http://<box address>:8000` | the app talks to this by itself | you never type it |
| `https://possystemblennix.netlify.app` | the owner, from anywhere | reports, menu changes, other branches |

Both show the same data. The shop's devices go through the box, so they keep
working with no internet. The owner's phone at home goes through the cloud.

---

**Related files:** [HANDOVER-AND-INSTALL.md](HANDOVER-AND-INSTALL.md) is the
reference version of all of this, including how to do every step by hand if the
installer ever fails. [FOR-THE-RESTAURANT.md](FOR-THE-RESTAURANT.md) is the
page you print for the client. [PROJECT-SUMMARY.md](PROJECT-SUMMARY.md) is what
was built and why.
