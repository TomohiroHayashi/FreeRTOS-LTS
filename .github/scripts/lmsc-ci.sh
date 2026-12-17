#!/usr/bin/env bash
# One step of the LMSC Tools build-time comparison, run inside ghcr.io/iarsystems/arm.
# Each workflow step calls one subcommand, so the daemon start is a step of its own and
# the timed steps measure build time with a warm daemon.
#
#   VERSION=1.14 lmsc-ci.sh install <versions.tsv>   install that LMSC Tools release
#   VERSION=1.14 lmsc-ci.sh warmup                   start the daemon with one tiny compile (timed apart)
#   VERSION=1.14 lmsc-ci.sh time-cmake <rounds>      clean cmake configure + build, timed
#   VERSION=1.14 lmsc-ci.sh time-iarbuild <rounds>   clean iarbuild of the EWARM project, timed
#
# Results go to $RESULTS_DIR (default lmsc-results) as timings-<version>.csv
# (version,metric,round,seconds) and meta-<version>.txt.
set -euo pipefail

cmd=${1:?subcommand}; shift || true
version=${VERSION:?VERSION}
results=$(realpath -m "${RESULTS_DIR:-lmsc-results}")   # absolute: the timed steps change directory
mkdir -p "$results"
csv=$results/timings-$version.csv
meta=$results/meta-$version.txt
pidfile=$results/daemon-$version.pid

now() { date +%s.%N; }
record() { printf '%s,%s,%s,%s\n' "$version" "$1" "$2" "$3" >> "$csv"; }
note() { echo "$*" | tee -a "$meta" >&2; }

# Live lmsc-daemon pids. A zombie (State: Z) has exited already.
daemon_pids() {
  local d
  for d in /proc/[0-9]*; do
    if [ "$(cat "$d/comm" 2>/dev/null)" = lmsc-daemon ] && ! grep -q '^State:[[:space:]]*Z' "$d/status" 2>/dev/null; then
      echo "${d#/proc/}"
    fi
  done
}

check_daemon() { # fail when the daemon is not the installed version's, or was replaced
  local pids pid exe
  pids=$(daemon_pids | tr '\n' ' ')
  [ -n "$pids" ] || { note "daemon: not running"; return 1; }
  [ "$(wc -w <<< "$pids")" -eq 1 ] || { note "daemon: several processes ($pids)"; return 1; }
  pid=${pids% }
  exe=$(readlink "/proc/$pid/exe")
  case "$exe" in *"(deleted)"*) note "daemon: pid $pid runs a replaced binary ($exe)"; return 1 ;; esac
  if [ -f "$pidfile" ] && [ "$(cat "$pidfile")" != "$pid" ]; then
    note "daemon: pid changed from $(cat "$pidfile") to $pid during the timed steps"; return 1
  fi
  echo "$pid" > "$pidfile"
}

case "$cmd" in
  install)
    tsv=${1:?versions file}
    IFS=$'\t' read -r _ url sha < <(grep -P "^${version//./\\.}\t" "$tsv")
    [ -n "${url:-}" ] || { echo "no entry for $version in $tsv" >&2; exit 1; }
    deb=$(mktemp -d)/iar-lmsc-tools_${version}_amd64.deb
    curl -fsSL -o "$deb" "$url"
    echo "$sha  $deb" | sha256sum -c -
    dpkg -i --force-downgrade "$deb"
    [ -z "$(daemon_pids)" ] || { echo "a daemon is already running" >&2; exit 1; }
    note "installed: $(dpkg-query -W -f='${Package} ${Version}' iar-lmsc-tools), $(lmsc-daemon --version 2>&1 | tail -1)"
    ;;

  warmup)
    : > "$csv"; rm -f "$pidfile"
    dir=$(mktemp -d); echo 'int x;' > "$dir/t.c"
    s=$(now)
    iccarm "$dir/t.c" -o "$dir/t.o" > "$dir/out.txt" 2>&1
    e=$(now)
    record daemon_startup 1 "$(awk -v a="$s" -v b="$e" 'BEGIN { printf "%.2f", b-a }')"
    note "iccarm sign-on: $(grep -m1 -i 'LMS' "$dir/out.txt" || echo '(no LMS line)')"
    check_daemon
    note "daemon: pid $(cat "$pidfile") $(readlink "/proc/$(cat "$pidfile")/exe")"
    # Where it ran and with what, for the head of the report.
    note "os: $(grep -m1 '^PRETTY_NAME=' /etc/os-release | cut -d= -f2 | tr -d '"'), kernel $(uname -r), $(uname -m)"
    note "cpu: $(grep -m1 'model name' /proc/cpuinfo | cut -d: -f2 | xargs), $(nproc) cores"
    note "runner: ${RUNNER_NAME:-n/a} (${RUNNER_ENVIRONMENT:-n/a}), image ${ImageVersion:-n/a}"
    note "iccarm: $(iccarm --version 2>&1 | head -1)"
    note "cmake: $(cmake --version | head -1), ninja $(ninja --version)"
    note "iarbuild: $(iarbuild 2>&1 | grep -m1 -o 'Build Utility V[0-9.]*')"
    ;;

  time-cmake)
    rounds=${1:?rounds}
    check_daemon
    cd examples/iar-cmake
    for r in $(seq 1 "$rounds"); do
      rm -rf build
      t0=$(now); cmake --preset default > /dev/null
      t1=$(now); cmake --build --preset default > /dev/null
      t2=$(now)
      record cmake_configure "$r" "$(awk -v a="$t0" -v b="$t1" 'BEGIN { printf "%.2f", b-a }')"
      record cmake_build "$r" "$(awk -v a="$t1" -v b="$t2" 'BEGIN { printf "%.2f", b-a }')"
    done
    cd - > /dev/null
    check_daemon
    ;;

  time-iarbuild)
    rounds=${1:?rounds}
    check_daemon
    cd examples/iar-ewarm
    for r in $(seq 1 "$rounds"); do
      rm -rf Debug
      t0=$(now); iarbuild lts_iar.ewp -build Debug -parallel 2 > /dev/null
      t1=$(now)
      record iarbuild "$r" "$(awk -v a="$t0" -v b="$t1" 'BEGIN { printf "%.2f", b-a }')"
    done
    cd - > /dev/null
    check_daemon
    ;;

  *) echo "unknown subcommand: $cmd" >&2; exit 2 ;;
esac
