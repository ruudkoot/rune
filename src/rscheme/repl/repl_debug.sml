(* Interactive Scheme debugger for the rscheme REPL
   (docs/plans/language/scheme.md, D13, D14, and M27).

   Provides zero-overhead call/return tracing (`,trace`/`,untrace`),
   procedure breakpoints (`,break`/`,unbreak`), stepping (`,step`,
   `,next`, `,finish`, `,continue`, `,abort`), frame inspection
   (`,bt`, `,up`, `,down`, `,frame`, `,locals`) with both active
   continuation frames and the bounded 64-entry circular tail-call
   trace ring, nested `[debug N] > ` sub-REPL evaluation in the
   selected frame's lexical scope, exception entry, and `Ctrl-C`
   interrupt action menus. *)
structure ReplDebug =
struct
  structure C = ScmCore
  structure I = ScmInterp
  structure D = ScmDialect
  structure O = ScmOptions
  structure P = ScmPrint
  structure U = ScmUnits

  exception DebugAbort

  datatype step_mode =
      StepNone
    | StepStep
    | StepNext of int
    | StepFinish of int

  datatype interrupt_action =
      IntContinue
    | IntAbort
    | IntQuit

  type active_frame = {
    id : int,
    name : string,
    callSpan : C.span,
    curSpan : C.span ref,
    args : I.value list,
    paramStamps : int list,
    env : I.debug_env,
    curEnv : I.debug_env ref,
    depth : int,
    wasTail : bool
  }

  val stepMode : step_mode ref = ref StepNone
  val activeFrames : active_frame list ref = ref []
  val nextFrameId : int ref = ref 1
  val traceDepth : int ref = ref 0
  val suspended : bool ref = ref false

  fun trim (s : string) : string =
    let
      val n = String.size s
      fun left i = if i < n andalso Char.isSpace (String.sub (s, i)) then left (i + 1) else i
      fun right i = if i > 0 andalso Char.isSpace (String.sub (s, i - 1)) then right (i - 1) else i
      val a = left 0
      val b = right n
    in
      if b <= a then "" else String.substring (s, a, b - a)
    end

  fun splitWords (s : string) : string list =
    String.tokens Char.isSpace s

  fun containsName (xs : string list, nm : string) : bool =
    List.exists (fn x => x = nm) xs

  fun addUnique (xs : string list, nm : string) : string list =
    if nm = "" orelse containsName (xs, nm) then xs else xs @ [nm]

  fun removeAll (xs : string list, nm : string) : string list =
    List.filter (fn x => x <> nm) xs

  fun formatSpanOpt (sp : C.span) : string =
    if #file sp = "" andalso #line sp = 0 andalso #col sp = 0 then ""
    else C.formatSpan sp

  fun formatCall (sess : ReplSession.session, nm : string, args : I.value list) : string =
    let
      val argStrs = List.map (fn a => ReplPrint.formatValue (sess, I.unwrapDebugValue a)) args
    in
      if null argStrs then "(" ^ nm ^ ")"
      else "(" ^ nm ^ " " ^ String.concatWith " " argStrs ^ ")"
    end

  fun frameLocals (sess : ReplSession.session, fr : active_frame) : (string * I.value) list =
    let
      val curMap = !(#curEnv fr)
      fun lookupVal st =
        case I.debugEnvLookup (curMap, st) of
          SOME v => SOME (I.unwrapDebugValue v)
        | NONE =>
            (case I.debugEnvLookup (#env fr, st) of
               SOME v => SOME (I.unwrapDebugValue v)
             | NONE => NONE)

      val (paramItems, seenParams) =
        let
          fun go ([], _, acc, seen) = (List.rev acc, seen)
            | go (st :: rest, idx, acc, seen) =
                let
                  val nm =
                    case ReplSession.stampName (sess, st) of
                      SOME s => s
                    | NONE => "arg" ^ Int.toString idx
                  val acc' =
                    case lookupVal st of
                      SOME v => (nm, v) :: acc
                    | NONE => acc
                in
                  go (rest, idx + 1, acc', IntSet.add (seen, st))
                end
        in
          go (#paramStamps fr, 0, [], IntSet.empty)
        end

      val extraItems =
        List.mapPartial (fn (st, rawVal) =>
          if IntSet.member (seenParams, st) then NONE
          else
            case ReplSession.stampName (sess, st) of
              SOME nm => SOME (nm, I.unwrapDebugValue rawVal)
            | NONE => NONE)
          (I.debugEnvBindings curMap)
    in
      paramItems @ extraItems
    end

  fun formatFrameLine (sess : ReplSession.session, idx : int, isSel : bool, fr : active_frame) : string =
    let
      val marker = if isSel then "*" else " "
      val callTxt = formatCall (sess, #name fr, #args fr)
      val spTxt =
        let val s = formatSpanOpt (!(#curSpan fr)) in
          if s <> "" then s else formatSpanOpt (#callSpan fr)
        end
      val spPart = if spTxt = "" then "" else " at " ^ spTxt
      val tailPart = if #wasTail fr then " [tail]" else ""
    in
      marker ^ "#" ^ Int.toString idx ^ "  " ^ callTxt ^ spPart ^ tailPart
    end

  fun printBacktrace (sess : ReplSession.session, frames : active_frame list,
                      selIdx : int, tailSnap : I.tail_entry list) : unit =
    let
      val () = ReplFront.out (ReplFront.paint "repl.ui" "Active continuation frames:\n")
      val () =
        if null frames then
          ReplFront.out "  (no active call frames)\n"
        else
          let
            fun showFrames (_, []) = ()
              | showFrames (i, f :: rest) =
                  (ReplFront.out ("  " ^ formatFrameLine (sess, i, i = selIdx, f) ^ "\n");
                   showFrames (i + 1, rest))
          in
            showFrames (0, frames)
          end
      val () = ReplFront.out (ReplFront.paint "repl.ui" "Recent tail-call trace ring (bounded 64):\n")
      val () =
        if null tailSnap then
          ReplFront.out "  (empty)\n"
        else
          let
            fun showTail (_, []) = ()
              | showTail (i, e :: rest) =
                  let
                    val spTxt = formatSpanOpt (#span e)
                    val spPart = if spTxt = "" then "" else " at " ^ spTxt
                    val line =
                      "  t#" ^ Int.toString i ^ "  (" ^ #name e ^ ", argc="
                      ^ Int.toString (#argc e) ^ ")" ^ spPart
                  in
                    ReplFront.out (line ^ "\n");
                    showTail (i + 1, rest)
                  end
          in
            showTail (0, tailSnap)
          end
    in
      ()
    end

  fun printLocals (sess : ReplSession.session, frames : active_frame list, selIdx : int) : unit =
    if selIdx < 0 orelse selIdx >= List.length frames then
      ReplFront.out "  (no selected frame)\n"
    else
      let
        val fr = List.nth (frames, selIdx)
        val locs = frameLocals (sess, fr)
      in
        if null locs then
          ReplFront.out "  (no lexical locals in frame)\n"
        else
          List.app (fn (nm, v) =>
            ReplFront.out ("  " ^ nm ^ " = " ^ ReplPrint.formatValue (sess, v) ^ "\n")) locs
      end

  fun clearRuntimeState (sess : ReplSession.session) : unit = (
    stepMode := StepNone;
    activeFrames := [];
    traceDepth := 0;
    suspended := false;
    #debugActive sess :=
      (not (null (!(#tracedProcs sess))) orelse not (null (!(#breakProcs sess))))
  )

  fun suspendVmHooks (sess : ReplSession.session) : unit =
    let val vm = #vm sess in
      I.setFrameHook (vm, NONE);
      I.setStepEnvHook (vm, NONE);
      I.setDebugHooks (vm, I.defaultDebugHooks)
    end

  val debugHelpText : string =
    "Debugger commands:\n\
    \  ,bt                  Show backtrace (active frames + 64-entry tail-call ring)\n\
    \  ,up [N] / ,down [N]  Move up or down active frames\n\
    \  ,frame N             Select active frame N\n\
    \  ,locals              Display lexical bindings in the selected frame\n\
    \  ,step  (,s)          Step to next call or evaluation event\n\
    \  ,next  (,n)          Step over calls at current or shallower depth\n\
    \  ,finish (,f)         Run until selected frame returns\n\
    \  ,continue (,c)       Resume normal execution\n\
    \  ,abort (,a)          Unwind back to top-level REPL prompt\n\
    \  ,trace [PROC...]     Trace calls/returns or list traced procedures\n\
    \  ,untrace [PROC...]   Stop tracing procedure(s) or all\n\
    \  ,break [PROC...]     Set breakpoint on procedure(s) or list breakpoints\n\
    \  ,unbreak [PROC...]   Clear breakpoint(s) or all\n\
    \  ,debug [on|off]      Toggle debug-on-uncaught-exception\n\
    \  ,help  (,h)          Show this debugger help\n\
    \  <expr>               Evaluate Scheme expression in selected frame scope\n"

  (* Forward-declared via ref so `enterSubRepl` and `syncVmHooks` cleanly share hooks *)
  val syncHookRef : (ReplSession.session -> unit) ref = ref (fn _ => ())

  fun syncHooks (sess : ReplSession.session) : unit =
    (!syncHookRef) sess

  fun addTrace (sess : ReplSession.session, names : string list) : unit = (
    List.app (fn nm => #tracedProcs sess := addUnique (!(#tracedProcs sess), nm)) names;
    syncHooks sess
  )

  fun removeTrace (sess : ReplSession.session, names : string list) : unit = (
    if null names then #tracedProcs sess := []
    else List.app (fn nm => #tracedProcs sess := removeAll (!(#tracedProcs sess), nm)) names;
    syncHooks sess
  )

  fun addBreak (sess : ReplSession.session, names : string list) : unit = (
    List.app (fn nm => #breakProcs sess := addUnique (!(#breakProcs sess), nm)) names;
    syncHooks sess
  )

  fun removeBreak (sess : ReplSession.session, names : string list) : unit = (
    if null names then #breakProcs sess := []
    else List.app (fn nm => #breakProcs sess := removeAll (!(#breakProcs sess), nm)) names;
    syncHooks sess
  )

  fun showTraced (sess : ReplSession.session) : unit =
    let val xs = !(#tracedProcs sess) in
      if null xs then ReplFront.out "No procedures currently traced.\n"
      else ReplFront.out ("Traced procedures: " ^ String.concatWith " " xs ^ "\n")
    end

  fun showBreaks (sess : ReplSession.session) : unit =
    let val xs = !(#breakProcs sess) in
      if null xs then ReplFront.out "No active breakpoints.\n"
      else ReplFront.out ("Breakpoints: " ^ String.concatWith " " xs ^ "\n")
    end

  fun formatDebugError (sess : ReplSession.session, exnVal : exn) : string =
    let
      val std = ReplSession.currentStd sess
    in
      case exnVal of
        ScmLexer.LexError (sp, m) => ScmSource.formatSpan sp ^ ": lex error: " ^ m
      | ScmReader.ReadError (sp, m) => ScmSource.formatSpan sp ^ ": read error: " ^ m
      | ScmExpand.ExpandError (sp, m) => ScmSource.formatSpan sp ^ ": expand error: " ^ m
      | ScmLibrary.LibraryError (sp, m) => ScmSource.formatSpan sp ^ ": library error: " ^ m
      | ReplSession.ReplError m => m
      | U.Error m => m
      | _ => General.exnMessage exnVal
      before ignore std
    end

  fun enterSubRepl (sess : ReplSession.session, reason : string,
                    framesSnap : active_frame list, tailSnap : I.tail_entry list) : unit =
    let
      val oldLevel = !(#breakLevel sess)
      val () = #breakLevel sess := oldLevel + 1
      val lvl = !(#breakLevel sess)
      val selIdx = ref 0
      val savedStep = !stepMode
      val () = stepMode := StepNone
      val () =
        (ReplFront.freshLine ();
         ReplFront.out (ReplFront.paint "repl.ui" reason ^ "\n");
         if not (null framesSnap) then
           ReplFront.out ("  " ^ formatFrameLine (sess, 0, true, List.nth (framesSnap, 0)) ^ "\n")
         else ())

      fun selectedDepth () : int =
        if null framesSnap then 0
        else #depth (List.nth (framesSnap, !selIdx))

      fun innerDepth () : int =
        case framesSnap of
          f :: _ => #depth f
        | [] => 0

      fun selectFrame (idx : int) : unit =
        let val maxIdx = Int.max (0, List.length framesSnap - 1) in
          if null framesSnap then
            ReplFront.out "  (no active call frames)\n"
          else
            let val clamped = Int.max (0, Int.min (maxIdx, idx)) in
              selIdx := clamped;
              ReplFront.out ("  " ^ formatFrameLine (sess, clamped, true, List.nth (framesSnap, clamped)) ^ "\n")
            end
        end

      fun evalInSelectedFrame (exprText : string) : unit =
        let
          val locals =
            if !selIdx >= 0 andalso !selIdx < List.length framesSnap then
              frameLocals (sess, List.nth (framesSnap, !selIdx))
            else []
          val savedSusp = !suspended
          val () = suspended := true
          val () = suspendVmHooks sess
          val res =
            (SOME (ReplSession.evalInScope (sess, locals, exprText))
             handle ex =>
               (ReplFront.err (ReplFront.paint "error" ("error: " ^ formatDebugError (sess, ex)) ^ "\n");
                NONE))
          val () = suspended := savedSusp
          val () = suspendVmHooks sess
        in
          case res of
            SOME (I.Done v) => ReplPrint.printResult (sess, v, true)
          | SOME (I.Uncaught exVal) =>
              ReplFront.err
                (ReplFront.paint "repl.exception" "uncaught exception: "
                 ^ ReplPrint.formatValue (sess, exVal) ^ "\n")
          | SOME I.StepLimit =>
              ReplFront.err (ReplFront.paint "error" "error: step limit exceeded\n")
          | NONE => ()
        end

      fun parseDelta ([], def) = def
        | parseDelta (tok :: _, def) =
            case Int.fromString tok of
              SOME n => n
            | NONE => def

      fun readExprUnmasked cfg =
        let val was = Runtime.maskInterrupt false in
          (ReplFront.readExpr cfg before ignore (Runtime.maskInterrupt was))
          handle e => (ignore (Runtime.maskInterrupt was); raise e)
        end

      fun debugPrompt () : string =
        "[debug " ^ Int.toString lvl ^ "] > "

      fun loop () : unit =
        let
          val res =
            readExprUnmasked {
              prompt = debugPrompt (),
              continuation = ".. ",
              isComplete = fn t =>
                ReplScan.isComplete (ReplSession.dialectConfig sess, t),
              complete = ReplComplete.complete sess,
              hint = ReplComplete.hint sess,
              highlight = ReplHighlight.highlight sess
            }
        in
          case res of
            LineEdit.End =>
              (ReplFront.out "\n";
               clearRuntimeState sess;
               raise DebugAbort)
          | LineEdit.Interrupted =>
              (ReplFront.out "\n";
               loop ())
          | LineEdit.Line raw =>
              let val trimmed = trim raw in
                if trimmed = "" then loop ()
                else if ReplScan.isCommand trimmed then
                  (case splitWords trimmed of
                     [",c"] => (stepMode := StepNone; ())
                   | [",continue"] => (stepMode := StepNone; ())
                   | [",s"] => (stepMode := StepStep; ())
                   | [",step"] => (stepMode := StepStep; ())
                   | [",n"] => (stepMode := StepNext (innerDepth ()); ())
                   | [",next"] => (stepMode := StepNext (innerDepth ()); ())
                   | [",f"] => (stepMode := StepFinish (selectedDepth ()); ())
                   | [",finish"] => (stepMode := StepFinish (selectedDepth ()); ())
                   | [",a"] => (clearRuntimeState sess; raise DebugAbort)
                   | [",abort"] => (clearRuntimeState sess; raise DebugAbort)
                   | [",q"] => (clearRuntimeState sess; raise DebugAbort)
                   | [",quit"] => (clearRuntimeState sess; raise DebugAbort)
                   | [",bt"] => (printBacktrace (sess, framesSnap, !selIdx, tailSnap); loop ())
                   | [",backtrace"] => (printBacktrace (sess, framesSnap, !selIdx, tailSnap); loop ())
                   | [",locals"] => (printLocals (sess, framesSnap, !selIdx); loop ())
                   | ",up" :: rest => (selectFrame (!selIdx + parseDelta (rest, 1)); loop ())
                   | ",down" :: rest => (selectFrame (!selIdx - parseDelta (rest, 1)); loop ())
                   | [",frame", nStr] =>
                       (case Int.fromString nStr of
                          SOME n => selectFrame n
                        | NONE => ReplFront.err "usage: ,frame N\n";
                        loop ())
                   | ",frame" :: _ => (selectFrame (!selIdx); loop ())
                   | ",trace" :: [] => (showTraced sess; loop ())
                   | ",trace" :: ps => (addTrace (sess, ps); showTraced sess; loop ())
                   | ",untrace" :: ps => (removeTrace (sess, ps); showTraced sess; loop ())
                   | ",break" :: [] => (showBreaks sess; loop ())
                   | ",break" :: ps => (addBreak (sess, ps); showBreaks sess; loop ())
                   | ",unbreak" :: ps => (removeBreak (sess, ps); showBreaks sess; loop ())
                   | [",debug"] =>
                       (ReplFront.out ("debug-on-exception: " ^ (if !(#debugOnException sess) then "on" else "off") ^ "\n");
                        loop ())
                   | [",debug", "on"] => (#debugOnException sess := true; ReplFront.out "debug-on-exception: on\n"; loop ())
                   | [",debug", "off"] => (#debugOnException sess := false; ReplFront.out "debug-on-exception: off\n"; loop ())
                   | [",h"] => (ReplFront.out debugHelpText; loop ())
                   | [",help"] => (ReplFront.out debugHelpText; loop ())
                   | cmd :: _ =>
                       (ReplFront.err ("unknown debug command: " ^ cmd ^ " (try ,help)\n");
                        loop ())
                   | [] => loop ())
                else
                  (evalInSelectedFrame trimmed;
                   loop ())
              end
        end

      val () =
        (loop ()
         handle e =>
           (#breakLevel sess := oldLevel;
            if case e of DebugAbort => true | _ => false then ()
            else stepMode := savedStep;
            syncHooks sess;
            raise e))
    in
      #breakLevel sess := oldLevel;
      syncHooks sess
    end

  fun makeFrameHook (sess : ReplSession.session) : I.frame_info -> (I.value -> unit) option =
    fn {name, span, isTail, args, paramStamps, env} =>
      if !suspended then NONE
      else
        let
          val traced = containsName (!(#tracedProcs sess), name)
          val brk = containsName (!(#breakProcs sess), name)
          val prevFrames = !activeFrames
          val isRootTail = isTail andalso null prevFrames
          val needReturn = isRootTail orelse not isTail

          val frDepth =
            if isTail andalso not (null prevFrames) then #depth (hd prevFrames)
            else
              case prevFrames of
                [] => 0
              | f :: _ => #depth f + 1

          val fid = !nextFrameId
          val () = nextFrameId := fid + 1
          val fr : active_frame = {
            id = fid,
            name = name,
            callSpan = span,
            curSpan = ref span,
            args = args,
            paramStamps = paramStamps,
            env = env,
            curEnv = ref env,
            depth = frDepth,
            wasTail = isTail andalso not (null prevFrames)
          }
          val () =
            if isTail andalso not (null prevFrames) then
              activeFrames := fr :: tl prevFrames
            else
              activeFrames := fr :: prevFrames

          val traceIndentDepth =
            if isTail andalso not (null prevFrames) then
              Int.max (0, !traceDepth - 1)
            else !traceDepth
          val indent = CharVector.tabulate (2 * traceIndentDepth, fn _ => #" ")

          val () =
            if traced then
              let
                val tailTag = if isTail andalso not (null prevFrames) then " [tail]" else ""
              in
                ReplFront.out
                  (ReplFront.paint "repl.ui"
                     ("[trace] " ^ indent ^ "-> " ^ formatCall (sess, name, args) ^ tailTag ^ "\n"));
                if needReturn then traceDepth := traceIndentDepth + 1 else ()
              end
            else ()

          val shouldStepStop =
            case !stepMode of
              StepNone => false
            | StepStep => true
            | StepNext d => frDepth <= d
            | StepFinish _ => false

          val () =
            if brk orelse shouldStepStop then
              let
                val reason =
                  if brk then "Breakpoint hit: " ^ formatCall (sess, name, args)
                  else "Stepped to call: " ^ formatCall (sess, name, args)
                val framesSnap = !activeFrames
                val tailSnap = I.tailTrace (#vm sess)
              in
                enterSubRepl (sess, reason, framesSnap, tailSnap)
              end
            else ()

          fun popToId ([]) = []
            | popToId (f :: rest) =
                if #id f = fid then rest else popToId rest
        in
          if not needReturn then NONE
          else
            SOME (fn retVal =>
              let
                val () = activeFrames := popToId (!activeFrames)
                val () =
                  if traced then
                    (traceDepth := traceIndentDepth;
                     ReplFront.out
                       (ReplFront.paint "repl.ui"
                          ("[trace] " ^ indent ^ "<- " ^ ReplPrint.formatValue (sess, retVal) ^ "\n")))
                  else ()
                val finishStop =
                  case !stepMode of
                    StepFinish d => frDepth <= d
                  | _ => false
              in
                if not (!suspended) andalso finishStop then
                  let
                    val reason =
                      "Finished " ^ formatCall (sess, name, args) ^ " => "
                      ^ ReplPrint.formatValue (sess, retVal)
                    val framesSnap = !activeFrames
                    val tailSnap = I.tailTrace (#vm sess)
                  in
                    enterSubRepl (sess, reason, framesSnap, tailSnap)
                  end
                else ()
              end)
        end

  fun expSpan (exp : C.core_exp) : C.span option =
    case exp of
      C.App (_, _, sp) => SOME sp
    | C.PrimOp (_, _, sp) => SOME sp
    | C.CallCC (_, sp) => SOME sp
    | C.CallWithValues (_, _, sp) => SOME sp
    | C.DynamicWind (_, _, _, sp) => SOME sp
    | C.WithExnHandler (_, _, sp) => SOME sp
    | C.Raise (_, sp) => SOME sp
    | C.RaiseContinuable (_, sp) => SOME sp
    | C.Lam {span, ...} => SOME span
    | _ => NONE

  fun isStepPauseExp (exp : C.core_exp, mode : step_mode) : bool =
    case exp of
      C.If _ => true
    | C.SetVar _ => true
    | C.SetGlobal _ => true
    | C.CallCC _ => true
    | C.CallWithValues _ => true
    | C.DynamicWind _ => true
    | C.WithExnHandler _ => true
    | C.Raise _ => true
    | C.RaiseContinuable _ => true
    | C.PrimOp _ =>
        (case mode of
           StepStep => true
         | StepNext _ => true
         | _ => false)
    | _ => false

  fun makeStepEnvHook (sess : ReplSession.session) : C.core_exp * I.debug_env -> unit =
    fn (exp, env) =>
      if !suspended then ()
      else
        let
          val () =
            case !activeFrames of
              f :: _ =>
                (#curEnv f := env;
                 case expSpan exp of
                   SOME sp => #curSpan f := sp
                 | NONE => ())
            | [] => ()
          val mode = !stepMode
          val curDepth =
            case !activeFrames of
              f :: _ => #depth f
            | [] => 0
          val shouldStop =
            if not (isStepPauseExp (exp, mode)) then false
            else
              case mode of
                StepNone => false
              | StepStep => true
              | StepNext d => curDepth <= d
              | StepFinish _ => false
        in
          if shouldStop then
            let
              val spStr =
                case expSpan exp of
                  SOME sp =>
                    let val s = formatSpanOpt sp in
                      if s = "" then "" else " at " ^ s
                    end
                | NONE => ""
              val framesSnap = !activeFrames
              val tailSnap = I.tailTrace (#vm sess)
            in
              enterSubRepl (sess, "Stepped" ^ spStr, framesSnap, tailSnap)
            end
          else ()
        end

  fun makeRaiseHook (sess : ReplSession.session) : I.value * C.span -> unit =
    fn (exVal, sp) =>
      if !suspended orelse not (!(#debugOnException sess)) then ()
      else if I.hasExnHandlers (#vm sess) then ()
      else
        let
          val spTxt = formatSpanOpt sp
          val spPart = if spTxt = "" then "" else " at " ^ spTxt
          val exTxt = ReplPrint.formatValue (sess, exVal)
          val framesSnap = !activeFrames
          val tailSnap = I.tailTrace (#vm sess)
        in
          enterSubRepl (sess, "Uncaught exception" ^ spPart ^ ": " ^ exTxt, framesSnap, tailSnap)
        end

  fun syncHooksImpl (sess : ReplSession.session) : unit =
    let
      val vm = #vm sess
      val needFrame =
        not (!suspended)
        andalso (not (null (!(#tracedProcs sess)))
                 orelse not (null (!(#breakProcs sess)))
                 orelse !stepMode <> StepNone)
      val needStep =
        not (!suspended) andalso !stepMode <> StepNone
      val needRaise =
        not (!suspended) andalso !(#debugOnException sess)
    in
      #debugActive sess := needFrame;
      I.setFrameHook (vm, if needFrame then SOME (makeFrameHook sess) else NONE);
      I.setStepEnvHook (vm, if needStep then SOME (makeStepEnvHook sess) else NONE);
      I.setDebugHooks (vm, {
        onCall = NONE,
        onReturn = NONE,
        onTailCall = NONE,
        onRaise = if needRaise then SOME (makeRaiseHook sess) else NONE,
        onStep = NONE
      })
    end

  val () = syncHookRef := syncHooksImpl

  fun runInterruptMenu (sess : ReplSession.session, {canContinue : bool}) : interrupt_action =
    let
      fun prompt () =
        (ReplFront.freshLine ();
         ReplFront.out
           (ReplFront.paint "repl.interrupt"
              (if canContinue then
                 "\nInterrupted! [c]ontinue, [d]ebug sub-REPL, [b]acktrace, [a]bort, [q]uit: "
               else
                 "\nInterrupted! [d]ebug sub-REPL, [b]acktrace, [a]bort, [q]uit: "));
         case (let val was = Runtime.maskInterrupt false in
                 (ReplFront.readKey {prompt = "", promptRole = "repl.interrupt"}
                  before ignore (Runtime.maskInterrupt was))
                 handle e => (ignore (Runtime.maskInterrupt was); raise e)
               end) of
           LineEdit.KeyEnd => (ReplFront.out "\n"; IntAbort)
         | LineEdit.KeyInterrupted => (ReplFront.out "\n"; IntAbort)
         | LineEdit.KeyEvent ev =>
             (case ev of
                Key.Char (cp, mods) =>
                  if #ctrl mods then
                    if cp = Char.ord #"c" orelse cp = Char.ord #"d" then
                      (ReplFront.out "abort\n"; IntAbort)
                    else prompt ()
                  else if cp = Char.ord #"c" orelse cp = Char.ord #"C" then
                    if canContinue then (ReplFront.out "continue\n"; IntContinue)
                    else (ReplFront.out "cannot continue from outer handler; choose [d], [b], [a], or [q]\n"; prompt ())
                  else if cp = Char.ord #"d" orelse cp = Char.ord #"D" then
                    let
                      val () = ReplFront.out "debug\n"
                      val framesSnap = !activeFrames
                      val tailSnap = I.tailTrace (#vm sess)
                      val aborted =
                        (enterSubRepl (sess, "Break into debugger via Ctrl-C", framesSnap, tailSnap); false)
                        handle DebugAbort => true
                    in
                      if aborted then IntAbort
                      else if canContinue then IntContinue
                      else IntAbort
                    end
                  else if cp = Char.ord #"b" orelse cp = Char.ord #"B" then
                    (ReplFront.out "backtrace\n";
                     printBacktrace (sess, !activeFrames, 0, I.tailTrace (#vm sess));
                     prompt ())
                  else if cp = Char.ord #"a" orelse cp = Char.ord #"A" then
                    (ReplFront.out "abort\n"; IntAbort)
                  else if cp = Char.ord #"q" orelse cp = Char.ord #"Q" then
                    (ReplFront.out "quit\n"; IntQuit)
                  else if cp = Char.ord #"h" orelse cp = Char.ord #"?" then
                    (ReplFront.out "\nActions: [c]ontinue  [d]ebug sub-REPL  [b]acktrace  [a]bort  [q]uit\n";
                     prompt ())
                  else
                    prompt ()
              | _ => prompt ()))
    in
      prompt ()
    end

  fun prepareEval (sess : ReplSession.session) : unit = (
    activeFrames := [];
    traceDepth := 0;
    suspended := false;
    syncHooks sess
  )

  fun finishEval (sess : ReplSession.session) : unit = (
    stepMode := StepNone;
    activeFrames := [];
    traceDepth := 0;
    suspended := false;
    syncHooks sess
  )
end
