(* Ring of symmetric functions over any commutative `RingCtx.ring_ctx` in all
   five classical bases (`Schur`, `Elem`, `Homog`, `Power`, `Mono`), with exact
   basis transitions, Hall inner product, Littlewood-Richardson rule, skew Schur
   functions, plethysm, Frobenius characteristic map, and polynomial evaluation. *)

structure SymFn :> SYM_FN =
struct
  type partition = int list

  datatype basis =
      Schur
    | Elem
    | Homog
    | Power
    | Mono

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1

  (* ---- Partition utilities and canonical ordering ---- *)

  fun partWeight (p : partition) : int =
    List.foldl (op +) 0 p

  fun validatePart (oper : string, p : partition) : int =
    let
      fun go ([], _, acc) = acc
        | go (x :: xs, prevOpt, acc) =
            if x <= 0 then
              MathError.raiseError (MathError.Domain, oper, "partition parts must be > 0")
            else
              case prevOpt of
                SOME prev =>
                  if x > prev then
                    MathError.raiseError
                      (MathError.Domain, oper, "partition parts must be weakly decreasing")
                  else go (xs, SOME x, acc + x)
              | NONE => go (xs, SOME x, acc + x)
    in
      go (p, NONE, 0)
    end

  fun requireCommutative (oper : string, ctx : 'a RingCtx.ring_ctx) : unit =
    if #isCommutative ctx then ()
    else MathError.raiseError (MathError.Domain, oper, "ring context must be commutative")

  (* Order by ascending weight, then descending lexicographic (linear extension of dominance). *)
  fun cmpDescLex ([], []) = EQUAL
    | cmpDescLex ([], _) = GREATER
    | cmpDescLex (_, []) = LESS
    | cmpDescLex (a :: sa, b :: sb) =
        if a > b then LESS
        else if a < b then GREATER
        else cmpDescLex (sa, sb)

  fun comparePart (p : partition, q : partition) : order =
    case Int.compare (partWeight p, partWeight q) of
      EQUAL => cmpDescLex (p, q)
    | ord => ord

  structure PartMap = OrdMapFn (struct
    type ord_key = partition
    val compare = comparePart
  end)

  structure WordMap = OrdMapFn (struct
    type ord_key = word
    val compare = Word.compare
  end)

  datatype 'a t = SF of {
    basis : basis,
    terms : 'a PartMap.map
  }

  (* ---- Canonical map helpers ---- *)

  fun mapAddTerm (ctx : 'a RingCtx.ring_ctx) (m : 'a PartMap.map, p : partition, c : 'a) : 'a PartMap.map =
    if #isZero ctx c then m
    else
      case PartMap.find (m, p) of
        NONE => PartMap.insert (m, p, c)
      | SOME old =>
          let
            val s = #add ctx (old, c)
          in
            if #isZero ctx s then PartMap.remove (m, p)
            else PartMap.insert (m, p, s)
          end

  fun intMapAdd (m : IntInf.int PartMap.map, p : partition, c : IntInf.int) : IntInf.int PartMap.map =
    if c = zeroI then m
    else
      case PartMap.find (m, p) of
        NONE => PartMap.insert (m, p, c)
      | SOME old =>
          let
            val s = IntInf.+ (old, c)
          in
            if s = zeroI then PartMap.remove (m, p)
            else PartMap.insert (m, p, s)
          end

  fun insertDesc (x : int, []) : int list = [x]
    | insertDesc (x, y :: ys) = if x >= y then x :: y :: ys else y :: insertDesc (x, ys)

  fun mergePartsDesc (p : partition, q : partition) : partition =
    case (p, q) of
      ([], ys) => ys
    | (xs, []) => xs
    | (x :: xs, y :: ys) =>
        if x >= y then x :: mergePartsDesc (xs, y :: ys)
        else y :: mergePartsDesc (x :: xs, ys)

  fun allPartitionsDesc (oper : string, n : int) : partition list =
    if n < 0 then []
    else if n = 0 then [[]]
    else if n > 26 then
      MathError.raiseError
        (MathError.Budget, oper,
         "partition table for degree " ^ Int.toString n ^ " exceeds budget")
    else
      let
        fun dfs (0, _, revCur, acc) = List.rev revCur :: acc
          | dfs (rem, maxP, revCur, acc) =
              let
                val hi = Int.min (rem, maxP)
                fun loop (p, a) =
                  if p < 1 then a
                  else loop (p - 1, dfs (rem - p, p, p :: revCur, a))
              in
                loop (hi, acc)
              end
      in
        List.rev (dfs (n, n, [], []))
      end

  (* ---- Construction and inspection ---- *)

  fun zero (b : basis) : 'a t = SF {basis = b, terms = PartMap.empty}

  fun one (ctx : 'a RingCtx.ring_ctx) (b : basis) : 'a t =
    let
      val c = #one ctx
    in
      if #isZero ctx c then zero b
      else SF {basis = b, terms = PartMap.singleton ([], c)}
    end

  fun const (ctx : 'a RingCtx.ring_ctx) (b : basis, c : 'a) : 'a t =
    if #isZero ctx c then zero b
    else SF {basis = b, terms = PartMap.singleton ([], c)}

  fun basisElem (ctx : 'a RingCtx.ring_ctx) (b : basis, lambda : partition) : 'a t =
    let
      val _ = validatePart ("SymFn.basisElem", lambda)
      val c = #one ctx
    in
      if #isZero ctx c then zero b
      else SF {basis = b, terms = PartMap.singleton (lambda, c)}
    end

  fun fromTerms (ctx : 'a RingCtx.ring_ctx) (b : basis, terms : (partition * 'a) list) : 'a t =
    let
      val m =
        List.foldl
          (fn ((p, c), acc) =>
            let
              val _ = validatePart ("SymFn.fromTerms", p)
            in
              mapAddTerm ctx (acc, p, c)
            end)
          PartMap.empty
          terms
    in
      SF {basis = b, terms = m}
    end

  fun toTerms (SF {terms, ...}) : (partition * 'a) list = PartMap.toList terms
  fun basisOf (SF {basis, ...}) : basis = basis
  fun isZero (SF {terms, ...}) : bool = PartMap.isEmpty terms

  fun degree (SF {terms, ...}) : int =
    case PartMap.lasti terms of
      NONE => ~1
    | SOME (p, _) => partWeight p

  fun isHomogeneous (SF {terms, ...}) : bool =
    case (PartMap.firsti terms, PartMap.lasti terms) of
      (NONE, _) => true
    | (SOME (pFirst, _), SOME (pLast, _)) => partWeight pFirst = partWeight pLast
    | _ => true

  fun coeff (ctx : 'a RingCtx.ring_ctx) (SF {terms, ...}, lambda : partition) : 'a =
    let
      val _ = validatePart ("SymFn.coeff", lambda)
    in
      case PartMap.find (terms, lambda) of
        SOME c => c
      | NONE => #zero ctx
    end

  fun basisPrefix b =
    case b of
      Schur => "s"
    | Elem => "e"
    | Homog => "h"
    | Power => "p"
    | Mono => "m"

  fun partToString (p : partition) : string =
    "[" ^ String.concatWith "," (List.map Int.toString p) ^ "]"

  fun toString (ctx : 'a RingCtx.ring_ctx) (SF {basis, terms}) : string =
    let
      val kvs = PartMap.toList terms
      val pref = basisPrefix basis
    in
      if List.null kvs then "0"
      else
        String.concatWith " + "
          (List.map (fn (p, c) =>
            "(" ^ #toString ctx c ^ ")*" ^ pref ^ "_" ^ partToString p) kvs)
    end

  (* ---- Combinatorial kernels: Pieri, Kostka, Jacobi-Trudi, Murnaghan-Nakayama, LR ---- *)

  fun partContained (mu : partition, lambda : partition) : bool =
    case (mu, lambda) of
      ([], _) => true
    | (_ :: _, []) => false
    | (m :: ms, l :: ls) => m <= l andalso partContained (ms, ls)

  (* Add all horizontal strips of size k to partition nu; optionally prune by upper bound targetOpt. *)
  fun addHorizStrip (nu : partition, k : int, targetOpt : partition option) : partition list =
    if k = 0 then [nu]
    else
      let
        (* Row 0 can grow arbitrarily (up to target_0 if bounded);
           Row i > 0 can grow at most to nu_{i-1} (horizontal strip condition: lambda_i <= nu_{i-1}). *)
        fun go (rem : int, prevOldOpt : int option, restOld : partition, restTgt : partition option, revNew : int list, acc : partition list) : partition list =
          if rem = 0 then
            let
              val full = List.revAppend (revNew, restOld)
            in
              full :: acc
            end
          else
            let
              val (curOld, nextOld) =
                case restOld of
                  [] => (0, [])
                | x :: xs => (x, xs)
              val (tgtCapOpt, nextTgt) =
                case restTgt of
                  NONE => (NONE, NONE)
                | SOME [] => (SOME 0, SOME [])
                | SOME (t :: ts) => (SOME t, SOME ts)
              val maxNewByStrip =
                case prevOldOpt of
                  NONE => curOld + rem
                | SOME pOld => Int.min (pOld, curOld + rem)
              val maxNew =
                case tgtCapOpt of
                  NONE => maxNewByStrip
                | SOME t => Int.min (maxNewByStrip, t)
              val maxAdd = maxNew - curOld
            in
              if maxAdd < 0 then acc
              else if List.null restOld andalso maxAdd = 0 then acc
              else
                let
                  fun loopAdd (a, out) =
                    if a < 0 then out
                    else
                      let
                        val newPart = curOld + a
                        val revNew' = if newPart > 0 then newPart :: revNew else revNew
                        val out' =
                          if List.null restOld then
                            (* No more old rows: rem - a must be 0 because a new row beyond this would need prevOld = 0! *)
                            if rem = a then List.rev revNew' :: out else out
                          else
                            go (rem - a, SOME curOld, nextOld, nextTgt, revNew', out)
                      in
                        loopAdd (a - 1, out')
                      end
                in
                  loopAdd (maxAdd, acc)
                end
            end
      in
        go (k, NONE, nu, targetOpt, [], [])
      end

  (* Expand h_mu = sum_lambda K_{lambda, mu} s_lambda via iterated Pieri rule. *)
  fun expandHomogToSchurInt (mu : partition, targetOpt : partition option) : IntInf.int PartMap.map =
    let
      fun step (k : int, cur : IntInf.int PartMap.map) : IntInf.int PartMap.map =
        PartMap.foldli
          (fn (nu, cnt, acc) =>
            let
              val nexts = addHorizStrip (nu, k, targetOpt)
            in
              List.foldl (fn (lam, m) => intMapAdd (m, lam, cnt)) acc nexts
            end)
          PartMap.empty
          cur
    in
      List.foldl step (PartMap.singleton ([], oneI)) mu
    end

  fun kostka (lambda : partition, mu : partition) : IntInf.int =
    let
      val wL = validatePart ("SymFn.kostka", lambda)
      val wM = validatePart ("SymFn.kostka", mu)
    in
      if wL <> wM then zeroI
      else if not (Comb.dominates (lambda, mu)) then zeroI
      else if lambda = mu then oneI
      else
        case lambda of
          [_] => oneI
        | _ =>
            let
              val m = expandHomogToSchurInt (mu, SOME lambda)
            in
              case PartMap.find (m, lambda) of
                SOME v => v
              | NONE => zeroI
            end
    end

  fun zCentralizer (mu : partition) : IntInf.int =
    let
      val _ = validatePart ("SymFn.zCentralizer", mu)
      fun powInt (b : IntInf.int, e : int) : IntInf.int =
        let
          fun go (_, 0, acc) = acc
            | go (x, k, acc) = go (IntInf.* (x, x), k div 2, if k mod 2 = 1 then IntInf.* (acc, x) else acc)
        in
          go (b, e, oneI)
        end
      fun runs ([], curOpt, cnt, acc) =
            (case curOpt of
               NONE => acc
             | SOME k => IntInf.* (acc, IntInf.* (powInt (IntInf.fromInt k, cnt), Comb.factorial cnt)))
        | runs (x :: xs, NONE, _, acc) = runs (xs, SOME x, 1, acc)
        | runs (x :: xs, SOME k, cnt, acc) =
            if x = k then runs (xs, SOME k, cnt + 1, acc)
            else
              let
                val factor = IntInf.* (powInt (IntInf.fromInt k, cnt), Comb.factorial cnt)
              in
                runs (xs, SOME x, 1, IntInf.* (acc, factor))
              end
    in
      runs (mu, NONE, 0, oneI)
    end

  (* Murnaghan-Nakayama via beta-numbers for chi^lambda(mu). *)
  fun characterValue (lambda : partition, mu : partition) : IntInf.int =
    let
      val wL = validatePart ("SymFn.characterValue", lambda)
      val wM = validatePart ("SymFn.characterValue", mu)
    in
      if wL <> wM then zeroI
      else if wL = 0 then oneI
      else
        let
          val lenL = List.length lambda
          val initBeta =
            let
              fun mk (_, [], acc) = List.rev acc
                | mk (i, x :: xs, acc) = mk (i + 1, xs, (x + lenL - 1 - i) :: acc)
            in
              mk (0, lambda, [])
            end
          fun contains (v : int, xs : int list) : bool =
            List.exists (fn y => y = v) xs
          (* Replace oldV with newV (< oldV) in strictly decreasing list, returning (newBeta, height). *)
          fun replaceDown (xs : int list, oldV : int, newV : int) : int list * int =
            let
              fun go ([], _, revAcc, ht) = (List.rev (newV :: revAcc), ht)
                | go (y :: ys, false, revAcc, ht) =
                    if y = oldV then go (ys, true, revAcc, ht)
                    else go (ys, false, y :: revAcc, ht)
                | go (y :: ys, true, revAcc, ht) =
                    if y > newV then go (ys, true, y :: revAcc, ht + 1)
                    else (List.revAppend (revAcc, newV :: y :: ys), ht)
            in
              go (xs, false, [], 0)
            end
          fun mn (beta : int list, parts : int list) : IntInf.int =
            case parts of
              [] => oneI
            | r :: rest =>
                let
                  fun tryEach ([], acc) = acc
                    | tryEach (b :: bs, acc) =
                        let
                          val b' = b - r
                        in
                          if b' < 0 orelse contains (b', beta) then tryEach (bs, acc)
                          else
                            let
                              val (beta', ht) = replaceDown (beta, b, b')
                              val sub = mn (beta', rest)
                              val acc' =
                                if ht mod 2 = 0 then IntInf.+ (acc, sub)
                                else IntInf.- (acc, sub)
                            in
                              tryEach (bs, acc')
                            end
                        end
                in
                  tryEach (beta, zeroI)
                end
        in
          mn (initBeta, mu)
        end
    end

  (* Add all border strips (rim hooks) of size r to partition nu via beta-numbers.
     Returns (newPartition, sign) list. *)
  fun addBorderStrips (nu : partition, r : int) : (partition * int) list =
    let
      val nRows = List.length nu
      val bigL = nRows + r
      val padded = nu @ List.tabulate (r, fn _ => 0)
      val beta =
        let
          fun mk (_, [], acc) = List.rev acc
            | mk (i, x :: xs, acc) = mk (i + 1, xs, (x + bigL - 1 - i) :: acc)
        in
          mk (0, padded, [])
        end
      fun contains (v : int, xs : int list) : bool =
        List.exists (fn y => y = v) xs
      fun replaceUp (xs : int list, oldV : int, newV : int) : int list * int =
        let
          (* Count elements strictly between oldV and newV, insert newV in strictly decreasing order. *)
          fun go ([], inserted, revAcc, ht) =
                (List.rev (if inserted then revAcc else newV :: revAcc), ht)
            | go (y :: ys, inserted, revAcc, ht) =
                if y = oldV then go (ys, inserted, revAcc, ht)
                else if not inserted andalso newV > y then
                  go (y :: ys, true, newV :: revAcc, ht)
                else
                  let
                    val ht' = if y > oldV andalso y < newV then ht + 1 else ht
                  in
                    go (ys, inserted, y :: revAcc, ht')
                  end
        in
          go (xs, false, [], 0)
        end
      fun betaToPart (bs : int list) : partition =
        let
          fun go (_, [], acc) = List.rev acc
            | go (i, b :: rest, acc) =
                let
                  val p = b - (bigL - 1 - i)
                in
                  if p > 0 then go (i + 1, rest, p :: acc)
                  else go (i + 1, rest, acc)
                end
        in
          go (0, bs, [])
        end
      fun tryAll ([], acc) = acc
        | tryAll (b :: bs, acc) =
            let
              val b' = b + r
            in
              if contains (b', beta) then tryAll (bs, acc)
              else
                let
                  val (beta', ht) = replaceUp (beta, b, b')
                  val sign = if ht mod 2 = 0 then 1 else ~1
                in
                  tryAll (bs, (betaToPart beta', sign) :: acc)
                end
            end
    in
      tryAll (beta, [])
    end

  (* Expand p_mu = sum_lambda chi^lambda(mu) s_lambda via border-strip additions. *)
  fun expandPowerToSchurInt (mu : partition) : IntInf.int PartMap.map =
    let
      fun step (r : int, cur : IntInf.int PartMap.map) : IntInf.int PartMap.map =
        PartMap.foldli
          (fn (nu, cnt, acc) =>
            List.foldl
              (fn ((lam, sgn), m) =>
                intMapAdd (m, lam, if sgn > 0 then cnt else IntInf.~ cnt))
              acc
              (addBorderStrips (nu, r)))
          PartMap.empty
          cur
    in
      List.foldl step (PartMap.singleton ([], oneI)) mu
    end

  (* Direct Jacobi-Trudi determinant: s_lambda = det(h_{lambda_i - i + j}) in h-basis.
     Uses row-by-row column-mask DP over exact non-zero entries. *)
  fun jacobiTrudiHomogInt (lambda : partition) : IntInf.int PartMap.map =
    case lambda of
      [] => PartMap.singleton ([], oneI)
    | _ =>
        let
          val m = List.length lambda
          val lamVec = Vector.fromList lambda
          fun countBitsAfter (mask : word, col : int) : int =
            let
              fun go (c, acc) =
                if c >= m then acc
                else
                  let
                    val bit = Word.<< (0w1, Word.fromInt c)
                  in
                    go (c + 1, if Word.andb (mask, bit) <> 0w0 then acc + 1 else acc)
                  end
            in
              go (col + 1, 0)
            end
          fun mulByH (poly : IntInf.int PartMap.map, k : int, neg : bool) : IntInf.int PartMap.map =
            PartMap.foldli
              (fn (p, c, acc) =>
                let
                  val p' = if k = 0 then p else insertDesc (k, p)
                  val c' = if neg then IntInf.~ c else c
                in
                  intMapAdd (acc, p', c')
                end)
              PartMap.empty
              poly
          fun mergePoly (a : IntInf.int PartMap.map, b : IntInf.int PartMap.map) : IntInf.int PartMap.map =
            PartMap.foldli (fn (p, c, acc) => intMapAdd (acc, p, c)) a b
          fun stepRow (i : int, state : IntInf.int PartMap.map WordMap.map) =
            if i >= m then state
            else
              let
                val li = Vector.sub (lamVec, i)
                val nextState =
                  WordMap.foldli
                    (fn (mask, poly, acc) =>
                      let
                        fun loopCol (j, s) =
                          if j >= m then s
                          else
                            let
                              val bit = Word.<< (0w1, Word.fromInt j)
                              val hIdx = li - i + j
                            in
                              if Word.andb (mask, bit) <> 0w0 orelse hIdx < 0 then
                                loopCol (j + 1, s)
                              else
                                let
                                  val invs = countBitsAfter (mask, j)
                                  val contrib = mulByH (poly, hIdx, invs mod 2 = 1)
                                  val mask' = Word.orb (mask, bit)
                                  val s' =
                                    case WordMap.find (s, mask') of
                                      NONE => WordMap.insert (s, mask', contrib)
                                    | SOME old => WordMap.insert (s, mask', mergePoly (old, contrib))
                                in
                                  loopCol (j + 1, s')
                                end
                            end
                      in
                        loopCol (0, acc)
                      end)
                    WordMap.empty
                    state
              in
                stepRow (i + 1, nextState)
              end
          val fullMask = Word.- (Word.<< (0w1, Word.fromInt m), 0w1)
          val finalState = stepRow (0, WordMap.singleton (0w0, PartMap.singleton ([], oneI)))
        in
          case WordMap.find (finalState, fullMask) of
            SOME poly => poly
          | NONE => PartMap.empty
        end

  (* Build full upper-unitriangular Kostka matrix K for partitions of degree n in descending lex order. *)
  fun kostkaMatrix (oper : string, n : int) : partition vector * IntInf.int array array =
    let
      val parts = allPartitionsDesc (oper, n)
      val partVec = Vector.fromList parts
      val m = Vector.length partVec
      val idxMap =
        let
          fun go (_, [], acc) = acc
            | go (i, p :: ps, acc) = go (i + 1, ps, PartMap.insert (acc, p, i))
        in
          go (0, parts, PartMap.empty)
        end
      val kMat = Array.tabulate (m, fn _ => Array.array (m, zeroI))
      val () =
        let
          fun fillCol j =
            if j >= m then ()
            else
              let
                val mu = Vector.sub (partVec, j)
                val schurCol = expandHomogToSchurInt (mu, NONE)
              in
                PartMap.appi
                  (fn (lam, v) =>
                    case PartMap.find (idxMap, lam) of
                      SOME i => Array.update (Array.sub (kMat, i), j, v)
                    | NONE => ())
                  schurCol;
                fillCol (j + 1)
              end
        in
          fillCol 0
        end
    in
      (partVec, kMat)
    end

  (* Littlewood-Richardson product s_mu * s_nu = sum_lambda c^lambda_{mu, nu} s_lambda
     via lattice-word-constrained horizontal strip additions. *)
  fun schurMulPartsInt (mu : partition, nu : partition) : IntInf.int PartMap.map =
    let
      (* Swap so we iterate over the shorter partition nu (fewer horizontal strip steps). *)
      val (base, mult) =
        if List.length nu <= List.length mu then (mu, nu) else (nu, mu)
      (* Prefix-sum bound constraint:
         For strip k (k >= 2), cumulative additions in rows 0..r of strip k must be
         <= cumulative additions in rows 0..(r-1) of strip (k-1).
         For k = 1, no prefix bound (NONE). *)
      fun addLrStrip (curShape : partition, stripSize : int, prevAddPrefixOpt : int vector option)
          : (partition * int vector) list =
        let
          val maxRows =
            case prevAddPrefixOpt of
              NONE => List.length curShape + 1
            | SOME pv => Int.min (List.length curShape + 1, Vector.length pv + 1)
          fun oldAt r =
            if r < List.length curShape then List.nth (curShape, r) else 0
          val oldVec = Vector.tabulate (maxRows, oldAt)
          fun prevPref r =
            case prevAddPrefixOpt of
              NONE => stripSize
            | SOME pv =>
                if r = 0 then 0
                else if r - 1 < Vector.length pv then Vector.sub (pv, r - 1)
                else Vector.sub (pv, Vector.length pv - 1)
          fun dfs (r : int, rem : int, addedSoFar : int, revShape : int list, revPref : int list,
                   acc : (partition * int vector) list) =
            if rem = 0 then
              let
                fun finishRows (idx, rSh, rPf) =
                  if idx >= maxRows then
                    let
                      fun stripZ [] = []
                        | stripZ (0 :: xs) = stripZ xs
                        | stripZ ys = ys
                      val sh = List.rev (stripZ rSh)
                      val pf = Vector.fromList (List.rev rPf)
                    in
                      (sh, pf) :: acc
                    end
                  else
                    finishRows (idx + 1, Vector.sub (oldVec, idx) :: rSh, addedSoFar :: rPf)
              in
                finishRows (r, revShape, revPref)
              end
            else if r >= maxRows then acc
            else
              let
                val curOld = Vector.sub (oldVec, r)
                val maxByStrip =
                  if r = 0 then rem
                  else Int.min (rem, Vector.sub (oldVec, r - 1) - curOld)
                val maxByLattice = prevPref r - addedSoFar
                val hi = Int.min (maxByStrip, maxByLattice)
                fun loopA (a, out) =
                  if a < 0 then out
                  else
                    let
                      val newLen = curOld + a
                      val added' = addedSoFar + a
                    in
                      loopA (a - 1,
                        dfs (r + 1, rem - a, added', newLen :: revShape, added' :: revPref, out))
                    end
              in
                if hi < 0 then acc else loopA (hi, acc)
              end
        in
          dfs (0, stripSize, 0, [], [], [])
        end
      fun dfsSteps ([], curShape, _, acc) = intMapAdd (acc, curShape, oneI)
        | dfsSteps (k :: ks, curShape, prevPrefOpt, acc) =
            let
              val nextStates = addLrStrip (curShape, k, prevPrefOpt)
            in
              List.foldl
                (fn ((sh', pf'), m) => dfsSteps (ks, sh', SOME pf', m))
                acc
                nextStates
            end
    in
      dfsSteps (mult, base, NONE, PartMap.empty)
    end

  (* Skew Schur s_{lambda / mu} = sum_nu c^lambda_{mu, nu} s_nu via top-to-bottom right-to-left
     LR tableau enumeration without fixing nu. *)
  fun skewSchurInt (lambda : partition, mu : partition) : IntInf.int PartMap.map =
    if not (partContained (mu, lambda)) then PartMap.empty
    else
      let
        val nRows = List.length lambda
        val lamVec = Vector.fromList lambda
        val muVec = Vector.tabulate (nRows, fn r => if r < List.length mu then List.nth (mu, r) else 0)
        val totalBoxes = partWeight lambda - partWeight mu
      in
        if totalBoxes = 0 then PartMap.singleton ([], oneI)
        else
          let
            val maxCols = case lambda of [] => 0 | c :: _ => c
            val grid = Array.tabulate (nRows, fn _ => Array.array (maxCols, 0))
            val used = Array.array (nRows + 1, 0)
            fun snapshotContent () : partition =
              let
                fun go (v, acc) =
                  if v <= 0 then acc
                  else
                    let
                      val c = Array.sub (used, v)
                    in
                      if c > 0 then go (v - 1, c :: acc) else go (v - 1, acc)
                    end
              in
                go (nRows, [])
              end
            fun dfs (r : int, c : int, acc : IntInf.int PartMap.map) : IntInf.int PartMap.map =
              if r >= nRows then intMapAdd (acc, snapshotContent (), oneI)
              else if c < Vector.sub (muVec, r) then
                if r + 1 >= nRows then intMapAdd (acc, snapshotContent (), oneI)
                else dfs (r + 1, Vector.sub (lamVec, r + 1) - 1, acc)
              else
                let
                  val rightBound =
                    if c + 1 < Vector.sub (lamVec, r) then Array.sub (Array.sub (grid, r), c + 1)
                    else r + 1
                  val hi = Int.min (r + 1, rightBound)
                  val lo =
                    if r > 0 andalso c >= Vector.sub (muVec, r - 1) andalso c < Vector.sub (lamVec, r - 1) then
                      Array.sub (Array.sub (grid, r - 1), c) + 1
                    else 1
                  fun loopV (v, m) =
                    if v > hi then m
                    else
                      let
                        val uv = Array.sub (used, v)
                        val latticeOk = v = 1 orelse uv < Array.sub (used, v - 1)
                      in
                        if latticeOk then
                          let
                            val () = Array.update (Array.sub (grid, r), c, v)
                            val () = Array.update (used, v, uv + 1)
                            val m' = dfs (r, c - 1, m)
                            val () = Array.update (used, v, uv)
                          in
                            loopV (v + 1, m')
                          end
                        else loopV (v + 1, m)
                      end
                in
                  loopV (lo, acc)
                end
          in
            dfs (0, Vector.sub (lamVec, 0) - 1, PartMap.empty)
          end
      end

  fun lrCoeff (lambda : partition, mu : partition, nu : partition) : IntInf.int =
    let
      val wL = validatePart ("SymFn.lrCoeff", lambda)
      val wM = validatePart ("SymFn.lrCoeff", mu)
      val wN = validatePart ("SymFn.lrCoeff", nu)
    in
      if wL <> wM + wN then zeroI
      else if not (partContained (mu, lambda)) orelse not (partContained (nu, lambda)) then zeroI
      else if wM = 0 then if lambda = nu then oneI else zeroI
      else if wN = 0 then if lambda = mu then oneI else zeroI
      else
        let
          (* Pick the larger of mu, nu as inner shape so the skew diagram lambda / inner is smaller. *)
          val (inner, contentPart) =
            if wM >= wN then (mu, nu) else (nu, mu)
          val nRows = List.length lambda
          val lamVec = Vector.fromList lambda
          val inVec = Vector.tabulate (nRows, fn r => if r < List.length inner then List.nth (inner, r) else 0)
          val maxV = List.length contentPart
          val maxCols = case lambda of [] => 0 | c :: _ => c
          val grid = Array.tabulate (nRows, fn _ => Array.array (maxCols, 0))
          val rem = Array.tabulate (maxV + 1, fn i => if i = 0 then 0 else List.nth (contentPart, i - 1))
          val used = Array.array (maxV + 1, 0)
          fun dfs (r : int, c : int, acc : IntInf.int) : IntInf.int =
            if r >= nRows then IntInf.+ (acc, oneI)
            else if c < Vector.sub (inVec, r) then
              if r + 1 >= nRows then IntInf.+ (acc, oneI)
              else dfs (r + 1, Vector.sub (lamVec, r + 1) - 1, acc)
            else
              let
                val rightBound =
                  if c + 1 < Vector.sub (lamVec, r) then Array.sub (Array.sub (grid, r), c + 1)
                  else maxV
                val hi = Int.min (maxV, Int.min (r + 1, rightBound))
                val lo =
                  if r > 0 andalso c >= Vector.sub (inVec, r - 1) andalso c < Vector.sub (lamVec, r - 1) then
                    Array.sub (Array.sub (grid, r - 1), c) + 1
                  else 1
                fun loopV (v, a) =
                  if v > hi then a
                  else
                    let
                      val rv = Array.sub (rem, v)
                      val uv = Array.sub (used, v)
                      val ok = rv > 0 andalso (v = 1 orelse uv < Array.sub (used, v - 1))
                    in
                      if ok then
                        let
                          val () = Array.update (Array.sub (grid, r), c, v)
                          val () = Array.update (rem, v, rv - 1)
                          val () = Array.update (used, v, uv + 1)
                          val a' = dfs (r, c - 1, a)
                          val () = Array.update (rem, v, rv)
                          val () = Array.update (used, v, uv)
                        in
                          loopV (v + 1, a')
                        end
                      else loopV (v + 1, a)
                    end
              in
                loopV (lo, acc)
              end
        in
          dfs (0, Vector.sub (lamVec, 0) - 1, zeroI)
        end
    end

  (* ---- Group terms by homogeneous degree ---- *)

  fun groupByDegree (terms : 'a PartMap.map) : (int * (partition * 'a) list) list =
    let
      val kvs = PartMap.toList terms
      fun go ([], NONE, acc) = List.rev acc
        | go ([], SOME (d, revBucket), acc) = List.rev ((d, List.rev revBucket) :: acc)
        | go ((p, c) :: rest, NONE, acc) = go (rest, SOME (partWeight p, [(p, c)]), acc)
        | go ((p, c) :: rest, SOME (d, revBucket), acc) =
            let
              val dp = partWeight p
            in
              if dp = d then go (rest, SOME (d, (p, c) :: revBucket), acc)
              else go (rest, SOME (dp, [(p, c)]), (d, List.rev revBucket) :: acc)
            end
    in
      go (kvs, NONE, [])
    end

  (* ---- Exact basis transitions ---- *)

  fun addScaledIntMap (ctx : 'a RingCtx.ring_ctx)
      (coeffA : 'a, intMap : IntInf.int PartMap.map, acc : 'a PartMap.map) : 'a PartMap.map =
    PartMap.foldli
      (fn (p, k, m) =>
        let
          val termC = #mul ctx (coeffA, #fromInt ctx k)
        in
          mapAddTerm ctx (m, p, termC)
        end)
      acc
      intMap

  fun toSchur (ctx : 'a RingCtx.ring_ctx) (f as SF {basis, terms}) : 'a t =
    let
      val () = requireCommutative ("SymFn.toSchur", ctx)
    in
      case basis of
        Schur => f
      | Homog =>
          let
            val out =
              PartMap.foldli
                (fn (mu, c, acc) =>
                  addScaledIntMap ctx (c, expandHomogToSchurInt (mu, NONE), acc))
                PartMap.empty
                terms
          in
            SF {basis = Schur, terms = out}
          end
      | Elem =>
          let
            val out =
              PartMap.foldli
                (fn (mu, c, acc) =>
                  let
                    val hExp = expandHomogToSchurInt (mu, NONE)
                  in
                    PartMap.foldli
                      (fn (lam, k, m) =>
                        mapAddTerm ctx (m, Comb.conjugatePartition lam, #mul ctx (c, #fromInt ctx k)))
                      acc
                      hExp
                  end)
                PartMap.empty
                terms
          in
            SF {basis = Schur, terms = out}
          end
      | Power =>
          let
            val out =
              PartMap.foldli
                (fn (mu, c, acc) =>
                  addScaledIntMap ctx (c, expandPowerToSchurInt mu, acc))
                PartMap.empty
                terms
          in
            SF {basis = Schur, terms = out}
          end
      | Mono =>
          let
            (* Solve a^T K = b^T per homogeneous degree n using upper-unitriangular K. *)
            val groups = groupByDegree terms
            val out =
              List.foldl
                (fn ((n, bucket), acc) =>
                  if n = 0 then
                    List.foldl (fn ((p, c), m) => mapAddTerm ctx (m, p, c)) acc bucket
                  else
                    let
                      val (partVec, kMat) = kostkaMatrix ("SymFn.toSchur", n)
                      val mLen = Vector.length partVec
                      val bMap = List.foldl (fn ((p, c), mp) => PartMap.insert (mp, p, c)) PartMap.empty bucket
                      val aArr = Array.array (mLen, #zero ctx)
                      fun solveJ j =
                        if j >= mLen then ()
                        else
                          let
                            val pj = Vector.sub (partVec, j)
                            val bj = case PartMap.find (bMap, pj) of SOME v => v | NONE => #zero ctx
                            fun subLoop (i, cur) =
                              if i >= j then cur
                              else
                                let
                                  val kij = Array.sub (Array.sub (kMat, i), j)
                                in
                                  if kij = zeroI then subLoop (i + 1, cur)
                                  else
                                    let
                                      val ai = Array.sub (aArr, i)
                                    in
                                      if #isZero ctx ai then subLoop (i + 1, cur)
                                      else
                                        subLoop (i + 1, #sub ctx (cur, #mul ctx (ai, #fromInt ctx kij)))
                                    end
                                end
                          in
                            Array.update (aArr, j, subLoop (0, bj));
                            solveJ (j + 1)
                          end
                      val () = solveJ 0
                      fun collect (i, m) =
                        if i >= mLen then m
                        else collect (i + 1, mapAddTerm ctx (m, Vector.sub (partVec, i), Array.sub (aArr, i)))
                    in
                      collect (0, acc)
                    end)
                PartMap.empty
                groups
          in
            SF {basis = Schur, terms = out}
          end
    end

  fun schurToHomog (ctx : 'a RingCtx.ring_ctx) (terms : 'a PartMap.map) : 'a t =
    let
      val groups = groupByDegree terms
      val out =
        List.foldl
          (fn ((n, bucket), acc) =>
            if n = 0 then
              List.foldl (fn ((p, c), m) => mapAddTerm ctx (m, p, c)) acc bucket
            else if List.all (fn (p, _) => List.length p <= 8) bucket then
              (* Direct Jacobi-Trudi determinant works even for wide shapes of large weight! *)
              List.foldl
                (fn ((lam, c), m) => addScaledIntMap ctx (c, jacobiTrudiHomogInt lam, m))
                acc
                bucket
            else
              (* Back-substitution on K^T for tall shapes: a[i] = sum_{j>=i} K[i][j] c[j]. *)
              let
                val (partVec, kMat) = kostkaMatrix ("SymFn.toHomog", n)
                val mLen = Vector.length partVec
                val aMap = List.foldl (fn ((p, c), mp) => PartMap.insert (mp, p, c)) PartMap.empty bucket
                val cArr = Array.array (mLen, #zero ctx)
                fun solveI i =
                  if i < 0 then ()
                  else
                    let
                      val pi = Vector.sub (partVec, i)
                      val ai = case PartMap.find (aMap, pi) of SOME v => v | NONE => #zero ctx
                      val rowI = Array.sub (kMat, i)
                      fun subLoop (j, cur) =
                        if j >= mLen then cur
                        else
                          let
                            val kij = Array.sub (rowI, j)
                          in
                            if kij = zeroI then subLoop (j + 1, cur)
                            else
                              let
                                val cj = Array.sub (cArr, j)
                              in
                                if #isZero ctx cj then subLoop (j + 1, cur)
                                else subLoop (j + 1, #sub ctx (cur, #mul ctx (#fromInt ctx kij, cj)))
                              end
                          end
                    in
                      Array.update (cArr, i, subLoop (i + 1, ai));
                      solveI (i - 1)
                    end
                val () = solveI (mLen - 1)
                fun collect (i, m) =
                  if i >= mLen then m
                  else collect (i + 1, mapAddTerm ctx (m, Vector.sub (partVec, i), Array.sub (cArr, i)))
              in
                collect (0, acc)
              end)
          PartMap.empty
          groups
    in
      SF {basis = Homog, terms = out}
    end

  fun toHomog (ctx : 'a RingCtx.ring_ctx) (f as SF {basis, ...}) : 'a t =
    let
      val () = requireCommutative ("SymFn.toHomog", ctx)
    in
      case basis of
        Homog => f
      | _ =>
          let
            val SF {terms = sTerms, ...} = toSchur ctx f
          in
            schurToHomog ctx sTerms
          end
    end

  fun toElem (ctx : 'a RingCtx.ring_ctx) (f as SF {basis, ...}) : 'a t =
    let
      val () = requireCommutative ("SymFn.toElem", ctx)
    in
      case basis of
        Elem => f
      | _ =>
          let
            val SF {terms = sTerms, ...} = toSchur ctx f
            val conjTerms =
              PartMap.foldli
                (fn (lam, c, acc) => mapAddTerm ctx (acc, Comb.conjugatePartition lam, c))
                PartMap.empty
                sTerms
            val SF {terms = hTerms, ...} = schurToHomog ctx conjTerms
          in
            SF {basis = Elem, terms = hTerms}
          end
    end

  fun toMono (ctx : 'a RingCtx.ring_ctx) (f as SF {basis, ...}) : 'a t =
    let
      val () = requireCommutative ("SymFn.toMono", ctx)
    in
      case basis of
        Mono => f
      | _ =>
          let
            val SF {terms = sTerms, ...} = toSchur ctx f
            val groups = groupByDegree sTerms
            val out =
              List.foldl
                (fn ((n, bucket), acc) =>
                  if n = 0 then
                    List.foldl (fn ((p, c), m) => mapAddTerm ctx (m, p, c)) acc bucket
                  else
                    let
                      val (partVec, kMat) = kostkaMatrix ("SymFn.toMono", n)
                      val mLen = Vector.length partVec
                      val idxMap =
                        let
                          fun go (i, mp) =
                            if i >= mLen then mp
                            else go (i + 1, PartMap.insert (mp, Vector.sub (partVec, i), i))
                        in
                          go (0, PartMap.empty)
                        end
                      val bArr = Array.array (mLen, #zero ctx)
                      val () =
                        List.app
                          (fn (lam, c) =>
                            case PartMap.find (idxMap, lam) of
                              NONE => ()
                            | SOME i =>
                                let
                                  val rowI = Array.sub (kMat, i)
                                  fun loopJ j =
                                    if j >= mLen then ()
                                    else
                                      let
                                        val kij = Array.sub (rowI, j)
                                      in
                                        if kij <> zeroI then
                                          Array.update (bArr, j,
                                            #add ctx (Array.sub (bArr, j), #mul ctx (c, #fromInt ctx kij)))
                                        else ();
                                        loopJ (j + 1)
                                      end
                                in
                                  loopJ i
                                end)
                          bucket
                      fun collect (j, m) =
                        if j >= mLen then m
                        else collect (j + 1, mapAddTerm ctx (m, Vector.sub (partVec, j), Array.sub (bArr, j)))
                    in
                      collect (0, acc)
                    end)
                PartMap.empty
                groups
          in
            SF {basis = Mono, terms = out}
          end
    end

  fun toPower (ctx : 'a RingCtx.ring_ctx) (f as SF {basis, ...}) : 'a t =
    let
      val () = requireCommutative ("SymFn.toPower", ctx)
    in
      case basis of
        Power => f
      | _ =>
          let
            val SF {terms = sTerms, ...} = toSchur ctx f
            val groups = groupByDegree sTerms
            val out =
              List.foldl
                (fn ((n, bucket), acc) =>
                  if n = 0 then
                    List.foldl (fn ((p, c), m) => mapAddTerm ctx (m, p, c)) acc bucket
                  else
                    let
                      val parts = allPartitionsDesc ("SymFn.toPower", n)
                    in
                      List.foldl
                        (fn (mu, m) =>
                          let
                            val num =
                              List.foldl
                                (fn ((lam, c), s) =>
                                  let
                                    val chi = characterValue (lam, mu)
                                  in
                                    if chi = zeroI then s
                                    else #add ctx (s, #mul ctx (c, #fromInt ctx chi))
                                  end)
                                (#zero ctx)
                                bucket
                          in
                            if #isZero ctx num then m
                            else
                              let
                                val z = zCentralizer mu
                              in
                                case #invOpt ctx (#fromInt ctx z) of
                                  SOME invZ => mapAddTerm ctx (m, mu, #mul ctx (num, invZ))
                                | NONE =>
                                    MathError.raiseError
                                      (MathError.DivByZero, "SymFn.toPower",
                                       "centralizer order z_mu = " ^ IntInf.toString z
                                       ^ " is not invertible in ring " ^ #name ctx)
                              end
                          end)
                        acc
                        parts
                    end)
                PartMap.empty
                groups
          in
            SF {basis = Power, terms = out}
          end
    end

  fun toBasis (ctx : 'a RingCtx.ring_ctx) (b : basis) (f : 'a t) : 'a t =
    case b of
      Schur => toSchur ctx f
    | Elem => toElem ctx f
    | Homog => toHomog ctx f
    | Power => toPower ctx f
    | Mono => toMono ctx f

  fun equal (ctx : 'a RingCtx.ring_ctx) (f as SF {basis = bf, terms = tf}, g as SF {basis = bg, terms = tg}) : bool =
    let
      val () = requireCommutative ("SymFn.equal", ctx)
    in
      if bf = bg then
        PartMap.equal (#equal ctx) (tf, tg)
      else
        let
          val SF {terms = sf, ...} = toSchur ctx f
          val SF {terms = sg, ...} = toSchur ctx g
        in
          PartMap.equal (#equal ctx) (sf, sg)
        end
    end

  (* ---- Arithmetic and omega involution ---- *)

  fun add (ctx : 'a RingCtx.ring_ctx) (f as SF {basis = bf, terms = tf}, g : 'a t) : 'a t =
    let
      val () = requireCommutative ("SymFn.add", ctx)
      val SF {terms = tg, ...} = toBasis ctx bf g
      val merged = PartMap.foldli (fn (p, c, acc) => mapAddTerm ctx (acc, p, c)) tf tg
    in
      SF {basis = bf, terms = merged}
    end

  fun neg (ctx : 'a RingCtx.ring_ctx) (SF {basis, terms}) : 'a t =
    let
      val terms' =
        PartMap.foldli
          (fn (p, c, acc) => mapAddTerm ctx (acc, p, #neg ctx c))
          PartMap.empty
          terms
    in
      SF {basis = basis, terms = terms'}
    end

  fun sub (ctx : 'a RingCtx.ring_ctx) (f : 'a t, g : 'a t) : 'a t =
    add ctx (f, neg ctx g)

  fun scale (ctx : 'a RingCtx.ring_ctx) (c : 'a, SF {basis, terms}) : 'a t =
    if #isZero ctx c then zero basis
    else
      let
        val terms' =
          PartMap.foldli
            (fn (p, v, acc) => mapAddTerm ctx (acc, p, #mul ctx (c, v)))
            PartMap.empty
            terms
      in
        SF {basis = basis, terms = terms'}
      end

  fun mulMultiplicative (ctx : 'a RingCtx.ring_ctx) (b : basis, tf : 'a PartMap.map, tg : 'a PartMap.map) : 'a t =
    let
      val kvsG = PartMap.toList tg
      val out =
        PartMap.foldli
          (fn (pf, cf, acc) =>
            List.foldl
              (fn ((pg, cg), m) =>
                mapAddTerm ctx (m, mergePartsDesc (pf, pg), #mul ctx (cf, cg)))
              acc
              kvsG)
          PartMap.empty
          tf
    in
      SF {basis = b, terms = out}
    end

  fun mulSchurMaps (ctx : 'a RingCtx.ring_ctx) (tf : 'a PartMap.map, tg : 'a PartMap.map) : 'a PartMap.map =
    let
      val kvsG = PartMap.toList tg
    in
      PartMap.foldli
        (fn (mu, cf, acc) =>
          List.foldl
            (fn ((nu, cg), m) =>
              let
                val prodC = #mul ctx (cf, cg)
              in
                if #isZero ctx prodC then m
                else addScaledIntMap ctx (prodC, schurMulPartsInt (mu, nu), m)
              end)
            acc
            kvsG)
        PartMap.empty
        tf
    end

  fun mul (ctx : 'a RingCtx.ring_ctx) (f as SF {basis = bf, terms = tf}, g : 'a t) : 'a t =
    let
      val () = requireCommutative ("SymFn.mul", ctx)
    in
      if isZero f orelse isZero g then zero bf
      else
        case bf of
          Elem =>
            let val SF {terms = tg, ...} = toElem ctx g
            in mulMultiplicative ctx (Elem, tf, tg) end
        | Homog =>
            let val SF {terms = tg, ...} = toHomog ctx g
            in mulMultiplicative ctx (Homog, tf, tg) end
        | Power =>
            let val SF {terms = tg, ...} = toPower ctx g
            in mulMultiplicative ctx (Power, tf, tg) end
        | Schur =>
            let val SF {terms = tg, ...} = toSchur ctx g
            in SF {basis = Schur, terms = mulSchurMaps ctx (tf, tg)} end
        | Mono =>
            let
              val SF {terms = sf, ...} = toSchur ctx f
              val SF {terms = sg, ...} = toSchur ctx g
              val prodS = SF {basis = Schur, terms = mulSchurMaps ctx (sf, sg)}
            in
              toMono ctx prodS
            end
    end

  fun pow (ctx : 'a RingCtx.ring_ctx) (f : 'a t, n : int) : 'a t =
    let
      val () = requireCommutative ("SymFn.pow", ctx)
      val () =
        if n < 0 then
          MathError.raiseError (MathError.Domain, "SymFn.pow", "exponent must be >= 0")
        else ()
      fun go (base, k, acc) =
        if k = 0 then acc
        else
          let
            val acc' = if k mod 2 = 1 then mul ctx (acc, base) else acc
            val base' = if k div 2 > 0 then mul ctx (base, base) else base
          in
            go (base', k div 2, acc')
          end
    in
      go (f, n, one ctx (basisOf f))
    end

  fun omega (ctx : 'a RingCtx.ring_ctx) (f as SF {basis, terms}) : 'a t =
    let
      val () = requireCommutative ("SymFn.omega", ctx)
    in
      case basis of
        Schur =>
          let
            val terms' =
              PartMap.foldli
                (fn (lam, c, acc) => mapAddTerm ctx (acc, Comb.conjugatePartition lam, c))
                PartMap.empty
                terms
          in
            SF {basis = Schur, terms = terms'}
          end
      | Power =>
          let
            val terms' =
              PartMap.foldli
                (fn (mu, c, acc) =>
                  let
                    val exp = partWeight mu - List.length mu
                    val c' = if exp mod 2 = 0 then c else #neg ctx c
                  in
                    mapAddTerm ctx (acc, mu, c')
                  end)
                PartMap.empty
                terms
          in
            SF {basis = Power, terms = terms'}
          end
      | Elem => toElem ctx (SF {basis = Homog, terms = terms})
      | Homog => toHomog ctx (SF {basis = Elem, terms = terms})
      | Mono => toMono ctx (omega ctx (toSchur ctx f))
    end

  (* ---- Skew Schur and Hall inner product ---- *)

  fun skewSchur (ctx : 'a RingCtx.ring_ctx) (lambda : partition, mu : partition) : 'a t =
    let
      val () = requireCommutative ("SymFn.skewSchur", ctx)
      val _ = validatePart ("SymFn.skewSchur", lambda)
      val _ = validatePart ("SymFn.skewSchur", mu)
      val intMap = skewSchurInt (lambda, mu)
      val terms = addScaledIntMap ctx (#one ctx, intMap, PartMap.empty)
    in
      SF {basis = Schur, terms = terms}
    end

  fun innerProduct (ctx : 'a RingCtx.ring_ctx) (f as SF {basis = bf, terms = tf}, g as SF {basis = bg, terms = tg}) : 'a =
    let
      val () = requireCommutative ("SymFn.innerProduct", ctx)
      fun dotUnit (m1 : 'a PartMap.map, m2 : 'a PartMap.map) : 'a =
        PartMap.foldli
          (fn (p, c1, acc) =>
            case PartMap.find (m2, p) of
              NONE => acc
            | SOME c2 => #add ctx (acc, #mul ctx (c1, c2)))
          (#zero ctx)
          m1
    in
      case (bf, bg) of
        (Schur, Schur) => dotUnit (tf, tg)
      | (Homog, Mono) => dotUnit (tf, tg)
      | (Mono, Homog) => dotUnit (tf, tg)
      | (Power, Power) =>
          PartMap.foldli
            (fn (p, c1, acc) =>
              case PartMap.find (tg, p) of
                NONE => acc
              | SOME c2 =>
                  let
                    val z = #fromInt ctx (zCentralizer p)
                  in
                    #add ctx (acc, #mul ctx (z, #mul ctx (c1, c2)))
                  end)
            (#zero ctx)
            tf
      | _ =>
          let
            val SF {terms = sf, ...} = toSchur ctx f
            val SF {terms = sg, ...} = toSchur ctx g
          in
            dotUnit (sf, sg)
          end
    end

  (* ---- Plethysm via power-sum Adams operations ---- *)

  fun tryLiftInt (ctx : 'a RingCtx.ring_ctx) (c : 'a) : IntInf.int option =
    if #characteristic ctx <> zeroI then NONE
    else
      let
        val s = #toString ctx c
        val sNorm =
          if String.size s > 0 andalso String.sub (s, 0) = #"-" then
            "~" ^ String.extract (s, 1, NONE)
          else s
      in
        case IntInf.fromString sNorm of
          SOME k => if #equal ctx (#fromInt ctx k, c) then SOME k else NONE
        | NONE => NONE
      end

  fun tryLiftMapToRat (ctx : 'a RingCtx.ring_ctx) (m : 'a PartMap.map) : Rational.t PartMap.map option =
    let
      fun go ([], acc) = SOME acc
        | go ((p, c) :: rest, acc) =
            case tryLiftInt ctx c of
              SOME k => go (rest, PartMap.insert (acc, p, Rational.fromIntInf k))
            | NONE => NONE
    in
      go (PartMap.toList m, PartMap.empty)
    end

  fun plethysmPowerCore (ctx : 'a RingCtx.ring_ctx) (fpTerms : 'a PartMap.map, gpTerms : 'a PartMap.map) : 'a t =
    let
      (* Adams operation p_k[g_p] = sum c_mu p_{k * mu} *)
      fun adams (k : int) : 'a t =
        let
          val terms =
            PartMap.foldli
              (fn (mu, c, acc) =>
                let
                  val scaled = List.map (fn part => k * part) mu
                in
                  mapAddTerm ctx (acc, scaled, c)
                end)
              PartMap.empty
              gpTerms
        in
          SF {basis = Power, terms = terms}
        end
      (* p_lambda[g_p] = prod_{k in lambda} p_k[g_p] *)
      fun evalPowerPart (lambda : partition) : 'a t =
        List.foldl (fn (k, acc) => mul ctx (acc, adams k)) (one ctx Power) lambda
    in
      PartMap.foldli
        (fn (lam, c, acc) => add ctx (acc, scale ctx (c, evalPowerPart lam)))
        (zero Power)
        fpTerms
    end

  fun canInvertUpTo (ctx : 'a RingCtx.ring_ctx, maxDeg : int) : bool =
    let
      fun check k =
        if k > maxDeg then true
        else
          case #invOpt ctx (#fromInt ctx (IntInf.fromInt k)) of
            NONE => false
          | SOME _ => check (k + 1)
    in
      check 2
    end

  fun plethysm (ctx : 'a RingCtx.ring_ctx) (f : 'a t, g : 'a t) : 'a t =
    let
      val () = requireCommutative ("SymFn.plethysm", ctx)
      val outBasis = basisOf f
    in
      if isZero f then zero outBasis
      else
        let
          val df = degree f
          val dg = degree g
          val outDeg = if dg < 0 then 0 else df * dg
          val () =
            if outDeg > 20 then
              MathError.raiseError
                (MathError.Budget, "SymFn.plethysm",
                 "plethysm output degree " ^ Int.toString outDeg ^ " exceeds budget (max 20)")
            else ()
        in
          if canInvertUpTo (ctx, Int.max (df, dg)) andalso canInvertUpTo (ctx, outDeg) then
            let
              val SF {terms = fp, ...} = toPower ctx f
              val SF {terms = gp, ...} = toPower ctx g
              val resP = plethysmPowerCore ctx (fp, gp)
            in
              toBasis ctx outBasis resP
            end
          else
            (* Characteristic-0 integral ring path (e.g. Z): lift Schur coords to Q, compute via Q Adams, project exact ints back! *)
            let
              val SF {terms = sf, ...} = toSchur ctx f
              val SF {terms = sg, ...} = toSchur ctx g
              val qCtx = #ring RingCtx.ratFieldCtx
            in
              case (tryLiftMapToRat ctx sf, tryLiftMapToRat ctx sg) of
                (SOME qfMap, SOME qgMap) =>
                  let
                    val qf = SF {basis = Schur, terms = qfMap}
                    val qg = SF {basis = Schur, terms = qgMap}
                    val SF {terms = qfp, ...} = toPower qCtx qf
                    val SF {terms = qgp, ...} = toPower qCtx qg
                    val resP = plethysmPowerCore qCtx (qfp, qgp)
                    val SF {terms = resSchurQ, ...} = toSchur qCtx resP
                    val resSchurCtx =
                      PartMap.foldli
                        (fn (lam, qv, acc) =>
                          if Rational.isInt qv then
                            mapAddTerm ctx (acc, lam, #fromInt ctx (Rational.num qv))
                          else
                            MathError.raiseError
                              (MathError.DivByZero, "SymFn.plethysm",
                               "plethysm result has non-integral coefficient " ^ Rational.toString qv))
                        PartMap.empty
                        resSchurQ
                  in
                    toBasis ctx outBasis (SF {basis = Schur, terms = resSchurCtx})
                  end
              | _ =>
                  MathError.raiseError
                    (MathError.DivByZero, "SymFn.plethysm",
                     "plethysm requires invertible factorial denominators in ring " ^ #name ctx)
            end
        end
    end

  (* ---- Frobenius characteristic map ---- *)

  fun frobeniusChar (ctx : 'a RingCtx.ring_ctx) (n : int, classFn : partition -> 'a) : 'a t =
    let
      val () = requireCommutative ("SymFn.frobeniusChar", ctx)
      val () =
        if n < 0 then
          MathError.raiseError (MathError.Domain, "SymFn.frobeniusChar", "n must be >= 0")
        else ()
      val parts = allPartitionsDesc ("SymFn.frobeniusChar", n)
    in
      if n = 0 then const ctx (Schur, classFn [])
      else if canInvertUpTo (ctx, n) then
        let
          val pTerms =
            List.foldl
              (fn (mu, acc) =>
                let
                  val v = classFn mu
                in
                  if #isZero ctx v then acc
                  else
                    let
                      val z = zCentralizer mu
                    in
                      case #invOpt ctx (#fromInt ctx z) of
                        SOME invZ => mapAddTerm ctx (acc, mu, #mul ctx (v, invZ))
                      | NONE =>
                          MathError.raiseError
                            (MathError.DivByZero, "SymFn.frobeniusChar",
                             "z_mu not invertible in ring " ^ #name ctx)
                    end
                end)
              PartMap.empty
              parts
        in
          toSchur ctx (SF {basis = Power, terms = pTerms})
        end
      else
        (* Characteristic-0 integral ring path for virtual characters *)
        let
          val qCtx = #ring RingCtx.ratFieldCtx
          val pTermsQ =
            List.foldl
              (fn (mu, acc) =>
                let
                  val v = classFn mu
                in
                  if #isZero ctx v then acc
                  else
                    case tryLiftInt ctx v of
                      SOME k =>
                        let
                          val qv = Rational.make (k, zCentralizer mu)
                        in
                          mapAddTerm qCtx (acc, mu, qv)
                        end
                    | NONE =>
                        MathError.raiseError
                          (MathError.DivByZero, "SymFn.frobeniusChar",
                           "z_mu not invertible in ring " ^ #name ctx)
                end)
              PartMap.empty
              parts
          val SF {terms = sTermsQ, ...} = toSchur qCtx (SF {basis = Power, terms = pTermsQ})
          val sTermsCtx =
            PartMap.foldli
              (fn (lam, qv, acc) =>
                if Rational.isInt qv then
                  mapAddTerm ctx (acc, lam, #fromInt ctx (Rational.num qv))
                else
                  MathError.raiseError
                    (MathError.DivByZero, "SymFn.frobeniusChar",
                     "Frobenius characteristic has non-integral Schur coefficient " ^ Rational.toString qv))
              PartMap.empty
              sTermsQ
        in
          SF {basis = Schur, terms = sTermsCtx}
        end
    end

  (* ---- Evaluation as multivariate polynomial ---- *)

  fun distinctPerms (xs : int list, cap : int, countSoFar : int) : int list list * int =
    (* Generate all distinct permutations of descending-sorted int list xs with budget cap. *)
    let
      fun runs ([], curOpt, cnt, acc) =
            (case curOpt of
               NONE => List.rev acc
             | SOME v => List.rev ((v, cnt) :: acc))
        | runs (y :: ys, NONE, _, acc) = runs (ys, SOME y, 1, acc)
        | runs (y :: ys, SOME v, cnt, acc) =
            if y = v then runs (ys, SOME v, cnt + 1, acc)
            else runs (ys, SOME y, 1, (v, cnt) :: acc)
      val buckets = runs (xs, NONE, 0, [])
      val totalLen = List.length xs
      fun dfs (0, _, revCur, cnt, acc) =
            let
              val cnt' = cnt + 1
            in
              if cnt' > cap then
                MathError.raiseError
                  (MathError.Budget, "SymFn.evalPolynomial",
                   "expanded monomial count exceeds budget (" ^ Int.toString cap ^ ")")
              else (cnt', List.rev revCur :: acc)
            end
        | dfs (rem, bs, revCur, cnt, acc) =
            let
              fun tryBuckets ([], _, c, a) = (c, a)
                | tryBuckets ((v, k) :: rest, revBefore, c, a) =
                    if k <= 0 then tryBuckets (rest, (v, k) :: revBefore, c, a)
                    else
                      let
                        val bs' = List.revAppend (revBefore, (v, k - 1) :: rest)
                        val (c', a') = dfs (rem - 1, bs', v :: revCur, c, a)
                      in
                        tryBuckets (rest, (v, k) :: revBefore, c', a')
                      end
            in
              tryBuckets (bs, [], cnt, acc)
            end
      val (finalCnt, res) = dfs (totalLen, buckets, [], countSoFar, [])
    in
      (List.rev res, finalCnt)
    end

  fun evalPolynomial (ctx : 'a RingCtx.ring_ctx) (f : 'a t, spec : MPoly.ring_spec) : 'a MPoly.mpoly =
    let
      val () = requireCommutative ("SymFn.evalPolynomial", ctx)
      val nVars = Vector.length (#vars spec)
      val cap = #maxIters MathBudget.default
      val SF {terms = mTerms, ...} = toMono ctx f
      val (_, polyTerms) =
        PartMap.foldli
          (fn (lam, c, (cnt, acc)) =>
            let
              val len = List.length lam
            in
              if len > nVars then (cnt, acc)
              else
                let
                  val padded = lam @ List.tabulate (nVars - len, fn _ => 0)
                  val (perms, cnt') = distinctPerms (padded, cap, cnt)
                  val acc' = List.foldl (fn (exp, a) => (c, Vector.fromList exp) :: a) acc perms
                in
                  (cnt', acc')
                end
            end)
          (0, [])
          mTerms
    in
      MPoly.fromTerms ctx (spec, polyTerms)
    end
end
