# LMSC license wait after the daemon stops early

Reported problem: with `iarbuild` on Linux, after moving to LMSC Tools 1.16, builds start only after
a wait of about two minutes. This page records what was found, how the probe workflows reproduce it,
and what to watch out for when working on them.

## Finding

**If the LMSC daemon (`lmsc-daemon`) stops within a few seconds of a build, the next builds on the
same token wait up to about a minute for license capacity.** If the daemon keeps running for a while
after the build, they do not wait. LMSC Tools 1.13, 1.14, 1.15 and 1.16 (daemon 2.2.1, 2.3.0, 2.3.1,
2.4.0) behave the same, so the 1.16 upgrade is not the cause by itself.

### Evidence

Every test run stops the daemon, runs one IAR tool (`iccarm` on one small file, or `iarbuild` on the
EWARM project `examples/iar-ewarm/lts_iar.ewp`), and stops the daemon with SIGTERM a fixed time after
the tool exits: 12 s later in case A, 2 s later in case B. The token has a capacity of 2. A build
counts as waited when it took more than 5 s (`iccarm`, normally under 1 s) or more than 10 s
(`iarbuild`, normally about 7 s).

| | `iccarm` builds that waited | `iarbuild` builds that waited | Time of the builds that waited |
|---|---|---|---|
| Case A (daemon stopped 12 s after the build) | 0 of 24 | 0 of 24 | none waited |
| Case B (daemon stopped 2 s after the build) | 19 of 24 | 24 of 24 | 9 s to 78 s |

Per version, case A had 0 of 12 waits on each, case B 8, 12, 12 and 11 of 12 (1.13 to 1.16). The data
is from five runs on 2026-12-17 in PR #3: [49982608987](https://github.com/TomohiroHayashi/FreeRTOS-LTS/actions/runs/49982608987), [49985048143](https://github.com/TomohiroHayashi/FreeRTOS-LTS/actions/runs/49985048143), [49992162511](https://github.com/TomohiroHayashi/FreeRTOS-LTS/actions/runs/49992162511), [49995076973](https://github.com/TomohiroHayashi/FreeRTOS-LTS/actions/runs/49995076973), [49996622799](https://github.com/TomohiroHayashi/FreeRTOS-LTS/actions/runs/49996622799). `curl` to every address of the license hosts stayed under 1.6 s throughout, so the
network is not the cause.

### Mechanism (inferred)

IAR's documentation
([Capacity](https://docs.iar.com/lmsc/en/introduction/how-the-iar-cloud-based-licensing-system-works/capacity.html))
says that a process with no capacity available waits for it, and that capacity used when the
connection to the license service is lost is kept for one minute, then dropped.

Each compiler or linker process takes one unit of capacity through the daemon, and the daemon gives it
back after the process ends. In case A the daemon is still running then and gives it back. In case B
it is gone before that; the service sees a lost connection and keeps the unit for a minute. Once all
units of the token are held this way, the next build waits for what is left of that minute, which is
why the waits vary. What the daemon sends, and how long it needs (somewhere between 2 s and 12 s), are
not known. The release notes of LMSC Tools 1.7 to 1.16 do not mention giving capacity back when the
daemon stops.

### What stops the daemon right after a build

- **A CI job in a container.** GitHub Actions ends a job container with `docker rm --force`, which
  sends SIGKILL to every process in it (seen in the job logs of the runs above, and in
  `actions/runner`, `DockerCommandManager.DockerRemove`). In run [49996622799](https://github.com/TomohiroHayashi/FreeRTOS-LTS/actions/runs/49996622799) the container was removed
  4 s after the last build. A daemon killed with SIGKILL cannot do anything before it ends, so this is
  at least as bad as case B. `docker stop` and Kubernetes send SIGTERM only to the container's main
  process; the daemon is not that process and is killed with SIGKILL when the main process ends.
- Restarting or killing the daemon, shutting down, or rebooting right after a build.
- Installing LMSC Tools right after a build, if the installer stops the running daemon. The release
  notes say the installer does this since LMSC Tools 1.8 (LMSC-1231). Whether the Linux `.deb` does
  it was not checked; in the benchmark work the old daemon kept running after the package was
  replaced.

A reported wait of about two minutes could be two such waits in a row; this is not verified.

## The probe workflows

| Workflow | Trigger | What it does |
|---|---|---|
| `.github/workflows/iar-lmsc-license-probe.yml` | push to `feature/iar-lmsc-license-probe` that changes it or `lmsc-probe.sh`; by hand | Cases A and B in one job (`lmsc-probe.sh sample`), about 20 minutes. The job summary explains the test and gives the result. |
| `.github/workflows/iar-lmsc-license-probe-detail.yml` | by hand (its push trigger only registers it and skips every job) | `discover`: per version, where the daemon keeps state, a traced first compile, restarts, idle time. `upgrade`: install a newer LMSC Tools over 1.13 and build with the old daemon still running. About two hours for both. |

Other files: `.github/scripts/lmsc-probe.sh` (all scenarios), `.github/scripts/lmsc-probe-report.py`
(table for `discover` and `upgrade`), `.github/scripts/lmsc-versions.tsv` (the `.deb` of each version
and its SHA-256).

To start one by hand: `gh workflow run <file> --ref feature/iar-lmsc-license-probe` (add `-f runner=github-hosted`
to use a GitHub-hosted runner). A workflow that is not on the default branch is known to `gh` only
after it has run once, which is why both have a push trigger.

## Notes for working on the probe

- **The repository and its Actions logs are public.** Never print the token (`IAR_LMS_BEARER_TOKEN`),
  file contents, environment values, `/proc/<pid>/environ`, or `strace` output of `read`/`write` data.
  The probe prints only names, sizes, times and addresses, and masks long token-like strings
  (`redact` in `lmsc-probe.sh`).
- **License capacity is shared.** The probe and the benchmark (`iar-lmsc-compare.yml`) use the same
  token. The two probe workflows share the concurrency group `iar-lmsc-license-probe`; the benchmark
  has its own, so GitHub would run it alongside a probe. Do not start both at once. A new pending run
  replaces the pending one in the same group.
- **Runner.** Jobs run on the self-hosted runner with the labels `self-hosted, linux, lmsc-bench`, in
  the container `ghcr.io/iarsystems/arm` (Ubuntu 24.04, root). The image ships the newest LMSC Tools;
  the probe installs the pinned `.deb` of each version. `updates.iar.com` serves the packages at about
  140 KB/s, so they are cached with `actions/cache`, keyed on `lmsc-versions.tsv`.
- **strace.** With `-f`, strace follows the daemon and does not end by itself; the probe waits for the
  traced client to exit. Detaching strace with SIGTERM took about 10 s and left the daemon gone, which
  silently turned the old "warm" steps into cold starts. Do not `kill -9` strace: that kills what it
  traces. The daemon reuses its connection to the license service, so counting `connect()` calls does
  not show when it reports the end of a run.
- **The delay after a build is the variable that matters.** Any change that alters how long the daemon
  lives after a build (tracing, sleeps, the order of steps) changes whether later builds wait.

## Open questions

- How soon after a build the daemon may stop without leaving capacity held.
- Whether installing a newer LMSC Tools `.deb` stops the running daemon.
- On the affected machine: how LMSC Tools was upgraded, whether that restarted the daemon, whether
  builds run in containers that end right after the build, whether the wait happens on every build,
  and the token's capacity.
- Whether IAR considers the one-minute hold after a stopped daemon to be expected behaviour.
