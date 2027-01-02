# Lyricars

A personal iPhone app for Lucas. While Apple Music plays in the car, the current lyric line and the next line show on the Lock Screen, in the Dynamic Island, and on the CarPlay Dashboard.

This is a sideloaded personal app. It is not an App Store app, and it is not a CarPlay audio app.

## Why it is built this way

Apple’s CarPlay Developer Guide says CarPlay audio apps must never show song lyrics. Since iOS 26, CarPlay can show iPhone widgets and Live Activities, even when the app itself is not a CarPlay app. This project uses that surface.

A Live Activity cannot read the music player or fetch lyrics by itself. Something has to update it. A free Apple ID cannot use push notifications, so this app updates the Live Activity locally.

To keep doing that after the iPhone locks, the app plays a silent audio loop and turns on the Audio background mode. The audio session mixes with the music app, so the music keeps playing. The tradeoff is extra battery use, and iOS may show that Lyricars is using audio. Background tasks are not reliable enough for line-by-line lyrics, so they are not used.

Audio alone is not enough on a real iPhone: iOS can [refuse Live Activity updates](https://developer.apple.com/forums/thread/748569) from an app that stays awake only by playing audio. So the app also uses location while a session runs. It ignores every position, and saves and sends none. iOS asks for permission the first time and shows that Lyricars is using location.

Between checks of the music player, the app estimates the song position from the last known position and the clock. It checks Apple Music twice a second and Spotify about every 2.5 seconds.

## What you need

- A Mac with Xcode that can build for iOS 26 or later. This project was built with Xcode 27.2.
- An iPhone on iOS 26 or later.
- A car or head unit with CarPlay.
- A free Apple ID is enough. You do not need the paid Apple Developer Program.
- Songs played in Apple’s Music app. The app reads them on the iPhone, with no account setup or Client ID.
- Only if you switch the app back to Spotify: a Spotify account. Spotify’s developer rules require the owner of a personal developer app to have Spotify Premium. Reading what is playing does not control playback, but a personal developer app can be refused if the owner is not Premium.
- About 15 minutes for the first setup.

Free signing limits, from Apple:

- The installed app stops opening after 7 days. Plug the iPhone into the Mac and run it from Xcode again.
- A free account can keep up to 3 apps on the phone and up to 10 App IDs. This project uses 2 App IDs: the app and its widget / Live Activity extension.
- Push notifications are not available on a free account. This app does not use them.
- Apple’s current capability list includes App Groups, Background Modes, and Keychain Sharing for a free Apple Developer account. This app uses one App Group so the CarPlay widget can read the latest lyric lines. Live Activities themselves do not need the App Group. If Xcode says your Personal Team cannot use App Groups, see [If signing complains about App Groups](#if-signing-complains-about-app-groups).

## 1. Create the Spotify developer app (Spotify only)

Skip this step with Apple Music, which is what the app uses now. To use Spotify instead, replace `AppleMusicConnector()` with `SpotifyConnector()` in `CarPlayLyrics/CarPlayLyricsApp.swift`.

1. Open [https://developer.spotify.com/dashboard](https://developer.spotify.com/dashboard) and log in with the Spotify account you use in the car.
2. Accept the developer terms if Spotify asks.
3. Create an app.
   - App name: `Lyricars` (any name is fine).
   - App description: `Personal lyrics display`.
   - Redirect URI: `carplaylyrics://callback`
   - Which API: Web API.
4. Save.
5. Open the app’s settings and copy the **Client ID**. Do not copy or paste the Client Secret. This app never uses the secret.
6. Confirm the redirect URI is exactly `carplaylyrics://callback`, with no trailing slash and no extra spaces.
7. You are the app owner, so you do not need to add yourself on User Management. Anyone else would have to be added there, and a personal app allows only a few extra users.

The Client ID is not a password. The app stores your Spotify login tokens in the iPhone Keychain.

## 2. Open the project in Xcode

1. Copy this folder onto the Mac if it is not already there.
2. Open `CarPlayLyrics.xcodeproj` in Xcode. Open the `.xcodeproj`, not a single Swift file.
3. If Xcode asks to trust or enable the project, allow it.

Optional: you can paste the Client ID into `CarPlayLyrics/SpotifyConfig.plist` under `ClientID`. Leaving it empty is fine. The app also has a Settings field, and the Settings field wins if both are filled in.

Leave the redirect URI as `carplaylyrics://callback` unless you also change the URL scheme in `CarPlayLyrics/Info.plist` and in the Spotify dashboard. All three must match exactly.

## 3. Set your free Personal Team

The bundle IDs in this project are:

- App: `com.lucas.carplaylyrics`
- Widget and Live Activity: `com.lucas.carplaylyrics.widget`
- App Group: `group.com.lucas.carplaylyrics`

You can keep these. If Xcode says a bundle ID is unavailable, change them to something unique that still uses your name, for example `com.yourname.carplaylyrics` and `com.yourname.carplaylyrics.widget`. If you change the bundle IDs, also change the App Group in all three places:

- `CarPlayLyrics/CarPlayLyrics.entitlements`
- `CarPlayLyricsWidget/CarPlayLyricsWidget.entitlements`
- `appGroupID` in `Shared/AppConfig.swift`

Then, in Xcode:

1. Click the blue **CarPlayLyrics** project in the left sidebar.
2. Select the **CarPlayLyrics** target.
3. Open **Signing & Capabilities**.
4. Check **Automatically manage signing**.
5. Under **Team**, choose your name with **Personal Team**.
6. Select the **CarPlayLyricsWidget** target and choose the same Personal Team.
7. If Xcode asks you to register a device or enable a capability, accept.

You do not need to turn on Push Notifications, iCloud, or Sign in with Apple.

## 4. Run it on your iPhone

1. Connect the iPhone to the Mac with a cable. Unlock the phone and tap **Trust** if asked.
2. On the iPhone, if this is the first time you have installed a development app: **Settings → Privacy & Security → Developer Mode**. Turn Developer Mode on and restart if the phone asks.
3. In Xcode, pick your iPhone in the device menu at the top, next to the scheme **CarPlayLyrics**.
4. Press the Run button (the triangle) or **Product → Run**.
5. The first launch may be blocked. On the iPhone open **Settings → General → VPN & Device Management**, tap your Apple ID, and tap **Trust**.
6. Open **Lyricars** on the iPhone.

In the app:

1. Tap **Connect Apple Music** and allow access.
2. Play a song in the Music app. The phone screen should show the timed lyrics.
3. Tap **Start CarPlay lyrics** before you drive. Choose **Allow While Using App** when iOS asks about location. Leave that session running. You can lock the iPhone.

With Spotify, first open **Settings**, paste the Client ID, leave the redirect URI as `carplaylyrics://callback`, and tap **Done**. Then tap **Sign in with Spotify**.

To change how big the lyrics are on CarPlay, open **Settings** in the app and tap or drag to a font size from 10 to 26 points. Smaller text shows more lines of the song at once.

The app is in English and Brazilian Portuguese, and follows the language of the iPhone. To use the other one, open **iPhone Settings → Apps → Lyricars → Language**. The texts are in `Shared/Localizable.xcstrings`. Add every new text there.

If the lyrics of one song are early or late, tap the small flag above them while the song plays, then tap **Earlier** or **Later**. The app remembers this for that song. An orange flag with "Timing may be off" means the lyrics came from an entry with another version name or length. If most songs are off, change the default in Settings. A song with its own timing ignores the default.

## 5. Show the lyrics on CarPlay

Do this once, while parked:

1. Connect the iPhone to CarPlay, wired or wireless, and wait until CarPlay is on the car screen.
2. On the iPhone, open **Settings → General → CarPlay**.
3. Tap your car.
4. On the CarPlay screen itself, open **Settings** and turn on **Live Activities**. While it is off, CarPlay hides the lyrics.
5. Tap **Widgets**, add **Lyricars**, and place it where you can glance at it.
6. On the iPhone, open **Settings → Lyricars** and make sure **Live Activities** is on.

Then play music and start the CarPlay lyrics session on the iPhone. The Live Activity appears on the CarPlay Dashboard by itself. If the Dashboard is not on screen, CarPlay may show the update as a banner. The widget is the extra small tile next to the map. The Live Activity is the one that stays in time with the song. Apple fixes its size, so on CarPlay it shows only the current line, as large as fits. The widget can lag, because iOS decides how often a widget redraws.

To see lyrics beside Waze or another navigation app, stay on the CarPlay Dashboard, where the map and the Live Activity share the screen. When the navigation app fills the screen, CarPlay does not keep the lyrics on it.

The lyrics pause when the music pauses, and they follow a skip to the next song.

## 6. Reinstall every 7 days

A free Apple ID signs the app for 7 days. After that, Lyricars will not open, and it cannot start a Live Activity.

To renew it:

1. Connect the iPhone to the Mac.
2. Open `CarPlayLyrics.xcodeproj`.
3. Choose your iPhone and press Run.

You do not need to sign in to Spotify again unless you deleted the app or Spotify revoked access. Spotify refresh tokens for a personal developer app last about 6 months. After that, sign in again.

Reinstalling before day 7 does not always start a fresh 7 days from the new install. Plan on running it from Xcode once a week.

## Known limitations

- CarPlay itself is not verified from this Mac build. The Live Activity and widget are built for the iOS 26 CarPlay surfaces, but the car screen, wireless delay, and Dashboard layout need a real iPhone and a real CarPlay connection.
- Songs in the Music app without a title, and songs shared from another device, cannot be read.
- Spotify login, currently-playing updates, and token refresh need your Client ID and your Spotify account. Those calls were not exercised here.
- When LRCLIB does not have a song, the app asks [LRCMux](https://lrcmux.dev), an unofficial free service that searches several lyrics sites. It gets the song title, main artist and length. It may stop working at any time. To leave it out, use `LRCLIBClient()` without `fallback:` in `CarPlayLyrics/CarPlayLyricsApp.swift`.
- Without internet, only saved lyrics show. Songs you play are saved, and turning on **Settings → Save lyrics of downloaded songs** saves the rest before a trip. It is off at first. The app keeps lyrics for the 5,000 songs used most recently.
- LRCLIB is a free community lyrics database. If the full song name finds nothing, the app searches again without guest artists, and accepts only the same title, main artist and length. Some songs have no lyrics, some have only untimed lyrics, and a radio edit can match the wrong version. Untimed lyrics show on the phone with a clear “No synced lyrics” state and do not pretend to follow the song.
- Without location access, lyrics can freeze while another app is open on the iPhone.
- The silent audio session is part of what keeps updates alive while the phone is locked. If iOS stops that audio, lyric updates stop until you open the app again. A phone call or another audio interruption can pause it; the app tries to start the silent loop again when the interruption ends.
- A Live Activity can stay active for up to 8 hours. If a drive runs longer, open the app and start the session again.
- Lock Screen and CarPlay Live Activities need Live Activities turned on for this app.
- The CarPlay widget depends on the App Group. The Live Activity does not.
- Spotify can rate-limit or quota-limit a personal developer app. The app waits when Spotify asks it to, and it checks about every 2.5 seconds while a song is playing.
- Podcasts and non-track items are ignored.
- This app only reads the music player. It does not play, pause, or skip songs.
- Free provisioning cannot use push updates, so there is no server and no remote refresh.

## If signing complains about App Groups

Live Activities still work without the App Group. The widget will not be able to read the current lyric lines.

1. Select the **CarPlayLyrics** target → **Signing & Capabilities**.
2. Remove the **App Groups** capability.
3. Do the same for **CarPlayLyricsWidget**.
4. Run again.

The Dashboard Live Activity remains the surface to use in the car.

## If Spotify sign-in fails

- `INVALID_CLIENT` or an invalid redirect URI means the dashboard URI and the app URI are not exactly the same.
- A 403 after a successful login usually means the developer-app owner needs Spotify Premium, or the Spotify account is not the owner of that developer app.
- If the browser never returns to the app, confirm `carplaylyrics` is still the URL scheme in `CarPlayLyrics/Info.plist`.

## Project layout

- `CarPlayLyrics/` — iPhone app: music connection, lyrics screen, session button.
  - `Ports/` — what the app needs from any music player (`MusicConnector`) and any lyrics service (`LyricsProviding`).
  - `Session/` — the main logic. It uses only the ports, so it does not know about Spotify.
  - `AppleMusic/`, `Spotify/` and `Lyrics/` — the connectors behind those ports.
- `CarPlayLyricsWidget/` — Live Activity and the small CarPlay / Home Screen widget.
- `Shared/` — LRC parser, lyric timing, and the Live Activity data.
- `CarPlayLyricsTests/` — unit tests for lyrics parsing and timing, Spotify tokens, lyrics lookup, song changes, and the session. They use made-up responses, never the real services.
- `CarPlayLyrics.xcodeproj` — open this in Xcode.

### Add another music player

1. Write a type that conforms to `MusicConnector`. Follow `AppleMusicConnector` for a player on the iPhone, or `SpotifyConnector` for a web service.
2. Make its errors conform to `ServiceError`, so the app knows when to wait or ask for a new sign-in.
3. Pass it to the session in `CarPlayLyricsApp.swift`, the only place that chooses a player.

The app uses one player at a time, and it has no screen to choose between players yet. The Settings screen shows Spotify's Client ID and redirect URI only when the app uses Spotify.

### Try it without a music app

Debug builds include a demo player that needs no account or Client ID. It makes no sound. It starts the CarPlay session by itself and repeats 90 seconds of numbered lines with a skip and a pause.

In Xcode, add `-demo` under **Product → Scheme → Edit Scheme → Run → Arguments**, or launch an installed build from Terminal:

```bash
xcrun simctl launch booted com.lucas.carplaylyrics -demo
xcrun devicectl device process launch --device <device> com.lucas.carplaylyrics -- -demo
```

The iPhone simulator shows the app and the Lock Screen. To see CarPlay without a car, connect a real iPhone to the Mac and use Apple's [CarPlay Simulator](https://developer.apple.com/documentation/carplay/testing-your-app-in-carplay-simulator). The demo does not check timing against real music.

To run the unit tests on a Mac with Xcode:

```bash
xcodebuild test -project CarPlayLyrics.xcodeproj -scheme CarPlayLyrics -destination 'platform=iOS Simulator,name=iPhone 16'
```

Use a simulator name that exists on that Mac. `xcrun simctl list devices available` lists them.

GitHub also builds the app and runs these tests on every pull request (`.github/workflows/ci.yml`). It needs no Apple account or certificate.
