# Live notifications: research and concept

Status: Handshake follow-up, section 6. This document is a design proposal, not an implementation. It covers the current notification surfaces, MIT-licensed references and a target model for live transfer cards in FinnOS.

## 1. Current state

### FinnOS

- `finn-shell` owns the session bus name `org.freedesktop.Notifications` and implements the desktop notification specification 1.2 (`/org/freedesktop/Notifications`).
- `NotificationListModel` keeps the visible notifications (maximum 6), assigns ids, supports `replaces_id`, timeouts, `closed` and the notification history.
- `NotificationService` reports `actions`, `body`, `body-markup`, `persistence` and `icon-static`. Actions (`default`, `accept`, `reject`) come back to the sender through `ActionInvoked`.
- FinnOS does not yet read the progress hints (`value`, `x-dunst-stack-tag`, `resident`, `transient`). There is no live notification data model.

### Handshake

- `finnshared` (`src/finnshare/daemon/notify.py`) sends desktop notifications over D-Bus: incoming offers with actions, `job_done`, `job_failed`, received files, messages and cancellations.
- The Qt window (`apps/finn-share-ui`) used to show its own `noticeWindow` for completion and errors while the main window was hidden. That window is gone. Background status messages now go through `ShareController::notifyNative` directly to `org.freedesktop.Notifications` (QtDBus, optional at build time).
- Incoming file offers keep their own interactive `offerWindow`, because the user selects files and accepts or declines there. On FinnOS the native offer window is the primary surface; the D-Bus notification is the fallback for other desktops.

### Missing pieces

- A persistent, in-place updated card for running transfers with progress, target and cancel.
- A shared state model so `finnshared`, `finn-share-ui` and `finn-shell` show the same live card.
- A fallback for desktops without live support that uses ordinary notifications with `replaces_id` and the `value` hint.

## 2. MIT research

Searched for reusable building blocks for live activities, dynamic islands, Android live updates and Linux notification daemons. Licenses were checked through the GitHub API.

