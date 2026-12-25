# Handshake follow-up plan

Status: app, VM, notification, Rust integration, desktop-to-browser and web work are done. Handshake Web is rebuilt as a flat, PairDrop-style page, live on GitHub Pages and checked. The self-hosted daemon web UI and pairing page use the same flat Handshake design.

Start point: Handshake redesign on `Finn-Technologies/Share` `main`, commit `52bace3`, plus local FinnOS work on `feat/finnshare-integration`.

Rule: work through this list in order, tick items only after a VM build, a visible check and an automated test.

## 0. Update the VM and repositories first

> Required before closing the task: check `https://github.com/Finn-Technologies/FinnOS/commits/main/` again. If new commits exist, update FinnOS, rebuild, rerun all tests and the VM checks before calling it done.

- [x] Bring the Share repo locally and on the VM to the latest `origin/main`. Check which commits arrived since `52bace3` and rebase our work cleanly.
- [x] Check FinnOS `origin/main` and update the local integration on `feat/finnshare-integration` without pushing the Share integration to FinnOS `main`.
- [x] Update VM repos and builds: `finnshare` in `/home/finn/finnshare`, build in `/home/finn/finnshare-ui-build`, FinnOS source and build in `/home/finn/finnos-build/build`.
- [x] List and assess large changes since the last state: QML/FinnUI APIs, shadow and radius changes, notification and web changes, test changes. Identify affected places in `ShareWindow.qml`, `share_controller.cpp`, the FinnOS integration and the web UI.
- [x] Re-establish the baseline after the update: run the existing tests and start the VM before UI work.

## 1. Quick Settings and Handshake symbol

- [x] Show the new Handshake logo in Quick Settings instead of the old or badly rendered symbol. Check that `assets/icons/shell/finnshare.svg` renders as the hand mark.
- [x] Rework the launcher behind the symbol: Send files, Show code, Enter code, Open Handshake, with clear type, spacing, radii and contrast.
- [x] Give the Quick Settings popover, launcher menu and Settings icon the same Handshake logo and visual language.
- [x] Find why the Quick Settings symbol looked different after the file swap: icon theme cache, SVG viewBox, color, size, MultiEffect or resource update.

## 2. Share window: layout, alignment and symbols

- [x] Align the header row: Handshake logo, Share/AirPlay switch, settings gear and window buttons share one horizontal line.
- [x] Center the Share/AirPlay switch exactly regardless of element widths. Verify by pixel measurement, not by eye.
- [x] Fix the spacing, size and vertical centering of the settings gear next to the window buttons.
- [x] Design and place a new Nearby area or radar symbol. Use it consistently in Share, the compact view and the web UI.
- [x] Fix pixelated radar and device circles. Check the cause (shape stroke, scaling, DPR, icon rendering, MultiEffect). Check sharpness at 1x, 1.25x, 1.5x and in dark mode.
- [x] Move the X that clears the file selection away from the add button. Use a divider, more space or a menu entry so the wrong button is not hit.

## 3. File picker, sheets and QR dialog

- [x] Check the QR button next to Pair in the send view. Fix the blurred background in the Quick Share QR dialog so no distorted colors show through.
- [x] Check all sheet dialogs for scroll, radii, spacing, focus and close buttons: pairing code, code entry, browser share, Quick Share QR, relay.
- [ ] Final check of the pairing request view and the "Device paired" success state, including the compact 440x480 window and dark mode.

## 4. AirPlay page

- [x] Align the hint "Only one AirPlay session can be active at a time." Put the info icon on the same line as the first text line.
- [ ] Check the AirPlay page in light, dark and compact layouts. Align rows, buttons and icons and check radii.

## 5. Small windows, corners, shadows and scaling

- [x] Check HUD, progress window, completion notice, incoming offer and all temporary windows for consistent radii: 24 px for temporary windows and sheets, 16 px for file strips and inputs, capsules at half height.
- [x] Fix shadows across the window. Shadows follow the actual radius, are not clipped and do not run past the window shape.
- [x] Check shadow cache, `shadowPadding`, negative margins, `outerShadow`, scaling and DPR. Focus on small windows, sheets, picker, offer and the main window radius.
- [x] If the shadow issue is in shared FinnOS code, prepare the general fix but do not push it to FinnOS `main`.
- [x] Clarify small-window scaling: fixed sizes, minimum sizes, `resizable` flags and behavior when resized. Set and test them.

## 6. Native notifications and live notification concept

- [x] Check which native FinnOS or desktop notification API exists and how `finnshared` sends notifications.
- [x] Move completion, error and status messages to native notifications instead of custom notice windows. Keep custom windows only for real interaction such as an incoming offer.
- [x] Search GitHub for MIT-licensed live activity and live notification building blocks and document license and fit.
- [x] Write a concept for Apple-like live notifications: data model, progress updates, duration, cancel, permissions, fallback without live support, integration into `finnshared` and FinnOS. Concept only, no implementation in this step.

