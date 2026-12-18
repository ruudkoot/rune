# signature TEST_HISTORY

[Running tests](../README.md) &rsaquo; Testing &rsaquo; **TEST_HISTORY**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 10 of 10 entries documented |
| Tests | not listed |
| Source | [lib/test/runner/history\_sig.sml](../../../../../lib/test/runner/history_sig.sml) |

## Synopsis

```sml
signature TEST_HISTORY
structure TestHistory :> TEST_HISTORY
```

| Implementation |  | Source |
| --- | --- | --- |
| [`TestHistory`](../str/TestHistory.md) | The history of runs: a table by path, read and written as TSV. | [lib/test/runner/history.sml](../../../../../lib/test/runner/history.sml) |

What earlier runs found (docs/plans/unit-testing.md, D13): per test, the
last wall times and verdicts and how often it flipped, in a table of
tab-separated lines that each run rewrites. A fresh tree reads a seed
instead, which only a run of every test may write, since a test missing
from it would look cheap (HOL4's rule).

## Interface

<pre>
signature TEST_HISTORY =
sig
  type <a href="#type-entry">entry</a> = {<a href="#fld-entry.path">path</a> : string, <a href="#fld-entry.walls">walls</a> : real list, <a href="#fld-entry.passed">passed</a> : bool, <a href="#fld-entry.flips">flips</a> : int, <a href="#fld-entry.verdicts">verdicts</a> : bool list}
  type <a href="#type-history">history</a>
  val <a href="#val-empty">empty</a> : history
  val <a href="#val-read">read</a> : string -&gt; history
  val <a href="#val-write">write</a> : string * history -&gt; unit
  val <a href="#val-record">record</a> : history * {<a href="#fld-record.path">path</a> : string, <a href="#fld-record.wall">wall</a> : real, <a href="#fld-record.passed">passed</a> : bool} -&gt; history
  val <a href="#val-cost">cost</a> : history * string -&gt; real option
  val <a href="#val-failedlast">failedLast</a> : history * string -&gt; bool
  val <a href="#val-shaky">shaky</a> : entry -&gt; bool
  val <a href="#val-entries">entries</a> : history -&gt; entry list
end
</pre>

### <a name="type-entry"></a>`entry`

```sml
type entry = {path : string, walls : real list, passed : bool, flips : int, verdicts : bool list}
```

A test's record: its path, its last wall times, its last verdict, how
often its verdict changed, and its last verdicts.

The wall times are in seconds, newest first, at most five, and so are
the verdicts (`true` a pass); `flips` counts every run whose verdict
was not the one before. A file of before the verdicts gives the last
verdict alone.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-entry.path"></a>`path` | `string` |  |
| <a name="fld-entry.walls"></a>`walls` | `real list` |  |
| <a name="fld-entry.passed"></a>`passed` | `bool` |  |
| <a name="fld-entry.flips"></a>`flips` | `int` |  |
| <a name="fld-entry.verdicts"></a>`verdicts` | `bool list` |  |

### <a name="type-history"></a>`history`

```sml
type history
```

A history: the records of the tests, by path.

### <a name="val-empty"></a>`empty`

```sml
val empty : history
```

The empty history.

**Example** `not (isSome (cost (empty, "any")))`

### <a name="val-read"></a>`read`

```sml
val read : string -> history
```

`read file` is the history in `file`, or [`empty`](#val-empty) when there is none.

### <a name="val-write"></a>`write`

```sml
val write : string * history -> unit
```

`write (file, h)` writes `h` to `file`, replacing it.

### <a name="val-record"></a>`record`

```sml
val record : history * {path : string, wall : real, passed : bool} -> history
```

`record (h, {path, wall, passed})` is `h` with the run of a test
added: its wall time and verdict first among their five, and its flips
counted.

**Example** `Real.== (valOf (cost (record (empty, {path = "t", wall = 2.0, passed = true}), "t")), 2.0)`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-record.path"></a>`path` | `string` |  |
| <a name="fld-record.wall"></a>`wall` | `real` |  |
| <a name="fld-record.passed"></a>`passed` | `bool` |  |

### <a name="val-cost"></a>`cost`

```sml
val cost : history * string -> real option
```

`cost (h, path)` is what the test of `path` is expected to take: the
longest of its last wall times, or `NONE` for a test never run.

### <a name="val-failedlast"></a>`failedLast`

```sml
val failedLast : history * string -> bool
```

`failedLast (h, path)` says whether the test of `path` failed the last
time it ran.

**Example** `failedLast (record (empty, {path = "t", wall = 1.0, passed = false}), "t") = true`

### <a name="val-shaky"></a>`shaky`

```sml
val shaky : entry -> bool
```

`shaky e` says whether the test of the record `e` failed the last time
it ran or its verdict changed among its last five runs.

These are the tests that the level quick and `--informed` add: a flip
older than those five runs no longer adds one.

**Example** `not (shaky {path = "t", walls = [], passed = true, flips = 3, verdicts = [true, true, true, true, true]})`

### <a name="val-entries"></a>`entries`

```sml
val entries : history -> entry list
```

`entries h` is every record of `h`, by path.

---

<sub>Generated by runedoc from lib/test/runner/history\_sig.sml; do not edit.</sub>
