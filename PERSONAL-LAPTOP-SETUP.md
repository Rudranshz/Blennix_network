# Continuing on your personal laptop

Everything stays on your own machines. Nothing is uploaded or published.

---

## Part 1 — Move the project across (15 min)

### What to copy

From this work laptop, copy the whole folder:

```
D:\Dines\dinesmart-hub-main
```

onto a USB stick, **except `node_modules`** (it is large and gets rebuilt).

In PowerShell on this laptop, with the USB as drive `E:`:

```powershell
robocopy D:\Dines\dinesmart-hub-main E:\dinesmart-hub-main /E /XD node_modules
```

That folder already contains everything you need:

- the app itself
- `demo-stack\` — the local server setup, with its keys already generated
- `DEMO-B-SETUP.md` — the 10 steps
- `lovable-prompts\` — every change we have made, for reference

### Where to put it

On the personal laptop, somewhere simple, for example:

```
C:\blennix\dinesmart-hub-main
```

Avoid OneDrive or Desktop folders that sync — containers and syncing folders do
not get along.

---

## Part 2 — Install two things (30 min, mostly waiting)

Both download fine on a home network.

**1. Node.js LTS** — https://nodejs.org (take the LTS button, default options)

**2. Docker Desktop** — https://www.docker.com/products/docker-desktop/
Keep **Use WSL 2** ticked. Restart when asked.

Then check both, in PowerShell:

```powershell
node -v
docker version
```

Both printing version numbers means you are ready. If `wsl --install` is needed,
it will work on a home network — it was only blocked by the work laptop's
security software.

---

## Part 3 — Install the app's packages (5 min)

```powershell
cd C:\blennix\dinesmart-hub-main
npm install
```

---

## Part 4 — Find the laptop's address on your WiFi (1 min)

```powershell
ipconfig
```

Look for **IPv4 Address** under your Wi-Fi adapter, for example `192.168.1.23`.

**Write it down.** `DEMO-B-SETUP.md` has `192.168.1.6` in it (the work laptop's
address) — replace it with this one wherever it appears, in steps 7 and 9.

---

## Part 5 — Run the 10 steps

Open `DEMO-B-SETUP.md` and work through it from **Step 1**. You will need:

- Your **Supabase database password** (Dashboard → Project Settings → Database)
- About **1 hour**, mostly waiting on downloads

At the end you will have the app running on your laptop, used from your phone
over your home WiFi, with the internet switched off.

---

## Part 6 — How we work together from there

You do not need Claude on the personal laptop.

1. Keep this chat open on the **work laptop**
2. Run commands on the **personal laptop**
3. When something fails, send me the error — typed, or a photo of the screen
4. I send back the fix, you run it

**If you can sign in to Claude on the personal laptop**, do that instead. Then I
can read your files and run the checks myself, which makes everything faster. It
is not required, just easier.

Lovable prompts are unaffected — they work from any browser.

---

## Where the project stands

**Done and live:**

| | |
|---|---|
| Reset button can no longer wipe other restaurants | ✅ |
| Every record is tagged to its restaurant | ✅ |
| Settings shared across all devices in a branch | ✅ |
| Manager PIN actually checked | ✅ |
| App installs on a phone and opens offline | ✅ |
| Till remembers the shift and the menu offline | ✅ |

**Next, in order:**

1. **Local server** — `DEMO-B-SETUP.md` on the personal laptop
2. **Stock as +/− entries** — so two databases can be merged safely
3. **Per-branch order numbers** — so two databases never issue the same bill number
4. **The sync engine** — the real work: local server ⇄ cloud
5. **Pilot in one branch**, then roll out

Steps 2 and 3 are Lovable prompts and can be done from any machine, any time —
they do not need the local server. Tell me when you want them and I will write
them.

---

## One caution

The local server holds a **copy** of your data. Orders placed on it stay there
until the sync engine exists. Do not use it for real trading yet.
