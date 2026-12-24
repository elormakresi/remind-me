# RemindMe

RemindMe is a lightweight personal reminders app: capture what someone asked you to remember, choose when to be nudged, and manage the list in one place. It includes a Swift Package for the reminder experience and a small SwiftUI iOS host app. I built it because my wife likes to ask me to remind her of random things. 

## Included

- A reminder list with upcoming and completed sections, plus create, edit, delete, complete, and one-hour snooze actions.
- Quick-add time choices for later today, tomorrow morning, and next week.
- Local JSON persistence and configurable follow-up notifications for active reminders.
- Notification permission is requested when the first reminder is saved; declined permission or scheduling errors are surfaced in the UI without discarding the reminder.
- A SwiftUI iOS host app with a custom app icon that opens the reminder list and shows local notifications while the app is foregrounded.
- Focused tests for reminder values, persistence, and notification scheduling outcomes.

## Run on your iPhone

1. Open `iOS/RemindMeApp.xcodeproj` in Xcode.
2. Select the **RemindMeApp** target, open **Signing & Capabilities**, turn on **Automatically manage signing**, and select your Apple development team. A free Personal Team is sufficient for installing on your own phone; App Store distribution is not configured.
3. To update an existing install without splitting its data, keep the target's **Bundle Identifier** identical to that installed app. Changing it (for example, to `com.yourname.remindme`) installs a separate app with a separate data container.
4. Connect and unlock your iPhone, trust the Mac if prompted, and enable Developer Mode on the iPhone if iOS asks.
5. Choose your iPhone as the run destination and press **Run** (or `Cmd+R`). On the first saved reminder, allow notifications when prompted.

Xcode may ask you to sign in with an Apple ID or choose a team. The project does not contain signing credentials. A device build requires a connected, trusted iPhone and a valid signing team; these were not available for verification here.

The Xcode project references the package in this repository using a local package dependency, so keep the project alongside the repository's `Package.swift`. The app creates a `ReminderStore` using the app's Documents directory for JSON persistence and installs a notification delegate so alerts can also appear while the app is open.

The iOS app target uses `com.example.remindme` in both Debug and Release. Installing a build with that same bundle identifier updates that app and keeps its Documents data. A separately installed copy with a different bundle identifier has a separate data container and cannot see the other copy's reminders.

## Build and test

```sh
swift test
swift build --triple arm64-apple-ios16.0
swift build --triple arm64-apple-ios16.0-simulator
xcodebuild -project iOS/RemindMeApp.xcodeproj -scheme RemindMeApp \
  -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build
xcodebuild -project iOS/RemindMeApp.xcodeproj -scheme RemindMeApp \
  -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO build
```

The Swift package itself can also be added to other iOS apps as a local dependency; its public entry point is `ReminderListView(store:)`.

## Notification timing and delivery

The app schedules calendar-based **local** notifications on the device, so no network connection is needed after scheduling. Each reminder can queue follow-ups every 5, 15, or 30 minutes, or every hour (15 minutes by default); marking it complete cancels the queued alerts. iOS allows at most 64 pending notifications for an app, so a reminder gets at most 63 follow-ups and may get fewer when other alerts use the queue. Once its queued alerts run out, edit the reminder and choose a future due time to start a fresh queue. These are notifications, not a guaranteed alarm. iOS must authorize notifications, and users can change that permission at any time.

The selected date and time are a requested delivery time, not an exact-time guarantee. iOS controls notification scheduling, presentation, and delivery and may delay or suppress an alert because of device state, Focus, notification settings, power management, or other system policy. Local notifications are not a substitute for an alarm or other safety-critical alert. iOS also limits the number of pending local notifications; keep active reminders manageable and check notification authorization in Settings if an alert does not appear.
