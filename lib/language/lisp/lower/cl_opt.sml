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

  fun cmpChain (_ : 'a * 'a -> bool, []) : bool = true
    | cmpChain (_, [_]) = true
    | cmpChain (pred, a :: (rest as b :: _)) = pred (a, b) andalso cmpChain (pred, rest)

  fun foldPrimOp (nm : string, args : C.cl_exp list) : C.cl_exp option =
    case (nm, args) of
      ("+", _) =>
        (case extractFixnums args of
           SOME zs => SOME (C.Lit (C.CFix (List.foldl IntInf.+ (IntInf.fromInt 0) zs)))
         | NONE => NONE)
    | ("*", _) =>
        (case extractFixnums args of
           SOME zs => SOME (C.Lit (C.CFix (List.foldl IntInf.* (IntInf.fromInt 1) zs)))
         | NONE => NONE)
    | ("-", [C.Lit (C.CFix z)]) => SOME (C.Lit (C.CFix (IntInf.~ z)))
    | ("-", C.Lit (C.CFix z0) :: rest) =>
        (case extractFixnums rest of
           SOME zs => SOME (C.Lit (C.CFix (List.foldl (fn (x, acc) => IntInf.- (acc, x)) z0 zs)))
         | NONE => NONE)
    | ("1+", [C.Lit (C.CFix z)]) => SOME (C.Lit (C.CFix (IntInf.+ (z, IntInf.fromInt 1))))
    | ("1-", [C.Lit (C.CFix z)]) => SOME (C.Lit (C.CFix (IntInf.- (z, IntInf.fromInt 1))))
    | ("abs", [C.Lit (C.CFix z)]) => SOME (C.Lit (C.CFix (IntInf.abs z)))
    | ("zerop", [C.Lit (C.CFix z)]) => SOME (boolLit (z = IntInf.fromInt 0))
    | ("plusp", [C.Lit (C.CFix z)]) => SOME (boolLit (z > IntInf.fromInt 0))
    | ("minusp", [C.Lit (C.CFix z)]) => SOME (boolLit (z < IntInf.fromInt 0))
    | ("evenp", [C.Lit (C.CFix z)]) => SOME (boolLit (IntInf.rem (z, IntInf.fromInt 2) = IntInf.fromInt 0))
    | ("oddp", [C.Lit (C.CFix z)]) => SOME (boolLit (IntInf.rem (z, IntInf.fromInt 2) <> IntInf.fromInt 0))
    | ("=", _ :: _) =>
        (case extractFixnums args of
           SOME zs => SOME (boolLit (cmpChain (op=, zs)))
         | NONE => NONE)
    | ("<", _ :: _) =>
        (case extractFixnums args of
           SOME zs => SOME (boolLit (cmpChain (IntInf.<, zs)))
         | NONE => NONE)
    | (">", _ :: _) =>
        (case extractFixnums args of
           SOME zs => SOME (boolLit (cmpChain (IntInf.>, zs)))
         | NONE => NONE)
    | ("<=", _ :: _) =>
        (case extractFixnums args of
           SOME zs => SOME (boolLit (cmpChain (IntInf.<=, zs)))
         | NONE => NONE)
    | (">=", _ :: _) =>
        (case extractFixnums args of
           SOME zs => SOME (boolLit (cmpChain (IntInf.>=, zs)))
         | NONE => NONE)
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

  fun simplifyOnce (opts : options, nextStamp : int ref, assigned : IntSet.set, exp : C.cl_exp) : C.cl_exp * bool =
    let
      val changed = ref false
      fun mark () = changed := true
      fun fresh () = let val s = !nextStamp in nextStamp := s + 1; s end

      fun goLam (env : subst_val IntMap.map, {id, name, spec, body, span} : C.cl_lam) : C.cl_lam =
        {
          id = id,
          name = name,
          spec = {
            req = #req spec,
            opt = List.map (fn {var, init, suppliedP} => {var = var, init = go (env, init), suppliedP = suppliedP}) (#opt spec),
            rest = #rest spec,
            key = List.map (fn {key, var, init, suppliedP} => {key = key, var = var, init = go (env, init), suppliedP = suppliedP}) (#key spec),
            allowOtherKeys = #allowOtherKeys spec,
            aux = List.map (fn {var, init} => {var = var, init = go (env, init)}) (#aux spec)
          },
          body = go (env, body),
          span = span
        }

      and go (env : subst_val IntMap.map, e : C.cl_exp) : C.cl_exp =
        case e of
          C.Lit _ => e
        | C.LexRef v =>
            (case IntMap.find (env, v) of
               SOME (SVVar v') => (mark (); C.LexRef v')
             | SOME (SVLit d) => (mark (); C.Lit d)
             | NONE => e)
        | C.LexSet (v, rhs) =>
            let val rhs' = go (env, rhs) in
              if #pruneDeadCont opts andalso isDivergingExp rhs' then (mark (); rhs')
              else C.LexSet (v, rhs')
            end
        | C.SpecRef _ => e
        | C.SpecSet (sr, rhs) =>
            let val rhs' = go (env, rhs) in
              if #pruneDeadCont opts andalso isDivergingExp rhs' then (mark (); rhs')
              else C.SpecSet (sr, rhs')
            end
        | C.SpecBind (bs, body) =>
            let
              val bs' = List.map (fn (sr, r) => (sr, go (env, r))) bs
              val body' = go (env, body)
            in
              if null bs' then (mark (); body')
              else C.SpecBind (bs', body')
            end
        | C.Progv (s, v, body) =>
            C.Progv (go (env, s), go (env, v), go (env, body))
        | C.FunRef _ => e
        | C.Lam lam => C.Lam (goLam (env, lam))
        | C.App (f, args, sp) =>
            let
              val f' = go (env, f)
              val args' = List.map (fn a => go (env, a)) args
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
                      if #betaReduce opts then
                        case f' of
                          C.Lam {spec, body, ...} =>
                            if isSimpleFixedSpec spec andalso List.length (#req spec) = List.length args' then
                              (mark ();
                               if null (#req spec) then body
                               else C.Let (ListPair.zip (#req spec, args'), body))
                            else
                              C.App (f', args', sp)
                        | _ => C.App (f', args', sp)
                      else
                        C.App (f', args', sp)
                end
            end
        | C.MVCall (f, args, sp) =>
            let
              val f' = go (env, f)
              val args' = List.map (fn a => go (env, a)) args
            in
              if #fuseMV opts then
                case flattenMVArgs args' of
                  SOME flatArgs =>
                    (mark ();
                     go (IntMap.empty, C.App (f', flatArgs, sp)))
                | NONE => C.MVCall (f', args', sp)
              else
                C.MVCall (f', args', sp)
            end
        | C.MVProg1 (first, rest) =>
            let
              val first' = go (env, first)
              val rest' = List.map (fn a => go (env, a)) rest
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
            let val es' = List.map (fn a => go (env, a)) es in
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
            let val c' = go (env, c) in
              if #pruneDeadCont opts andalso isDivergingExp c' then (mark (); c')
              else if #foldConstants opts then
                case c' of
                  C.Lit C.CNil => (mark (); go (env, f))
                | C.Lit _ => (mark (); go (env, t))
                | C.Lam _ => (mark (); go (env, t))
                | _ => C.If (c', go (env, t), go (env, f))
              else
                C.If (c', go (env, t), go (env, f))
            end
        | C.Progn es =>
            let
              val es' = List.map (fn a => go (env, a)) es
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
                    let val r' = go (env, r) in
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
                    fun split ([], env', revKept) = (env', List.rev revKept)
                      | split ((v, r) :: rest, env', revKept) =
                          if #foldConstants opts andalso not (IntSet.member (assigned, v)) then
                            case r of
                              C.LexRef u =>
                                if not (IntSet.member (assigned, u)) then
                                  (mark (); split (rest, IntMap.insert (env', v, SVVar u), revKept))
                                else
                                  split (rest, env', (v, r) :: revKept)
                            | C.Lit d =>
                                if isImmediateLit d then
                                  (mark (); split (rest, IntMap.insert (env', v, SVLit d), revKept))
                                else
                                  split (rest, env', (v, r) :: revKept)
                            | _ => split (rest, env', (v, r) :: revKept)
                          else
                            split (rest, env', (v, r) :: revKept)
                    val (env', kept) = split (bs0, env, [])
                    val body' = go (env', body)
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
              val bs' = List.map (fn (v, lam) => (v, goLam (env, lam))) bs
              val body' = go (env, body)
            in
              C.Labels (bs', body')
            end
        | C.Block {id, name, escapes, body, span} =>
            C.Block {id = id, name = name, escapes = escapes, body = go (env, body), span = span}
        | C.ReturnFrom {id, value, span} =>
            C.ReturnFrom {id = id, value = go (env, value), span = span}
        | C.Tagbody {id, escapes, entry, segments, span} =>
            C.Tagbody {
              id = id,
              escapes = escapes,
              entry = go (env, entry),
              segments = List.map (fn (sid, lbl, b) => (sid, lbl, go (env, b))) segments,
              span = span
            }
        | C.Go _ => e
        | C.Catch (tag, body, sp) =>
            let val tag' = go (env, tag) in
              if #pruneDeadCont opts andalso isDivergingExp tag' then (mark (); tag')
              else C.Catch (tag', go (env, body), sp)
            end
        | C.Throw (tag, value, sp) =>
            let val tag' = go (env, tag) in
              if #pruneDeadCont opts andalso isDivergingExp tag' then (mark (); tag')
              else C.Throw (tag', go (env, value), sp)
            end
        | C.UnwindProtect (prot, clean, sp) =>
            C.UnwindProtect (go (env, prot), go (env, clean), sp)
        | C.LoadTimeValue {id, form, readOnly, span} =>
            C.LoadTimeValue {id = id, form = go (IntMap.empty, form), readOnly = readOnly, span = span}
        | C.PrimOp (nm, args, sp) =>
            let
              val args' = List.map (fn a => go (env, a)) args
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
                          if #foldConstants opts then foldPrimOp (nm, args')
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

      val exp' = go (IntMap.empty, exp)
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

  fun optimize (opts : options, prog0 : C.program) : opt_result =
    let
      val (p1, startStamp) = freshenProgram prog0
      val p2 =
        if #assignConv opts then
          {package = #package p1,
           decls = #decls p1,
           init = convertAssignments (C.assignedVars (#init p1), #init p1)}
        else p1
      val (p3, startStamp2) =
        if #assignConv opts then freshenProgram p2 else (p1, startStamp)
      val nextStamp = ref startStamp2
      val assigned = C.assignedVars (#init p3)

      fun loop (roundsLeft : int, p as {package, decls, init} : C.program) : C.program =
        if roundsLeft <= 0 then p
        else
          let
            val (init', didChange) = simplifyOnce (opts, nextStamp, assigned, init)
            val pNext = {package = package, decls = decls, init = init'}
          in
            if didChange then loop (roundsLeft - 1, pNext) else pNext
          end

      val pSimplified = loop (4, p3)
      val pEsc = if #analyzeEscapes opts then markEscapes pSimplified else pSimplified
      val (pFinal, _) = freshenProgram pEsc
      val (lamInfo, varToLam, finalAssigned, progTouchesMV) = analyzeProgram (opts, pFinal)
      val evalReach = isEvalReachable pFinal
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

  fun optimizeExp (opts : options, exp : C.cl_exp) : opt_result =
    optimize (opts, {package = NONE, decls = [], init = exp})
end
