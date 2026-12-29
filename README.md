# VeniceBar

A macOS menu bar reading of the DIEM balance returned by Venice, with the next reset in local time.

<img src="preview.png" width="400" alt="VeniceBar sample showing the lagoon, DIEM balance and reset countdown">

[Download VeniceBar for Apple silicon](https://github.com/cmadd21mm/venicebar/releases/latest/download/VeniceBar-arm64.zip) · [SHA-256](https://github.com/cmadd21mm/venicebar/releases/latest/download/SHA256SUMS)

The ZIP requires macOS 14 or newer. It is ad hoc signed and unnotarized. macOS may block the download. With both files in the same directory, check the archive with shasum -a 256 -c SHA256SUMS. Alternatively use the local build below. The repository also includes an Apple silicon [Homebrew cask](Casks/venicebar.rb).

~~~sh
brew tap cmadd21mm/venicebar https://github.com/cmadd21mm/venicebar
brew install --cask cmadd21mm/venicebar/venicebar
~~~

## Balance history

The chart shows up to seven days in the current session. Disconnecting or quitting clears readings. After ten minutes of declining balance within an epoch, the panel estimates depletion from up to 31 recent readings, only if that estimate comes before reset. A credit or gap over ten minutes restarts the estimate. Failed refreshes hide it.

Preferences include icon-only mode and an optional login item. Move the app into Applications first. Launching does not retrieve a key automatically.

## How to read the change

The first successful reading sets the baseline. Start at 10 DIEM and a later reading of 7.36 shows **2.6400 lower**. If the balance rises to 11, the panel shows **1.0000 higher**. Other clients and credits affect this number. It cannot measure a single app’s consumption.

The baseline starts over on reconnect, restart or a new epoch. At the reset the app drops the expired reading and requests a fresh one. An exclamation mark flags an older reading after a failed refresh.

## Low-balance alerts

After connecting, enter a positive DIEM threshold and choose **Enable**. Only then does the app ask macOS for notification permission. The first valid reading establishes the starting side of the threshold. At 7 DIEM, the sequence 10 → 7 → 6 triggers one local notification. A credit to 11 rearms it. A later drop to 7 triggers another. The notification omits the balance.

Only successful readings in the same epoch count. Changes between polls can be missed. A reset starts a new comparison. Disconnecting or quitting disables alerts. On a failed refresh the panel labels the last successful amount and time, even if that reading has expired.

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

By default the key stays in memory for the session. To save it, explicitly select Keychain before connecting. Use saved key retrieves it on demand. Forget saved key removes it after confirmation. Disconnecting leaves a saved key in Keychain. Ad hoc rebuilds can prompt macOS for access again. The app rejects redirects. Disconnect or quit to clear the connection. VeniceBar sends no inference requests.
