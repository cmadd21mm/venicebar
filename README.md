# VeniceBar

**Check DIEM between calls.** Follow your Venice balance, net consumption and next reset without leaving the Mac menu bar.

[**View the Mac walkthrough →**](https://cmadd21mm.github.io/venicebar/) · [All tools](https://cmadd21mm.github.io/)

**macOS 14+** · SwiftUI · Includes an offline sample mode

![VeniceBar walkthrough with sample data](demo.gif)

**Try this** — Choose **Try sample**. Connecting with a dedicated Venice inference key starts a new baseline. Other activity and credits can change net usage.

[View a still screenshot](preview.png)

## Build and launch

Use a Mac with recent Xcode command line tools and the macOS SDK.

```sh
git clone https://github.com/cmadd21mm/venicebar.git
cd venicebar
bash build.sh
open .build/VeniceBar.app
```

The script runs fixture tests, builds the menu bar app for your Mac and signs it locally. Look for the sun icon in the menu bar. The app has no Dock window. This source build is ad hoc signed and unnotarized.

## Check your balance

Select **Try sample** to explore without credentials. To connect, enter a dedicated Venice inference key that can read [rate limits](https://docs.venice.ai/api-reference/endpoint/api_keys/rate_limits). The app sends a read-only request to `api.venice.ai` on connection, every two minutes and when you refresh.

The menu bar shows the latest DIEM balance. The panel shows a countdown and the reset in your local time zone. Net usage equals the first balance observed this epoch minus the most recent balance. If the balance rises, net usage can be negative. The baseline starts over on a new epoch, reconnect or restart.

For example, connecting at 10 DIEM and later seeing 7.36 DIEM shows 2.64 DIEM used. This includes activity from other clients and any credits. It cannot identify which application consumed DIEM.

### Key handling

The app holds the key in memory during the session. It uses an ephemeral HTTPS session and rejects redirects. Disconnect or quit to clear the connection. A failed refresh flags an older reading with an exclamation mark and discards expired readings on failure. The app sends no inference requests and cannot change spending limits.

## Related tools

[MenuMeter](https://github.com/cmadd21mm/menumeter) · [AntScope](https://github.com/cmadd21mm/antscope)

If VeniceBar helped you, consider starring this repository so others can find it.

## Contributing

Bug reports are welcome. Include your macOS version, steps to reproduce and a small synthetic example. Keep credentials and personal data out of issues. Include a regression test with behavior changes.

[MIT license](LICENSE)
