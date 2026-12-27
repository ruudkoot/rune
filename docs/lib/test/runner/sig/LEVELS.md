# signature LEVELS

[Running tests](../README.md) &rsaquo; Testing &rsaquo; **LEVELS**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 15 of 15 entries documented |
| Tests | not listed |
| Source | [lib/test/runner/levels\_sig.sml](../../../../../lib/test/runner/levels_sig.sml) |

## Synopsis

```sml
signature LEVELS
structure Levels :> LEVELS
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Levels`](../str/Levels.md) | The levels: milestone within campaign within nightly, by rule, and the milestone's budget. | [lib/test/runner/levels.sml](../../../../../lib/test/runner/levels.sml) |

Rule-based test levels (`milestone`, `campaign`, `nightly`) and CPU budgeting
(docs/plans/testing/testing-time.md, D1, D4, D5 and M4; docs/testing.md, Levels).

Selects `milestone` within `campaign` within `nightly` by inventory rules and
tracks the CPU budget of `milestone`.

- `campaign` is every test of the tags `check` and `nightly` but those
  of `measure` and the hosts' (a test that needs a compiler other than
  Rune's, by the inventory's rule, or waits for a test that does);
- `milestone` is the tests of `campaign` that are of `check` too and
  that the milestone's rule holds: a base of the tests the inventory
  calls always in it, and of those it calls small under the file's
  threshold of CPU; the tests the file names (a catalogued fault's, a
  mutant's catcher, a pair of a program and a way); then the programs
  of the file's order, each with its differential checks and its way,
  as many as the budget leaves; and then, in what still remains, a
  window of the rest that moves with a seed, so that each program comes
  round;
- `nightly` is every test of `check` and `nightly`, the hosts' among
  them.

The file of the levels is lines of fields apart by tabs; a line that
begins with \# and an empty line say nothing:

- `budget CPU` and `threshold CPU`, in seconds;
- `suite NAME BASE_TESTS BASE_CPU TESTS CPU`: the CPU of record of the
  suite's tests in the base, and of its tests of the level `nightly`
  with no line of their own, from whose means a test with no line of
  its own is predicted;
- `slow PATH CPU`: a small test that takes the threshold or more, with
  the tests it waits for outside the base, and so is out of it;
- `cpu PATH CPU`: a test of the level `nightly` of 10 s or more that no
  other line names, predicted by its own CPU;
- `fault PATH CPU IDS`, `catch PATH CPU IDS` and `pair PATH CPU`: a test
  in the level, with why;
- `order PROGRAM CPU` and `rotate PROGRAM CPU`: the programs, first
  first, with the CPU of their checks and way.

The CPU of record is user and system time from the events of runs, as
`bin/rune-test levels --write RUN...` writes them; a prediction is that
CPU, or its suite's mean for a test it does not know.

## Interface

<pre>
signature LEVELS =
sig
  datatype <a href="#type-kind">kind</a> = <a href="#con-always">Always</a> | <a href="#con-small">Small</a> | <a href="#con-check">Check</a> of string | <a href="#con-way">Way</a> of string | <a href="#con-other">Other</a>
  type <a href="#type-rules">rules</a> = {<a href="#fld-rules.kind">kind</a> : string -&gt; kind, <a href="#fld-rules.host">host</a> : {tags : string list, requires : string list} -&gt; bool}
  val <a href="#val-norules">noRules</a> : rules
  type <a href="#type-record">record</a>
  val <a href="#val-empty">empty</a> : record
  val <a href="#val-parse">parse</a> : string -&gt; record
  val <a href="#val-read">read</a> : string -&gt; record
  val <a href="#val-budget">budget</a> : record -&gt; real
  val <a href="#val-threshold">threshold</a> : record -&gt; real
  val <a href="#val-select">select</a> : string -&gt; string
  val <a href="#val-strict">strict</a> : string * string list -&gt; bool
  val <a href="#val-tag">tag</a> : {<a href="#fld-tag.rules">rules</a> : rules, <a href="#fld-tag.record">record</a> : record, <a href="#fld-tag.seed">seed</a> : int, <a href="#fld-tag.after">after</a> : 'a -&gt; string list}
            -&gt; {path : string, meta : Test.meta, leaf : 'a} list -&gt; {path : string, meta : Test.meta, leaf : 'a} list
  val <a href="#val-cost">cost</a> : {<a href="#fld-cost.rules">rules</a> : rules, <a href="#fld-cost.record">record</a> : record, <a href="#fld-cost.after">after</a> : 'a -&gt; string list}
             -&gt; {path : string, meta : Test.meta, leaf : 'a} list -&gt; string -&gt; real
  val <a href="#val-report">report</a> : {<a href="#fld-report.rules">rules</a> : rules, <a href="#fld-report.record">record</a> : record, <a href="#fld-report.seed">seed</a> : int, <a href="#fld-report.after">after</a> : 'a -&gt; string list,
                <a href="#fld-report.tests">tests</a> : {path : string, meta : Test.meta, leaf : 'a} list} -&gt; {text : string, ok : bool}
  val <a href="#val-write">write</a> : {<a href="#fld-write.rules">rules</a> : rules, <a href="#fld-write.record">record</a> : record, <a href="#fld-write.after">after</a> : 'a -&gt; string list,
               <a href="#fld-write.tests">tests</a> : {path : string, meta : Test.meta, leaf : 'a} list, <a href="#fld-write.cpu">cpu</a> : string -&gt; real option, <a href="#fld-write.source">source</a> : string}
              -&gt; {text : string, dropped : string list}
end
</pre>

### <a name="type-kind"></a>`kind`

```sml
datatype kind = Always | Small | Check of string | Way of string | Other
```

What a test is to the rule of the level `milestone`.

`Check p` is a differential check of the program `p`, and `Way p` a
run of `p` that comes with its checks; the base holds [`Always`](#con-always) and
[`Small`](#con-small) (under the threshold), and no [`Other`](#con-other).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-always"></a>`Always` |  |  |
| <a name="con-small"></a>`Small` |  |  |
| <a name="con-check"></a>`Check` | `string` |  |
| <a name="con-way"></a>`Way` | `string` |  |
| <a name="con-other"></a>`Other` |  |  |

### <a name="type-rules"></a>`rules`

```sml
type rules = {kind : string -> kind, host : {tags : string list, requires : string list} -> bool}
```

The inventory's rule: the kind of the test of a path, and whether a
test, by its tags and what it requires, is a host's.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rules.kind"></a>`kind` | `string -> kind` |  |
| <a name="fld-rules.host"></a>`host` | `{tags : string list, requires : string list} -> bool` |  |

### <a name="val-norules"></a>`noRules`

```sml
val noRules : rules
```

[`noRules`](#val-norules) calls every test [`Other`](#con-other) and none a host's.

### <a name="type-record"></a>`record`

```sml
type record
```

A file of the levels, read.

### <a name="val-empty"></a>`empty`

```sml
val empty : record
```

[`empty`](#val-empty) is the file with no line: a budget of 0 s and nothing named.

### <a name="val-parse"></a>`parse`

```sml
val parse : string -> record
```

`parse text` is the file of the lines of `text`.

**Raises** [`Fail`](../../../basis/sig/GENERAL.md#exn-fail) with the line's number when a line is not one of the
file's.

**Example** `Real.== (budget (parse "budget\t11500\n# prose\nthreshold\t5\n"), 11500.0)`

**Example** `Real.== (threshold (parse "budget\t100\nthreshold\t2.5\n"), 2.5)`

### <a name="val-read"></a>`read`

```sml
val read : string -> record
```

`read file` is the file of the levels `file`.

**Raises** [`Fail`](../../../basis/sig/GENERAL.md#exn-fail) when it cannot be read or a line is not one of the
file's.

### <a name="val-budget"></a>`budget`

```sml
val budget : record -> real
```

`budget r` is the CPU in seconds that the level `milestone` may take.

### <a name="val-threshold"></a>`threshold`

```sml
val threshold : record -> real
```

`threshold r` is the CPU in seconds under which a small test is in
the base.

### <a name="val-select"></a>`select`

```sml
val select : string -> string
```

`select name` is the filter of `--level name`: the tag `name`, but
`check` is `campaign` and `check` together, and `nightly` is `check`
and `nightly` together.

`check` was the tier `make check` ran; for a release it selects what
it did and the level `campaign` besides.

**Example** `select "milestone" = "tag:milestone"`

**Example** `select "check" = "tag:campaign | tag:check"`

### <a name="val-strict"></a>`strict`

```sml
val strict : string * string list -> bool
```

`strict (name, tags)` is whether a run of the level `name` makes a
missing capability of a test of `tags` an error, not a skip.

It does for the tests of `check` in the levels `milestone`,
`campaign` and `check`, as `make check` did.

**Example** `strict ("campaign", ["check"]) andalso not (strict ("campaign", ["nightly"]))`

### <a name="val-tag"></a>`tag`

```sml
val tag : {rules : rules, record : record, seed : int, after : 'a -> string list}
          -> {path : string, meta : Test.meta, leaf : 'a} list -> {path : string, meta : Test.meta, leaf : 'a} list
```

`tag {rules, record, seed, after} tests` is `tests`, those of the
level `campaign` tagged `campaign`, those of `milestone` `milestone`,
and the hosts' `flaky`.

A host's test runs once more when it fails, and a pass then is
`FLAKY` (docs/testing.md, Flaky tests); Rune's own never do.

What a test tagged `quick` waits for is tagged `quick` too, since a
run of the level runs it (`lang/test/X`'s compile `compile/stack/X`):
`bin/rune-test levels` counts it, and `slow` holds it to the 5 s.

`seed` picks the window of the programs that rotate: the window of a
seed is the next after that of the seed before. `after leaf` is the
paths of the tests a test waits for: the levels milestone and quick
hold them too, and the milestone's budget pays for them.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tag.rules"></a>`rules` | `rules` |  |
| <a name="fld-tag.record"></a>`record` | `record` |  |
| <a name="fld-tag.seed"></a>`seed` | `int` |  |
| <a name="fld-tag.after"></a>`after` | `'a -> string list` |  |

### <a name="val-cost"></a>`cost`

```sml
val cost : {rules : rules, record : record, after : 'a -> string list}
           -> {path : string, meta : Test.meta, leaf : 'a} list -> string -> real
```

`cost {rules, record, after} tests` is the CPU in seconds the file
predicts of the test of a path among `tests`, and 0 of another path.

It is the test's own line's CPU, or its suite's mean, as the budget of
`milestone` counts it; the shards of a run are balanced by it
([`Shards`](../str/Shards.md)), since it is the same in every job of a workflow, as the
history of each is not.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cost.rules"></a>`rules` | `rules` |  |
| <a name="fld-cost.record"></a>`record` | `record` |  |
| <a name="fld-cost.after"></a>`after` | `'a -> string list` |  |

### <a name="val-report"></a>`report`

```sml
val report : {rules : rules, record : record, seed : int, after : 'a -> string list,
              tests : {path : string, meta : Test.meta, leaf : 'a} list} -> {text : string, ok : bool}
```

`report {rules, record, seed, after, tests}` is the text of
`bin/rune-test levels` and whether the levels hold.

`tests` are tagged by [`tag`](#val-tag). The text gives each level's tests and
predicted CPU, the parts of `milestone` and its window of programs,
and a line `FAIL` for each test of `milestone` not in `campaign`, of
`campaign` not in `nightly`, of `campaign` that waits for one not in
it, each line of the file that names a test or program the level
does not have, and the budget when `milestone` is over it; they hold
when there is none.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-report.rules"></a>`rules` | `rules` |  |
| <a name="fld-report.record"></a>`record` | `record` |  |
| <a name="fld-report.seed"></a>`seed` | `int` |  |
| <a name="fld-report.after"></a>`after` | `'a -> string list` |  |
| <a name="fld-report.tests"></a>`tests` | `{path : string, meta : Test.meta, leaf : 'a} list` |  |

### <a name="val-write"></a>`write`

```sml
val write : {rules : rules, record : record, after : 'a -> string list,
             tests : {path : string, meta : Test.meta, leaf : 'a} list, cpu : string -> real option, source : string}
            -> {text : string, dropped : string list}
```

`write {rules, record, after, tests, cpu, source}` is the file
`record` made anew for `tests`, its CPU of record by `cpu`, and its
lines dropped.

`cpu path` is the CPU in seconds of the test of `path`, or `NONE`
when no run measured it; `source` names the runs in the file's head.
A small test is slow when its CPU, and that of the tests it waits for
(`after`) outside the base, is the threshold or more.
A line that names a test, or a program, no longer of the level is
dropped; the programs that rotate keep their order, and new ones
follow it by name.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-write.rules"></a>`rules` | `rules` |  |
| <a name="fld-write.record"></a>`record` | `record` |  |
| <a name="fld-write.after"></a>`after` | `'a -> string list` |  |
| <a name="fld-write.tests"></a>`tests` | `{path : string, meta : Test.meta, leaf : 'a} list` |  |
| <a name="fld-write.cpu"></a>`cpu` | `string -> real option` |  |
| <a name="fld-write.source"></a>`source` | `string` |  |

---

<sub>Generated by runedoc from lib/test/runner/levels\_sig.sml; do not edit.</sub>
