# Vratika · व्रतिका

Vratika is a macOS app for named timers and daily habits. Build interval routines for workouts or focus sessions, follow a guided breathing timer, and see what you completed on a monthly calendar. The name comes from the Sanskrit *vrata*, a vow kept day by day.

![Vratika’s light dashboard with timer cards, daily habits, and a monthly activity calendar](docs/screenshots/dashboard-light.png)

## Timers, habits, and history

- **Interval timers** run through named steps with individual durations and a repeat count. A timer appears in the calendar when you finish a run.
- **Breathing timers** let you choose a session length and set separate inhale and humming exhale durations.
- **Daily habits** take one click to mark complete and a second click to undo. Right-click a card to edit or delete it.
- **The activity calendar** uses each item’s color to show what you completed. Filter by a timer or habit, or click a date to review activity and log a missed habit.
- **Appearance and launch** follow your Mac’s light or dark appearance. In the **Timer** menu, use **Open App In** to choose full screen, minimized, or windowed for the next launch.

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

Requires macOS 14 or later. To run in Xcode, open `Vratika.xcodeproj`, select the **Vratika** scheme and **My Mac**, then press **⌘R**.

To build from Terminal with Xcode Command Line Tools, run this from the repository root:

```sh
./scripts/build.sh
open dist/Vratika.app
```

The script builds and locally signs Vratika for your Mac’s architecture. Run the project checks with:

```sh
./scripts/check.sh
```

## Local data

Vratika saves timers, habits, activity history, and settings in macOS preferences at `~/Library/Preferences/local.namedtimers.app.plist`. The data stays on your Mac. Moving the app to the Trash in Finder leaves these preferences in place. Reinstalling under the same macOS account with the same bundle ID picks them up, including data from earlier builds named Named Timers or Ritual.

## Fonts

Vratika bundles [Amita](https://fonts.google.com/specimen/Amita) for the wordmark and [Instrument Sans](https://fonts.google.com/specimen/Instrument+Sans) for the interface. Both are distributed under the SIL Open Font License. The license files are in [Resources/Fonts](Resources/Fonts).
