#!/usr/bin/env bash
# codex-image: make, edit and compose images through the Codex CLI on the
# user's own ChatGPT plan. No API key, no server. macOS, Linux, and Windows
# through the Git Bash that Claude Code uses there.
set -uo pipefail

MIN_VERSION="0.160.0" # first release whose image tool takes transparent_background
CODEX_HOME_DIR="${CODEX_HOME:-$HOME/.codex}"
case "$(uname -s)" in MINGW*|MSYS*|CYGWIN*) ON_WINDOWS=1 ;; *) ON_WINDOWS=0 ;; esac
if [ "$ON_WINDOWS" = 1 ]; then INSTALL_URL="https://chatgpt.com/codex/install.ps1"; else INSTALL_URL="https://chatgpt.com/codex/install.sh"; fi

usage() {
  cat <<'EOF'
Usage:
  codex-image.sh setup [--update]
      Install Codex if it is missing, update it if older than 0.160.0 (or
      always, with --update), then check the ChatGPT login.
  codex-image.sh make --prompt TEXT --out FILE.png [options]
      Make one image and print its saved path. Takes 1-4 minutes, up to 8.
      --ref IMG       reference image: a new picture guided by it (repeat, max 5)
      --edit IMG      image to change: the edit keeps it as the canvas (repeat, max 5)
      --size WxH      size and shape to ask for, e.g. 1080x1350 (default 1024x1024)
      --quality Q     low | medium | high (default medium)
      --transparent   transparent background
      --force         overwrite FILE.png if it already exists

Exit codes: 0 done, 1 bad input or setup failed, 2 no image came back,
3 ChatGPT login needed, 4 ChatGPT plan image limit reached.
EOF
}

die() { echo "error: $2" >&2; exit "$1"; }

find_codex() {
  local c
  c="$(command -v codex 2>/dev/null)" && { echo "$c"; return 0; }
  # The official installer's own locations first, so a fresh install works
  # before the shell's PATH picks it up.
  for c in "$CODEX_HOME_DIR/packages/standalone/current/bin/codex.exe" "$CODEX_HOME_DIR/packages/standalone/current/bin/codex" \
           "$HOME/.local/bin/codex" /opt/homebrew/bin/codex /usr/local/bin/codex; do
    [ -x "$c" ] && { echo "$c"; return 0; }
  done
  return 1
}

# 0 when version $1 >= $2 (dotted numbers).
version_ge() {
  awk -v a="$1" -v b="$2" 'BEGIN {
    n = split(a, x, "."); m = split(b, y, ".");
    for (i = 1; i <= (n > m ? n : m); i++) {
      if ((x[i] + 0) > (y[i] + 0)) exit 0;
      if ((x[i] + 0) < (y[i] + 0)) exit 1;
    }
    exit 0 }'
}

codex_version() { "$1" --version 2>/dev/null | grep -Eo '[0-9]+\.[0-9]+\.[0-9]+' | head -1; }

cmd_setup() {
  local force_update=0 codex ver status
  [ "${1:-}" = "--update" ] && force_update=1

  if ! codex="$(find_codex)"; then
    echo "Codex is not installed. Installing it with the official installer ($INSTALL_URL)..."
    if [ "$ON_WINDOWS" = 1 ]; then
      powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "\$env:CODEX_NON_INTERACTIVE=1; irm $INSTALL_URL | iex" </dev/null \
        || die 1 "the Codex installer failed. In PowerShell run: irm $INSTALL_URL | iex"
    else
      curl -fsSL "$INSTALL_URL" | CODEX_NON_INTERACTIVE=1 sh || die 1 "the Codex installer failed. Install it by hand: curl -fsSL $INSTALL_URL | sh"
    fi
    codex="$(find_codex)" || die 1 "Codex installed but is not on PATH. Open a new terminal and run setup again."
  fi

  ver="$(codex_version "$codex")"
  [ -n "$ver" ] || die 1 "could not read the Codex version from $codex --version"
  if [ "$force_update" = 1 ] || ! version_ge "$ver" "$MIN_VERSION"; then
    echo "Updating Codex (now $ver)..."
    "$codex" update </dev/null || die 1 "codex update failed. Run it by hand: codex update"
    ver="$(codex_version "$codex")"
    version_ge "$ver" "$MIN_VERSION" || die 1 "Codex is still $ver after updating; it needs $MIN_VERSION or later."
  fi

  status="$("$codex" login status 2>&1 | tail -1)"
  case "$status" in
    *"Logged in using ChatGPT"*) echo "ready: Codex $ver, signed in with ChatGPT" ;;
    *"API key"*) die 3 "Codex is signed in with an API key, which bills per image. Sign in with ChatGPT instead: codex logout, then codex login" ;;
    *) die 3 "Codex is not signed in. Run codex login (it opens the ChatGPT sign-in page in the browser) and sign in with your ChatGPT account" ;;
  esac
}

build_prompt() {
  # $1 prompt, $2 size, $3 quality, $4 transparent(0/1), $5 mode, $6 image count
  local lead alpha=""
  [ "$4" = 1 ] && alpha=" Set transparent_background to true: real alpha transparency around the subject, no backdrop, no shadow, no checkerboard pattern."
  case "$5" in
    edit) if [ "$6" -gt 1 ]; then lead="You have $6 attached images (in order). Use them to edit per this instruction: $1"
          else lead="Edit the attached image per this instruction: $1"; fi ;;
    ref)  lead="Using the $6 attached reference image(s) as style, subject and composition guidance, create this new image: $1
