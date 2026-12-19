# setup.machine-mbak

The write-only backup sink. Backup clients post backups here and nothing else:
they can neither list, read nor delete any backup. The admin logs in and lists
and prunes backups.

## Layout

Backups land under `/var/backups/mbak/<server>/<service>/<timestamp>`.

- `server` — the machine that owns the backup (e.g. `node1`).
- `service` — the service it backs up (e.g. `cockroach`).
- `timestamp` — a sortable `YYYYmmdd-HHMMSS`, so newest-first is a plain sort.

The whole path is a stream, so a backup may be as large as the sink's disk allows.

## Write-only receive

The `mbak` account's `authorized_keys` forces `command="/usr/local/sbin/mbak-receive"`
plus `no-pty,no-port-forwarding,no-X11-forwarding`, so every ssh login runs only
that command. A backup client streams into its slot:

- full file: `tar -c /srv/app | ssh mbak@host "server1/app/20261219-0217.tar"`
- stream:    `pg_dump db | ssh mbak@host "server1/app/20261219-0217.dump"`

`mbak-receive` writes the stream to `/var/backups/mbak/<slot>` with `cat >`, so it
streams straight to disk and refuses path traversal. A client can only post into
its own slot.

## Client command

`mbak-post <server> <service>` (run on the backed-up server) streams stdin into a
timestamped slot: `tar -c /srv/app | mbak-post server1 app`.

## Admin commands

- `mbak-authorize <public-key>` — install a client key with the forced command.
- `mbak-list [<server> [<service>]]` — list servers, then services, then dates.
- `mbak-prune <server> <service> <keep>` — keep the newest `keep` backups.

`data/sudoers.d/mbak` lets `mdci` run the three admin commands as root.
