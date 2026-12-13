# signature RUN

[Running tests](../README.md) &rsaquo; Running tests &rsaquo; **RUN**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 10 of 10 entries documented |
| Tests | not listed |
| Source | [lib/test/runner/run\_sig.sml](../../../../../lib/test/runner/run_sig.sml) |

## Synopsis

```sml
signature RUN
structure Run :> RUN
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Run`](../str/Run.md) | A run of commands: directories, the environment, verdicts, retention and the history. | [lib/test/runner/run.sml](../../../../../lib/test/runner/run.sml) |

A run of tests that are commands (docs/plans/unit-testing.md, M3): each
in a directory of its own of a fixed width under the run's directory, or
in a directory it names; judged when it ends; its directory removed when
it passed and kept when it did not; its wall time recorded in the
history; and every outcome reported.

## Interface

<pre>
signature RUN =
sig
  type <a href="#type-command">command</a> = {<a href="#fld-command.program">program</a> : string, <a href="#fld-command.args">args</a> : string list, <a href="#fld-command.env">env</a> : string list option, <a href="#fld-command.dir">dir</a> : string option,
                  <a href="#fld-command.stdin">stdin</a> : string option, <a href="#fld-command.timeout">timeout</a> : Time.time, <a href="#fld-command.cap">cap</a> : int, <a href="#fld-command.cpus">cpus</a> : int, <a href="#fld-command.memory">memory</a> : int,
                  <a href="#fld-command.pools">pools</a> : string list, <a href="#fld-command.exclusive">exclusive</a> : bool, <a href="#fld-command.after">after</a> : string list,
                  <a href="#fld-command.judge">judge</a> : Supervisor.result * {stdout : string, stderr : string} -&gt; (string * string) option}
  val <a href="#val-exitzero">exitZero</a> : Supervisor.result * {<a href="#fld-exitzero.stdout">stdout</a> : string, <a href="#fld-exitzero.stderr">stderr</a> : string} -&gt; (string * string) option
  val <a href="#val-shell">shell</a> : string * int -&gt; command
  val <a href="#val-index">index</a> : string vector -&gt; string -&gt; int option
  val <a href="#val-tail">tail</a> : int * string -&gt; string
  val <a href="#val-accept">accept</a> : bool ref
  type <a href="#type-make">make</a> = {<a href="#fld-make.command">command</a> : string, <a href="#fld-make.forced">forced</a> : string list, <a href="#fld-make.build">build</a> : bool}
  val <a href="#val-stale">stale</a> : {<a href="#fld-stale.make">make</a> : make, <a href="#fld-stale.root">root</a> : string, <a href="#fld-stale.targets">targets</a> : string list, <a href="#fld-stale.log">log</a> : string} -&gt; string list
  val <a href="#val-makefirst">makeFirst</a> : {<a href="#fld-makefirst.make">make</a> : make, <a href="#fld-makefirst.root">root</a> : string, <a href="#fld-makefirst.cpus">cpus</a> : int, <a href="#fld-makefirst.targets">targets</a> : string list} -&gt; bool
  val <a href="#val-run">run</a> : {<a href="#fld-run.tests">tests</a> : (string * Test.meta * command) list, <a href="#fld-run.root">root</a> : string, <a href="#fld-run.out">out</a> : string, <a href="#fld-run.history">history</a> : string,
             <a href="#fld-run.cpus">cpus</a> : int, <a href="#fld-run.memory">memory</a> : int, <a href="#fld-run.keep">keep</a> : bool, <a href="#fld-run.reader">reader</a> : Report.reader,
             <a href="#fld-run.capabilities">capabilities</a> : Requirements.capability list, <a href="#fld-run.strict">strict</a> : {path : string, tags : string list} -&gt; bool,
             <a href="#fld-run.quarantine">quarantine</a> : Expectations.line list, <a href="#fld-run.about">about</a> : (string * string) list, <a href="#fld-run.make">make</a> : make} -&gt; bool
end
</pre>

### <a name="type-command"></a>`command`

```sml
type command = {program : string, args : string list, env : string list option, dir : string option,
                stdin : string option, timeout : Time.time, cap : int, cpus : int, memory : int,
                pools : string list, exclusive : bool, after : string list,
                judge : Supervisor.result * {stdout : string, stderr : string} -> (string * string) option}
```

A test that is a command: what runs, where, what it may take, what it
waits for, and how its verdict is found.

