# Play Store images

The six phone screenshots and the feature graphic for the Google Play listing.

| File in `out/` | Size | Headline |
|---|---|---|
| `1-number.png` | 1080 × 1920 | Receive SMS codes online |
| `2-home.png` | 1080 × 1920 | 1,300+ apps and websites |
| `3-countries.png` | 1080 × 1920 | Numbers from 140+ countries |
| `4-numbers.png` | 1080 × 1920 | No code? We refund your vCredits |
| `5-wallet.png` | 1080 × 1920 | Easy top-up |
| `6-support.png` | 1080 × 1920 | We're here to help |
| `feature-graphic.png` | 1024 × 500 | Receive SMS codes online |
| `play-icon-512.png` | 512 × 512 | The app icon for the listing (Play rounds its corners) |

All are 24-bit PNGs without transparency, as Play requires. Upload them in Play Console under Grow users → Store presence → Main store listing: the screenshots under "Phone screenshots" in this order, the feature graphic under "Feature graphic", and the icon under "App icon".

The icon isn't made by `export.sh`: it's the same SIM card as the launcher icon (`assets/branding/`), drawn on black at 84% scale.

## How they're made

- `screens_test.dart` draws the app's real screens with made-up demo data into `screens/` (not kept in git). The phone numbers come from ranges set aside for fiction (+1 xxx 555 01xx, +44 7700 900xxx), so they belong to nobody.
- `logos/` holds the logo tiles the server sends the app (from Simple Icons). If you upload a new logo for one of these apps in the admin panel, save the new tile here too: `curl -o store/logos/tiktok.svg https://api.vesmo.techfamz.com/v1/logos/tiktok`.
- `frames.html` lays out the headlines and phones. Open it in Chrome to see every image at once.
- `export.sh` runs all of it and writes `out/`:

  ```bash
  bash store/export.sh
  ```

  It needs Flutter, Google Chrome and Python 3 with Pillow. Set `CHROME` or `PYTHON` if they aren't in the default places.

To change a headline, edit `frames.html` and run `export.sh` again. To change what a screen shows, edit the demo data in `screens_test.dart`.
