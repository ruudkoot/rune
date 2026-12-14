# Roadmap: `rprolog` Interactive REPL & Debugger

*Status: done (M0–M10 complete; Gates G0–G4 verified 2026-12-09).*

This roadmap specifies a full-featured interactive Prolog top-level (REPL) and Byrd 6-port source debugger built **directly into `rprolog`**—independent of Rune's SML REPL (`src/repl/`, `rune-repl`)—targeting parity with **SWI-Prolog 9.0.4** alongside the best interactive conveniences of **Scryer Prolog**, **GNU Prolog**, and **SICStus Prolog**, while reusing and cleanly extending Rune's shared terminal libraries (`lib/terminal`, `lib/pretty`, `lib/compiler/util/color.sml`).

It continues [prolog.md](prolog.md) (where `D18` deferred interactive REPL work to keep the initial compiler batch-focused) and mirrors the terminal engineering discipline of [repl.md](../repl.md).

---

## Status

| Milestone | Track | Size | Depends on | Gate | Status |
|---|---|---|---|---|---|
| M0. Research, design interview & roadmap (`docs/plans/language/prolog-repl.md`) | — | S | `prolog.md` G6 | G0 | **done 2026-12-09** |
| M1. `lib/terminal` extensions (`LineEdit.readKey`, `TerminalSession`) & `src/repl/front.sml` adoption | T | M | M0 | G1 | **done 2026-12-09** |
| M2. `WamInterp` live session VM (incremental proc reload, lazy solution cursor, interrupt poll) | E | M | M0 | G1 | **done 2026-12-09** |
| M3. Core interactive top-level loop, multi-line `PlLexer` scanner, `$Var` reuse, SWI `lists` autoload & single-key answer actions | R | M | M1, M2 | G2 | **done 2026-12-09** |
| M4. Answer rendering (cyclic factoring, `attribute_goals//1` residual goals, WFS residual programs, `answer_write_options`, `portray/1`, `print/1,2`, `print_term/2`) | R | M | M3 | G2 | **done 2026-12-09** |
| M5. Interactive code workflow (`consult/1`, `[File]`, `[user]`, `reconsult/1`, `ensure_loaded/1`, `load_files/1,2`, `use_module/1,2`, `make/0`, `listing/0,1`, `portray_clause/1,2`, `source_file/1,2`, `module/1`, `edit/0,1`, `pwd`/`cd`, `protocol/1`, init file) | L | L | M2, M3 | G3 | **done 2026-12-09** |
| M6. Terminal polish: Prolog syntax highlighting, context-aware Tab completion & inline hints, `:commands`, XDG history | T, R | M | M1, M3, M5 | G3 | **done 2026-12-09** |
| M7. Full Byrd 6-port debugger (`trace`, `notrace`, `tracing`, `gtrace`, `debug`, `nodebug`, `spy`, `nospy`, `nospyall`, `leash`, `visible`, `debugging`, `c`/`s`/`l`/`u`/`f`/`r`/`g`/`A`/`w`/`p`/`d`/`+`/`-`/`L`/`m`/`C`/`b`/`a`/`n`/`e`/`h`) | D | L | M1, M2, M5 | G4 | **done 2026-12-09** |
| M8. Signals, `break/0` nested levels, `abort/0`, `shell/0,1,2` & `Ctrl-C` interrupt action menu | E, D | M | M1, M2, M3, M7 | G4 | **done 2026-12-09** |
| M9. Diagnostic & interactive utilities (`time/1`, `statistics/0,2`, `format/2,3`, `help/0,1`, `apropos/1`, `toplevel_*` flags) | L | M | M3, M5 | G4 | **done 2026-12-09** |
| M10. Headless `Emulator` + PTY + `swipl` differential test suites, `docs/rprolog.md` & `docs/testing.md` updates & release gate | Q | M | M1–M9 | G4 | **done 2026-12-09** |

**Tracks:** `T` = `lib/terminal` & terminal UI, `E` = `WamInterp` execution engine, `R` = REPL loop & answer rendering, `L` = interactive Prolog libraries & loader, `D` = Byrd debugger & signals, `Q` = tests & docs.

---

## Ecosystem Research & Parity Baseline

### What ISO/IEC 13211 Standardizes vs. Leaves Implementation-Defined

ISO/IEC 13211-1:1995 (and Parts 2–4) **explicitly excludes** the interactive top-level loop, prompts, solution enumeration keys, file-consulting shortcuts (`consult/1`, `[File]`, `make/0`), clause listing, and debuggers. What ISO *does* standardize that the REPL builds upon:

- `halt/0,1`, `read_term/2,3`, `write_term/2,3`, `op/3`, `current_op/3`, `set_prolog_flag/2`, `current_prolog_flag/2`, `current_predicate/1`, `predicate_property/2`, `current_module/1`, `catch/3`, `throw/1`, `asserta/1`, `assertz/1`, `retract/1`, `retractall/1`, `abolish/1`, `clause/2`, `include/1`, `ensure_loaded/1`, and `occurs_check` / rational-tree semantics.

### Cross-Implementation Feature Matrix

Probed live on installed `swipl 9.0.4` and `gprolog 1.4.5`, and surveyed across Scryer Prolog, SICStus Prolog, XSB, and Trealla Prolog:

