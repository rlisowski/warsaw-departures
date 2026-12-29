# Warsaw Departures

An Apple Watch app that shows upcoming bus and tram departures from one Warsaw
stop of your choice.

This is a non-commercial, open-source project. It is not affiliated with ZTM
Warszawa or the City of Warsaw.

## Data

- Departures and stop search: [Transitous](https://transitous.org), a volunteer
  service. See its [data sources](https://transitous.org/sources/).
- Timetables: ZTM Warszawa.
- © [OpenStreetMap](https://www.openstreetmap.org/copyright) contributors.

## Features

- Every upcoming bus and tram from one platform, or from the whole stop.
- Saved departures stay available offline and are labelled with their age.
- Watch face widget in rectangular, circular and inline sizes.

Times marked "live" are predictions. All other times come from the timetable. No
live times were seen for Warsaw while this was being developed in December 2026.

## Build it yourself

You need a Mac with Xcode 27, [XcodeGen](https://github.com/yonaskolb/XcodeGen),
and an Apple Watch with watchOS 26 or later.

1. Create `Signing.local.xcconfig` with your team: `DEVELOPMENT_TEAM = ABCDE12345`.
2. Change the bundle IDs in `project.yml`, and the App Group there and in
   `SharedStore.swift`, to your own.
3. Change the contact address in `TransitousClient.swift` to your own project.
4. Run `xcodegen generate`, open `WarsawDepartures.xcodeproj`, and run it on your
   watch.

A free Apple ID is enough, but the app stops opening after 7 days and must then
be installed again.

Run the tests with `swift test --package-path DeparturesCore`.

## Licence

[MIT](LICENSE)
