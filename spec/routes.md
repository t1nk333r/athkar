# Routes

Routes are the places the native app can be opened at from outside it. A URL, a home-screen quick action and a
tapped adhkar reminder all name a route in the one table below, and one router, `AppModel.open(_:)`, opens it
(`ios/Athkar/App/AppRoute.swift`). `AthkarPortableTests` reads this table and checks it against `AppRoute` and the
Info.plist entries in `ios/project.yml`.

| Route | URL | Quick action type | Quick action title | Opens |
| --- | --- | --- | --- | --- |
| `morning` | `athkar://morning` | `athkar.route.morning` | أذكار الصباح | the الصباح deck |
| `evening` | `athkar://evening` | `athkar.route.evening` | أذكار المساء | the المساء deck |
| `ruqyah` | `athkar://ruqyah` | `athkar.route.ruqyah` | رقية القرين | the رقية القرين deck in أخرى |
| `prayers` | `athkar://prayers` | `athkar.route.prayers` | سجّل الصلاة | «اليوم» in المزيد, where a prayer is recorded |

## URLs

- The app declares a custom scheme, `athkar`, in `CFBundleURLTypes`. It has no universal links, because they need an
  associated domain, which is deferred until the publisher identity is in place (NATIVE_APP_PLAN.md §8.1).
- The route is the URL's host: `athkar://morning`. `athkar:///morning` and `athkar:morning` (the route as the only
  path component) read the same. The scheme and the route ignore case. A query or fragment is ignored. Any other
  form, or a name not in the table, is not a route, and the app stays where it was.
- A file URL is not a route. A backup or transfer file opened in the app goes to «استيراد من تطبيق الويب», as before.

## Quick actions

`UIApplicationShortcutItems` lists the four routes in the table's order, with the titles above (SF Symbols `sun.max`,
`moon`, `book`, `checkmark.circle`). An action that launches the app is held until the app has started, then opened.
«سجّل الصلاة» opens «اليوم». It records nothing by itself.

## Reminders

A tapped adhkar reminder opens its deck. `adhkar.morning.<date>` opens the `morning` route, and
`adhkar.evening.<date>` opens the `evening` route. A tapped prayer reminder is not a route. It opens the المواقيت tab,
and its «سجّل الصلاة» action still records the prayer without opening the app (NATIVE_APP_PLAN.md §7.5). A tapped
iftar, suhoor or Eid reminder opens «رمضان»: its tab from Sha'ban to Shawwal, otherwise its row in المزيد.

## Widget

Tapping the lock-screen widget opens the `prayers` route. That route opens «اليوم», where the prayer the widget shows
is recorded.

## Opening a route

A deck's route opens in the الأذكار tab, and the `prayers` route opens «اليوم» in المزيد. أخرى holds only what is read
and counted; أوقات الصلاة, القبلة, «اليوم», «التقويم» and «رمضان» have their tabs or are in المزيد. A route, and a
tapped prayer or Ramadan reminder, opens over whatever was on screen. Every tab closes its sheets (الإعدادات and everything opened from it, the reset and completion
sheets, and the sheets of the other tabs) so the opened place shows. Opening a route writes nothing.

## First launch

On a fresh install with no user data, the أخرى list offers «استيراد من تطبيق الويب» once, below its sections. The
offer does not block anything and asks nothing. It goes for good when it is used, when it is closed, or at a launch
that finds user data. «حذف كل البيانات» undoes this, so the next launch offers it again.
