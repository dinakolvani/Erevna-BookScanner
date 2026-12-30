# Everna

A native iPhone prototype that helps readers decide whether a book fits their taste before buying it. Built with SwiftUI, targeting iOS 17 and later. No third-party dependencies or API keys required.

## Run

1. Open `Everna.xcodeproj` in Xcode with Swift 6.4 or newer.
2. Select the **Everna** scheme and an iPhone simulator, or select a physical iPhone and configure your signing team under Signing & Capabilities. Change the bundle identifier if needed.
3. Build and run. Complete the local profile and genre quiz, then search for a book title or ISBN.

Camera scanning requires a compatible physical iPhone and camera permission. Unsupported devices and simulators offer manual lookup. The scanner reads the ISBN barcode, not a photograph of the cover.

## Included

- An eight-step taste quiz: reader name, favorite genres, four story-driven choices, genres to avoid, and a reading-style reveal. After completing the quiz, readers can revisit it from My taste in their profile. Retaking the quiz preloads saved answers; canceling leaves the profile unchanged.
- Live title/ISBN lookup and book covers from [Open Library](https://openlibrary.org/dev/docs/api/search).
- ISBN barcode scanning using VisionKit, with permission and unavailable-camera states.
- Explainable taste matches based on genre overlap and ratings of similar books. Missing evidence produces an unknown result, not a fabricated match.
- Saved books, star ratings, editable preferences, and a local profile that persists across launches.
- Goodreads-style CSV import with quoted/multiline-field support and duplicate import updates. Imported books need manual genre tags before influencing recommendations. Unrated books are skipped.
- Manual rating entry for books read on Fable or elsewhere.
- Local profile deletion and explicit privacy information.

## Recommendation model

This is a deterministic genre heuristic, not a trained recommendation model or probability of enjoyment. It starts at 50, adds up to 32 points for favorite genres, subtracts up to 42 for avoided genres, adds up to 12 points for quiz-supported genres (at least two story choices must support a genre, and avoided genres receive no boost), then adjusts up to 16 points in either direction from the mean rating of other books sharing at least one genre. Scores are capped at 5–95. The candidate book’s own rating is excluded. Unknown catalog genres and genres without preference evidence produce no score.

Open Library subjects are mapped conservatively into ten genres. Metadata can be incomplete or inaccurate. Books that mix favorite and avoided genres show both reasons and cautions. This version does not infer pacing, themes, content warnings, price/value, or prose quality.

## Accounts and integrations still to build

This is a functional local prototype, not an App Store release. The reader profile is **not an authenticated account**. Production work includes choosing a backend, Sign in with Apple/account recovery, secure storage and sync, service monitoring, accessibility/device testing, app icons, and release assets.

Goodreads is an import workflow, not an OAuth connection: [Goodreads stopped issuing new public API keys](https://www.goodreads.com/group/show/8095-goodreads-developers). Export your library at `https://www.goodreads.com/review/import` and import the CSV. Expected columns are `Title`, `Author`, and `My Rating` (or `Rating`). Ratings must be integers from 1–5. Files are limited to 10 MB. Reimporting a title/author pair updates its rating.

No supported Fable direct integration has been implemented or assumed. The app clearly offers manual ratings. A production connection requires a supported, authorized provider integration.

Local data is stored in UserDefaults. Name, quiz answers, ratings, and saved lists are not sent to Open Library. Search terms and ISBNs are sent to its search endpoint, and displaying covers contacts its image servers. No analytics, passwords, or third-party credentials are collected.

## Verification

```sh
swift test
xcodebuild -project Everna.xcodeproj -scheme Everna \
  -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath /tmp/everna-derived CODE_SIGNING_ALLOWED=NO build
```

Unit tests cover favorite/avoided genres, missing evidence, influence of reading history, excluding self-ratings, conservative subject mapping, CSV edge cases, profile serialization, migration from older profiles, and quiz evidence thresholds and exclusions. Camera behavior needs verification on a physical iPhone. Live search needs internet access.

Suggested manual checks: complete onboarding; search a known title and ISBN; try an unmatched title; disable networking and retry; save/rate a book and relaunch; retake the quiz; import and reimport a CSV; tag an imported book; deny camera permission; scan an ISBN; delete the local profile.
