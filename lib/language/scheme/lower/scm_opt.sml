(* ScmCore optimizer, constant folder, call-with-values fuser, primitive
   specializer, and continuation-freedom analysis (scm_opt_sig.sml).

   Implements: SCM_OPT *)
structure ScmOpt :> SCM_OPT =
struct
  structure C = ScmCore

  type known_global = {
    lib : C.lib_ref,
    slot : int,
    contFree : bool,
    total : bool
  }

  type options = {
    fixLetrec : bool,
    assignConv : bool,
    foldConstants : bool,
    fuseCallWithValues : bool,
    specializePrims : bool,
    betaReduce : bool,
    analyzeContFree : bool,
    knownGlobals : known_global list
  }

  val defaultOptions : options = {
    fixLetrec = true,
    assignConv = true,
    foldConstants = true,
    fuseCallWithValues = true,
    specializePrims = true,
    betaReduce = true,
    analyzeContFree = true,
    knownGlobals = []
  }

  type lam_info = {
    id : int,
    name : string option,
    contFree : bool,
    total : bool,
    canDirect : bool,
    escaping : bool,
    clauses : (C.arity * int list) list,
    results : int option,
    span : C.span
  }

  type opt_result = {
    program : C.program,
    lamInfo : lam_info IntMap.map,
    varToLam : int IntMap.map,
    progContFree : bool,
    progTotal : bool,
    evalReachable : bool,
    fusesValues : bool
  }

  val fixMin : IntInf.int = IntInf.~ (IntInf.pow (IntInf.fromInt 2, 62))
  val fixMax : IntInf.int = IntInf.- (IntInf.pow (IntInf.fromInt 2, 62), IntInf.fromInt 1)

  fun fitsFixnum (z : IntInf.int) : bool =
    IntInf.>= (z, fixMin) andalso IntInf.<= (z, fixMax)

  fun isValidScalar (c : int) : bool =
    c >= 0 andalso c <= 0x10FFFF andalso (c < 0xD800 orelse c > 0xDFFF)

  fun findMatchingClause (clauses : (C.arity * int list * C.core_exp) list, argc : int)
      : (int * C.arity * int list * C.core_exp) option =
    let
      fun go (_, []) = NONE
        | go (idx, (ar, ps, body) :: rest) =
            if C.arityAccepts (ar, argc) then SOME (idx, ar, ps, body)
            else go (idx + 1, rest)
    in
      go (0, clauses)
    end

  fun isEvalName (nm : string) : bool =
    nm = "eval"
    orelse nm = "load"
    orelse nm = "environment"
    orelse nm = "interaction-environment"
    orelse nm = "scheme-report-environment"
    orelse nm = "null-environment"

  fun isEvalReachable ({init, ...} : C.program) : bool =
    let
      fun walk (e : C.core_exp) : bool =
        case e of
          C.Lit _ => false
        | C.Var _ => false
        | C.Global ({name, ...}, _) => isEvalName name
        | C.SetVar (_, rhs) => walk rhs
        | C.SetGlobal ({name, ...}, _, rhs) => isEvalName name orelse walk rhs
        | C.Lam {clauses, ...} => List.exists (fn (_, _, b) => walk b) clauses
        | C.App (f, args, _) => walk f orelse List.exists walk args
        | C.If (c, t, f) => walk c orelse walk t orelse walk f
        | C.Begin es => List.exists walk es
        | C.Let (bs, body) => List.exists (fn (_, r) => walk r) bs orelse walk body
        | C.LetrecStar (bs, body) => List.exists (fn (_, r) => walk r) bs orelse walk body
        | C.PrimOp (nm, args, _) => isEvalName nm orelse List.exists walk args
        | C.CallCC (f, _) => walk f
        | C.Values es => List.exists walk es
        | C.CallWithValues (p, c, _) => walk p orelse walk c
        | C.DynamicWind (b, t, a, _) => walk b orelse walk t orelse walk a
        | C.WithExnHandler (h, t, _) => walk h orelse walk t
        | C.Raise (ex, _) => walk ex
        | C.RaiseContinuable (ex, _) => walk ex
    in
      walk init
    end

  (* ---- Alpha-renaming to ensure globally unique Var stamps and Lam IDs ---- *)

  fun freshenProgram ({globals, init} : C.program) : C.program * int =
    let
      val nextVar = ref 1
      val nextLam = ref 1
      fun freshVar () = let val v = !nextVar in nextVar := v + 1; v end
      fun freshLam () = let val l = !nextLam in nextLam := l + 1; l end
      fun lookup (ren : int IntMap.map, v : int) : int =
        case IntMap.find (ren, v) of SOME v' => v' | NONE => v
      fun bindList (ren : int IntMap.map, vs : int list) : int IntMap.map * int list =
        let
          fun step (v, (m, acc)) =
            let val v' = freshVar () in
              (IntMap.insert (m, v, v'), v' :: acc)
            end
          val (m', revVs) = List.foldl step (ren, []) vs
        in
          (m', List.rev revVs)
        end
      fun go (ren : int IntMap.map, e : C.core_exp) : C.core_exp =
        case e of
          C.Lit _ => e
        | C.Var v => C.Var (lookup (ren, v))
        | C.Global _ => e
        | C.SetVar (v, rhs) => C.SetVar (lookup (ren, v), go (ren, rhs))
        | C.SetGlobal (lib, slot, rhs) => C.SetGlobal (lib, slot, go (ren, rhs))
        | C.Lam {name, clauses, span, ...} =>
            let
              val id' = freshLam ()
              val clauses' =
                List.map (fn (ar, ps, body) =>
                  let val (ren', ps') = bindList (ren, ps) in
                    (ar, ps', go (ren', body))
                  end) clauses
            in
              C.Lam {id = id', name = name, clauses = clauses', span = span}
            end
        | C.App (f, args, sp) => C.App (go (ren, f), List.map (fn a => go (ren, a)) args, sp)
        | C.If (c, t, f) => C.If (go (ren, c), go (ren, t), go (ren, f))
        | C.Begin es => C.Begin (List.map (fn x => go (ren, x)) es)
        | C.Let (bs, body) =>
            let
              val rhss' = List.map (fn (_, r) => go (ren, r)) bs
              val (ren', vs') = bindList (ren, List.map #1 bs)
            in
              C.Let (ListPair.zip (vs', rhss'), go (ren', body))
            end
        | C.LetrecStar (bs, body) =>
            let
              val (ren', vs') = bindList (ren, List.map #1 bs)
              val rhss' = List.map (fn (_, r) => go (ren', r)) bs
            in
              C.LetrecStar (ListPair.zip (vs', rhss'), go (ren', body))
            end
        | C.PrimOp (nm, args, sp) => C.PrimOp (nm, List.map (fn a => go (ren, a)) args, sp)
        | C.CallCC (f, sp) => C.CallCC (go (ren, f), sp)
        | C.Values es => C.Values (List.map (fn x => go (ren, x)) es)
        | C.CallWithValues (p, c, sp) => C.CallWithValues (go (ren, p), go (ren, c), sp)
        | C.DynamicWind (b, t, a, sp) => C.DynamicWind (go (ren, b), go (ren, t), go (ren, a), sp)
        | C.WithExnHandler (h, t, sp) => C.WithExnHandler (go (ren, h), go (ren, t), sp)
        | C.Raise (ex, sp) => C.Raise (go (ren, ex), sp)
        | C.RaiseContinuable (ex, sp) => C.RaiseContinuable (go (ren, ex), sp)
      val init' = go (IntMap.empty, init)
    in
      ({globals = globals, init = init'}, !nextVar)
    end

  (* ---- Constant folding helpers ---- *)

  fun isImmediateConst (d : C.const_datum) : bool =
    case d of
      C.CNull => true
    | C.CBool _ => true
    | C.CVoid => true
    | C.CEof => true
    | C.CChar _ => true
    | C.CSym _ => true
    | C.CInt z => fitsFixnum z
    | _ => false

  fun isPureExp (e : C.core_exp) : bool =
    case e of
      C.Lit _ => true
    | C.Var _ => true
    | C.Lam _ => true
    | C.If (c, t, f) => isPureExp c andalso isPureExp t andalso isPureExp f
    | C.Begin es => List.all isPureExp es
    | C.Let (bs, body) => List.all (fn (_, r) => isPureExp r) bs andalso isPureExp body
    | C.LetrecStar (bs, body) => List.all (fn (_, r) => isPureExp r) bs andalso isPureExp body
    | C.PrimOp (nm, args, _) => C.isTotalPrimOp nm andalso List.all isPureExp args
    | C.Values es => List.all isPureExp es
    | _ => false

  fun mkBegin [] = C.Lit C.CVoid
    | mkBegin [e] = e
    | mkBegin es =
        let
          fun flatten [] = []
            | flatten (C.Begin xs :: rest) = flatten xs @ flatten rest
            | flatten (x :: rest) = x :: flatten rest
          fun dropPure [] = []
            | dropPure [last] = [last]
            | dropPure (e :: rest) =
                if isPureExp e then dropPure rest else e :: dropPure rest
        in
          case dropPure (flatten es) of
            [] => C.Lit C.CVoid
          | [x] => x
          | xs => C.Begin xs
        end

  fun constIsPair (C.CPair _) = SOME true
    | constIsPair (C.CGraph {root, nodes}) =
        (case Vector.sub (nodes, root) of
           C.GPair _ => SOME true
         | C.GVec _ => SOME false
         | C.GAtom a => constIsPair a)
    | constIsPair _ = SOME false

  fun constIsVec (C.CVec _) = SOME true
    | constIsVec (C.CGraph {root, nodes}) =
        (case Vector.sub (nodes, root) of
           C.GVec _ => SOME true
         | C.GPair _ => SOME false
         | C.GAtom a => constIsVec a)
    | constIsVec _ = SOME false

  fun constIsNull (C.CNull) = SOME true
    | constIsNull (C.CGraph {root, nodes}) =
        (case Vector.sub (nodes, root) of
           C.GAtom a => constIsNull a
         | _ => SOME false)
    | constIsNull _ = SOME false

  fun extractInts ([] : C.core_exp list) : IntInf.int list option = SOME []
    | extractInts (C.Lit (C.CInt z) :: rest) =
        (case extractInts rest of SOME zs => SOME (z :: zs) | NONE => NONE)
    | extractInts _ = NONE

  fun extractChars ([] : C.core_exp list) : int list option = SOME []
    | extractChars (C.Lit (C.CChar c) :: rest) =
        (case extractChars rest of SOME cs => SOME (c :: cs) | NONE => NONE)
    | extractChars _ = NONE

  fun extractBools ([] : C.core_exp list) : bool list option = SOME []
    | extractBools (C.Lit (C.CBool b) :: rest) =
        (case extractBools rest of SOME bs => SOME (b :: bs) | NONE => NONE)
    | extractBools _ = NONE

  fun extractSyms ([] : C.core_exp list) : string list option = SOME []
    | extractSyms (C.Lit (C.CSym s) :: rest) =
        (case extractSyms rest of SOME ss => SOME (s :: ss) | NONE => NONE)
    | extractSyms _ = NONE

  fun cmpChain (_ : 'a * 'a -> bool, []) : bool = true
    | cmpChain (_, [_]) = true
    | cmpChain (pred, a :: (rest as b :: _)) = pred (a, b) andalso cmpChain (pred, rest)

  fun foldPrimOp (nm : string, args : C.core_exp list) : C.core_exp option =
    case (nm, args) of
      ("+", _) =>
        (case extractInts args of
           SOME zs => SOME (C.Lit (C.CInt (List.foldl IntInf.+ (IntInf.fromInt 0) zs)))
         | NONE => NONE)
    | ("*", _) =>
        (case extractInts args of
           SOME zs => SOME (C.Lit (C.CInt (List.foldl IntInf.* (IntInf.fromInt 1) zs)))
         | NONE => NONE)
    | ("-", [C.Lit (C.CInt z)]) => SOME (C.Lit (C.CInt (IntInf.~ z)))
    | ("-", C.Lit (C.CInt z0) :: rest) =>
        (case extractInts rest of
           SOME zs => SOME (C.Lit (C.CInt (List.foldl (fn (x, acc) => IntInf.- (acc, x)) z0 zs)))
         | NONE => NONE)
    | ("quotient", [C.Lit (C.CInt a), C.Lit (C.CInt b)]) =>
        if b = 0 then NONE else SOME (C.Lit (C.CInt (IntInf.quot (a, b))))
    | ("remainder", [C.Lit (C.CInt a), C.Lit (C.CInt b)]) =>
        if b = 0 then NONE else SOME (C.Lit (C.CInt (IntInf.rem (a, b))))
    | ("modulo", [C.Lit (C.CInt a), C.Lit (C.CInt b)]) =>
        if b = 0 then NONE else SOME (C.Lit (C.CInt (IntInf.mod (a, b))))
    | ("abs", [C.Lit (C.CInt a)]) => SOME (C.Lit (C.CInt (IntInf.abs a)))
    | ("min", C.Lit (C.CInt z0) :: rest) =>
        (case extractInts rest of
           SOME zs => SOME (C.Lit (C.CInt (List.foldl IntInf.min z0 zs)))
         | NONE => NONE)
    | ("max", C.Lit (C.CInt z0) :: rest) =>
        (case extractInts rest of
           SOME zs => SOME (C.Lit (C.CInt (List.foldl IntInf.max z0 zs)))
         | NONE => NONE)
    | ("gcd", _) =>
        (case extractInts args of
           SOME zs => SOME (C.Lit (C.CInt (List.foldl Rational.gcd (IntInf.fromInt 0) zs)))
         | NONE => NONE)
    | ("lcm", _) =>
        (case extractInts args of
           SOME zs => SOME (C.Lit (C.CInt (List.foldl Rational.lcm (IntInf.fromInt 1) zs)))
         | NONE => NONE)
    | ("zero?", [C.Lit (C.CInt z)]) => SOME (C.Lit (C.CBool (z = 0)))
    | ("positive?", [C.Lit (C.CInt z)]) => SOME (C.Lit (C.CBool (z > 0)))
    | ("negative?", [C.Lit (C.CInt z)]) => SOME (C.Lit (C.CBool (z < 0)))
    | ("even?", [C.Lit (C.CInt z)]) => SOME (C.Lit (C.CBool (z mod 2 = 0)))
    | ("odd?", [C.Lit (C.CInt z)]) => SOME (C.Lit (C.CBool (z mod 2 <> 0)))
    | ("=", _ :: _ :: _) =>
        (case extractInts args of
           SOME zs => SOME (C.Lit (C.CBool (cmpChain (op=, zs))))
         | NONE => NONE)
    | ("<", _ :: _ :: _) =>
        (case extractInts args of
           SOME zs => SOME (C.Lit (C.CBool (cmpChain (IntInf.<, zs))))
         | NONE => NONE)
    | (">", _ :: _ :: _) =>
        (case extractInts args of
           SOME zs => SOME (C.Lit (C.CBool (cmpChain (IntInf.>, zs))))
         | NONE => NONE)
    | ("<=", _ :: _ :: _) =>
        (case extractInts args of
           SOME zs => SOME (C.Lit (C.CBool (cmpChain (IntInf.<=, zs))))
         | NONE => NONE)
    | (">=", _ :: _ :: _) =>
        (case extractInts args of
           SOME zs => SOME (C.Lit (C.CBool (cmpChain (IntInf.>=, zs))))
         | NONE => NONE)
    | ("fx+", [C.Lit (C.CInt a), C.Lit (C.CInt b)]) =>
        if fitsFixnum a andalso fitsFixnum b andalso fitsFixnum (a + b) then
          SOME (C.Lit (C.CInt (a + b)))
        else NONE
    | ("fx-", [C.Lit (C.CInt a), C.Lit (C.CInt b)]) =>
        if fitsFixnum a andalso fitsFixnum b andalso fitsFixnum (a - b) then
          SOME (C.Lit (C.CInt (a - b)))
        else NONE
    | ("fx*", [C.Lit (C.CInt a), C.Lit (C.CInt b)]) =>
        if fitsFixnum a andalso fitsFixnum b andalso fitsFixnum (a * b) then
          SOME (C.Lit (C.CInt (a * b)))
        else NONE
    | ("fx=?", _ :: _ :: _) =>
        (case extractInts args of
           SOME zs => if List.all fitsFixnum zs then SOME (C.Lit (C.CBool (cmpChain (op=, zs)))) else NONE
         | NONE => NONE)
    | ("fx<?", _ :: _ :: _) =>
        (case extractInts args of
           SOME zs => if List.all fitsFixnum zs then SOME (C.Lit (C.CBool (cmpChain (IntInf.<, zs)))) else NONE
         | NONE => NONE)
    | ("fx>?", _ :: _ :: _) =>
        (case extractInts args of
           SOME zs => if List.all fitsFixnum zs then SOME (C.Lit (C.CBool (cmpChain (IntInf.>, zs)))) else NONE
         | NONE => NONE)
    | ("fx<=?", _ :: _ :: _) =>
        (case extractInts args of
           SOME zs => if List.all fitsFixnum zs then SOME (C.Lit (C.CBool (cmpChain (IntInf.<=, zs)))) else NONE
         | NONE => NONE)
    | ("fx>=?", _ :: _ :: _) =>
        (case extractInts args of
           SOME zs => if List.all fitsFixnum zs then SOME (C.Lit (C.CBool (cmpChain (IntInf.>=, zs)))) else NONE
         | NONE => NONE)
    | ("not", [C.Lit (C.CBool false)]) => SOME (C.Lit (C.CBool true))
    | ("not", [C.Lit _]) => SOME (C.Lit (C.CBool false))
    | ("boolean=?", _ :: _ :: _) =>
        (case extractBools args of
           SOME bs => SOME (C.Lit (C.CBool (cmpChain (op=, bs))))
         | NONE => NONE)
    | ("symbol=?", _ :: _ :: _) =>
        (case extractSyms args of
           SOME ss => SOME (C.Lit (C.CBool (cmpChain (op=, ss))))
         | NONE => NONE)
    | ("char->integer", [C.Lit (C.CChar c)]) => SOME (C.Lit (C.CInt (IntInf.fromInt c)))
    | ("integer->char", [C.Lit (C.CInt z)]) =>
        (let val c = IntInf.toInt z in
           if isValidScalar c then SOME (C.Lit (C.CChar c)) else NONE
         end handle Overflow => NONE)
    | ("char=?", _ :: _ :: _) =>
        (case extractChars args of SOME cs => SOME (C.Lit (C.CBool (cmpChain (op=, cs)))) | NONE => NONE)
    | ("char<?", _ :: _ :: _) =>
        (case extractChars args of SOME cs => SOME (C.Lit (C.CBool (cmpChain (op<, cs)))) | NONE => NONE)
    | ("char>?", _ :: _ :: _) =>
        (case extractChars args of SOME cs => SOME (C.Lit (C.CBool (cmpChain (op>, cs)))) | NONE => NONE)
    | ("char<=?", _ :: _ :: _) =>
        (case extractChars args of SOME cs => SOME (C.Lit (C.CBool (cmpChain (op<=, cs)))) | NONE => NONE)
    | ("char>=?", _ :: _ :: _) =>
        (case extractChars args of SOME cs => SOME (C.Lit (C.CBool (cmpChain (op>=, cs)))) | NONE => NONE)
    | ("null?", [C.Lit d]) => Option.map (fn b => C.Lit (C.CBool b)) (constIsNull d)
    | ("pair?", [C.Lit d]) => Option.map (fn b => C.Lit (C.CBool b)) (constIsPair d)
    | ("vector?", [C.Lit d]) => Option.map (fn b => C.Lit (C.CBool b)) (constIsVec d)
    | ("boolean?", [C.Lit (C.CBool _)]) => SOME (C.Lit (C.CBool true))
    | ("boolean?", [C.Lit _]) => SOME (C.Lit (C.CBool false))
    | ("char?", [C.Lit (C.CChar _)]) => SOME (C.Lit (C.CBool true))
    | ("char?", [C.Lit _]) => SOME (C.Lit (C.CBool false))
    | ("symbol?", [C.Lit (C.CSym _)]) => SOME (C.Lit (C.CBool true))
    | ("symbol?", [C.Lit _]) => SOME (C.Lit (C.CBool false))
    | ("string?", [C.Lit (C.CStr _)]) => SOME (C.Lit (C.CBool true))
    | ("string?", [C.Lit _]) => SOME (C.Lit (C.CBool false))
    | ("bytevector?", [C.Lit (C.CBytes _)]) => SOME (C.Lit (C.CBool true))
    | ("bytevector?", [C.Lit _]) => SOME (C.Lit (C.CBool false))
    | ("procedure?", [C.Lit _]) => SOME (C.Lit (C.CBool false))
    | ("procedure?", [C.Lam _]) => SOME (C.Lit (C.CBool true))
    | ("eof-object?", [C.Lit C.CEof]) => SOME (C.Lit (C.CBool true))
    | ("eof-object?", [C.Lit _]) => SOME (C.Lit (C.CBool false))
    | ("void?", [C.Lit C.CVoid]) => SOME (C.Lit (C.CBool true))
    | ("void?", [C.Lit _]) => SOME (C.Lit (C.CBool false))
    | ("number?", [C.Lit (C.CInt _)]) => SOME (C.Lit (C.CBool true))
    | ("number?", [C.Lit (C.CRat _)]) => SOME (C.Lit (C.CBool true))
    | ("number?", [C.Lit (C.CFlo _)]) => SOME (C.Lit (C.CBool true))
    | ("number?", [C.Lit (C.CComp _)]) => SOME (C.Lit (C.CBool true))
    | ("number?", [C.Lit _]) => SOME (C.Lit (C.CBool false))
    | ("fixnum?", [C.Lit (C.CInt z)]) => SOME (C.Lit (C.CBool (fitsFixnum z)))
    | ("fixnum?", [C.Lit _]) => SOME (C.Lit (C.CBool false))
    | ("eq?", [C.Lit a, C.Lit b]) =>
        (case (a, b) of
           (C.CNull, C.CNull) => SOME (C.Lit (C.CBool true))
         | (C.CBool x, C.CBool y) => SOME (C.Lit (C.CBool (x = y)))
         | (C.CVoid, C.CVoid) => SOME (C.Lit (C.CBool true))
         | (C.CEof, C.CEof) => SOME (C.Lit (C.CBool true))
         | (C.CChar x, C.CChar y) => SOME (C.Lit (C.CBool (x = y)))
         | (C.CSym x, C.CSym y) => SOME (C.Lit (C.CBool (x = y)))
         | (C.CInt x, C.CInt y) => SOME (C.Lit (C.CBool (x = y)))
         | _ => NONE)
    | ("eqv?", [C.Lit a, C.Lit b]) =>
        (case (a, b) of
           (C.CNull, C.CNull) => SOME (C.Lit (C.CBool true))
         | (C.CBool x, C.CBool y) => SOME (C.Lit (C.CBool (x = y)))
         | (C.CVoid, C.CVoid) => SOME (C.Lit (C.CBool true))
         | (C.CEof, C.CEof) => SOME (C.Lit (C.CBool true))
         | (C.CChar x, C.CChar y) => SOME (C.Lit (C.CBool (x = y)))
         | (C.CSym x, C.CSym y) => SOME (C.Lit (C.CBool (x = y)))
         | (C.CInt x, C.CInt y) => SOME (C.Lit (C.CBool (x = y)))
         | _ => NONE)
    | _ => NONE

  fun specializePrimOp (nm : string, args : C.core_exp list, sp : C.span) : C.core_exp =
    case (nm, args) of
      ("+", []) => C.Lit (C.CInt (IntInf.fromInt 0))
    | ("*", []) => C.Lit (C.CInt (IntInf.fromInt 1))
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

  (* ---- CallWithValues fusion ---- *)

  fun noCallCC (e : C.core_exp) : bool =
    case e of
      C.CallCC _ => false
    | C.Lit _ => true
    | C.Var _ => true
    | C.Global _ => true
    | C.SetVar (_, r) => noCallCC r
    | C.SetGlobal (_, _, r) => noCallCC r
    | C.Lam _ => true
    | C.App (f, args, _) => noCallCC f andalso List.all noCallCC args
    | C.If (c, t, f) => noCallCC c andalso noCallCC t andalso noCallCC f
    | C.Begin es => List.all noCallCC es
    | C.Let (bs, b) => List.all (noCallCC o #2) bs andalso noCallCC b
    | C.LetrecStar (bs, b) => List.all (noCallCC o #2) bs andalso noCallCC b
    | C.PrimOp (_, args, _) => List.all noCallCC args
    | C.Values es => List.all noCallCC es
    | C.CallWithValues (p, c, _) => noCallCC p andalso noCallCC c
    | C.DynamicWind (b, t, a, _) => noCallCC b andalso noCallCC t andalso noCallCC a
    | C.WithExnHandler (h, t, _) => noCallCC h andalso noCallCC t
    | C.Raise (ex, _) => noCallCC ex
    | C.RaiseContinuable (ex, _) => noCallCC ex

  fun isSingleValuePrim (nm : string) : bool =
    nm <> "div-and-mod"
    andalso nm <> "div0-and-mod0"
    andalso nm <> "floor/"
    andalso nm <> "truncate/"
    andalso nm <> "exact-integer-sqrt"
    andalso nm <> "hashtable-entries"
    andalso nm <> "apply"
    andalso nm <> "$apply"

  fun pushConsumerToTails (cAtom : C.core_exp, e : C.core_exp, sp : C.span) : C.core_exp option =
    case e of
      C.Values es => SOME (C.App (cAtom, es, sp))
    | C.If (c, t, f) =>
        if noCallCC c then
          (case (pushConsumerToTails (cAtom, t, sp), pushConsumerToTails (cAtom, f, sp)) of
             (SOME t', SOME f') => SOME (C.If (c, t', f'))
           | _ => NONE)
        else NONE
    | C.Begin [] => SOME (C.App (cAtom, [C.Lit C.CVoid], sp))
    | C.Begin [x] => pushConsumerToTails (cAtom, x, sp)
    | C.Begin (x :: rest) =>
        if noCallCC x then
          Option.map (fn r' => mkBegin [x, r']) (pushConsumerToTails (cAtom, C.Begin rest, sp))
        else NONE
    | C.Let (bs, b) =>
        if List.all (noCallCC o #2) bs then
          Option.map (fn b' => C.Let (bs, b')) (pushConsumerToTails (cAtom, b, sp))
        else NONE
    | C.LetrecStar (bs, b) =>
        if List.all (noCallCC o #2) bs then
          Option.map (fn b' => C.LetrecStar (bs, b')) (pushConsumerToTails (cAtom, b, sp))
        else NONE
    | C.Lit _ => SOME (C.App (cAtom, [e], sp))
    | C.Var _ => SOME (C.App (cAtom, [e], sp))
    | C.Global _ => SOME (C.App (cAtom, [e], sp))
    | C.SetGlobal (_, _, rhs) =>
        if noCallCC rhs then SOME (C.App (cAtom, [e], sp)) else NONE
    | C.Lam _ => SOME (C.App (cAtom, [e], sp))
    | C.PrimOp (nm, args, _) =>
        if isSingleValuePrim nm andalso List.all noCallCC args then
          SOME (C.App (cAtom, [e], sp))
        else NONE
    | _ => NONE

  fun bindClauseArgs (ar : C.arity, ps : int list, args : C.core_exp list, body : C.core_exp, sp : C.span) : C.core_exp =
    case ar of
      C.Fixed _ =>
        if null ps then body else C.Let (ListPair.zip (ps, args), body)
    | C.AtLeast n =>
        let
          val fixedPs = List.take (ps, n)
          val restP = List.last ps
          val fixedArgs = List.take (args, n)
          val restArgs = List.drop (args, n)
          val bs = ListPair.zip (fixedPs, fixedArgs) @ [(restP, C.PrimOp ("list", restArgs, sp))]
        in
          C.Let (bs, body)
        end

  fun fuseCWV (nextStamp : int ref, prod : C.core_exp, cons : C.core_exp, sp : C.span) : C.core_exp option =
    let
      fun fresh () = let val s = !nextStamp in nextStamp := s + 1; s end
    in
      case prod of
        C.Lam {clauses = [(C.Fixed 0, [], body)], ...} =>
          (case (body, cons) of
             (C.Values es, C.Lam {clauses, ...}) =>
               (case findMatchingClause (clauses, List.length es) of
                  SOME (_, ar, ps, cbody) => SOME (bindClauseArgs (ar, ps, es, cbody, sp))
                | NONE => SOME (mkBegin (es @ [C.PrimOp ("$case-lambda-error", [], sp)])))
           | (C.Values es, C.Var _) => SOME (C.App (cons, es, sp))
           | (C.Values es, C.Global _) => SOME (C.App (cons, es, sp))
           | (C.Values es, _) =>
               let val cv = fresh () in
                 SOME (C.Let ([(cv, cons)], C.App (C.Var cv, es, sp)))
               end
           | _ =>
               (case cons of
                  C.Var _ => pushConsumerToTails (cons, body, sp)
                | C.Global _ => pushConsumerToTails (cons, body, sp)
                | _ =>
                    let val cv = fresh () in
                      Option.map (fn body' => C.Let ([(cv, cons)], body'))
                                 (pushConsumerToTails (C.Var cv, body, sp))
                    end))
      | _ => NONE
    end

  (* ---- Unboxing single-assignment top-level $uninit + SetVar bindings ---- *)

  fun directFreeVars (e : C.core_exp) : IntSet.set =
    let
      fun rem (s, xs) = List.foldl (fn (x, a) => IntSet.remove (a, x)) s xs
      fun uni ss = List.foldl IntSet.union IntSet.empty ss
    in
      case e of
        C.Lit _ => IntSet.empty
      | C.Var v => IntSet.singleton v
      | C.Global _ => IntSet.empty
      | C.SetVar (v, r) => IntSet.add (directFreeVars r, v)
      | C.SetGlobal (_, _, r) => directFreeVars r
      | C.Lam _ => IntSet.empty
      | C.App (f, args, _) => IntSet.union (directFreeVars f, uni (List.map directFreeVars args))
      | C.If (c, t, f) => IntSet.union (directFreeVars c, IntSet.union (directFreeVars t, directFreeVars f))
      | C.Begin es => uni (List.map directFreeVars es)
      | C.Let (bs, b) => IntSet.union (uni (List.map (directFreeVars o #2) bs), rem (directFreeVars b, List.map #1 bs))
      | C.LetrecStar (bs, b) =>
          let val bound = List.map #1 bs in
            rem (uni (directFreeVars b :: List.map (directFreeVars o #2) bs), bound)
          end
      | C.PrimOp (_, args, _) => uni (List.map directFreeVars args)
      | C.CallCC (f, _) => directFreeVars f
      | C.Values es => uni (List.map directFreeVars es)
      | C.CallWithValues (p, c, _) => IntSet.union (directFreeVars p, directFreeVars c)
      | C.DynamicWind (b, t, a, _) => IntSet.union (directFreeVars b, IntSet.union (directFreeVars t, directFreeVars a))
      | C.WithExnHandler (h, t, _) => IntSet.union (directFreeVars h, directFreeVars t)
      | C.Raise (ex, _) => directFreeVars ex
      | C.RaiseContinuable (ex, _) => directFreeVars ex
    end

  fun canInvokeClosure (e : C.core_exp) : bool =
    case e of
      C.Lit _ => false
    | C.Var _ => false
    | C.Global _ => false
    | C.SetVar (_, r) => canInvokeClosure r
    | C.SetGlobal (_, _, r) => canInvokeClosure r
    | C.Lam _ => false
    | C.App _ => true
    | C.If (c, t, f) => canInvokeClosure c orelse canInvokeClosure t orelse canInvokeClosure f
    | C.Begin es => List.exists canInvokeClosure es
    | C.Let (bs, b) => List.exists (canInvokeClosure o #2) bs orelse canInvokeClosure b
    | C.LetrecStar (bs, b) => List.exists (canInvokeClosure o #2) bs orelse canInvokeClosure b
    | C.PrimOp (nm, args, _) => nm = "apply" orelse nm = "$apply" orelse List.exists canInvokeClosure args
    | C.CallCC _ => true
    | C.Values es => List.exists canInvokeClosure es
    | C.CallWithValues _ => true
    | C.DynamicWind _ => true
    | C.WithExnHandler _ => true
    | C.Raise _ => true
    | C.RaiseContinuable _ => true

  fun unboxInitSetVars ({globals, init} : C.program) : C.program =
    let
      val setCounts : int IntMap.map ref = ref IntMap.empty
      fun countSets (e : C.core_exp) : C.core_exp =
        (case e of
           C.SetVar (v, _) =>
             setCounts := IntMap.insert (!setCounts, v, getOpt (IntMap.find (!setCounts, v), 0) + 1)
         | _ => ();
         ignore (C.mapChildren countSets e);
         e)
      val _ = countSets init
      fun flattenBegin (C.Begin es) = List.concat (List.map flattenBegin es)
        | flattenBegin e = [e]
      fun go (e : C.core_exp) : C.core_exp =
        case e of
          C.LetrecStar (bs, body) =>
            let
              val bs' = List.map (fn (v, r) => (v, go r)) bs
              val body' = go body
              val uninitVars =
                List.foldl (fn ((v, r), s) =>
                  case r of
                    C.PrimOp ("$uninit", [], _) =>
                      if IntMap.find (!setCounts, v) = SOME 1 then IntSet.add (s, v) else s
                  | _ => s) IntSet.empty bs'
            in
              if IntSet.isEmpty uninitVars then C.LetrecStar (bs', body')
              else
                let
                  val steps = flattenBegin body'
                  fun walk ([], _, _, hoisted, revSteps) = (hoisted, List.rev revSteps)
                    | walk (st :: rest, prefixFvs, blocked, hoisted, revSteps) =
                        let
                          val stDirFvs = directFreeVars st
                          val stFvs = C.freeVars st
                          val blocked0 = IntSet.union (blocked, stDirFvs)
                          val (canHoist, vOpt, rhsOpt) =
                            case st of
                              C.SetVar (v, rhs as C.Lam _) =>
                                if IntSet.member (uninitVars, v)
                                   andalso not (IntSet.member (blocked, v))
                                then (true, SOME v, SOME rhs)
                                else (false, NONE, NONE)
                            | C.SetVar (v, rhs) =>
                                if IntSet.member (uninitVars, v)
                                   andalso not (IntSet.member (blocked, v))
                                   andalso isPureExp rhs
                                   andalso IntSet.isEmpty (IntSet.intersection (C.freeVars rhs,
                                             IntSet.difference (uninitVars,
                                               List.foldl (fn (u, s) => IntSet.add (s, u)) IntSet.empty (IntMap.keys hoisted))))
                                then (true, SOME v, SOME rhs)
                                else (false, NONE, NONE)
                            | _ => (false, NONE, NONE)
                        in
                          if canHoist then
                            let
                              val v = Option.valOf vOpt
                              val rhs = Option.valOf rhsOpt
                              val hoisted' = IntMap.insert (hoisted, v, rhs)
                              val prefixFvs' = IntSet.union (prefixFvs, C.freeVars rhs)
                              val revSteps' =
                                if null rest andalso null revSteps then [C.Lit C.CVoid]
                                else revSteps
                            in
                              walk (rest, prefixFvs', blocked0, hoisted', revSteps')
                            end
                          else
                            let
                              val prefixFvs' = IntSet.union (prefixFvs, stFvs)
                              val blocked' =
                                if canInvokeClosure st then IntSet.union (blocked0, prefixFvs')
                                else blocked0
                            in
                              walk (rest, prefixFvs', blocked', hoisted, st :: revSteps)
                            end
                        end
                  val (hoisted, remSteps) = walk (steps, IntSet.empty, IntSet.empty, IntMap.empty, [])
                in
                  if IntMap.isEmpty hoisted then C.LetrecStar (bs', body')
                  else
                    let
                      val bs'' =
                        List.map (fn (v, r) =>
                          case IntMap.find (hoisted, v) of
                            SOME rhs => (v, rhs)
                          | NONE => (v, r)) bs'
                      val body'' =
                        case remSteps of
                          [] => C.Lit C.CVoid
                        | [x] => x
                        | xs => C.Begin xs
                    in
                      C.LetrecStar (bs'', body'')
                    end
                end
            end
        | _ => C.mapChildren go e
    in
      {globals = globals, init = go init}
    end

  (* ---- Main simplification, inlining, and tag/type-flow propagation ---- *)

  datatype subst_val =
      SVVar of int
    | SVConst of C.const_datum

  datatype val_tag =
      TUnknown
    | TFix
    | TFlo
    | TPair
    | TVec
    | TBool
    | TTrue
    | TFalse
    | TChar
    | TStr
    | TBytevec
    | TNull
    | TSym
    | TProc
    | TVoid
    | TEof
    | TNonFalse

  fun isNonFalseTag (t : val_tag) : bool =
    case t of
      TUnknown => false
    | TBool => false
    | TFalse => false
    | _ => true

  fun joinTag (a : val_tag, b : val_tag) : val_tag =
    if a = b then a
    else
      case (a, b) of
        (TTrue, TFalse) => TBool
      | (TFalse, TTrue) => TBool
      | (TBool, TTrue) => TBool
      | (TTrue, TBool) => TBool
      | (TBool, TFalse) => TBool
      | (TFalse, TBool) => TBool
      | _ => if isNonFalseTag a andalso isNonFalseTag b then TNonFalse else TUnknown

  fun refineTruthy (t : val_tag) : val_tag =
    case t of
      TFalse => TFalse
    | TBool => TTrue
    | TUnknown => TNonFalse
    | _ => t

  fun datumTag (d : C.const_datum) : val_tag =
    case d of
      C.CNull => TNull
    | C.CBool true => TTrue
    | C.CBool false => TFalse
    | C.CVoid => TVoid
    | C.CEof => TEof
    | C.CChar _ => TChar
    | C.CSym _ => TSym
    | C.CStr _ => TStr
    | C.CBytes _ => TBytevec
    | C.CInt z => if fitsFixnum z then TFix else TNonFalse
    | C.CRat _ => TNonFalse
    | C.CFlo _ => TFlo
    | C.CComp _ => TNonFalse
    | C.CPair _ => TPair
    | C.CVec _ => TVec
    | C.CGraph {root, nodes} =>
        (case Vector.sub (nodes, root) of
           C.GPair _ => TPair
         | C.GVec _ => TVec
         | C.GAtom a => datumTag a)

  fun tagOfExp (assigned : IntSet.set, tEnv : val_tag IntMap.map, e : C.core_exp) : val_tag =
    case e of
      C.Lit d => datumTag d
    | C.Var v =>
        if IntSet.member (assigned, v) then TUnknown
        else getOpt (IntMap.find (tEnv, v), TUnknown)
    | C.Lam _ => TProc
    | C.If (_, t, f) =>
        joinTag (tagOfExp (assigned, tEnv, t), tagOfExp (assigned, tEnv, f))
    | C.Begin [] => TVoid
    | C.Begin es => tagOfExp (assigned, tEnv, List.last es)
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
           ("cons", _) => TPair
         | ("list", []) => TNull
         | ("list", _ :: _) => TPair
         | ("make-vector", _) => TVec
         | ("vector", _) => TVec
         | ("make-string", _) => TStr
         | ("string-append", _) => TStr
         | ("substring", _) => TStr
         | ("symbol->string", _) => TStr
         | ("utf8->string", _) => TStr
         | ("make-bytevector", _) => TBytevec
         | ("bytevector-copy", _) => TBytevec
         | ("string->utf8", _) => TBytevec
         | ("string->symbol", _) => TSym
         | ("char->integer", _) => TFix
         | ("integer->char", _) => TChar
         | ("string-ref", _) => TChar
         | ("char-upcase", _) => TChar
         | ("char-downcase", _) => TChar
         | ("char-titlecase", _) => TChar
         | ("char-foldcase", _) => TChar
         | ("vector-length", _) => TFix
         | ("string-length", _) => TFix
         | ("bytevector-length", _) => TFix
         | ("length", _) => TFix
         | ("fixnum-width", _) => TFix
         | ("least-fixnum", _) => TFix
         | ("greatest-fixnum", _) => TFix
         | ("eof-object", _) => TEof
         | ("void", _) => TVoid
         | ("$uninit", _) => TNonFalse
         | ("fx+", _) => TFix
         | ("fx-", _) => TFix
         | ("fx*", _) => TFix
         | ("fxdiv", _) => TFix
         | ("fxmod", _) => TFix
         | ("fxdiv0", _) => TFix
         | ("fxmod0", _) => TFix
         | ("fxnot", _) => TFix
         | ("fxand", _) => TFix
         | ("fxior", _) => TFix
         | ("fxxor", _) => TFix
         | ("fxif", _) => TFix
         | ("fxbit-count", _) => TFix
         | ("fxlength", _) => TFix
         | ("fxfirst-bit-set", _) => TFix
         | ("fxcopy-bit", _) => TFix
         | ("fxbit-field", _) => TFix
         | ("fxcopy-bit-field", _) => TFix
         | ("fxarithmetic-shift", _) => TFix
         | ("fxarithmetic-shift-left", _) => TFix
         | ("fxarithmetic-shift-right", _) => TFix
         | ("fxrotate-bit-field", _) => TFix
         | ("fxreverse-bit-field", _) => TFix
         | ("+", _ :: _) =>
             let val ts = List.map (fn a => tagOfExp (assigned, tEnv, a)) args in
               if List.exists (fn t => t = TFlo) ts
                  andalso List.all (fn TFix => true | TFlo => true | _ => false) ts
               then TFlo else TUnknown
             end
         | ("-", _ :: _) =>
             let val ts = List.map (fn a => tagOfExp (assigned, tEnv, a)) args in
               if List.exists (fn t => t = TFlo) ts
                  andalso List.all (fn TFix => true | TFlo => true | _ => false) ts
               then TFlo else TUnknown
             end
         | ("*", _ :: _) =>
             let val ts = List.map (fn a => tagOfExp (assigned, tEnv, a)) args in
               if List.exists (fn t => t = TFlo) ts
                  andalso List.all (fn TFix => true | TFlo => true | _ => false) ts
               then TFlo else TUnknown
             end
         | ("/", _ :: _) =>
             let val ts = List.map (fn a => tagOfExp (assigned, tEnv, a)) args in
               if List.exists (fn t => t = TFlo) ts
                  andalso List.all (fn TFix => true | TFlo => true | _ => false) ts
               then TFlo else TUnknown
             end
         | ("null?", _) => TBool
         | ("pair?", _) => TBool
         | ("boolean?", _) => TBool
         | ("char?", _) => TBool
         | ("symbol?", _) => TBool
         | ("string?", _) => TBool
         | ("vector?", _) => TBool
         | ("bytevector?", _) => TBool
         | ("procedure?", _) => TBool
         | ("number?", _) => TBool
         | ("complex?", _) => TBool
         | ("real?", _) => TBool
         | ("rational?", _) => TBool
         | ("integer?", _) => TBool
         | ("exact?", _) => TBool
         | ("inexact?", _) => TBool
         | ("fixnum?", _) => TBool
         | ("eof-object?", _) => TBool
         | ("void?", _) => TBool
         | ("eq?", _) => TBool
         | ("eqv?", _) => TBool
         | ("equal?", _) => TBool
         | ("not", _) => TBool
         | ("boolean=?", _) => TBool
         | ("symbol=?", _) => TBool
         | ("=", _) => TBool
         | ("<", _) => TBool
         | (">", _) => TBool
         | ("<=", _) => TBool
         | (">=", _) => TBool
         | ("zero?", _) => TBool
         | ("positive?", _) => TBool
         | ("negative?", _) => TBool
         | ("even?", _) => TBool
         | ("odd?", _) => TBool
         | ("fx=?", _) => TBool
         | ("fx<?", _) => TBool
         | ("fx>?", _) => TBool
         | ("fx<=?", _) => TBool
         | ("fx>=?", _) => TBool
         | ("char=?", _) => TBool
         | ("char<?", _) => TBool
         | ("char>?", _) => TBool
         | ("char<=?", _) => TBool
         | ("char>=?", _) => TBool
         | ("string=?", _) => TBool
         | ("string-ci=?", _) => TBool
         | ("list?", _) => TBool
         | ("port?", _) => TBool
         | ("input-port?", _) => TBool
         | ("output-port?", _) => TBool
         | ("binary-port?", _) => TBool
         | ("textual-port?", _) => TBool
         | ("input-port-open?", _) => TBool
         | ("output-port-open?", _) => TBool
         | ("char-ready?", _) => TBool
         | ("u8-ready?", _) => TBool
         | ("file-exists?", _) => TBool
         | ("hashtable?", _) => TBool
         | ("hashtable-mutable?", _) => TBool
         | ("condition?", _) => TBool
         | ("error-object?", _) => TBool
         | ("read-error?", _) => TBool
         | ("file-error?", _) => TBool
         | ("record?", _) => TBool
         | _ => TUnknown)
    | _ => TUnknown

  fun isConcreteTag (t : val_tag) : bool =
    case t of
      TUnknown => false
    | TNonFalse => false
    | _ => true

  fun foldPredByTag (nm : string, t : val_tag) : bool option =
    if not (isConcreteTag t) then
      if nm = "not" andalso t = TNonFalse then SOME false else NONE
    else
      case nm of
        "not" =>
          (case t of
             TFalse => SOME true
           | TBool => NONE
           | _ => SOME false)
      | "null?" => SOME (t = TNull)
      | "pair?" => SOME (t = TPair)
      | "boolean?" => SOME (t = TBool orelse t = TTrue orelse t = TFalse)
      | "char?" => SOME (t = TChar)
      | "symbol?" => SOME (t = TSym)
      | "string?" => SOME (t = TStr)
      | "vector?" => SOME (t = TVec)
      | "bytevector?" => SOME (t = TBytevec)
      | "procedure?" => SOME (t = TProc)
      | "fixnum?" => SOME (t = TFix)
      | "eof-object?" => SOME (t = TEof)
      | "void?" => SOME (t = TVoid)
      | "number?" =>
          if t = TFix orelse t = TFlo then SOME true
          else if t = TBool orelse t = TTrue orelse t = TFalse then SOME false
          else SOME false
      | "complex?" =>
          if t = TFix orelse t = TFlo then SOME true else SOME false
      | "real?" =>
          if t = TFix orelse t = TFlo then SOME true else SOME false
      | "rational?" =>
          if t = TFix then SOME true
          else if t = TFlo then NONE (* NaN/Inf are real but not rational *)
          else SOME false
      | "integer?" =>
          if t = TFix then SOME true
          else if t = TFlo then NONE (* integral flonums like 1.0 are integer? in Scheme *)
          else SOME false
      | _ => NONE

  fun refineIfTags (assigned : IntSet.set, tEnv : val_tag IntMap.map, cond : C.core_exp)
      : val_tag IntMap.map * val_tag IntMap.map =
    let
      fun setTag (m, v, t) =
        if IntSet.member (assigned, v) then m else IntMap.insert (m, v, t)
      fun cur v = getOpt (IntMap.find (tEnv, v), TUnknown)
    in
      case cond of
        C.Var v => (setTag (tEnv, v, refineTruthy (cur v)), setTag (tEnv, v, TFalse))
      | C.PrimOp ("not", [C.Var v], _) =>
          (setTag (tEnv, v, TFalse), setTag (tEnv, v, refineTruthy (cur v)))
      | C.PrimOp ("fixnum?", [C.Var v], _) => (setTag (tEnv, v, TFix), tEnv)
      | C.PrimOp ("pair?", [C.Var v], _) => (setTag (tEnv, v, TPair), tEnv)
      | C.PrimOp ("null?", [C.Var v], _) => (setTag (tEnv, v, TNull), tEnv)
      | C.PrimOp ("boolean?", [C.Var v], _) =>
          (setTag (tEnv, v, case cur v of TTrue => TTrue | TFalse => TFalse | _ => TBool), tEnv)
      | C.PrimOp ("char?", [C.Var v], _) => (setTag (tEnv, v, TChar), tEnv)
      | C.PrimOp ("symbol?", [C.Var v], _) => (setTag (tEnv, v, TSym), tEnv)
      | C.PrimOp ("string?", [C.Var v], _) => (setTag (tEnv, v, TStr), tEnv)
      | C.PrimOp ("vector?", [C.Var v], _) => (setTag (tEnv, v, TVec), tEnv)
      | C.PrimOp ("bytevector?", [C.Var v], _) => (setTag (tEnv, v, TBytevec), tEnv)
      | C.PrimOp ("procedure?", [C.Var v], _) => (setTag (tEnv, v, TProc), tEnv)
      | C.PrimOp ("eof-object?", [C.Var v], _) => (setTag (tEnv, v, TEof), tEnv)
      | C.PrimOp ("void?", [C.Var v], _) => (setTag (tEnv, v, TVoid), tEnv)
      | _ => (tEnv, tEnv)
    end

  fun expSize (limit : int, e : C.core_exp) : int =
    let
      val n = ref 0
      fun inc () = n := !n + 1
      fun go x =
        if !n > limit then ()
        else
          (inc ();
           case x of
             C.Lit _ => ()
           | C.Var _ => ()
           | C.Global _ => ()
           | C.SetVar (_, r) => go r
           | C.SetGlobal (_, _, r) => go r
           | C.Lam {clauses, ...} => List.app (fn (_, _, b) => go b) clauses
           | C.App (f, args, _) => (go f; List.app go args)
           | C.If (c, t, f) => (go c; go t; go f)
           | C.Begin es => List.app go es
           | C.Let (bs, b) => (List.app (go o #2) bs; go b)
           | C.LetrecStar (bs, b) => (List.app (go o #2) bs; go b)
           | C.PrimOp (_, args, _) => List.app go args
           | C.CallCC (f, _) => go f
           | C.Values es => List.app go es
           | C.CallWithValues (p, c, _) => (go p; go c)
           | C.DynamicWind (b, t, a, _) => (go b; go t; go a)
           | C.WithExnHandler (h, t, _) => (go h; go t)
           | C.Raise (ex, _) => go ex
           | C.RaiseContinuable (ex, _) => go ex)
    in
      go e; !n
    end

  fun returnsMultiValues (e : C.core_exp) : bool =
    case e of
      C.Values es => List.length es <> 1
    | C.If (_, t, f) => returnsMultiValues t orelse returnsMultiValues f
    | C.Begin [] => false
    | C.Begin es => returnsMultiValues (List.last es)
    | C.Let (_, b) => returnsMultiValues b
    | C.LetrecStar (_, b) => returnsMultiValues b
    | _ => false

  fun freshenInlineExp (nextVar : int ref, nextLam : int ref, assignedRef : IntSet.set ref, e : C.core_exp) : C.core_exp =
    let
      fun freshV oldV =
        let val v' = !nextVar in
          nextVar := v' + 1;
          if IntSet.member (!assignedRef, oldV) then
            assignedRef := IntSet.add (!assignedRef, v')
          else ();
          v'
        end
      fun freshL () = let val l = !nextLam in nextLam := l + 1; l end
      fun lookup (m, k) = case IntMap.find (m, k) of SOME v => v | NONE => k
      fun bindVars (m, vs) =
        let
          val (m', revVs) =
            List.foldl (fn (v, (accM, accVs)) =>
              let val v' = freshV v in
                (IntMap.insert (accM, v, v'), v' :: accVs)
              end) (m, []) vs
        in
          (m', List.rev revVs)
        end
      fun go (ren, x) =
        case x of
          C.Lit _ => x
        | C.Var v => C.Var (lookup (ren, v))
        | C.Global _ => x
        | C.SetVar (v, r) => C.SetVar (lookup (ren, v), go (ren, r))
        | C.SetGlobal (lib, slot, r) => C.SetGlobal (lib, slot, go (ren, r))
        | C.Lam {name, clauses, span, ...} =>
            C.Lam {
              id = freshL (),
              name = name,
              clauses = List.map (fn (ar, ps, b) =>
                let val (ren', ps') = bindVars (ren, ps) in
                  (ar, ps', go (ren', b))
                end) clauses,
              span = span
            }
        | C.App (f, args, sp) => C.App (go (ren, f), List.map (fn a => go (ren, a)) args, sp)
        | C.If (c, t, f) => C.If (go (ren, c), go (ren, t), go (ren, f))
        | C.Begin es => C.Begin (List.map (fn y => go (ren, y)) es)
        | C.Let (bs, b) =>
            let
              val rs' = List.map (fn (_, r) => go (ren, r)) bs
              val (ren', vs') = bindVars (ren, List.map #1 bs)
            in
              C.Let (ListPair.zip (vs', rs'), go (ren', b))
            end
        | C.LetrecStar (bs, b) =>
            let
              val (ren', vs') = bindVars (ren, List.map #1 bs)
              val rs' = List.map (fn (_, r) => go (ren', r)) bs
            in
              C.LetrecStar (ListPair.zip (vs', rs'), go (ren', b))
            end
        | C.PrimOp (nm, args, sp) => C.PrimOp (nm, List.map (fn a => go (ren, a)) args, sp)
        | C.CallCC (f, sp) => C.CallCC (go (ren, f), sp)
        | C.Values es => C.Values (List.map (fn y => go (ren, y)) es)
        | C.CallWithValues (p, c, sp) => C.CallWithValues (go (ren, p), go (ren, c), sp)
        | C.DynamicWind (b, t, a, sp) => C.DynamicWind (go (ren, b), go (ren, t), go (ren, a), sp)
        | C.WithExnHandler (h, t, sp) => C.WithExnHandler (go (ren, h), go (ren, t), sp)
        | C.Raise (ex, sp) => C.Raise (go (ren, ex), sp)
        | C.RaiseContinuable (ex, sp) => C.RaiseContinuable (go (ren, ex), sp)
    in
      go (IntMap.empty, e)
    end

  fun countLocalUses (targets : IntSet.set, es : C.core_exp list) : (int * int) IntMap.map =
    let
      val refs = ref IntMap.empty
      val apps = ref IntMap.empty
      fun bump (m, k) = m := IntMap.insert (!m, k, getOpt (IntMap.find (!m, k), 0) + 1)
      fun walk e =
        case e of
          C.Lit _ => ()
        | C.Var v => if IntSet.member (targets, v) then bump (refs, v) else ()
        | C.Global _ => ()
        | C.SetVar (v, r) => (if IntSet.member (targets, v) then bump (refs, v) else (); walk r)
        | C.SetGlobal (_, _, r) => walk r
        | C.Lam {clauses, ...} => List.app (walk o #3) clauses
        | C.App (C.Var v, args, _) =>
            (if IntSet.member (targets, v) then (bump (refs, v); bump (apps, v)) else ();
             List.app walk args)
        | C.App (f, args, _) => (walk f; List.app walk args)
        | C.If (c, t, f) => (walk c; walk t; walk f)
        | C.Begin xs => List.app walk xs
        | C.Let (bs, b) => (List.app (walk o #2) bs; walk b)
        | C.LetrecStar (bs, b) => (List.app (walk o #2) bs; walk b)
        | C.PrimOp (_, args, _) => List.app walk args
        | C.CallCC (f, _) => walk f
        | C.Values xs => List.app walk xs
        | C.CallWithValues (p, c, _) => (walk p; walk c)
        | C.DynamicWind (b, t, a, _) => (walk b; walk t; walk a)
        | C.WithExnHandler (h, t, _) => (walk h; walk t)
        | C.Raise (ex, _) => walk ex
        | C.RaiseContinuable (ex, _) => walk ex
    in
      List.app walk es;
      IntSet.foldl (fn (v, acc) =>
        IntMap.insert (acc, v, (getOpt (IntMap.find (!refs, v), 0),
                                getOpt (IntMap.find (!apps, v), 0))))
        IntMap.empty targets
    end

  fun globalKey (lib : C.lib_ref, slot : int) : string =
    C.libRefToString lib ^ "#" ^ Int.toString slot

  type lam_def = {id : int, name : string option, clauses : (C.arity * int list * C.core_exp) list, span : C.span}

  fun collectTopInlines (exp : C.core_exp) : lam_def StringMap.map =
    let
      val setCounts = ref StringMap.empty
      val defLams = ref StringMap.empty
      val disqualified = ref StringSet.empty
      val gRefs = ref StringMap.empty
      val gApps = ref StringMap.empty
      fun incStr (m, k) = m := StringMap.insert (!m, k, getOpt (StringMap.find (!m, k), 0) + 1)
      fun scan (straight : bool, e : C.core_exp) : unit =
        case e of
          C.Lit _ => ()
        | C.Var _ => ()
        | C.Global (lib, slot) => incStr (gRefs, globalKey (lib, slot))
        | C.SetVar (_, r) => scan (false, r)
        | C.SetGlobal (lib, slot, rhs) =>
            let val k = globalKey (lib, slot) in
              incStr (setCounts, k);
              (case rhs of
                 C.Lam {id, name, clauses, span} =>
                   if straight andalso StringMap.find (!setCounts, k) = SOME 1 then
                     defLams := StringMap.insert (!defLams, k, {id = id, name = name, clauses = clauses, span = span})
                   else
                     disqualified := StringSet.add (!disqualified, k)
               | _ => disqualified := StringSet.add (!disqualified, k));
              scan (false, rhs)
            end
        | C.Lam {clauses, ...} => List.app (fn (_, _, b) => scan (false, b)) clauses
        | C.App (C.Global (lib, slot), args, _) =>
            let val k = globalKey (lib, slot) in
              incStr (gRefs, k);
              incStr (gApps, k);
              List.app (fn a => scan (false, a)) args
            end
        | C.App (f, args, _) => (scan (false, f); List.app (fn a => scan (false, a)) args)
        | C.If (c, t, f) => (scan (straight, c); scan (false, t); scan (false, f))
        | C.Begin es => List.app (fn a => scan (straight, a)) es
        | C.Let (bs, b) => (List.app (fn (_, r) => scan (straight, r)) bs; scan (straight, b))
        | C.LetrecStar (bs, b) => (List.app (fn (_, r) => scan (false, r)) bs; scan (straight, b))
        | C.PrimOp (_, args, _) => List.app (fn a => scan (false, a)) args
        | C.CallCC (f, _) => scan (false, f)
        | C.Values es => List.app (fn a => scan (false, a)) es
        | C.CallWithValues (p, c, _) => (scan (false, p); scan (false, c))
        | C.DynamicWind (b, t, a, _) => (scan (false, b); scan (false, t); scan (false, a))
        | C.WithExnHandler (h, t, _) => (scan (false, h); scan (false, t))
        | C.Raise (ex, _) => scan (false, ex)
        | C.RaiseContinuable (ex, _) => scan (false, ex)
      fun edgesOfLam ({clauses, ...} : lam_def) : StringSet.set =
        let
          val s = ref StringSet.empty
          fun walk x =
            case x of
              C.Global (lib, slot) => s := StringSet.add (!s, globalKey (lib, slot))
            | _ => ignore (C.mapChildren (fn c => (walk c; c)) x)
        in
          List.app (walk o #3) clauses;
          !s
        end
      val () = scan (true, exp)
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
      StringMap.foldli (fn (k, ld, acc) =>
        let
          val cnt = getOpt (StringMap.find (!setCounts, k), 0)
          val refs = getOpt (StringMap.find (!gRefs, k), 0)
          val apps = getOpt (StringMap.find (!gApps, k), 0)
          val lamExp = C.Lam ld
        in
          case #clauses ld of
            [(_, _, body)] =>
              let val sz = expSize (85, body) in
                if cnt = 1
                   andalso not (StringSet.member (!disqualified, k))
                   andalso IntSet.isEmpty (C.freeVars lamExp)
                   andalso not (canReach (k, k))
                   andalso not (returnsMultiValues body andalso apps > 1)
                   andalso ((sz <= 20 andalso apps <= 4) orelse (apps = 1 andalso refs = 1 andalso sz <= 60))
                then StringMap.insert (acc, k, ld)
                else acc
              end
          | _ => acc
        end) StringMap.empty (!defLams)
    end

  fun simplifyOnce (opts : options, nextVar : int ref, nextLam : int ref,
                    assignedRef : IntSet.set ref, inlineBudget : int ref,
                    allowTopInline : bool, exp : C.core_exp) : C.core_exp * bool =
    let
      val changed = ref false
      fun mark () = changed := true
      val topInlines =
        if #betaReduce opts andalso allowTopInline andalso !inlineBudget > 0 then collectTopInlines exp
        else StringMap.empty
      val topActive : lam_def StringMap.map ref = ref StringMap.empty

      fun tryInlineLam (env : subst_val IntMap.map, tagEnv : val_tag IntMap.map,
                        funEnv : lam_def IntMap.map, inlineVars : IntSet.set, inlineNames : StringSet.set,
                        ld : lam_def, args : C.core_exp list, sp : C.span) : C.core_exp option =
        case findMatchingClause (#clauses ld, List.length args) of
          NONE => NONE
        | SOME (idx, _, _, _) =>
            (case freshenInlineExp (nextVar, nextLam, assignedRef, C.Lam ld) of
               C.Lam {clauses = clauses', ...} =>
                 let
                   val (_, ar', ps', body') = Option.valOf (findMatchingClause (clauses', List.length args))
                   val _ = idx
                   val inlined = bindClauseArgs (ar', ps', args, body', sp)
                 in
                   mark ();
                   SOME (go (env, tagEnv, funEnv, inlineVars, inlineNames, false, inlined))
                 end
             | _ => NONE)

      and go (env : subst_val IntMap.map, tagEnv : val_tag IntMap.map,
              funEnv : lam_def IntMap.map, inlineVars : IntSet.set, inlineNames : StringSet.set,
              topSpine : bool, e : C.core_exp) : C.core_exp =
        case e of
          C.Lit _ => e
        | C.Var v =>
            (case IntMap.find (env, v) of
               SOME (SVVar v') => (mark (); C.Var v')
             | SOME (SVConst d) => (mark (); C.Lit d)
             | NONE => e)
        | C.Global _ => e
        | C.SetVar (v, rhs) =>
            let val v' = case IntMap.find (env, v) of SOME (SVVar u) => u | _ => v
            in C.SetVar (v', go (env, tagEnv, funEnv, inlineVars, inlineNames, false, rhs)) end
        | C.SetGlobal (lib, slot, rhs) =>
            let
              val rhs' = go (env, tagEnv, funEnv, inlineVars, inlineNames, false, rhs)
              val () =
                if topSpine then
                  let val k = globalKey (lib, slot) in
                    case (rhs', StringMap.find (topInlines, k)) of
                      (C.Lam ld, SOME _) => topActive := StringMap.insert (!topActive, k, ld)
                    | _ => ()
                  end
                else ()
            in
              C.SetGlobal (lib, slot, rhs')
            end
        | C.Lam {id, name, clauses, span} =>
            C.Lam {
              id = id,
              name = name,
              clauses = List.map (fn (ar, ps, b) =>
                (ar, ps, go (env, tagEnv, funEnv, inlineVars, inlineNames, false, b))) clauses,
              span = span
            }
        | C.App (f, args, sp) =>
            let
              val f' = go (env, tagEnv, funEnv, inlineVars, inlineNames, false, f)
              val args' = List.map (fn a => go (env, tagEnv, funEnv, inlineVars, inlineNames, false, a)) args
            in
              if #betaReduce opts then
                case f' of
                  C.Lam {clauses, ...} =>
                    (mark ();
                     case findMatchingClause (clauses, List.length args') of
                       SOME (_, ar, ps, body) =>
                         let val reduced = bindClauseArgs (ar, ps, args', body, sp) in
                           go (env, tagEnv, funEnv, inlineVars, inlineNames, false, reduced)
                         end
                     | NONE => mkBegin (args' @ [C.PrimOp ("$case-lambda-error", [], sp)]))
                | C.Var v =>
                    (case IntMap.find (funEnv, v) of
                       SOME ld =>
                         if not (IntSet.member (inlineVars, v)) andalso !inlineBudget > 0 then
                           (case tryInlineLam (env, tagEnv, funEnv, IntSet.add (inlineVars, v),
                                               inlineNames, ld, args', sp) of
                              SOME res => (inlineBudget := !inlineBudget - 1; res)
                            | NONE => C.App (f', args', sp))
                         else C.App (f', args', sp)
                     | NONE => C.App (f', args', sp))
                | C.Global (lib, slot) =>
                    let val k = globalKey (lib, slot) in
                      case StringMap.find (!topActive, k) of
                        SOME ld =>
                          if not (StringSet.member (inlineNames, k)) andalso !inlineBudget > 0 then
                            (case tryInlineLam (env, tagEnv, funEnv, inlineVars,
                                                StringSet.add (inlineNames, k), ld, args', sp) of
                               SOME res => (inlineBudget := !inlineBudget - 1; res)
                             | NONE => C.App (f', args', sp))
                          else C.App (f', args', sp)
                      | NONE => C.App (f', args', sp)
                    end
                | _ => C.App (f', args', sp)
              else
                C.App (f', args', sp)
            end
        | C.If (c, t, f) =>
            let val c' = go (env, tagEnv, funEnv, inlineVars, inlineNames, false, c) in
              if #foldConstants opts then
                let val cTag = tagOfExp (!assignedRef, tagEnv, c') in
                  case c' of
                    C.Lit (C.CBool false) => (mark (); go (env, tagEnv, funEnv, inlineVars, inlineNames, false, f))
                  | C.Lit _ => (mark (); go (env, tagEnv, funEnv, inlineVars, inlineNames, false, t))
                  | C.Lam _ => (mark (); go (env, tagEnv, funEnv, inlineVars, inlineNames, false, t))
                  | C.PrimOp ("not", [inner], _) =>
                      (mark ();
                       go (env, tagEnv, funEnv, inlineVars, inlineNames, false, C.If (inner, f, t)))
                  | _ =>
                      if cTag = TFalse then
                        (mark ();
                         if isPureExp c' then go (env, tagEnv, funEnv, inlineVars, inlineNames, false, f)
                         else mkBegin [c', go (env, tagEnv, funEnv, inlineVars, inlineNames, false, f)])
                      else if isNonFalseTag cTag then
                        (mark ();
                         if isPureExp c' then go (env, tagEnv, funEnv, inlineVars, inlineNames, false, t)
                         else mkBegin [c', go (env, tagEnv, funEnv, inlineVars, inlineNames, false, t)])
                      else
                        let val (tTags, fTags) = refineIfTags (!assignedRef, tagEnv, c') in
                          C.If (c',
                                go (env, tTags, funEnv, inlineVars, inlineNames, false, t),
                                go (env, fTags, funEnv, inlineVars, inlineNames, false, f))
                        end
                end
              else
                C.If (c',
                      go (env, tagEnv, funEnv, inlineVars, inlineNames, false, t),
                      go (env, tagEnv, funEnv, inlineVars, inlineNames, false, f))
            end
        | C.Begin es =>
            let
              val es' = List.map (fn x => go (env, tagEnv, funEnv, inlineVars, inlineNames, topSpine, x)) es
              val res = mkBegin es'
            in
              if List.length es <> (case res of C.Begin xs => List.length xs | _ => 1) then mark () else ();
              res
            end
        | C.Let (bs, body) =>
            let
              val bs0 = List.map (fn (v, r) => (v, go (env, tagEnv, funEnv, inlineVars, inlineNames, false, r))) bs
              val lamTargets =
                List.foldl (fn ((v, r), s) =>
                  case r of C.Lam _ => IntSet.add (s, v) | _ => s) IntSet.empty bs0
              val useCounts =
                if #betaReduce opts andalso not (IntSet.isEmpty lamTargets) then
                  countLocalUses (lamTargets, [body])
                else IntMap.empty
              fun split ([], env', tagEnv', funEnv', revKept) = (env', tagEnv', funEnv', List.rev revKept)
                | split ((v, r) :: rest, env', tagEnv', funEnv', revKept) =
                    if not (IntSet.member (!assignedRef, v)) then
                      let
                        val tagR = tagOfExp (!assignedRef, tagEnv', r)
                        val tagEnv'' = if tagR = TUnknown then tagEnv' else IntMap.insert (tagEnv', v, tagR)
                      in
                        if #foldConstants opts then
                          case r of
                            C.Var u =>
                              if not (IntSet.member (!assignedRef, u)) then
                                (mark (); split (rest, IntMap.insert (env', v, SVVar u), tagEnv'', funEnv', revKept))
                              else
                                split (rest, env', tagEnv'', funEnv', (v, r) :: revKept)
                          | C.Lit d =>
                              if isImmediateConst d then
                                (mark (); split (rest, IntMap.insert (env', v, SVConst d), tagEnv'', funEnv', revKept))
                              else
                                split (rest, env', tagEnv'', funEnv', (v, r) :: revKept)
                          | C.Lam (ld as {clauses = [(_, _, lbody)], ...}) =>
                              let
                                val funEnv'' =
                                  if #betaReduce opts then
                                    let
                                      val (refs, apps) = getOpt (IntMap.find (useCounts, v), (0, 0))
                                      val sz = expSize (85, lbody)
                                    in
                                      if not (returnsMultiValues lbody andalso apps > 1)
                                         andalso ((sz <= 20 andalso apps <= 4)
                                                  orelse (apps = 1 andalso refs = 1 andalso sz <= 80))
                                      then IntMap.insert (funEnv', v, ld)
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
              val body' = go (env', tagEnv', funEnv', inlineVars, inlineNames, topSpine, body)
              val kept2 =
                if #foldConstants opts then
                  let
                    fun dropRev ([], _, acc) = acc
                      | dropRev ((v, r) :: revRest, needed, acc) =
                          if not (IntSet.member (needed, v)) andalso isPureExp r then
                            (mark (); dropRev (revRest, needed, acc))
                          else
                            dropRev (revRest, IntSet.union (needed, C.freeVars r), (v, r) :: acc)
                  in
                    dropRev (List.rev kept, C.freeVars body', [])
                  end
                else kept
            in
              if null kept2 then (mark (); body')
              else C.Let (kept2, body')
            end
        | C.LetrecStar (bs, body) =>
            let
              val bsVars = List.foldl (fn ((v, _), s) => IntSet.add (s, v)) IntSet.empty bs
              val useCounts =
                if #betaReduce opts then
                  countLocalUses (bsVars, body :: List.map #2 bs)
                else IntMap.empty
              val edgeMap =
                List.foldl (fn ((v, r), m) =>
                  IntMap.insert (m, v, IntSet.intersection (C.freeVars r, bsVars)))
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
                  List.foldl (fn ((v, r), fe) =>
                    case r of
                      C.Lam (ld as {clauses = [(_, _, lbody)], ...}) =>
                        if not (IntSet.member (!assignedRef, v)) andalso not (isRec v) then
                          let
                            val (refs, apps) = getOpt (IntMap.find (useCounts, v), (0, 0))
                            val sz = expSize (85, lbody)
                          in
                            if not (returnsMultiValues lbody andalso apps > 1)
                               andalso ((sz <= 20 andalso apps <= 4)
                                        orelse (apps = 1 andalso refs = 1 andalso sz <= 80))
                            then IntMap.insert (fe, v, ld)
                            else fe
                          end
                        else fe
                    | _ => fe) funEnv bs
                else funEnv
              val bs' =
                List.map (fn (v, r) =>
                  (v, go (env, tagEnv, funEnv', IntSet.add (inlineVars, v), inlineNames, false, r))) bs
              val body' = go (env, tagEnv, funEnv', inlineVars, inlineNames, topSpine, body)
              val bsKept =
                if #foldConstants opts then
                  let
                    val bsMap = List.foldl (fn ((v, r), m) => IntMap.insert (m, v, r)) IntMap.empty bs'
                    val needed = ref (C.freeVars body')
                    val () =
                      List.app (fn (v, r) =>
                        if not (isPureExp r) then
                          needed := IntSet.union (!needed, IntSet.add (C.freeVars r, v))
                        else ()) bs'
                    fun close [] = ()
                      | close (v :: rest) =
                          let
                            val fvs =
                              case IntMap.find (bsMap, v) of
                                SOME r => IntSet.intersection (C.freeVars r, bsVars)
                              | NONE => IntSet.empty
                            val added =
                              IntSet.foldl (fn (u, acc) =>
                                if IntSet.member (!needed, u) then acc
                                else (needed := IntSet.add (!needed, u); u :: acc)) [] fvs
                          in
                            close (added @ rest)
                          end
                    val () = close (IntSet.foldl (op::) [] (IntSet.intersection (!needed, bsVars)))
                    val res = List.filter (fn (v, _) => IntSet.member (!needed, v)) bs'
                  in
                    if List.length res <> List.length bs' then mark () else ();
                    res
                  end
                else bs'
            in
              if null bsKept then (mark (); body')
              else C.LetrecStar (bsKept, body')
            end
        | C.PrimOp (nm, args, sp) =>
            let
              val args' = List.map (fn a => go (env, tagEnv, funEnv, inlineVars, inlineNames, false, a)) args
              val folded =
                if #foldConstants opts then
                  case foldPrimOp (nm, args') of
                    SOME e' => SOME e'
                  | NONE =>
                      (case args' of
                         [arg] =>
                           (case foldPredByTag (nm, tagOfExp (!assignedRef, tagEnv, arg)) of
                              SOME b =>
                                SOME (if isPureExp arg then C.Lit (C.CBool b)
                                      else mkBegin [arg, C.Lit (C.CBool b)])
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
        | C.CallCC (f, sp) => C.CallCC (go (env, tagEnv, funEnv, inlineVars, inlineNames, false, f), sp)
        | C.Values es => C.Values (List.map (fn x => go (env, tagEnv, funEnv, inlineVars, inlineNames, false, x)) es)
        | C.CallWithValues (p, c, sp) =>
            let
              val p' = go (env, tagEnv, funEnv, inlineVars, inlineNames, false, p)
              val c' = go (env, tagEnv, funEnv, inlineVars, inlineNames, false, c)
            in
              if #fuseCallWithValues opts then
                case fuseCWV (nextVar, p', c', sp) of
                  SOME fused => (mark (); fused)
                | NONE => C.CallWithValues (p', c', sp)
              else
                C.CallWithValues (p', c', sp)
            end
        | C.DynamicWind (b, t, a, sp) =>
            C.DynamicWind (go (env, tagEnv, funEnv, inlineVars, inlineNames, false, b),
                           go (env, tagEnv, funEnv, inlineVars, inlineNames, false, t),
                           go (env, tagEnv, funEnv, inlineVars, inlineNames, false, a), sp)
        | C.WithExnHandler (h, t, sp) =>
            C.WithExnHandler (go (env, tagEnv, funEnv, inlineVars, inlineNames, false, h),
                              go (env, tagEnv, funEnv, inlineVars, inlineNames, false, t), sp)
        | C.Raise (ex, sp) => C.Raise (go (env, tagEnv, funEnv, inlineVars, inlineNames, false, ex), sp)
        | C.RaiseContinuable (ex, sp) => C.RaiseContinuable (go (env, tagEnv, funEnv, inlineVars, inlineNames, false, ex), sp)

      val exp' = go (IntMap.empty, IntMap.empty, IntMap.empty, IntSet.empty, StringSet.empty, true, exp)
    in
      (exp', !changed)
    end

  (* ---- ContFree, Total, and Escaping analysis ---- *)

  (* ---- `values` and `call-with-values` called through their globals ---- *)

  (* A clause that gives back its parameters, in order, as its values *)
  fun givesParams (C.Fixed n, ps, body) =
        (case body of
           C.Values es =>
             List.length es = n
             andalso ListPair.all (fn (C.Var v, p) => v = p | _ => false) (es, ps)
         | C.Var v => ps = [v]
         | _ => false)
    | givesParams _ = false

  (* A clause that passes its two parameters to `call-with-values` *)
  fun passesToCwv (C.Fixed 2, [p, c], C.CallWithValues (C.Var p', C.Var c', _)) =
        p = p' andalso c = c'
    | passesToCwv _ = false

  (* `resolveValuesGlobals prog`: a call of a global set once, to a lambda
     whose clause for the call gives back its parameters (the libraries'
     `values`) or passes them to `call-with-values`, becomes that form, where
     the set comes first: the global is set on the program's straight line
     (not under a branch or a lambda), before the call is reached or the
     lambda that makes it is made. *)
  fun resolveValuesGlobals ({globals, init} : C.program) : C.program =
    let
      val sets : int StringMap.map ref = ref StringMap.empty
      fun countSets (e : C.core_exp) : C.core_exp =
        (case e of
           C.SetGlobal (lib, slot, _) =>
             let val k = globalKey (lib, slot) in
               sets := StringMap.insert (!sets, k, getOpt (StringMap.find (!sets, k), 0) + 1)
             end
         | _ => ();
         ignore (C.mapChildren countSets e);
         e)
      val _ = countSets init
      val known : (C.arity * int list * C.core_exp) list StringMap.map ref = ref StringMap.empty
      val importedKind : string StringMap.map =
        List.foldl (fn ((lib, slot, nm), m) =>
          let val k = globalKey (lib, slot) in
            if lib = {libPath = ["scheme", "base"], name = "base"}
               andalso (nm = "values" orelse nm = "call-with-values") then
              StringMap.insert (m, k, nm)
            else if lib = {libPath = ["rnrs", "base"], name = "base"}
                    andalso nm = "values" then
              StringMap.insert (m, k, nm)
            else m
          end) StringMap.empty globals

      fun resolve (f : C.core_exp, args : C.core_exp list, sp : C.span) : C.core_exp =
        case f of
          C.Global (lib, slot) =>
            let val k = globalKey (lib, slot) in
              case StringMap.find (!known, k) of
                SOME clauses =>
                  (case findMatchingClause (clauses, List.length args) of
                     SOME (_, ar, ps, body) =>
                       if givesParams (ar, ps, body) then C.Values args
                       else if passesToCwv (ar, ps, body) then
                         (case args of
                            [p, c] => C.CallWithValues (p, c, sp)
                          | _ => C.App (f, args, sp))
                       else C.App (f, args, sp)
                   | NONE => C.App (f, args, sp))
              | NONE =>
                  if not (StringMap.member (!sets, k)) then
                    case StringMap.find (importedKind, k) of
                      SOME "values" => C.Values args
                    | SOME "call-with-values" =>
                        (case args of
                           [p, c] => C.CallWithValues (p, c, sp)
                         | _ => C.App (f, args, sp))
                    | _ => C.App (f, args, sp)
                  else C.App (f, args, sp)
            end
        | _ => C.App (f, args, sp)

      (* `straight`: `e` is evaluated, once, wherever the program gets to it *)
      fun go (straight : bool) (e : C.core_exp) : C.core_exp =
        case e of
          C.SetGlobal (lib, slot, rhs) =>
            let
              val k = globalKey (lib, slot)
              val rhs' = go false rhs
            in
              (case rhs' of
                 C.Lam {clauses, ...} =>
                   if straight andalso StringMap.find (!sets, k) = SOME 1 then
                     known := StringMap.insert (!known, k, clauses)
                   else ()
               | _ => ());
              C.SetGlobal (lib, slot, rhs')
            end
        | C.App (f, args, sp) =>
            let
              val f' = go false f
              val args' = List.map (go false) args
            in
              resolve (f', args', sp)
            end
        | C.Begin es => C.Begin (List.map (go straight) es)
        | C.Let (bs, body) =>
            let val bs' = List.map (fn (v, r) => (v, go straight r)) bs in
              C.Let (bs', go straight body)
            end
        | C.LetrecStar (bs, body) =>
            let val bs' = List.map (fn (v, r) => (v, go straight r)) bs in
              C.LetrecStar (bs', go straight body)
            end
        | C.If (c, t, f) =>
            let val c' = go straight c in
              C.If (c', go false t, go false f)
            end
        | _ => C.mapChildren (go false) e
    in
      {globals = globals, init = go true init}
    end

  (* ---- Procedures every return of which gives several values ---- *)

  (* The most values a procedure gives back through a tuple *)
  val maxResults = 16

  (* How many values every return of an expression gives: not known yet (a
     call of a procedure being worked out), the same n, or no one n *)
  datatype results = Unknown | Exactly of int | Varies

  fun meetResults (Unknown, r) = r
    | meetResults (r, Unknown) = r
    | meetResults (Exactly a, Exactly b) = if a = b then Exactly a else Varies
    | meetResults _ = Varies

  (* `tailResults call e`: how many values every tail of `e` gives, where
     `call (v, argc)` says it of a call of the variable `v` with `argc`
     arguments *)
  fun tailResults (call : int * int -> results) (e : C.core_exp) : results =
    case e of
      C.Values es =>
        let val n = List.length es in
          if n >= 2 andalso n <= maxResults then Exactly n else Varies
        end
    | C.App (C.Var v, args, _) => call (v, List.length args)
    | C.If (_, t, f) => meetResults (tailResults call t, tailResults call f)
    | C.Begin [] => Varies
    | C.Begin es => tailResults call (List.last es)
    | C.Let (_, body) => tailResults call body
    | C.LetrecStar (_, body) => tailResults call body
    | _ => Varies

  (* The body of a lambda of one fixed clause, and its arity *)
  fun oneClause (clauses : (C.arity * int list * C.core_exp) list) : (int * C.core_exp) option =
    case clauses of
      [(C.Fixed k, _, body)] => if k <= maxResults then SOME (k, body) else NONE
    | _ => NONE

  (* `callResults (lams, varToLam, results) (v, argc)`: what a call of `v`
     with `argc` arguments gives back, `v` bound to a lambda of one fixed
     clause that takes `argc` *)
  fun callResults (lamClauses : int -> (C.arity * int list * C.core_exp) list option,
                   varToLam : int IntMap.map, results : int -> results) (v : int, argc : int) : results =
    case IntMap.find (varToLam, v) of
      SOME lid =>
        (case Option.mapPartial oneClause (lamClauses lid) of
           SOME (k, _) => if k = argc then results lid else Varies
         | NONE => Varies)
    | NONE => Varies

  (* Whether `e` makes a lambda: a twin's body is lowered a second time, and
     a lambda's functions are named once *)
  fun makesLam (e : C.core_exp) : bool =
    case e of
      C.Lam _ => true
    | _ =>
        let val found = ref false in
          ignore (C.mapChildren (fn x => (if makesLam x then found := true else (); x)) e);
          !found
        end

  (* `resultsOf (lamClauses, ids, varToLam)`: the n of values every return of
     each lambda of one fixed clause that makes no lambda gives, by the
     greatest fixed point over the calls in its tails, so that a loop that
     ends in `values` keeps it *)
  fun resultsOf (lamClauses : int -> (C.arity * int list * C.core_exp) list option,
                 ids : int list, varToLam : int IntMap.map) : int IntMap.map =
    let
      val start =
        List.foldl (fn (id, m) =>
          case Option.mapPartial oneClause (lamClauses id) of
            SOME (_, body) => if makesLam body then m else IntMap.insert (m, id, Unknown)
          | NONE => m) IntMap.empty ids
      fun round (cur : results IntMap.map) : results IntMap.map =
        let
          fun results lid = getOpt (IntMap.find (cur, lid), Varies)
          val call = callResults (lamClauses, varToLam, results)
        in
          IntMap.mapi (fn (id, r) =>
            case (r, Option.mapPartial oneClause (lamClauses id)) of
              (Varies, _) => Varies
            | (_, SOME (_, body)) => meetResults (r, tailResults call body)
            | (_, NONE) => Varies) cur
        end
      fun fix (cur : results IntMap.map) : results IntMap.map =
        let val next = round cur in
          if IntMap.values next = IntMap.values cur then cur else fix next
        end
    in
      IntMap.foldli (fn (id, Exactly n, m) => IntMap.insert (m, id, n) | (_, _, m) => m)
                    IntMap.empty (fix start)
    end

  (* `fusedResultsWith (lamClauses, varToLam, results) (p, c)`: `SOME n` when
     `(call-with-values p c)` can take its values from a tuple: `p` is a
     thunk, a lambda or a variable bound to one, every return of which gives
     `n` values, and `c` takes `n` arguments if it is a lambda or bound to one *)
  fun fusedResultsWith (lamClauses : int -> (C.arity * int list * C.core_exp) list option,
                        varToLam : int IntMap.map, results : int -> int option)
                       (p : C.core_exp, c : C.core_exp) : int option =
    let
      fun res lid = case results lid of SOME n => Exactly n | NONE => Varies
      val call = callResults (lamClauses, varToLam, res)
      val produced =
        case p of
          C.Lam {clauses = [(C.Fixed 0, [], body)], ...} => tailResults call body
        | C.Var v => call (v, 0)
        | _ => Varies
      fun accepts (clauses, n) = isSome (findMatchingClause (clauses, n))
    in
      case produced of
        Exactly n =>
          let
            val takes =
              case c of
                C.Lam {clauses, ...} => accepts (clauses, n)
              | C.Var v =>
                  (case IntMap.find (varToLam, v) of
                     SOME lid =>
                       (case lamClauses lid of
                          SOME clauses => accepts (clauses, n)
                        | NONE => false)
                   | NONE => true)
              | _ => true
          in
            if takes then SOME n else NONE
          end
      | _ => NONE
    end

  fun analyzeProgram (opts : options, {globals, init} : C.program)
      : lam_info IntMap.map * int IntMap.map * bool * bool =
    let
      val lamDefs : {id : int, name : string option, clauses : (C.arity * int list * C.core_exp) list, span : C.span} IntMap.map ref =
        ref IntMap.empty
      val varToLam : int IntMap.map ref = ref IntMap.empty
      val escaping : IntSet.set ref = ref IntSet.empty
      val assigned = C.assignedVars init

      fun markEsc (e : C.core_exp) : unit =
        case e of
          C.Lam {id, ...} => escaping := IntSet.add (!escaping, id)
        | C.Var v =>
            (case IntMap.find (!varToLam, v) of
               SOME lid => escaping := IntSet.add (!escaping, lid)
             | NONE => ())
        | _ => ()

      (* Pass A: collect all Lams and Var->Lam bindings *)
      fun collect (e : C.core_exp) : unit =
        case e of
          C.Lit _ => ()
        | C.Var _ => ()
        | C.Global _ => ()
        | C.SetVar (_, r) => collect r
        | C.SetGlobal (_, _, r) => collect r
        | C.Lam {id, name, clauses, span} => (
            lamDefs := IntMap.insert (!lamDefs, id, {id = id, name = name, clauses = clauses, span = span});
            List.app (fn (_, _, b) => collect b) clauses
          )
        | C.App (f, args, _) => (collect f; List.app collect args)
        | C.If (c, t, f) => (collect c; collect t; collect f)
        | C.Begin es => List.app collect es
        | C.Let (bs, body) => (
            List.app (fn (v, rhs) => (
              collect rhs;
              if not (IntSet.member (assigned, v)) then
                case rhs of
                  C.Lam {id, ...} => varToLam := IntMap.insert (!varToLam, v, id)
                | C.Var u =>
                    (case IntMap.find (!varToLam, u) of
                       SOME lid => varToLam := IntMap.insert (!varToLam, v, lid)
                     | NONE => ())
                | _ => ()
              else ()
            )) bs;
            collect body
          )
        | C.LetrecStar (bs, body) => (
            List.app (fn (v, rhs) =>
              if not (IntSet.member (assigned, v)) then
                case rhs of
                  C.Lam {id, ...} => varToLam := IntMap.insert (!varToLam, v, id)
                | _ => ()
              else ()
            ) bs;
            List.app (fn (_, rhs) => collect rhs) bs;
            collect body
          )
        | C.PrimOp (_, args, _) => List.app collect args
        | C.CallCC (f, _) => collect f
        | C.Values es => List.app collect es
        | C.CallWithValues (p, c, _) => (collect p; collect c)
        | C.DynamicWind (b, t, a, _) => (collect b; collect t; collect a)
        | C.WithExnHandler (h, t, _) => (collect h; collect t)
        | C.Raise (ex, _) => collect ex
        | C.RaiseContinuable (ex, _) => collect ex

      val () = collect init

      (* Pass D, before C and B, whose fusions of `call-with-values` it gives *)
      fun lamClauses id = Option.map #clauses (IntMap.find (!lamDefs, id))
      val fuses = #fuseCallWithValues opts
      val resultsMap : int IntMap.map =
        if fuses then resultsOf (lamClauses, IntMap.keys (!lamDefs), !varToLam)
        else IntMap.empty
      fun fusedResults (p, c) =
        if fuses then fusedResultsWith (lamClauses, !varToLam, fn id => IntMap.find (resultsMap, id)) (p, c)
        else NONE

      (* Pass C: fixed-point ContFree & Total analysis *)
      val knownGlobMap : (bool * bool) StringMap.map =
        List.foldl (fn ({lib, slot, contFree, total}, m) =>
                      StringMap.insert (m, globalKey (lib, slot), (contFree, total)))
                   StringMap.empty (#knownGlobals opts)

      (* a lambda that can have a direct entry: one that has none is called
         with a continuation, so that what calls it is not free of one *)
      fun clauseEligible (C.Fixed n, _, _) = n >= 0 andalso n <= 16
        | clauseEligible (C.AtLeast n, _, _) = n >= 0 andalso n <= 16
      val cfMap : bool ref IntMap.map =
        IntMap.map (fn {clauses, ...} => ref (#analyzeContFree opts andalso not (null clauses) andalso List.all clauseEligible clauses))
                   (!lamDefs)
      val totMap : bool ref IntMap.map =
        IntMap.map (fn _ => ref (#analyzeContFree opts)) (!lamDefs)

      fun getCf id = case IntMap.find (cfMap, id) of SOME r => !r | NONE => false
      fun getTot id = case IntMap.find (totMap, id) of SOME r => !r | NONE => false

      fun analyzeExp (e : C.core_exp) : bool * bool =
        case e of
          C.Lit _ => (true, true)
        | C.Var _ => (true, true)
        | C.Global _ => (true, false) (* global read checks Uninit *)
        | C.SetVar (_, rhs) => (#1 (analyzeExp rhs), false)
        | C.SetGlobal (_, _, rhs) => analyzeExp rhs
        | C.Lam _ => (true, true)
        | C.If (c, t, f) =>
            let
              val (cf1, t1) = analyzeExp c
              val (cf2, t2) = analyzeExp t
              val (cf3, t3) = analyzeExp f
            in
              (cf1 andalso cf2 andalso cf3, t1 andalso t2 andalso t3)
            end
        | C.Begin es =>
            List.foldl (fn (x, (cf, tot)) =>
              let val (cx, tx) = analyzeExp x in (cf andalso cx, tot andalso tx) end)
              (true, true) es
        | C.Let (bs, body) =>
            let
              val (bcf, btot) =
                List.foldl (fn ((_, r), (cf, tot)) =>
                  let val (cx, tx) = analyzeExp r in (cf andalso cx, tot andalso tx) end)
                  (true, true) bs
              val (cf, tot) = analyzeExp body
            in
              (bcf andalso cf, btot andalso tot)
            end
        | C.LetrecStar (bs, body) =>
            let
              val (bcf, btot) =
                List.foldl (fn ((_, r), (cf, tot)) =>
                  let val (cx, tx) = analyzeExp r in (cf andalso cx, tot andalso tx) end)
                  (true, true) bs
              val (cf, tot) = analyzeExp body
            in
              (bcf andalso cf, btot andalso tot)
            end
        | C.Values es =>
            List.foldl (fn (x, (cf, tot)) =>
              let val (cx, tx) = analyzeExp x in (cf andalso cx, tot andalso tx) end)
              (true, true) es
        | C.CallCC _ => (false, false)
        | C.DynamicWind _ => (false, false)
        | C.WithExnHandler _ => (false, false)
        | C.Raise _ => (false, false)
        | C.RaiseContinuable _ => (false, false)
        | C.CallWithValues (p, c, sp) =>
            (* a fused one is direct where its producer's body and its
               consumer are (ScmToMid.expIsContFree) *)
            (case fusedResults (p, c) of
               SOME _ =>
                 let
                   val (pcf, ptot) =
                     case p of
                       C.Lam {clauses = [(_, _, body)], ...} => analyzeExp body
                     | _ => analyzeExp (C.App (p, [], sp))
                   val (ccf, ctot) =
                     case c of
                       C.Lam {id, ...} => (getCf id, getTot id)
                     | C.Var v =>
                         (case IntMap.find (!varToLam, v) of
                            SOME lid => (getCf lid, getTot lid)
                          | NONE => (false, false))
                     | _ => (false, false)
                 in
                   (pcf andalso ccf, ptot andalso ctot)
                 end
             | NONE => (false, false))
        | C.PrimOp (nm, args, _) =>
            if nm = "apply" orelse nm = "$apply" then
              (false, false)
            else
              let
                val (acf, atot) =
                  List.foldl (fn (x, (cf, tot)) =>
                    let val (cx, tx) = analyzeExp x in (cf andalso cx, tot andalso tx) end)
                    (true, true) args
              in
                (acf, atot andalso C.isTotalPrimOp nm)
              end
        | C.App (f, args, _) =>
            let
              val (acf, atot) =
                List.foldl (fn (x, (cf, tot)) =>
                  let val (cx, tx) = analyzeExp x in (cf andalso cx, tot andalso tx) end)
                  (true, true) args
              val argc = List.length args
            in
              case f of
                C.Lam {id, clauses, ...} =>
                  (case findMatchingClause (clauses, argc) of
                     SOME _ => (acf andalso getCf id, atot andalso getTot id)
                   | NONE => (acf, false))
              | C.Var v =>
                  (case IntMap.find (!varToLam, v) of
                     SOME lid =>
                       (case IntMap.find (!lamDefs, lid) of
                          SOME {clauses, ...} =>
                            (case findMatchingClause (clauses, argc) of
                               SOME _ => (acf andalso getCf lid, atot andalso getTot lid)
                             | NONE => (acf, false))
                        | NONE => (false, false))
                   | NONE => (false, false))
              | C.Global (lib, slot) =>
                  (case StringMap.find (knownGlobMap, globalKey (lib, slot)) of
                     SOME (gcf, gtot) => (acf andalso gcf, atot andalso gtot)
                   | NONE => (false, false))
              | _ => (false, false)
            end

      val () =
        if #analyzeContFree opts then
          let
            val changed = ref true
          in
            while !changed do (
              changed := false;
              IntMap.app (fn {id, clauses, ...} =>
                let
                  val rCf = Option.valOf (IntMap.find (cfMap, id))
                  val rTot = Option.valOf (IntMap.find (totMap, id))
                  val (newCf, newTot) =
                    List.foldl (fn ((_, _, b), (cf, tot)) =>
                      let val (bcf, btot) = analyzeExp b in (cf andalso bcf, tot andalso btot) end)
                      (!rCf, !rTot) clauses
                in
                  if newCf <> !rCf then (rCf := newCf; changed := true) else ();
                  if newTot <> !rTot then (rTot := newTot; changed := true) else ()
                end
              ) (!lamDefs)
            )
          end
        else ()

      (* Pass B: detect escaping Lams (after D & C so fused CallWithValues doesn't escape) *)
      fun walkEsc (e : C.core_exp) : unit =
        case e of
          C.Lit _ => ()
        | C.Var v => markEsc (C.Var v)
        | C.Global _ => ()
        | C.SetVar (v, rhs) => (markEsc (C.Var v); walkEsc rhs)
        | C.SetGlobal (_, _, rhs) => walkEsc rhs
        | C.Lam {id, clauses, ...} => (
            escaping := IntSet.add (!escaping, id);
            List.app (fn (_, _, b) => walkEsc b) clauses
          )
        | C.App (f, args, _) =>
            (List.app walkEsc args;
             case f of
               C.Lam {id, clauses, ...} =>
                 (case findMatchingClause (clauses, List.length args) of
                    SOME _ => List.app (fn (_, _, b) => walkEsc b) clauses
                  | NONE => walkEsc f)
             | C.Var v =>
                 (case IntMap.find (!varToLam, v) of
                    SOME lid =>
                      (case IntMap.find (!lamDefs, lid) of
                         SOME {clauses, ...} =>
                           (case findMatchingClause (clauses, List.length args) of
                              SOME _ => ()
                            | NONE => escaping := IntSet.add (!escaping, lid))
                       | NONE => escaping := IntSet.add (!escaping, lid))
                  | NONE => ())
             | _ => walkEsc f)
        | C.If (c, t, f) => (walkEsc c; walkEsc t; walkEsc f)
        | C.Begin es => List.app walkEsc es
        | C.Let (bs, body) => (
            List.app (fn (v, rhs) =>
              if IntMap.member (!varToLam, v) then
                case rhs of
                  C.Lam {clauses, ...} => List.app (fn (_, _, b) => walkEsc b) clauses
                | C.Var _ => ()
                | _ => walkEsc rhs
              else
                walkEsc rhs
            ) bs;
            walkEsc body
          )
        | C.LetrecStar (bs, body) => (
            List.app (fn (v, rhs) =>
              if IntMap.member (!varToLam, v) then
                case rhs of
                  C.Lam {clauses, ...} => List.app (fn (_, _, b) => walkEsc b) clauses
                | C.Var _ => ()
                | _ => walkEsc rhs
              else
                walkEsc rhs
            ) bs;
            walkEsc body
          )
        | C.PrimOp (_, args, _) => List.app walkEsc args
        | C.CallCC (f, _) => walkEsc f
        | C.Values es => List.app walkEsc es
        | C.CallWithValues (p, c, sp) =>
            (case fusedResults (p, c) of
               SOME _ =>
                 let
                   val pDir =
                     case p of
                       C.Lam {clauses = [(_, _, body)], ...} => #1 (analyzeExp body)
                     | _ => #1 (analyzeExp (C.App (p, [], sp)))
                 in
                   if pDir then
                     ((case p of
                         C.Lam {clauses = [(_, _, body)], ...} => walkEsc body
                       | C.Var _ => ()
                       | _ => walkEsc p);
                      case c of
                        C.Lam {clauses, ...} => List.app (fn (_, _, b) => walkEsc b) clauses
                      | C.Var v =>
                          if IntMap.member (!varToLam, v) then () else walkEsc c
                      | _ => walkEsc c)
                   else
                     (walkEsc p; walkEsc c)
                 end
             | NONE => (walkEsc p; walkEsc c))
        | C.DynamicWind (b, t, a, _) => (walkEsc b; walkEsc t; walkEsc a)
        | C.WithExnHandler (h, t, _) => (walkEsc h; walkEsc t)
        | C.Raise (ex, _) => walkEsc ex
        | C.RaiseContinuable (ex, _) => walkEsc ex

      val () = walkEsc init

      (* Pass E: the lambdas whose twins a fused `call-with-values` calls,
         from its producer or from another twin's tail; only these keep
         their `results`, so that no other gets a twin *)
      val twinned : IntSet.set ref = ref IntSet.empty
      fun tailCallees (e : C.core_exp) : int list =
        case e of
          C.App (C.Var v, _, _) => (case IntMap.find (!varToLam, v) of SOME lid => [lid] | NONE => [])
        | C.If (_, t, f) => tailCallees t @ tailCallees f
        | C.Begin [] => []
        | C.Begin es => tailCallees (List.last es)
        | C.Let (_, body) => tailCallees body
        | C.LetrecStar (_, body) => tailCallees body
        | _ => []
      fun twin (lid : int) : unit =
        if IntSet.member (!twinned, lid) orelse not (IntMap.member (resultsMap, lid)) then ()
        else
          (twinned := IntSet.add (!twinned, lid);
           case lamClauses lid of
             SOME [(_, _, body)] => List.app twin (tailCallees body)
           | _ => ())
      fun walkTwins (e : C.core_exp) : C.core_exp =
        (case e of
           C.CallWithValues (p, c, _) =>
             if isSome (fusedResults (p, c)) then
               case p of
                 C.Lam {clauses = [(_, _, body)], ...} => List.app twin (tailCallees body)
               | C.Var v => Option.app twin (IntMap.find (!varToLam, v))
               | _ => ()
             else ()
         | _ => ();
         ignore (C.mapChildren walkTwins e);
         e)
      val () = if IntMap.isEmpty resultsMap then () else ignore (walkTwins init)

      val infoMap : lam_info IntMap.map =
        IntMap.map (fn {id, name, clauses, span} =>
          let
            val cf = getCf id
            val tot = getTot id
          in
            {
              id = id,
              name = name,
              contFree = cf,
              total = tot,
              canDirect = cf,
              escaping = IntSet.member (!escaping, id),
              clauses = List.map (fn (ar, ps, _) => (ar, ps)) clauses,
              results = if IntSet.member (!twinned, id) then IntMap.find (resultsMap, id) else NONE,
              span = span
            }
          end
        ) (!lamDefs)

      val (progCf, progTot) =
        if #analyzeContFree opts then analyzeExp init else (false, false)
      val _ = globals
    in
      (infoMap, !varToLam, progCf, progTot)
    end

  fun isPureInitExp (e : C.core_exp) : bool =
    case e of
      C.Lit _ => true
    | C.Var _ => true
    | C.Lam _ => true
    | C.If (c, t, f) => isPureInitExp c andalso isPureInitExp t andalso isPureInitExp f
    | C.Begin es => List.all isPureInitExp es
    | C.Let (bs, body) => List.all (fn (_, r) => isPureInitExp r) bs andalso isPureInitExp body
    | C.LetrecStar (bs, body) => List.all (fn (_, r) => isPureInitExp r) bs andalso isPureInitExp body
    | C.PrimOp ("string-append", args, _) => List.all isPureInitExp args
    | C.PrimOp (nm, args, _) => C.isTotalPrimOp nm andalso List.all isPureInitExp args
    | C.Values es => List.all isPureInitExp es
    | _ => false

  fun shakeDeadGlobals (prog as {globals, init} : C.program) : C.program =
    if isEvalReachable prog then prog
    else
      let
        val setCounts : int StringMap.map ref = ref StringMap.empty
        fun incSet k = setCounts := StringMap.insert (!setCounts, k, getOpt (StringMap.find (!setCounts, k), 0) + 1)
        fun countSets (e : C.core_exp) : unit =
          case e of
            C.Lit _ => ()
          | C.Var _ => ()
          | C.Global _ => ()
          | C.SetVar (_, r) => countSets r
          | C.SetGlobal (lib, slot, r) => (incSet (globalKey (lib, slot)); countSets r)
          | C.Lam {clauses, ...} => List.app (countSets o #3) clauses
          | C.App (f, args, _) => (countSets f; List.app countSets args)
          | C.If (c, t, f) => (countSets c; countSets t; countSets f)
          | C.Begin es => List.app countSets es
          | C.Let (bs, b) => (List.app (countSets o #2) bs; countSets b)
          | C.LetrecStar (bs, b) => (List.app (countSets o #2) bs; countSets b)
          | C.PrimOp (_, args, _) => List.app countSets args
          | C.CallCC (f, _) => countSets f
          | C.Values es => List.app countSets es
          | C.CallWithValues (p, c, _) => (countSets p; countSets c)
          | C.DynamicWind (b, t, a, _) => (countSets b; countSets t; countSets a)
          | C.WithExnHandler (h, t, _) => (countSets h; countSets t)
          | C.Raise (ex, _) => countSets ex
          | C.RaiseContinuable (ex, _) => countSets ex
        val () = countSets init

        val liveGlobals : StringSet.set ref = ref StringSet.empty
        val worklist : string list ref = ref []
        val shakeMap : C.core_exp StringMap.map ref = ref StringMap.empty

        fun addRead (lib : C.lib_ref, slot : int) : unit =
          let val k = globalKey (lib, slot) in
            if StringSet.member (!liveGlobals, k) then ()
            else (liveGlobals := StringSet.add (!liveGlobals, k); worklist := k :: !worklist)
          end

        fun scanReads (e : C.core_exp) : unit =
          case e of
            C.Lit _ => ()
          | C.Var _ => ()
          | C.Global (lib, slot) => addRead (lib, slot)
          | C.SetVar (_, r) => scanReads r
          | C.SetGlobal (_, _, r) => scanReads r
          | C.Lam {clauses, ...} => List.app (scanReads o #3) clauses
          | C.App (f, args, _) => (scanReads f; List.app scanReads args)
          | C.If (c, t, f) => (scanReads c; scanReads t; scanReads f)
          | C.Begin es => List.app scanReads es
          | C.Let (bs, b) => (List.app (scanReads o #2) bs; scanReads b)
          | C.LetrecStar (bs, b) => (List.app (scanReads o #2) bs; scanReads b)
          | C.PrimOp (_, args, _) => List.app scanReads args
          | C.CallCC (f, _) => scanReads f
          | C.Values es => List.app scanReads es
          | C.CallWithValues (p, c, _) => (scanReads p; scanReads c)
          | C.DynamicWind (b, t, a, _) => (scanReads b; scanReads t; scanReads a)
          | C.WithExnHandler (h, t, _) => (scanReads h; scanReads t)
          | C.Raise (ex, _) => scanReads ex
          | C.RaiseContinuable (ex, _) => scanReads ex

        fun scanSpine (inTail : bool, e : C.core_exp) : unit =
          case e of
            C.Begin [] => ()
          | C.Begin es =>
              let
                fun go ([]) = ()
                  | go [last] = scanSpine (inTail, last)
                  | go (x :: rest) = (scanSpine (false, x); go rest)
              in
                go es
              end
          | C.Let (bs, b) =>
              (List.app (scanReads o #2) bs; scanSpine (inTail, b))
          | C.LetrecStar (bs, b) =>
              (List.app (scanReads o #2) bs; scanSpine (inTail, b))
          | C.SetGlobal (lib, slot, rhs) =>
              let val gk = globalKey (lib, slot) in
                if not inTail
                   andalso getOpt (StringMap.find (!setCounts, gk), 0) = 1
                   andalso isPureInitExp rhs
                   andalso not (StringMap.member (!shakeMap, gk)) then
                  shakeMap := StringMap.insert (!shakeMap, gk, rhs)
                else
                  scanReads rhs
              end
          | _ => scanReads e

        val () = scanSpine (true, init)

        val visited = ref StringSet.empty
        fun drainWorklist () =
          case !worklist of
            [] => ()
          | k :: rest =>
              (worklist := rest;
               if StringSet.member (!visited, k) then drainWorklist ()
               else
                 (visited := StringSet.add (!visited, k);
                  (case StringMap.find (!shakeMap, k) of
                     SOME rhs => scanReads rhs
                   | NONE => ());
                  drainWorklist ()))
        val () = drainWorklist ()

        val sm = !shakeMap
        val lg = !liveGlobals
        val didDrop = ref false

        fun rewriteSpine (inTail : bool, e : C.core_exp) : C.core_exp =
          case e of
            C.Begin [] => e
          | C.Begin es =>
              let
                fun go [] = []
                  | go [last] = [rewriteSpine (inTail, last)]
                  | go (x :: rest) = rewriteSpine (false, x) :: go rest
              in
                mkBegin (go es)
              end
          | C.Let (bs, b) => C.Let (bs, rewriteSpine (inTail, b))
          | C.LetrecStar (bs, b) => C.LetrecStar (bs, rewriteSpine (inTail, b))
          | C.SetGlobal (lib, slot, _) =>
              let val gk = globalKey (lib, slot) in
                if not inTail andalso StringMap.member (sm, gk) andalso not (StringSet.member (lg, gk)) then
                  (didDrop := true; C.Lit C.CVoid)
                else e
              end
          | _ => e

        val init' = rewriteSpine (true, init)
      in
        if not (!didDrop) then prog
        else
          let
            val present = ref StringSet.empty
            fun collectAll (e : C.core_exp) : unit =
              case e of
                C.Lit _ => ()
              | C.Var _ => ()
              | C.Global (lib, slot) => present := StringSet.add (!present, globalKey (lib, slot))
              | C.SetVar (_, r) => collectAll r
              | C.SetGlobal (lib, slot, r) =>
                  (present := StringSet.add (!present, globalKey (lib, slot)); collectAll r)
              | C.Lam {clauses, ...} => List.app (collectAll o #3) clauses
              | C.App (f, args, _) => (collectAll f; List.app collectAll args)
              | C.If (c, t, f) => (collectAll c; collectAll t; collectAll f)
              | C.Begin es => List.app collectAll es
              | C.Let (bs, b) => (List.app (collectAll o #2) bs; collectAll b)
              | C.LetrecStar (bs, b) => (List.app (collectAll o #2) bs; collectAll b)
              | C.PrimOp (_, args, _) => List.app collectAll args
              | C.CallCC (f, _) => collectAll f
              | C.Values es => List.app collectAll es
              | C.CallWithValues (p, c, _) => (collectAll p; collectAll c)
              | C.DynamicWind (b, t, a, _) => (collectAll b; collectAll t; collectAll a)
              | C.WithExnHandler (h, t, _) => (collectAll h; collectAll t)
              | C.Raise (ex, _) => collectAll ex
              | C.RaiseContinuable (ex, _) => collectAll ex
            val () = collectAll init'
            val pset = !present
            val globals' =
              List.filter (fn (lib, slot, _) => StringSet.member (pset, globalKey (lib, slot))) globals
          in
            {globals = globals', init = init'}
          end
      end

  fun optimizeWithBudget (budget : int, shake : bool, opts : options, prog0 : C.program) : opt_result =
    let
      val p00 = if shake then shakeDeadGlobals prog0 else prog0
      val p0 =
        if #foldConstants opts orelse #betaReduce opts orelse #fuseCallWithValues opts then
          unboxInitSetVars p00
        else p00
      val p1 = if #fixLetrec opts then ScmLetrec.fixProgram p0 else p0
      val p2 = if #assignConv opts then ScmAssignConv.convertProgram p1 else p1
      val (p3, startStamp) = freshenProgram p2
      val nextVar = ref startStamp
      val nextLam = ref (C.maxLamIdProg p3 + 1)
      val p3 = if #fuseCallWithValues opts then resolveValuesGlobals p3 else p3
      val assignedRef = ref (C.assignedVars (#init p3))
      val inlineBudget = ref budget
      val allowTopInline = not (isEvalReachable p3)

      fun loop (roundsLeft : int, {globals, init} : C.program) : C.program =
        if roundsLeft <= 0 then {globals = globals, init = init}
        else
          let
            val (init', didChange) =
              simplifyOnce (opts, nextVar, nextLam, assignedRef, inlineBudget, allowTopInline, init)
            val pNext = {globals = globals, init = init'}
          in
            if didChange then loop (roundsLeft - 1, pNext) else pNext
          end

      val pOpt0 = loop (4, p3)
      val pOpt =
        if shake then
          let
            val pShook = shakeDeadGlobals pOpt0
            val pClean = loop (2, pShook)
          in
            shakeDeadGlobals pClean
          end
        else pOpt0
      val (pFinal, _) = freshenProgram pOpt
      val (lamInfo, varToLam, progCf, progTot) = analyzeProgram (opts, pFinal)
      val evalReach = isEvalReachable pFinal
    in
      {
        program = pFinal,
        lamInfo = lamInfo,
        varToLam = varToLam,
        progContFree = progCf,
        progTotal = progTot,
        evalReachable = evalReach,
        fusesValues = #fuseCallWithValues opts
      }
    end

  fun optimize (opts : options, prog0 : C.program) : opt_result =
    optimizeWithBudget (64, false, opts, prog0)

  fun optimizeWhole (opts : options, prog0 : C.program) : opt_result =
    optimizeWithBudget (256, true, opts, prog0)

  fun optimizeExp (opts : options, exp : C.core_exp) : opt_result =
    optimize (opts, {globals = [], init = exp})

  fun fusedResults ({fusesValues = false, ...} : opt_result, _ : C.core_exp, _ : C.core_exp) : int option = NONE
    | fusedResults ({lamInfo, varToLam, ...}, p, c) =
        let
          (* `lamInfo` keeps the clauses' shapes, not their bodies, which are not read *)
          fun lamClauses id =
            Option.map (fn (info : lam_info) => List.map (fn (ar, ps) => (ar, ps, C.Lit C.CVoid)) (#clauses info))
                       (IntMap.find (lamInfo, id))
          fun results id = Option.mapPartial #results (IntMap.find (lamInfo, id))
        in
          fusedResultsWith (lamClauses, varToLam, results) (p, c)
        end
end
