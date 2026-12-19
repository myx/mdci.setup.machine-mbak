# MAGIC.md — setup.machine-mbak

## Missing, to be implemented

MBAK comes as a pair, as MLOG does: `setup.machine-mbak` receives, and `setup.feature-mbak-backup` is what a host takes to back itself up.

- **A repository for the feature.** `setup.feature-mbak-backup` has none yet.
- **One client command.** `mbak-post` stands here and in the feature. The feature's copy is the home, and this one goes.
- **A live run.** The pair has run only in local tests, never on an installed host.
- **A client can flood its own slot.** It cannot replace a backup, but it can post junk until a `mbak-prune` keep count holds only junk, or the disk fills. There is no quota, and pruning is by hand.
- **A key is bound once.** Authorising it again for another server adds a line that sshd never reaches. There is no revoke command: the line is removed from `authorized_keys` by hand.
- **`MBAK_USER` and `MBAK_HOME` are fixed.** The install reads them, the runtime commands use the defaults.
