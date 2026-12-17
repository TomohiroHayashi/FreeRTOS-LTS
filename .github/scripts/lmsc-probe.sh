#!/usr/bin/env bash
# Probe of the LMSC daemon's license handling, run inside ghcr.io/iarsystems/arm.
# Goal: find out where the daemon keeps its license state, what the first compile does on the
# network, and which event (daemon restart, state removed, idle time, LMSC Tools upgrade) makes
# the next compile or iarbuild wait.
#
#   VERSION=1.16 lmsc-probe.sh discover <versions.tsv>
#       install VERSION, then run the scenarios below, each timed:
#       cold_first (traced) -> warm_second -> restart_state_kept -> iarbuild_after_restart
#       -> restart_state_removed -> a loop of REPEAT restarts (compile first, iarbuild first)
#       -> after_idle_<IDLE_SECONDS> (only when IDLE_SECONDS > 0)
#   FROM=1.13 VERSION=1.16 lmsc-probe.sh upgrade <versions.tsv>
#       install FROM, build, install VERSION over it, build with the old daemon still running,
#       restart the daemon, build again. VERSION equal to FROM is the control (same version again).
#
# Output goes to $PROBE_DIR (default lmsc-probe): probe-<scenario>-<version>.txt (log) and
# probe-<scenario>-<version>.csv (scenario,key,label,seconds).
# The repository is public and its logs are public: only names, sizes, times and addresses are
# printed, never file contents, and long token-like strings are replaced by <redacted>.
set -uo pipefail

scenario=${1:?discover|upgrade}; shift || true
tsv=${1:?versions file}
version=${VERSION:?VERSION}
from=${FROM:-$version}
idle=${IDLE_SECONDS:-0}
REPEAT=${REPEAT:-3}
repo=$(pwd)
out=$(realpath -m "${PROBE_DIR:-lmsc-probe}"); mkdir -p "$out"
log=$out/probe-$scenario-$version.txt
csv=$out/probe-$scenario-$version.csv
: > "$log"; : > "$csv"

redact() { sed -E 's/[A-Za-z0-9_-]{20,}\.[A-Za-z0-9_-]{20,}(\.[A-Za-z0-9_-]{10,})?/<redacted>/g; s/[A-Za-z0-9_+=-]{32,}/<redacted>/g'; }
say() { echo "$*" | redact | tee -a "$log"; }
now() { date +%s.%N; }
dur() { awk -v a="$1" -v b="$2" 'BEGIN { printf "%.2f", b-a }'; }
rec() { printf '%s,%s,%s,%s\n' "$scenario" "$version" "$1" "$2" >> "$csv"; }

daemon_pids() {
  local d
  for d in /proc/[0-9]*; do
    if [ "$(cat "$d/comm" 2>/dev/null)" = lmsc-daemon ] && ! grep -q '^State:[[:space:]]*Z' "$d/status" 2>/dev/null; then
      echo "${d#/proc/}"
    fi
  done
}
running() { local d; for d in /proc/[0-9]*; do [ "$(cat "$d/comm" 2>/dev/null)" = "$1" ] && return 0; done; return 1; }

daemon_age() { local p; for p in $(daemon_pids); do echo "pid $p up $(( $(date +%s) - $(stat -c %Y "/proc/$p") )) s"; done; }

kill_daemon() { # stop with SIGTERM; SIGKILL after 30 s. Says which one it took.
  local p i s
  [ -n "$(daemon_pids)" ] || { say "kill_daemon: no daemon was running"; return 0; }
  s=$(now)
  for p in $(daemon_pids); do kill -TERM "$p" 2>/dev/null; done
  for i in $(seq 1 300); do
    [ -z "$(daemon_pids)" ] && { say "kill_daemon: stopped by SIGTERM after $(dur "$s" "$(now)") s"; return 0; }
    sleep 0.1
  done
  for p in $(daemon_pids); do kill -KILL "$p" 2>/dev/null; done
  sleep 1
  say "kill_daemon: SIGTERM was ignored for 30 s, SIGKILL needed"
}

install_version() { # <version>; a running daemon is left alone on purpose
  local v=$1 url sha deb
  IFS=$'\t' read -r _ url sha < <(grep -P "^${v//./\\.}\t" "$tsv")
  [ -n "${url:-}" ] || { say "no entry for $v in $tsv"; exit 1; }
  deb=$(mktemp -d)/iar-lmsc-tools_${v}_amd64.deb
  curl -fsSL -o "$deb" "$url" && echo "$sha  $deb" | sha256sum -c - > /dev/null || { say "download or checksum failed for $v"; exit 1; }
  dpkg -i --force-downgrade "$deb" > /dev/null 2>&1 || { say "dpkg failed for $v"; exit 1; }
  say "installed: $(dpkg-query -W -f='${Package} ${Version}' iar-lmsc-tools), $(lmsc-daemon --version 2>&1 | tail -1)"
}