## 7. Quick Settings actions Show code and Enter code

- [x] Reproduce that Show code and Enter code in Quick Settings opened the full Handshake window behind the pair sheet.
- [x] Find the cause in `ShellCorona.openFinnShare(mode)` and `finn-share-ui`. Pairing must start as its own small window without the main window.
- [x] Decide whether Show code and Enter code make sense without chosen files. Compare options and document the choice.
- [x] Keep Open Handshake opening the main window, while Show code and Enter code only show the pairing dialog.

## 8. Settings integration

- [x] Rework the Handshake settings page: new logo in the page header and sidebar, remove the duplicate symbol in the device banner, use the FinnCard/GlassCard radius and a new GlassSwitch row in Rust Settings.
- [x] Check the settings page against the Handshake typography, blue accent, radii and shadows. Do not restructure the sidebar or page order.
- [x] Check the Quick Settings entry and Finn Files action for the new logo and consistent naming.

## 9. Web interfaces rework

- [x] Find why the hosted and self-hosted web interfaces still showed FinnShare and the old design: old service on the VM, old installed build, browser cache or undeployed page. The GitHub Pages cause was a missing Wireweave submodule in the Pages checkout; the self-hosted UI also still used the old design.
- [x] Convert both web interfaces to Handshake: self-hosted daemon UI with pairing page and the hosted page.
- [x] Carry over the full Handshake design: logo, Fixel web fonts, FinnOS blue, pill buttons, radii 24/16/12 px, cards, forms, states, empty states, error states, dark mode and mobile layout. No gradients.
- [x] Check that the daemon serves the web fonts and that CSP, caching and packaging include the files.
- [x] Publish the hosted page and check the live URL. GitHub Pages submodule fix merged, live deploy succeeded, page and device radar checked live.

## 10. Final checks

- [ ] Check every window in light, dark and compact mode: Share, Empty, AirPlay, file strip with open list, picker, Show pairing, Enter code, pairing request, paired, browser share, Quick Share QR, relay, HUD, notice, offer, Quick Settings, Quick Settings launcher and Settings.
- [ ] Check corners, shadows, scaling and focus on the small windows.
- [ ] Check both web interfaces on desktop and mobile, including the self-hosted port and live URL.
- [ ] Run an anti-slop pass over all new text and surfaces, then check every window again.
- [x] Tests: `finnshare` suite (262 passed, 8 skipped), FinnOS tests (`test_settings_pages.py`, `test_greeter_ui.py`, `test_qml_app_dialogs.py`, `test_compositor_surfaces.py`), web tests and `git diff --check`.
- [x] Regenerate screenshots in `docs/screenshots/` and update the README.
- [x] Commit and push the Share repo on `main` (`9e0d30c`). Keep FinnOS changes local or on the integration branch, with no push to FinnOS `main` without approval.

## Additional work during the task

- [x] Built a fresh VM from the latest `origin/main` (`ae7c163`): created the ISO in the build repo, installed unattended on a new disk, set SSH/OOBE markers, booted the desktop and tested.
- [x] Checked Handshake on the fresh VM: share window with files, empty state, AirPlay, browser share QR, Quick Share QR without color bleed, code entry as its own window, Quick Settings launcher and Settings page with the hand logo in the header.
- [x] Native notifications: removed the custom notice window, moved background UI messages to `org.freedesktop.Notifications` over QtDBus, set the daemon app name to Handshake. Wrote the live notification concept and MIT research in `docs/LIVE-NOTIFICATIONS-CONCEPT.md`.
- [x] Prepared the Rust integration: Handshake page in Rust Settings, Handshake launcher in the Rust control center, Bluetooth timeout fix. Committed locally in the standalone repos `Finn-Settings` (`handshake-integration`, `bf041a7`) and `Finn-System-UI` (`handshake-integration`, `31f5523`) and pushed the feature branches; `main` stays untouched.
- [x] Used the FinnOS board and relay and reported progress. Abhi held `rust/apps/settings` and `rust/shell` on FinnOS until the baseline commit, so no shared edits or push happened there.
- [x] Rebuilt the Handshake Web share page (`pages/`) as a functional P2P page: radar, device name, browser and desktop pairing, text and file send, receive folder, history, light/dark and mobile checks. Updated `manifest.webmanifest` and the service worker.
- [x] Added the GitHub Pages workflow `.github/workflows/pages.yml` and fixed the Wireweave submodule checkout.
- [x] Desktop to browser direct transfer: shared Wireweave transport, paired browser persistence, pairing QR with `daemon.web_share_url#pair=CODE`, offer window raised to the front, native receive checks against existing files and its own `.part` file. Tested on the VM with Chromium in both directions.
- [x] Checked the self-hosted daemon web UI and pairing page on the VM: flat Handshake design, no gradients, no inline styles under CSP, Fixel fonts served. GitHub Pages is live.
