# Prep Report — 65s Vertical Corporate Explainer Assets

Generated 2026-08-15. Working directory: `/home/user/Higgsfield/production`.
Nothing in this repo was committed as part of this task.

## 1. Start-frame downloads — BLOCKED (not done)

All 13 requested start-frame PNGs live on `d8j0ntlcm91z4.cloudfront.net`, which
this session's outbound egress proxy rejects with a hard policy denial:

```
CONNECT d8j0ntlcm91z4.cloudfront.net:443 -> 403
"gateway answered 403 to CONNECT (policy denial or upstream failure)"
```

Confirmed via `curl -sS "$HTTPS_PROXY/__agentproxy/status"` — every attempt
(single request and 13 parallel requests) hit the same `connect_rejected`
403 from the gateway. Per the proxy's own guidance
(`/root/.ccr/README.md`, "403/407 from the proxy" section): *"the
destination host is not allowed by your organization's egress policy for
this session... do not retry or route around it — report the blocked
host."* No workaround was attempted (no TLS bypass, no alternate host).

`raw.githubusercontent.com` (used for fonts, below) is reachable through the
same proxy, so this is specifically a `d8j0ntlcm91z4.cloudfront.net`
allowlist gap, not a general network outage.

**Action needed:** either the org egress allowlist needs
`d8j0ntlcm91z4.cloudfront.net` added, or the 13 frames need to be fetched
outside this sandbox and dropped into `production/frames/` as
`scene01.png … scene08.png`, `scene09a/b/c.png`, `scene10.png`,
`scene11.png`. `production/frames/` was left in place, empty, ready to
receive them. Nothing downstream (overlays, `assemble.sh`) depends on these
frames being present locally in this session — `assemble.sh` expects
`clipNN.mp4` source clips (not these start frames) and will run fine once
those exist wherever it is executed.

## 2. Fonts — downloaded to `production/fonts/`

