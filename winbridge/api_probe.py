"""Compare recorded Win32 API behavior without loading a Windows library."""

import json
import re
from pathlib import Path

STATUS = re.compile(r"0x[0-9a-f]{8}")


def _read_probe(path: Path) -> dict:
    data = json.loads(path.read_text(encoding="utf-8-sig"))
    if not isinstance(data, dict):
        raise ValueError(f"{path} must contain a JSON object from the API probe")
    for key in ("bcrypt_status", "schannel_acquire_status", "schannel_start_status"):
        value = data.get(key)
        if key in data and key == "schannel_start_status" and value is None:
            continue
        if not isinstance(value, str) or not STATUS.fullmatch(value):
            raise ValueError(f"{path} has an invalid or missing {key}")
    for key in ("sha256_matches", "tls_client_hello"):
        if type(data.get(key)) is not bool:
            raise ValueError(f"{path} has an invalid or missing {key}")
    acquired = data["schannel_acquire_status"] == "0x00000000"
    attempted_context = data["schannel_start_status"] is not None
    if acquired != attempted_context:
        raise ValueError(f"{path} has inconsistent Schannel results")
    return data


def compare_api_runs(reference_path: Path, candidate_path: Path) -> dict:
    reference = _read_probe(reference_path)
    candidate = _read_probe(candidate_path)
    groups = {
        "BCrypt SHA-256": ("bcrypt_status", "sha256_matches"),
        "Schannel TLS ClientHello": ("schannel_acquire_status", "schannel_start_status", "tls_client_hello"),
    }
    checks = {}
    for name, fields in groups.items():
        baseline = {field: reference[field] for field in fields}
        observed = {field: candidate[field] for field in fields}
        checks[name] = {"matches": baseline == observed, "reference": baseline, "candidate": observed}
    return {"checks": checks, "matches_reference": all(check["matches"] for check in checks.values())}
