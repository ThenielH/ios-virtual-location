# PinLock — Untethered iOS Virtual Location (iOS 17–27)

PinLock lets you set your iPhone's system-wide GPS location to any point on Earth—**without keeping your iPhone plugged into a PC**—until you tap **Reset**.

- **100% Free & Open Source:** Uses a free Apple ID + the free **WireGuard** App Store app + automated GitHub Actions builds (you can inspect every line of code).
- **Works Untethered (No PC Needed After Setup):** Runs an on-device WireGuard loopback tunnel (`127.0.0.1:51820` ↔ `10.7.0.1` or `198.18.0.1`) so you can unplug USB, lock your screen, and stay pinned wirelessly — standard Wi-Fi is required to turn WireGuard ON and connect (SOS/no-service and cellular-only cannot start a new connection).
- **1-Click Setup (Windows & macOS):** Double-click **`PinLock-Setup.exe`** on Windows or **`PinLock-Setup.app`** inside **`PinLock-Setup-macOS.dmg`** on Mac (Apple Silicon & Intel) over USB — it pairs and pushes the pairing file directly inside PinLock with no emailing or digging through folders.

**Quick Jump:** [Privacy & Safety](#privacy--safety-read-before-starting) · [What You Need](#what-you-need-before-starting) · [First-Time Setup](#step-by-step-first-time-setup-5-minutes) · [Everyday Usage](#everyday-usage-completely-wireless) · [Network & Wi-Fi Requirements](#network-requirements-wi-fi-cellular-school-wi-fi--sos) · [Disclaimers](#important-disclaimers--common-misconceptions) · [Turn Off PinLock](#how-to-turn-off-pinlock-completely) · [Uninstall Guide](#complete-uninstallation-guide) · [7-Day Refresh](#weekly-7-day-refresh-free-apple-ids-only--10-seconds-nothing-to-re-configure) · [Troubleshooting](#troubleshooting--error-fixes) · [Diagnostic Logs](#how-to-grab-diagnostic-logs-if-something-unexpected-happens)

---

## Privacy & Safety (Read Before Starting)

- **Apple ID for sideloading (Main or Burner — your choice):** Using your **main Apple ID** is perfectly fine, and a burner Apple ID is **not required**. Creating a separate free Apple ID is purely optional if you prefer not to sign into sideloading tools with your primary iCloud account. *(Either way, do **not** log out of your main Apple ID in iPhone Settings—you only sign in inside your sideloading tool on PC.)*
- **Your pairing file stays on your computer and iPhone:** PinLock Setup (`PinLock-Setup.exe` / `PinLock-Setup-macOS.dmg`) creates a unique `PinLock.rppairing` file cryptographically tied to your iPhone and copies it into PinLock over USB. **Never share or upload your `.rppairing` file anywhere.**
- **No external VPN servers:** PinLock's WireGuard config routes **only** `10.7.0.1/32` back to `127.0.0.1` inside your own phone. Zero internet traffic leaves your device through WireGuard.

---

## What You Need Before Starting

1. **iPhone** running **iOS 17 through iOS 27** (including iOS 26.4+ and iOS 27).
2. **Windows 10/11 PC or Mac (macOS 12+, Apple Silicon or Intel)** — needed once for ~5 minutes to install & pair; with a free Apple ID, also needed once every 7 days for a 10-second app refresh (paid Apple Developer accounts last 1 year).
3. **USB data cable** connecting your iPhone to your computer (charging-only cables won't work).
4. **An Apple ID** (your **main Apple ID works perfectly fine** — a burner Apple ID is optional; 2FA enabled on a phone number/device so Apple allows free developer signing).
5. **Free software:**
   - **On iPhone:** Install **[WireGuard](https://apps.apple.com/app/wireguard/id1441195209)** from the App Store (recommended free option; external loopback VPNs are also supported in **Settings → Advanced & Diagnostics**).
   - **On Windows PC only (if Apple USB drivers aren't already installed):** Install **[Apple Devices](https://apps.microsoft.com/detail/9NP83LWLPZ9K)** (or iTunes) from the Microsoft Store so Windows can talk to your iPhone over USB *(skip on macOS, or on Windows if you already have Apple Devices or iTunes working)*.
   - **On PC or Mac (optional sideloader choice):** Download **[iLoader](https://github.com/nab138/iloader/releases)** (recommended free, simple tool to install `PinLock.ipa`, though **not required** — any iOS IPA sideloader such as Sideloadly, AltStore, SideStore, or Xcode works too).

---

## Step-by-Step First-Time Setup (~5 Minutes)

### Step 1: Prepare Your iPhone

1. Install **[WireGuard](https://apps.apple.com/app/wireguard/id1441195209)** from the App Store on your iPhone *(recommended; if you already use another local loopback VPN app on iOS, you can configure its IP in **PinLock → Settings → Advanced & Diagnostics** instead)*.
2. Turn on **Developer Mode** on your iPhone:
   - Open **Settings → Privacy & Security → Developer Mode** → toggle **ON**.
   - Tap **Restart**. After the iPhone boots back up, unlock it and tap **Turn On** on the popup (enter your passcode).
   - *(Don't see "Developer Mode" in Settings? Don't worry—Step 4's `PinLock-Setup` will automatically reveal it on your iPhone and tell you.)*

---

### Step 2: Download PinLock Files on Your Computer

Open **[Releases](../../releases)** on this GitHub repository (click the latest release) and download **2 files**:

1. **`PinLock.ipa`** *(for everyone)*
2. Pick your computer's 1-click setup installer:
   - **Windows:** **`PinLock-Setup.exe`**
   - **macOS (Apple Silicon & Intel):** **`PinLock-Setup-macOS.dmg`**

Put **`PinLock.ipa`** and your installer in your `Downloads` or a `PinLock` folder.

> *(Alternative if you want the absolute newest commit instead of a tagged release: open the **Actions** tab → click the top green **Build PinLock IPA** run → download **PinLock-ipa** and **PinLock-Setup-windows** or **PinLock-Setup-macOS** and unzip them.)*

---

### Step 3: Install `PinLock.ipa` onto Your iPhone (Using iLoader or Any Sideloader)

*(The steps below use **iLoader** because it is free and straightforward, though it isn't mandatory—any IPA sideloader such as Sideloadly, AltStore, SideStore, or Xcode works too.)*

1. Run only **one** iPhone/USB management app at a time on your computer (close iTunes, Apple Devices, Finder sync windows, or any other sideloading/device manager before using iLoader or `PinLock-Setup`).
2. *(Windows only)* If you just installed **Apple Devices** from the Microsoft Store (skip on macOS, or on Windows if Apple USB drivers were already installed), open it once, plug in your iPhone via USB, unlock the iPhone, and tap **Trust This Computer**, then close it. On macOS, simply plug in via USB, unlock your iPhone, and tap **Trust** if prompted.
3. Open **iLoader** on your PC (or your chosen sideloader).
4. Click **Apple ID** (top-left) and sign in with your **Apple ID** — your **main Apple ID works fine**, or use an optional separate free Apple ID (complete any 2FA code prompt).
5. In **Devices**, make sure your iPhone shows up (if it says *No devices found*, click **Refresh** or see [Troubleshooting](#troubleshooting--error-fixes) below).
6. Click **Import IPA** and select **`PinLock.ipa`**.
   - Wait until iLoader says installation succeeded.
7. Trust PinLock on your iPhone:
   - Open iPhone **Settings → General → VPN & Device Management**.
   - Tap your signing Apple ID email under *Developer App*.
   - Tap **Trust "..." → Trust** (enter your passcode if asked).

---

### Step 4: Run 1-Click `PinLock-Setup` (Pairs & Installs Into PinLock Automatically)

Keep your iPhone **plugged in via USB and unlocked on the Home Screen**:

- **On Windows:** Double-click **`PinLock-Setup.exe`**.
  - *(If Windows Defender SmartScreen says "Windows protected your PC", click **More info → Run anyway**.)*
- **On macOS (Apple Silicon & Intel):**
  1. Double-click **`PinLock-Setup-macOS.dmg`**, then drag **`PinLock-Setup.app`** into **Applications**.
  2. Double-click **`PinLock-Setup.app`** — it opens Terminal automatically and runs setup.
  - *(If macOS Gatekeeper says it cannot be verified: click **Done/Cancel**, open **System Settings → Privacy & Security**, scroll down and click **Open Anyway** next to `PinLock-Setup.app`, then confirm **Open**.)*

**What `PinLock-Setup` does automatically:**
1. Connects to your iPhone over USB and verifies Developer Mode is **ON**.
2. Detects the installed PinLock app on your iPhone.
3. Generates a fresh iOS 17–27 **Remote Pairing** file (tap **Allow** / **Trust** and enter your iPhone passcode if iOS prompts!).
4. Pushes the pairing file directly into PinLock's internal storage and verifies the byte count.
5. Saves an extra backup copy (`PinLock.rppairing`) next to `PinLock-Setup.exe` on Windows, or inside your `~/Downloads` folder on macOS.

Wait until you see **`ALL DONE!`** before pressing **Enter** and unplugging the USB cable.

> *(Manual fallback: if auto-push ever says PinLock wasn't found, send the backup `PinLock.rppairing` to the iPhone's **Files** app—via iCloud Drive / email / AirDrop—then open **PinLock → Settings (gear icon) → Import Pairing File (.rppairing)**.)*

---

### Step 5: Finish Inside PinLock & WireGuard (~1 Minute, No PC Needed)

1. **Open PinLock** on your iPhone:
   - If the Quick Setup screen appears, **Step 1 (Add Pairing File)** should already show a green **Paired ✓** badge!
2. **Send the WireGuard config:**
   - Tap **Send Config to WireGuard** (or **Copy Config Instead**).
   - Pick **WireGuard** in the share sheet. WireGuard will open and create a tunnel named **`PinLock`**.
   - Flip the **`PinLock`** switch in WireGuard to **ON** (tap **Allow** if iOS asks permission to add VPN configurations, then enter your passcode).
3. **Grant permissions so background lock works reliably:**
   - Return to **PinLock** and tap **Allow Location Access** (Step 3 of Setup). First pick **Allow While Using App** *(this already works while PinLock stays open on screen)*; for background locking after you lock your screen or switch apps, **Always** is strongly recommended (**Open Settings → Set to Always** in **Settings → Apps → PinLock → Location → Always**).
   - If iOS asks *"PinLock would like to find and connect to devices on your local network"*, tap **Allow**.
4. **(Optional) Pre-cache Developer Disk Image (~70 MB):**
   - In **PinLock → Settings (gear icon) → Developer Disk Image Cache**, tap **Download Developer Image (~70 MB)** while on Wi-Fi.
   - *(This caches Apple's ~70 MB image from GitHub so PinLock doesn't re-download it later. It does **not** let you connect during SOS, Airplane Mode, or cellular-only — standard Wi-Fi is still needed to activate WireGuard, connect Remote Pairing, and verify with Apple once after a reboot.)*

---

## Everyday Usage (Completely Wireless!)

1. Make sure **PinLock** is switched **ON** inside the **WireGuard** app.
2. Open **PinLock**—the map opens centered near your current location. You can:
   - **Tap once** anywhere on the map to place a pin *(quick double-tap or one-finger drag-zoom safely zooms the map without accidentally dropping a pin)*.
   - **Search** at the top with live autocomplete suggestions.
   - Use the **floating buttons on the right** to switch **Map Style (Standard / Hybrid / Satellite)**, **Jump to Locked Pin**, or **Recenter** on your live/current GPS.
   - Tap **`#`** to enter or paste coordinates, or **`★`** for **Saved Places**.
3. Tap **Lock Location Here**.
4. Wait 1–3 seconds for the green **Location Locked** pill + toast notification.
5. Verify in **Apple Maps** or **Google Maps**, then **unplug USB (if connected), switch apps, or lock your screen**—your location stays pinned until you tap **Reset**!

### Network Requirements (Wi-Fi, Cellular, School Wi-Fi & SOS)
- **Standard Wi-Fi (Required to Connect):** Official WireGuard on iOS and Apple's `remotepairingd` service (`10.7.0.1:49152`) require an active **standard Wi-Fi** connection to switch WireGuard ON and establish or restore the location session.
- **SOS / No Service / Airplane Mode:** WireGuard's App Store client refuses to switch from **OFF → ON** when iOS reports no internet (`"Please ensure that you are connected to the Internet"`). To hold a pin through a dead zone, lock while still on Wi-Fi first and keep WireGuard ON — note that if iOS pauses the tunnel while signal is lost, PinLock cannot re-handshake until standard Wi-Fi returns.
- **Cellular Data Only (No Wi-Fi):** Apple restricts iOS 26/27 `remotepairingd` to local Wi-Fi/USB rather than cellular data, so starting a lock on cellular alone typically times out reaching `10.7.0.1:49152`. **Workaround:** connect to a standard Wi-Fi network or another device's **Personal Hotspot** while locking.
- **School / Corporate Wi-Fi:** Restricted networks often use `10.x.x.x` subnets (colliding with `10.7.0.1`) or block local/Apple traffic. If school Wi-Fi fails, open **PinLock → Settings → Advanced & Diagnostics**, switch **Tunnel Subnet** to **School / Enterprise Safe (`198.18.0.1`)**, delete the old tunnel in WireGuard, re-send the config via **Settings → Send Config to WireGuard**, and retry — or switch to another Wi-Fi / Personal Hotspot.
- **Note on map search:** Searching places by street name requires internet, while **Saved Places (`★`)**, **Coordinates (`#`)**, and tapping the map do not.
- **What WILL reset your location:**
  1. Tapping **Reset** in PinLock
  2. Swiping **PinLock** closed in the iOS App Switcher (keep it open in background!)
  3. Turning **WireGuard** off (or turning on a different VPN)
  4. Restarting/rebooting your iPhone *(after a reboot, you need standard Wi-Fi once so iOS can verify Developer Mode and mount the Developer Disk Image with Apple)*

---

## How to Turn Off PinLock Completely

To make sure PinLock is 100% turned off (not just unlocked) and using zero battery or background location:

1. **Open PinLock and tap `Reset`** — wait until the top status pill says **Real GPS** so iOS cleanly restores your real location before shutting down the tunnel.
2. **Close PinLock from the App Switcher** — swipe up from the bottom of your screen to open the App Switcher and swipe **PinLock** up to close it (stops background keep-alive).
3. **Turn off WireGuard** — open the **WireGuard** app and flip the **PinLock** switch **OFF**.

> **Tip after Reset (anywhere in the world):** PinLock performs a clean GPS reset without injecting old cached coordinates, so iOS returns directly to your real sensors regardless of how far away you pinned. If you are deep indoors and Apple Maps or Find My shows a wide gray circle or waits for a `≤100 m` Wi-Fi/GPS fix, make sure **Wi-Fi** is enabled, tap **Refresh** on the recovery banner, step near a window, or toggle **Airplane Mode ON for 5 seconds then OFF**. You can also turn WireGuard back **ON** and tap **PinLock → Settings (gear icon) → Force Reset GPS to Real Location**.

---

## Important Disclaimers & Common Misconceptions

- **Keep PinLock & WireGuard alive:** Your pinned location immediately drops back to real GPS if you swipe **PinLock** closed in the App Switcher, switch **PinLock OFF** in WireGuard, restart your iPhone, or let a free 7-day Apple ID signing certificate expire. Set Location permission to **Always** if you want locks to hold while your screen is locked or while using other apps.
- **Standard Wi-Fi required to connect (SOS, cellular & school Wi-Fi limits):** Official WireGuard refuses to activate from OFF during SOS/no-service, and Apple's iOS 26/27 Remote Pairing service is built for local Wi-Fi rather than cellular data alone. School/corporate Wi-Fi may block local routing or collide with `10.x.x.x` (try **Tunnel Subnet → `198.18.0.1`** in **Advanced & Diagnostics** and re-send the WireGuard config, or use another Wi-Fi / Personal Hotspot).
- **No instant "jump" protection:** PinLock does not simulate travel routes or movement speed. If you lock a pin across cities or countries and then tap **Reset** (or move the pin far away), your GPS jumps thousands of miles in 1 second — which can look unnatural to apps that track travel history.
- **GPS only — not an IP or streaming VPN:** PinLock's WireGuard config routes only `10.7.0.1/32` to `127.0.0.1` inside your own phone. All normal internet traffic still uses your real IP address, so region-locked streaming apps (like **Netflix**) will **not** switch countries. Also, iOS allows only one VPN at a time, so turning on a traditional VPN disconnects PinLock.
- **Stationary pin (motion sensors unchanged):** PinLock overrides system-wide `CoreLocation` GPS coordinates for all apps (including Find My and location-sharing apps like Life360), but hardware motion/pedometer sensors (`CoreMotion`), battery/charging status, and nearby Wi-Fi network names are not spoofed.
- **Wait for `Real GPS` on Reset:** Always wait until the top status pill says **Real GPS** before turning WireGuard off or closing PinLock. Indoors without satellite reception, iOS can briefly drop to coarse cell accuracy (`>100 m`, causing Find My to wait for a `≤100 m` Wi-Fi/GPS fix) — enable Wi-Fi, tap **Refresh**, move near a window, or toggle Airplane Mode for 5 seconds.
- **Parental locks & MDM restrictions:** iOS **Screen Time** (Content & Privacy Restrictions, Downtime, or App Limits) and supervised/MDM profiles that block app installs, Developer Mode, VPN configurations, or Location Services changes will prevent PinLock from installing or staying active.

---

## Complete Uninstallation Guide

### On Your iPhone

1. **Reset your location first:** While **WireGuard → PinLock** is still **ON**, open **PinLock** and tap **Reset** (or **Settings → Force Reset GPS to Real Location**), and wait for **Real GPS**.
2. **Remove the WireGuard tunnel:** Open the **WireGuard** app, swipe left on **PinLock**, and tap **Delete**. *(Optionally delete the WireGuard app from your Home Screen if you do not use it for anything else.)*
3. **Delete the PinLock app:** Long-press **PinLock** on your Home Screen → **Remove App → Delete App**. *(This also erases the internal pairing file, saved places, and cached Developer Disk Image inside PinLock.)*
4. **Remove the developer profile:** Open iPhone **Settings → General → VPN & Device Management**, tap the Apple ID email you used to sign PinLock under *Developer App*, and tap **Remove** / **Delete Apps** if still shown.
5. *(Optional)* Delete any backup `PinLock.rppairing` or `PinLock.conf` files you saved inside the iPhone **Files** app.
6. *(Optional)* Turn off **Developer Mode** in **Settings → Privacy & Security → Developer Mode** → toggle **OFF** and restart your iPhone.

### On Your Computer (Windows & macOS)

- **Windows:**
  1. Delete **`PinLock.ipa`**, **`PinLock-Setup.exe`**, and any backup **`PinLock.rppairing`** file from your Downloads / PinLock folder (and empty the Recycle Bin if you want `PinLock.rppairing` permanently erased).
  2. *(Optional)* If you used **iLoader**, open it → click **Sign Out** (or delete stored pairing/settings), then uninstall your sideloader and **Apple Devices** via Windows **Settings → Apps → Installed apps** if you no longer need them.
- **macOS:**
  1. Move **`PinLock.ipa`**, **`PinLock-Setup-macOS.dmg`**, **`PinLock-Setup.app`** (from Applications), and `~/Downloads/PinLock.rppairing` to **Trash** (and empty Trash).
  2. *(Optional)* Sign out in your sideloader (e.g., **iLoader**) and move it to Trash if you no longer need it.

---

## Weekly 7-Day Refresh (Free Apple IDs Only — 10 Seconds, Nothing to Re-Configure!)

Apps signed with a **free** Apple ID expire after **7 days** (paid Apple Developer accounts last 1 year instead). When a free-signed app is approaching expiry or crashes on launch:

1. Plug your iPhone into your PC via USB (once a week, *before* or *after* the 7 days are up).
2. Open your sideloader (e.g., **iLoader → Import IPA → `PinLock.ipa`**) using the same Apple ID.
3. Done! **Do not uninstall PinLock first**—re-installing over the top keeps your pairing file, WireGuard tunnel, cached Developer Disk Image, and saved places intact.

> *(If you ever see `"No longer available"` or immediate crash on launch after 7 days, just run Step 2 above—do NOT delete PinLock or your saved places/pairing will be erased.)*

---

## Troubleshooting & Error Fixes

### Installing & Setup Errors (PC / USB)

| What You See | Cause | Exact Fix |
| :--- | :--- | :--- |
| **`iLoader` says `No devices found` or `PinLock-Setup` says `No iPhone detected over USB`** | Windows doesn't have Apple USB drivers running, iPhone isn't unlocked/trusted, or another Apple USB app is grabbing the port. | 1. Install/open **Apple Devices** (Microsoft Store) once while the iPhone is plugged in.<br>2. Unlock the iPhone and tap **Trust This Computer?** → enter passcode.<br>3. Run only **one** iPhone/USB management app at a time (close other device managers or iTunes first).<br>4. Try a different USB port or cable (must transfer data, not charge-only). |
| **`Could not talk to Apple's USB service (usbmuxd)`** | Apple Mobile Device Service / Apple Devices driver is missing or stopped on Windows. | Install **Apple Devices** from the Microsoft Store, launch it once so the driver initializes, then close it and re-run `PinLock-Setup.exe`. |
| **`Developer Mode is OFF on this iPhone`** | iOS requires Developer Mode enabled to mount the developer location service. | On your iPhone: **Settings → Privacy & Security → Developer Mode → ON** → Restart phone → Unlock → tap **Turn On** → run `PinLock-Setup.exe` again.<br>*(Running `PinLock-Setup.exe` once already forces the Developer Mode menu to appear in Settings if it was hidden!)* |
| **`Untrusted Developer` when opening PinLock on iPhone** | iOS blocks newly sideloaded free-account apps until you trust your signing Apple ID profile. | Open iPhone **Settings → General → VPN & Device Management** → tap your Apple ID email → tap **Trust** → confirm **Trust**. |
| **iLoader fails with Anisette / Server error** | Default Anisette server is temporarily busy. | Inside **iLoader → Settings → Anisette Server**, switch from `Jkcoxson` to **`iloader`** or **`StikStore`** and retry **Import IPA**. |
| **iLoader says maximum 3 apps / App IDs reached** | Free Apple IDs only allow **3 sideloaded apps** active at a time. | Delete unused sideloaded apps from your iPhone, or sign in with a separate free Apple ID in iLoader. *(Using **Import IPA** directly means PinLock is only 1 app total!)* |
| **Windows Defender says `"Windows protected your PC"`** | Unsigned open-source `.exe` downloaded from GitHub triggers Windows SmartScreen. | Click **More info → Run anyway** (or build `pinlock-cli` from source with Rust yourself). |
| **macOS says `"PinLock-Setup.app" Not Opened` / unidentified developer** | Unsigned open-source app downloaded from GitHub triggers macOS Gatekeeper. | Open **System Settings → Privacy & Security** → click **Open Anyway** next to `PinLock-Setup.app` (or right-click → **Open**, or build `pinlock-cli` from source with Rust yourself). |
| **`PinLock app was not found` in `PinLock-Setup`** | Setup ran before `PinLock.ipa` finished installing, or the developer profile wasn't trusted yet. | Install `PinLock.ipa` with your sideloader (e.g. **iLoader**), trust it in iPhone Settings, then run `PinLock-Setup.exe` / `PinLock-Setup.app` again (or manually import `PinLock.rppairing` via the iPhone Files app inside **PinLock → Settings**). |

---

### Connection & Location Lock Errors (In PinLock App)

| What You See | Cause | Exact Fix |
| :--- | :--- | :--- |
| **WireGuard says `Activation failure: Please ensure that you are connected to the Internet`** | Your iPhone is in SOS / Airplane Mode / no service (or behind a captive portal without internet). Official WireGuard refuses to switch ON from OFF with no internet. | Connect to standard Wi-Fi (or another phone's Personal Hotspot), switch **PinLock ON** in WireGuard, and lock in PinLock **before** entering a dead zone. |
| **`Ensure WireGuard is ON and connected to standard Wi-Fi`** / `Timed out connecting to 10.7.0.1` | WireGuard is OFF, you are on **cellular-only** (where iOS restricts `remotepairingd`), on **school/corporate Wi-Fi** (blocking local routing or conflicting on `10.x.x.x`), another VPN is active, or an older WireGuard tunnel (`10.7.0.2/24`) is loaded. | 1. Connect to standard Wi-Fi (or another device's Personal Hotspot — cellular-only cannot establish `remotepairingd`).<br>2. Open **WireGuard** → switch **PinLock** **ON**.<br>3. If on school/corporate Wi-Fi, open **PinLock → Settings → Advanced & Diagnostics**, set **Tunnel Subnet** to **School / Enterprise Safe (`198.18.0.1`)**, delete the old WireGuard tunnel, and re-send the config in **Settings → Send Config to WireGuard**.<br>4. If upgrading from an older version, **delete the old PinLock tunnel** in WireGuard and re-send from Settings. |
| **`Cannot connect` or hangs while connecting on first launch** | iOS **Local Network** permission was denied or never accepted for PinLock. | Open iPhone **Settings → Apps → PinLock** (or Privacy & Security → Local Network) → switch **Local Network** **ON**. Also toggle WireGuard OFF and back ON. |
| **`Lockdown TLS start_session failed: BrokenPipe (code 32)`** / yellow *"Legacy Lockdown File"* badge | On iOS 26.4 / 27+, Apple blocks legacy `.mobiledevicepairing` files over VPN tunnels. | Do **not** import an old `.mobiledevicepairing` file. Run **`PinLock-Setup.exe`** over USB to generate and push an iOS 27 **`.rppairing`** file instead. |
| **`Couldn't download Developer Disk Image` / `Personalized DDI` error after rebooting phone** | After a full iPhone restart, iOS needs internet once to ask Apple for a personalized ticket for the Developer Disk Image. | Connect your iPhone to standard Wi-Fi (not SOS/Airplane Mode or a blocked school firewall), open **PinLock → Settings → Download Developer Image (~70 MB)**, then lock once. |
| **Status pill shows `Reconnecting…`** | Network changed or iOS paused the local tunnel briefly. | Wait 1–3 seconds if on standard Wi-Fi. If you moved onto cellular-only, SOS, or school Wi-Fi and it keeps failing, check that WireGuard is ON and reconnect to standard Wi-Fi. |
| **GPS resets to real location when screen locks or after 1–2 minutes** | Background Location wasn't set to **Always**, WireGuard was turned off, or PinLock was swiped closed. | 1. iPhone **Settings → Apps → PinLock → Location →** choose **Always** (and leave Precise Location ON).<br>2. Do **not** swipe PinLock away in the App Switcher.<br>3. Make sure **Low Power Mode** isn't killing WireGuard, or reopen PinLock once. |
| **Apple / Google Maps shows real GPS right after PinLock says `Location Locked`** | Another app cached real GPS just before locking, OR old WireGuard tunnel is conflicting. | Force-quit Apple Maps / Google Maps and reopen it, **or** tap **Reset** and **Lock Location Here** again. Check **Settings → Advanced & Diagnostics → Diagnostic Logs** if it persists. |
| **Location stays blank, gray, or frozen indoors after tapping Reset** | When simulation clears indoors, `locationd` rebuilds Wi-Fi positioning and can temporarily fall back to coarse cell accuracy (`>100 m`, which Find My pauses on until a `≤100 m` fix arrives), or PinLock was closed before Reset finished. | 1. Ensure **Wi-Fi** is ON and tap **Refresh** if PinLock shows the indoor recovery banner.<br>2. If Find My/Maps still waits indoors, toggle **Airplane Mode ON for 5 seconds then OFF** or step near a window.<br>3. If PinLock was closed early, turn **WireGuard → PinLock** ON and tap **PinLock → Settings (gear icon) → Force Reset GPS to Real Location**, waiting for **Real GPS** before turning WireGuard OFF. |

---

### How to Grab Diagnostic Logs (If Something Unexpected Happens)
Open **PinLock → Settings (gear icon) → Advanced & Diagnostics → Copy Diagnostic Logs** (button turns green when copied) and share or inspect them when troubleshooting. *(Diagnostic logs contain no passwords or pairing keys.)*

---

## Project Layout (For Developers)

- [rust-core/](rust-core) — Static Rust library (`pinlock_core`) with WireGuard `boringtun` UDP packet reflector (`10.7.0.2 ↔ 10.7.0.1` / `198.18.0.2 ↔ 198.18.0.1`), Remote Pairing TLS-PSK CDTunnel + RSD client, DDI downloader/mounter, and automatic reconnect supervisor.
- [ios-app/](ios-app) — SwiftUI + MapKit iOS 17–27 app (`@Observable`, iOS 26 Liquid Glass with Material fallbacks, silent audio + background location keep-alive, `NWPathMonitor`, Bonjour discovery, onboarding & self-service settings).
- [pinlock-cli/](pinlock-cli) — Cross-platform USB companion tool (**`PinLock-Setup.exe`** for Windows & Universal **`PinLock-Setup-macOS.dmg`** for Apple Silicon/Intel Macs): verifies Developer Mode, pairs via Remote Pairing over USB, auto-pushes `rp_pairing.plist` into PinLock via `HouseArrest`/`AFC`, and provides CLI location tests.
- [.github/workflows/build-ipa.yml](.github/workflows/build-ipa.yml) — Automated cloud CI compiling `PinLock.ipa`, `PinLock-Setup.exe`, and `PinLock-Setup-macOS.dmg`, running unit tests, and publishing GitHub Releases on `v*` tags.
