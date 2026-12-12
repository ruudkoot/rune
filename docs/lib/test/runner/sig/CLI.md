# signature CLI

[Running tests](../README.md) &rsaquo; Running tests &rsaquo; **CLI**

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
| [`Cli`](../str/Cli.md) | The command line: list, run, explain, stats, slow, doctor. | [lib/test/runner/cli.sml](../../../../../lib/test/runner/cli.sml) |

The runner's command line (docs/plans/unit-testing.md, D19):

- `list [FILTER] [--needs]`: the tests, with their tags, and nothing
  run; `--needs` adds the targets each needs made and the capabilities
  it requires;
- `run [FILTER] [--tier T] [-j N] [--mem MB] [--keep] [--failed] [--no-build] [--dry-run]`: the tests the filter selects (and the tier,
  a tag), on `N` processors (by default those of the machine less its
  load from outside, and at least half of them) and `MB` megabytes,
  after a make of the targets they need ([`Run.run`](../sig/RUN.md#val-run)); `--failed` runs the
  tests that failed last time, `--keep` keeps every test's directory,
  `--accept` writes what the tests printed into their golden files
  ([`Run.accept`](../sig/RUN.md#val-accept)), `--no-build` makes nothing and fails a test whose
  target is missing or out of date, and `--dry-run` says which targets
  the run would make (each up to date or not, by [`Run.stale`](../sig/RUN.md#val-stale)) and which
  tests it would run, skip or fail for a capability, and makes and runs
  nothing;
- `explain PATH`: a test's command, directory and needs: its CPUs and
  memory, pools, edges, capabilities, targets and timeout;
- `stats [RUN] [--tsv]`: what a run cost, per suite and per tag, and
  its critical path ([`Costs.stats`](../sig/COSTS.md#val-stats)), then the flakiest tests in the
  history;
- `slow [RUN] [--over S] [--tsv]`: the tests of a run that break the
  limits on a test's CPU, with their reasons, or every test of `S`
  seconds of CPU or more ([`Costs.slow`](../sig/COSTS.md#val-slow));
- `doctor [FILTER]`: the capabilities the tests require, each probed,
  with how to get those that are missing (it fails when one is).

A run of the tier check, or with `--strict`, fails a test whose
capability is missing; any other run skips it. The make of a run is the
one in `MAKE` (the Makefile passes its own), or `make`; a run that make
started (`MAKELEVEL`) prints the command that runs it without make. For flaky tests
(docs/plans/unit-testing.md, D17): `--repeat N` runs the selection N
times, `--until-fail` until a run fails (at most N times, 100 by
default), and `--under-load` keeps every processor busy beside it.

A filter is the language of [`TestFilter`](../../unit/str/TestFilter.md); two or more of them select
the tests any of them selects. The tests a selected test waits for are
selected with it, and a run runs the tests tagged `always` as well.
`--profile P` is `--tier P`.

The tier quick, and `--informed`, add every test that failed last time
or whose verdict has changed between runs, by the history.

`--affected` keeps, of what is selected, the tests that cover a path
changed since `HEAD` (in the work tree, or not yet known to git);
`--since REV` since `REV`, and `--changed FILE` the paths that `FILE`
lists, one to a line. A test covers the paths its tags `covers:GLOB`
match; a changed path that no test covers keeps every test. `--root DIR` is the directory of the tree (default `.`), `--out DIR` where
runs go (default `tests/out/r`; `stats` and `slow` read the last run
there that has ended, or the run [`RUN`](../sig/RUN.md) names: its directory, its file
of events, or its name under `--out`), `--history FILE` the history (default
`build/test-history.tsv`). A run ends the program with success when every
test passed, with failure otherwise, and with 2 for a mistake in the
command line.

## Interface

<pre>
signature CLI =
sig
  val <a href="#val-main">main</a> : Run.command Test.tree -&gt; unit
  val <a href="#val-mainwith">mainWith</a> : {<a href="#fld-mainwith.tests">tests</a> : unit -&gt; Run.command Test.tree, <a href="#fld-mainwith.capabilities">capabilities</a> : Requirements.capability list, <a href="#fld-mainwith.quarantine">quarantine</a> : string,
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
                forced : string list, listed : string list} -> unit
```

`mainWith {tests, capabilities, quarantine, forced, listed}` is
`main (tests ())`, with what the machine and the Makefile give.

`capabilities` are what tests may require ([`Requirements`](../str/Requirements.md)),
`quarantine` the file of the quarantine's expectations ("" for none),
and `forced` the phony targets of the tree's Makefile that make a rule
run every time ([`Run.make`](../sig/RUN.md#type-make)). `listed` are targets whose files the
inventory reads to know its tests, such as the examples that runedoc
writes: a run that builds makes those its selected tests need first
([`Run.makeFirst`](../sig/RUN.md#val-makefirst)) and then reads the inventory, `tests ()`, again.
[`list`](../../../basis/sig/LIST.md#type-list), `explain` and dry runs read it once, as it is.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mainwith.tests"></a>`tests` | `unit -> Run.command Test.tree` |  |
| <a name="fld-mainwith.capabilities"></a>`capabilities` | `Requirements.capability list` |  |
| <a name="fld-mainwith.quarantine"></a>`quarantine` | `string` |  |
| <a name="fld-mainwith.forced"></a>`forced` | `string list` |  |
| <a name="fld-mainwith.listed"></a>`listed` | `string list` |  |

---

<sub>Generated by runedoc from lib/test/runner/cli\_sig.sml; do not edit.</sub>
