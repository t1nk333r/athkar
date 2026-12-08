# App Store Connect answers

What to enter in App Store Connect for the first submission (`plans/app-store-release.md`, slice 5), field by field.
The copy itself is in `ar/`. Fields marked *owner* hold the owner's own details, which stay out of this repository.

## App Information

| Field | Answer |
| --- | --- |
| Name | `ar/name.txt` |
| Subtitle | `ar/subtitle.txt` |
| Primary language | Arabic |
| Category | Primary: Lifestyle. Secondary: Reference |
| Content rights | Yes, it contains third-party content, and we have the rights to use it: the Quran text and the KFGQPC font under the King Fahd Complex licence (`fonts/README.md`), the adhkar from the sources in `content/REVIEW.md`, and the adhan recording (`audio/README.md`) |
| Age rating | "None" or "No" to every question, giving 4+ |
| Digital Services Act (EU) | *owner*: trader or non-trader. A trader's address, phone and email appear on the EU product page |

## Pricing and Availability

| Field | Answer |
| --- | --- |
| Price | Free. The KFGQPC font licence forbids selling the app (`fonts/README.md`) |
| Availability | *owner*. Every country, or every country but the EU's if the app is not to declare trader status |

## App Privacy

| Field | Answer |
| --- | --- |
| Privacy Policy URL | https://t1nk333r.github.io/athkar/privacy.html |
| Data collection | No, we do not collect data from this app |

`ios/Athkar/PrivacyInfo.xcprivacy` says the same: no tracking and no collected data types.

## Version page

| Field | Answer |
| --- | --- |
| Screenshots | The `store-screenshots` artifact of the IPA workflow's `store_screenshots` run: `iphone-17-pro-max/` in the 6.9-inch slot, and `iphone-17/` in the 6.3-inch slot if App Store Connect shows it. In the order of their file names, light first |
| Promotional text | `ar/promotional_text.txt` |
| Description | `ar/description.txt` |
| Keywords | `ar/keywords.txt` |
| Support URL | https://t1nk333r.github.io/athkar/support.html |
| Marketing URL | https://t1nk333r.github.io/athkar/ |
| Version | The build's `CFBundleShortVersionString` |
| Copyright | *owner*: `2026 <seller name>` |
| Build | The TestFlight build that passed the slice 4 checks |
| What's New | Not asked on the first version. `ar/whats_new.txt` for later ones |
| Version release | Manually release this version |

## App Review Information

| Field | Answer |
| --- | --- |
| Sign-in required | No |
| Contact | *owner*: name, phone and email |
| Notes | Below, pasted as it is |

```
بكرة وأصيلا is an Arabic app for the daily morning and evening adhkar (remembrances), prayer times, the qibla and ruqyah.

- No account or sign-in. It works offline, and nothing leaves the device: no analytics, no ads, no data collected.
- Location is optional. On the المواقيت tab, «تحديد الموقع» asks for location once; «إدخال يدوي» takes a place without it.
- Reminders are local notifications, asked for only when a reminder is turned on.
- On the الأذكار tab, tap the card to count each dhikr; the deck moves on when its count is reached.
- The adhan sound is optional: «صوت الأذان» in «تنبيهات الصلاة». With «الأذان كاملًا» chosen, opening a prayer
  reminder plays the whole adhan (about two minutes), with «إيقاف» on screen; the audio background mode keeps it
  playing at the Home Screen, in another app or when the phone locks. Nothing else plays in the background. The
  attached screen recording, from an iPhone, shows it playing at the Home Screen and in Settings.
```

## Export compliance

Answered by the build: `ITSAppUsesNonExemptEncryption` is `false` (`ios/project.yml`), so App Store Connect asks
nothing.
