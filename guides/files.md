# Rotating JSON Lines files

Run the [standalone file example](../examples/files.blood.example) with the pinned compiler and prepared dependency. Pass a directory that the example may create or append to. [Preparation instructions](development.md)

```sh
sh tests/files/run.sh --example ./logs
```

The host binds `app-file` to `logs/app.jsonl` and `audit-file` to `logs/audit.jsonl`. The app route keeps amount and currency, and the audit route keeps the receipt ID. Running the command again appends new lines with original event timestamps. The example prints each destination's `written`, `failed`, and `retired` counts.

## Configure paths and retention

Use `hemogram.FileConfig` with a unique sink name and regular file path. Set `create_parents` to create missing parent directories. The default creation mode is `0600`, subject to host permissions and umask. Existing files retain their mode. Symlinks and hard-linked targets are rejected. Give each binding exclusive use of its active path and configured backup paths, including across processes.

Set `max_bytes` to rotate a nonempty file before a line would reach the threshold. `keep` controls the number of backups, with `.1` the newest. A zero threshold disables rotation. With zero backups, rotation discards the active file's previous contents. A line larger than a positive threshold can occupy an empty file alone and is rotated out on the next append.

## Recover from a failed write

`hemogram.FileStats.snapshot()` gives counters for the current binding, including the last failure category. `retired` counts complete records removed by backup replacement or in-place truncation. An output failure also increments the router's synchronous failed-write count. Other named destinations continue with their own delivery outcomes.

If an interrupted write leaves an incomplete final line, the adapter refuses further appends to that file. Stop the writer, keep the damaged file for review, move it away from the configured path, then restart to create a fresh active file. Review any existing numbered backups before reducing `keep`. A successful append confirms that the filesystem accepted the bytes. Applications that require durable records must provide their own durability guarantee.
