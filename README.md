# TropicaGuide

**Collaborative Travel Planner built with Flutter & Firebase**

TropicaGuide turns group trip planning into one live, synchronized workspace. Instead of splitting plans across spreadsheets and group chats, travelers collaborate on dated itineraries, activity discovery, preparation checklists, and shared packing lists in real time.

## Developer
- **Author:** Howard Fletcher
- **Track:** Undergraduate Track
- **Repository:** `https://github.com/Howflet/tropicaguide`
- **Firebase Project:** `tropicaguide-mad26`
- **Presentation deck:** [`docs/TropicaGuide_Presentation.pptx`](docs/TropicaGuide_Presentation.pptx)
- **Tested APK:** available from the repository's [Releases](https://github.com/Howflet/tropicaguide/releases) page (see the release notes for the tested Android environment)

## Environment & Tooling
- **Flutter SDK:** `3.47.2` (stable)
- **Dart SDK:** `3.13.2`
- **Target Platforms:** Android, iOS, Web, macOS

## Product Walkthrough
1. **Sign in** with email/password, register a new traveler, use Google sign-in, or reset a password. Invalid email, weak password, and wrong credentials all surface an explicit error banner.
2. **Home Trips** lists your trips, pending invitations (accept/decline), the global activity explorer, and your private profile tab.
3. **Trip Workspace** has five tabs:
   - **Itinerary** - day selector, drag-and-drop ordering, overlap alert banner, photo upload progress.
   - **Search** - filter activities by location, category, and budget; explicit live, stale-cache, unavailable, and empty states; add a result straight to the itinerary.
   - **Checklist** - assigned preparation tasks with Reset All and Restore Prior State.
   - **Packing** - shared per-item list with duplicate prevention and simultaneous check-off resolution.
   - **Members** - invite collaborators and manage owner/editor/viewer roles.
4. **Profile** holds private preferences, saved destinations, and the Firebase console for Remote Config flags, the Analytics funnel, and the Crashlytics test crash.

## Demo Accounts
| Account | Email | Password | Seeded role on Miami Spring Break |
| :--- | :--- | :--- | :--- |
| Owner | `howard@tropicaguide.app` | `Tropica2026!` | owner |
| Editor | `maya@tropicaguide.app` | `IslandTrip99!` | editor |
| Viewer | `alex@tropicaguide.app` | `TropicalView88!` | viewer |

## Architecture & Data Model
TropicaGuide normalizes trip data across dedicated Firestore collections linked by `tripId` so concurrent edits by group members remain isolated and conflict-safe:

| Collection | Purpose | Key Fields |
| :--- | :--- | :--- |
| `users` | Account profile & private preferences | `uid`, `email`, `displayName`, `preferences`, `savedDestinations`, `maxDailyBudget`, `travelPace` |
| `trips` | Group trip metadata & role permissions | `tripId`, `title`, `destination`, `startDate`, `endDate`, `ownerId`, `memberIds`, `memberRoles` |
| `itineraryItems` | Dated itinerary timeline items | `itemId`, `tripId`, `date`, `title`, `location`, `startTime`, `endTime`, `order` |
| `activities` | Filtered & cached activity catalog | `activityId`, `name`, `category`, `budget`, `location`, `source` |
| `checklists` | Shared trip preparation checklists | `checklistId`, `tripId`, `items[{ label, done, assignee }]` |
| `packingLists` | Shared group packing lists | `packingListId`, `tripId`, `items[{ label, packed, packedBy }]` |

**Layers:** Flutter screens -> services (Auth, Itinerary, Activity Search, Collaboration, Recommendation, Observability, Cloud Messaging) -> Firebase (Auth, Firestore, Storage, FCM, Functions, Remote Config, Analytics, Crashlytics).

## Security Rules & Access Control
- **Firestore (`firestore.rules`):** Enforces authenticated access, owner-only edits for `users/{uid}`, and trip-member/role checks (`owner`, `editor`, `viewer`) across `trips`, `itineraryItems`, `checklists`, and `packingLists`.
- **Storage (`storage.rules`):** Restricts trip media uploads to authenticated members with image content-type and file-size bounds.
- The rules and composite indexes are deployed to `tropicaguide-mad26`.

## Concurrency (TRO-U1)
Every packing item is its own document with a `version`. A write carries the expected version:
- Independent items never conflict.
- The first same-item write commits and increments the version.
- A second same-state write is an idempotent no-op (no duplicate item, no accidental uncheck) and is recorded in the conflict log.
- Opposing writes preserve the committed winner and refresh the stale client.
- The app exposes a **Test Simultaneous Check-Off** button, and the same behavior is covered by an automated test.

## Recommendation Logic (TRO-U2)
Inputs: group budget, trip dates, member preferences, destination, current itinerary. Outputs: three ranked adjustments (add/move/remove/packing) with reasons and feasibility flags. The non-AI baseline is a rating-ranked shortlist under the per-item budget cap. Metrics: **Preference Coverage** and **Feasibility**. Three fixed scenarios are reproducible in the app: tight budget, packed schedule, conflicting preferences. Missing inputs fall back to a clearly labeled generic shortlist.

## Testing
18 automated test suites cover normal, invalid, boundary, and failure paths:

```bash
flutter pub get
flutter analyze   # 0 issues
flutter test      # 18 suites passing
```

Coverage includes invalid credentials, owner-only profile rules, overlap math, reorder persistence, viewer denials, non-image uploads, `$0` budget boundaries, stale/unavailable/empty data, checklist reset/restore, duplicate packing items, simultaneous check-offs, all three recommendation scenarios, fallback mode, FCM deduplication and deep links, Remote Config toggles, Analytics funnel increments, and Crashlytics capture.

## Presentation Video Outline (20-25 minutes)
1. **Opening (1-2 min):** team, project, users, problem, commitments, ownership.
2. **Requirements & design (3-5 min):** wireframe vs final screens, navigation flow, architecture, data model.
3. **Working app (7-10 min):** auth, itinerary, search states, roles, packing concurrency.
4. **Recommendation logic (3-5 min):** contract, baseline, three scenarios, metrics, failure case, privacy, fallback.
5. **Code & testing (4-5 min):** data flow, trust boundaries, normal/boundary/failure evidence, unverified items.
6. **Individual evidence & reflection (2-3 min):** owned work, lifecycle question, limitations, next steps.

Required topic questions answered in the deck: **TRO-U1** (simultaneous edits) and **TRO-U2** (recommendation vs baseline). Speaker notes for every slide are embedded in the `.pptx`.

## Known Limitations
- The recommendation evaluation is a small fixed set with rule-defined feasibility labels, not a user study.
- Concurrency is modeled with expected versions in-process; packet-level reordering across two physical devices is not simulated.
- App Check (the optional stretch service) is not enabled.
- Cloud Functions and Firebase Storage require the Firebase Blaze plan. The functions in `functions/` and the real `putData` upload path are implemented and ready to deploy once billing is enabled; the local emulator works on the free plan.
- Authentication and the observability console run against Firebase in the release build. Itinerary, activity search and collaboration keep seeded local state for reproducible demos; their Firestore writes remain best-effort.
- Real-time multi-device sync depends on live Firebase credentials; the demo data and services run offline for reproducible tests.

## Getting Started

```bash
flutter pub get
flutter analyze
flutter test
flutter run
```

Cloud Functions live in `functions/` (`npm install` then `npm run deploy` from that folder).
