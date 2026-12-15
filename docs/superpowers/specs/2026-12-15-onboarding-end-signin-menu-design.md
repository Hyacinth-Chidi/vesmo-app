# Onboarding ending, Sign in, and the bottom menu: design

Approved by the owner on 2026-12-15, from the companion mockups
`onboarding-end.html` and `signin-and-menu.html`.

## What changes

- **The onboarding's last page** has one button, **Continue**. It leads to home, and after a short beat the sign-up sheet springs up over home, which dims and shrinks behind it.
  - "I have an account" and "Not now" move into the sheet. Swiping the sheet down also closes it.
  - The sheet appears only straight after onboarding.
- **Sign-in, sign-up, the email-code step and forgot-password** open as sheets everywhere, not as full pages. Their forms don't change.
- **Sign in, top right of home (signed out):** option A, a person icon in a silver ring. It sits where the avatar shows once signed in, and tapping it opens the sign-in sheet.
- **Bottom menu:** option B. A wide floating pill, 16 px from each edge and at most 420 px wide.
  - The open tab grows into a capsule showing its icon and name; the other tabs show only their icons.
  - The capsule springs across when you switch tabs.
  - **The capsule is today's dark grey highlight (#2C2C2C) with a white icon and label, not silver** (owner, 2026-12-15).
- **Empty catalogue:** home says "No apps to show yet — Numbers are on their way. Pull down to check again." instead of showing nothing.

## Later the same day (owner)

- **The home tab is called "Services"**, not "Numbers".
- **Switching tabs doesn't shake.** Only the tab you leave and the tab you tap change size, on a spring with no bounce.
- **Skeletons replace the loading spinners**, with the same silver sweep as the admin panel.
- **Toasts: option A** (`toast.html`). A dark pill drops from under the status bar, and you can flick it away. Every short message uses it, and the grey Android snackbar is gone.
  - **No green** anywhere in toasts. A success tick is black and white (a white circle with a black tick). Errors are red, notices grey.
  - **No connection:** the message is a toast, and the screen keeps only "Try again".
