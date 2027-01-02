# Widget vote: final results

Handoff written on 2026-12-22, when the vote closed. Status: CLOSED. The ballot server is retired, and the page was
removed the same day.

`widgets-vote.html` showed 30 widget designs in five groups. Visitors marked the ones they liked (👍) or didn't (👎)
and sent one ballot. Only addresses in the GCC could vote. Voters never saw the counts.

## The numbers

- **4 voters** sent ballots, all on 2026-12-15 between 15:05 and 15:52 UTC, within an hour of the page going up
  (`5352a4a`). Nobody voted after that day.
- **84 likes and no dislikes.** A design a voter left unmarked is not a dislike; it only wasn't picked.
- **Two voters liked all 30 designs.** Their ballots rank nothing, so every design starts at 2.
- **The useful signal comes from the other two:**
  - One voter liked only **#27 «رمضان بعد…»**.
  - One voter liked 23 designs and left out 7. The 7 are the designs at 2 likes below.

Four ballots are too few to decide anything on their own. Read the table as "what one or two people cared about",
not as a ranking of the whole audience.

## Every design, by likes

IDs are the order in `widgets-vote.html` (`designs`, numbered from 1; its last version is `d554e3c`). "When voted" is
the status the page showed.

| Likes | # | Design | Where | Group | When voted |
| --- | --- | --- | --- | --- | --- |
| **4** | 27 | رمضان بعد… | Home Screen, small | رمضان | planned for Ramadan |
| 3 | 1 | الصلاة | Home Screen, small | الصلاة | next update |
| 3 | 2 | اليوم | Home Screen, medium | الصلاة | next update |
| 3 | 4 | الصلاة القادمة | Lock Screen, rectangular | الصلاة | shipped |
| 3 | 6 | سطر الصلاة | Lock Screen, inline | الصلاة | shipped |
| 3 | 7 | شريط اليوم | Lock Screen, rectangular | الصلاة | idea |
| 3 | 8 | عدّاد الصلاة | Live Activity | الصلاة | idea |
| 3 | 10 | الصباح والمساء | Home Screen, small | الأذكار | idea |
| 3 | 11 | أذكار اليوم | Lock Screen, rectangular | الأذكار | idea |
| 3 | 13 | المسبحة (interactive) | Home Screen, small | الأذكار | idea, waiting on the owner |
| 3 | 15 | يوم الجمعة | Home Screen, small | الأذكار | idea |
| 3 | 16 | رقية القرين | Home Screen, small | الأذكار | idea |
| 3 | 17 | التاريخ الهجري | Home Screen, small | التقويم والليل | idea |
| 3 | 19 | المناسبات | Home Screen, medium | التقويم والليل | idea |
| 3 | 20 | الثلث الأخير | Home Screen, small | التقويم والليل | idea |
| 3 | 21 | اتجاه القبلة | Home Screen, small | التقويم والليل | idea |
| 3 | 22 | رمضان: الإفطار | Home Screen, small | رمضان | planned for Ramadan |
| 3 | 23 | رمضان: الشهر | Home Screen, medium | رمضان | planned for Ramadan |
| 3 | 24 | السحور ليلًا | StandBy | رمضان | planned for Ramadan |
| 3 | 25 | حلقة الإفطار | Lock Screen, circular and rectangular | رمضان | planned for Ramadan |
| 3 | 26 | عدّاد الإفطار | Live Activity | رمضان | planned, waiting on the owner |
| 3 | 28 | أيام القضاء | Home Screen, small | رمضان | planned for Ramadan |
| 3 | 30 | زر رمضان | Control Center or Action button | أزرار التحكم | planned for Ramadan |
| 2 | 3 | المواقيت | Home Screen, large | الصلاة | idea |
| 2 | 5 | حلقة الصلاة | Lock Screen, circular | الصلاة | shipped |
| 2 | 9 | حلقة الأذكار | Lock Screen, circular | الأذكار | next update |
| 2 | 12 | الذكر التالي | Home Screen, medium | الأذكار | idea |
| 2 | 14 | أذكار النوم | Home Screen, small | الأذكار | idea |
| 2 | 18 | سطر التاريخ الهجري | Lock Screen, inline | التقويم والليل | idea |
| 2 | 29 | أزرار الأقسام | Control Center, four buttons | أزرار التحكم | idea |

## The owner's picks

On 2026-12-22, after the vote closed, the owner picked nine designs to build. The picks decide the widget work; the
vote above is background.

