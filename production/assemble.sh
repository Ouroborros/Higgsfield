#!/usr/bin/env bash
#
# assemble.sh — assembles the vertical (1080x1920) corporate explainer.
#
# Expects to be run from a directory (WORK_DIR, default: current dir) that
# contains:
#   clip01.mp4 .. clip08.mp4        source clips for scenes 1-8 (~5s each;
#                                    clips 1, 8, 10 are 1080x1920, the rest
#                                    are 720x1280 — both are upscaled/cropped
#                                    to 1080x1920 here)
#   clip09a.mp4 clip09b.mp4 clip09c.mp4   ~3s source clips for scene 9 montage
#   clip10.mp4                      source clip for scene 10 (~5s)
#   scene11.png                     still frame for the closing card (scene 11)
#   vo01.wav .. vo10.wav            voiceover for scenes 1-10 (scene 11 is VO-silent)
#   ov01.png .. ov10.png            text overlays for scenes 1-10 (transparent, 1080x1920)
#   ov11a.png ov11b.png ov11c.png   three timed closing cards for scene 11
#
# The scene timeline is NOT a fixed slot plan — it is computed at runtime
# from each VO file's real (post-pace-up) duration, because VO lengths vary
# a lot (from ~3.2s to ~9.9s) and a fixed plan would clip or starve some
# scenes. See "Timeline plan" below.
#
# Output: emft-explainer.mp4 (H.264 yuv420p, CRF 18, AAC 192k, faststart, 1080x1920)
#
# Usage:
#   WORK_DIR=/path/to/assets ./assemble.sh
#   (or just: cd /path/to/assets && /path/to/assemble.sh)
#
# Requires a full ffmpeg/ffprobe build with libx264 + libfreetype on PATH
# (override with FFMPEG_BIN / FFPROBE_BIN env vars).

set -euo pipefail

# ---------------------------------------------------------------------------
# Config
# ---------------------------------------------------------------------------
WORK_DIR="${WORK_DIR:-.}"
cd "$WORK_DIR"

FFMPEG_BIN="${FFMPEG_BIN:-ffmpeg}"
FFPROBE_BIN="${FFPROBE_BIN:-ffprobe}"
OUT_FILE="${OUT_FILE:-emft-explainer.mp4}"
TMP_DIR="${TMP_DIR:-./_assemble_tmp}"
FPS=30
W=1080
H=1920
XFADE_DUR=0.3     # video-only crossfade between scenes (set to 0 to force hard cuts)
OVERLAY_FADE=0.4
ATEMPO=1.08        # mild VO pace-up applied before measuring real duration
VO_LEAD=0.25        # VO starts this many seconds after its scene's on-timeline start
S11_DUR=5.5         # fixed closing-card scene length (no VO)
STRETCH_CAP=1.6     # max setpts stretch factor applied to a video clip

mkdir -p "$TMP_DIR"

log()  { printf '[assemble] %s\n' "$*" >&2; }
warn() { printf '[assemble][WARN] %s\n' "$*" >&2; }
die()  { printf '[assemble][ERROR] %s\n' "$*" >&2; exit 1; }
faw()  { awk "BEGIN{printf \"%.3f\", $1}"; }   # float-awk one-liner helper

# ---------------------------------------------------------------------------
# Preflight: binaries
# ---------------------------------------------------------------------------
command -v "$FFMPEG_BIN"  >/dev/null 2>&1 || die "ffmpeg not found (set FFMPEG_BIN). Must be a full build with libx264+libfreetype, not a stripped-down one."
command -v "$FFPROBE_BIN" >/dev/null 2>&1 || die "ffprobe not found (set FFPROBE_BIN)."
# Capture output first: with pipefail, `| grep -q` can kill ffmpeg with
# SIGPIPE on early match and fail the whole pipeline despite the match.
enc="$("$FFMPEG_BIN" -hide_banner -encoders 2>/dev/null || true)"; grep -q libx264 <<<"$enc" || die "ffmpeg build has no libx264 encoder."

# ---------------------------------------------------------------------------
# Preflight: required input files
# ---------------------------------------------------------------------------
REQUIRED_FILES=(
  clip01.mp4 clip02.mp4 clip03.mp4 clip04.mp4 clip05.mp4 clip06.mp4 clip07.mp4 clip08.mp4
  clip09a.mp4 clip09b.mp4 clip09c.mp4
  clip10.mp4
  scene11.png
  vo01.wav vo02.wav vo03.wav vo04.wav vo05.wav vo06.wav vo07.wav vo08.wav vo09.wav vo10.wav
  ov01.png ov02.png ov03.png ov04.png ov05.png ov06.png ov07.png ov08.png ov09.png ov10.png
  ov11a.png ov11b.png ov11c.png
)
missing=0
for f in "${REQUIRED_FILES[@]}"; do
  [[ -s "$f" ]] || { warn "missing required input: $f"; missing=1; }
