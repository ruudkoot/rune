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
| [`Cli`](../str/Cli.md) | The command line: list, run, explain, stats, slow, components, doctor. | [lib/test/runner/cli.sml](../../../../../lib/test/runner/cli.sml) |

The runner's command line (docs/plans/unit-testing.md, D19):

- `list [FILTER]`: the tests, with their tags, and nothing run;
- `run [FILTER] [--tier T] [-j N] [--mem MB] [--keep] [--failed]`: the
  tests the filter selects (and the tier, a tag), on `N` processors
  (by default those of the machine less its load from outside, and at
  least half of them) and `MB`
  megabytes; `--failed` runs the tests that failed last time,
  `--keep` keeps every test's directory, and `--accept` writes what the
  tests printed into their golden files ([`Run.accept`](../sig/RUN.md#val-accept));
- `explain PATH`: a test's command, directory and needs: its CPUs and
  memory, pools, edges, capabilities and timeout;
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
- `doctor [FILTER]`: the capabilities the tests require, each probed,
  with how to get those that are missing (it fails when one is).

A run of the tier check, or with `--strict`, fails a test whose
capability is missing; any other run skips it. For flaky tests
(docs/plans/unit-testing.md, D17): `--repeat N` runs the selection N
times, `--until-fail` until a run fails (at most N times, 100 by
default), and `--under-load` keeps every processor busy beside it.

A filter is the language of [`TestFilter`](../../unit/str/TestFilter.md); two or more of them select
the tests any of them selects. The tests a selected test waits for are
selected with it, and a run runs the tests tagged `always` as well.
`--profile P` is `--tier P`.

The tier quick, and `--informed`, add every test that failed last time
or whose verdict has changed between runs, by the history.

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
and a change to a path of the component `build` selects the tier quick
besides its tests. A changed path in no component keeps every test.
`--affected` is `--changed`, and `--since REV` is `--changed REV`.

`--root DIR` is the directory of the tree (default `.`), `--out DIR` where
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
  val <a href="#val-mainwith">mainWith</a> : {<a href="#fld-mainwith.tests">tests</a> : Run.command Test.tree, <a href="#fld-mainwith.capabilities">capabilities</a> : Requirements.capability list, <a href="#fld-mainwith.quarantine">quarantine</a> : string,
                  <a href="#fld-mainwith.components">components</a> : string} -&gt; unit
end
</pre>

### <a name="val-main"></a>`main`

```sml
val main : Run.command Test.tree -> unit
```

`main tests` runs the command line's command over `tests`.

### <a name="val-mainwith"></a>`mainWith`

```sml
val mainWith : {tests : Run.command Test.tree, capabilities : Requirements.capability list, quarantine : string,
                components : string} -> unit
```

`mainWith {tests, capabilities, quarantine, components}` is `main tests`, with what tests may require, the quarantine and the map of
components.

`capabilities` are what tests may require ([`Requirements`](../str/Requirements.md)),
`quarantine` the file of the quarantine's expectations, and
`components` the file of the map of components ([`Components`](../str/Components.md)); ""
for none.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mainwith.tests"></a>`tests` | `Run.command Test.tree` |  |
| <a name="fld-mainwith.capabilities"></a>`capabilities` | `Requirements.capability list` |  |
| <a name="fld-mainwith.quarantine"></a>`quarantine` | `string` |  |
| <a name="fld-mainwith.components"></a>`components` | `string` |  |

---

<sub>Generated by runedoc from lib/test/runner/cli\_sig.sml; do not edit.</sub>
