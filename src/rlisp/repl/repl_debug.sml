(* Restart-driven Common Lisp condition debugger for the rlisp REPL
   (docs/plans/language/lisp.md, D15 and M30).

   Provides nested `[N] Debug> ` break loops on unhandled conditions,
   `(break)`, and `Ctrl-C` interrupts; prints condition type, `:report`
   text, and numbered active restarts (`0: [ABORT]`, `1: [CONTINUE]`, ...);
   supports restart selection (`0`..`N`, `,r N`, `,continue`, `,abort`),
   stack frame inspection (`,bt`, `,up`, `,down`, `,frame N`, `,locals`,
   `,source`), `,eval FORM` inside the selected frame's lexical/dynamic
   environment, indented call/return `trace`/`untrace`, interactive `step`
   (`s`/`n`/`c`/`q`), and `Ctrl-C` break menus. *)
structure ReplDebug =
struct
  structure P = ClPackage
  structure R = ClReader
  structure C = ClCore
  structure CT = ClCoreText
  structure I = ClInterp

  exception DebugAbort

  datatype interrupt_action =
      IntContinue
    | IntAbort
    | IntQuit

  datatype restart_entry =
      LispRestart of {name : string, report : string, obj : I.value}
    | SmlRestart of {name : string, report : string, frame : I.restart_frame}
    | ContinueRestart of {report : string}
    | AbortRestart of {report : string}

  datatype step_mode =
      StepModeInto
    | StepModeOver of int
    | StepModeContinue

  val suspended : bool ref = ref false

  fun clSym (name : string) : C.sym_ref =
    {pkg = SOME "COMMON-LISP", name = name}

  fun trim (s : string) : string =
    let
      val sub = Substring.dropr Char.isSpace (Substring.dropl Char.isSpace (Substring.full s))
    in
      Substring.string sub
    end

  fun splitWords (s : string) : string list =
    String.tokens Char.isSpace s

  fun formatSpanOpt (sp : C.span) : string =
    if #file sp = "" andalso #line sp = 0 andalso #col sp = 0 then ""
    else C.formatSpan sp

  fun formatCall (sess : ReplSession.session, fr : I.frame_info) : string =
    let
      val argStrs = List.map (fn a => ReplPrint.formatValue (sess, a)) (#args fr)
    in
      if null argStrs then "(" ^ #name fr ^ ")"
      else "(" ^ #name fr ^ " " ^ String.concatWith " " argStrs ^ ")"
    end

  fun formatFrameLine (sess : ReplSession.session, idx : int, isSel : bool, fr : I.frame_info) : string =
    let
      val marker = if isSel then "*" else " "
      val callTxt = formatCall (sess, fr)
      val spTxt = formatSpanOpt (#span fr)
      val spPart = if spTxt = "" then "" else " at " ^ spTxt
    in
      marker ^ "[" ^ Int.toString idx ^ "] " ^ callTxt ^ spPart
    end

  fun printBacktrace (sess : ReplSession.session, frames : I.frame_info list, selIdx : int) : unit =
    (ReplFront.out (ReplFront.paint "repl.ui" "Backtrace:\n");
     if null frames then
       ReplFront.out "  (no active call frames)\n"
     else
       let
         fun go (_, []) = ()
           | go (i, f :: rest) =
               (ReplFront.out ("  " ^ formatFrameLine (sess, i, i = selIdx, f) ^ "\n");
                go (i + 1, rest))
       in
         go (0, frames)
       end)

  fun printLocals (sess : ReplSession.session, frames : I.frame_info list, selIdx : int) : unit =
    if selIdx < 0 orelse selIdx >= List.length frames then
      ReplFront.out "  (no selected frame)\n"
    else
      let
        val fr = List.nth (frames, selIdx)
        val locs = I.frameLocals fr
      in
        if null locs then
          ReplFront.out "  (no lexical locals in frame)\n"
        else
          List.app (fn (st, v) =>
            let
              val nm =
                case ReplSession.stampName (sess, st) of
                  SOME s => s
                | NONE => "local#" ^ Int.toString st
            in
              ReplFront.out ("  " ^ nm ^ " = " ^ ReplPrint.formatValue (sess, v) ^ "\n")
            end) locs
      end

  fun printSource (frOpt : I.frame_info option) : unit =
    case frOpt of
      NONE => ReplFront.out "  (no selected frame)\n"
    | SOME fr =>
        let val sp = #span fr in
          if #file sp = "" orelse #line sp <= 0 then
            ReplFront.out "  (no source location recorded for frame)\n"
          else
            let
              val () = ReplFront.out (ReplFront.paint "repl.ui" ("Source at " ^ C.formatSpan sp ^ ":\n"))
              val readable =
                (OS.FileSys.access (#file sp, [OS.FileSys.A_READ])) handle OS.SysErr _ => false
            in
              if not readable then ()
              else
                let
                  val ins = TextIO.openIn (#file sp)
                  val content = TextIO.inputAll ins before TextIO.closeIn ins
                  val lines = String.fields (fn c => c = #"\n") content
                  val target = #line sp
                  val lo = Int.max (1, target - 2)
                  val hi = Int.min (List.length lines, target + 2)
                  fun showIdx i =
                    if i > hi then ()
                    else
                      let
                        val lineTxt = List.nth (lines, i - 1)
                        val pfx = if i = target then "  > " else "    "
                      in
                        ReplFront.out (pfx ^ Int.toString i ^ ": " ^ lineTxt ^ "\n");
                        showIdx (i + 1)
                      end
                in
                  showIdx lo
                end
                handle _ => ()
            end
        end

  (* ---- Restart discovery & display ---- *)

  fun describeLispRestart (sess : ReplSession.session, rObj : I.value) : string * string =
    let
      val vm = ReplSession.currentVm sess
      val name =
        case I.getFun (vm, C.FunSym (clSym "RESTART-NAME")) of
          SOME rnFn =>
            (case I.apply (vm, rnFn, [rObj]) of
               I.Done (I.VSym {name = s, ...} :: _) => s
             | I.Done (I.VNil :: _) => "NIL"
             | I.Done (v :: _) => ReplPrint.formatValuePrinc (sess, v)
             | _ => "RESTART")
        | NONE => "RESTART"
      val report = ReplPrint.formatValuePrinc (sess, rObj)
    in
      (name, report)
    end

  fun describeSmlRestart (sess : ReplSession.session, rf : I.restart_frame) : string * string =
    let
      val name = #name (#name rf)
      val vm = ReplSession.currentVm sess
      val report =
        case #report rf of
          NONE => name
        | SOME (I.VStr (arr, _)) => Utf8.implode (Array.foldr op:: [] arr)
        | SOME (I.VFun f) =>
            (case I.apply (vm, I.VFun f, []) of
               I.Done (I.VStr (arr, _) :: _) => Utf8.implode (Array.foldr op:: [] arr)
             | _ => name)
        | SOME v => ReplPrint.formatValuePrinc (sess, v)
    in
      (name, report)
    end

  fun collectRestarts (sess : ReplSession.session, lispRestartObjs : I.value list,
                       smlRestarts : I.restart_frame list, includeContinue : bool,
                       abortLabel : string) : restart_entry list =
    let
      val fromLisp =
        List.map (fn obj =>
          let val (nm, rep) = describeLispRestart (sess, obj) in
            LispRestart {name = nm, report = rep, obj = obj}
          end) lispRestartObjs
      val fromSml =
        List.map (fn rf =>
          let val (nm, rep) = describeSmlRestart (sess, rf) in
            SmlRestart {name = nm, report = rep, frame = rf}
          end) smlRestarts
      val contList =
        if includeContinue then [ContinueRestart {report = "Continue execution."}]
        else []
    in
      contList @ fromLisp @ fromSml @ [AbortRestart {report = abortLabel}]
    end

  fun restartName (LispRestart {name, ...}) = name
    | restartName (SmlRestart {name, ...}) = name
    | restartName (ContinueRestart _) = "CONTINUE"
    | restartName (AbortRestart _) = "ABORT"

  fun restartReport (LispRestart {report, ...}) = report
    | restartReport (SmlRestart {report, ...}) = report
    | restartReport (ContinueRestart {report}) = report
    | restartReport (AbortRestart {report}) = report

  fun printRestarts (restarts : restart_entry list) : unit =
    (ReplFront.out (ReplFront.paint "repl.ui" "Restarts:\n");
     let
       fun go (_, []) = ()
         | go (i, r :: rest) =
             (ReplFront.out ("  " ^ Int.toString i ^ ": [" ^ restartName r ^ "] "
                             ^ restartReport r ^ "\n");
              go (i + 1, rest))
     in
       go (0, restarts)
     end)

  (* ---- Debug sub-REPL ---- *)

  val debugHelpText : string =
    "Debugger commands:\n\
    \  0..N                 Invoke numbered restart 0..N\n\
    \  ,r N  (,restart N)   Invoke numbered restart N\n\
    \  ,restarts            Show numbered active restarts\n\
    \  ,c    (,continue)    Invoke CONTINUE restart or resume\n\
    \  ,a    (,abort)       Abort to enclosing REPL / debug level\n\
    \  ,bt   (,backtrace)   Show active stack frames\n\
    \  ,up [N] / ,down [N]  Move up (older) or down (newer) in stack frames\n\
    \  ,frame N             Select stack frame N\n\
    \  ,locals              Display lexical bindings in selected frame\n\
    \  ,source              Show source location of selected frame\n\
    \  ,eval FORM           Evaluate FORM in selected frame's environment\n\
    \  ,help (,h)           Show this debugger help\n\
    \  ,quit (,q)           Abort debugger\n\
    \  <form>               Evaluate Common Lisp form in selected frame\n"

  datatype debug_exit =
      ExitResume
    | ExitSelectRestart of restart_entry
    | ExitAbort

  fun runDebugLoop (sess : ReplSession.session, header : string,
                    restarts : restart_entry list,
                    framesSnap : I.frame_info list) : debug_exit =
    let
      val oldLevel = !(#breakLevel sess)
      val () = #breakLevel sess := oldLevel + 1
      val lvl = !(#breakLevel sess)
      val selIdx = ref 0

      val () =
        (ReplFront.freshLine ();
         ReplFront.out (ReplFront.paint "repl.exception" header ^ "\n");
         printRestarts restarts;
         if not (null framesSnap) then
           ReplFront.out ("  " ^ formatFrameLine (sess, 0, true, List.nth (framesSnap, 0)) ^ "\n")
         else ())

      fun selectedFrame () : I.frame_info option =
        if !selIdx >= 0 andalso !selIdx < List.length framesSnap then
          SOME (List.nth (framesSnap, !selIdx))
        else NONE

      fun selectFrame (idx : int) : unit =
        if null framesSnap then
          ReplFront.out "  (no active call frames)\n"
        else if idx < 0 orelse idx >= List.length framesSnap then
          ReplFront.err ("frame index out of range (0.."
                         ^ Int.toString (List.length framesSnap - 1) ^ ")\n")
        else
          (selIdx := idx;
           ReplFront.out ("  " ^ formatFrameLine (sess, idx, true, List.nth (framesSnap, idx)) ^ "\n"))

      fun evalInSelectedFrame (formText : string) : unit =
        let
          val savedSusp = !suspended
          val () = suspended := true
          val res =
            (SOME (ReplSession.evalInFrame (sess, selectedFrame (), formText))
             handle R.ReadError err =>
                      (ReplFront.err (ReplFront.paint "error" (R.formatError err) ^ "\n"); NONE)
                  | ClExpand.ExpandError err =>
                      (ReplFront.err (ReplFront.paint "error" (ClExpand.formatError err) ^ "\n"); NONE)
                  | DebugAbort =>
                      (ReplFront.out "; Aborted to debug level.\n"; NONE)
                  | e =>
                      if General.exnName e = "ExitReplLoop" then raise e
                      else (ReplFront.err (ReplFront.paint "error" ("error: " ^ General.exnMessage e) ^ "\n"); NONE))
          val () = suspended := savedSusp
        in
          case res of
            SOME (I.Done vs) => ReplPrint.printValues (sess, vs)
          | SOME (I.Uncaught cond) =>
              ReplFront.err
                (ReplFront.paint "repl.exception"
                   ("; condition during debug eval: "
                    ^ ReplPrint.conditionTypeName (sess, cond) ^ ": "
                    ^ ReplPrint.formatConditionReport (sess, cond) ^ "\n"))
          | SOME I.StepLimit =>
              ReplFront.err (ReplFront.paint "error" "; step limit exceeded\n")
          | NONE => ()
        end

      fun parseDelta ([], def) = def
        | parseDelta (tok :: _, def) =
            case Int.fromString tok of
              SOME n => n
            | NONE => def

      fun tryRestartIdx (idx : int) : debug_exit option =
        if idx >= 0 andalso idx < List.length restarts then
          let val r = List.nth (restarts, idx) in
            case r of
              AbortRestart _ => SOME ExitAbort
            | _ => SOME (ExitSelectRestart r)
          end
        else
          (ReplFront.err ("invalid restart index: " ^ Int.toString idx ^ "\n");
           NONE)

      fun findContinueRestart () : restart_entry option =
        List.find (fn r => restartName r = "CONTINUE") restarts

      fun readExprUnmasked cfg =
        let val was = Runtime.maskInterrupt false in
          (ReplFront.readExpr cfg before ignore (Runtime.maskInterrupt was))
          handle e => (ignore (Runtime.maskInterrupt was); raise e)
        end

      fun debugPrompt () : string =
        "[" ^ Int.toString lvl ^ "] Debug> "

      fun localNamesForSelected () : string list =
        case selectedFrame () of
          NONE => []
        | SOME fr =>
            List.mapPartial (fn (st, _) => ReplSession.stampName (sess, st)) (I.frameLocals fr)

      fun loop () : debug_exit =
        let
          val rCfg = ReplSession.readerConfig sess
          val res =
            readExprUnmasked {
              prompt = debugPrompt (),
              continuation = "... ",
              isComplete = fn t => ReplScan.isComplete (rCfg, t),
              complete = ReplComplete.completeWithLocals (sess, localNamesForSelected ()),
              hint = ReplComplete.hint sess,
              highlight = ReplHighlight.highlight sess
            }
        in
          case res of
            LineEdit.End => (ReplFront.out "\n"; ExitAbort)
          | LineEdit.Interrupted => (ReplFront.out "\n"; loop ())
          | LineEdit.Line raw =>
              let val trimmed = trim raw in
                if trimmed = "" then loop ()
                else if CharVector.all Char.isDigit trimmed then
                  (case Int.fromString trimmed of
                     SOME idx =>
                       (case tryRestartIdx idx of
                          SOME ex => ex
                        | NONE => loop ())
                   | NONE => loop ())
                else if ReplScan.isCommand trimmed then
                  (case splitWords trimmed of
                     [",a"] => ExitAbort
                   | [",abort"] => ExitAbort
                   | [",q"] => ExitAbort
                   | [",quit"] => ExitAbort
                   | [",exit"] => ExitAbort
                   | [",c"] =>
                       (case findContinueRestart () of
                          SOME r => ExitSelectRestart r
                        | NONE => (ReplFront.err "No CONTINUE restart active\n"; loop ()))
                   | [",continue"] =>
                       (case findContinueRestart () of
                          SOME r => ExitSelectRestart r
                        | NONE => (ReplFront.err "No CONTINUE restart active\n"; loop ()))
                   | [",restarts"] => (printRestarts restarts; loop ())
                   | [",r", nStr] =>
                       (case Int.fromString nStr of
                          SOME idx =>
                            (case tryRestartIdx idx of
                               SOME ex => ex
                             | NONE => loop ())
                        | NONE => (ReplFront.err "usage: ,r N\n"; loop ()))
                   | [",restart", nStr] =>
                       (case Int.fromString nStr of
                          SOME idx =>
                            (case tryRestartIdx idx of
                               SOME ex => ex
                             | NONE => loop ())
                        | NONE => (ReplFront.err "usage: ,restart N\n"; loop ()))
                   | [",bt"] => (printBacktrace (sess, framesSnap, !selIdx); loop ())
                   | [",backtrace"] => (printBacktrace (sess, framesSnap, !selIdx); loop ())
                   | [",locals"] => (printLocals (sess, framesSnap, !selIdx); loop ())
                   | [",source"] => (printSource (selectedFrame ()); loop ())
                   | ",up" :: rest => (selectFrame (!selIdx + parseDelta (rest, 1)); loop ())
                   | ",down" :: rest => (selectFrame (!selIdx - parseDelta (rest, 1)); loop ())
                   | [",frame", nStr] =>
                       (case Int.fromString nStr of
                          SOME n => selectFrame n
                        | NONE => ReplFront.err "usage: ,frame N\n";
                        loop ())
                   | ",frame" :: _ => (selectFrame (!selIdx); loop ())
                   | [",h"] => (ReplFront.out debugHelpText; loop ())
                   | [",help"] => (ReplFront.out debugHelpText; loop ())
                   | cmd :: _ =>
                       let val lc = String.map Char.toLower cmd in
                         if lc = ",eval" then
                           let
                             val arg =
                               case ReplScan.splitCommand trimmed of
                                 SOME (_, rest) => rest
                               | NONE => ""
                           in
                             if trim arg = "" then ReplFront.err "usage: ,eval FORM\n"
                             else evalInSelectedFrame arg;
                             loop ()
                           end
                         else if String.size lc >= 2 andalso CharVector.all Char.isDigit (String.extract (lc, 1, NONE)) then
                           (case Int.fromString (String.extract (lc, 1, NONE)) of
                              SOME idx =>
                                (case tryRestartIdx idx of
                                   SOME ex => ex
                                 | NONE => loop ())
                            | NONE => loop ())
                         else
                           (ReplFront.err ("unknown debug command: " ^ cmd ^ " (try ,help)\n");
                            loop ())
                       end
                   | [] => loop ())
                else
                  (evalInSelectedFrame trimmed;
                   loop ())
              end
        end

      val exitVal =
        (loop () before #breakLevel sess := oldLevel)
        handle e => (#breakLevel sess := oldLevel; raise e)
    in
      exitVal
    end

  fun invokeSmlRestart (sess : ReplSession.session, rf : I.restart_frame) : I.value list option =
    let
      val vm = ReplSession.currentVm sess
      val args =
        case #interactive rf of
          NONE => []
        | SOME intFn =>
            (case I.apply (vm, intFn, []) of
               I.Done (argListVal :: _) => ReplSession.interpListToSml argListVal
             | _ => [])
    in
      case I.applyUnwinding (vm, #function rf, args) of
        I.Done vs => SOME vs
      | _ => NONE
    end

  fun enterLispDebugger (sess : ReplSession.session, condVal : I.value,
                         lispRestarts : I.value list) : I.value option =
    let
      val vm = ReplSession.currentVm sess
      val frames = I.backtrace vm
      val condTy = ReplPrint.conditionTypeName (sess, condVal)
      val report = ReplPrint.formatConditionReport (sess, condVal)
      val header = "Debugger entered on " ^ condTy ^ ":\n  " ^ report
      val abortLbl =
        if !(#breakLevel sess) = 0 then "Return to top-level REPL."
        else "Return to debug level " ^ Int.toString (!(#breakLevel sess)) ^ "."
      val restarts = collectRestarts (sess, lispRestarts, [], false, abortLbl)
    in
      case runDebugLoop (sess, header, restarts, frames) of
        ExitAbort => raise DebugAbort
      | ExitResume => NONE
      | ExitSelectRestart (LispRestart {obj, ...}) => SOME obj
      | ExitSelectRestart (SmlRestart {frame, ...}) =>
          (ignore (invokeSmlRestart (sess, frame)); NONE)
      | ExitSelectRestart (ContinueRestart _) => NONE
      | ExitSelectRestart (AbortRestart _) => raise DebugAbort
    end

  fun enterVmDebugger (sess : ReplSession.session, condVal : I.value,
                       smlRestarts : I.restart_frame list) : I.value list option =
    let
      val vm = ReplSession.currentVm sess
      val frames = I.backtrace vm
      val condTy = ReplPrint.conditionTypeName (sess, condVal)
      val report = ReplPrint.formatConditionReport (sess, condVal)
      val header = "Debugger entered on " ^ condTy ^ ":\n  " ^ report
      val abortLbl =
        if !(#breakLevel sess) = 0 then "Return to top-level REPL."
        else "Return to debug level " ^ Int.toString (!(#breakLevel sess)) ^ "."
      val restarts = collectRestarts (sess, [], smlRestarts, false, abortLbl)
    in
      case runDebugLoop (sess, header, restarts, frames) of
        ExitAbort => raise DebugAbort
      | ExitResume => NONE
      | ExitSelectRestart (SmlRestart {frame, ...}) => invokeSmlRestart (sess, frame)
      | ExitSelectRestart (LispRestart {obj, ...}) =>
          (case I.getFun (vm, C.FunSym (clSym "INVOKE-RESTART-INTERACTIVELY")) of
             SOME invFn =>
               (case I.applyUnwinding (vm, invFn, [obj]) of
                  I.Done vs => SOME vs
                | _ => NONE)
           | NONE => NONE)
      | ExitSelectRestart (ContinueRestart _) => SOME [I.VNil]
      | ExitSelectRestart (AbortRestart _) => raise DebugAbort
    end

  fun enterPostMortemDebugger (sess : ReplSession.session, condVal : I.value) : unit =
    let
      val vm = ReplSession.currentVm sess
      val frames = I.backtrace vm
      val condTy = ReplPrint.conditionTypeName (sess, condVal)
      val report = ReplPrint.formatConditionReport (sess, condVal)
      val header = "Debugger entered on " ^ condTy ^ ":\n  " ^ report
      val restarts = collectRestarts (sess, [], [], false, "Return to top-level REPL.")
    in
      case runDebugLoop (sess, header, restarts, frames) of
        ExitAbort => ()
      | _ => ()
    end

  fun enterBreak (sess : ReplSession.session, msg : string) : unit =
    let
      val vm = ReplSession.currentVm sess
      val frames = I.backtrace vm
      val header = "Break: " ^ msg
      val restarts = collectRestarts (sess, [], [], true, "Abort to top-level REPL.")
    in
      case runDebugLoop (sess, header, restarts, frames) of
        ExitAbort => raise DebugAbort
      | ExitSelectRestart (AbortRestart _) => raise DebugAbort
      | _ => ()
    end

  (* ---- Trace / Untrace ---- *)

  fun parseFunDesignator (sess : ReplSession.session, raw : string) : C.fun_name option =
    let
      val forms = R.readAll (ReplSession.readerConfig sess, "<trace>", raw)
      val reg = ReplSession.pkgRegistry sess
      fun symRef s =
        if ClSym.isNil s then clSym "NIL"
        else if ClSym.isT s then clSym "T"
        else
          case ClSym.homePkgId s of
            NONE => {pkg = NONE, name = ClSym.name s}
          | SOME pid =>
              let
                val pkgOpt =
                  if pid = ClSym.clPkgId then SOME "COMMON-LISP"
                  else if pid = ClSym.clUserPkgId then SOME "COMMON-LISP-USER"
                  else if pid = ClSym.keywordPkgId then SOME "KEYWORD"
                  else
                    case List.find (fn p => P.packageId p = pid) (P.listAllPackages reg) of
                      SOME p => P.packageName p
                    | NONE => NONE
              in
                {pkg = pkgOpt, name = ClSym.name s}
              end
    in
      case forms of
        [sp] =>
          (case R.nodeOf sp of
             R.SAtom (R.ASym s) => SOME (C.FunSym (symRef s))
           | R.SCons (a, d) =>
               (case (R.nodeOf a, R.nodeOf d) of
                  (R.SAtom (R.ASym s1), R.SCons (b, tail)) =>
                    let
                      val tailNil =
                        case R.nodeOf tail of
                          R.SAtom R.ANil => true
                        | _ => false
                    in
                      if ClSym.name s1 = "SETF" andalso tailNil then
                        (case R.nodeOf b of
                           R.SAtom (R.ASym s2) => SOME (C.FunSetf (symRef s2))
                         | _ => NONE)
                      else NONE
                    end
                | _ => NONE)
           | _ => NONE)
      | _ => NONE
    end
    handle R.ReadError _ => NONE

  fun showTraced (sess : ReplSession.session) : unit =
    let val xs = I.tracedFuns (ReplSession.currentVm sess) in
      if null xs then ReplFront.out "No functions currently traced.\n"
      else ReplFront.out ("Traced functions: " ^ String.concatWith " " (List.map C.funNameToString xs) ^ "\n")
    end

  fun addTrace (sess : ReplSession.session, args : string list) : unit =
    let val vm = ReplSession.currentVm sess in
      List.app (fn tok =>
        case parseFunDesignator (sess, tok) of
          SOME fnm => I.traceFun (vm, fnm)
        | NONE => ReplFront.err ("trace: invalid function name: " ^ tok ^ "\n")) args
    end

  fun removeTrace (sess : ReplSession.session, args : string list) : unit =
    let val vm = ReplSession.currentVm sess in
      if null args then
        List.app (fn fnm => I.untraceFun (vm, fnm)) (I.tracedFuns vm)
      else
        List.app (fn tok =>
          case parseFunDesignator (sess, tok) of
            SOME fnm => I.untraceFun (vm, fnm)
          | NONE => ReplFront.err ("untrace: invalid function name: " ^ tok ^ "\n")) args
    end

  (* ---- Interactive Stepper ---- *)

  fun isStepPauseExp (exp : C.cl_exp) : bool =
    case exp of
      C.App _ => true
    | C.MVCall _ => true
    | C.If _ => true
    | C.LexSet _ => true
    | C.SpecSet _ => true
    | C.SpecBind _ => true
    | C.ReturnFrom _ => true
    | C.Go _ => true
    | C.Throw _ => true
    | C.Catch _ => true
    | C.UnwindProtect _ => true
    | C.PrimOp _ => true
    | _ => false

  fun summarizeExp (exp : C.cl_exp) : string =
    let
      val raw = CT.expToString exp
      val flat = String.translate (fn #"\n" => " " | c => String.str c) raw
    in
      if String.size flat > 90 then String.substring (flat, 0, 87) ^ "..."
      else flat
    end

  fun runStep (sess : ReplSession.session, formText : string) : I.outcome =
    let
      val vm = ReplSession.currentVm sess
      val modeRef : step_mode ref = ref StepModeInto

      fun readStepKey () : LineEdit.key_result =
        let val was = Runtime.maskInterrupt false in
          (ReplFront.readKey {
             prompt = "[step] (s/n/c/q/bt/locals/?): ",
             promptRole = "repl.prompt"
           } before ignore (Runtime.maskInterrupt was))
          handle e => (ignore (Runtime.maskInterrupt was); raise e)
        end

      val savedSusp = !suspended
      fun abortStep () =
        (modeRef := StepModeContinue;
         suspended := true;
         I.StepAbort)

      fun stepCb (exp : C.cl_exp, _ : I.debug_env) : I.step_action =
        if !suspended then I.StepContinue
        else
          let
            val frames = I.backtrace vm
            val depth = List.length frames
            val curMode = !modeRef
            val depthOk =
              case curMode of
                StepModeInto => true
              | StepModeOver d => depth <= d
              | StepModeContinue => false
          in
            if not depthOk then
              (case curMode of StepModeOver _ => I.StepOver | _ => I.StepContinue)
            else if not (isStepPauseExp exp) then
              (case curMode of StepModeOver _ => I.StepOver | _ => I.StepInto)
            else
              let
                val () = ReplFront.out (ReplFront.paint "repl.ui" ("STEP> " ^ summarizeExp exp ^ "\n"))
                fun prompt () =
                  case readStepKey () of
                    LineEdit.KeyEnd => (ReplFront.out "\n"; abortStep ())
                  | LineEdit.KeyInterrupted => (ReplFront.out "\n"; abortStep ())
                  | LineEdit.KeyEvent ev =>
                      (case ev of
                         Key.Named (Key.Enter, _) => (ReplFront.out "\n"; modeRef := StepModeInto; I.StepInto)
                       | Key.Char (cp, _) =>
                           if cp = Char.ord #"s" orelse cp = Char.ord #"S" then
                             (ReplFront.out "step\n"; modeRef := StepModeInto; I.StepInto)
                           else if cp = Char.ord #"n" orelse cp = Char.ord #"N" then
                             (ReplFront.out "next\n"; modeRef := StepModeOver depth; I.StepOver)
                           else if cp = Char.ord #"c" orelse cp = Char.ord #"C" then
                             (ReplFront.out "continue\n"; modeRef := StepModeContinue; I.StepContinue)
                           else if cp = Char.ord #"q" orelse cp = Char.ord #"Q"
                                   orelse cp = Char.ord #"a" orelse cp = Char.ord #"A" then
                             (ReplFront.out "abort\n"; abortStep ())
                           else if cp = Char.ord #"b" orelse cp = Char.ord #"B" then
                             (ReplFront.out "\n"; printBacktrace (sess, frames, 0); prompt ())
                           else if cp = Char.ord #"l" orelse cp = Char.ord #"L" then
                             (ReplFront.out "\n"; printLocals (sess, frames, 0); prompt ())
                           else
                             (ReplFront.out "\nStep keys: s=step-into, n=step-over, c=continue, q=abort, b=backtrace, l=locals\n";
                              prompt ())
                       | _ => prompt ())
              in
                prompt ()
              end
          end

      val () = I.setStepHook (vm, SOME stepCb)
      val out =
        (ReplSession.evalText (sess, "<step>", formText)
         before (I.setStepHook (vm, NONE); suspended := savedSusp))
        handle e => (I.setStepHook (vm, NONE); suspended := savedSusp; raise e)
    in
      out
    end

  (* ---- Ctrl-C Interrupt Break Menu ---- *)

  fun runInterruptMenu (sess : ReplSession.session, {canContinue : bool}) : interrupt_action =
    let
      val vm = ReplSession.currentVm sess
      fun prompt () =
        (ReplFront.freshLine ();
         ReplFront.out (ReplFront.paint "repl.interrupt" "\nInterrupted!\n");
         ReplFront.out (ReplFront.paint "repl.ui" "Restarts:\n");
         if canContinue then
           (ReplFront.out "  0: [CONTINUE] Resume interrupted evaluation.\n";
            ReplFront.out "  1: [ABORT]    Abort to top-level REPL.\n")
         else
           ReplFront.out "  0: [ABORT]    Abort to top-level REPL.\n";
         ReplFront.out (ReplFront.paint "repl.interrupt"
           (if canContinue then
              "Choose restart or action ([0/c]ontinue, [d]ebugger, [b]acktrace, [1/a]bort, [q]uit): "
            else
              "Choose action ([d]ebugger, [b]acktrace, [0/a]bort, [q]uit): "));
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
                  else if cp = Char.ord #"0" then
                    if canContinue then (ReplFront.out "continue\n"; IntContinue)
                    else (ReplFront.out "abort\n"; IntAbort)
                  else if cp = Char.ord #"1" andalso canContinue then
                    (ReplFront.out "abort\n"; IntAbort)
                  else if cp = Char.ord #"c" orelse cp = Char.ord #"C" then
                    if canContinue then (ReplFront.out "continue\n"; IntContinue)
                    else (ReplFront.out "cannot continue here; choose [d], [b], [a], or [q]\n"; prompt ())
                  else if cp = Char.ord #"d" orelse cp = Char.ord #"D" then
                    let
                      val () = ReplFront.out "debug\n"
                      val framesSnap = I.backtrace vm
                      val restarts = collectRestarts (sess, [], [], canContinue, "Abort to top-level REPL.")
                    in
                      case runDebugLoop (sess, "Break via Ctrl-C", restarts, framesSnap) of
                        ExitAbort => IntAbort
                      | ExitResume => if canContinue then IntContinue else IntAbort
                      | ExitSelectRestart (ContinueRestart _) =>
                          if canContinue then IntContinue else IntAbort
                      | ExitSelectRestart (AbortRestart _) => IntAbort
                      | ExitSelectRestart _ => IntAbort
                    end
                  else if cp = Char.ord #"b" orelse cp = Char.ord #"B" then
                    (ReplFront.out "backtrace\n";
                     printBacktrace (sess, I.backtrace vm, 0);
                     prompt ())
                  else if cp = Char.ord #"a" orelse cp = Char.ord #"A" then
                    (ReplFront.out "abort\n"; IntAbort)
                  else if cp = Char.ord #"q" orelse cp = Char.ord #"Q" then
                    (ReplFront.out "quit\n"; IntQuit)
                  else
                    (ReplFront.out "\nActions: [c]ontinue  [d]ebugger  [b]acktrace  [a]bort  [q]uit\n";
                     prompt ())
              | _ => prompt ()))
    in
      prompt ()
    end

  (* ---- Hook installation ---- *)

  fun installHooks (sess : ReplSession.session) : unit =
    let val vm = ReplSession.currentVm sess in
      I.setTraceOutputHook (vm, SOME (fn line =>
        ReplFront.out (ReplFront.paint "repl.ui" line ^ "\n")));
      #debuggerCb sess := (fn (condVal, restarts) =>
        if !suspended orelse not (!(#debugOnCondition sess)) then NONE
        else enterLispDebugger (sess, condVal, restarts));
      #breakCb sess := (fn msg =>
        if !suspended then ()
        else enterBreak (sess, msg));
      I.setDebuggerHook (vm, SOME (fn (_, condVal, smlRestarts) =>
        if !suspended orelse not (!(#debugOnCondition sess)) then NONE
        else enterVmDebugger (sess, condVal, smlRestarts)));
      case I.getFun (vm, C.FunSym (clSym "INVOKE-DEBUGGER")) of
        SOME _ =>
          (ignore (ReplSession.evalText (sess, "<repl-debug-hook>",
             "(cl:setq cl::*%invoke-debugger-hook* "
             ^ "(cl:lambda (cl::cond cl::restarts) "
             ^ "(cl:let ((cl::r (cl::%repl-debugger cl::cond cl::restarts))) "
             ^ "(cl:when cl::r (cl:invoke-restart-interactively cl::r)))))"))
           handle _ => ())
      | NONE => ()
    end
end
