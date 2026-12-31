# A backup is one file, and restoring it grants nothing

Date: 2026-12-24
Status: Proposed (owner to confirm by merging)

## Context

The library, reading history and settings live only on the device. Without sync, a lost phone or a reinstall loses all of it.

## Decision

1. **One JSON file, saved and opened through the system file sheets.** The reader chooses where it goes. It is not encrypted, and the page says so.
2. **An allow list decides what is in it.** Library, collections, Works, history, read marks, update state, local matches, reading and cover choices, reading settings, Source languages.
3. **It never holds or grants anything the reader gave on a device.** No sign-in, password, server, analytics answer, declared age, adult switch, installed Source, script or signing key.
   The same list filters a file being read, so a crafted one cannot add them.
4. **Repositories come back as removed records.** Only id, address and name. Adding the address again goes through the normal trust and install notices, and then reconnects the old identity.
5. **Imported comics come back by importing them again.** Their id is a hash of their contents.
6. **Restoring replaces, at the next launch.** Stores read their files once and save from memory, so files cannot be swapped under a running app. The previous library is kept and can be put back.

## Consequences

- Reading done between choosing a backup and reopening the app is replaced, and stays only in the undo copy.
- Titles from the reader's own server reconnect when the reader adds that server again (ADR-0029 Amendment 3). The file holds a fingerprint of each server's address and its id, never the address, name or sign-in. Someone who has the file could still check a guessed address against it.
- Merging two libraries is not offered. That is a sync problem.

## Amendment 1 (2026-12-27): read marks are a file

Read marks moved from the app's settings to `read-marks.json`, because iOS refuses to store more than about 4 MB of settings and one large
import can pass that ([ADR-0036](0036-a-tracker-import-stores-nothing-until-a-source-has-the-title.md)). A backup now holds that file. Backups made
before the move still restore: their marks move to the file at the next launch. The receipt for undoing an import is never in a backup, and
restoring one deletes it.

## Amendment 2 (2026-12-31): a restore happens completely or not at all

A failed write used to stop a restore part-way, and Etoki opened on a mix of both libraries without saying so. The new files are now all written
beside the library first, so a full disk fails before anything changes. After that they are only moved into place, and a move that fails is undone.

A restore that fails this way is dropped rather than tried again at the next launch, because trying again would replace what was read in between.
The reader is told at launch and can start it again. Only a restore cut off half-way, by the app ending or by a failed undo, is still finished at the next launch.
