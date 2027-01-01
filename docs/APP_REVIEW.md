# App Review notes

What App Review asked for on the first submission (Guideline 2.1, information needed), and the
answer. Apple asks for the same text in **App Store Connect → the version → App Review
Information → Notes**, so it is kept here for every later submission: update it when a feature,
a service or a flag changes.

## Before sending

1. **Build.** Upload a build with in-room report and block (contracts 0.28.0) and submit that
   one: the recording has to show it.
2. **Demo account.** Create one on production from the app (welcome → email → sign up), with a
   name such as «App Review». Put its email and password in **App Review Information → Sign-In
   Information**, and nowhere in this file or in the repo.
3. **Recording.** Record on a physical iPhone running the latest iOS, starting from the home
   screen, following the shot list below. A second phone (or a simulator) signed in as a guest
   joins the room so that someone can be reported and blocked. Upload the video (App Store
   Connect accepts it as an attachment to the reply), or link it as an unlisted video.
4. Paste **The reply** below into the reply in App Store Connect, and again into **Notes**.

## Recording shot list

1. Launch Lamma from the home screen; the intro pages; pick a look.
2. On the intro's last page, type a name and start as a guest; play today's Daily Dose quiz.
3. Open sign-in from the profile tab → create an account with email (show the emailed code
   step), then log out from Settings.
4. Log in again with the demo account's email and password.
5. Party side → open a public room. The second device joins it.
6. Tap the other player: **Report** (pick a reason, send), then **Block** → confirm. Their video
   tile goes. The second device then tries to join a room the demo account is in and cannot.
7. Open a quiz page: report the quiz (⋮ → Report) and report a comment.
8. Settings → **Blocked people** → **Unblock**.
9. Settings → **Delete account** → type the confirmation phrase → the account is deleted and the
   app returns to the welcome screen.

From the first build with nearby rooms, film this before step 9, with both phones in the picture:
the demo account creates a room and turns on **Show this room to people nearby** under the code
(the Bluetooth question comes up); on the second phone, party side → **Rooms near you** → **Look
near me** → allow → the room shows → **Join**.

## The reply

> **1. Screen recording.** Attached (or: <link>). It starts at launch and shows guest play,
> sign-up, login, reporting and blocking another player in a room, reporting a quiz and a comment,
> unblocking, and account deletion, on an iPhone running the latest iOS.
>
> **2. Purpose and audience.** Lamma (لمّة) is an ad-free trivia game in Arabic, mostly in the
> Egyptian dialect, for friends and families. People play a short quiz on their own every day, or
> gather in a room, each on their own phone, where one of them hosts and judges the answers. It
> gives Arabic speakers a party game in their own language and culture (films, songs, football,
> geography, history, food), and a daily habit with streaks, levels and a weekly league. No account
> is needed to start.
>
> **3. Accessing the app.** Every feature works without signing in: on the last intro page, type
> a name and tap to start as a guest. Signing in is optional; a demo account is in the Sign-In
> Information fields (email and password). Rooms need a second person: a second device can join as
> a guest from the room's code or from the public rooms list. Report and block are on another
> player's row in the room (tap it) and on their video tile; the blocked list is in Settings →
> Blocked people; account deletion is in Settings → Delete account.
>
> **Bluetooth.** Used for one thing: friends sitting together join a room without typing its code.
> The phone that made the room broadcasts the room's six-digit code, and a friend's phone that is
> looking shows the room with a Join button. The app asks for Bluetooth only when the player turns
> on "Show this room to people nearby" in a room, or taps "Look near me" in "Rooms near you" on the
> party side of Home. The broadcast holds the code and nothing about the person or the phone, it
> works only while the app is on screen (no background mode on iPhone), and it is never used for
> location or tracking. Without the permission everything works the same: the code is typed. It
> takes two phones to see; a simulator has no Bluetooth.
>
> **4. External services.**
> - Lamma's own backend (api.lamma.archeticto.com): accounts, quizzes, rooms, scores.
> - Sign in with Apple and Google Sign-In: optional sign-in.
> - Firebase Analytics, Crashlytics and Cloud Messaging (Google): usage counts without
>   advertising, crash reports, and push notifications.
> - LiveKit: voice and video calls inside a room, only when the player turns them on.
> - Anthropic's Claude API: helps people draft quizzes in the studio, checks quizzes before they
>   are published, reads handwritten answers, settles disputed answers and writes the host's lines.
> - Microsoft Azure Speech: the host's spoken lines, and voice answers when the iPhone's own
>   speech recognition cannot be used.
> - Resend: the emails with sign-in codes.
>
> **5. Regions.** The app works the same in every region: same features, same content. Its
> interface is in Arabic and English, and its content is mostly in Arabic.
>
> **6. Regulated industry or protected material.** Lamma is not in a regulated industry. Questions
> mention films, songs, football clubs and public figures as trivia facts, with short, well-known
> quotes. Pictures come from Wikimedia Commons under free licences (Creative Commons or public
> domain) and show their credit where the licence asks for it. A quiz a player publishes is
> checked before it is listed, and anyone can report it afterwards.
>
> **7. In-App Purchase.** None in this version. There is no paid content or feature and no
> purchase screen.
>
> **User-generated content.** Players can report a quiz, a comment, a player's profile, a player
> in a room, a room, and a drawing made in a room's drawing game (the flag on the drawing; a copy
> of it goes with the report); reports reach our moderation queue. Players can block anyone they meet
> in a room or among their friends: a blocked person drops out of their calls at once, and the two
> are not put in the same room again. Hosts can mute, take out of the call, or remove a player.
> Contact: support@lamma.archeticto.com.

