# Skyd

[日本語](README.md) · English

Ask Skydive to look something up on your Mac, then walk away. After **120 seconds** of waiting for your next instruction, Skyd turns off voice input. Your task keeps running.

Skyd is an unofficial Mac menu bar app for ChatGPT’s Skydive. Start voice input with a keyboard shortcut or a wake phrase. A color indicator shows you when to speak, even from across the room.

**[Download the latest release](https://github.com/azu/skyd/releases/latest)** · Apple silicon · macOS 26 or later

![Skyd shows the start of the countdown and 48 seconds remaining above, and work resuming and wake phrase detection below.](docs/images/skyd-states.png)

**Green (Listening)** means you can speak. The bright border shrinks clockwise as time runs out. **Blue (Working)** means Skydive is working. The timer pauses and resets to the full interval when Skydive is ready for your next instruction.

Skyd follows the language you choose in macOS. The interface supports English and Japanese. Changing the interface language keeps your wake phrases and shortcuts.

## Install Skyd

1. Connect a microphone and [set up Skydive](https://help.openai.com/en/articles/20001745-using-skydive-on-mac-and-windows).
2. Unzip **Skyd.zip** from the [latest release](https://github.com/azu/skyd/releases/latest). Move `Skyd.app` to the Applications folder in your home directory (`~/Applications`) and open it. If you’re updating, quit Skyd and move the old copy aside first.
3. Open **Skyd → Allow Accessibility…** in the menu bar. Grant Skyd permission to control Skydive. To start Skyd automatically, turn on Launch at Login.

**To upgrade from v0.2.0 or earlier**, quit Skyd and install the new app at the same path. Starting with v0.2.0, releases use a fixed self-signed certificate. You do not need to import a certificate or sign the app on your Mac. When switching from v0.1.2 or earlier or from a local build, check Accessibility, Microphone, and Speech Recognition permissions. macOS decides whether permissions carry over.

The app is not notarized. If macOS blocks it, see [Apple’s guide to opening apps safely](https://support.apple.com/en-us/102445).

<details>
<summary>Verify and install the ZIP in Terminal</summary>

For step 2, save `Skyd.zip` and `Skyd.zip.sha256` from the same release to `~/Downloads`. Only run this if you trust the source. It checks the ZIP’s checksum and removes the `com.apple.quarantine` attribute that macOS uses for first-launch checks from the extracted Skyd.app and its contents. It leaves other attributes intact and stops if Skyd is already installed. Continue with step 3 when Skyd opens.

```sh
(
  set -e
  cd "$HOME/Downloads"
  shasum -a 256 -c Skyd.zip.sha256
  app="$HOME/Applications/Skyd.app"
  if [ -e "$app" ] || [ -L "$app" ]; then
    echo "$app already exists. Quit Skyd and move the existing app elsewhere." >&2
    exit 1
  fi
  tmp=$(mktemp -d)
  ditto -x -k Skyd.zip "$tmp"
  xattr -rd com.apple.quarantine "$tmp/Skyd.app"
  mkdir -p "$HOME/Applications"
  mv "$tmp/Skyd.app" "$app"
  open "$app"
)
```

</details>

## Updates

Starting with v0.3.0, release builds use [Sparkle](https://sparkle-project.org/documentation/customization/) to check daily and download signed updates in the background. Updates normally install when you quit Skyd. **Muting voice keeps Skyd running.** Each Mac updates independently.

Use Check for Updates… in the menu bar to check now. Automatically Check for Updates and Automatically Install Updates are both on by default. Manual checks still work with automatic checks off. Network or signature failures leave the current version in place. Local builds and SkydPreview omit the update menu.

## Try the keyboard shortcuts

1. Press **⌃⌥S** (Control + Option + S) to start voice input. Wait for Starting to turn green and show Listening, then speak.
2. Press **⌃⌥D** to stop voice input while Skydive keeps working. Look for Voice Off and Task active.

When the countdown expires, Skyd uses the same Stop Voice action. This also works if you started voice input directly in Skydive. Quitting Skyd stops monitoring.

To try auto-stop, set Listening Time to 10 seconds in the menu bar and wait while the indicator is green.

## Settings

Open **Skyd → Settings…** from the menu bar. Changes made directly in the menu also appear here.

- **Show only a status icon** by choosing Icon Only under Corner Display. A green microphone means listening, a blue waveform means working, and a purple ear means waiting for a wake phrase. The icon has no text or digits. Turn off Screen Border to hide the border too.
- **Hide the border only while waiting for a wake phrase** by turning off Show Purple Border in Wake Standby. The green countdown border stays enabled.
- **Keep only the border** by choosing Hidden for Corner Display and leaving Screen Border on.
- **Hide all overlays** by choosing Hidden and turning Screen Border off. Auto-stop keeps working. Check the menu bar for status and warnings.

| Setting | Default | What it does |
| --- | --- | --- |
| Corner Display | Card | Choose Card, Icon Only, or Hidden. |
| Show Seconds Remaining | On | Shows the countdown digits on the card while listening. |
| Show Time Remaining on Screen Border | On | Controls all screen borders, including the purple one. |
| Show Purple Border in Wake Standby | On | Shows a steady purple border while waiting for a wake phrase. There is no countdown. |
| Large Display | Off | Enlarges the card or icon and thickens the border. |
| Position | Top right | Choose any of the four corners of the main display. |
| Start Voice | ⌃⌥S | Change the shortcut for starting voice input. |
| Mute Voice | ⌃⌥D | Change the shortcut for stopping voice input while a task continues. |
| Listening Time | 120 seconds | Sets the idle interval before voice input stops, from 1 to 3,600 seconds. |
| Reset Listening Time on Activity | All on | Choose Commands, Command Results, User Input, and Reasoning independently. Each new entry of a selected type restarts the countdown. |
| Use Wake Phrases | Off | Listens for the start phrase even when voice input is off. |
| Start Phrase | hey sky | Accepts up to 50 characters in English or Japanese. |
| Stop Phrase | goodbye sky | Up to 50 characters in English or Japanese. Mutes voice while tasks continue. |
| This Mac’s Role | Off | Choose Send on the controller and Receive on the other Mac. |
| Destination | Empty | Hostname or IP address of the receiving Mac. |
| Wake MAC Address | Empty | Optionally send a wake packet on the local LAN when starting voice. |
| Connection Key | Unset | Generate on the receiver, paste on the sender. Stored in Keychain. |
| Remote Start Phrase / Remote Stop Phrase | hey mini / goodbye mini | Choose phrases distinct from the local ones. |
| Port | 49573 | Use the same TCP port on both Macs. |
| Launch at Login | Off | Starts Skyd when you log in. |

For remote control, open Settings → Reset Listening Time on Activity on the Mac receiving voice commands. If the timer keeps restarting while idle, try turning off Reasoning first. With all four switches off, the timer still restarts when Skyd detects a change from Working to Listening.

### Change a shortcut

Under Settings… → Keyboard Shortcuts, click the current shortcut. Hold Control, Option, or Command and press a letter, a digit, Space, or F1–F12. You can also add Shift. Press Esc to cancel. If registration fails, the previous shortcut stays in place. Use the … menu beside either shortcut to disable it or restore the default.

## Start and stop by voice

Turn on Use Wake Phrases in the menu and grant microphone and speech recognition permissions. Wake phrases are off by default. The checkmark appears only after both permissions are granted. If you denied or revoked access, use Allow Microphone Access… or Allow Speech Recognition… in the menu or settings, grant access in System Settings, then turn wake phrases on again.

| Action | Phrase | Default shortcut | Remote command |
| --- | --- | --- | --- |
| Start voice input | hey sky | ⌃⌥S | `on` |
| Stop voice input only | goodbye sky | ⌃⌥D | `off` |
| Check status | None | Menu bar | `status` |

When you see Wake Standby, say “hey sky.” Wait for green before giving your instruction. Customize both phrases under Settings… → Wake Phrases. For example, set Stop Phrase to “mute sky” to mute voice with that phrase. [On-device recognition](https://developer.apple.com/documentation/speech/sfspeechrecognitionrequest/requiresondevicerecognition) must be available for en-US for English or ja-JP for Japanese.

With wake phrases enabled, Skyd uses the microphone even when Skydive voice input is off. Audio from a video can trigger a phrase. Skyd cannot hear you while your Mac sleeps.

## Troubleshooting

### Voice input stays on

Mute on Hold (Auto-stop Paused) means voice input is on but Skyd cannot tell whether Skydive is waiting. Unknown means Skyd cannot read the voice state. Check Skydive directly. Skyd reads the Session menu and indicators such as “Listening.” The Skydive version, interface language, or panel visibility can affect detection. Skyd also checks local history entry types, timestamps, and line numbers for recent activity. It does not record audio or collect the text of your requests.

### Wake phrases don’t work

If you see **Check Dictation and Siri settings**, check microphone and speech recognition permissions, then follow these steps.

1. Turn on [Dictation](https://support.apple.com/en-us/guide/mac-help/mh40584/27/mac/27) in System Settings → Keyboard. For the default phrases, check that you can dictate in English (US).
2. If Dictation is already on, check whether Siri is enabled in System Settings.
3. Skyd retries after about 30 seconds. With voice input off, look for Wake Standby.

If this persists or you see Retrying wake phrase recognition, check the last 10 minutes of logs on the Mac running Skyd.

```sh
/usr/bin/log show --last 10m --style compact --predicate 'subsystem == "com.github.azu.skyd" AND category == "Wake"'
```

`recognition` means speech recognition failed. `microphone` means the microphone failed to start. Look up `domain` and `code` in [Apple’s list of speech recognition errors](https://developer.apple.com/documentation/speech/sfspeechrecognitiontask/error). Code `201` in `kLSRErrorDomain` means Siri or Dictation is disabled. Code `1110` in `kAFAssistantErrorDomain` means no speech was recognized. Skyd keeps audio, transcripts, and wake phrases out of its logs.

## Use two Macs by voice

Say **hey sky** on the sending Mac to start voice there, or **hey mini** to start voice on the receiving Mac. For example, you can control a Mac mini from a MacBook. Keep Skyd v0.3.2 or later running in a logged-in session on both Macs. SSH is optional.

1. **Receiver** — In Settings… → Remote Control, choose Receive and click Save Remote Settings. When you see Ready for connections, click Copy Connection Info. Leave wake phrases off here to avoid double triggers.
2. **Sender** — Choose Send. Click Paste Connection Info or press ⌘V in Connection Key. This fills in the hostname, port, key and Ethernet MAC address if available. The copied text contains a secret key. If the Macs don’t share a clipboard, transfer it privately.
3. **Sender** — Review the fields, click Save Remote Settings, then Check Connection. The saved key appears as `••••••••`. Leave the field untouched to reuse it. Checking the connection won’t start voice. Allow local network access and incoming connections if macOS prompts you.
4. **Sender** — Enable Use Wake Phrases. Say **hey mini**, wait for the green listening indicator on the receiver, then speak into **the receiver’s microphone**. Skyd does not forward audio. **Goodbye mini** mutes the receiving Mac and **goodbye sky** mutes the sending Mac. Tasks continue on each Mac.

The menu also lets you start, mute and check the remote Mac. It shows the last result. If connection fails, check the port and key. Remote phrases use the local recognizer’s language, so try the English defaults first.

**When you start voice remotely**, Skyd asks the receiving Mac to wake its display and prevents idle display sleep while voice is on. This includes periods when Skyd cannot tell whether Skydive is listening. Normal sleep settings resume when voice stops manually or automatically, or when Skyd can no longer verify that voice is on. The screen stays locked if it was locked. If the display stays dark, filter Skyd logs by `RemoteDisplay` in Console on the receiving Mac.

**To wake a sleeping Mac**, enable Wake for network access on the receiver. If Skyd cannot identify a single active Ethernet adapter, the wake address stays empty. Find it on the receiver in System Settings → Network → Ethernet → Details → Hardware and enter it on the sender. An awake Mac does not need a wake address. Wake requires a supported setup on the same LAN. The screen stays locked. You can use a [Tailscale](https://tailscale.com/blog/wake-on-lan-tailscale-upsnap) IP or MagicDNS name to reach an awake Mac. Leave the wake address empty when connecting from another network.

The receiver listens on the selected port across network interfaces, including interfaces outside Tailscale. Anyone with the key and network access can control voice. Transfer the key privately. Use Regenerate Key… to revoke the old key, or save Off to stop listening for connections.

## Control another Mac from Shortcuts over SSH

On the receiver, optionally enable [Wake for network access](https://support.apple.com/en-us/guide/mac-help/mh27905/mac) in System Settings. Under General → Sharing, allow Remote Login only for the users who need it. Stay logged in and keep Skyd running.

Make sure you can connect from the sending Mac to the same account with an SSH key. These examples use `mini` as the SSH host alias. You only need to copy [bin/skyd-remote](bin/skyd-remote) to the sending Mac. In Shortcuts, use the script’s absolute path in the Run Shell Script action.

```sh
./bin/skyd-remote mini on
./bin/skyd-remote mini status
./bin/skyd-remote mini off
```

If your wired network supports Wake-on-LAN, append the receiver’s Ethernet MAC address (for example, `aa:bb:cc:dd:ee:ff`) to the `on` command. The script sends a wake packet over the local network before connecting. Only `on` retries SSH connection failures, with up to five attempts. After connecting, `caffeinate -u -t 10` wakes the display. The screen stays locked if it was locked.

You can also run the following command from an existing SSH shortcut. Success returns exit code 0. Connection or control failures return a nonzero code. A sample status response is `ok state=listening voice=on task=active remaining=24`.

```sh
ssh mini '~/Applications/Skyd.app/Contents/MacOS/Skyd on'
```

## Build and develop

<details>
<summary>Install from source, sign, test, and publish Skyd</summary>

### Install from source

Use Xcode or Swift 6 with the macOS 26 SDK or later. From the repository root, check your signing identity and build the app. This opens `~/Applications/Skyd.app`. Grant Accessibility access from the menu bar on first launch.

```sh
security find-identity -v -p codesigning
./bin/build install
```

Keep using the same Apple Development or Developer ID Application certificate. If you have several, run `SKYD_SIGN_IDENTITY="certificate hash" ./bin/build install` each time. For a local self-signed certificate, use Keychain Access, select Code Signing, name it `Skyd Local`, and verify that it appears as a valid identity. Keep certificates and private keys out of the repository.

**Switching from a release to a local build** — Quit Skyd, move the release copy aside, and run `./bin/build install`. Check Accessibility, Microphone, and Speech Recognition permissions after changing signing identities.

Quit Skyd before updating. Keep the same location and bundle ID. The build script refuses to overwrite an app with different [signing requirements](https://developer.apple.com/documentation/technotes/tn3127-inside-code-signing-requirements). macOS ultimately decides whether permissions carry over.

`./bin/build` updates only `dist/Skyd.app`. `./bin/build install` updates only `~/Applications/Skyd.app`. Both leave the existing app untouched if no signing identity is available.

To test without a certificate, run `./bin/build preview`. It creates `dist/SkydPreview.app` with a separate bundle ID. You may lose preview permissions after each update. Run only one copy at a time to avoid sending duplicate commands to Skydive.

### Publish with GitHub Actions

[Skyd CI](.github/workflows/ci.yml) builds **Skyd.app** for Apple silicon and macOS 26 or later. It uses the regular app’s settings and SSH commands. The local SkydPreview.app has a separate identity.

Pull request and push builds use ad hoc signatures. For everyday use, download the build signed with the fixed certificate from GitHub Releases.

| Trigger | Result |
| --- | --- |
| Pull request or push to main | Test, build, and store Skyd.zip and Skyd.zip.sha256 as Actions artifacts |
| Manual run on main with `draft` (default) | Attach the signed ZIP, its checksum and signed `appcast.xml` to an unpublished prerelease draft |
| Manual run on main with `publish` | Publish the signed ZIP, its checksum and signed `appcast.xml` in a regular GitHub release once checks pass |
| Manual run on any other branch | Test, build, and store artifacts only |

1. Restrict the `release-signing` GitHub Actions environment to the `main` branch only. For initial setup, run `bash scripts/setup-release-signing.sh` once with OpenSSL 3. Then run `bash scripts/setup-update-signing.sh` once. Commit the public settings in `config/release-signing.json` and `config/update-signing.json`. Back up `.release-signing/` securely and reuse the same keys. Store the Base64-encoded P12 and its password as environment secrets `CODE_SIGN_P12_BASE64` and `CODE_SIGN_P12_PASSWORD`. Store the contents of `.release-signing/sparkle-private-key` as `SPARKLE_PRIVATE_KEY` in the same environment. Pull requests skip the signing job.
2. Set `CFBundleShortVersionString` in `Resources/Info.plist`, increment the integer `CFBundleVersion`, and push the change to main.
3. Under Actions → Skyd CI → Run workflow, select main. Choose `publish` to tag the selected commit (for example, `v0.1.0`) and publish it. Choose `draft` for a preview tagged with the run number, such as `v0.1.0-preview.42`.
4. Existing tags and releases are preserved. If an upload fails, check for a leftover draft. Save both files together and verify the ZIP with `shasum -a 256 -c Skyd.zip.sha256`.

Run `./bin/package-ci` to build an ad hoc ZIP in `dist/ci/`. For local release testing only, the release maintainer can run `bash scripts/trust-release-certificate.sh` once to trust the certificate for code signing, then `bash scripts/package-release.sh` to create a signed ZIP in `dist/release/`. Neither command uploads files.

### Verify behavior

Set a short listening time for these checks.

1. Run `on` and watch Starting turn green. Stay silent until the timer expires. Check that `status` reports `voice=off` and, if work continues, `task=active`.
2. Give another instruction during the countdown. The border should refill and the next listening period should start at the full interval.
3. During a task, use `off` or “goodbye sky.” Verify that voice input stops and the task continues.
4. Update the signed app and check that Accessibility access and the listening time persist.

Run `swift test`, `bash Tests/remote.sh`, `bash Tests/signing.sh`, and `./bin/sdev lint`. Automated tests do not start a real Skydive voice session.

Project documents are in Japanese.

[Product](docs/products/skyd/product.md) · [Requirements](docs/products/skyd/features/voice/requirements.md) · [Design](docs/products/skyd/features/voice/design.md) · [Distribution requirements](docs/products/skyd/features/distribution/requirements.md) · [Distribution design](docs/products/skyd/features/distribution/design.md)

</details>
