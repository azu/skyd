# Skyd

[日本語](README.md) · English

Ask Skydive to look something up on your Mac mini, then walk away. After **120 seconds** of waiting for your next instruction, Skyd turns off voice input. Your task keeps running.

Skyd is an unofficial Mac menu bar app for ChatGPT’s Skydive. Start voice input with a keyboard shortcut or a wake phrase. A color indicator shows you when to speak, even from across the room.

**[Download the latest release](https://github.com/azu/skyd/releases/latest)** · Apple silicon · macOS 26 or later

![Skyd shows the start of the countdown and 48 seconds remaining above, and work resuming and wake phrase detection below.](docs/images/skyd-states.png)

**Green (受付中)** means you can speak. The bright border shrinks clockwise as time runs out. **Blue (処理中)** means Skydive is working. The timer pauses and resets to the full interval when Skydive is ready for your next instruction.

## Install Skyd

1. Connect a microphone and [set up Skydive](https://help.openai.com/en/articles/20001745-using-skydive-on-mac-and-windows).
2. Unzip **Skyd.zip** from the [latest release](https://github.com/azu/skyd/releases/latest). Move `Skyd.app` to the Applications folder in your home directory (`~/Applications`) and open it. If you’re updating, quit Skyd and move the old copy aside first.
3. Open **Skyd → アクセシビリティを許可…** (Allow Accessibility) in the menu bar. Grant Skyd permission to control Skydive. To start Skyd automatically, turn on ログイン時に起動 (Launch at Login).

The release uses an ad hoc signature and has not been notarized. If macOS blocks it, see [Apple’s guide to opening apps safely](https://support.apple.com/en-us/102445). You may need to grant permissions again after an update.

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

## Try the keyboard shortcuts

1. Press **⌃⌥S** (Control + Option + S) to start voice input. Wait for 起動中 (Starting) to turn green and show 受付中 (Listening), then speak.
2. Press **⌃⌥D** to stop voice input while Skydive keeps working. Look for 音声 OFF (Voice Off) and タスク継続 (Task Still Running).

When the countdown expires, Skyd uses the same Stop Voice action. This also works if you started voice input directly in Skydive. Quitting Skyd stops monitoring.

Change 受付時間 (Listening Time) in the menu bar to any value from 1 to 3,600 seconds. Try 10 seconds for a quick test. The indicator starts in the upper-right corner of your main display. You can enlarge it (大きく表示), move it to the bottom right (右下に表示), or toggle the seconds (受付中の残り秒数を表示) and border (外枠で残り時間を表示) independently. These options leave the timer unchanged.

## Start and stop by voice

Turn on 合言葉で起動・音声停止 (Use Wake Phrases) in the menu and grant microphone and speech recognition permissions. Wake phrases are off by default.

| Action | Phrase | Shortcut | Remote command |
| --- | --- | --- | --- |
| Start voice input | hey sky | ⌃⌥S | `on` |
| Stop voice input only | goodbye sky | ⌃⌥D | `off` |
| Check status | None | Menu bar | `status` |

When you see 合言葉待ち (Waiting for Wake Phrase), say “hey sky.” Wait for green before giving your instruction. You can set a custom start phrase in English or Japanese. The stop phrase is always “goodbye sky.” [On-device recognition](https://developer.apple.com/documentation/speech/sfspeechrecognitionrequest/requiresondevicerecognition) must be available for en-US for English or ja-JP for Japanese.

With wake phrases enabled, Skyd uses the microphone even when Skydive voice input is off. Audio from a video can trigger a phrase. Skyd cannot hear you while your Mac sleeps.

## Troubleshooting

### Voice input stays on

停止保留 (Auto-stop Paused) means voice input is on but Skyd cannot tell whether Skydive is waiting. 確認不能 (Status Unknown) means Skyd cannot read the voice state. Check Skydive directly. Skyd reads the Session menu and indicators such as “Listening.” The Skydive version, interface language, or panel visibility can affect detection. Skyd also checks local history entry types, timestamps, and line numbers for recent activity. It does not record audio or collect the text of your requests.

### Wake phrases don’t work

If you see **音声入力とSiriの設定を確認** (Check Dictation and Siri), check microphone and speech recognition permissions, then follow these steps.

1. Turn on [Dictation](https://support.apple.com/en-us/guide/mac-help/mh40584/27/mac/27) in System Settings → Keyboard. For the default phrases, check that you can dictate in English (US).
2. If Dictation is already on, check whether Siri is enabled in System Settings.
3. Skyd retries after about 30 seconds. With voice input off, look for 合言葉待ち (Waiting for Wake Phrase).

If this persists or you see 合言葉の認識を再試行します (Retrying Speech Recognition), check the last 10 minutes of logs on the Mac running Skyd.

```sh
/usr/bin/log show --last 10m --style compact --predicate 'subsystem == "com.github.azu.skyd" AND category == "Wake"'
```

`recognition` means speech recognition failed. `microphone` means the microphone failed to start. Look up `domain` and `code` in [Apple’s list of speech recognition errors](https://developer.apple.com/documentation/speech/sfspeechrecognitiontask/error). Code `201` in `kLSRErrorDomain` means Siri or Dictation is disabled. Code `1110` in `kAFAssistantErrorDomain` means no speech was recognized. Skyd keeps audio, transcripts, and wake phrases out of its logs.

## Control your Mac mini from Shortcuts on a MacBook

On the Mac mini, enable [Wake for network access](https://support.apple.com/en-us/guide/mac-help/mh27905/mac) in System Settings → Energy. Under General → Sharing, allow Remote Login only for the users who need it. Stay logged in and keep Skyd running.

Make sure you can connect from the MacBook to the same account with an SSH key. These examples use `mini` as the SSH host alias. You only need to copy [bin/skyd-remote](bin/skyd-remote) to the MacBook. In Shortcuts, use the script’s absolute path in the Run Shell Script action.

```sh
./bin/skyd-remote mini on
./bin/skyd-remote mini status
./bin/skyd-remote mini off
```

If your wired network supports Wake-on-LAN, append the Mac mini’s Ethernet MAC address (for example, `aa:bb:cc:dd:ee:ff`) to the `on` command. The script sends a wake packet over the local network before connecting. Only `on` retries SSH connection failures, with up to five attempts. After connecting, `caffeinate -u -t 10` wakes the display. The screen stays locked if it was locked.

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

**Switching from an ad hoc build** — Quit Skyd, choose a persistent identity, and run `./bin/build install`. If an ad hoc copy blocks installation, move it aside and rerun the command. Use `~/Applications/Skyd.app` from then on. Grant Accessibility access to the new app and check microphone and speech recognition permissions if you use wake phrases.

Quit Skyd before updating. Keep the same location and bundle ID. The build script refuses to overwrite an app with different [signing requirements](https://developer.apple.com/documentation/technotes/tn3127-inside-code-signing-requirements). macOS ultimately decides whether permissions carry over.

`./bin/build` updates only `dist/Skyd.app`. `./bin/build install` updates only `~/Applications/Skyd.app`. Both leave the existing app untouched if no signing identity is available.

To test without a certificate, run `./bin/build preview`. It creates `dist/SkydPreview.app` with a separate bundle ID. You may lose preview permissions after each update. Run only one copy at a time to avoid sending duplicate commands to Skydive.

### Publish with GitHub Actions

[Skyd CI](.github/workflows/ci.yml) builds **Skyd.app** for Apple silicon and macOS 26 or later. It uses the regular app’s settings and SSH commands. The local SkydPreview.app has a separate identity.

The CI build is ad hoc signed and has not been notarized. [macOS may block it](https://support.apple.com/en-us/102445) or require new permissions on update. Keep it separate from your regular installation.

| Trigger | Result |
| --- | --- |
| Pull request or push to main | Test, build, and store Skyd.zip and Skyd.zip.sha256 as Actions artifacts |
| Manual run on main with `draft` (default) | Attach both files to an unpublished prerelease draft |
| Manual run on main with `publish` | Publish both files in a regular GitHub release once checks pass |
| Manual run on any other branch | Test, build, and store artifacts only |

1. Keep the workflow on the default branch and enable Actions. No signing certificate or custom secrets are required.
2. Set `CFBundleShortVersionString` in `Resources/Info.plist` and push the change to main.
3. Under Actions → Skyd CI → Run workflow, select main. Choose `publish` to tag the selected commit (for example, `v0.1.0`) and publish it. Choose `draft` for a preview tagged with the run number, such as `v0.1.0-preview.42`.
4. Existing tags and releases are preserved. If an upload fails, check for a leftover draft. Save both files together and verify the ZIP with `shasum -a 256 -c Skyd.zip.sha256`.

Run `./bin/package-ci` to test packaging locally. It writes the app and release files to `dist/ci/` without uploading them.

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