## When something paid is switched on

Answer 7 above is true only while every paid switch is off (`subscription`, `payment_revenuecat`,
`game_sets`, `occasion_kit`). Before one of them is turned on for everyone, send Apple the build
with the products attached to it, and use this in place of answer 7. Take out what is not on sale.

> **7. In-App Purchase.** The app is free and has no ads. Everything paid is bought with Apple's
> In-App Purchase, through RevenueCat (Apple's receipt is checked by RevenueCat and by our
> server):
>
> - Lamma Pro, a subscription by the month or the year, and the gathering pass for 3, 7 or 14 days,
>   which is paid once and does not renew. Both open the same things: premium question packs, extra
>   sets of pictures and words for some games, and larger rooms. When the host of a room has one,
>   everyone in that room plays the premium packs with them.
> - The occasion kit, paid once for one private pack: a room that plays it shows the name and the
>   picture of the person whose day it is. The picture is seen only by the people in that room and
>   is deleted with the pack.
>
> To see them: Profile, Settings, Plans; the occasion kit is in My packs. "Restore purchases" is on
> the Plans page. Coins in the app are earned by playing and are not sold; they buy a picture
> frame, a tablecloth for the host's rooms and a winner's animation. Nothing is random and nothing
> can be cashed out.

The same day, check the other answers: RevenueCat joins the list of services, and the privacy
labels in App Store Connect say that purchases are collected and linked to the player. In Play
Console, the data safety form and "contains in-app purchases" change too.

## Nearby rooms and the store forms

Nearby rooms collect no new kind of data: the code heard is looked up on our server exactly as a
typed code is.

- **App Store Connect, privacy labels:** no change.
- **Play Console, data safety:** no change, and "location" stays not collected. The app declares
  `ACCESS_FINE_LOCATION` for Android 11 and older only (`maxSdkVersion` 30), because those versions
  let no app scan for Bluetooth without it; `BLUETOOTH_SCAN` is declared `neverForLocation`. If
  Play asks why the permission is there, that is the answer.
- **Privacy page** (in the backend, `src/app-link/app-link.legal.ts`): it says nothing of Bluetooth
  yet. Proposed for "Voice, camera and pictures":
  - English: "If you allow Bluetooth, the phone of whoever made a room broadcasts the room's code to
    phones nearby, and your phone can listen for such codes so you can join without typing one. The
    broadcast holds only the room's code, and we do not use Bluetooth to know where you are."
  - Arabic: «لو سمحت بالبلوتوث، موبايل اللي عمل الروم بيبعت كود الروم للموبايلات اللي جنبه، وموبايلك
    يقدر يسمع الأكواد دي عشان تدخل من غير ما تكتب كود. اللي بيتبعت هو كود الروم بس، ومش بنستخدم
    البلوتوث عشان نعرف مكانك.»
