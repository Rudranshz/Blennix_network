# Demo step — Install the app on a phone and open it offline

This is the visible piece for your demo: the app installs like a normal app and
**opens with the internet switched off**.

## What it does and does not do

| | |
|---|---|
| The app opens with no internet | **Yes, after this** |
| It installs with an icon on the home screen | **Yes** |
| Taking orders with no internet | **No** - that needs the store server |
| Any change to screens, prices, tax or totals | **None** |
| Any cached order, stock or price data | **None.** Only the app itself is stored |

**Files:** 2 new (`public/manifest.webmanifest`, `public/sw.js`), 2 one-line
additions (`index.html`, `src/main.tsx`). No database change.

---

## Part 1 - Paste this into Lovable

````text
I need TWO new files and TWO small edits. Please follow these instructions exactly.

SAFETY CHECKS FIRST (do not skip):
1. public/manifest.webmanifest must NOT already exist.
2. public/sw.js must NOT already exist.
3. index.html must NOT already contain the word manifest.
4. src/main.tsx must NOT already contain the word serviceWorker.
5. public/blennix-logo.png must exist.
6. Each FIND text below must appear exactly once in its file.
If ANY check fails, STOP. Change nothing. Tell me which check failed.

NEW FILE 1 - create public/manifest.webmanifest with exactly this content:

```json
{
  "name": "Blennix POS",
  "short_name": "Blennix",
  "description": "Restaurant POS and inventory management",
  "start_url": "/",
  "scope": "/",
  "display": "standalone",
  "background_color": "#0e1116",
  "theme_color": "#16a34a",
  "icons": [
    {
      "src": "/blennix-logo.png",
      "sizes": "512x512",
      "type": "image/png",
      "purpose": "any"
    },
    {
      "src": "/blennix-logo.png",
      "sizes": "512x512",
      "type": "image/png",
      "purpose": "maskable"
    }
  ]
}
```

NEW FILE 2 - create public/sw.js with exactly this content:

```js
/*
 * Blennix POS - offline app loading.
 *
 * This only caches the app itself (the screens), never your data. Anything that
 * talks to Supabase is left completely alone, so no stale order, price or stock
 * can ever be served from here.
 *
 * Page loads go to the network first, so a new version is always picked up when
 * online, and fall back to the cached app when there is no connection. Build
 * files carry a hash in their name, so a cached copy is always the right one.
 */
const VERSION = "v1";
const SHELL_CACHE = "blennix-shell-" + VERSION;
const ASSET_CACHE = "blennix-assets-" + VERSION;
const APP_SHELL = "/index.html";

self.addEventListener("install", (event) => {
  event.waitUntil(
    caches
      .open(SHELL_CACHE)
      .then((cache) => cache.addAll([APP_SHELL, "/blennix-logo.png"]))
      .then(() => self.skipWaiting())
      .catch(() => self.skipWaiting())
  );
});

self.addEventListener("activate", (event) => {
  event.waitUntil(
    caches
      .keys()
      .then((keys) =>
        Promise.all(
          keys
            .filter((key) => key !== SHELL_CACHE && key !== ASSET_CACHE)
            .map((key) => caches.delete(key))
        )
      )
      .then(() => self.clients.claim())
  );
});

self.addEventListener("fetch", (event) => {
  const request = event.request;

  // Never interfere with anything that changes data.
  if (request.method !== "GET") return;

  const url = new URL(request.url);

  // Never interfere with Supabase or any other server.
  if (url.origin !== self.location.origin) return;

  // Opening a page: try the network so updates arrive, fall back to the app.
  if (request.mode === "navigate") {
    event.respondWith(
      fetch(request)
        .then((response) => {
          const copy = response.clone();
          caches.open(SHELL_CACHE).then((cache) => cache.put(APP_SHELL, copy));
          return response;
        })
        .catch(() =>
          caches.match(APP_SHELL).then((cached) => cached || Response.error())
        )
    );
    return;
  }

  // Build files and images: use the cached copy when there is one.
  const isStatic =
    url.pathname.startsWith("/assets/") ||
    url.pathname.endsWith(".png") ||
    url.pathname.endsWith(".svg") ||
    url.pathname.endsWith(".ico") ||
    url.pathname.endsWith(".webmanifest");

  if (isStatic) {
    event.respondWith(
      caches.match(request).then(
        (cached) =>
          cached ||
          fetch(request).then((response) => {
            if (response.ok) {
              const copy = response.clone();
              caches.open(ASSET_CACHE).then((cache) => cache.put(request, copy));
            }
            return response;
          })
      )
    );
  }
});
```

