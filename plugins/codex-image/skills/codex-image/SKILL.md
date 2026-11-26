---
name: codex-image
description: Make, edit or combine images through Codex on the user's ChatGPT plan. Use when asked for an image, photo, illustration or ad visual, or to edit, restyle or combine pictures.
user-invocable: true
argument-hint: "[what to make or change]"
---

# Codex image

Makes images with Codex's built-in image tool, on the ChatGPT account the user signs in with. Each image spends that plan's image allowance; nothing bills per image. Everything runs through `scripts/codex-image.sh` in this skill's folder, started as `bash <path>/codex-image.sh ...` so it runs even where unzipping dropped its run permission; its `--help` lists every option.

## Setup, once per session

Run `scripts/codex-image.sh setup` before the first image. It installs Codex with OpenAI's official installer when missing, updates it when too old, and checks the sign-in; when all is in place it takes a few seconds.

- Exit 3 means sign-in is needed. Run `codex login` in the background (`codex.exe` sits at `~/.codex/packages/standalone/current/bin/` when it is not on PATH yet): it opens the ChatGPT sign-in page in the user's browser. Tell the user to sign in there with their ChatGPT account, and show the link it printed in case no browser opened. When it finishes, run setup again. Image generation needs a paid ChatGPT plan (Plus or above).
- Exit 1 means install or update failed: show the error, which names the command to run by hand.

## Making an image

Choose the mode from what the user wants done with their pictures:

- A new picture from words: `make --prompt "..." --out <file>.png`
- A new picture guided by their images (a product, a person, a style): add `--ref <image>` per image, up to 5.
- A change to their picture that keeps the rest: add `--edit <image>`.

Each `make` takes 1 to 4 minutes, sometimes 8, so run it with Bash `run_in_background` and wait for the notice. For several images, run up to three at once, each with its own `--out`, because more at once makes Codex drop requests. Save into the user's working folder under descriptive names (`hero-v1.png`, `hero-v2.png`); the script refuses an existing file unless you pass `--force`, which you do only when the user asks to replace it.

When a run finishes, open the PNG with Read and check it against the brief: subject, any words spelled exactly, shape, nothing extra in frame. Show the user the image path. If it misses, run again with a prompt that names the fix, or `--edit` the result to fix one part.

## Writing the prompt

Describe the subject, setting, composition, light and style, and put any words that must appear in the image in quotes. Name the use and pass a matching `--size`: 1080x1350 for a 4:5 feed post, 1080x1920 for a 9:16 story or Reel, 1920x1080 for 16:9, 1024x1024 for square. The size is a request: Codex returns its closest native size, so crop afterwards when exact pixels matter. `--transparent` asks for a transparent background, for logos, stickers and cut-out products. Start with the default `--quality medium`; use `low` for quick drafts and `high` for a final.

## When a run fails

| Exit | Meaning | Next step |
|---|---|---|
| 2 | No image came back after two tries | Run `setup --update` once, then retry; if it fails again, show the user the Codex lines the script printed |
| 3 | Not signed in with ChatGPT | The sign-in step under Setup |
| 4 | The plan's image limit is reached | Tell the user the time Codex gave; retry only after it |
