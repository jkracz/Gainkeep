# Gainkeep

Gainkeep is an iPhone app that puts your workouts from Apple Health into a calendar you choose. It works with any calendar already set up on your phone: iCloud, Google, or Outlook/Exchange.

- Workouts appear in your calendar automatically, shortly after they finish.
- You decide what each event says, using templates like `{emoji} {type} · {distance}`.
- If you delete a workout in Health, its event goes too. If you edit or delete an event yourself, Gainkeep leaves it alone.
- An activity log shows everything the app did, with Undo.

Gainkeep is in early development, and these features are being built now.

## No server, no account

Gainkeep has no server, no account and no analytics. Your workouts are read on your phone and written to your calendar on your phone. The only cloud storage it uses is your own iCloud, to remember which event belongs to which workout and to back up your settings.

The code is open source so that you can check this for yourself.

## Building

You need a Mac with Xcode 27 or later. The app runs on iOS 26 or later.

1. Clone the repository and open `apps/ios/Gainkeep.xcodeproj`.
2. Choose the **Gainkeep** scheme and an iPhone simulator, then press ⌘R to run.

To run on your own iPhone, select the Gainkeep target and, under **Signing & Capabilities**, choose your own team and change the bundle identifier and iCloud container to ones you own. HealthKit and iCloud need a paid Apple Developer account.

## Testing

The sync logic lives in **SyncCore**, a Swift package in `apps/ios/Packages/SyncCore` with no UI and no HealthKit, EventKit or CloudKit dependency. Its tests run on the Mac without a simulator:

```sh
cd apps/ios/Packages/SyncCore
swift test
```

In Xcode, ⌘U on the Gainkeep scheme runs both the SyncCore tests and the app's tests on the simulator.

## Project layout

- `apps/ios/Packages/SyncCore`: domain types, the sync engine, and protocols (ports) for every side effect. `SyncCoreTesting` holds in-memory fakes of each port for tests and previews.
- `apps/ios/Gainkeep`: the SwiftUI app and the adapters that implement SyncCore's ports with HealthKit, EventKit, SwiftData and iCloud.
- `apps/ios/GainkeepTests`: tests for the app target.
- `exercises`: one file per exercise, describing its movement, muscles and camera. The app doesn't show these yet.
- `studio`: turns those files into exercise videos. See [its README](studio/README.md).

User-facing strings live in String Catalogs (`Localizable.xcstrings` and `InfoPlist.xcstrings`), so translations can be added there.

## License

MIT. See [LICENSE](LICENSE).
