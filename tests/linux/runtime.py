"""Test a packaged Linux launcher against real Windows programs under Wine."""

import argparse
import json
import os
import statistics
import subprocess
import time
from pathlib import Path


def check(command, marker):
    start = time.perf_counter()
    # A persistent wineserver can outlive the child. Don't wait for inherited
    # pipe handles to close when measuring process time.
    with open("dist/probe-output.txt", "w+") as output:
        subprocess.run(command, stdout=output, check=True, timeout=100)
        elapsed = (time.perf_counter() - start) * 1000
        output.seek(0)
        result = output.read().strip()
    if marker not in result:
        raise RuntimeError(f"Expected {marker!r}, received {result!r}")
    print(f"{command[-1]} completed in {elapsed:.1f} ms. {result}", flush=True)
    return elapsed, result


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--prefix", type=Path, required=True)
    parser.add_argument("--wine", required=True)
    parser.add_argument("--wineserver", required=True)
    parser.add_argument("--x86", action="store_true")
    args = parser.parse_args()
    base = ["dist/WinBridge-linux.pyz", "run", "--wine", args.wine, "--prefix", str(args.prefix)]
    warm = base + ["--wineserver", args.wineserver]
    timer = ["dist/timer.exe"]
    marker = "WINBRIDGE_TIMER_OK"
    check(base + timer, marker)
    subprocess.run([args.wineserver, "-w"], check=True, timeout=90,
                   env=dict(os.environ, WINEPREFIX=str(args.prefix.resolve())))
    cold, _ = check(warm + timer, marker)
    samples = []
    for _ in range(3):
        time.sleep(6)
        samples.append(check(warm + timer, marker)[0])
    print(f"Initialized prefix, cold server {cold:.1f} ms, "
          f"median repeat after 6 s idle {statistics.median(samples):.1f} ms", flush=True)
    _, report = check(warm + ["dist/probe.exe"], "bcrypt_status")
    checks = json.loads(report)
    if not checks["sha256_matches"] or not checks["tls_client_hello"]:
        raise RuntimeError("Windows crypto probe failed")
    check(warm + ["dist/d3d11.exe"], "D3D11_OK")
    if args.x86:
        check(warm + ["dist/timer32.exe"], marker)


if __name__ == "__main__":
    main()
