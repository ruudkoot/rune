# rprolog

rprolog is an ISO Prolog compiler and interactive top-level with opt-in
SWI-Prolog 9.0.4 parity extensions. It is written in Standard ML and built by
Rune alone (`make rprolog`; `rprolog.build`), following the second-class
compiler design of [rhc](rhc.md). It includes its own built-in interactive
Prolog REPL and Byrd 6-port debugger (`src/rprolog/repl/`, separate from
Rune's SML REPL and LSP server, reusing `lib/terminal` and `lib/pretty`;
planned in [plans/language/prolog-repl.md](plans/language/prolog-repl.md)). It
shares Rune's compiler from Mid on (`lib/compiler/mid.build`): a Prolog program
is lexed, parsed, resolved across modules, expanded (DCGs, CHR, tabling), and
compiled to WAM-lite (`lib/language/prolog`), which `WamToMid` lowers directly
to `Mid` with **zero changes** to `Mid`, `Low`, the bytecodes, or the VM.
Compiled `.rbc` programs link a frozen SML runtime support layer
(`bin/rprolog.support.layer`, exposing `lib/unicode` and four standalone
Rune-only solver libraries `lib/rational`, `lib/bdd`, `lib/simplex`, and
`lib/fd`) through Rune's existing `Link.unitCode` machinery. How the parts fit
is in [architecture.md](architecture.md), *rprolog*; the compiler roadmap it
was built to is [plans/language/prolog.md](plans/language/prolog.md).

Strict ISO Prolog is the default: ISO/IEC 13211-1:1995 with Technical
Corrigenda 1, 2, and 3, ISO/IEC 13211-2:2000 Modules, ISO/IEC TS 13211-3:2025
Definite Clause Grammar rules, and ISO/IEC WD TS 13211-4 Unicode quoted
characters. Explicit feature flags (`--modules=quintus`, `--ext=...`,
`--extensions=swi`) unlock Quintus/SWI modules, delimited continuations,
attributed variables, CHR ($\omega_r$), CLP(B, Q, R, FD), SWI-parity SLG
tabling, and SWI-7 strings, dicts, and rationals without leaking non-ISO
behavior into default runs.

`make dist` ships rprolog (`lib/rprolog/rprolog.rbc`), its Prolog libraries
(`share/rprolog`), its frozen SML support layer
(`lib/rprolog/rprolog.support.layer`), and its precompiled Prolog snapshot
(`lib/rprolog/rprolog.layer`) in distribution archives, with launchers
(`rprolog` on Linux, `rprolog.cmd` on Windows). `make install` installs them
too when `bin/rprolog.rbc` has been built (`make rprolog`).

## Running a program

```sh
bin/rprolog                                  # launch interactive REPL (strict ISO)
bin/rprolog --extensions=swi                 # interactive REPL with SWI extensions
bin/rprolog prog.pl                          # run initialization/1; enter REPL on a TTY
bin/rprolog -i prog.pl -g "setup"            # load file, run Goal, then enter REPL
bin/rprolog prog.pl -g "main"                # run Goal in batch mode on WamInterp
bin/rprolog prog.pl -g "member(X,[1,2])" --all-solutions
bin/rprolog prog.pl -g "main" -o prog.rbc    # compile to register bytecode
bin/runevm prog.rbc                          # run compiled bytecode (Tier 2 JIT)
bin/rprolog --target=stack prog.pl -g "main" -o prog.rbc && bin/runevm-stack prog.rbc
bin/rprolog --native prog.pl -g "main" -o prog   # an executable (its own clauses in native code)
bin/rprolog --standalone --native kernel.pl -g "run(R)" -o kernel   # and of a pure WAM kernel, all of it
bin/rprolog --extensions=swi solve.pl -g "go" -o solve.rbc
bin/rprolog --check-only prog.pl             # resolve, expand, compile to WAM-lite & WamLint
bin/rprolog --parse-only prog.pl             # lex and parse only
```

`bin/rprolog` is a wrapper script that executes `bin/rprolog.rbc` on
`bin/runevm` with `--share share/rprolog`,
`--support bin/rprolog.support.layer`, and `--snapshot bin/rprolog.layer`. When
invoking `bin/runevm bin/rprolog.rbc` directly, pass those flags explicitly.

A program consists of one or more `.pl` files and any files they load via
`:- include/1`, `:- ensure_loaded/1`, or (under `--modules=quintus`)
`:- use_module/1,2` and `:- reexport/1,2`. In batch mode (when `-g`/`--goal`,
`-o`, `--check-only`, `--parse-only`, `--print*`, `--dump-*`, `--verify-store`,
or `--read-wam` is given without `-i`, or when running `FILE.pl` without a
TTY), execution runs `:- initialization/1` directives in source order followed
by `-g GOAL` if supplied. With `-o FILE`, the initialization sequence and
`-g GOAL` (including `--all-solutions` backtracking and variable binding
output) are baked into the `.rbc` entry point. Both `WamInterp` and compiled
`.rbc` runs end with status 0 on success or `halt/0`, status `N` on `halt(N)`,
and status 1 on a failed entry goal or uncaught `throw/1` ball (printed to
standard error).

Under strict ISO defaults (`--strict-iso`):

- Integers are arbitrary precision (`bounded = false`, using a 63-bit tagged
  immediate `Fix of int` fast path backed by overflow promotion to Rune's
  arbitrary-precision `IntInf` in `Int`), with
  `integer_rounding_function = toward_zero`. Floats are IEEE-754 binary64.
- `double_quotes = codes`, `character_escapes = true`, `char_conversion = off`,
  `max_arity = unbounded`, and `unknown = error`.
- Unification defaults to `occurs_check = false` with cycle-safe rational trees
  across `=/2`, `==/2`, `compare/3`, `ground/1`, `copy_term/2,3`,
  `term_variables/2`, `acyclic_term/1`, `subsumes_term/2`, and `write_term/2,3`.
  Standard order among unbound variables (`@<`) compares immutable monotonic
  `var_id` stamps, so ordering never changes across copying GC cycles or VMs.
- Dynamic predicates (`asserta/1`, `assertz/1`, `retract/1`, `retractall/1`,
  `abolish/1`, `clause/2`) execute through an indexed Logical Update View (ISO
  7.5.4) clause interpreter using monotonic `db_gen` birth/death timestamps;
  compiled `.rbc` programs never bundle the compiler or `Runtime.link`.

## Interactive REPL

rprolog includes a built-in interactive Prolog top-level and Byrd 6-port
debugger running on a live `WamInterp` session VM (`src/rprolog/repl/`;
[plans/language/prolog-repl.md](plans/language/prolog-repl.md)). It reuses
Rune's shared `lib/terminal` and `lib/pretty` libraries while staying separate
from Rune's SML REPL (`rune-repl`, [repl.md](repl.md)).

