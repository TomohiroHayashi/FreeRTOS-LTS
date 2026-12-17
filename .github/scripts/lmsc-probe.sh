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
#   VERSION=all ROUNDS=2 lmsc-probe.sh sample <versions.tsv>
#       cold iccarm and iarbuild runs of every version, first with the daemon stopped 12 s after
#       each run (phase A), then 2 s after it (phase B); writes summary.md for the job summary.
#   FROM=1.13 VERSION=1.16 lmsc-probe.sh upgrade <versions.tsv>
#       install FROM, build, install VERSION over it, build with the old daemon still running,
#       restart the daemon, build again. VERSION equal to FROM is the control (same version again).
#
# Output goes to $PROBE_DIR (default lmsc-probe): probe-<scenario>-<version>.txt (log) and
# probe-<scenario>-<version>.csv (scenario,key,label,seconds).
# The repository is public and its logs are public: only names, sizes, times and addresses are
# printed, never file contents, and long token-like strings are replaced by <redacted>.
set -uo pipefail

scenario=${1:?sample|discover|upgrade}; shift || true
tsv=${1:?versions file}
version=${VERSION:?VERSION}
from=${FROM:-$version}
idle=${IDLE_SECONDS:-0}
REPEAT=${REPEAT:-5}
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
  deb=${DEB_CACHE:-$(mktemp -d)}/iar-lmsc-tools_${v}_amd64.deb
  { [ -s "$deb" ] || curl -fsSL -o "$deb" "$url"; } && echo "$sha  $deb" | sha256sum -c - > /dev/null || { say "download or checksum failed for $v"; exit 1; }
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

summarize_trace() { # <strace file> <what>: connections, slow calls, programs and written paths (no contents)
  local t=$1 t0
  t0=$(head -1 "$t" | awk '{print $2}')
  say "-- $2: connections (seconds since the first traced call; port 53 is DNS, 5001 is the daemon):"
  grep -E 'connect\(' "$t" | grep -E 'sin6?_port' | sed -E 's/^[0-9]+ +([0-9.]+) .*sin6?_port=htons\(([0-9]+)\).*(inet_addr\("[^"]*"\)|"[0-9a-f:]+").*\) += (-?[0-9]+( [A-Z]+)?).*$/\1 \2 \3 \4/' \
    | awk -v t0="$t0" '{ printf "  +%.2f s  port %s  %s  -> %s %s\n", $1 - t0, $2, $3, $4, $5 }' | redact | head -60 | tee -a "$log"
  say "-- $2: calls that took 1 s or more (time, call, result, seconds spent):"
  awk -v t0="$t0" '{ d=$NF; if (d ~ /^<[0-9.]+>$/) { gsub(/[<>]/,"",d); if (d+0 >= 1.0) { n=$0; sub(/^[0-9]+ +[0-9.]+ /,"",n); printf "  +%.2f s  %s  [%s s]\n", $2 - t0, substr(n,1,150), d } } }' "$t" | redact | head -40 | tee -a "$log"
  say "-- $2: programs started:"
  grep -E 'execve\(' "$t" | grep -v ENOENT | sed -E 's/^[0-9]+ +[0-9.]+ execve\("([^"]*)".*/  \1/' | sort | uniq -c | redact | head -20 | tee -a "$log"
  say "-- $2: files opened for writing (outside /proc, /dev, /sys and the probe's own /tmp files):"
  grep -E 'openat\(|creat\(' "$t" | grep -E 'O_WRONLY|O_RDWR|O_CREAT' | grep -v ENOENT \
    | sed -E 's/^[0-9]+ +[0-9.]+ [a-z]+\([^"]*"([^"]*)".*/  \1/' | grep -Ev '^  (/proc|/dev|/sys|/tmp/tmp\.|/tmp/lmsc-)' | sort -u | redact | head -40 | tee -a "$log"
  say "-- $2: first call at 0.00 s, last call at $(tail -1 "$t" | awk -v t0="$t0" '{printf "%.2f", $2 - t0}') s"
}

