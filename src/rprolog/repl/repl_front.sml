(* Terminal front end for the rprolog interactive REPL
   (docs/plans/language/prolog-repl.md, M3 and M6).

   Wraps `lib/terminal`'s `TerminalSession`, `LineEdit`, `PromptHistory`, `Device`,
   and `Style` together with Rune's semantic `Color` palette, XDG config and
   history paths (`~/.config/rprolog/init.pl`, `~/.local/state/rprolog/history`),
   and `protocol/1` output mirroring. *)
structure ReplFront =
struct
  val termSession : TerminalSession.t ref = ref (TerminalSession.create {editing = false})
  val basicMode : bool ref = ref true
  val colorChoice : Color.choice ref = ref Color.WhenTerminal
  val theme : Color.theme option ref = ref NONE
  val styleCache : Style.style StringMap.map ref = ref StringMap.empty
  val keysRef : LineEdit.keys ref = ref LineEdit.Emacs
  val historyRef : PromptHistory.history option ref = ref NONE
  val protocolEnv : PlBuiltins.runtime_env option ref = ref NONE

  fun envVar (name : string) : string =
    case OS.Process.getEnv name of
      SOME v => v
    | NONE => ""

  fun pathUnder (dir : string, rel : string) : string option =
    if dir = "" then NONE else SOME (OS.Path.concat (dir, rel))

  fun defaultInitFile () : string option =
    let
      val chosen =
        case pathUnder (envVar "XDG_CONFIG_HOME", "rprolog/init.pl") of
          SOME f => SOME f
        | NONE =>
            case pathUnder (envVar "APPDATA", "rprolog/init.pl") of
              SOME f => SOME f
            | NONE => pathUnder (envVar "HOME", ".config/rprolog/init.pl")
    in
      case chosen of
        SOME f =>
          if (OS.FileSys.access (f, [OS.FileSys.A_READ]) handle OS.SysErr _ => false) then SOME f
          else NONE
      | NONE => NONE
    end

  fun defaultHistoryFile () : string option =
    case pathUnder (envVar "XDG_STATE_HOME", "rprolog/history") of
      SOME f => SOME f
    | NONE =>
        case pathUnder (envVar "LOCALAPPDATA", "rprolog/history") of
          SOME f => SOME f
        | NONE => pathUnder (envVar "HOME", ".local/state/rprolog/history")

  fun setProtocolEnv (envOpt : PlBuiltins.runtime_env option) : unit =
    protocolEnv := envOpt

  fun mirrorProtocol (s : string) : unit =
    case !protocolEnv of
      SOME env => PlBuiltins.protocolWrite (env, s)
    | NONE => ()

  fun setColorChoice (c : Color.choice) : unit =
    (colorChoice := c;
     theme := Color.decide (c, Posix.FileSys.stdout);
     styleCache := StringMap.empty)

  fun getColorChoice () : Color.choice = !colorChoice

  fun setKeys (k : LineEdit.keys) : unit = keysRef := k
  fun getKeys () : LineEdit.keys = !keysRef

  fun session () : TerminalSession.t = !termSession
  fun isBasic () : bool = !basicMode

  fun paint (role : string) (s : string) : string =
    case !theme of
      NONE => s
    | SOME t => Color.paintIn t role s

  fun styleOf (role : string) : Style.style =
    case !theme of
      NONE => Style.plain
    | SOME t =>
        case StringMap.find (!styleCache, role) of
          SOME st => st
        | NONE =>
            let val st = Style.parameters (Color.style (t, role)) in
              styleCache := StringMap.insert (!styleCache, role, st);
              st
            end

  fun out (s : string) : unit =
    (TextIO.output (TextIO.stdOut, s);
     TextIO.flushOut TextIO.stdOut;
     mirrorProtocol s)

  fun err (s : string) : unit =
    (TextIO.flushOut TextIO.stdOut;
     TextIO.output (TextIO.stdErr, s);
     TextIO.flushOut TextIO.stdErr;
     mirrorProtocol s)

  fun freshLine () : unit =
    TerminalSession.freshLine (!termSession, paint "repl.partial-line" "%")

  fun noteRunning () : unit =
    TerminalSession.noteRunning (!termSession)

  fun shellLike (f : unit -> 'a) : 'a =
    TerminalSession.shellLike (!termSession, f)

  fun width () : int =
    TerminalSession.width (!termSession, 80)

  fun markPromptEnd (ok : bool) : unit =
    TerminalSession.mark (!termSession, if ok then "D;0" else "D;1")

  fun defaultStyles () =
    {prompt = styleOf "repl.prompt",
     hint = styleOf "repl.hint",
     menu = styleOf "repl.menu",
     search = styleOf "repl.search",
     control = styleOf "syn.error",
     mark = styleOf "repl.partial-line"}

  fun start {quiet = _ : bool, color : Color.choice, basic : bool,
             keys : LineEdit.keys, historyFile : string option} : unit =
    let
      val () = keysRef := keys
      val () = setColorChoice color
      val canEdit = not basic andalso not (LineEdit.basic LineEdit.defaults)
      val s = TerminalSession.create {editing = canEdit}
    in
      basicMode := not canEdit;
      termSession := s;
      if not canEdit then
        (LineEdit.keepRaw := false;
         LineEdit.beforePrompt := (fn () => ());
         historyRef := NONE)
      else
        (LineEdit.keepRaw := true;
         LineEdit.beforePrompt := (fn () => TerminalSession.mark (!termSession, "A"));
         historyRef :=
           (case historyFile of
              SOME f => SOME (PromptHistory.load {file = SOME f, limit = 1000})
            | NONE => NONE);
         TerminalSession.wrapStdIn s)
    end

  fun readKey {prompt : string, promptRole : string} : LineEdit.key_result =
    (let
       val res =
         LineEdit.readKey {
           prompt = prompt,
           promptStyle = if !basicMode then Style.plain else styleOf promptRole,
           basic = !basicMode,
           escapeTimeout = #escapeTimeout LineEdit.defaults
         }
     in
       case res of
         LineEdit.KeyEvent _ =>
           (if not (!basicMode) then TerminalSession.noteHolding (!termSession, true) else ();
            res)
       | LineEdit.KeyInterrupted =>
           (TerminalSession.noteHolding (!termSession, false); res)
       | LineEdit.KeyEnd =>
           (TerminalSession.noteHolding (!termSession, false); res)
     end)
    handle SML90.Interrupt =>
      (TerminalSession.noteHolding (!termSession, false);
       (Device.leave () handle OS.SysErr _ => ());
       LineEdit.KeyInterrupted)

  fun readLineSimple (prompt : string) : string option =
    let
      val cfg : LineEdit.config = {
        prompt = prompt,
        continuation = "",
        isComplete = fn _ => true,
        complete = fn (_, i) => {start = i, candidates = []},
        hint = fn _ => NONE,
        highlight = fn _ => [],
        styles = defaultStyles (),
        bindings = #bindings LineEdit.defaults,
        escapeTimeout = #escapeTimeout LineEdit.defaults,
        policy = Device.policy (),
        basic = !basicMode,
        keys = !keysRef
      }
      val res =
        LineEdit.readLine (cfg, NONE)
        handle SML90.Interrupt =>
          (TerminalSession.noteHolding (!termSession, false);
           (Device.leave () handle OS.SysErr _ => ());
           LineEdit.Interrupted)
    in
      case res of
        LineEdit.Line line =>
          (if not (!basicMode) then TerminalSession.noteHolding (!termSession, true) else ();
           mirrorProtocol (prompt ^ line ^ "\n");
           SOME line)
      | LineEdit.Interrupted =>
          (TerminalSession.noteHolding (!termSession, false); NONE)
      | LineEdit.End =>
          (TerminalSession.noteHolding (!termSession, false); NONE)
    end

  fun readQuery {prompt : string, continuation : string,
                 isComplete : string -> bool,
                 complete : string * int -> {start : int, candidates : string list},
                 hint : string -> string option,
                 highlight : string -> (int * int * Style.style) list} : LineEdit.result =
    let
      val cfg : LineEdit.config = {
        prompt = prompt,
        continuation = continuation,
        isComplete = isComplete,
        complete = complete,
        hint = hint,
        highlight = highlight,
        styles = defaultStyles (),
        bindings = #bindings LineEdit.defaults,
        escapeTimeout = #escapeTimeout LineEdit.defaults,
        policy = Device.policy (),
        basic = !basicMode,
        keys = !keysRef
      }
      val hist = if !basicMode then NONE else !historyRef
      val res =
        LineEdit.readLine (cfg, hist)
        handle SML90.Interrupt =>
          (TerminalSession.noteHolding (!termSession, false);
           (Device.leave () handle OS.SysErr _ => ());
           LineEdit.Interrupted)
    in
      case res of
        LineEdit.Line t =>
          (if not (!basicMode) then
             (TerminalSession.noteHolding (!termSession, true);
              TerminalSession.mark (!termSession, "C"))
           else ();
           mirrorProtocol (prompt ^ t ^ "\n");
           LineEdit.Line t)
      | LineEdit.Interrupted =>
          (TerminalSession.noteHolding (!termSession, false); LineEdit.Interrupted)
      | LineEdit.End =>
          (TerminalSession.noteHolding (!termSession, false); LineEdit.End)
    end
end
