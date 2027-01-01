# CLAUDE.md — Lamma Flutter app

Flutter client for **Lamma** (لمّة), an ad-free, Arabic-first social trivia game. The app is built
only from the backend's `docs/MOBILE_HANDOFF.md` and the versioned `contracts/` package, vendored at
`packages/lamma_contracts/contracts` (version in `contracts/VERSION`, mirrored by
`packages/lamma_contracts/lib/src/version.dart`). The backend repo lives at `../lamma-backend`.

## Toolchain

- Flutter **3.47.9** / Dart 3.13.7, installed at `~/development/flutter` (put `~/development/flutter/bin`
  on `PATH`). The exact version is pinned in `.fvmrc` for fvm users and read by CI.
- iOS only for now (simulator "iPhone 16"); `android/` is scaffolded but no Android SDK is installed.
- CocoaPods, not Swift Package Manager (`flutter config --no-enable-swift-package-manager` is set).
- Config comes from `--dart-define-from-file=env/dev.json` (`API_URL`, `APP_LINK_BASE`, …). No secrets
  live in the client. `env/remote.json` is the dev flavor against the deployed backend
  (`https://api.lamma.archeticto.com/api`, a dev user or guest works there too); `env/prod.json` is the
  store build's file; `dart run tool/release/preflight.dart` refuses it while anything is a placeholder
  (`docs/RELEASE.md`).

```bash
flutter pub get
dart run build_runner build -d          # freezed / json / riverpod / go_router codegen (outputs are gitignored)
flutter gen-l10n                        # ARB → lib/core/l10n/gen
flutter run -d "iPhone 16" --dart-define-from-file=env/dev.json
flutter analyze --fatal-infos && dart format --set-exit-if-changed -l 100 . && flutter test
(cd packages/lamma_contracts && dart test)
```

The backend must run locally for anything past the design-system screens: in `../lamma-backend`,
`docker compose up -d postgres redis livekit`, `nvm use 20.20.2`, `npx prisma migrate dev && npm run db:seed`,
`npx nest start` → `http://127.0.0.1:3100/api` (the simulator reaches 127.0.0.1 directly). Dev users:
`tester1@dev.local` … `tester3@dev.local`, password `Passw0rd!`. OTP codes print in the backend log as `[MAIL-DRY]`.

## Layout

```
lib/app/                 bootstrap, LammaApp (MaterialApp.router), lifecycle
lib/core/                config, network (dio + interceptors), auth, flags, socket, storage, l10n, theme, router, analytics, errors
lib/shared/motion/       motion tokens, MotionScale, Squishy, stagger, confetti, shake, sweep, count-up, fly-to
lib/shared/widgets/      LammaButton, GlowCard (paper), GlassPane, LammaEmoji / EmojiText, StatChip, LammaProgressBar, LevelRing, QuizCover, PackIconView, Mascot (Nour, the orange cat), …
lib/shared/audio/        SfxService (audioplayers pool), HapticsService
lib/features/<feature>/  data (repositories) → domain (freezed models) → presentation (screens, widgets); play/engine is the solo play engine
packages/lamma_contracts pure Dart: normalizer, matcher, salted keys, mode rules, scoring; tests run contracts/vectors.json and the 50 fixtures
assets/                  bundled fonts (Baloo Bhaijaan 2, Readex Pro, Cairo), synthesized sfx, maps, images, stickers, emoji art (Fluent 3D, MIT)
tool/                    emoji/ (builds assets/emoji), icons/ (builds LammaIcons), mascot/ (fetches assets/lottie/cat), pack_icons/ (fetches assets/lottie/packs), maps/, sfx/, drive/
.claude/skills/          Flutter skills (official flutter/agent-plugins subset, building-flutter-apps, flutter-ui) + project skills
```

Layering: `presentation` never imports dio or socket_io_client; `data` never imports widgets; `domain`
is pure Dart; the play hot path (`features/play/engine`, `TypedAnswerField`) imports only
`lamma_contracts` and Flutter foundation.

## Rules that bite

- **Contracts are authoritative.** Payload shapes come from `MOBILE_HANDOFF.md` and `contracts/events.md`
  (the OpenAPI file carries no shapes). Models are hand-written freezed classes; request `toJson` omits
  nulls (`build.yaml`) because the server rejects unknown fields. When the backend bumps
  `contracts/VERSION`, re-vendor the folder and bump `version.dart` (a test guards the pair).
- **Typed answers run on every keystroke**: `normalize` → `hashKey(salt:key)` → index lookup, no isolate,
  no debounce, no provider rebuild from the text controller. Never show negative feedback per keystroke.
  A paged quiz types on the question's card: one `TypedAnswerField` under a GlobalKey moves to the
  next typed card with its state, so the keyboard stays up; the dock is only for the list formats.
- **Server is authoritative** for scores; the local scorer only drives the HUD.
- **Socket**: namespace `/game`, websocket transport only, `auth.token` = access JWT, wait for `hello`
  before any emit, every emit has an ack, drop events whose `seq` is not greater than the last applied,
  after reconnect `room:join` again and apply the snapshot. The server reads the token once, when
  the connection opens, so `gameSocketProvider` is one connection per account (keyed on the user's
  id, not on being signed in): a guest who signs in gets a new one.
- **A room can close while the app is away**: the server closes a room nobody has been connected
  to for 30 minutes, and nobody is connected to hear `room:closed` then. The rejoin after a
  reconnect is where the app learns it: `GameSocket.onRejoinRefused` gets the server's code, and
  `ROOM_NOT_FOUND` is the room having closed (`RoomController` ends the lobby as for
  `room:closed`). A join the server never answered is not a refusal.
