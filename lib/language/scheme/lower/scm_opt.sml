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
    results : int option
  }

  (* The switch of mid-proposals M7's landing commit (D5): set, rscheme makes
     the code it made before M7 *)
  val midBaseline : bool = isSome (OS.Process.getEnv "RSCHEME_MID_BASELINE")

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

  fun gcdInt (a : IntInf.int, b : IntInf.int) : IntInf.int =
    let fun g (x, y) = if y = 0 then x else g (y, x mod y) in
      g (IntInf.abs a, IntInf.abs b)
    end

  fun lcmInt (a : IntInf.int, b : IntInf.int) : IntInf.int =
    if a = 0 orelse b = 0 then 0
    else IntInf.abs (IntInf.quot (a, gcdInt (a, b)) * b)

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
           SOME zs => SOME (C.Lit (C.CInt (List.foldl gcdInt (IntInf.fromInt 0) zs)))
         | NONE => NONE)
    | ("lcm", _) =>
        (case extractInts args of
           SOME zs => SOME (C.Lit (C.CInt (List.foldl lcmInt (IntInf.fromInt 1) zs)))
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

  (* ---- Main simplification pass ---- *)

  datatype subst_val =
      SVVar of int
    | SVConst of C.const_datum

  fun simplifyOnce (opts : options, nextStamp : int ref, exp : C.core_exp) : C.core_exp * bool =
    let
      val changed = ref false
      fun mark () = changed := true

      fun go (env : subst_val IntMap.map, e : C.core_exp) : C.core_exp =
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
            in C.SetVar (v', go (env, rhs)) end
        | C.SetGlobal (lib, slot, rhs) => C.SetGlobal (lib, slot, go (env, rhs))
        | C.Lam {id, name, clauses, span} =>
            C.Lam {
              id = id,
              name = name,
              clauses = List.map (fn (ar, ps, b) => (ar, ps, go (env, b))) clauses,
              span = span
            }
        | C.App (f, args, sp) =>
            let
              val f' = go (env, f)
              val args' = List.map (fn a => go (env, a)) args
            in
              if #betaReduce opts then
                case f' of
                  C.Lam {clauses, ...} =>
                    (mark ();
                     case findMatchingClause (clauses, List.length args') of
                       SOME (_, ar, ps, body) => bindClauseArgs (ar, ps, args', body, sp)
                     | NONE => mkBegin (args' @ [C.PrimOp ("$case-lambda-error", [], sp)]))
                | _ => C.App (f', args', sp)
              else
                C.App (f', args', sp)
            end
        | C.If (c, t, f) =>
            let val c' = go (env, c) in
              if #foldConstants opts then
                case c' of
                  C.Lit (C.CBool false) => (mark (); go (env, f))
                | C.Lit _ => (mark (); go (env, t))
                | C.Lam _ => (mark (); go (env, t))
                | _ => C.If (c', go (env, t), go (env, f))
              else
                C.If (c', go (env, t), go (env, f))
            end
        | C.Begin es =>
            let
              val es' = List.map (fn x => go (env, x)) es
              val res = mkBegin es'
            in
              if List.length es <> (case res of C.Begin xs => List.length xs | _ => 1) then mark () else ();
              res
            end
        | C.Let (bs, body) =>
            let
              val bs0 = List.map (fn (v, r) => (v, go (env, r))) bs
              fun split ([], env', revKept) = (env', List.rev revKept)
                | split ((v, r) :: rest, env', revKept) =
                    if #foldConstants opts then
                      case r of
                        C.Var u => (mark (); split (rest, IntMap.insert (env', v, SVVar u), revKept))
                      | C.Lit d =>
                          if isImmediateConst d then
                            (mark (); split (rest, IntMap.insert (env', v, SVConst d), revKept))
                          else
                            split (rest, env', (v, r) :: revKept)
                      | _ => split (rest, env', (v, r) :: revKept)
                    else
                      split (rest, env', (v, r) :: revKept)
              val (env', kept) = split (bs0, env, [])
              val body' = go (env', body)
            in
              if null kept then (mark (); body')
              else C.Let (kept, body')
            end
        | C.LetrecStar (bs, body) =>
            C.LetrecStar (List.map (fn (v, r) => (v, go (env, r))) bs, go (env, body))
        | C.PrimOp (nm, args, sp) =>
            let
              val args' = List.map (fn a => go (env, a)) args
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
        | C.CallCC (f, sp) => C.CallCC (go (env, f), sp)
        | C.Values es => C.Values (List.map (fn x => go (env, x)) es)
        | C.CallWithValues (p, c, sp) =>
            let
              val p' = go (env, p)
              val c' = go (env, c)
            in
              if #fuseCallWithValues opts then
                case fuseCWV (nextStamp, p', c', sp) of
                  SOME fused => (mark (); fused)
                | NONE => C.CallWithValues (p', c', sp)
              else
                C.CallWithValues (p', c', sp)
            end
        | C.DynamicWind (b, t, a, sp) =>
            C.DynamicWind (go (env, b), go (env, t), go (env, a), sp)
        | C.WithExnHandler (h, t, sp) =>
            C.WithExnHandler (go (env, h), go (env, t), sp)
        | C.Raise (ex, sp) => C.Raise (go (env, ex), sp)
        | C.RaiseContinuable (ex, sp) => C.RaiseContinuable (go (env, ex), sp)

      val exp' = go (IntMap.empty, exp)
    in
      (exp', !changed)
    end

  (* ---- ContFree, Total, and Escaping analysis ---- *)

  fun globalKey (lib : C.lib_ref, slot : int) : string =
    C.libRefToString lib ^ "#" ^ Int.toString slot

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

  (* Whether `call-with-values` is fused beyond a literal producer *)
  fun fusesValues (opts : options) : bool = #fuseCallWithValues opts andalso not midBaseline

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

      fun resolve (f : C.core_exp, args : C.core_exp list, sp : C.span) : C.core_exp =
        case f of
          C.Global (lib, slot) =>
            (case StringMap.find (!known, globalKey (lib, slot)) of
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
             | NONE => C.App (f, args, sp))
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
          if IntMap.listItems next = IntMap.listItems cur then cur else fix next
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
      val lamDefs : {id : int, name : string option, clauses : (C.arity * int list * C.core_exp) list} IntMap.map ref =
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
        | C.Lam {id, name, clauses, ...} => (
            lamDefs := IntMap.insert (!lamDefs, id, {id = id, name = name, clauses = clauses});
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

      (* Pass B: detect escaping Lams *)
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
                | _ => walkEsc rhs
              else
                walkEsc rhs
            ) bs;
            walkEsc body
          )
        | C.PrimOp (_, args, _) => List.app walkEsc args
        | C.CallCC (f, _) => walkEsc f
        | C.Values es => List.app walkEsc es
        | C.CallWithValues (p, c, _) => (walkEsc p; walkEsc c)
        | C.DynamicWind (b, t, a, _) => (walkEsc b; walkEsc t; walkEsc a)
        | C.WithExnHandler (h, t, _) => (walkEsc h; walkEsc t)
        | C.Raise (ex, _) => walkEsc ex
        | C.RaiseContinuable (ex, _) => walkEsc ex

      val () = walkEsc init

      (* Pass D, before C, whose fusions of `call-with-values` it gives: how
         many values every return of each lambda of one fixed clause gives *)
      fun lamClauses id = Option.map #clauses (IntMap.find (!lamDefs, id))
      val fuses = fusesValues opts
      val resultsMap : int IntMap.map =
        if fuses then resultsOf (lamClauses, IntMap.listKeys (!lamDefs), !varToLam)
        else IntMap.empty
      fun fusedResults (p, c) =
        if fuses then fusedResultsWith (lamClauses, !varToLam, fn id => IntMap.find (resultsMap, id)) (p, c)
        else NONE

      (* Pass C: fixed-point ContFree & Total analysis *)
      val knownGlobMap : (bool * bool) StringMap.map =
        List.foldl (fn ({lib, slot, contFree, total}, m) =>
                      StringMap.insert (m, globalKey (lib, slot), (contFree, total)))
                   StringMap.empty (#knownGlobals opts)

      val cfMap : bool ref IntMap.map =
        IntMap.map (fn _ => ref (#analyzeContFree opts)) (!lamDefs)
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

      fun clauseEligible (C.Fixed n, _, _) = n >= 0 andalso n <= 16
        | clauseEligible (C.AtLeast n, _, _) = n >= 0 andalso n <= 16

      val infoMap : lam_info IntMap.map =
        IntMap.map (fn {id, name, clauses} =>
          let
            val cf = getCf id
            val tot = getTot id
            val canDir = cf andalso not (null clauses) andalso List.all clauseEligible clauses
          in
            {
              id = id,
              name = name,
              contFree = cf,
              total = tot,
              canDirect = canDir,
              escaping = IntSet.member (!escaping, id),
              clauses = List.map (fn (ar, ps, _) => (ar, ps)) clauses,
              results = if IntSet.member (!twinned, id) then IntMap.find (resultsMap, id) else NONE
            }
          end
        ) (!lamDefs)

      val (progCf, progTot) =
        if #analyzeContFree opts then analyzeExp init else (false, false)
      val _ = globals
    in
      (infoMap, !varToLam, progCf, progTot)
    end

  fun optimize (opts : options, prog0 : C.program) : opt_result =
    let
      val p1 = if #fixLetrec opts then ScmLetrec.fixProgram prog0 else prog0
      val p2 = if #assignConv opts then ScmAssignConv.convertProgram p1 else p1
      val (p3, startStamp) = freshenProgram p2
      val nextStamp = ref startStamp
      val p3 = if fusesValues opts then resolveValuesGlobals p3 else p3

      fun loop (roundsLeft : int, {globals, init} : C.program) : C.program =
        if roundsLeft <= 0 then {globals = globals, init = init}
        else
          let
            val (init', didChange) = simplifyOnce (opts, nextStamp, init)
            val pNext = {globals = globals, init = init'}
          in
            if didChange then loop (roundsLeft - 1, pNext) else pNext
          end

      val pOpt = loop (4, p3)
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
        fusesValues = fusesValues opts
      }
    end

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
