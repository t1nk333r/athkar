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
| `prayers` | `athkar://prayers` | `athkar.route.prayers` | أوقات الصلاة | the المواقيت tab |

## URLs

- The app declares a custom scheme, `athkar`, in `CFBundleURLTypes`. It has no universal links, because they need an
  associated domain, which is deferred until the publisher identity is in place (NATIVE_APP_PLAN.md §8.1).
- The route is the URL's host: `athkar://morning`. `athkar:///morning` and `athkar:morning` (the route as the only
  path component) read the same. The scheme and the route ignore case. A query or fragment is ignored. Any other
  form, or a name not in the table, is not a route, and the app stays where it was.
- A file URL is not a route. A backup or transfer file opened in the app goes to «استيراد من تطبيق الويب», as before.

## Quick actions

`UIApplicationShortcutItems` lists the four routes in the table's order, with the titles above (SF Symbols `sun.max`,
`moon`, `book`, `clock`). An action that launches the app is held until the app has started, then opened.
«أوقات الصلاة» opens the المواقيت tab. The route keeps the name `prayers` from when it opened «اليوم», the prayer log
the app no longer has, so a link or widget made then still opens.

## Reminders

A tapped adhkar reminder opens its deck. `adhkar.morning.<date>` opens the `morning` route, and
`adhkar.evening.<date>` opens the `evening` route. A tapped prayer reminder is not a route. It opens the المواقيت tab,
and it carries no action: the app no longer records prayers, so a prayer reminder fires as scheduled. A tapped
iftar, suhoor or Eid reminder opens «رمضان»: its tab from Sha'ban to Shawwal, otherwise its row in المزيد.

## Widget

Tapping the prayer widget, on the Lock Screen or the Home Screen, opens the `prayers` route, which opens the
المواقيت tab with the times the widget shows. The day widget opens `prayers` too, except its «أذكار الصباح» and
«أذكار المساء» rows, which open `morning` and `evening`. The adhkar ring opens the deck of the period it shows:
`morning` until the day's Asr adhan, `evening` from it.

## Opening a route

A deck's route opens in the الأذكار tab, and the `prayers` route opens the المواقيت tab. أخرى holds only what is read
and counted; أوقات الصلاة, القبلة, «التقويم» and «رمضان» have their tabs or are in المزيد. A route, and a
tapped prayer or Ramadan reminder, opens over whatever was on screen. Every tab closes its sheets (الإعدادات and everything opened from it, the reset and completion
sheets, and the sheets of the other tabs) so the opened place shows. Opening a route writes nothing.

## Opening the app

Opened without a route, الأذكار shows the period of the time of day, as the adhkar ring does: `morning` until the
day's Asr adhan and `evening` from it until midnight. A day without Asr turns at Maghrib, and one without either at
noon. Without a location the evening starts at 15:00. The morning finished before Asr does not open the evening, whose
time has not come.

Coming back from the background follows the same rule when the day or the period has changed since the app last
followed it, or when the deck on screen is complete. Otherwise the deck on screen stays, so a deck chosen by hand is
not taken away while it is being read. أخرى stays too, and so does the place a route opened in الأذكار. A route to
another tab, such as `prayers` from a widget or a tapped adhan notification, chooses no deck, so the one behind it
follows the rule. On iOS, choosing الأذكار in the tab bar from another tab follows it too when the day or the period has
changed, since Asr may come while the app is open on المواقيت. The PWA follows the same rule when its page is opened,
reloaded or shown again. The address it opens at with `#morning` or `#evening` follows it too, since `#morning` was the
installed app's start address; `#morning-deck` and `#evening-deck` name a deck whatever the time, for the manifest's
shortcuts and the reminders.

## First launch

On a fresh install with no user data, the أخرى list offers «استيراد من تطبيق الويب» once, below its sections. The
offer does not block anything and asks nothing. It goes for good when it is used, when it is closed, or at a launch
that finds user data. «حذف كل البيانات» undoes this, so the next launch offers it again.