- **After a solo play.** The play's answer names a completed mission by its slug only, and its
  level is read before badge rewards are paid (`badge:unlocked` comes over the socket, often
  before the answer). So the result page takes mission titles from `dailyProvider`, shows the
  higher of the play's level and `progressProvider`'s (`ProgressDelta.levelReached`), and the
  play screen keeps `badgeUnlockQueueProvider` listening from the start of the play.
- **`AuthController` never reads a provider that follows it**: Riverpod throws
  `CircularDependencyError` for that in debug builds only. `PushDevices.unregister(ref)` is static
  and takes the caller's ref for this reason.
- **Moderation** (contracts 0.38, handoff 3.3 and 12.1). A ban reaches the app four ways: a 403
  `ACCOUNT_SUSPENDED(_REASON)` from any call (login included), the same from a refresh, a socket
  refused with `reason: 'banned'`, and `account:suspended`. All four end in
  `AuthController.accountBlocked` → `SignedOut(reason: blocked)` → `/auth/blocked`; add none of
  your own. A warning (`moderation:warning`, `GET /me/warnings` at sign-in and resume) shows in
  `WarningGate` over the navigator until «I understand». `User.isSuperAdmin` opens the moderator
  tools; the watch screen (`mod:watch`, `GameSocket.watchingRoomId` re-watches on reconnect) only
  listens and must never emit a room or match event.
- **Auth**: refresh tokens are single-use; only the queued auth interceptor refreshes, once, and persists
  the new pair before retrying. A refresh failure signs the user out. `register` first asks
  `pow/challenge` and sends the solved `powSolution` (`lib/core/auth/signup_pow.dart`): the server
  refuses a sign-up without it while `signup_pow` is on. A box for a mailed code takes
  `AsciiDigitsFormatter` before `digitsOnly`, or an Arabic keyboard types nothing into it. The
  server lowercases emails; the app sends them as typed, trimmed. Google and Apple sign-in carry
  a guest over only with the guest's bearer on the call (contracts 0.21.1): `AuthRepository`
  sends it exactly when `guestUserId` is set, and `refreshIfExpired` runs first, because a 401
  on those routes means a bad provider token, so the interceptor never refreshes after it.
  Google, Apple and email are round `SignInCircle`s in one `SignInCircles` row (each brand's
  colours, `GoogleBrand` / `AppleBrand`, same size); Google shows only while
  `GOOGLE_CLIENT_ID` is set. On Android a Google account picked and then refused means the build's
  signing certificate is not registered with the Google client: the screen says the sign-in did
  not finish (`googleSignInUnfinished`), since nothing in the app can fix it.
- **Phone sign-in leads** while the server's `phone_auth` flag is true (fail-closed, worked
  out by the server); with it off email leads. The welcome screen's `PhoneSignInForm` sends
  the digits and the picked country's ISO code (`startPhone`, a fresh `powSolution` every
  time), then `PhoneCodeScreen` (`/auth/phone?phone=<E.164>&wait=&channel=`) calls `verifyPhone`.
  The code comes by SMS or on WhatsApp, as the server says (`channel`, contracts 0.32): every
  line that names where it went is worded by `PhoneCodeWords` from `phone/countries` before a
  code is asked for, from the answer of `phone/start` after, and from `params.channel` of a
  cooldown; a channel this build does not know names no place. Never write a channel's name
  into a screen. A
  new account still on a server-made name (`isServerGivenName`) is asked for one before
  `_adopt`, because signing in moves a signed-out player off `/auth`. The country list is
  the server's (`GET auth/phone/countries`, `phoneCountriesProvider`, every country in
  production); the picker opens on the last country used, then the device's region, then
  `defaultCountry`. A `PHONE_CODE_COOLDOWN` still opens the code screen from
  `params.phone`. Flags are `CountryFlag` (regional-indicator text): Fluent 3D has no
  flags, the one exception to the emoji rule below.
- **Flags**: a missing flag is ON except `subscription`, `payment_revenuecat`, `payment_paymob`,
  `coins_store`, `game_sets`, `occasion_kit`, `gifting`, `ai_packs`, `room_lobby` (OFF unless explicitly true). Flag off → hide the entry point, never show the 403.
  `voice_calls` is computed by the server (false while it has no LiveKit): no call UI then.
- **The plan is the server's, and the store only takes the payment.** What a player may do comes
  from `entitlementsProvider` (`GET /subscription/me`), read again when the app returns to the front
  and on `subscription:changed`. Nothing unlocks from what a store SDK reports: after a purchase
  `PurchaseController` calls `subscription/sync` and waits for the server to show it (a payment not
  yet shown is checked again on the next read, `Prefs.purchasePendingSince`). A pass, Pro or an occasion
  kit is bought only through the phone's own store, the App Store or Google Play: `StoreClient` (`features/monetization/data/`) is the one door,
  `revenuecat_store_client.dart` the one file that imports the SDK, and tests override
  `storeClientProvider` with `test/helpers/fake_store_client.dart`. Never open a hosted checkout
  page from the app, and never show a price of our own: only the store's price text. Each store has
  its own product ids (`store.ios`, `store.android` in the catalogue) and its own name in the words:
  a line that names a store or its account takes it from `storePlatformProvider`. Every way to
  the paywall (`showPaywall`, `offerUpgrade`, the Plans row, `/plans`) is behind `storeOpenProvider`:
  a build with its store's key (`REVENUECAT_IOS_KEY`, `REVENUECAT_ANDROID_KEY`) and a server that lists `REVENUECAT` for this account, which it
  does for nobody while the flags are off (an admin can open it for one account). The SDK is not
  even started otherwise. `Entitlements.launchPerks` are paid perks open to everyone for now: they
  change wording only (`RoomSizeRow(launchPerk:)`, the creator stats line), never access, and no
  "plan", "Pro" or price is shown to an account the store is closed to.
