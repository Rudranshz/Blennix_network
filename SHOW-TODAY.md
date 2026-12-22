# Today's demo — run sheet

Everything below is working right now. Follow it in order.

---

## Before they arrive (5 minutes)

**1. Start everything with one command.**

```powershell
powershell -ExecutionPolicy Bypass -File D:\Dines\dinesmart-hub-main\demo-stack\start-local.ps1
```

Two windows open. Leave both alone:

| Window title | What it is |
|---|---|
| `BLENNIX - APP SERVER (the website)` | the till software itself |
| `BLENNIX - SYNC WORKER (orders to cloud)` | carries orders up to the cloud |

**2. Confirm it is healthy.** In a third window:

```powershell
powershell -ExecutionPolicy Bypass -File D:\Dines\dinesmart-hub-main\demo-stack\test-local.ps1
```

You want **21 passed, 0 failed**. It prints the phone address at the bottom.

> If you are on a different WiFi than when you last ran it, the address will
> have changed. That is handled automatically — but re-run `start-local.ps1`
> after any network change, and the QR code updates itself.

**3. Open the connect screen on the laptop** and leave it on screen:

```
http://localhost:8080/connect
```

This is what you point people at. Big QR code, three plain steps.

---

## The demo (10 minutes)

### Part 1 — "Getting a till onto a phone takes 10 seconds"

Hand them a phone, or use yours.

1. Phone joins the **same WiFi** as the laptop
2. Open the phone camera, point it at the QR code on the laptop screen
3. Tap the link → the till opens
4. Sign in: `manager@blennix.com` / `demo1234`
5. Browser menu (`⋮`) → **Add to Home screen**

**Say this:** *"That icon is all your staff ever touch. No addresses, no setup.
Any phone or tablet in the shop becomes a till in ten seconds, and you can add
as many as you like at no extra cost."*

### Part 2 — "Here is what happens when the internet dies"

Point at the top of the phone screen: a quiet grey line, **"In step with the cloud"**.

1. **Turn mobile data off** (if on hotspot) or **unplug the router's internet cable** (keep WiFi on)
2. Wait about 30 seconds → the line becomes an **amber bar: "Working offline"**

**Say this:** *"Your internet is now gone. Watch what the shop can still do."*

3. **Billing** → pick a table → add three or four dishes → **Place Order & Print KOT**
4. The amber bar now reads **"1 order saved here"**
5. Place a second order → **"2 orders saved here"**

**Say this:** *"Nothing is lost and nothing is guessed. Your staff can see the
count going up, so they know their takings are safe. Today, without this, your
shop stops."*

6. **Settle one of those bills** — take the payment and close it, still offline

**Say this:** *"And this is a full bill, not just an order. Payment taken,
kitchen ticket printed, ingredients taken off stock — all with no internet."*

7. Show the laptop → **Active Orders** → both orders are there

**Say this:** *"Two separate devices, sharing the same live data, with no
internet anywhere in the building."*

### Part 3 — "And it catches up by itself"

1. **Turn mobile data back on** (or plug the cable back in)
2. Within about 30 seconds the amber bar clears back to **"In step with the cloud"**
3. Open the live site on the laptop: **possystemblennix.netlify.app** → Active Orders
4. Both orders are there

**Say this:** *"Nobody pressed a button. The shop computer sent them up the
moment the line came back. And notice the bill numbers are different — the
cloud gives them its own, so an offline shop can never clash with your live
billing."*

---

## The three questions they will ask

**"What do we have to buy?"**
A small computer for the shop — around ₹15,000–25,000, one per branch. It sits
by the router and stays on. Nothing else changes.

**"What if that computer dies?"**
You switch the shop back to the cloud and carry on as today. You lose the
offline protection until it is replaced, not your data.

**"Does this change how we work?"**
No. Same screens, same buttons. The only new thing on screen is the status line
at the top, and it is only interesting on a bad day.

---

## Do NOT do these

- **Do not use aeroplane mode** to simulate the outage. It kills the WiFi, so
  the phone cannot reach the laptop and the demo breaks for the wrong reason.
  Turn mobile data off, or unplug the router's internet cable.
- **Do not close either window** during the demo.

> Offline *billing* — settling and paying a bill with no internet — is now fixed
> and tested, including that ingredients come off stock correctly and are never
> deducted twice. You can demo the full bill, not just order-taking.

---

## If something goes wrong mid-demo

| Problem | Fix, out loud, in 10 seconds |
|---|---|
| Phone cannot open the page | Phone is on the wrong WiFi. Rejoin and rescan. |
| Amber bar does not appear | Check the SYNC WORKER window — it prints `no internet - orders are safe here`. If it says that, the detection is fine and only the phone display is lagging; wait another 20 seconds. |
| Orders do not reach the live site | They are not lost. The worker retries every 20 seconds. Say *"it will catch up"* and move on. |
| Everything looks stuck | Re-run `start-local.ps1`. It closes stale copies and restarts cleanly. |

---

## What you are promising them, in one line

> *"Your shop keeps trading when your internet does not, and nothing has to be
> re-typed afterwards."*
