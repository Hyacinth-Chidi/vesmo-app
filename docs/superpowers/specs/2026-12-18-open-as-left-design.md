# Open the app as it was left, even offline: design

Date: 2026-12-18. The owner approved this in chat.

## Why

Opening the app with no connection showed the signed-out home ("Sign in") until the server answered. With no connection at all, it stayed signed out for the whole visit, even though the sign-in was still saved. Every tab also loaded from the server on each visit. The owner said this "makes it feel like a website". An app should open to the state it was left in, profile included, and update itself once it can.

## How it works today

- `SessionController.restore()` reads the saved refresh token, then asks the server for new tokens and the profile.
- Until the server answers, the session counts as signed out. When the request fails for lack of a connection, it stays signed out and keeps the token for the next launch.
- No profile or screen data is saved on the phone.
- The screens (Home, My numbers, the number screen, Wallet) start empty and show skeletons until the server answers. With no connection they show `ErrorView`: a toast, then a retry when the connection comes back or after 10 s.

## Goals

- Opening the app shows the last saved state at once, with or without a connection:
  - signed in, with the name and last balance;
  - the apps list;
  - My numbers, including each number's last code;
  - the Wallet's packs and history.
- Then everything refreshes from the server. When offline, the usual "Can't reach Vesmo" toast shows once, and the screens reload by themselves when the connection comes back, or after 10 s. These are the same rules `ErrorView` uses today.
- No flash of the signed-out home at launch. The saved state is read before the first frame, so the launch screen stays up meanwhile, for at most 2 s.
- Timers on active numbers keep counting down from the saved expiry time.

## Non-goals

- Doing things offline. Buying a number, topping up, signing in, cancelling and reporting still need the server, and say so as they do today.
- Saving other screens: a service's countries and prices, support conversations, payment status.

## Anti-goals

- One account's data must never show to another. The saved copy is wiped when you:
  - sign out;
  - delete the account;
  - have your sign-in refused;

  and it is replaced at every sign-in.
- Saved data must never be taken as current. Every launch and every visit refreshes it from the server.

## Approaches

1. **Save the sign-in and profile only.** You stay signed in offline, but the lists still show "no connection". It's smaller, but the app still feels like a website.
2. **Save the last copy of the main screens.** This is the one chosen: it is what the owner described.
3. **Save every server answer automatically,** with a cache under the API client. Rejected. It would serve stale answers as if fresh, such as "no code yet", and keeping accounts apart becomes harder.

## Decisions

- **Where the copy is kept:** in the phone's secure storage (`flutter_secure_storage`), next to the sign-in key, so it is encrypted. Keys start with `vesmo.snap.`. No new dependency.
- **What is saved:**
  - the profile;
  - the apps list (popular and all);
  - orders: the active ones plus the last 50 others;
  - the packs, with the country they were priced for;
  - the first page of the wallet history.
- **Launch with a token and a saved profile:** the app shows signed in at once, then checks with the server.
  - Offline, it stays signed in.
  - If the server refuses the sign-in, it signs out and wipes the copy.
- **Launch with a token but no saved profile** (the first launch after this update): offline, the signed-out look stays until the connection comes back. The app then restores the sign-in by itself, without a restart.
- **Packs saved for another country** (the "Country for prices" changed) are not shown.
- **A saved copy that can't be read** (from an older app version, or a phone restored from a backup) is ignored. The screen loads from the server as before.

## Left to the builder

Class and key names, and how the offline retry is shared with `ErrorView`.