compile() { # <label>: one tiny compile, timed
  local d s e rc; d=$(mktemp -d); echo 'int x;' > "$d/t.c"
  s=$(now); timeout 900 iccarm "$d/t.c" -o "$d/t.o" > "$d/o.txt" 2>&1; rc=$?; e=$(now)
  say "compile[$1]: $(dur "$s" "$e") s (exit $rc), daemon: $(daemon_age | tr '\n' ' ')"
  rec "$1" "$(dur "$s" "$e")"
}

build() { # <label>: iarbuild of the EWARM project, timed
  local s e rc
  ( cd "$repo/examples/iar-ewarm" && rm -rf Debug )
  s=$(now); ( cd "$repo/examples/iar-ewarm" && timeout 900 iarbuild lts_iar.ewp -build Debug -parallel 2 > /dev/null 2>&1 ); rc=$?; e=$(now)
  say "iarbuild[$1]: $(dur "$s" "$e") s (exit $rc), daemon: $(daemon_age | tr '\n' ' ')"
  rec "$1" "$(dur "$s" "$e")"
}

snap() { find / -xdev \( -path /proc -o -path /sys -o -path /dev \) -prune -o -type f -printf '%p\t%T@\t%s\n' 2> /dev/null | sort > "$1"; }
changed() { # <before> <after>: paths that are new or changed
  comm -13 "$1" "$2" | cut -f1 | grep -Ev "^($out|/tmp/tmp\.|/tmp/lmsc-)" | sort -u
}

summarize_trace() { # <strace file>: addresses, times and written paths only
  local t=$1 t0
  t0=$(head -1 "$t" | awk '{print $2}')
  say "-- network (seconds since the first traced call; DNS is port 53):"
  grep -E 'connect\(' "$t" | grep -E 'sin6?_port' | sed -E 's/^[0-9]+ +([0-9.]+) .*sin6?_port=htons\(([0-9]+)\).*(inet_addr\("[^"]*"\)|inet_pton\([^)]*\)).*\) = (.*)$/\1 \2 \3 \4/' \
    | awk -v t0="$t0" '{ printf "  +%.2f s  port %s  %s  -> %s %s %s\n", $1 - t0, $2, $3, $4, $5, $6 }' | redact | head -80 | tee -a "$log"
  say "-- programs started:"
  grep -E 'execve\(' "$t" | grep -v ENOENT | sed -E 's/^[0-9]+ +[0-9.]+ execve\("([^"]*)".*/  \1/' | sort | uniq -c | redact | head -20 | tee -a "$log"
  say "-- files opened for writing (outside /proc, /dev, /tmp):"
  grep -E 'openat\(|creat\(' "$t" | grep -E 'O_WRONLY|O_RDWR|O_CREAT' | grep -v ENOENT \
    | sed -E 's/^[0-9]+ +[0-9.]+ [a-z]+\([^"]*"([^"]*)".*/  \1/' | grep -Ev '^  (/proc|/dev|/tmp|/sys)' | sort -u | redact | head -40 | tee -a "$log"
  say "-- first call at $(head -1 "$t" | awk '{printf "%.2f", $2 - '"$t0"'}') s, last call at $(tail -1 "$t" | awk '{printf "%.2f", $2 - '"$t0"'}') s"
}

trace_compile() { # <label>: a compile under strace (slower than an untraced one)
  local d t s e sp limit top
  command -v strace > /dev/null || { say "strace is not available, traced compile skipped"; compile "$1"; return; }
  d=$(mktemp -d); echo 'int x;' > "$d/t.c"; t=$out/strace-$scenario-$version-$1.txt
  s=$(now); limit=$(( $(date +%s) + 600 ))
  strace -f -ttt -s 256 -e trace=execve,connect,openat,creat,rename,unlink,unlinkat -o "$t" timeout 900 iccarm "$d/t.c" -o "$d/t.o" > "$d/o.txt" 2>&1 &
  sp=$!
  # The daemon outlives iccarm and strace follows it, so strace never ends by itself: wait for the
  # line that says the first traced process (timeout, then iccarm) exited.
  until [ -s "$t" ]; do sleep 0.05; done
  top=$(head -1 "$t" | awk '{print $1}')
  until grep -q "^$top .*+++ exited" "$t" 2> /dev/null; do
    sleep 0.05
    [ "$(date +%s)" -gt "$limit" ] && { say "traced compile did not finish in 600 s"; break; }
  done
  e=$(now)
  kill -TERM "$sp" 2> /dev/null; wait "$sp" 2> /dev/null   # strace detaches from what it traces on SIGTERM
  sleep 1
  say "after strace detached: daemon $(daemon_age | tr '\n' ' ')$([ -z "$(daemon_pids)" ] && echo 'is gone')"
  say "compile[$1, traced]: $(dur "$s" "$e") s, daemon: $(daemon_age | tr '\n' ' ')"
  rec "$1" "$(dur "$s" "$e")"
  summarize_trace "$t"
  rm -f "$t"   # the raw trace stays on the machine: it can hold arguments
}

