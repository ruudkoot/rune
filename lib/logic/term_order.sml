(* Reduction and simplification orders over first-order terms: Lexicographic
   Path Order (LPO), Knuth-Bendix Order (KBO) with weight-admissibility
   checking, and Multiset Path Order (MPO) (docs/plans/lib/logic.md, M5). *)

(* Implements: TERM_ORDER *)
structure TermOrder :> TERM_ORDER =
struct
  type precedence = Signature.symbol_id list

  type kbo_weights = {
    varWeight : int,
    symbolWeights : (Signature.symbol_id * int) list,
    defaultWeight : int
  }

  datatype order_spec =
      Lpo of precedence
    | Kbo of {precedence : precedence, weights : kbo_weights}
    | Mpo of precedence

  datatype order_rel =
      Greater
    | Less
    | Equal
    | Incomparable

  datatype orient_result =
      OrientLR
    | OrientRL
    | Unorientable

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
         | EQUAL => Node (h, l, key, value, r))

  fun avlFoldr (f : 'k * 'v * 'a -> 'a) (acc : 'a) (tree : ('k, 'v) avl) : 'a =
    case tree of
      Empty => acc
    | Node (_, l, k, v, r) =>
        let
          val accR = avlFoldr f acc r
          val accM = f (k, v, accR)
        in
          avlFoldr f accM l
        end

  (* ---- Precedence & Admissibility Validation ---- *)

  fun buildPrecedenceMap (sig0 : Signature.t, prec : precedence) : (Signature.symbol_id, int) avl =
    let
      fun go ([], _, acc) = acc
        | go (sym :: rest, rank, acc) =
            let
              val _ = Signature.symbolInfo (sig0, sym)
            in
              case avlLookup Signature.compareSymbol (acc, sym) of
                SOME _ =>
                  raise Signature.LogicError
                    "TermOrder.validateOrder: duplicate symbol in precedence"
              | NONE =>
                  go (rest, rank + 1, avlInsert Signature.compareSymbol (acc, sym, rank))
            end
    in
      go (prec, 0, Empty)
    end

  fun precGreater (ranks : (Signature.symbol_id, int) avl,
                   f : Signature.symbol_id,
                   g : Signature.symbol_id) : bool =
    if f = g then false
    else
      case (avlLookup Signature.compareSymbol (ranks, f),
            avlLookup Signature.compareSymbol (ranks, g)) of
        (SOME rf, SOME rg) => rf < rg
      | _ => false

  fun buildKboWeightMap (sig0 : Signature.t,
                         ranks : (Signature.symbol_id, int) avl,
                         {varWeight, symbolWeights, defaultWeight} : kbo_weights)
        : (Signature.symbol_id, int) avl =
    let
      val () =
        if varWeight <= 0 then
          raise Signature.LogicError
            "TermOrder.validateOrder: KBO varWeight must be strictly positive"
        else ()
      val () =
        if defaultWeight < 0 then
          raise Signature.LogicError
            "TermOrder.validateOrder: KBO defaultWeight must be non-negative"
        else ()

      fun addWeights ([], acc) = acc
        | addWeights ((sym, w) :: rest, acc) =
            let
              val _ = Signature.symbolInfo (sig0, sym)
              val () =
                if w < 0 then
                  raise Signature.LogicError
                    "TermOrder.validateOrder: KBO symbol weight must be non-negative"
                else ()
            in
              case avlLookup Signature.compareSymbol (acc, sym) of
                SOME _ =>
                  raise Signature.LogicError
                    "TermOrder.validateOrder: duplicate symbol in KBO symbolWeights"
              | NONE =>
                  addWeights (rest, avlInsert Signature.compareSymbol (acc, sym, w))
            end

      val wMap = addWeights (symbolWeights, Empty)
      fun weightOf sym =
        case avlLookup Signature.compareSymbol (wMap, sym) of
          SOME w => w
        | NONE => defaultWeight

      val allSyms = Signature.symbols sig0
      fun checkSym (sym : Signature.symbol_id) : unit =
        let
          val ar = Signature.arity (sig0, sym)
          val w = weightOf sym
        in
          if ar = 0 then
            if w < varWeight then
              raise Signature.LogicError
                "TermOrder.validateOrder: KBO nullary constant weight must be >= varWeight"
            else ()
          else if ar = 1 andalso w = 0 then
            let
              val isMaximal =
                List.all (fn g => g = sym orelse precGreater (ranks, sym, g)) allSyms
            in
              if isMaximal then ()
              else
                raise Signature.LogicError
                  "TermOrder.validateOrder: KBO unary weight-0 symbol must be strictly maximal in precedence"
            end
          else ()
        end
      val () = List.app checkSym allSyms
    in
      wMap
    end

  fun defaultKbo (sig0 : Signature.t) : order_spec =
    Kbo {
      precedence = Signature.symbols sig0,
      weights = {
        varWeight = 1,
        symbolWeights = [],
        defaultWeight = 1
      }
    }

  fun defaultLpo (sig0 : Signature.t) : order_spec =
    Lpo (Signature.symbols sig0)

  fun validateOrder (sig0 : Signature.t, ord : order_spec) : unit =
    case ord of
      Lpo prec => ignore (buildPrecedenceMap (sig0, prec))
    | Mpo prec => ignore (buildPrecedenceMap (sig0, prec))
    | Kbo {precedence, weights} =>
        let
          val ranks = buildPrecedenceMap (sig0, precedence)
        in
          ignore (buildKboWeightMap (sig0, ranks, weights))
        end

  (* ---- Term Pair Comparison Helper for Memoization ---- *)

  fun compareTermPair ((s1, t1) : Term.t * Term.t, (s2, t2) : Term.t * Term.t) : order =
    case Term.compare (s1, s2) of
      EQUAL => Term.compare (t1, t2)
    | ord => ord

  (* ---- Lexicographic Path Order (LPO, Baader & Nipkow Def. 5.4.12) ---- *)

  fun gtLpoWithRanks (ranks : (Signature.symbol_id, int) avl, s0 : Term.t, t0 : Term.t) : bool =
    let
      val memo : (Term.t * Term.t, bool) avl ref = ref Empty

      fun gt (s : Term.t, t : Term.t) : bool =
        case s of
          Term.Var _ => false
        | Term.App (f, ss) =>
            (case t of
               Term.Var x => Term.occurs (x, s)
             | Term.App (g, ts) =>
                 if Term.equal (s, t) then false
                 else
                   case avlLookup compareTermPair (!memo, (s, t)) of
                     SOME ans => ans
                   | NONE =>
                       let
                         (* LPO2a: some si >=_lpo t *)
                         val lpo2a =
                           List.exists (fn si => Term.equal (si, t) orelse gt (si, t)) ss
                         val ans =
                           if lpo2a then true
                           else if precGreater (ranks, f, g) then
                             (* LPO2b: f >_prec g and all s >_lpo tj *)
                             List.all (fn tj => gt (s, tj)) ts
                           else if f = g then
                             (* LPO2c: f = g, lex(ss, ts), and s >_lpo tj for tail tj *)
                             gtLex (s, ss, ts)
                           else
                             false
                       in
                         memo := avlInsert compareTermPair (!memo, (s, t), ans);
                         ans
                       end)

      and gtLex (_ : Term.t, [], []) = false
        | gtLex (s, si :: sRest, ti :: tRest) =
            if Term.equal (si, ti) then gtLex (s, sRest, tRest)
            else if gt (si, ti) then List.all (fn tj => gt (s, tj)) tRest
            else false
        | gtLex _ = false
    in
      gt (s0, t0)
    end

  (* ---- Multiset Path Order (MPO, Dershowitz-Manna Multiset Extension) ---- *)

  fun removeOneTerm (x : Term.t, ys : Term.t list) : Term.t list option =
    let
      fun go ([], _) = NONE
        | go (y :: rest, revPre) =
            if Term.equal (x, y) then SOME (List.revAppend (revPre, rest))
            else go (rest, y :: revPre)
    in
      go (ys, [])
    end

  fun multisetDiff (ms : Term.t list, ns : Term.t list) : Term.t list * Term.t list =
    let
      fun go ([], nRem, revM) = (List.rev revM, nRem)
        | go (m :: mRest, nRem, revM) =
            (case removeOneTerm (m, nRem) of
               SOME nRem' => go (mRest, nRem', revM)
             | NONE => go (mRest, nRem, m :: revM))
    in
      go (ms, ns, [])
    end

  fun gtMpoWithRanks (ranks : (Signature.symbol_id, int) avl, s0 : Term.t, t0 : Term.t) : bool =
    let
      val memo : (Term.t * Term.t, bool) avl ref = ref Empty

      fun gt (s : Term.t, t : Term.t) : bool =
        case s of
          Term.Var _ => false
        | Term.App (f, ss) =>
            (case t of
               Term.Var x => Term.occurs (x, s)
             | Term.App (g, ts) =>
                 if Term.equal (s, t) then false
                 else
                   case avlLookup compareTermPair (!memo, (s, t)) of
                     SOME ans => ans
                   | NONE =>
                       let
                         (* MPO2a: some si >=_mpo t *)
                         val mpo2a =
                           List.exists (fn si => Term.equal (si, t) orelse gt (si, t)) ss
                         val ans =
                           if mpo2a then true
                           else if precGreater (ranks, f, g) then
                             (* MPO2b: f >_prec g and all s >_mpo tj *)
                             List.all (fn tj => gt (s, tj)) ts
                           else if f = g then
                             (* MPO2c: f = g and Dershowitz-Manna ss >_mpo^mul ts *)
                             gtMul (ss, ts)
                           else
                             false
                       in
                         memo := avlInsert compareTermPair (!memo, (s, t), ans);
                         ans
                       end)

      and gtMul (ms : Term.t list, ns : Term.t list) : bool =
        let
          val (mDiff, nDiff) = multisetDiff (ms, ns)
        in
          case mDiff of
            [] => false
          | _ =>
              List.all
                (fn y => List.exists (fn x => gt (x, y)) mDiff)
                nDiff
        end
    in
      gt (s0, t0)
    end

  (* ---- Knuth-Bendix Order (KBO, Baader & Nipkow Def. 5.4.7) ---- *)

  fun gtKboWithMaps (ranks : (Signature.symbol_id, int) avl,
                     wMap : (Signature.symbol_id, int) avl,
                     varWeight : int,
                     defaultWeight : int,
                     s0 : Term.t,
                     t0 : Term.t) : bool =
    let
      val w0Big = IntInf.fromInt varWeight

      fun weightOf (sym : Signature.symbol_id) : int =
        case avlLookup Signature.compareSymbol (wMap, sym) of
          SOME w => w
        | NONE => defaultWeight

      fun addVarCount (v : Term.var, delta : int, counts : (Term.var, int) avl)
            : (Term.var, int) avl =
        let
          val prev =
            case avlLookup Term.compareVar (counts, v) of
              SOME c => c
            | NONE => 0
        in
          avlInsert Term.compareVar (counts, v, prev + delta)
        end

      fun analyze (tm : Term.t, sign : int, wAcc : IntInf.int, counts : (Term.var, int) avl)
            : IntInf.int * (Term.var, int) avl =
        case tm of
          Term.Var v =>
            (IntInf.+ (wAcc, if sign > 0 then w0Big else IntInf.~ w0Big),
             addVarCount (v, sign, counts))
        | Term.App (f, args) =>
            let
              val wf = IntInf.fromInt (weightOf f)
              val w1 = IntInf.+ (wAcc, if sign > 0 then wf else IntInf.~ wf)
            in
              List.foldl
                (fn (a, (wa, cs)) => analyze (a, sign, wa, cs))
                (w1, counts)
                args
            end

      fun allNonNeg (counts : (Term.var, int) avl) : bool =
        avlFoldr (fn (_, c, ok) => ok andalso c >= 0) true counts

      fun isUnaryZeroPower (s : Term.t, t : Term.t) : bool =
        case s of
          Term.App (f, [arg]) =>
            if weightOf f = 0 then
              Term.equal (arg, t) orelse isUnaryZeroPower (arg, t)
            else false
        | _ => false

      fun gt (s : Term.t, t : Term.t) : bool =
        if Term.equal (s, t) then false
        else
          let
            val (wS, cS) = analyze (s, 1, IntInf.fromInt 0, Empty)
            val (wDiff, cDiff) = analyze (t, ~1, wS, cS)
          in
            if not (allNonNeg cDiff) then false
            else if IntInf.> (wDiff, IntInf.fromInt 0) then true
            else if IntInf.< (wDiff, IntInf.fromInt 0) then false
            else
              (* w(s) = w(t) and |s|_x >= |t|_x for all x *)
              if isUnaryZeroPower (s, t) then true
              else
                case (s, t) of
                  (Term.App (f, ss), Term.App (g, ts)) =>
                    if precGreater (ranks, f, g) then true
                    else if f = g then gtLex (ss, ts)
                    else false
                | _ => false
          end

      and gtLex ([], []) = false
        | gtLex (si :: sRest, ti :: tRest) =
            if Term.equal (si, ti) then gtLex (sRest, tRest)
            else gt (si, ti)
        | gtLex _ = false
    in
      gt (s0, t0)
    end

  (* ---- Public Comparison & Orientation API ---- *)

  fun compare (sig0 : Signature.t, ord : order_spec, s : Term.t, t : Term.t) : order_rel =
    let
      val () = Term.validate (sig0, s)
      val () = Term.validate (sig0, t)
    in
      case ord of
        Lpo prec =>
          let
            val ranks = buildPrecedenceMap (sig0, prec)
          in
            if Term.equal (s, t) then Equal
            else if gtLpoWithRanks (ranks, s, t) then Greater
            else if gtLpoWithRanks (ranks, t, s) then Less
            else Incomparable
          end
      | Mpo prec =>
          let
            val ranks = buildPrecedenceMap (sig0, prec)
          in
            if Term.equal (s, t) then Equal
            else if gtMpoWithRanks (ranks, s, t) then Greater
            else if gtMpoWithRanks (ranks, t, s) then Less
            else Incomparable
          end
      | Kbo {precedence, weights} =>
          let
            val ranks = buildPrecedenceMap (sig0, precedence)
            val wMap = buildKboWeightMap (sig0, ranks, weights)
            val w0 = #varWeight weights
            val defW = #defaultWeight weights
          in
            if Term.equal (s, t) then Equal
            else if gtKboWithMaps (ranks, wMap, w0, defW, s, t) then Greater
            else if gtKboWithMaps (ranks, wMap, w0, defW, t, s) then Less
            else Incomparable
          end
    end

  fun greater (sig0 : Signature.t, ord : order_spec, s : Term.t, t : Term.t) : bool =
    case compare (sig0, ord, s, t) of
      Greater => true
    | _ => false

  fun orient (sig0 : Signature.t, ord : order_spec, (s, t) : Term.equation) : orient_result =
    case compare (sig0, ord, s, t) of
      Greater => OrientLR
    | Less => OrientRL
    | Equal => Unorientable
    | Incomparable => Unorientable
end
