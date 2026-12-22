# Test plan — what is built so far

Work through these in order. Each says what to do and what should happen.

**Before you start:** the local server must be running. If unsure:

```powershell
powershell -ExecutionPolicy Bypass -File D:\Dines\dinesmart-hub-main\demo-stack\start-local.ps1
```

Leave that window open.

---

## Test 1 — The local server is healthy (1 min)

In a second PowerShell window:

```powershell
powershell -ExecutionPolicy Bypass -File D:\Dines\dinesmart-hub-main\demo-stack\test-local.ps1
```

- [ ] **21 passed, 0 failed**
- [ ] It prints a phone URL

If anything fails, stop and send me the failing lines.

---

## Test 2 — Your real data is there (2 min)

On the **laptop**, open `http://localhost:8080` and sign in with a real email
(for example `manager@blennix.com`) and password `demo1234`.

- [ ] You reach the dashboard, with your name and role
- [ ] **Billing** shows your real dishes — Chicken Biryani ₹380, Paneer Butter
      Masala ₹320, Dal Tadka ₹220
- [ ] The table list shows your real sections — Indoor, Outdoor, VIP, Balcony
- [ ] **Stock & Alerts** shows your real ingredients

This proves the local server holds your restaurant, not sample data.

---

## Test 3 — The phone works over WiFi (3 min)

Phone on the **same WiFi**, open the URL from Test 1.

- [ ] It loads
- [ ] Sign in with the same email and `demo1234`
- [ ] Billing shows the same real menu
- [ ] Place a **dine-in** order: pick a table, add 2 items, place it
- [ ] On the **laptop**, **Active Orders** shows that order

This is the core result: two devices sharing data through your laptop.

---

## Test 4 — It works with no internet (5 min)

**Unplug your router's internet cable.** Keep the WiFi on.

**Do not use aeroplane mode** — that switches off WiFi, which is the network the
server runs on.

- [ ] On the phone, open a new tab and try `google.com` → it fails
- [ ] The app still opens
- [ ] Billing still shows the menu
- [ ] Place another order
- [ ] It appears on the laptop's **Active Orders**
- [ ] Open **Kitchen (KOT)** on the laptop → the order is there

Plug the internet back in afterwards.

---

## Test 5 — It survives a restart (5 min)

- [ ] Close the PowerShell window running the app
- [ ] Run `start-local.ps1` again
- [ ] Run `test-local.ps1` → 21 passed
- [ ] The orders you placed are still there

Your data lives in a Docker volume, so it survives restarts and reboots.

---

## Test 6 — It survives a network change (5 min)

Only if you can switch WiFi, or use your phone's hotspot.

- [ ] Connect the laptop to a different WiFi (or a phone hotspot)
- [ ] Run `start-local.ps1` again — it detects the new address and prints a new
      phone URL
- [ ] The phone, on that same network, opens the new URL and works

Nothing is tied to one network.

---

## Test 7 — Your live site is untouched (2 min)

- [ ] Open `https://possystemblennix.netlify.app` and sign in normally
- [ ] Your real data is there, exactly as before
- [ ] The orders you placed on the local server are **not** there

That last point is expected, not a fault: push is not built yet. Everything we
did was read-only against your live site.

---

## What these tests do not cover

- **Orders reaching the cloud.** Not built. Local orders stay local.
- **Two tills at once.** Should work, untested.
- **A busy service.** No load testing.
- **Recovery from a crash mid-order.**
- **A real restaurant setup** — mini-PC, secure connection, automatic start,
  backups.

---

## If you want a one-line summary for someone else

> The app runs offline on the shop's own network: staff can take orders with no
> internet, and devices stay in step with each other. Sending those orders up to
> the cloud is the remaining piece.
