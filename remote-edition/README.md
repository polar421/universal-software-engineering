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
it is `legacy`, the technology-first layout is not on the published commit, so
the remote edition uses only paths that exist at the pin. It does not point at
a 404 path.

## Switch after you publish the reorganized corpus

Switch **only after** the reorganized commit is on GitHub `main` and you know
its full 40-character SHA. Do not switch before the push.

1. Commit and push the reorganized repository.

   ```bash
   git add -A
   git commit -m "docs: reorganize the corpus by technology"
   git push origin main
   PIN=$(git rev-parse HEAD)
   ```

2. Rebuild the remote edition and its status file.

   ```bash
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

3. Upload the rebuilt `remote-edition/SKILL.md`.

4. Check both fetch routes. Both must return `200`.

   ```bash
   curl -fsS -o /dev/null -w '%{http_code}\n' \
     "https://raw.githubusercontent.com/polar421/universal-software-engineering/$PIN/references/languages/rust/README.md"
   curl -fsS -o /dev/null -w '%{http_code}\n' \
     "https://github.com/polar421/universal-software-engineering/raw/$PIN/references/languages/rust/README.md"
   ```

5. Commit the rebuilt skill and status as a follow-up:

   ```bash
   git add remote-edition/SKILL.md remote-edition/pin.json
   git commit -m "docs: pin the remote edition to the reorganized corpus"
   ```

## Before publishing: dry run

Use the local tree to test the new-layout build without touching the uploaded
file. `--local` requires an output path outside `remote-edition/SKILL.md`.

```bash
node remote-edition/rebuild.mjs \
  --pin 53ac4c35498d240ecfe281a9cbe1d19b8919f95c \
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

## Why the remote edition does not use `main`

A new path on `main` returns 404 until the reorganization is pushed. A pinned
commit makes the fetched bytes repeatable. The remote edition changes only after
the new commit exists and the builder has checked it.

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
