#!/usr/bin/env python3
"""Shared SMART parsing and disk health classification for TeraStation TS5800D."""

import glob
import os
import re
import subprocess
from typing import Any

ALL_BAYS = [
    "pci-0000:00:1f.2-ata-1",
    "pci-0000:00:1f.2-ata-2",
    "pci-0000:00:1f.2-ata-3",
    "pci-0000:00:1f.2-ata-4",
    "pci-0000:00:1f.2-ata-5",
    "pci-0000:00:1f.2-ata-6",
    "pci-0000:01:00.0-ata-1",
    "pci-0000:01:00.0-ata-2",
]


def detect_bays() -> list[str]:
    """Return physical bay path IDs matching motherboard ATA port count."""
    ports = glob.glob("/sys/class/ata_port/ata*")
    total = len(ports) if ports else 8
    return ALL_BAYS[:total]


def parse_smart(dev_path: str, nocheck_standby: bool = False) -> dict[str, Any]:
    """Run smartctl -x and parse key SMART health metrics."""
    cmd = ["smartctl", "-x"]
    if nocheck_standby:
        cmd.extend(["-n", "standby"])
    cmd.append(dev_path)

    res = subprocess.run(cmd, capture_output=True, text=True)
    out = res.stdout or ""

    if nocheck_standby and res.returncode == 2 and "STANDBY" in out.upper():
        return {"standby": True}

    health = (
        "PASSED"
        if "overall-health self-assessment test result: PASSED" in out
        else "UNKNOWN"
    )
    if "overall-health self-assessment test result: FAILED" in out:
        health = "FAILED"

    def attr_raw(name: str) -> int | None:
        m = re.search(
            rf"^\s*\d+\s+{name}\s+\S+\s+\d+\s+\d+\s+\d+\s+\S+\s+(\d+)",
            out,
            re.M,
        )
        return int(m.group(1)) if m else None

    def gpl_val(label: str) -> int | None:
        m = re.search(
            rf"^\s*0x[0-9a-f]+\s+0x[0-9a-f]+\s+\d+\s+(\d+)\s+\S+\s+{re.escape(label)}",
            out,
            re.M,
        )
        return int(m.group(1)) if m else None

    hours = attr_raw("Power_On_Hours")
    realloc = attr_raw("Reallocated_Sector_Ct")
    if realloc is None:
        realloc = gpl_val("Number of Reallocated Logical Sectors")
    pend = attr_raw("Current_Pending_Sector")
    if pend is None:
        pend = gpl_val("Number of Realloc. Candidate Logical Sectors")
    uncorr = gpl_val("Number of Reported Uncorrectable Errors")
    if uncorr is None:
        uncorr = attr_raw("Reported_Uncorrect")
    temp = attr_raw("Temperature_Celsius")
    if temp is None:
        m = re.search(r"Current Temperature:\s+(\d+)\s+Celsius", out)
        temp = int(m.group(1)) if m else None
    offunc = attr_raw("Offline_Uncorrectable")

    m_serial = re.search(r"^Serial Number:\s+(.+)$", out, re.M)
    serial = m_serial.group(1).strip() if m_serial else ""

    return {
        "standby": False,
        "health": health,
        "hours": hours,
        "realloc": realloc,
        "pend": pend,
        "uncorr": uncorr,
        "temp": temp,
        "offunc": offunc,
        "serial": serial,
    }


def classify(
    health: str,
    realloc: int | None,
    pend: int | None,
    uncorr: int | None,
    offunc: int | None,
) -> str:
    """Classify disk health into FAILED, CRITICAL, WARNING, or HEALTHY."""
    if health == "FAILED":
        return "FAILED"
    if (pend or 0) > 0 or (offunc or 0) > 0:
        return "CRITICAL"
    unknown = health == "UNKNOWN" or None in (realloc, pend, uncorr)
    if (uncorr or 0) > 0 or (realloc or 0) >= 10 or unknown:
        return "WARNING"
    return "HEALTHY"


def inspect_bay(
    bay_idx: int, bay_id: str, nocheck_standby: bool = False
) -> dict[str, Any]:
    """Inspect a physical bay and return device metadata, SMART metrics, and status."""
    bay = f"Bay {bay_idx}"
    link = f"/dev/disk/by-path/{bay_id}"
    if not os.path.islink(link):
        return {
            "bay": bay,
            "present": False,
            "standby": False,
            "dev_path": "[EMPTY]",
            "model": "-",
            "serial": "",
            "status": "NO DISK",
        }

    dev = os.path.basename(os.path.realpath(link))
    dev_path = f"/dev/{dev}"
    try:
        model = open(f"/sys/block/{dev}/device/model").read().strip()
    except OSError:
        model = "-"
    if model.startswith("WDC "):
        model = model[4:].strip()

    smart = parse_smart(dev_path, nocheck_standby=nocheck_standby)
    if smart.get("standby"):
        return {
            "bay": bay,
            "present": True,
            "standby": True,
            "dev_path": dev_path,
            "model": model,
            "serial": "",
            "status": "STANDBY",
        }

    status = classify(
        smart["health"],
        smart["realloc"],
        smart["pend"],
        smart["uncorr"],
        smart["offunc"],
    )
    return {
        "bay": bay,
        "present": True,
        "standby": False,
        "dev_path": dev_path,
        "model": model,
        "status": status,
        **smart,
    }