- **Premium packs.** `QuizCard.isPremium` is what an admin marked; whether this player may play it
  is the server's word: `QuizDetail.locked` (no document, the modes still listed) and
  `PREMIUM_REQUIRED` on a play, a check and `room:start`. A premium pack stays on every list with
  `PremiumMark` on its cover (`QuizCover` draws it: a lock while `premiumPacksLockedProvider`,
  else a crown), and its page and a play of it show `PremiumLockedPanel` in place of every way to
  play; `PlaySession` throws `PremiumLocked` for it. A room host is asked before the pack is
  picked (`ensurePremiumPack`) and when the server refuses the start (`offerPremium`). The words
  are the app's own (`premiumLocked…`, "premium", «المحتوى المميز»), never the server's message,
  which names the plan; the button to the paywall shows only while `storeOpenProvider`. A plan
  that cannot be read locks nothing (the wait on it is bounded), and `premiumPacksRefreshProvider`
  reads the cached packs again when the plan starts or stops opening them. Home and Discover
  open with a Premium section (`PremiumRail`, built only while `premiumPreviewProvider` has some),
  the quiz pickers and Home's party side with `PremiumPicks`, so «من لمّة» (`partyPacks`) leaves premium packs out; and
  `/premium` lists every one (`PremiumScreen`), in every language; the line under them is
  `premiumStanding` (open, open to all for now, offered by the store, or closed).
- **App mode is not a game mode.** `AppMode { solo, party }` (`lib/core/app_mode/`) is the player's
  choice at the entry: it decides which side of Home shows (`SoloHome` / `PartyHome`, flipped by
  `AppModeSwitch`) and which button a quiz page leads with. A `Mode` is a ruleset and `PlayContext`
  is a play's origin; name anything derived from the app mode `appMode…`, and never call it "mode"
  in UI copy. The party side exists when `rooms` or `showdown` is on (`partyAvailableProvider`);
  hosting a party needs `rooms` and `party`. The two doors (`/start`) show once, before the first
  visit to Home; an invite link opens its room first. There is no Together tab: `/live` redirects
  to Home on the party side.
- **Home's two sides open alike.** Each leads with one `HeroPane` (the frame shared by the dose
  and `PartyHero`: jewel pane, title, an amber button, Nour at the end edge) and the rest is
  paper. Solo: the dose, then `PremiumRail`, missions, Continue, Topics, modes; a played dose is
  a slim paper row (`_DoseDone`), and its capsule reads «time left» until then. Party: what is
  waiting first (`WaitingStrip`: fresh invitations and the player's rooms that are `IN_MATCH`),
  then the hero, `JoinCodeCard` directly under it («Join» is a ghost until `roomJoinPath` takes
  the text), then the player's pinned rooms, the other games as two `FeatureCard(tile: true)` side by side (stacked rows at
  large text), then premium picks, friends, missions, packs and rooms. Every section is a
  `HomeEntry` (`home_entrance.dart`): dealt in once when Home opens or the switch flips, from
  the side the switch moved to, never again for a section that arrives late; a band with its
  own background passes `edgeToEdge`. The party list keys its sections, so a typed code
  survives an invitation arriving above it. Nothing else on Home moves unasked but Nour and
  the live dot: the header's chips and ring roll only when a value rises (`RollingStatChip`),
  a dose played while Home is open folds down to its row (the hero is keyed so it leaves the
  flip card intact), and a mission marks its completion once, when Home is seen again
  (`TickerMode`) and its row is on screen with the page at rest.
  `tool/preview/home_preview.dart` runs both sides offline, switched through
  `tool/drive/drive.dart <url> data …`.
- **A party is played around a table.** A party the app hosts is the `table` flow
  (`rules.party.flow`, contracts 0.15.0): the host plays and judges, an answer goes out with its
  value in one `match:answer` (`wager`), and every step waits for the host's `match:next` (see the
  answer → submit the verdicts → next question; then vote, three stakes, the stakes table, the final
  question, the winner). `partyStageOf` (`features/match/presentation/party/party_format.dart`)
  decides the screen and `PartyMatchView` draws it; `LiveMatchScreen` keeps every other mode. The
  setup is `HostPartyScreen` (`/room/host`): the question count and the seconds live in room
  settings (`nextItemCount`, `nextItemSeconds`, `nextPartyFlow`, `nextHostPlays`), so Play again
  repeats the game. «Another pack» (`MatchExit.change`) only picks the pack and never starts it:
  the host is back in the lobby, where the count and the seconds open under the quiz
  (`_lengthOpen`; in a new lobby they are folded into the game line, and a tap opens them) and
  each choice is saved as it is made. A party with no `flow` is the older referee game: it renders in the same view
  with less data, so never assume the answer feed (`peerAnswers`) or the stakes table is there.
  Scores come from the server (leaderboard, podium, corrections), never summed from reveals.
  From contracts 0.21.0 a wrong answer on a main question scores 0 (its value is still spent) and
  only the final question loses its bet; a player can swap the value riding on a sent answer
  until the question closes (`changePick` → `match:wager`). From 0.37.0 the final question's
  stakes are the rules' `party.finale.bets` (0, 10, 20, `finaleStakes`), and a bet with no
  answer is lost. Room codes are six digits; Party Home's field (`room_code_input.dart`) still
  takes an older letter code or a pasted invite link, and «ادخل» waits for one.
- **The score between two players** (contracts 0.40.0, handoff 12.2; `features/social`). The
  server counts it from the matches both finished, so the app records nothing: it reads
  `headToHeadWithProvider(userId)` again whenever a screen opens it (a match that ends sends no
  event). `HeadToHeadScreen` (`/head-to-head/:userId`; from a friend's row, the room player
  sheet and the reset notifications) and the list (`/head-to-head`) put my number first, on my
  side. A reset takes both players and each sends the same call (`agree()`); `drop()` takes
  mine back or declines theirs; `social:head_to_head_reset` carries the pair as I now see it.
  In a game with teams `score` is not a player's own points, so a game row shows them only
  when neither side has a team.
