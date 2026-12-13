# Remote edition

Upload `SKILL.md` from this folder in Freebuff: **Settings -> Skills -> Upload**.
It is one file, about 36 KB. The limits are 1,000 characters for the
description, 50,000 for the instructions, 100 files and 2.5 MB.

This is a filtered copy of the source `SKILL.md`: it keeps the operating rules,
work loop, routing tables, cross-cutting rules and the verification and
reporting contracts. Corpus history and maintenance scripts are removed.
Reference pages are fetched from the pinned commit in its text.

If the full corpus is installed locally, the skill reads the local files
instead. Otherwise it needs network access to `raw.githubusercontent.com`, with
`github.com/.../raw/...` as the fallback. If both fail, it stops and reports the
URL.

To update: rebuild this file from the source `SKILL.md`. Keep the pinned commit
unless the reference pages change. Check every route path at that commit, then
upload the file again.