done
[[ "$missing" -eq 0 ]] || die "one or more required input files are missing from $WORK_DIR (see warnings above)."

probe_dur() { "$FFPROBE_BIN" -v error -show_entries format=duration -of default=noprint_wrappers=1:nokey=1 "$1"; }

# ---------------------------------------------------------------------------
# 1) Process VO: apply atempo, measure real durations, derive scene slots
# ---------------------------------------------------------------------------
log "Processing VO (atempo=${ATEMPO}) and measuring real durations..."
VO_FILES=(vo01.wav vo02.wav vo03.wav vo04.wav vo05.wav vo06.wav vo07.wav vo08.wav vo09.wav vo10.wav)
VO_DUR=()
for i in "${!VO_FILES[@]}"; do
  src="${VO_FILES[$i]}"
  proc="$TMP_DIR/vo$(printf '%02d' $((i+1)))_proc.wav"
  "$FFMPEG_BIN" -y -hide_banner -loglevel error -i "$src" -filter:a "atempo=${ATEMPO}" -c:a pcm_s16le "$proc"
  d=$(probe_dur "$proc")
  VO_DUR[$i]="$d"
  log "  $src -> $(basename "$proc"): ${d}s (atempo ${ATEMPO})"
done

# Scenes 1-8 and 10 map to VO index 0-7 and 8 respectively (VO index 8 = vo09
# is scene 9's montage VO; VO index 9 = vo10 is scene 10's VO). Mapping:
#   scene 1..8  <- vo01..vo08  (VO_DUR[0..7])
#   scene 9     <- vo09        (VO_DUR[8])   (montage: 9a/9b/9c share this VO)
#   scene 10    <- vo10        (VO_DUR[9])
#   scene 11    <- none (fixed 5.5s)
SCENE_DUR=()
for i in 0 1 2 3 4 5 6 7; do                      # scenes 1-8
  d="${VO_DUR[$i]}"
  SCENE_DUR[$i]=$(faw "($d+0.6 > 3.5) ? $d+0.6 : 3.5")
done
SCENE_DUR[8]=$(faw "(${VO_DUR[8]}+0.6 > 4.2) ? ${VO_DUR[8]}+0.6 : 4.2")   # scene 9 (montage)
SCENE_DUR[9]=$(faw "(${VO_DUR[9]}+0.6 > 3.5) ? ${VO_DUR[9]}+0.6 : 3.5")   # scene 10
SCENE_DUR[10]="$S11_DUR"                                                  # scene 11 (fixed, no VO)

SCENE9_SUB=$(faw "${SCENE_DUR[8]}/3")   # each of clip09a/b/c gets this long

# ---------------------------------------------------------------------------
# 2) Compute scene start times on the crossfaded timeline + VO start times,
#    print the schedule for verification before doing any heavy encoding.
# ---------------------------------------------------------------------------
SCENE_START=()
SCENE_START[0]=0
for i in 1 2 3 4 5 6 7 8 9 10; do
  prev=$((i-1))
  SCENE_START[$i]=$(faw "${SCENE_START[$prev]} + ${SCENE_DUR[$prev]} - ${XFADE_DUR}")
done

printf '\n[assemble] ---- SCHEDULE ------------------------------------------------------\n' >&2
printf '[assemble] %-7s %-9s %-9s %-9s %-9s %-9s\n' "scene" "slot(s)" "start" "end" "vo_start" "vo_end" >&2
for i in 0 1 2 3 4 5 6 7 8 9 10; do
  s="${SCENE_START[$i]}"
  d="${SCENE_DUR[$i]}"
  e=$(faw "$s+$d")
  if [[ "$i" -lt 10 ]]; then
    vs=$(faw "$s+${VO_LEAD}")
    ve=$(faw "$vs+${VO_DUR[$i]}")
  else
    vs="--"; ve="--"
  fi
  printf '[assemble] s%-6s %-9s %-9s %-9s %-9s %-9s\n' "$((i+1))" "$d" "$s" "$e" "$vs" "$ve" >&2
done
final_dur_preview=$(faw "${SCENE_START[10]}+${SCENE_DUR[10]}")
printf '[assemble] estimated total runtime: %ss\n' "$final_dur_preview" >&2
printf '[assemble] -----------------------------------------------------------------------\n\n' >&2

