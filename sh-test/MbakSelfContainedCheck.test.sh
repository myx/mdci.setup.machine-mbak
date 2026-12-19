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
check "the prune validates keep" 'grep -q "keep must be a plain number" "$packageRoot/data/os-commands/mbak-prune"'
check "the authorize forces the receive command" 'grep -q "command=.*mbak-receive" "$packageRoot/data/os-commands/mbak-authorize"'
check "the sudoers allow exists" '[ -f "$packageRoot/data/sudoers.d/mbak" ]'
check "the sudoers allow lists the admin commands" 'grep -q "mbak-list" "$packageRoot/data/sudoers.d/mbak" && grep -q "mbak-prune" "$packageRoot/data/sudoers.d/mbak" && grep -q "mbak-authorize" "$packageRoot/data/sudoers.d/mbak"'
check "the sudoers.d is synced" 'grep -q "sync-source-files:\*\*:data/sudoers.d:sudoers.d" "$projectFile"'
check "the monit check exists" '[ -f "$packageRoot/data/monit/monitrc-mbak.conf" ]'
check "the monit warns on disk full" 'grep -q "space usage > 90%" "$packageRoot/data/monit/monitrc-mbak.conf"'
check "the monit is synced" 'grep -q "sync-source-files:\*\*:data/monit:monit" "$projectFile"'

for cmd in mbak-receive mbak-list mbak-prune mbak-authorize ; do
	check "$cmd parses under sh" "sh -n '$packageRoot/data/os-commands/$cmd'"
done
check "the install fragment parses under sh" "sh -n '$packageRoot/host/install/common-mbak.0.install.txt'"

## Behaviour: the commands run for real against a sink folder of their own.
workDir="$( mktemp -d "$packageRoot/.test.XXXXXX" )" || exit 1
trap 'rm -rf -- "$workDir"' EXIT
commandsDir="$packageRoot/data/os-commands"
export MBAK_HOME="$workDir/sink"
mkdir -p "$MBAK_HOME" "$workDir/bin"

## receive <bound-server> <slot> <content>
receive() {
	printf '%s' "$3" | SSH_ORIGINAL_COMMAND="$2" sh "$commandsDir/mbak-receive" $1 > /dev/null 2>&1
}

check "receive stores into its own server" 'receive node1 node1/app/20260101-a.tar first && [ "$( cat "$MBAK_HOME/node1/app/20260101-a.tar" )" = first ]'
check "receive never overwrites a backup" '! receive node1 node1/app/20260101-a.tar second && [ "$( cat "$MBAK_HOME/node1/app/20260101-a.tar" )" = first ]'
check "receive refuses another server" '! receive node1 node2/app/x.tar data && [ ! -e "$MBAK_HOME/node2" ]'
check "receive refuses a key bound to no server" '! receive "" node1/app/y.tar data'
for badSlot in 'node1/../node2/x' '/etc/x' 'node1/app' 'node1/app/b/c' 'node1/.hidden/x' 'node1/app/a b' ; do
	check "receive refuses the slot $badSlot" "! receive node1 '$badSlot' data"
done
check "receive refuses an empty stream" '! receive node1 node1/app/20260102-e.tar "" && [ ! -e "$MBAK_HOME/node1/app/20260102-e.tar" ]'
check "a backup is not readable by others" '[ -z "$( find "$MBAK_HOME/node1/app/20260101-a.tar" -perm -004 )" ]'
check "receive leaves no partial file" '[ -z "$( find "$MBAK_HOME" -name ".incoming.*" )" ]'

check "receive stores a stream of the announced size" 'receive node1 "node1/app/20260102-s.tar size=5" abcde && [ -e "$MBAK_HOME/node1/app/20260102-s.tar" ]'
check "receive refuses a short stream" '! receive node1 "node1/app/20260102-t.tar size=9" abcde && [ ! -e "$MBAK_HOME/node1/app/20260102-t.tar" ]'
rm -f -- "$MBAK_HOME/node1/app/20260102-s.tar"

receive node1 node1/app/20260103-b.tar third
## arrival time decides what is kept, not the name a client chose
: > "$MBAK_HOME/node1/app/zzz-junk"
touch -t 200001010000 "$MBAK_HOME/node1/app/zzz-junk"
touch -t 202601010000 "$MBAK_HOME/node1/app/20260101-a.tar"
: > "$MBAK_HOME/node1/app/.incoming.zzz"
check "prune refuses a count with a leading zero" '! sh "$commandsDir/mbak-prune" node1 app 010 > /dev/null 2>&1'
check "prune keeps the newest and skips partial files" 'sh "$commandsDir/mbak-prune" node1 app 1 > /dev/null 2>&1 && [ -e "$MBAK_HOME/node1/app/20260103-b.tar" ] && [ ! -e "$MBAK_HOME/node1/app/20260101-a.tar" ] && [ -e "$MBAK_HOME/node1/app/.incoming.zzz" ]'
check "list hides partial files" '! sh "$commandsDir/mbak-list" node1 app | grep -q incoming'
mkdir -p "$workDir/outside/x" && : > "$workDir/outside/x/keepme"
check "prune refuses a path outside the sink" '! sh "$commandsDir/mbak-prune" ../outside x 0 > /dev/null 2>&1 && [ -e "$workDir/outside/x/keepme" ]'
check "list refuses a path outside the sink" '! sh "$commandsDir/mbak-list" ../outside x > /dev/null 2>&1'

## a stand-in for myx.common records what authorize would install
printf '#!/bin/sh\nshift\nprintf "%%s\\n" "$@" >> "%s"\n' "$workDir/authorized" > "$workDir/bin/myx.common"
chmod +x "$workDir/bin/myx.common"
## the commands set their own PATH, so the stand-in is named in a copy
sed "s|^PATH=|PATH=$workDir/bin:|" "$commandsDir/mbak-authorize" > "$workDir/mbak-authorize"
authorize() {
	sh "$workDir/mbak-authorize" "$@" > /dev/null 2>&1
}
for sudoCommand in mbak-authorize mbak-list mbak-prune mbak-receive ; do
	check "$sudoCommand takes no PATH from its caller" "grep -q '^PATH=/' '$commandsDir/$sudoCommand'"
done
check "monit runs an alert command" 'grep -q "exec \"/usr/local/sbin/mbak-alert" "$packageRoot/data/monit/monitrc-mbak.conf" && sh -n "$commandsDir/mbak-alert"'
check "authorize binds a key to its server" 'authorize node1 "ssh-ed25519 AAAA host" && grep -q "command=\"/usr/local/sbin/mbak-receive node1\",.*ssh-ed25519 AAAA host" "$workDir/authorized"'
check "authorize refuses a second line in a key" '! authorize node1 "ssh-ed25519 AAAA
ssh-ed25519 BBBB"'
check "authorize refuses a server that is a path" '! authorize ../x "ssh-ed25519 AAAA"'
check "authorize refuses a key with options" '! authorize node1 "command=x ssh-ed25519 AAAA"'

echo "$failCount failed"
[ "$failCount" = 0 ]
