# signature CLI

[Running tests](../README.md) &rsaquo; Testing &rsaquo; **CLI**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 2 of 2 entries documented |
| Tests | not listed |
| Source | [lib/test/runner/cli\_sig.sml](../../../../../lib/test/runner/cli_sig.sml) |

## Synopsis

```sml
signature CLI
structure Cli :> CLI
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Cli`](../str/Cli.md) | The command line: list, run, explain, stats, slow, components, levels, shards, doctor. | [lib/test/runner/cli.sml](../../../../../lib/test/runner/cli.sml) |

The runner's command line (docs/plans/unit-testing.md, D19):

- `list [FILTER] [--needs]`: the tests, with their tags, and nothing
  run; `--needs` adds the targets each needs made and the capabilities
  it requires;
- `run [FILTER] [--level L] [-j N] [--mem MB] [--keep] [--failed] [--no-build] [--dry-run]`: the tests the filter selects (and the
  level, [`Levels.select`](../sig/LEVELS.md#val-select)), on `N` processors (by default those of the
  machine less its load from outside, and at least half of them) and
  `MB` megabytes, after a make of the targets they need ([`Run.run`](../sig/RUN.md#val-run));
  `--failed` runs the tests that failed last time, `--keep` keeps every
  test's directory, `--accept` writes what the tests printed into their
  golden files ([`Run.accept`](../sig/RUN.md#val-accept)), `--no-build` makes nothing and fails a
  test whose target is missing or out of date (as does a run inside a
  test of such a run in the same tree, `RUNE_TEST_NO_BUILD`), and
  `--dry-run` says which targets the run would make (each up to date or
  not, by [`Run.stale`](../sig/RUN.md#val-stale)) and which tests it would run, skip or fail for a
  capability, and makes and runs nothing;
- `explain PATH`: a test's command, directory and needs: its CPUs and
  memory, pools, edges, capabilities, targets and timeout;
- `stats [RUN] [--tsv]`: what a run cost, per suite, per component and
  per tag, and its critical path ([`Costs.stats`](../sig/COSTS.md#val-stats)), then the flakiest
  tests in the history;
- `slow [RUN] [--over S] [--tsv]`: the tests of a run that break the
  limits on a test's CPU, with their reasons, or every test of `S`
  seconds of CPU or more ([`Costs.slow`](../sig/COSTS.md#val-slow));
- `components [FILTER]`: the paths git tracks and the tests of each
  component, and what is wrong with the map of components
  ([`Components.check`](../sig/COMPONENTS.md#val-check)), a tracked path in no component, a test that
  names none or one the map does not: a line `FAIL` each, and it fails
  when there is one;
- `levels`: each level's tests and predicted CPU, the parts of the
  level milestone, and what is wrong with the levels ([`Levels.report`](../sig/LEVELS.md#val-report)):
  a line `FAIL` each, and it fails when there is one; `levels --write [RUN...]` makes the file of the levels anew, its CPU of record from
  the runs named (the last that has ended when none);
- `shards [FILTER] [--count N]`: the selection in `N` shards (8 by
  default), each shard's tests and predicted CPU, and a line `FAIL` for
  a test not in exactly one shard (a canary in all) and for a shard
  more than 10 % over the mean: it fails when there is one;
- `doctor [FILTER]`: the capabilities the tests require, each probed,
  with how to get those that are missing (it fails when one is).

The levels are `milestone`, `campaign` and `nightly`, besides the tag
`quick` ([`Levels`](../str/Levels.md)): `--level L` keeps the tests of `L`, which is any
tag; `--tier` and `--profile` are its old names, and `check`, the old
tier, is the level campaign and the tag check together. The window of
the level milestone's programs moves with a seed: `--seed N`, or else
the number of commits HEAD has; a run's level, filter, seed and shard
are the first line of its events ([`Report.start`](../sig/REPORT.md#val-start)). A run of the level
milestone, campaign or check fails a test of the tag check whose
capability is missing, as `--strict` fails any; another run skips it.
The make of a run is the one in `MAKE` (the Makefile passes its own),
or `make`; a run that make started (`MAKELEVEL`) prints the command
that runs it without make. For flaky tests
(docs/plans/unit-testing.md, D17): `--repeat N` runs the selection N
times, `--until-fail` until a run fails (at most N times, 100 by
default), and `--under-load` keeps every processor busy beside it.

A filter is the language of [`TestFilter`](../../unit/str/TestFilter.md); two or more of them select
the tests any of them selects. The tests a selected test waits for are
selected with it, and a run runs the tests tagged `always` as well.

The level quick, and `--informed`, add every test that failed last
time or whose verdict changed among its last five runs, by the history
([`TestHistory.shaky`](../sig/TEST_HISTORY.md#val-shaky)).

`--set FILE` keeps, of what is selected, the tests whose paths `FILE`
lists, one to a line (`#` begins a comment line): a set of thousands
that filters would name slowly, such as the coverage guard's milestone
set (docs/testing.md, The coverage guard).

`--component NAME` keeps, of what is selected, the tests of the
component `NAME` (their tags `component:NAME`; several names apart
by commas). `--changed` keeps the tests of the components a change
touched ([`Components.touched`](../sig/COMPONENTS.md#val-touched)): the components of the paths changed
since `HEAD`, in the work tree or not yet known to git; with
`--changed REV`, since the revision `REV`, and with `--changed FILE`,
the paths `FILE` lists, one to a line. A changed path touches as well
the components whose build files' plans reach it ([`Components.users`](../sig/COMPONENTS.md#val-users)),
and a change to a path of the component `build` selects the level
milestone besides its tests. A changed path in no component keeps every test.
`--affected` is `--changed`, and `--since REV` is `--changed REV`.

`--shard I/N` keeps, last, the `I`\-th of `N` shards of the selection
([`Shards.split`](../sig/SHARDS.md#val-split)): each test with the tests it waits for, the shards
balanced by the CPU the file of the levels predicts ([`Levels.cost`](../sig/LEVELS.md#val-cost)),
and the canaries in every one, so that `N` jobs with the same filter
run every test once between them; a run makes first only what its
shard's tests need.

`--root DIR` is the directory of the tree (default `.`), `--out DIR` where
runs go (default `tests/out/r`; `stats` and `slow` read the last run
there that has ended, or the run [`RUN`](../sig/RUN.md) names: its directory, its file
of events, or its name under `--out`), `--history FILE` the history (default
`build/test-history.tsv`). A run ends the program with success when every
test passed, with failure otherwise, and with 2 for a mistake in the
command line.

No words at all is such a mistake: the usage, on the standard error, and
nothing run. So is a word beginning `-` that is none of the options
above. `--help` or `-h`, anywhere, prints the usage and runs nothing.

## Interface

<pre>
signature CLI =
sig
  val <a href="#val-main">main</a> : Run.command Test.tree -&gt; unit
  val <a href="#val-mainwith">mainWith</a> : {<a href="#fld-mainwith.tests">tests</a> : unit -&gt; Run.command Test.tree, <a href="#fld-mainwith.capabilities">capabilities</a> : Requirements.capability list, <a href="#fld-mainwith.quarantine">quarantine</a> : string,
                  <a href="#fld-mainwith.components">components</a> : string, <a href="#fld-mainwith.levels">levels</a> : {file : string, rules : Levels.rules},
                  <a href="#fld-mainwith.forced">forced</a> : string list, <a href="#fld-mainwith.listed">listed</a> : string list} -&gt; unit
end
</pre>

### <a name="val-main"></a>`main`

```sml
val main : Run.command Test.tree -> unit
```

`main tests` runs the command line's command over `tests`.

### <a name="val-mainwith"></a>`mainWith`

```sml
val mainWith : {tests : unit -> Run.command Test.tree, capabilities : Requirements.capability list, quarantine : string,
                components : string, levels : {file : string, rules : Levels.rules},
                forced : string list, listed : string list} -> unit
```

`mainWith {tests, capabilities, quarantine, components, levels, forced, listed}` is `main (tests ())`, with the tree's capabilities, files and
make targets.

`capabilities` are what tests may require ([`Requirements`](../str/Requirements.md)),
`quarantine` the file of the quarantine's expectations, `components`
the file of the map of components ([`Components`](../str/Components.md)), and `levels` the
file of the levels and the inventory's rules ([`Levels`](../str/Levels.md)); a file ""
for none. `forced` are the phony targets of the tree's Makefile that
make a rule run every time ([`Run.make`](../sig/RUN.md#type-make)). `listed` are targets whose
files the inventory reads to know its tests, such as the examples
that runedoc writes: a run that builds makes those its selected tests
need first ([`Run.makeFirst`](../sig/RUN.md#val-makefirst)) and then reads the inventory, `tests ()`,
again. [`list`](../../../basis/sig/LIST.md#type-list), `explain` and dry runs read it once, as it is.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mainwith.tests"></a>`tests` | `unit -> Run.command Test.tree` |  |
| <a name="fld-mainwith.capabilities"></a>`capabilities` | `Requirements.capability list` |  |
| <a name="fld-mainwith.quarantine"></a>`quarantine` | `string` |  |
| <a name="fld-mainwith.components"></a>`components` | `string` |  |
| <a name="fld-mainwith.levels"></a>`levels` | `{file : string, rules : Levels.rules}` |  |
| <a name="fld-mainwith.forced"></a>`forced` | `string list` |  |
| <a name="fld-mainwith.listed"></a>`listed` | `string list` |  |

---

<sub>Generated by runedoc from lib/test/runner/cli\_sig.sml; do not edit.</sub>
