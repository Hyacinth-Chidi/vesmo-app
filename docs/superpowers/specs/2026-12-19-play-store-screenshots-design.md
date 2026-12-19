# Play Store screenshots and the app logo on the SIM card: design

Date: 2026-12-19. Approved by the owner ("yes build it") after reviewing the mock-ups in the visual companion.

## Why

The Play listing needs graphics before it can go live: phone screenshots (Google needs at least two and suggests four or more) and a 1024 × 500 feature graphic. The owner wants them professional and eye-catching, showing the real app with each app's real logo.

## What the owner decided

- **Direction A** of the three shown: a short headline above the real app on black, with the phone running off the bottom edge.
- **Real logos.** Every app shown has its real logo: the tile the server already sends the app (the Simple Icons mark on a tinted tile, or the admin's upload).
- **The SIM card** on the number screen shows the app's logo at the right end of the card, with the country's flag as a badge on the logo's top-right corner. This is a real change to the app, not only to the screenshots.
- **Six screenshots**, in this order, with the owner's captions:
  1. Number screen, TikTok in the United States: "Receive SMS codes online" / "Get a virtual number, keep yours private"
  2. Home: "1,300+ apps and websites" / "Find the app you're signing up for"
  3. WhatsApp's country list: "Numbers from 140+ countries" / "Compare success rates and prices"
  4. My numbers: "No code? We refund your vCredits" / "A number that never gets a code is refunded"
  5. Wallet: "Easy top-up" / "Top up vCredits and use them on any app"
  6. Support chat (last): "We're here to help" / "Message support right from the app"
- **Feature graphic:** the Vesmo logo, "Receive SMS codes online", "Virtual numbers for 1,300+ apps", and the phone showing the number screen.

## Approaches considered

- **A: headline and phone (chosen).** The easiest to read in search results and the safest with Google's review. It's also the most common style.
- **B: the silver SIM running across the first two screenshots.** The most eye-catching option, but the first screenshot would show no phone.
- **C: one giant silver number per screenshot.** Bold, but it relies on the numbers alone to carry the message.

## Goals, non-goals, anti-goals

- **Goals:**
  - six screenshots at 1080 × 1920 and the feature graphic at 1024 × 500, each a 24-bit PNG without alpha and under 8 MB (Google's limits);
  - all of them drawn from the real app code;
  - the card change shipped in the app.
- **Non-goals:**
  - the website's number card;
  - the two green labels ("waiting for a code", "Refunded"), which stay as they are;
  - full-colour logos. The owner can upload those for each app in the admin panel, under Pricing, and the app and the screenshots then use them.
- **Anti-goals:**
  - a screenshot showing something the app doesn't do;
  - real people's phone numbers. The demo numbers use ranges set aside for fiction: +1 xxx 555 01xx and +44 7700 900xxx;
  - claims about delivery time or store ranking.

## How it works

- **Server.** Every order reply gains `country_iso`. It's the two-letter code from the catalogue's countries table, the same value the country list already sends, or "" when the country isn't in that table.
- **App: the order.** `Order.countryIso` reads the code. It defaults to "" and is kept in the saved offline copy.
- **App: the card.**
  - The card puts the app's logo tile (44 dp, the same tile used everywhere else) at the right end of the chip's row.
  - The round flag (20 dp, in a 2 dp silver ring) sits over the logo's top-right corner. There's no flag when the code is "".
  - While a number waits for its code, the countdown sits just left of the logo.
  - Screen readers skip the logo and flag, because the line under the number already names the app and the country.
- **Screenshots.**
  - A render test in `vesmo-app/store/` draws the six screens from the real app, with fictional demo data and the logos saved from the server.
  - An HTML page lays out the frames and the feature graphic.
  - A script exports them with headless Chrome and saves them as 24-bit PNGs.
  - The finished images live in `vesmo-app/store/out/` and are copied to the Desktop for upload.

## Calls I made (the owner can correct them)

- **Sizes:** a 44 dp logo, and a 20 dp flag badge in a 2 dp silver ring (#EDEDED).
- **The countdown** sits left of the logo.
- **The flag is left out** when the country's code isn't known.
- **The support screenshot** uses a shorter screen (1080 × 1840), so the whole chat shows above the frame's bottom edge.
- **The images live in `vesmo-app/store/`**, not in `vesmo/brand/play-store` as first mentioned. That way one script regenerates them next to the code they're drawn from.
