"""Compare two Roblox performance reports or Studio Output excerpts."""
import argparse
import json
import math
from pathlib import Path

PREFIX = "ROBLOX_PERF_REPORT "
METRICS = (
    ("Average FPS", "fps", "FPS", True, 1),
    ("Mean frame time", "meanFrameMs", "ms", False, 2),
    ("95th-percentile frame time", "p95FrameMs", "ms", False, 2),
    ("Peak observed memory", "peakMemoryMb", "MB", False, 1),
    ("Time to ready", "loadSeconds", "s", False, 3),
)


def load_report(path):
    text = path.read_text(encoding="utf-8-sig").strip()
    if text.startswith("{"):
        candidates = [text]
    else:
        candidates = [line.split(PREFIX, 1)[1] for line in text.splitlines() if PREFIX in line]
    if len(candidates) != 1:
        raise ValueError(f"{path}: expected exactly one report")
    report, _ = json.JSONDecoder().raw_decode(candidates[0].lstrip())
    if not isinstance(report, dict) or report.get("schemaVersion") != 1:
        raise ValueError(f"{path}: expected a schema version 1 benchmark")
    if report.get("status") != "complete":
        raise ValueError(f"{path}: only completed captures can be compared")
    for _, key, _, _, _ in METRICS:
        value = report.get(key)
        if value is not None and (type(value) not in (int, float) or not math.isfinite(value) or value < 0):
            raise ValueError(f"{path}: invalid metric {key}")
    return report


def render(before, after):
    for key in ("loadMode", "warmupSeconds", "requestedSampleSeconds", "alreadyLoadedAtStart"):
        if key not in before or key not in after or before[key] != after[key]:
            raise ValueError(f"Different or missing {key}; repeat captures with matching settings")
    lines = ["| Metric | Before | After | Change |", "| --- | ---: | ---: | --- |"]
    for title, key, unit, higher_is_better, digits in METRICS:
        a, b = before.get(key), after.get(key)
        if a is None or b is None:
            lines.append(f"| {title} | {'—' if a is None else f'{a:.{digits}f} {unit}'} | "
                         f"{'—' if b is None else f'{b:.{digits}f} {unit}'} | unavailable |")
            continue
        delta = b - a
        sign = round(delta, digits)
        trend = "same at shown precision" if sign == 0 else (
            "better" if (sign > 0) == higher_is_better else "worse"
        )
        percent = f", {100 * delta / a:+.1f}%" if a > 0 else ""
        lines.append(f"| {title} | {a:.{digits}f} {unit} | {b:.{digits}f} {unit} | "
                     f"{sign:+.{digits}f} {unit}{percent} ({trend}) |")
    return "\n".join(lines)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("before", type=Path)
    parser.add_argument("after", type=Path)
    args = parser.parse_args()
    try:
        table = render(load_report(args.before), load_report(args.after))
    except (OSError, ValueError, OverflowError) as error:
        parser.exit(2, f"{error}\n")
    print(table)


if __name__ == "__main__":
    main()