| Feature Area | SWI-Prolog 9.0.4 | GNU Prolog 1.4.5 | Scryer Prolog | SICStus / XSB | `rprolog` Target |
|---|---|---|---|---|---|
| **Entry & CLI** | Auto-enters REPL when no `-g`/`-t`; `-q`, `-s`/`-l` load | Auto-enters REPL | Auto-enters REPL | Auto-enters REPL | Auto-enter when no `-g`/`-o`/`--check-only`; `-i`/`--repl` to enter after files/`-g`; `-q`, `--basic`, `--color`, `--no-init` |
| **Prompts** | `?- `, `[1] ?- `, `[debug] ?- `, `[trace] ?- `, `m: ?- ` (`toplevel_prompt`) | `\| ?- ` | `?- ` | `\| ?- ` | `?- ` default with break depth `[N]`, `[debug]`/`[trace]`, non-`user` module prefix, `toplevel_prompt` |
| **Line editing** | libedit/readline, history, completion, ANSI colors | linedit, history, completion | rustyline, history, multi-line | readline/editline | `lib/terminal` `LineEdit` (Emacs + Vi, multi-line, Ctrl-R, undo, kill ring, kitty keys, bracketed paste, Prolog highlighting, Tab completion + faint hints, OSC 133, `PROMPT_SP`, basic fallback) |
| **Single-key answer actions** | `;`/`Space`/`n`/`Tab` (redo), `Enter`/`.`/`c`/`a` (stop), `w` (write), `p` (print), `t` (trace&redo), `b` (break), `*` (choicepoint), `h`/`?` (help) | `;` (next), `a` (all), `Enter` (stop), `?` (help) | `Space`/`;` (next), `a` (all), `f` (next 5), `w` (write), `Enter`/`.` (stop), `h` (help) | `;` (next), `Enter` (stop), `w`/`p`/`d`, `b`, `h` | SWI keys (`;`/`Space`/`n`/`Tab`, `Enter`/`.`/`c`, `w`, `p`, `t`, `b`, `*`, `h`/`?`) **plus** Scryer/GNU `a` (all remaining) and `f` (next 5) |
| **Answer rendering** | Named vars, `true.`/`false.`, `$Var` binding reuse, cyclic factoring (`A = f(A)`), `attribute_goals//1` residual goals, WFS `undefined` residual programs, `answer_write_options` (`max_depth(10)`), `toplevel_print_anon` | Named vars, `yes`/`no`, FD domains | Named vars, `true.`/`false.`, rational trees, CLP/dif residual goals | Named vars, `project_attributes`/`attribute_goals`, XSB WFS residuals | Full SWI parity: named vars, `$Var` reuse, cyclic factoring, `copy_term/3` + `attribute_goals//1` residual goals, WFS residual programs, `answer_write_options`, `portray/1`/`print/1` |
| **Code & session workflow** | `consult/1`, `[File]`, `[user]`, `reconsult/1`, `make/0`, `listing/0,1`, `portray_clause/1,2`, `edit/0,1`, `module/1`, `pwd`/`cd`/`working_directory/2`, `protocol/1`/`noprotocol/0`, init file | `consult/1`, `[File]`, `[user]`, `listing/0,1`, `change_directory/1` | `consult/1`, `[File]`, `use_module/1`, `listing/1` | `consult/1`, `[File]`, `[user]`, `reconsult/1`, `make/0`, `listing/0,1`, `module/1` | Full SWI CLI workflow (`consult/1`, `[File]`, `[user]`, `reconsult/1`, `make/0`, `listing/0,1`, `portray_clause/1,2`, `edit/0,1`, `module/1`, `pwd`/`cd`/`working_directory/2`, `protocol/1`/`noprotocol/0`, `~/.config/rprolog/init.pl`) |
| **Debugger** | Byrd 6-port (`Call`, `Exit`, `Redo`, `Fail`, `Unify`, `Exception`): `trace`/`notrace`/`debug`/`nodebug`/`debugging`/`spy`/`nospy`/`nospyall`/`leash`/`visible`, single-key `c` `s` `l` `u` `f` `r` `g` `A` `w` `p` `d` `+` `-` `L` `m` `C` `b` `a` `e` `h` | Byrd 4-port + exception, `trace`/`debug`/`spy`/`leash` | Basic trace/spy | Byrd 4/6-port + `retry`/`skip`/`leap`/`backtrace` | Full SWI Byrd 6-port tracer & debugger including trail-rewinding `r` (retry), `g` (backtrace), `A` (alternatives), `u` (up), `f` (fail), `s` (skip), `l` (leap), `+`/`-`, `L`, `m`, `C`, `b`, `a`, `e`, `h` |
| **Signals & break levels** | `Ctrl-C` menu (`a`/`b`/`c`/`e`/`t`/`d`/`h`), nested `break/0` (`[N] ?-`), `abort/0` | `Ctrl-C` menu, `break/0`, `abort/0` | `Ctrl-C` interrupt | `Ctrl-C` menu, `break/0`, `abort/0` | Full `Ctrl-C` menu via `Runtime.catchInterrupt`, nested `break/0`, `abort/0` |
| **Utilities & diagnostics** | `time/1`, `statistics/0,2`, `format/2,3`, `portray/1`, `print/1`, `print_term/2`, `help/0,1`, `apropos/1` | `statistics/0,2`, `format/2,3`, `portray_clause/1` | `time/1`, `format/2,3`, `portray_clause/1` | `time/1`, `statistics/0,2`, `format/2,3`, `help/1`, `portray/1` | All of the above (`time/1`, `statistics/0,2`, `format/2,3`, `portray/1`, `print/1`, `print_term/2`, `help/0,1`, `apropos/1`) plus non-colliding `:commands` |

---

## Audit of Rune's Shared Libraries (`lib/terminal` vs. `src/repl`)

Before designing `rprolog`'s REPL, we audited `lib/terminal`, `lib/pretty`, `lib/basis`, `lib/compiler/util/color.sml`, and `src/repl` to identify what is already reusable vs. what needs refactoring:

- **Already reusable under `lib/` (no refactoring required):**
  - `lib/terminal`: `LineEdit` / `LineEditFn` (Emacs + Vi keymaps, multi-line `isComplete`, Tab `complete`, inline `hint`, byte-range `highlight`, Ctrl-R search, undo, kill ring, kitty keyboard protocol, bracketed paste, grapheme width wrapping, basic-mode fallback), `Device` / `PosixDevice`, `Key`, `Style`, `History` (`History.load {file, limit}` accepts any path), and `Emulator` (headless terminal emulator for PTY-free testing).
  - `lib/pretty`: Wadler–Lindig `Pretty` (`render`, `renderWith`, `annotate`, `group`, `nest`, `align`).
  - `lib/basis`: `Terminal` (`enter`, `quiet`, `leave`, `read`, `size`, `resizes`) and `Runtime` (`catchInterrupt`, `maskInterrupt`, `stats`, `profile`).
  - `lib/compiler/util/color.sml` (already linked into `rprolog` via `lib/compiler/mid.build`): Rune's semantic palette (`repl.prompt`, `repl.hint`, `repl.menu`, `repl.search`, `repl.partial-line`, `repl.ui`, `repl.name`, `repl.interrupt`, `syn.*`).
- **Two small gaps to refactor into `lib/terminal` (Milestone `M1`):**
  1. **`LineEdit.readKey`:** `lib/terminal/line_edit_fn.sml` keeps its typeahead queue (`ahead : (Key.event list * Key.decoder) ref`) private and exposes only full-line `readLine`. Prolog's three single-key unbuffered prompts (answer actions, debugger ports, `Ctrl-C` menu) must consume queued typeahead without dropping keys or duplicating escape-sequence decoding. Adding `readKey` directly to `LINE_EDIT` / `LineEditFn` shares `ahead`, `Key.decoder`, kitty mode, and basic-mode fallback cleanly across all Rune programs.
  2. **`TerminalSession` (`lib/terminal/session_{sig,fn,}.sml`):** ~90 lines of generic terminal-session plumbing currently live in `src/repl/front.sml` (`wrapStdIn`/`shellLike` releasing `Terminal.quiet` whenever user code reads `stdIn`, OSC 133 `A`/`C`/`D` prompt/output marks, and zsh-style `PROMPT_SP` `%` partial-line handling). Extracting this as portable `TerminalSessionFn (structure Device : DEVICE)` (`annotate "demand"`) + Rune instantiation `TerminalSession` (`annotate "demand" "host=no"`) lets both `src/repl/front.sml` and `src/rprolog/repl/` share one tested implementation while preserving `lib/terminal`'s host-compiler portability (`tests/runner/libhosts.sml`).

---

## Decisions (`D1`–`D12`)

All decisions were resolved with the owner during the `/grill-me` design interview on 2026-12-09:

