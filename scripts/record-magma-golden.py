#!/usr/bin/env python3
"""Polite sequential Magma V2.30 offline golden-vector recorder.

Manual developer-only tool for recording verified golden outputs from the
public Magma V2.30 online calculator (https://magma-maths.org/calc/) into
committed fixtures under tests/external/magma/golden/<pillar>.json.

NEVER invoked by `make check`, `bin/rune-test`, or `bin/rune-external magmaconf`.

Hard politeness and safety invariants:
  - Strict single-flight concurrency (max_concurrency = 1) enforced across
    processes via fcntl.flock on ~/.cache/rune-magma-calc.lock.
  - Polite throttling: default 3.5 s delay between consecutive HTTP requests
    (minimum enforced floor 3.0 s), exponential backoff on HTTP 429/5xx,
    hard abort after 3 consecutive errors.
  - Hard Magma V2.30 calculator caps enforced BEFORE sending any request:
      * Input script <= 45,000 UTF-8 bytes (under 50 KiB cap).
      * Batch size default 20, maximum 40 cases per request.
      * Response <= 20 KiB and non-truncated; automatically splits batches
        into smaller sub-batches if output approaches 18 KiB or truncates.
  - Content-addressed SHA-256 caching: skips any case whose query_sha256
    already has a verified entry in golden/<pillar>.json unless --force.
  - Pure Python 3 standard library only (zero third-party dependencies).
"""

from __future__ import annotations

import argparse
import dataclasses
import datetime
import fcntl
import hashlib
import html.parser
import json
import os
import pathlib
import re
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
import xml.etree.ElementTree as ET
from typing import Any

SCHEMA_VERSION = 1
RECORDER_VERSION = 1

DEFAULT_ENDPOINT = "https://calculator.magma-maths.org/execute"
DEFAULT_DELAY_SECONDS = 3.5
MIN_DELAY_SECONDS = 3.0
DEFAULT_BATCH_SIZE = 20
MAX_BATCH_SIZE = 40
MAX_INPUT_BYTES = 45000
SOFT_OUTPUT_BYTES = 18432  # 18 KiB adaptive sub-batch threshold
HARD_OUTPUT_BYTES = 20480  # 20 KiB Magma calculator output cap
MAX_CONSECUTIVE_ERRORS = 3
DEFAULT_TIMEOUT_SECONDS = 120.0
DEFAULT_LOCK_PATH = pathlib.Path.home() / ".cache" / "rune-magma-calc.lock"

USER_AGENT = (
    "Rune-Magma-Golden-Recorder/1.0 "
    "(polite-sequential; max-concurrency=1; offline-fixture-cache)"
)

CASE_START_PREFIX = "===RUNE_CASE_START:"
CASE_END_PREFIX = "===RUNE_CASE_END:"
CASE_ERROR_PREFIX = "===RUNE_CASE_ERROR:"
MARKER_SUFFIX = "==="
BATCH_END_MARKER = "===RUNE_BATCH_END==="

CASE_ID_RE = re.compile(r"^[A-Za-z0-9._-]+$")
SHA256_RE = re.compile(r"^[0-9a-f]{64}$")
MAGMA_VERSION_RE = re.compile(r"(Magma\s+V\d+\.\d+(?:-[0-9A-Za-z._]+)?)")
MAGMA_TIME_RE = re.compile(r"Total time:\s*([0-9]+(?:\.[0-9]+)?)\s*seconds")

TRUNCATION_PATTERNS = (
    "output limit",
    "output truncated",
    "output has been truncated",
    "maximum output",
    "time limit exceeded",
    "cpu time limit",
    "memory limit exceeded",
    "evaluation timed out",
    "exceeded the maximum",
)


class RecorderError(Exception):
    """Base error for validation, parsing, or recording failures."""


class AbortError(RecorderError):
    """Raised when consecutive error limits or fatal HTTP errors force abort."""


class ParseError(RecorderError):
    """Raised when a Magma calculator response cannot be parsed cleanly."""


@dataclasses.dataclass(frozen=True)
class QueryCase:
    id: str
    magma: str
    chapter: str = ""
    module: str = ""
    description: str = ""
    tags: tuple[str, ...] = ()

    @property
    def normalized_magma(self) -> str:
        return normalize_query(self.magma)

    @property
    def sha256(self) -> str:
        return query_sha256(self.magma)


@dataclasses.dataclass
class ParsedBatch:
    magma_version: str
    output_bytes: int
    magma_time_seconds: float | None
    results: dict[str, str]
    case_errors: dict[str, str]
    missing_ids: list[str]
    batch_end_seen: bool
    truncation_notice: str | None

    def needs_split(self, batch_len: int) -> bool:
        if batch_len <= 1:
            return False
        if self.output_bytes >= SOFT_OUTPUT_BYTES:
            return True
        if self.truncation_notice is not None:
            return True
        if not self.batch_end_seen:
            return True
        if self.missing_ids and not self.case_errors:
            return True
        return False


def repo_root_from_script() -> pathlib.Path:
    return pathlib.Path(__file__).resolve().parent.parent


def normalize_query(code: str) -> str:
    return code.replace("\r\n", "\n").replace("\r", "\n").strip()


def query_sha256(code: str) -> str:
    return hashlib.sha256(normalize_query(code).encode("utf-8")).hexdigest()


def serialize_json(data: Any) -> str:
    return json.dumps(data, indent=2, ensure_ascii=True) + "\n"


