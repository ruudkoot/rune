(* Many-sorted Sigma-algebras, homomorphic term evaluation, finite countermodel
   checking and search, explainable congruence closure, and verifiable Birkhoff
   equational proof trees (docs/plans/lib/logic.md, M4). *)

(* Implements: UNIVERSAL_ALGEBRA *)
structure UniversalAlgebra :> UNIVERSAL_ALGEBRA =
struct
  (* ---- Internal Persistent AVL Map ---- *)

  datatype ('k, 'v) avl =
      Empty
    | Node of int * ('k, 'v) avl * 'k * 'v * ('k, 'v) avl

  fun avlHeight Empty = 0
    | avlHeight (Node (h, _, _, _, _)) = h

  fun avlMk (l, k, v, r) =
    let
      val hl = avlHeight l
      val hr = avlHeight r
    in
      Node (1 + (if hl >= hr then hl else hr), l, k, v, r)
    end

  fun avlBalance (l, k, v, r) =
    let
      val hl = avlHeight l
      val hr = avlHeight r
    in
      if hl > hr + 1 then
        (case l of
           Node (_, ll, lk, lv, lr) =>
             if avlHeight ll >= avlHeight lr then
               avlMk (ll, lk, lv, avlMk (lr, k, v, r))
             else
               (case lr of
                  Node (_, lrl, lrk, lrv, lrr) =>
                    avlMk (avlMk (ll, lk, lv, lrl), lrk, lrv, avlMk (lrr, k, v, r))
                | Empty => avlMk (l, k, v, r))
         | Empty => avlMk (l, k, v, r))
      else if hr > hl + 1 then
        (case r of
           Node (_, rl, rk, rv, rr) =>
             if avlHeight rr >= avlHeight rl then
               avlMk (avlMk (l, k, v, rl), rk, rv, rr)
             else
               (case rl of
                  Node (_, rll, rlk, rlv, rlr) =>
                    avlMk (avlMk (l, k, v, rll), rlk, rlv, avlMk (rlr, rk, rv, rr))
                | Empty => avlMk (l, k, v, r))
         | Empty => avlMk (l, k, v, r))
      else
        avlMk (l, k, v, r)
    end

  fun avlLookup (cmp : 'k * 'k -> order) (tree : ('k, 'v) avl, key : 'k) : 'v option =
    case tree of
      Empty => NONE
    | Node (_, l, k, v, r) =>
        (case cmp (key, k) of
           LESS => avlLookup cmp (l, key)
         | GREATER => avlLookup cmp (r, key)
         | EQUAL => SOME v)

  fun avlInsert (cmp : 'k * 'k -> order) (tree : ('k, 'v) avl, key : 'k, value : 'v) : ('k, 'v) avl =
    case tree of
      Empty => Node (1, Empty, key, value, Empty)
    | Node (h, l, k, v, r) =>
        (case cmp (key, k) of
           LESS => avlBalance (avlInsert cmp (l, key, value), k, v, r)
         | GREATER => avlBalance (l, k, v, avlInsert cmp (r, key, value))
         | EQUAL => Node (h, l, k, value, r))

  fun avlDeleteMin (tree : ('k, 'v) avl) : 'k * 'v * ('k, 'v) avl =
    case tree of
      Empty => raise Signature.LogicError "UniversalAlgebra: internal empty AVL deleteMin"
    | Node (_, Empty, k, v, r) => (k, v, r)
    | Node (_, l, k, v, r) =>
        let
          val (mk, mv, l') = avlDeleteMin l
        in
          (mk, mv, avlBalance (l', k, v, r))
        end

  fun avlDelete (cmp : 'k * 'k -> order) (tree : ('k, 'v) avl, key : 'k) : ('k, 'v) avl =
    case tree of
      Empty => Empty
    | Node (_, l, k, v, r) =>
        (case cmp (key, k) of
           LESS => avlBalance (avlDelete cmp (l, key), k, v, r)
         | GREATER => avlBalance (l, k, v, avlDelete cmp (r, key))
         | EQUAL =>
             (case (l, r) of
                (Empty, _) => r
              | (_, Empty) => l
              | _ =>
                  let
                    val (mk, mv, r') = avlDeleteMin r
                  in
                    avlBalance (l, mk, mv, r')
                  end))

  (* ---- Public Types & Constants ---- *)

  type env = (Term.var * int) list

  type op_impl = {
    info : Signature.symbol_info,
    argSizes : int list,
    resSize : int,
    table : int vector option,
    fnImpl : int list -> int
  }

  type finite_algebra = {
    name : string,
    sign : Signature.t,
    carriers : (Signature.sort_id, string vector) avl,
    ops : (Signature.symbol_id, op_impl) avl
  }

  type counterexample = {
    algebra : finite_algebra,
    assignment : env,
    lhsValue : int,
    rhsValue : int
  }

  datatype cc_proof =
      CcRefl of Term.t
    | CcInput of int * Term.t * Term.t
    | CcSym of cc_proof
    | CcTrans of cc_proof * cc_proof
    | CcCong of Signature.symbol_id * cc_proof list

  datatype birkhoff_proof =
      BRefl of Term.t
    | BSym of birkhoff_proof
    | BTrans of birkhoff_proof * birkhoff_proof
    | BCong of Signature.symbol_id * birkhoff_proof list
    | BSubst of Term.subst * birkhoff_proof
    | BAxiom of string * Term.equation

  val maxFiniteAssignments : int = 500000

  (* Maximum operation-table size precomputed eagerly on algebra construction. *)
  val maxPrecomputeTable : int = 4096

  (* ---- General Helpers ---- *)

  fun mergeSortedVars (xs : Term.var list, ys : Term.var list) : Term.var list =
    case (xs, ys) of
      ([], _) => ys
    | (_, []) => xs
    | (x :: xt, y :: yt) =>
        (case Term.compareVar (x, y) of
           LESS => x :: mergeSortedVars (xt, ys)
         | GREATER => y :: mergeSortedVars (xs, yt)
         | EQUAL => x :: mergeSortedVars (xt, yt))

  fun productIntInf (ns : int list) : IntInf.int =
    List.foldl
      (fn (n, acc) => IntInf.* (acc, IntInf.fromInt n))
      (IntInf.fromInt 1)
      ns

  fun flatIndex (vals : int list, sizes : int list) : int =
    let
      fun loop ([], [], acc) = acc
        | loop (v :: vs, s :: ss, acc) = loop (vs, ss, acc * s + v)
        | loop _ = raise Signature.LogicError "UniversalAlgebra: internal flatIndex arity mismatch"
    in
      loop (vals, sizes, 0)
    end

  fun compareIntList ([], []) = EQUAL
    | compareIntList ([], _ :: _) = LESS
    | compareIntList (_ :: _, []) = GREATER
    | compareIntList (x :: xs, y :: ys) =
        (case Int.compare (x, y) of
           EQUAL => compareIntList (xs, ys)
         | ord => ord)

  fun compareSigKey ((s1, xs1) : Signature.symbol_id * int list,
                     (s2, xs2) : Signature.symbol_id * int list) : order =
    case Signature.compareSymbol (s1, s2) of
      EQUAL => compareIntList (xs1, xs2)
    | ord => ord

  (* ---- Finite Many-Sorted Sigma-Algebras ---- *)

  fun lookupCarrier (carriers : (Signature.sort_id, string vector) avl,
                     sort : Signature.sort_id,
                     who : string) : string vector =
    case avlLookup Signature.compareSort (carriers, sort) of
      SOME vec => vec
    | NONE => raise Signature.LogicError (who ^ ": unknown sort")

  fun evalCheckedOp (symName : string, resSize : int, f : int list -> int, args : int list) : int =
    let
      val v =
        (f args)
        handle Signature.LogicError msg => raise Signature.LogicError msg
             | _ =>
                 raise Signature.LogicError
                   ("UniversalAlgebra: operation \"" ^ symName ^ "\" failed on valid input tuple")
    in
      if v < 0 orelse v >= resSize then
        raise Signature.LogicError
          ("UniversalAlgebra: operation \"" ^ symName ^ "\" returned out-of-range element "
           ^ Int.toString v ^ " (carrier size " ^ Int.toString resSize ^ ")")
      else
        v
    end

  fun tabulateOp (symName : string,
                  argSizes : int list,
                  resSize : int,
                  f : int list -> int,
                  total : int) : int vector =
    let
      val k = List.length argSizes
      val sizesVec = Vector.fromList argSizes
      val buf : int array = Array.array (total, 0)
      val tuple : int array = Array.array (k, 0)

      fun fill (pos : int, flat : int) : int =
        if pos = k then
          let
            val argList = List.tabulate (k, fn i => Array.sub (tuple, i))
            val v = evalCheckedOp (symName, resSize, f, argList)
          in
            Array.update (buf, flat, v);
            flat + 1
          end
        else
          let
            val lim = Vector.sub (sizesVec, pos)
            fun loop (v : int, curFlat : int) : int =
              if v >= lim then curFlat
              else
                (Array.update (tuple, pos, v);
                 loop (v + 1, fill (pos + 1, curFlat)))
          in
            loop (0, flat)
          end

      val _ = fill (0, 0)
    in
      Array.vector buf
    end

  fun makeFiniteAlgebra {
        name : string,
        sign : Signature.t,
        carriers : (Signature.sort_id * string vector) list,
        operations : (Signature.symbol_id * (int list -> int)) list
      } : finite_algebra =
    let
      val carrierMap =
        List.foldl
          (fn ((sid, elems), acc) =>
             let
               val sName = Signature.sortName (sign, sid)
             in
               if Vector.length elems = 0 then
                 raise Signature.LogicError
                   ("UniversalAlgebra.makeFiniteAlgebra: carrier for sort \"" ^ sName ^ "\" is empty")
               else
                 case avlLookup Signature.compareSort (acc, sid) of
                   SOME _ =>
                     raise Signature.LogicError
                       ("UniversalAlgebra.makeFiniteAlgebra: duplicate carrier for sort \"" ^ sName ^ "\"")
                 | NONE => avlInsert Signature.compareSort (acc, sid, elems)
             end)
          Empty
          carriers

      val () =
        List.app
          (fn sid =>
             case avlLookup Signature.compareSort (carrierMap, sid) of
               SOME _ => ()
             | NONE =>
                 raise Signature.LogicError
                   ("UniversalAlgebra.makeFiniteAlgebra: missing carrier for sort \""
                    ^ Signature.sortName (sign, sid) ^ "\""))
          (Signature.sorts sign)

      val rawOpMap =
        List.foldl
          (fn ((symId, f), acc) =>
             let
               val info = Signature.symbolInfo (sign, symId)
             in
               case avlLookup Signature.compareSymbol (acc, symId) of
                 SOME _ =>
                   raise Signature.LogicError
                     ("UniversalAlgebra.makeFiniteAlgebra: duplicate operation for symbol \""
                      ^ #name info ^ "\"")
               | NONE => avlInsert Signature.compareSymbol (acc, symId, f)
             end)
          Empty
          operations

      val opMap =
        List.foldl
          (fn (symId, acc) =>
             let
               val info = Signature.symbolInfo (sign, symId)
               val symName = #name info
               val f =
                 case avlLookup Signature.compareSymbol (rawOpMap, symId) of
                   SOME fnImpl => fnImpl
                 | NONE =>
                     raise Signature.LogicError
                       ("UniversalAlgebra.makeFiniteAlgebra: missing operation for symbol \""
                        ^ symName ^ "\"")
               val argSizes =
                 List.map
                   (fn sid =>
                      Vector.length (lookupCarrier (carrierMap, sid, "UniversalAlgebra.makeFiniteAlgebra")))
                   (#argSorts info)
               val resSize =
                 Vector.length (lookupCarrier (carrierMap, #resultSort info, "UniversalAlgebra.makeFiniteAlgebra"))
               val totalBig = productIntInf argSizes
               val tableOpt =
                 if IntInf.<= (totalBig, IntInf.fromInt maxPrecomputeTable) then
                   SOME (tabulateOp (symName, argSizes, resSize, f, IntInf.toInt totalBig))
                 else
                   let
                     val probeArgs = List.map (fn _ => 0) argSizes
                     val _ = evalCheckedOp (symName, resSize, f, probeArgs)
                   in
                     NONE
                   end
               val impl : op_impl = {
                 info = info,
                 argSizes = argSizes,
                 resSize = resSize,
                 table = tableOpt,
                 fnImpl = f
               }
             in
               avlInsert Signature.compareSymbol (acc, symId, impl)
             end)
          Empty
          (Signature.symbols sign)
    in
      {name = name, sign = sign, carriers = carrierMap, ops = opMap}
    end

  fun algebraName (alg : finite_algebra) : string =
    #name alg

  fun carrierSize (alg : finite_algebra, sort : Signature.sort_id) : int =
    Vector.length (lookupCarrier (#carriers alg, sort, "UniversalAlgebra.carrierSize"))

  fun elementName (alg : finite_algebra, sort : Signature.sort_id, elem : int) : string =
    let
      val vec = lookupCarrier (#carriers alg, sort, "UniversalAlgebra.elementName")
    in
      if elem < 0 orelse elem >= Vector.length vec then
        raise Signature.LogicError
          ("UniversalAlgebra.elementName: element index " ^ Int.toString elem ^ " out of range")
      else
        Vector.sub (vec, elem)
    end

  fun applyOpImpl (impl : op_impl, argVals : int list) : int =
    case #table impl of
      SOME vec => Vector.sub (vec, flatIndex (argVals, #argSizes impl))
    | NONE => evalCheckedOp (#name (#info impl), #resSize impl, #fnImpl impl, argVals)

  fun evalTerm (alg : finite_algebra, valuation : env, tm : Term.t) : int =
    let
      val _ = Term.sortOf (#sign alg, tm)
      val envMap =
        List.foldl
          (fn ((v, elem), acc) =>
             let
               val cSize = carrierSize (alg, #sort v)
             in
               if elem < 0 orelse elem >= cSize then
                 raise Signature.LogicError
                   ("UniversalAlgebra.evalTerm: valuation element " ^ Int.toString elem
                    ^ " out of range for variable \"" ^ #name v ^ "\"")
               else
                 case avlLookup Term.compareVar (acc, v) of
                   SOME prev =>
                     if prev = elem then acc
                     else
                       raise Signature.LogicError
                         ("UniversalAlgebra.evalTerm: conflicting bindings for variable \""
                          ^ #name v ^ "\"")
                 | NONE => avlInsert Term.compareVar (acc, v, elem)
             end)
          Empty
          valuation

      fun evalNode (Term.Var v) =
            (case avlLookup Term.compareVar (envMap, v) of
               SOME k => k
             | NONE =>
                 raise Signature.LogicError
                   ("UniversalAlgebra.evalTerm: unbound variable \"" ^ #name v ^ "\""))
        | evalNode (Term.App (sym, args)) =
            let
              val impl =
                case avlLookup Signature.compareSymbol (#ops alg, sym) of
                  SOME opi => opi
                | NONE => raise Signature.LogicError "UniversalAlgebra.evalTerm: unknown symbol"
              val argVals = List.map evalNode args
            in
              applyOpImpl (impl, argVals)
            end
    in
      evalNode tm
    end

  (* Fast compiled evaluator for universal finite equation checking. *)
  datatype fast_term =
      FVar of int
    | FApp of op_impl * fast_term list

  fun compileFastTerm (alg : finite_algebra, varIdxMap : (Term.var, int) avl, tm : Term.t) : fast_term =
    case tm of
      Term.Var v =>
        (case avlLookup Term.compareVar (varIdxMap, v) of
           SOME i => FVar i
         | NONE => raise Signature.LogicError "UniversalAlgebra: internal missing variable slot")
    | Term.App (sym, args) =>
        let
          val impl =
            case avlLookup Signature.compareSymbol (#ops alg, sym) of
              SOME opi => opi
            | NONE => raise Signature.LogicError "UniversalAlgebra: internal missing op_impl"
        in
          FApp (impl, List.map (fn a => compileFastTerm (alg, varIdxMap, a)) args)
        end

  fun evalFast (vals : int array, ft : fast_term) : int =
    case ft of
      FVar i => Array.sub (vals, i)
    | FApp (impl, args) =>
        let
          val argVals = List.map (fn a => evalFast (vals, a)) args
        in
          applyOpImpl (impl, argVals)
        end

  fun checkEquationFinite (alg : finite_algebra, (lhs, rhs) : Term.equation) : counterexample option =
    let
      val sL = Term.sortOf (#sign alg, lhs)
      val sR = Term.sortOf (#sign alg, rhs)
      val () =
        if sL = sR then ()
        else raise Signature.LogicError "UniversalAlgebra.checkEquationFinite: equation sorts differ"
      val allVars = mergeSortedVars (Term.vars lhs, Term.vars rhs)
      val sizes = List.map (fn v => carrierSize (alg, #sort v)) allVars
      val totalBig = productIntInf sizes
      val () =
        if IntInf.> (totalBig, IntInf.fromInt maxFiniteAssignments) then
          raise Signature.LogicError
            ("UniversalAlgebra.checkEquationFinite: assignment space exceeds maxFiniteAssignments ("
             ^ Int.toString maxFiniteAssignments ^ ")")
        else ()

      val k = List.length allVars
      val varVec = Vector.fromList allVars
      val sizeVec = Vector.fromList sizes
      val (_, varIdxMap) =
        List.foldl
          (fn (v, (idx, m)) => (idx + 1, avlInsert Term.compareVar (m, v, idx)))
          (0, Empty)
          allVars
      val fL = compileFastTerm (alg, varIdxMap, lhs)
      val fR = compileFastTerm (alg, varIdxMap, rhs)
      val vals : int array = Array.array (k, 0)

      fun mkCounterexample (lv : int, rv : int) : counterexample =
        {
          algebra = alg,
          assignment = List.tabulate (k, fn i => (Vector.sub (varVec, i), Array.sub (vals, i))),
          lhsValue = lv,
          rhsValue = rv
        }

      fun nextTuple (pos : int) : bool =
        if pos < 0 then false
        else
          let
            val cur = Array.sub (vals, pos) + 1
            val lim = Vector.sub (sizeVec, pos)
          in
            if cur < lim then
              (Array.update (vals, pos, cur); true)
            else
              (Array.update (vals, pos, 0); nextTuple (pos - 1))
          end

      fun searchLoop () : counterexample option =
        let
          val lv = evalFast (vals, fL)
          val rv = evalFast (vals, fR)
        in
          if lv <> rv then SOME (mkCounterexample (lv, rv))
          else if k = 0 then NONE
          else if nextTuple (k - 1) then searchLoop ()
          else NONE
        end
    in
      searchLoop ()
    end

  (* ---- Bounded Finite Countermodel Finder (CSP + Unit Propagation + Symmetry Breaking) ---- *)

  val maxSolverCells : int = 4096
  val maxGroundPerAxiom : int = 10000
  val maxTotalGroundEqs : int = 25000

  fun collectTermSymbols (tm : Term.t, acc : (Signature.symbol_id, unit) avl) : (Signature.symbol_id, unit) avl =
    case tm of
      Term.Var _ => acc
    | Term.App (sym, args) =>
        let
          val acc1 = avlInsert Signature.compareSymbol (acc, sym, ())
        in
          List.foldl (fn (a, m) => collectTermSymbols (a, m)) acc1 args
        end

  fun eqPairSymmetric (a : Term.t, b : Term.t, x : Term.t, y : Term.t) : bool =
    (Term.equal (a, x) andalso Term.equal (b, y))
    orelse (Term.equal (a, y) andalso Term.equal (b, x))

  fun isCommutativityAx (sym : Signature.symbol_id, (lhs, rhs) : Term.equation) : bool =
    case (lhs, rhs) of
      (Term.App (f1, [Term.Var x1, Term.Var y1]), Term.App (f2, [Term.Var y2, Term.Var x2])) =>
        f1 = sym andalso f2 = sym
        andalso Term.compareVar (x1, x2) = EQUAL
        andalso Term.compareVar (y1, y2) = EQUAL
        andalso Term.compareVar (x1, y1) <> EQUAL
    | _ => false

  fun isAssociativityAx (sym : Signature.symbol_id, eq : Term.equation) : bool =
    let
      fun matchDir (Term.App (f1, [Term.App (f2, [Term.Var x1, Term.Var y1]), Term.Var z1]),
                    Term.App (f3, [Term.Var x2, Term.App (f4, [Term.Var y2, Term.Var z2])])) =
            f1 = sym andalso f2 = sym andalso f3 = sym andalso f4 = sym
            andalso Term.compareVar (x1, x2) = EQUAL
            andalso Term.compareVar (y1, y2) = EQUAL
            andalso Term.compareVar (z1, z2) = EQUAL
            andalso Term.compareVar (x1, y1) <> EQUAL
            andalso Term.compareVar (y1, z1) <> EQUAL
            andalso Term.compareVar (x1, z1) <> EQUAL
        | matchDir _ = false
      val (l, r) = eq
    in
      matchDir (l, r) orelse matchDir (r, l)
    end

  fun matchLeftIdentity (eq : Term.equation) : (Signature.symbol_id * Signature.symbol_id) option =
    let
      fun check (Term.App (f, [Term.App (e, []), Term.Var x]), Term.Var y) =
            if Term.compareVar (x, y) = EQUAL then SOME (f, e) else NONE
        | check _ = NONE
      val (l, r) = eq
    in
      case check (l, r) of
        SOME res => SOME res
      | NONE => check (r, l)
    end

  fun matchRightIdentity (eq : Term.equation) : (Signature.symbol_id * Signature.symbol_id) option =
    let
      fun check (Term.App (f, [Term.Var x, Term.App (e, [])]), Term.Var y) =
            if Term.compareVar (x, y) = EQUAL then SOME (f, e) else NONE
        | check _ = NONE
      val (l, r) = eq
    in
      case check (l, r) of
        SOME res => SOME res
      | NONE => check (r, l)
    end

  fun matchAbsorbingConst (eq : Term.equation) : Signature.symbol_id option =
    let
      fun check (Term.App (_, [Term.App (e, []), Term.Var _]), Term.App (e2, [])) =
            if e = e2 then SOME e else NONE
        | check (Term.App (_, [Term.Var _, Term.App (e, [])]), Term.App (e2, [])) =
            if e = e2 then SOME e else NONE
        | check _ = NONE
      val (l, r) = eq
    in
      case check (l, r) of
        SOME res => SOME res
      | NONE => check (r, l)
    end

  fun matchLeftInverse (eq : Term.equation) : (Signature.symbol_id * Signature.symbol_id * Signature.symbol_id) option =
    let
      fun check (Term.App (f, [Term.App (g, [Term.Var x1]), Term.Var x2]), Term.App (e, [])) =
            if Term.compareVar (x1, x2) = EQUAL then SOME (f, g, e) else NONE
        | check _ = NONE
      val (l, r) = eq
    in
      case check (l, r) of
        SOME res => SOME res
      | NONE => check (r, l)
    end

  fun matchRightInverse (eq : Term.equation) : (Signature.symbol_id * Signature.symbol_id * Signature.symbol_id) option =
    let
      fun check (Term.App (f, [Term.Var x1, Term.App (g, [Term.Var x2])]), Term.App (e, [])) =
            if Term.compareVar (x1, x2) = EQUAL then SOME (f, g, e) else NONE
        | check _ = NONE
      val (l, r) = eq
    in
      case check (l, r) of
        SOME res => SOME res
      | NONE => check (r, l)
    end

  fun matchLeftCancel (eq : Term.equation) : Signature.symbol_id option =
    let
      fun check (Term.App (_, [Term.Var x1, Term.App (f, [Term.Var x2, Term.Var y1])]), Term.Var y2) =
            if Term.compareVar (x1, x2) = EQUAL
               andalso Term.compareVar (y1, y2) = EQUAL
               andalso Term.compareVar (x1, y1) <> EQUAL
            then SOME f
            else NONE
        | check _ = NONE
      val (l, r) = eq
    in
      case check (l, r) of
        SOME res => SOME res
      | NONE => check (r, l)
    end

  fun matchRightCancel (eq : Term.equation) : Signature.symbol_id option =
    let
      fun check (Term.App (_, [Term.App (f, [Term.Var x1, Term.Var y1]), Term.Var y2]), Term.Var x2) =
            if Term.compareVar (x1, x2) = EQUAL
               andalso Term.compareVar (y1, y2) = EQUAL
               andalso Term.compareVar (x1, y1) <> EQUAL
            then SOME f
            else NONE
        | check _ = NONE
      val (l, r) = eq
    in
      case check (l, r) of
        SOME res => SOME res
      | NONE => check (r, l)
    end

  fun matchUnaryBijection (eq : Term.equation) : (Signature.symbol_id * Signature.symbol_id) option =
    let
      fun check (Term.App (g, [Term.App (h, [Term.Var x1])]), Term.Var x2) =
            if Term.compareVar (x1, x2) = EQUAL then SOME (g, h) else NONE
        | check _ = NONE
      val (l, r) = eq
    in
      case check (l, r) of
        SOME res => SOME res
      | NONE => check (r, l)
    end

  fun forcesSingletonSort (eq : Term.equation) : Signature.sort_id option =
    let
      val (l, r) = eq
    in
      case (l, r) of
        (Term.Var v1, Term.Var v2) =>
          if Term.compareVar (v1, v2) <> EQUAL then SOME (#sort v1) else NONE
      | (Term.Var v, t) =>
          if not (Term.occurs (v, t)) then SOME (#sort v) else NONE
      | (t, Term.Var v) =>
          if not (Term.occurs (v, t)) then SOME (#sort v) else NONE
      | _ => NONE
    end

  fun addEqIfMissing (eq : Term.equation, eqs : Term.equation list) : Term.equation list =
    let
      val (l, r) = eq
    in
      if List.exists (fn (a, b) => eqPairSymmetric (a, b, l, r)) eqs then eqs
      else eq :: eqs
    end

  (* Compiled ground term representation for CSP propagation. *)
  datatype gterm =
      GVal of int
    | GCell of int
    | GApp of int * gterm list

  fun equalGTermList ([], []) = true
    | equalGTermList (x :: xs, y :: ys) = equalGTerm (x, y) andalso equalGTermList (xs, ys)
    | equalGTermList _ = false

  and equalGTerm (GVal a, GVal b) = a = b
    | equalGTerm (GCell a, GCell b) = a = b
    | equalGTerm (GApp (f1, xs1), GApp (f2, xs2)) = f1 = f2 andalso equalGTermList (xs1, xs2)
    | equalGTerm _ = false

  datatype peval =
      PKnown of int
    | PCell of int
    | POneUnk of int * int list * int * int list
    | PUnknown

  datatype trail_entry =
      UndoAssign of int
    | UndoPrune of int * int
    | UndoUsed of int * int
    | UndoEqSat of int

  type active_op_desc = {
    sym : Signature.symbol_id,
    argSortIdxs : int list,
    argSizes : int list,
    resSortIdx : int,
    comm : bool,
    cellBase : int,
    cellCount : int
  }

  fun lookupOpCell (opDesc : active_op_desc, args : int list) : int =
    if #comm opDesc then
      (case args of
         [a, b] =>
           let
             val (lo, hi) = if a <= b then (a, b) else (b, a)
             val n =
               case #argSizes opDesc of
                 s :: _ => s
               | [] => 0
             (* Offset in upper triangle: lo*n - lo*(lo-1)/2 + (hi - lo) *)
             val rowStart = lo * n - (lo * (lo - 1)) div 2
           in
             #cellBase opDesc + rowStart + (hi - lo)
           end
       | _ => raise Signature.LogicError "UniversalAlgebra: internal commutative arity mismatch")
    else
      #cellBase opDesc + flatIndex (args, #argSizes opDesc)

  fun solveForSizes {
        sign : Signature.t,
        allSorts : Signature.sort_id vector,
        sortIdxMap : (Signature.sort_id, int) avl,
        sortSizes : int vector,
        activeSyms : Signature.symbol_id list,
        commSet : (Signature.symbol_id, unit) avl,
        prioConstSet : (Signature.symbol_id, unit) avl,
        rowAllDiffSet : (Signature.symbol_id, unit) avl,
        colAllDiffSet : (Signature.symbol_id, unit) avl,
        unaryAllDiffSet : (Signature.symbol_id, unit) avl,
        origAxioms : Term.equation list,
        effAxioms : Term.equation list,
        goal : Term.equation,
        goalVars : Term.var list,
        maxStates : int,
        statesRef : int ref,
        algName : string
      } : counterexample option =
    let
      val numSorts = Vector.length allSorts
      val maxDom =
        Vector.foldl (fn (sz, m) => if sz > m then sz else m) 1 sortSizes

      fun sortIdxOf (sid : Signature.sort_id) : int =
        case avlLookup Signature.compareSort (sortIdxMap, sid) of
          SOME i => i
        | NONE => raise Signature.LogicError "UniversalAlgebra: internal unknown sort index"

      (* Check total cell count safely with IntInf before allocating. *)
      fun countOpCells (sym : Signature.symbol_id) : IntInf.int =
        let
          val info = Signature.symbolInfo (sign, sym)
          val argSizes = List.map (fn s => Vector.sub (sortSizes, sortIdxOf s)) (#argSorts info)
          val isComm = Option.isSome (avlLookup Signature.compareSymbol (commSet, sym))
        in
          if isComm then
            (case argSizes of
               [n, _] =>
                 let
                   val bn = IntInf.fromInt n
                 in
                   IntInf.div (IntInf.* (bn, IntInf.+ (bn, IntInf.fromInt 1)), IntInf.fromInt 2)
                 end
             | _ => productIntInf argSizes)
          else
            productIntInf argSizes
        end

      val totalCellsBig =
        List.foldl
          (fn (sym, acc) => IntInf.+ (acc, countOpCells sym))
          (IntInf.fromInt (List.length goalVars))
          activeSyms
    in
      if IntInf.> (totalCellsBig, IntInf.fromInt maxSolverCells) then
        NONE
      else
        let
          val numCells = IntInf.toInt totalCellsBig

          (* Build active_op_desc table and per-cell metadata. *)
          val cellSortArr : int array = Array.array (numCells, 0)
          val cellDomArr : int array = Array.array (numCells, 1)
          val cellArityArr : int array = Array.array (numCells, 0)
          val cellPrioArr : int array = Array.array (numCells, 4)
          val cellArgsArr : (int * int) list array = Array.array (numCells, ([] : (int * int) list))

          fun buildOps ([], _ : int, nextCell : int, revDescs : active_op_desc list,
                        symToOp : (Signature.symbol_id, int) avl) =
                (Vector.fromList (List.rev revDescs), symToOp, nextCell)
            | buildOps (sym :: rest, opIdx, nextCell, revDescs, symToOp) =
                let
                  val info = Signature.symbolInfo (sign, sym)
                  val argSIdxs = List.map sortIdxOf (#argSorts info)
                  val argSzs = List.map (fn i => Vector.sub (sortSizes, i)) argSIdxs
                  val resSIdx = sortIdxOf (#resultSort info)
                  val resDom = Vector.sub (sortSizes, resSIdx)
                  val arity = List.length argSIdxs
                  val isComm =
                    arity = 2
                    andalso Option.isSome (avlLookup Signature.compareSymbol (commSet, sym))
                    andalso (case argSIdxs of [s1, s2] => s1 = s2 | _ => false)
                  val cCount = IntInf.toInt (countOpCells sym)
                  val prio =
                    if arity = 0 then
                      if Option.isSome (avlLookup Signature.compareSymbol (prioConstSet, sym)) then 0
                      else 1
                    else if arity = 1 then 3
                    else 4
                  val desc : active_op_desc = {
                    sym = sym,
                    argSortIdxs = argSIdxs,
                    argSizes = argSzs,
                    resSortIdx = resSIdx,
                    comm = isComm,
                    cellBase = nextCell,
                    cellCount = cCount
                  }

                  fun initCell (cid : int, argPairs : (int * int) list) : unit =
                    (Array.update (cellSortArr, cid, resSIdx);
                     Array.update (cellDomArr, cid, resDom);
                     Array.update (cellArityArr, cid, arity);
                     Array.update (cellPrioArr, cid, prio);
                     Array.update (cellArgsArr, cid, argPairs))

                  val () =
                    if isComm then
                      let
                        val s0 = case argSIdxs of s :: _ => s | [] => 0
                        val n = case argSzs of sz :: _ => sz | [] => 0
                        fun loopA (a : int, cid : int) : unit =
                          if a >= n then ()
                          else
                            let
                              fun loopB (b : int, c : int) : int =
                                if b >= n then c
                                else
                                  (initCell (c, [(s0, a), (s0, b)]);
                                   loopB (b + 1, c + 1))
                            in
                              loopA (a + 1, loopB (a, cid))
                            end
                      in
                        loopA (0, nextCell)
                      end
                    else
                      let
                        val sVec = Vector.fromList argSIdxs
                        val szVec = Vector.fromList argSzs
                        val curArgs : int array = Array.array (arity, 0)
                        fun fill (pos : int, cid : int) : int =
                          if pos = arity then
                            let
                              val pairs =
                                List.tabulate (arity, fn i => (Vector.sub (sVec, i), Array.sub (curArgs, i)))
                            in
                              initCell (cid, pairs);
                              cid + 1
                            end
                          else
                            let
                              val lim = Vector.sub (szVec, pos)
                              fun loopV (v : int, c : int) : int =
                                if v >= lim then c
                                else
                                  (Array.update (curArgs, pos, v);
                                   loopV (v + 1, fill (pos + 1, c)))
                            in
                              loopV (0, cid)
                            end
                        val _ = fill (0, nextCell)
                      in
                        ()
                      end
                in
                  buildOps (rest, opIdx + 1, nextCell + cCount,
                            desc :: revDescs,
                            avlInsert Signature.compareSymbol (symToOp, sym, opIdx))
                end

          val (opVec, symToOpIdx, skBase) = buildOps (activeSyms, 0, 0, [], Empty)

          (* Initialize Skolem cells for goal variables. *)
          val (_, goalVarToCell) =
            List.foldl
              (fn (v, (cid, m)) =>
                 let
                   val sIdx = sortIdxOf (#sort v)
                   val dom = Vector.sub (sortSizes, sIdx)
                 in
                   Array.update (cellSortArr, cid, sIdx);
                   Array.update (cellDomArr, cid, dom);
                   Array.update (cellArityArr, cid, 0);
                   Array.update (cellPrioArr, cid, 2);
                   Array.update (cellArgsArr, cid, []);
                   (cid + 1, avlInsert Term.compareVar (m, v, cid))
                 end)
              (skBase, Empty)
              goalVars

          val cellSort = Array.vector cellSortArr
          val cellDom = Array.vector cellDomArr
          val cellArity = Array.vector cellArityArr
          val cellPrio = Array.vector cellPrioArr
          val cellArgs = Array.vector cellArgsArr

          (* Build AllDiff groups and cell -> AllDiff groups incidence table. *)
          val allDiffGroupsRef : (int * int vector) list ref = ref ([] : (int * int vector) list)

          val () =
            Vector.app
              (fn desc =>
                 let
                   val sym = #sym desc
                   val resDom = Vector.sub (sortSizes, #resSortIdx desc)
                 in
                   if List.length (#argSizes desc) = 2 then
                     (case #argSizes desc of
                        [n0, n1] =>
                          (if Option.isSome (avlLookup Signature.compareSymbol (rowAllDiffSet, sym))
                              andalso n1 = resDom
                           then
                             let
                               fun addRow a =
                                 if a >= n0 then ()
                                 else
                                   let
                                     val grp = Vector.tabulate (n1, fn b => lookupOpCell (desc, [a, b]))
                                   in
                                     allDiffGroupsRef := (resDom, grp) :: (!allDiffGroupsRef);
                                     addRow (a + 1)
                                   end
                             in
                               addRow 0
                             end
                           else ();
                           if Option.isSome (avlLookup Signature.compareSymbol (colAllDiffSet, sym))
                              andalso n0 = resDom
                           then
                             let
                               fun addCol b =
                                 if b >= n1 then ()
                                 else
                                   let
                                     val grp = Vector.tabulate (n0, fn a => lookupOpCell (desc, [a, b]))
                                   in
                                     allDiffGroupsRef := (resDom, grp) :: (!allDiffGroupsRef);
                                     addCol (b + 1)
                                   end
                             in
                               addCol 0
                             end
                           else ())
                      | _ => ())
                   else if List.length (#argSizes desc) = 1 then
                     (case #argSizes desc of
                        [n0] =>
                          if Option.isSome (avlLookup Signature.compareSymbol (unaryAllDiffSet, sym))
                             andalso n0 = resDom
                          then
                            let
                              val grp = Vector.tabulate (n0, fn a => lookupOpCell (desc, [a]))
                            in
                              allDiffGroupsRef := (resDom, grp) :: (!allDiffGroupsRef)
                            end
                          else ()
                      | _ => ())
                   else ()
                 end)
              opVec

          val allDiffGroups = Vector.fromList (List.rev (!allDiffGroupsRef))
          val cellGroupsArr : int list array = Array.array (numCells, ([] : int list))
          val () =
            Vector.appi
              (fn (gIdx, (_, grp)) =>
                 Vector.app
                   (fn cid =>
                      Array.update (cellGroupsArr, cid, gIdx :: Array.sub (cellGroupsArr, cid)))
                   grp)
              allDiffGroups
          val cellGroups = Array.vector cellGroupsArr

          (* Compile terms into ground terms. *)
          fun compileGroundTerm (varLookup : Term.var -> gterm) (tm : Term.t) : gterm =
            case tm of
              Term.Var v => varLookup v
            | Term.App (sym, args) =>
                let
                  val opIdx =
                    case avlLookup Signature.compareSymbol (symToOpIdx, sym) of
                      SOME i => i
                    | NONE => raise Signature.LogicError "UniversalAlgebra: internal inactive symbol"
                  val desc = Vector.sub (opVec, opIdx)
                in
                  if List.null args then
                    GCell (#cellBase desc)
                  else
                    GApp (opIdx, List.map (compileGroundTerm varLookup) args)
                end

          val (gGoalL, gGoalR) =
            let
              fun skLookup v =
                case avlLookup Term.compareVar (goalVarToCell, v) of
                  SOME cid => GCell cid
                | NONE => raise Signature.LogicError "UniversalAlgebra: internal missing Skolem cell"
              val (gl, gr) = goal
            in
              (compileGroundTerm skLookup gl, compileGroundTerm skLookup gr)
            end

          (* Instantiate effective axioms into ground equations up to caps. *)
          val groundEqsRef : (gterm * gterm) list ref = ref ([] : (gterm * gterm) list)
          val groundEqCountRef : int ref = ref 0
          val lazyAxiomsRef : Term.equation list ref = ref ([] : Term.equation list)

          fun addAxiomInstances (ax as (aL, aR) : Term.equation) : unit =
            let
              val vs = mergeSortedVars (Term.vars aL, Term.vars aR)
              val vSizes = List.map (fn v => Vector.sub (sortSizes, sortIdxOf (#sort v))) vs
              val totalInst = productIntInf vSizes
            in
              if IntInf.> (totalInst, IntInf.fromInt maxGroundPerAxiom)
                 orelse IntInf.> (IntInf.+ (IntInf.fromInt (!groundEqCountRef), totalInst),
                                  IntInf.fromInt maxTotalGroundEqs)
              then
                lazyAxiomsRef := ax :: (!lazyAxiomsRef)
              else
                let
                  val k = List.length vs
                  val vVec = Vector.fromList vs
                  val szVec = Vector.fromList vSizes
                  val vals : int array = Array.array (k, 0)
                  val (_, vIdxMap) =
                    List.foldl
                      (fn (v, (i, m)) => (i + 1, avlInsert Term.compareVar (m, v, i)))
                      (0, Empty)
                      vs
                  fun vLookup v =
                    case avlLookup Term.compareVar (vIdxMap, v) of
                      SOME i => GVal (Array.sub (vals, i))
                    | NONE => raise Signature.LogicError "UniversalAlgebra: internal axiom var lookup"

                  fun enumPos (pos : int) : unit =
                    if pos = k then
                      let
                        val gl = compileGroundTerm vLookup aL
                        val gr = compileGroundTerm vLookup aR
                      in
                        if equalGTerm (gl, gr) then ()
                        else
                          (groundEqsRef := (gl, gr) :: (!groundEqsRef);
                           groundEqCountRef := !groundEqCountRef + 1)
                      end
                    else
                      let
                        val lim = Vector.sub (szVec, pos)
                        fun loopV v =
                          if v >= lim then ()
                          else (Array.update (vals, pos, v); enumPos (pos + 1); loopV (v + 1))
                      in
                        loopV 0
                      end
                  val _ = vVec
                in
                  enumPos 0
                end
            end

          val () = List.app addAxiomInstances effAxioms
          val groundEqs = Vector.fromList (List.rev (!groundEqsRef))
          val numGroundEqs = Vector.length groundEqs
          val lazyAxioms = List.rev (!lazyAxiomsRef)

          (* Mutable CSP state with undo trail. *)
          val valOf : int array = Array.array (numCells, ~1)
          val allowed : bool array = Array.array (numCells * maxDom, false)
          val domCount : int array = Array.array (numCells, 0)
          val () =
            let
              fun initC c =
                if c >= numCells then ()
                else
                  let
                    val d = Vector.sub (cellDom, c)
                    fun initV v =
                      if v >= d then ()
                      else (Array.update (allowed, c * maxDom + v, true); initV (v + 1))
                  in
                    Array.update (domCount, c, d);
                    initV 0;
                    initC (c + 1)
                  end
            in
              initC 0
            end

          val used : bool array = Array.array (numSorts * maxDom, false)
          val eqSat : bool array = Array.array (numGroundEqs, false)
          val trail : trail_entry list ref = ref ([] : trail_entry list)
          val trailLen : int ref = ref 0
          val changed : bool ref = ref false

          fun pushTrail (e : trail_entry) : unit =
            (trail := e :: (!trail);
             trailLen := !trailLen + 1)

          fun undoTo (target : int) : unit =
            let
              fun pop () =
                if !trailLen <= target then ()
                else
                  case !trail of
                    [] => ()
                  | e :: rest =>
                      (trail := rest;
                       trailLen := !trailLen - 1;
                       (case e of
                          UndoAssign c => Array.update (valOf, c, ~1)
                        | UndoPrune (c, v) =>
                            (Array.update (allowed, c * maxDom + v, true);
                             Array.update (domCount, c, Array.sub (domCount, c) + 1))
                        | UndoUsed (s, v) => Array.update (used, s * maxDom + v, false)
                        | UndoEqSat idx => Array.update (eqSat, idx, false));
                       pop ())
            in
              pop ()
            end

          fun isAllowed (c : int, v : int) : bool =
            Array.sub (allowed, c * maxDom + v)

          fun isUsed (s : int, v : int) : bool =
            Array.sub (used, s * maxDom + v)

          fun markUsed (s : int, v : int) : unit =
            if isUsed (s, v) then ()
            else
              (Array.update (used, s * maxDom + v, true);
               pushTrail (UndoUsed (s, v)))

          fun markArgsUsed (c : int) : unit =
            List.app (fn (s, v) => markUsed (s, v)) (Vector.sub (cellArgs, c))

          fun markEqSat (idx : int) : unit =
            if Array.sub (eqSat, idx) then ()
            else
              (Array.update (eqSat, idx, true);
               pushTrail (UndoEqSat idx))

          fun pruneVal (c : int, v : int) : bool =
            let
              val d = Vector.sub (cellDom, c)
            in
              if v < 0 orelse v >= d then true
              else
                let
                  val cur = Array.sub (valOf, c)
                in
                  if cur >= 0 then cur <> v
                  else if not (isAllowed (c, v)) then true
                  else
                    let
                      val newCnt = Array.sub (domCount, c) - 1
                    in
                      Array.update (allowed, c * maxDom + v, false);
                      Array.update (domCount, c, newCnt);
                      pushTrail (UndoPrune (c, v));
                      changed := true;
                      if newCnt = 0 then false
                      else if newCnt = 1 then
                        let
                          fun findOnly u =
                            if u >= d then false
                            else if isAllowed (c, u) then assignCell (c, u)
                            else findOnly (u + 1)
                        in
                          findOnly 0
                        end
                      else true
                    end
                end
            end

          and assignCell (c : int, v : int) : bool =
            let
              val cur = Array.sub (valOf, c)
            in
              if cur >= 0 then cur = v
              else
                let
                  val d = Vector.sub (cellDom, c)
                in
                  if v < 0 orelse v >= d orelse not (isAllowed (c, v)) then false
                  else
                    (Array.update (valOf, c, v);
                     pushTrail (UndoAssign c);
                     changed := true;
                     pruneAllDiffFor (c, v))
                end
            end

          and pruneAllDiffFor (c : int, v : int) : bool =
            let
              fun loopGroups [] = true
                | loopGroups (gIdx :: rest) =
                    let
                      val (_, grp) = Vector.sub (allDiffGroups, gIdx)
                      val len = Vector.length grp
                      fun loopMembers i =
                        if i >= len then true
                        else
                          let
                            val m = Vector.sub (grp, i)
                          in
                            if m = c then loopMembers (i + 1)
                            else if pruneVal (m, v) then loopMembers (i + 1)
                            else false
                          end
                    in
                      if loopMembers 0 then loopGroups rest else false
                    end
            in
              loopGroups (Vector.sub (cellGroups, c))
            end

          fun evalPartial (gt : gterm) : peval =
            case gt of
              GVal v => PKnown v
            | GCell c =>
                let
                  val cur = Array.sub (valOf, c)
                in
                  if cur >= 0 then PKnown cur else PCell c
                end
            | GApp (opIdx, args) =>
                let
                  fun scan ([], revKnown, unkOpt) =
                        (case unkOpt of
                           NONE =>
                             let
                               val cid = lookupOpCell (Vector.sub (opVec, opIdx), List.rev revKnown)
                               val cur = Array.sub (valOf, cid)
                             in
                               if cur >= 0 then PKnown cur else PCell cid
                             end
                         | SOME (pre, innerC, revSuf) =>
                             POneUnk (opIdx, pre, innerC, List.rev revSuf))
                    | scan (a :: rest, revKnown, unkOpt) =
                        (case evalPartial a of
                           PKnown v =>
                             (case unkOpt of
                                NONE => scan (rest, v :: revKnown, NONE)
                              | SOME (pre, innerC, revSuf) =>
                                  scan (rest, revKnown, SOME (pre, innerC, v :: revSuf)))
                         | PCell innerC =>
                             (case unkOpt of
                                NONE => scan (rest, revKnown, SOME (List.rev revKnown, innerC, []))
                              | SOME _ => PUnknown)
                         | _ => PUnknown)
                in
                  scan (args, [], NONE)
                end

          fun intersectCells (cL : int, cR : int) : bool =
            if cL = cR then true
            else
              let
                val d = Vector.sub (cellDom, cL)
                fun loop v =
                  let
                    val vL = Array.sub (valOf, cL)
                    val vR = Array.sub (valOf, cR)
                  in
                    if vL >= 0 then assignCell (cR, vL)
                    else if vR >= 0 then assignCell (cL, vR)
                    else if v >= d then true
                    else
                      let
                        val aL = isAllowed (cL, v)
                        val aR = isAllowed (cR, v)
                      in
                        if aL andalso (not aR) then
                          if pruneVal (cL, v) then loop (v + 1) else false
                        else if aR andalso (not aL) then
                          if pruneVal (cR, v) then loop (v + 1) else false
                        else
                          loop (v + 1)
                      end
                  end
              in
                loop 0
              end

          fun pruneOneUnkEq (targetVal : int, opIdx : int, pre : int list,
                             innerC : int, suf : int list) : bool =
            let
              val desc = Vector.sub (opVec, opIdx)
              val d = Vector.sub (cellDom, innerC)
              fun loop u =
                if u >= d then true
                else if not (isAllowed (innerC, u)) then loop (u + 1)
                else
                  let
                    val outerC = lookupOpCell (desc, pre @ (u :: suf))
                    val ov = Array.sub (valOf, outerC)
                    val impossible =
                      if ov >= 0 then ov <> targetVal
                      else not (isAllowed (outerC, targetVal))
                  in
                    if impossible then
                      if pruneVal (innerC, u) then loop (u + 1) else false
                    else
                      loop (u + 1)
                  end
            in
              loop 0
            end

          fun pruneOneUnkDiseq (forbidVal : int, opIdx : int, pre : int list,
                                innerC : int, suf : int list) : bool =
            let
              val desc = Vector.sub (opVec, opIdx)
              val d = Vector.sub (cellDom, innerC)
              fun loop u =
                if u >= d then true
                else if not (isAllowed (innerC, u)) then loop (u + 1)
                else
                  let
                    val outerC = lookupOpCell (desc, pre @ (u :: suf))
                  in
                    if Array.sub (valOf, outerC) = forbidVal then
                      if pruneVal (innerC, u) then loop (u + 1) else false
                    else
                      loop (u + 1)
                  end
            in
              loop 0
            end

          fun propagateDiseq () : bool =
            case (evalPartial gGoalL, evalPartial gGoalR) of
              (PKnown vL, PKnown vR) => vL <> vR
            | (PKnown v, PCell c) => pruneVal (c, v)
            | (PCell c, PKnown v) => pruneVal (c, v)
            | (PCell cL, PCell cR) => cL <> cR
            | (PKnown v, POneUnk (opIdx, pre, innerC, suf)) =>
                pruneOneUnkDiseq (v, opIdx, pre, innerC, suf)
            | (POneUnk (opIdx, pre, innerC, suf), PKnown v) =>
                pruneOneUnkDiseq (v, opIdx, pre, innerC, suf)
            | _ => true

          fun propagateEq (idx : int) : bool =
            let
              val (gL, gR) = Vector.sub (groundEqs, idx)
            in
              case (evalPartial gL, evalPartial gR) of
                (PKnown vL, PKnown vR) =>
                  if vL = vR then (markEqSat idx; true) else false
              | (PKnown v, PCell c) =>
                  if assignCell (c, v) then (markEqSat idx; true) else false
              | (PCell c, PKnown v) =>
                  if assignCell (c, v) then (markEqSat idx; true) else false
              | (PCell cL, PCell cR) =>
                  if cL = cR then (markEqSat idx; true)
                  else intersectCells (cL, cR)
              | (PKnown v, POneUnk (opIdx, pre, innerC, suf)) =>
                  pruneOneUnkEq (v, opIdx, pre, innerC, suf)
              | (POneUnk (opIdx, pre, innerC, suf), PKnown v) =>
                  pruneOneUnkEq (v, opIdx, pre, innerC, suf)
              | _ => true
            end

          fun propagateAllEqs () : bool =
            let
              fun loop i =
                if i >= numGroundEqs then true
                else if Array.sub (eqSat, i) then loop (i + 1)
                else if propagateEq i then loop (i + 1)
                else false
            in
              loop 0
            end

          fun propagateAllDiffHiddenSingles () : bool =
            let
              val numGroups = Vector.length allDiffGroups
              fun loopG gIdx =
                if gIdx >= numGroups then true
                else
                  let
                    val (n, grp) = Vector.sub (allDiffGroups, gIdx)
                    fun loopVal v =
                      if v >= n then true
                      else
                        let
                          fun scan (i, count, candidate, alreadyPlaced) =
                            if i >= n then (count, candidate, alreadyPlaced)
                            else
                              let
                                val c = Vector.sub (grp, i)
                                val cur = Array.sub (valOf, c)
                              in
                                if cur = v then (count, candidate, true)
                                else if cur < 0 andalso isAllowed (c, v) then
                                  scan (i + 1, count + 1, c, alreadyPlaced)
                                else
                                  scan (i + 1, count, candidate, alreadyPlaced)
                              end
                          val (cnt, cand, placed) = scan (0, 0, ~1, false)
                        in
                          if placed then loopVal (v + 1)
                          else if cnt = 0 then false
                          else if cnt = 1 then
                            if assignCell (cand, v) then loopVal (v + 1) else false
                          else loopVal (v + 1)
                        end
                  in
                    if loopVal 0 then loopG (gIdx + 1) else false
                  end
            in
              loopG 0
            end

          fun propagate () : bool =
            let
              fun loop () =
                (changed := false;
                 if not (propagateDiseq ()) then false
                 else if not (propagateAllEqs ()) then false
                 else if not (propagateAllDiffHiddenSingles ()) then false
                 else if !changed then loop ()
                 else true)
            in
              loop ()
            end

          fun countUnusedArgs (c : int) : int =
            List.foldl
              (fn ((s, v), acc) => if isUsed (s, v) then acc else acc + 1)
              0
              (Vector.sub (cellArgs, c))

          fun pickBranchCell () : int option =
            let
              (* Prefer constants (prio 0, 1, 2) strictly in priority order;
                 then MRV over remaining cells, breaking ties by fewer unused args,
                 then lower arity, then cell index. *)
              fun better (c1, p1, d1, u1, a1, c2, p2, d2, u2, a2) : bool =
                if p1 < 3 orelse p2 < 3 then
                  if p1 <> p2 then p1 < p2 else c1 < c2
                else if d1 <> d2 then d1 < d2
                else if u1 <> u2 then u1 < u2
                else if a1 <> a2 then a1 < a2
                else c1 < c2

              fun scan (c, best) =
                if c >= numCells then
                  (case best of
                     NONE => NONE
                   | SOME (bc, _, _, _, _) => SOME bc)
                else if Array.sub (valOf, c) >= 0 then
                  scan (c + 1, best)
                else
                  let
                    val p = Vector.sub (cellPrio, c)
                    val d = Array.sub (domCount, c)
                    val u = countUnusedArgs c
                    val a = Vector.sub (cellArity, c)
                  in
                    case best of
                      NONE => scan (c + 1, SOME (c, p, d, u, a))
                    | SOME (bc, bp, bd, bu, ba) =>
                        if better (c, p, d, u, a, bc, bp, bd, bu, ba) then
                          scan (c + 1, SOME (c, p, d, u, a))
                        else
                          scan (c + 1, best)
                  end
            in
              scan (0, NONE)
            end

          fun buildAlgebraFromSolution () : finite_algebra =
            let
              val carrierList =
                List.tabulate
                  (numSorts,
                   fn i =>
                     (Vector.sub (allSorts, i),
                      Vector.tabulate (Vector.sub (sortSizes, i), Int.toString)))
              val opList =
                List.map
                  (fn sym =>
                     case avlLookup Signature.compareSymbol (symToOpIdx, sym) of
                       NONE => (sym, fn (_ : int list) => 0)
                     | SOME opIdx =>
                         let
                           val desc = Vector.sub (opVec, opIdx)
                           val base = #cellBase desc
                           val snap = Vector.tabulate (#cellCount desc, fn off => Array.sub (valOf, base + off))
                         in
                           (sym,
                            fn args =>
                              let
                                val off = lookupOpCell (desc, args) - base
                              in
                                Vector.sub (snap, off)
                              end)
                         end)
                  (Signature.symbols sign)
            in
              makeFiniteAlgebra {
                name = algName,
                sign = sign,
                carriers = carrierList,
                operations = opList
              }
            end

          val resultRef : counterexample option ref = ref (NONE : counterexample option)

          fun verifyFullSolution () : bool =
            let
              val alg = buildAlgebraFromSolution ()
              fun checkAllAxioms [] = true
                | checkAllAxioms (ax :: rest) =
                    let
                      val ok =
                        (case checkEquationFinite (alg, ax) of
                           NONE => true
                         | SOME _ => false)
                        handle Signature.LogicError _ => false
                    in
                      ok andalso checkAllAxioms rest
                    end
            in
              if not (checkAllAxioms lazyAxioms) then false
              else if not (checkAllAxioms origAxioms) then false
              else
                let
                  val ceOpt =
                    (checkEquationFinite (alg, goal))
                    handle Signature.LogicError _ =>
                      let
                        val assign =
                          List.map
                            (fn v =>
                               case avlLookup Term.compareVar (goalVarToCell, v) of
                                 SOME cid => (v, Array.sub (valOf, cid))
                               | NONE => (v, 0))
                            goalVars
                        val (gl, gr) = goal
                        val lv = evalTerm (alg, assign, gl)
                        val rv = evalTerm (alg, assign, gr)
                      in
                        if lv <> rv then
                          SOME {algebra = alg, assignment = assign, lhsValue = lv, rhsValue = rv}
                        else NONE
                      end
                in
                  case ceOpt of
                    SOME ce => (resultRef := SOME ce; true)
                  | NONE => false
                end
            end

          fun search () : bool =
            if !statesRef >= maxStates then false
            else
              let
                val () = statesRef := !statesRef + 1
              in
                if not (propagate ()) then false
                else
                  case pickBranchCell () of
                    NONE => verifyFullSolution ()
                  | SOME c =>
                      let
                        val mark0 = !trailLen
                        val () = markArgsUsed c
                        val sIdx = Vector.sub (cellSort, c)
                        val d = Vector.sub (cellDom, c)
                        fun tryVal (v : int, triedUnused : bool) : bool =
                          if v >= d orelse !statesRef >= maxStates then false
                          else if not (isAllowed (c, v)) then tryVal (v + 1, triedUnused)
                          else
                            let
                              val wasUsed = isUsed (sIdx, v)
                            in
                              if (not wasUsed) andalso triedUnused then
                                tryVal (v + 1, true)
                              else
                                let
                                  val mark1 = !trailLen
                                  val () = if not wasUsed then markUsed (sIdx, v) else ()
                                  val ok = assignCell (c, v) andalso search ()
                                in
                                  if ok then true
                                  else
                                    (undoTo mark1;
                                     tryVal (v + 1, triedUnused orelse (not wasUsed)))
                                end
                            end
                        val found = tryVal (0, false)
                      in
                        if found then true
                        else (undoTo mark0; false)
                      end
              end

          fun initSingletonCells (c : int) : bool =
            if c >= numCells then true
            else if Vector.sub (cellDom, c) = 1 then
              assignCell (c, 0) andalso initSingletonCells (c + 1)
            else
              initSingletonCells (c + 1)

          val _ = if initSingletonCells 0 then search () else false
        in
          !resultRef
        end
    end

  fun findCountermodel {
        sign : Signature.t,
        axioms : Term.equation list,
        goal : Term.equation,
        maxDomainSize : int,
        maxStates : int
      } : counterexample option =
    let
      val () =
        if maxDomainSize < 1 then
          raise Signature.LogicError "UniversalAlgebra.findCountermodel: maxDomainSize must be >= 1"
        else if maxStates < 1 then
          raise Signature.LogicError "UniversalAlgebra.findCountermodel: maxStates must be >= 1"
        else ()

      val (gL, gR) = goal
      val gSortL = Term.sortOf (sign, gL)
      val gSortR = Term.sortOf (sign, gR)
      val () =
        if gSortL = gSortR then ()
        else raise Signature.LogicError "UniversalAlgebra.findCountermodel: goal sorts differ"

      val () =
        List.app
          (fn (aL, aR) =>
             let
               val sL = Term.sortOf (sign, aL)
               val sR = Term.sortOf (sign, aR)
             in
               if sL = sR then ()
               else raise Signature.LogicError "UniversalAlgebra.findCountermodel: axiom sorts differ"
             end)
          axioms
    in
      if Term.equal (gL, gR) orelse maxDomainSize = 1 then
        NONE
      else
        let
          val allSortsList = Signature.sorts sign
          val allSorts = Vector.fromList allSortsList
          val (_, sortIdxMap) =
            List.foldl
              (fn (s, (i, m)) => (i + 1, avlInsert Signature.compareSort (m, s, i)))
              (0, Empty)
              allSortsList

          (* Collect symbols referenced by goal, axioms, and Identity properties. *)
          val initSyms =
            List.foldl
              (fn ((aL, aR), acc) => collectTermSymbols (aR, collectTermSymbols (aL, acc)))
              (collectTermSymbols (gR, collectTermSymbols (gL, Empty)))
              axioms

          fun closeIdentitySyms (symSet : (Signature.symbol_id, unit) avl) : (Signature.symbol_id, unit) avl =
            let
              val added = ref false
              val nextSet =
                List.foldl
                  (fn (sym, acc) =>
                     case avlLookup Signature.compareSymbol (acc, sym) of
                       NONE => acc
                     | SOME () =>
                         (case Signature.identityOf (sign, sym) of
                            NONE => acc
                          | SOME e =>
                              (case avlLookup Signature.compareSymbol (acc, e) of
                                 SOME () => acc
                               | NONE => (added := true; avlInsert Signature.compareSymbol (acc, e, ())))))
                  symSet
                  (Signature.symbols sign)
            in
              if !added then closeIdentitySyms nextSet else nextSet
            end

          val activeSymSet = closeIdentitySyms initSyms
          val activeSyms =
            List.filter
              (fn sym => Option.isSome (avlLookup Signature.compareSymbol (activeSymSet, sym)))
              (Signature.symbols sign)

          (* Augment axioms with declared signature theory properties on active symbols. *)
          val propAxioms =
            List.foldl
              (fn (sym, acc) =>
                 let
                   val info = Signature.symbolInfo (sign, sym)
                   val s = #resultSort info
                   val vx = Term.Var {name = "__ua_x", index = 0, sort = s}
                   val vy = Term.Var {name = "__ua_y", index = 0, sort = s}
                   val vz = Term.Var {name = "__ua_z", index = 0, sort = s}
                   val acc1 =
                     if Signature.isCommutative (sign, sym) then
                       addEqIfMissing ((Term.App (sym, [vx, vy]), Term.App (sym, [vy, vx])), acc)
                     else acc
                   val acc2 =
                     if Signature.isAssociative (sign, sym) then
                       addEqIfMissing
                         ((Term.App (sym, [Term.App (sym, [vx, vy]), vz]),
                           Term.App (sym, [vx, Term.App (sym, [vy, vz])])),
                          acc1)
                     else acc1
                   val acc3 =
                     if Signature.isIdempotent (sign, sym) then
                       addEqIfMissing ((Term.App (sym, [vx, vx]), vx), acc2)
                     else acc2
                   val acc4 =
                     case Signature.identityOf (sign, sym) of
                       NONE => acc3
                     | SOME e =>
                         let
                           val te = Term.mkConst e
                           val a1 = addEqIfMissing ((Term.App (sym, [te, vx]), vx), acc3)
                         in
                           addEqIfMissing ((Term.App (sym, [vx, te]), vx), a1)
                         end
                 in
                   acc4
                 end)
              axioms
              activeSyms

          (* Detect singleton-forcing sorts. *)
          val singletonSorts =
            List.foldl
              (fn (eq, acc) =>
                 case forcesSingletonSort eq of
                   NONE => acc
                 | SOME sid => avlInsert Signature.compareSort (acc, sid, ()))
              Empty
              propAxioms
        in
          if Option.isSome (avlLookup Signature.compareSort (singletonSorts, gSortL)) then
            NONE
          else
            let
              (* Detect commutative binary symbols. *)
              val commSet =
                List.foldl
                  (fn (sym, acc) =>
                     if Signature.isCommutative (sign, sym)
                        orelse List.exists (fn eq => isCommutativityAx (sym, eq)) propAxioms
                     then avlInsert Signature.compareSymbol (acc, sym, ())
                     else acc)
                  Empty
                  activeSyms

              (* Detect priority constants (identity/absorbing elements). *)
              val prioConstSet =
                List.foldl
                  (fn (eq, acc) =>
                     let
                       val acc1 =
                         case matchLeftIdentity eq of
                           SOME (_, e) => avlInsert Signature.compareSymbol (acc, e, ())
                         | NONE => acc
                       val acc2 =
                         case matchRightIdentity eq of
                           SOME (_, e) => avlInsert Signature.compareSymbol (acc1, e, ())
                         | NONE => acc1
                       val acc3 =
                         case matchAbsorbingConst eq of
                           SOME e => avlInsert Signature.compareSymbol (acc2, e, ())
                         | NONE => acc2
                     in
                       acc3
                     end)
                  Empty
                  propAxioms

              (* Detect sound cancellation / group / unary-bijection consequences. *)
              val rowAllDiffRef : (Signature.symbol_id, unit) avl ref =
                ref (Empty : (Signature.symbol_id, unit) avl)
              val colAllDiffRef : (Signature.symbol_id, unit) avl ref =
                ref (Empty : (Signature.symbol_id, unit) avl)
              val unaryAllDiffRef : (Signature.symbol_id, unit) avl ref =
                ref (Empty : (Signature.symbol_id, unit) avl)
              val derivedEqsRef : Term.equation list ref = ref propAxioms

              fun markRow f = rowAllDiffRef := avlInsert Signature.compareSymbol (!rowAllDiffRef, f, ())
              fun markCol f = colAllDiffRef := avlInsert Signature.compareSymbol (!colAllDiffRef, f, ())
              fun markUnary f = unaryAllDiffRef := avlInsert Signature.compareSymbol (!unaryAllDiffRef, f, ())

              val () =
                List.app
                  (fn eq =>
                     (case matchLeftCancel eq of
                        SOME f => markRow f
                      | NONE => ();
                      case matchRightCancel eq of
                        SOME f => markCol f
                      | NONE => ();
                      case matchUnaryBijection eq of
                        SOME (g, h) => (markUnary g; markUnary h)
                      | NONE => ()))
                  propAxioms

              (* Sound group theorem detector: (left-id + left-inv + assoc) or (right-id + right-inv + assoc)
                 implies two-sided identity, two-sided inverse, involution g(g(x)) = x, g(e) = e,
                 Latin-square cancellation on f, and bijection on g. *)
              fun addGroupTheorems (f : Signature.symbol_id, g : Signature.symbol_id, e : Signature.symbol_id) : unit =
                let
                  val info = Signature.symbolInfo (sign, f)
                  val s = #resultSort info
                  val vx = Term.Var {name = "__ua_gx", index = 0, sort = s}
                  val te = Term.mkConst e
                in
                  markRow f;
                  markCol f;
                  markUnary g;
                  derivedEqsRef := addEqIfMissing ((Term.App (f, [te, vx]), vx), !derivedEqsRef);
                  derivedEqsRef := addEqIfMissing ((Term.App (f, [vx, te]), vx), !derivedEqsRef);
                  derivedEqsRef := addEqIfMissing ((Term.App (f, [Term.App (g, [vx]), vx]), te), !derivedEqsRef);
                  derivedEqsRef := addEqIfMissing ((Term.App (f, [vx, Term.App (g, [vx])]), te), !derivedEqsRef);
                  derivedEqsRef := addEqIfMissing ((Term.App (g, [Term.App (g, [vx])]), vx), !derivedEqsRef);
                  derivedEqsRef := addEqIfMissing ((Term.App (g, [te]), te), !derivedEqsRef)
                end

              val () =
                List.app
                  (fn eq =>
                     (case matchLeftInverse eq of
                        SOME (f, g, e) =>
                          if List.exists (fn eq2 =>
                                case matchLeftIdentity eq2 of
                                  SOME (f2, e2) => f2 = f andalso e2 = e
                                | NONE => false) propAxioms
                             andalso List.exists (fn eq3 => isAssociativityAx (f, eq3)) propAxioms
                          then addGroupTheorems (f, g, e)
                          else ()
                      | NONE => ();
                      case matchRightInverse eq of
                        SOME (f, g, e) =>
                          if List.exists (fn eq2 =>
                                case matchRightIdentity eq2 of
                                  SOME (f2, e2) => f2 = f andalso e2 = e
                                | NONE => false) propAxioms
                             andalso List.exists (fn eq3 => isAssociativityAx (f, eq3)) propAxioms
                          then addGroupTheorems (f, g, e)
                          else ()
                      | NONE => ()))
                  propAxioms

              val effAxioms = !derivedEqsRef
              val goalVars = mergeSortedVars (Term.vars gL, Term.vars gR)
              val statesRef : int ref = ref 0
              val numSorts = Vector.length allSorts

              fun runSizes (szVec : int vector, label : string) : counterexample option =
                solveForSizes {
                  sign = sign,
                  allSorts = allSorts,
                  sortIdxMap = sortIdxMap,
                  sortSizes = szVec,
                  activeSyms = activeSyms,
                  commSet = commSet,
                  prioConstSet = prioConstSet,
                  rowAllDiffSet = !rowAllDiffRef,
                  colAllDiffSet = !colAllDiffRef,
                  unaryAllDiffSet = !unaryAllDiffRef,
                  origAxioms = propAxioms,
                  effAxioms = effAxioms,
                  goal = goal,
                  goalVars = goalVars,
                  maxStates = maxStates,
                  statesRef = statesRef,
                  algName = label
                }

              fun searchDomainSize (n : int) : counterexample option =
                if n > maxDomainSize orelse !statesRef >= maxStates then NONE
                else
                  let
                    val szVec =
                      Vector.tabulate
                        (numSorts,
                         fn i =>
                           let
                             val sid = Vector.sub (allSorts, i)
                           in
                             if Option.isSome (avlLookup Signature.compareSort (singletonSorts, sid)) then 1
                             else n
                           end)
                  in
                    case runSizes (szVec, "Countermodel(" ^ Int.toString n ^ ")") of
                      SOME ce => SOME ce
                    | NONE =>
                        if numSorts > 1 andalso !statesRef < maxStates then
                          let
                            val szGoalOnly =
                              Vector.tabulate
                                (numSorts,
                                 fn i => if Vector.sub (allSorts, i) = gSortL then n else 1)
                          in
                            case runSizes (szGoalOnly, "Countermodel(" ^ Int.toString n ^ ",1)") of
                              SOME ce => SOME ce
                            | NONE => searchDomainSize (n + 1)
                          end
                        else
                          searchDomainSize (n + 1)
                  end
            in
              searchDomainSize 2
            end
        end
    end

  (* ---- Explainable Ground Congruence Closure (Nieuwenhuis & Oliveras 2005) ---- *)

  (* Canonical direction of edge_reason:
       DirectEdge (idx, lhsId, rhsId): proves term(lhsId) = term(rhsId) via CcInput(idx, lhs, rhs).
       CongEdge (sym, [(c1, d1), ...]): proves App(sym, c1..ck) = App(sym, d1..dk).
     In proofParent[x] = (parentId, forward, reason):
       forward = true  => canonical direction of reason is x -> parentId.
       forward = false => canonical direction of reason is parentId -> x. *)
  datatype edge_reason =
      DirectEdge of int * int * int
    | CongEdge of Signature.symbol_id * (int * int) list

  type cc_state = {
    sign : Signature.t,
    nextNodeId : int,
    nextInputIdx : int,
    termToId : (Term.t, int) avl,
    idToTerm : (int, Term.t) avl,
    nodeDef : (int, Signature.symbol_id * int list) avl,
    rep : (int, int) avl,
    classMembers : (int, int list) avl,
    classSize : (int, int) avl,
    sigTable : (Signature.symbol_id * int list, int) avl,
    useList : (int, int list) avl,
    proofParent : (int, int * bool * edge_reason) avl
  }

  fun ccEmpty (sig0 : Signature.t) : cc_state =
    {
      sign = sig0,
      nextNodeId = 0,
      nextInputIdx = 0,
      termToId = Empty,
      idToTerm = Empty,
      nodeDef = Empty,
      rep = Empty,
      classMembers = Empty,
      classSize = Empty,
      sigTable = Empty,
      useList = Empty,
      proofParent = Empty
    }

  fun ccRepOf (st : cc_state, id : int) : int =
    case avlLookup Int.compare (#rep st, id) of
      SOME r => r
    | NONE => raise Signature.LogicError "UniversalAlgebra: internal cc node missing rep"

  fun ccTermOf (st : cc_state, id : int) : Term.t =
    case avlLookup Int.compare (#idToTerm st, id) of
      SOME t => t
    | NONE => raise Signature.LogicError "UniversalAlgebra: internal cc node missing term"

  fun ccDefOf (st : cc_state, id : int) : Signature.symbol_id * int list =
    case avlLookup Int.compare (#nodeDef st, id) of
      SOME d => d
    | NONE => raise Signature.LogicError "UniversalAlgebra: internal cc node missing def"

  fun ccClassSizeOf (st : cc_state, r : int) : int =
    case avlLookup Int.compare (#classSize st, r) of
      SOME n => n
    | NONE => 0

  fun ccMembersOf (st : cc_state, r : int) : int list =
    case avlLookup Int.compare (#classMembers st, r) of
      SOME xs => xs
    | NONE => []

  fun ccUseOf (st : cc_state, r : int) : int list =
    case avlLookup Int.compare (#useList st, r) of
      SOME xs => xs
    | NONE => []

  fun dedupInts (xs : int list) : int list =
    let
      fun loop ([], _, revAcc) = List.rev revAcc
        | loop (x :: rest, seen, revAcc) =
            case avlLookup Int.compare (seen, x) of
              SOME () => loop (rest, seen, revAcc)
            | NONE => loop (rest, avlInsert Int.compare (seen, x, ()), x :: revAcc)
    in
      loop (xs, Empty, [])
    end

  fun zipPairs ([], []) = []
    | zipPairs (x :: xs, y :: ys) = (x, y) :: zipPairs (xs, ys)
    | zipPairs _ = raise Signature.LogicError "UniversalAlgebra: internal cc zip arity mismatch"

  fun addUse (useMap : (int, int list) avl, r : int, parentId : int) : (int, int list) avl =
    let
      val prev =
        case avlLookup Int.compare (useMap, r) of
          SOME xs => xs
        | NONE => []
    in
      avlInsert Int.compare (useMap, r, parentId :: prev)
    end

  fun internTerm (st : cc_state, tm : Term.t,
                  pending : (int * int * edge_reason) list)
                  : cc_state * int * (int * int * edge_reason) list =
    case avlLookup Term.compare (#termToId st, tm) of
      SOME id => (st, id, pending)
    | NONE =>
        (case tm of
           Term.Var _ =>
             raise Signature.LogicError "UniversalAlgebra.ccAssert: non-ground term"
         | Term.App (sym, args) =>
             let
               fun internArgs ([], curSt, revChildIds, curPending) =
                     (curSt, List.rev revChildIds, curPending)
                 | internArgs (a :: rest, curSt, revChildIds, curPending) =
                     let
                       val (st1, cid, pend1) = internTerm (curSt, a, curPending)
                     in
                       internArgs (rest, st1, cid :: revChildIds, pend1)
                     end

               val (st1, childIds, pend1) = internArgs (args, st, [], pending)
               val newId = #nextNodeId st1
               val childReps = List.map (fn c => ccRepOf (st1, c)) childIds
               val key = (sym, childReps)

               val (sigTable', useList', pend2) =
                 case avlLookup compareSigKey (#sigTable st1, key) of
                   SOME existingId =>
                     let
                       val (_, existingChildren) = ccDefOf (st1, existingId)
                       val reason = CongEdge (sym, zipPairs (childIds, existingChildren))
                     in
                       (#sigTable st1, #useList st1, (newId, existingId, reason) :: pend1)
                     end
                 | NONE =>
                     let
                       val sigT = avlInsert compareSigKey (#sigTable st1, key, newId)
                       val distinctReps = dedupInts childReps
                       val uList =
                         List.foldl (fn (r, m) => addUse (m, r, newId)) (#useList st1) distinctReps
                     in
                       (sigT, uList, pend1)
                     end

               val st2 : cc_state = {
                 sign = #sign st1,
                 nextNodeId = newId + 1,
                 nextInputIdx = #nextInputIdx st1,
                 termToId = avlInsert Term.compare (#termToId st1, tm, newId),
                 idToTerm = avlInsert Int.compare (#idToTerm st1, newId, tm),
                 nodeDef = avlInsert Int.compare (#nodeDef st1, newId, (sym, childIds)),
                 rep = avlInsert Int.compare (#rep st1, newId, newId),
                 classMembers = avlInsert Int.compare (#classMembers st1, newId, [newId]),
                 classSize = avlInsert Int.compare (#classSize st1, newId, 1),
                 sigTable = sigTable',
                 useList = useList',
                 proofParent = #proofParent st1
               }
             in
               (st2, newId, pend2)
             end)

  (* Re-root the proof tree containing `node` so `node` becomes its root, preserving
     every edge's canonical direction invariant. *)
  fun reRootProofTree (pp : (int, int * bool * edge_reason) avl, node : int)
                      : (int, int * bool * edge_reason) avl =
    let
      fun collectPath (cur : int, acc : (int * int * bool * edge_reason) list) =
        case avlLookup Int.compare (pp, cur) of
          NONE => acc
        | SOME (par, fwd, reason) => collectPath (par, (cur, par, fwd, reason) :: acc)

      val pathFromRoot = collectPath (node, [])
      val ppWithoutNode = avlDelete Int.compare (pp, node)
    in
      List.foldl
        (fn ((child, par, fwd, reason), acc) =>
           avlInsert Int.compare (acc, par, (child, not fwd, reason)))
        ppWithoutNode
        pathFromRoot
    end

  fun mergePending (st : cc_state, queue : (int * int * edge_reason) list) : cc_state =
    case queue of
      [] => st
    | (u, v, reason) :: rest =>
        let
          val ru = ccRepOf (st, u)
          val rv = ccRepOf (st, v)
        in
          if ru = rv then
            mergePending (st, rest)
          else
            let
              val szU = ccClassSizeOf (st, ru)
              val szV = ccClassSizeOf (st, rv)
              val (rSmall, rBig, pp') =
                if szU <= szV then
                  let
                    val pp1 = reRootProofTree (#proofParent st, u)
                    val pp2 = avlInsert Int.compare (pp1, u, (v, true, reason))
                  in
                    (ru, rv, pp2)
                  end
                else
                  let
                    val pp1 = reRootProofTree (#proofParent st, v)
                    val pp2 = avlInsert Int.compare (pp1, v, (u, false, reason))
                  in
                    (rv, ru, pp2)
                  end

              val smallMembers = ccMembersOf (st, rSmall)
              val bigMembers = ccMembersOf (st, rBig)
              val rep' =
                List.foldl
                  (fn (w, m) => avlInsert Int.compare (m, w, rBig))
                  (#rep st)
                  smallMembers
              val classMembers' =
                avlInsert Int.compare
                  (avlDelete Int.compare (#classMembers st, rSmall),
                   rBig,
                   smallMembers @ bigMembers)
              val classSize' =
                avlInsert Int.compare
                  (avlDelete Int.compare (#classSize st, rSmall),
                   rBig,
                   szU + szV)
              val parents = ccUseOf (st, rSmall)
              val useList0 = avlDelete Int.compare (#useList st, rSmall)

              fun repOfNew id =
                case avlLookup Int.compare (rep', id) of
                  SOME r => r
                | NONE => raise Signature.LogicError "UniversalAlgebra: internal repOfNew"

              fun processParents ([], sigT, uList, newPending) = (sigT, uList, newPending)
                | processParents (p :: ps, sigT, uList, newPending) =
                    let
                      val (sym, cs) = ccDefOf (st, p)
                      val newKey = (sym, List.map repOfNew cs)
                    in
                      case avlLookup compareSigKey (sigT, newKey) of
                        SOME q =>
                          if repOfNew p = repOfNew q then
                            processParents (ps, sigT, uList, newPending)
                          else
                            let
                              val (_, ds) = ccDefOf (st, q)
                              val congReason = CongEdge (sym, zipPairs (cs, ds))
                            in
                              processParents (ps, sigT, uList, (p, q, congReason) :: newPending)
                            end
                      | NONE =>
                          let
                            val sigT1 = avlInsert compareSigKey (sigT, newKey, p)
                            val uList1 = addUse (uList, rBig, p)
                          in
                            processParents (ps, sigT1, uList1, newPending)
                          end
                    end

              val (sigTable', useList', extraPending) =
                processParents (parents, #sigTable st, useList0, [])

              val st' : cc_state = {
                sign = #sign st,
                nextNodeId = #nextNodeId st,
                nextInputIdx = #nextInputIdx st,
                termToId = #termToId st,
                idToTerm = #idToTerm st,
                nodeDef = #nodeDef st,
                rep = rep',
                classMembers = classMembers',
                classSize = classSize',
                sigTable = sigTable',
                useList = useList',
                proofParent = pp'
              }
            in
              mergePending (st', rest @ extraPending)
            end
        end

  fun validateGroundTerm (sig0 : Signature.t, tm : Term.t, who : string) : Signature.sort_id =
    let
      val s = Term.sortOf (sig0, tm)
    in
      if Term.isGround tm then s
      else raise Signature.LogicError (who ^ ": term must be ground")
    end

  fun ccAssert (st : cc_state, a : Term.t, b : Term.t) : cc_state =
    let
      val sA = validateGroundTerm (#sign st, a, "UniversalAlgebra.ccAssert")
      val sB = validateGroundTerm (#sign st, b, "UniversalAlgebra.ccAssert")
      val () =
        if sA = sB then ()
        else raise Signature.LogicError "UniversalAlgebra.ccAssert: term sorts differ"
      val inputIdx = #nextInputIdx st
      val (st1, aId, pend1) = internTerm (st, a, [])
      val (st2, bId, pend2) = internTerm (st1, b, pend1)
      val st3 : cc_state = {
        sign = #sign st2,
        nextNodeId = #nextNodeId st2,
        nextInputIdx = inputIdx + 1,
        termToId = #termToId st2,
        idToTerm = #idToTerm st2,
        nodeDef = #nodeDef st2,
        rep = #rep st2,
        classMembers = #classMembers st2,
        classSize = #classSize st2,
        sigTable = #sigTable st2,
        useList = #useList st2,
        proofParent = #proofParent st2
      }
      val direct = (aId, bId, DirectEdge (inputIdx, aId, bId))
    in
      mergePending (st3, List.rev pend2 @ [direct])
    end

  (* Lightweight bottom-up normalization for ccAreEqual. *)
  datatype norm_val =
      KnownRep of int
    | UnseenApp of Signature.symbol_id * norm_val list

  fun equalNormValList ([], []) = true
    | equalNormValList (x :: xs, y :: ys) = equalNormVal (x, y) andalso equalNormValList (xs, ys)
    | equalNormValList _ = false

  and equalNormVal (KnownRep r1, KnownRep r2) = r1 = r2
    | equalNormVal (UnseenApp (f1, xs1), UnseenApp (f2, xs2)) =
        f1 = f2 andalso equalNormValList (xs1, xs2)
    | equalNormVal _ = false

  fun normalizeLight (st : cc_state, tm : Term.t) : norm_val =
    case avlLookup Term.compare (#termToId st, tm) of
      SOME id => KnownRep (ccRepOf (st, id))
    | NONE =>
        (case tm of
           Term.Var _ => raise Signature.LogicError "UniversalAlgebra.ccAreEqual: non-ground term"
         | Term.App (sym, args) =>
             let
               val subNorms = List.map (fn a => normalizeLight (st, a)) args
               fun extractReps ([], revAcc) = SOME (List.rev revAcc)
                 | extractReps (KnownRep r :: rest, revAcc) = extractReps (rest, r :: revAcc)
                 | extractReps (UnseenApp _ :: _, _) = NONE
             in
               case extractReps (subNorms, []) of
                 SOME reps =>
                   (case avlLookup compareSigKey (#sigTable st, (sym, reps)) of
                      SOME q => KnownRep (ccRepOf (st, q))
                    | NONE => UnseenApp (sym, subNorms))
               | NONE => UnseenApp (sym, subNorms)
             end)

  fun ccAreEqual (st : cc_state, a : Term.t, b : Term.t) : bool =
    let
      val sA = validateGroundTerm (#sign st, a, "UniversalAlgebra.ccAreEqual")
      val sB = validateGroundTerm (#sign st, b, "UniversalAlgebra.ccAreEqual")
    in
      if sA <> sB then false
      else if Term.equal (a, b) then true
      else equalNormVal (normalizeLight (st, a), normalizeLight (st, b))
    end

  (* Smart proof combinators eliminating redundant reflexivity/double-symmetry wrappers. *)
  fun mkCcSym (pf : cc_proof) : cc_proof =
    case pf of
      CcRefl t => CcRefl t
    | CcSym inner => inner
    | _ => CcSym pf

  fun mkCcTrans (p1 : cc_proof, p2 : cc_proof) : cc_proof =
    case (p1, p2) of
      (CcRefl _, _) => p2
    | (_, CcRefl _) => p1
    | _ => CcTrans (p1, p2)

  fun explainNodes (st : cc_state, aId : int, bId : int) : cc_proof =
    if aId = bId then
      CcRefl (ccTermOf (st, aId))
    else
      let
        (* Collect ancestor set of aId. *)
        fun collectAnc (cur : int, acc : (int, unit) avl) : (int, unit) avl =
          let
            val acc1 = avlInsert Int.compare (acc, cur, ())
          in
            case avlLookup Int.compare (#proofParent st, cur) of
              NONE => acc1
            | SOME (par, _, _) => collectAnc (par, acc1)
          end

        val ancA = collectAnc (aId, Empty)

        (* Walk up from bId to find the lowest common ancestor with aId. *)
        fun walkToLca (cur : int, revDownEdges : (bool * edge_reason) list)
                      : int * (bool * edge_reason) list =
          case avlLookup Int.compare (ancA, cur) of
            SOME () => (cur, revDownEdges)
          | NONE =>
              (case avlLookup Int.compare (#proofParent st, cur) of
                 NONE => raise Signature.LogicError "UniversalAlgebra: internal disconnected proof forest"
               | SOME (par, fwd, reason) =>
                   (* Going DOWN from par to cur reverses fwd. *)
                   walkToLca (par, (not fwd, reason) :: revDownEdges))

        val (lca, downEdges) = walkToLca (bId, [])

        (* Walk up from aId to lca. *)
        fun walkUpFromA (cur : int, revUpEdges : (bool * edge_reason) list)
                        : (bool * edge_reason) list =
          if cur = lca then List.rev revUpEdges
          else
            case avlLookup Int.compare (#proofParent st, cur) of
              NONE => raise Signature.LogicError "UniversalAlgebra: internal broken proof path"
            | SOME (par, fwd, reason) =>
                walkUpFromA (par, (fwd, reason) :: revUpEdges)

        val allEdges = walkUpFromA (aId, []) @ downEdges

        fun justifyEdge (forward : bool, reason : edge_reason) : cc_proof =
          case reason of
            DirectEdge (idx, lhsId, rhsId) =>
              let
                val base = CcInput (idx, ccTermOf (st, lhsId), ccTermOf (st, rhsId))
              in
                if forward then base else mkCcSym base
              end
          | CongEdge (sym, pairs) =>
              let
                val subPfs =
                  if forward then
                    List.map (fn (c, d) => explainNodes (st, c, d)) pairs
                  else
                    List.map (fn (c, d) => explainNodes (st, d, c)) pairs
              in
                CcCong (sym, subPfs)
              end

        fun chainEdges [] = CcRefl (ccTermOf (st, aId))
          | chainEdges [e] = justifyEdge e
          | chainEdges (e :: rest) = mkCcTrans (justifyEdge e, chainEdges rest)
      in
        chainEdges allEdges
      end

  datatype norm_anchor =
      AnchorNode of int * cc_proof
    | AnchorUnseen of Signature.symbol_id * norm_anchor list

  fun normalizeAnchor (st : cc_state, tm : Term.t) : norm_anchor =
    case avlLookup Term.compare (#termToId st, tm) of
      SOME id => AnchorNode (id, CcRefl tm)
    | NONE =>
        (case tm of
           Term.Var _ => raise Signature.LogicError "UniversalAlgebra.ccExplain: non-ground term"
         | Term.App (sym, args) =>
             let
               val subAnchors = List.map (fn a => normalizeAnchor (st, a)) args
               fun extractNodes ([], revAcc) = SOME (List.rev revAcc)
                 | extractNodes (AnchorNode pair :: rest, revAcc) = extractNodes (rest, pair :: revAcc)
                 | extractNodes (AnchorUnseen _ :: _, _) = NONE
             in
               case extractNodes (subAnchors, []) of
                 SOME nodePairs =>
                   let
                     val reps = List.map (fn (q, _) => ccRepOf (st, q)) nodePairs
                   in
                     case avlLookup compareSigKey (#sigTable st, (sym, reps)) of
                       SOME targetQ =>
                         let
                           val (_, ds) = ccDefOf (st, targetQ)
                           val argPfs =
                             List.map
                               (fn ((q, pf), d) => mkCcTrans (pf, explainNodes (st, q, d)))
                               (zipPairs (nodePairs, ds))
                         in
                           AnchorNode (targetQ, CcCong (sym, argPfs))
                         end
                     | NONE => AnchorUnseen (sym, subAnchors)
                   end
               | NONE => AnchorUnseen (sym, subAnchors)
             end)

  fun explainWithAnchors (st : cc_state, tmA : Term.t, ancA : norm_anchor,
                          tmB : Term.t, ancB : norm_anchor) : cc_proof option =
    if Term.equal (tmA, tmB) then
      SOME (CcRefl tmA)
    else
      case (ancA, ancB) of
        (AnchorNode (qA, pfA), AnchorNode (qB, pfB)) =>
          if ccRepOf (st, qA) <> ccRepOf (st, qB) then NONE
          else
            let
              val pfMid = explainNodes (st, qA, qB)
            in
              SOME (mkCcTrans (pfA, mkCcTrans (pfMid, mkCcSym pfB)))
            end
      | (AnchorUnseen (symA, subsA), AnchorUnseen (symB, subsB)) =>
          if symA <> symB then NONE
          else
            (case (tmA, tmB) of
               (Term.App (_, argsA), Term.App (_, argsB)) =>
                 let
                   fun loop ([], [], [], [], revPfs) = SOME (CcCong (symA, List.rev revPfs))
                     | loop (a :: asRest, sa :: sasRest, b :: bsRest, sb :: sbsRest, revPfs) =
                         (case explainWithAnchors (st, a, sa, b, sb) of
                            NONE => NONE
                          | SOME pf => loop (asRest, sasRest, bsRest, sbsRest, pf :: revPfs))
                     | loop _ = NONE
                 in
                   loop (argsA, subsA, argsB, subsB, [])
                 end
             | _ => NONE)
      | _ => NONE

  fun ccExplain (st : cc_state, a : Term.t, b : Term.t) : cc_proof option =
    let
      val sA = validateGroundTerm (#sign st, a, "UniversalAlgebra.ccExplain")
      val sB = validateGroundTerm (#sign st, b, "UniversalAlgebra.ccExplain")
    in
      if sA <> sB then NONE
      else if Term.equal (a, b) then SOME (CcRefl a)
      else
        let
          val ancA = normalizeAnchor (st, a)
          val ancB = normalizeAnchor (st, b)
        in
          explainWithAnchors (st, a, ancA, b, ancB)
        end
    end

  (* ---- Independent O(|pf|) Congruence-Closure Proof Checker ---- *)

  fun verifyCcProof (sig0 : Signature.t, inputs : Term.equation vector, pf : cc_proof) : Term.equation =
    let
      val nInputs = Vector.length inputs

      fun check (node : cc_proof) : Term.t * Term.t * Signature.sort_id =
        case node of
          CcRefl t =>
            let
              val s = validateGroundTerm (sig0, t, "UniversalAlgebra.verifyCcProof")
            in
              (t, t, s)
            end
        | CcInput (idx, lhs, rhs) =>
            if idx < 0 orelse idx >= nInputs then
              raise Signature.LogicError
                ("UniversalAlgebra.verifyCcProof: input index " ^ Int.toString idx ^ " out of bounds")
            else
              let
                val (expL, expR) = Vector.sub (inputs, idx)
              in
                if not (Term.equal (lhs, expL) andalso Term.equal (rhs, expR)) then
                  raise Signature.LogicError
                    ("UniversalAlgebra.verifyCcProof: CcInput #" ^ Int.toString idx
                     ^ " does not match input equation")
                else
                  let
                    val sL = validateGroundTerm (sig0, lhs, "UniversalAlgebra.verifyCcProof")
                    val sR = validateGroundTerm (sig0, rhs, "UniversalAlgebra.verifyCcProof")
                  in
                    if sL <> sR then
                      raise Signature.LogicError
                        "UniversalAlgebra.verifyCcProof: input equation sorts differ"
                    else
                      (lhs, rhs, sL)
                  end
              end
        | CcSym sub =>
            let
              val (l, r, s) = check sub
            in
              (r, l, s)
            end
        | CcTrans (p1, p2) =>
            let
              val (l1, r1, s1) = check p1
              val (l2, r2, s2) = check p2
            in
              if s1 <> s2 orelse not (Term.equal (r1, l2)) then
                raise Signature.LogicError
                  "UniversalAlgebra.verifyCcProof: transitivity middle terms do not match"
              else
                (l1, r2, s1)
            end
        | CcCong (sym, subPfs) =>
            let
              val info = Signature.symbolInfo (sig0, sym)
              val expSorts = #argSorts info
              fun checkArgs ([], [], revL, revR) =
                    (Term.App (sym, List.rev revL), Term.App (sym, List.rev revR), #resultSort info)
                | checkArgs (sp :: sps, es :: ess, revL, revR) =
                    let
                      val (l, r, s) = check sp
                    in
                      if s <> es then
                        raise Signature.LogicError
                          ("UniversalAlgebra.verifyCcProof: congruence argument sort mismatch for \""
                           ^ #name info ^ "\"")
                      else
                        checkArgs (sps, ess, l :: revL, r :: revR)
                    end
                | checkArgs _ =
                    raise Signature.LogicError
                      ("UniversalAlgebra.verifyCcProof: congruence arity mismatch for \""
                       ^ #name info ^ "\"")
            in
              checkArgs (subPfs, expSorts, [], [])
            end

      val (lhs, rhs, _) = check pf
      val () = Term.validate (sig0, lhs)
      val () = Term.validate (sig0, rhs)
    in
      (lhs, rhs)
    end

  (* ---- Independent O(|pf|) Birkhoff (1935) Equational Proof Checker ---- *)

  fun verifyBirkhoffProof (sig0 : Signature.t,
                           axioms : (string * Term.equation) list,
                           pf : birkhoff_proof) : Term.equation =
    let
      val axMap =
        List.foldl
          (fn ((name, eq), acc) =>
             let
               val prev =
                 case avlLookup String.compare (acc, name) of
                   SOME eqs => eqs
                 | NONE => []
             in
               avlInsert String.compare (acc, name, eq :: prev)
             end)
          Empty
          axioms

      fun validateSubst (sub : Term.subst) : unit =
        List.app
          (fn (v, tm) =>
             let
               val sV = #sort v
               val _ = Signature.sortName (sig0, sV)
               val sTm = Term.sortOf (sig0, tm)
             in
               if sV = sTm then ()
               else
                 raise Signature.LogicError
                   ("UniversalAlgebra.verifyBirkhoffProof: ill-sorted substitution for variable \""
                    ^ #name v ^ "\"")
             end)
          (Term.substToList sub)

      fun check (node : birkhoff_proof) : Term.t * Term.t * Signature.sort_id =
        case node of
          BRefl t =>
            let
              val s = Term.sortOf (sig0, t)
            in
              (t, t, s)
            end
        | BAxiom (name, (lhs, rhs)) =>
            let
              val found =
                case avlLookup String.compare (axMap, name) of
                  NONE => false
                | SOME eqs =>
                    List.exists
                      (fn (axL, axR) => Term.equal (lhs, axL) andalso Term.equal (rhs, axR))
                      eqs
            in
              if not found then
                raise Signature.LogicError
                  ("UniversalAlgebra.verifyBirkhoffProof: unknown or mismatched axiom \"" ^ name ^ "\"")
              else
                let
                  val sL = Term.sortOf (sig0, lhs)
                  val sR = Term.sortOf (sig0, rhs)
                in
                  if sL <> sR then
                    raise Signature.LogicError
                      ("UniversalAlgebra.verifyBirkhoffProof: axiom \"" ^ name ^ "\" sorts differ")
                  else
                    (lhs, rhs, sL)
                end
            end
        | BSym sub =>
            let
              val (l, r, s) = check sub
            in
              (r, l, s)
            end
        | BTrans (p1, p2) =>
            let
              val (l1, r1, s1) = check p1
              val (l2, r2, s2) = check p2
            in
              if s1 <> s2 orelse not (Term.equal (r1, l2)) then
                raise Signature.LogicError
                  "UniversalAlgebra.verifyBirkhoffProof: transitivity middle terms do not match"
              else
                (l1, r2, s1)
            end
        | BCong (sym, subPfs) =>
            let
              val info = Signature.symbolInfo (sig0, sym)
              val expSorts = #argSorts info
              fun checkArgs ([], [], revL, revR) =
                    (Term.App (sym, List.rev revL), Term.App (sym, List.rev revR), #resultSort info)
                | checkArgs (sp :: sps, es :: ess, revL, revR) =
                    let
                      val (l, r, s) = check sp
                    in
                      if s <> es then
                        raise Signature.LogicError
                          ("UniversalAlgebra.verifyBirkhoffProof: congruence argument sort mismatch for \""
                           ^ #name info ^ "\"")
                      else
                        checkArgs (sps, ess, l :: revL, r :: revR)
                    end
                | checkArgs _ =
                    raise Signature.LogicError
                      ("UniversalAlgebra.verifyBirkhoffProof: congruence arity mismatch for \""
                       ^ #name info ^ "\"")
            in
              checkArgs (subPfs, expSorts, [], [])
            end
        | BSubst (sub, inner) =>
            let
              val () = validateSubst sub
              val (l, r, s) = check inner
              val l' = Term.applySubst (sub, l)
              val r' = Term.applySubst (sub, r)
            in
              (l', r', s)
            end

      val (lhs, rhs, _) = check pf
      val () = Term.validate (sig0, lhs)
      val () = Term.validate (sig0, rhs)
    in
      (lhs, rhs)
    end
end