### Launching and strict-ISO default

- **Auto-entry:** Bare `bin/rprolog` launches the interactive REPL. Passing
  `bin/rprolog FILE.pl ...` loads the files, runs `:- initialization/1`
  directives, and enters the REPL automatically when standard input and output
  are a TTY (programs whose `initialization/1` calls `halt` still exit). When
  `-g`/`--goal`, `-o`, `--check-only`, `--parse-only`, `--print*`, `--dump-*`,
  `--verify-store`, or `--read-wam` is supplied (or stdin/stdout is not a TTY),
  `rprolog` runs in batch mode.
- **Explicit REPL flags:** `-i` / `--repl` forces entering the REPL after
  loading files and/or executing `-g GOAL` (unless a batch-only flag such as
  `-o` or `--check-only` is given). `-q` / `--quiet` suppresses the banner and
  `% ... compiled` lines; `--basic` forces line-at-a-time mode with no raw
  editing or ANSI escapes; `--color=auto|always|never` selects terminal
  coloring; `--no-init` skips the user init file; `--history=FILE` and
  `--no-history` control history persistence; `--keys=emacs|vi` selects the
  initial line-editing keymap.
- **Strict ISO by default (`D3`):** Strict ISO 13211-1..4 remains active by
  default inside the REPL. Interactive top-level predicates from
  `share/rprolog/repl/toplevel.pl` (written in pure ISO syntax) are available
  at `?- ` without turning on non-ISO language syntax or libraries. SWI
  extensions (including Quintus/SWI modules, auto-loaded `library(lists)`,
  SWI-7 strings/dicts/rationals, delimited control, attributed variables, CHR,
  CLP(B/Q/R/FD), and SLG tabling) are opted into via `--extensions=swi`,
  `--ext=...`, live `:ext ...` mid-session, or `~/.config/rprolog/init.pl`.

### Editing, highlighting, completion, and XDG files

- **Terminal front end:** Built on `lib/terminal`'s `LineEdit` (with shared
  `LineEdit.readKey` typeahead across full-line and single-key prompts) and
  `TerminalSession` (`wrapStdIn` / `shellLike` releasing quiet mode during
  user reads or external editors, OSC 133 `A`/`C`/`D;0`/`D;1` prompt and
  output marks, and zsh-style `PROMPT_SP` `%` partial-line recovery). Both
  Emacs (default) and Vi (`--keys=vi`, `:keys vi`, or
  `set_prolog_flag(rprolog_keys, vi)`) keymaps are supported; pipes,
  `TERM=dumb`/`unknown`/`cons25`/`emacs`, Emacs `comint` (`INSIDE_EMACS`),
  `RUNE_BASIC_REPL=1`, and `--basic` fall back cleanly to basic mode.
- **Prompts and multi-line scanning:** The top-level prompt follows the
  `toplevel_prompt` flag (default `'~m~d~l~! ?- '`), showing non-`user`
  type-in module (`mod: ?- `), `[debug]` / `[trace]`, and nested break depth
  `[N]`, with `|    ` on continuation lines and `|: ` during `[user]` clause
  entry. Multi-line completeness uses `PlLexer` directly: `Enter` submits blank
  lines, `:commands`, or buffers ending in an unquoted top-level full stop `.`
  with balanced `()`, `[]`, `{}`, quotes, and block comments; `Alt-Enter`
  always inserts a newline.
- **Syntax highlighting:** Live token-level highlighting via `PlLexer` maps
  variables, anonymous `_`, `$Var` bindings, module prefixes, keywords and
  operators, numbers, strings/quoted atoms, comments, `:commands`, and lexer
  errors onto Rune's shared `Color` palette.
- **Tab completion and faint hints:** Context-aware completion handles
  `:commands` and their arguments, single-quoted `.pl` and directory paths,
  `library(...)` names, `Mod:` module-qualified predicates, Prolog flag names
  in `set_prolog_flag`/`current_prolog_flag`, `$Var` top-level bindings,
  predicate indicators in `spy`/`nospy`/`listing`/`edit`/`:wam`, and visible
  predicates, built-ins, operators, and modules in goal position. A unique
  prefix match is shown as a faint inline hint (accepted with `Right` or
  `Ctrl-E`).
- **XDG config and history files:** Separate from Rune's SML REPL:
  - Init file: `$XDG_CONFIG_HOME/rprolog/init.pl` (`%APPDATA%\rprolog\init.pl`
    on Windows, `~/.config/rprolog/init.pl` fallback), consulted on startup
    unless `--no-init` is given.
  - History file: `$XDG_STATE_HOME/rprolog/history`
    (`%LOCALAPPDATA%\rprolog\history` on Windows,
    `~/.local/state/rprolog/history` fallback; 1000 entries), overridden by
    `--history=FILE` or disabled by `--no-history`.

### Answer rendering, `$Var` reuse, and single-key actions

- **Bindings and `$Var` reuse:** Deterministic queries with no displayed
  variables or residuals print `true.`; failure prints `false.`. Variable
  bindings collapse equal variables (`X = Y`), pretty-wrap to terminal width
  via `lib/pretty`, omit `_`, and filter `_Named` variables via
  `toplevel_print_anon` (default `true`). When `toplevel_bindings` is `true`
  (default), accepted non-variable bindings whose size is within
  `toplevel_var_size` (default `1000`) are stored and substituted into later
  queries written with `$Var`.
- **Cyclic terms, residual goals, and WFS:** Cyclic rational trees are always
  factored (`A = f(A)` or synthetic `_S1 = f(_S1)`); setting
  `toplevel_print_factorized` to `true` (default `false`) also factors shared
  DAG subterms. Reachable attributed variables are projected via
  `attvar:copy_term/3` (`project_attributes/2` and `attribute_goals//1`) and
  printed after bindings (`dif`, `freeze`, `when`, `clpfd`, `clpb`, `clpq`,
  `clpr`). Under `--ext=tabling`, when `toplevel_list_wfs_residual_program` is
  `true` (default) and active Well-Founded Semantics delay lists exist, the
  REPL prints `% Undefined:` followed by the residual program clauses.
- **Custom term formatting:** Answers honor `answer_write_options` (default
  `[quoted(true), portray(true), max_depth(10), spacing(next_argument)]`) and
  consult the dynamic multifile hook `user:portray/1`, also available via
  `print/1,2` and `print_term/2`.