# ---------------------------------------------------------------------------
# Helpers: video normalization
# ---------------------------------------------------------------------------
BASE_VF="scale=${W}:${H}:force_original_aspect_ratio=increase,crop=${W}:${H},setsar=1,fps=${FPS}"

# build_scene_video CLIP_IN SLOT_SECONDS OUT
#   Normalizes CLIP_IN to 1080x1920@30fps and makes it exactly SLOT_SECONDS
#   long: trims if the clip is already long enough, otherwise slows it down
#   (setpts, capped at STRETCH_CAP) and, if still short, holds the last
#   frame (tpad stop_mode=clone) for the remainder.
build_scene_video() {
  local in="$1" slot="$2" out="$3"
  local clip_dur vf
  clip_dur=$(probe_dur "$in")
  if awk -v s="$slot" -v c="$clip_dur" 'BEGIN{exit !(s<=c)}'; then
    vf="$BASE_VF"
  else
    local ratio stretched pad
    ratio=$(faw "$slot/$clip_dur");
    if awk -v r="$ratio" -v cap="$STRETCH_CAP" 'BEGIN{exit !(r>cap)}'; then ratio="$STRETCH_CAP"; fi
    stretched=$(faw "$clip_dur*$ratio")
    vf="${BASE_VF},setpts=${ratio}*PTS"
    if awk -v st="$stretched" -v s="$slot" 'BEGIN{exit !(st < s - 0.02)}'; then
      pad=$(faw "$slot-$stretched")
      vf="${vf},tpad=stop_mode=clone:stop_duration=${pad}"
    fi
    # setpts produces VFR timestamps; force CFR again so xfade offsets stay exact
    vf="${vf},fps=${FPS}"
  fi
  "$FFMPEG_BIN" -y -hide_banner -loglevel error -i "$in" -vf "$vf" \
    -an -t "$slot" -c:v libx264 -preset veryfast -crf 12 -pix_fmt yuv420p "$out"
}

overlay_full() {
  local base="$1" png="$2" dur="$3" out="$4"
  local fade_out_st
  fade_out_st=$(faw "$dur-${OVERLAY_FADE}")
  "$FFMPEG_BIN" -y -hide_banner -loglevel error \
    -i "$base" -loop 1 -t "$dur" -i "$png" \
    -filter_complex "
      [1:v]format=rgba,
           fade=t=in:st=0:d=${OVERLAY_FADE}:alpha=1,
           fade=t=out:st=${fade_out_st}:d=${OVERLAY_FADE}:alpha=1[ov];
      [0:v][ov]overlay=0:0:format=auto:shortest=1[outv]
    " \
    -map "[outv]" -an -t "$dur" -c:v libx264 -preset veryfast -crf 12 -pix_fmt yuv420p "$out"
}

# overlay_scene11 BASE_IN OV_A OV_B OV_C TOTAL_DUR OUT
#   Splits TOTAL_DUR into 3 equal windows (ov11a/b/c), each with a 0.4s
#   fade in/out inside its own window.
overlay_scene11() {
  local base="$1" ova="$2" ovb="$3" ovc="$4" dur="$5" out="$6"
  local w t1 t2 fo1 fi2 fo2 fi3 fo3
  w=$(faw "$dur/3")
  t1="$w"; t2=$(faw "2*$w")
  fo1=$(faw "$t1-${OVERLAY_FADE}")
  fi2="$t1"; fo2=$(faw "$t2-${OVERLAY_FADE}")
  fi3="$t2"; fo3=$(faw "$dur-${OVERLAY_FADE}")
  # All three overlay inputs run the FULL scene duration on a 0-based timeline;
  # the fade st values and the overlay enable windows do the timing. (-itsoffset
  # PTS shifting is unreliable with -loop 1 image inputs.)
  "$FFMPEG_BIN" -y -hide_banner -loglevel error \
    -i "$base" \
    -loop 1 -t "$dur" -i "$ova" \
    -loop 1 -t "$dur" -i "$ovb" \
    -loop 1 -t "$dur" -i "$ovc" \
    -filter_complex "
      [1:v]format=rgba,fade=t=in:st=0:d=${OVERLAY_FADE}:alpha=1,fade=t=out:st=${fo1}:d=${OVERLAY_FADE}:alpha=1[a];
      [2:v]format=rgba,fade=t=in:st=${fi2}:d=${OVERLAY_FADE}:alpha=1,fade=t=out:st=${fo2}:d=${OVERLAY_FADE}:alpha=1[b];
      [3:v]format=rgba,fade=t=in:st=${fi3}:d=${OVERLAY_FADE}:alpha=1,fade=t=out:st=${fo3}:d=${OVERLAY_FADE}:alpha=1[c];
      [0:v][a]overlay=0:0:format=auto:enable='between(t,0,${t1})'[x1];
      [x1][b]overlay=0:0:format=auto:enable='between(t,${t1},${t2})'[x2];
      [x2][c]overlay=0:0:format=auto:enable='between(t,${t2},${dur})'[outv]
    " \
    -map "[outv]" -an -t "$dur" -c:v libx264 -preset veryfast -crf 12 -pix_fmt yuv420p "$out"
}