def atomic_write_text(path: pathlib.Path, content: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp_path = path.parent / f".{path.name}.tmp.{os.getpid()}"
    try:
        with open(tmp_path, "w", encoding="utf-8", newline="\n") as fh:
            fh.write(content)
            fh.flush()
            os.fsync(fh.fileno())
        os.replace(tmp_path, path)
    except Exception:
        if tmp_path.exists():
            try:
                tmp_path.unlink()
            except OSError:
                pass
        raise


def render_batch_script(cases: list[QueryCase]) -> str:
    """Bundle query cases into a single self-isolated Magma V2.30 script."""
    lines: list[str] = [
        "SetAutoColumns(false);",
        "SetColumns(0);",
    ]
    for idx, case in enumerate(cases):
        proc_name = f"_rune_case_{idx}"
        body_lines = case.normalized_magma.split("\n")
        lines.append(f"procedure {proc_name}()")
        for bl in body_lines:
            lines.append(f"  {bl}" if bl else "")
        lines.append("end procedure;")
        lines.append(f'print "{CASE_START_PREFIX}{case.id}{MARKER_SUFFIX}";')
        lines.append("SetSeed(1);")
        lines.append("try")
        lines.append(f"  {proc_name}();")
        lines.append("catch _rune_err")
        lines.append(f'  print "{CASE_ERROR_PREFIX}{case.id}{MARKER_SUFFIX}";')
        lines.append("  print _rune_err;")
        lines.append("end try;")
        lines.append(f'print "{CASE_END_PREFIX}{case.id}{MARKER_SUFFIX}";')
    lines.append(f'print "{BATCH_END_MARKER}";')
    return "\n".join(lines) + "\n"


def validate_case_fit(case: QueryCase, max_input_bytes: int) -> int:
    single_script = render_batch_script([case])
    size = len(single_script.encode("utf-8"))
    if size > max_input_bytes:
        raise RecorderError(
            f"Case '{case.id}' alone renders to {size} bytes, exceeding "
            f"hard input cap of {max_input_bytes} bytes."
        )
    return size


def partition_batches(
    cases: list[QueryCase],
    batch_size: int,
    max_input_bytes: int,
) -> list[list[QueryCase]]:
    """Pack cases into batches obeying both case-count and byte-size caps."""
    if not (1 <= batch_size <= MAX_BATCH_SIZE):
        raise RecorderError(
            f"batch_size must be in 1..{MAX_BATCH_SIZE}, got {batch_size}"
        )
    if not (1 <= max_input_bytes <= MAX_INPUT_BYTES):
        raise RecorderError(
            f"max_input_bytes must be in 1..{MAX_INPUT_BYTES}, got {max_input_bytes}"
        )

    for case in cases:
        validate_case_fit(case, max_input_bytes)

    batches: list[list[QueryCase]] = []
    current: list[QueryCase] = []
    for case in cases:
        if not current:
            current = [case]
            continue
        if len(current) >= batch_size:
            batches.append(current)
            current = [case]
            continue
        candidate = current + [case]
        cand_bytes = len(render_batch_script(candidate).encode("utf-8"))
        if cand_bytes <= max_input_bytes:
            current = candidate
        else:
            batches.append(current)
            current = [case]
    if current:
        batches.append(current)
    return batches


def load_query_manifest(
    path: pathlib.Path,
    max_input_bytes: int = MAX_INPUT_BYTES,
) -> tuple[str, str, list[QueryCase]]:
    if not path.is_file():
        raise RecorderError(f"Query manifest not found: {path}")
    try:
        raw = path.read_text(encoding="utf-8")
        data = json.loads(raw)
    except (OSError, json.JSONDecodeError) as exc:
        raise RecorderError(f"Failed to read query manifest {path}: {exc}") from exc

    if not isinstance(data, dict):
        raise RecorderError(f"Manifest {path} root must be a JSON object")
    if data.get("schema_version") != SCHEMA_VERSION:
        raise RecorderError(
            f"Manifest {path} has unsupported schema_version={data.get('schema_version')!r} "
            f"(expected {SCHEMA_VERSION})"
        )
    pillar = data.get("pillar")
    if not isinstance(pillar, str) or not pillar or pillar != path.stem:
        raise RecorderError(
            f"Manifest {path} pillar={pillar!r} must match filename stem {path.stem!r}"
        )
    description = data.get("description", "")
    if not isinstance(description, str):
        raise RecorderError(f"Manifest {path} description must be a string")

    raw_cases = data.get("cases")
    if not isinstance(raw_cases, list) or not raw_cases:
        raise RecorderError(f"Manifest {path} must have a non-empty 'cases' list")

    seen_ids: set[str] = set()
    cases: list[QueryCase] = []
    for idx, entry in enumerate(raw_cases):
        if not isinstance(entry, dict):
            raise RecorderError(f"Manifest {path} case[{idx}] must be an object")
        cid = entry.get("id")
        if not isinstance(cid, str) or not CASE_ID_RE.match(cid):
            raise RecorderError(
                f"Manifest {path} case[{idx}] has invalid id={cid!r} "
                "(must match ^[A-Za-z0-9._-]+$)"
            )
        if cid in seen_ids:
            raise RecorderError(f"Manifest {path} has duplicate case id '{cid}'")
        seen_ids.add(cid)

        magma = entry.get("magma")
        if not isinstance(magma, str) or not normalize_query(magma):
            raise RecorderError(
                f"Manifest {path} case '{cid}' must have a non-empty 'magma' string"
            )
        for forbidden in (CASE_START_PREFIX, CASE_END_PREFIX, CASE_ERROR_PREFIX, BATCH_END_MARKER):
            if forbidden in magma:
                raise RecorderError(
                    f"Manifest {path} case '{cid}' contains reserved delimiter {forbidden!r}"
                )

        chapter = entry.get("chapter", "")
        module = entry.get("module", "")
        cdesc = entry.get("description", "")
        tags_raw = entry.get("tags", [])
        if not isinstance(chapter, str):
            raise RecorderError(f"Manifest {path} case '{cid}' chapter must be string")
        if not isinstance(module, str):
            raise RecorderError(f"Manifest {path} case '{cid}' module must be string")
        if not isinstance(cdesc, str):
            raise RecorderError(f"Manifest {path} case '{cid}' description must be string")
        if not isinstance(tags_raw, list) or not all(isinstance(t, str) for t in tags_raw):
            raise RecorderError(f"Manifest {path} case '{cid}' tags must be list of strings")

        case = QueryCase(
            id=cid,
            magma=magma,
            chapter=chapter,
            module=module,
            description=cdesc,
            tags=tuple(tags_raw),
        )
        validate_case_fit(case, max_input_bytes)
        cases.append(case)

    return pillar, description, cases


def load_golden_cache(path: pathlib.Path) -> dict[str, dict[str, Any]]:
    if not path.is_file():
        return {}
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as exc:
        raise RecorderError(f"Failed to read golden fixture {path}: {exc}") from exc
    if not isinstance(data, dict) or not isinstance(data.get("cases"), list):
        raise RecorderError(f"Golden fixture {path} has invalid top-level structure")
    by_id: dict[str, dict[str, Any]] = {}
    for entry in data["cases"]:
        if isinstance(entry, dict) and isinstance(entry.get("id"), str):
            by_id[entry["id"]] = entry
    return by_id


def build_golden_document(
    pillar: str,
    endpoint: str,
    manifest_cases: list[QueryCase],
    recorded_by_id: dict[str, dict[str, Any]],
) -> dict[str, Any]:
    ordered_cases: list[dict[str, Any]] = []
    for case in manifest_cases:
        if case.id in recorded_by_id:
            ordered_cases.append(recorded_by_id[case.id])
    return {
        "schema_version": SCHEMA_VERSION,
        "pillar": pillar,
        "source": endpoint,
        "recorder_version": RECORDER_VERSION,
        "cases": ordered_cases,
    }


def is_cache_hit(cached: dict[str, Any] | None, case: QueryCase) -> bool:
    if not cached:
        return False
    return (
        cached.get("verified") is True
        and cached.get("query_sha256") == case.sha256
        and isinstance(cached.get("stdout"), str)
        and isinstance(cached.get("magma_version"), str)
        and bool(cached["magma_version"])
    )


class _CalcHTMLParser(html.parser.HTMLParser):
    """Extract <textarea> and <pre> blocks from Magma calculator HTML."""

    def __init__(self) -> None:
        super().__init__(convert_charrefs=True)
        self.textareas: list[tuple[dict[str, str], str]] = []
        self.pres: list[tuple[dict[str, str], str]] = []
        self._active_tag: str | None = None
        self._active_attrs: dict[str, str] = {}
        self._buf: list[str] = []

    def handle_starttag(self, tag: str, attrs: list[tuple[str, str | None]]) -> None:
        t = tag.lower()
        if t in ("textarea", "pre") and self._active_tag is None:
            self._active_tag = t
            self._active_attrs = {k.lower(): (v or "") for k, v in attrs}
            self._buf = []

    def handle_endtag(self, tag: str) -> None:
        t = tag.lower()
        if t == self._active_tag:
            text = "".join(self._buf)
            if t == "textarea":
                self.textareas.append((self._active_attrs, text))
            elif t == "pre":
                self.pres.append((self._active_attrs, text))
            self._active_tag = None
            self._active_attrs = {}
            self._buf = []

    def handle_data(self, data: str) -> None:
        if self._active_tag is not None:
            self._buf.append(data)


def extract_calculator_output(body: bytes, content_type: str = "") -> str:
    """Extract Magma text output from HTML, JSON, XML, or plain-text responses."""
    text = body.decode("utf-8", errors="replace")
    ct = content_type.lower()
    stripped = text.lstrip()

    # 1. JSON response (official calculator.magma-maths.org/execute API)
    if "application/json" in ct or stripped.startswith("{"):
        try:
            obj = json.loads(text)
            if isinstance(obj, dict):
                prefix = ""
                magma_meta = obj.get("magma")
                if isinstance(magma_meta, dict) and isinstance(magma_meta.get("version"), str):
                    ver = magma_meta["version"].strip()
                    if ver:
                        prefix = f"Magma V{ver}\n"
                suffix = "\n[output truncated]\n" if obj.get("truncated") is True else ""
                for key in ("result", "output", "stdout", "text"):
                    val = obj.get(key)
                    if isinstance(val, str):
                        return prefix + val + suffix
                lines = obj.get("lines")
                if isinstance(lines, list) and all(isinstance(x, str) for x in lines):
                    return prefix + "\n".join(lines) + "\n" + suffix
        except json.JSONDecodeError:
            pass

    # 2. Classic Magma XML calculator response (<calculator><results><line>...)
    if "xml" in ct or stripped.startswith("<?xml") or stripped.startswith("<calculator"):
        try:
            root = ET.fromstring(text)
            xml_lines = [elem.text or "" for elem in root.findall(".//line")]
            if xml_lines:
                return "\n".join(xml_lines) + "\n"
        except ET.ParseError:
            pass

    # 3. HTML response (<textarea id="result"> or <pre>)
    parser = _CalcHTMLParser()
    parser.feed(text)
    parser.close()

    for attrs, content in parser.textareas:
        if attrs.get("id", "").lower() in ("result", "output") or attrs.get("name", "").lower() in ("result", "output"):
            return content

    for _attrs, content in parser.textareas:
        if CASE_START_PREFIX in content or MAGMA_VERSION_RE.search(content):
            return content

    for attrs, content in parser.pres:
        ident = (attrs.get("id", "") + " " + attrs.get("class", "")).lower()
        if "result" in ident or "output" in ident:
            return content

    for _attrs, content in parser.pres:
        if CASE_START_PREFIX in content or MAGMA_VERSION_RE.search(content):
            return content

    for _attrs, content in parser.pres:
        if content.strip():
            return content

    # 4. Plain-text fallback
    if CASE_START_PREFIX in text or MAGMA_VERSION_RE.search(text):
        return text

    raise ParseError(
        "Could not locate Magma output block (<textarea id='result'>, <pre>, "
        "JSON result, or XML lines) in calculator response."
    )


def _split_inline_markers(raw_line: str) -> list[str]:
    """Ensure markers concatenated onto the end of a non-newline line split cleanly."""
    for prefix in (CASE_START_PREFIX, CASE_END_PREFIX, CASE_ERROR_PREFIX):
        pos = raw_line.find(prefix)
        if pos > 0:
            return [raw_line[:pos]] + _split_inline_markers(raw_line[pos:])
    pos_batch = raw_line.find(BATCH_END_MARKER)
    if pos_batch > 0:
        return [raw_line[:pos_batch], raw_line[pos_batch:]]
    return [raw_line]


def parse_batch_output(output_text: str, cases: list[QueryCase]) -> ParsedBatch:
    """Parse batched Magma calculator stdout into per-case outputs and diagnostics."""
    normalized = output_text.replace("\r\n", "\n").replace("\r", "\n")
    output_bytes = len(normalized.encode("utf-8"))

    ver_match = MAGMA_VERSION_RE.search(normalized)
    magma_version = ver_match.group(1) if ver_match else ""

    time_match = MAGMA_TIME_RE.search(normalized)
    magma_time_seconds = float(time_match.group(1)) if time_match else None

    lower = normalized.lower()
    truncation_notice: str | None = None
    for pat in TRUNCATION_PATTERNS:
        if pat in lower:
            truncation_notice = pat
            break

    expected_ids = {c.id for c in cases}
    results: dict[str, str] = {}
    case_errors: dict[str, str] = {}

    active_id: str | None = None
    in_error = False
    stdout_buf: list[str] = []
    err_buf: list[str] = []
    batch_end_seen = False

    expanded_lines: list[str] = []
    for raw_line in normalized.split("\n"):
        expanded_lines.extend(_split_inline_markers(raw_line))

    for line in expanded_lines:
        stripped = line.strip()
        if stripped == BATCH_END_MARKER:
            batch_end_seen = True
            continue
        if stripped.startswith(CASE_START_PREFIX) and stripped.endswith(MARKER_SUFFIX):
            cid = stripped[len(CASE_START_PREFIX) : -len(MARKER_SUFFIX)]
            if cid in expected_ids:
                active_id = cid
                in_error = False
                stdout_buf = []
                err_buf = []
                continue
        if (
            active_id is not None
            and stripped == f"{CASE_ERROR_PREFIX}{active_id}{MARKER_SUFFIX}"
        ):
            in_error = True
            continue
        if (
            active_id is not None
            and stripped == f"{CASE_END_PREFIX}{active_id}{MARKER_SUFFIX}"
        ):
            if in_error:
                case_errors[active_id] = "\n".join(err_buf).strip()
            else:
                results[active_id] = "\n".join(stdout_buf)
            active_id = None
            in_error = False
            stdout_buf = []
            err_buf = []
            continue

        if active_id is not None:
            if in_error:
                err_buf.append(line)
            else:
                stdout_buf.append(line)

    missing_ids = [
        c.id for c in cases if c.id not in results and c.id not in case_errors
    ]

    return ParsedBatch(
        magma_version=magma_version,
        output_bytes=output_bytes,
        magma_time_seconds=magma_time_seconds,
        results=results,
        case_errors=case_errors,
        missing_ids=missing_ids,
        batch_end_seen=batch_end_seen,
        truncation_notice=truncation_notice,
    )


class SingleFlightLock:
    """Process-wide single-flight lock + persistent last-request timestamp."""

    def __init__(self, lock_path: pathlib.Path) -> None:
        self.lock_path = lock_path
        self._fh: Any = None
        self._last_mono: float | None = None

    def __enter__(self) -> SingleFlightLock:
        self.lock_path.parent.mkdir(parents=True, exist_ok=True)
        self._fh = open(self.lock_path, "a+", encoding="utf-8")
        try:
            fcntl.flock(self._fh.fileno(), fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            print(
                f"[lock] Another recorder holds {self.lock_path}; waiting for single-flight lock...",
                file=sys.stderr,
                flush=True,
            )
            fcntl.flock(self._fh.fileno(), fcntl.LOCK_EX)
        return self

    def __exit__(self, exc_type: Any, exc: Any, tb: Any) -> None:
        if self._fh is not None:
            try:
                fcntl.flock(self._fh.fileno(), fcntl.LOCK_UN)
            finally:
                self._fh.close()
                self._fh = None

    def _read_last_epoch(self) -> float | None:
        if self._fh is None:
            return None
        self._fh.seek(0)
        raw = self._fh.read().strip()
        if not raw:
            return None
        try:
            obj = json.loads(raw)
            val = obj.get("last_request_epoch")
            return float(val) if isinstance(val, (int, float)) else None
        except (json.JSONDecodeError, TypeError, ValueError):
            return None

    def _write_last_epoch(self, epoch: float) -> None:
        if self._fh is None:
            return
        self._fh.seek(0)
        self._fh.truncate()
        self._fh.write(
            json.dumps({"pid": os.getpid(), "last_request_epoch": epoch}) + "\n"
        )
        self._fh.flush()

    def wait_for_slot(self, delay_seconds: float) -> None:
        wait = 0.0
        if self._last_mono is not None:
            elapsed = time.monotonic() - self._last_mono
            wait = max(wait, delay_seconds - elapsed)
        last_epoch = self._read_last_epoch()
        if last_epoch is not None:
            elapsed_wall = time.time() - last_epoch
            if elapsed_wall >= 0.0:
                wait = max(wait, delay_seconds - elapsed_wall)
        if wait > 0.0:
            time.sleep(wait)

    def mark_request_sent(self) -> None:
        self._last_mono = time.monotonic()
        self._write_last_epoch(time.time())


class MagmaCalculatorClient:
    """Polite sequential HTTP client for https://magma-maths.org/calc/."""

    def __init__(
        self,
        endpoint: str,
        delay_seconds: float,
        timeout_seconds: float,
        max_input_bytes: int,
        lock: SingleFlightLock,
    ) -> None:
        if delay_seconds < MIN_DELAY_SECONDS:
            raise RecorderError(
                f"delay_seconds={delay_seconds} is below polite minimum {MIN_DELAY_SECONDS}s"
            )
        self.endpoint = endpoint
        self.delay_seconds = delay_seconds
        self.timeout_seconds = timeout_seconds
        self.max_input_bytes = max_input_bytes
        self.lock = lock
        self.consecutive_errors = 0
        self.requests_sent = 0

    def execute(self, script: str) -> tuple[str, float]:
        script_bytes = len(script.encode("utf-8"))
        if script_bytes > self.max_input_bytes:
            raise RecorderError(
                f"Refusing to send {script_bytes}-byte script "
                f"(exceeds hard cap {self.max_input_bytes} bytes)."
            )

        if self.endpoint.rstrip("/").endswith("/execute"):
            payload = json.dumps({"code": "SetColumns(0);\n" + script}).encode("utf-8")
            headers = {
                "Content-Type": "application/json; charset=utf-8",
                "User-Agent": USER_AGENT,
                "Accept": "application/json, text/plain;q=0.5, */*;q=0.1",
            }
        else:
            payload = urllib.parse.urlencode({"input": script}).encode("utf-8")
            headers = {
                "Content-Type": "application/x-www-form-urlencoded; charset=utf-8",
                "User-Agent": USER_AGENT,
                "Accept": (
                    "text/html, application/xhtml+xml, application/xml, "
                    "application/json;q=0.9, */*;q=0.1"
                ),
            }

        while True:
            self.lock.wait_for_slot(self.delay_seconds)
            req = urllib.request.Request(
                self.endpoint, data=payload, headers=headers, method="POST"
            )
            t0 = time.monotonic()
            self.lock.mark_request_sent()
            self.requests_sent += 1
            try:
                with urllib.request.urlopen(req, timeout=self.timeout_seconds) as resp:
                    body = resp.read()
                    content_type = resp.headers.get("Content-Type", "")
                wall = round(time.monotonic() - t0, 3)
                self.consecutive_errors = 0
                output = extract_calculator_output(body, content_type)
                return output, wall
            except urllib.error.HTTPError as exc:
                self.consecutive_errors += 1
                retryable = exc.code == 429 or (500 <= exc.code <= 599)
                if not retryable or self.consecutive_errors >= MAX_CONSECUTIVE_ERRORS:
                    raise AbortError(
                        f"HTTP {exc.code} from {self.endpoint} "
                        f"(consecutive_errors={self.consecutive_errors}/"
                        f"{MAX_CONSECUTIVE_ERRORS}): {exc.reason}"
                    ) from exc
                retry_after = 0.0
                ra_header = exc.headers.get("Retry-After") if exc.headers else None
                if ra_header and ra_header.strip().isdigit():
                    retry_after = float(ra_header.strip())
                backoff = max(
                    retry_after,
                    max(self.delay_seconds, 5.0) * (2 ** (self.consecutive_errors - 1)),
                )
                print(
                    f"[backoff] HTTP {exc.code} (error {self.consecutive_errors}/"
                    f"{MAX_CONSECUTIVE_ERRORS}); sleeping {backoff:.1f}s...",
                    file=sys.stderr,
                    flush=True,
                )
                time.sleep(backoff)
            except (urllib.error.URLError, TimeoutError, OSError) as exc:
                self.consecutive_errors += 1
                if self.consecutive_errors >= MAX_CONSECUTIVE_ERRORS:
                    raise AbortError(
                        f"Network error talking to {self.endpoint} "
                        f"(consecutive_errors={self.consecutive_errors}/"
                        f"{MAX_CONSECUTIVE_ERRORS}): {exc}"
                    ) from exc
                backoff = max(self.delay_seconds, 5.0) * (
                    2 ** (self.consecutive_errors - 1)
                )
                print(
                    f"[backoff] Network error {exc} (error {self.consecutive_errors}/"
                    f"{MAX_CONSECUTIVE_ERRORS}); sleeping {backoff:.1f}s...",
                    file=sys.stderr,
                    flush=True,
                )
                time.sleep(backoff)


def record_batch_adaptive(
    client: MagmaCalculatorClient,
    batch: list[QueryCase],
    recorded_by_id: dict[str, dict[str, Any]],
    save_callback: Any,
    failed_cases: dict[str, str],
) -> None:
    """Execute one batch, splitting cleanly into halves if output approaches 18 KiB."""
    script = render_batch_script(batch)
    output_text, wall = client.execute(script)
    parsed = parse_batch_output(output_text, batch)

    if parsed.needs_split(len(batch)):
        mid = len(batch) // 2
        print(
            f"[split] Batch of {len(batch)} cases produced {parsed.output_bytes} B "
            f"(truncation={parsed.truncation_notice!r}, end_seen={parsed.batch_end_seen}); "
            f"splitting into {mid} + {len(batch) - mid} sub-batches.",
            file=sys.stderr,
            flush=True,
        )
        record_batch_adaptive(
            client, batch[:mid], recorded_by_id, save_callback, failed_cases
        )
        record_batch_adaptive(
            client, batch[mid:], recorded_by_id, save_callback, failed_cases
        )
        return

    if parsed.output_bytes > HARD_OUTPUT_BYTES:
        raise RecorderError(
            f"Single case '{batch[0].id}' exceeded Magma 20 KiB output cap "
            f"({parsed.output_bytes} bytes > {HARD_OUTPUT_BYTES})."
        )
    if parsed.truncation_notice is not None:
        raise RecorderError(
            f"Single case '{batch[0].id}' hit calculator limit: {parsed.truncation_notice}"
        )
    if not parsed.batch_end_seen:
        raise RecorderError(
            f"Batch ending with '{batch[-1].id}' did not reach {BATCH_END_MARKER} "
            "(possible syntax error or abrupt termination)."
        )
    if not parsed.magma_version:
        raise RecorderError(
            "Calculator response did not include a recognizable Magma version banner."
        )

    now_utc = datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")

    for cid, err_msg in parsed.case_errors.items():
        failed_cases[cid] = err_msg

    for cid in parsed.missing_ids:
        failed_cases[cid] = "Missing START/END delimiter markers in Magma output."

    updated = False
    for case in batch:
        if case.id in parsed.results:
            entry: dict[str, Any] = {
                "id": case.id,
                "chapter": case.chapter,
                "module": case.module,
                "query_sha256": case.sha256,
                "magma": case.normalized_magma,
                "stdout": parsed.results[case.id],
                "magma_version": parsed.magma_version,
                "recorded_at": now_utc,
                "wall_seconds": wall,
                "batch_size": len(batch),
                "verified": True,
            }
            if parsed.magma_time_seconds is not None:
                entry["magma_time_seconds"] = parsed.magma_time_seconds
            recorded_by_id[case.id] = entry
            updated = True

    if updated:
        save_callback()


def discover_pillars(
    queries_dir: pathlib.Path,
    golden_dir: pathlib.Path,
    requested: list[str] | None,
    include_golden_only: bool = False,
) -> list[str]:
    if requested:
        return list(dict.fromkeys(requested))
    stems: set[str] = set()
    if queries_dir.is_dir():
        stems.update(p.stem for p in queries_dir.glob("*.json"))
    if include_golden_only and golden_dir.is_dir():
        stems.update(p.stem for p in golden_dir.glob("*.json"))
    return sorted(stems)


def run_dry_run(
    pillars: list[str],
    queries_dir: pathlib.Path,
    golden_dir: pathlib.Path,
    batch_size: int,
    max_input_bytes: int,
    force: bool,
) -> int:
    if not pillars:
        print(f"No query manifests found under {queries_dir}", file=sys.stderr)
        return 1

    total_cases = 0
    total_cached = 0
    total_pending = 0
    total_batches = 0

    for pillar in pillars:
        manifest_path = queries_dir / f"{pillar}.json"
        golden_path = golden_dir / f"{pillar}.json"
        _, _desc, cases = load_query_manifest(manifest_path, max_input_bytes)
        cached_map = load_golden_cache(golden_path)

        pending: list[QueryCase] = []
        cached_count = 0
        for case in cases:
            if not force and is_cache_hit(cached_map.get(case.id), case):
                cached_count += 1
            else:
                pending.append(case)

        batches = partition_batches(pending, batch_size, max_input_bytes) if pending else []
        total_cases += len(cases)
        total_cached += cached_count
        total_pending += len(pending)
        total_batches += len(batches)

        print(
            f"=== DRY-RUN PILLAR: {pillar} "
            f"(total={len(cases)}, cached={cached_count}, pending={len(pending)}, "
            f"batches={len(batches)}, max_input={max_input_bytes} B) ==="
        )
        for bidx, batch in enumerate(batches, start=1):
            script = render_batch_script(batch)
            nbytes = len(script.encode("utf-8"))
            assert nbytes <= max_input_bytes
            print(
                f"--- Batch {bidx}/{len(batches)}: {len(batch)} cases, "
                f"{nbytes}/{max_input_bytes} bytes "
                f"({100.0 * nbytes / max_input_bytes:.1f}% of input cap) ---"
            )
            print(script, end="")

    print(
        f"DRY-RUN OK: pillars={len(pillars)}, total_cases={total_cases}, "
        f"cached={total_cached}, pending={total_pending}, batches={total_batches}, "
        "http_requests=0"
    )
    return 0


def run_verify_cache(
    pillars: list[str],
    queries_dir: pathlib.Path,
    golden_dir: pathlib.Path,
    max_input_bytes: int,
    strict: bool,
) -> int:
    if not pillars:
        print(
            f"VERIFY-CACHE OK: no manifests or golden JSON files found under "
            f"{queries_dir} / {golden_dir}"
        )
        return 0

    errors: list[str] = []
    manifests_ok = 0
    goldens_ok = 0
    total_cases = 0
    total_recorded = 0

    for pillar in pillars:
        manifest_path = queries_dir / f"{pillar}.json"
        golden_path = golden_dir / f"{pillar}.json"

        try:
            _, _desc, manifest_cases = load_query_manifest(manifest_path, max_input_bytes)
        except RecorderError as exc:
            errors.append(str(exc))
            continue

        manifests_ok += 1
        total_cases += len(manifest_cases)
        manifest_by_id = {c.id: c for c in manifest_cases}
        manifest_order = {c.id: idx for idx, c in enumerate(manifest_cases)}

        if not golden_path.is_file():
            if strict:
                errors.append(
                    f"Pillar '{pillar}': missing golden fixture {golden_path} "
                    f"({len(manifest_cases)} unrecorded cases)"
                )
            else:
                print(
                    f"[verify] {pillar}: manifest valid ({len(manifest_cases)} cases); "
                    f"no golden file yet ({golden_path.name} unrecorded)"
                )
            continue

        pillar_errors: list[str] = []
        try:
            raw_text = golden_path.read_text(encoding="utf-8")
            golden_data = json.loads(raw_text)
        except (OSError, json.JSONDecodeError) as exc:
            errors.append(f"Golden fixture {golden_path}: invalid JSON ({exc})")
            continue

        if raw_text != serialize_json(golden_data):
            pillar_errors.append(
                f"{golden_path}: non-deterministic JSON formatting "
                "(expected 2-space ASCII indentation with trailing newline)"
            )

        if not isinstance(golden_data, dict):
            pillar_errors.append(f"{golden_path}: root must be a JSON object")
            errors.extend(pillar_errors)
            continue

        if golden_data.get("schema_version") != SCHEMA_VERSION:
            pillar_errors.append(
                f"{golden_path}: schema_version={golden_data.get('schema_version')!r} "
                f"(expected {SCHEMA_VERSION})"
            )
        if golden_data.get("pillar") != pillar:
            pillar_errors.append(
                f"{golden_path}: pillar={golden_data.get('pillar')!r} "
                f"(expected {pillar!r})"
            )
        if not isinstance(golden_data.get("source"), str) or not golden_data["source"]:
            pillar_errors.append(f"{golden_path}: missing non-empty 'source' URL")

        gcases = golden_data.get("cases")
        if not isinstance(gcases, list):
            pillar_errors.append(f"{golden_path}: 'cases' must be a list")
            errors.extend(pillar_errors)
            continue

        seen_gids: set[str] = set()
        last_order = -1
        for idx, gcase in enumerate(gcases):
            if not isinstance(gcase, dict):
                pillar_errors.append(f"{golden_path}: cases[{idx}] must be an object")
                continue
            cid = gcase.get("id")
            if not isinstance(cid, str) or cid not in manifest_by_id:
                pillar_errors.append(
                    f"{golden_path}: orphan or invalid case id {cid!r} "
                    f"(not in {manifest_path.name})"
                )
                continue
            if cid in seen_gids:
                pillar_errors.append(f"{golden_path}: duplicate case id '{cid}'")
                continue
            seen_gids.add(cid)

            order_pos = manifest_order[cid]
            if order_pos < last_order:
                pillar_errors.append(
                    f"{golden_path}: case '{cid}' is out of deterministic manifest order"
                )
            last_order = order_pos

            mcase = manifest_by_id[cid]
            gsha = gcase.get("query_sha256")
            if not isinstance(gsha, str) or not SHA256_RE.match(gsha):
                pillar_errors.append(
                    f"{golden_path}: case '{cid}' has invalid query_sha256={gsha!r}"
                )
            elif gsha != mcase.sha256:
                pillar_errors.append(
                    f"{golden_path}: case '{cid}' query_sha256 mismatch "
                    f"(golden={gsha[:12]}..., manifest={mcase.sha256[:12]}...)"
                )

            gmagma = gcase.get("magma")
            if not isinstance(gmagma, str) or normalize_query(gmagma) != mcase.normalized_magma:
                pillar_errors.append(
                    f"{golden_path}: case '{cid}' magma text differs from manifest"
                )

            if gcase.get("verified") is not True:
                pillar_errors.append(
                    f"{golden_path}: case '{cid}' is not marked verified=true"
                )

            stdout = gcase.get("stdout")
            if not isinstance(stdout, str):
                pillar_errors.append(f"{golden_path}: case '{cid}' stdout must be a string")
            elif len(stdout.encode("utf-8")) > HARD_OUTPUT_BYTES:
                pillar_errors.append(
                    f"{golden_path}: case '{cid}' stdout exceeds {HARD_OUTPUT_BYTES} bytes"
                )

            mver = gcase.get("magma_version")
            if not isinstance(mver, str) or not MAGMA_VERSION_RE.search(mver):
                pillar_errors.append(
                    f"{golden_path}: case '{cid}' invalid magma_version={mver!r}"
                )

            rec_at = gcase.get("recorded_at")
            if not isinstance(rec_at, str) or not rec_at:
                pillar_errors.append(f"{golden_path}: case '{cid}' missing recorded_at")

            wall = gcase.get("wall_seconds")
            if not isinstance(wall, (int, float)) or isinstance(wall, bool) or wall < 0:
                pillar_errors.append(
                    f"{golden_path}: case '{cid}' invalid wall_seconds={wall!r}"
                )

        unrecorded = len(manifest_cases) - len(seen_gids)
        if strict and unrecorded > 0:
            pillar_errors.append(
                f"{golden_path}: {unrecorded}/{len(manifest_cases)} manifest cases unrecorded"
            )

        if pillar_errors:
            errors.extend(pillar_errors)
        else:
            goldens_ok += 1
            total_recorded += len(seen_gids)
            print(
                f"[verify] {pillar}: OK (recorded={len(seen_gids)}/{len(manifest_cases)}, "
                f"unrecorded={unrecorded})"
            )

    if errors:
        print("VERIFY-CACHE FAILED:", file=sys.stderr)
        for err in errors:
            print(f"  - {err}", file=sys.stderr)
        return 1

    print(
        f"VERIFY-CACHE OK: manifests={manifests_ok}, golden_files={goldens_ok}, "
        f"recorded_cases={total_recorded}/{total_cases}"
    )
    return 0


def run_record(
    pillars: list[str],
    queries_dir: pathlib.Path,
    golden_dir: pathlib.Path,
    endpoint: str,
    batch_size: int,
    delay_seconds: float,
    timeout_seconds: float,
    max_input_bytes: int,
    lock_path: pathlib.Path,
    force: bool,
) -> int:
    if not pillars:
        print(f"No query manifests found under {queries_dir}", file=sys.stderr)
        return 1

    # Validate all manifests and compute pending work before acquiring lock or network.
    work_plan: list[tuple[str, list[QueryCase], dict[str, dict[str, Any]], list[list[QueryCase]]]] = []
    total_pending = 0
    for pillar in pillars:
        manifest_path = queries_dir / f"{pillar}.json"
        golden_path = golden_dir / f"{pillar}.json"
        _, _desc, manifest_cases = load_query_manifest(manifest_path, max_input_bytes)
        cached_map = load_golden_cache(golden_path)
        pending = [
            c for c in manifest_cases if force or not is_cache_hit(cached_map.get(c.id), c)
        ]
        batches = partition_batches(pending, batch_size, max_input_bytes) if pending else []
        total_pending += len(pending)
        work_plan.append((pillar, manifest_cases, cached_map, batches))

    if total_pending == 0:
        print("All requested cases already have verified SHA-256 cached golden outputs; 0 HTTP requests sent.")
        return 0

    failed_cases: dict[str, str] = {}
    with SingleFlightLock(lock_path) as lock:
        client = MagmaCalculatorClient(
            endpoint=endpoint,
            delay_seconds=delay_seconds,
            timeout_seconds=timeout_seconds,
            max_input_bytes=max_input_bytes,
            lock=lock,
        )
        for pillar, manifest_cases, recorded_by_id, batches in work_plan:
            if not batches:
                print(f"[record] {pillar}: all {len(manifest_cases)} cases already cached.")
                continue
            golden_path = golden_dir / f"{pillar}.json"

            def _save(
                p: str = pillar,
                mc: list[QueryCase] = manifest_cases,
                rb: dict[str, dict[str, Any]] = recorded_by_id,
                gp: pathlib.Path = golden_path,
            ) -> None:
                doc = build_golden_document(p, endpoint, mc, rb)
                atomic_write_text(gp, serialize_json(doc))

            print(
                f"[record] {pillar}: {sum(len(b) for b in batches)} pending cases in "
                f"{len(batches)} batch(es) (delay={delay_seconds:.1f}s, max_concurrency=1)"
            )
            for bidx, batch in enumerate(batches, start=1):
                print(
                    f"[record] {pillar}: batch {bidx}/{len(batches)} ({len(batch)} cases)...",
                    flush=True,
                )
                record_batch_adaptive(
                    client, batch, recorded_by_id, _save, failed_cases
                )

    if failed_cases:
        print("RECORDING COMPLETED WITH CASE ERRORS:", file=sys.stderr)
        for cid, msg in failed_cases.items():
            print(f"  - {cid}: {msg}", file=sys.stderr)
        return 1

    print(f"RECORDING OK: all pending cases verified and saved to {golden_dir}")
    return 0


def build_arg_parser() -> argparse.ArgumentParser:
    root = repo_root_from_script()
    parser = argparse.ArgumentParser(
        description=(
            "Polite sequential Magma V2.30 offline golden-vector recorder "
            "(strictly max_concurrency=1, SHA-256 cached)."
        )
    )
    parser.add_argument(
        "--pillar",
        action="append",
        help="Pillar manifest name (e.g. pillar0). Repeat for multiple; omit for all.",
    )
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument(
        "--dry-run",
        action="store_true",
        help="Generate and print batched Magma scripts and size checks with zero HTTP traffic.",
    )
    mode.add_argument(
        "--verify-cache",
        action="store_true",
        help="Verify query manifests and golden JSON files are valid, deterministic, and matching offline.",
    )
    parser.add_argument(
        "--strict",
        action="store_true",
        help="With --verify-cache, also fail if any manifest case lacks a golden entry.",
    )
    parser.add_argument(
        "--force",
        action="store_true",
        help="Re-record even cases whose query_sha256 already has a verified golden entry.",
    )
    parser.add_argument(
        "--batch-size",
        type=int,
        default=DEFAULT_BATCH_SIZE,
        help=f"Max cases per Magma request (default {DEFAULT_BATCH_SIZE}, max {MAX_BATCH_SIZE}).",
    )
    parser.add_argument(
        "--delay",
        type=float,
        default=DEFAULT_DELAY_SECONDS,
        help=f"Polite pause in seconds between consecutive HTTP requests (default {DEFAULT_DELAY_SECONDS}, min {MIN_DELAY_SECONDS}).",
    )
    parser.add_argument(
        "--timeout",
        type=float,
        default=DEFAULT_TIMEOUT_SECONDS,
        help=f"Per-request HTTP timeout in seconds (default {DEFAULT_TIMEOUT_SECONDS}).",
    )
    parser.add_argument(
        "--max-input-bytes",
        type=int,
        default=MAX_INPUT_BYTES,
        help=f"Hard UTF-8 input byte cap per request (default/max {MAX_INPUT_BYTES}).",
    )
    parser.add_argument(
        "--endpoint",
        default=DEFAULT_ENDPOINT,
        help=f"Magma online calculator endpoint (default {DEFAULT_ENDPOINT}).",
    )
    parser.add_argument(
        "--queries-dir",
        type=pathlib.Path,
        default=root / "tests" / "external" / "magma" / "queries",
        help="Directory containing <pillar>.json query manifests.",
    )
    parser.add_argument(
        "--golden-dir",
        type=pathlib.Path,
        default=root / "tests" / "external" / "magma" / "golden",
        help="Directory containing committed <pillar>.json golden fixtures.",
    )
    parser.add_argument(
        "--lock-file",
        type=pathlib.Path,
        default=DEFAULT_LOCK_PATH,
        help=f"Single-flight flock path (default {DEFAULT_LOCK_PATH}).",
    )
    return parser


def main(argv: list[str] | None = None) -> int:
    parser = build_arg_parser()
    args = parser.parse_args(argv)

    try:
        if not (1 <= args.batch_size <= MAX_BATCH_SIZE):
            raise RecorderError(
                f"--batch-size must be between 1 and {MAX_BATCH_SIZE} (got {args.batch_size})"
            )
        if not (1 <= args.max_input_bytes <= MAX_INPUT_BYTES):
            raise RecorderError(
                f"--max-input-bytes must be between 1 and {MAX_INPUT_BYTES} "
                f"(got {args.max_input_bytes})"
            )
        if args.delay < MIN_DELAY_SECONDS:
            raise RecorderError(
                f"--delay must be >= {MIN_DELAY_SECONDS} seconds (got {args.delay})"
            )

        if args.verify_cache:
            pillars = discover_pillars(
                args.queries_dir,
                args.golden_dir,
                args.pillar,
                include_golden_only=True,
            )
            return run_verify_cache(
                pillars=pillars,
                queries_dir=args.queries_dir,
                golden_dir=args.golden_dir,
                max_input_bytes=args.max_input_bytes,
                strict=args.strict,
            )

        pillars = discover_pillars(
            args.queries_dir,
            args.golden_dir,
            args.pillar,
            include_golden_only=False,
        )

        if args.dry_run:
            return run_dry_run(
                pillars=pillars,
                queries_dir=args.queries_dir,
                golden_dir=args.golden_dir,
                batch_size=args.batch_size,
                max_input_bytes=args.max_input_bytes,
                force=args.force,
            )

        return run_record(
            pillars=pillars,
            queries_dir=args.queries_dir,
            golden_dir=args.golden_dir,
            endpoint=args.endpoint,
            batch_size=args.batch_size,
            delay_seconds=args.delay,
            timeout_seconds=args.timeout,
            max_input_bytes=args.max_input_bytes,
            lock_path=args.lock_file,
            force=args.force,
        )
    except RecorderError as exc:
        print(f"ERROR: {exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