- **Single-key answer actions (`D5`):** When a query succeeds with active
  choicepoints remaining, the REPL pauses for a single unbuffered keystroke
  (deterministic solutions end immediately with `.`):

  | Key(s) | Action |
  |---|---|
  | `;`, `Space`, `n`, `Tab` | redo — backtrack for the next solution (` ;`) |
  | `Enter`, `.`, `c` | stop — accept the solution and cut remaining choicepoints (`.`) |
  | `a` | all — print all remaining solutions without further prompting |
  | `f` | next 5 — print up to 5 more solutions, then prompt again |
  | `w` | write — re-display current answer untruncated (`quoted(true), portray(false), max_depth(0)`) |
  | `p` | print — re-display current answer with `answer_write_options` (`portray(true)`) |
  | `t` | trace and redo — enable `trace` and backtrack to the next solution |
  | `b` | break — enter a nested break level `[N] ?- `, returning to this answer prompt on exit |
  | `*` | choicepoints — show active choicepoint frames, stay at prompt |
  | `h`, `?` | help — show this action reference, stay at prompt |

### Live code loading and session workflow

Files consulted interactively compile directly into the live `WamInterp`
procedure table (remapping atom and functor IDs in place without resetting
`PlDb`, flags, streams, or unrelated tables):

- **Loading & reloading:** `consult/1`, `[File, ...]`, `[user]` /
  `consult(user)` (interactive clause entry at `|: ` until `end_of_file.` or
  `Ctrl-D`), `reconsult/1`, `ensure_loaded/1`, `load_files/1,2` (supporting
  `silent(Bool)` and `if(not_loaded|changed|true)`), and `use_module/1,2`
  (loads Quintus/SWI module files or `library(Name)` and imports exported
  predicates and operators into the current type-in module, including
  `except(...)` filters).
- **Incremental `make/0`:** Checks file `mtime` across all loaded files,
  reloads modified files in dependency order, abolishes predicates removed from
  modified files, and invalidates affected incremental and tabled entries.
- **Inspecting & editing:** `listing/0,1` pretty-prints both static predicates
  (from retained `PlAst` snapshots) and dynamic predicates (from `PlDb`) using
  `portray_clause/1,2` (indented ISO/SWI layout with readable variable names
  `A, B, C, ...`). `edit/0,1` launches `$VISUAL` / `$EDITOR` (default `vi`)
  via `TerminalSession.shellLike` on a predicate's source file and line (or
  file / `library(Name)` / last loaded file) and runs `make/0` on exit.
  `source_file/1,2` enumerates loaded source files and `(Pred, File)`
  ownership.
- **Session environment:** `module/1` (and `typein_module/1`) inspects or sets
  the interactive type-in module; `pwd/0`, `cd/0,1`, and `working_directory/2`
  manage the working directory; `protocol/1` and `noprotocol/0` mirror
  ANSI-stripped REPL transcripts to a log file; `break/0` opens nested break
  levels (`[1] ?- `, `[2] ?- `, exited with `Ctrl-D` or `end_of_file.`)
  preserving paused choicepoints; `abort/0` unwinds cleanly to level 0 `?- `;
  `shell/0,1,2` runs subshell commands with the terminal temporarily released.

### Byrd 6-port debugger

The live `WamInterp` engine supports full Byrd 6-port debugging (`Call`,
`Unify`, `Exit`, `Redo`, `Fail`, `Exception`) with a **zero-overhead fast
path** (a single boolean check on procedure entry) when both `debug` and
`trace` are off (`D9`). Internal `$`-prefixed compiler helpers and debugger
control predicates are hidden automatically unless spied.

- **Control predicates:** `trace/0`, `notrace/0`, `tracing/0`, `gtrace/0`
  (enables the text tracer), `debug/0`, `nodebug/0`, `debugging/0`, `spy/1`,
  `nospy/1`, `nospyall/0`, `leash/1` (`+Port`, `-Port`, `all`, `full`, `half`,
  `loose`, `tight`, `none`/`off`, `?(Ports)`, or list; default
  `call, exit, redo, fail, exception`), and `visible/1` (`+Port`, `-Port`,
  `all`, `?(Ports)`, or list; default all 6 ports). Goal display honors
  `debugger_write_options`.
- **Single-key debugger commands:**

  | Key(s) | Action |
  |---|---|
  | `c`, `Enter`, `Space` | creep to next visible leashed port |
  | `s` | skip current goal to its matching `Exit`/`Fail`/`Exception` |
  | `l` | leap to next spy point or exception |
  | `u` | up — finish current goal and stop at parent |
  | `f` | fail — force current goal to fail immediately |
  | `[N] r` | retry current goal (or ancestor invocation `N`), rewinding `PlTerm` trail, wakeups, and external solver checkpoints to `Call` entry (non-backtrackable I/O and `PlDb` assertions are not undone) |
  | `[N] g` | goals — print traced ancestor backtrace (optionally top `N` frames) |
  | `A` | alternatives — list active choicepoints |
  | `w`, `p`, `[N] d` | switch goal display to `write`, `print` (`portray`), or set `max_depth(N)` (`0` = unlimited) |
  | `+`, `-` | set or clear spy point on current predicate |
  | `L` | list clauses of current predicate |
  | `m` | display full exception ball details (at `Exception` port) |
  | `C` | toggle `[Mod]` module context prefix |
  | `b` | enter nested `break/0` level |
  | `a` | abort query to top-level |
  | `n` | turn off debugging (`nodebug`) and continue |
  | `e` | exit `rprolog` |
  | `h`, `?` | display debugger command help |

### Interrupts, utilities, and `:commands`

- **`Ctrl-C` interrupts:** Installed via `Runtime.catchInterrupt` and
  `Runtime.maskInterrupt`. At an idle `?- ` prompt, `Ctrl-C` cancels the
  current edit buffer. During query execution, `WamInterp` polls at safe VM
  boundaries and presents `Action (h for help) ? ` with single-key actions:
  `a` (abort to top-level), `b` (enter nested break level), `c` (continue
  execution), `d` (enable debug mode and continue), `t` (enable trace mode and
  continue), `e` (exit `rprolog`), and `h`/`?` (help).
- **Utilities:** `time/1` (preserves nondeterminism across backtracking and
  reports WAM inferences, CPU/wall seconds, and LIPS), `statistics/0,2`
  (`inferences`, `cputime`, `walltime`, `runtime`, `heapused`, `globalused`,
  `trailused`, `clauses`, `atoms`, `functors`, `tables`, `gc`), `format/2,3`
  (supporting streams and `atom`/`string`/`codes`/`chars` targets),
  `help/0,1`, and `apropos/1`. REPL settings are also exposed as Prolog flags
  (`answer_write_options`, `debugger_write_options`, `toplevel_prompt`,
  `toplevel_print_anon`, `toplevel_print_factorized`,
  `toplevel_list_wfs_residual_program`, `toplevel_var_size`,
  `toplevel_bindings`, `rprolog_keys`, `color_term`, `rprolog_extensions`).