net_baseline() {
  local h
  for h in license.cloud.iar.com telemetry.prd.sdc.cloud.iar.com token-exchange.prd.sdc.cloud.iar.com; do
    say "curl $h: $(curl -sS -o /dev/null --max-time 30 -w 'dns=%{time_namelookup} connect=%{time_connect} tls=%{time_appconnect} total=%{time_total} http=%{http_code}' "https://$h/" 2>&1 | tail -1)"
  done
}

say "scenario: $scenario, LMSC Tools $version${FROM:+ (from $from)}"
say "user: $(id), HOME=$HOME, XDG_CONFIG_HOME=${XDG_CONFIG_HOME:-unset}, XDG_CACHE_HOME=${XDG_CACHE_HOME:-unset}"
say "variables that start with IAR or LMS (names only): $(env | grep -E '^(IAR|LMS)' | sed 's/=.*//' | tr '\n' ' ')"
if ! command -v strace > /dev/null; then
  (apt-get update -qq && apt-get install -y -qq strace iproute2 procps) > /dev/null 2>&1 || say "apt could not install strace"
fi

case "$scenario" in
  discover)
    install_version "$version"
    [ -z "$(daemon_pids)" ] || { say "a daemon is already running"; exit 1; }
    say "daemon options: $(lmsc-daemon --help 2>&1 | head -15 | tr '\n' '|')"
    say "-- files named like LMSC or IAR state before the first compile:"
    find / -xdev \( -path /proc -o -path /sys -o -path /dev -o -path "$repo" -o -path "$out" \) -prune -o \( -iname '*lmsc*' -o -iname '.iar*' -o -iname '*iarlogin*' \) -print 2> /dev/null | grep -v '^/opt/iar/cxarm' | head -40 | tee -a "$log"
    net_baseline
    snap /tmp/lmsc-snap0
    trace_compile cold_first
    snap /tmp/lmsc-snap1
    say "-- files new or changed by the first compile (outside /tmp):"
    changed /tmp/lmsc-snap0 /tmp/lmsc-snap1 | grep -v '^/tmp/' | head -60 | tee -a "$log"
    daemon=$(daemon_pids | head -1)
    if [ -n "$daemon" ]; then
      say "daemon: pid $daemon, $(tr '\0' ' ' < "/proc/$daemon/cmdline" | redact), cwd $(readlink "/proc/$daemon/cwd")"
      say "daemon open files (not sockets):"; ls -l "/proc/$daemon/fd" 2> /dev/null | awk '{print $NF}' | grep '^/' | grep -Ev '^/(dev|proc|sys)' | sort -u | head -20 | tee -a "$log"
    fi
    compile warm_second
    kill_daemon; compile restart_state_kept
    kill_daemon; build iarbuild_after_restart
    snap /tmp/lmsc-snap2
    say "-- files new or changed since the first snapshot, after the restarts (outside /tmp):"
    changed /tmp/lmsc-snap0 /tmp/lmsc-snap2 | grep -v '^/tmp/' | head -60 | tee -a "$log"
    # Remove what the first compile left under the home directory and the usual state directories.
    kill_daemon
    victims=$(changed /tmp/lmsc-snap0 /tmp/lmsc-snap2 | grep -E "^(${HOME//\//\\/}/|/root/|/var/|/opt/iar/lmsc/)" | grep -Ev '\.(o|out|d|ewp)$' || true)
    if [ -n "$victims" ]; then
      say "removing these state files:"; echo "$victims" | tee -a "$log"
      echo "$victims" | while IFS= read -r f; do rm -f -- "$f"; done
    else
      say "no state file found under the home directory, /var or /opt/iar/lmsc; nothing removed"
    fi
    compile restart_state_removed
    say "== restart loop: $REPEAT times, the daemon stopped each time, then the first call is a compile or an iarbuild"
    for n in $(seq 1 "$REPEAT"); do
      kill_daemon; compile "loop${n}_compile_first"
      kill_daemon; build "loop${n}_iarbuild_first"
    done
    if [ "$idle" -gt 0 ]; then
      say "idle for $idle s with the daemon running: $(daemon_age | tr '\n' ' ')"; sleep "$idle"
      say "daemon after the idle time: $(daemon_age | tr '\n' ' ')$([ -z "$(daemon_pids)" ] && echo none)"
      compile "after_idle_${idle}s"
      kill_daemon; say "idle for $idle s with no daemon"; sleep "$idle"; compile "restart_after_idle_${idle}s"
    fi
    ;;

  upgrade)
    install_version "$from"
    kill_daemon
    build A_cold_${from}
    build B_warm_${from}
    install_version "$version"
    say "after the install: daemon pids $(daemon_pids | tr '\n' ' '), exe $(for p in $(daemon_pids); do readlink "/proc/$p/exe"; done)"
    build C_after_install_old_daemon_alive
    kill_daemon
    build D_first_build_new_daemon
    build E_warm_${version}
    if [ "$idle" -gt 0 ]; then
      say "idle for $idle s"; sleep "$idle"; build "F_after_idle_${idle}s"
    fi
    ;;

  *) echo "unknown scenario: $scenario" >&2; exit 2 ;;
esac
say "done"
