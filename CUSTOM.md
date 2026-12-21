# Textream Custom • macOS 15+ on Apple Silicon

## Install or update without Xcode

1. Open [Textream Custom builds](https://github.com/omerxx/textream/actions/workflows/release.yml).
   Select a successful **main** run and download its artifact while signed in to GitHub.
   Extract the outer ZIP. It contains a DMG, a standalone ZIP and SHA256SUMS.
   From that folder, verify with `shasum -a 256 -c SHA256SUMS`.
   Tagged builds also appear under [Releases](https://github.com/omerxx/textream/releases).
2. Open the DMG and drag **Textream Custom.app** to Applications, or extract the
   inner ZIP with Finder and copy that app. Quit the custom copy before replacing it.
   Leave **Textream.app** alone. To roll back, reinstall a previous custom artifact.
3. Launch once. For a trusted ad-hoc build blocked as unidentified, follow
   [Apple's app-specific instructions](https://support.apple.com/en-us/102445):
   **System Settings → Privacy & Security → Open Anyway**, then confirm.
   Do not disable Gatekeeper. Stop if the download is damaged or fails verification.
4. Allow Microphone and Speech Recognition when prompted for Word Tracking.
   Ad-hoc signatures can require new permission approvals after an update.
   This build is not notarized. Its identifier is `com.omerxx.textream.custom`.
   It has separate preferences, model downloads and `textream-custom://` URLs.
   There is no upstream update check. Use different network ports if running
   Remote or Director concurrently with the original app.

## Elgato Prompter

- Use the Prompter as an extended display in [Display mode](https://www.elgato.com/us/en/p/prompter).
  In the right inspector, choose **External → Teleprompter → Target Display → Elgato Prom.**
  Choose Mirror only if the text is backwards. This dedicated DisplayLink output
  is capturable: **do not share or record that display**. The overlay privacy
  toggle is separate. If using a dragged floating overlay instead, uncheck
  **Hide from Screen Sharing** before starting.
- **Typography & Layout → External** defaults to **Elgato Prompter**: 72 pt,
  20% per horizontal side, 10% per vertical side, 1.3× line advance, reading
  position 40% from the top, white on black. Select the corresponding profile
  instead for Fullscreen, Floating or Notch. Changing the profile being edited
  does not switch the output device. Set routing before starting.
- Choose the microphone above the editor. Refresh the list after plugging in a new
  device. Outside a QuickTime take you can switch mics during tracking. This
  restarts audio capture at the current word, not the beginning of the script.
- **⌘Return** starts or stops. The Mac keeps the editor and inspector visible.
  A live monitor above the editor contains pause/resume and navigation controls.
  With External active, the Elgato shows the script without a second Mac overlay.
  Script edits in the editor are for the next take.
- Scroll the **live monitor** or the **Elgato text** to move through a page.
  Voice tracking pauses during the scroll and resumes at the nearest line
  after a short idle interval. A paused session stays paused. Click a word for
  a more precise jump. Scrolling the editor or inspector does not seek.
- Press **⌘,** for Typography & Layout. Font size and side margins stay above
  the scrolling controls. For unequal margins turn on **Set each margin separately**.
  Changes to the active output apply during a recording.
- Sliders update live. Type a value and commit with Return or Tab for precision,
  including sizes above 250 pt. Pick a font with the desired weight installed;
  macOS may substitute a face. Width 0 means no additional limit. Source line
  breaks start paragraphs; the divider setting adds dots and extra spacing.
  Alignment is physical. The reading anchor stays inside the usable column.
  A glyph larger than the available area can clip; line advances below 1× can
  overlap. Oversized words wrap without adding words to speech recognition.
- Current styles persist independently. Name a style and Save, or choose
  Presets to apply a snapshot to the selected output. Update overwrites the
  named snapshot. Reset restores that mode; Reset All restores all profiles
  but keeps saved snapshots. The factory preset is always recoverable.
- These controls are for native Mac outputs, not browser/Director clients or iOS.

## Optional QuickTime audio

Enable **Record this take in QuickTime** before pressing Play. The option
resets each take. Allow macOS Automation for Textream Custom to control
QuickTime Player and microphone access for both apps. Close other active QuickTime
recording previews first. System Default is resolved at the start. Textream
checks QuickTime’s actual preview input via Core Audio before recording.
If QuickTime cannot switch automatically, use the menu next to its red Record
button to select the requested mic, then click **Check Again** in Textream.
Do not press Record yourself. The input selector stays locked during the take.
Stopping the prompter or quitting stops the owned recording; **Stop audio**
can stop it earlier. Pausing the prompter or scrolling does not pause QuickTime.
Save the unsaved document in QuickTime. If automation fails, check the recording
window directly. No scripting of other open documents is required.

## Build and maintain

The [workflow](.github/workflows/release.yml) runs on pushes to main or
`gh workflow run release.yml --ref main -R omerxx/textream`. Add
`-f runner=macos-15` for the alternate Apple Silicon pool with Xcode 26.3
if macOS 26 runners are unavailable. A **new** tag
matching `vX.Y.Z` on a tested custom commit builds that tag and publishes
both packages and their checksums. Never reuse upstream version tags.
The marketing version comes from the project or tag, the build number from
the run, and CustomCommit from Git. Optional Developer ID certificate secrets
are DEVELOPER_ID_P12_BASE64 and DEVELOPER_ID_P12_PASSWORD; neither is required.
No credentials, tap pushes or automatic version commits are needed.

From the fork clone (origin = omerxx/textream, upstream = f/textream):

```sh
git fetch origin
git fetch upstream master
git switch main
git pull --ff-only origin main
sync_branch="sync/upstream-$(date +%Y%m%d)"
git switch -c "$sync_branch"
git merge upstream/master
# Review changes and resolve conflicts before proceeding.
git diff --stat main
bash Tests/run.sh
bash Textream/build.sh
bash Tests/run-audio-cleanup.sh
git switch main
git merge --ff-only "$sync_branch"
git push origin main
gh run list -R omerxx/textream --branch main
```

Keep the fork's workflow, bundle identity, URL/service registration, model
directory and disabled update checks when resolving conflicts. Leave master
untouched. Local builds use Xcode 26.5 and write to Textream/build/release.
The integration test links the same Release TranscribeCpp package as the app.
It renders ExternalDisplayView offscreen and checks reflow without microphone access.
Manual check after merges: select the physical display, read aloud, adjust size,
margins and color during a sentence, then test tap, pause and page navigation.

Upstream baseline: [46d4c9f](https://github.com/f/textream/commit/46d4c9fd2042a0e0a4c6d5e51cd0b05d7ae34b1a).
ExternalDisplayView previously used width / 14 clamped to 48–96 pt for both
external and fullscreen. The compact views used NotchSettings font presets.
ReadingStyle now separates the four modes. PromptLayout measures each output
independently and maps layout fragments back to the original speech offsets.
MarqueeTextView uses this geometry for display, navigation and timed scrolling.
SpeechRecognizer adds input routing checks only; speech matching and recognition engines remain upstream.
