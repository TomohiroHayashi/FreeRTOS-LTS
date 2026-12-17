#!/usr/bin/env python3
"""Generate lts_iar.ewp, the EWARM twin of examples/iar-cmake.

The project builds the same sources with the same defines, include paths and compiler
options as the CMake project, so iarbuild and cmake do the same work.

Run it again only when the CMake project changes. The generated lts_iar.ewp is committed.

  1. In examples/iar-cmake:  cmake --preset default -B <dir> -DCMAKE_EXPORT_COMPILE_COMMANDS=ON
  2. python gen_ewp.py <dir>/compile_commands.json <path to an installed StackUsage.ewp>
     (<IAR>/arm/src/stackusage/StackUsage.ewp is a small Cortex-M project with every option
     at its default; the generator keeps all of its options and patches the ones below.)

Paths inside the project are relative to this directory ($PROJ_DIR$).
"""
import json
import os
import re
import shlex
import sys
from collections import OrderedDict
from xml.sax.saxutils import escape

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", ".."))

CORTEX_M4 = 39      # CoreVariant, GBECoreSlave, GFPUCoreSlave2 (checked against iarbuild's --cpu)
FPU_VFPV4_SP = 4    # FPU2
DLIB_FULL = 2       # GRuntimeLibSelect, GRuntimeLibSelectSlave


def proj_path(path):
    return "$PROJ_DIR$/" + os.path.relpath(path, HERE).replace("\\", "/")


def parse(commands):
    sources, asm = [], []
    defines, includes, diag_warnings = OrderedDict(), OrderedDict(), OrderedDict()
    for entry in commands:
        file = os.path.normpath(entry["file"])
        (asm if file.lower().endswith((".s", ".asm")) else sources).append(file)
        for t in shlex.split(entry["command"], posix=False)[1:]:
            if t.startswith("-D"):
                defines[t[2:]] = None
            elif t.startswith("-I"):
                includes[os.path.normpath(t[2:])] = None
            elif t.startswith("--diag_warning="):
                diag_warnings[t.split("=", 1)[1]] = None
    return sources, asm, list(defines), list(includes), list(diag_warnings)


def set_option(block, name, states, keep_version=True):
    """Replace the <state> values of option `name` inside one <settings> block."""
    pat = re.compile(r"(<option>\s*<name>%s</name>\s*(?:<version>\d+</version>\s*)?)(?:<state>.*?</state>|<state/>)+(\s*</option>)" % re.escape(name), re.S)
    if not pat.search(block):
        raise SystemExit("option %s not found in the template" % name)
    if not isinstance(states, (list, tuple)):
        states = [states]
    body = "".join("<state>%s</state>" % escape(str(s)) for s in states) or "<state/>"
    return pat.sub(lambda m: m.group(1) + body + m.group(2), block, count=1)


def main():
    commands = json.load(open(sys.argv[1], encoding="utf-8"))
    template = open(sys.argv[2], encoding="utf-8").read()
    sources, asm, defines, includes, diag_warnings = parse(commands)
    inc = [proj_path(p) for p in includes]

    patches = {
        "General": [
            ("CoreVariant", CORTEX_M4), ("GBECoreSlave", CORTEX_M4), ("GFPUCoreSlave2", CORTEX_M4),
            ("FPU2", FPU_VFPV4_SP),
            ("GRuntimeLibSelect", DLIB_FULL), ("GRuntimeLibSelectSlave", DLIB_FULL),
            ("RTConfigPath2", "$TOOLKIT_DIR$/inc/c/DLib_Config_Full.h"),
        ],
        "ICCARM": [("CCDefines", defines), ("CCIncludePath2", inc), ("CCDiagWarning", diag_warnings),
                   ("CCDebugInfo", 1)],
        "AARM": [("ADefines", [d for d in defines if d.startswith("projCOVERAGE_TEST")]),
                 ("AUserIncludes", inc), ("ADebug", 1)],
        "ILINK": [("IlinkOutputFile", "lts_iar.out"),
                  ("IlinkIcfOverride", 1), ("IlinkIcfFile", "$TOOLKIT_DIR$/config/generic_cortex.icf"),
                  ("IlinkUseExtraOptions", 1), ("IlinkExtraOptions", ["--semihosting"]),
                  ("IlinkStackAnalysisEnable", 0)],
    }

    cfg_start = template.index("<configuration>")
    cfg_end = template.index("</configuration>") + len("</configuration>")
    cfg = template[cfg_start:cfg_end]

    def patch_block(m):
        name, text = m.group(1), m.group(0)
        for opt, states in patches.get(name, []):
            text = set_option(text, opt, states)
        return text

    cfg = re.sub(r"<settings>\s*<name>(\w+)</name>.*?</settings>", patch_block, cfg, flags=re.S)

    groups = OrderedDict()
    for f in sources + asm:
        parts = os.path.relpath(f, REPO).replace("\\", "/").split("/")
        key = parts[1] if parts[0] in ("FreeRTOS", "aws", "examples") and len(parts) > 2 else parts[0]
        groups.setdefault(key, []).append(f)
    files = []
    for g, items in groups.items():
        files.append("    <group>\n        <name>%s</name>" % escape(g))
        files += ["        <file>\n            <name>%s</name>\n        </file>" % escape(proj_path(f)) for f in sorted(items)]
        files.append("    </group>")

    tail = template[cfg_end:]
    tail = re.sub(r"\s*<file>.*?</file>", "", tail, flags=re.S)           # the template's own source file
    tail = tail.replace("<projectSettings>", "\n".join(files) + "\n    <projectSettings>", 1)
    out = template[:cfg_start] + cfg + "\n" + tail.lstrip("\n")
    out = out.replace("StackUsage", "lts_iar").replace("StackDepth", "lts_iar")

    path = os.path.join(HERE, "lts_iar.ewp")
    with open(path, "w", encoding="utf-8", newline="\n") as fh:
        fh.write(out)
    print("%d C sources, %d asm, %d defines, %d include dirs -> %s"
          % (len(sources), len(asm), len(defines), len(includes), path))


if __name__ == "__main__":
    main()
