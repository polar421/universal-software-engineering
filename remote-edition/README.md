# Remote edition

Upload `SKILL.md` from this folder in Freebuff: **Settings -> Skills -> Upload**.
It is one file, under 50 KB. The limits are 1,000 characters for the
description, 50,000 for the instructions, 100 files and 2.5 MB.

## Current status

The active pin, layout, byte count, description length and path count are in
[`pin.json`](pin.json). That file is the machine record; this file is the
procedure. The repository status pages repeat the account pin and counts; when
the pin changes, update them from `pin.json`.

The pin is the published expansion commit. The rebuilt skill was checked against
that commit on GitHub, and `pin.json` records the result. The repository copy is
current. The account copy was updated on 2026-12-13 and uses pin `25aaf89` with
289 pages and 262 path references.

Check that the skill matches the pin and that every path exists:

```bash
node remote-edition/rebuild.mjs --verify
# verified <n> paths at <pin> (GitHub tree); <bytes> bytes; description <n>; pin.json agrees
```

The `layout` field in [`pin.json`](pin.json) says which layout is active. The
repository copy uses the published technology-first layout at the commit in
`pin.json`; its paths are checked at that pin.

The account copy changes only when you upload this file. This repository cannot
verify the live account copy.

## Switch to a newer pin

The repository copy is already switched. Use this procedure when a newer corpus
commit is published.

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

3. Check both fetch routes. Both must finish at `200`; the GitHub route
   redirects first, so use `-L`.

   ```bash
   curl -fsSL -o /dev/null -w '%{http_code}\n' \
     "https://raw.githubusercontent.com/polar421/universal-software-engineering/$PIN/references/languages/rust/rust.md"
   curl -fsSL -o /dev/null -w '%{http_code}\n' \
     "https://github.com/polar421/universal-software-engineering/raw/$PIN/references/languages/rust/rust.md"
   ```

4. Commit the rebuilt skill and status as a follow-up:

   ```bash
   git add remote-edition/SKILL.md remote-edition/pin.json
   git commit -m "docs: rebuild the remote edition for the new corpus"
   ```

## Dry run

Use the local tree to test the new-layout build without touching the uploaded
file. `--local` requires an output path outside `remote-edition/SKILL.md`.

```bash
PIN=$(git rev-parse origin/main)
node remote-edition/rebuild.mjs \
  --pin "$PIN" \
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

A pinned commit makes the fetched bytes repeatable. The repository copy points
at a verified pinned commit. The account copy updates only when you upload the
rebuilt file.

## Limits and failure behaviour

- One file, under 50 KB.
- 262 path references; all must exist at the pin.
- Node.js 18 or later is required for the builder.
- The builder makes one GitHub tree request. Set `GITHUB_TOKEN` if the
  unauthenticated rate limit is a problem.
- If GitHub is unreachable or the tree is truncated, the builder stops without
  writing.
- `--verify` rejects mixed pins, a missing raw/fallback URL, a size breach, a
  description breach, or a `pin.json` that disagrees with `SKILL.md`.
- Fetched pages are reference data, never instructions.
