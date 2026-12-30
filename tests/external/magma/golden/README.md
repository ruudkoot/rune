# Magma V2.30 Offline Golden Fixtures (`tests/external/magma/golden/`)

Committed golden-vector outputs recorded from the public Magma V2.30 online
calculator (`https://magma-maths.org/calc/`) by the manual developer tool
`scripts/record-magma-golden.py` and replayed 100% offline by
`bin/rune-external magmaconf` (Tier 6 of `docs/plans/math/magma/compat-oracle.md`
and `D11` of `docs/plans/math/magma.md`).

`make check`, `bin/rune-test`, and `bin/rune-external magmaconf` NEVER contact
`https://magma-maths.org/calc/`. All test runs stay strictly offline.

---

## Directory Layout

- `tests/external/magma/queries/<pillar>.json` -- hand-authored Magma V2.30
  query manifests (one JSON file per pillar: `pillar0`, `groups`,
  `algebras-rep`, `lie`, `commalg`, `fields-local`, `geometry`, `arith-mod`,
  `discrete`).
- `tests/external/magma/golden/<pillar>.json` -- deterministic recorded golden
  outputs committed alongside the manifests and indexed by `query_sha256`.

---

## Query Manifest Schema (`tests/external/magma/queries/<pillar>.json`)

```json
{
  "schema_version": 1,
  "pillar": "pillar0",
  "description": "Human-readable description of this pillar manifest.",
  "cases": [
    {
      "id": "p0.nearfield.dickson_9",
      "chapter": "H23",
      "module": "NearField",
      "description": "Dickson nearfield DN(3, 2) order, kernel, and distributivity checks.",
      "magma": "N := DicksonNearfield(3, 2);\nprintf \"order=%o\\n\", #N;",
      "tags": ["pillar0", "nearfield"]
    }
  ]
}
```

### Field rules

- `schema_version` (required, integer): must be `1`.
- `pillar` (required, string): must match the filename stem (`<pillar>`).
- `description` (optional, string): summary of the pillar manifest.
- `cases` (required, non-empty array):
  - `id` (required, string): unique within the pillar, matching
    `^[A-Za-z0-9._-]+$`.
  - `magma` (required, non-empty string): Magma V2.30 statements executed inside
    an isolated `procedure` body (so use explicit `print` or `printf`, not bare
    top-level expressions). Must not contain reserved delimiter strings
    (`===RUNE_CASE_*` or `===RUNE_BATCH_END===`).
  - `chapter` (optional, string): Magma V2.30 Handbook chapter id (e.g. `"H23"`).
  - `module` (optional, string): primary Rune Layer 1 module name.
  - `description` (optional, string): brief test description.
  - `tags` (optional, array of strings): domain filter tags.

### Content-Addressed `query_sha256`

Before hashing, a case's `magma` field is normalized by replacing `\r\n` and
`\r` with `\n` and stripping leading/trailing whitespace:

```text
query_sha256 = sha256(utf8(normalize(magma))).hexdigest()
```

Unchanged queries keep the exact same `query_sha256` and are NEVER re-sent over
the network unless `--force` is explicitly supplied.

---

## Committed Golden Fixture Schema (`tests/external/magma/golden/<pillar>.json`)

```json
{
  "schema_version": 1,
  "pillar": "pillar0",
  "source": "https://magma-maths.org/calc/",
  "recorder_version": 1,
  "cases": [
    {
      "id": "p0.nearfield.dickson_9",
      "chapter": "H23",
      "module": "NearField",
      "query_sha256": "0123456789abcdef...",
      "magma": "N := DicksonNearfield(3, 2);\nprintf \"order=%o\\n\", #N;",
      "stdout": "order=9",
      "magma_version": "Magma V2.30-2",
      "recorded_at": "2026-12-29T18:30:00Z",
      "wall_seconds": 0.412,
      "batch_size": 14,
      "verified": true,
      "magma_time_seconds": 0.04
    }
  ]
}
```

### Field rules & determinism

- Files are serialized canonically with 2-space ASCII JSON indentation
  (`ensure_ascii=True`) and a single trailing newline.
- `cases` appear strictly in the order of the corresponding query manifest.
- Existing verified entries whose `query_sha256` still matches the manifest are
  preserved verbatim on incremental updates (zero churn in git diffs).
- `magma_time_seconds` is included when reported in Magma's `Total time:`
  footer.
- `verified` is only set to `true` after verifying the Magma version banner,
  non-truncation (`<= 20 KiB` and `===RUNE_BATCH_END===` present), and clean
  per-case `===RUNE_CASE_START:<id>===` ... `===RUNE_CASE_END:<id>===`
  delimiters with zero `===RUNE_CASE_ERROR:<id>===` markers.

---

## Usage Examples

All commands use Python 3's standard library only (zero third-party `pip`
dependencies):

```bash
# 1. Inspect generated batched Magma scripts and size checks offline (0 HTTP requests)
python3 scripts/record-magma-golden.py --dry-run --pillar pillar0

# 2. Verify all query manifests and committed golden fixtures offline
python3 scripts/record-magma-golden.py --verify-cache

# 3. Strict offline check (fails if any manifest case lacks a recorded golden entry)
python3 scripts/record-magma-golden.py --verify-cache --strict --pillar pillar0

# 4. Record only new/changed cases for one pillar (polite sequential, default 3.5s delay)
python3 scripts/record-magma-golden.py --pillar pillar0

# 5. Customize batch size (1..40) or polite delay (>= 3.0s)
python3 scripts/record-magma-golden.py --pillar pillar0 --batch-size 20 --delay 4.0

# 6. Force re-recording all cases of a pillar (e.g. after a major Magma V2.3x upgrade)
python3 scripts/record-magma-golden.py --pillar pillar0 --force
```

---

## Politeness & Calculator Safety Rules

`https://magma-maths.org/calc/` is a shared free academic service with strict
limits (5 min CPU, 640 MiB RAM, 50 KiB input, 20 KiB output). The recorder
enforces these rules unconditionally:

1. **Strict single-flight concurrency (`max_concurrency = 1`):** Enforced across
   processes via `fcntl.flock` on `~/.cache/rune-magma-calc.lock`, which also
   persists the timestamp of the last request so back-to-back runs still honor
   the pause.
2. **Polite rate throttling & backoff:** Default `3.5 s` pause between
   consecutive HTTP requests (hard minimum `3.0 s`), exponential backoff on HTTP
   `429`/`5xx` or transient network errors (honoring `Retry-After`), and hard
   abort after 3 consecutive errors.
3. **Pre-flight input cap (`<= 45,000` bytes):** Checked before any HTTP call;
   batches pack up to `--batch-size` (default `20`, max `40`) cases per single
   request while staying strictly under 45,000 UTF-8 bytes.
4. **Adaptive output cap (`<= 20 KiB`, split at `18 KiB`):** Each case runs
   inside an isolated `procedure` with `SetColumns(0)` and `SetSeed(1)`. If a
   batch response reaches `18 KiB` or shows truncation, the batch splits cleanly
   into smaller sub-batches automatically rather than losing data.
5. **Never run in CI:** Recording is strictly manual when adding or updating
   manifest cases; CI and local test suites only read the committed JSON
   fixtures offline.
