(* Full Byrd 6-port interactive tracer and debugger UI for the rprolog REPL
   (docs/plans/language/prolog-repl.md, M7 and D9).

   Coordinates `WamInterp`'s zero-overhead Byrd 6-port hook (`Call`, `Exit`,
   `Redo`, `Fail`, `Unify`, `Exception`) with `ReplSession`'s shared debugger
   state (`traceEnabled`, `debugEnabled`, `spies`, `leash`, `visible`) and
   single-key terminal prompts via `ReplFront.readKey`. *)
structure ReplDebug =
struct
  structure W = Wam
  structure WI = WamInterp
  structure A = PlAst

  (* Per-query stepping mode maintained by the tracer UI. *)
  datatype step_mode =
      ModeCreep
    | ModeLeap
    | ModeSkip of int  (* target invocation id *)
    | ModeUp of int    (* target depth *)

  (* Internal error carrying an ISO exception ball. *)
  exception DebugIsoError of PlTerm.term

  (* ---- Mutable tracer UI state ---- *)

  val stepMode : step_mode ref = ref ModeCreep
  val writeMode : bool ref = ref false
  val maxDepth : int option ref = ref (SOME 10)
  val showContext : bool ref = ref false
  (* Module-qualified spies `(modName, predName, arity)` (`arity = ~1` = wildcard);
     unqualified spies live directly in `#spies sess`. *)
  val modSpies : (string * string * int) list ref = ref []

  val allPortNames : string list = ["call", "exit", "redo", "fail", "unify", "exception"]
  val fullPortNames : string list = ["call", "exit", "redo", "fail", "exception"]
  val halfPortNames : string list = ["call", "redo"]
  val loosePortNames : string list = ["call"]
  val tightPortNames : string list = ["call", "redo", "fail", "exception"]

  (* ---- Small deterministic helpers ---- *)

  fun strMember (x : string, xs : string list) : bool =
    List.exists (fn y => y = x) xs

  fun isValidPort (p : string) : bool =
    strMember (p, allPortNames)

  fun normalizePorts (ps : string list) : string list =
    List.filter (fn p => strMember (p, ps)) allPortNames

  fun portToName (port : WI.debug_port) : string =
    case port of
      WI.PortCall => "call"
    | WI.PortExit => "exit"
    | WI.PortRedo => "redo"
    | WI.PortFail => "fail"
    | WI.PortUnify => "unify"
    | WI.PortException => "exception"

  fun portDisplayLabel (port : WI.debug_port) : string * string =
    case port of
      WI.PortCall => ("Call:", "note")
    | WI.PortExit => ("Exit:", "success")
    | WI.PortRedo => ("Redo:", "warning")
    | WI.PortFail => ("Fail:", "error")
    | WI.PortUnify => ("Unify:", "repl.type")
    | WI.PortException => ("Exception:", "repl.exception")

  fun formatPi (pi : W.pi) : string =
    let val base = PlPrint.quoteAtom (#name pi) ^ "/" ^ Int.toString (#arity pi) in
      if #module pi = "user" orelse #module pi = "" then base
      else PlPrint.quoteAtom (#module pi) ^ ":" ^ base
    end

  fun formatSpySpec (modOpt : string option, nm : string, ar : int) : string =
    let
      val base =
        if ar < 0 then PlPrint.quoteAtom nm
        else PlPrint.quoteAtom nm ^ "/" ^ Int.toString ar
    in
      case modOpt of
        NONE => base
      | SOME m =>
          if m = "user" orelse m = "" then base
          else PlPrint.quoteAtom m ^ ":" ^ base
    end

  (* ---- Term & ISO error helpers ---- *)

  fun atomT (st : PlTerm.state, nm : string) : PlTerm.term =
    PlTerm.Atom (PlTerm.internAtom (PlTerm.atoms st, nm))

  fun atomNameOf (st : PlTerm.state, aid : int) : string =
    PlTerm.atomName (PlTerm.atoms st, aid)

  fun str1 (st : PlTerm.state, nm : string, a1 : PlTerm.term) : PlTerm.term =
    let
      val aid = PlTerm.internAtom (PlTerm.atoms st, nm)
      val fid = PlTerm.internFunctor (PlTerm.functors st, aid, 1)
    in
      PlTerm.Str1 (fid, a1)
    end

  fun str2 (st : PlTerm.state, nm : string, a1 : PlTerm.term, a2 : PlTerm.term) : PlTerm.term =
    let
      val aid = PlTerm.internAtom (PlTerm.atoms st, nm)
      val fid = PlTerm.internFunctor (PlTerm.functors st, aid, 2)
    in
      PlTerm.Str2 (fid, a1, a2)
    end

  fun mkIsoError (st : PlTerm.state, errTerm : PlTerm.term, ctx : string) : PlTerm.term =
    str2 (st, "error", errTerm, atomT (st, ctx))

  fun errInst (st : PlTerm.state, ctx : string) : 'a =
    raise DebugIsoError (mkIsoError (st, atomT (st, "instantiation_error"), ctx))

  fun errType (st : PlTerm.state, expected : string, culprit : PlTerm.term, ctx : string) : 'a =
    raise DebugIsoError (mkIsoError (st, str2 (st, "type_error", atomT (st, expected), culprit), ctx))

  fun errDomain (st : PlTerm.state, dom : string, culprit : PlTerm.term, ctx : string) : 'a =
    raise DebugIsoError (mkIsoError (st, str2 (st, "domain_error", atomT (st, dom), culprit), ctx))

  fun compoundParts (st : PlTerm.state, t : PlTerm.term)
      : (string * int * PlTerm.term list) option =
    case PlTerm.deref t of
      PlTerm.List (h, tl) => SOME (".", 2, [h, tl])
    | PlTerm.Str1 (fid, a1) =>
        let val (aid, _) = PlTerm.functorInfo (PlTerm.functors st, fid) in
          SOME (atomNameOf (st, aid), 1, [a1])
        end
    | PlTerm.Str2 (fid, a1, a2) =>
        let val (aid, _) = PlTerm.functorInfo (PlTerm.functors st, fid) in
          SOME (atomNameOf (st, aid), 2, [a1, a2])
        end
    | PlTerm.Str3 (fid, a1, a2, a3) =>
        let val (aid, _) = PlTerm.functorInfo (PlTerm.functors st, fid) in
          SOME (atomNameOf (st, aid), 3, [a1, a2, a3])
        end
    | PlTerm.Str (fid, args) =>
        let val (aid, ar) = PlTerm.functorInfo (PlTerm.functors st, fid) in
          SOME (atomNameOf (st, aid), ar, Vector.foldr op :: [] args)
        end
    | _ => NONE

  fun listToSml (st : PlTerm.state, t : PlTerm.term, ctx : string) : PlTerm.term list =
    let
      fun go (cur, acc) =
        case PlTerm.deref cur of
          PlTerm.Var _ => errInst (st, ctx)
        | PlTerm.Atom aid =>
            if aid = PlTerm.atomNil then List.rev acc
            else errType (st, "list", t, ctx)
        | PlTerm.List (h, tl) => go (tl, h :: acc)
        | _ => errType (st, "list", t, ctx)
    in
      go (t, [])
    end

  (* Read `debugger_write_options` flag to initialize display settings. *)
  fun syncDisplayFromFlag (sess : ReplSession.session) : unit =
    let
      val env = #env sess
      val st = #term env
      fun applyOpt item =
        case compoundParts (st, item) of
          SOME ("portray", 1, [v]) =>
            (case PlTerm.deref v of
               PlTerm.Atom aid =>
                 (case atomNameOf (st, aid) of
                    "true" => writeMode := false
                  | "false" => writeMode := true
                  | _ => ())
             | _ => ())
        | SOME ("max_depth", 1, [v]) =>
            (case PlTerm.deref v of
               PlTerm.Int z =>
                 let val d = IntInf.toInt z handle Overflow => 0 in
                   maxDepth := (if d <= 0 then NONE else SOME d)
                 end
             | _ => ())
        | _ => ()
    in
      case PlBuiltins.getFlag (env, "debugger_write_options") of
        NONE => ()
      | SOME optsT =>
          (List.app applyOpt (listToSml (st, optsT, "debugger_write_options"))
           handle DebugIsoError _ => ())
    end

  (* ---- Mode control ---- *)

  fun isTracing (sess : ReplSession.session) : bool =
    !(#traceEnabled sess)

  fun isDebugging (sess : ReplSession.session) : bool =
    !(#debugEnabled sess) orelse !(#traceEnabled sess)

  fun hasAnySpies (sess : ReplSession.session) : bool =
    not (null (!(#spies sess))) orelse not (null (!modSpies))

  fun enableTrace (sess : ReplSession.session) : unit =
    (#traceEnabled sess := true;
     #debugEnabled sess := true;
     #debug (#env sess) := true;
     stepMode := ModeCreep;
     WI.setDebugActive (#vm sess, true))

  fun disableTrace (sess : ReplSession.session) : unit =
    (#traceEnabled sess := false;
     if hasAnySpies sess then
       (#debugEnabled sess := true;
        #debug (#env sess) := true;
        stepMode := ModeLeap;
        WI.setDebugActive (#vm sess, true))
     else
       (#debugEnabled sess := false;
        #debug (#env sess) := false;
        stepMode := ModeCreep;
        WI.setDebugActive (#vm sess, false)))

  fun enableDebug (sess : ReplSession.session) : unit =
    (#debugEnabled sess := true;
     #debug (#env sess) := true;
     if not (!(#traceEnabled sess)) then stepMode := ModeLeap else ();
     WI.setDebugActive (#vm sess, true))

  fun disableDebug (sess : ReplSession.session) : unit =
    (#debugEnabled sess := false;
     #traceEnabled sess := false;
     #debug (#env sess) := false;
     stepMode := ModeCreep;
     WI.setDebugActive (#vm sess, false))

  fun resetForQuery (sess : ReplSession.session) : unit =
    (if !(#traceEnabled sess) then
       (stepMode := ModeCreep;
        WI.setDebugActive (#vm sess, true))
     else if !(#debugEnabled sess) then
       (stepMode := ModeLeap;
        WI.setDebugActive (#vm sess, true))
     else
       (stepMode := ModeCreep;
        WI.setDebugActive (#vm sess, false)))

  (* ---- Spy point management ---- *)

  fun isSpied (sess : ReplSession.session, pi : W.pi) : bool =
    List.exists (fn (nm, ar) =>
      nm = #name pi andalso (ar < 0 orelse ar = #arity pi)) (!(#spies sess))
    orelse
    List.exists (fn (m, nm, ar) =>
      m = #module pi andalso nm = #name pi andalso (ar < 0 orelse ar = #arity pi)) (!modSpies)

  fun addSpyQualified (sess : ReplSession.session, modOpt : string option, nm : string, ar : int) : unit =
    (case modOpt of
       NONE =>
         let
           val cur = !(#spies sess)
           val exists = List.exists (fn (n0, a0) => n0 = nm andalso a0 = ar) cur
         in
           if not exists then #spies sess := cur @ [(nm, ar)] else ()
         end
     | SOME m =>
         let
           val cur = !modSpies
           val exists = List.exists (fn (m0, n0, a0) => m0 = m andalso n0 = nm andalso a0 = ar) cur
         in
           if not exists then modSpies := cur @ [(m, nm, ar)] else ()
         end;
     enableDebug sess;
     ReplFront.out ("% Spy point placed on " ^ formatSpySpec (modOpt, nm, ar) ^ "\n"))

  fun addSpy (sess : ReplSession.session, nm : string, ar : int) : unit =
    addSpyQualified (sess, NONE, nm, ar)

  fun removeSpyQualified (sess : ReplSession.session, modOpt : string option, nm : string, ar : int) : unit =
    let
      val removed = ref false
      val () =
        case modOpt of
          NONE =>
            let
              val keptS =
                List.filter (fn (n0, a0) =>
                  if n0 = nm andalso (ar < 0 orelse a0 = ar orelse a0 < 0) then
                    (removed := true; false)
                  else true) (!(#spies sess))
              val keptM =
                List.filter (fn (_, n0, a0) =>
                  if n0 = nm andalso (ar < 0 orelse a0 = ar orelse a0 < 0) then
                    (removed := true; false)
                  else true) (!modSpies)
            in
              #spies sess := keptS;
              modSpies := keptM
            end
        | SOME m =>
            let
              val keptM =
                List.filter (fn (m0, n0, a0) =>
                  if m0 = m andalso n0 = nm andalso (ar < 0 orelse a0 = ar orelse a0 < 0) then
                    (removed := true; false)
                  else true) (!modSpies)
              val keptS =
                List.filter (fn (n0, a0) =>
                  if n0 = nm andalso (ar < 0 orelse a0 = ar orelse a0 < 0) then
                    (removed := true; false)
                  else true) (!(#spies sess))
            in
              modSpies := keptM;
              #spies sess := keptS
            end
    in
      if !removed then
        ReplFront.out ("% Spy point removed from " ^ formatSpySpec (modOpt, nm, ar) ^ "\n")
      else
        ReplFront.out ("% No spy point on " ^ formatSpySpec (modOpt, nm, ar) ^ "\n")
    end

  fun removeSpy (sess : ReplSession.session, nm : string, ar : int) : unit =
    removeSpyQualified (sess, NONE, nm, ar)

  fun removeAllSpies (sess : ReplSession.session) : unit =
    (#spies sess := [];
     modSpies := [];
     ReplFront.out "% All spy points removed\n")

  (* ---- Leash & visible ports ---- *)

  fun setLeash (sess : ReplSession.session, ports : string list) : unit =
    #leash sess := normalizePorts ports

  fun setVisible (sess : ReplSession.session, ports : string list) : unit =
    #visible sess := normalizePorts ports

  fun isPortVisible (sess : ReplSession.session, port : WI.debug_port) : bool =
    strMember (portToName port, !(#visible sess))

  fun isPortLeashed (sess : ReplSession.session, port : WI.debug_port) : bool =
    strMember (portToName port, !(#leash sess))

  fun formatPortList (ps : string list) : string =
    case ps of
      [] => "(none)"
    | _ => String.concatWith " " ps

  (* ---- Inspection displays (`debugging/0`, `A`, `g`, `L`, `m`, `h`) ---- *)

  fun showDebugging (sess : ReplSession.session) : unit =
    let
      val modeStr =
        if !(#traceEnabled sess) then "% Debug mode is on (trace)\n"
        else if !(#debugEnabled sess) then "% Debug mode is on\n"
        else "% Debug mode is off\n"
      val allSpiesStrs =
        List.map (fn (nm, ar) => formatSpySpec (NONE, nm, ar)) (!(#spies sess))
        @ List.map (fn (m, nm, ar) => formatSpySpec (SOME m, nm, ar)) (!modSpies)
    in
      ReplFront.out modeStr;
      ReplFront.out ("% Leashed ports: " ^ formatPortList (!(#leash sess)) ^ "\n");
      ReplFront.out ("% Visible ports: " ^ formatPortList (!(#visible sess)) ^ "\n");
      case allSpiesStrs of
        [] => ReplFront.out "% No spy points\n"
      | ss =>
          (ReplFront.out "% Spy points:\n";
           List.app (fn s => ReplFront.out ("%   " ^ s ^ "\n")) ss)
    end

  fun showChoicepoints (sess : ReplSession.session) : unit =
    case WI.activeChoicepoints (#vm sess) of
      [] => ReplFront.out "% No active choicepoints.\n"
    | cps =>
        (ReplFront.out "% Active choicepoints (innermost first):\n";
         List.app (fn (cid, pi) =>
           ReplFront.out ("  [" ^ Int.toString cid ^ "] " ^ formatPi pi ^ "\n")) cps)

  fun formatGoalForDebug (sess : ReplSession.session, frame : WI.debug_frame) : string =
    let
      val goalText =
        ReplSession.termToDisplayString (sess, #goal frame, {
          quoted = true,
          portray = not (!writeMode),
          maxDepth = !maxDepth
        })
      val m = #module (#pi frame)
    in
      if !showContext then
        ReplFront.paint "syn.module" ("[" ^ m ^ "]") ^ " " ^ goalText
      else if m <> "user" andalso m <> "" then
        PlPrint.quoteAtom m ^ ":" ^ goalText
      else goalText
    end

  fun formatPortLine (sess : ReplSession.session, port : WI.debug_port, frame : WI.debug_frame) : string =
    let
      val spyMark = if isSpied (sess, #pi frame) then " * " else "   "
      val (lbl, role) = portDisplayLabel port
      val invStr = "(" ^ Int.toString (#inv frame) ^ ")"
      val goalStr = formatGoalForDebug (sess, frame)
      val clauseExtra =
        case (port, #clauseIdx frame) of
          (WI.PortUnify, SOME idx) =>
            ReplFront.paint "faint" (" [clause " ^ Int.toString idx ^ "]")
        | _ => ""
    in
      spyMark
      ^ ReplFront.paint role lbl ^ " "
      ^ ReplFront.paint "faint" invStr ^ " "
      ^ goalStr ^ clauseExtra
    end

  fun showBacktrace (sess : ReplSession.session, frames : WI.debug_frame list, limitOpt : int option) : unit =
    let
      val selected =
        case limitOpt of
          SOME n => if n > 0 andalso n < List.length frames then List.take (frames, n) else frames
        | NONE => frames
    in
      ReplFront.out "% Goal stack (innermost first):\n";
      List.app (fn (f : WI.debug_frame) =>
        let
          val altMark = if #hasAlt f then " *" else ""
          val prefix = "  [" ^ Int.toString (#depth f) ^ "] (" ^ Int.toString (#inv f) ^ ") "
        in
          ReplFront.out (prefix ^ formatGoalForDebug (sess, f) ^ altMark ^ "\n")
        end) selected
    end

  fun showClausesForPi (sess : ReplSession.session, pi : W.pi) : unit =
    let
      val env = #env sess
      val st = #term env
      val db = #db env
      val ops = !(#ops env)
      val pOpts : PlPrint.options = {
        quoted = true,
        ignoreOps = false,
        numbervars = true,
        maxDepth = NONE,
        opTable = ops
      }
      val wOpts : PlIo.write_opts = {
        quoted = true,
        ignoreOps = false,
        numbervars = true,
        maxDepth = NONE,
        variableNames = [],
        opTable = ops
      }
      val isDyn = PlDb.isDynamic (db, pi)
      val dynClauses = if isDyn then #clauses (PlDb.snapshot (db, pi, NONE)) else []
      val staticEntries = ReplSession.clausesForPi (sess, pi)
    in
      if isDyn andalso not (null dynClauses) then
        (ReplFront.out (":- dynamic(" ^ formatPi pi ^ ").\n");
         List.app (fn (c : PlDb.clause_rec) =>
           let
             val (h, b) = PlDb.copyClause (st, c)
             val cl =
               case PlTerm.deref b of
                 PlTerm.Atom aid => if aid = PlTerm.atomTrue then h else str2 (st, ":-", h, b)
               | _ => str2 (st, ":-", h, b)
           in
             ReplFront.out (PlIo.formatTerm (st, cl, wOpts) ^ ".\n")
           end) dynClauses)
      else if not (null staticEntries) then
        List.app (fn (e : ReplSession.clause_entry) =>
          ReplFront.out (PlPrint.showItem pOpts (#item e) ^ "\n")) staticEntries
      else
        ReplFront.out ("% No source clauses available for " ^ formatPi pi ^ "\n")
    end

  fun showLastException (sess : ReplSession.session) : unit =
    case WI.lastException (#vm sess) of
      NONE => ReplFront.out "% No current exception\n"
    | SOME ball =>
        let
          val text =
            ReplSession.termToDisplayString (sess, ball, {quoted = true, portray = false, maxDepth = NONE})
        in
          ReplFront.out ("% Exception: " ^ text ^ "\n")
        end

  val tracerHelpText : string =
    "Byrd 6-port debugger commands:\n\
    \  c, Enter, Space  creep (next visible port)\n\
    \  s                skip (jump to Exit/Fail/Exception of current goal)\n\
    \  l                leap (continue to next spy point or exception)\n\
    \  u                up (finish current goal, stop at parent)\n\
    \  f                fail (force current goal to fail)\n\
    \  [N] r            retry current goal (or ancestor invocation N)\n\
    \  [N] g            goals (print stack backtrace, optionally top N frames)\n\
    \  A                alternatives (list active choicepoints)\n\
    \  w / p            display goals with write / print (portray)\n\
    \  [N] d            set max_depth to N (0 = unlimited, default = 10)\n\
    \  + / -            set / clear spy point on current predicate\n\
    \  L                list clauses of current predicate\n\
    \  m                show full details of current exception\n\
    \  C                toggle module context display\n\
    \  b                enter nested break level\n\
    \  a                abort query to top-level\n\
    \  n                nodebug (turn off debugging and continue)\n\
    \  e                exit rprolog\n\
    \  h, ?             show this help\n"

  (* ---- Interactive tracer prompt loop ---- *)

  fun promptAtPort (sess : ReplSession.session, runBreak : unit -> unit,
                    port : WI.debug_port, frame : WI.debug_frame,
                    ancestors : WI.debug_frame list) : WI.debug_cmd =
    let
      fun validRetryTarget (target : int) : bool =
        target > 0
        andalso (target = #inv frame orelse List.exists (fn f => #inv f = target) ancestors)

      fun displayAndPrompt () : WI.debug_cmd =
        (ReplFront.out (formatPortLine (sess, port, frame) ^ " ");
         readLoop (NONE, true))

      and readLoop (numPrefix : int option, showQ : bool) : WI.debug_cmd =
        let
          val pr = if showQ then "? " else ""
        in
          case ReplFront.readKey {prompt = pr, promptRole = "repl.prompt"} of
            LineEdit.KeyInterrupted => (ReplFront.out "\n"; WI.DbgAbort)
          | LineEdit.KeyEnd => (ReplFront.out "\n"; WI.DbgAbort)
          | LineEdit.KeyEvent ev => handleEvent (numPrefix, ev)
        end

      and handleEvent (numPrefix : int option, ev : Key.event) : WI.debug_cmd =
        case ev of
          Key.Named (Key.Enter, _) =>
            (ReplFront.out "\n"; stepMode := ModeCreep; WI.DbgCreep)
        | Key.Named (Key.Backspace, _) =>
            let
              val nextN =
                case numPrefix of
                  NONE => NONE
                | SOME n => if n < 10 then NONE else SOME (n div 10)
            in
              readLoop (nextN, false)
            end
        | Key.Named (Key.Escape, _) => readLoop (NONE, false)
        | Key.Char (cp, mods) =>
            if #ctrl mods then
              if cp = Char.ord #"c" orelse cp = Char.ord #"d" then
                (ReplFront.out "\n"; WI.DbgAbort)
              else readLoop (numPrefix, false)
            else if #alt mods then
              readLoop (numPrefix, false)
            else if cp >= Char.ord #"0" andalso cp <= Char.ord #"9" then
              let
                val d = cp - Char.ord #"0"
                val n' = getOpt (numPrefix, 0) * 10 + d
              in
                ReplFront.out (String.str (Char.chr cp));
                readLoop (SOME n', false)
              end
            else dispatchChar (numPrefix, cp)
        | Key.Paste s =>
            if String.size s > 0 then dispatchChar (numPrefix, Char.ord (String.sub (s, 0)))
            else readLoop (numPrefix, false)
        | _ => readLoop (numPrefix, false)

      and dispatchChar (numPrefix : int option, cp : int) : WI.debug_cmd =
        if cp = Char.ord #"c" orelse cp = Char.ord #" " then
          (ReplFront.out "creep\n"; stepMode := ModeCreep; WI.DbgCreep)
        else if cp = Char.ord #"s" then
          (ReplFront.out "skip\n";
           case port of
             WI.PortCall => (stepMode := ModeSkip (#inv frame); WI.DbgSkip)
           | WI.PortRedo => (stepMode := ModeSkip (#inv frame); WI.DbgSkip)
           | WI.PortUnify => (stepMode := ModeSkip (#inv frame); WI.DbgSkip)
           | _ => (stepMode := ModeCreep; WI.DbgCreep))
        else if cp = Char.ord #"l" then
          (ReplFront.out "leap\n"; stepMode := ModeLeap; WI.DbgLeap)
        else if cp = Char.ord #"u" then
          (ReplFront.out "up\n";
           if #depth frame <= 1 then
             (stepMode := ModeSkip (#inv frame); WI.DbgSkip)
           else
             (stepMode := ModeUp (#depth frame - 1); WI.DbgUp))
        else if cp = Char.ord #"f" then
          (ReplFront.out "fail\n"; stepMode := ModeCreep; WI.DbgFail)
        else if cp = Char.ord #"r" then
          let val target = getOpt (numPrefix, #inv frame) in
            if validRetryTarget target then
              (ReplFront.out "retry\n"; stepMode := ModeCreep; WI.DbgRetry numPrefix)
            else
              (ReplFront.out ("\n% No active frame with invocation number " ^ Int.toString target ^ "\n");
               displayAndPrompt ())
          end
        else if cp = Char.ord #"g" then
          (ReplFront.out "\n";
           showBacktrace (sess, frame :: ancestors, numPrefix);
           displayAndPrompt ())
        else if cp = Char.ord #"A" then
          (ReplFront.out "\n";
           showChoicepoints sess;
           displayAndPrompt ())
        else if cp = Char.ord #"w" then
          (ReplFront.out "[write]\n";
           writeMode := true;
           displayAndPrompt ())
        else if cp = Char.ord #"p" then
          (ReplFront.out "[print]\n";
           writeMode := false;
           displayAndPrompt ())
        else if cp = Char.ord #"d" then
          let
            val nextD =
              case numPrefix of
                NONE => SOME 10
              | SOME 0 => NONE
              | SOME n => SOME n
            val lbl = case nextD of NONE => "inf" | SOME n => Int.toString n
          in
            maxDepth := nextD;
            ReplFront.out ("[max_depth=" ^ lbl ^ "]\n");
            displayAndPrompt ()
          end
        else if cp = Char.ord #"+" then
          let val pi = #pi frame in
            ReplFront.out "\n";
            if #module pi = "user" orelse #module pi = "" then
              addSpyQualified (sess, NONE, #name pi, #arity pi)
            else
              addSpyQualified (sess, SOME (#module pi), #name pi, #arity pi);
            displayAndPrompt ()
          end
        else if cp = Char.ord #"-" then
          let val pi = #pi frame in
            ReplFront.out "\n";
            removeSpyQualified (sess, SOME (#module pi), #name pi, #arity pi);
            displayAndPrompt ()
          end
        else if cp = Char.ord #"L" then
          (ReplFront.out "\n";
           showClausesForPi (sess, #pi frame);
           displayAndPrompt ())
        else if cp = Char.ord #"m" then
          (ReplFront.out "\n";
           showLastException sess;
           displayAndPrompt ())
        else if cp = Char.ord #"C" then
          (showContext := not (!showContext);
           ReplFront.out ("[context=" ^ (if !showContext then "on" else "off") ^ "]\n");
           displayAndPrompt ())
        else if cp = Char.ord #"b" then
          let
            val vm = #vm sess
            val savedMode = !stepMode
            val savedTrace = !(#traceEnabled sess)
            val savedDebug = !(#debugEnabled sess)
            val savedActive = WI.isDebugActive vm
            fun restore () =
              (stepMode := savedMode;
               #traceEnabled sess := savedTrace;
               #debugEnabled sess := savedDebug;
               #debug (#env sess) := (savedTrace orelse savedDebug);
               WI.setDebugActive (vm, savedActive))
          in
            ReplFront.out "\n";
            #traceEnabled sess := false;
            #debugEnabled sess := false;
            #debug (#env sess) := false;
            WI.setDebugActive (vm, false);
            (runBreak () before restore ())
            handle ex => (restore (); raise ex);
            displayAndPrompt ()
          end
        else if cp = Char.ord #"a" then
          (ReplFront.out "abort\n"; WI.DbgAbort)
        else if cp = Char.ord #"n" then
          (ReplFront.out "nodebug\n"; disableDebug sess; WI.DbgNodebug)
        else if cp = Char.ord #"e" then
          (ReplFront.out "exit\n"; WI.DbgExit)
        else if cp = Char.ord #"h" orelse cp = Char.ord #"?" then
          (ReplFront.out ("\n" ^ tracerHelpText);
           displayAndPrompt ())
        else
          (ReplFront.out "\n% Unknown option (h for help)\n";
           displayAndPrompt ())
    in
      displayAndPrompt ()
    end

  (* ---- Core Byrd 6-port hook installed into WamInterp ---- *)

  fun isHiddenDebugPi (sess : ReplSession.session, pi : W.pi) : bool =
    if isSpied (sess, pi) then false
    else
      let
        val m = #module pi
        val nm = #name pi
        val ar = #arity pi
      in
        m = "system"
        orelse (String.size nm > 0 andalso String.sub (nm, 0) = #"$")
        orelse
          (case (nm, ar) of
             ("trace", 0) => true
           | ("notrace", 0) => true
           | ("tracing", 0) => true
           | ("gtrace", 0) => true
           | ("debug", 0) => true
           | ("nodebug", 0) => true
           | ("debugging", 0) => true
           | ("spy", 1) => true
           | ("nospy", 1) => true
           | ("nospyall", 0) => true
           | ("leash", 1) => true
           | ("visible", 1) => true
           | ("halt", 0) => true
           | ("halt", 1) => true
           | ("abort", 0) => true
           | ("break", 0) => true
           | ("time", 1) => true
           | _ => false)
      end

  fun debugHook (sess : ReplSession.session, runBreak : unit -> unit)
      (port : WI.debug_port, frame : WI.debug_frame, ancestors : WI.debug_frame list) : WI.debug_cmd =
    if not (isDebugging sess) orelse isHiddenDebugPi (sess, #pi frame) then WI.DbgCreep
    else
      let
        val isExn = (port = WI.PortException)
        val shouldStop =
          case !stepMode of
            ModeCreep => true
          | ModeLeap =>
              if isExn orelse isSpied (sess, #pi frame) then (stepMode := ModeCreep; true)
              else false
          | ModeSkip targetInv =>
              if isExn then (stepMode := ModeCreep; true)
              else if #inv frame = targetInv andalso
                      (port = WI.PortExit orelse port = WI.PortFail) then
                (stepMode := ModeCreep; true)
              else false
          | ModeUp targetDepth =>
              if isExn orelse #depth frame <= targetDepth then
                (stepMode := ModeCreep; true)
              else false
      in
        if not shouldStop then WI.DbgCreep
        else if not (isPortVisible (sess, port)) then WI.DbgCreep
        else if not (isPortLeashed (sess, port)) then
          (ReplFront.out (formatPortLine (sess, port, frame) ^ "\n");
           WI.DbgCreep)
        else
          promptAtPort (sess, runBreak, port, frame, ancestors)
      end

  fun installHook (sess : ReplSession.session, runBreak : unit -> unit) : unit =
    (stepMode := ModeCreep;
     writeMode := false;
     maxDepth := SOME 10;
     showContext := false;
     modSpies := [];
     syncDisplayFromFlag sess;
     WI.setDebugHook (#vm sess, SOME (debugHook (sess, runBreak)));
     resetForQuery sess)

  (* ---- Spec parsing for `spy/1`, `nospy/1`, `leash/1`, `visible/1` ---- *)

  fun parseAndApplySpySpec (sess : ReplSession.session, spec : PlTerm.term,
                            isAdd : bool, ctx : string) : unit =
    let
      val st = #term (#env sess)
      fun expectArity (arT : PlTerm.term) : int =
        case PlTerm.deref arT of
          PlTerm.Var _ => errInst (st, ctx)
        | PlTerm.Int z =>
            let val n = IntInf.toInt z handle Overflow => ~1 in
              if n >= 0 then n else errDomain (st, "not_less_than_zero", arT, ctx)
            end
        | other => errType (st, "integer", other, ctx)

      fun applyOne (modOpt : string option, nm : string, ar : int) : unit =
        if isAdd then addSpyQualified (sess, modOpt, nm, ar)
        else removeSpyQualified (sess, modOpt, nm, ar)

      fun go (modOpt : string option, cur : PlTerm.term) : unit =
        case PlTerm.deref cur of
          PlTerm.Var _ => errInst (st, ctx)
        | PlTerm.Atom aid =>
            let val nm = atomNameOf (st, aid) in
              if nm = "[]" andalso not (Option.isSome modOpt) then ()
              else applyOne (modOpt, nm, ~1)
            end
        | PlTerm.List (h, tl) => (go (modOpt, h); go (modOpt, tl))
        | _ =>
            (case compoundParts (st, cur) of
               SOME (",", 2, [a, b]) => (go (modOpt, a); go (modOpt, b))
             | SOME (":", 2, [mT, inner]) =>
                 (case PlTerm.deref mT of
                    PlTerm.Var _ => errInst (st, ctx)
                  | PlTerm.Atom aid => go (SOME (atomNameOf (st, aid)), inner)
                  | other => errType (st, "atom", other, ctx))
             | SOME ("/", 2, [nmT, arT]) =>
                 (case PlTerm.deref nmT of
                    PlTerm.Var _ => errInst (st, ctx)
                  | PlTerm.Atom aid => applyOne (modOpt, atomNameOf (st, aid), expectArity arT)
                  | other => errType (st, "atom", other, ctx))
             | SOME ("//", 2, [nmT, arT]) =>
                 (case PlTerm.deref nmT of
                    PlTerm.Var _ => errInst (st, ctx)
                  | PlTerm.Atom aid => applyOne (modOpt, atomNameOf (st, aid), expectArity arT + 2)
                  | other => errType (st, "atom", other, ctx))
             | SOME (nm, ar, _) => applyOne (modOpt, nm, ar)
             | NONE => errType (st, "predicate_indicator", cur, ctx))
    in
      go (NONE, spec)
    end

  fun applyPortSpec (sess : ReplSession.session, targetRef : string list ref,
                     spec : PlTerm.term, label : string, ctx : string) : WI.builtin_result =
    let
      val st = #term (#env sess)

      fun addPort (p : string, cur : string list) : string list =
        if p = "all" then allPortNames
        else if isValidPort p then normalizePorts (p :: cur)
        else errDomain (st, "debug_port", atomT (st, p), ctx)

      fun delPort (p : string, cur : string list) : string list =
        if p = "all" then []
        else if isValidPort p then List.filter (fn x => x <> p) cur
        else errDomain (st, "debug_port", atomT (st, p), ctx)

      fun applyItem (t : PlTerm.term, cur : string list) : string list =
        case PlTerm.deref t of
          PlTerm.Var _ => errInst (st, ctx)
        | PlTerm.Atom aid =>
            (case atomNameOf (st, aid) of
               "all" => allPortNames
             | "full" => fullPortNames
             | "half" => halfPortNames
             | "loose" => loosePortNames
             | "tight" => tightPortNames
             | "none" => []
             | "off" => []
             | "[]" => cur
             | p =>
                 if isValidPort p then normalizePorts (p :: cur)
                 else errDomain (st, "debug_port", t, ctx))
        | PlTerm.List (h, tl) =>
            let val cur1 = applyItem (h, cur) in applyItem (tl, cur1) end
        | _ =>
            (case compoundParts (st, t) of
               SOME ("+", 1, [a]) =>
                 (case PlTerm.deref a of
                    PlTerm.Var _ => errInst (st, ctx)
                  | PlTerm.Atom aid => addPort (atomNameOf (st, aid), cur)
                  | other => errType (st, "atom", other, ctx))
             | SOME ("-", 1, [a]) =>
                 (case PlTerm.deref a of
                    PlTerm.Var _ => errInst (st, ctx)
                  | PlTerm.Atom aid => delPort (atomNameOf (st, aid), cur)
                  | other => errType (st, "atom", other, ctx))
             | _ => errDomain (st, "debug_port", t, ctx))
    in
      case compoundParts (st, spec) of
        SOME ("?", 1, [outT]) =>
          let val curList = PlTerm.makeList (List.map (fn p => atomT (st, p)) (!targetRef)) in
            case PlTerm.unify st (outT, curList) of
              PlTerm.UnifyOk => WI.BuiltinOk NONE
            | PlTerm.UnifyFail => WI.BuiltinFail
            | PlTerm.UnifyOccursError =>
                WI.BuiltinThrow (mkIsoError (st, str1 (st, "representation_error", atomT (st, "term")), ctx))
          end
      | _ =>
          let val updated = applyItem (spec, !targetRef) in
            targetRef := updated;
            ReplFront.out ("% " ^ label ^ ": " ^ formatPortList updated ^ "\n");
            WI.BuiltinOk NONE
          end
    end

  (* ---- `$repl_call/2` debugger dispatcher ---- *)

  fun handleReplCall (sess : ReplSession.session, opName : string, args : PlTerm.term list)
      : WI.builtin_result option =
    let
      fun ok () = SOME (WI.BuiltinOk NONE)
    in
      (case (opName, args) of
         ("trace", []) => (enableTrace sess; ok ())
       | ("notrace", []) => (disableTrace sess; ok ())
       | ("tracing", []) =>
           if isTracing sess then ok () else SOME WI.BuiltinFail
       | ("gtrace", []) =>
           (ReplFront.out "% Graphical tracer not available; enabling text tracer.\n";
            enableTrace sess;
            ok ())
       | ("debug", []) => (enableDebug sess; ok ())
       | ("nodebug", []) => (disableDebug sess; ok ())
       | ("debugging", []) => (showDebugging sess; ok ())
       | ("spy", [spec]) => (parseAndApplySpySpec (sess, spec, true, "spy/1"); ok ())
       | ("nospy", [spec]) => (parseAndApplySpySpec (sess, spec, false, "nospy/1"); ok ())
       | ("nospyall", []) => (removeAllSpies sess; ok ())
       | ("leash", [spec]) =>
           SOME (applyPortSpec (sess, #leash sess, spec, "Leashed ports", "leash/1"))
       | ("visible", [spec]) =>
           SOME (applyPortSpec (sess, #visible sess, spec, "Visible ports", "visible/1"))
       | _ => NONE)
      handle DebugIsoError ball => SOME (WI.BuiltinThrow ball)
    end
end