`after` names the tests it waits for by path. `judge` finds the
verdict from how the command ended and the files of its output and
errors: `NONE` passes, and `SOME (verdict, reason)` does not. `dir` is
`NONE` for a directory of its own. `env` is `NONE` for the runner's
environment without what would make a [`make`](#type-make) inside it a part of the
runner's own (`MAKELEVEL`, `MFLAGS`, and the jobs and jobserver of
`MAKEFLAGS`, whose variables stay) or force colour (`FORCE_COLOR`,
`CLICOLOR_FORCE`). A command takes no more CPUs than the run has, and
finds how many it has in `RUNE_TEST_CPUS`, the run's directory in
`RUNE_TEST_RUN` and the tree's in `RUNE_TEST_ROOT`, both absolute;
`RUNE_TEST_ACCEPT` is 1 in a run that accepts ([`accept`](#val-accept)), and
`RUNE_TEST_NO_BUILD` the tree's directory in a run that makes nothing
([`make`](#type-make)'s `build` false), so that a run inside the test in the same
tree (a matrix's) makes nothing either.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-command.program"></a>`program` | `string` |  |
| <a name="fld-command.args"></a>`args` | `string list` |  |
| <a name="fld-command.env"></a>`env` | `string list option` |  |
| <a name="fld-command.dir"></a>`dir` | `string option` |  |
| <a name="fld-command.stdin"></a>`stdin` | `string option` |  |
| <a name="fld-command.timeout"></a>`timeout` | `Time.time` |  |
| <a name="fld-command.cap"></a>`cap` | `int` |  |
| <a name="fld-command.cpus"></a>`cpus` | `int` |  |
| <a name="fld-command.memory"></a>`memory` | `int` |  |
| <a name="fld-command.pools"></a>`pools` | `string list` |  |
| <a name="fld-command.exclusive"></a>`exclusive` | `bool` |  |
| <a name="fld-command.after"></a>`after` | `string list` |  |
| <a name="fld-command.judge"></a>`judge` | `Supervisor.result * {stdout : string, stderr : string} -> (string * string) option` |  |

### <a name="val-exitzero"></a>`exitZero`

```sml
val exitZero : Supervisor.result * {stdout : string, stderr : string} -> (string * string) option
```

`exitZero (r, files)` is the verdict of a command that passes when it
exits with 0.

Otherwise its verdict is `FAIL`, `TIMEOUT`, `CRASH` (a signal) or
`LEAK` (it left processes behind), with the end of its output.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-exitzero.stdout"></a>`stdout` | `string` |  |
| <a name="fld-exitzero.stderr"></a>`stderr` | `string` |  |

### <a name="val-shell"></a>`shell`

```sml
val shell : string * int -> command
```

`shell (script, cpus)` is a command that runs `script` with `/bin/sh -c`
in the directory of the tree, judged by [`exitZero`](#val-exitzero).

Its timeout is an hour, and its output has no cap.

### <a name="val-index"></a>`index`

```sml
val index : string vector -> string -> int option
```

`index names` finds a name among `names`: its place, or `NONE`.

**Example** `index (Vector.fromList ["b", "a"]) "a" = SOME 1`

### <a name="val-tail"></a>`tail`

```sml
val tail : int * string -> string
```

`tail (n, file)` is the last `n` lines of `file`, or "" when there is
none.

### <a name="val-accept"></a>`accept`

```sml
val accept : bool ref
```

Whether the run accepts what its tests printed as what they should
print (`--accept`).

A judge that reads a golden file writes it instead, and says
`ACCEPTED`. It is `false` unless the command line sets it.

### <a name="type-make"></a>`make`

```sml
type make = {command : string, forced : string list, build : bool}
```

How a run gets the targets of the tree's Makefile that its tests need
([`Test.needs`](../../unit/sig/TEST.md#val-needs); testing-time M8).

[`command`](#type-command) is the make that started the runner (`MAKE`, which the
Makefile sets) or [`make`](#type-make), as the shell splits it; `forced` the phony
targets of the Makefile that make a rule run every time, whose rules
write their files only when what is in them changes (as `FORCE`); and
`build` whether the run makes the targets, or only asks make whether
they are up to date (`--no-build`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-make.command"></a>`command` | `string` |  |
| <a name="fld-make.forced"></a>`forced` | `string list` |  |
| <a name="fld-make.build"></a>`build` | `bool` |  |

### <a name="val-stale"></a>`stale`

```sml
val stale : {make : make, root : string, targets : string list, log : string} -> string list
```

`stale {make, root, targets, log}` is the targets of `targets` that
make would make in the tree `root`: missing, or older than what they
are made of. Nothing is made.

Make says, as `make -n -k --debug=b`, with each target of `forced`
taken as old (`-o`), so that a file a forced rule writes counts as it
is; its output goes to the file `log`. A target whose staleness only
the program that makes it decides, a forced one, is up to date when
it is newer than the prerequisites the Makefile names. When make
cannot read the Makefile, every target is stale.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-stale.make"></a>`make` | `make` |  |
| <a name="fld-stale.root"></a>`root` | `string` |  |
| <a name="fld-stale.targets"></a>`targets` | `string list` |  |
| <a name="fld-stale.log"></a>`log` | `string` |  |

### <a name="val-makefirst"></a>`makeFirst`

```sml
val makeFirst : {make : make, root : string, cpus : int, targets : string list} -> bool
```

`makeFirst {make, root, cpus, targets}` makes the targets of
`targets` that are missing or out of date, and is whether there were any.

They are those whose files the inventory reads to know its tests, such
as the examples runedoc writes, made before a run reads it again. The
output of make goes to build/rune-test-first.log, as [`run`](#val-run)'s to its
make.log. A target it could not make, with make's errors, is said and
left to the run, whose tests it turns into errors.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-makefirst.make"></a>`make` | `make` |  |
| <a name="fld-makefirst.root"></a>`root` | `string` |  |
| <a name="fld-makefirst.cpus"></a>`cpus` | `int` |  |
| <a name="fld-makefirst.targets"></a>`targets` | `string list` |  |

### <a name="val-run"></a>`run`

```sml
val run : {tests : (string * Test.meta * command) list, root : string, out : string, history : string,
           cpus : int, memory : int, keep : bool, reader : Report.reader,
           capabilities : Requirements.capability list, strict : {path : string, tags : string list} -> bool,
           quarantine : Expectations.line list, about : (string * string) list, make : make} -> bool
```

`run {tests, root, out, history, cpus, memory, keep, reader, capabilities, strict, quarantine, about, make}` runs `tests` in `out`
and is whether all passed.

Each run has a new directory under `out`. Retention removes only
finished runs, keeping the last five including this run. Active and
interrupted runs are preserved for explicit cleanup. A directory
without write permission is made writable before it is removed; a run
that still cannot be removed is kept, and named on the standard error,
and the run goes on.

The tree's directory is `root`; the run has `cpus` processors and
`memory` megabytes; it reads and rewrites the history file `history`;
and `keep` keeps every test's directory. A test that requires a
capability the machine lacks (of `capabilities`) does not run: it is
skipped with the capability's hint, or is an ERROR when `strict` says
so of its path and tags, and the tests that wait for it do not start.
`about` is what the run was asked, the first line of its events
([`Report.start`](../sig/REPORT.md#val-start)).

Before any test starts, the run makes the targets its tests need
(those of the tests that run), each once, in one make of them all
(`-k`, on `cpus` processors, each recipe's output in one piece with
why its target was made before it: `--output-sync=target --trace`) as
`make` says, its output in the file make.log of the run's directory,
while it holds a lock on the file `build/rune-test-make.lock` of the
tree, so that one make at a time runs there. A target is made when
make reached it, which make.log.made lists, not a line of make's
output, which another recipe's half-written line can run into. With
`make` that does not build, it asks make which of them are missing or
out of date ([`stale`](#val-stale)). A test that needs a target not made, or not up
to date, does not run and is an ERROR that names the make that would
make it; the run says make's errors, each after the output of the
recipe that failed (the end of make's output where it said none).
Ctrl-C in the make ends the run.

A test tagged `flaky` that fails runs once more, and is `FLAKY` (no
failure) when it passes then. A failure that a line of `quarantine`
covers, of the way `rune-test` and the test's path, is `QUARANTINED`
until the line's date, and a failure again after it.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-run.tests"></a>`tests` | `(string * Test.meta * command) list` |  |
| <a name="fld-run.root"></a>`root` | `string` |  |
| <a name="fld-run.out"></a>`out` | `string` |  |
| <a name="fld-run.history"></a>`history` | `string` |  |
| <a name="fld-run.cpus"></a>`cpus` | `int` |  |
| <a name="fld-run.memory"></a>`memory` | `int` |  |
| <a name="fld-run.keep"></a>`keep` | `bool` |  |
| <a name="fld-run.reader"></a>`reader` | `Report.reader` |  |
| <a name="fld-run.capabilities"></a>`capabilities` | `Requirements.capability list` |  |
| <a name="fld-run.strict"></a>`strict` | `{path : string, tags : string list} -> bool` |  |
| <a name="fld-run.quarantine"></a>`quarantine` | `Expectations.line list` |  |
| <a name="fld-run.about"></a>`about` | `(string * string) list` |  |
| <a name="fld-run.make"></a>`make` | `make` |  |

---

<sub>Generated by runedoc from lib/test/runner/run\_sig.sml; do not edit.</sub>
