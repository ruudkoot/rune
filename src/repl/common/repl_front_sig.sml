(* Shared terminal session front, palette style cache, interrupt guards, and
   common command handlers (`:clear`, `:keys`, `:color`) reused across
   `rune-repl`, `rprolog`, `rscheme`, and `rlisp`.

   Area: Compiler and languages *)
signature REPL_FRONT =
sig
  (* Active `TerminalSession` handle. *)
  val termSession : TerminalSession.t ref

  (* Whether the REPL is running in basic line-by-line mode rather than full editing mode. *)
  val basicMode : bool ref

  (* Whether standard input is a terminal device. *)
  val ttyInput : bool ref

  (* Configured color output choice (`Always`, `Never`, or `WhenTerminal`). *)
  val colorChoice : Color.choice ref

  (* Active `Color.theme` for styling output, or `NONE` when color is disabled. *)
  val theme : Color.theme option ref

  (* Cached `Style.style` entries keyed by semantic role name. *)
  val styleCache : Style.style StringMap.map ref

  (* Active line-editing keymap (`Emacs` or `Vi`). *)
  val keysRef : LineEdit.keys ref

  (* Loaded persistent prompt history handle, if enabled. *)
  val historyRef : PromptHistory.history option ref

  (* `defaultInitFile relPath` locates the first readable user init file for `relPath` across `$XDG_CONFIG_HOME`, `%APPDATA%`, and `~/.config`. *)
  val defaultInitFile : string -> string option

  (* `defaultHistoryFile appName` returns the persistent history file path for `appName` via `PromptHistory.defaultFileFor`. *)
  val defaultHistoryFile : string -> string option

  (* `setProtocolMirror mirrorOpt` installs or clears an optional tee callback for `out`, `err`, and echoed prompts. *)
  val setProtocolMirror : (string -> unit) option -> unit

  (* `setColorChoice choice` updates the active color choice and refreshes the theme and style cache. *)
  val setColorChoice : Color.choice -> unit

  (* `getColorChoice ()` returns the active `Color.choice`. *)
  val getColorChoice : unit -> Color.choice

  (* `colorName choice` returns `"always"`, `"never"`, or `"auto"` for `choice`. *)
  val colorName : Color.choice -> string

  (* `setKeys keys` selects the active line-editor keymap. *)
  val setKeys : LineEdit.keys -> unit

  (* `getKeys ()` returns the active `LineEdit.keys`. *)
  val getKeys : unit -> LineEdit.keys

  (* `keysName keys` returns `"emacs"` or `"vi"` for `keys`. *)
  val keysName : LineEdit.keys -> string

  (* `session ()` returns the active `TerminalSession.t`. *)
  val session : unit -> TerminalSession.t

  (* `history ()` returns the active `PromptHistory.history option`. *)
  val history : unit -> PromptHistory.history option

  (* `isBasic ()` returns `true` when line editing is disabled. *)
  val isBasic : unit -> bool

  (* `isTty ()` returns `true` when standard input is a terminal. *)
  val isTty : unit -> bool

  (* `editing ()` returns `true` when the terminal session is in raw editing mode. *)
  val editing : unit -> bool

  (* `marking ()` returns `true` when OSC 133 prompt marks are enabled. *)
  val marking : unit -> bool

  (* `holding ()` returns `true` when the terminal is currently held quiet. *)
  val holding : unit -> bool

  (* `paint role s` wraps `s` in ANSI escapes for semantic `role` when color is enabled. *)
  val paint : string -> string -> string

  (* `styleOf role` returns the cached `Style.style` for semantic `role`. *)
  val styleOf : string -> Style.style

  (* `defaultStyles ()` returns the `LineEdit` UI style record derived from the active palette theme. *)
  val defaultStyles : unit -> {prompt : Style.style, hint : Style.style, menu : Style.style,
                               search : Style.style, control : Style.style, mark : Style.style}

  (* `out s` writes `s` to standard output, flushes, and mirrors to the active protocol hook if any. *)
  val out : string -> unit

  (* `err s` flushes standard output, writes `s` to standard error, flushes, and mirrors to the active protocol hook if any. *)
  val err : string -> unit

  (* `freshLine ()` ensures output begins on a fresh line using `TerminalSession.freshLine`. *)
  val freshLine : unit -> unit

  (* `noteRunning ()` records that user code is running and may leave an unfinished line. *)
  val noteRunning : unit -> unit

  (* `hold ()` puts the terminal into quiet mode while user code or commands run. *)
  val hold : unit -> unit

  (* `release ()` restores the terminal from quiet mode. *)
  val release : unit -> unit

  (* `shellLike f` runs `f ()` with the terminal temporarily restored to cooked shell mode. *)
  val shellLike : (unit -> 'a) -> 'a

  (* `wrapStdIn ()` wraps `TextIO.stdIn` to release the terminal during interactive reads. *)
  val wrapStdIn : unit -> unit

  (* `width fallback` returns the terminal column width when editing, or `fallback`. *)
  val width : int -> int

  (* `mark code` emits an OSC 133 terminal mark when prompt marking is active. *)
  val mark : string -> unit

  (* `markPromptEnd ok` emits an OSC 133 `D;0` or `D;1` completion mark. *)
  val markPromptEnd : bool -> unit

  (* `clearScreen ()` clears the terminal display when interactive, or writes a newline in basic mode. *)
  val clearScreen : unit -> unit

  (* `masked f` runs `f ()` with interrupts masked and restores the prior mask on return or raise. *)
  val masked : (unit -> 'a) -> 'a

  (* `unmasked f` runs `f ()` with interrupts unmasked and re-masks interrupts on return or raise. *)
  val unmasked : (unit -> 'a) -> 'a

  (* `handleKeys {prefix, cmdName, onChange, args}` handles a `:keys` / `,keys` command invocation and returns `true` on success. *)
  val handleKeys : {prefix : string, cmdName : string, onChange : LineEdit.keys -> unit, args : string list} -> bool

  (* `handleColor {prefix, cmdName, onChange, args}` handles a `:color` / `,color` command invocation and returns `true` on success. *)
  val handleColor : {prefix : string, cmdName : string, onChange : Color.choice -> unit, args : string list} -> bool

  (* `start {quiet, color, basic, keys, historyFile}` initializes terminal session state, color theme, and prompt history. *)
  val start : {quiet : bool, color : Color.choice, basic : bool,
               keys : LineEdit.keys, historyFile : string option} -> unit

  (* `readKey {prompt, promptRole}` reads a single key event from the terminal or basic input. *)
  val readKey : {prompt : string, promptRole : string} -> LineEdit.key_result

  (* `readLineSimple prompt` reads a single-line response with no completion or history. *)
  val readLineSimple : string -> string option

  (* `readExpr {prompt, continuation, isComplete, complete, hint, highlight}` reads a complete multi-line REPL entry. *)
  val readExpr : {prompt : string, continuation : string,
                  isComplete : string -> bool,
                  complete : string * int -> {start : int, candidates : string list},
                  hint : string -> string option,
                  highlight : string -> (int * int * Style.style) list} -> LineEdit.result
end
