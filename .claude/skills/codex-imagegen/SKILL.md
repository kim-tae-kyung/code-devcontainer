---
name: codex-imagegen
description: >-
  Generate or edit raster images (infographics, diagrams, illustrations,
  mockups, hero images, icons as PNG) through the Codex CLI's bundled
  `imagegen` skill (built-in `image_gen` tool, ChatGPT login, no
  OPENAI_API_KEY). Use when the user asks for an image, picture, infographic,
  illustration, or image edit, or names imagegen.
when_to_use: >-
  "make an infographic", "imagegen으로 인포그래픽 만들어줘", "generate a hero
  image", "edit this png", "이미지 만들어줘", "draw a diagram as an image".
argument-hint: "[output.png] [prompt]"
allowed-tools: Bash(codex *) Bash(mkdir *) Bash(python3 *)
---

# Codex image generation

Codex's bundled [`imagegen` skill](https://learn.chatgpt.com/docs/image-generation)
creates the image and copies it to the destination named in the prompt. This
skill chooses the destination and verifies the result.

## Rules

- Run `codex exec --ephemeral --skip-git-repo-check -C <destination dir>`
  itself as the command, with no `-s` and no `timeout`, `nohup` or `&`. One
  image: foreground, `timeout: 1800000`. Several: one
  `run_in_background: true` call each, `timeout: 7200000`, in one message;
  wait for the notifications.
- End argument prompts with `< /dev/null`
  ([codex#20919](https://github.com/openai/codex/issues/20919)); use
  `- < /abs/tmp/<file>` for prompts with apostrophes or several paragraphs.
  Send stderr to a uniquely named log, never to `/dev/null`. `/abs/tmp` is
  the session's scratchpad directory, or `/tmp` without one.
- The prompt must contain the literal `$imagegen`; keep it in single quotes or
  a prompt file.
- Destination: an absolute `.png` path inside the project (default
  `<cwd>/assets/<slug>.png`) that does not exist yet, unless the user asked to
  overwrite. Create its directory with `mkdir -p` first.
- Reference or edit-target images: put `-i <file>...` right after `exec` and
  follow it with another option, or it takes the prompt as a file
  ([codex#30106](https://github.com/openai/codex/issues/30106)). Name each
  image's role in the prompt.
- Describe the image as the user did; add only size, exact quoted text, style
  and exclusions. Ask only for missing facts that change the result; never
  invent data.

## Generate

```bash
mkdir -p /abs/project/assets
codex exec --ephemeral --skip-git-repo-check -C /abs/project/assets '$imagegen Create a 1536x1024 flat infographic titled "Onboarding in 3 steps" with three numbered boxes: "Sign up", "Verify email", "Create a project". White background, no other text. Copy the final PNG to /abs/project/assets/onboarding.png and print that path as the last line.' < /dev/null 2> /abs/tmp/codex-imagegen-onboarding.log
```

## Edit

```bash
codex exec -i /abs/project/assets/hero.png --ephemeral --skip-git-repo-check -C /abs/project/assets '$imagegen The attached image is the edit target. Change only the background to a warm sunset gradient. Save the result as /abs/project/assets/hero-sunset.png and print that path as the last line.' < /dev/null 2> /abs/tmp/codex-imagegen-hero.log
```

## Verify

1. Check the exit code and Codex's message.
2. Check the PNG header, dimensions and size:

   ```bash
   python3 -c 'import os,struct,sys; p=sys.argv[1]; b=open(p,"rb").read(24); assert b[:8]==b"\x89PNG\r\n\x1a\n", "not a PNG"; w,h=struct.unpack(">II",b[16:24]); print(f"{p}: {w}x{h}, {os.path.getsize(p)} bytes")' /abs/project/assets/onboarding.png
   ```

3. Open the file with the Read tool and confirm it shows what was asked. If
   not, make one corrective attempt within the original scope.

If the destination is missing but Codex names the generated file, verify that
file and copy it to the destination without overwriting. Otherwise report the
failure. Report the path, dimensions and size; call the image verified only
after steps 2 and 3. Do not upload it unless asked.
