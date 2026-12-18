(* Terminal session state shared by interactive loops: OSC 133 marks,
   partial-line markers, terminal width, and holding the terminal quiet.

   While user code runs between prompts, the terminal is held quiet
   (`Device.quiet`) so keys typed ahead are neither echoed nor lost while
   Ctrl-C still raises an interrupt. `shellLike` and `wrapStdIn` release
   quiet mode temporarily while user code reads standard input or runs an
   external command.

   Area: Text and terminals *)
signature TERMINAL_SESSION =
sig
  (* Mutable state of an interactive terminal session. *)
  type t

  (* `create {editing}` creates a session, probing whether the terminal
     accepts OSC 133 marks when `editing` is true.

     Marks are enabled automatically on Windows Terminal (`WT_SESSION`),
     VS Code, WezTerm, iTerm2, Ghostty, and Kitty when `Device.available ()`
     holds, `TERM` is not `dumb`, and `INSIDE_EMACS` is unset. *)
  val create : {editing : bool} -> t

  (* `editing s` is whether the session edits interactively on a terminal. *)
  val editing : t -> bool

  (* `marking s` is whether OSC 133 prompt and output marks are emitted. *)
  val marking : t -> bool

  (* `setMarking (s, on)` enables or disables OSC 133 marks for `s`. *)
  val setMarking : t * bool -> unit

  (* `width (s, fallback)` is the terminal column width when `editing s`,
     or `Int.max (1, fallback)` otherwise.

     Falls back to 80 when `Device.size ()` reports a width of 1 or less. *)
  val width : t * int -> int

  (* `mark (s, code)` writes an OSC 133 escape for `code` when `marking s`.

     Writes `ESC ] 133 ; code ESC \` via `Device.write` (for codes such as
     `"A"`, `"C"`, `"D;0"`, and `"D;1"`). Does nothing when `marking s` is
     false. *)
  val mark : t * string -> unit

  (* `freshLine (s, marker)` advances past an unfinished line when needed.

     When `editing s` and `noteRunning` was called since the last
     `freshLine`, writes `marker` padded to the terminal width followed by
     carriage return and clear-to-end-of-line (zsh's `PROMPT_SP` idiom),
     then marks the cursor fresh again. *)
  val freshLine : t * string -> unit

  (* `noteRunning s` records that user code may leave the cursor mid-line. *)
  val noteRunning : t -> unit

  (* `holding s` is whether the session currently holds the terminal quiet. *)
  val holding : t -> bool

  (* `noteHolding (s, held)` records whether the terminal is held quiet.

     Used after `LineEdit.readLine` or `LineEdit.readKey` returns with
     `LineEdit.keepRaw` set (already quiet) or on interrupt and end of
     input (already left). *)
  val noteHolding : t * bool -> unit

  (* `hold s` puts the terminal into quiet mode when `editing s` and not
     already holding.

     Ignores `OS.SysErr` if the terminal cannot be switched. *)
  val hold : t -> unit

  (* `release s` leaves quiet mode when `holding s` is true.

     Clears the holding flag even if `Device.leave` raises `OS.SysErr`. *)
  val release : t -> unit

  (* `shellLike (s, f)` runs `f ()` with the terminal temporarily released.

     If `holding s` is false, calls `f ()` directly. Otherwise releases the
     terminal before calling `f ()` and re-holds it whether `f ()` returns
     or raises an exception. *)
  val shellLike : t * (unit -> 'a) -> 'a

  (* `wrapStdIn s` wraps `TextIO.stdIn`'s reader in `shellLike`.

     Preserves any buffered read-ahead on `TextIO.stdIn`, releasing quiet
     mode around blocking reads so user programs read standard input as at
     a shell. *)
  val wrapStdIn : t -> unit
end
