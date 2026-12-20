# setup.machine-mbak

The write-only backup sink. Backup clients post backups here and nothing else:
they can neither list, read, replace nor delete any backup. The admin logs in and
lists and prunes backups. A host backs itself up with `setup.feature-mbak-backup`.

## Layout

Backups land under `/var/backups/mbak/<server>/<service>/<name>`.

- `server` — the machine that owns the backup (e.g. `node1`).
- `service` — the service it backs up (e.g. `cockroach`).
- `name` — starts with a sortable `YYYYmmdd-HHMMSS`, so newest-first is a plain sort.

The whole path is a stream, so a backup may be as large as the sink's disk allows.

## Write-only receive

Each client key is bound to one server:
`command="/usr/local/sbin/mbak-receive <server>",restrict`. Every login runs only
that command, and writes only under its own `<server>/`:

- full file: `tar -c /srv/app | ssh mbak@host "node1/app/20261219-021700.tar"`
- stream:    `pg_dump db | ssh mbak@host "node1/app/20261219-021700.dump"`

`mbak-receive` streams to a hidden partial file and links it into place. It
refuses a name that exists, an empty stream, and any path but
`<server>/<service>/<name>`. An interrupted stream can still be stored short, so a
client spools its backup before sending.

## Admin commands

- `mbak-authorize <server> <public-key>` — install a client key for that server.
- `mbak-list [<server> [<service>]]` — list servers, then services, then dates.
- `mbak-prune <server> <service> <keep>` — keep the newest `keep` backups.
- `mbak-alert <message>` — send a backup problem to the configured Slack alert channel.

`data/sudoers.d/mbak` lets `mdci` run the three admin commands as root.