- **Optional `:commands` (`D6`):** Recognized only when trimmed input begins
  with `:` followed by a letter (invalid ISO query syntax, so `Mod:Goal` never
  collides):
  - `:help [TOPIC]` — REPL overview or detailed topic help
  - `:keys [emacs|vi]` — inspect or switch `LineEdit` keymap
  - `:color [auto|always|never]` — inspect or switch terminal coloring
  - `:ext [swi|iso|+NAME|-NAME]` — inspect or toggle Prolog extensions mid-session
  - `:wam [M:]P/A` — disassemble a loaded predicate's live WAM-lite procedure via `WamText`
  - `:clear` — clear the terminal screen
  - `:quit`, `:q` — exit the REPL (alias for `halt.`)

## Pipeline architecture

```text
FILE.pl ──► PlLexer ──► PlParser ──► PlModule ──► PlDcg / PlChr / ──► PlCompile ──► Wam ──► WamToMid ──► Mid ──► MidPipeline ──► .rbc
            UTF-8 /     dynamic op   ISO 13211-2  PlTableExpand       indexing,    WamText  hybrid       MidLint (Shake, Lift,    ▲
            WD TS       table,       or Quintus   (DCGs, CHR w_r,     cut scopes,  WamLint  2-cont CPS   MidText  Workers,        │
            13211-4     Pratt AST    module IR    SLG tabling)        shift-free   WamInterp + direct             Simplify, Lower,│
                                                                      & det                                       Regs/Stack)     │
                                                                                                                                  │
                                                                      bin/rprolog.support.layer (Link.unitCode) ──────────────────┘
                                                                      bin/rprolog.layer (precompiled share/rprolog WAM snapshot)
```

Key design invariants across the pipeline:

- **WAM-lite IR (`Wam`):** rprolog's counterpart to rhc's `Core`. It keeps
  specialized unification (`Get*`, `Put*`), first-argument indexing
  (`SwitchOnTerm`, `SwitchOnConst`, `SwitchOnStruct`), choice-point chains
  (`Try`, `Retry`, `Trust`), cut levels (`GetLevel`, `Cut`, `NeckCut`),
  exceptions (`Catch`, `Throw`), delimited control (`Reset`, `Shift`), and
  shift-free direct calls (`DirectCall`), while omitting classic WAM memory
  machinery (`allocate`/`deallocate`, `Y` permanent slots, unsafe variables,
  heap-top reset `H`, and PDL) that Rune's `Lower` closure conversion and
  generational copying GC handle directly. `WamText` provides a lossless
  S-expression round-trip (`--dump-wam`, `--read-wam`, `--lint=3`), `WamLint`
  enforces 16 structural invariants, and `WamInterp` executes `Wam.program`
  directly over the same `lib/language/prolog/runtime` modules as an
  independent reference oracle.
- **Hybrid 2-continuation CPS + shift-free direct style (`WamToMid`):** General
  predicates `p/n` compile to `p(A1..An, sk, fk) : unit` where
  `sk : (unit -> unit) -> unit` is the re-entrant success continuation and
  `fk : unit -> unit` is the failure continuation (arities $> 60$ pass arguments
  in a `term vector`). Tail calls (`Execute`) run in constant VM stack space,
  `Trust` elides `fk` allocation, and `reset/3` + `shift/1` capture `sk` plus a
  forward-trail slice with zero VM stack copying. Predicates proved both
  `shift_free` and `Det` or `Semidet` also get direct-style twins invoked via
  `DirectCall` (`CALLK`/`TAILCALLK`) on Rune's value stack with zero closure
  allocation (`--no-direct` disables this specialization for differential
  testing).
- **Term layout, trailing, and indexing (settled by experiments `E2`–`E4`):**
  `PlTerm.term` pairs specialized flat `Str1`/`Str2`/`Str3` constructors
  (alongside `List` and `Str` vector) with `Var of binding ref` (`D20`).
  Binding uses monotonic `cp_gen`-conditional trailing plus `tidyTrail`
  compaction at cut (`D21`) so tail-cut loops retain $O(1)$ trail space.
  `WamToMid` emits 1-step inline `deref` peeling and lowers `SwitchOnConst` and
  `SwitchOnStruct` to `Mid.Case` (`SwitchInt`, `D22`).

## Support layer, snapshot, `--whole` and units

Compiled Prolog programs combine two prebuilt layers:

1. **Frozen SML support layer (`bin/rprolog.support.layer`):** Built by
   `make rprolog` using `bin/rune --units` on
   `lib/language/prolog/runtime/support_entry.sml` for both `registers/` and
   `stack/` targets. Each target directory holds the compiled `.rbu` unit files
   for `lib/language/prolog/runtime`, `lib/unicode`, `lib/rational`, `lib/bdd`,
   `lib/simplex`, and `lib/fd`, plus a deterministic manifest (`support.abi`)
   recording exported `{unit, number}` link keys, `Mid` schemes, and `Low.rep`
   signatures. `WamToMid` imports these symbols through `SupportAbi`, and
   Rune's `Link` validates every cross-unit call and global read against
   `Code.expects` and `Code.meta`. The `units` list in each target directory
   names a unit by its path from the build tree's root
   (`bin/rprolog.support.layer/registers/0000-initial.rbu`); `SupportAbi.loadDir`
   takes that path from the working directory when a file is there, and
   otherwise the file of that name in the layer's directory, so `bin/rprolog`
   compiles from any directory. Passing `--standalone` omits the support
   layer for self-contained pure structural WAM kernels (whose native code,
   with `--native`, is of the whole program).
2. **Precompiled Prolog library snapshot (`bin/rprolog.layer`):** Built once by
   `make rprolog` into a read-only `RprologStore` (over Rune's `UnitStore`,
   magic `"RPL"` version 1) containing target-independent `RprologIface` and
   `WamText` units for `share/rprolog/iso/` and `share/rprolog/ext/`. Every
   invocation of `bin/rprolog` loads standard library units from the snapshot
   and compiles only the program's own modules, caching them in a per-project
   overlay store (`.rprolog` beside the root file, unless overridden by
   `--store DIR`, `RPROLOG_STORE`, or `--no-store`), along with content-hashed
   link memos for `-o` bytecodes.
   A module is compiled again when its file changes or a file that is no
   module's own does: one that is included or loaded, or a second one of the
   same module. A link is taken only where every unit's code is as it was.

- `--whole` bypasses all stores, snapshots, and precompiled stdlib layers,
  compiling every standard and user unit from source; at `-O0` and `-O1`,
  compiled `.rbc` output is held byte-for-byte identical to snapshot and
  warm-store builds. Combining `--whole` with `-O2` unlocks whole-program
  cross-module merging, pruning, mode propagation, and direct lowering into a
  single `rprolog:main` unit.
