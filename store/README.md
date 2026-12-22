# App Store listing

The App Store copy, kept here so it is reviewed like code (`plans/app-store-release.md`, slice 2). One folder per
locale; 1.0 lists Arabic only. Each file is pasted into App Store Connect as it is, without the final newline.

| File | Field | Limit |
| --- | --- | --- |
| `name.txt` | Name | 30 characters, unique on the store (decision D2). The store searches it with the subtitle and keywords, so the three don't repeat a word |
| `subtitle.txt` | Subtitle | 30 characters |
| `promotional_text.txt` | Promotional text, changeable without a review | 170 characters |
| `keywords.txt` | Keywords, comma-separated, no spaces after commas | 100 characters |
| `description.txt` | Description | 4,000 characters |
| `whats_new.txt` | What's New in this version | 4,000 characters |

`listing.md` holds the other answers App Store Connect asks for: category, age rating, privacy, URLs and the notes for
App Review.

The copy names only what the app does on `main`. Update it in the same change that adds or removes a feature it
mentions. The privacy label is «Data Not Collected», as `privacy.html` explains.

`.github/workflows/ios-store-submit.yml` writes `whats_new.txt` into the version it submits for review, so update
the file before that run (`docs/agents/ios-linux.md`, "GitHub workflow"). The app bundles `ar/whats_new.txt` too and
lists it in «ما الجديد» once after the update (`WhatsNewView.swift`): one note per line, each starting with «• ». Update
it with the version bump, so the build carries its own version's notes.

The screenshots come from `StoreScreenshotUITests`, run by the `store_screenshots` input of
`.github/workflows/ios-ipa.yml`, which uploads them as the `store-screenshots` artifact: the 6.3-inch set App Store
Connect requires and the optional 6.9-inch set, as JPEG without an alpha channel. Take them again after the restyle
and the tab bar (`plans/reference-app-adoption.md`, slices B and C) and before each submission.