| Project | License | Use |
|---|---|---|
| [AndroidPoet/halo-kmp](https://github.com/AndroidPoet/halo-kmp) | MIT | Kotlin Multiplatform API for ActivityKit and Android 16 Live Updates. Good model for `start/update/end`, progress, timers and fallback on older Android versions. No direct code for Qt or FinnOS, but the API shape is usable. |
| [VMichael1999/live_island_kit](https://github.com/VMichael1999/live_island_kit) | MIT | Flutter/Dart plugin with a declarative design tree, auto timers, `check()` warnings and push. Useful for layout limits, state schema and validation ideas. Not a dependency. |
| [istornz/flutter_live_activities](https://github.com/istornz/flutter_live_activities) | MIT | Established Flutter plugin (iOS 16.1+ and Android RemoteViews). Reference for platform fallbacks and widget layout. No Linux component. |
| [stubbedev/lys](https://github.com/stubbedev/lys) | MIT | Pure Go Wayland desktop with a notification service. Supports `value` progress, stack tags, `transient`/`resident`, pausable timeouts and DND. Good reference for the server semantics FinnOS needs later. |
| [Spartakusovec/apogee](https://github.com/Spartakusovec/apogee) | MIT | Rust/GTK4 desktop shell with a notification daemon. Reads `value` (0 to 100), `transient` and stack tags and shows progress in the bubble. Good reference for hint handling and replacing live cards. |
| [0xferrous/wispd](https://github.com/0xferrous/wispd) | MIT | Rust Wayland notification daemon with `replaces_id`, timeouts and actions. Rich progress is still open; useful as a protocol reference, not as a live card model. |
| [snowarch/inir-cli](https://github.com/snowarch/inir-cli) | GPL-3.0 | Uses the `replaces_id` plus `value` hint pattern for a running progress notification with a stop action. GPL-3.0, so behavior reference only and not part of the MIT list. |

### Takeaways for Handshake and FinnOS

1. The common ground is the freedesktop extension with `replaces_id`, `value` (0 to 100 or unspecified), `transient`, `resident`, `x-dunst-stack-tag` and the actions `cancel` and `default`.
2. Apple-like live activities need an explicit lifecycle (`start`, `update`, `end`) and a rule for when a card disappears. Android 16 (`Notification.ProgressStyle`) and the MIT projects already define that shape.
3. FinnOS should extend the existing `org.freedesktop.Notifications` interface instead of building a second notification service. That keeps compatibility with other Linux desktops.

## 3. Concept: Apple-like live notifications

### 3.1 Target picture

A running transfer appears as one card that updates in place instead of posting a new notification for every progress step:

- **Compact:** a pill in the top right with the Handshake symbol, short status and a thin progress ring or bar.
- **Expanded:** a card in the notification stack with title, target device, file name, percentage, remaining size, Cancel and Open.
- **Notification Center:** stays after completion as a compact result card until the user closes it.

The behavior follows iOS Live Activities and Android 16 Live Updates without copying their mobile APIs.

### 3.2 Data model

A `LiveNotification` object contains:

- `id`: stable UUID for the operation
- `replace_key`: domain key such as `job:<job-id>` or `offer:<offer-id>`, preventing duplicate cards
- `app_id`: `org.finnos.FinnShare`
- `kind`: `transfer-send`, `transfer-receive`, `airplay-session`, `offer`
- `title`, `subtitle`, `detail`: localized text
- `icon`: icon theme name, `org.finnos.FinnShare` for Handshake
- `state`: `pending`, `active`, `paused`, `success`, `error`, `cancelled`
- `progress`: `null` for indeterminate or a number from 0 to 1
- `started_at`, `updated_at`, `ends_at` (optional)
- `actions`: list of `{ id, label, style }`, for example `cancel`, `open`, `retry`
- `deep_link`: target on tap, for example `handshake://jobs/<id>`
- `privacy`: `public`, `private` or `redacted` (file names hidden on the lock screen)
- `priority`: `low`, `normal`, `critical`
- `source`: `finnshared`, `finn-share-ui` or another app

### 3.3 Lifecycle and update rules

- `start` creates the card or replaces a card with the same `replace_key`.
- `update` changes only modified fields. Progress is sent at most 4 times per second, and for files with less than 1 percent change at most once per second. The UI interpolates the bar locally at 60 fps.
- `end` sets `state` to `success`, `error` or `cancelled`. The card stays for 4 seconds as a result and then moves to the Notification Center. Critical errors stay until confirmed.
- **Stale rule:** if no update arrives for 30 seconds while the operation is still running, the card shows `paused` with "No update received".
- **Duration:** running transfers may stay active as long as needed. Pure status and success cards without actions disappear from the stack after 10 seconds at the latest.
- **Cancel:** the `cancel` action sends an `ActionInvoked` signal with `live_id` and `action=cancel` to the sender. `finnshared` cancels the job and sends `end(cancelled)`. If the sender is unreachable, FinnOS closes the card locally as `cancelled`.
- **Focus:** a live card never creates a popup cascade. It appears at most once in the stack even when several UI processes report the same job.

### 3.4 Permissions and privacy

- A per-app switch `Live Activities` in the FinnOS notification settings. Default for Handshake: on.
- Do Not Disturb suppresses popups; the card remains visible in the Notification Center.
- Lock screen: with `privacy=private` file and device names are replaced (`Transfer in progress`, `1 file`).
- No start without a user action: only a running transfer or a session the user started may create a live card.
- Actions are limited to a small fixed set (`cancel`, `open`, `retry`) so third parties cannot trigger arbitrary UI actions.
- A `live_id` is valid only for the owner process; the D-Bus interface checks peer credentials (`GetConnectionUnixUser`).

### 3.5 Fallback without live support

- **FinnOS with live support:** expanded card in the stack and Notification Center.
- **Other Linux desktops:** `Notify` with `replaces_id`, `value` hint, `transient=true`, timeout `0` and a `cancel` action. Limit updates to once per second. This works with dunst, KDE, GNOME and mako.
- **Server without `value` hint:** update text in the body (`Sending to Pixel 9, 42 %`) and keep `replaces_id`.
- **Server without actions:** cancel only from the Handshake window; the card names that path.
- **Windows:** the existing tray notification from `finnshare/windows.py` stays the fallback. A later Windows toast adapter can use the same data model.

### 3.6 Integration in `finnshared`

- New daemon events: `live_start`, `live_update`, `live_end`. Each event carries the full `LiveNotification` object and a continuous `seq`.
- New API endpoints:
  - `GET /api/live` returns active and recently ended cards.
  - `POST /api/live/<id>/action` accepts `cancel`, `open` or `retry`.
- `finnshared` remains the single source for job progress. The Qt UI and web UI read the same state and send no parallel notifications.
- A `LiveNotifier` wraps the D-Bus output. It knows the server capabilities, replaces cards by `replace_key`, throttles updates and closes cards on exit.
- On daemon start, orphaned cards from history are closed as `error` or `cancelled` so no card spins forever.

### 3.7 Integration in FinnOS

- `NotificationItem` gets optional live fields: `live_id`, `replace_key`, `progress`, `progress_label`, `state`, `actions`, `deep_link`, `privacy`, `updated_at`.
- `NotificationService` reports the capability `x-finn-live` and accepts the hints `x-finn-live-id`, `x-finn-live-key`, `x-finn-progress`, `x-finn-state`, `x-finn-privacy` and `value` as the standard fallback.
- `NotificationListModel` keeps live cards separate from normal notifications: one card per `replace_key`, sorted by `updated_at`, no cascade and no duplicate history entries.
- The shell renders a compact pill in the top right and the expanded card in the open stack with progress bar and action buttons. Clicking the pill opens the card; clicking `Open` starts Handshake through the deep link.
- Reduced motion: progress jumps in steps and does not pulse.
- Accessibility: `Accessible.name` contains title, target and percent; progress is also spoken as text, not only shown as a bar.

### 3.8 Later implementation phases

1. **Protocol:** define hints and data model in `finnshared` and the FinnOS service, including tests against a mock D-Bus server.
2. **Daemon:** `LiveNotifier` in `finnshared`, events and API endpoints, throttling and stale rules.
3. **FinnOS:** extend `NotificationListModel` and `NotificationService`, build the stack card and compact pill, check light, dark and compact layouts.
4. **Handshake UI:** read live cards only from `finnshared` and remove duplicate progress windows and hints.
5. **Fallback test:** check dunst, KDE Plasma and GNOME with `replaces_id` and `value`.

## 4. Sources

- freedesktop.org Desktop Notifications Specification: https://specifications.freedesktop.org/notification/latest/protocol.html
- Progress hint discussion (freedesktop xdg list): https://lists.freedesktop.org/archives/xdg/2017-November/013983.html
- AndroidPoet/halo-kmp: https://github.com/AndroidPoet/halo-kmp
- VMichael1999/live_island_kit: https://github.com/VMichael1999/live_island_kit
- istornz/flutter_live_activities: https://github.com/istornz/flutter_live_activities
- stubbedev/lys: https://github.com/stubbedev/lys
- Spartakusovec/apogee: https://github.com/Spartakusovec/apogee
- 0xferrous/wispd: https://github.com/0xferrous/wispd
- snowarch/inir-cli: https://github.com/snowarch/inir-cli