- `--layer DIR` adds extra read-only store layers searched after the writable
  overlay and before `--snapshot DIR`.
- `--verify-store` recomputes every unit and link fresh and verifies
  byte-for-byte agreement with stored entries, failing on any drift.
- `--show-units` prints each unit's and link's `compiled` or `cached` status to
  standard error.
- `--prune-store DIR` removes configurations belonging to other compiler
  identities from `DIR` (run by `make rprolog` on `bin/rprolog.layer`).

How `RprologStore`, `RprologIface`, dependency usages, and `Link.unitCode`
integration work in detail is in [units.md](units.md), *rprolog's units*.

## Libraries

Four standalone, Rune-only SML solver libraries live directly under `lib/`
(reusable from ordinary Rune SML programs via `rune --library NAME`, documented
with `runedoc`, and tested by `make test-lib`; other SML host compilers are not
tested per D17):

- `lib/rational` (`RATIONAL`): exact arbitrary-precision `IntInf` rationals,
  canonical GCD reduction, rounding modes, exact IEEE-754 `fromRealExact`,
  continued-fraction `rationalize`, and rational intervals.
- `lib/bdd` (`BDD`): canonical ROBDD engine with hash-consed unique table, ITE
  memo cache, boolean connectives, cardinality constraints (`card`),
  quantification, `impliedUnits`, arbitrary-precision `satCount`, DP
  `weightedMax`, model folding, and dynamic variable sifting.
- `lib/simplex` (`SIMPLEX_FIELD`, `SIMPLEX`, `RationalSimplex`,
  `FloatSimplex`): trail-checkpointable Simplex tableau with Bland's
  anti-cycling rule, $\epsilon$-infinitesimal strict inequalities, entailment
  and fixed-variable detection, `inf`/`sup`/`minimize`/`maximize`,
  Fourier–Motzkin `project`, and branch-and-bound `bbInf`.
- `lib/fd` (`FD_DOMAIN`, `FD_SOLVER`): arbitrary-precision `IntInf` interval
  and sparse domains with trail-reversible narrowing, arithmetic and reified
  propagators, global constraints (`allDifferent`, Régin SCC `allDistinct`,
  flow-based `globalCardinality`, `element`, `tuplesIn`, `cumulative`,
  `circuit`, `automaton`, `lexChain`), and branch-and-bound `label`.

The Prolog compiler itself lives in `lib/language/prolog` (`syntax.build`,
`modules.build`, `expand.build`, `wam.build`, `compile.build`, `runtime.build`,
and friend-only `lower.build`) so future Prolog analysis and formatting tools
can reuse its lexer, parser, module resolver, and WAM-lite IR directly.

Prolog source libraries live under `share/rprolog/` (never under `lib/` or
`src/`):

- `share/rprolog/iso/`: `boot.pl` (ISO core built-ins, control, meta-calls,
  all-solutions, DCG `phrase/2,3`) and `iso_modules.pl` (ISO 13211-2 predicates).
- `share/rprolog/ext/`: `lists.pl`, `dcg.pl`, `attvar.pl`, `coroutining.pl`
  (`dif/2`, `freeze/2`, `frozen/2`, `when/2`), `chr.pl`, `clpb.pl`, `clpq.pl`,
  `clpr.pl`, `clpfd.pl`, `tabling.pl`, `tables.pl`, `increval.pl`, and `swi.pl`.
- `share/rprolog/repl/`: `toplevel.pl` (loaded only by interactive REPL
  sessions—never in strict-ISO batch mode—providing `consult/1`, `[File]`,
  `[user]`, `reconsult/1`, `ensure_loaded/1`, `load_files/1,2`,
  `use_module/1,2`, `make/0`, `listing/0,1`, `portray_clause/1,2`, `edit/0,1`,
  `source_file/1,2`, `module/1`, `typein_module/1`, `pwd/0`, `cd/0,1`,
  `working_directory/2`, `protocol/1`, `noprotocol/0`, `time/1`,
  `statistics/0,2`, `format/2,3`, `portray/1`, `print/1,2`, `print_term/2`,
  Byrd debugger predicates, `break/0`, `abort/0`, `shell/0,1,2`, `help/0,1`,
  and `apropos/1` in pure ISO syntax).

## Options

`bin/rprolog --help` prints all options. Grouped by role:

**Interactive REPL.**

| Option | What it does |
|---|---|
| `-i`, `--repl` | enter interactive REPL (after loading files and/or executing `-g GOAL`) |
| `-q`, `--quiet` | suppress startup banner and informational `% ... compiled` messages |
| `--basic` | line-at-a-time mode without raw terminal editing or ANSI escapes |
| `--color=auto\|always\|never` | colorize REPL output via Rune's shared palette (`auto` default) |
| `--no-init` | skip loading `$XDG_CONFIG_HOME/rprolog/init.pl` (`~/.config/rprolog/init.pl`) |
| `--history=FILE` | override REPL history file (`~/.local/state/rprolog/history`) |
| `--no-history` | disable reading and writing REPL history |
| `--keys=emacs\|vi` | initial `LineEdit` keymap (`emacs` default) |

**Execution and compilation.**

| Option | What it does |
|---|---|
| `FILE.pl...` | compile input file(s) to WAM-lite and execute `initialization/1` (auto-entering the REPL on a TTY unless `-g`, `-o`, or another batch flag is given) |
| `-o FILE.rbc` | compile to Rune bytecode via WAM-lite → Mid instead of interpreting |
| `-g GOAL`, `--goal GOAL` | execute `GOAL` after `initialization/1` directives (or bake as entry with `-o`) |
| `--all-solutions` | backtrack through all solutions of `-g GOAL`, printing variable bindings |
| `--read-wam FILE` | read WAM-lite S-expression text (repeatable) and interpret or compile it |
| `--steps=N` | maximum instruction budget for `WamInterp` execution |
| `-- ARG...` | pass remaining arguments to the Prolog program |

**Language standard and extensions.**

| Option | What it does |
|---|---|
| `--strict-iso`, `--extensions=iso` | enforce strict ISO 13211-1..4 with all extensions disabled (default) |
| `--modules=iso\|quintus` | select ISO/IEC 13211-2:2000 (default) or Quintus/SWI file-scoped modules |
| `--ext=LIST` | enable comma-separated extensions: `delimited`, `attvar`, `tabling`, `chr`, `clp`, `clpb`, `clpq`, `clpr`, `clpfd`, `swi-strings`, `swi-dicts`, `rationals` |
| `--extensions=swi` | enable `--modules=quintus` and all SWI-Prolog parity extensions |
| `--occurs-check=false\|true\|error` | initial ISO `occurs_check` flag (`false` default with cycle-safe rational trees) |
| `--unknown=error\|fail` | initial ISO `unknown` predicate handling (`error` default) |
| `--no-direct` | disable shift-free `DirectCall` specialization (force pure 2-cont CPS) |

