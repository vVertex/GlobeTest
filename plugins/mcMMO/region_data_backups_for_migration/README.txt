mcMMO region backup store
=========================
Location: plugins/mcMMO/region_data_backups_for_migration/

What is in this folder?
-----------------------
mcMMO tracks which blocks in each world were placed by players so that players
cannot gain XP by repeatedly placing and breaking the same block. This tracking
data is stored as .mcm binary files inside each world folder:

    [worldFolder]/mcmmo_regions/mcmmo_<regionX>_<regionZ>_.mcm

This folder (region_data_backups_for_migration/) is NOT where that data normally lives. It is a backup
store that mcMMO keeps so the tracking data survives if a server
software upgrade accidentally deletes the world folder layout it was stored in.

Each world has its own subfolder under this root:

    region_data_backups_for_migration/<worldName>/<timestamp>/

Why does this backup store exist?
---------------------------------
Paper 26.1+ (PaperMC PR #13736) runs a one-time migration when the server starts
that reorganises how dimension folders (nether, end, custom dimensions) are stored
on disk. This migration runs BEFORE any plugins load, so mcMMO cannot intervene.
It deletes the old per-world root folders for non-overworld dimensions, which
takes any mcmmo_regions/ subfolder stored there with it.

To protect against this, mcMMO saves a backup of the region data into this folder
on every clean shutdown, then restores it on the next startup if it detects that
Paper has moved the world to the new layout.

What does "world shape" mean?
-----------------------------
"Legacy shape" means the server is running Spigot or Paper before version 26.1.
In this layout, every world lives directly inside the server folder:

    [serverFolder]/world/               <- overworld
    [serverFolder]/world_nether/        <- nether
    [serverFolder]/world_the_end/       <- end

"New shape" means Paper 26.1 or later has reorganised the folders:

    [serverFolder]/world/               <- overworld (unchanged)
    [serverFolder]/world/dimensions/minecraft/the_nether/   <- nether (moved)
    [serverFolder]/world/dimensions/minecraft/the_end/      <- end (moved)

mcMMO checks which shape is active at runtime on every backup and restore, so the
check is always accurate even after a server software upgrade.

How backup works
----------------
On every clean shutdown, for each world still on the LEGACY shape, mcMMO:

1. Copies all .mcm files from [worldFolder]/mcmmo_regions/ into a staging folder
   named after the current UTC date and time + ".tmp", for example:
   region_data_backups_for_migration/<worldName>/2026-05-31_14-23-05Z.tmp/

2. Once every file is copied successfully, atomically renames the staging folder
   by removing the .tmp suffix:
   region_data_backups_for_migration/<worldName>/2026-05-31_14-23-05Z/

3. Writes a small BACKUP_COMPLETE file into the snapshot folder as a
   "completion stamp" — proof that the snapshot is whole and can be trusted.

4. Keeps only the 3 newest complete snapshots and deletes older ones.

Backups do NOT run for worlds already on the new Paper shape. Once Paper has
migrated a world, future server-jar updates have no reason to delete
mcmmo_regions/ again, so a backup snapshot is no longer needed.

How restore works
-----------------
On startup (and whenever a world loads at runtime), mcMMO checks each world that
is on the new Paper shape (Paper 26.1+). Two things can happen:

Scenario A — in-world mcmmo_regions/ is empty and a complete snapshot exists:

    mcMMO copies the files from the newest complete snapshot into
    [worldFolder]/mcmmo_regions/, then moves the old backup-store tree into
    region_data_backups_for_migration/archive/<worldName>/<timestamp>/ so an admin can re-use the same
    data for another merge pass if needed.

Scenario B — in-world mcmmo_regions/ already has .mcm files:

    The Paper migration already completed successfully (either mcMMO already did
    the restore on a previous startup, or Paper preserved the folder). mcMMO
    moves the backup-store tree into the archive folder immediately if it still
    contains real snapshots; otherwise it deletes the empty per-world folder.

In both scenarios the active per-world backup folder is cleared out. Any restored
snapshots that are worth keeping are preserved under the archive folder.

Legacy-root leftover files from Paper migration
-----------------------------------------------
Paper migration can leave .mcm files behind at:

    [container]/<worldName>/mcmmo_regions/

mcMMO reconciles these leftovers on restore. If a snapshot restore was used, mcMMO
deletes the leftover files. If no snapshot restore was used, mcMMO merges leftover
files into the active in-world data and then deletes the leftover source files.
Unlike snapshot data, these leftovers are never archived.

How to retry a merge
--------------------
If mcMMO already archived a backup but you want it to try the same merge again,
stop the server and move the archived world folder back here:

    region_data_backups_for_migration/<worldName>/<timestamp>/

Then delete the archive folder for that world so only the active copy is left.
The archive folder by itself is ignored; mcMMO only acts on the active copy.
On the next startup, mcMMO will see the backup data again and repeat the merge.

Merging is safe because mcMMO never guesses about player-placed blocks. If the
world and the backup both know about the same chunk, mcMMO combines the two so
any block either copy recorded is kept.

If an admin deletes a world to start fresh
------------------------------------------
mcMMO will NOT back up an empty world — if the world has no .mcm files, backup
is skipped for that world. Old snapshots for the deleted world remain here until
three new SUCCESSFUL backups for that same world push them out under the
3-snapshot retention limit. If the world is permanently gone, the snapshots stay
here until you delete them manually.

DANGER — legacy-shape server + world deletion + Paper 26.1+ upgrade:

    If your server is on the LEGACY SHAPE when you delete a world, and you later
    upgrade to Paper 26.1+, mcMMO will see the empty new-shape in-world folder
    and the old snapshot here, and will RESTORE THE PRE-DELETION DATA into the
    fresh world. To prevent this:

        1. While the server is stopped, delete the backup-store folder for that
           world: region_data_backups_for_migration/<worldName>/
        2. Do this BEFORE starting the server with Paper 26.1+ for the first time.

If your server is ALREADY on the new Paper shape (Paper 26.1+) when you delete
a world, this danger does not apply — mcMMO removes the backup store for each
world as soon as it confirms block-tracker data is present in the new-shape
location, so there is nothing left here to accidentally restore.

Understanding snapshot folder names
------------------------------------
Each snapshot is a folder named by the UTC date and time when it was written,
for example: 2026-05-31_14-23-05Z/

The Z at the end stands for UTC (Coordinated Universal Time). The format sorts
lexically (alphabetically) so the newest snapshot is always the last one when
the folder list is sorted A→Z.

The BACKUP_COMPLETE file inside a snapshot folder is a plain text file that
records the world name, file count, and timestamp. mcMMO only reads a snapshot
if this file is present. A snapshot without this file was interrupted (by a
crash, power loss, etc.) and is automatically cleaned up on the next startup or
shutdown.

Edge cases
----------
1. Brand-new world on Paper 26.1+ with no prior data: no snapshot exists here,
   in-world is empty, nothing to restore. mcMMO just starts writing fresh data
   inside the world folder as players place blocks.

2. mcMMO 2.2.053-SNAPSHOT layout (flat .mcm files directly under
   region_data_backups_for_migration/<worldName>/ with a migration_complete_marker_file): on first
   startup after upgrading from that snapshot, mcMMO copies those files back into
   [worldFolder]/mcmmo_regions/ (union-merging on any overlap), then deletes the
   marker and those flat files. Any timestamped snapshot subfolders are left alone.

3. Crash or power loss mid-backup: the *.tmp staging folder or a snapshot folder
   without a BACKUP_COMPLETE file is cleaned up on the next startup. Previously
   completed snapshots are unaffected.

4. Operator force-deletes in-world mcmmo_regions/ on a legacy-shape server:
   mcMMO will NOT auto-restore from this backup store on the legacy shape —
   restore is gated on the new Paper layout. To force a restore on the legacy
   shape, copy the .mcm files from the newest BACKUP_COMPLETE snapshot folder
   into [container]/[worldName]/mcmmo_regions/ manually while the server is
   stopped.

5. World blacklisted in World_Blacklist.yml: mcMMO does not back up or restore
   blacklisted worlds.

What is safe to delete?
-----------------------
- Deleting a whole <timestamp>Z/ snapshot folder just reduces how far back mcMMO
  can restore from. The oldest snapshots are deleted automatically anyway.
- Deleting individual .mcm files from a snapshot will cause data loss for that
  512×512-block region when the snapshot is restored.
- The BACKUP_COMPLETE file content does not matter; mcMMO only checks that the
  file exists.
- You can freely add operator notes, README files, or any other files to this
  folder — mcMMO ignores files it does not recognise.
