# iOS app conventions

The iPhone app in `ios/` is a native SwiftUI client of the Flask API. Plan section 0b says why; this file says how. Read `Features/Habits` as the reference implementation of everything below.

## Rules that carry over from the web app

- The app only calls `/api/*` (through `Core/API.swift`) and Supabase Auth (through `Core/Auth.swift`). No other network calls, no web views.
- Business logic stays in Flask. Due days, streaks, priorities, rollover, free slots and classification come from the API; Swift formats and lays out. If a screen needs a number the API does not give, add it to the API (and tell the web app's maintainer), do not compute it in Swift.
- Every screen renders with AI and integrations off. Claude suggestions, iCloud sync and mail sync are extras: show their failure inline, never block the screen on them.
- UI in English, Europe/Amsterdam, weeks start on Monday.

## Layout of the code

- `App/`: entry point, `MainTabView` (Today, Habits, Overview, More), `MoreView`, `AppModule` (the module list behind More and the screen each one opens).
- `Core/`: `API` (envelope, token refresh, `get`, `send`, `getOptional`, `sendOptional`, `Ignored`), `Auth`, `Day` (a calendar day), `APIDate` (datetime parsing and formatting), `StoreHost`, `Keychain`, `AppConfig`, `Color(hex:)`.
- `Components/`: shared views (`ToastMessage` and `.toast(_:)`, `LoadErrorView`, `SymbolTile`, `WrapLayout` for chips and badges that wrap).
- `Features/<Module>/`: one folder per module: models, store, views. `Features/Areas` holds `AreasStore`, shared through the environment.
- New files need no project edit: the folders are synchronised groups.

## Swift

- Swift 6 language mode, main actor default isolation, approachable concurrency, iOS 26, no third party packages.
- Models are `nonisolated struct ...: Decodable, Identifiable, Hashable, Sendable`. Extensions on them are `nonisolated extension`. Property names are camelCase; the decoder converts snake_case keys.
- Calendar days decode as `Day`; datetimes decode as `Date` (the decoder accepts every shape the API sends, see `APIDate`). Send a day as `day.iso`; a `Date` in a body encodes as ISO 8601 with the Amsterdam offset.
- Request bodies are `nonisolated struct ...Body: Encodable, Sendable`.
- Endpoints that may answer `"data": null` use `getOptional` / `sendOptional`. Deletes that answer `{ "deleted": id }` decode as `Ignored`.
- A store is `@Observable final class <Module>Store` holding `@ObservationIgnored private let api: API`. `load()` puts errors in `errorMessage` and ignores `CancellationError` and `APIError.signedOut` (the app shows sign in by itself). Writes patch local state from the server's answer instead of reloading everything.
- A module's entry view is `<Module>RootView` with a no-argument init. It builds its store with `StoreHost(<Module>Store.init) { store in ... }`.
- The whole app is one Swift module, so names collide across folders: prefix every top-level type and every extension member with the module name (`TasksStore`, `TaskItem`, `MailRow`). Never name a type `Task`; it hides Swift's `Task`.
- Comments explain why, in plain English, without long dashes.

## Screens

- A module root is pushed on the More tab's `NavigationStack`: it has no stack of its own, sets a large `.navigationTitle`, and puts add and filter buttons in the toolbar. Details push with `NavigationLink`. Forms are sheets with their own `NavigationStack`, Cancel and Save in the toolbar.
- Native components only: inset grouped `List`, swipe actions, context menus, `.refreshable`, `ContentUnavailableView` for empty states, `LoadErrorView` for load failures, `confirmationDialog` before destructive actions, `.toast` for confirmations (with Undo where the web app has it), `.sensoryFeedback` for haptics.
- Area and account colours are data: use `AreasStore.color(_:)` and `Color(hex:)`, never restyle them.
- Icon-only buttons get an accessibility label. Text uses Dynamic Type styles.

## Checking work

- Unit tests (Swift Testing) live in `PozzyTests`: decoding fixtures taken from real local API responses, formatting, any parsing.
- UI tests in `PozzyUITests` run against the local stack (`api/scripts/local_ios_stack.py`) and keep screenshots as attachments; they skip themselves without `TEST_RUNNER_POZZY_API_BASE` and `TEST_RUNNER_POZZY_DEV_TOKEN`.
- When running the local API, blank the integrations so nothing reaches the real iCloud, Gmail or Claude accounts in the root `.env`: `ICLOUD_USERNAME= ICLOUD_APP_PASSWORD= MAIL_ACCOUNTS_JSON= ANTHROPIC_API_KEY=`.
- A build has zero warnings.
