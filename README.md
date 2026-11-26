# Codex image for Claude Code

Ask Claude Code for an image and it makes one through Codex, on your own ChatGPT plan. You don't need an API key or a server, and you don't install anything else yourself. The skill installs and updates Codex when it needs to.

## You need

- Claude Code on macOS, Linux or Windows (Windows untested). Claude Cowork isn't supported: its workspace resets every session, so Codex would need reinstalling and a fresh sign-in each time.
- A paid ChatGPT plan (Plus or above). Images count against that plan's image allowance.

## Install, once

In Claude Code:

```
/plugin marketplace add jwtco/codex-image-skill
/plugin install codex-image@codex-image
```

Then turn on updates: type `/plugin`, open **Marketplaces**, pick **codex-image**, and turn on auto-update. Fixes then reach you on their own.

## Use

Ask in plain words: "make a 4:5 Instagram image of ...", "edit this photo so ...", "use these two product shots to make ...". The first time, Claude installs Codex and opens the ChatGPT sign-in page in your browser.

## How it works

`plugins/codex-image/skills/codex-image/scripts/codex-image.sh` runs `codex exec` with Codex's built-in image tool, then moves the finished PNG from `~/.codex/generated_images/<session>/` to the path Claude asked for. Run it with `--help` for the options.