# ---------------------------------------------------------------------------
# 3) Build + composite each scene
# ---------------------------------------------------------------------------
log "Building scenes 1-8..."
CLIPS_1_8=(clip01.mp4 clip02.mp4 clip03.mp4 clip04.mp4 clip05.mp4 clip06.mp4 clip07.mp4 clip08.mp4)
OVS_1_8=(ov01.png ov02.png ov03.png ov04.png ov05.png ov06.png ov07.png ov08.png)
for i in 0 1 2 3 4 5 6 7; do
  n=$((i+1))
  build_scene_video "${CLIPS_1_8[$i]}" "${SCENE_DUR[$i]}" "$TMP_DIR/base_s${n}.mp4"
  overlay_full "$TMP_DIR/base_s${n}.mp4" "${OVS_1_8[$i]}" "${SCENE_DUR[$i]}" "$TMP_DIR/scene$(printf '%02d' $n).mp4"
done

log "Building scene 9 (montage 9a+9b+9c @ ${SCENE9_SUB}s each = ${SCENE_DUR[8]}s)..."
build_scene_video clip09a.mp4 "$SCENE9_SUB" "$TMP_DIR/base_s9a.mp4"
build_scene_video clip09b.mp4 "$SCENE9_SUB" "$TMP_DIR/base_s9b.mp4"
build_scene_video clip09c.mp4 "$SCENE9_SUB" "$TMP_DIR/base_s9c.mp4"
printf "file '%s'\nfile '%s'\nfile '%s'\n" \
  "$(realpath "$TMP_DIR/base_s9a.mp4")" "$(realpath "$TMP_DIR/base_s9b.mp4")" "$(realpath "$TMP_DIR/base_s9c.mp4")" \
  > "$TMP_DIR/s9_concat.txt"
"$FFMPEG_BIN" -y -hide_banner -loglevel error -f concat -safe 0 -i "$TMP_DIR/s9_concat.txt" \
  -c:v libx264 -preset veryfast -crf 12 -pix_fmt yuv420p -an "$TMP_DIR/base_s9.mp4"
overlay_full "$TMP_DIR/base_s9.mp4" ov09.png "${SCENE_DUR[8]}" "$TMP_DIR/scene09.mp4"

log "Building scene 10 (${SCENE_DUR[9]}s)..."
build_scene_video clip10.mp4 "${SCENE_DUR[9]}" "$TMP_DIR/base_s10.mp4"
overlay_full "$TMP_DIR/base_s10.mp4" ov10.png "${SCENE_DUR[9]}" "$TMP_DIR/scene10.mp4"

log "Building scene 11 (still image, slow zoom-in, ${S11_DUR}s)..."
Z_FRAMES=$(faw "${S11_DUR}*${FPS}")
"$FFMPEG_BIN" -y -hide_banner -loglevel error -loop 1 -t "$S11_DUR" -i scene11.png \
  -vf "${BASE_VF},zoompan=z='min(1.0+0.12*(on/${Z_FRAMES}),1.12)':d=1:x='iw/2-(iw/zoom/2)':y='ih/2-(ih/zoom/2)':s=${W}x${H}:fps=${FPS}" \
  -an -t "$S11_DUR" -c:v libx264 -preset veryfast -crf 12 -pix_fmt yuv420p "$TMP_DIR/base_s11.mp4"
overlay_scene11 "$TMP_DIR/base_s11.mp4" ov11a.png ov11b.png ov11c.png "$S11_DUR" "$TMP_DIR/scene11_final.mp4"