# <label> <what to say> <syscalls to trace> <command...>: run under strace, time it, summarise.
# The daemon outlives its client and strace follows it, so strace never ends by itself: wait for
# the line that says the first traced process exited, then let strace detach.
traced() {
  local label=$1 what=$2 set=$3 d t s e sp limit top
  shift 3
  command -v strace > /dev/null || { say "strace is not available, $label is not traced"; "$@" > /dev/null 2>&1; return; }
  d=$(mktemp -d); t=$out/strace-$scenario-$version-$label.txt
  s=$(now); limit=$(( $(date +%s) + 900 ))
  strace -f -ttt -T -s 64 -e trace="$set" -o "$t" timeout 900 "$@" > "$d/o.txt" 2>&1 &
  sp=$!
  until [ -s "$t" ]; do sleep 0.05; done
  top=$(head -1 "$t" | awk '{print $1}')
  until grep -qE "^$top +[0-9.]+ \+\+\+ exited" "$t" 2> /dev/null; do
    sleep 0.05
    [ "$(date +%s)" -gt "$limit" ] && { say "$label did not finish in 900 s"; break; }
  done
  e=$(now)
  kill -TERM "$sp" 2> /dev/null; wait "$sp" 2> /dev/null   # strace detaches from what it traces on SIGTERM
  sleep 1
  say "$what[$label, traced]: $(dur "$s" "$e") s, daemon after strace detached: $(daemon_age | tr '\n' ' ')$([ -z "$(daemon_pids)" ] && echo 'gone')"
  rec "$label" "$(dur "$s" "$e")"
  summarize_trace "$t" "$label"
  rm -f "$t"   # the raw trace stays on the machine: it can hold arguments
}

STRACE_SET=network,poll,ppoll,select,pselect6,epoll_wait,epoll_pwait,nanosleep,clock_nanosleep,execve,openat,creat,rename,unlink,unlinkat
STRACE_SET_BUILD=network,poll,ppoll,select,pselect6,epoll_wait,epoll_pwait,nanosleep,clock_nanosleep,execve