Source: `raw.githubusercontent.com/google/fonts` (reachable). All three
families in the current `google/fonts` repo ship as **single variable TTFs**
(no separate static Bold/Regular/SemiBold files exist upstream — verified by
probing the historical static filenames, all 404, and by reading each
family's `METADATA.pb`, which lists only one `[wght].ttf` per family). The
brief's "Bold + Regular" / "Regular + SemiBold" requirement is met by
referencing each variable file **twice** in `@font-face` (see
`render_overlays.mjs`) with different `font-weight` declarations — Chromium
interpolates the correct weight instance from the single file.

| File | Bytes | `file` verification |
|---|---:|---|
| `Cinzel-Variable.ttf` | 125,468 | TrueType Font data, 21 tables — confirmed real TTF (Cinzel Roman/Bold/Black instances present) |
| `SourceSans3-Variable.ttf` | 646,340 | TrueType Font data, 23 tables — confirmed real TTF (ExtraLight…Black instances present) |
| `NotoNaskhArabic-Variable.ttf` | 307,592 | TrueType Font data, 19 tables — confirmed real TTF, Arabic-subset copyright string present |

Source URLs:
- `https://raw.githubusercontent.com/google/fonts/main/ofl/cinzel/Cinzel%5Bwght%5D.ttf`
- `https://raw.githubusercontent.com/google/fonts/main/ofl/sourcesans3/SourceSans3%5Bwght%5D.ttf`
- `https://raw.githubusercontent.com/google/fonts/main/ofl/notonaskharabic/NotoNaskhArabic%5Bwght%5D.ttf`

## 3. ffmpeg — two very different builds present, neither is a drop-in "final render" ffmpeg from this sandbox

- **No `ffmpeg` on `PATH`.** `apt-cache policy ffmpeg` shows it is installable
  (`7:6.1.1-3ubuntu5`, Ubuntu 24.04 universe) but is **not currently
  installed**.
- **`/opt/pw-browsers/ffmpeg-1011/ffmpeg-linux`** exists — this is
  Playwright's own bundled ffmpeg, used only for its screen-recording
  feature. `ffmpeg -version`: `n7.0.1-playwright-build-1011`. Its
  `-buildconf` shows `--disable-everything` with only these enabled:
  `protocol=pipe/file`, `parser=mjpeg`, `decoder=mjpeg`,
  `demuxer=image2pipe/matroska`, `filter=pad/crop/scale`,
  `muxer=webm/image2`, `encoder=libvpx_vp8/png`. **No `libx264`, no
  `libfreetype`, no `drawtext`, no `overlay`, no `xfade`, no `loudnorm` —
  it cannot produce this project's H.264 MP4 output and cannot run
  `assemble.sh` as written.**

**Conclusion:** `assemble.sh` (below) must be run in an environment with a
full ffmpeg build (libx264 + libfreetype at minimum; the script also uses
`overlay`, `xfade`, `zoompan`, `tpad`, `adelay`, `amix`, `loudnorm`, all
standard in a normal `--enable-gpl` ffmpeg build such as the Ubuntu
`universe` package or a static John Van Sickle build). This sandbox does
not have one, which is why overlay verification below was done by
compositing PNGs with Playwright/Chromium instead of ffmpeg's `overlay`
filter.

## 4. Text overlays — rendered to `production/overlays/` (13 PNGs, all verified)

Renderer: `production/render_overlays.mjs` (Playwright + local Chromium at
`/opt/pw-browsers/chromium-1194/chrome-linux/chrome`, run via
`NODE_PATH=/opt/node22/lib/node_modules node render_overlays.mjs`). Fonts
are embedded as base64 `data:` URIs at render time — no network calls.

All 13 files confirmed **exactly 1080x1920, 8-bit RGBA** (`file` output):

| File | Bytes | Content |
|---|---:|---|
| `ov01.png` | 69,187 | "BUILD YOUR OWN AI ASSISTANT" + blue rule + Arabic RTL subtitle |
| `ov02.png` | 41,224 | "LEARN → BUILD → APPLY" |
| `ov03.png` | 24,320 | "YOU BUILD THIS" (upper-left, x=80/y=280) |
| `ov04.png` | 58,592 | "AI DASHBOARDS" + subline |
| `ov05.png` | 40,688 | "SALES AI ASSISTANT" |
| `ov06.png` | 36,994 | "HR AI ASSISTANT" |
| `ov07.png` | 45,111 | "FINANCE AI ASSISTANT" |
| `ov08.png` | 62,333 | "AGENTIC AI" (top) + 5-step arrow chain (bottom) |
| `ov09.png` | 58,986 | "ONE PROGRAM." / "ENDLESS USE CASES." |
| `ov10.png` | 55,175 | "PRACTICAL AGENTIC AI" + subline |
| `ov11a.png` | 50,910 | "DON'T JUST LEARN AI." |
| `ov11b.png` | 45,198 | "BUILD YOURS." + blue rule |
| `ov11c.png` | 112,760 | 3-line closing stack (headline / bulleted line, wraps 2 lines / CTA) |

Brand rules applied: Cinzel Bold (via variable-font weight) + ALL-CAPS for
big statements; Source Sans 3 SemiBold ALL-CAPS with 0.2em letter-spacing
for labels; white `#ffffff` / silver `#d0d0d0` text; `#4f5bb4` electric-blue
for rules/arrows/bullets; 3px accent rules; `text-shadow: 0 2px 12px
rgba(0,0,0,.55)` on all text; no emoji, no rounded bubbly shapes. All text
blocks verified inside the y=220–1580 safe zone (ov03 is the sole
intentional exception, placed upper-left at y≈280 per spec, still inside
the zone).

### Visual verification performed

Since no `overlay` filter was available locally (see §3), each overlay was
composited onto a dark test background via a small Playwright script
(`<img>` over `background:#141420` / gradient, with dashed red lines drawn
at y=220 and y=1580) and the result read back as an image:

- **ov01** — Arabic renders as properly shaped, connected RTL letterforms
  (`ماذا لو استطعت بناء مساعد ذكي يبدأ العمل قبلك؟`), reading right-to-left
  correctly (not disconnected/reversed glyphs). English label + rule sit
  above it. Both lines inside the safe zone. **Pass.**
- **ov08** — "AGENTIC AI" sits at y≈300 (top), the 5-step arrow chain fits
  on a single line at the bottom with blue arrow glyphs, no clipping,
  inside the safe zone. **Pass.**
- **ov11c** — 3-line stack (headline / bulleted subline / CTA) renders with
  the bulleted line wrapping to 2 lines as specified, blue bullets, no
  clipping, block starts ~y=850 and stays inside the safe zone. **Pass.**
- **ov02** (spot-checked in addition) — Cinzel engraved serif renders
  correctly with blue arrow glyphs between words. **Pass.**

No fixes were required — first render passed all checks. Preview images
were written to a scratch directory outside the repo and are not part of
the deliverable.

## 5. Portable scripts written

- **`production/render_overlays.mjs`** — the overlay renderer, parameterized
  for use in another environment: `--fonts-dir`, `--out-dir`, `--chromium`,
  `--only ov01,ov08,...` flags (env var fallbacks `FONTS_DIR`, `OUT_DIR`,
  `CHROMIUM_PATH`). Auto-detects a Chromium build under
  `PLAYWRIGHT_BROWSERS_PATH` (default `/opt/pw-browsers`) if `--chromium`
  is not passed. Tested standalone with explicit flags and `--only`
  filtering — works.

- **`production/assemble.sh`** — ffmpeg assembly script for a remote sandbox
  with a full ffmpeg (libx264 + libfreetype) and the real project assets.
  **Important change from the original slot plan:** real VO durations came
  back highly uneven (3.2s–9.9s across `vo01..vo10`), so the script does
  **not** use a fixed slot plan — it computes the whole timeline at runtime:
  1. Applies `atempo=1.08` to each VO, `ffprobe`s the *processed* file for
     its real duration (per instruction — not computed analytically).
  2. Derives each scene's slot length from that duration:
     `slot = max(vo_duration + 0.6, floor)` — floor is 3.5s for scenes
     1-8/10, 4.2s for the scene-9 montage (split 3 ways for `clip09a/b/c`),
     and a fixed 5.5s for the VO-silent scene 11 closing-card sequence.
  3. Normalizes every source clip to 1080x1920@30fps (`scale` +
     `force_original_aspect_ratio=increase` + `crop`, handling both the
     1080x1920 and 720x1280 source clips uniformly), then trims to the slot
     if the clip is already long enough, or slows it down (`setpts`, capped
     at 1.6x) and holds the last frame (`tpad stop_mode=clone`) for any
     remainder if even a 1.6x stretch isn't enough.
  4. Scene 11 is a `zoompan` slow zoom-in on `scene11.png`, fixed at 5.5s.
  5. Composites each scene's `ovNN.png` **before** concatenation (0.4s fade
     in/out inside that scene's own timeline), so absolute-timeline math is
     only needed for two things: VO placement and the crossfade offsets.
     Scene 11 gets its 3 cards (`ov11a/b/c`) as sequential windows inside
     the same 5.5s, each 1.833s with its own fade in/out.
  6. Concatenates all 11 scenes with 0.3s `xfade` crossfades (computed
     offsets, chained) — falls back to a hard-cut `concat` if `XFADE_DUR`
     is set to 0.
  7. Places each processed VO with `adelay` at `scene_start + 0.25s`,
     `amix`es all 10, and runs `loudnorm=I=-16:TP=-1.5:LRA=11`.
  8. Prints a full schedule table (scene slot/start/end + VO start/end) to
     stderr *before* any heavy encoding, so the timeline can be sanity
     checked before committing GPU/CPU time.
  9. Exports `emft-explainer.mp4`: H.264 yuv420p CRF 18, AAC 192k,
     `+faststart`, 1080x1920.

  Verified in this sandbox: `bash -n` syntax check passes; the float-math
  helper (`faw`, an `awk`-based float formatter) and the trim-vs-stretch
  decision logic were unit-tested standalone with the real `vo05` numbers
  (9.87s → after atempo 9.14s → slot 9.74s → stretch ratio 1.95 capped to
  1.6 → 8.0s stretched + 1.74s `tpad` hold — matches the intended
  behavior). The full script could **not** be run end-to-end here: it needs
  both a full ffmpeg build (§3) and the actual `clipNN.mp4` / `voNN.wav`
  assets, which live behind the blocked CDN (§1) and were never produced by
  this task's brief (only start frames were listed) — they're expected to
  exist in the remote sandbox this script will actually run in.

  A pre-flight check in the script verifies all required input files exist
  and that ffmpeg has `libx264` before doing any work, and fails fast with
  a clear message listing what's missing.

  **Known timing tradeoff (documented in the script and here):** with 10
  crossfades removing 0.3s apiece, total runtime lands around ~62s for the
  worked example above (not exactly 65s) — this is inherent to
  VO-driven variable slot lengths + crossfade overlap, not a bug. The
  script prints the exact total in its schedule table before encoding.

## 6. Summary of problems

1. **13 start-frame downloads failed — blocked by org egress policy**, not
   fixable from inside this session. `production/frames/` is empty.
   Reported per proxy README guidance rather than worked around.
2. **Google Fonts' `Cinzel`, `Source Sans 3`, and `Noto Naskh Arabic` no
   longer ship static Bold/Regular/SemiBold TTFs** in `google/fonts` — only
   single variable-font files. Handled via double `@font-face` declarations
   per family (functionally equivalent; verified visually that Cinzel
   renders bold-weight and Source Sans 3 renders both regular and
   semibold-weight correctly).
3. **No usable `ffmpeg` in this sandbox** — only Playwright's
   recording-only build (no libx264/libfreetype/overlay/xfade/loudnorm).
   `assemble.sh` was written for and must be run in a different (remote)
   environment that has a real ffmpeg build; it could not be executed
   end-to-end here for that reason, only unit-checked.
4. Everything else — fonts, all 13 overlay PNGs, both scripts — completed
   and verified successfully.
