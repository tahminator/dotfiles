---
name: record-showcase
description: Record and publish a macOS desktop showcase featuring Rift, SketchyBar, Neovim, and an animated wallpaper.
---

# Record a desktop showcase

Use this when asked to capture or update this repository's desktop showcase. Follow the user's requested applications, workspaces, choreography, timing, and publishing instructions; don't assume the previous scene is still wanted. If the scene, timing, or publishing scope is unspecified, inspect the current state first, then ask with concrete options.

## Prepare the scene

- Inspect `tmux list-sessions`, `tmux list-panes -a`, and `tmux list-clients` to find the requested session, its editor window, and the client attached to Ghostty. Avoid sending commands or keystrokes to an existing editor buffer.
- The user usually talks to the agent through the same tmux client, so it drifts back to the agent's pane between takes. Immediately before **every** take, including retakes, run `tmux select-window -t 'SESSION:WIN'` and `tmux switch-client -c CLIENT_TTY -t 'SESSION:WIN'`, wait about 1.5s for Neovim to redraw, and confirm with `tmux list-clients`. After the take, switch the client back to the agent's pane.
- Use `rift-cli query workspaces | jq` to identify windows per workspace before making changes. Open requested browser pages on the requested workspace without closing or modifying unrelated tabs; leave the browser as-is if the user says so. Confirm the page title and layout before recording.
- Arrange the desktop so SketchyBar, the terminal, and wallpaper are visible. Use `screencapture -x /tmp/showcase-preview.png` to inspect the actual desktop and check for sensitive content or permission failures before recording.
- If macOS denies screen recording, ask the user to enable Screen & System Audio Recording for the app named by the privacy prompt. Don't bypass privacy controls.

## Choreography commands

- New Ghostty window (opens as a fresh zsh, tiled to the right of the existing one and focused): `osascript -e 'tell application "Ghostty" to new window'`.
- Focus by direction: `rift-cli execute window focus right|left|up|down`.
- Move the focused window: `rift-cli execute layout move-node down` puts a right-hand window full-width below the main terminal.
- Close the focused window without a prompt: `rift-cli execute window close`.
- Workspaces: `rift-cli execute workspace switch N`.

New shells print `fnm` version-file debug lines and a `zshrc source` error; mention this to the user rather than editing shell config unasked.

Rehearse any multi-step choreography once without recording, printing `rift-cli query workspaces` frames between steps to confirm placement, then restore the original layout.

## Record and verify

On macOS, `screencapture -x -v -VN /tmp/showcase.mov` records the main display for N seconds without microphone audio. Run it in the background, allow about 2s for capture startup, then drive the choreography from the same shell script with `sleep` beats between steps so each step is visible. Size N to cover startup, every step, and about 1.5s after the last one; trim the excess later. Log step timestamps with `gdate +%s.%N` to locate events. Match the user's requested holds exactly (for example, `workspace switch 2`, `sleep 1.5`, `workspace switch 3`). Capture only after the browser is ready.

Example take for "new terminal on 3, focus it, move it below, close it, then 3 → 2 → 3 with a 1.5s hold":

```sh
tmux select-window -t 'Patina-Network/codebloom:1' && tmux switch-client -c /dev/ttys021 -t 'Patina-Network/codebloom:1'
sleep 1.5
screencapture -x -v -V11 /tmp/showcase.mov & pid=$!; sleep 2
osascript -e 'tell application "Ghostty" to new window'; sleep 1
rift-cli execute window focus right; sleep 0.8
rift-cli execute layout move-node down; sleep 1.2
rift-cli execute window close; sleep 1
rift-cli execute workspace switch 2; sleep 1.5
rift-cli execute workspace switch 3
wait $pid
tmux switch-client -c /dev/ttys021 -t '~:4'
```

If the user reports lag or a wrong scene, retake immediately without re-verifying their report.

Review the actual recording before encoding. This ffmpeg build lacks `drawtext`, so build an unlabeled contact sheet and count tiles (0.5s each) to find events:

```sh
ffmpeg -v error -y -i /tmp/showcase.mov -vf "fps=2,scale=600:-1,tile=4x6" -frames:v 1 /tmp/showcase-sheet.png
```

Trim static lead-in and tail with `-ss`/`-to`, keeping about 1s before the first action and about 1.5s after the last; never shorten the requested holds. Encode the final video as H.264 MP4 with a constant 60 fps output, then review a contact sheet of the encode:

```sh
ffmpeg -i /tmp/showcase.mov -ss 1.0 -to 9.6 -vf fps=60 -c:v libx264 -crf 18 -preset veryfast -pix_fmt yuv420p -movflags +faststart -an showcase.mp4
ffprobe -v error -select_streams v:0 -show_entries stream=avg_frame_rate,width,height -show_entries format=duration,size -of default=noprint_wrappers=1 showcase.mp4
```

A 60 fps encode cannot recover frames missing from the original recording. Check the source with `ffprobe -count_frames -show_entries stream=avg_frame_rate,nb_read_frames`; full-resolution Retina capture typically lands around 36 fps, so report duplicated frames. Don't claim native 60 fps capture based solely on the output frame rate.

## Publish

The repository is the home directory itself: `~` is the `tahminator/dotfiles` checkout, so write `~/showcase.mp4` and edit `~/README.md`. `~/dotfiles` is a stale clone; never edit it. Confirm with `git -C ~ status --short` that `showcase.mp4` and `README.md` show as modified. `~/.gitignore` ignores everything by default and already allowlists `!/showcase.mp4`; keep it that way.

For an inline GitHub README player, upload that MP4 as a GitHub user attachment and replace the previous showcase URL in `~/README.md` (its own line after the intro paragraph) with the returned URL:

```sh
gh api --method POST -H 'Content-Type: application/octet-stream' \
  -H 'Accept: application/vnd.github+json' --input showcase.mp4 \
  'https://uploads.github.com/user-attachments/assets?name=showcase.mp4&content_type=video%2Fmp4&repository_id=1013598478' \
  --jq .url
```

The repository ID above is for `tahminator/dotfiles`. If publishing elsewhere, retrieve its numeric ID with `gh api repos/OWNER/REPO --jq .id`. Verify the rendered README contains a video player:

```sh
gh api --method POST markdown -f mode=gfm -f context=tahminator/dotfiles -F text=@"$HOME/README.md" | grep -o '<video'
```

Commit or push only when requested. Keep unrelated changes out of the commit. Remove scratch previews and contact sheets from `/tmp` when done.