# ---------------------------------------------------------------------------
# 4) Concat all 11 scenes with xfade crossfades (falls back to hard concat
#    if XFADE_DUR=0)
# ---------------------------------------------------------------------------
SCENE_FILES=(
  "$TMP_DIR/scene01.mp4" "$TMP_DIR/scene02.mp4" "$TMP_DIR/scene03.mp4" "$TMP_DIR/scene04.mp4"
  "$TMP_DIR/scene05.mp4" "$TMP_DIR/scene06.mp4" "$TMP_DIR/scene07.mp4" "$TMP_DIR/scene08.mp4"
  "$TMP_DIR/scene09.mp4" "$TMP_DIR/scene10.mp4" "$TMP_DIR/scene11_final.mp4"
)
inputs=()
for f in "${SCENE_FILES[@]}"; do inputs+=(-i "$f"); done

if awk -v x="$XFADE_DUR" 'BEGIN{exit !(x>0)}'; then
  log "Concatenating scenes with ${XFADE_DUR}s xfade crossfades..."
  filter=""
  prev_label="0:v"
  running="${SCENE_DUR[0]}"
  for i in "${!SCENE_FILES[@]}"; do
    [[ "$i" -eq 0 ]] && continue
    offset=$(faw "$running-${XFADE_DUR}")
    next_label="v$i"
    filter+="[${prev_label}][${i}:v]xfade=transition=fade:duration=${XFADE_DUR}:offset=${offset}[${next_label}];"
    prev_label="$next_label"
    running=$(faw "$running+${SCENE_DUR[$i]}-${XFADE_DUR}")
  done
  filter="${filter%;}"
  "$FFMPEG_BIN" -y -hide_banner -loglevel error "${inputs[@]}" \
    -filter_complex "$filter" -map "[${prev_label}]" \
    -c:v libx264 -preset veryfast -crf 12 -pix_fmt yuv420p "$TMP_DIR/video_concat.mp4"
else
  log "XFADE_DUR=0 — using hard-cut concat instead."
  : > "$TMP_DIR/concat_list.txt"
  for f in "${SCENE_FILES[@]}"; do printf "file '%s'\n" "$(realpath "$f")" >> "$TMP_DIR/concat_list.txt"; done
  "$FFMPEG_BIN" -y -hide_banner -loglevel error -f concat -safe 0 -i "$TMP_DIR/concat_list.txt" \
    -c:v libx264 -preset veryfast -crf 12 -pix_fmt yuv420p "$TMP_DIR/video_concat.mp4"
fi

# ---------------------------------------------------------------------------
# 5) Audio: place processed VO at each scene's computed start + VO_LEAD,
#    mix, loudnorm
# ---------------------------------------------------------------------------
log "Building audio mix (adelay per computed scene start + amix + loudnorm)..."
vo_inputs=()
for i in "${!VO_FILES[@]}"; do
  vo_inputs+=(-i "$TMP_DIR/vo$(printf '%02d' $((i+1)))_proc.wav")
done

afilter=""
amix_labels=""
for i in "${!VO_FILES[@]}"; do
  vo_start=$(faw "${SCENE_START[$i]}+${VO_LEAD}")
  delay_ms=$(awk -v v="$vo_start" 'BEGIN{printf "%d", (v*1000)+0.5}')
  afilter+="[${i}:a]adelay=${delay_ms}|${delay_ms},apad[a${i}];"
  amix_labels+="[a${i}]"
done
afilter+="${amix_labels}amix=inputs=${#VO_FILES[@]}:normalize=0:dropout_transition=0[amixed];"
afilter+="[amixed]loudnorm=I=-16:TP=-1.5:LRA=11[aout]"

# -t is mandatory here: every apad stream is infinite and amix follows the
# longest input, so an unbounded mix never terminates.
"$FFMPEG_BIN" -y -hide_banner -loglevel error "${vo_inputs[@]}" \
  -filter_complex "$afilter" -map "[aout]" -t "$final_dur_preview" -c:a pcm_s16le "$TMP_DIR/audio_mix.wav"

# ---------------------------------------------------------------------------
# 6) Final mux + encode
# ---------------------------------------------------------------------------
log "Final mux: video + audio -> ${OUT_FILE}"
"$FFMPEG_BIN" -y -hide_banner -loglevel error \
  -i "$TMP_DIR/video_concat.mp4" -i "$TMP_DIR/audio_mix.wav" \
  -map 0:v -map 1:a \
  -c:v libx264 -preset slow -crf 18 -pix_fmt yuv420p \
  -c:a aac -b:a 192k \
  -movflags +faststart \
  -shortest \
  -s "${W}x${H}" \
  "$OUT_FILE"

log "Done: $OUT_FILE"
"$FFPROBE_BIN" -v error -show_entries format=duration,size -of default=noprint_wrappers=1 "$OUT_FILE" || true
