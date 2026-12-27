# 🍿 Binge Library

**Turn your streaming screenshots into a watchlist.** Binge Library is a native macOS app. Drop in screenshots from Netflix, Prime Video or Apple TV, and it finds every title in them and matches each one to [TMDB](https://www.themoviedb.org/). It shows where each title streams, recommends what to watch next, tells you when a new season or a subscription deal arrives, and lets AI agents on your Mac manage the library.

Built with SwiftUI and SwiftData for macOS 15 and later. The original web version (Node + React) is in this repository too.

### ⬇️ [Download Binge Library for Mac](https://github.com/LakshyaSingh/binge-library/releases/latest) · [Website](https://binge-library.vercel.app)
Free. Requires macOS 15 or later, on Apple silicon or Intel.

1. Open the `.dmg`. In the window that opens, drag **Binge Library** onto **Applications**.
2. Open it. macOS says it can't verify the app, because the app isn't notarized by Apple. Click **Done**.
3. Go to **System Settings ▸ Privacy & Security**, scroll down, click **Open Anyway** next to Binge Library, and confirm. You only do this once.
4. A short welcome walks you through the rest: it opens the page for a free [TMDB API key](https://www.themoviedb.org/settings/api), checks the key works before saving it, and offers alerts. [Gemini](https://aistudio.google.com/apikey) and [OMDb](https://www.omdbapi.com/apikey.aspx) keys are optional. You can change keys any time in **Settings ▸ Services**.

Your keys stay in your Mac's Keychain, and your library stays on your Mac.

**Updates:** Binge Library checks for new versions once a day and installs them when you quit, keeping your library and keys. Turn that off in **Settings ▸ General**, or check yourself with **Binge Library ▸ Check for Updates…**. Version 1.5.2 and earlier can't do this, so download the latest version once by hand.

## See it in motion

<a href="https://binge-library.vercel.app/#film"><img src="docs/screenshots/film.webp" width="100%" alt="A preview of the Binge Library film: a screenshot falls flat and its posters stand up, a chain of poster dominoes races through a red studio, thousands of posters fall to spell 1,020, and the last cards land as the app icon"></a>

**[▶ Watch the full film](https://binge-library.vercel.app/#film)** (48 seconds, with sound)

![Binge Library showing the Up Next poster grid, with a sidebar of lists and streaming services](docs/screenshots/library.png)

## Screenshots

<table>
  <tr>
    <td width="50%"><img src="docs/screenshots/install.png" alt="The install window, drawn as a small cinema, with Binge Library and the Applications folder on its lit screen"><br><b>Install.</b> Drag it onto Applications.</td>
    <td width="50%"><img src="docs/screenshots/welcome.png" alt="The first-run welcome in the same cinema, with the app icon's cards and a Get Started button on the screen"><br><b>Welcome.</b> Try it with a sample screenshot, then connect TMDB and turn on alerts.</td>
  </tr>
  <tr>
    <td width="50%"><img src="docs/screenshots/detail.png" alt="The Verity title page tinted from its poster, with Open in Prime Video, Up Next and Watched buttons, a facts strip and an In Your Library panel"><br><b>Title page.</b> Tinted from the poster, with “Open in Prime Video” going straight to the title.</td>
    <td width="50%"><img src="docs/screenshots/episodes.png" alt="An Episodes row of stills with titles, air dates and summaries, beside season progress and the next episode"><br><b>Episodes.</b> Every episode, opening at the next one to watch.</td>
  </tr>
  <tr>
    <td width="50%"><img src="docs/screenshots/cast.png" alt="Trailers and clips, a Cast row of portraits and a More Like This row on the Severance page"><br><b>Trailers, cast and More Like This.</b></td>
    <td width="50%"><img src="docs/screenshots/foryou.png" alt="For You opening with Continue Watching and Airing Next rows"><br><b>For You.</b> Continue Watching, Airing Next, and picks that say why.</td>
  </tr>
  <tr>
    <td colspan="2"><img src="docs/screenshots/updates.png" alt="Updates opening with a large Hide and See! card and an Open in Netflix button, a Coming Up row with countdowns, and filter chips"><br><b>Updates.</b> The latest news up top, what airs next, and every alert kept.</td>
  </tr>
  <tr>
    <td width="50%"><img src="docs/screenshots/review.png" alt="Year in Review naming the viewer The Story Lover, with about 1,020 hours watched as a large number beside other totals"><br><b>Year in Review.</b> Your year as a personality and a number.</td>
    <td width="50%"><img src="docs/screenshots/review-panels.png" alt="Year in Review panels for Arrow as the biggest binge, Drama as the top genre and Netflix as the top service"><br><b>Your biggest binge, top genre and top service.</b></td>
  </tr>
</table>

---

## Features

### Getting started
- **Install window.** The download opens into a window with the app and Applications side by side and one instruction.
- **First-run welcome.** Five short steps: what the app does, connecting TMDB (the key is checked with TMDB before it's saved), optional Gemini and OMDb keys, and alerts, then straight to your first screenshots. People who already have a key never see it.

### Capture
- **Screenshot recognition.** Drop, paste (⌘V) or drag screenshots onto the Dock icon. Every title in each image is found, including whole Netflix rows, along with the platform it was on.
- **Two recognition engines.** Google Gemini vision models, tried as a fallback chain with cooldowns for rate limits and outages, or Apple's on-device Vision OCR, which needs no key and works offline.
- **Review step.** Each match shows the top TMDB candidates, so a wrong guess takes one click to fix. You can also search TMDB and add any title directly.

### Library
- Up Next, Watching and Watched lists, plus per-platform views, a Movie/TV filter, sorting, search and 15 genre groups.
- **Where to watch** in your region, for Netflix, Prime Video, Apple TV, Hulu, HBO Max, Disney+, Peacock and Paramount+.
- **"Open in …" goes to the exact title page** on each service, not a search. Apple TV links open in the TV app.
- **Title pages** take their color from the poster and use the whole window: the title and buttons over a full-width backdrop, a facts strip (score, runtime, when it would end, certificate, budget, box office, and IMDb, Rotten Tomatoes and Metacritic with an optional [OMDb key](https://www.omdbapi.com/apikey.aspx)), an **In Your Library** panel, Where to Watch tiles, trailers, cast and **More Like This**.
- **Episode tracking.** An Episodes row shows every episode of a season with its still, air date and runtime, opens at the next one to watch, and marks everything up to an episode in one click. New shows without episode stills get the show's own backdrops and trailer frames until real ones arrive.
- **Season-by-season progress.** A partly watched show appears in both Watched and Up Next. A finished show comes back to Up Next when a new season arrives.
- Your own lists, imports from Letterboxd, IMDb and Trakt, multi-select for bulk changes, thumbs up/down, 1–5 star ratings, and full Undo/Redo.

### Personalization
- **For You.** Continue Watching and Airing Next rows, then recommendations drawn from your whole library, weighted by what you've watched and liked. Each pick says why it was chosen, and thumbs-down titles are excluded.
- **Year in Review.** A Wrapped-style look back: a viewer personality, hours watched as one big number, your biggest binge, top genre and service panels, a ranked Top 10, each month as a strip of posters, and a shareable image card.

### Alerts and Updates
- A daily check, which can run at login in the background, sends a notification when:
  - something on your list starts streaming with a subscription (instead of rent or buy only)
  - a show you follow announces a new season
  - a season premieres
- Every alert is also kept on the **Updates** page, so a dismissed notification is never lost. It opens with the latest update as a large artwork card, shows what airs next with a countdown, filters by kind, and opens each show on its service in one click.

### AI agents (MCP)
- A built-in [Model Context Protocol](https://modelcontextprotocol.io) server lets agents such as Claude search, add, update and get recommendations from your library.
  - It speaks Streamable HTTP on `127.0.0.1` only.
  - It needs a token stored in the Keychain.
  - It includes a stdio bridge command for agents that need one.
- Tools: `search_library`, `get_title`, `library_summary`, `search_tmdb`, `add_title`, `update_title`, `remove_title`, `get_recommendations`, `get_updates`.

---

## Connecting an AI agent
In **Settings ▸ AI Agents**, turn on "Let AI agents use your library", then click **Copy HTTP Setup** or **Copy Command Setup** and paste the result into your agent's MCP configuration.

## For developers
- **Build and install:** with Xcode 16+ and [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`), run `mac/install.sh`. To build with your own Apple developer account, change `DEVELOPMENT_TEAM` and the bundle ID in `mac/project.yml`.
- **Make a release DMG:** run `mac/make-dmg.sh`. It builds a universal, ad-hoc signed DMG into `dist/` and lays out the install window through Finder, so the first run asks to let Terminal control Finder. The background art is drawn by `mac/scripts/make-dmg-background.swift`, using the same cinema as the first-run welcome (`CinemaArt.swift`).
- **App updates:** installed copies update themselves with [Sparkle](https://sparkle-project.org). `make-dmg.sh` also writes `dist/appcast.xml`, a signed feed that must be attached to every GitHub release next to the DMG. If you publish your own fork, change `SUFeedURL` and `SUPublicEDKey` in `mac/project.yml`.
- **Web version:** the original Node + React app is in `server/` and `web/`. To run it: `cp .env.example .env`, add your keys, then `npm install && npm start`.

---

## Architecture

| Area | Technology |
|---|---|
| UI | SwiftUI, Observation (`@Observable`), WebKit (trailers) |
| Data | SwiftData with an app-specific store; the model is CloudKit-compatible |
| Concurrency | async/await, task groups, main-actor isolation |
| Recognition | Gemini vision API (model fallback chain); Apple Vision OCR |
| Metadata | TMDB API: search, details, seasons and episodes, watch providers, videos, recommendations; OMDb for critic scores |
| Agent server | Network.framework (`NWListener`), JSON-RPC 2.0 over Streamable HTTP |
| Updates | Sparkle, with a signed feed and signed downloads |
| System | Keychain, UserNotifications, ServiceManagement (login item) |

```
mac/
  BingeLibrary/
    Models/      Title, Platform, Genre
    Services/    AppModel, TMDB and Gemini clients, OCR, Recommender, LinkResolver,
                 AlertCenter, UpdatesStore, ImagePipeline, Keychain, SoftwareUpdater, MCP/
    Views/       Library, Add, Detail, For You, Updates, Year in Review, Onboarding, Settings
    Debug/       stall-test and scroll-benchmark harnesses
  BridgeTool/    stdio ⇄ HTTP bridge for MCP clients
  scripts/       app icon layers and the DMG background, drawn in code
  project.yml    XcodeGen project definition
server/, web/    original Node + React web version
```

### Engineering notes
- **Responsiveness.** Importing 50+ screenshots used to freeze the app. A built-in stall-test harness measured it. After moving image I/O off the main actor and limiting concurrency, the longest freeze went from **663 ms to 112 ms** and total frozen time from **4.8 s to 0.1 s**.
- **Scrolling.** Testing each feature on and off in a 300+ poster grid showed that hover tracking and logo rendering were the costs. Gating hover while scrolling and pre-rendering logos cut dropped frames from **6.8% to 2.5%**. A scroll benchmark that runs inside the app keeps title pages, Updates and Year in Review under 0.5%.
- **Data isolation.** The library uses its own store file. SwiftData's default store in a non-sandboxed app is shared with other apps, and another process once migrated it away. The titles were recovered from the raw SQLite pages.
- **Exact links.** TMDB only links to its own watch page. The app reads the outbound JustWatch links on that page, cleans them into each service's canonical title URL, and caches them.

---

## Credits
<a href="https://www.themoviedb.org"><img src="website/assets/tmdb.svg" height="12" alt="TMDB"></a>

This product uses TMDB and the TMDB APIs but is not endorsed, certified, or otherwise approved by TMDB. Streaming availability data is from JustWatch via TMDB. Screenshot recognition uses Google Gemini or Apple's Vision framework.

Netflix, Prime Video, Apple TV, Hulu, HBO Max, Disney+, Peacock and Paramount+ are trademarks of their owners. Binge Library isn't affiliated with or endorsed by any of them, and doesn't include their logos. If you'd like icons in your own copy, put PNG files named `Netflix`, `PrimeVideo`, `AppleTV`, `Hulu`, `HBOMax`, `DisneyPlus`, `Peacock` and `ParamountPlus` in `~/Library/Application Support/Binge Library/Logos`.

## License
The code is available under the [MIT License](LICENSE). Posters, stills, trademarks and other third-party material aren't covered; see [NOTICE](NOTICE.md).
