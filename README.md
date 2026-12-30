# Warsaw Departures

An Apple Watch app that shows upcoming bus and tram departures from one Warsaw
stop of your choice.

<table>
  <tr>
    <td align="center"><img src="docs/screenshots/departures.png" width="180" alt="Departures from Pl. Zawiszy 03: night buses N43 in 4 minutes, N38 in 6 and N32 in 7"><br>Departures</td>
    <td align="center"><img src="docs/screenshots/search.png" width="180" alt="The Nearby stops button, and a search for Zawiszy that finds the stop Pl. Zawiszy in Warszawa"><br>Find a stop</td>
    <td align="center"><img src="docs/screenshots/platforms.png" width="180" alt="Platforms of Pl. Zawiszy with the lines and destinations served by each"><br>Choose a platform</td>
    <td align="center"><img src="docs/screenshots/widget.png" width="180" alt="The rectangular widget with three departures and the circular widget with one"><br>Widget preview</td>
  </tr>
  <tr>
    <td align="center"><img src="docs/screenshots/nearby.png" width="180" alt="Nearby stops with their distances: Pl. Zawiszy 10 m, Pl. Starynkiewicza 240 m, Ochota - Ratusz 360 m. A map button is at the top right"><br>Nearby stops</td>
    <td align="center"><img src="docs/screenshots/map-stops.png" width="180" alt="A map with the user's position as a blue dot and red pins for the nearby stops"><br>Stops on the map</td>
    <td align="center"><img src="docs/screenshots/map.png" width="180" alt="A map of Pl. Zawiszy with its numbered platforms on both sides of the street"><br>Platforms on the map</td>
    <td align="center"><img src="docs/screenshots/map-card.png" width="180" alt="Platform 03, bus: 517 to Pl. Trzech Krzyży, 504 to Dw. Centralny, 175 to Pl. Piłsudskiego, and a Choose button"><br>Choose on the map</td>
  </tr>
</table>

The widget preview uses sample data, and the position on the map is simulated.

This is a non-commercial, open-source project. It is not affiliated with ZTM
Warszawa or the City of Warsaw.

## Data

- Departures and stop search: [Transitous](https://transitous.org), a volunteer
  service. See its [data sources](https://transitous.org/sources/).
- Timetables: ZTM Warszawa.
- © [OpenStreetMap](https://www.openstreetmap.org/copyright) contributors.

## Features

- Every upcoming bus and tram from one platform, or from the whole stop.
- Find a stop by name, or from the stops nearest to you.
- See nearby stops and their platforms on a map, and choose the right side of the
  street.
- Saved departures stay available offline and are labelled with their age.
- Watch face widget in rectangular, circular and inline sizes.

Times marked "live" are predictions. All other times come from the timetable. No
live times were seen for Warsaw while this was being developed in December 2026.

## Privacy

Your chosen stop is saved only on the watch and sent to Transitous to load its
departures. "Nearby stops" uses your location once each time you tap it, and its
map uses it while the map is open. Only a rounded area is sent to Transitous, and
the location isn't saved. Apple receives the area you view, to draw the map.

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
