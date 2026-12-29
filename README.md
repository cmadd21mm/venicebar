# VeniceBar

A macOS menu bar reading of the DIEM balance returned by Venice, with the next reset in local time.

<img src="preview.png" width="400" alt="VeniceBar sample showing the lagoon, DIEM balance and reset countdown">

## How to read the change

The first successful reading sets the baseline. Start at 10 DIEM and a later reading of 7.36 shows **2.6400 lower**. If the balance rises to 11, the panel shows **1.0000 higher**. Other clients and credits affect this number. It cannot measure a single app’s consumption.

The baseline starts over on reconnect, restart or a new epoch. At the reset the app drops the expired reading and requests a fresh one. An exclamation mark flags an older reading after a failed refresh.

## Build and launch

Requires macOS 14+ and Xcode command line tools.

```sh
git clone https://github.com/cmadd21mm/venicebar.git
cd venicebar
bash build.sh
open .build/VeniceBar.app
```

The script runs fixture tests, builds the menu bar app for your Mac and signs it locally. Look for the sun icon in the menu bar. The app has no Dock window. This source build is ad hoc signed and unnotarized.

Select **Try sample** to explore without credentials. To connect, enter a dedicated Venice inference key that can read [rate limits](https://docs.venice.ai/api-reference/endpoint/api_keys/rate_limits). The app sends a read-only request to `api.venice.ai` on connection, every two minutes and when you refresh.

The key stays in memory for the session. The app rejects redirects. Disconnect or quit to clear the connection. VeniceBar sends no inference requests.