- **A nearby room is a code heard over Bluetooth** (`features/nearby`, flag `nearby_rooms`, on when
  the server does not name it). The phone that made a room (`CreatedRooms`) broadcasts its code
  while its player hosts it, its lobby is mounted and one more player could come in
  (`RoomState.takesPlayers`); a phone with a tab on screen listens, and `NearbyPrompt` offers what
  it found. The code travels as the last six digits of a service UUID (`NearbyCode`): an iPhone can
  broadcast nothing else that an Android phone can read, so never change `NearbyCode.prefix` or
  move the code to a name or to manufacturer data. What is heard is untrusted: only six digits
  pass, `GET /rooms/code/:code` says whether the room is open before it is shown, and «ادخل» opens
  `Routes.roomByCode`, the same way in as a typed code. Nothing asks for Bluetooth but a button
  (`NearbyPermission.request`). An iPhone is on the air only while Lamma is on screen, and there is
  no background mode: in the background iOS hides the broadcast from Android. Under a page Riverpod
  pauses what a widget watches: the prompt relies on that to stop looking (`ref.watch`, never
  `ref.listen`), and the lobby listens to `nearbyShareProvider` with `listenManual` so a room that
  closes under a match still goes off the air. The native halves are `NearbyRadio.kt` and
  `NearbyRadio.swift` behind `NearbyRadio` (Dart); tests override `nearbyRadioProvider` with
  `test/helpers/fake_nearby_radio.dart`.
- **Aflam is a game with no quiz** (`features/aflam`, flag `aflam`, off when the server does not
  name it; contracts 0.33.0). `GET /modes?format=` never lists it, and it is a pack of its own, not a mode of a
  quiz: Party Home shows it as a tile under «ألعاب تانية», beside Showdown (`aflam-entry`,
  while `rooms`, `aflam`, `voice_calls` and `video_rooms` are on), which makes a room with
  `nextModeId: 'aflam'` and video on, with no quiz picker. A quiz room never offers it. The
  lobby then shows `AflamLobbyPanel` (sides from `room:team`, the target and the acting time
  in room settings) and starts with `room:start` and no `quizId`, once `aflamBlocker` is null
  (video on, four players). `MatchStarted.quiz` is empty for it; `LiveMatchState.aflam`
  (`AflamGame`, reduced from the phase events) is the whole game and `aflamPart` says what this
  player is. The title arrives only in `match:aflam_secret`, to the side that named it and the
  actor: never draw it from anything else before `AFLAM_RESULT`. `AflamMatchView` directs the
  call: the actor's camera is the stage (`StageVideo`, `spotlight`, `setOnStage`), and the acting
  side does not hear the other side while it picks (`hush`). The server takes the actor's
  microphone for the turn; `CallState.micAllowed` is false then and `CallController` opens it
  again only if the player had it on (`_micWanted`).
- **Games are a shelf of their own** (`features/games`, contracts 0.43.0). A game («فين ده؟»,
  «الصورة المستخبية») is one pack in one mode, read from `GET /games` and never on `GET /modes` or a
  quiz list: no mode picker, level or quiz picker for it anywhere. `GameKey` names the ones this
  build can play (an unknown key is skipped), each behind its own flag, off unless the server says on.
  Both sides of Home show `GameCard`s; every one opens `GameScreen` (`/games/:key`), which says how
  it is played in three steps before anything starts, and a room made for it says the same in its
  lobby (`GameLobbyHeader`, `GameSteps`). A quiz page or a link to a game's pack shows that screen
  too (`GameKey.ofTags`, the `game:<key>` tag). A new game needs its `GameKey`, its words and hue in
  `game_look.dart` and its `GameDemo`.
- **Games with no quiz** (`features/boards`, contracts 0.45.0): «العين السريعة», «الفرق فين؟» and
  «كروت الذاكرة» come in `GET /games` under `boards`, each behind its own fail-closed flag, and are
  drawn by one widget each for a player alone (`SoloBoardController`, `/boards/plays`) and a room
  (`LiveBoard`, phases `BOARD_PLAY` / `BOARD_RESULT`, `match:board_move`). `BoardView` holds what the
  server said and nothing else: who was first, what a closed card hides and where a photo's changes
  are come from the server only. The two photos of «الفرق فين؟» load covered and open together,
  zoom together, and nothing (a credit, a button, a badge) may stand over them: it would hide a
  difference. The scores are the server's, read again from the snapshot after a reconnect.
- **Draw and guess** (`draw_board.dart`, contracts 0.46.0) is the one board that is also drawn on. The
  word is on screen only from `match:draw_word` or the result, never worked out from anything else. The
  player who draws keeps a sheet of their own (`DrawerDesk`), ahead of the server's, and `InkSender`
  sends it one op at a time in order; everyone else draws `BoardView.ink`. Ink is `LammaInk.pens` on
  white paper in every look, so a drawing is the same on every phone. A drawing in a room carries its
  report flag. Alone, a doodle's name is taken as it is typed through the salted keys, the server still
  judges it, and the credit of the Quick, Draw! set (CC BY 4.0) stays by the doodle. A reply to a guess
  is about that guess only: the field never wipes what was typed meanwhile, and a guess that came too
  late is not an error.
- **The games are tested on a phone too**: `integration_test/games_test.dart` plays them by touch in the real
  app, alone and hosting a room, against a local backend (its header says how). A fake `PictureCache` or
  socket hides what only the real one does, so run it after a change to a game.
- **Android gives an app 40 audio tracks** and the sound plugin closes the app at the 41st. A player that
  has played keeps its track, so `SfxService` keeps one per sound and caps a burst; a new long-lived
  `AudioPlayer` counts in `_others` there (`integration_test/sounds_test.dart` is the proof on a phone).
