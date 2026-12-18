(* Static invariant validator for Common Lisp macroexpansion, lambda lists,
   `EVAL-WHEN` modes, and expanded `ClCore` programs.

   Implements: CL_EXPAND_LINT *)
structure ClExpandLint :> CL_EXPAND_LINT =
struct
  structure C = ClCore
  structure CL = ClCoreLint
  structure LL = ClLambdaList
  structure Ex = ClExpand

  exception LintError of string

  type lint_options = {
    phase : CL.phase,
    checkSpecials : bool
  }

  val defaultOptions : lint_options = {
    phase = CL.PostLower,
    checkSpecials = true
  }

  fun fail (msg : string) : 'a =
    raise LintError msg

  fun isConstSymRef ({pkg, name} : C.sym_ref) : bool =
    pkg = SOME "KEYWORD" orelse
    (pkg = SOME "COMMON-LISP" andalso (name = "NIL" orelse name = "T"))

  fun checkSymRef (what : string, sr as {pkg, name} : C.sym_ref) : unit =
    if name = "" then
      fail (what ^ " has empty symbol name")
    else
      case pkg of
        SOME "" => fail (what ^ " has empty package name for symbol " ^ name)
      | _ => ()

  fun checkFunName (what : string, fnNm : C.fun_name) : unit =
    case fnNm of
      C.FunSym sr => checkSymRef (what, sr)
    | C.FunSetf sr => (
        checkSymRef (what, sr);
        if isConstSymRef sr then
          fail (what ^ " cannot name SETF on constant symbol " ^ C.symRefToString sr)
        else ()
      )

  fun checkExpInvariants (opts : lint_options, exp : C.cl_exp) : unit =
    let
      val seenBlockIds : IntSet.set ref = ref IntSet.empty
      val seenTagbodyIds : IntSet.set ref = ref IntSet.empty
      val seenLtvIds : IntSet.set ref = ref IntSet.empty

      fun checkLam ({id, name, spec, body, ...} : C.cl_lam) : unit = (
        if id < 0 then fail ("negative lambda id " ^ Int.toString id) else ();
        (case name of SOME nm => checkFunName ("Lam name", nm) | NONE => ());
        List.app (fn {init, ...} => walk init) (#opt spec);
        List.app (fn {key, init, ...} => (checkSymRef ("key param", key); walk init)) (#key spec);
        List.app (fn {init, ...} => walk init) (#aux spec);
        walk body
      )

      and walk (e : C.cl_exp) : unit =
        case e of
          C.Lit _ => ()
        | C.LexRef _ => ()
        | C.LexSet (_, rhs) => walk rhs
        | C.SpecRef sr =>
            if #checkSpecials opts then checkSymRef ("SpecRef", sr) else ()
        | C.SpecSet (sr, rhs) => (
            if #checkSpecials opts then (
              checkSymRef ("SpecSet", sr);
              if isConstSymRef sr then
                fail ("SpecSet attempts to mutate constant symbol " ^ C.symRefToString sr)
              else ()
            ) else ();
            walk rhs
          )
        | C.SpecBind (bs, body) => (
            if #checkSpecials opts then
              List.app (fn (sr, rhs) => (
                checkSymRef ("SpecBind", sr);
                if isConstSymRef sr then
                  fail ("SpecBind attempts to bind constant symbol " ^ C.symRefToString sr)
                else ();
                walk rhs
              )) bs
            else
              List.app (fn (_, rhs) => walk rhs) bs;
            walk body
          )
        | C.Progv (s, v, body) => (walk s; walk v; walk body)
        | C.FunRef fnNm => checkFunName ("FunRef", fnNm)
        | C.Lam lam => checkLam lam
        | C.App (f, args, _) => (walk f; List.app walk args)
        | C.MVCall (f, args, _) => (walk f; List.app walk args)
        | C.MVProg1 (first, rest) => (walk first; List.app walk rest)
        | C.Values es => List.app walk es
        | C.If (c, t, f) => (walk c; walk t; walk f)
        | C.Progn es => List.app walk es
        | C.Let (bs, body) => (
            List.app (fn (_, rhs) => walk rhs) bs;
            walk body
          )
        | C.Labels (bs, body) => (
            List.app (fn (_, lam) => checkLam lam) bs;
            walk body
          )
        | C.Block {id, name, body, ...} => (
            checkSymRef ("Block name", name);
            if id < 0 then fail ("negative Block id " ^ Int.toString id)
            else if IntSet.member (!seenBlockIds, id) then
              fail ("duplicate Block id " ^ Int.toString id)
            else seenBlockIds := IntSet.add (!seenBlockIds, id);
            walk body
          )
        | C.ReturnFrom {value, ...} => walk value
        | C.Tagbody {id, entry, segments, ...} => (
            if id < 0 then fail ("negative Tagbody id " ^ Int.toString id)
            else if IntSet.member (!seenTagbodyIds, id) then
              fail ("duplicate Tagbody id " ^ Int.toString id)
            else seenTagbodyIds := IntSet.add (!seenTagbodyIds, id);
            walk entry;
            List.app (fn (_, _, b) => walk b) segments
          )
        | C.Go _ => ()
        | C.Catch (tag, body, _) => (walk tag; walk body)
        | C.Throw (tag, value, _) => (walk tag; walk value)
        | C.UnwindProtect (prot, clean, _) => (walk prot; walk clean)
        | C.LoadTimeValue {id, form, ...} => (
            if id < 0 then fail ("negative LoadTimeValue id " ^ Int.toString id)
            else if IntSet.member (!seenLtvIds, id) then
              fail ("duplicate LoadTimeValue id " ^ Int.toString id)
            else seenLtvIds := IntSet.add (!seenLtvIds, id);
            walk form
          )
        | C.PrimOp (_, args, _) => List.app walk args
    in
      walk exp
    end

  fun checkCore (opts : lint_options, prog : C.program) : unit =
    let
      val () =
        CL.checkPhase (#phase opts) prog
        handle CL.LintError msg => fail ("core lint failed: " ^ msg)
      val () =
        if #checkSpecials opts then
          List.app (fn sr => checkSymRef ("program decls", sr)) (#decls prog)
        else ()
      val () = checkExpInvariants (opts, #init prog)
    in
      ()
    end

  fun checkExpandResult (opts : lint_options, res : Ex.expand_result) : unit =
    let
      val prog = #program res
      val () = checkCore (opts, prog)
      val maxSt = C.maxStampProg prog
      val maxId = C.maxLamIdProg prog
      val () =
        if #maxStamp res < maxSt then
          fail ("expand_result maxStamp " ^ Int.toString (#maxStamp res) ^
                " < program maxStamp " ^ Int.toString maxSt)
        else ()
      val () =
        if #maxLamId res < maxId then
          fail ("expand_result maxLamId " ^ Int.toString (#maxLamId res) ^
                " < program maxLamId " ^ Int.toString maxId)
        else ()
      val seenMacIds : IntSet.set ref = ref IntSet.empty
      val () =
        List.app (fn {name, core} => (
          checkSymRef ("exported macro name", name);
          if IntSet.member (!seenMacIds, #id core) then
            fail ("duplicate exported macro lambda id " ^ Int.toString (#id core))
          else seenMacIds := IntSet.add (!seenMacIds, #id core);
          CL.checkExpPhase (#phase opts) (C.Lam core)
          handle CL.LintError msg =>
            fail ("exported macro " ^ C.symRefToString name ^ " failed core lint: " ^ msg);
          checkExpInvariants (opts, C.Lam core)
        )) (#macros res)
    in
      ()
    end

  fun checkLambdaList (expectedKind : LL.kind, parsed as LL.Parsed root : LL.parsed) : unit =
    let
      val () =
        if #kind root <> expectedKind then
          fail ("lambda-list kind mismatch: expected " ^ LL.kindName expectedKind ^
                ", got " ^ LL.kindName (#kind root))
        else ()

      val allowDestr =
        case expectedKind of
          LL.Macro => true
        | LL.Destructuring => true
        | LL.Deftype => true
        | _ => false

      fun checkBindable (s : ClSym.sym) : unit =
        if ClSym.isNil s orelse ClSym.isT s orelse ClSym.isKeyword s orelse ClSym.isConstant s then
          fail ("lambda-list binds constant symbol " ^ ClSym.name s)
        else if LL.isLambdaListKeyword s then
          fail ("lambda-list binds lambda-list keyword " ^ ClSym.name s)
        else ()

      fun checkPat (isNested : bool, pat : LL.pattern) : unit =
        case pat of
          LL.PatVar (s, _) => checkBindable s
        | LL.PatTree sub =>
            if not allowDestr then
              fail ("nested destructuring pattern forbidden in " ^ LL.kindName expectedKind ^ " lambda list")
            else
              checkNode (true, sub)

      and checkNode (isNested : bool, LL.Parsed r) : unit =
        let
          val () =
            case #whole r of
              NONE => ()
            | SOME (w, _) =>
                let
                  val ok =
                    if isNested then allowDestr
                    else
                      case expectedKind of
                        LL.Macro => true
                      | LL.Destructuring => true
                      | LL.Deftype => true
                      | LL.DefineMethodCombination => true
                      | _ => false
                in
                  if not ok then
                    fail ("&WHOLE forbidden in " ^ LL.kindName expectedKind ^ " lambda list")
                  else checkPat (true, w)
                end
          val () =
            case #env r of
              NONE => ()
            | SOME (ev, _) =>
                let
                  val ok =
                    (not isNested) andalso
                    (case expectedKind of
                       LL.Macro => true
                     | LL.Defsetf => true
                     | LL.Deftype => true
                     | _ => false)
                in
                  if not ok then
                    fail ("&ENVIRONMENT forbidden in " ^ LL.kindName expectedKind ^ " lambda list")
                  else checkBindable ev
                end
          val () =
            List.app (fn {pat, specializer, ...} => (
              checkPat (isNested, pat);
              case specializer of
                NONE => ()
              | SOME _ =>
                  if isNested orelse expectedKind <> LL.Specialized then
                    fail ("specializer forbidden in " ^ LL.kindName expectedKind ^ " lambda list")
                  else ()
            )) (#req r)
          val () =
            List.app (fn {pat, init, suppliedP, ...} => (
              checkPat (isNested, pat);
              if expectedKind = LL.GenericFunction andalso (Option.isSome init orelse Option.isSome suppliedP) then
                fail ("&OPTIONAL init-form/supplied-p forbidden in generic-function lambda list")
              else ();
              case suppliedP of SOME (s, _) => checkBindable s | NONE => ()
            )) (#opt r)
          val () =
            case #rest r of
              NONE => ()
            | SOME (pat, isBody, _) => (
                if isBody andalso not allowDestr then
                  fail ("&BODY forbidden in " ^ LL.kindName expectedKind ^ " lambda list")
                else ();
                if #dottedRest r andalso not allowDestr then
                  fail ("dotted rest tail forbidden in " ^ LL.kindName expectedKind ^ " lambda list")
                else ();
                checkPat (isNested, pat)
              )
          val () =
            if (#hasKey r orelse not (null (#key r)) orelse #allowOtherKeys r) andalso
               expectedKind = LL.DefineModifyMacro then
              fail ("&KEY/&ALLOW-OTHER-KEYS forbidden in define-modify-macro lambda list")
            else if #allowOtherKeys r andalso not (#hasKey r) then
              fail ("&ALLOW-OTHER-KEYS without &KEY")
            else ()
          val () =
            List.app (fn {pat, init, suppliedP, ...} => (
              checkPat (isNested, pat);
              if expectedKind = LL.GenericFunction andalso (Option.isSome init orelse Option.isSome suppliedP) then
                fail ("&KEY init-form/supplied-p forbidden in generic-function lambda list")
              else ();
              case suppliedP of SOME (s, _) => checkBindable s | NONE => ()
            )) (#key r)
          val () =
            if not (null (#aux r)) andalso
               (expectedKind = LL.GenericFunction orelse
                expectedKind = LL.Defsetf orelse
                expectedKind = LL.DefineModifyMacro) then
              fail ("&AUX forbidden in " ^ LL.kindName expectedKind ^ " lambda list")
            else
              List.app (fn {var, ...} => checkBindable var) (#aux r)
        in
          ()
        end

      val () = checkNode (false, parsed)
      val vars = LL.boundVars parsed
      fun checkUnique ([], _) = ()
        | checkUnique ((s, _) :: rest, seen) =
            if IntSet.member (seen, ClSym.id s) then
              fail ("duplicate lambda-list binder " ^ ClSym.name s)
            else checkUnique (rest, IntSet.add (seen, ClSym.id s))
    in
      checkUnique (vars, IntSet.empty)
    end

  fun actionName Ex.ActionCTT = "CompileTimeToo"
    | actionName Ex.ActionNCT = "NotCompileTime"
    | actionName Ex.ActionEvaluate = "Evaluate"
    | actionName Ex.ActionDiscard = "Discard"

  fun checkEvalWhen (mode : Ex.processing_mode,
                     sits : Ex.eval_when_situations,
                     action : Ex.eval_when_action) : unit =
    let val expected = Ex.evalWhenTransition (mode, sits) in
      if action = expected then ()
      else
        fail ("EVAL-WHEN action mismatch: expected " ^ actionName expected ^
              ", got " ^ actionName action)
    end
end
