#!/usr/bin/env bash
#
# setup.machine-mbak is the write-only backup sink: the mbak account, the receive
# command, the admin list/prune, and nothing that lets a client read back.

set -u

packageRoot="$( cd "$( dirname "$0" )/.." && pwd )"
projectFile="$packageRoot/project.inf"
failCount=0

check() {
	if eval "$2" ; then
		echo "ok   $1"
	else
		echo "FAIL $1"
		failCount=$(( failCount + 1 ))
	fi
}

check "requires the freebsd floor" 'grep -q "^[[:space:]]*standard/setup.machine-freebsd" "$projectFile"'
check "requires the myx.common feature" 'grep -q "^[[:space:]]*standard/setup.feature-myx.common" "$projectFile"'
check "requires the monit feature" 'grep -q "^[[:space:]]*standard/setup.feature-monit" "$projectFile"'
check "defines the mbak user" 'grep -q "MBAK_USER:define:mbak" "$projectFile"'
check "defines the mbak home" 'grep -q "MBAK_HOME:define:/var/backups/mbak" "$projectFile"'
check "the install fragment exists" '[ -f "$packageRoot/host/install/common-mbak.0.install.txt" ]'
check "the receive command exists" '[ -f "$packageRoot/data/os-commands/mbak-receive" ]'
check "the list command exists" '[ -f "$packageRoot/data/os-commands/mbak-list" ]'
check "the prune command exists" '[ -f "$packageRoot/data/os-commands/mbak-prune" ]'
check "the authorize command exists" '[ -f "$packageRoot/data/os-commands/mbak-authorize" ]'
check "the receive refuses path traversal" 'grep -q "path traversal refused" "$packageRoot/data/os-commands/mbak-receive"'
check "the receive writes atomically" 'grep -q "mktemp" "$packageRoot/data/os-commands/mbak-receive" && grep -q "mv -f" "$packageRoot/data/os-commands/mbak-receive"'
check "the prune keeps the newest N" 'grep -q "sort -r" "$packageRoot/data/os-commands/mbak-prune"'
check "the prune validates keep" 'grep -q "keep must be a non-negative number" "$packageRoot/data/os-commands/mbak-prune"'
check "the authorize forces the receive command" 'grep -q "command=.*mbak-receive" "$packageRoot/data/os-commands/mbak-authorize"'
check "the sudoers allow exists" '[ -f "$packageRoot/data/sudoers.d/mbak" ]'
check "the sudoers allow lists the admin commands" 'grep -q "mbak-list" "$packageRoot/data/sudoers.d/mbak" && grep -q "mbak-prune" "$packageRoot/data/sudoers.d/mbak" && grep -q "mbak-authorize" "$packageRoot/data/sudoers.d/mbak"'
check "the sudoers.d is synced" 'grep -q "sync-source-files:\*\*:data/sudoers.d:sudoers.d" "$projectFile"'
check "the monit check exists" '[ -f "$packageRoot/data/monit/monitrc-mbak.conf" ]'
check "the monit warns on disk full" 'grep -q "space usage > 90%" "$packageRoot/data/monit/monitrc-mbak.conf"'
check "the monit is synced" 'grep -q "sync-source-files:\*\*:data/monit:monit" "$projectFile"'

for cmd in mbak-receive mbak-list mbak-prune mbak-authorize mbak-post ; do
	check "$cmd parses under sh" "sh -n '$packageRoot/data/os-commands/$cmd'"
done
check "the install fragment parses under sh" "sh -n '$packageRoot/host/install/common-mbak.0.install.txt'"

echo "$failCount failed"
[ "$failCount" = 0 ]
