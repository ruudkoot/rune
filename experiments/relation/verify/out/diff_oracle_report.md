# Differential Oracle Verification Report (`M10`)

- **Python:** `3.12.3`
- **sqlite3:** `3.45.1`
- **numpy:** `1.26.4`
- **scipy:** `1.11.4`
- **Tolerances:** `relTol = 1e-09`, `absTol = 1e-12`
- **Oracle Workloads Verified:** `25` (`uc01_ra, uc01_semijoin, uc01_antijoin, uc01_setops, uc01_divide, uc02_q1, uc02_q3, uc02_q5, uc02_q9, uc02_q21, uc04_etl, uc04_describe, uc04_pivot, uc04_melt, uc04_explode, uc05_asof, uc05_ohlcv, uc05_window, uc06_triangles, uc06_4cliques, uc06_diamonds, uc06_reach, uc12a_roundtrip, uc12b_pushdown, uc12b_hybrid`)
- **Total Comparisons:** `225/225` passed (`0` failed)

## Per-Variant Summary (`V1`–`V9`)

| Variant | Passed | Total | Max Rel Error | Notes |
|---|---:|---:|---:|---|
| `V1` | 25 | 25 | 4.399e-12 | all parity workloads |
| `V2` | 25 | 25 | 4.399e-12 | all parity workloads |
| `V3` | 25 | 25 | 4.399e-12 | skipped `uc08_domains` (closed column universe excludes custom ADTs / RealBall / Rational / Term) |
| `V4` | 25 | 25 | 4.399e-12 | all parity workloads |
| `V5` | 25 | 25 | 4.399e-12 | uc04_explode: column type metadata differs: expected [['itemId', 'int'], ['tag', 'string']], got [['itemId', 'int'], ['tag', 'cell']] |
| `V6` | 25 | 25 | 4.399e-12 | all parity workloads |
| `V7` | 25 | 25 | 4.399e-12 | all parity workloads |
| `V8` | 25 | 25 | 1.041e-10 | all parity workloads |
| `V9` | 25 | 25 | 4.399e-12 | all parity workloads |

## Schema Metadata Notes

- `V5/uc04_explode`: column type metadata differs: expected [['itemId', 'int'], ['tag', 'string']], got [['itemId', 'int'], ['tag', 'cell']] (row data matches oracle 100%)

## Failures

None — 100% agreement across all 9 variants and all 25 oracle workloads.