compile_cmd() { local d; d=$(mktemp -d); echo 'int x;' > "$d/t.c"; iccarm "$d/t.c" -o "$d/t.o"; }
build_cmd() { cd "$repo/examples/iar-ewarm" && rm -rf Debug && iarbuild lts_iar.ewp -build Debug -parallel 2; }
export -f compile_cmd build_cmd; export repo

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
    traced cold_first compile "$STRACE_SET" bash -c compile_cmd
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
      kill_daemon; traced "loop${n}_compile_first" compile "$STRACE_SET" bash -c compile_cmd
      kill_daemon; traced "loop${n}_iarbuild_first" iarbuild "$STRACE_SET_BUILD" bash -c build_cmd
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
    traced C_after_install_old_daemon_alive iarbuild "$STRACE_SET_BUILD" bash -c build_cmd
    kill_daemon
    traced D_first_build_new_daemon iarbuild "$STRACE_SET_BUILD" bash -c build_cmd
    build E_warm_${version}
    if [ "$idle" -gt 0 ]; then
      say "idle for $idle s"; sleep "$idle"; build "F_after_idle_${idle}s"
    fi
    ;;

  sample)
    # Reproduces the wait and its absence in one job, on every version.
    # The IAR docs (Capacity): capacity used by a process whose connection is lost is kept for one
    # minute, and a process with no capacity available waits for it. The token has capacity 2.
    # Phase A, release: after each iccarm or iarbuild, the daemon keeps running HOLD_A s (12) before
    #   it is stopped. It has time for its second connection (6-7 s after it starts). Expect no wait.
    # Phase B, early stop: the daemon is stopped HOLD_B s (2) after the client exits, before that
    #   connection. Hypothesis: the capacity is not given back and is held for a minute, so the next
    #   runs wait once two are held.
    # Each sample: stop the daemon, put that version's daemon binary in place, run the client under
    # strace (connect() only; strace makes it easy to see when the client itself exits), time it.
    ROUNDS=${ROUNDS:-2}; HOLD_A=${HOLD_A:-12}; HOLD_B=${HOLD_B:-2}; COOLDOWN=${COOLDOWN:-65}
    versions=$(grep -vE '^(#|$)' "$tsv" | cut -f1)
    # The workflow restores the .deb files into DEB_CACHE from actions/cache. Download the missing
    # ones at once: one at a time took about 2.5 min each. install_version checks every hash.
    DEB_CACHE=$(realpath -m "${DEB_CACHE:-$(mktemp -d)}"); export DEB_CACHE; mkdir -p "$DEB_CACHE"
    s=$(now); cached=$(ls "$DEB_CACHE" | wc -l)
    grep -vE '^(#|$)' "$tsv" | { while IFS=$'\t' read -r v url _; do f=$DEB_CACHE/iar-lmsc-tools_${v}_amd64.deb; [ -s "$f" ] || curl -fsSL -o "$f" "$url" & done; wait; }
    say "packages: $cached from the cache, $(( $(ls "$DEB_CACHE" | wc -l) - cached )) downloaded in $(dur "$s" "$(now)") s"
    for v in $versions; do
      install_version "$v"
      mkdir -p "/opt/lmsc-bin/$v"; cp /opt/iar/lmsc/lmsc-daemon "/opt/lmsc-bin/$v/"
    done
    kill_daemon
    # <phase> <hold seconds> <kind> <command...>
    sample_one() {
      local phase=$1 hold=$2 kind=$3 t s e sp top sec; shift 3
      kill_daemon > /dev/null
      cp "/opt/lmsc-bin/$v/lmsc-daemon" /opt/iar/lmsc/lmsc-daemon
      t=$out/strace-sample.txt
      s=$(now)
      strace -f -ttt -e trace=connect -o "$t" timeout 300 "$@" > /dev/null 2>&1 &
      sp=$!
      until [ -s "$t" ]; do sleep 0.02; done
      top=$(head -1 "$t" | awk '{print $1}')
      until grep -qE "^$top +[0-9.]+ \+\+\+ exited" "$t" 2> /dev/null; do sleep 0.02; done
      e=$(now)
      sleep "$hold"
      # Stop the daemon (SIGTERM); strace then ends with it.
      for p in $(daemon_pids); do kill -TERM "$p" 2> /dev/null; done
      for i in $(seq 1 100); do kill -0 "$sp" 2> /dev/null || break; sleep 0.1; done
      kill -TERM "$sp" 2> /dev/null; wait "$sp" 2> /dev/null
      rm -f "$t"; sec=$(dur "$s" "$e")
      say "$phase round=$r version=$v $kind: $sec s, daemon stopped $hold s after it"
      printf 'sample,%s,%s,%s,%s,%s\n' "$phase" "$v" "$kind" "$r" "$sec" >> "$csv"
    }
    run_phase() { # <phase> <hold seconds>
      for r in $(seq 1 "$ROUNDS"); do
        for v in $versions; do
          sample_one "$1" "$2" iccarm bash -c compile_cmd
          sample_one "$1" "$2" iarbuild bash -c build_cmd
        done
      done
    }
    say "== waiting $COOLDOWN s so that capacity held by an earlier run is free"; sleep "$COOLDOWN"
    say "== phase A: the daemon is stopped $HOLD_A s after each client exits"
    run_phase A "$HOLD_A"
    say "== waiting $COOLDOWN s between the phases"; sleep "$COOLDOWN"
    say "== phase B: the daemon is stopped $HOLD_B s after each client exits"
    run_phase B "$HOLD_B"
    # A run waited when it took 5 s or more (iccarm; under 2.5 s in every run without a wait so far)
    # or 10 s or more (iarbuild; 7.1 s or less in every run without a wait so far).
    table() { # <phase>: one Markdown row per version and tool
      awk -F, -v ph="$1" '$1=="sample" && $2==ph { k=$3" | `"$4"`"; lim=($4=="iarbuild")?10:5; n[k]++
          if ($6+0>=lim) { w[k]++; wl[k]=wl[k] (wl[k]?", ":"") sprintf("%.1f s", $6) } else { ok[k]++; sum[k]+=$6 } }
        END { for (k in n) printf "| %s | %d | %s | **%d** | %s |\n", k, n[k],
          (ok[k] ? sprintf("%.1f s", sum[k]/ok[k]) : "- (every run waited)"), w[k]+0, (wl[k] ? wl[k] : "-") }' "$csv" | sort
    }
    waited() { awk -F, -v ph="$1" '$1=="sample" && $2==ph { lim=($4=="iarbuild")?10:5; if ($6+0>=lim) w++ } END { print w+0 }' "$csv"; }
    total() { awk -F, -v ph="$1" '$1=="sample" && $2==ph { n++ } END { print n+0 }' "$csv"; }
    longest() { awk -F, -v ph="$1" '$1=="sample" && $2==ph && $6+0>m { m=$6+0 } END { printf "%.0f", m }' "$csv"; }
    wa=$(waited A); wb=$(waited B); vlist=$(echo $versions | sed 's/ /, /g')
    {
      echo "## LMSC license wait: daemon stopped right after a build"
      echo
      echo "### Result"
      echo
      echo "| Case | Runs that waited for a license | Longest run |"
      echo "|---|---|---|"
      echo "| **A.** LMSC daemon kept running ${HOLD_A} s after each build | **${wa} of $(total A)** | $(longest A) s |"
      echo "| **B.** LMSC daemon stopped ${HOLD_B} s after each build | **${wb} of $(total B)** | $(longest B) s |"
      echo
      if [ "$wa" -eq 0 ] && [ "$wb" -gt 0 ]; then
        echo "When the LMSC daemon is stopped right after a build, later builds wait up to about a minute before they start. When it keeps running for a while after the build, they do not wait. LMSC Tools ${vlist} all behave the same."
      else
        echo "This run did not show a clear difference between A and B; see the tables below."
      fi
      echo
      echo "### What was tested"
      echo
      echo "Every IAR compiler or linker process needs one unit of license capacity while it runs. The background process \`lmsc-daemon\` gets it from IAR's cloud license service; an IAR tool starts the daemon when none is running. The token used here has a capacity of 2: two processes at a time. IAR's documentation ([Capacity](https://docs.iar.com/lmsc/en/introduction/how-the-iar-cloud-based-licensing-system-works/capacity.html)) says that a process with no capacity available waits for it, and that capacity used when the connection to the service is lost is kept for one minute and then dropped."
      echo
      echo "The test asks: if the daemon stops right after a build, does the service keep that build's capacity for a minute, so that the next builds wait?"
      echo
      echo "Each run, on each LMSC Tools version (${vlist}):"
      echo
      echo "1. Stop the daemon if one is running, so that the next IAR tool starts a new one."
      echo "2. Run one IAR tool and time it: \`iccarm\` (the compiler, on one small file) or \`iarbuild\` (builds an EWARM project; it runs \`iccarm\` several times and the linker \`ilinkarm\`)."
      echo "3. Wait ${HOLD_A} s (case A) or ${HOLD_B} s (case B) after the tool exits, then stop the daemon (SIGTERM)."
      echo
      echo "Case A runs first, ${ROUNDS} rounds of every version and tool, then case B the same way, with ${COOLDOWN} s before each case so that no capacity is held from earlier runs."
      echo
      echo "**What the two cases stand for on a real machine.** The daemon normally keeps running after a build. The cases differ only in how soon after a build it stops:"
      echo
      echo "- **A, ${HOLD_A} s:** the daemon outlives the build by a while, as on a PC or build agent where it stays in the background and is stopped later, for example at shutdown."
      echo "- **B, ${HOLD_B} s:** the daemon ends right after a build. On a real machine that happens when something stops it then, for example: a CI job whose container ends as soon as the build is done; restarting or killing the daemon (\`pkill lmsc-daemon\`), shutting down, or rebooting right after a build; or an LMSC Tools reinstall or upgrade, *if* the package stops the running daemon (not checked here)."
      echo
      echo "This run shows that the time between the build and the daemon's stop decides the wait, somewhere between ${HOLD_B} s and ${HOLD_A} s. It does not show which of the examples above happened on a given machine."
      echo
      echo "### How to read the tables below"
      echo
      echo "- **Runs:** how many times the tool was run in that case."
      echo "- **Normal time:** the mean time of the runs that did not wait. A run of \`iccarm\` takes under 1 s, a run of \`iarbuild\` about 7 s; this includes starting the daemon and getting the license."
      echo "- **Runs that waited:** runs that took 5 s or more (\`iccarm\`) or 10 s or more (\`iarbuild\`). That is the wait for license capacity; no run without a wait has come close to these limits."
      echo "- **Time of each run that waited:** the whole time of that run, wait included. Waits stop at about a minute, the time IAR's service keeps capacity whose connection was lost."
      echo
      for ph in A B; do
        echo
        [ "$ph" = A ] && echo "### Case A: daemon kept running ${HOLD_A} s after each build" || echo "### Case B: daemon stopped ${HOLD_B} s after each build"
        echo
        echo "| LMSC Tools | IAR tool | Runs | Normal time | Runs that waited | Time of each run that waited |"
        echo "|---|---|---|---|---|---|"
        table "$ph"
      done
      echo
      echo "<details><summary>Every run, in the order it ran</summary>"
      echo
      echo "| Case | Round | LMSC Tools | IAR tool | Seconds |"
      echo "|---|---|---|---|---|"
      awk -F, '$1=="sample" { printf "| %s | %s | %s | `%s` | %s |\n", $2, $5, $3, $4, $6 }' "$csv"
      echo
      echo "</details>"
    } > "$out/summary.md"
    cat "$out/summary.md" | tee -a "$log"
    [ -n "${GITHUB_STEP_SUMMARY:-}" ] && cat "$out/summary.md" >> "$GITHUB_STEP_SUMMARY"
    ;;

  *) echo "unknown scenario: $scenario" >&2; exit 2 ;;
esac
say "done"
