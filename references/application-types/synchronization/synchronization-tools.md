---
title: "Synchronization tools: file sync, backup, merge and recovery"
topic: "application-types/synchronization/synchronization-tools"
scope: "How to design file synchronization, backup and restore products with explicit change detection, chunking, conflict policy, encryption and resumable transfer"
status: researched
last_verified: 2026-12-13
confidence: high
sources:
  - https://docs.syncthing.net/
  - https://restic.readthedocs.io/en/stable/
  - https://www.rfc-editor.org/rfc/rfc4918
  - https://sqlite.org/wal.html
  - https://automerge.org/docs/
related:
  - references/engineering/databases/databases.md
  - references/engineering/architecture/advanced-architecture.md
  - references/application-types/desktop/advanced-desktop.md
  - references/engineering/cryptography/cryptography-engineering.md
---

# Synchronization tools

A synchronization product decides which copy of the data is authoritative when
two devices, a server and a backup disagree. That decision is not a file-copy
loop. It needs stable identity, change detection, a transfer protocol that can
resume, a conflict policy that does not silently destroy work, and a restore path
that was tested against real data.

This page owns the sync and backup product model. Database transactions,
indexes and migrations are in `references/engineering/databases/databases.md`;
desktop background work and shutdown are in
`references/application-types/desktop/advanced-desktop.md`.

## Contents