| # | Design | Where | State on 2026-12-22 |
| --- | --- | --- | --- |
| 27 | رمضان بعد… | Home Screen, small | In `plans/ramadan-widgets.md` |
| 26 | عدّاد الإفطار | Live Activity | In `plans/ramadan-widgets.md`, waiting on RD3 |
| 2 | اليوم | Home Screen, medium | Shipped in 1.21 |
| 3 | المواقيت | Home Screen, large | New |
| 8 | عدّاد الصلاة | Live Activity | Built on 2027-01-01 (`PrayerActivityItem`), not released yet |
| 12 | الذكر التالي, with duas, ayat and hadith | Home Screen, medium | New, needs content |
| 15 | يوم الجمعة | Home Screen, small | New |
| 17 | التاريخ الهجري | Home Screen, small | New |
| 18 | سطر التاريخ الهجري | Lock Screen, inline | New |

- **#12 shows more than the next dhikr.** Besides the first dhikr not yet read in the current wird, it shows duas, ayat
  and sayings of the Prophet ﷺ. Each text has to come from a content pack with its source, as the adhkar, salawat and
  sleep packs do, and each hadith needs its grading in `reference/`. Texts that aren't in a pack yet need a new or
  extended pack and a named reviewer (#8). This is the religious text that RD4 keeps out of the Ramadan pack; #12 is a
  widget of its own, outside that pack.
- **#12's ayat include the last two of al-Baqarah** (2:285–286), the owner's choice on 2026-12-22. They come from the
  sleep pack's card `sleep-02` with its hadith (`bukhari:5009`),
  «مَنْ قَرَأَ بِالْآيَتَيْنِ مِنْ آخِرِ سُورَةِ الْبَقَرَةِ فِي لَيْلَةٍ كَفَتَاهُ»,
  so the widget adds no new text. `content-validate` checks the ayat against both Quran references, but the sleep
  pack's row R15 in `content/REVIEW.md` still waits for a named reviewer. They stay in «أذكار النوم» too; the morning
  and evening adhkar don't change.
- **#26 answers RD3's first question:** the إفطار Live Activity ships, if R3's device spike shows it works. Its lead
  time and the iftar-only scope are still open.
- **#8 and #26 are both Live Activities**, so they can share the groundwork. The vote page said both need iOS 26.
- **#27 has a deadline.** It is the Sha'ban countdown («رمضان بعد ١٢ يومًا» in `plans/ramadan-widgets.md`), and
  Sha'ban 1448 begins Sat 2027-01-09. The plan releases the pack 2027-02-01 → 02-04, which leaves #27 under a week of
  Sha'ban. To cover Sha'ban, #27 needs a release of its own before 2027-01-09. It turns into the iftar widget (#22) on
  1 Ramadan, as the vote page described it.
- **#2 has shipped** as «اليوم» in 1.21, with the small prayer widget (#1) and the adhkar ring (#9).
- **Not picked:** the interactive tasbih (#13), the rest of the Ramadan pack (#23, #24, #25, #28, #30) and the other
  ideas. The picks don't say whether `plans/ramadan-widgets.md` drops those Ramadan designs or keeps them.

## What the vote showed

- **«رمضان بعد…» (#27) was the one clear pick**, liked by all four voters.
- **The rest of the Ramadan pack got 3 of 4**, including both pieces that were waiting on the owner: the إفطار Live
  Activity (#26) and the Ramadan control (#30).
- **The two designs waiting on a decision both got 3 of 4:** the interactive tasbih (#13) and the إفطار Live Activity
  (#26). The vote neither settled them nor argued against them.
- **The seven at 2 likes were left out by the one voter who chose.** Two had shipped by then or have since: حلقة الصلاة
  (#5) before the vote, and حلقة الأذكار (#9) in 1.21. The owner picked three of the other five (#3, #12 and #18), so
  one voter's choice didn't decide what gets built.

## Left to do

1. **Owner decisions:**
   - Whether #27 gets a release of its own before 2027-01-09.
   - Whether the Ramadan pack keeps the designs not picked (#23, #24, #25, #28, #30).
   - #26's lead time (RD3).
   - The other texts and the reviewer for #12's duas, ayat and hadith, beyond al-Baqarah 285–286.
2. **A plan for the new widgets** (#3, #8, #12, #15, #17, #18). They are outside `plans/ramadan-widgets.md`.

The ballot server and its address `votes.edge.aloqaili.xyz` were removed on 2026-12-22. The same day, `f58fa18`
deleted `widgets-vote.html` from `main`, so the page no longer loads.

The single ballots and the totals are kept privately by the owner, outside this repository. They hold no addresses or
names, only a random id per browser.
