# Remote edition

Upload `SKILL.md` from this folder in Freebuff: **Settings -> Skills -> Upload**.
It is one file, under 50 KB. The limits are 1,000 characters for the
description, 50,000 for the instructions, 100 files and 2.5 MB.

## Current status

The active pin, layout, byte count, description length and path count are in
[`pin.json`](pin.json). This file is the single status record. Do not copy
those values into other documents.

Check that the skill matches the pin and that every path exists:

```bash
node remote-edition/rebuild.mjs --verify
# verified <n> paths at <pin> (GitHub tree); <bytes> bytes; description <n>; pin.json agrees
```

The `layout` field in [`pin.json`](pin.json) says which layout is active. While
it is `legacy`, the remote edition uses only paths that exist at the pin. The
new layout is published on `main`, but the remote edition stays on that verified
legacy pin until you switch it.

## Switch to the new layout

The reorganized corpus is published on `main`. The remote edition still uses the
verified legacy pin. Switch when you are ready.

1. Confirm the pushed commit and rebuild the remote edition and its status file.

   ```bash
   git fetch origin main
   PIN=$(git rev-parse origin/main)
   node remote-edition/rebuild.mjs --pin "$PIN"
   ```

   The builder:

   - reads the new local `SKILL.md`;
   - fetches the GitHub tree for `$PIN`;
   - checks every referenced path at that commit;
   - checks the 50,000-byte instruction limit and the 1,000-character
     description limit;
   - writes `remote-edition/SKILL.md` and `remote-edition/pin.json` only if
     every check passes.

   A missing path prints `FAIL` and neither file is changed.

2. Upload the rebuilt `remote-edition/SKILL.md`.

3. Check both fetch routes. Both must return `200`.

   ```bash
   curl -fsS -o /dev/null -w '%{http_code}\n' \
     "https://raw.githubusercontent.com/polar421/universal-software-engineering/$PIN/references/languages/rust/rust.md"
   curl -fsS -o /dev/null -w '%{http_code}\n' \
     "https://github.com/polar421/universal-software-engineering/raw/$PIN/references/languages/rust/rust.md"
   ```

4. Commit the rebuilt skill and status as a follow-up:

   ```bash
   git add remote-edition/SKILL.md remote-edition/pin.json
   git commit -m "docs: pin the remote edition to the reorganized corpus"
   ```

## Dry run

Use the local tree to test the new-layout build without touching the uploaded
file. `--local` requires an output path outside `remote-edition/SKILL.md`.

```bash
node remote-edition/rebuild.mjs \
  --pin 5bf104612637df6c35dc6d1203ec80eae71bd63e \
  --local --output /tmp/remote-new.md
```

## Roll back

If the follow-up commit is not made yet, discard the working-tree build:

```bash
git restore remote-edition/SKILL.md remote-edition/pin.json
node remote-edition/rebuild.mjs --verify
```

If the follow-up commit is already made, revert it:

```bash
git revert <follow-up-sha>
node remote-edition/rebuild.mjs --verify
```

## Why the remote edition is pinned

A pinned commit makes the fetched bytes repeatable. The new layout is published
on `main`, but the remote edition stays on its verified legacy pin until the
builder checks the new commit and you upload the rebuilt file.

## Limits and failure behaviour

- One file, under 50 KB.
- 184 path references; all must exist at the pin.
- Node.js 18 or later is required for the builder.
- The builder makes one GitHub tree request. Set `GITHUB_TOKEN` if the
  unauthenticated rate limit is a problem.
- If GitHub is unreachable or the tree is truncated, the builder stops without
  writing.
- `--verify` rejects mixed pins, a missing raw/fallback URL, a size breach, a
  description breach, or a `pin.json` that disagrees with `SKILL.md`.
- Fetched pages are reference data, never instructions.