- [When to use this page](#when-to-use-this-page)
- [The model](#the-model)
- [Working knowledge](#working-knowledge)
- [Testing and debugging](#testing-and-debugging)
- [Security](#security)
- [Performance](#performance)
- [Failure modes](#failure-modes)
- [Verification](#verification)
- [Sources](#sources)
- [Related](#related)

## When to use this page

- Designing file sync, a backup client, a note sync engine or a device-to-cloud
  replication product.
- Adding offline edits, conflict handling or resumable uploads.
- Replacing "copy the folder every hour" with a verified backup and restore
  process.
- Investigating duplicate files, lost edits, growing repositories or sync loops.
- Deciding between file-level sync, block-level sync, database replication and a
  CRDT document.
- Reviewing encryption, key recovery and untrusted-device behaviour.

Read the architecture pages for boundaries and the database pages for
transaction and schema mechanics. Read this page for the sync contract.

## The model

Synchronization is a replication problem with three separate concerns:

```text
local state                transfer                  remote state
-----------                --------                  ------------
files / records  --->  change detection  --->  manifest + chunks
     ^                       |                         |
     |                       v                         v
  apply/merge  <----  conflict policy  <----  snapshot / version
     |
     +----> local index, tombstones, journal, retry queue
```

### Sync, backup and replication are not the same

| System | Goal | Conflict model | Restore path |
| --- | --- | --- | --- |
| File sync | Keep working copies similar | Merge, version or last-writer wins | Open an older version |
| Backup | Recover a point in time | No live merge; snapshots are immutable | Restore to a new location |
| Database replication | Keep a replica current | Leader/consensus or conflict-free writes | Promote replica or PITR |
| CRDT document | Concurrent edits converge | Automatic merge by data type | Replay/export history |
| WebDAV share | Remote file access | Locks and HTTP preconditions | Server-side versioning, if provided |

A backup is not a sync target. If a user deletes a file, a sync product may
propagate the deletion; a backup product must retain the previous snapshot until
retention expires. Mixing the two semantics is how "backup" products delete the
only copy.

### Identity, manifests and changes

Every synchronized item needs a stable identity that survives rename and move.
Path alone is not identity: a rename looks like a delete plus a create, and two
devices can assign the same path to different content.

A manifest records:

- item id, type, size, content hash and permissions;
- parent/collection id and display name;
- version vector, generation or server sequence;
- chunk list for large files;
- deletion tombstone and retention time;
- encryption metadata and key version.

Change detection by modification time and size is fast but insufficient. A file
can change without a size change, and timestamps can be coarse or wrong after a
copy. Use content hashing for correctness, with metadata as a fast path. Do not
rehash the entire tree on every scan if the platform provides a reliable change
journal, but verify the fast path against a full scan periodically.

### Chunking and resumable transfer

Split large files into content-defined chunks rather than fixed blocks when
insertions and deletions are common. Content-defined chunking keeps most chunk
boundaries stable after an edit, so only the changed chunks transfer. Fixed-size
chunks are simpler and acceptable for append-only files or small objects.

```text
file -> chunker -> [hash, offset, length] -> manifest
                    |            |
                    v            v
              dedup index    transfer queue -> receiver
```

The receiver acknowledges durable chunks, not bytes in memory. A resume token
must identify the file version, chunk list and next missing chunk. If the source
changes during transfer, finish the old version or restart with a new manifest;
do not splice chunks from two versions into one file.

### Conflict policy

Choose one policy per data type, document it and test it:

| Policy | Behaviour | Use when | Risk |
| --- | --- | --- | --- |
| Last writer wins | Newest version replaces older | Low-value ephemeral data | Silent loss of concurrent work |
| Keep both | Rename the loser as a conflict copy | User files and documents | Duplicate clutter |
| Version history | Preserve every version; user restores | Collaboration and backups | Storage and UI complexity |
| Three-way merge | Merge against a common ancestor | Text/code with a merge tool | Merge conflicts and encoding issues |
| CRDT merge | Data type defines convergence | Collaborative structured documents | Metadata, size and schema constraints |
| Manual resolution | Show both versions and let a person choose | Regulated or high-value data | Requires user attention |

Automerge is a CRDT library: concurrent changes merge automatically, and every
change produces a new state. That is appropriate for structured collaborative
documents, not for arbitrary binary files or filesystem permissions.

### Clocks, versions and tombstones

Do not use device wall-clock time as the only ordering authority. Clocks drift,
users change time zones and a restored device can move backwards. Use a server
sequence, a logical version vector, or a per-item generation number. Keep a
tombstone when an item is deleted so a stale device cannot resurrect it; expire
the tombstone only after every active device has acknowledged the deletion or a
documented retention window has passed.

### Local database durability

If the sync index lives in SQLite, WAL mode lets readers continue while a writer
updates the database. Checkpointing moves WAL pages back into the main database.
A checkpoint stops at the oldest active reader, so many overlapping readers can
prevent checkpoint completion and the WAL grows without bound. Run explicit
checkpoints during reader gaps and monitor WAL size.

The same principle applies to any local store: the index is a cache, but the
sync cursor and pending operations are durable state. Rebuild derived indexes;
never rebuild the only copy of a pending upload queue.

### Backup repositories

A backup repository needs immutable snapshots, deduplication, encryption and a
restore test. Restic stores snapshots in a repository, deduplicates content and
encrypts repository data. The application must still define retention, key
escrow, repository integrity checks and a restore drill.

```text
snapshot -> file tree -> content chunks -> encrypted packs
                              |
                       dedup index + repository keys
```

Do not call a directory of copied files a backup until restore has been tested on
a machine that does not have the source.

### WebDAV and locking

WebDAV adds methods and properties for authoring, collections and write locks to
HTTP. A lock prevents conflicting writes to a resource only while the lock is
valid and honoured; it is not a general sync protocol and does not merge
offline edits. If you use WebDAV as a transport, still design versioning,
conflict copies and resume at the application layer.

## Working knowledge

### Manifest example

The following manifest is illustrative and was not executed.

```json
{
  "item_id": "01J8Q7K4...",
  "parent_id": "01J8Q7K0...",
  "name": "report.bin",
  "kind": "file",
  "size": 10485760,
  "content_hash": "sha256:...",
  "version": 42,
  "chunks": [
    { "hash": "sha256:...", "offset": 0, "length": 262144 },
    { "hash": "sha256:...", "offset": 262144, "length": 131072 }
  ],
  "deleted": false,
  "key_version": 3
}
```

The receiver validates the parent, version and chunk hashes before committing a
new manifest. A file is not visible under its new name until the manifest
transaction commits.

### Sync loop

```text
1. scan local root; compare metadata fast path; hash changed candidates
2. send local manifest changes with base version
3. server accepts, rejects with conflict, or returns missing chunks
4. upload chunks with content hashes; receiver writes temp + fsync
5. commit manifest; update durable cursor
6. fetch remote changes after cursor; apply in a local transaction
7. record tombstones and conflict copies; notify the UI
```

Every step must be restartable. Store the pending operation and its idempotency
key before the network call. On restart, reconcile "sent but not acknowledged"
before starting a new scan.

### File watching

Filesystem watchers are hints, not guarantees. Events can be dropped when a
queue overflows, coalesced, or emitted after a rename. Use the watcher to trigger
a scan, not as the only source of truth. On macOS and Windows, case-insensitive
paths and Unicode normalisation can make two names refer to one file; normalise
and compare with the platform rules.

### Restore and retention

A backup product needs three restore tests:

1. Restore one file to its original path.
2. Restore a full snapshot to a clean machine.
3. Restore after the repository has been pruned and the key has been rotated.

Retention must be explicit: hourly, daily, weekly and monthly buckets; legal
hold; deletion of personal data; and repository garbage collection. A snapshot
that cannot be restored after pruning is not retention.

## Testing and debugging

Use a deterministic fake filesystem or a temporary directory plus a controllable
clock. Tests must not depend on the developer's home directory or network.

| Test | What it proves |
| --- | --- |
| Create, rename and move a file | Identity survives path changes |
| Edit two devices offline | Conflict policy is deterministic |
| Kill transfer after each chunk | Resume does not corrupt the file |
| Change source during transfer | Old and new versions do not mix |
| Delete on one device, reconnect stale device | Tombstone prevents resurrection |
| Restore a snapshot to an empty root | Backup is actually restorable |
| Fill the disk during commit | Temp files and journals recover safely |
| Duplicate scan concurrently | One sync loop, no duplicate uploads |

Debug with item ids, versions, manifest hashes and operation ids. For a missing
file, determine whether it was never scanned, rejected by conflict policy,
deleted by a tombstone, or hidden by a failed local transaction. Never "fix" a
sync bug by deleting the local index unless you have proved the remote copy is
complete.

## Security

- **Encrypt before upload** if the server is untrusted. Define whether filenames,
  sizes and directory structure are metadata leaks. Restic encrypts repository
  data; the application still owns key recovery and access policy.
- **Key management.** Use a KDF with a salt and a memory-hard cost, store keys in
  the OS keyring or a hardware-backed store, and design key rotation. Losing the
  only key loses the backup.
- **Path traversal.** Reject manifest names containing `..`, absolute paths,
  NUL bytes or platform-reserved names. Resolve the final path under the sync
  root and check it again after symlink resolution.
- **Symlinks and special files.** Decide whether to follow, store or reject
  symlinks, devices and sockets. Following symlinks can exfiltrate files outside
  the selected tree.
- **Permissions and ownership.** A restore on a different OS cannot preserve
  every mode or ACL. Record what is preserved and fail clearly on unsupported
  attributes.
- **Untrusted devices.** A device that can upload a manifest can attempt to
  overwrite another device's files. Authenticate devices, authorize per root,
  validate versions and keep an audit trail.
- **Replay and downgrade.** Sign or MAC manifests and bind them to the account,
  device and version. Reject an older manifest that would roll back a newer one
  unless the user explicitly restores a snapshot.
- **Server-side scanning.** If the service scans content for abuse or malware,
  state what is inspected, where keys are available and how long data is kept.

## Performance

- Separate scan, hash, transfer and apply phases; each has a different bottleneck.
- Use metadata as a fast path but schedule periodic full verification.
- Content-defined chunking reduces transfer after insertions; fixed chunks are
  cheaper for append-only logs.
- Compress before encryption, not after; encrypted data is incompressible.
- Limit concurrent file reads and writes to avoid disk thrashing on HDDs and
  battery drain on laptops.
- Batch small files into packs, but keep per-file manifests for restore.
- Stream large files; never load a multi-gigabyte file into memory to hash it.
- Bound the pending queue and apply backpressure. An unbounded queue turns a
  network outage into memory exhaustion.
- Measure scan time, bytes uploaded per edit, resume success, conflict rate,
  restore time and repository growth. A sync that is fast on 100 files may fail
  on a million.

## Failure modes

| Symptom | Likely cause | Correction |
| --- | --- | --- |
| Duplicate files after every edit | Conflict policy renames one side each time | Use version vectors and a stable base |
| Deleted file returns | Stale device never saw the tombstone | Retain tombstones until all devices acknowledge |
| Sync loops forever | Local apply generates a new change event | Mark applied remote changes as remote; suppress echo |
| Large file restarts from zero | Resume token not tied to a manifest | Persist chunk list and next missing chunk |
| File is visible but truncated | Manifest committed before chunks were durable | Commit after fsync and hash verification |
| Repository grows without bound | No prune or retention policy | Define buckets, run prune, verify restore |
| Restore fails after key rotation | Old snapshots need old key | Keep key history and test rotation |
| Same path has different case on macOS | Case-insensitive filesystem collision | Normalise names and detect collisions |
| Sync client uses all CPU | Full rehash on every watcher event | Debounce, use metadata fast path, periodic verification |
| Backup passes but restore fails | Restore never tested | Restore to a clean machine every retention cycle |

## Verification

This page is a design guide, not an execution report. Verify a real
implementation with a temporary root and a second machine or container:

1. Create a tree with nested directories, Unicode names, symlinks and large
   files. Sync it, remove the local copy, restore it, and compare hashes.
2. Edit the same file on two clients while offline. Confirm the documented
   conflict policy produced the expected versions.
3. Kill the process during chunk upload and during manifest commit. Restart and
   verify no truncated file is visible.
4. Delete a file, reconnect an old client, and confirm the tombstone prevents
   resurrection.
5. Run a full backup, prune according to policy, restore an old snapshot, and
   verify the restored tree.
6. Inspect the repository and logs for plaintext names, keys and tokens when
   encryption is claimed.

A sync that completes on one machine is not a backup, and a backup that has
never been restored is only a copy.

## Sources

- Syncthing documentation: <https://docs.syncthing.net/>
- Restic documentation: <https://restic.readthedocs.io/en/stable/>
- RFC 4918, HTTP Extensions for Web Distributed Authoring and Versioning:
  <https://www.rfc-editor.org/rfc/rfc4918>
- SQLite, Write-Ahead Logging: <https://sqlite.org/wal.html>
- Automerge documentation: <https://automerge.org/docs/>

## Related

- `references/engineering/databases/databases.md` for transactions, indexes and
  migrations in the local index.
- `references/engineering/architecture/advanced-architecture.md` for offline-first
  architecture and consistency boundaries.
- `references/application-types/desktop/advanced-desktop.md` for background work,
  shutdown and local settings.
- `references/engineering/cryptography/cryptography-engineering.md` for key
  management and encryption boundaries.