| Decision | Choice | Status |
|---|---|---|
| **D1. Execution model** | Live `WamInterp` session VM with incremental procedure table + dynamic `PlDb` (instant consult/make/`[user]`, full zero-overhead Byrd 6-port debugger, native `Ctrl-C`/`break`/`abort`; batch `-o` `Mid` compiler unchanged) | **Decided 2026-12-09** |
| **D2. Parity scope** | Full SWI-Prolog 9.0.4 + Scryer/SICStus CLI parity (minus GUI/XPCE): single-key answer loop, `$Var` reuse, cyclic/residual/WFS rendering, `consult`/`[File]`/`[user]`/`make`/`listing`/`edit`/`module`/`protocol`, full Byrd 6-port debugger (incl. `r` retry, `g` backtrace, `A` alternatives), `Ctrl-C` menu, `break`/`abort`, `time`/`statistics`/`format`/`portray`/`print`/`help`/`apropos`, `lib/terminal` editing/highlighting/completion | **Decided 2026-12-09** |
| **D3. CLI launch & strict-ISO default** | Auto-enter REPL when invoked with no `-g`/`-o`/`--check-only` (and explicit `-i`/`--repl` to enter REPL after loading files or running `-g` goals); keep `--strict-iso` default on CLI (`prolog.md` D7), exposing interactive top-level utilities in the REPL shell while keeping SWI syntax/CLP/CHR/tabling behind `--extensions=swi` / `--ext=...` / `:ext` / init file | **Decided 2026-12-09** |
| **D4. `lib/terminal` refactor** | Add `LineEdit.readKey` (sharing `ahead` typeahead + `Key.decoder` + basic-mode fallback) and extract portable `TerminalSessionFn` + `TerminalSession` (`wrapStdIn`/`shellLike`, OSC 133, `PROMPT_SP`) into `lib/terminal`, shared by both `src/repl/front.sml` and `src/rprolog/repl/` | **Decided 2026-12-09** |
| **D5. Single-key answer actions** | SWI-9.0.4 keys (`;`/`Space`/`n`/`Tab` = redo, `Enter`/`.`/`c` = stop, `w` = write, `p` = print, `t` = trace&redo, `b` = break, `*` = choicepoint, `h`/`?` = help) **plus** Scryer/GNU `a` = print all remaining solutions and `f` = next 5 solutions | **Decided 2026-12-09** |
| **D6. `:commands` vs. pure Prolog** | Pure Prolog predicates for all Prolog operations (`consult/1`, `make/0`, `listing/0,1`, `trace/0`, `spy/1`, `break/0`, `abort/0`, `time/1`, `statistics/0,2`, `help/0,1`, `set_prolog_flag/2`) **plus** optional non-colliding `:commands` for shell/editor/compiler controls (`:help`, `:keys vi\|emacs`, `:color`, `:ext`, `:wam P/A`, `:clear`, `:quit`) | **Decided 2026-12-09** |
| **D7. Live reload & `listing/0,1`** | Incremental live `WamInterp` proc table (remapping newly consulted units' atom/functor IDs into the running `PlTerm.state`, replacing/abolishing procs in place without resetting `PlDb`/flags/streams/tables) + retain `PlAst` clause snapshots per predicate for static+dynamic `listing/0,1` & `portray_clause/1,2` + file `mtime` tracking for `make/0` | **Decided 2026-12-09** |
| **D8. XDG config & history paths** | Separate XDG files from Rune's SML REPL: `$XDG_CONFIG_HOME/rprolog/init.pl` (`~/.config/rprolog/init.pl`, skipped with `--no-init`) and `$XDG_STATE_HOME/rprolog/history` (`~/.local/state/rprolog/history`, limit 1000 via `History.load`) | **Decided 2026-12-09** |
| **D9. Byrd 6-port debugger completeness** | Full Byrd 6-port (`Call`, `Exit`, `Redo`, `Fail`, `Unify`, `Exception`) including trail-rewinding `r` (retry goal at level), `g` (frame backtrace), and `A` (choicepoint alternatives), with zero overhead when `debug = false` and `trace = false` | **Decided 2026-12-09** |
| **D10. Separation from Rune REPL** | Built directly into `rprolog` (`src/rprolog/repl/` + `share/rprolog/repl/`); zero integration with `rune-repl`, `rune -i`, `rune-dap`, or `rune-kernel` | **Decided 2026-12-09** |
| **D11. Host-build rule** | `lib/terminal` portable files (`line_edit_fn.sml`, `session_sig.sml`, `session_fn.sml`) remain host-portable (`make test-lib-hosts` green); Rune-specific `session.sml` is `host=no`; `lib/language/prolog` and `src/rprolog` remain Rune-only (`prolog.md` D17) | **Decided 2026-12-09** |
| **D12. Roadmap location** | Standalone roadmap at `docs/plans/language/prolog-repl.md` | **Decided 2026-12-09** |

---

## Architecture & Module Layout

### Repository Touches

```text
lib/terminal/
  line_edit_sig.sml            # + key_result, readKey
  line_edit_fn.sml             # + readKey sharing `ahead` + Key.decoder + basic fallback
  session_sig.sml              # NEW (portable): signature TERMINAL_SESSION
  session_fn.sml               # NEW (portable): functor TerminalSessionFn
  session.sml                  # NEW (host=no): structure TerminalSession
  library.build                # export TerminalSession, TerminalSessionFn, TERMINAL_SESSION

src/repl/
  front.sml                    # thin adoption of TerminalSession (removes duplicated plumbing)

lib/language/prolog/
  wam/
    wam_interp_sig.sml         # + live proc load/replace/abolish, lazy cursor, debug & interrupt hooks
    wam_interp.sml             # incremental proc remapping, step-yielding cursor, Byrd 6-port tracer
  runtime/
    pl_builtins.sml            # + format/2,3, statistics/0,2, working_directory/2, protocol/1,
                               #   portray/1, print/1, print_term/2, toplevel_* flags, repl hook callbacks

share/rprolog/
  repl/
    toplevel.pl                # NEW: consult/1, [File], [user], reconsult/1, ensure_loaded/1,
                               #      load_files/1,2, use_module/1,2, make/0, listing/0,1,
                               #      portray_clause/1,2, edit/0,1, source_file/1,2, module/1,
                               #      typein_module/1, pwd/0, cd/0,1, working_directory/2,
                               #      protocol/1, noprotocol/0, time/1, statistics/0,2,
                               #      format/2,3, portray/1, print/1,2, print_term/2,
                               #      trace/0, notrace/0, tracing/0, gtrace/0, debug/0,
                               #      nodebug/0, debugging/0, spy/1, nospy/1, nospyall/0,
                               #      leash/1, visible/1, break/0, abort/0, shell/0,1,2,
                               #      help/0,1, apropos/1

src/rprolog/
  options.sml                  # + -i/--repl, -q/--quiet, --basic, --color=..., --no-init, --history=..., --no-history, --keys=...
  main.sml                     # auto-enter REPL when no -g/-o/--check-only, or when -i/--repl
  repl/
    repl_session.sml           # live WamInterp session, PlDb/PlTabling/PlSolvers, loaded file registry,
                               # PlAst clause store, $Var bindings, break stack, type-in module, lists SWI autoload
    repl_front.sml             # lib/terminal LineEdit + TerminalSession + Color + XDG init/history
    repl_scan.sml              # multi-line Prolog full-stop `.` completeness scanner over PlLexer
    repl_highlight.sml         # token-level Prolog syntax highlighter over Rune's Color palette
    repl_complete.sml          # context-aware Tab completion & faint hints (preds, mods, libs, files, flags, :cmds)
    repl_answer.sml            # answer renderer (cyclic factoring, attribute_goals//1, WFS residuals,
                               # $Var recording, answer_write_options, w/p re-render) & single-key loop
    repl_loader.sml            # incremental consult/1, [File], [user], reconsult/1, ensure_loaded/1,
                               # load_files/1,2, use_module/1,2, make/0, listing/0,1, portray_clause/1,2, edit/0,1, source_file/1,2
    repl_debug.sml             # Byrd 6-port tracer/debugger UI & state (spy, leash, visible, retry, backtrace, A)
    repl_commands.sml          # optional :commands (:help, :keys, :color, :ext, :wam, :clear, :quit)
    repl_help.sml              # built-in predicate/operator/topic index for help/0,1 & apropos/1
    repl_loop.sml              # top-level loop, break/0 recursion, abort/0, Ctrl-C interrupt menu

rprolog.build                  # add `terminal pretty` to `libraries` and `src/rprolog/repl/*.sml` to `files`
tests/lib/terminal/            # + readkey.sml, session.sml (portable, also in tests/runner/libhosts.sml)
tests/pl/unit/wam_session.sml  # NEW: live WamInterp reload, runInteractive, interrupts, Byrd 6-port + retry
tests/pl/repl/                 # NEW: repl_emulator.sml, repl_transcript.sml (incl. swipl diff), repl_pty.sml
tests/runner/plchecks.sml      # register `pl/unit/wam_session` and `pl/repl/*` jobs under `test-rprolog` and `check`
```

**Untouched:** `lib/compiler/core/mid.sml`, `lib/compiler/backend/low.sml`, `src/isa/`, `runtime/`, `lib/basis/`, and `src/repl/{repl,engine,protocol,debug,commands,complete,highlight}.sml` (`tests/runner/libhosts.sml` gained only the portable `terminal.readkey` and `terminal.session` entries; `lib/language/prolog` stays Rune-only).

---

## Key Interface Specifications

### 1. `lib/terminal` Additions (`M1`)

#### `LINE_EDIT.readKey` (in `lib/terminal/line_edit_sig.sml` & `line_edit_fn.sml`)

```sml
(* Outcome of reading a single unbuffered keystroke (for answer, tracer,
   or interrupt prompts). *)
datatype key_result =
    KeyEvent of Key.event
  | KeyInterrupted
  | KeyEnd

(* `readKey {prompt, promptStyle, basic, escapeTimeout}` draws `prompt` (styled
   with `promptStyle` when not basic) and returns the next single keystroke
   without waiting for Enter on a terminal.

   Consumes queued keys from `LineEdit`'s internal `ahead` typeahead buffer
   first so keys typed ahead across `readLine` and `readKey` boundaries are
   never lost. In basic mode (or on a pipe/dumb terminal), reads a line via
   `TextIO.inputLine` and returns its first non-newline character (or
   `Named (Enter, none)` for an empty line). *)
val readKey : {prompt : string, promptStyle : Style.style,
               basic : bool, escapeTimeout : Time.time} -> key_result
```

#### `TERMINAL_SESSION` (in `lib/terminal/session_sig.sml`, `session_fn.sml`, `session.sml`)

```sml
signature TERMINAL_SESSION =
sig
  type t

  (* `create {editing}` initializes terminal session state; probes whether the
     host terminal accepts OSC 133 prompt/output marks (VS Code, WezTerm,
     iTerm2, Ghostty, Kitty, Windows Terminal; never under Emacs/dumb/pipes). *)
  val create : {editing : bool} -> t

  val editing : t -> bool
  val marking : t -> bool
  val setMarking : t * bool -> unit
  val width : t * int -> int          (* terminal columns when editing, else fallback *)
  val mark : t * string -> unit       (* emits OSC 133 `A` / `C` / `D;0` / `D;1` when enabled *)
  val freshLine : t * string -> unit  (* emits zsh-style PROMPT_SP `%` using pre-styled marker *)
  val noteRunning : t -> unit         (* marks cursor potentially mid-line before user code runs *)
  val holding : t -> bool
  val noteHolding : t * bool -> unit
  val hold : t -> unit                (* puts terminal in `Device.quiet` while user code runs *)
  val release : t -> unit             (* leaves quiet/raw mode *)
  val shellLike : t * (unit -> 'a) -> 'a
  val wrapStdIn : t -> unit           (* wraps `TextIO.stdIn` reader in `shellLike` *)
end
```

### 2. `WamInterp` Live Session, Lazy Solution Cursor & Byrd 6-Port Debugger (`M2`, `M7`)

Today `WamInterp` only offers eager `runFirst` / `runAll` over an immutable `Wam.program`. For an interactive REPL that pauses at each solution (holding live choicepoints for `;`, `a`, `f`, `t`, `b`, `*`), hot-reloads files without losing state, handles `Ctrl-C`, and steps through Byrd 6-port debugging with `retry`, `WAM_INTERP` gains four clean, orthogonal capabilities:

1. **Incremental live procedure loading & remapping:**
   ```sml
   (* Remaps atom & functor IDs from `unitProg` into `vm`'s live `PlTerm.state`,
      installing/replacing its procedures in place without disturbing `PlDb`,
      streams, flags, tables, or solver state. *)
   val loadProcedures : vm * Wam.program -> unit
   val abolishProcedure : vm * Wam.pi -> unit
   val hasProcedure : vm * Wam.pi -> bool
   val allProcedures : vm -> Wam.pi list
   val lookupProcedure : vm * Wam.pi -> Wam.proc option
   ```
   - Internally, `procs` in `WamInterp.vm` becomes a mutable hash/map (`Wam.pi -> compiled_proc` ref) so `lookupProc` is $O(1)$ and hot-reloading a file immediately takes effect for subsequent calls while preserving active call frames.
   - `loadProcedures` computes `atomRemap : int vector` and `functorRemap : int vector` via `PlTerm.internAtom` / `PlTerm.internFunctor` on the live `PlTerm.state`, rewrites all `Wam.instr` IDs in the new unit, and updates the live proc table.

2. **Lazy solution cursor (pausing at choicepoints for `;`/`a`/`f`/`b`/`t`):**
   ```sml
   (* Result of yielding a solution to the interactive REPL callback. *)
   datatype sol_action =
       SolStop                    (* accept solution, unwind choicepoints and return *)
     | SolRedo                    (* backtrack to next solution *)
     | SolTraceRedo               (* enable tracing and backtrack to next solution *)

   datatype interactive_outcome =
       InterDone
     | InterFailure
     | InterUncaught of PlTerm.term
     | InterStepLimit
     | InterAborted
     | InterExit of int

   (* `runInteractive (vm, pi, args, onSolution)` executes `pi(args)` and invokes
      `onSolution {args, hasMore, choiceDepth}` at each solution *before*
      unwinding the trail (so attributed variables, residual goals, WFS delays,
      and nested `break/0` see the exact live state of the solution!). *)
   val runInteractive :
     vm * Wam.pi * PlTerm.term list
     * ({args : PlTerm.term list, hasMore : bool, choiceDepth : int} -> sol_action)
     -> interactive_outcome
   ```
   - Notice why invoking `onSolution` **directly inside `sk`** (before calling `fk`) is ideal in `WamInterp`'s 2-continuation CPS architecture:
     - **Zero thread/coroutine machinery needed** and **constant implementation complexity**!
     - `hasMore` is exact: `WamInterp` knows whether `fk` is the top-level sentinel failure continuation (deterministic answer -> print `.` without prompting!) or a live choicepoint (nondeterministic -> pause for `;`/Space/Enter/`a`/`f`/`w`/`p`/`t`/`b`/`*`/`h`!).
     - Calling `break/0` from inside `onSolution` simply recurses into `ReplLoop.runLevel (level + 1)` while the paused solution's trail and choicepoints stay intact on the stack; exiting the break level returns directly to the answer prompt!
     - `SolStop` raises an internal `StopQuery` exception (caught by `runInteractive`, unwinding trail/solvers cleanly to the query entry mark); `SolRedo` simply invokes `fk ()`!

3. **Interrupt & `abort/0` escape:**
   - `WamInterp` checks an `interrupt_flag : bool ref` (or catches `SML90.Interrupt` raised by `Runtime.catchInterrupt` at safe VM poll points) inside `execInstrs` / `enterProc`, invoking an `on_interrupt : unit -> interrupt_action` callback (`Cont` | `Abort` | `Trace` | `Debug` | `Break` | `Exit`)!
   - `Abort` raises `ReplAbort`, unwinding trail, solver checkpoints, catchers, prompts, and active break level cleanly back to the current REPL level's `?- ` prompt (matching SWI's `abort/0` behavior: returns to top-level level 0, clearing pending debugger/trace state).

4. **Byrd 6-port debugger hook (`M7`):**
   ```sml
   datatype debug_port = PortCall | PortExit | PortRedo | PortFail | PortUnify | PortException

   type debug_frame = {
     inv : int,               (* monotonic invocation number *)
     depth : int,             (* call nesting depth *)
     pi : Wam.pi,             (* predicate indicator *)
     goal : PlTerm.term,      (* live goal term (deref'd at port) *)
     clauseIdx : int option,  (* matched clause index at Unify port *)
     trailMark : int,         (* trail mark at Call entry — enables `r` retry! *)
     solverMark : int,        (* solver mark at Call entry — enables `r` retry! *)
     hasAlt : bool            (* active choicepoint indicator for `A` alternatives *)
   }

   datatype debug_cmd =
       DbgCreep
     | DbgSkip
     | DbgLeap
     | DbgUp
     | DbgFail
     | DbgRetry of int option (* NONE = current inv, SOME inv = retry ancestor inv *)
     | DbgAbort
     | DbgNodebug
     | DbgExit

   val setDebugHook : vm * (debug_port * debug_frame * debug_frame list -> debug_cmd) option -> unit
   ```
   - **Zero-overhead fast path:** `debug_active : bool ref` is checked with a single ref-deref on `enterProc`; when `false`, `WamInterp` runs at full untraced speed with zero frame allocation!
   - **Exact `r` (retry) semantics:** Each traced `debug_frame` records `(trailMark, solverMark, copiedInitialArgs)` at `Call` entry. Choosing `r` (or `[inv] r`) raises an internal `RetryFrame targetInv` caught by the matching traced `enterProc`, which rewinds `PlTerm.trailUndo`, `solver_trail.restore`, and `PlTerm.clearWakeups`, restores the initial arguments, and re-enters the predicate at `Call`!
   - **Internal helper hiding:** Compiler-generated `$ite_*`, `$cond_*`, `$catch_*`, `$call_*`, `$tabled_worker$*`, and `boot.pl` internal `$*` frames are automatically marked hidden unless the user toggles `debug_show_system` / `C` context mode, keeping traces clean and SWI-idiomatic.

---

## Detailed Feature Specifications

### CLI Options & Entry (`D3`, `D8`)

| Invocation / Flag | Behavior |
|---|---|
| `rprolog` (no files, no `-g`, no `-o`, no `--check-only`) | Launches interactive REPL (`--strict-iso` default) |
| `rprolog FILE.pl ...` (no `-g`, no `-o`, no `--check-only`) | Loads `FILE.pl ...`, runs `initialization/1` directives, then enters interactive REPL (if `stdin` is a TTY or `-i` is given; if non-interactive batch script with `initialization(halt)`, exits as before!) |
| `rprolog -i` / `rprolog --repl` | Forces entering interactive REPL after loading files and/or executing `-g GOAL` |
| `-q` / `--quiet` | Suppresses startup banner and informational `% ... compiled` load lines |
| `--basic` | Forces basic line-at-a-time mode (no raw mode, no ANSI escapes; also automatic on pipes, `TERM=dumb`, Emacs `comint`, or `RUNE_BASIC_REPL=1`) |
| `--color=auto\|always\|never` | Controls terminal coloring via Rune's `Color` palette (default `auto`) |
| `--no-init` | Skips loading `$XDG_CONFIG_HOME/rprolog/init.pl` (`~/.config/rprolog/init.pl`) |
| `--history=FILE` / `--no-history` | Overrides or disables `$XDG_STATE_HOME/rprolog/history` |
| `--keys=emacs\|vi` | Initial `LineEdit` keymap (default `emacs`; also changeable live via `:keys` or `set_prolog_flag(rprolog_keys, vi)`) |

*(All existing batch flags `-o`, `-g`, `--all-solutions`, `--strict-iso`, `--modules=...`, `--ext=...`, `--extensions=swi`, `--occurs-check=...`, `--dump-*`, `--store`, `--snapshot`, `--whole`, etc. remain 100% backward-compatible!)*

### Prompt Format, Multi-Line Input, Highlighting & Completion (`M3`, `M6`)

- **Prompts:**
  - Default top-level: `?- ` (styled with `repl.prompt`), continuation line: `|    ` (aligned with `?- `).
  - Active flags/context shown SWI-style via `toplevel_prompt` (default `'~m~d~l~! ?- '`):
    - Non-`user` type-in module: `mymod:  ?- `
    - Debugger active: `[debug]  ?- ` or `[trace]  ?- `
    - Break level `N >= 1`: `[N]  ?- `
    - `[user]` live consult prompt: `|: ` (terminated by `end_of_file.` or `Ctrl-D`).
- **Multi-line completeness (`repl_scan.sml`):** Uses `PlLexer` in streaming mode: `Enter` submits when the buffer is blank, a `:command`, or ends with an unquoted full-stop `.` (followed by whitespace or EOF, with all parentheses/brackets/braces/quotes/block-comments closed). Otherwise `Enter` inserts a newline and shows the continuation prompt (and `Alt-Enter` always inserts a newline).
- **Syntax highlighting (`repl_highlight.sml`):** Tokenizes with `PlLexer` and maps tokens onto Rune's shared `Color` palette:
  - Variables (`X`, `_Foo`) -> `syn.type` / `repl.name`; anonymous `_` -> `repl.hint`
  - Atoms & functors -> default / `syn.ident`; built-in control operators (`,`, `;`, `->`, `!`, `:-`, `-->`, `\+`) -> `syn.keyword`
  - Numbers (int, float, rational) -> `syn.number`
  - Strings & quoted atoms -> `syn.string`
  - Comments (`%`, `/* */`) -> `syn.comment`
  - `$Var` top-level bindings -> `syn.ctor`
  - Unclosed quotes/comments or lexer errors -> `syn.error`
- **Tab completion & faint hints (`repl_complete.sml`):**
  - Context-sensitive based on cursor prefix:
    - After `:` at start of line -> `:commands` (`:help`, `:keys`, `:color`, `:ext`, `:wam`, `:clear`, `:quit`)
    - Inside `consult('...`, `['...`, `use_module('...` -> filesystem `.pl` paths
    - Inside `library(...)` -> built-in `share/rprolog/{iso,ext}` library names
    - After `Mod:` -> exported (or visible) predicates of `Mod`
    - Inside `set_prolog_flag(` / `current_prolog_flag(` -> known Prolog flag names
    - Inside `spy(` / `listing(` / general goal position -> visible predicates (`name` or `name/arity`), built-ins, and operators; after `$` -> active `$Var` top-level binding names!
  - Single-match prefix automatically shown as a faint inline hint (accepted by `Right` or `Ctrl-E`).

### Answer Rendering & Single-Key Actions (`M3`, `M4`, `D5`)

- **Query variable tracking & `$Var` binding reuse:**
  - Parses query with `PlParser` retaining source variable names (excluding `_` and `_Named` unless `toplevel_print_anon = true` — note SWI prints `_A` only when referenced or when `toplevel_print_anon = true`, skipping leading `_` singletons).
  - Pre-substitutes any `$Name` tokens referencing previously stored top-level bindings (when `toplevel_bindings` is enabled; SWI's `$Var` feature, printed back as e.g. `Y = $X` or `Y = [1, 2, 3]` and updated on accepted answers when term size `<= toplevel_var_size`).
- **Answer formatting (`repl_answer.sml`):**
  - **Deterministic success with no displayed variables / residuals:** prints `true.`
  - **Failure / no more solutions:** prints `false.`
  - **Substitutions:** prints `X = 1,\nY = [a, b]` using `answer_write_options` (default `[quoted(true), portray(true), max_depth(10), spacing(next_argument)]`), pretty-wrapped to `TerminalSession.width` via `lib/pretty`, collapsing equal variables (`X = Y`) and factoring cyclic rational trees (`A = f(A)` / `_S1 = f(_S1), A = _S1` per `toplevel_print_factorized`).
  - **Attributed-variable residual goals:** collects attributed variables reachable from query variables via `attvar:copy_term/3` (`project_attributes/2` + `attribute_goals//1`) and prints residual goals cleanly after bindings (`Z in 1..3`, `dif(X, 1)`, `clpb:sat(X#Y)`, `{X > 5}`).
  - **Well-Founded Semantics (WFS) undefined answers:** when `toplevel_list_wfs_residual_program = true` and the answer carries non-empty WFS delay lists (`call_delays/2` / `delays_residual_program/2`), prints SWI-style `% Undefined:` followed by the residual program clauses!
- **Single-key action prompt** (only shown when `hasMore = true`; deterministic answers end immediately with `.`!):

  | Key(s) | Action |
  |---|---|
  | `;`, `Space`, `n`, `Tab` | Redo — backtrack for next solution (prints ` ;` then newline) |
  | `Enter`, `.`, `c` | Stop — accept solution, cut remaining choicepoints (prints `.`) |
  | `a` | All — print all remaining solutions without further prompting (GNU/Scryer) |
  | `f` | Next 5 — print up to 5 more solutions, then prompt again (Scryer) |
  | `w` | Write — re-display current answer with `quoted(true), portray(false), max_depth(0)` (untruncated) |
  | `p` | Print — re-display current answer with `answer_write_options` (`portray(true)`) |
  | `t` | Trace & redo — turn on `trace`, then backtrack to next solution |
  | `b` | Break — enter nested break level `[N] ?- `, returning to this answer prompt on exit |
  | `*` | Choicepoint — show deepest active choicepoint predicate/frame info, stay at prompt |
  | `h`, `?` | Help — print single-key action reference, stay at prompt |

### Interactive Code Loading, Reloading & Session Workflow (`M5`, `D7`)

| Predicate / Syntax | Behavior |
|---|---|
| `consult(File)` / `[File, ...]` | Compiles `File` (appending `.pl` if omitted, resolving relative to `pwd` or `library(...)`) into live `WamInterp` procs + `PlDb` dynamic clauses + `PlAst` clause store; records `(canonPath, mtime, module, definedPIs)`. Runs `initialization/1` directives. Reloading a file replaces its previously owned predicates cleanly. |
| `[user]` / `consult(user)` | Enters live clause-entry loop at `\|: ` prompt (using `LineEdit` with full-stop scanning) until `end_of_file.` or `Ctrl-D`, then compiles and installs the entered clauses into the current type-in module! |
| `reconsult(File)` / `ensure_loaded(File)` / `load_files(Files, Opts)` | Reloads files unconditionally (`reconsult/1`), loads if not yet loaded or changed (`ensure_loaded/1`), or loads with `silent(Bool)` and `if(not_loaded\|changed\|true)` options (`load_files/1,2`). |
| `use_module(Spec)` / `use_module(Spec, Imports)` | Loads a Quintus/SWI module file or `library(Name)` and imports its exported predicates and operators into the current type-in module (supporting selective import lists and `except(...)` filters). Under `--extensions=swi` / `:ext swi`, `library(lists)` is also auto-loaded into interactive queries. |
| `make/0` | Checks `mtime` of every loaded file in the session registry; reloads only modified files in dependency order, abolishes predicates removed from modified files, invalidates affected incremental/tabled entries, and prints `% make: ...` summary. |
| `listing/0`, `listing(Spec)` | Pretty-prints clauses via `portray_clause/1` for **both** static (from retained `PlAst` snapshots) and dynamic (from `PlDb`) predicates matching `Spec` (`Name`, `Name/Arity`, `Mod:Name/Arity`, or all user predicates for `listing/0`). |
| `portray_clause/1,2` | ISO/SWI-style indented clause pretty-printer (`Head :- Body.` with `-> ;` alignment and readable variable names `A, B, C, ...`). |
| `edit/0`, `edit(Spec)` | Launches `$VISUAL` / `$EDITOR` (default `vi`) via `TerminalSession.shellLike` on the source file + line of `Spec` (or last loaded file), then automatically runs `make/0` upon editor exit! |
| `source_file/1,2` | Enumerates loaded source file paths (`source_file/1`) and `(Pred, File)` ownership pairs (`source_file/2`). |
| `module/1`, `typein_module/1` | Inspects or changes the REPL's interactive type-in module (e.g. `?- module(my_mod).` updates prompt to `my_mod: ?- `). |
| `pwd/0`, `cd/0`, `cd/1`, `working_directory/2` | Inspects/changes current working directory (updating `consult/1` relative path resolution). |
| `protocol/1`, `noprotocol/0` | Mirrors all REPL input/output transcript cleanly (ANSI-stripped) to a log file until `noprotocol/0`. |
| `break/0`, `abort/0`, `shell/0,1,2` | `break/0` pushes a nested REPL level (`[1] ?- `, `[2] ?- `, ...) sharing the live DB/modules/flags/tables and preserving paused choicepoints; `Ctrl-D` or `end_of_file.` exits back to the enclosing level. `abort/0` unwinds to level 0 top-level cleanly. `shell/0,1,2` runs an interactive shell or command with the terminal temporarily released. |

### Full Byrd 6-Port Debugger (`M7`, `D9`)

- **Predicates:** `trace/0`, `notrace/0`, `tracing/0`, `gtrace/0` (enables text tracer), `debug/0`, `nodebug/0`, `debugging/0`, `spy/1` (`P`, `P/A`, `M:P/A`, list), `nospy/1`, `nospyall/0`, `leash/1` (`+Port`, `-Port`, `all`, `full`, `half`, `loose`, `tight`, `none`/`off`, `?(Ports)`, or list), `visible/1` (`+Port`, `-Port`, `all`, `?(Ports)`, or list).
- **Ports:** `Call`, `Exit`, `Redo`, `Fail`, `Unify`, `Exception` (default visible: `call, exit, redo, fail, unify, exception`; default leashed: `call, exit, redo, fail, exception` matching SWI).
- **Port display:** `   Call: (11) append([1,2], [3], _42) ? ` (with `*` marker on spy points, optional `[Mod]` context prefix toggled by `C`, colored port names using Rune's palette, respecting `debugger_write_options`).
- **Single-key tracer commands:**
  - `c`, `Enter`, `Space` — **creep** to next visible leashed port
  - `s` — **skip** over current goal (suppress prompts until matching `Exit`/`Fail`/`Exception` of this invocation)
  - `l` — **leap** to next spy point (or exception)
  - `u` — **up** (finish current goal and stop at parent's next port)
  - `f` — **fail** (force current goal to fail immediately)
  - `[N] r` — **retry** current invocation (or ancestor invocation `N`), rewinding trail + solver checkpoints to `Call` entry
  - `[N] g` — **goals / backtrace** (print last `N` ancestor traced frames, default all)
  - `A` — **alternatives** (list active choicepoint frames on the stack)
  - `w` / `p` / `[N] d` — switch debugger goal display to `write`, `print` (`portray`), or set `max_depth(N)`
  - `+` / `-` — set or clear spy point on current predicate
  - `L` — `listing/1` of current predicate
  - `m` — show full exception term details (at `Exception` port)
  - `C` — toggle showing calling/defining module context
  - `b` — enter nested `break/0` level
  - `a` — abort execution to top-level
  - `n` — turn off debugging (`nodebug`) and continue running
  - `e` — exit `rprolog` (`halt`)
  - `h`, `?` — display tracer command help

### `Ctrl-C` Interrupt Menu (`M8`)

Installed via `Runtime.catchInterrupt` with `Runtime.maskInterrupt` protecting critical terminal/store sections (mirroring `src/repl/repl.sml`):

- At an idle `?- ` prompt: cancels the current edit buffer (printing `^C`) and shows a fresh `?- ` prompt.
- During query execution: sets `WamInterp`'s interrupt flag, pauses safely at the next VM poll point, and shows:
  ```text
  Action (h for help) ?
  ```
  with single-key actions: `a` (abort to top-level), `b` (break level), `c` (continue execution), `d` (enable debug mode & continue), `t` (enable trace mode & continue), `e` (exit `rprolog`), `h`/`?` (help).

### Interactive Utilities & Optional `:commands` (`M6`, `M9`, `D6`)

- **`time(Goal)`:** Runs `Goal` (preserving nondeterminism across backtracking!) and reports exact WAM inferences, CPU time, wall time, and LIPS (matching SWI's `% N inferences, 0.001 CPU in 0.001 seconds (100% CPU, ... Lips)`).
- **`statistics/0` and `statistics(Key, Val)`:** Reports `inferences`, `cputime`, `walltime`, `runtime`, `heapused`, `globalused`, `trailused`, `clauses`, `atoms`, `functors`, `tables`, `gc` (backed by `Runtime.stats ()`, `Timer`, `PlTerm`, `PlDb`, and `PlTabling`).
- **`format/2` and `format/3`:** Full SWI/SICStus formatted output (`~w`, `~q`, `~k`, `~p`, `~a`, `~s`, `~d`, `~D`, `~f`, `~e`, `~g`, `~r`, `~R`, `~i`, `~n`, `~N`, `~~`, `~t`, `~|`, `~+`, `~c`).
- **`portray/1`, `print/1,2`, `print_term/2`:** Dynamic multifile hook `user:portray/1` consulted by `print/1` and `write_term/3` when `portray(true)` is active (used by top-level answers and debugger).
- **`help/0`, `help/1`, `apropos/1`:** Built-in searchable reference table covering all ISO 13211-1..4 built-ins, operators, flags, SWI extensions, CLP(FD/B/Q/R), CHR, tabling, and REPL/debugger commands.
- **Optional `:commands` (`D6`):** Only recognized when the trimmed input begins with `:` followed by an alphabetic command name (invalid ISO/SWI query syntax, zero collision with `M:G`):
  - `:help [TOPIC]` — REPL & debugger quick reference
  - `:keys [emacs|vi]` — show or switch `LineEdit` keymap
  - `:color [auto|always|never]` — show or switch terminal coloring
  - `:ext [swi|iso|+NAME|-NAME]` — inspect or toggle active Prolog extensions mid-session (e.g. `:ext +clpfd`, `:ext swi`, `:ext iso`)
  - `:wam [M:]P/A` — disassemble the live `Wam.proc` of a loaded predicate using `WamText`
  - `:clear` — clear terminal screen
  - `:quit` / `:q` — exit REPL (alias for `halt.`)

---

## Milestones & Gates (`M1`–`M10`, `G1`–`G4`)

### Gate G1 — Shared Terminal & Live `WamInterp` Foundations (`M1`–`M2`)

- **M1 (`lib/terminal` refactor & `src/repl` adoption):**
  - Add `LineEdit.readKey` to `lib/terminal/line_edit_{sig,fn}.sml` sharing `ahead` + `Key.decoder` + basic-mode fallback.
  - Extract `TERMINAL_SESSION` / `TerminalSessionFn` (`annotate "demand"`) + `TerminalSession` (`annotate "demand" "host=no"`) into `lib/terminal/session_{sig,fn,}.sml`.
  - Refactor `src/repl/front.sml` to use `TerminalSession` (eliminating duplicated `wrapStdIn`/`shellLike`/OSC 133/`PROMPT_SP`).
  - Add `tests/lib/terminal/{readkey,session}.sml` tested over `Emulator`; verify `make test-lib`, `make test-lib-hosts` (`lib/terminal` stays host-portable!), `make test-repl`, and `make check-docs` (`runedoc` doc comments complete).
- **M2 (`WamInterp` live session engine):**
  - Add `loadProcedures` (with atom/functor ID remapping into live `PlTerm.state`), `abolishProcedure`, `hasProcedure`, `allProcedures` to `WamInterp`.
  - Add `runInteractive` lazy solution cursor (exact `hasMore` + live choicepoint pause inside `sk`) and `interrupt_flag` / `on_interrupt` polling hook.
  - Unit tests in `tests/pl/unit/wam_session.sml` verifying incremental reload preserves `PlDb`/flags/tables, lazy cursor pauses before unwinding, and interrupt/abort unwinds trail & solver checkpoints cleanly.

### Gate G2 — Core Interactive Prolog REPL (`M3`–`M4`)

- **M3 (Top-level loop, scanner, `$Var` reuse, SWI `lists` autoload & single-key answer actions):**
  - Wire `terminal` and `pretty` into `rprolog.build`; regenerate `rprolog.plan` (`make plans`).
  - Add CLI flags (`-i`/`--repl`, `-q`, `--basic`, `--color`, `--no-init`, `--history`, `--no-history`, `--keys`) and auto-entry in `src/rprolog/main.sml` (`D3`).
  - Implement `repl_session.sml` (including auto-loading `library(lists)` when SWI extensions are active via `--extensions=swi` or `:ext swi`), `repl_front.sml`, `repl_scan.sml` (full-stop `.` multi-line scanner), `repl_loop.sml`, `$Var` top-level binding store, and single-key answer actions (`;`/Space/`n`/Tab, Enter/`.`/`c`, `a`, `f`, `w`, `p`, `t`, `b`, `*`, `h`/`?`).
- **M4 (Rich answer rendering):**
  - Implement `repl_answer.sml`: named query variable formatting, `toplevel_print_anon`, `toplevel_print_factorized` cyclic rational-tree factoring, `copy_term/3` + `attribute_goals//1` residual goal projection (`dif`, `freeze`, `when`, `clpb`, `clpq`, `clpr`, `clpfd`), WFS `undefined` residual program printing (`toplevel_list_wfs_residual_program`), `answer_write_options`, `portray/1`, `print/1,2`, `print_term/2`, and live `w`/`p` re-rendering.

### Gate G3 — Full Interactive Workflow & Terminal Polish (`M5`–`M6`)

- **M5 (Interactive file & database workflow):**
  - Implement `repl_loader.sml` and `share/rprolog/repl/toplevel.pl`: `consult/1`, `[File]`, `[user]` (with `|: ` prompt), `reconsult/1`, `ensure_loaded/1`, `load_files/1,2`, interactive `use_module/1,2` (importing exported predicates and operators into the current type-in module, including `except(...)` filters), `make/0` (with `mtime` diff + obsolete-pred cleanup + tabling invalidation), `listing/0,1` (static `PlAst` + dynamic `PlDb`), `portray_clause/1,2`, `edit/0,1` (`$EDITOR` + auto-`make`), `source_file/1,2`, `module/1`, `typein_module/1`, `pwd/0`, `cd/0,1`, `working_directory/2`, `protocol/1`, `noprotocol/0`, and `~/.config/rprolog/init.pl` loading.
  - Ensure strict-ISO gating (`D3`) keeps SWI syntax/CLP/CHR/tabling disabled unless enabled via CLI flags, `:ext`, or init file (while auto-loading `library(lists)` when SWI extensions are active).
- **M6 (Highlighting, completion, `:commands` & XDG history):**
  - Implement `repl_highlight.sml` (Prolog syntax highlighting via `PlLexer` + Rune `Color`), `repl_complete.sml` (context-aware Tab completion + faint hints for predicates, modules, `library(...)`, `.pl` files, flags, `$Var`, `:commands`), `repl_commands.sml` (`:help`, `:keys`, `:color`, `:ext`, `:wam`, `:clear`, `:quit`), and `$XDG_STATE_HOME/rprolog/history` persistence.

### Gate G4 — Full Byrd 6-Port Debugger, Signals, Utilities & Release (`M7`–`M10`)

- **M7 (Full Byrd 6-port debugger):**
  - Implement zero-overhead Byrd 6-port instrumentation in `WamInterp` (`PortCall`, `PortExit`, `PortRedo`, `PortFail`, `PortUnify`, `PortException`) with per-frame `(trailMark, solverMark, initialArgs)` snapshots for `r` (retry) and ancestor stack for `g` (backtrace) and `A` (alternatives).
  - Implement `repl_debug.sml` and Prolog predicates (`trace/0`, `notrace/0`, `tracing/0`, `gtrace/0`, `debug/0`, `nodebug/0`, `debugging/0`, `spy/1`, `nospy/1`, `nospyall/0`, `leash/1`, `visible/1`) + full single-key tracer prompt (`c`, `s`, `l`, `u`, `f`, `r`, `g`, `A`, `w`, `p`, `d`, `+`, `-`, `L`, `m`, `C`, `b`, `a`, `n`, `e`, `h`/`?`).
- **M8 (Signals, nested `break/0`, `abort/0`, `shell/0,1,2` & `Ctrl-C` menu):**
  - Wire `Runtime.catchInterrupt` + `Runtime.maskInterrupt` into `repl_loop.sml` and `WamInterp`.
  - Implement `Ctrl-C` interrupt action menu (`a`/`b`/`c`/`d`/`t`/`e`/`h`), nested `break/0` levels (`[N] ?- `), `abort/0` unwinding cleanly across queries, tracers, and breaks, and `shell/0,1,2`.
- **M9 (Diagnostics, formatting & built-in help):**
  - Implement `time/1` (backtrack-preserving inferences + CPU/wall + LIPS), `statistics/0,2`, `format/2,3`, `toplevel_*` / `answer_write_options` / `debugger_write_options` / `rprolog_keys` / `color_term` Prolog flags, and `help/0,1` + `apropos/1` (`repl_help.sml`).
- **M10 (Verification, docs & install/dist polish):**
  - Build comprehensive `tests/pl/repl/` test suite alongside `tests/pl/unit/wam_session.sml` and `tests/lib/terminal/{readkey,session}.sml`:
    1. `repl_emulator.sml`: headless `Emulator` tests (raw-mode keystrokes, multi-line `PlLexer` full-stop scanning, syntax highlighting ANSI diffs, context-aware Tab completion and faint hints, `LineEdit`/`readKey` typeahead).
    2. `repl_transcript.sml`: `--basic` scripted transcript tests (answer actions, `$Var`, cyclic/CLP(FD)/CLP(B)/CLP(Q)/`dif`/WFS residual printing, `consult`/`[user]`/`make`/`listing`/`use_module`/`module`/`protocol`, full Byrd 6-port trace + `skip`/`leap`/`up`/`fail`/`retry`/`backtrace`/`spy`/`leash`, `break`/`abort`, `time`/`statistics`/`format`/`help`/`apropos`, `:commands`, `--strict-iso` gating) and live differential checks against `/usr/bin/swipl` (9.0.4).
    3. `repl_pty.sml`: real PTY signal and raw-mode test (gated on `pty`) verifying raw editing and real `SIGINT` / `Ctrl-C` interrupting a running query into the interrupt menu and cleanly returning to `?- `.
  - Wire `tests/pl/unit/wam_session.sml` and `tests/pl/repl/` into `tests/runner/plchecks.sml` (`make test-rprolog` + `make check`, all VM invocations capped at `--heap-limit 536870912`).
  - Update `docs/rprolog.md`, `docs/testing.md`, `scripts/install.sh` (include `share/rprolog/repl/toplevel.pl`), `make docs`, `make check-docs`, `make test-lib`, `make test-lib-hosts` (terminal slice), `make test-repl`, `make test-rprolog`, and `make check`.

---

## Risks & Mitigations

| Risk | Severity | Mitigation |
|---|---|---|
| **Breaking `lib/terminal` host-compiler portability (`make test-lib-hosts`)** | High | Keep `LineEditFn.readKey`, `TERMINAL_SESSION`, and `TerminalSessionFn` 100% Basis-portable (`annotate "demand"`); put only Rune `Device`-bound `session.sml` in `annotate "demand" "host=no"` and verify `make test-lib-hosts` at `M1`. |
| **Breaking Rune's SML REPL when extracting `TerminalSession`** | Medium | Keep `src/repl/front.sml` behavior byte-identical (same OSC 133 conditions, same `PROMPT_SP` marker, same `wrapStdIn` reader) and gate `M1` on full `make test-repl` + `make test-terminal`. |
| **Byrd `retry` (`r`) vs. non-backtrackable side effects (I/O, `assertz`)** | Medium | Match SWI-Prolog semantics explicitly: `retry` rewinds Prolog variable bindings (`trailUndo`), attributed-variable wakeups, and CLP/CHR solver trails to the `Call` mark; non-backtrackable I/O and `PlDb` assertions are not undone (documented in `help(trace)`). |
| **Hot-reload (`make/0`) breaking active closures or stale tabling entries** | Medium | Existing `WamInterp` calls already dereference procedures by `Wam.pi`; `make/0` calls `PlTabling.abolishModule` / `invalidatePi` for reloaded tabled/incremental modules so cached tables never serve stale code. |
| **Single-key prompts on pipes / Emacs `comint` (`--basic`)** | Low | `LineEdit.readKey` falls back cleanly to `TextIO.inputLine` in basic mode so scripted tests and Emacs `comint` send `;\n`, `a\n`, `c\n`, `\n` deterministically with zero hangs on EOF (`KeyEnd` stops the query cleanly, avoiding GNU Prolog's EOF spin!). |

---

## At the close

Completed 2026-12-09 with all milestones `M0`–`M10` and gates `G0`–`G4` verified:

- **Shared terminal foundations (`M1`):** Added `LineEdit.readKey` (sharing `ahead` typeahead, `Key.decoder`, kitty mode, and basic-mode fallback) and extracted host-portable `TERMINAL_SESSION` / `TerminalSessionFn` (`lib/terminal/session_{sig,fn}.sml`) + Rune `TerminalSession` (`lib/terminal/session.sml`, `host=no`); refactored `src/repl/front.sml` to delegate to `TerminalSession` and registered `terminal.readkey` and `terminal.session` in `tests/runner/libhosts.sml`.
- **Live session engine & Byrd 6-port instrumentation (`M2`, `M7`, `M9`):** Extended `WamInterp` with mutable $O(1)$ `proc_table`, incremental `loadProcedures` (atom/functor ID remapping), `abolishProcedure`, `runInteractive` lazy solution cursor, interrupt polling, and zero-overhead Byrd 6-port tracing including trail- and solver-rewinding `DbgRetry`; extended `PlBuiltins` with `format/2,3`, `statistics/0,2`, `working_directory/2`, `pwd/0`, `cd/0,1`, `protocol/1`, `noprotocol/0`, `portray/1` / `$repl_call/2` hooks, and top-level Prolog flags.
- **`rprolog` built-in REPL (`M3`–`M9`):** Added 11 REPL modules under `src/rprolog/repl/` (`repl_{session,front,scan,highlight,complete,answer,help,loader,debug,commands,loop}.sml`), CLI options and interactive auto-entry in `src/rprolog/{options,main}.sml`, and strict-ISO `share/rprolog/repl/toplevel.pl` (zero integration with `rune-repl`, `runtime/`, `src/isa/`, `lib/basis/`, or `lib/compiler/{core,backend}/`).
- **Verification (`M10`):**
  - `make check-docs-generated` + `--tier docs-consistency`: **11/11 PASS** (zero doc-comment warnings, zero stale generated library docs across all 30 libraries including `docs/lib/terminal` and `docs/lib/language/prolog`).
  - `lib/terminal/*` (16/16 including `readkey` and `session`), `scenario/deps/wellformed-rune`, `runner/migration-faults`: **PASS**.
  - Rune SML REPL regression check (`repl/*`: `default`, `off`, `status`, `all`, `tier2`): **5/5 PASS**.
  - `bin/rune-test run -j 2 --tier test-rprolog`: **22/22 runnable PASS** (1 `pty`-capability skip under sandboxed runner capability probe, 0 failures — covering `pl/conformance-audit`, all 7 `pl/unit/*` including `wam_session`, `pl/abi/support-abi`, `pl/iso/conformance`, all 5 `pl/ext/*`, `pl/repl/emulator` 4/4, and `pl/repl/transcript` 7/7 including live `swipl 9.0.4` differential checks).
  - Direct PTY signal & raw-mode verification (`bin/rune-test pl-repl pty`): **PASS** (`repl_pty.sml` raw `;`/`Tab`/`Enter`, real `Ctrl-C` `\003` interrupting `loop :- loop.` into `Action (h for help) ?` -> `a` abort recovery -> `Z = 42.` -> clean `halt.`).
  - Staged `scripts/install.sh` check: verified `lib/rprolog/repl/toplevel.pl` is automatically installed and executed an interactive SWI query on the installed `rprolog`.
  - *(Note: `make test-lib-hosts` for external host compilers and `runner/migration-inventory` using parent `.git` metadata run outside the sandbox where `~/.local/rune-hosts` and parent `.git` are accessible.)*