- **Extra sets of a game** (`GameEntry.sets`, flag `game_sets`, contracts 0.48.0) are the same game with other
  pictures or words, opened by the plan like a premium pack. A set with a `quizId` is a pack of its own; one
  without is asked for by key (`POST /boards/:game/plays {set}`, `nextGameSet` in a room). `GameSetPicker` is the
  one picker, on the game's page and in its lobby. A set may be for a room only (`solo: false`). A place question
  can carry a reach of its own (`input.tolerance.km`): word and score it with `pinReachKm`, never the mode's alone.
- **Looks for coins** («محل لمّة», `features/decor`, flag `coins_store`, contracts 0.48.0): a frame, a table and a
  celebration, bought with coins that are only ever earned; nothing here sells coins, and nothing is random. The
  server owns the list, the prices and what is worn; this build owns the drawings (`lib/shared/decor`, colours in
  `decor_art.dart`), by key, and leaves out a key it cannot draw. In a room everything is dressed by one
  `RoomDressScope`: a `UserAvatar` given its `userId` wears that player's frame and `LammaScaffold` lies on the
  host's table, so a new room or match screen passes `userId` and never a frame. `WinnerShow` plays the winner's
  celebration once, as the game ends. They are looks: none of it may cover a question or change a score.
- **Occasion kit** («طقم المناسبة», `features/occasions`, flag `occasion_kit`, contracts 0.48.0): one of my packs
  dressed for somebody's day, paid once. A room that plays it carries `RoomState.occasion`, and
  `RoomOccasionBanner` shows it in the lobby and on every end screen. The picture of whose day it is stays in
  that room: it never goes on a `ResultCard`, which takes the name and the day only. A kit opens no plan, so a
  purchase is waited for on `GET /occasions/mine` (`PurchaseController.buyKit`), not on `subscription/sync`.
- **A night of four games** («سهرة», `evening_views.dart`, flag `room_evening`, contracts 0.47.0): a room with
  `nextModeId: 'evening'` (`eveningModeRef`), a card of its own on Party Home and no mode at all. Its games are
  ordinary matches; `RoomSession.evening` is the server's whole record, replaced by every `room:evening`, and the
  app never adds up the table. Any screen that ends a match asks `evening.holds(matchId)` first: inside a night
  there is no rematch, `EveningBar` carries the host's buttons, and the countdown shows `GameSteps`, because
  nobody in the room chose that game.
- **Dares** («ابعت تحدّي», `features/dares`, flag `score_dares`, contracts 0.47.0). A result offers one only while the
  server says `canDare` (`SendRound`, else the picture alone). `/d/<code>` is the link and the page. Its round is
  played by the ordinary screens with the code along (`PlayArgs.dare`, `SoloBoardController.build(dareCode:)`):
  the questions come from `GET /dares/:code/round`, never from the quiz, and there is no Play again. Who won is
  the server's (`DareOutcome`), never worked out from two scores.
- **A pin game waits for the player like a paged quiz** (`PlaySessionState.waitsForPlayer`, not
  `isPaged`, wherever the engine holds an answered question, moves on or sends what is pending). The
  right place comes only from the server (`POST /quizzes/:id/check`, the reveal), is scored by
  distance (`tolerance.mapReachKm`, `closenessFromPin`), and is said in kilometres (`pin_words.dart`).
  `CoveredPicture` lifts its tiles by the question's own clock in an order hashed from the question's
  id, so a whole room sees the same ones; its credit waits for the whole picture, since it can name
  the answer.
- **Throwing things in a room** (`room:react` → `room:reaction`, flag `reactions` and the host's
  `settings.reactions`): `RoomBar` is the one row every room screen keeps (the call's buttons and
  `ReactButton`), and `ReactionLayer` wraps the lobby and the match. What is thrown lands in the
  header, never on the question, takes no touch, and is not kept: the sender sees their own when the
  server sends it back.
- **A result leaves the app as a picture** (`features/share`): `ResultCard` carries names and scores
  only, never a profile picture. Every end screen has `ShareMatchButton` or `ShareResultButton`.
- **«فوازير لمّة» is a month of one riddle a night** (`features/riddles`, flag `ramadan_nights`, off
  when the server does not name it; contracts 0.44.0). `riddleMonthProvider` is null while there is
  no season, and every entry hides then; it reads itself again when the next night opens. Nights
  open by the server's clock: count down to `RiddleMonth.onThisPhone(…)`, never to a server time as
  it came. A night takes one answer, which is safe to send again; a hidden picture keeps its credit
  back until then, because the credit can name it. The lantern is `Fanous`, our own drawing
  (`tool/art/fanous.svg`); 🏮 is a paper lantern and is not drawn for Ramadan.
