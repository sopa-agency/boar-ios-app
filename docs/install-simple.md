# Install BOAR Simple on your iPhone

> **Draft.** These steps follow the official AltStore and SideStore docs but have not yet been tested end to end
> on an iPhone; the step that opens the `.ipa` in the helper app is still unconfirmed.

BOAR Simple is not on the App Store. You install it from a file (an `.ipa`) on GitHub, using a free
helper app that signs it with your own Apple ID. Pick one helper:

| | AltStore | SideStore |
|---|---|---|
| Needs a computer | Yes, every time it refreshes your apps (AltServer must be running on the same Wi-Fi) | For the first setup, and again if the pairing stops working (it can after an iOS update or reset) |
| Needs an extra app on the phone | No | Yes, a small VPN app (LocalDevVPN) switched on while installing or refreshing |
| Best if | You have a Mac or Windows PC that is often on | You want to use the computer as little as possible |

Both use a free Apple ID, which has two limits from Apple:

- **Apps expire after 7 days.** After that they stop opening until they are refreshed. Your chats stay
  on the phone, as long as you refresh with the same Apple ID that installed the app.
- **Only 3 sideloaded apps can be active at a time** (the helper app counts as one).

## Before you start

1. Download the latest `BOAR-Simple-<version>.ipa` from the
   [Releases page](https://github.com/sopa-agency/boar-ios-app/releases) (the prereleases named
   "BOAR Simple", tag `simple-v…`, such as `BOAR-Simple-0.1.0.ipa` in "BOAR Simple 0.1.0"). Do it on
   the iPhone (Safari) if you can. Otherwise download it on the computer and send it to the phone with
   AirDrop or iCloud Drive.
2. Have an Apple ID ready. It does not have to be the one used on the phone.

## Option 1: AltStore

Official guide: [AltStore docs](https://faq.altstore.io/). You need a Mac or a Windows PC.

1. On the computer, install AltServer and put AltStore on the iPhone, following the official steps for
   your system: [macOS](https://faq.altstore.io/altstore-classic/how-to-install-altstore-macos) or
   [Windows](https://faq.altstore.io/altstore-classic/how-to-install-altstore-windows). In short: plug
   the iPhone in, trust the computer, turn on Wi-Fi sync, click the AltServer icon, choose
   "Install AltStore" and sign in with your Apple ID.
2. On the iPhone, open Settings, General, VPN & Device Management, tap your Apple ID and trust it.
3. On the iPhone, open Settings, Privacy & Security, Developer Mode, turn it on and restart when asked.
4. Open AltStore and sign in with your Apple ID.
5. Open the BOAR Simple `.ipa` you downloaded and choose to open or share it with AltStore.
   <!-- TODO(test on a real iPhone): confirm the exact wording of the share-sheet entry, and whether the My Apps tab has a "+" button to pick an .ipa from Files. The official docs we read do not describe installing a downloaded .ipa. -->
6. Wait for BOAR Simple to appear on the Home Screen, then open it.

**Refresh.** AltStore tries to refresh your apps in the background, but only when AltServer is running
on a computer on the same Wi-Fi. To do it yourself, open AltStore, go to the My Apps tab and press
"Refresh All". Do it at least once every 7 days.

**More than 3 apps.** AltStore lets you "deactivate" an app to free a slot (it backs up the data) and
"activate" it later: [Activating Apps](https://faq.altstore.io/altstore-classic/activating-apps).

## Option 2: SideStore

Official guide: [SideStore docs](https://docs.sidestore.io/docs/installation/prerequisites). You need a
computer (macOS, Windows, Linux) for the first setup, and again if the pairing stops working (it can after
an iOS update or reset), and a Wi-Fi connection.

1. On the iPhone, install LocalDevVPN from the App Store and connect it. SideStore needs it switched on
   whenever it installs, updates or refreshes an app.
2. On the computer, install [iloader](https://iloader.app/), plug in the iPhone, sign in with your
   Apple ID, choose your iPhone and "Install SideStore (Stable)". Details:
   [Install](https://docs.sidestore.io/docs/installation/install).
3. On the iPhone, open Settings, General, VPN & Device Management, tap your Apple ID, then "Trust" and
   "Allow & Restart".
4. Open Settings, Privacy & Security, turn on Developer Mode, and restart.
5. Open LocalDevVPN and tap Connect, then open SideStore and sign in with the same Apple ID.
6. In SideStore, go to My Apps and tap the "7 DAYS" counter next to SideStore once, to finish setup.
7. Install the BOAR Simple `.ipa` from SideStore.
   <!-- TODO(test on a real iPhone): confirm how to add an .ipa in SideStore (a "+" button in My Apps? the Files picker? sharing the file to SideStore?). The docs pages we read do not say. -->
8. Wait for BOAR Simple to appear on the Home Screen, then open it.

**Refresh.** Switch LocalDevVPN on, open SideStore, go to My Apps and tap the "7 DAYS" counter next to
BOAR Simple (the number shows the days left). SideStore also refreshes apps by itself in the
background. Do it at least once every 7 days.
<!-- TODO(test on a real iPhone): how reliable the background refresh is, and whether it asks anything. -->

**Limits.** With a free Apple ID SideStore can install 3 apps at a time, itself included, and 10 new
apps a week ([FAQ](https://docs.sidestore.io/docs/faq)).

## If the app says it is no longer available

When the 7 days pass without a refresh, iOS refuses to open the app (the exact message depends on the
iOS version).
<!-- TODO(test on a real iPhone): write down the exact message iOS shows for an expired app. -->

1. Do not delete BOAR Simple: deleting it deletes your chats. Refresh with the same Apple ID that installed it.
2. Connect the iPhone to the computer's Wi-Fi (AltStore: start AltServer) or switch on LocalDevVPN
   (SideStore).
3. Open the helper app, go to My Apps and refresh BOAR Simple (or "Refresh All").
4. If the refresh fails, see the troubleshooting pages:
   [AltStore](https://faq.altstore.io/altstore-classic/troubleshooting-guide),
   [SideStore](https://docs.sidestore.io/docs/troubleshooting).
5. If nothing works, install the same `.ipa` again over the old one, keeping the app on the phone.
   <!-- TODO(test on a real iPhone): confirm that installing the same IPA again keeps the chats. -->

## Updating BOAR Simple

A new release on GitHub does not update the app by itself. Download the new `.ipa` and install it the
same way as the first time.
<!-- TODO(test on a real iPhone): confirm the update keeps chats and models. -->
