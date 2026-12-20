(* Shared terminal front end for Rune's interactive REPLs (`D5`). *)
structure ReplFront : REPL_FRONT =
struct
  val termSession : TerminalSession.t ref = ref (TerminalSession.create {editing = false})
  val basicMode : bool ref = ref true
  val ttyInput : bool ref = ref false
  val colorChoice : Color.choice ref = ref Color.WhenTerminal
  val theme : Color.theme option ref = ref NONE
  val styleCache : Style.style StringMap.map ref = ref StringMap.empty
  val keysRef : LineEdit.keys ref = ref LineEdit.Emacs
  val historyRef : PromptHistory.history option ref = ref NONE
  val protocolMirror : (string -> unit) option ref = ref NONE

  fun envVar (name : string) : string =
    case OS.Process.getEnv name of
      SOME v => v
    | NONE => ""

  fun pathUnder (dir : string, rel : string) : string option =
    if dir = "" then NONE else SOME (OS.Path.concat (dir, rel))

  fun defaultInitFile (relPath : string) : string option =
    let
      val chosen =
        case pathUnder (envVar "XDG_CONFIG_HOME", relPath) of
          SOME f => SOME f
        | NONE =>
            case pathUnder (envVar "APPDATA", relPath) of
              SOME f => SOME f
            | NONE => pathUnder (envVar "HOME", OS.Path.concat (".config", relPath))
    in
      case chosen of
        SOME f =>
          if (OS.FileSys.access (f, [OS.FileSys.A_READ]) handle OS.SysErr _ => false) then SOME f
          else NONE
      | NONE => NONE
    end

  fun defaultHistoryFile (appName : string) : string option =
    PromptHistory.defaultFileFor appName

  fun setProtocolMirror (mirrorOpt : (string -> unit) option) : unit =
    protocolMirror := mirrorOpt

  fun mirrorProtocol (s : string) : unit =
    case !protocolMirror of
      SOME f => f s
    | NONE => ()

  fun setColorChoice (c : Color.choice) : unit =
    (colorChoice := c;
     theme := Color.decide (c, Posix.FileSys.stdout);
     styleCache := StringMap.empty)

  fun getColorChoice () : Color.choice = !colorChoice

  fun colorName Color.Always = "always"
    | colorName Color.Never = "never"
    | colorName Color.WhenTerminal = "auto"

  fun setKeys (k : LineEdit.keys) : unit = keysRef := k
  fun getKeys () : LineEdit.keys = !keysRef

  fun keysName LineEdit.Emacs = "emacs"
    | keysName LineEdit.Vi = "vi"

  fun session () : TerminalSession.t = !termSession
  fun history () : PromptHistory.history option = !historyRef
  fun isBasic () : bool = !basicMode
  fun isTty () : bool = !ttyInput
  fun editing () : bool = TerminalSession.editing (!termSession)
  fun marking () : bool = TerminalSession.marking (!termSession)
  fun holding () : bool = TerminalSession.holding (!termSession)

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

  fun defaultStyles () =
    {prompt = styleOf "repl.prompt",
     hint = styleOf "repl.hint",
     menu = styleOf "repl.menu",
     search = styleOf "repl.search",
     control = styleOf "syn.error",
     mark = styleOf "repl.partial-line"}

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

  fun hold () : unit =
    TerminalSession.hold (!termSession)

  fun release () : unit =
    TerminalSession.release (!termSession)

  fun shellLike (f : unit -> 'a) : 'a =
    TerminalSession.shellLike (!termSession, f)

  fun wrapStdIn () : unit =
    TerminalSession.wrapStdIn (!termSession)

  fun width (fallback : int) : int =
    TerminalSession.width (!termSession, fallback)

  fun mark (code : string) : unit =
    TerminalSession.mark (!termSession, code)

  fun markPromptEnd (ok : bool) : unit =
    TerminalSession.mark (!termSession, if ok then "D;0" else "D;1")

  fun clearScreen () : unit =
    if !basicMode then out "\n"
    else Device.clearScreen ()

  fun masked (f : unit -> 'a) : 'a =
    let val was = Runtime.maskInterrupt true in
      (f () before ignore (Runtime.maskInterrupt was))
      handle e => (ignore (Runtime.maskInterrupt was); raise e)
    end

  fun unmasked (f : unit -> 'a) : 'a =
    ((ignore (Runtime.maskInterrupt false); f ()) before ignore (Runtime.maskInterrupt true))
    handle e => (ignore (Runtime.maskInterrupt true); raise e)

  fun handleKeys {prefix : string, cmdName : string, onChange : LineEdit.keys -> unit, args : string list} : bool =
    case args of
      [] =>
        (out (paint "repl.ui" (prefix ^ "keys: " ^ keysName (getKeys ())) ^ "\n");
         true)
    | ["emacs"] =>
        (setKeys LineEdit.Emacs;
         onChange LineEdit.Emacs;
         out (paint "repl.ui" (prefix ^ "keys set to emacs") ^ "\n");
         true)
    | ["vi"] =>
        (setKeys LineEdit.Vi;
         onChange LineEdit.Vi;
         out (paint "repl.ui" (prefix ^ "keys set to vi") ^ "\n");
         true)
    | _ =>
        (err (paint "error" ("usage: " ^ cmdName ^ " [emacs|vi]") ^ "\n");
         false)

  fun handleColor {prefix : string, cmdName : string, onChange : Color.choice -> unit, args : string list} : bool =
    case args of
      [] =>
        (out (paint "repl.ui" (prefix ^ "color: " ^ colorName (getColorChoice ())) ^ "\n");
         true)
    | [w] =>
        (case Color.choiceNamed w of
           SOME c =>
             (setColorChoice c;
              onChange c;
              out (paint "repl.ui" (prefix ^ "color set to " ^ colorName c) ^ "\n");
              true)
         | NONE =>
             (err (paint "error" ("usage: " ^ cmdName ^ " [auto|always|never]") ^ "\n");
              false))
    | _ =>
        (err (paint "error" ("usage: " ^ cmdName ^ " [auto|always|never]") ^ "\n");
         false)

  fun start {quiet = _ : bool, color : Color.choice, basic : bool,
             keys : LineEdit.keys, historyFile : string option} : unit =
    let
      val () = keysRef := keys
      val () = ttyInput := (Posix.ProcEnv.isatty Posix.FileSys.stdin handle _ => false)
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

  fun readExpr {prompt : string, continuation : string,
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
