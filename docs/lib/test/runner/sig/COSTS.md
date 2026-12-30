# signature COSTS

[Running tests](../README.md) &rsaquo; Testing &rsaquo; **COSTS**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 16 of 16 entries documented |
| Tests | not listed |
| Source | [lib/test/runner/costs\_sig.sml](../../../../../lib/test/runner/costs_sig.sml) |

## Synopsis

```sml
signature COSTS
structure Costs :> COSTS
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Costs`](../str/Costs.md) | What a run cost: its events read back, summed per suite and per tag, its critical path, and its tests held to the limits. | [lib/test/runner/costs.sml](../../../../../lib/test/runner/costs.sml) |

Cost breakdown, critical path, and CPU-limit checks over test run events
(docs/plans/testing/testing-time.md, M2 and D10; docs/testing.md, What a run cost).

Reads a run's events.jsonl to sum CPU and wall time per suite, per
component, and per tag, compute the critical path, and report tests that
exceed CPU limits.

A run's events, the file events.jsonl in its directory, are a line of
JSON for each test that ended: its path, its verdict, its times, and
its suite and tags ([`Report.test`](../sig/REPORT.md#val-test)). The
events of a run made before they carried a suite and tags have neither,
and the inventory of today gives them, for the tests it still has. The
tests a test waits for are always the inventory's.

The limits are on a test's CPU, user and system together (D10): a test
of the level `milestone` of 10 s or more says why, with a tag
`slow:REASON`; no test of `milestone` takes 60 s or more; no test of
`quick` takes 5 s or more (D1: the level is a smoke test of under a
minute); and a test of 300 s or more is in neither `quick` nor
`milestone`. They are reported and fail nothing, since a test's CPU
depends on the machine and its load.

## Contents

[The limits](#the-limits) &middot;
[The reports](#the-reports)

## Interface

<pre>
signature COSTS =
sig
  val <a href="#val-suite">suite</a> : {<a href="#fld-suite.path">path</a> : string, <a href="#fld-suite.tags">tags</a> : string list} -&gt; string
  val <a href="#val-reason">reason</a> : string list -&gt; string option
  type <a href="#type-event">event</a> = {<a href="#fld-event.path">path</a> : string, <a href="#fld-event.verdict">verdict</a> : string, <a href="#fld-event.wall">wall</a> : real, <a href="#fld-event.cpu">cpu</a> : real, <a href="#fld-event.suite">suite</a> : string option,
                <a href="#fld-event.tags">tags</a> : string list option}
  val <a href="#val-event">event</a> : string -&gt; event option
  val <a href="#val-find">find</a> : {<a href="#fld-find.out">out</a> : string, <a href="#fld-find.run">run</a> : string option} -&gt; string
  type <a href="#type-test">test</a> = {<a href="#fld-test.path">path</a> : string, <a href="#fld-test.verdict">verdict</a> : string, <a href="#fld-test.wall">wall</a> : real, <a href="#fld-test.cpu">cpu</a> : real, <a href="#fld-test.suite">suite</a> : string,
               <a href="#fld-test.tags">tags</a> : string list option, <a href="#fld-test.after">after</a> : string list}
  val <a href="#val-read">read</a> : {<a href="#fld-read.events">events</a> : string, <a href="#fld-read.inventory">inventory</a> : string -&gt; {tags : string list, after : string list} option}
             -&gt; {tests : test list, inventoried : int}
  type <a href="#type-total">total</a> = {<a href="#fld-total.name">name</a> : string, <a href="#fld-total.tests">tests</a> : int, <a href="#fld-total.cpu">cpu</a> : real, <a href="#fld-total.wall">wall</a> : real}
  val <a href="#val-bysuite">bySuite</a> : test list -&gt; total list
  val <a href="#val-bytag">byTag</a> : test list -&gt; total list
  val <a href="#val-bycomponent">byComponent</a> : test list -&gt; total list
  val <a href="#val-criticalpath">criticalPath</a> : test list -&gt; {<a href="#fld-criticalpath.wall">wall</a> : real, <a href="#fld-criticalpath.tests">tests</a> : string list}
  datatype <a href="#type-breach">breach</a> =
      <a href="#con-night">Night</a>
    | <a href="#con-most">Most</a>
    | <a href="#con-quick">Quick</a>
    | <a href="#con-unexplained">Unexplained</a>
    | <a href="#con-unknown">Unknown</a>
  val <a href="#val-breach">breach</a> : test -&gt; breach option
  val <a href="#val-stats">stats</a> : {<a href="#fld-stats.events">events</a> : string, <a href="#fld-stats.read">read</a> : {tests : test list, inventoried : int}, <a href="#fld-stats.tsv">tsv</a> : bool} -&gt; string
  val <a href="#val-slow">slow</a> : {<a href="#fld-slow.events">events</a> : string, <a href="#fld-slow.read">read</a> : {tests : test list, inventoried : int}, <a href="#fld-slow.over">over</a> : real option, <a href="#fld-slow.tsv">tsv</a> : bool} -&gt; string
end
</pre>

### <a name="val-suite"></a>`suite`

```sml
val suite : {path : string, tags : string list} -> string
```

`suite {path, tags}` is the suite of the test of `path` and `tags`:
what its tag `suite:NAME` names, or else the first part of its path.

**Example** `suite {path = "lang/stack/rt.gc", tags = ["check"]} = "lang"`

**Example** `suite {path = "hs/simplify/lazy/x", tags = ["suite:hs/simplify"]} = "hs/simplify"`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-suite.path"></a>`path` | `string` |  |
| <a name="fld-suite.tags"></a>`tags` | `string list` |  |

### <a name="val-reason"></a>`reason`

```sml
val reason : string list -> string option
```

`reason tags` is why a test with the tags `tags` is slow: the text of
its tag `slow:REASON`, or `NONE` when it has none.

**Example** `reason ["check", "slow:it compiles every program"] = SOME "it compiles every program"`

### <a name="type-event"></a>`event`

```sml
type event = {path : string, verdict : string, wall : real, cpu : real, suite : string option,
              tags : string list option}
```

A test as a line of a run's events says: its path, its verdict and its
times, and its suite and tags where the line has them.

`cpu` is the user and system time of the test's processes; the times
are in seconds.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-event.path"></a>`path` | `string` |  |
| <a name="fld-event.verdict"></a>`verdict` | `string` |  |
| <a name="fld-event.wall"></a>`wall` | `real` |  |
| <a name="fld-event.cpu"></a>`cpu` | `real` |  |
| <a name="fld-event.suite"></a>`suite` | `string option` |  |
| <a name="fld-event.tags"></a>`tags` | `string list option` |  |

### <a name="val-event"></a>`event`

```sml
val event : string -> event option
```

`event line` is the event of `line`, a line of a run's events, or
`NONE` when it is not one.

**Example** `Option.map #path (event "{\"path\":\"a/b\",\"verdict\":\"PASS\",\"wall\":2.0,\"user\":1.5,\"system\":0.5}") = SOME "a/b"`

**Example** `not (isSome (event "{\"verdict\":\"PASS\"}"))`

### <a name="val-find"></a>`find`

```sml
val find : {out : string, run : string option} -> string
```

`find {out, run}` is the file of the events of the run `run`, or of
the last run under the directory of runs `out` that has ended.

`run` is a file of events, a run's directory, or the name of a
directory under `out`. A run has ended when its summary is written
(the file summary.md), whether it passed, failed or was interrupted.

**Raises** [`Fail`](../../../basis/sig/GENERAL.md#exn-fail) when there is no such run.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-find.out"></a>`out` | `string` |  |
| <a name="fld-find.run"></a>`run` | `string option` |  |

### <a name="type-test"></a>`test`

```sml
type test = {path : string, verdict : string, wall : real, cpu : real, suite : string,
             tags : string list option, after : string list}
```

A test of a run with what is known of it: its event's path, verdict
and times, its suite, its tags, and the tests it waits for.

The suite and tags are the event's, or the inventory's where the
event has none; `tags` is `NONE` when neither knows the test. `after`
is the inventory's.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-test.path"></a>`path` | `string` |  |
| <a name="fld-test.verdict"></a>`verdict` | `string` |  |
| <a name="fld-test.wall"></a>`wall` | `real` |  |
| <a name="fld-test.cpu"></a>`cpu` | `real` |  |
| <a name="fld-test.suite"></a>`suite` | `string` |  |
| <a name="fld-test.tags"></a>`tags` | `string list option` |  |
| <a name="fld-test.after"></a>`after` | `string list` |  |

### <a name="val-read"></a>`read`

```sml
val read : {events : string, inventory : string -> {tags : string list, after : string list} option}
           -> {tests : test list, inventoried : int}
```

`read {events, inventory}` is the tests of the file of events
`events`, in its order, and how many of them took their tags from
`inventory`.

`inventory path` is the tags and the edges of the test of `path`, or
`NONE` for a test it does not have. A line that is not an event is
passed over.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-read.events"></a>`events` | `string` |  |
| <a name="fld-read.inventory"></a>`inventory` | `string -> {tags : string list, after : string list} option` |  |

### <a name="type-total"></a>`total`

```sml
type total = {name : string, tests : int, cpu : real, wall : real}
```

A group of tests and what they cost: how many, their CPU and the sum
of their walls, in seconds.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-total.name"></a>`name` | `string` |  |
| <a name="fld-total.tests"></a>`tests` | `int` |  |
| <a name="fld-total.cpu"></a>`cpu` | `real` |  |
| <a name="fld-total.wall"></a>`wall` | `real` |  |

### <a name="val-bysuite"></a>`bySuite`

```sml
val bySuite : test list -> total list
```

`bySuite tests` is the cost of each suite of `tests`, the most CPU
first.

**Example** `List.map #name (bySuite [{path = "a/x", verdict = "PASS", wall = 1.0, cpu = 1.0, suite = "a", tags = SOME [], after = []}, {path = "b/y", verdict = "PASS", wall = 1.0, cpu = 3.0, suite = "b", tags = SOME [], after = []}]) = ["b", "a"]`

### <a name="val-bytag"></a>`byTag`

```sml
val byTag : test list -> total list
```

`byTag tests` is the cost of each tag of `tests` but its components,
the most CPU first.

A test counts under each of its tags, under `(none)` when it has none
and under `(unknown)` when its tags are not known.

### <a name="val-bycomponent"></a>`byComponent`

```sml
val byComponent : test list -> total list
```

`byComponent tests` is the cost of each component of `tests`, the
most CPU first.

A test counts under each component its tags name ([`Components.ofTags`](../sig/COMPONENTS.md#val-oftags)),
under `(none)` when they name none and under `(unknown)` when its tags
are not known.

### <a name="val-criticalpath"></a>`criticalPath`

```sml
val criticalPath : test list -> {wall : real, tests : string list}
```

`criticalPath tests` is the longest chain of `tests` through the
tests each waits for, by their walls: its wall and its tests, the
first first.

It is what the run could not take less than with every processor it
wanted. A test waits only for the tests of `tests`.

**Example** `#tests (criticalPath [{path = "a", verdict = "PASS", wall = 2.0, cpu = 2.0, suite = "a", tags = SOME [], after = []}, {path = "b", verdict = "PASS", wall = 3.0, cpu = 3.0, suite = "b", tags = SOME [], after = ["a"]}, {path = "c", verdict = "PASS", wall = 4.0, cpu = 4.0, suite = "c", tags = SOME [], after = []}]) = ["a", "b"]`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-criticalpath.wall"></a>`wall` | `real` |  |
| <a name="fld-criticalpath.tests"></a>`tests` | `string list` |  |

## The limits

### <a name="type-breach"></a>`breach`

```sml
datatype breach =
    Night
  | Most
  | Quick
  | Unexplained
  | Unknown
```

A limit that a test breaks.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-night"></a>`Night` |  | 300 s or more, in `quick` or `milestone` |
| <a name="con-most"></a>`Most` |  | 60 s or more, in `milestone` |
| <a name="con-quick"></a>`Quick` |  | 5 s or more, in `quick` |
| <a name="con-unexplained"></a>`Unexplained` |  | 10 s or more, in `milestone`, without a reason |
| <a name="con-unknown"></a>`Unknown` |  | 10 s or more, its levels not known |

### <a name="val-breach"></a>`breach`

```sml
val breach : test -> breach option
```

`breach t` is the gravest limit that the test `t` breaks, or `NONE`.

A test whose tags are not known is [`Unknown`](#con-unknown) from the least of the
limits on.

**Example** `breach {path = "a", verdict = "PASS", wall = 70.0, cpu = 70.0, suite = "a", tags = SOME ["milestone", "slow:it must"], after = []} = SOME Most`

**Example** `breach {path = "a", verdict = "PASS", wall = 6.0, cpu = 6.0, suite = "a", tags = SOME ["milestone", "quick"], after = []} = SOME Quick`

## The reports

### <a name="val-stats"></a>`stats`

```sml
val stats : {events : string, read : {tests : test list, inventoried : int}, tsv : bool} -> string
```

`stats {events, read, tsv}` is the report of `bin/rune-test stats` on
the run whose events are the file `events`.

`read` is what `read` made of them. The report is the run's CPU and
wall per suite, per component and per tag, with their totals, and its
critical path,
in plain text with aligned columns, or with `tsv` a table of
tab-separated values with a header line.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-stats.events"></a>`events` | `string` |  |
| <a name="fld-stats.read"></a>`read` | `{tests : test list, inventoried : int}` |  |
| <a name="fld-stats.tsv"></a>`tsv` | `bool` |  |

### <a name="val-slow"></a>`slow`

```sml
val slow : {events : string, read : {tests : test list, inventoried : int}, over : real option, tsv : bool} -> string
```

`slow {events, read, over, tsv}` is the report of `bin/rune-test slow`
on the run whose events are the file `events`.

`read` is what `read` made of them. The report is the tests of the
run that break a limit, under the gravest, with the reason each
gives; or with `over` `SOME s` every test of `s` seconds of CPU or
more. It is plain text, or with `tsv` a table of tab-separated
values with a header line.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-slow.events"></a>`events` | `string` |  |
| <a name="fld-slow.read"></a>`read` | `{tests : test list, inventoried : int}` |  |
| <a name="fld-slow.over"></a>`over` | `real option` |  |
| <a name="fld-slow.tsv"></a>`tsv` | `bool` |  |

---

<sub>Generated by runedoc from lib/test/runner/costs\_sig.sml; do not edit.</sub>