**Inspection, diagnostics, and code generation.**

| Option | What it does |
|---|---|
| `--parse-only` | lex and parse input Prolog file(s) and stop |
| `--check-only` | resolve modules, expand DCG/CHR/tabling, compile to WAM-lite, run `WamLint`, and stop |
| `--print` | pretty-print parsed file(s) using active operators |
| `--print-canonical` | print parsed file(s) in ISO `write_canonical` form |
| `--dump-tokens` | print lexed tokens with source spans |
| `--dump-ast` | print structural Prolog AST |
| `--dump-wam` | print compiled WAM-lite S-expression IR |
| `--dump-iface` | print resolved module interfaces and fingerprints |
| `--dump-usages` | print per-unit dependency usages |
| `--dump-after=STAGE` | print stage IR: `wam`, `wamtmid`, `mid`, any `MidPipeline` pass, `lower`, `registers`, `stack`, or `all` |
| `--pass-stats`, `--pass-stats=count` | print stage timing, IR sizes, and optional VM instruction counts to stderr |
| `--lint[=LEVEL]` | check level: `off` or `0`..`3` (bare `--lint` is `2`; honors `RUNE_LINT`; level 3 round-trips `WamText` and `MidText`) |
| `--fuel=N` | bound middle-end optimization rewrites to `N` |
| `-O0`, `-O1`, `-O2` | Mid optimization level (default `-O1`) |
| `--loopify=MODE` | where Mid's `simplify` puts a self-tail-recursive function called once at its call as a loop: `auto` (default) where it pays, `on` wherever it may be, `off` nowhere; a setting of Mid's optional optimisations shared by every front end ([ir.md](ir.md), *The optional optimisations' settings*), in the code configuration where it is not `auto`. It acts on a whole program only: with `--standalone`, which compiles one; a program linked with the support layer is compiled a unit at a time |
| `--target=registers\|stack` | target bytecode (`registers` default, or `stack` for `runevm-stack`) |
| `--native` | with `-o`, make this machine's code of the program too, in `P.nat` beside `P.rbc`, for `runevm --native`, or, where the file is not `P.rbc`, an executable ([native.md](native.md), *The other front ends*) |
| `--native=TARGET` | the same for another machine: `x86_64-linux`, `x86_64-windows` or `aarch64-linux` ([native.md](native.md), *The targets*) |
| `--runtime DIR` | what an executable is linked with (`librunevm.a`, `native-link.txt`), which `bin/rprolog` names |

**Libraries, support layer, store, and identity.**

| Option | What it does |
|---|---|
| `--share DIR` | directory containing Prolog libraries (`iso/`, `ext/`, `repl/`; `bin/rprolog` passes it) |
| `--support DIR` | directory containing frozen SML support layer (`registers/`, `stack/`; `bin/rprolog` passes it) |
| `--standalone` | compile pure WAM kernels without linking the SML support layer (single whole `Wam.program`) |
| `--stdlib DIR` | directory containing precompiled stdlib `.pli` metadata, `.rbu` units, and `base_iso.rbl`/`base_swi.rbl` (`RLB1`) bases |
| `--no-stdlib` | ignore precompiled stdlib `.rbl`/`.rbu` layers and lower stdlib modules from source/store instead |
| `--emit-stdlib DIR` | precompile ISO and SWI stdlib `.pli`/`.rbu` units and `base_iso.rbl`/`base_swi.rbl` into `DIR` |
| `--store DIR` | read-write unit store directory (default `.rprolog`; honors `RPROLOG_STORE`) |
| `--no-store` | do not read or write an overlay store (layers and snapshot only) |
| `--layer DIR` | add a read-only store layer (repeatable) |
| `--snapshot DIR` | read-only precompiled library snapshot (`bin/rprolog.layer`; `bin/rprolog` passes it) |
| `--whole` | bypass store, layers, snapshot, and precompiled stdlib, compiling all units fresh (byte-identical to snapshot and warm builds at `-O0`/`-O1`) |
| `--verify-store` | recompile every unit and link fresh and verify byte-identity against the store |
| `--show-units` | report `compiled` vs `cached` status per unit and link to stderr |
| `--prune-store DIR` | drop entries of other compiler identities from `DIR` |
| `--identity` | print rprolog's source-digest identity |
| `--version` | print rprolog version and identity |
| `--help`, `-h` | print the usage summary |

### Precompiled stdlib (`--emit-stdlib`) and per-unit `.rbu` compilation

Unless `--standalone` is set, `-o` compiles each Prolog module as an independent
`.rbu` unit on top of `rprolog.support.layer` using `WamToMid`:

- **`EntryLibrary` vs `EntryInit`:** `iso/boot` uses `EntryInit` (calling
  `PlSupport.rt_init`, installing the initial atom/functor tables, and
  synthesizing the decoupled `system:$meta_call*`, `system:$repeat/0`, and
  `user:$call_compiled/2` dispatchers), while `iso/iso_modules`, `ext/*`,
  user modules (`mod:*`), and optional `-g` query drivers (`rprolog:query`) use
  `EntryLibrary` so they retain their own per-unit initialization without
  resetting `PlSupport`.
- **Per-unit atom/functor remapping and shared control state:** Library and
  user units intern their local atom/functor tables at unit startup through
  `PlSupport.rt_intern_atom` / `rt_intern_functor` into remap arrays used by
  term construction, matching, and constant/struct switches. Catchers,
  delimited-control prompts/continuations, cut barriers, and attributed-variable
  wakeups live in `PlSupport`, keeping `catch/3`/`throw/1`, `reset/3`/`shift/1`,
  cuts, and `freeze/2` wakeups sound across unit boundaries.
- **Decoupled runtime predicate registry and `rprolog:config`:** Each unit's
  entry registers its predicates and module-import aliases in `PlSupport`,
  preserving ISO encapsulation and `PlDynamic` LUV fallback without requiring
  a closed whole-program predicate switch. Between stdlib units and user
  modules, a lightweight `rprolog:config` unit calls `PlSupport.rt_configure` so
  precompiled stdlib `.rbu`s and `base_iso.rbl` / `base_swi.rbl` (`RLB1`) work
  across `--strict-iso`, `--modules=quintus`, `--unknown=fail|error`,
  `--occurs-check`, and custom `--ext=...` selections.
- **Byte-identity:** At `-O0` and `-O1`, `--whole`, snapshot layers, warm
  overlay stores, `--no-stdlib`, and `--stdlib` share identical per-unit `.rbu`
  boundaries, unit identities, and link ordering, yielding byte-identical `.rbc`
  output. `--standalone` preserves whole-program kernel compilation unchanged.
- **Whole-program `--whole -O2` mode:** Passing both `--whole` and `-O2`
  merges all reachable standard library, extension, user, and query `Wam.program`
  units (`joinWamPrograms`), runs `PlCompile.optimizeProgram` (`WamOpt` CFG
  cleanup plus reachability-based dead-predicate and `$meta_call` pruning),
  propagates cross-module `shift_free`, `Det`/`Semidet`, `DirectCall`, and
  unboxed output twins, and lowers once via `WamToMid.compileWholeWithSupport`
  (single closed `rprolog:main` unit with `exports = []`, static atom/functor
  IDs for $O(1)$ `Mid.Case` dispatch, inline `PlSupport.rt_configure`, and no
  `predRegistry` startup registration, compiled through `MidBuilder.compileMidUnit`
  under `Pass.whole = false`) or `WamToMid.compileWhole` (`Pass.whole = true`)
  when `--standalone` is set.

### WAM optimization (`WamOpt`) and `WamToMid` lowering

- **Immediate 63-bit integers (`Fix`):** Small integers (`[-2^62, 2^62 - 1]`)
  use an immediate 63-bit `PlTerm.Fix of int` constructor (canonicalized
  across `PlTerm`, `PlArith`, `WamInterp`, `PlSupport`, and `WamToMid`), with
  overflow promotion to `PlTerm.Int of IntInf.int` and inline `Fix`/`Float`
  arithmetic and comparison fast paths in `WamToMid`.
- **WAM optimization (`WamOpt`):** Before lowering or interpretation,
  `PlCompile` runs multi-argument and nested compound/list clause indexing,
  jump threading, single-predecessor block merging, trivial switch collapse,
  local copy propagation, dead pure-write elimination, and unreachable block
  pruning while preserving exact ISO clause ordering and cut semantics.
- **Mode inference & unboxed output twins:** `PlCompile.inferModes` infers
  per-parameter input/output modes (`ModeIn`, `ModeOut`, `ModeAny`). In
  `WamToMid`, shift-free `Det`/`Semidet` procedures (including local
  `Try`/`Retry`/`Cut` sequences without shared pre-cut joins) emit an
  unboxed-output twin alongside the CPS and direct twins; callers dispatch to
  the unboxed twin only when output arguments are statically known fresh
  unbound or forwarded output holes, and otherwise fall back safely to full
  unification via the boxed direct/CPS entry point. Within blocks,
  `WamToMid` tracks known-dereferenced/tagged registers, defers `PutVar`/`PutInt`
  and pure arithmetic AST construction, and inlines pure predicate tests.

Environment variables: `RPROLOG_STORE` overrides the default `.rprolog` overlay
directory (empty string disables the overlay store, as `--no-store`);
`RPROLOG_INSTRUCTIONS` prints the compiler's VM instruction count to stderr;
`RUNE_LINT` sets the default lint level when `--lint` is not passed;
`RUNE_BASIC_REPL=1` forces basic REPL mode; `XDG_CONFIG_HOME` / `APPDATA` and
`XDG_STATE_HOME` / `LOCALAPPDATA` locate `rprolog/init.pl` and
`rprolog/history`; `VISUAL` / `EDITOR` select the editor launched by `edit/0,1`.

## Standards and SWI-Prolog extensions

**Strict ISO standards (active by default):**

- **ISO/IEC 13211-1:1995 + TC1/TC2/TC3 (General Core):** Full Clause 6 syntax
  and dynamic `op/3` operator grammar (including TC2 `|` at `1105 xfy` and
  strict ISO `- 1` negative literals), Clause 7 execution model (standard term
  order, cycle-safe unification and `occurs_check`, exact ISO cut transparency
  and opaque cut barriers, Logical Update View dynamic database, full `error/2`
  hierarchy), Clause 8 built-ins (term inspection, `sort/2`, `keysort/2`,
  `copy_term/2`, `subsumes_term/2`, `acyclic_term/1`, `findall/3`, `bagof/3`,
  `setof/3`, binary and UTF-8 text streams, `read_term/2,3`, `write_term/2,3`,
  `call/1..N`), and Clause 9 evaluable functors (`IntInf` + IEEE-754 floats,
  strict ISO `round(X) = floor(X + 0.5)`, TC2 `div`, `^`, `xor`, `tan`, `asin`,
  `acos`, `atan2`, `pi`, `min`, `max`).
- **ISO/IEC 13211-2:2000 (Modules):** Interface/body separation
  (`:- module(M). ... :- end_module(M).` and `:- body(M). ... :- end_body(M).`)
  with `export/1`, `import/2`, `reexport/2`, `meta_predicate/1`, strict
  `M:Goal` encapsulation (permission error on private predicates),
  `current_module/1`, and `predicate_property/2`.
- **ISO/IEC TS 13211-3:2025 (DCGs):** `-->/2`, pushback/semicontext rules,
  `{Goal}`, cut threading, control combinators, `call//1..N`, `phrase//1`,
  variable nonterminals, and runtime `phrase/2,3` with tail-call-preserving
  expansion.
- **ISO/IEC WD TS 13211-4 (Unicode quoted text):** Full UTF-8 decoding and
  scalar values `U+0000..U+10FFFF` backed by `lib/unicode`, supporting
  `\xHEX\`, `\uXXXX`, and `\UXXXXXXXX` escapes and rejecting UTF-16 surrogates
  and out-of-range code points.

**Feature-flagged SWI-Prolog 9.0.4 parity extensions (off under `--strict-iso`):**

| Flag | Capabilities |
|---|---|
| `--modules=quintus` | `:- module(M, Exports).`, `:- use_module/1,2`, `:- reexport/1,2`, `library(...)` resolution, operator exports, and Quintus/SWI `M:Goal` dispatch over the shared `PlModule` IR |
| `--ext=delimited` | `reset/3` and `shift/1` via prompt stack + forward-trail capture/replay in 2-continuation CPS |
| `--ext=attvar` | SWI/hProlog attributed variables (`attvar/1`, `put_attr/3`, `get_attr/3`, `del_attr/2`, `get_attrs/2`, `put_attrs/2`, `del_attrs/1`, `copy_term/3`, post-binding `attr_unify_hook/2`, `attribute_goals//1`, `project_attributes/2`) plus `dif/2`, `freeze/2`, `frozen/2`, `when/2` |
| `--ext=chr` | Refined operational semantics $\omega_r$ CHR compiler (`chr_constraint/1`, `chr_type/1`, `chr_option/2`, `<=>`, `==>`, `\`, named rules `@`, guards `|`, `pragma passive`, propagation history, indexed stores, `find_chr_constraint/1`, `chr_show_store/1`) |
| `--ext=clpb` | `library(clpb)` over `lib/bdd`: `sat/1`, `taut/2`, `labeling/1`, `random_labeling/2`, `sat_count/2`, `weighted_maximum/3`, `card/2`, existential `^`, unit propagation, `attribute_goals//1` |
| `--ext=clpq`, `clpr` | `library(clpq)` and `library(clpr)` over `lib/rational` + `lib/simplex`: `{}/1`, `entailed/1`, `inf/2,4`, `sup/2,4`, `minimize/1`, `maximize/1`, `bb_inf/3,4,5`, `dump/3`, `ordering/1`, `clp_type/2`, non-linear suspension, `attribute_goals//1` |
| `--ext=clpfd` | `library(clpfd)` over `lib/fd`: full SWI 9.0.4 export parity (`#=`, `#\=`, `#<`, `#=<`, `#>`, `#>=`, reification, `in`/`ins`/`in_set`, `fdset_*`, `all_different`, `all_distinct`, `global_cardinality`, `element`, `tuples_in`, `scalar_product`, `sum`, `cumulative`, `serialized`, `disjoint2`, `circuit`, `automaton`, `chain`, `lex_chain`, `transpose`, `zcompare`, `label`/`labeling/2` with `ff`/`ffc`/`min`/`max`/`bisect`/B&B `min(E)`/`max(E)`, `attribute_goals//1`) |
| `--ext=tabling` | SWI-parity SLG tabling via delimited control: variant tabling (`:- table/1`), mode-directed answer subsumption (`lattice`, `min`, `max`, `sum`, `po`, `first`, `last`), Well-Founded Semantics (`tnot/1`, delay lists, SCC completion, `call_delays/2`, `call_residual_program/2`, `delays_residual_program/2`, `residual_goals/1`, `library(tables)`), and incremental maintenance (`as incremental`, IDG, `library(increval)`). **Subsumptive tabling is explicitly deferred** (Decision D14; SWI-Prolog itself does not implement it) |
| `--ext=swi-strings` | SWI-7 atomic `string` type, `double_quotes = string`, and `string_*`/`atom_string`/`number_string`/`term_string`/`split_string` predicates |
| `--ext=swi-dicts` | SWI-7 `Tag{k:v}` dict syntax, functional `.` evaluation, `is_dict/1,2`, `dict_create/3`, `dict_pairs/3`, `get_dict/3,5`, `put_dict/3,4`, `del_dict/4`, `select_dict/3`, `>:<`, `:<`, `b_set_dict/3`, `nb_set_dict/3`, `nb_link_dict/3` |
| `--ext=rationals` | Exact `1r3` rational literals (`rational_syntax = natural`), `prefer_rationals`, `rdiv/2`, `rational/1,3`, `numerator/1`, `denominator/1`, `rationalize/1` over `lib/rational` |

`--ext=clp` enables `clpb`, `clpq`, `clpr`, and `clpfd` together;
`--extensions=swi` enables `--modules=quintus` and all extensions above.

## Conformance, readings, and testing

- **Clause table (`tests/pl/conformance.tsv`):** Tracks 382 normative rows
  across ISO 13211-1 (246), ISO 13211-2 (18), ISO TS 13211-3 (19), ISO WD TS
  13211-4 (15), and SWI-Prolog extensions (84).
- **Deviations (`tests/pl/deviations.tsv`):** Empty — rprolog enforces the
  strict ISO text under `--strict-iso` without intentional departures.
- **Readings (`tests/pl/readings.md`):** Documents 12 normative readings
  (`R1`–`R12`) covering STO rational trees, `- 1` negative numbers, TC2 `|`
  operator, unbounded integers, `double_quotes = codes`, ISO 13211-2 strict
  encapsulation, Logical Update View, cut barriers, GC-safe variable order,
  ISO `round/1` (`floor(X + 0.5)`), TC2 `^/2`, and WD TS 13211-4 Unicode
  scalars, recording where `swipl 9.0.4` or `gprolog 1.4.5` depart from strict
  ISO.
- **Suites:** `make test-rprolog` (part of `make check`) runs the unit suites
  (`tests/pl/unit/`), interactive REPL and debugger suites (`tests/pl/repl/`),
  support ABI check (`tests/pl/abi/`), strict ISO conformance and differential
  checks (`tests/pl/iso/`), extension suites (`tests/pl/ext/`), and conformance
  table audit; `make test-lib` runs the Rune-only unit and QuickCheck suites
  for `lib/{rational,bdd,simplex,fd}` (and the host-portable `lib/terminal`
  suites including `readkey.sml` and `session.sml`); `bin/rune-external plconf`
  runs external ISO/DCG/Aquarius conformance corpora. See
  [testing.md](testing.md), *rprolog's tests*.

## Diagnostics

- Front-end syntax, module, DCG, CHR, tabling, and compile errors report
  `FILE:LINE:COL: KIND: MESSAGE` on standard error and exit with status 1.
- Invalid command lines print `rprolog: MESSAGE` and
  `rprolog --help lists supported options` with status 1.
- WAM lint, lowering, ABI mismatch, and damaged read-only layer errors print
  `rprolog: ...` on standard error with status 1.
- Runtime goal failure prints `rprolog: initialization goal failed` (or
  `false.` for query goals) and exits 1; uncaught exceptions print
  `rprolog: uncaught exception: BALL` and exit 1.

## What rprolog does not do

- **LSP or Rune SML REPL integration:** rprolog provides its own built-in
  interactive Prolog REPL and Byrd 6-port debugger (`src/rprolog/repl/`), with
  no integration into Rune's LSP server (`rune-ide`), SML REPL (`rune-repl`),
  `rune-dap`, or `rune-kernel`, like [rhc](rhc.md).
- **Subsumptive tabling:** Explicitly deferred to a follow-up roadmap (Decision
  D14); SWI-Prolog itself does not implement subsumptive tabling.
- **Multi-host SML compilation:** `lib/language/prolog`, `src/rprolog`, and the
  four solver libraries `lib/{rational,bdd,simplex,fd}` are built and tested on
  Rune alone (Decision D17).
- **Mid or VM changes:** rprolog targets Rune's existing `Mid` and VMs
  unchanged; future optimizations (`JoinRec`, contification, unboxed
  constructors, direct `K_REF` variables) are recorded in
  [plans/language/prolog.md](plans/language/prolog.md) for the IR/optimization
  roadmap.