The references guide a fresh composition; they are not a canvas to modify. If no roles are given, the first is the main subject and the rest are style or context." ;;
    *)    lead="Create this image: $1" ;;
  esac
  printf '%s\n\n%s%s\n\nResolution: %s\nQuality: %s\n\nAfter the image tool completes, stop. Leave its generated file in place.\n' \
    "Use the built-in image_gen.imagegen tool exactly once for this request. Do not use MCP image tools or shell commands." \
    "$lead" "$alpha" "$2" "$3"
}

cmd_make() {
  local prompt="" out="" size="1024x1024" quality="medium" transparent=0 force=0 mode="new"
  local -a images=()
  while [ $# -gt 0 ]; do
    case "$1" in
      --prompt) prompt="${2:-}"; shift 2 ;;
      --out) out="${2:-}"; shift 2 ;;
      --size) size="${2:-}"; shift 2 ;;
      --quality) quality="${2:-}"; shift 2 ;;
      --transparent) transparent=1; shift ;;
      --force) force=1; shift ;;
      --ref|--edit)
        local m="${1#--}"
        [ "$mode" = new ] || [ "$mode" = "$m" ] || die 1 "use --ref (new picture guided by images) or --edit (change an image), not both"
        mode="$m"; [ -f "${2:-}" ] || die 1 "image not found: ${2:-}"
        images+=("$2"); shift 2 ;;
      -h|--help) usage; exit 0 ;;
      *) die 1 "unknown option: $1 (see --help)" ;;
    esac
  done
  [ -n "$prompt" ] || die 1 "--prompt is required"
  [ -n "$out" ] || die 1 "--out is required"
  [ "${#images[@]}" -le 5 ] || die 1 "at most 5 images per call"
  case "$quality" in low|medium|high) ;; *) die 1 "--quality must be low, medium or high" ;; esac
  [[ "$size" =~ ^[0-9]+x[0-9]+$ ]] || die 1 "--size must look like 1080x1350"
  case "$out" in *.png) ;; *) out="$out.png" ;; esac
  mkdir -p "$(dirname "$out")" || die 1 "cannot create the folder for $out"
  out="$(cd "$(dirname "$out")" && pwd)/$(basename "$out")"
  [ -e "$out" ] && [ "$force" = 0 ] && die 1 "$out already exists; pick another name or pass --force"

  local codex; codex="$(find_codex)" || die 1 "Codex is not installed. Run: codex-image.sh setup"

  local text; text="$(build_prompt "$prompt" "$size" "$quality" "$transparent" "$mode" "${#images[@]}")"
  local -a cmd=("$codex" exec --skip-git-repo-check --sandbox workspace-write --ephemeral --ignore-user-config
    -c features.image_generation=true -c 'model_reasoning_effort="medium"')
  local img; for img in ${images[@]+"${images[@]}"}; do cmd+=(-i "$img"); done

  local attempt log work sid png
  for attempt in 1 2; do
    work="$(mktemp -d "${TMPDIR:-/tmp}/codex-image.XXXXXX")"
    log="$work/codex.log"
    # `--` stops -i from swallowing the prompt; stdin closed so nothing is appended to it.
    "${cmd[@]}" -C "$work" -- "$text" </dev/null >"$log" 2>&1
    sid="$(grep -Eio 'session id:[[:space:]]*[0-9a-f-]{36}' "$log" | head -1 | grep -Eo '[0-9a-f-]{36}$')"
    png=""
    [ -n "$sid" ] && png="$(ls -t "$CODEX_HOME_DIR/generated_images/$sid"/*.png 2>/dev/null | head -1)"
    if [ -n "$png" ]; then
      mv "$png" "$out" || die 1 "could not save to $out"
      rmdir "$CODEX_HOME_DIR/generated_images/$sid" 2>/dev/null
      rm -rf "$work"
      echo "saved: $out"
      return 0
    fi
    if grep -Eqi 'usage limit|rate limit|try again at|quota' "$log"; then
      grep -Ei 'usage limit|rate limit|try again at|quota' "$log" | tail -2 >&2
      rm -rf "$work"; die 4 "the ChatGPT plan's image limit is reached; wait for the time above and try again"
    fi
    if grep -Eqi 'not logged in|unauthorized|status 401' "$log"; then
      rm -rf "$work"; die 3 "Codex needs a ChatGPT login. Run: codex login"
    fi
    if [ "$attempt" = 1 ]; then echo "no image came back; retrying once..." >&2; rm -rf "$work"; fi
  done
  echo "--- last lines from Codex ---" >&2; tail -15 "$log" >&2
  rm -rf "$work"
  die 2 "no image came back after two tries. Run: codex-image.sh setup --update, then try again"
}

case "${1:-}" in
  setup) shift; cmd_setup "$@" ;;
  make) shift; cmd_make "$@" ;;
  -h|--help|"") usage ;;
  *) die 1 "unknown command: $1 (see --help)" ;;
esac
