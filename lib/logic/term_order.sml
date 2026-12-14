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

  structure SymMap = LogicMaps.SymMap
  structure VarMap = LogicMaps.VarMap

  (* ---- Precedence & Admissibility Validation ---- *)

  fun buildPrecedenceMap (sig0 : Signature.t, prec : precedence) : int SymMap.map =
    let
      fun go ([], _, acc) = acc
        | go (sym :: rest, rank, acc) =
            let
              val _ = Signature.symbolInfo (sig0, sym)
            in
              if SymMap.member (acc, sym) then
                raise Signature.LogicError
                  "TermOrder.validateOrder: duplicate symbol in precedence"
              else
                go (rest, rank + 1, SymMap.insert (acc, sym, rank))
            end
    in
      go (prec, 0, SymMap.empty)
    end

  fun precGreater (ranks : int SymMap.map,
                   f : Signature.symbol_id,
                   g : Signature.symbol_id) : bool =
    if f = g then false
    else
      case (SymMap.find (ranks, f), SymMap.find (ranks, g)) of
        (SOME rf, SOME rg) => rf < rg
      | _ => false

  fun buildKboWeightMap (sig0 : Signature.t,
                         ranks : int SymMap.map,
                         {varWeight, symbolWeights, defaultWeight} : kbo_weights)
        : int SymMap.map =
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
              if SymMap.member (acc, sym) then
                raise Signature.LogicError
                  "TermOrder.validateOrder: duplicate symbol in KBO symbolWeights"
              else
                addWeights (rest, SymMap.insert (acc, sym, w))
            end

      val wMap = addWeights (symbolWeights, SymMap.empty)
      fun weightOf sym =
        case SymMap.find (wMap, sym) of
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

  structure TermPairMap = OrdMapFn (struct type ord_key = Term.t * Term.t val compare = compareTermPair end)

  (* ---- Lexicographic Path Order (LPO, Baader & Nipkow Def. 5.4.12) ---- *)

  fun gtLpoWithRanks (ranks : int SymMap.map, s0 : Term.t, t0 : Term.t) : bool =
    let
      val memo : bool TermPairMap.map ref = ref TermPairMap.empty

      fun gt (s : Term.t, t : Term.t) : bool =
        case s of
          Term.Var _ => false
        | Term.App (f, ss) =>
            (case t of
               Term.Var x => Term.occurs (x, s)
             | Term.App (g, ts) =>
                 if Term.equal (s, t) then false
                 else
                   case TermPairMap.find (!memo, (s, t)) of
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
                         memo := TermPairMap.insert (!memo, (s, t), ans);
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

  fun gtMpoWithRanks (ranks : int SymMap.map, s0 : Term.t, t0 : Term.t) : bool =
    let
      val memo : bool TermPairMap.map ref = ref TermPairMap.empty

      fun gt (s : Term.t, t : Term.t) : bool =
        case s of
          Term.Var _ => false
        | Term.App (f, ss) =>
            (case t of
               Term.Var x => Term.occurs (x, s)
             | Term.App (g, ts) =>
                 if Term.equal (s, t) then false
                 else
                   case TermPairMap.find (!memo, (s, t)) of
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
                         memo := TermPairMap.insert (!memo, (s, t), ans);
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

  fun gtKboWithMaps (ranks : int SymMap.map,
                     wMap : int SymMap.map,
                     varWeight : int,
                     defaultWeight : int,
                     s0 : Term.t,
                     t0 : Term.t) : bool =
    let
      val w0Big = IntInf.fromInt varWeight

      fun weightOf (sym : Signature.symbol_id) : int =
        case SymMap.find (wMap, sym) of
          SOME w => w
        | NONE => defaultWeight

      fun addVarCount (v : Term.var, delta : int, counts : int VarMap.map)
            : int VarMap.map =
        let
          val prev =
            case VarMap.find (counts, v) of
              SOME c => c
            | NONE => 0
        in
          VarMap.insert (counts, v, prev + delta)
        end

      fun analyze (tm : Term.t, sign : int, wAcc : IntInf.int, counts : int VarMap.map)
            : IntInf.int * int VarMap.map =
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

      fun allNonNeg (counts : int VarMap.map) : bool =
        VarMap.foldr (fn (c, ok) => ok andalso c >= 0) true counts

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
            val (wS, cS) = analyze (s, 1, IntInf.fromInt 0, VarMap.empty)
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
