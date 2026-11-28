# Vratika · व्रतिका

Vratika is a Mac and iPhone app for named timers and daily habits. Build interval routines for workouts or focus sessions, follow a guided breathing timer, and see what you completed on a monthly calendar. The name comes from the Sanskrit *vrata*, a vow kept day by day.

![Vratika’s light dashboard with timer cards, daily habits, and a monthly activity calendar](docs/screenshots/dashboard-light.png)

## Timers, habits, and history

- **Interval timers** run through named steps with individual durations and a repeat count. A timer appears in the calendar when you finish a run.
- **Breathing timers** let you choose a session length and set separate inhale and humming exhale durations.
- **Daily habits** take one tap to mark complete and a second tap to undo. Touch and hold a card on iPhone or right-click on Mac to edit or delete it.
- **The activity calendar** uses each item’s color to show what you completed. Filter by a timer or habit, or click a date to review activity and log a missed habit.
- **Appearance** follows your device’s light or dark appearance. On Mac, use **Open App In** in the **Timer** menu to choose full screen, minimized, or windowed for the next launch.

## Screenshots

### Dark appearance

![Vratika’s dark dashboard with timer cards, habits, and color-coded calendar entries](docs/screenshots/dashboard-dark.png)

### Interval timer

![Isometric workout timer paused during a wall sit, with progress through four rounds](docs/screenshots/interval-timer.png)

### Breathing timer

![Humming breathing timer showing the inhale countdown and progress through the session](docs/screenshots/breathing-timer.png)

### Timer and habit editors

#### Create a timer

![New timer editor with interval and breathing options, steps, rounds, and a color picker](docs/screenshots/timer-editor.png)

#### Customize a habit

![Habit editor with a name field, icon choices, and a color picker](docs/screenshots/habit-editor.png)

## Build and run

Requires macOS 14 or iOS 17 or later. Open `Vratika.xcodeproj` in Xcode and select the **Vratika** scheme.

- **Mac**. Select **My Mac** and press **⌘R**.
- **iPhone**. Connect the phone, select it as the run destination, and select your development team under **Signing & Capabilities**. Use a bundle identifier your team can sign, then press **⌘R**.

To build for Mac from Terminal with Xcode Command Line Tools, run this from the repository root:

```sh
./scripts/build.sh
open dist/Vratika.app
```

The script builds and locally signs Vratika for your Mac’s architecture. Run the project checks with:

```sh
./scripts/check.sh
```

## Data and iCloud

Vratika saves timers, habits, and calendar history in SwiftData. Signed builds with the iCloud capability sync them through the private CloudKit database across devices using the same Apple Account. Local changes can be made offline and sync when iCloud is available. Sounds, launch mode, and active timer playback are device-local.

On first launch, Vratika imports readable timers, habits, and history from its earlier macOS preferences. It keeps the original preferences for recovery.

### CloudKit development and release

The checked-in Xcode project and the plain Terminal build use local storage. An official build uses an App ID with iCloud, its associated CloudKit container, and Push Notifications enabled.

For Xcode Cloud, set `VRATIKA_ICLOUD_CONTAINER_ID` in the release workflow's **Environment** section and mark it **Secret** to mask it in logs. Add a macOS **Archive** action for the **Vratika** scheme and select the App Store Connect distribution option. The post-clone script uses Xcode Cloud's team ID and generates the signing settings and entitlements in the checkout. Apple manages the signing credentials.

For local CloudKit development, set `VRATIKA_DEVELOPMENT_TEAM` and `VRATIKA_ICLOUD_CONTAINER_ID` in your shell and run `./ci_scripts/ci_post_clone.sh` before opening or reloading the project. The generated files live in the ignored `Resources/GeneratedSigning` directory. To return to a public-build configuration, remove that directory.

To initialize the development schema, run the signed Debug build once with `--initialize-cloudkit-schema` enabled under **Product → Scheme → Edit Scheme → Run → Arguments**. Look for confirmation in the debug console, then disable the argument. The initializer uses a temporary store.

Before submitting a CloudKit build, test that a change made on one Mac appears on a second Mac signed into the same Apple Account. Deploy the schema from development to production in [CloudKit Console](https://icloud.developer.apple.com/) and test the production build there as well.

The optional `./scripts/build.sh --app-store` packaging command also takes `VRATIKA_ICLOUD_CONTAINER_ID`. It requires a matching Mac App Store provisioning profile with production push notifications. Set `VRATIKA_STORE_BUILD_NUMBER` when uploading a later build.

## Fonts

Vratika bundles [Amita](https://fonts.google.com/specimen/Amita) for the wordmark and [Instrument Sans](https://fonts.google.com/specimen/Instrument+Sans) for the interface. Both are distributed under the SIL Open Font License. The license files are in [Resources/Fonts](Resources/Fonts).
