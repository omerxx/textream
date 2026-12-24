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
  Above the script, choose **Fullscreen → Elgato Prom.** next to the display
  icon. Fullscreen is the default output and opens the Fullscreen typography
  profile. The target is remembered. If it disconnects, select a connected
  screen before pressing Play. Fullscreen uses a single output, not an
  additional External overlay.
- On DisplayLink, turn off **Teleprompter → Hide from Screen Sharing** if the
  screen is black. This makes the output capturable: do not share that display.
  If you need reversed text, use **External → Mirror** instead.
- **Typography & Layout → Fullscreen** edits the fullscreen output. Apply the
  **Elgato Prompter** preset for 72 pt, 20% per horizontal side, 10% per vertical
  side, 1.3× line advance, 40% reading position, white on black. Changing the
  typography profile alone does not reroute the display.
- **System Default** resolves the current macOS input at the start of each take.
  Both tracking and recording use that same device for the take. The picker
  shows the device name and allows a one-take override. After stopping,
  the picker returns to System Default.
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

## Vim editing (Mac)

Click **VIM** at the bottom left of the script to enable Vim keys. The button
shows the current mode; click it again to return to standard Mac editing.
The setting is remembered. Each page starts in **NORMAL** with a block cursor.
Only the focused script editor uses these bindings, not the prompter or settings.

- **Move:** `h j k l` or arrows, `w b e` by word (`W B E` by whitespace),
  `0 ^ $` within a line, `gg` / `G` for first / last line. Counts work with
  motions, e.g. `3w`, `2j`, `5G`. Lines follow script breaks, not screen wrapping.
- **INSERT:** `i` / `a` before / after the cursor, `I` / `A` at the first
  nonblank / end of the line, `o` / `O` on a new line below / above.
- **VISUAL:** `v` selects characters, `V` selects whole lines (**V-LINE**).
  Move to extend, `o` to swap ends. `Esc` or `Ctrl-[` returns to **NORMAL**.
- **Edit:** `d` deletes, `c` changes and `y` yanks a selection or motion
  (`dw`, `ce`, `y$`). Double for lines (`dd`, `cc`, `yy`). `x` deletes a
  character. `p` / `P` puts the last yank or deletion after / before the cursor.
  Yanks also copy to the Mac clipboard. `u` undoes, `Ctrl-R` redoes.

This is a subset of Vim editing, not an embedded Neovim instance.

## Retakes and saving audio

In Word Tracking, repeat a distinctive phrase from the last 100 spoken words
on the current page. Textream follows the new take from the next unread word.
It needs two distinctive words or a longer phrase; a single word does not
trigger a rewind. A matching continuation near the current position wins over
an earlier occurrence. Use the wheel or click a word for ambiguous passages.

**Record audio (.m4a)** starts enabled; changing it is remembered. Textream
records directly using AVFoundation, without launching or controlling QuickTime
Player. With recording enabled, Play waits for a positive recorded duration
in a new file before starting the prompt. If capture fails to start, the script
stays stopped. An unexpected end to recording also stops the presentation.
Pausing tracking, scrolling and repeating lines keep a single continuous
recording. Word Tracking stays on the last page while recording so you can
retake the ending. Stop explicitly with **⌘Return** or the stop button.

**Stop audio** ends just the recording. Stopping the prompter also ends any
active recording. Play stays locked while the file finishes and until the
native Save dialog is resolved. Each take gets a unique suggested name.
Choose the filename and folder, then press Play for the next take.
Cancel reveals the recovery copy in Finder. If saving fails, look in
`~/Library/Application Support/Textream Custom/Unsaved Takes/`.
The original is removed only after a verified copy has been saved.
This applies to new takes, not recordings made in QuickTime Player.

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
RetakeMatcher adds a bounded backward check ahead of the upstream forward
matcher. SpeechRecognizer keeps the existing Apple and local recognition
engines. TakeRecorder handles microphone capture and the native Save panel.