- **Content is the launch catalogue; packs are players' own.** Every database (local, CI,
  production) seeds the backend's `content/catalog`; the golden fixtures with placeholder pictures
  arrive only with `npm run db:seed:fixtures` (the app's live tests need them). A party plays only
  `partyFormats` (`features/party_packs/data/party_packs.dart`): open the picker with
  `Routes.partyQuizPicker` for a party, `Routes.quizPicker` for any other room. A player's pack is a
  CLASSIC quiz of choice questions made in `PackEditorScreen` (a studio draft, then
  `publish(visibility: 'private')`; a question with only its right answer is saved typed until it
  gets a wrong choice, and blocks «خلّص»):
  status `PRIVATE`, never listed, played in rooms its author is in. A picture whose licence asks
  for a credit shows `PreloadEntry.attribution` (`MediaCredit`), and the quiz page lists them all.
- **A topic is a pool, and the server deals the round.** A topic («موضوع») is a quiz with
  `QuizCard.drawCount` set (`isBank`): `itemCount` is the size of its pool, and `GET /quizzes/:id`
  returns only the round («جولة») the server drew for this player. Never read `doc.items` as the
  whole quiz or `itemCount` as the length of a play (`card.questionsLabel(l10n)` words it). The
  server picks the questions and counts the views (a player sees one question 3 times at most);
  the app never draws from the pool or keeps a seen list. `QuizDetail.bank` (`BankState`) says
  where the player stands, as do `PlayResult.bank` and `GET /me/bank-progress`
  (`bankProgressProvider`, which reads as no progress when the call fails). A finished topic comes
  with `doc: null` and `bank.finished`: the play turns it into `TopicFinished`, and the quiz page
  keeps only playing with friends. The same round comes back on every fetch until a play is
  submitted for it, so `PlaySession` remembers the rounds it played (`playedDrawsProvider`) and
  asks again before the next one. Topics carry the `topic` tag (`TopicsScreen`, `Routes.topics`).
- **An answered question waits for the player.** In a paged quiz (`PlaySessionState.isPaged`) the
  engine stays on an answered question until `nextItem()` (`awaitingNext`); nothing moves on a
  timer. `AnswerPanel`, pinned under the page, shows the verdict, the right answer after a miss,
  the fact, and «كمّل» («شوف النتيجة» when moving on ends the play, `nextEndsPlay`). No clock runs
  through the wait: the ring freezes on `clockFrozenAt`, a quiz clock gets the time back, and
  `heldMs` stays out of `durationMs`. The fact is never in the document a play starts from
  (`explanation` is removed with the answers): the engine asks `POST /quizzes/:id/check` after each
  answer, keeps the verdict the keys gave, and shows no fact when the call fails. A map prompt has
  no next button and still moves on after a beat (`RevealHoldPolicy`). A paged quiz goes in
  order: the dots only show progress and `nextItem()` never skips an open question.
- **Every question is a choice, and one way of answering holds for the whole game.** Every
  catalogue question is a choice (the seed refuses a format change, so a quiz keeps its format and
  its items became `mcq`); the one typed quiz left is the GRID crossword. Tapping a choice or
  typing it (`AnswerWay`, in `lamma_contracts`) is picked before the game and never inside it.
  Solo: on the quiz page (`AnswerWaySegments`, shown while `QuizDetail.asksWords`), remembered per
  device by `answerWayControllerProvider` and carried in the play's own link (`?answers=`), so
  playing again keeps it. A room: the host's setting `nextAnswerWay`, which reaches everyone as
  `rules.answerWay` of the match (contracts 0.41.0); the 1v1 and Trivia Bingo always show choices.
  With typing, a question whose choices are words (`typableChoices`) shows a field in place of
  them: the right choice answers as it is typed (`typeChoice`), the send key judges anything else
  (`sendTypedChoice`, matched to a choice by `ChoiceMatcher`; text that names none is a miss), and
  «معرفش» (`passItem`) is a miss that shows the answer. The server still gets an `OptionAnswer`.
  Questions of pictures, maps and orders are answered as ever. A PICTURE_BOX of choices plays
  paged, its picture shown once answered.
- **A mode says what it is where it is picked, and it is picked with the pack.** The server lists
  the modes worth choosing between (contracts 0.41.0: no minefield, forced or random order, live-5,
  showdown or teams; an old room or a link can still name one, so its rules and screens stay). A
  `ModeCard` carries a plain line and the picked one opens its explainer (`mode_explainer.dart`:
  what you do, the time, how it ends), worded from the mode's rules, not from its slug.
  `Mode.isRoomOnly` modes are not offered solo. `inModeOrder` is the one order of a list of modes.
  A room picks its mode in `GameSetup` (`features/rooms/presentation/game_setup.dart`), the same on
  `HostPartyScreen` and in the lobby, from `roomModesProvider(format)`. A new pack goes through
  `packPatch`: the mode stays when the pack has it, else the party comes back. A mode with a clock
  for each question, Speed Run included, plays at the host's `nextItemSeconds`
  (`ModeRules.withItemSeconds`), and its words say that number: never write a mode's own seconds
  into a room's copy. A solo play has no such setting and keeps the mode's own.
- **Any pack can be played alone.** `playPackAlone` (`features/quiz/presentation/play_alone.dart`)
  is the one way in, from the quiz page on either side of Home (`PlayPair`) and from the menu of a
  pack of one's own. A mode that needs other people gives way to the pack's solo one
  (`QuizDetail.soloMode`). Aflam has no pack, and a finished topic has nothing left to play alone.
- **Teams («فريقين»): one answer a side, and its captain sends it** (flag `team_play`, off unless
  the server says true; contracts 0.38.0, `rules.team.answer == 'captain'`, `ModeRules.isTeamPlay`).
  `GET /modes` leaves it out for older apps, so `teamsModeProvider` reads it by its slug, once.
  The lobby shows `TeamSides` (sides from `room:team`, the captain's star and the name
  from `room:team_edit`), which Aflam shares; it starts once `RoomState.teamsCanStart`. In the match
  `LiveMatchState.teamPlay` (`TeamPlay`, `features/match/domain/team_play.dart`) is the whole of it
  and `TeamsMatchView` draws it. A tap is a suggestion the side sees (`suggest`, `match:suggest`),
  never an answer; only the captain's button answers (`lockTeam`, `match:answer`), and when time
  runs out the server takes the most suggested. Points come at the reveal: a `match:teams` table
  read while a question is open already counts a side that has locked, so `onTable(open: true)`
  keeps the scores on screen, or they would give the answer away. While a question is open a
  player's own microphone goes to their side only (`CallController.confide`): the one who speaks
  restricts it, so never pair it with `hush`, whose resubscribe a restriction swallows.
- **A question's picture is a `NetPicture`** (`lib/shared/widgets/net_picture.dart`), never a bare
  `CachedNetworkImage`: it is cached under its key and not its signed link (`pictureCacheKey`),
  says that it is loading, tries once more by itself, then offers the button that loads it again.
  In a match `match:media_ready` goes out once the picture is on the device or has failed.
- **A pinned room is a room that stays** (contracts 0.41.0). `Room.ownerUserId` is set
  (`isPinned`): it is on Party Home (`PinnedRoomsSection`) with nobody in it, and who played in it
  joins by its id, no code. The owner renames, unpins and closes it (the lobby's `_RoomMenu`);
  whoever hosts while they are away does not, and every other player can only take it off their
  Home. «نادي الناس» (`PinnedRoomCard`, `RoomController.callPlayers`) tells the players who are
  not there; the wait between two calls is the server's (`callAgainAt`, from `nextCallAt` or a
  `ROOM_CALL_COOLDOWN`). `RoomSummary.seated` is false for a pinned room the player is out of: a
  match running in it is not theirs to go back to.
- **Accounts are optional.** The intro's last step makes a guest session (`continueAsGuest`) and
  the app opens; `/auth` is only what a signed-out player lands on (log-out, expired session,
  `guest_play` off) and what a guest opens to sign in (`?upgrade=1`). An action that needs an
  account asks at the moment it is used: `if (!await ensureAccount(context, ref, AccountAction.x)) return;`
  (`lib/shared/widgets/account_gate_sheet.dart`). The list of such actions is `accountRequired` in
  `lib/core/auth/account_gate.dart`; add a value there, never an `isGuest` check in a widget. A
  guest signing up by email goes through `upgradeGuest` → `confirmGuestUpgrade` (same user id);
  `register` is for a signed-out player. A profile picture is an uploaded asset set with
  `avatarMediaId`, never a URL. A guest has a name the others can tell apart: the intro's last
  page and the `/auth` guest button ask for it (`continueAsGuest(name:)`), and
  `ensureGuestName` asks a guest still on the server's default (`isDefaultGuestName`) before
  hosting or joining a room.
- **Leaving the app during a question** (contracts 0.17.0) is read from `AppLifecycleListener`
  `onHide` / `onShow` only, never from `inactive` (a call banner, Control Center). Solo:
  `PlaySession.appHidden()` / `appShown()`; with one clock for the quiz the play is sent with
  `leftApp` and kept off the leaderboard, under a per-item timer the open question is lost as on
  time-up, and a question that came up while away gets its clock again. Live: `MatchFocusReporter`
  wraps every match and sends `match:focus`; `LiveMatchState.leftApp` / `lostToLeaving` follow
  `match:left_app` (a scored match takes the question, a party shows `LeftAppMark` and the host
  judges). It deters, it does not prove (a second phone is invisible): never ban on it.
- **AI, speech, LiveKit and push being unavailable (503 / flag off) are normal states**, not errors.
- **A call ends with its room.** `CallController` (LiveKit, one per room id) hangs up in
  `onDispose`, where its own `state` can no longer be read: `_hangUp` touches the LiveKit room
  only. The server removes a member who leaves, is kicked or whose room closes, and a role change
  arrives as a LiveKit permission update. Video tiles are built from `CallState.videoTracks`,
  filled on `TrackSubscribed` (a published camera cannot be drawn yet); the participant list is
  read again after a reconnect. A mic or camera that will not start, a removal and a dropped call
  raise a `CallNotice`, shown by `CallBar`. The bar (join, or mic, camera and leave) is on the
  lobby and on every live screen in every phase, a question, the results and the keyboard
  included: never hide it by stage (`match_call_controls_test.dart` opens every mode and phase).
  When the keyboard leaves little height (`keyboardLeavesLittle`) it is `VideoStrip`, the faces,
  that waits, and a party moves the buttons into its header (`CallBar(compact: true)`). Tests
  fake the room through `callRoomFactoryProvider` (`test/features/call/`). The simulator has no
  camera and no real audio session: those two are checked on a phone.
- **A sticker reaches WhatsApp as a pack, never alone** (`features/stickers`, github.com/WhatsApp/stickers).
  No app can put a sticker in a chat, so `showStickerInviteSheet` has two steps: the pack goes into
  WhatsApp once, then `shareRoomInvite(codeLine:)` sends the link and the room's code as text and
  the player taps the sticker there. The text-only WhatsApp row stays beside it, and with no
  WhatsApp the same words go to the share sheet. `StickerPackStore` keeps the pack in one folder
  (`pack.json` and its files) that `StickerContentProvider.kt` and `WhatsAppStickersChannel`
  (`AppDelegate.swift`) read: rename a key in all three. One bad file makes WhatsApp refuse the
  whole pack, so every file passes `stickerForPack` / `soundForPack` first (512 by 512, moving,
  500 KB, 10 s; a sound with no gaps and no edit list). The first of `builtInStickers` is the
  default and the pack's icon; a bundled sticker has its sound as `.opus` for WhatsApp and `.m4a`
  for playing here, and a changed file needs `builtInEdition` raised. Never change
  `StickerPack.packId`. Players add their own from files (`Android/media/com.whatsapp/…` on
  Android; WhatsApp on iPhone gives no app its stickers), and those stay on the phone. Android says
  whether WhatsApp has the pack; iPhone never does (`Prefs.stickerPackSent`).
- **Uncaught errors are reported**, not just logged: `bootstrap` routes Flutter, platform and zone
  errors to `ErrorReporter`, which sends `app_error` analytics events. A new env key goes into every
  `env/*.json` (a test compares `prod.json` with the keys the app reads); a link host change goes
  into `ios/Flutter/AppLinks.xcconfig` too, and a Google client change into
  `ios/Flutter/GoogleSignIn.xcconfig` (`GOOGLE_REVERSED_CLIENT_ID`; a test compares it with every
  env file), or the Google SDK throws when the button is tapped.
- **RTL**: `MaterialApp.locale` drives direction; quiz content wraps its own `Directionality` by `lang`;
  mirror chevrons/arrows/progress sweeps, never media controls, clocks, ✓/✗ or numbers. `letterSpacing: 0`
  on Arabic, no uppercase transforms, body line-height ≥ 1.5.
- **60 fps on the play screen**: `RepaintBoundary` around the timer ring, HUD and each row; per-row
  `select` watchers; glows never animate during play; `MotionScale` gates every decorative animation
  (reduce motion / low-end tier).
- Design tokens live in `lib/core/theme/` ("Sahra Glow", drawn from the Lamma mark: brand teal on
  white, amber accents, green correct, rose wrong; light is the default theme; the `saffron` token
  holds the brand teal). The mark's fixed colours are `LammaBrand`; logo sources are in
  `assets/brand/`, the splash Lottie in `assets/lottie/`. The mascot Nour is an orange cat: one free
  LottieFiles animation per `MascotMood` in `assets/lottie/cat/` (`tool/mascot/fetch_cats.py`, one
  artist so it stays one character); it has no mode costumes, the mode's emblem carries that. No
  hard-coded colors in widgets.
- **Two looks.** `LammaLook { classic, blossom }` (`lib/core/theme/lamma_look.dart`) is a second
  axis beside light/dark, picked on the intro's style page and in Settings (`themeLookControllerProvider`).
  Blossom (وردي, pink and purple; never labelled "for girls") has its own `LammaColors`
  (`blossomLight`/`blossomDark`, wrong is orange-red so it never reads as the pink brand), its own
  pane glass (`LammaPaneSet`), and a `LammaFeel` (`context.feel`): rounder corners (`radiusBoost`,
  add it to any new radius on a card, pane or button), a deeper jelly press, heart confetti, a
  `SparkleBurst` on a right answer, the drifting `AmbientSparkles`, a glow and heart pop on Nour,
  and `*_blossom` sounds (`Sfx.fileFor`). Read pane colours only through `context.pane(hue)`; a
  screen opts into the drift with `LammaScaffold(ambient: true)`, and play / live-match screens
  never do. The logo (`LammaBrand`) stays teal in every look.
- **Two materials** ("Fanous glass"). *Paper* is `GlowCard`: white, hairline, contact shadow; lists,
  rows, forms, anything read. *Glass* is `GlassPane(hue: PaneHue.…)`: a jewel-toned pane lit from inside
  with the eight-point lattice, cream text (`context.pane(hue).on`); for what asks to be tapped (the
  Daily dose, quiz covers, a feature entry). One large pane per screen, the rest paper; the
  exceptions are the two doors of `AppModeChooserScreen` and the two style cards of the intro,
  each a choice between equals. The primary
  action on a pane is `LammaButtonKind.accent` (amber). Radius follows nesting: 28 hero, 20 card,
  `LammaRadius.inner(outer, padding)` inside a card, pill for chips.
- **A pack's art is a line icon, not an emoji.** A pack without a cover, and a category, shows
  `PackIconView(card.icon, color: pane.on)` (`lib/shared/widgets/pack_icon.dart`): Lottie line
  drawings in `assets/lottie/packs/`, all in the pane's one colour. They play once in lists, again
  every few seconds on a large cover, and stay whole and still on the play screen or with reduced
  motion. A new one is a row in `tool/pack_icons/fetch_pack_icons.py` and a `PackIcon` value whose
  `rest` is the point where the drawing is complete.
- **Art is an image, chrome is an icon, emoji text is neither.** A standalone emoji is
  `LammaEmoji('🔥', size: …)`; a count beside its picture is `StatChip(StatKind.xp, '+30')`; a string
  that mixes emoji and words is `EmojiText(…)`; never `Text('🔥 …')`. Icons come only from `LammaIcons`
  (`lib/core/theme/lamma_icons.dart`, generated by `tool/icons/build_icons.py`; add a row there and
  rerun), never Material `Icons.*`. Only arrows and carets mirror in RTL. New emoji need
  `python3 tool/emoji/build_emoji_art.py --scan`; a looping one goes in the manifest's `animated`
  list (Fluent animated set, played only when `MotionScale.decor`). The streak and the combo
  are the animated cat 🐈, not 🔥; a difficulty level is a `LevelMark` (steps, or a die for random),
  never a face; a server badge `icon` goes through `badgeArt`, since the shared
  catalogue keeps 🔥 and quiz content keeps its own 🔥. Numbers beside art use `LammaType.stat*` (tabular).
  Progress is `LammaProgressBar`, not a raw `LinearProgressIndicator`.
- Skills: `building-flutter-apps` and `flutter-ui` reference older Riverpod/go_router pins; this repo is on
  Riverpod 3 codegen (`@riverpod` only) and go_router 18 (plain `GoRoute`s over the `Routes` constants). Follow the repo, not the pin.
- **Branches: work goes to `testing`; `main` is store releases** (`.github/workflows/ci.yml`;
  `docs/RELEASE.md`, "Store builds from CI"). A push to `testing` sends a test build to TestFlight
  (`internal`) and Google Play internal testing; a push to `main` submits to App Store review
  (released once approved) and Google Play production, while the repository variable
  `RELEASE_FROM_MAIN` is `true`. So never push work straight to `main`: push it to `testing`, and
  move `main` with a pull request from `testing` only when asked to release. The version and build
  number come from the stores (`tool/release/release_plan.mjs`), not from `pubspec.yaml`, which is
  raised only for a bigger step (1.1.0). A release's own What's New goes in
  `release_notes/ar.txt` and `en.txt`. Signing is automatic on a Mac and manual in CI, through
  `ios/Flutter/Signing.xcconfig`, which only the job writes (gitignored); `aps-environment` in
  `Runner.entitlements` is the build setting `APS_ENVIRONMENT`. The Apple keys live in the GitHub
  environment `testflight`, the Android ones in `google-play`.
- Commit only when asked. No AI attribution anywhere.