EDIT 1 of 2 (in index.html)
FIND this exact text:
```html
    <link rel="icon" href="/blennix-logo.png" type="image/png" />
```
REPLACE it with:
```html
    <link rel="icon" href="/blennix-logo.png" type="image/png" />

    <!-- Lets staff install the app on a phone or tablet and open it offline. -->
    <link rel="manifest" href="/manifest.webmanifest" />
    <link rel="apple-touch-icon" href="/blennix-logo.png" />
    <meta name="theme-color" content="#16a34a" />
    <meta name="mobile-web-app-capable" content="yes" />
    <meta name="apple-mobile-web-app-capable" content="yes" />
    <meta name="apple-mobile-web-app-title" content="Blennix" />
```

EDIT 2 of 2 (in src/main.tsx)
FIND this exact text:
```tsx
createRoot(document.getElementById("root")!).render(<App />);
```
REPLACE it with:
```tsx
createRoot(document.getElementById("root")!).render(<App />);

// Offline app loading. Registered only in the real build, never in development,
// and only after the page has loaded so it cannot slow the first paint. If it
// fails, the app carries on exactly as before.
if (import.meta.env.PROD && "serviceWorker" in navigator) {
  window.addEventListener("load", () => {
    navigator.serviceWorker.register("/sw.js").catch(() => {
      /* offline support is a bonus, never a requirement */
    });
  });
}
```

RULES:
- Change only these four files. Do not modify, create or delete any other file.
- Do not add any npm package or plugin. The service worker is deliberately plain JavaScript with no dependencies.
- Do not change any screen, component, price, tax or total.
- Do not create any database migration.
- Do not cache any Supabase request. The service worker must only handle files from our own site.

WHEN DONE, reply with:
1. The list of files you created or changed (it should be exactly four).
2. Whether the project builds with no TypeScript errors.
3. Confirmation that no npm package was added.
````

---

## Part 2 - Check Lovable's reply

| Lovable says | What you do |
|---|---|
| 4 files, builds clean, no package added | Go to Part 3 |
| It **stopped** at a safety check | Send me its reply |
| It added a package or plugin | Send me the name - it must be plain JavaScript |
| Build errors | Send me the exact error text |

---

## Part 3 - Confirm it is live

1. Wait 1 minute. **app.netlify.com** -> your site -> **Deploys** (**F5**).
   - [ ] New row from today, marked **Published**
2. On your computer, open the site and press **Ctrl + F5**.

---

## Part 4 - Install it on your phone (the demo)

**Do this while you still have internet.**

### Android (Chrome) - recommended for the demo

1. Open your site in Chrome on the phone.
2. **Log in.** This matters: offline, the app cannot renew a login.
3. Open **Billing** and let it load, then visit the other screens you plan to show.
4. Tap the **three dots** menu -> **Add to Home screen** (or **Install app**).
   - [ ] A Blennix icon appears on your home screen

### iPhone (Safari)

1. Open your site in **Safari** (not Chrome) and log in.
2. Visit the screens you plan to show.
3. Tap **Share** -> **Add to Home Screen**.
   - [ ] A Blennix icon appears on your home screen

### The demo itself

1. Turn on **aeroplane mode**.
2. Open the Blennix icon from the home screen.
   - [ ] **The app opens**, with its own window and no browser address bar
   - [ ] You can move between screens

Data screens will be empty or show errors while offline - that is expected and
honest: the app runs on the device, the store server is what keeps it trading.

3. Turn aeroplane mode off, reopen the app.
   - [ ] Data loads normally again

**Record a short screen video of this now**, as a backup for the meeting.

---

## If something goes wrong

Rolling back on Netlify is not enough on its own here, because the app is
already installed on the phone. To clear it from the phone:

- **Android:** Chrome -> Settings -> Site settings -> All sites -> your site -> Clear & reset
- **iPhone:** delete the home screen icon, then Settings -> Safari -> Clear History and Website Data

On a computer: **Ctrl + Shift + J** -> **Application** tab -> **Service Workers**
-> **Unregister**, then **Ctrl + F5**.

Because page loads always try the network first, a Netlify rollback is still
picked up as soon as the device is online.

---

## What to send me

1. **Lovable's reply** after Part 1
2. **Part 3:** was there a new **Published** row?
3. **Part 4:** did the app open in aeroplane mode?
