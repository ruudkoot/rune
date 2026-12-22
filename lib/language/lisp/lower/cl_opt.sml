(* ClCore optimizer, escape analyzer, assignment converter, MV fuser,
   and static analyzer (cl_opt_sig.sml).

   Implements: CL_OPT *)
structure ClOpt :> CL_OPT =
struct
  structure C = ClCore

  type options = {
    assignConv : bool,
    foldConstants : bool,
    fuseMV : bool,
    specializePrims : bool,
    betaReduce : bool,
    pruneDeadCont : bool,
    analyzeEscapes : bool,
    analyzeMV : bool
  }

  val defaultOptions : options = {
    assignConv = false,
    foldConstants = true,
    fuseMV = true,
    specializePrims = true,
    betaReduce = true,
    pruneDeadCont = true,
    analyzeEscapes = true,
    analyzeMV = true
  }

  type lam_info = {
    id : int,
    name : C.fun_name option,
    spec : C.lambda_spec,
    escaping : bool,
    touchesMV : bool,
    isClosed : bool
  }

  type opt_result = {
    program : C.program,
    lamInfo : lam_info IntMap.map,
    varToLam : int IntMap.map,
    assignedVars : IntSet.set,
    progTouchesMV : bool,
    evalReachable : bool
  }

  val fixMin : IntInf.int = IntInf.~ (IntInf.pow (IntInf.fromInt 2, 62))
  val fixMax : IntInf.int = IntInf.- (IntInf.pow (IntInf.fromInt 2, 62), IntInf.fromInt 1)

  fun fitsFixnum (z : IntInf.int) : bool =
    IntInf.>= (z, fixMin) andalso IntInf.<= (z, fixMax)

  fun isValidScalar (c : int) : bool =
    c >= 0 andalso c <= 0x10FFFF andalso (c < 0xD800 orelse c > 0xDFFF)

  (* ---- Eval / compile / read-eval reachability ---- *)

  fun isClPkg (SOME "COMMON-LISP") = true
    | isClPkg (SOME "CL") = true
    | isClPkg _ = false

  fun isEvalSymName (nm : string) : bool =
    nm = "EVAL"
    orelse nm = "LOAD"
    orelse nm = "COMPILE"
    orelse nm = "COMPILE-FILE"
    orelse nm = "MACROEXPAND"
    orelse nm = "MACROEXPAND-1"
    orelse nm = "READ"
    orelse nm = "READ-FROM-STRING"
    orelse nm = "READ-PRESERVING-WHITESPACE"
    orelse nm = "READ-DELIMITED-LIST"
    orelse nm = "COPY-READTABLE"
    orelse nm = "READTABLE-CASE"
    orelse nm = "SET-MACRO-CHARACTER"
    orelse nm = "GET-MACRO-CHARACTER"
    orelse nm = "MAKE-DISPATCH-MACRO-CHARACTER"
    orelse nm = "SET-DISPATCH-MACRO-CHARACTER"
    orelse nm = "GET-DISPATCH-MACRO-CHARACTER"
    orelse nm = "SET-SYNTAX-FROM-CHAR"
    orelse nm = "MACRO-FUNCTION"

  fun isEvalSymRef ({pkg, name} : C.sym_ref) : bool =
    isClPkg pkg andalso isEvalSymName name

  fun isEvalPrimName (nm : string) : bool =
    nm = "eval"
    orelse nm = "load"
    orelse nm = "compile"
    orelse nm = "compile-file"
    orelse nm = "macroexpand"
    orelse nm = "macroexpand-1"
    orelse nm = "read"
    orelse nm = "read-from-string"
    orelse nm = "read-preserving-whitespace"
    orelse nm = "read-delimited-list"
    orelse nm = "copy-readtable"
    orelse nm = "readtable-case"
    orelse nm = "set-macro-character"
    orelse nm = "get-macro-character"
    orelse nm = "make-dispatch-macro-character"
    orelse nm = "set-dispatch-macro-character"
    orelse nm = "get-dispatch-macro-character"
    orelse nm = "set-syntax-from-char"
    orelse nm = "macro-function"
    orelse nm = "%eval-eval"
    orelse nm = "%eval-load"
    orelse nm = "%eval-compile"
    orelse nm = "%eval-compile-file"
    orelse nm = "%env-dynamic-load"

  fun isStdlibEvalWrapperSym ({pkg, name} : C.sym_ref) : bool =
    isClPkg pkg andalso
    (name = "EVAL"
     orelse name = "LOAD"
     orelse name = "COMPILE"
     orelse name = "COMPILE-FILE"
     orelse name = "%ENV-EVAL-IMPL"
     orelse name = "%ENV-LOAD-IMPL"
     orelse name = "%ENV-COMPILE-IMPL"
     orelse name = "%ENV-COMPILE-FILE-IMPL"
     orelse name = "%ENV-DYNAMIC-LOAD"
     orelse name = "%RC-EXPAND-RESTARTABLE-FORM")

  fun isBootstrapEvalGlobal ({pkg, name} : C.sym_ref) : bool =
    isClPkg pkg andalso
    (name = "*%FDEF-ALIST*" orelse name = "*%ENV-ORIG-EVAL*")

  fun datumHasEval (d : C.const_datum) : bool =
    case d of
      C.CSym sr => isEvalSymRef sr
    | C.CCons (a, b) => datumHasEval a orelse datumHasEval b
    | C.CVec v => Vector.exists datumHasEval v
    | C.CGraph {nodes, ...} =>
        Vector.exists (fn C.GAtom a => datumHasEval a | _ => false) nodes
    | _ => false

  fun isEvalReachable ({init, ...} : C.program) : bool =
    let
      fun walkLam ({spec, body, ...} : C.cl_lam) : bool =
        List.exists (fn {init = i, ...} => walk i) (#opt spec)
        orelse List.exists (fn {init = i, ...} => walk i) (#key spec)
        orelse List.exists (fn {init = i, ...} => walk i) (#aux spec)
        orelse walk body
      and walk (e : C.cl_exp) : bool =
        case e of
          C.Lit d => datumHasEval d
        | C.LexRef _ => false
        | C.LexSet (_, rhs) => walk rhs
        | C.SpecRef _ => false
        | C.SpecSet (sr, rhs) =>
            if isBootstrapEvalGlobal sr then false else walk rhs
        | C.SpecBind (bs, body) => List.exists (walk o #2) bs orelse walk body
        | C.Progv (s, v, body) => walk s orelse walk v orelse walk body
        | C.FunRef (C.FunSym sr) => isEvalSymRef sr
        | C.FunRef (C.FunSetf _) => false
        | C.Lam lam => walkLam lam
        | C.App (f, args, _) => walk f orelse List.exists walk args
        | C.MVCall (f, args, _) => walk f orelse List.exists walk args
        | C.MVProg1 (first, rest) => walk first orelse List.exists walk rest
        | C.Values es => List.exists walk es
        | C.If (c, t, f) => walk c orelse walk t orelse walk f
        | C.Progn es => List.exists walk es
        | C.Let (bs, body) => List.exists (walk o #2) bs orelse walk body
        | C.Labels (bs, body) => List.exists (walkLam o #2) bs orelse walk body
        | C.Block {body, ...} => walk body
        | C.ReturnFrom {value, ...} => walk value
        | C.Tagbody {entry, segments, ...} =>
            walk entry orelse List.exists (walk o #3) segments
        | C.Go _ => false
        | C.Catch (tag, body, _) => walk tag orelse walk body
        | C.Throw (tag, value, _) => walk tag orelse walk value
        | C.UnwindProtect (prot, clean, _) => walk prot orelse walk clean
        | C.LoadTimeValue {form, ...} => walk form
        | C.PrimOp ("$defun", [C.Lit (C.CSym sr), rhs], _) =>
            if isStdlibEvalWrapperSym sr then false else walk rhs
        | C.PrimOp ("$set-symbol-value", [C.Lit (C.CSym sr), rhs], _) =>
            if isBootstrapEvalGlobal sr then false else walk rhs
        | C.PrimOp (nm, args, _) => isEvalPrimName nm orelse List.exists walk args
    in
      walk init
    end

  fun isWholeEvalReachable ({init, ...} : C.program) : bool =
    let
      fun walkLam ({spec, body, ...} : C.cl_lam) : bool =
        List.exists (fn {init = i, ...} => walk i) (#opt spec)
        orelse List.exists (fn {init = i, ...} => walk i) (#key spec)
        orelse List.exists (fn {init = i, ...} => walk i) (#aux spec)
        orelse walk body
      and walk (e : C.cl_exp) : bool =
        case e of
          C.Lit (C.CSym sr) => isEvalSymRef sr
        | C.Lit _ => false
        | C.LexRef _ => false
        | C.LexSet (_, rhs) => walk rhs
        | C.SpecRef _ => false
        | C.SpecSet (sr, rhs) =>
            if isBootstrapEvalGlobal sr then false else walk rhs
        | C.SpecBind (bs, body) => List.exists (walk o #2) bs orelse walk body
        | C.Progv (s, v, body) => walk s orelse walk v orelse walk body
        | C.FunRef (C.FunSym sr) => isEvalSymRef sr
        | C.FunRef (C.FunSetf _) => false
        | C.Lam lam => walkLam lam
        | C.App (f, args, _) => walk f orelse List.exists walk args
        | C.MVCall (f, args, _) => walk f orelse List.exists walk args
        | C.MVProg1 (first, rest) => walk first orelse List.exists walk rest
        | C.Values es => List.exists walk es
        | C.If (c, t, f) => walk c orelse walk t orelse walk f
        | C.Progn es => List.exists walk es
        | C.Let (bs, body) => List.exists (walk o #2) bs orelse walk body
        | C.Labels (bs, body) => List.exists (walkLam o #2) bs orelse walk body
        | C.Block {body, ...} => walk body
        | C.ReturnFrom {value, ...} => walk value
        | C.Tagbody {entry, segments, ...} =>
            walk entry orelse List.exists (walk o #3) segments
        | C.Go _ => false
        | C.Catch (tag, body, _) => walk tag orelse walk body
        | C.Throw (tag, value, _) => walk tag orelse walk value
        | C.UnwindProtect (prot, clean, _) => walk prot orelse walk clean
        | C.LoadTimeValue {form, ...} => walk form
        | C.PrimOp ("$defun", [C.Lit (C.CSym sr), rhs], _) =>
            if isStdlibEvalWrapperSym sr then false else walk rhs
        | C.PrimOp ("$set-symbol-value", [C.Lit (C.CSym sr), rhs], _) =>
            if isBootstrapEvalGlobal sr then false else walk rhs
        | C.PrimOp (nm, args, _) => isEvalPrimName nm orelse List.exists walk args
    in
      walk init
    end

  fun capturedVars ({init, ...} : C.program) : IntSet.set =
    let
      val cap = ref IntSet.empty
      fun addSet s = cap := IntSet.union (!cap, s)
      fun walkLam (lam as {spec, body, ...} : C.cl_lam) : unit =
        (addSet (C.freeVars (C.Lam lam));
         List.app (fn {init = i, ...} => walk i) (#opt spec);
         List.app (fn {init = i, ...} => walk i) (#key spec);
         List.app (fn {init = i, ...} => walk i) (#aux spec);
         walk body)
      and walk (e : C.cl_exp) : unit =
        case e of
          C.Lit _ => ()
        | C.LexRef _ => ()
        | C.LexSet (_, r) => walk r
        | C.SpecRef _ => ()
        | C.SpecSet (_, r) => walk r
        | C.SpecBind (bs, b) => (List.app (walk o #2) bs; walk b)
        | C.Progv (s, v, b) => (walk s; walk v; walk b)
        | C.FunRef _ => ()
        | C.Lam lam => walkLam lam
        | C.App (f, args, _) => (walk f; List.app walk args)
        | C.MVCall (f, args, _) => (walk f; List.app walk args)
        | C.MVProg1 (f, rest) => (walk f; List.app walk rest)
        | C.Values es => List.app walk es
        | C.If (c, t, f) => (walk c; walk t; walk f)
        | C.Progn es => List.app walk es
        | C.Let (bs, b) => (List.app (walk o #2) bs; walk b)
        | C.Labels (bs, b) => (List.app (walkLam o #2) bs; walk b)
        | C.Block {body, ...} => walk body
        | C.ReturnFrom {value, ...} => walk value
        | C.Tagbody {entry, segments, ...} => (walk entry; List.app (walk o #3) segments)
        | C.Go _ => ()
        | C.Catch (t, b, _) => (walk t; walk b)
        | C.Throw (t, v, _) => (walk t; walk v)
        | C.UnwindProtect (p, c, _) => (walk p; walk c)
        | C.LoadTimeValue {form, ...} => walk form
        | C.PrimOp (_, args, _) => List.app walk args
    in
      walk init;
      !cap
    end

  fun maxStampInExp (e : C.cl_exp) : int =
    let
      val mx = ref 1
      fun bump n = if n >= !mx then mx := n + 1 else ()
      fun walkLam ({id, spec, body, ...} : C.cl_lam) : unit =
        (bump id;
         List.app bump (#req spec);
         List.app (fn {var, init, suppliedP} => (bump var; Option.app bump suppliedP; walk init)) (#opt spec);
         Option.app bump (#rest spec);
         List.app (fn {var, init, suppliedP, ...} => (bump var; Option.app bump suppliedP; walk init)) (#key spec);
         List.app (fn {var, init} => (bump var; walk init)) (#aux spec);
         walk body)
      and walk (e : C.cl_exp) : unit =
        case e of
          C.Lit _ => ()
        | C.LexRef v => bump v
        | C.LexSet (v, r) => (bump v; walk r)
        | C.SpecRef _ => ()
        | C.SpecSet (_, r) => walk r
        | C.SpecBind (bs, b) => (List.app (walk o #2) bs; walk b)
        | C.Progv (s, v, b) => (walk s; walk v; walk b)
        | C.FunRef _ => ()
        | C.Lam lam => walkLam lam
        | C.App (f, args, _) => (walk f; List.app walk args)
        | C.MVCall (f, args, _) => (walk f; List.app walk args)
        | C.MVProg1 (f, rest) => (walk f; List.app walk rest)
        | C.Values es => List.app walk es
        | C.If (c, t, f) => (walk c; walk t; walk f)
        | C.Progn es => List.app walk es
        | C.Let (bs, b) => (List.app (fn (v, r) => (bump v; walk r)) bs; walk b)
        | C.Labels (bs, b) => (List.app (fn (v, lam) => (bump v; walkLam lam)) bs; walk b)
        | C.Block {id, body, ...} => (bump id; walk body)
        | C.ReturnFrom {id, value, ...} => (bump id; walk value)
        | C.Tagbody {id, entry, segments, ...} =>
            (bump id; walk entry; List.app (walk o #3) segments)
        | C.Go {tagbodyId, ...} => bump tagbodyId
        | C.Catch (t, b, _) => (walk t; walk b)
        | C.Throw (t, v, _) => (walk t; walk v)
        | C.UnwindProtect (p, c, _) => (walk p; walk c)
        | C.LoadTimeValue {id, form, ...} => (bump id; walk form)
        | C.PrimOp (_, args, _) => List.app walk args
    in
      walk e;
      !mx
    end

  (* ---- Unique stamp & ID freshening ---- *)

  fun freshenProgram ({package, decls, init} : C.program) : C.program * int =
    let
      val nextVar = ref 1
      val nextLam = ref 1
      val nextBlk = ref 1
      val nextTag = ref 1
      val nextLtv = ref 1
      fun freshVar () = let val n = !nextVar in nextVar := n + 1; n end
      fun freshLam () = let val n = !nextLam in nextLam := n + 1; n end
      fun freshBlk () = let val n = !nextBlk in nextBlk := n + 1; n end
      fun freshTag () = let val n = !nextTag in nextTag := n + 1; n end
      fun freshLtv () = let val n = !nextLtv in nextLtv := n + 1; n end

      fun lookup (m : int IntMap.map, k : int) : int =
        case IntMap.find (m, k) of SOME v => v | NONE => k

      fun bindVars (m : int IntMap.map, vs : int list) : int IntMap.map * int list =
        let
          fun step (v, (accM, accVs)) =
            let val v' = freshVar () in
              (IntMap.insert (accM, v, v'), v' :: accVs)
            end
          val (m', revVs) = List.foldl step (m, []) vs
        in
          (m', List.rev revVs)
        end

      fun goLam (vEnv, bEnv, tEnv, {id = _, name, spec, body, span} : C.cl_lam) : C.cl_lam =
        let
          val id' = freshLam ()
          val (vEnv1, req') = bindVars (vEnv, #req spec)
          fun doOpt ({var, init, suppliedP} : C.opt_param, (m, acc)) =
            let
              val init' = go (m, bEnv, tEnv, init)
              val v' = freshVar ()
              val m1 = IntMap.insert (m, var, v')
              val (sp', m2) =
                case suppliedP of
                  NONE => (NONE, m1)
                | SOME sp => let val s' = freshVar () in (SOME s', IntMap.insert (m1, sp, s')) end
            in
              (m2, {var = v', init = init', suppliedP = sp'} :: acc)
            end
          val (vEnv2, revOpt) = List.foldl doOpt (vEnv1, []) (#opt spec)
          val (rest', vEnv3) =
            case #rest spec of
              NONE => (NONE, vEnv2)
            | SOME r => let val r' = freshVar () in (SOME r', IntMap.insert (vEnv2, r, r')) end
          fun doKey ({key, var, init, suppliedP} : C.key_param, (m, acc)) =
            let
              val init' = go (m, bEnv, tEnv, init)
              val v' = freshVar ()
              val m1 = IntMap.insert (m, var, v')
              val (sp', m2) =
                case suppliedP of
                  NONE => (NONE, m1)
                | SOME sp => let val s' = freshVar () in (SOME s', IntMap.insert (m1, sp, s')) end
            in
              (m2, {key = key, var = v', init = init', suppliedP = sp'} :: acc)
            end
          val (vEnv4, revKey) = List.foldl doKey (vEnv3, []) (#key spec)
          fun doAux ({var, init} : C.aux_param, (m, acc)) =
            let
              val init' = go (m, bEnv, tEnv, init)
              val v' = freshVar ()
            in
              (IntMap.insert (m, var, v'), {var = v', init = init'} :: acc)
            end
          val (vEnv5, revAux) = List.foldl doAux (vEnv4, []) (#aux spec)
        in
          {
            id = id',
            name = name,
            spec = {
              req = req',
              opt = List.rev revOpt,
              rest = rest',
              key = List.rev revKey,
              allowOtherKeys = #allowOtherKeys spec,
              aux = List.rev revAux
            },
            body = go (vEnv5, bEnv, tEnv, body),
            span = span
          }
        end

      and go (vEnv : int IntMap.map, bEnv : int IntMap.map, tEnv : int IntMap.map, e : C.cl_exp) : C.cl_exp =
        case e of
          C.Lit _ => e
        | C.LexRef v => C.LexRef (lookup (vEnv, v))
        | C.LexSet (v, rhs) => C.LexSet (lookup (vEnv, v), go (vEnv, bEnv, tEnv, rhs))
        | C.SpecRef _ => e
        | C.SpecSet (sr, rhs) => C.SpecSet (sr, go (vEnv, bEnv, tEnv, rhs))
        | C.SpecBind (bs, body) =>
            C.SpecBind (List.map (fn (sr, r) => (sr, go (vEnv, bEnv, tEnv, r))) bs,
                        go (vEnv, bEnv, tEnv, body))
        | C.Progv (s, v, body) =>
            C.Progv (go (vEnv, bEnv, tEnv, s),
                     go (vEnv, bEnv, tEnv, v),
                     go (vEnv, bEnv, tEnv, body))
        | C.FunRef _ => e
        | C.Lam lam => C.Lam (goLam (vEnv, bEnv, tEnv, lam))
        | C.App (f, args, sp) =>
            C.App (go (vEnv, bEnv, tEnv, f), List.map (fn a => go (vEnv, bEnv, tEnv, a)) args, sp)
        | C.MVCall (f, args, sp) =>
            C.MVCall (go (vEnv, bEnv, tEnv, f), List.map (fn a => go (vEnv, bEnv, tEnv, a)) args, sp)
        | C.MVProg1 (first, rest) =>
            C.MVProg1 (go (vEnv, bEnv, tEnv, first), List.map (fn a => go (vEnv, bEnv, tEnv, a)) rest)
        | C.Values es => C.Values (List.map (fn a => go (vEnv, bEnv, tEnv, a)) es)
        | C.If (c, t, f) =>
            C.If (go (vEnv, bEnv, tEnv, c), go (vEnv, bEnv, tEnv, t), go (vEnv, bEnv, tEnv, f))
        | C.Progn es => C.Progn (List.map (fn a => go (vEnv, bEnv, tEnv, a)) es)
        | C.Let (bs, body) =>
            let
              val rhss' = List.map (fn (_, r) => go (vEnv, bEnv, tEnv, r)) bs
              val (vEnv', vs') = bindVars (vEnv, List.map #1 bs)
            in
              C.Let (ListPair.zip (vs', rhss'), go (vEnv', bEnv, tEnv, body))
            end
        | C.Labels (bs, body) =>
            let
              val (vEnv', vs') = bindVars (vEnv, List.map #1 bs)
              val lams' = List.map (fn (_, lam) => goLam (vEnv', bEnv, tEnv, lam)) bs
            in
              C.Labels (ListPair.zip (vs', lams'), go (vEnv', bEnv, tEnv, body))
            end
        | C.Block {id, name, escapes, body, span} =>
            let
              val id' = freshBlk ()
              val bEnv' = IntMap.insert (bEnv, id, id')
            in
              C.Block {
                id = id',
                name = name,
                escapes = escapes,
                body = go (vEnv, bEnv', tEnv, body),
                span = span
              }
            end
        | C.ReturnFrom {id, value, span} =>
            C.ReturnFrom {
              id = lookup (bEnv, id),
              value = go (vEnv, bEnv, tEnv, value),
              span = span
            }
        | C.Tagbody {id, escapes, entry, segments, span} =>
            let
              val id' = freshTag ()
              val tEnv' = IntMap.insert (tEnv, id, id')
            in
              C.Tagbody {
                id = id',
                escapes = escapes,
                entry = go (vEnv, bEnv, tEnv', entry),
                segments = List.map (fn (sid, lbl, b) => (sid, lbl, go (vEnv, bEnv, tEnv', b))) segments,
                span = span
              }
            end
        | C.Go {tagbodyId, segId, span} =>
            C.Go {tagbodyId = lookup (tEnv, tagbodyId), segId = segId, span = span}
        | C.Catch (tag, body, sp) =>
            C.Catch (go (vEnv, bEnv, tEnv, tag), go (vEnv, bEnv, tEnv, body), sp)
        | C.Throw (tag, value, sp) =>
            C.Throw (go (vEnv, bEnv, tEnv, tag), go (vEnv, bEnv, tEnv, value), sp)
        | C.UnwindProtect (prot, clean, sp) =>
            C.UnwindProtect (go (vEnv, bEnv, tEnv, prot), go (vEnv, bEnv, tEnv, clean), sp)
        | C.LoadTimeValue {id = _, form, readOnly, span} =>
            C.LoadTimeValue {
              id = freshLtv (),
              form = go (IntMap.empty, IntMap.empty, IntMap.empty, form),
              readOnly = readOnly,
              span = span
            }
        | C.PrimOp (nm, args, sp) =>
            C.PrimOp (nm, List.map (fn a => go (vEnv, bEnv, tEnv, a)) args, sp)

      val init' = go (IntMap.empty, IntMap.empty, IntMap.empty, init)
    in
      ({package = package, decls = decls, init = init'}, !nextVar)
    end

  (* ---- Purity, single-value, and unconditional-transfer helpers ---- *)

  fun isImmediateLit (d : C.const_datum) : bool =
    case d of
      C.CNil => true
    | C.CT => true
    | C.CChar _ => true
    | C.CFix z => fitsFixnum z
    | C.CDFloat _ => true
    | C.CSFloat _ => true
    | C.CSym {pkg = SOME _, ...} => true
    | _ => false

  fun isPureExp (e : C.cl_exp) : bool =
    case e of
      C.Lit _ => true
    | C.LexRef _ => true
    | C.FunRef _ => false (* undefined function may signal UNDEFINED-FUNCTION *)
    | C.Lam _ => true
    | C.If (c, t, f) => isPureExp c andalso isPureExp t andalso isPureExp f
    | C.Progn es => List.all isPureExp es
    | C.Let (bs, body) => List.all (isPureExp o #2) bs andalso isPureExp body
    | C.Labels (bs, body) => isPureExp body andalso (null bs orelse true)
    | C.Values es => List.all isPureExp es
    | C.PrimOp (nm, args, _) => C.isTotalPrimOp nm andalso List.all isPureExp args
    | _ => false

  fun isSingleValuePrim (nm : string) : bool =
    nm <> "values"
    andalso nm <> "values-list"
    andalso nm <> "$values-list"
    andalso nm <> "floor"
    andalso nm <> "ceiling"
    andalso nm <> "truncate"
    andalso nm <> "round"
    andalso nm <> "ffloor"
    andalso nm <> "fceiling"
    andalso nm <> "ftruncate"
    andalso nm <> "fround"
    andalso nm <> "decode-float"
    andalso nm <> "integer-decode-float"
    andalso nm <> "decode-universal-time"
    andalso nm <> "get-decoded-time"
    andalso nm <> "gethash"
    andalso nm <> "intern"
    andalso nm <> "find-symbol"
    andalso nm <> "subtypep"
    andalso nm <> "%prim-subtypep"
    andalso nm <> "eval"
    andalso nm <> "%eval-eval"
    andalso nm <> "%eval-compile"
    andalso nm <> "%eval-compile-file"
    andalso nm <> "%env-local-tz"
    andalso nm <> "%clos-pic4-dispatch"
    andalso nm <> "macroexpand"
    andalso nm <> "macroexpand-1"
    andalso nm <> "read"
    andalso nm <> "read-from-string"
    andalso nm <> "read-preserving-whitespace"
    andalso nm <> "get-macro-character"
    andalso nm <> "get-dispatch-macro-character"
    andalso nm <> "parse-namestring"
    andalso nm <> "ensure-directories-exist"
    andalso nm <> "rename-file"
    andalso nm <> "array-displacement"
    andalso nm <> "apply"
    andalso nm <> "$apply"
    andalso nm <> "funcall"
    andalso nm <> "$funcall"
    andalso nm <> "$invoke-restart"
    andalso nm <> "$find-restart"
    andalso nm <> "$handler-bind"
    andalso nm <> "$restart-bind"
    andalso nm <> "$with-condition-restarts"
    andalso nm <> "$cerror"
    andalso nm <> "$warn"

  fun isSingleValueExp (e : C.cl_exp) : bool =
    case e of
      C.Lit _ => true
    | C.LexRef _ => true
    | C.LexSet (_, r) => isSingleValueExp r
    | C.SpecRef _ => true
    | C.SpecSet (_, r) => isSingleValueExp r
    | C.FunRef _ => true
    | C.Lam _ => true
    | C.Values [_] => true
    | C.Tagbody _ => true
    | C.PrimOp (nm, args, _) => isSingleValuePrim nm andalso List.all isSingleValueExp args
    | _ => false

  fun isDivergingExp (e : C.cl_exp) : bool =
    case e of
      C.ReturnFrom _ => true
    | C.Go _ => true
    | C.Throw _ => true
    | C.PrimOp ("$error", _, _) => true
    | C.PrimOp ("error", _, _) => true
    | C.PrimOp ("$invoke-debugger", _, _) => true
    | C.Progn [] => false
    | C.Progn es => isDivergingExp (List.last es)
    | C.Let (bs, body) => List.exists (isDivergingExp o #2) bs orelse isDivergingExp body
    | C.If (c, t, f) => isDivergingExp c orelse (isDivergingExp t andalso isDivergingExp f)
    | _ => false

  fun mkProgn [] = C.Lit C.CNil
    | mkProgn [e] = e
    | mkProgn es =
        let
          fun flatten [] = []
            | flatten (C.Progn xs :: rest) = flatten xs @ flatten rest
            | flatten (x :: rest) = x :: flatten rest
          fun pruneTail [] = []
            | pruneTail (x :: rest) =
                if isDivergingExp x then [x] else x :: pruneTail rest
          fun dropPure [] = []
            | dropPure [last] = [last]
            | dropPure (e :: rest) =
                if isPureExp e then dropPure rest else e :: dropPure rest
        in
          case dropPure (pruneTail (flatten es)) of
            [] => C.Lit C.CNil
          | [x] => x
          | xs => C.Progn xs
        end

  (* ---- Constant folding & primitive specialization ---- *)

  fun boolLit b = C.Lit (if b then C.CT else C.CNil)

  fun extractFixnums ([] : C.cl_exp list) : IntInf.int list option = SOME []
    | extractFixnums (C.Lit (C.CFix z) :: rest) =
        (case extractFixnums rest of SOME zs => SOME (z :: zs) | NONE => NONE)
    | extractFixnums _ = NONE

  fun extractChars ([] : C.cl_exp list) : int list option = SOME []
    | extractChars (C.Lit (C.CChar c) :: rest) =
        (case extractChars rest of SOME cs => SOME (c :: cs) | NONE => NONE)
    | extractChars _ = NONE

  fun extractDFloats ([] : C.cl_exp list) : real list option = SOME []
    | extractDFloats (C.Lit (C.CDFloat r) :: rest) =
        if Real.isFinite r then
          (case extractDFloats rest of SOME rs => SOME (r :: rs) | NONE => NONE)
        else NONE
    | extractDFloats _ = NONE

  fun cmpChain (_ : 'a * 'a -> bool, []) : bool = true
    | cmpChain (_, [_]) = true
    | cmpChain (pred, a :: (rest as b :: _)) = pred (a, b) andalso cmpChain (pred, rest)

  fun cmpDistinct (_ : 'a * 'a -> bool, []) : bool = true
    | cmpDistinct (eq, x :: xs) =
        not (List.exists (fn y => eq (x, y)) xs) andalso cmpDistinct (eq, xs)

  fun foldPrimOp (nm : string, args : C.cl_exp list) : C.cl_exp option =
    case (nm, args) of
      ("+", _) =>
        (case extractFixnums args of
           SOME zs => SOME (C.Lit (C.CFix (List.foldl IntInf.+ (IntInf.fromInt 0) zs)))
         | NONE =>
             (case args of
                _ :: _ =>
                  (case extractDFloats args of
                     SOME rs =>
                       let val res = List.foldl Real.+ 0.0 rs in
                         if Real.isFinite res then SOME (C.Lit (C.CDFloat res)) else NONE
                       end
                   | NONE => NONE)
              | [] => NONE))
    | ("*", _) =>
        (case extractFixnums args of
           SOME zs => SOME (C.Lit (C.CFix (List.foldl IntInf.* (IntInf.fromInt 1) zs)))
         | NONE =>
             (case args of
                _ :: _ =>
                  (case extractDFloats args of
                     SOME rs =>
                       let val res = List.foldl Real.* 1.0 rs in
                         if Real.isFinite res then SOME (C.Lit (C.CDFloat res)) else NONE
                       end
                   | NONE => NONE)
              | [] => NONE))
    | ("-", [C.Lit (C.CFix z)]) => SOME (C.Lit (C.CFix (IntInf.~ z)))
    | ("-", [C.Lit (C.CDFloat r)]) =>
        if Real.isFinite r then SOME (C.Lit (C.CDFloat (Real.~ r))) else NONE
    | ("-", C.Lit (C.CFix z0) :: rest) =>
        (case extractFixnums rest of
           SOME zs => SOME (C.Lit (C.CFix (List.foldl (fn (x, acc) => IntInf.- (acc, x)) z0 zs)))
         | NONE => NONE)
    | ("-", C.Lit (C.CDFloat r0) :: rest) =>
        if Real.isFinite r0 then
          (case extractDFloats rest of
             SOME rs =>
               let val res = List.foldl (fn (x, acc) => acc - x) r0 rs in
                 if Real.isFinite res then SOME (C.Lit (C.CDFloat res)) else NONE
               end
           | NONE => NONE)
        else NONE
    | ("/", [C.Lit (C.CDFloat r)]) =>
        if Real.isFinite r andalso not (Real.== (r, 0.0)) then
          let val res = 1.0 / r in
            if Real.isFinite res then SOME (C.Lit (C.CDFloat res)) else NONE
          end
        else NONE
    | ("/", C.Lit (C.CDFloat r0) :: (rest as _ :: _)) =>
        if Real.isFinite r0 then
          (case extractDFloats rest of
             SOME rs =>
               if List.all (fn x => not (Real.== (x, 0.0))) rs then
                 let val res = List.foldl (fn (x, acc) => acc / x) r0 rs in
                   if Real.isFinite res then SOME (C.Lit (C.CDFloat res)) else NONE
                 end
               else NONE
           | NONE => NONE)
        else NONE
    | ("1+", [C.Lit (C.CFix z)]) => SOME (C.Lit (C.CFix (IntInf.+ (z, IntInf.fromInt 1))))
    | ("1+", [C.Lit (C.CDFloat r)]) =>
        if Real.isFinite r andalso Real.isFinite (r + 1.0) then SOME (C.Lit (C.CDFloat (r + 1.0))) else NONE
    | ("1-", [C.Lit (C.CFix z)]) => SOME (C.Lit (C.CFix (IntInf.- (z, IntInf.fromInt 1))))
    | ("1-", [C.Lit (C.CDFloat r)]) =>
        if Real.isFinite r andalso Real.isFinite (r - 1.0) then SOME (C.Lit (C.CDFloat (r - 1.0))) else NONE
    | ("abs", [C.Lit (C.CFix z)]) => SOME (C.Lit (C.CFix (IntInf.abs z)))
    | ("abs", [C.Lit (C.CDFloat r)]) =>
        if Real.isFinite r then SOME (C.Lit (C.CDFloat (Real.abs r))) else NONE
    | ("zerop", [C.Lit (C.CFix z)]) => SOME (boolLit (z = IntInf.fromInt 0))
    | ("zerop", [C.Lit (C.CDFloat r)]) =>
        if Real.isFinite r then SOME (boolLit (Real.== (r, 0.0))) else NONE
    | ("plusp", [C.Lit (C.CFix z)]) => SOME (boolLit (z > IntInf.fromInt 0))
    | ("plusp", [C.Lit (C.CDFloat r)]) =>
        if Real.isFinite r then SOME (boolLit (r > 0.0)) else NONE
    | ("minusp", [C.Lit (C.CFix z)]) => SOME (boolLit (z < IntInf.fromInt 0))
    | ("minusp", [C.Lit (C.CDFloat r)]) =>
        if Real.isFinite r then SOME (boolLit (r < 0.0)) else NONE
    | ("evenp", [C.Lit (C.CFix z)]) => SOME (boolLit (IntInf.rem (z, IntInf.fromInt 2) = IntInf.fromInt 0))
    | ("oddp", [C.Lit (C.CFix z)]) => SOME (boolLit (IntInf.rem (z, IntInf.fromInt 2) <> IntInf.fromInt 0))
    | ("=", _ :: _) =>
        (case extractFixnums args of
           SOME zs => SOME (boolLit (cmpChain (op=, zs)))
         | NONE =>
             (case extractDFloats args of
                SOME rs => SOME (boolLit (cmpChain (Real.==, rs)))
              | NONE => NONE))
    | ("/=", _ :: _) =>
        (case extractFixnums args of
           SOME zs => SOME (boolLit (cmpDistinct (op=, zs)))
         | NONE =>
             (case extractDFloats args of
                SOME rs => SOME (boolLit (cmpDistinct (Real.==, rs)))
              | NONE => NONE))
    | ("<", _ :: _) =>
        (case extractFixnums args of
           SOME zs => SOME (boolLit (cmpChain (IntInf.<, zs)))
         | NONE =>
             (case extractDFloats args of
                SOME rs => SOME (boolLit (cmpChain (Real.<, rs)))
              | NONE => NONE))
    | (">", _ :: _) =>
        (case extractFixnums args of
           SOME zs => SOME (boolLit (cmpChain (IntInf.>, zs)))
         | NONE =>
             (case extractDFloats args of
                SOME rs => SOME (boolLit (cmpChain (Real.>, rs)))
              | NONE => NONE))
    | ("<=", _ :: _) =>
        (case extractFixnums args of
           SOME zs => SOME (boolLit (cmpChain (IntInf.<=, zs)))
         | NONE =>
             (case extractDFloats args of
                SOME rs => SOME (boolLit (cmpChain (Real.<=, rs)))
              | NONE => NONE))
    | (">=", _ :: _) =>
        (case extractFixnums args of
           SOME zs => SOME (boolLit (cmpChain (IntInf.>=, zs)))
         | NONE =>
             (case extractDFloats args of
                SOME rs => SOME (boolLit (cmpChain (Real.>=, rs)))
              | NONE => NONE))
    | ("null", [C.Lit C.CNil]) => SOME (C.Lit C.CT)
    | ("null", [C.Lit _]) => SOME (C.Lit C.CNil)
    | ("not", [C.Lit C.CNil]) => SOME (C.Lit C.CT)
    | ("not", [C.Lit _]) => SOME (C.Lit C.CNil)
    | ("consp", [C.Lit (C.CCons _)]) => SOME (C.Lit C.CT)
    | ("consp", [C.Lit (C.CGraph {root, nodes})]) =>
        (case Vector.sub (nodes, root) of
           C.GCons _ => SOME (C.Lit C.CT)
         | _ => SOME (C.Lit C.CNil))
    | ("consp", [C.Lit _]) => SOME (C.Lit C.CNil)
    | ("atom", [C.Lit (C.CCons _)]) => SOME (C.Lit C.CNil)
    | ("atom", [C.Lit (C.CGraph {root, nodes})]) =>
        (case Vector.sub (nodes, root) of
           C.GCons _ => SOME (C.Lit C.CNil)
         | _ => SOME (C.Lit C.CT))
    | ("atom", [C.Lit _]) => SOME (C.Lit C.CT)
    | ("listp", [C.Lit C.CNil]) => SOME (C.Lit C.CT)
    | ("listp", [C.Lit (C.CCons _)]) => SOME (C.Lit C.CT)
    | ("listp", [C.Lit (C.CGraph {root, nodes})]) =>
        (case Vector.sub (nodes, root) of
           C.GCons _ => SOME (C.Lit C.CT)
         | C.GAtom C.CNil => SOME (C.Lit C.CT)
         | _ => SOME (C.Lit C.CNil))
    | ("listp", [C.Lit _]) => SOME (C.Lit C.CNil)
    | ("symbolp", [C.Lit C.CNil]) => SOME (C.Lit C.CT)
    | ("symbolp", [C.Lit C.CT]) => SOME (C.Lit C.CT)
    | ("symbolp", [C.Lit (C.CSym _)]) => SOME (C.Lit C.CT)
    | ("symbolp", [C.Lit _]) => SOME (C.Lit C.CNil)
    | ("characterp", [C.Lit (C.CChar _)]) => SOME (C.Lit C.CT)
    | ("characterp", [C.Lit _]) => SOME (C.Lit C.CNil)
    | ("fixnump", [C.Lit (C.CFix z)]) => SOME (boolLit (fitsFixnum z))
    | ("fixnump", [C.Lit _]) => SOME (C.Lit C.CNil)
    | ("integerp", [C.Lit (C.CFix _)]) => SOME (C.Lit C.CT)
    | ("integerp", [C.Lit _]) => SOME (C.Lit C.CNil)
    | ("numberp", [C.Lit (C.CFix _)]) => SOME (C.Lit C.CT)
    | ("numberp", [C.Lit (C.CRat _)]) => SOME (C.Lit C.CT)
    | ("numberp", [C.Lit (C.CSFloat _)]) => SOME (C.Lit C.CT)
    | ("numberp", [C.Lit (C.CDFloat _)]) => SOME (C.Lit C.CT)
    | ("numberp", [C.Lit (C.CComp _)]) => SOME (C.Lit C.CT)
    | ("numberp", [C.Lit _]) => SOME (C.Lit C.CNil)
    | ("char-code", [C.Lit (C.CChar c)]) => SOME (C.Lit (C.CFix (IntInf.fromInt c)))
    | ("code-char", [C.Lit (C.CFix z)]) =>
        (let val c = IntInf.toInt z in
           if isValidScalar c then SOME (C.Lit (C.CChar c))
           else SOME (C.Lit C.CNil)
         end handle Overflow => SOME (C.Lit C.CNil))
    | ("char=", _ :: _) =>
        (case extractChars args of SOME cs => SOME (boolLit (cmpChain (op=, cs))) | NONE => NONE)
    | ("char<", _ :: _) =>
        (case extractChars args of SOME cs => SOME (boolLit (cmpChain (op<, cs))) | NONE => NONE)
    | ("char>", _ :: _) =>
        (case extractChars args of SOME cs => SOME (boolLit (cmpChain (op>, cs))) | NONE => NONE)
    | ("char<=", _ :: _) =>
        (case extractChars args of SOME cs => SOME (boolLit (cmpChain (op<=, cs))) | NONE => NONE)
    | ("char>=", _ :: _) =>
        (case extractChars args of SOME cs => SOME (boolLit (cmpChain (op>=, cs))) | NONE => NONE)
    | ("eq", [C.Lit a, C.Lit b]) =>
        (case (a, b) of
           (C.CNil, C.CNil) => SOME (C.Lit C.CT)
         | (C.CT, C.CT) => SOME (C.Lit C.CT)
         | (C.CNil, C.CT) => SOME (C.Lit C.CNil)
         | (C.CT, C.CNil) => SOME (C.Lit C.CNil)
         | (C.CSym {pkg = SOME p1, name = n1}, C.CSym {pkg = SOME p2, name = n2}) =>
             SOME (boolLit (p1 = p2 andalso n1 = n2))
         | _ => NONE)
    | ("eql", [C.Lit a, C.Lit b]) =>
        (case (a, b) of
           (C.CNil, C.CNil) => SOME (C.Lit C.CT)
         | (C.CT, C.CT) => SOME (C.Lit C.CT)
         | (C.CChar x, C.CChar y) => SOME (boolLit (x = y))
         | (C.CFix x, C.CFix y) => SOME (boolLit (x = y))
         | (C.CDFloat x, C.CDFloat y) =>
             if Real.isFinite x andalso Real.isFinite y then
               SOME (boolLit (Real.== (x, y) andalso Real.signBit x = Real.signBit y))
             else NONE
         | (C.CSym {pkg = SOME p1, name = n1}, C.CSym {pkg = SOME p2, name = n2}) =>
             SOME (boolLit (p1 = p2 andalso n1 = n2))
         | _ => NONE)
    | ("identity", [x]) => SOME x
    | _ => NONE

  fun specializePrimOp (nm : string, args : C.cl_exp list, sp : C.span) : C.cl_exp =
    case (nm, args) of
      ("values", es) => C.Values es
    | ("funcall", f :: rest) => C.App (f, rest, sp)
    | ("$funcall", f :: rest) => C.App (f, rest, sp)
    | ("list", []) => C.Lit C.CNil
    | ("+", []) => C.Lit (C.CFix (IntInf.fromInt 0))
    | ("*", []) => C.Lit (C.CFix (IntInf.fromInt 1))
    | ("+", a :: b :: c :: rest) =>
        List.foldl (fn (x, acc) => C.PrimOp ("+", [acc, x], sp))
                   (C.PrimOp ("+", [a, b], sp))
                   (c :: rest)
    | ("*", a :: b :: c :: rest) =>
        List.foldl (fn (x, acc) => C.PrimOp ("*", [acc, x], sp))
                   (C.PrimOp ("*", [a, b], sp))
                   (c :: rest)
    | ("-", a :: b :: c :: rest) =>
        List.foldl (fn (x, acc) => C.PrimOp ("-", [acc, x], sp))
                   (C.PrimOp ("-", [a, b], sp))
                   (c :: rest)
    | _ => C.PrimOp (nm, args, sp)

  (* ---- MV fusion ---- *)

  fun isSimpleFixedSpec ({opt, rest, key, allowOtherKeys, aux, ...} : C.lambda_spec) : bool =
    List.null opt andalso not (Option.isSome rest)
    andalso List.null key andalso not allowOtherKeys andalso List.null aux

  fun flattenMVArgs ([] : C.cl_exp list) : C.cl_exp list option = SOME []
    | flattenMVArgs (arg :: rest) =
        case flattenMVArgs rest of
          NONE => NONE
        | SOME restFlat =>
            case arg of
              C.Values es => SOME (es @ restFlat)
            | _ =>
                if isSingleValueExp arg then SOME (arg :: restFlat)
                else NONE

  fun fuseNthValue (idx : int, form : C.cl_exp, nextStamp : int ref) : C.cl_exp option =
    if idx < 0 then NONE
    else
      case form of
        C.Values es =>
          if List.null es then SOME (C.Lit C.CNil)
          else
            let
              fun fresh () = let val s = !nextStamp in nextStamp := s + 1; s end
              val bs = List.map (fn e => (fresh (), e)) es
              val res =
                if idx < List.length bs then C.LexRef (#1 (List.nth (bs, idx)))
                else C.Lit C.CNil
            in
              SOME (C.Let (bs, res))
            end
      | _ =>
          if idx = 0 andalso isSingleValueExp form then SOME form
          else if idx > 0 andalso isSingleValueExp form then
            SOME (mkProgn [form, C.Lit C.CNil])
          else NONE

  fun isClListFunRef (C.FunRef (C.FunSym {pkg, name})) : bool =
        isClPkg pkg andalso name = "LIST"
    | isClListFunRef _ = false

  fun isRestListLam (C.Lam {spec = {req = [], opt = [], rest = SOME r, key = [], allowOtherKeys = false, aux = []},
                            body = C.LexRef v, ...}) : bool = (r = v)
    | isRestListLam _ = false

  (* ---- Simplification round ---- *)

  datatype subst_val =
      SVVar of int
    | SVLit of C.const_datum

  datatype val_tag =
      TUnknown
    | TFixnum
    | TDFloat
    | TSFloat
    | TChar
    | TCons
    | TNil
    | TSym
    | TSymOrNil
    | TArr
    | TNonNil

  fun joinTag (a : val_tag, b : val_tag) : val_tag =
    if a = b then a
    else
      case (a, b) of
        (TNil, TSym) => TSymOrNil
      | (TSym, TNil) => TSymOrNil
      | (TSymOrNil, TNil) => TSymOrNil
      | (TNil, TSymOrNil) => TSymOrNil
      | (TSymOrNil, TSym) => TSymOrNil
      | (TSym, TSymOrNil) => TSymOrNil
      | _ =>
          let
            fun nonNil TFixnum = true
              | nonNil TDFloat = true
              | nonNil TSFloat = true
              | nonNil TChar = true
              | nonNil TCons = true
              | nonNil TSym = true
              | nonNil TArr = true
              | nonNil TNonNil = true
              | nonNil _ = false
          in
            if nonNil a andalso nonNil b then TNonNil else TUnknown
          end

  fun refineTruthy (t : val_tag) : val_tag =
    case t of
      TNil => TNil
    | TSymOrNil => TSym
    | TUnknown => TNonNil
    | _ => t

  fun datumTag (d : C.const_datum) : val_tag =
    case d of
      C.CNil => TNil
    | C.CT => TSym
    | C.CSym _ => TSym
    | C.CFix z => if fitsFixnum z then TFixnum else TUnknown
    | C.CDFloat _ => TDFloat
    | C.CSFloat _ => TSFloat
    | C.CChar _ => TChar
    | C.CCons _ => TCons
    | C.CGraph {root, nodes} =>
        (case Vector.sub (nodes, root) of
           C.GCons _ => TCons
         | C.GAtom C.CNil => TNil
         | C.GAtom (C.CSym _) => TSym
         | C.GAtom C.CT => TSym
         | C.GVec _ => TArr
         | C.GAtom (C.CVec _) => TArr
         | C.GAtom (C.CStr _) => TArr
         | _ => TNonNil)
    | C.CVec _ => TArr
    | C.CStr _ => TArr
    | _ => TNonNil

  fun tagOfExp (assigned : IntSet.set, tEnv : val_tag IntMap.map, e : C.cl_exp) : val_tag =
    case e of
      C.Lit d => datumTag d
    | C.LexRef v =>
        if IntSet.member (assigned, v) then TUnknown
        else getOpt (IntMap.find (tEnv, v), TUnknown)
    | C.Lam _ => TNonNil
    | C.If (_, t, f) =>
        joinTag (tagOfExp (assigned, tEnv, t), tagOfExp (assigned, tEnv, f))
    | C.Progn [] => TNil
    | C.Progn es => tagOfExp (assigned, tEnv, List.last es)
    | C.Let (bs, body) =>
        let
          val tEnv' =
            List.foldl (fn ((v, r), m) =>
              if IntSet.member (assigned, v) then m
              else IntMap.insert (m, v, tagOfExp (assigned, m, r)))
              tEnv bs
        in
          tagOfExp (assigned, tEnv', body)
        end
    | C.PrimOp (nm, args, _) =>
        (case (nm, args) of
           ("cons", _) => TCons
         | ("make-array", _) => TArr
         | ("make-string", _) => TArr
         | ("vector", _) => TArr
         | ("char-code", _) => TFixnum
         | ("length", _) => TFixnum
         | ("array-total-size", _) => TFixnum
         | ("array-rank", _) => TFixnum
         | ("array-dimension", _) => TFixnum
         | ("char", _) => TChar
         | ("schar", _) => TChar
         | ("bit", _) => TFixnum
         | ("sbit", _) => TFixnum
         | ("null", _) => TSymOrNil
         | ("not", _) => TSymOrNil
         | ("consp", _) => TSymOrNil
         | ("atom", _) => TSymOrNil
         | ("listp", _) => TSymOrNil
         | ("symbolp", _) => TSymOrNil
         | ("characterp", _) => TSymOrNil
         | ("fixnump", _) => TSymOrNil
         | ("integerp", _) => TSymOrNil
         | ("numberp", _) => TSymOrNil
         | ("eq", _) => TSymOrNil
         | ("eql", _) => TSymOrNil
         | ("equal", _) => TSymOrNil
         | ("equalp", _) => TSymOrNil
         | ("=", _) => TSymOrNil
         | ("/=", _) => TSymOrNil
         | ("<", _) => TSymOrNil
         | (">", _) => TSymOrNil
         | ("<=", _) => TSymOrNil
         | (">=", _) => TSymOrNil
         | ("zerop", _) => TSymOrNil
         | ("plusp", _) => TSymOrNil
         | ("minusp", _) => TSymOrNil
         | ("evenp", _) => TSymOrNil
         | ("oddp", _) => TSymOrNil
         | ("1+", [x]) =>
             (case tagOfExp (assigned, tEnv, x) of
                TDFloat => TDFloat
              | TSFloat => TSFloat
              | _ => TUnknown)
         | ("1-", [x]) =>
             (case tagOfExp (assigned, tEnv, x) of
                TDFloat => TDFloat
              | TSFloat => TSFloat
              | _ => TUnknown)
         | ("abs", [x]) =>
             (case tagOfExp (assigned, tEnv, x) of
                TDFloat => TDFloat
              | TSFloat => TSFloat
              | _ => TUnknown)
         | ("+", _ :: _) =>
             let
               val ts = List.map (fn a => tagOfExp (assigned, tEnv, a)) args
               fun allFloatOrFix allowS =
                 List.all (fn TFixnum => true | TDFloat => true | TSFloat => allowS | _ => false) ts
             in
               if List.exists (fn t => t = TDFloat) ts andalso allFloatOrFix true then TDFloat
               else if List.exists (fn t => t = TSFloat) ts andalso allFloatOrFix true then TSFloat
               else TUnknown
             end
         | ("-", _ :: _) =>
             let
               val ts = List.map (fn a => tagOfExp (assigned, tEnv, a)) args
               fun allFloatOrFix allowS =
                 List.all (fn TFixnum => true | TDFloat => true | TSFloat => allowS | _ => false) ts
             in
               if List.exists (fn t => t = TDFloat) ts andalso allFloatOrFix true then TDFloat
               else if List.exists (fn t => t = TSFloat) ts andalso allFloatOrFix true then TSFloat
               else TUnknown
             end
         | ("*", _ :: _) =>
             let
               val ts = List.map (fn a => tagOfExp (assigned, tEnv, a)) args
               fun allFloatOrFix allowS =
                 List.all (fn TFixnum => true | TDFloat => true | TSFloat => allowS | _ => false) ts
             in
               if List.exists (fn t => t = TDFloat) ts andalso allFloatOrFix true then TDFloat
               else if List.exists (fn t => t = TSFloat) ts andalso allFloatOrFix true then TSFloat
               else TUnknown
             end
         | ("/", _ :: _) =>
             let
               val ts = List.map (fn a => tagOfExp (assigned, tEnv, a)) args
               fun allFloatOrFix allowS =
                 List.all (fn TFixnum => true | TDFloat => true | TSFloat => allowS | _ => false) ts
             in
               if List.exists (fn t => t = TDFloat) ts andalso allFloatOrFix true then TDFloat
               else if List.exists (fn t => t = TSFloat) ts andalso allFloatOrFix true then TSFloat
               else TUnknown
             end
         | _ => TUnknown)
    | _ => TUnknown

  fun foldPredByTag (nm : string, t : val_tag) : bool option =
    case (nm, t) of
      ("null", TNil) => SOME true
    | ("null", TFixnum) => SOME false
    | ("null", TDFloat) => SOME false
    | ("null", TSFloat) => SOME false
    | ("null", TChar) => SOME false
    | ("null", TCons) => SOME false
    | ("null", TSym) => SOME false
    | ("null", TArr) => SOME false
    | ("null", TNonNil) => SOME false
    | ("not", TNil) => SOME true
    | ("not", TFixnum) => SOME false
    | ("not", TDFloat) => SOME false
    | ("not", TSFloat) => SOME false
    | ("not", TChar) => SOME false
    | ("not", TCons) => SOME false
    | ("not", TSym) => SOME false
    | ("not", TArr) => SOME false
    | ("not", TNonNil) => SOME false
    | ("consp", TCons) => SOME true
    | ("consp", TNil) => SOME false
    | ("consp", TFixnum) => SOME false
    | ("consp", TDFloat) => SOME false
    | ("consp", TSFloat) => SOME false
    | ("consp", TChar) => SOME false
    | ("consp", TSym) => SOME false
    | ("consp", TSymOrNil) => SOME false
    | ("consp", TArr) => SOME false
    | ("atom", TCons) => SOME false
    | ("atom", TNil) => SOME true
    | ("atom", TFixnum) => SOME true
    | ("atom", TDFloat) => SOME true
    | ("atom", TSFloat) => SOME true
    | ("atom", TChar) => SOME true
    | ("atom", TSym) => SOME true
    | ("atom", TSymOrNil) => SOME true
    | ("atom", TArr) => SOME true
    | ("listp", TCons) => SOME true
    | ("listp", TNil) => SOME true
    | ("listp", TFixnum) => SOME false
    | ("listp", TDFloat) => SOME false
    | ("listp", TSFloat) => SOME false
    | ("listp", TChar) => SOME false
    | ("listp", TSym) => SOME false
    | ("listp", TArr) => SOME false
    | ("symbolp", TNil) => SOME true
    | ("symbolp", TSym) => SOME true
    | ("symbolp", TSymOrNil) => SOME true
    | ("symbolp", TFixnum) => SOME false
    | ("symbolp", TDFloat) => SOME false
    | ("symbolp", TSFloat) => SOME false
    | ("symbolp", TChar) => SOME false
    | ("symbolp", TCons) => SOME false
    | ("symbolp", TArr) => SOME false
    | ("characterp", TChar) => SOME true
    | ("characterp", TFixnum) => SOME false
    | ("characterp", TDFloat) => SOME false
    | ("characterp", TSFloat) => SOME false
    | ("characterp", TCons) => SOME false
    | ("characterp", TNil) => SOME false
    | ("characterp", TSym) => SOME false
    | ("characterp", TSymOrNil) => SOME false
    | ("characterp", TArr) => SOME false
    | ("fixnump", TFixnum) => SOME true
    | ("fixnump", TDFloat) => SOME false
    | ("fixnump", TSFloat) => SOME false
    | ("fixnump", TChar) => SOME false
    | ("fixnump", TCons) => SOME false
    | ("fixnump", TNil) => SOME false
    | ("fixnump", TSym) => SOME false
    | ("fixnump", TSymOrNil) => SOME false
    | ("fixnump", TArr) => SOME false
    | ("integerp", TFixnum) => SOME true
    | ("integerp", TDFloat) => SOME false
    | ("integerp", TSFloat) => SOME false
    | ("integerp", TChar) => SOME false
    | ("integerp", TCons) => SOME false
    | ("integerp", TNil) => SOME false
    | ("integerp", TSym) => SOME false
    | ("integerp", TSymOrNil) => SOME false
    | ("integerp", TArr) => SOME false
    | ("numberp", TFixnum) => SOME true
    | ("numberp", TDFloat) => SOME true
    | ("numberp", TSFloat) => SOME true
    | ("numberp", TChar) => SOME false
    | ("numberp", TCons) => SOME false
    | ("numberp", TNil) => SOME false
    | ("numberp", TSym) => SOME false
    | ("numberp", TSymOrNil) => SOME false
    | ("numberp", TArr) => SOME false
    | _ => NONE

  fun refineIfTags (assigned : IntSet.set, tEnv : val_tag IntMap.map, cond : C.cl_exp)
      : val_tag IntMap.map * val_tag IntMap.map =
    let
      fun setTag (m, v, t) =
        if IntSet.member (assigned, v) then m else IntMap.insert (m, v, t)
      fun cur v = getOpt (IntMap.find (tEnv, v), TUnknown)
    in
      case cond of
        C.LexRef v =>
          (setTag (tEnv, v, refineTruthy (cur v)), setTag (tEnv, v, TNil))
      | C.PrimOp ("null", [C.LexRef v], _) =>
          (setTag (tEnv, v, TNil), setTag (tEnv, v, refineTruthy (cur v)))
      | C.PrimOp ("not", [C.LexRef v], _) =>
          (setTag (tEnv, v, TNil), setTag (tEnv, v, refineTruthy (cur v)))
      | C.PrimOp ("consp", [C.LexRef v], _) =>
          (setTag (tEnv, v, TCons), tEnv)
      | C.PrimOp ("atom", [C.LexRef v], _) =>
          (tEnv, setTag (tEnv, v, TCons))
      | C.PrimOp ("fixnump", [C.LexRef v], _) =>
          (setTag (tEnv, v, TFixnum), tEnv)
      | C.PrimOp ("characterp", [C.LexRef v], _) =>
          (setTag (tEnv, v, TChar), tEnv)
      | C.PrimOp ("symbolp", [C.LexRef v], _) =>
          (setTag (tEnv, v, case cur v of TNil => TNil | TSym => TSym | _ => TSymOrNil), tEnv)
      | _ => (tEnv, tEnv)
    end

  fun extractStaticFunName (C.Lit (C.CSym sr)) : C.fun_name option = SOME (C.FunSym sr)
    | extractStaticFunName (C.Lit (C.CCons (C.CSym {pkg, name = "SETF"}, C.CCons (C.CSym sr, C.CNil)))) =
        if isClPkg pkg then SOME (C.FunSetf sr) else NONE
    | extractStaticFunName _ = NONE

  fun funNameKey (C.FunSym {pkg = SOME p, name}) : string option = SOME ("F\000" ^ p ^ "\000" ^ name)
    | funNameKey (C.FunSetf {pkg = SOME p, name}) : string option = SOME ("S\000" ^ p ^ "\000" ^ name)
    | funNameKey _ = NONE

  fun expSize (limit : int, e : C.cl_exp) : int =
    let
      val n = ref 0
      fun inc () = n := !n + 1
      fun go e =
        if !n > limit then ()
        else
          (inc ();
           case e of
             C.Lit _ => ()
           | C.LexRef _ => ()
           | C.LexSet (_, r) => go r
           | C.SpecRef _ => ()
           | C.SpecSet (_, r) => go r
           | C.SpecBind (bs, b) => (List.app (go o #2) bs; go b)
           | C.Progv (s, v, b) => (go s; go v; go b)
           | C.FunRef _ => ()
           | C.Lam lam => goLam lam
           | C.App (f, args, _) => (go f; List.app go args)
           | C.MVCall (f, args, _) => (go f; List.app go args)
           | C.MVProg1 (f, rest) => (go f; List.app go rest)
           | C.Values es => List.app go es
           | C.If (c, t, f) => (go c; go t; go f)
           | C.Progn es => List.app go es
           | C.Let (bs, b) => (List.app (go o #2) bs; go b)
           | C.Labels (bs, b) => (List.app (goLam o #2) bs; go b)
           | C.Block {body, ...} => go body
           | C.ReturnFrom {value, ...} => go value
           | C.Tagbody {entry, segments, ...} => (go entry; List.app (go o #3) segments)
           | C.Go _ => ()
           | C.Catch (t, b, _) => (go t; go b)
           | C.Throw (t, v, _) => (go t; go v)
           | C.UnwindProtect (p, c, _) => (go p; go c)
           | C.LoadTimeValue _ => n := limit + 100
           | C.PrimOp (_, args, _) => List.app go args)
      and goLam ({spec, body, ...} : C.cl_lam) =
        (List.app (go o #init) (#opt spec);
         List.app (go o #init) (#key spec);
         List.app (go o #init) (#aux spec);
         go body)
    in
      go e; !n
    end

  fun lamHasFreeControl ({spec, body, ...} : C.cl_lam) : bool =
    let
      fun go (bs, ts, e) =
        case e of
          C.Lit _ => false
        | C.LexRef _ => false
        | C.LexSet (_, r) => go (bs, ts, r)
        | C.SpecRef _ => false
        | C.SpecSet (_, r) => go (bs, ts, r)
        | C.SpecBind (xs, b) => List.exists (fn (_, r) => go (bs, ts, r)) xs orelse go (bs, ts, b)
        | C.Progv (s, v, b) => go (bs, ts, s) orelse go (bs, ts, v) orelse go (bs, ts, b)
        | C.FunRef _ => false
        | C.Lam l => lamHasFreeControl l
        | C.App (f, args, _) => go (bs, ts, f) orelse List.exists (fn a => go (bs, ts, a)) args
        | C.MVCall (f, args, _) => go (bs, ts, f) orelse List.exists (fn a => go (bs, ts, a)) args
        | C.MVProg1 (f, rest) => go (bs, ts, f) orelse List.exists (fn a => go (bs, ts, a)) rest
        | C.Values es => List.exists (fn a => go (bs, ts, a)) es
        | C.If (c, t, f) => go (bs, ts, c) orelse go (bs, ts, t) orelse go (bs, ts, f)
        | C.Progn es => List.exists (fn a => go (bs, ts, a)) es
        | C.Let (xs, b) => List.exists (fn (_, r) => go (bs, ts, r)) xs orelse go (bs, ts, b)
        | C.Labels (xs, b) => List.exists (fn (_, l) => lamHasFreeControl l) xs orelse go (bs, ts, b)
        | C.Block {id, body = b, ...} => go (IntSet.add (bs, id), ts, b)
        | C.ReturnFrom {id, value, ...} => not (IntSet.member (bs, id)) orelse go (bs, ts, value)
        | C.Tagbody {id, entry, segments, ...} =>
            let val ts' = IntSet.add (ts, id) in
              go (bs, ts', entry) orelse List.exists (fn (_, _, b) => go (bs, ts', b)) segments
            end
        | C.Go {tagbodyId, ...} => not (IntSet.member (ts, tagbodyId))
        | C.Catch (t, b, _) => go (bs, ts, t) orelse go (bs, ts, b)
        | C.Throw (t, v, _) => go (bs, ts, t) orelse go (bs, ts, v)
        | C.UnwindProtect (p, c, _) => go (bs, ts, p) orelse go (bs, ts, c)
        | C.LoadTimeValue _ => true
        | C.PrimOp (_, args, _) => List.exists (fn a => go (bs, ts, a)) args
    in
      List.exists (fn {init, ...} => go (IntSet.empty, IntSet.empty, init)) (#opt spec)
      orelse List.exists (fn {init, ...} => go (IntSet.empty, IntSet.empty, init)) (#key spec)
      orelse List.exists (fn {init, ...} => go (IntSet.empty, IntSet.empty, init)) (#aux spec)
      orelse go (IntSet.empty, IntSet.empty, body)
    end

  fun hasLoadTimeValue (e : C.cl_exp) : bool =
    case e of
      C.LoadTimeValue _ => true
    | C.Lit _ => false
    | C.LexRef _ => false
    | C.LexSet (_, r) => hasLoadTimeValue r
    | C.SpecRef _ => false
    | C.SpecSet (_, r) => hasLoadTimeValue r
    | C.SpecBind (bs, b) => List.exists (hasLoadTimeValue o #2) bs orelse hasLoadTimeValue b
    | C.Progv (s, v, b) => hasLoadTimeValue s orelse hasLoadTimeValue v orelse hasLoadTimeValue b
    | C.FunRef _ => false
    | C.Lam {spec, body, ...} =>
        List.exists (hasLoadTimeValue o #init) (#opt spec)
        orelse List.exists (hasLoadTimeValue o #init) (#key spec)
        orelse List.exists (hasLoadTimeValue o #init) (#aux spec)
        orelse hasLoadTimeValue body
    | C.App (f, args, _) => hasLoadTimeValue f orelse List.exists hasLoadTimeValue args
    | C.MVCall (f, args, _) => hasLoadTimeValue f orelse List.exists hasLoadTimeValue args
    | C.MVProg1 (f, rest) => hasLoadTimeValue f orelse List.exists hasLoadTimeValue rest
    | C.Values es => List.exists hasLoadTimeValue es
    | C.If (c, t, f) => hasLoadTimeValue c orelse hasLoadTimeValue t orelse hasLoadTimeValue f
    | C.Progn es => List.exists hasLoadTimeValue es
    | C.Let (bs, b) => List.exists (hasLoadTimeValue o #2) bs orelse hasLoadTimeValue b
    | C.Labels (bs, b) =>
        List.exists (fn (_, {body, ...}) => hasLoadTimeValue body) bs orelse hasLoadTimeValue b
    | C.Block {body, ...} => hasLoadTimeValue body
    | C.ReturnFrom {value, ...} => hasLoadTimeValue value
    | C.Tagbody {entry, segments, ...} =>
        hasLoadTimeValue entry orelse List.exists (hasLoadTimeValue o #3) segments
    | C.Go _ => false
    | C.Catch (t, b, _) => hasLoadTimeValue t orelse hasLoadTimeValue b
    | C.Throw (t, v, _) => hasLoadTimeValue t orelse hasLoadTimeValue v
    | C.UnwindProtect (p, c, _) => hasLoadTimeValue p orelse hasLoadTimeValue c
    | C.PrimOp (_, args, _) => List.exists hasLoadTimeValue args

  fun freshenInlineLam (fresh : unit -> int, assignedRef : IntSet.set ref, lam : C.cl_lam) : C.cl_lam =
    let
      fun lookup (m, k) = case IntMap.find (m, k) of SOME v => v | NONE => k
      fun freshVarCopy oldV =
        let val v' = fresh () in
          if IntSet.member (!assignedRef, oldV) then
            assignedRef := IntSet.add (!assignedRef, v')
          else ();
          v'
        end
      fun bindVars (m, vs) =
        let
          val (m', revVs) =
            List.foldl (fn (v, (accM, accVs)) =>
              let val v' = freshVarCopy v in
                (IntMap.insert (accM, v, v'), v' :: accVs)
              end) (m, []) vs
        in
          (m', List.rev revVs)
        end
      fun goLam (vEnv, bEnv, tEnv, {id = _, name, spec, body, span} : C.cl_lam) : C.cl_lam =
        let
          val id' = fresh ()
          val (vEnv1, req') = bindVars (vEnv, #req spec)
          fun doOpt ({var, init, suppliedP} : C.opt_param, (m, acc)) =
            let
              val init' = go (m, bEnv, tEnv, init)
              val v' = freshVarCopy var
              val m1 = IntMap.insert (m, var, v')
              val (sp', m2) =
                case suppliedP of
                  NONE => (NONE, m1)
                | SOME sp => let val s' = freshVarCopy sp in (SOME s', IntMap.insert (m1, sp, s')) end
            in
              (m2, {var = v', init = init', suppliedP = sp'} :: acc)
            end
          val (vEnv2, revOpt) = List.foldl doOpt (vEnv1, []) (#opt spec)
          val (rest', vEnv3) =
            case #rest spec of
              NONE => (NONE, vEnv2)
            | SOME r => let val r' = freshVarCopy r in (SOME r', IntMap.insert (vEnv2, r, r')) end
          fun doKey ({key, var, init, suppliedP} : C.key_param, (m, acc)) =
            let
              val init' = go (m, bEnv, tEnv, init)
              val v' = freshVarCopy var
              val m1 = IntMap.insert (m, var, v')
              val (sp', m2) =
                case suppliedP of
                  NONE => (NONE, m1)
                | SOME sp => let val s' = freshVarCopy sp in (SOME s', IntMap.insert (m1, sp, s')) end
            in
              (m2, {key = key, var = v', init = init', suppliedP = sp'} :: acc)
            end
          val (vEnv4, revKey) = List.foldl doKey (vEnv3, []) (#key spec)
          fun doAux ({var, init} : C.aux_param, (m, acc)) =
            let
              val init' = go (m, bEnv, tEnv, init)
              val v' = freshVarCopy var
            in
              (IntMap.insert (m, var, v'), {var = v', init = init'} :: acc)
            end
          val (vEnv5, revAux) = List.foldl doAux (vEnv4, []) (#aux spec)
        in
          {
            id = id',
            name = name,
            spec = {
              req = req',
              opt = List.rev revOpt,
              rest = rest',
              key = List.rev revKey,
              allowOtherKeys = #allowOtherKeys spec,
              aux = List.rev revAux
            },
            body = go (vEnv5, bEnv, tEnv, body),
            span = span
          }
        end
      and go (vEnv, bEnv, tEnv, e) =
        case e of
          C.Lit _ => e
        | C.LexRef v => C.LexRef (lookup (vEnv, v))
        | C.LexSet (v, r) => C.LexSet (lookup (vEnv, v), go (vEnv, bEnv, tEnv, r))
        | C.SpecRef _ => e
        | C.SpecSet (sr, r) => C.SpecSet (sr, go (vEnv, bEnv, tEnv, r))
        | C.SpecBind (bs, b) =>
            C.SpecBind (List.map (fn (sr, r) => (sr, go (vEnv, bEnv, tEnv, r))) bs, go (vEnv, bEnv, tEnv, b))
        | C.Progv (s, v, b) => C.Progv (go (vEnv, bEnv, tEnv, s), go (vEnv, bEnv, tEnv, v), go (vEnv, bEnv, tEnv, b))
        | C.FunRef _ => e
        | C.Lam l => C.Lam (goLam (vEnv, bEnv, tEnv, l))
        | C.App (f, args, sp) =>
            C.App (go (vEnv, bEnv, tEnv, f), List.map (fn a => go (vEnv, bEnv, tEnv, a)) args, sp)
        | C.MVCall (f, args, sp) =>
            C.MVCall (go (vEnv, bEnv, tEnv, f), List.map (fn a => go (vEnv, bEnv, tEnv, a)) args, sp)
        | C.MVProg1 (f, rest) =>
            C.MVProg1 (go (vEnv, bEnv, tEnv, f), List.map (fn a => go (vEnv, bEnv, tEnv, a)) rest)
        | C.Values es => C.Values (List.map (fn a => go (vEnv, bEnv, tEnv, a)) es)
        | C.If (c, t, f) =>
            C.If (go (vEnv, bEnv, tEnv, c), go (vEnv, bEnv, tEnv, t), go (vEnv, bEnv, tEnv, f))
        | C.Progn es => C.Progn (List.map (fn a => go (vEnv, bEnv, tEnv, a)) es)
        | C.Let (bs, b) =>
            let
              val rhss' = List.map (fn (_, r) => go (vEnv, bEnv, tEnv, r)) bs
              val (vEnv', vs') = bindVars (vEnv, List.map #1 bs)
            in
              C.Let (ListPair.zip (vs', rhss'), go (vEnv', bEnv, tEnv, b))
            end
        | C.Labels (bs, b) =>
            let
              val (vEnv', vs') = bindVars (vEnv, List.map #1 bs)
              val lams' = List.map (fn (_, l) => goLam (vEnv', bEnv, tEnv, l)) bs
            in
              C.Labels (ListPair.zip (vs', lams'), go (vEnv', bEnv, tEnv, b))
            end
        | C.Block {id, name, escapes, body, span} =>
            let
              val id' = fresh ()
              val bEnv' = IntMap.insert (bEnv, id, id')
            in
              C.Block {id = id', name = name, escapes = escapes, body = go (vEnv, bEnv', tEnv, body), span = span}
            end
        | C.ReturnFrom {id, value, span} =>
            C.ReturnFrom {id = lookup (bEnv, id), value = go (vEnv, bEnv, tEnv, value), span = span}
        | C.Tagbody {id, escapes, entry, segments, span} =>
            let
              val id' = fresh ()
              val tEnv' = IntMap.insert (tEnv, id, id')
            in
              C.Tagbody {
                id = id',
                escapes = escapes,
                entry = go (vEnv, bEnv, tEnv', entry),
                segments = List.map (fn (sid, lbl, b) => (sid, lbl, go (vEnv, bEnv, tEnv', b))) segments,
                span = span
              }
            end
        | C.Go {tagbodyId, segId, span} =>
            C.Go {tagbodyId = lookup (tEnv, tagbodyId), segId = segId, span = span}
        | C.Catch (t, b, sp) => C.Catch (go (vEnv, bEnv, tEnv, t), go (vEnv, bEnv, tEnv, b), sp)
        | C.Throw (t, v, sp) => C.Throw (go (vEnv, bEnv, tEnv, t), go (vEnv, bEnv, tEnv, v), sp)
        | C.UnwindProtect (p, c, sp) =>
            C.UnwindProtect (go (vEnv, bEnv, tEnv, p), go (vEnv, bEnv, tEnv, c), sp)
        | C.LoadTimeValue _ => raise Fail "freshenInlineLam: unexpected LoadTimeValue"
        | C.PrimOp (nm, args, sp) =>
            C.PrimOp (nm, List.map (fn a => go (vEnv, bEnv, tEnv, a)) args, sp)
    in
      goLam (IntMap.empty, IntMap.empty, IntMap.empty, lam)
    end

  fun countLocalUses (targets : IntSet.set, es : C.cl_exp list) : (int * int) IntMap.map =
    let
      val refs = ref IntMap.empty
      val apps = ref IntMap.empty
      fun bump (m, k) = m := IntMap.insert (!m, k, getOpt (IntMap.find (!m, k), 0) + 1)
      fun walkLam ({spec, body, ...} : C.cl_lam) =
        (List.app (walk o #init) (#opt spec);
         List.app (walk o #init) (#key spec);
         List.app (walk o #init) (#aux spec);
         walk body)
      and walk e =
        case e of
          C.Lit _ => ()
        | C.LexRef v => if IntSet.member (targets, v) then bump (refs, v) else ()
        | C.LexSet (v, r) => (if IntSet.member (targets, v) then bump (refs, v) else (); walk r)
        | C.SpecRef _ => ()
        | C.SpecSet (_, r) => walk r
        | C.SpecBind (bs, b) => (List.app (walk o #2) bs; walk b)
        | C.Progv (s, v, b) => (walk s; walk v; walk b)
        | C.FunRef _ => ()
        | C.Lam l => walkLam l
        | C.App (C.LexRef v, args, _) =>
            (if IntSet.member (targets, v) then (bump (refs, v); bump (apps, v)) else ();
             List.app walk args)
        | C.App (f, args, _) => (walk f; List.app walk args)
        | C.MVCall (f, args, _) => (walk f; List.app walk args)
        | C.MVProg1 (f, rest) => (walk f; List.app walk rest)
        | C.Values es => List.app walk es
        | C.If (c, t, f) => (walk c; walk t; walk f)
        | C.Progn xs => List.app walk xs
        | C.Let (bs, b) => (List.app (walk o #2) bs; walk b)
        | C.Labels (bs, b) => (List.app (walkLam o #2) bs; walk b)
        | C.Block {body, ...} => walk body
        | C.ReturnFrom {value, ...} => walk value
        | C.Tagbody {entry, segments, ...} => (walk entry; List.app (walk o #3) segments)
        | C.Go _ => ()
        | C.Catch (t, b, _) => (walk t; walk b)
        | C.Throw (t, v, _) => (walk t; walk v)
        | C.UnwindProtect (p, c, _) => (walk p; walk c)
        | C.LoadTimeValue _ => ()
        | C.PrimOp (_, args, _) => List.app walk args
    in
      List.app walk es;
      IntSet.foldl (fn (v, acc) =>
        IntMap.insert (acc, v, (getOpt (IntMap.find (!refs, v), 0),
                                getOpt (IntMap.find (!apps, v), 0))))
        IntMap.empty targets
    end

  fun hasLoopOrLabels (e : C.cl_exp) : bool =
    case e of
      C.Lit _ => false
    | C.LexRef _ => false
    | C.LexSet (_, r) => hasLoopOrLabels r
    | C.SpecRef _ => false
    | C.SpecSet (_, r) => hasLoopOrLabels r
    | C.SpecBind (bs, b) => List.exists (hasLoopOrLabels o #2) bs orelse hasLoopOrLabels b
    | C.Progv (s, v, b) => hasLoopOrLabels s orelse hasLoopOrLabels v orelse hasLoopOrLabels b
    | C.FunRef _ => false
    | C.Tagbody _ => true
    | C.Labels _ => true
    | C.Lam _ => true
    | C.Let (bs, b) => List.exists (hasLoopOrLabels o #2) bs orelse hasLoopOrLabels b
    | C.Progn es => List.exists hasLoopOrLabels es
    | C.If (c, t, f) => hasLoopOrLabels c orelse hasLoopOrLabels t orelse hasLoopOrLabels f
    | C.App (f, args, _) => hasLoopOrLabels f orelse List.exists hasLoopOrLabels args
    | C.MVCall (f, args, _) => hasLoopOrLabels f orelse List.exists hasLoopOrLabels args
    | C.MVProg1 (f, rest) => hasLoopOrLabels f orelse List.exists hasLoopOrLabels rest
    | C.Values es => List.exists hasLoopOrLabels es
    | C.PrimOp (_, args, _) => List.exists hasLoopOrLabels args
    | C.Block {body, ...} => hasLoopOrLabels body
    | C.ReturnFrom {value, ...} => hasLoopOrLabels value
    | C.Go _ => false
    | C.Catch (t, b, _) => hasLoopOrLabels t orelse hasLoopOrLabels b
    | C.Throw (t, v, _) => hasLoopOrLabels t orelse hasLoopOrLabels v
    | C.UnwindProtect (p, c, _) => hasLoopOrLabels p orelse hasLoopOrLabels c
    | C.LoadTimeValue _ => false

  fun collectTopInlines (wholeMode : bool, userDynMut : bool, exp : C.cl_exp) : C.cl_lam StringMap.map =
    let
      val defCounts = ref StringMap.empty
      val defLams = ref StringMap.empty
      val disqualified = ref StringSet.empty
      val hasDynamicFunMut = ref userDynMut
      val fnRefs = ref StringMap.empty
      val fnApps = ref StringMap.empty
      fun incStr (m, k) = m := StringMap.insert (!m, k, getOpt (StringMap.find (!m, k), 0) + 1)
      fun disqNm nmExp =
        case extractStaticFunName nmExp of
          SOME fnName =>
            (case funNameKey fnName of
               SOME k => disqualified := StringSet.add (!disqualified, k)
             | NONE => if wholeMode then () else hasDynamicFunMut := true)
        | NONE => if wholeMode then () else hasDynamicFunMut := true
      fun recordTopDef (nmExp, lam) =
        case extractStaticFunName nmExp of
          SOME fnName =>
            (case funNameKey fnName of
               SOME k =>
                 (incStr (defCounts, k);
                  if StringMap.find (!defCounts, k) = SOME 1 then
                    defLams := StringMap.insert (!defLams, k, lam)
                  else
                    disqualified := StringSet.add (!disqualified, k))
             | NONE => if wholeMode then () else hasDynamicFunMut := true)
        | NONE => if wholeMode then () else hasDynamicFunMut := true
      fun scanExp (isTopSpine : bool, e : C.cl_exp) : unit =
        case e of
          C.Lit _ => ()
        | C.LexRef _ => ()
        | C.LexSet (_, r) => scanExp (false, r)
        | C.SpecRef _ => ()
        | C.SpecSet (_, r) => scanExp (false, r)
        | C.SpecBind (bs, b) => (List.app (fn (_, r) => scanExp (false, r)) bs; scanExp (false, b))
        | C.Progv (s, v, b) => (scanExp (false, s); scanExp (false, v); scanExp (false, b))
        | C.FunRef fnName =>
            (case funNameKey fnName of SOME k => incStr (fnRefs, k) | NONE => ())
        | C.Lam l => scanLam l
        | C.App (C.FunRef fnName, args, _) =>
            ((case funNameKey fnName of
                SOME k => (incStr (fnRefs, k); incStr (fnApps, k))
              | NONE => ());
             List.app (fn a => scanExp (false, a)) args)
        | C.App (f, args, _) =>
            (scanExp (false, f); List.app (fn a => scanExp (false, a)) args)
        | C.MVCall (f, args, _) =>
            (scanExp (false, f); List.app (fn a => scanExp (false, a)) args)
        | C.MVProg1 (f, rest) =>
            (scanExp (false, f); List.app (fn a => scanExp (false, a)) rest)
        | C.Values es => List.app (fn a => scanExp (false, a)) es
        | C.If (c, t, f) => (scanExp (false, c); scanExp (false, t); scanExp (false, f))
        | C.Progn es => List.app (fn a => scanExp (isTopSpine, a)) es
        | C.Let (bs, b) =>
            (List.app (fn (_, r) => scanExp (false, r)) bs; scanExp (false, b))
        | C.Labels (bs, b) => (List.app (scanLam o #2) bs; scanExp (false, b))
        | C.Block {body, ...} => scanExp (false, body)
        | C.ReturnFrom {value, ...} => scanExp (false, value)
        | C.Tagbody {entry, segments, ...} =>
            (scanExp (false, entry); List.app (fn (_, _, b) => scanExp (false, b)) segments)
        | C.Go _ => ()
        | C.Catch (t, b, _) => (scanExp (false, t); scanExp (false, b))
        | C.Throw (t, v, _) => (scanExp (false, t); scanExp (false, v))
        | C.UnwindProtect (p, c, _) => (scanExp (false, p); scanExp (false, c))
        | C.LoadTimeValue {form, ...} => scanExp (false, form)
        | C.PrimOp ("$defun", [nmExp, rhs], _) =>
            (case (isTopSpine, rhs) of
               (true, C.Lam lam) => (recordTopDef (nmExp, lam); scanLam lam)
             | (_, C.Lam lam) => (disqNm nmExp; scanLam lam)
             | _ => (disqNm nmExp; scanExp (false, rhs));
             scanExp (false, nmExp))
        | C.PrimOp ("$set-fdefinition", [nmExp, rhs], _) =>
            (disqNm nmExp; scanExp (false, nmExp); scanExp (false, rhs))
        | C.PrimOp ("$fmakunbound", [nmExp], _) =>
            (disqNm nmExp; scanExp (false, nmExp))
        | C.PrimOp ("$register-macro", [nmExp, rhs], _) =>
            (disqNm nmExp; scanExp (false, nmExp); scanExp (false, rhs))
        | C.PrimOp ("$proclaim-notinline", [nmExp], _) =>
            (disqNm nmExp; scanExp (false, nmExp))
        | C.PrimOp (_, args, _) => List.app (fn a => scanExp (false, a)) args
      and scanLam ({spec, body, ...} : C.cl_lam) =
        (List.app (fn {init, ...} => scanExp (false, init)) (#opt spec);
         List.app (fn {init, ...} => scanExp (false, init)) (#key spec);
         List.app (fn {init, ...} => scanExp (false, init)) (#aux spec);
         scanExp (false, body))
      fun edgesOfLam ({spec, body, ...} : C.cl_lam) : StringSet.set =
        let
          val s = ref StringSet.empty
          fun walkLam l =
            (List.app (walk o #init) (#opt (#spec l));
             List.app (walk o #init) (#key (#spec l));
             List.app (walk o #init) (#aux (#spec l));
             walk (#body l))
          and walk e =
            case e of
              C.Lit _ => ()
            | C.LexRef _ => ()
            | C.LexSet (_, r) => walk r
            | C.SpecRef _ => ()
            | C.SpecSet (_, r) => walk r
            | C.SpecBind (bs, b) => (List.app (walk o #2) bs; walk b)
            | C.Progv (a, b, c) => (walk a; walk b; walk c)
            | C.FunRef fnName =>
                (case funNameKey fnName of
                   SOME k => s := StringSet.add (!s, k)
                 | NONE => ())
            | C.Lam l => walkLam l
            | C.App (f, args, _) => (walk f; List.app walk args)
            | C.MVCall (f, args, _) => (walk f; List.app walk args)
            | C.MVProg1 (f, rest) => (walk f; List.app walk rest)
            | C.Values es => List.app walk es
            | C.If (c, t, f) => (walk c; walk t; walk f)
            | C.Progn es => List.app walk es
            | C.Let (bs, b) => (List.app (walk o #2) bs; walk b)
            | C.Labels (bs, b) => (List.app (walkLam o #2) bs; walk b)
            | C.Block {body, ...} => walk body
            | C.ReturnFrom {value, ...} => walk value
            | C.Tagbody {entry, segments, ...} => (walk entry; List.app (walk o #3) segments)
            | C.Go _ => ()
            | C.Catch (t, b, _) => (walk t; walk b)
            | C.Throw (t, v, _) => (walk t; walk v)
            | C.UnwindProtect (p, c, _) => (walk p; walk c)
            | C.LoadTimeValue _ => ()
            | C.PrimOp (_, args, _) => List.app walk args
        in
          List.app (walk o #init) (#opt spec);
          List.app (walk o #init) (#key spec);
          List.app (walk o #init) (#aux spec);
          walk body;
          !s
        end
      val () = scanExp (true, exp)
      val edgeMap : StringSet.set StringMap.map = StringMap.map edgesOfLam (!defLams)
      fun canReach (start : string, target : string) : bool =
        let
          val visited = ref StringSet.empty
          fun dfs cur =
            let val nexts = getOpt (StringMap.find (edgeMap, cur), StringSet.empty) in
              StringSet.exists (fn nb =>
                if nb = target then true
                else if StringSet.member (!visited, nb) then false
                else (visited := StringSet.add (!visited, nb); dfs nb)) nexts
            end
        in
          dfs start
        end
    in
      if !hasDynamicFunMut then StringMap.empty
      else
        StringMap.foldli (fn (k, lam, acc) =>
        let
          val cnt = getOpt (StringMap.find (!defCounts, k), 0)
          val refs = getOpt (StringMap.find (!fnRefs, k), 0)
          val apps = getOpt (StringMap.find (!fnApps, k), 0)
          val sz = expSize (101, #body lam)
          val eligible =
            cnt = 1
            andalso not (StringSet.member (!disqualified, k))
            andalso isSimpleFixedSpec (#spec lam)
            andalso IntSet.isEmpty (C.freeVars (C.Lam lam))
            andalso not (lamHasFreeControl lam)
            andalso not (hasLoadTimeValue (#body lam))
            andalso not (hasLoopOrLabels (#body lam))
            andalso not (canReach (k, k))
            andalso (sz <= 18 orelse (apps = 1 andalso refs = 1 andalso sz <= 48))
        in
          if eligible then StringMap.insert (acc, k, lam) else acc
        end) StringMap.empty (!defLams)
    end

  fun simplifyOnce (opts : options, nextStamp : int ref, assignedRef : IntSet.set ref,
                    inlineBudget : int ref, allowTopInline : bool, wholeMode : bool,
                    userDynMut : bool, exp : C.cl_exp) : C.cl_exp * bool =
    let
      val changed = ref false
      fun mark () = changed := true
      fun fresh () = let val s = !nextStamp in nextStamp := s + 1; s end
      val topInlines =
        if #betaReduce opts andalso allowTopInline andalso !inlineBudget > 0 then
          collectTopInlines (wholeMode, userDynMut, exp)
        else StringMap.empty
      val topActive : C.cl_lam StringMap.map ref = ref StringMap.empty

      fun goLam (env : subst_val IntMap.map, tagEnv : val_tag IntMap.map,
                 funEnv : C.cl_lam IntMap.map, inlineVars : IntSet.set, inlineNames : StringSet.set,
                 {id, name, spec, body, span} : C.cl_lam) : C.cl_lam =
        {
          id = id,
          name = name,
          spec = {
            req = #req spec,
            opt = List.map (fn {var, init, suppliedP} =>
                    {var = var, init = go (env, tagEnv, funEnv, inlineVars, inlineNames, false, init), suppliedP = suppliedP})
                    (#opt spec),
            rest = #rest spec,
            key = List.map (fn {key, var, init, suppliedP} =>
                    {key = key, var = var, init = go (env, tagEnv, funEnv, inlineVars, inlineNames, false, init), suppliedP = suppliedP})
                    (#key spec),
            allowOtherKeys = #allowOtherKeys spec,
            aux = List.map (fn {var, init} =>
                    {var = var, init = go (env, tagEnv, funEnv, inlineVars, inlineNames, false, init)})
                    (#aux spec)
          },
          body = go (env, tagEnv, funEnv, inlineVars, inlineNames, false, body),
          span = span
        }

      and tryInlineLam (env, tagEnv, funEnv, inlineVars, inlineNames, lam : C.cl_lam, args : C.cl_exp list) : C.cl_exp =
        let
          val freshLam = freshenInlineLam (fresh, assignedRef, lam)
          val body0 =
            if null (#req (#spec freshLam)) then #body freshLam
            else C.Let (ListPair.zip (#req (#spec freshLam), args), #body freshLam)
        in
          mark ();
          go (env, tagEnv, funEnv, inlineVars, inlineNames, false, body0)
        end

      and go (env : subst_val IntMap.map, tagEnv : val_tag IntMap.map,
              funEnv : C.cl_lam IntMap.map, inlineVars : IntSet.set, inlineNames : StringSet.set,
              topSpine : bool, e : C.cl_exp) : C.cl_exp =
        case e of
          C.Lit _ => e
        | C.LexRef v =>
            (case IntMap.find (env, v) of
               SOME (SVVar v') => (mark (); C.LexRef v')
             | SOME (SVLit d) => (mark (); C.Lit d)
             | NONE => e)
        | C.LexSet (v, rhs) =>
            let val rhs' = go (env, tagEnv, funEnv, inlineVars, inlineNames, false, rhs) in
              if #pruneDeadCont opts andalso isDivergingExp rhs' then (mark (); rhs')
              else C.LexSet (v, rhs')
            end
        | C.SpecRef _ => e
        | C.SpecSet (sr, rhs) =>
            let val rhs' = go (env, tagEnv, funEnv, inlineVars, inlineNames, false, rhs) in
              if #pruneDeadCont opts andalso isDivergingExp rhs' then (mark (); rhs')
              else C.SpecSet (sr, rhs')
            end
        | C.SpecBind (bs, body) =>
            let
              val bs' = List.map (fn (sr, r) => (sr, go (env, tagEnv, funEnv, inlineVars, inlineNames, false, r))) bs
              val body' = go (env, tagEnv, funEnv, inlineVars, inlineNames, false, body)
            in
              if null bs' then (mark (); body')
              else C.SpecBind (bs', body')
            end
        | C.Progv (s, v, body) =>
            C.Progv (go (env, tagEnv, funEnv, inlineVars, inlineNames, false, s),
                     go (env, tagEnv, funEnv, inlineVars, inlineNames, false, v),
                     go (env, tagEnv, funEnv, inlineVars, inlineNames, false, body))
        | C.FunRef _ => e
        | C.Lam lam => C.Lam (goLam (env, tagEnv, funEnv, inlineVars, inlineNames, lam))
        | C.App (f, args, sp) =>
            let
              val origFunRefOpt =
                case f of
                  C.FunRef fnName => SOME fnName
                | _ => NONE
              val origLexRefOpt =
                case f of
                  C.LexRef v => SOME v
                | _ => NONE
              val f' = go (env, tagEnv, funEnv, inlineVars, inlineNames, false, f)
              val args' = List.map (fn a => go (env, tagEnv, funEnv, inlineVars, inlineNames, false, a)) args
            in
              if #pruneDeadCont opts andalso isDivergingExp f' then (mark (); f')
              else
                let
                  fun pruneArgs ([], acc) = (List.rev acc, NONE)
                    | pruneArgs (a :: rest, acc) =
                        if #pruneDeadCont opts andalso isDivergingExp a then
                          (List.rev (a :: acc), SOME ())
                        else
                          pruneArgs (rest, a :: acc)
                  val (keptArgs, divOpt) = pruneArgs (args', [])
                in
                  case divOpt of
                    SOME () => (mark (); mkProgn (f' :: keptArgs))
                  | NONE =>
                      let
                        val foldedCallOpt =
                          if #foldConstants opts then
                            case (f', args') of
                              (C.FunRef (C.FunSym {pkg, name}), [_, _]) =>
                                if isClPkg pkg andalso name = "EQ" then foldPrimOp ("eq", args')
                                else if isClPkg pkg andalso name = "EQL" then foldPrimOp ("eql", args')
                                else NONE
                            | _ => NONE
                          else NONE
                      in
                        case foldedCallOpt of
                          SOME folded => (mark (); folded)
                        | NONE =>
                            if #betaReduce opts then
                              case f' of
                                C.Lam {spec, body, ...} =>
                                  if isSimpleFixedSpec spec andalso List.length (#req spec) = List.length args' then
                                    (mark ();
                                     if null (#req spec) then body
                                     else C.Let (ListPair.zip (#req spec, args'), body))
                                  else C.App (f', args', sp)
                              | C.LexRef v =>
                                  (case IntMap.find (funEnv, v) of
                                     SOME lam =>
                                       if not (IntSet.member (inlineVars, v))
                                          andalso !inlineBudget > 0
                                          andalso List.length (#req (#spec lam)) = List.length args'
                                       then
                                         (inlineBudget := !inlineBudget - 1;
                                          tryInlineLam (env, tagEnv, funEnv, IntSet.add (inlineVars, v),
                                                        inlineNames, lam, args'))
                                       else C.App (f', args', sp)
                                   | NONE => C.App (f', args', sp))
                              | C.FunRef fnName =>
                                  (case funNameKey fnName of
                                     SOME k =>
                                       (case StringMap.find (!topActive, k) of
                                          SOME lam =>
                                            if not (StringSet.member (inlineNames, k))
                                               andalso !inlineBudget > 0
                                               andalso List.length (#req (#spec lam)) = List.length args'
                                            then
                                              (inlineBudget := !inlineBudget - 1;
                                               tryInlineLam (env, tagEnv, funEnv, inlineVars,
                                                             StringSet.add (inlineNames, k), lam, args'))
                                            else C.App (f', args', sp)
                                        | NONE => C.App (f', args', sp))
                                   | NONE => C.App (f', args', sp))
                              | _ =>
                                  (case origLexRefOpt of
                                     SOME _ => C.App (f', args', sp)
                                   | NONE => (ignore origFunRefOpt; C.App (f', args', sp)))
                            else
                              C.App (f', args', sp)
                      end
                end
            end
        | C.MVCall (f, args, sp) =>
            let
              val f' = go (env, tagEnv, funEnv, inlineVars, inlineNames, false, f)
              val args' = List.map (fn a => go (env, tagEnv, funEnv, inlineVars, inlineNames, false, a)) args
            in
              if #fuseMV opts then
                case flattenMVArgs args' of
                  SOME flatArgs =>
                    (mark ();
                     go (env, tagEnv, funEnv, inlineVars, inlineNames, false, C.App (f', flatArgs, sp)))
                | NONE => C.MVCall (f', args', sp)
              else
                C.MVCall (f', args', sp)
            end
        | C.MVProg1 (first, rest) =>
            let
              val first' = go (env, tagEnv, funEnv, inlineVars, inlineNames, false, first)
              val rest' = List.map (fn a => go (env, tagEnv, funEnv, inlineVars, inlineNames, false, a)) rest
            in
              if #fuseMV opts andalso null rest' then (mark (); first')
              else if #fuseMV opts andalso isSingleValueExp first' then
                let val tmp = fresh () in
                  mark ();
                  C.Let ([(tmp, first')], mkProgn (rest' @ [C.LexRef tmp]))
                end
              else
                C.MVProg1 (first', rest')
            end
        | C.Values es =>
            let val es' = List.map (fn a => go (env, tagEnv, funEnv, inlineVars, inlineNames, false, a)) es in
              if #pruneDeadCont opts then
                let
                  fun prune ([], acc) = C.Values (List.rev acc)
                    | prune (x :: xs, acc) =
                        if isDivergingExp x then (mark (); mkProgn (List.rev (x :: acc)))
                        else prune (xs, x :: acc)
                in
                  prune (es', [])
                end
              else C.Values es'
            end
        | C.If (c, t, f) =>
            let val c' = go (env, tagEnv, funEnv, inlineVars, inlineNames, false, c) in
              if #pruneDeadCont opts andalso isDivergingExp c' then (mark (); c')
              else if #foldConstants opts then
                let
                  val cTag = tagOfExp (!assignedRef, tagEnv, c')
                  fun invertNot (C.PrimOp ("not", [inner], _)) = SOME inner
                    | invertNot (C.PrimOp ("null", [inner], _)) = SOME inner
                    | invertNot _ = NONE
                in
                  case c' of
                    C.Lit C.CNil => (mark (); go (env, tagEnv, funEnv, inlineVars, inlineNames, false, f))
                  | C.Lit _ => (mark (); go (env, tagEnv, funEnv, inlineVars, inlineNames, false, t))
                  | C.Lam _ => (mark (); go (env, tagEnv, funEnv, inlineVars, inlineNames, false, t))
                  | _ =>
                      (case cTag of
                         TNil =>
                           if isPureExp c' then (mark (); go (env, tagEnv, funEnv, inlineVars, inlineNames, false, f))
                           else (mark (); mkProgn [c', go (env, tagEnv, funEnv, inlineVars, inlineNames, false, f)])
                       | TFixnum =>
                           if isPureExp c' then (mark (); go (env, tagEnv, funEnv, inlineVars, inlineNames, false, t))
                           else (mark (); mkProgn [c', go (env, tagEnv, funEnv, inlineVars, inlineNames, false, t)])
                       | TDFloat =>
                           if isPureExp c' then (mark (); go (env, tagEnv, funEnv, inlineVars, inlineNames, false, t))
                           else (mark (); mkProgn [c', go (env, tagEnv, funEnv, inlineVars, inlineNames, false, t)])
                       | TSFloat =>
                           if isPureExp c' then (mark (); go (env, tagEnv, funEnv, inlineVars, inlineNames, false, t))
                           else (mark (); mkProgn [c', go (env, tagEnv, funEnv, inlineVars, inlineNames, false, t)])
                       | TChar =>
                           if isPureExp c' then (mark (); go (env, tagEnv, funEnv, inlineVars, inlineNames, false, t))
                           else (mark (); mkProgn [c', go (env, tagEnv, funEnv, inlineVars, inlineNames, false, t)])
                       | TCons =>
                           if isPureExp c' then (mark (); go (env, tagEnv, funEnv, inlineVars, inlineNames, false, t))
                           else (mark (); mkProgn [c', go (env, tagEnv, funEnv, inlineVars, inlineNames, false, t)])
                       | TSym =>
                           if isPureExp c' then (mark (); go (env, tagEnv, funEnv, inlineVars, inlineNames, false, t))
                           else (mark (); mkProgn [c', go (env, tagEnv, funEnv, inlineVars, inlineNames, false, t)])
                       | TArr =>
                           if isPureExp c' then (mark (); go (env, tagEnv, funEnv, inlineVars, inlineNames, false, t))
                           else (mark (); mkProgn [c', go (env, tagEnv, funEnv, inlineVars, inlineNames, false, t)])
                       | TNonNil =>
                           if isPureExp c' then (mark (); go (env, tagEnv, funEnv, inlineVars, inlineNames, false, t))
                           else (mark (); mkProgn [c', go (env, tagEnv, funEnv, inlineVars, inlineNames, false, t)])
                       | _ =>
                           (case invertNot c' of
                              SOME inner =>
                                (mark ();
                                 go (env, tagEnv, funEnv, inlineVars, inlineNames, false, C.If (inner, f, t)))
                            | NONE =>
                                let val (tTags, fTags) = refineIfTags (!assignedRef, tagEnv, c') in
                                  C.If (c',
                                        go (env, tTags, funEnv, inlineVars, inlineNames, false, t),
                                        go (env, fTags, funEnv, inlineVars, inlineNames, false, f))
                                end))
                end
              else
                C.If (c',
                      go (env, tagEnv, funEnv, inlineVars, inlineNames, false, t),
                      go (env, tagEnv, funEnv, inlineVars, inlineNames, false, f))
            end
        | C.Progn es =>
            let
              val es' = List.map (fn a => go (env, tagEnv, funEnv, inlineVars, inlineNames, topSpine, a)) es
              val res = mkProgn es'
              val origLen = List.length es
              val newLen = case res of C.Progn xs => List.length xs | _ => 1
            in
              if origLen <> newLen orelse (origLen = 1 andalso case res of C.Progn _ => false | _ => true) then
                mark ()
              else ();
              res
            end
        | C.Let (bs, body) =>
            let
              fun evalBs ([], acc) = (List.rev acc, NONE)
                | evalBs ((v, r) :: rest, acc) =
                    let val r' = go (env, tagEnv, funEnv, inlineVars, inlineNames, false, r) in
                      if #pruneDeadCont opts andalso isDivergingExp r' then
                        (List.rev ((v, r') :: acc), SOME r')
                      else
                        evalBs (rest, (v, r') :: acc)
                    end
              val (bs0, divRhsOpt) = evalBs (bs, [])
            in
              case divRhsOpt of
                SOME divRhs =>
                  let val prefix = List.map #2 (List.take (bs0, List.length bs0 - 1)) in
                    mark ();
                    mkProgn (prefix @ [divRhs])
                  end
              | NONE =>
                  let
                    val lamTargets =
                      List.foldl (fn ((v, r), s) =>
                        case r of C.Lam _ => IntSet.add (s, v) | _ => s) IntSet.empty bs0
                    val useCounts =
                      if IntSet.isEmpty lamTargets then IntMap.empty
                      else countLocalUses (lamTargets, [body])
                    fun split ([], env', tagEnv', funEnv', revKept) =
                          (env', tagEnv', funEnv', List.rev revKept)
                      | split ((v, r) :: rest, env', tagEnv', funEnv', revKept) =
                          if not (IntSet.member (!assignedRef, v)) then
                            let
                              val tagR = tagOfExp (!assignedRef, tagEnv', r)
                              val tagEnv'' =
                                if tagR = TUnknown then tagEnv' else IntMap.insert (tagEnv', v, tagR)
                            in
                              if #foldConstants opts then
                                case r of
                                  C.LexRef u =>
                                    if not (IntSet.member (!assignedRef, u)) then
                                      (mark ();
                                       split (rest, IntMap.insert (env', v, SVVar u), tagEnv'', funEnv', revKept))
                                    else
                                      split (rest, env', tagEnv'', funEnv', (v, r) :: revKept)
                                | C.Lit d =>
                                    if isImmediateLit d then
                                      (mark ();
                                       split (rest, IntMap.insert (env', v, SVLit d), tagEnv'', funEnv', revKept))
                                    else
                                      split (rest, env', tagEnv'', funEnv', (v, r) :: revKept)
                                | C.Lam lam =>
                                    let
                                      val funEnv'' =
                                        if #betaReduce opts
                                           andalso isSimpleFixedSpec (#spec lam)
                                           andalso not (hasLoadTimeValue (#body lam))
                                           andalso not (hasLoopOrLabels (#body lam))
                                        then
                                          let
                                            val (refs, apps) = getOpt (IntMap.find (useCounts, v), (0, 0))
                                            val sz = expSize (121, #body lam)
                                          in
                                            if (sz <= 18 andalso apps <= 4)
                                               orelse (apps = 1 andalso refs = 1 andalso sz <= 60)
                                            then IntMap.insert (funEnv', v, lam)
                                            else funEnv'
                                          end
                                        else funEnv'
                                    in
                                      split (rest, env', tagEnv'', funEnv'', (v, r) :: revKept)
                                    end
                                | _ => split (rest, env', tagEnv'', funEnv', (v, r) :: revKept)
                              else
                                split (rest, env', tagEnv'', funEnv', (v, r) :: revKept)
                            end
                          else
                            split (rest, env', tagEnv', funEnv', (v, r) :: revKept)
                    val (env', tagEnv', funEnv', kept) = split (bs0, env, tagEnv, funEnv, [])
                    val body' = go (env', tagEnv', funEnv', inlineVars, inlineNames, false, body)
                    val usedInBody = C.freeVars body'
                    fun dropUnused ([], acc) = List.rev acc
                      | dropUnused ((v, r) :: rest, acc) =
                          if not (IntSet.member (usedInBody, v)) andalso isPureExp r then
                            (mark (); dropUnused (rest, acc))
                          else
                            dropUnused (rest, (v, r) :: acc)
                    val kept2 = if #foldConstants opts then dropUnused (kept, []) else kept
                  in
                    if null kept2 then (mark (); body')
                    else C.Let (kept2, body')
                  end
            end
        | C.Labels (bs, body) =>
            let
              val bsVars = List.foldl (fn ((v, _), s) => IntSet.add (s, v)) IntSet.empty bs
              val useCounts =
                if #betaReduce opts then
                  countLocalUses (bsVars, body :: List.map (C.Lam o #2) bs)
                else IntMap.empty
              val edgeMap =
                List.foldl (fn ((v, lam), m) =>
                  IntMap.insert (m, v, IntSet.intersection (C.freeVars (C.Lam lam), bsVars)))
                  IntMap.empty bs
              fun isRec v =
                let
                  val vis = ref IntSet.empty
                  fun dfs cur =
                    let val nx = getOpt (IntMap.find (edgeMap, cur), IntSet.empty) in
                      IntSet.exists (fn nb =>
                        if nb = v then true
                        else if IntSet.member (!vis, nb) then false
                        else (vis := IntSet.add (!vis, nb); dfs nb)) nx
                    end
                in
                  dfs v
                end
              val funEnv' =
                if #betaReduce opts then
                  List.foldl (fn ((v, lam), fe) =>
                    if not (IntSet.member (!assignedRef, v))
                       andalso not (isRec v)
                       andalso isSimpleFixedSpec (#spec lam)
                       andalso not (hasLoadTimeValue (#body lam))
                       andalso not (hasLoopOrLabels (#body lam))
                    then
                      let
                        val (refs, apps) = getOpt (IntMap.find (useCounts, v), (0, 0))
                        val sz = expSize (121, #body lam)
                      in
                        if (sz <= 18 andalso apps <= 4)
                           orelse (apps = 1 andalso refs = 1 andalso sz <= 60)
                        then IntMap.insert (fe, v, lam)
                        else fe
                      end
                    else fe) funEnv bs
                else funEnv
              val bs' = List.map (fn (v, lam) =>
                          (v, goLam (env, tagEnv, funEnv', IntSet.add (inlineVars, v), inlineNames, lam))) bs
              val body' = go (env, tagEnv, funEnv', inlineVars, inlineNames, false, body)
              val bsKept =
                if #foldConstants opts then
                  let
                    val bsMap = List.foldl (fn ((v, l), m) => IntMap.insert (m, v, l)) IntMap.empty bs'
                    val needed = ref (IntSet.intersection (C.freeVars body', bsVars))
                    fun close queue =
                      case queue of
                        [] => ()
                      | v :: rest =>
                          let
                            val fvs =
                              case IntMap.find (bsMap, v) of
                                SOME l => IntSet.intersection (C.freeVars (C.Lam l), bsVars)
                              | NONE => IntSet.empty
                            val added =
                              IntSet.foldl (fn (u, acc) =>
                                if IntSet.member (!needed, u) then acc
                                else (needed := IntSet.add (!needed, u); u :: acc)) [] fvs
                          in
                            close (added @ rest)
                          end
                    val () = close (IntSet.foldl (op::) [] (!needed))
                    val res = List.filter (fn (v, _) => IntSet.member (!needed, v)) bs'
                  in
                    if List.length res <> List.length bs' then mark () else ();
                    res
                  end
                else bs'
            in
              if null bsKept then (mark (); body')
              else C.Labels (bsKept, body')
            end
        | C.Block {id, name, escapes, body, span} =>
            C.Block {id = id, name = name, escapes = escapes,
                     body = go (env, tagEnv, funEnv, inlineVars, inlineNames, false, body), span = span}
        | C.ReturnFrom {id, value, span} =>
            C.ReturnFrom {id = id, value = go (env, tagEnv, funEnv, inlineVars, inlineNames, false, value), span = span}
        | C.Tagbody {id, escapes, entry, segments, span} =>
            C.Tagbody {
              id = id,
              escapes = escapes,
              entry = go (env, tagEnv, funEnv, inlineVars, inlineNames, false, entry),
              segments = List.map (fn (sid, lbl, b) =>
                (sid, lbl, go (env, tagEnv, funEnv, inlineVars, inlineNames, false, b))) segments,
              span = span
            }
        | C.Go _ => e
        | C.Catch (tag, body, sp) =>
            let val tag' = go (env, tagEnv, funEnv, inlineVars, inlineNames, false, tag) in
              if #pruneDeadCont opts andalso isDivergingExp tag' then (mark (); tag')
              else C.Catch (tag', go (env, tagEnv, funEnv, inlineVars, inlineNames, false, body), sp)
            end
        | C.Throw (tag, value, sp) =>
            let val tag' = go (env, tagEnv, funEnv, inlineVars, inlineNames, false, tag) in
              if #pruneDeadCont opts andalso isDivergingExp tag' then (mark (); tag')
              else C.Throw (tag', go (env, tagEnv, funEnv, inlineVars, inlineNames, false, value), sp)
            end
        | C.UnwindProtect (prot, clean, sp) =>
            C.UnwindProtect (go (env, tagEnv, funEnv, inlineVars, inlineNames, false, prot),
                             go (env, tagEnv, funEnv, inlineVars, inlineNames, false, clean), sp)
        | C.LoadTimeValue {id, form, readOnly, span} =>
            C.LoadTimeValue {
              id = id,
              form = go (IntMap.empty, IntMap.empty, IntMap.empty, IntSet.empty, StringSet.empty, false, form),
              readOnly = readOnly,
              span = span
            }
        | C.PrimOp ("$defun", [nmExp, C.Lam lam], sp) =>
            let
              val lam' = goLam (env, tagEnv, funEnv, inlineVars, inlineNames, lam)
              val () =
                if topSpine then
                  case Option.mapPartial funNameKey (extractStaticFunName nmExp) of
                    SOME k =>
                      (case StringMap.find (topInlines, k) of
                         SOME _ => topActive := StringMap.insert (!topActive, k, lam')
                       | NONE => ())
                  | NONE => ()
                else ()
            in
              C.PrimOp ("$defun", [nmExp, C.Lam lam'], sp)
            end
        | C.PrimOp (nm, args, sp) =>
            let
              val args' = List.map (fn a => go (env, tagEnv, funEnv, inlineVars, inlineNames, false, a)) args
              fun checkDiv ([], acc) = (List.rev acc, false)
                | checkDiv (a :: rest, acc) =
                    if #pruneDeadCont opts andalso isDivergingExp a then (List.rev (a :: acc), true)
                    else checkDiv (rest, a :: acc)
              val (keptArgs, hasDiv) = checkDiv (args', [])
            in
              if hasDiv then (mark (); mkProgn keptArgs)
              else
                let
                  val fusedOpt =
                    if #fuseMV opts then
                      case (nm, args') of
                        ("nth", [C.Lit (C.CFix n), C.MVCall (fnExp, [form], _)]) =>
                          if isClListFunRef fnExp orelse isRestListLam fnExp then
                            (case IntInf.toInt n handle Overflow => ~1 of
                               k => if k >= 0 then fuseNthValue (k, form, nextStamp) else NONE)
                          else NONE
                      | _ => NONE
                    else NONE
                in
                  case fusedOpt of
                    SOME eFused => (mark (); eFused)
                  | NONE =>
                      let
                        val folded =
                          if #foldConstants opts then
                            case foldPrimOp (nm, args') of
                              SOME e' => SOME e'
                            | NONE =>
                                (case args' of
                                   [arg] =>
                                     (case foldPredByTag (nm, tagOfExp (!assignedRef, tagEnv, arg)) of
                                        SOME b =>
                                          SOME (if isPureExp arg then boolLit b
                                                else mkProgn [arg, boolLit b])
                                      | NONE => NONE)
                                 | _ => NONE)
                          else NONE
                      in
                        case folded of
                          SOME e' => (mark (); e')
                        | NONE =>
                            if #specializePrims opts then
                              let val spec = specializePrimOp (nm, args', sp) in
                                (case spec of
                                   C.PrimOp (nm', args'', _) =>
                                     if nm' <> nm orelse List.length args'' <> List.length args' then mark () else ()
                                 | _ => mark ());
                                spec
                              end
                            else C.PrimOp (nm, args', sp)
                      end
                end
            end

      val exp' = go (IntMap.empty, IntMap.empty, IntMap.empty, IntSet.empty, StringSet.empty, true, exp)
    in
      (exp', !changed)
    end

  (* ---- Optional assignment boxing ($box / $box-ref / $box-set) ---- *)

  fun convertAssignments (assigned : IntSet.set, exp : C.cl_exp) : C.cl_exp =
    if IntSet.isEmpty assigned then exp
    else
      let
        fun isBoxed v = IntSet.member (assigned, v)
        fun boxWrap (v : int, initExp : C.cl_exp) : C.cl_exp =
          C.PrimOp ("$box", [initExp], C.noSpan)
        fun wrapSpecBody (spec : C.lambda_spec, body : C.cl_exp) : C.cl_exp =
          let
            val ps = C.lambdaAllStamps spec
            val boxedPs = List.filter isBoxed ps
          in
            if null boxedPs then body
            else
              C.Let (List.map (fn p => (p, C.PrimOp ("$box", [C.LexRef p], C.noSpan))) boxedPs, body)
          end
        fun goLam ({id, name, spec, body, span} : C.cl_lam) : C.cl_lam =
          {
            id = id,
            name = name,
            spec = {
              req = #req spec,
              opt = List.map (fn {var, init, suppliedP} => {var = var, init = go init, suppliedP = suppliedP}) (#opt spec),
              rest = #rest spec,
              key = List.map (fn {key, var, init, suppliedP} => {key = key, var = var, init = go init, suppliedP = suppliedP}) (#key spec),
              allowOtherKeys = #allowOtherKeys spec,
              aux = List.map (fn {var, init} => {var = var, init = go init}) (#aux spec)
            },
            body = wrapSpecBody (spec, go body),
            span = span
          }
        and go (e : C.cl_exp) : C.cl_exp =
          case e of
            C.LexRef v =>
              if isBoxed v then C.PrimOp ("$box-ref", [C.LexRef v], C.noSpan)
              else e
          | C.LexSet (v, rhs) =>
              C.PrimOp ("$box-set", [C.LexRef v, go rhs], C.noSpan)
          | C.Let (bs, body) =>
              C.Let (List.map (fn (v, r) =>
                let val r' = go r in
                  (v, if isBoxed v then boxWrap (v, r') else r')
                end) bs, go body)
          | C.Labels (bs, body) =>
              C.Labels (List.map (fn (v, lam) => (v, goLam lam)) bs, go body)
          | C.Lam lam => C.Lam (goLam lam)
          | _ => C.mapChildren go e
      in
        go exp
      end

  (* ---- Escape analysis for BLOCK and TAGBODY ---- *)

  fun isHandlePrimOp (nm : string) : bool =
    nm = "$handler-bind"
    orelse nm = "$restart-bind"
    orelse nm = "$with-condition-restarts"
    orelse nm = "$cerror"
    orelse nm = "$warn"

  fun markEscapesExp (e : C.cl_exp) : C.cl_exp =
    let
      val escBlocks : IntSet.set ref = ref IntSet.empty
      val escTags : IntSet.set ref = ref IntSet.empty

      (* Track (lamDepth, handleDepth, tagDepth):
         - Block bound at (lD, hD, tD) is local iff ReturnFrom is at same (lD, hD, tD).
         - Tagbody bound at (lD, hD, tD) is local iff Go is at (lD, hD, tD + 1).
         Every Lam/Labels bumps lD.
         Every SpecBind/Progv/Catch/UnwindProtect(prot & clean)/LoadTimeValue/handle-prim bumps hD.
         Every Tagbody (entry & segments) bumps tD. *)
      type depth = int * int * int

      fun scanLam ({spec, body, ...} : C.cl_lam, (lD, hD, tD) : depth, bMap, tMap) : unit =
        let
          val d' = (lD + 1, hD, tD)
        in
          List.app (fn {init, ...} => scan (init, d', bMap, tMap)) (#opt spec);
          List.app (fn {init, ...} => scan (init, d', bMap, tMap)) (#key spec);
          List.app (fn {init, ...} => scan (init, d', bMap, tMap)) (#aux spec);
          scan (body, d', bMap, tMap)
        end

      and scan (exp : C.cl_exp, d as (lD, hD, tD) : depth, bMap : depth IntMap.map, tMap : depth IntMap.map) : unit =
        case exp of
          C.Lit _ => ()
        | C.LexRef _ => ()
        | C.LexSet (_, rhs) => scan (rhs, d, bMap, tMap)
        | C.SpecRef _ => ()
        | C.SpecSet (_, rhs) => scan (rhs, d, bMap, tMap)
        | C.SpecBind (bs, body) => (
            List.app (fn (_, r) => scan (r, d, bMap, tMap)) bs;
            scan (body, (lD, hD + 1, tD), bMap, tMap)
          )
        | C.Progv (s, v, body) => (
            scan (s, d, bMap, tMap);
            scan (v, d, bMap, tMap);
            scan (body, (lD, hD + 1, tD), bMap, tMap)
          )
        | C.FunRef _ => ()
        | C.Lam lam => scanLam (lam, d, bMap, tMap)
        | C.App (f, args, _) => (
            scan (f, d, bMap, tMap);
            List.app (fn a => scan (a, d, bMap, tMap)) args
          )
        | C.MVCall (f, args, _) => (
            scan (f, d, bMap, tMap);
            List.app (fn a => scan (a, d, bMap, tMap)) args
          )
        | C.MVProg1 (first, rest) => (
            scan (first, d, bMap, tMap);
            List.app (fn a => scan (a, d, bMap, tMap)) rest
          )
        | C.Values es => List.app (fn a => scan (a, d, bMap, tMap)) es
        | C.If (c, t, f) => (
            scan (c, d, bMap, tMap);
            scan (t, d, bMap, tMap);
            scan (f, d, bMap, tMap)
          )
        | C.Progn es => List.app (fn a => scan (a, d, bMap, tMap)) es
        | C.Let (bs, body) => (
            List.app (fn (_, r) => scan (r, d, bMap, tMap)) bs;
            scan (body, d, bMap, tMap)
          )
        | C.Labels (bs, body) => (
            List.app (fn (_, lam) => scanLam (lam, d, bMap, tMap)) bs;
            scan (body, d, bMap, tMap)
          )
        | C.Block {id, body, ...} =>
            scan (body, d, IntMap.insert (bMap, id, d), tMap)
        | C.ReturnFrom {id, value, ...} => (
            scan (value, d, bMap, tMap);
            case IntMap.find (bMap, id) of
              SOME (bl, bh, bt) =>
                if lD <> bl orelse hD <> bh orelse tD <> bt then
                  escBlocks := IntSet.add (!escBlocks, id)
                else ()
            | NONE => ()
          )
        | C.Tagbody {id, entry, segments, ...} =>
            let
              val tMap' = IntMap.insert (tMap, id, d)
              val d' = (lD, hD, tD + 1)
            in
              scan (entry, d', bMap, tMap');
              List.app (fn (_, _, b) => scan (b, d', bMap, tMap')) segments
            end
        | C.Go {tagbodyId, ...} =>
            (case IntMap.find (tMap, tagbodyId) of
               SOME (tl, th, tt) =>
                 if lD <> tl orelse hD <> th orelse tD <> tt + 1 then
                   escTags := IntSet.add (!escTags, tagbodyId)
                 else ()
             | NONE => ())
        | C.Catch (tag, body, _) => (
            scan (tag, d, bMap, tMap);
            scan (body, (lD, hD + 1, tD), bMap, tMap)
          )
        | C.Throw (tag, value, _) => (
            scan (tag, d, bMap, tMap);
            scan (value, d, bMap, tMap)
          )
        | C.UnwindProtect (prot, clean, _) => (
            scan (prot, (lD, hD + 1, tD), bMap, tMap);
            (* ClToMid emits clean inside a local Mid.Fun so it cannot Mid.Jump out *)
            scan (clean, (lD + 1, hD, tD), bMap, tMap)
          )
        | C.LoadTimeValue {form, ...} =>
            scan (form, (0, 0, 0), IntMap.empty, IntMap.empty)
        | C.PrimOp (nm, args, _) =>
            let val dArg = if isHandlePrimOp nm then (lD, hD + 1, tD) else d in
              List.app (fn a => scan (a, dArg, bMap, tMap)) args
            end

      fun rewrite (exp : C.cl_exp) : C.cl_exp =
        case exp of
          C.Block {id, name, escapes = _, body, span} =>
            C.Block {
              id = id,
              name = name,
              escapes = IntSet.member (!escBlocks, id),
              body = rewrite body,
              span = span
            }
        | C.Tagbody {id, escapes = _, entry, segments, span} =>
            C.Tagbody {
              id = id,
              escapes = IntSet.member (!escTags, id),
              entry = rewrite entry,
              segments = List.map (fn (sid, lbl, b) => (sid, lbl, rewrite b)) segments,
              span = span
            }
        | other => C.mapChildren rewrite other
    in
      scan (e, (0, 0, 0), IntMap.empty, IntMap.empty);
      rewrite e
    end

  fun markEscapes ({package, decls, init} : C.program) : C.program =
    {package = package, decls = decls, init = markEscapesExp init}

  (* ---- Escaping lambda, varToLam, and touchesMV analysis ---- *)

  fun analyzeProgram (opts : options, {init, ...} : C.program)
      : lam_info IntMap.map * int IntMap.map * IntSet.set * bool =
    let
      val assigned = C.assignedVars init
      val lamDefs : C.cl_lam IntMap.map ref = ref IntMap.empty
      val varToLam : int IntMap.map ref = ref IntMap.empty
      val escaping : IntSet.set ref = ref IntSet.empty

      fun markEscExp (e : C.cl_exp) : unit =
        case e of
          C.Lam {id, ...} => escaping := IntSet.add (!escaping, id)
        | C.LexRef v =>
            (case IntMap.find (!varToLam, v) of
               SOME lid => escaping := IntSet.add (!escaping, lid)
             | NONE => ())
        | _ => ()

      fun collectLam (lam as {id, spec, body, ...} : C.cl_lam) : unit = (
        lamDefs := IntMap.insert (!lamDefs, id, lam);
        List.app (fn {init, ...} => collect init) (#opt spec);
        List.app (fn {init, ...} => collect init) (#key spec);
        List.app (fn {init, ...} => collect init) (#aux spec);
        collect body
      )

      and collect (e : C.cl_exp) : unit =
        case e of
          C.Lit _ => ()
        | C.LexRef _ => ()
        | C.LexSet (_, r) => collect r
        | C.SpecRef _ => ()
        | C.SpecSet (_, r) => collect r
        | C.SpecBind (bs, body) => (List.app (collect o #2) bs; collect body)
        | C.Progv (s, v, body) => (collect s; collect v; collect body)
        | C.FunRef _ => ()
        | C.Lam lam => collectLam lam
        | C.App (f, args, _) => (collect f; List.app collect args)
        | C.MVCall (f, args, _) => (collect f; List.app collect args)
        | C.MVProg1 (first, rest) => (collect first; List.app collect rest)
        | C.Values es => List.app collect es
        | C.If (c, t, f) => (collect c; collect t; collect f)
        | C.Progn es => List.app collect es
        | C.Let (bs, body) => (
            List.app (fn (v, rhs) => (
              collect rhs;
              if not (IntSet.member (assigned, v)) then
                case rhs of
                  C.Lam {id, ...} => varToLam := IntMap.insert (!varToLam, v, id)
                | C.LexRef u =>
                    (case IntMap.find (!varToLam, u) of
                       SOME lid => varToLam := IntMap.insert (!varToLam, v, lid)
                     | NONE => ())
                | _ => ()
              else ()
            )) bs;
            collect body
          )
        | C.Labels (bs, body) => (
            List.app (fn (v, lam) =>
              if not (IntSet.member (assigned, v)) then
                varToLam := IntMap.insert (!varToLam, v, #id lam)
              else ()
            ) bs;
            List.app (fn (_, lam) => collectLam lam) bs;
            collect body
          )
        | C.Block {body, ...} => collect body
        | C.ReturnFrom {value, ...} => collect value
        | C.Tagbody {entry, segments, ...} => (
            collect entry;
            List.app (fn (_, _, b) => collect b) segments
          )
        | C.Go _ => ()
        | C.Catch (t, b, _) => (collect t; collect b)
        | C.Throw (t, v, _) => (collect t; collect v)
        | C.UnwindProtect (p, c, _) => (collect p; collect c)
        | C.LoadTimeValue {form, ...} => collect form
        | C.PrimOp (_, args, _) => List.app collect args

      val () = collect init

      fun walkEscLam ({spec, body, ...} : C.cl_lam) : unit = (
        List.app (fn {init, ...} => walkEsc init) (#opt spec);
        List.app (fn {init, ...} => walkEsc init) (#key spec);
        List.app (fn {init, ...} => walkEsc init) (#aux spec);
        walkEsc body
      )

      and walkEsc (e : C.cl_exp) : unit =
        case e of
          C.Lit _ => ()
        | C.LexRef v => markEscExp (C.LexRef v)
        | C.LexSet (v, rhs) => (markEscExp (C.LexRef v); walkEsc rhs)
        | C.SpecRef _ => ()
        | C.SpecSet (_, rhs) => walkEsc rhs
        | C.SpecBind (bs, body) => (List.app (walkEsc o #2) bs; walkEsc body)
        | C.Progv (s, v, body) => (walkEsc s; walkEsc v; walkEsc body)
        | C.FunRef _ => ()
        | C.Lam lam => (
            escaping := IntSet.add (!escaping, #id lam);
            walkEscLam lam
          )
        | C.App (f, args, _) => (
            List.app walkEsc args;
            case f of
              C.Lam lam => walkEscLam lam
            | C.LexRef _ => () (* known local call does not escape *)
            | _ => walkEsc f
          )
        | C.MVCall (f, args, _) => (walkEsc f; List.app walkEsc args)
        | C.MVProg1 (first, rest) => (walkEsc first; List.app walkEsc rest)
        | C.Values es => List.app walkEsc es
        | C.If (c, t, f) => (walkEsc c; walkEsc t; walkEsc f)
        | C.Progn es => List.app walkEsc es
        | C.Let (bs, body) => (
            List.app (fn (v, rhs) =>
              if IntMap.member (!varToLam, v) then
                case rhs of
                  C.Lam lam => walkEscLam lam
                | _ => walkEsc rhs
              else
                walkEsc rhs
            ) bs;
            walkEsc body
          )
        | C.Labels (bs, body) => (
            List.app (fn (_, lam) => walkEscLam lam) bs;
            walkEsc body
          )
        | C.Block {body, ...} => walkEsc body
        | C.ReturnFrom {value, ...} => walkEsc value
        | C.Tagbody {entry, segments, ...} => (
            walkEsc entry;
            List.app (fn (_, _, b) => walkEsc b) segments
          )
        | C.Go _ => ()
        | C.Catch (t, b, _) => (walkEsc t; walkEsc b)
        | C.Throw (t, v, _) => (walkEsc t; walkEsc v)
        | C.UnwindProtect (p, c, _) => (walkEsc p; walkEsc c)
        | C.LoadTimeValue {form, ...} => walkEsc form
        | C.PrimOp (_, args, _) => List.app walkEsc args

      val () = walkEsc init

      (* Fixed-point touchesMV analysis *)
      val mvMap : bool ref IntMap.map =
        IntMap.map (fn _ => ref (not (#analyzeMV opts))) (!lamDefs)

      fun getMv id =
        case IntMap.find (mvMap, id) of
          SOME r => !r
        | NONE => true

      fun expTouchesMV (e : C.cl_exp) : bool =
        case e of
          C.Lit _ => false
        | C.LexRef _ => false
        | C.LexSet (_, r) => expTouchesMV r
        | C.SpecRef _ => false
        | C.SpecSet (_, r) => expTouchesMV r
        | C.SpecBind (bs, body) => List.exists (expTouchesMV o #2) bs orelse expTouchesMV body
        | C.Progv _ => true
        | C.FunRef _ => false
        | C.Lam _ => false
        | C.App (f, args, _) =>
            List.exists expTouchesMV args orelse
            (case f of
               C.Lam {id, ...} => getMv id
             | C.LexRef v =>
                 (case IntMap.find (!varToLam, v) of
                    SOME lid => getMv lid
                  | NONE => true)
             | _ => true)
        | C.MVCall _ => true
        | C.MVProg1 _ => true
        | C.Values [_] => true
        | C.Values _ => true
        | C.If (c, t, f) => expTouchesMV c orelse expTouchesMV t orelse expTouchesMV f
        | C.Progn es => List.exists expTouchesMV es
        | C.Let (bs, body) => List.exists (expTouchesMV o #2) bs orelse expTouchesMV body
        | C.Labels (bs, body) =>
            expTouchesMV body
            orelse List.exists (fn (_, {id, ...}) => getMv id) bs
        | C.Block {body, ...} => expTouchesMV body
        | C.ReturnFrom {value, ...} => expTouchesMV value
        | C.Tagbody {entry, segments, ...} =>
            expTouchesMV entry orelse List.exists (expTouchesMV o #3) segments
        | C.Go _ => false
        | C.Catch _ => true
        | C.Throw _ => true
        | C.UnwindProtect _ => true
        | C.LoadTimeValue _ => false
        | C.PrimOp (nm, args, _) =>
            not (isSingleValuePrim nm) orelse List.exists expTouchesMV args

      and lamTouchesMV ({spec, body, ...} : C.cl_lam) : bool =
        List.exists (fn {init, ...} => expTouchesMV init) (#opt spec)
        orelse List.exists (fn {init, ...} => expTouchesMV init) (#key spec)
        orelse List.exists (fn {init, ...} => expTouchesMV init) (#aux spec)
        orelse expTouchesMV body

      val () =
        if #analyzeMV opts then
          let val changed = ref true in
            while !changed do (
              changed := false;
              IntMap.app (fn lam as {id, ...} =>
                let
                  val r = Option.valOf (IntMap.find (mvMap, id))
                  val mv = lamTouchesMV lam
                in
                  if mv <> !r then (r := mv; changed := true) else ()
                end
              ) (!lamDefs)
            )
          end
        else ()

      fun hasLocalControl (bBound : IntSet.set, tBound : IntSet.set, e : C.cl_exp) : bool =
        case e of
          C.Block {id, body, ...} => hasLocalControl (IntSet.add (bBound, id), tBound, body)
        | C.ReturnFrom {id, value, ...} =>
            not (IntSet.member (bBound, id)) orelse hasLocalControl (bBound, tBound, value)
        | C.Tagbody {id, entry, segments, ...} =>
            let val tb' = IntSet.add (tBound, id) in
              hasLocalControl (bBound, tb', entry)
              orelse List.exists (fn (_, _, b) => hasLocalControl (bBound, tb', b)) segments
            end
        | C.Go {tagbodyId, ...} => not (IntSet.member (tBound, tagbodyId))
        | C.Lit _ => false
        | C.LexRef _ => false
        | C.LexSet (_, r) => hasLocalControl (bBound, tBound, r)
        | C.SpecRef _ => false
        | C.SpecSet (_, r) => hasLocalControl (bBound, tBound, r)
        | C.SpecBind (bs, body) =>
            List.exists (fn (_, r) => hasLocalControl (bBound, tBound, r)) bs
            orelse hasLocalControl (bBound, tBound, body)
        | C.Progv (s, v, body) =>
            hasLocalControl (bBound, tBound, s)
            orelse hasLocalControl (bBound, tBound, v)
            orelse hasLocalControl (bBound, tBound, body)
        | C.FunRef _ => false
        | C.Lam lam => lamHasLocalControl (bBound, tBound, lam)
        | C.App (f, args, _) =>
            hasLocalControl (bBound, tBound, f)
            orelse List.exists (fn a => hasLocalControl (bBound, tBound, a)) args
        | C.MVCall (f, args, _) =>
            hasLocalControl (bBound, tBound, f)
            orelse List.exists (fn a => hasLocalControl (bBound, tBound, a)) args
        | C.MVProg1 (first, rest) =>
            hasLocalControl (bBound, tBound, first)
            orelse List.exists (fn a => hasLocalControl (bBound, tBound, a)) rest
        | C.Values es => List.exists (fn a => hasLocalControl (bBound, tBound, a)) es
        | C.If (c, t, f) =>
            hasLocalControl (bBound, tBound, c)
            orelse hasLocalControl (bBound, tBound, t)
            orelse hasLocalControl (bBound, tBound, f)
        | C.Progn es => List.exists (fn a => hasLocalControl (bBound, tBound, a)) es
        | C.Let (bs, body) =>
            List.exists (fn (_, r) => hasLocalControl (bBound, tBound, r)) bs
            orelse hasLocalControl (bBound, tBound, body)
        | C.Labels (bs, body) =>
            List.exists (fn (_, lam) => lamHasLocalControl (bBound, tBound, lam)) bs
            orelse hasLocalControl (bBound, tBound, body)
        | C.Catch (t, b, _) =>
            hasLocalControl (bBound, tBound, t) orelse hasLocalControl (bBound, tBound, b)
        | C.Throw (t, v, _) =>
            hasLocalControl (bBound, tBound, t) orelse hasLocalControl (bBound, tBound, v)
        | C.UnwindProtect (p, c, _) =>
            hasLocalControl (bBound, tBound, p) orelse hasLocalControl (bBound, tBound, c)
        | C.LoadTimeValue _ => false
        | C.PrimOp (_, args, _) => List.exists (fn a => hasLocalControl (bBound, tBound, a)) args

      and lamHasLocalControl (bBound, tBound, {spec, body, ...} : C.cl_lam) : bool =
        List.exists (fn {init, ...} => hasLocalControl (bBound, tBound, init)) (#opt spec)
        orelse List.exists (fn {init, ...} => hasLocalControl (bBound, tBound, init)) (#key spec)
        orelse List.exists (fn {init, ...} => hasLocalControl (bBound, tBound, init)) (#aux spec)
        orelse hasLocalControl (bBound, tBound, body)

      val infoMap : lam_info IntMap.map =
        IntMap.map (fn lam as {id, name, spec, ...} =>
          let
            val fvs = C.freeVars (C.Lam lam)
            val closed = IntSet.isEmpty fvs andalso not (lamHasLocalControl (IntSet.empty, IntSet.empty, lam))
          in
            {
              id = id,
              name = name,
              spec = spec,
              escaping = IntSet.member (!escaping, id),
              touchesMV = getMv id,
              isClosed = closed
            }
          end) (!lamDefs)

      val progTouchesMV = if #analyzeMV opts then expTouchesMV init else true
    in
      (infoMap, !varToLam, assigned, progTouchesMV)
    end

  fun isDynSymName (nm : string) : bool =
    nm = "FIND-SYMBOL"
    orelse nm = "INTERN"
    orelse nm = "FIND-ALL-SYMBOLS"
    orelse nm = "DO-SYMBOLS"
    orelse nm = "DO-EXTERNAL-SYMBOLS"
    orelse nm = "DO-ALL-SYMBOLS"
    orelse nm = "APROPOS"
    orelse nm = "APROPOS-LIST"

  fun strHasTildeSlash (s : string) : bool =
    let
      val n = String.size s
      fun loop i =
        if i + 1 >= n then false
        else if String.sub (s, i) = #"~" andalso String.sub (s, i + 1) = #"/" then true
        else loop (i + 1)
    in
      loop 0
    end

  fun hasDynamicSymLookup (prog : C.program) : bool =
    let
      fun datumHasDynSym d =
        case d of
          C.CSym {pkg, name} => isClPkg pkg andalso isDynSymName name
        | C.CStr s => strHasTildeSlash s
        | C.CCons (a, b) => datumHasDynSym a orelse datumHasDynSym b
        | C.CComp (a, b) => datumHasDynSym a orelse datumHasDynSym b
        | C.CVec v => Vector.exists datumHasDynSym v
        | C.CGraph {nodes, ...} =>
            Vector.exists (fn C.GAtom a => datumHasDynSym a | _ => false) nodes
        | _ => false
      fun walkLam ({spec, body, ...} : C.cl_lam) =
        List.exists (walk o #init) (#opt spec)
        orelse List.exists (walk o #init) (#key spec)
        orelse List.exists (walk o #init) (#aux spec)
        orelse walk body
      and walk e =
        case e of
          C.Lit d => datumHasDynSym d
        | C.LexSet (_, r) => walk r
        | C.SpecSet (_, r) => walk r
        | C.SpecBind (bs, b) => List.exists (walk o #2) bs orelse walk b
        | C.Progv (a, b, c) => walk a orelse walk b orelse walk c
        | C.FunRef (C.FunSym {pkg, name}) => isClPkg pkg andalso isDynSymName name
        | C.Lam l => walkLam l
        | C.App (C.FunRef (C.FunSym {pkg, name}), args, _) =>
            if isClPkg pkg andalso name = "FORMAT" then
              (case args of
                 _ :: C.Lit (C.CStr s) :: _ => strHasTildeSlash s
               | _ :: _ => true
               | [] => false)
            else if isClPkg pkg andalso name = "FORMATTER" then
              (case args of
                 C.Lit (C.CStr s) :: _ => strHasTildeSlash s
               | _ => true)
            else
              (isClPkg pkg andalso isDynSymName name) orelse List.exists walk args
        | C.App (f, args, _) => walk f orelse List.exists walk args
        | C.MVCall (f, args, _) => walk f orelse List.exists walk args
        | C.MVProg1 (f, rest) => walk f orelse List.exists walk rest
        | C.Values es => List.exists walk es
        | C.If (c, t, f) => walk c orelse walk t orelse walk f
        | C.Progn es => List.exists walk es
        | C.Let (bs, b) => List.exists (walk o #2) bs orelse walk b
        | C.Labels (bs, b) => List.exists (walkLam o #2) bs orelse walk b
        | C.Block {body, ...} => walk body
        | C.ReturnFrom {value, ...} => walk value
        | C.Tagbody {entry, segments, ...} => walk entry orelse List.exists (walk o #3) segments
        | C.Catch (t, b, _) => walk t orelse walk b
        | C.Throw (t, v, _) => walk t orelse walk v
        | C.UnwindProtect (p, c, _) => walk p orelse walk c
        | C.LoadTimeValue {form, ...} => walk form
        | C.PrimOp (nm, args, _) =>
            nm = "intern" orelse nm = "find-symbol" orelse List.exists walk args
        | _ => false
    in
      walk (#init prog)
    end

  fun isMacroUseName (nm : string) : bool =
    nm = "MACRO-FUNCTION"
    orelse nm = "MACROEXPAND"
    orelse nm = "MACROEXPAND-1"
    orelse nm = "COMPILER-MACRO-FUNCTION"
    orelse nm = "SPECIAL-OPERATOR-P"

  fun hasMacroUse (prog : C.program) : bool =
    let
      fun datumHasMacroSym d =
        case d of
          C.CSym {pkg, name} => isClPkg pkg andalso isMacroUseName name
        | C.CCons (a, b) => datumHasMacroSym a orelse datumHasMacroSym b
        | C.CComp (a, b) => datumHasMacroSym a orelse datumHasMacroSym b
        | C.CVec v => Vector.exists datumHasMacroSym v
        | C.CGraph {nodes, ...} =>
            Vector.exists (fn C.GAtom a => datumHasMacroSym a | _ => false) nodes
        | _ => false
      fun walkLam ({spec, body, ...} : C.cl_lam) =
        List.exists (walk o #init) (#opt spec)
        orelse List.exists (walk o #init) (#key spec)
        orelse List.exists (walk o #init) (#aux spec)
        orelse walk body
      and walk e =
        case e of
          C.Lit d => datumHasMacroSym d
        | C.LexSet (_, r) => walk r
        | C.SpecSet (_, r) => walk r
        | C.SpecBind (bs, b) => List.exists (walk o #2) bs orelse walk b
        | C.Progv (a, b, c) => walk a orelse walk b orelse walk c
        | C.FunRef (C.FunSym {pkg, name}) => isClPkg pkg andalso isMacroUseName name
        | C.FunRef (C.FunSetf {pkg, name}) => isClPkg pkg andalso isMacroUseName name
        | C.Lam l => walkLam l
        | C.App (f, args, _) => walk f orelse List.exists walk args
        | C.MVCall (f, args, _) => walk f orelse List.exists walk args
        | C.MVProg1 (f, rest) => walk f orelse List.exists walk rest
        | C.Values es => List.exists walk es
        | C.If (c, t, f) => walk c orelse walk t orelse walk f
        | C.Progn es => List.exists walk es
        | C.Let (bs, b) => List.exists (walk o #2) bs orelse walk b
        | C.Labels (bs, b) => List.exists (walkLam o #2) bs orelse walk b
        | C.Block {body, ...} => walk body
        | C.ReturnFrom {value, ...} => walk value
        | C.Tagbody {entry, segments, ...} => walk entry orelse List.exists (walk o #3) segments
        | C.Catch (t, b, _) => walk t orelse walk b
        | C.Throw (t, v, _) => walk t orelse walk v
        | C.UnwindProtect (p, c, _) => walk p orelse walk c
        | C.LoadTimeValue {form, ...} => walk form
        | C.PrimOp (_, args, _) => List.exists walk args
        | _ => false
    in
      walk (#init prog)
    end

  fun isDocUseName (nm : string) : bool =
    nm = "DOCUMENTATION" orelse nm = "DESCRIBE" orelse nm = "DESCRIBE-OBJECT"

  fun hasDocUse (prog : C.program) : bool =
    let
      fun walkLam ({spec, body, ...} : C.cl_lam) =
        List.exists (walk o #init) (#opt spec)
        orelse List.exists (walk o #init) (#key spec)
        orelse List.exists (walk o #init) (#aux spec)
        orelse walk body
      and walk e =
        case e of
          C.Lit (C.CSym {pkg, name}) => isClPkg pkg andalso isDocUseName name
        | C.LexSet (_, r) => walk r
        | C.SpecSet (_, r) => walk r
        | C.SpecBind (bs, b) => List.exists (walk o #2) bs orelse walk b
        | C.Progv (a, b, c) => walk a orelse walk b orelse walk c
        | C.FunRef (C.FunSym {pkg, name}) => isClPkg pkg andalso isDocUseName name
        | C.FunRef (C.FunSetf {pkg, name}) => isClPkg pkg andalso isDocUseName name
        | C.Lam l => walkLam l
        | C.App (f, args, _) => walk f orelse List.exists walk args
        | C.MVCall (f, args, _) => walk f orelse List.exists walk args
        | C.MVProg1 (f, rest) => walk f orelse List.exists walk rest
        | C.Values es => List.exists walk es
        | C.If (c, t, f) => walk c orelse walk t orelse walk f
        | C.Progn es => List.exists walk es
        | C.Let (bs, b) => List.exists (walk o #2) bs orelse walk b
        | C.Labels (bs, b) => List.exists (walkLam o #2) bs orelse walk b
        | C.Block {body, ...} => walk body
        | C.ReturnFrom {value, ...} => walk value
        | C.Tagbody {entry, segments, ...} => walk entry orelse List.exists (walk o #3) segments
        | C.Catch (t, b, _) => walk t orelse walk b
        | C.Throw (t, v, _) => walk t orelse walk v
        | C.UnwindProtect (p, c, _) => walk p orelse walk c
        | C.LoadTimeValue {form, ...} => walk form
        | C.PrimOp (_, args, _) => List.exists walk args
        | _ => false
    in
      walk (#init prog)
    end

  fun hasUserDynamicFunMut ({init, ...} : C.program) : bool =
    let
      fun isDynTarget nmExp =
        case extractStaticFunName nmExp of
          SOME fnm => not (Option.isSome (funNameKey fnm))
        | NONE => true
      fun walkLam ({spec, body, ...} : C.cl_lam) =
        List.exists (walk o #init) (#opt spec)
        orelse List.exists (walk o #init) (#key spec)
        orelse List.exists (walk o #init) (#aux spec)
        orelse walk body
      and walkExp (isTop : bool, e : C.cl_exp) =
        case e of
          C.LexSet (_, r) => walk r
        | C.SpecSet (_, r) => walk r
        | C.SpecBind (bs, b) => List.exists (walk o #2) bs orelse walk b
        | C.Progv (a, b, c) => walk a orelse walk b orelse walk c
        | C.Lam l => walkLam l
        | C.App (C.FunRef (C.FunSetf {pkg, name}), [_, nmExp], _) =>
            if isClPkg pkg andalso (name = "FDEFINITION" orelse name = "SYMBOL-FUNCTION") then
              isDynTarget nmExp orelse walk nmExp
            else walk nmExp
        | C.App (C.FunRef (C.FunSym {pkg, name}), [nmExp], _) =>
            if isClPkg pkg andalso name = "FMAKUNBOUND" then
              isDynTarget nmExp orelse walk nmExp
            else walk nmExp
        | C.App (f, args, _) => walk f orelse List.exists walk args
        | C.MVCall (f, args, _) => walk f orelse List.exists walk args
        | C.MVProg1 (f, rest) => walk f orelse List.exists walk rest
        | C.Values es => List.exists walk es
        | C.If (c, t, f) => walk c orelse walk t orelse walk f
        | C.Progn es => List.exists (fn x => walkExp (isTop, x)) es
        | C.Let (bs, b) => List.exists (walk o #2) bs orelse walk b
        | C.Labels (bs, b) => List.exists (walkLam o #2) bs orelse walk b
        | C.Block {body, ...} => walk body
        | C.ReturnFrom {value, ...} => walk value
        | C.Tagbody {entry, segments, ...} => walk entry orelse List.exists (walk o #3) segments
        | C.Catch (t, b, _) => walk t orelse walk b
        | C.Throw (t, v, _) => walk t orelse walk v
        | C.UnwindProtect (p, c, _) => walk p orelse walk c
        | C.LoadTimeValue {form, ...} => walk form
        | C.PrimOp ("$defun", [nmExp, rhs], _) =>
            ((case (isTop, rhs) of
                (true, C.Lam _) => isDynTarget nmExp
              | _ => isDynTarget nmExp)
             orelse walk nmExp orelse walk rhs)
        | C.PrimOp ("$set-fdefinition", [nmExp, rhs], _) =>
            isDynTarget nmExp orelse walk nmExp orelse walk rhs
        | C.PrimOp ("$fmakunbound", [nmExp], _) =>
            isDynTarget nmExp orelse walk nmExp
        | C.PrimOp ("$register-macro", [nmExp, rhs], _) =>
            isDynTarget nmExp orelse walk nmExp orelse walk rhs
        | C.PrimOp ("$proclaim-notinline", [nmExp], _) =>
            isDynTarget nmExp orelse walk nmExp
        | C.PrimOp (_, args, _) => List.exists walk args
        | _ => false
      and walk e = walkExp (false, e)
    in
      walkExp (true, init)
    end

  fun foldCompiledRuntime (e : C.cl_exp) : C.cl_exp =
    let
      fun goLam ({id, name, spec, body, span} : C.cl_lam) : C.cl_lam =
        {
          id = id,
          name = name,
          spec = {
            req = #req spec,
            opt = List.map (fn {var, init, suppliedP} =>
                    {var = var, init = go init, suppliedP = suppliedP}) (#opt spec),
            rest = #rest spec,
            key = List.map (fn {key, var, init, suppliedP} =>
                    {key = key, var = var, init = go init, suppliedP = suppliedP}) (#key spec),
            allowOtherKeys = #allowOtherKeys spec,
            aux = List.map (fn {var, init} =>
                    {var = var, init = go init}) (#aux spec)
          },
          body = go body,
          span = span
        }
      and go (exp : C.cl_exp) : C.cl_exp =
        case exp of
          C.Lit _ => exp
        | C.LexRef _ => exp
        | C.LexSet (v, r) => C.LexSet (v, go r)
        | C.SpecRef _ => exp
        | C.SpecSet (sr, r) => C.SpecSet (sr, go r)
        | C.SpecBind (bs, b) => C.SpecBind (List.map (fn (sr, r) => (sr, go r)) bs, go b)
        | C.Progv (a, b, c) => C.Progv (go a, go b, go c)
        | C.FunRef _ => exp
        | C.Lam l => C.Lam (goLam l)
        | C.App (C.FunRef (C.FunSym {pkg, name}), [], _) =>
            if isClPkg pkg andalso
               (name = "%CTRL-COMPILED-RUNTIME-P"
                orelse name = "%COMPILED-RUNTIME-P"
                orelse name = "%ENV-COMPILED-RUNTIME-P"
                orelse name = "%PATH-COMPILED-RUNTIME-P"
                orelse name = "%XP-COMPILED-RUNTIME-P"
                orelse name = "%HT-COMPILED-RUNTIME-P")
            then C.Lit C.CT
            else exp
        | C.App (C.FunRef (C.FunSym {pkg, name}), [arg], sp) =>
            let val arg' = go arg in
              if isClPkg pkg andalso name = "COMPILED-FUNCTION-P" then
                (case arg' of C.Lam _ => C.Lit C.CT | _ => C.App (C.FunRef (C.FunSym {pkg = pkg, name = name}), [arg'], sp))
              else if isClPkg pkg andalso (name = "NOT" orelse name = "NULL") then
                (case arg' of C.Lit C.CNil => C.Lit C.CT | C.Lit _ => C.Lit C.CNil | _ => C.App (C.FunRef (C.FunSym {pkg = pkg, name = name}), [arg'], sp))
              else
                C.App (C.FunRef (C.FunSym {pkg = pkg, name = name}), [arg'], sp)
            end
        | C.App (f, args, sp) => C.App (go f, List.map go args, sp)
        | C.MVCall (f, args, sp) => C.MVCall (go f, List.map go args, sp)
        | C.MVProg1 (f, rest) => C.MVProg1 (go f, List.map go rest)
        | C.Values es => C.Values (List.map go es)
        | C.If (c, t, f) =>
            let val c' = go c in
              case c' of
                C.Lit C.CNil => go f
              | C.Lit _ => go t
              | _ => C.If (c', go t, go f)
            end
        | C.Progn es => mkProgn (List.map go es)
        | C.Let (bs, b) => C.Let (List.map (fn (v, r) => (v, go r)) bs, go b)
        | C.Labels (bs, b) => C.Labels (List.map (fn (v, l) => (v, goLam l)) bs, go b)
        | C.Block {id, name, escapes, span, body} =>
            C.Block {id = id, name = name, escapes = escapes, span = span, body = go body}
        | C.ReturnFrom {id, value, span} => C.ReturnFrom {id = id, value = go value, span = span}
        | C.Tagbody {id, escapes, span, entry, segments} =>
            C.Tagbody {
              id = id, escapes = escapes, span = span, entry = go entry,
              segments = List.map (fn (sid, tag, b) => (sid, tag, go b)) segments
            }
        | C.Go _ => exp
        | C.Catch (t, b, sp) => C.Catch (go t, go b, sp)
        | C.Throw (t, v, sp) => C.Throw (go t, go v, sp)
        | C.UnwindProtect (p, c, sp) => C.UnwindProtect (go p, go c, sp)
        | C.LoadTimeValue {id, form, readOnly, span} =>
            C.LoadTimeValue {id = id, form = go form, readOnly = readOnly, span = span}
        | C.PrimOp ("not", [arg], sp) =>
            (case go arg of
               C.Lit C.CNil => C.Lit C.CT
             | C.Lit _ => C.Lit C.CNil
             | arg' => C.PrimOp ("not", [arg'], sp))
        | C.PrimOp ("null", [arg], sp) =>
            (case go arg of
               C.Lit C.CNil => C.Lit C.CT
             | C.Lit _ => C.Lit C.CNil
             | arg' => C.PrimOp ("null", [arg'], sp))
        | C.PrimOp (nm, args, sp) => C.PrimOp (nm, List.map go args, sp)
    in
      go e
    end

  fun shakeDeadDefunsWithOptions (dropMacros : bool, dropDocs : bool, prog as {package, decls, init} : C.program) : C.program =
    let
      datatype top_item =
          TopDef of string * C.cl_exp
        | TopSide of C.cl_exp

      fun flattenSpine (e : C.cl_exp, acc : top_item list) : top_item list =
        case e of
          C.Progn es => List.foldl flattenSpine acc es
        | C.PrimOp ("$defun", [nmExp, C.Lam _], _) =>
            (case Option.mapPartial funNameKey (extractStaticFunName nmExp) of
               SOME k => TopDef (k, e) :: acc
             | NONE => TopSide e :: acc)
        | C.PrimOp ("$register-macro", _, _) =>
            if dropMacros then acc else TopSide e :: acc
        | C.PrimOp ("$register-compiler-macro", _, _) =>
            if dropMacros then acc else TopSide e :: acc
        | C.PrimOp ("$set-doc", _, _) =>
            if dropDocs then acc else TopSide e :: acc
        | _ => TopSide e :: acc

      val items = List.rev (flattenSpine (init, []))

      fun closeSubsysMask (m : int) : int =
        let
          fun hasBit (mask, id) =
            IntInf.andb (IntInf.fromInt mask, IntInf.<< (IntInf.fromInt 1, Word.fromInt id)) <> IntInf.fromInt 0
          fun setBit (mask, id) =
            IntInf.toInt (IntInf.orb (IntInf.fromInt mask, IntInf.<< (IntInf.fromInt 1, Word.fromInt id)))
          val m1 = if hasBit (m, 5) then setBit (setBit (m, 3), 4) else m
          val m2 = if hasBit (m1, 8) then setBit (setBit (setBit (m1, 2), 3), 6) else m1
          val m3 = if hasBit (m2, 7) then setBit (setBit (setBit (setBit (m2, 2), 3), 4), 6) else m2
          val m4 = if hasBit (m3, 6) then setBit (setBit (m3, 2), 3) else m3
          val m5 = if hasBit (m4, 3) then setBit (m4, 2) else m4
        in
          setBit (m5, 2)
        end

      val ensuredSubsysMaskOpt : int option =
        let
          fun findBarrier [] = NONE
            | findBarrier (TopSide (C.App (C.FunRef (C.FunSym {pkg = SOME "COMMON-LISP", name = "%ENSURE-SUBSYS"}),
                                            [C.Lit (C.CFix kFix)], _)) :: _) =
                if kFix = IntInf.fromInt ~1 then NONE
                else if IntInf.<= (kFix, IntInf.fromInt ~2) then
                  SOME (closeSubsysMask (IntInf.toInt (IntInf.- (IntInf.fromInt ~2, kFix))))
                else NONE
            | findBarrier (_ :: rest) = findBarrier rest
        in
          findBarrier items
        end

      fun isEvalHookSym ({pkg, name} : C.sym_ref) : bool =
        (isClPkg pkg andalso (name = "*%FDEF-ALIST*" orelse name = "*%COERCE-EXT-HOOK*"))
        orelse (dropMacros andalso pkg = SOME "RLISP-CLOS" andalso name = "*%CLOS-MACRO-P-HOOK*")

      fun isNilLit (C.Lit C.CNil) = true
        | isNilLit _ = false

      fun touchesEvalHook (e : C.cl_exp) : bool =
        case e of
          C.SpecSet (sr, r) => isEvalHookSym sr andalso not (isNilLit r)
        | C.Progn es => not (null es) andalso List.all touchesEvalHook es
        | C.Let (_, b) => touchesEvalHook b
        | _ => false

      fun registerSubsysId (C.App (C.FunRef (C.FunSym {pkg = SOME "COMMON-LISP", name = "%REGISTER-SUBSYS"}),
                                   [C.Lit (C.CFix sid), _], _)) =
            let val k = IntInf.toInt sid in if k >= 0 then SOME k else NONE end
        | registerSubsysId _ = NONE

      fun isRegisterSetfExpander (C.App (C.FunRef (C.FunSym {pkg = SOME "COMMON-LISP", name = "%REGISTER-SETF-EXPANDER"}), _, _)) = true
        | isRegisterSetfExpander _ = false

      fun isRegisterDeftype (C.App (C.FunRef (C.FunSym {pkg = SOME "COMMON-LISP", name = "%REGISTER-DEFTYPE"}), _, _)) = true
        | isRegisterDeftype _ = false

      fun keepTopSideInitial (e : C.cl_exp) : bool = not (touchesEvalHook e)

      val items =
        List.filter (fn TopSide e => keepTopSideInitial e | TopDef _ => true) items

      val defBodies : C.cl_exp list StringMap.map ref = ref StringMap.empty
      val () =
        List.app (fn TopDef (k, e) =>
            defBodies := StringMap.insert (!defBodies, k, e :: getOpt (StringMap.find (!defBodies, k), []))
          | TopSide _ => ()) items

      val liveSet = ref StringSet.empty
      val worklist : string list ref = ref []
      val seenSubsysMask = ref 0

      fun setSubsysBit (m : int, k : int) : int =
        if k >= 0 andalso k < 16 then
          IntInf.toInt (IntInf.orb (IntInf.fromInt m, IntInf.<< (IntInf.fromInt 1, Word.fromInt k)))
        else m

      fun hasSubsysBit (m : int, k : int) : bool =
        k >= 0 andalso k < 16 andalso
        IntInf.andb (IntInf.fromInt m, IntInf.<< (IntInf.fromInt 1, Word.fromInt k)) <> IntInf.fromInt 0

      fun markKey k =
        if StringSet.member (!liveSet, k) then ()
        else (liveSet := StringSet.add (!liveSet, k); worklist := k :: !worklist)

      fun markSymRef ({pkg = SOME p, name} : C.sym_ref) =
            (markKey ("F\000" ^ p ^ "\000" ^ name);
             markKey ("S\000" ^ p ^ "\000" ^ name))
        | markSymRef _ = ()

      fun markSpecialOnly ({pkg = SOME p, name} : C.sym_ref) =
            markKey ("S\000" ^ p ^ "\000" ^ name)
        | markSpecialOnly _ = ()

      fun scanDatumNested d =
        case d of
          C.CSym sr => markSpecialOnly sr
        | C.CCons (a, b) => (scanDatumNested a; scanDatumNested b)
        | C.CComp (a, b) => (scanDatumNested a; scanDatumNested b)
        | C.CVec v => Vector.app scanDatumNested v
        | C.CGraph {nodes, ...} =>
            Vector.app (fn C.GAtom a => scanDatumNested a | _ => ()) nodes
        | _ => ()

      fun scanDatumFull d =
        case d of
          C.CSym sr => markSymRef sr
        | C.CCons (a, b) => (scanDatumFull a; scanDatumFull b)
        | C.CComp (a, b) => (scanDatumFull a; scanDatumFull b)
        | C.CVec v => Vector.app scanDatumFull v
        | C.CGraph {nodes, ...} =>
            Vector.app (fn C.GAtom a => scanDatumFull a | _ => ()) nodes
        | _ => ()

      fun scanDatumUser d =
        case d of
          C.CSym sr => markSymRef sr
        | C.CCons (a, b) => (scanDatumNested a; scanDatumNested b)
        | C.CComp (a, b) => (scanDatumNested a; scanDatumNested b)
        | C.CVec v => Vector.app scanDatumNested v
        | C.CGraph {nodes, ...} =>
            Vector.app (fn C.GAtom a => scanDatumNested a | _ => ()) nodes
        | _ => ()

      fun scanLam scanD ({spec, body, ...} : C.cl_lam) =
        (List.app (scanExp scanD o #init) (#opt spec);
         List.app (scanExp scanD o #init) (#key spec);
         List.app (scanExp scanD o #init) (#aux spec);
         scanExp scanD body)
      and scanExp scanD (e : C.cl_exp) : unit =
        case e of
          C.Lit d => scanD d
        | C.LexRef _ => ()
        | C.LexSet (_, r) => scanExp scanD r
        | C.SpecRef sr => markSymRef sr
        | C.SpecSet (sr, r) => (markSymRef sr; scanExp scanD r)
        | C.SpecBind (bs, b) => (List.app (fn (sr, r) => (markSymRef sr; scanExp scanD r)) bs; scanExp scanD b)
        | C.Progv (a, b, c) => (scanExp scanD a; scanExp scanD b; scanExp scanD c)
        | C.FunRef fnm => (case funNameKey fnm of SOME k => markKey k | NONE => ())
        | C.Lam l => scanLam scanD l
        | C.App (f as C.FunRef (C.FunSym {pkg = SOME "COMMON-LISP", name = "%ENSURE-SUBSYS"}), args as [C.Lit (C.CFix kFix)], _) =>
            (if kFix >= IntInf.fromInt 0 andalso kFix <= IntInf.fromInt 8 then
               seenSubsysMask := setSubsysBit (!seenSubsysMask, IntInf.toInt kFix)
             else ();
             scanExp scanD f;
             List.app (scanExp scanD) args)
        | C.App (f, args, _) => (scanExp scanD f; List.app (scanExp scanD) args)
        | C.MVCall (f, args, _) => (scanExp scanD f; List.app (scanExp scanD) args)
        | C.MVProg1 (f, rest) => (scanExp scanD f; List.app (scanExp scanD) rest)
        | C.Values es => List.app (scanExp scanD) es
        | C.If (c, t, f) => (scanExp scanD c; scanExp scanD t; scanExp scanD f)
        | C.Progn es => List.app (scanExp scanD) es
        | C.Let (bs, b) => (List.app (scanExp scanD o #2) bs; scanExp scanD b)
        | C.Labels (bs, b) => (List.app (scanLam scanD o #2) bs; scanExp scanD b)
        | C.Block {body, ...} => scanExp scanD body
        | C.ReturnFrom {value, ...} => scanExp scanD value
        | C.Tagbody {entry, segments, ...} => (scanExp scanD entry; List.app (scanExp scanD o #3) segments)
        | C.Go _ => ()
        | C.Catch (t, b, _) => (scanExp scanD t; scanExp scanD b)
        | C.Throw (t, v, _) => (scanExp scanD t; scanExp scanD v)
        | C.UnwindProtect (p, c, _) => (scanExp scanD p; scanExp scanD c)
        | C.LoadTimeValue {form, ...} => scanExp scanD form
        | C.PrimOp (_, args, _) => List.app (scanExp scanD) args

      val activeSubsysMask =
        ref (case ensuredSubsysMaskOpt of NONE => 511 | SOME mask => mask)

      val subsysEnsureKeys : (int * string) list = [
        (0, "F\000COMMON-LISP\000%SETF-ENSURE-INIT"),
        (1, "F\000COMMON-LISP\000%PATH-ENSURE-INIT"),
        (2, "F\000RLISP-CLOS\000%CLOS-ENSURE-INIT"),
        (3, "F\000COMMON-LISP\000%COND-ENSURE-INIT"),
        (4, "F\000COMMON-LISP\000%XP-ENSURE-INIT"),
        (5, "F\000COMMON-LISP\000%FMT-ENSURE-INIT"),
        (6, "F\000RLISP-MOP\000%MOP-ENSURE-INIT"),
        (7, "F\000RLISP-GRAY\000%GRAY-ENSURE-INIT"),
        (8, "F\000RLISP-SEQUENCE-IMPL\000%EXT-SEQ-ENSURE-INIT")
      ]

      val smlBaseSeeds =
        (if not dropMacros then [("COMMON-LISP", "COMPILER-MACRO-FUNCTION")] else [])
        @ (if not dropDocs then [("COMMON-LISP", "%ENV-SET-DOCUMENTATION-IMPL")] else [])
      val () = List.app (fn (p, n) => markSymRef {pkg = SOME p, name = n}) smlBaseSeeds

      val deftypeItems : C.cl_exp list ref = ref []
      val subsysRegItems : (int * C.cl_exp) list ref = ref []
      val setfExpItems : C.cl_exp list ref = ref []

      fun isBarrierExp (C.App (C.FunRef (C.FunSym {pkg = SOME "COMMON-LISP", name = "%ENSURE-SUBSYS"}), _, _)) = true
        | isBarrierExp _ = false
      val userDefKeys : StringSet.set ref = ref StringSet.empty
      val seenBarrier = ref false
      val () =
        List.app (fn TopSide e =>
            if isBarrierExp e then seenBarrier := true
            else ()
          | TopDef (k, _) =>
            if !seenBarrier then userDefKeys := StringSet.add (!userDefKeys, k) else ()) items
      val inUser = ref false
      val () =
        List.app (fn TopSide e =>
            (if isBarrierExp e then inUser := true else ();
             if isRegisterDeftype e then deftypeItems := e :: !deftypeItems
             else
               case registerSubsysId e of
                 SOME sid => subsysRegItems := (sid, e) :: !subsysRegItems
               | NONE =>
                   if dropMacros andalso isRegisterSetfExpander e then
                     setfExpItems := e :: !setfExpItems
                   else
                     scanExp (if !inUser then scanDatumUser else scanDatumFull) e)
          | TopDef _ => ()) items

      val visited = ref StringSet.empty
      fun drain () =
        case !worklist of
          [] => ()
        | k :: rest =>
            (worklist := rest;
             if StringSet.member (!visited, k) then drain ()
             else
               (visited := StringSet.add (!visited, k);
                (case StringMap.find (!defBodies, k) of
                   SOME exps =>
                     let val scanD = if StringSet.member (!userDefKeys, k) then scanDatumUser else scanDatumFull in
                       List.app (fn C.PrimOp ("$defun", [_, C.Lam lam], _) => scanLam scanD lam
                                  | e => scanExp scanD e) exps
                     end
                 | NONE => ());
                drain ()))
      val () = drain ()

      val deftypeKeys = [
        "F\000COMMON-LISP\000TYPEP",
        "F\000COMMON-LISP\000SUBTYPEP",
        "F\000COMMON-LISP\000COERCE",
        "F\000COMMON-LISP\000UPGRADED-ARRAY-ELEMENT-TYPE",
        "F\000COMMON-LISP\000UPGRADED-COMPLEX-PART-TYPE",
        "F\000COMMON-LISP\000%EXPAND-DEFTYPE"
      ]

      fun collectSubsysEnsureBits () : int =
        List.foldl
          (fn ((k, key), acc) =>
             if StringSet.member (!liveSet, key) then setSubsysBit (acc, k) else acc)
          (!seenSubsysMask)
          subsysEnsureKeys

      val seededCond = ref false
      val seededMop = ref false
      val scannedSetfExp = ref (not dropMacros)
      val scannedSubsys = ref 0
      val deftypesDone = ref false

      fun resolveFixpoint () : unit =
        let
          val wantMask = closeSubsysMask (IntInf.toInt (IntInf.orb (IntInf.fromInt (!activeSubsysMask), IntInf.fromInt (collectSubsysEnsureBits ()))))
          val () = activeSubsysMask := wantMask
          val newBits = IntInf.toInt (IntInf.andb (IntInf.fromInt wantMask, IntInf.notb (IntInf.fromInt (!scannedSubsys))))
          val changed = ref false
        in
          if newBits <> 0 then
            (changed := true;
             scannedSubsys := IntInf.toInt (IntInf.orb (IntInf.fromInt (!scannedSubsys), IntInf.fromInt newBits));
             if hasSubsysBit (wantMask, 3) andalso not (!seededCond) then
               (seededCond := true;
                markSymRef {pkg = SOME "COMMON-LISP", name = "CERROR"};
                markSymRef {pkg = SOME "COMMON-LISP", name = "MAKE-CONDITION"})
             else ();
             if hasSubsysBit (wantMask, 6) andalso not (!seededMop) then
               (seededMop := true;
                markSymRef {pkg = SOME "RLISP-MOP", name = "CLASS-PROTOTYPE"})
             else ();
             if hasSubsysBit (wantMask, 0) andalso not (!scannedSetfExp) then
               (scannedSetfExp := true;
                List.app (scanExp scanDatumFull) (!setfExpItems))
             else ();
             List.app (fn (k, e) =>
               if hasSubsysBit (newBits, k) then scanExp scanDatumFull e else ()) (!subsysRegItems))
          else ();
          if not (!deftypesDone) andalso List.exists (fn k => StringSet.member (!liveSet, k)) deftypeKeys then
            (changed := true;
             deftypesDone := true;
             List.app (scanExp scanDatumFull) (!deftypeItems))
          else ();
          if not (null (!worklist)) orelse !changed then
            (drain (); resolveFixpoint ())
          else ()
        end
      val () = resolveFixpoint ()

      val deftypesNeeded = !deftypesDone
      val finalSubsysMask = !activeSubsysMask
      val setfExpNeeded = !scannedSetfExp

      val live = !liveSet
      val kept =
        List.mapPartial (fn TopSide e =>
                              if isRegisterDeftype e andalso not deftypesNeeded then NONE
                              else if isRegisterSetfExpander e andalso not setfExpNeeded then NONE
                              else
                                (case registerSubsysId e of
                                   SOME sid => if hasSubsysBit (finalSubsysMask, sid) then SOME e else NONE
                                 | NONE => SOME e)
                          | TopDef (k, e) => if StringSet.member (live, k) then SOME e else NONE) items
    in
      {package = package, decls = decls, init = mkProgn kept}
    end

  fun shakeDeadDefunsForced (prog : C.program) : C.program =
    shakeDeadDefunsWithOptions (false, false, prog)

  fun shakeDeadDefuns (prog : C.program) : C.program =
    if isEvalReachable prog orelse hasDynamicSymLookup prog then prog
    else shakeDeadDefunsForced prog

  fun optimizeWithConfig (budget : int, allowShake : bool, wholeMode : bool,
                          userEvalReach : bool, userDynSym : bool, userDynMut : bool,
                          dropMacros : bool, dropDocs : bool, opts : options, prog0 : C.program) : opt_result =
    let
      val pFolded =
        if wholeMode then
          {package = #package prog0, decls = #decls prog0, init = foldCompiledRuntime (#init prog0)}
        else prog0
      val pPreShook =
        if allowShake andalso not userEvalReach andalso not userDynSym then
          shakeDeadDefunsWithOptions (dropMacros, dropDocs, pFolded)
        else pFolded
      val (p1, startStamp) = freshenProgram pPreShook
      val p2 =
        if #assignConv opts then
          {package = #package p1,
           decls = #decls p1,
           init = convertAssignments (C.assignedVars (#init p1), #init p1)}
        else p1
      val (p3, _) =
        if #assignConv opts then freshenProgram p2 else (p1, startStamp)
      val nextStamp = ref (maxStampInExp (#init p3))
      val assignedRef = ref (C.assignedVars (#init p3))
      val inlineBudget = ref budget
      val allowTopInline = not userEvalReach

      fun loop (roundsLeft : int, p as {package, decls, init} : C.program) : C.program =
        if roundsLeft <= 0 then p
        else
          let
            val (init', didChange) =
              simplifyOnce (opts, nextStamp, assignedRef, inlineBudget, allowTopInline, wholeMode, userDynMut, init)
            val pNext = {package = package, decls = decls, init = init'}
          in
            if didChange then loop (roundsLeft - 1, pNext) else pNext
          end

      val maxRounds = if wholeMode andalso (userEvalReach orelse userDynSym) then 2 else 4
      val pSimplified = loop (maxRounds, p3)
      val pPostShook =
        if allowShake andalso not userEvalReach andalso not userDynSym then
          shakeDeadDefunsWithOptions (dropMacros, dropDocs, pSimplified)
        else pSimplified
      val pEsc = if #analyzeEscapes opts then markEscapes pPostShook else pPostShook
      val (pFinal, _) =
        if wholeMode andalso (userEvalReach orelse userDynSym) then (pEsc, 0)
        else freshenProgram pEsc
      val (lamInfo, varToLam, finalAssigned, progTouchesMV) = analyzeProgram (opts, pFinal)
      val evalReach = if wholeMode then userEvalReach else isEvalReachable pFinal
    in
      {
        program = pFinal,
        lamInfo = lamInfo,
        varToLam = varToLam,
        assignedVars = finalAssigned,
        progTouchesMV = progTouchesMV,
        evalReachable = evalReach
      }
    end

  fun optimize (opts : options, prog0 : C.program) : opt_result =
    let
      val evalR = isEvalReachable prog0
    in
      optimizeWithConfig (48, false, false, evalR, false, false, false, false, opts, prog0)
    end

  fun optimizeWhole (opts : options, prog0 : C.program) : opt_result =
    let
      val evalR = isWholeEvalReachable prog0
      val dynSym = hasDynamicSymLookup prog0
      val dynMut = hasUserDynamicFunMut prog0
      val dropM = not evalR andalso not dynSym andalso not (hasMacroUse prog0)
      val dropD = not evalR andalso not dynSym andalso not (hasDocUse prog0)
    in
      optimizeWithConfig (256, true, true, evalR, dynSym, dynMut, dropM, dropD, opts, prog0)
    end

  fun optimizeWholeMerged ({opts, stdlib, user} : {opts : options, stdlib : C.program, user : C.program}) : opt_result =
    let
      val userEvalR = isWholeEvalReachable user
      val userDynSym = hasDynamicSymLookup user
      val userDynMut = hasUserDynamicFunMut user
      val dropM = not userEvalR andalso not userDynSym andalso not (hasMacroUse user)
      val dropD = not userEvalR andalso not userDynSym andalso not (hasDocUse user)
      val merged : C.program = {
        package = #package user,
        decls = #decls stdlib @ #decls user,
        init = mkProgn [#init stdlib, #init user]
      }
    in
      optimizeWithConfig (256, true, true, userEvalR, userDynSym, userDynMut, dropM, dropD, opts, merged)
    end

  fun optimizeExp (opts : options, exp : C.cl_exp) : opt_result =
    optimize (opts, {package = NONE, decls = [], init = exp})
end
