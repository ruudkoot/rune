(* Graded and free modules over multivariate polynomial rings `P = K[x_1, ..., x_n]`
   with TOP/POT monomial orders, module Groebner bases, Schreyer syzygies,
   La Scala-Stillman minimal free resolutions, graded Betti tables,
   Castelnuovo-Mumford regularity, projective dimension, Auslander-Buchsbaum
   depth, Hilbert series, `Hom`, `Ext`, `Tor`, annihilators, and Fitting ideals.

   Implements: P_MODULE *)

structure PModule :> P_MODULE =
struct
  type budget = {
    math : MathBudget.t,
    maxSPolys : int,
    maxMatrixRows : int,
    maxMatrixCols : int,
    maxNnz : int,
    maxBasisSize : int,
    maxDegree : int,
    maxTerms : int
  }

  datatype module_order =
      TOP of GroebnerCtx.mono_order
    | POT of GroebnerCtx.mono_order

  type 'a mod_elt = 'a MPoly.mpoly vector

  datatype mod_kind = Free | Sub | Quot

  type 'a pmodule = {
    fctx : 'a RingCtx.field_ctx,
    spec : MPoly.ring_spec,
    order : module_order,
    shifts : int vector,
    kind : mod_kind,
    gens : 'a mod_elt list,
    relations : 'a mod_elt list,
    gbOpt : 'a mod_elt list option
  }

  type betti_table = {
    minShift : int,
    maxShift : int,
    maxHomDeg : int,
    entries : int vector vector
  }

  type 'a free_resolution = {
    ranks : int vector,
    shifts : int vector vector,
    differentials : 'a MPoly.mpoly vector vector vector,
    betti : betti_table,
    isMinimal : bool
  }

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val negOneI : IntInf.int = IntInf.fromInt ~1
  val oneMinusT : IntPoly.t = IntPoly.fromCoeffs (Vector.fromList [oneI, negOneI])

  (* ---- Monomial, Spec, and Validation Helpers ---- *)

  fun zeroMono (n : int) : MPoly.mono = Vector.tabulate (n, fn _ => 0)

  fun monoDeg (m : MPoly.mono) : int =
    let
      val n = Vector.length m
      fun go (i, acc) = if i >= n then acc else go (i + 1, acc + Vector.sub (m, i))
    in
      go (0, 0)
    end

  fun equalMono (a : MPoly.mono, b : MPoly.mono) : bool =
    let
      val n = Vector.length a
      fun go i = i >= n orelse (Vector.sub (a, i) = Vector.sub (b, i) andalso go (i + 1))
    in
      n = Vector.length b andalso go 0
    end

  fun monoDivides (a : MPoly.mono, b : MPoly.mono) : bool =
    let
      val n = Vector.length a
      fun go i = i >= n orelse (Vector.sub (a, i) <= Vector.sub (b, i) andalso go (i + 1))
    in
      go 0
    end

  fun monoCoprime (a : MPoly.mono, b : MPoly.mono) : bool =
    let
      val n = Vector.length a
      fun go i =
        i >= n orelse ((Vector.sub (a, i) = 0 orelse Vector.sub (b, i) = 0) andalso go (i + 1))
    in
      go 0
    end

  fun monoMul (a : MPoly.mono, b : MPoly.mono) : MPoly.mono =
    Vector.tabulate (Vector.length a, fn i => Vector.sub (a, i) + Vector.sub (b, i))

  fun monoDiv (a : MPoly.mono, b : MPoly.mono) : MPoly.mono =
    Vector.tabulate (Vector.length a, fn i => Vector.sub (a, i) - Vector.sub (b, i))

  fun monoLcm (a : MPoly.mono, b : MPoly.mono) : MPoly.mono =
    Vector.tabulate (Vector.length a, fn i => Int.max (Vector.sub (a, i), Vector.sub (b, i)))

  fun equalStringVec (a : string vector, b : string vector) : bool =
    let
      val n = Vector.length a
      fun go i = i >= n orelse (Vector.sub (a, i) = Vector.sub (b, i) andalso go (i + 1))
    in
      n = Vector.length b andalso go 0
    end

  fun equalSpec (s1 : MPoly.ring_spec, s2 : MPoly.ring_spec) : bool =
    equalStringVec (#vars s1, #vars s2)

  fun validateBudget (oper : string, bdg : budget) : unit =
    if #maxSPolys bdg < 0 orelse #maxMatrixRows bdg < 0 orelse #maxMatrixCols bdg < 0
       orelse #maxNnz bdg < 0 orelse #maxBasisSize bdg < 0
       orelse #maxDegree bdg < 0 orelse #maxTerms bdg < 0
    then
      MathError.raiseError (MathError.Domain, oper, "budget limits must be non-negative")
    else
      MathBudget.checkDegree (#math bdg, oper, #maxDegree bdg)

  fun mergeSortBy (cmp : 'a * 'a -> order) (xs : 'a list) : 'a list =
    let
      fun split [] = ([], [])
        | split [a] = ([a], [])
        | split (a :: b :: rest) =
            let val (l, r) = split rest in (a :: l, b :: r) end
      fun merge ([], bs) = bs
        | merge (as0, []) = as0
        | merge (a :: as0, b :: bs0) =
            case cmp (a, b) of
              GREATER => b :: merge (a :: as0, bs0)
            | _ => a :: merge (as0, b :: bs0)
      fun sort [] = []
        | sort [a] = [a]
        | sort l =
            let val (l1, l2) = split l in merge (sort l1, sort l2) end
    in
      sort xs
    end

  fun baseOrderOf (TOP ord) = ord
    | baseOrderOf (POT ord) = ord

  fun requireValidModOrder (oper : string, n : int, mOrd : module_order) : unit =
    let val baseOrd = baseOrderOf mOrd in
      if GroebnerCtx.isGlobalOrder (n, baseOrd) then ()
      else MathError.raiseError (MathError.Domain, oper,
             "module monomial order must use a global polynomial order")
    end

  fun requireValidModElt (oper : string, sp : MPoly.ring_spec, r : int, v : 'a mod_elt) : unit =
    if Vector.length v <> r then
      MathError.raiseError (MathError.DimensionMismatch, oper,
        "module vector length does not match ambient module rank")
    else
      Vector.app (fn p =>
        if equalSpec (MPoly.spec p, sp) then ()
        else MathError.raiseError (MathError.RingMismatch, oper,
               "polynomial component spec does not match module ring")) v

  fun isZeroModElt (v : 'a mod_elt) : bool =
    Vector.all MPoly.isZero v

  fun zeroModElt (sp : MPoly.ring_spec, r : int) : 'a mod_elt =
    Vector.tabulate (r, fn _ => MPoly.zero sp)

  fun unitModElt (rCtx : 'a RingCtx.ring_ctx, sp : MPoly.ring_spec, r : int, idx : int) : 'a mod_elt =
    let
      val zP = MPoly.zero sp
      val oP = MPoly.const rCtx (sp, #one rCtx)
    in
      Vector.tabulate (r, fn i => if i = idx then oP else zP)
    end

  fun modEltAdd (rCtx : 'a RingCtx.ring_ctx) (a : 'a mod_elt, b : 'a mod_elt) : 'a mod_elt =
    Vector.tabulate (Vector.length a, fn i => MPoly.add rCtx (Vector.sub (a, i), Vector.sub (b, i)))

  fun modEltSub (rCtx : 'a RingCtx.ring_ctx) (a : 'a mod_elt, b : 'a mod_elt) : 'a mod_elt =
    Vector.tabulate (Vector.length a, fn i => MPoly.sub rCtx (Vector.sub (a, i), Vector.sub (b, i)))

  fun modEltScalePoly (rCtx : 'a RingCtx.ring_ctx) (p : 'a MPoly.mpoly, v : 'a mod_elt) : 'a mod_elt =
    Vector.map (fn q => MPoly.mul rCtx (p, q)) v

  fun requireDecided (oper : string, d : ('a, 'p) MathError.decision) : 'a =
    case d of
      MathError.Decided v => v
    | MathError.Undetermined {reason, ...} =>
        MathError.raiseError (MathError.Budget, oper, reason)

  (* ---- Sparse Module Term Engine (TOP / POT) ---- *)

  (* Sparse canonical module element: terms sorted strictly descending by module monomial order *)
  type 'a sp_mod = ('a * MPoly.mono * int) list

  fun compareModMono (n : int, mOrd : module_order) ((m1, p1), (m2, p2)) : order =
    case mOrd of
      TOP ord =>
        (case GroebnerCtx.compareMono (n, ord) (m1, m2) of
           EQUAL => Int.compare (p2, p1) (* e_0 > e_1 > ... > e_{r-1} *)
         | cmp => cmp)
    | POT ord =>
        (case Int.compare (p2, p1) of
           EQUAL => GroebnerCtx.compareMono (n, ord) (m1, m2)
         | cmp => cmp)

  fun spFromModElt (n : int, mOrd : module_order, v : 'a mod_elt) : 'a sp_mod =
    let
      val cmp = compareModMono (n, mOrd)
      val raw =
        Vector.foldli (fn (pos, p, acc) =>
          List.foldl (fn ((c, m), a2) => (c, m, pos) :: a2) acc (MPoly.toTerms p)) [] v
    in
      mergeSortBy (fn ((_, m1, p1), (_, m2, p2)) =>
        case cmp ((m1, p1), (m2, p2)) of
          GREATER => LESS
        | LESS => GREATER
        | EQUAL => EQUAL) raw
    end

  fun spToModElt (rCtx : 'a RingCtx.ring_ctx, sp : MPoly.ring_spec, r : int, xs : 'a sp_mod) : 'a mod_elt =
    let
      val buckets = Array.array (r, [])
      val () = List.app (fn (c, m, pos) =>
        Array.update (buckets, pos, (c, m) :: Array.sub (buckets, pos))) xs
    in
      Vector.tabulate (r, fn i => MPoly.fromTerms rCtx (sp, Array.sub (buckets, i)))
    end

  fun spAdd (rCtx : 'a RingCtx.ring_ctx, cmp) (xs : 'a sp_mod, ys : 'a sp_mod) : 'a sp_mod =
    let
      val addF = #add rCtx
      val isZeroF = #isZero rCtx
      fun go ([], bs, acc) = List.revAppend (acc, bs)
        | go (as0, [], acc) = List.revAppend (acc, as0)
        | go ((a as (ca, ma, pa)) :: ar, (b as (cb, mb, pb)) :: br, acc) =
            case cmp ((ma, pa), (mb, pb)) of
              GREATER => go (ar, b :: br, a :: acc)
            | LESS => go (a :: ar, br, b :: acc)
            | EQUAL =>
                let val c = addF (ca, cb) in
                  if isZeroF c then go (ar, br, acc)
                  else go (ar, br, (c, ma, pa) :: acc)
                end
    in
      go (xs, ys, [])
    end

  fun spSub (rCtx : 'a RingCtx.ring_ctx, cmp) (xs : 'a sp_mod, ys : 'a sp_mod) : 'a sp_mod =
    let
      val negF = #neg rCtx
      val negYs = List.map (fn (c, m, p) => (negF c, m, p)) ys
    in
      spAdd (rCtx, cmp) (xs, negYs)
    end

  fun spScaleTerm (rCtx : 'a RingCtx.ring_ctx) (c : 'a, m : MPoly.mono, xs : 'a sp_mod) : 'a sp_mod =
    if #isZero rCtx c then []
    else
      let
        val mulF = #mul rCtx
        val isZeroF = #isZero rCtx
      in
        List.mapPartial (fn (ci, mi, pi) =>
          let val p = mulF (c, ci) in
            if isZeroF p then NONE else SOME (p, monoMul (m, mi), pi)
          end) xs
      end

  fun spMakeMonic (fctx : 'a RingCtx.field_ctx) (xs : 'a sp_mod) : 'a * 'a sp_mod =
    case xs of
      [] => (#one (#ring fctx), [])
    | (lc, _, _) :: _ =>
        let val rCtx = #ring fctx in
          if #equal rCtx (lc, #one rCtx) then (#one rCtx, xs)
          else
            let val invLc = #inv fctx lc in
              (invLc, List.map (fn (c, m, p) => (#mul rCtx (invLc, c), m, p)) xs)
            end
        end

  fun spMaxDeg (xs : 'a sp_mod) : int =
    List.foldl (fn ((_, m, _), acc) => Int.max (acc, monoDeg m)) 0 xs

  (* Sparse cofactor row over `P^k`: sorted by index `0 <= idx < k` *)
  type 'a cof_row = (int * 'a MPoly.mpoly) list

  fun cofAdd (rCtx : 'a RingCtx.ring_ctx) (xs : 'a cof_row, ys : 'a cof_row) : 'a cof_row =
    let
      fun go ([], bs, acc) = List.revAppend (acc, bs)
        | go (as0, [], acc) = List.revAppend (acc, as0)
        | go ((a as (i, pa)) :: ar, (b as (j, pb)) :: br, acc) =
            if i < j then go (ar, b :: br, a :: acc)
            else if j < i then go (a :: ar, br, b :: acc)
            else
              let val s = MPoly.add rCtx (pa, pb) in
                if MPoly.isZero s then go (ar, br, acc)
                else go (ar, br, (i, s) :: acc)
              end
    in
      go (xs, ys, [])
    end

  fun cofSub (rCtx : 'a RingCtx.ring_ctx) (xs : 'a cof_row, ys : 'a cof_row) : 'a cof_row =
    cofAdd rCtx (xs, List.map (fn (j, p) => (j, MPoly.neg rCtx p)) ys)

  fun cofScaleConst (rCtx : 'a RingCtx.ring_ctx) (c : 'a, xs : 'a cof_row) : 'a cof_row =
    if #isZero rCtx c then []
    else List.map (fn (i, p) => (i, MPoly.scale rCtx (c, p))) xs

  fun cofScaleTerm (rCtx : 'a RingCtx.ring_ctx, sp : MPoly.ring_spec)
        (c : 'a, m : MPoly.mono, xs : 'a cof_row) : 'a cof_row =
    if #isZero rCtx c then []
    else
      let val t = MPoly.fromTerms rCtx (sp, [(c, m)]) in
        List.map (fn (i, p) => (i, MPoly.mul rCtx (t, p))) xs
      end

  fun cofToModElt (sp : MPoly.ring_spec, k : int, row : 'a cof_row) : 'a mod_elt =
    let
      val arr = Array.array (k, MPoly.zero sp)
      val () = List.app (fn (i, p) => Array.update (arr, i, p)) row
    in
      Array.vector arr
    end

  (* Module multivariate division with cofactors: `f = sum q_i * g_i + rem` *)
  fun spDivMod (fctx : 'a RingCtx.field_ctx, sp : MPoly.ring_spec, cmp)
        (f0 : 'a sp_mod, divisors : (int * 'a sp_mod * MPoly.mono * int) list)
        : 'a sp_mod * 'a cof_row =
    let
      val rCtx = #ring fctx
      fun findDiv (_, _, []) = NONE
        | findDiv (m, pos, (gIdx, gSp, gLm, gPos) :: rest) =
            if pos = gPos andalso monoDivides (gLm, m) then SOME (gIdx, gSp, gLm)
            else findDiv (m, pos, rest)
      fun loop (p : 'a sp_mod, remRev : 'a sp_mod, qAcc : 'a cof_row) =
        case p of
          [] => (List.rev remRev, qAcc)
        | (c, m, pos) :: rest =>
            (case findDiv (m, pos, divisors) of
               NONE => loop (rest, (c, m, pos) :: remRev, qAcc)
             | SOME (gIdx, gSp, gLm) =>
                 let
                   val qm = monoDiv (m, gLm)
                   val gLc = case gSp of (lc, _, _) :: _ => lc | [] => #one rCtx
                   val qc = #divF fctx (c, gLc)
                   val subSp = spScaleTerm rCtx (qc, qm, gSp)
                   val p' = spSub (rCtx, cmp) (p, subSp)
                   val qTerm = MPoly.fromTerms rCtx (sp, [(qc, qm)])
                   val qAcc' = cofAdd rCtx (qAcc, [(gIdx, qTerm)])
                 in
                   loop (p', remRev, qAcc')
                 end)
    in
      loop (f0, [], [])
    end

  (* Module normal form without cofactor tracking *)
  fun spNormalForm (fctx : 'a RingCtx.field_ctx, cmp)
        (f0 : 'a sp_mod, divisors : ('a sp_mod * MPoly.mono * int) list) : 'a sp_mod =
    let
      val rCtx = #ring fctx
      fun findDiv (_, _, []) = NONE
        | findDiv (m, pos, (gSp, gLm, gPos) :: rest) =
            if pos = gPos andalso monoDivides (gLm, m) then SOME (gSp, gLm)
            else findDiv (m, pos, rest)
      fun loop (p : 'a sp_mod, remRev : 'a sp_mod) =
        case p of
          [] => List.rev remRev
        | (c, m, pos) :: rest =>
            (case findDiv (m, pos, divisors) of
               NONE => loop (rest, (c, m, pos) :: remRev)
             | SOME (gSp, gLm) =>
                 let
                   val qm = monoDiv (m, gLm)
                   val gLc = case gSp of (lc, _, _) :: _ => lc | [] => #one rCtx
                   val qc = #divF fctx (c, gLc)
                   val p' = spSub (rCtx, cmp) (p, spScaleTerm rCtx (qc, qm, gSp))
                 in
                   loop (p', remRev)
                 end)
    in
      loop (f0, [])
    end

  (* ---- Module Buchberger Engine (with Gebauer-Moeller + Optional Cofactor Tracking) ---- *)

  type 'a mod_gb_entry = {
    id : int,
    sp : 'a sp_mod,
    lm : MPoly.mono,
    pos : int,
    cof : 'a cof_row
  }

  type mod_pair = {
    i : int,
    j : int,
    lcm : MPoly.mono,
    lcmDeg : int,
    pos : int
  }

  fun computeModuleGbCore (bdg : budget, fctx : 'a RingCtx.field_ctx,
                           sp : MPoly.ring_spec, mOrd : module_order, r : int,
                           gens : 'a mod_elt list,
                           trackCofactors : bool, interReduceFlag : bool)
        : ('a mod_gb_entry list, 'a mod_elt list) MathError.decision =
    let
      val rCtx = #ring fctx
      val n = Vector.length (#vars sp)
      val cmp = compareModMono (n, mOrd)
      val maxSPolys = #maxSPolys bdg
      val maxBasisSize = #maxBasisSize bdg
      val maxDegree = #maxDegree bdg
      val maxTerms = #maxTerms bdg

      fun getE (st : 'a mod_gb_entry IntMap.map, id : int) = IntMap.lookup (st, id)
      fun activeElts (st, active) =
        List.map (fn id => spToModElt (rCtx, sp, r, #sp (getE (st, id)))) active

      fun addEntry (st, nid, vSp, cof) =
        let
          val (invLc, vMonic) = spMakeMonic fctx vSp
          val cofMonic = if trackCofactors then cofScaleConst rCtx (invLc, cof) else []
          val (lm, pos) = case vMonic of (_, m, p) :: _ => (m, p) | [] => (zeroMono n, 0)
          val e : 'a mod_gb_entry = {id = nid, sp = vMonic, lm = lm, pos = pos, cof = cofMonic}
        in
          (IntMap.insert (st, nid, e), nid + 1, e)
        end

      fun isPurePos (vSp : 'a sp_mod, p : int) : bool =
        List.all (fn (_, _, pi) => pi = p) vSp

      fun gmUpdate (st, eNew : 'a mod_gb_entry, active : int list, pairs : mod_pair list)
            : int list * mod_pair list =
        let
          val t = #id eNew
          val lmT = #lm eNew
          val posT = #pos eNew
          val pureT = (r = 1) orelse isPurePos (#sp eNew, posT)
          val samePosActive = List.filter (fn g => #pos (getE (st, g)) = posT) active
          val cands = List.map (fn g =>
            let
              val eg = getE (st, g)
              val lmG = #lm eg
              val prodSkip = pureT andalso ((r = 1) orelse isPurePos (#sp eg, posT))
                             andalso monoCoprime (lmG, lmT)
            in
              (g, monoLcm (lmG, lmT), prodSkip)
            end) samePosActive
          fun filterMF ([], dAcc) = dAcc
            | filterMF ((c as (_, lcmG, prodSkipG)) :: restC, dAcc) =
                if prodSkipG then filterMF (restC, c :: dAcc)
                else
                  let fun dom (_, lcmO, _) = monoDivides (lcmO, lcmG) in
                    if List.exists dom restC orelse List.exists dom dAcc then
                      filterMF (restC, dAcc)
                    else filterMF (restC, c :: dAcc)
                  end
          val dList = filterMF (cands, [])
          val newPairs =
            List.mapPartial (fn (g, lcmG, prodSkipG) =>
              if prodSkipG then NONE
              else SOME {i = g, j = t, lcm = lcmG, lcmDeg = monoDeg lcmG, pos = posT}) dList
          fun filterB ([], bAcc) = bAcc
            | filterB ((p as {i, j, lcm = lcmIJ, pos = posIJ, ...}) :: restB, bAcc) =
                if posIJ = posT andalso monoDivides (lmT, lcmIJ) then
                  let
                    val lcmIT = monoLcm (#lm (getE (st, i)), lmT)
                    val lcmJT = monoLcm (#lm (getE (st, j)), lmT)
                  in
                    if equalMono (lcmIT, lcmIJ) orelse equalMono (lcmJT, lcmIJ) then
                      filterB (restB, p :: bAcc)
                    else filterB (restB, bAcc)
                  end
                else filterB (restB, p :: bAcc)
          val survB = filterB (pairs, [])
          val active' =
            if trackCofactors then t :: active
            else t :: List.filter (fn g =>
                   let val eg = getE (st, g) in
                     #pos eg <> posT orelse not (monoDivides (lmT, #lm eg))
                   end) active
        in
          (active', List.revAppend (newPairs, survB))
        end

      fun selectMinPair (pairs : mod_pair list) : (mod_pair * mod_pair list) option =
        case pairs of
          [] => NONE
        | p0 :: rest =>
            let
              fun scan ([], best, others) = (best, others)
                | scan (p :: ps, best, others) =
                    if #lcmDeg p < #lcmDeg best then scan (ps, p, best :: others)
                    else scan (ps, best, p :: others)
            in
              SOME (scan (rest, p0, []))
            end

      fun reduceWithCof (st, active, vSp, vCof) =
        let
          val divs =
            List.map (fn id =>
              let val e = getE (st, id) in (id, #sp e, #lm e, #pos e) end) active
          val (rem, qRow) = spDivMod (fctx, sp, cmp) (vSp, divs)
        in
          if not trackCofactors then (rem, [])
          else
            let
              val cofSubbed =
                List.foldl (fn ((gId, qPoly), acc) =>
                  let
                    val gCof = #cof (getE (st, gId))
                    val scaled = List.map (fn (origIdx, cP) => (origIdx, MPoly.mul rCtx (qPoly, cP))) gCof
                  in
                    cofSub rCtx (acc, scaled)
                  end) vCof qRow
            in
              (rem, cofSubbed)
            end
        end

      val indexedGens =
        List.mapPartial (fn (idx, v) =>
          let val vSp = spFromModElt (n, mOrd, v) in
            if List.null vSp then NONE else SOME (idx, vSp)
          end) (List.tabulate (List.length gens, fn i => (i, List.nth (gens, i))))

      fun initLoop ([], st, nid, active, pairs) =
            MathError.Decided (st, nid, active, pairs)
        | initLoop ((origIdx, vSp) :: rest, st, nid, active, pairs) =
            let
              val initCof =
                if trackCofactors then [(origIdx, MPoly.const rCtx (sp, #one rCtx))]
                else []
              val (rem, cof) =
                if List.null active then (vSp, initCof)
                else if trackCofactors then reduceWithCof (st, active, vSp, initCof)
                else
                  let
                    val divs = List.map (fn id =>
                      let val e = getE (st, id) in (#sp e, #lm e, #pos e) end) active
                  in
                    (spNormalForm (fctx, cmp) (vSp, divs), [])
                  end
            in
              if List.null rem then initLoop (rest, st, nid, active, pairs)
              else if spMaxDeg rem > maxDegree then
                MathError.Undetermined {reason = "module GB maxDegree exceeded", partial = activeElts (st, active)}
              else if List.length rem > maxTerms then
                MathError.Undetermined {reason = "module GB maxTerms exceeded", partial = activeElts (st, active)}
              else
                let
                  val (st1, nid1, eNew) = addEntry (st, nid, rem, cof)
                  val (active1, pairs1) = gmUpdate (st1, eNew, active, pairs)
                in
                  if List.length active1 > maxBasisSize then
                    MathError.Undetermined {reason = "module GB maxBasisSize exceeded",
                                            partial = activeElts (st1, active1)}
                  else initLoop (rest, st1, nid1, active1, pairs1)
                end
            end

      fun interReduceEntries (st, active) : 'a mod_gb_entry list =
        let
          val entries = List.map (fn id => getE (st, id)) active
          (* Minimalize leading monomials *)
          val minimal =
            List.filter (fn ei =>
              not (List.exists (fn ej =>
                #id ej <> #id ei andalso #pos ej = #pos ei
                andalso monoDivides (#lm ej, #lm ei)
                andalso (not (equalMono (#lm ej, #lm ei)) orelse #id ej < #id ei)) entries)) entries
        in
          if not interReduceFlag then minimal
          else
            let
              val k = List.length minimal
              val vec0 = Vector.fromList minimal
              fun redPass (idx, vec) =
                if idx >= k then Vector.foldr (op ::) [] vec
                else
                  let
                    val ei = Vector.sub (vec, idx)
                    val others =
                      List.mapPartial (fn j =>
                        if j = idx then NONE
                        else
                          let val ej = Vector.sub (vec, j) in
                            SOME (#sp ej, #lm ej, #pos ej)
                          end) (List.tabulate (k, fn j => j))
                    val spRed = #2 (spMakeMonic fctx (spNormalForm (fctx, cmp) (#sp ei, others)))
                    val (lm', pos') = case spRed of (_, m, p) :: _ => (m, p) | [] => (#lm ei, #pos ei)
                    val ei' = {id = #id ei, sp = spRed, lm = lm', pos = pos', cof = #cof ei}
                    val vec' = Vector.tabulate (k, fn j => if j = idx then ei' else Vector.sub (vec, j))
                  in
                    redPass (idx + 1, vec')
                  end
              val reduced = redPass (0, vec0)
            in
              mergeSortBy (fn (e1, e2) =>
                case cmp ((#lm e1, #pos e1), (#lm e2, #pos e2)) of
                  GREATER => LESS
                | LESS => GREATER
                | EQUAL => EQUAL) reduced
            end
        end

      fun mainLoop (st, nid, active, pairs, sProc) =
        case selectMinPair pairs of
          NONE => MathError.Decided (interReduceEntries (st, active))
        | SOME (pr, restPairs) =>
            if sProc >= maxSPolys then
              MathError.Undetermined {reason = "module GB maxSPolys exceeded", partial = activeElts (st, active)}
            else if #lcmDeg pr > maxDegree then
              MathError.Undetermined {reason = "module GB maxDegree exceeded", partial = activeElts (st, active)}
            else
              let
                val ei = getE (st, #i pr)
                val ej = getE (st, #j pr)
                val mi = monoDiv (#lcm pr, #lm ei)
                val mj = monoDiv (#lcm pr, #lm ej)
                val sVec =
                  spSub (rCtx, cmp)
                    (spScaleTerm rCtx (#one rCtx, mi, #sp ei),
                     spScaleTerm rCtx (#one rCtx, mj, #sp ej))
                val sCof =
                  if trackCofactors then
                    cofSub rCtx
                      (cofScaleTerm (rCtx, sp) (#one rCtx, mi, #cof ei),
                       cofScaleTerm (rCtx, sp) (#one rCtx, mj, #cof ej))
                  else []
                val (rem, cof) =
                  if trackCofactors then reduceWithCof (st, active, sVec, sCof)
                  else
                    let
                      val divs = List.map (fn id =>
                        let val e = getE (st, id) in (#sp e, #lm e, #pos e) end) active
                    in
                      (spNormalForm (fctx, cmp) (sVec, divs), [])
                    end
              in
                if List.null rem then
                  mainLoop (st, nid, active, restPairs, sProc + 1)
                else if spMaxDeg rem > maxDegree then
                  MathError.Undetermined {reason = "module GB maxDegree exceeded", partial = activeElts (st, active)}
                else if List.length rem > maxTerms then
                  MathError.Undetermined {reason = "module GB maxTerms exceeded", partial = activeElts (st, active)}
                else
                  let
                    val (st1, nid1, eNew) = addEntry (st, nid, rem, cof)
                    val (active1, pairs1) = gmUpdate (st1, eNew, active, restPairs)
                  in
                    if List.length active1 > maxBasisSize then
                      MathError.Undetermined {reason = "module GB maxBasisSize exceeded",
                                              partial = activeElts (st1, active1)}
                    else
                      mainLoop (st1, nid1, active1, pairs1, sProc + 1)
                  end
              end
    in
      if r = 0 orelse List.null indexedGens then MathError.Decided []
      else
        case initLoop (indexedGens, IntMap.empty, 0, [], []) of
          MathError.Undetermined u => MathError.Undetermined u
        | MathError.Decided (st0, nid0, active0, pairs0) =>
            mainLoop (st0, nid0, active0, pairs0, 0)
    end

  (* ---- Construction and Inspection ---- *)

  fun free (fctx : 'a RingCtx.field_ctx, sp : MPoly.ring_spec,
            mOrd : module_order, sh : int vector) : 'a pmodule =
    let
      val _ = MPoly.zero sp
      val n = Vector.length (#vars sp)
      val () = requireValidModOrder ("PModule.free", n, mOrd)
      val r = Vector.length sh
      val rCtx = #ring fctx
      val basis = List.tabulate (r, fn i => unitModElt (rCtx, sp, r, i))
    in
      {
        fctx = fctx,
        spec = sp,
        order = mOrd,
        shifts = sh,
        kind = Free,
        gens = basis,
        relations = [],
        gbOpt = SOME basis
      }
    end

  fun submodule (ambient : 'a pmodule, gs : 'a mod_elt list) : 'a pmodule =
    let
      val r = Vector.length (#shifts ambient)
      val sp = #spec ambient
      val () = List.app (fn v => requireValidModElt ("PModule.submodule", sp, r, v)) gs
    in
      {
        fctx = #fctx ambient,
        spec = sp,
        order = #order ambient,
        shifts = #shifts ambient,
        kind = Sub,
        gens = gs,
        relations = #relations ambient,
        gbOpt = NONE
      }
    end

  fun quotient (ambient : 'a pmodule, rels : 'a mod_elt list) : 'a pmodule =
    let
      val r = Vector.length (#shifts ambient)
      val sp = #spec ambient
      val () = List.app (fn v => requireValidModElt ("PModule.quotient", sp, r, v)) rels
    in
      {
        fctx = #fctx ambient,
        spec = sp,
        order = #order ambient,
        shifts = #shifts ambient,
        kind = Quot,
        gens = #gens ambient,
        relations = #relations ambient @ rels,
        gbOpt = NONE
      }
    end

  fun rank (m : 'a pmodule) : int = Vector.length (#shifts m)
  fun shifts (m : 'a pmodule) : int vector = #shifts m
  fun gens (m : 'a pmodule) : 'a mod_elt list = #gens m
  fun relations (m : 'a pmodule) : 'a mod_elt list = #relations m

  fun activeGenerators (m : 'a pmodule) : 'a mod_elt list =
    case #kind m of
      Quot => #relations m
    | Free => #gens m
    | Sub => #gens m

  (* ---- Module Groebner Bases, Normal Form, Membership, Sum, Intersect ---- *)

  fun groebnerBasis (bdg : budget) (m : 'a pmodule)
        : ('a pmodule * 'a mod_elt list, 'a mod_elt list) MathError.decision =
    let
      val () = validateBudget ("PModule.groebnerBasis", bdg)
    in
      case #gbOpt m of
        SOME gb => MathError.Decided (m, gb)
      | NONE =>
          let
            val fctx = #fctx m
            val rCtx = #ring fctx
            val sp = #spec m
            val r = Vector.length (#shifts m)
            val targetGens = activeGenerators m
          in
            case computeModuleGbCore (bdg, fctx, sp, #order m, r, targetGens, false, true) of
              MathError.Undetermined u => MathError.Undetermined u
            | MathError.Decided entries =>
                let
                  val gbElts = List.map (fn e => spToModElt (rCtx, sp, r, #sp e)) entries
                  val m' : 'a pmodule = {
                    fctx = fctx,
                    spec = sp,
                    order = #order m,
                    shifts = #shifts m,
                    kind = #kind m,
                    gens = #gens m,
                    relations = #relations m,
                    gbOpt = SOME gbElts
                  }
                in
                  MathError.Decided (m', gbElts)
                end
          end
    end

  fun normalFormWithGb (m : 'a pmodule, gb : 'a mod_elt list, v : 'a mod_elt) : 'a mod_elt =
    let
      val fctx = #fctx m
      val rCtx = #ring fctx
      val sp = #spec m
      val n = Vector.length (#vars sp)
      val r = Vector.length (#shifts m)
      val mOrd = #order m
      val cmp = compareModMono (n, mOrd)
      val divs =
        List.mapPartial (fn g =>
          case spFromModElt (n, mOrd, g) of
            [] => NONE
          | gSp as (_, lm, pos) :: _ => SOME (gSp, lm, pos)) gb
      val vSp = spFromModElt (n, mOrd, v)
      val remSp = spNormalForm (fctx, cmp) (vSp, divs)
    in
      spToModElt (rCtx, sp, r, remSp)
    end

  fun normalForm (bdg : budget) (m : 'a pmodule, v : 'a mod_elt)
        : ('a mod_elt, 'a mod_elt list) MathError.decision =
    let
      val () = validateBudget ("PModule.normalForm", bdg)
      val () = requireValidModElt ("PModule.normalForm", #spec m, rank m, v)
    in
      case groebnerBasis bdg m of
        MathError.Undetermined u => MathError.Undetermined u
      | MathError.Decided (_, gb) => MathError.Decided (normalFormWithGb (m, gb, v))
    end

  fun isMember (bdg : budget) (m : 'a pmodule, v : 'a mod_elt) : bool =
    let
      val nf = requireDecided ("PModule.isMember", normalForm bdg (m, v))
    in
      isZeroModElt nf
    end

  fun isZero (bdg : budget) (m : 'a pmodule) : bool =
    let
      val () = validateBudget ("PModule.isZero", bdg)
    in
      case #kind m of
        Free => rank m = 0
      | Sub =>
          if List.null (#relations m) then List.all isZeroModElt (#gens m)
          else
            let
              val relMod = submodule (free (#fctx m, #spec m, #order m, #shifts m), #relations m)
              val (_, gbRel) = requireDecided ("PModule.isZero", groebnerBasis bdg relMod)
            in
              List.all (fn g => isZeroModElt (normalFormWithGb (relMod, gbRel, g))) (#gens m)
            end
      | Quot =>
          let
            val (_, gbRel) = requireDecided ("PModule.isZero", groebnerBasis bdg m)
          in
            List.all (fn g => isZeroModElt (normalFormWithGb (m, gbRel, g))) (#gens m)
          end
    end

  fun equal (bdg : budget) (m1 : 'a pmodule, m2 : 'a pmodule) : bool =
    let
      val () = validateBudget ("PModule.equal", bdg)
      val () =
        if equalSpec (#spec m1, #spec m2) then ()
        else MathError.raiseError (MathError.RingMismatch, "PModule.equal",
               "modules belong to different polynomial rings")
      val () =
        if rank m1 = rank m2 then ()
        else MathError.raiseError (MathError.DimensionMismatch, "PModule.equal",
               "modules have different ambient ranks")
      val (_, gb1) = requireDecided ("PModule.equal", groebnerBasis bdg m1)
      val (_, gb2) = requireDecided ("PModule.equal", groebnerBasis bdg m2)
      val g1 = activeGenerators m1
      val g2 = activeGenerators m2
    in
      List.all (fn v => isZeroModElt (normalFormWithGb (m2, gb2, v))) g1
      andalso List.all (fn v => isZeroModElt (normalFormWithGb (m1, gb1, v))) g2
    end

  fun sum (m1 : 'a pmodule, m2 : 'a pmodule) : 'a pmodule =
    let
      val () =
        if equalSpec (#spec m1, #spec m2) then ()
        else MathError.raiseError (MathError.RingMismatch, "PModule.sum",
               "modules belong to different polynomial rings")
      val () =
        if rank m1 = rank m2 then ()
        else MathError.raiseError (MathError.DimensionMismatch, "PModule.sum",
               "modules have different ambient ranks")
    in
      {
        fctx = #fctx m1,
        spec = #spec m1,
        order = #order m1,
        shifts = #shifts m1,
        kind = Sub,
        gens = #gens m1 @ #gens m2,
        relations = [],
        gbOpt = NONE
      }
    end

  (* ---- Schreyer's Algorithm for Exact Syzygy Modules ---- *)

  (* Weighted degree of module vector `v` in graded free module with component `targetShifts` *)
  fun weightedModDeg (v : 'a mod_elt, targetShifts : int vector) : int =
    let
      val r = Vector.length v
      fun scan (i, foundOpt) =
        if i >= r then
          (case foundOpt of SOME d => d | NONE => 0)
        else
          let val p = Vector.sub (v, i) in
            if MPoly.isZero p then scan (i + 1, foundOpt)
            else
              let
                val degP = MPoly.totalDegree p + Vector.sub (targetShifts, i)
                val nextOpt =
                  case foundOpt of
                    NONE => SOME degP
                  | SOME cur => SOME (Int.max (cur, degP))
              in
                scan (i + 1, nextOpt)
              end
          end
    in
      scan (0, NONE)
    end

  (* Compute exact generating set of `Syz(f_0, ..., f_{k-1}) subseteq P^k` via Schreyer's Theorem *)
  fun computeSyzygiesOfList (bdg : budget, fctx : 'a RingCtx.field_ctx,
                             sp : MPoly.ring_spec, mOrd : module_order, r : int,
                             fList : 'a mod_elt list)
        : ('a mod_elt list, 'a mod_elt list) MathError.decision =
    let
      val rCtx = #ring fctx
      val n = Vector.length (#vars sp)
      val k = List.length fList
      val cmp = compareModMono (n, mOrd)
    in
      if k = 0 then MathError.Decided []
      else if r = 0 then
        MathError.Decided (List.tabulate (k, fn i => unitModElt (rCtx, sp, k, i)))
      else
        (* Compute GB `G` with exact cofactors `A`: `g_i = sum_j A_{i,j} f_j` *)
        case computeModuleGbCore (bdg, fctx, sp, mOrd, r, fList, true, false) of
          MathError.Undetermined u => MathError.Undetermined u
        | MathError.Decided gEntries =>
            let
              val s = List.length gEntries
              val gVec = Vector.fromList gEntries
              val gDivs =
                List.tabulate (s, fn idx =>
                  let val e = Vector.sub (gVec, idx) in
                    (idx, #sp e, #lm e, #pos e)
                  end)
              (* Lift cofactor row `u in P^s` through `A` to `u * A in P^k` *)
              fun liftThroughA (uRow : 'a cof_row) : 'a cof_row =
                List.foldl (fn ((gIdx, uPoly), acc) =>
                  let
                    val aRow = #cof (Vector.sub (gVec, gIdx))
                    val prod = List.map (fn (fIdx, aPoly) => (fIdx, MPoly.mul rCtx (uPoly, aPoly))) aRow
                  in
                    cofAdd rCtx (acc, prod)
                  end) [] uRow

              (* Step 1: Schreyer syzygies of `G` for all pairs (i < j) with same position
                 (NO product-criterion skipping! Chain/M/F pruning only where valid.) *)
              fun collectSchreyer (i : int, acc : 'a cof_row list) : 'a cof_row list =
                if i >= s then acc
                else
                  let
                    val ei = Vector.sub (gVec, i)
                    val lmi = #lm ei
                    val posi = #pos ei
                    fun inner (j : int, aInner : 'a cof_row list) =
                      if j >= s then collectSchreyer (i + 1, aInner)
                      else
                        let val ej = Vector.sub (gVec, j) in
                          if #pos ej <> posi then inner (j + 1, aInner)
                          else
                            let
                              val lmj = #lm ej
                              val lcmIJ = monoLcm (lmi, lmj)
                              (* Schreyer-valid criterion: skip (i, j) ONLY if some t < j has same pos,
                                 lm_t | lcm(lm_i, lm_j), and lcm(lm_i, lm_t) strictly divides lcm(lm_i, lm_j)
                                 or (lcm(lm_i, lm_t) = lcm(lm_i, lm_j) and t < i) *)
                              fun dominatedBy t =
                                if t >= s then false
                                else if t = i orelse t = j then dominatedBy (t + 1)
                                else
                                  let val et = Vector.sub (gVec, t) in
                                    if #pos et <> posi then dominatedBy (t + 1)
                                    else if monoDivides (#lm et, lcmIJ) then
                                      let
                                        val lcmIT = monoLcm (lmi, #lm et)
                                        val lcmJT = monoLcm (lmj, #lm et)
                                      in
                                        if (not (equalMono (lcmIT, lcmIJ)) andalso not (equalMono (lcmJT, lcmIJ)))
                                           orelse (t < j andalso equalMono (lcmIT, lcmIJ) andalso t < i)
                                        then true
                                        else dominatedBy (t + 1)
                                      end
                                    else dominatedBy (t + 1)
                                  end
                            in
                              if dominatedBy 0 then inner (j + 1, aInner)
                              else
                                let
                                  val mi = monoDiv (lcmIJ, lmi)
                                  val mj = monoDiv (lcmIJ, lmj)
                                  val sVec =
                                    spSub (rCtx, cmp)
                                      (spScaleTerm rCtx (#one rCtx, mi, #sp ei),
                                       spScaleTerm rCtx (#one rCtx, mj, #sp ej))
                                  val (_, qRow) = spDivMod (fctx, sp, cmp) (sVec, gDivs)
                                  val tiPoly = MPoly.fromTerms rCtx (sp, [(#one rCtx, mi)])
                                  val tjPoly = MPoly.fromTerms rCtx (sp, [(#neg rCtx (#one rCtx), mj)])
                                  val syzG = cofSub rCtx (cofAdd rCtx ([(i, tiPoly)], [(j, tjPoly)]), qRow)
                                  val syzF = liftThroughA syzG
                                in
                                  if List.null syzF then inner (j + 1, aInner)
                                  else inner (j + 1, syzF :: aInner)
                                end
                            end
                        end
                  in
                    inner (i + 1, acc)
                  end

              val liftedSchreyer = collectSchreyer (0, [])

              (* Step 2: Express each f_j = sum_i B_{j,i} g_i and add rows of `I_k - B * A` *)
              val idMinusBA =
                List.mapPartial (fn j =>
                  let
                    val fj = List.nth (fList, j)
                    val fjSp = spFromModElt (n, mOrd, fj)
                    val ejRow = [(j, MPoly.const rCtx (sp, #one rCtx))]
                  in
                    if List.null fjSp then SOME ejRow
                    else
                      let
                        val (_, bRow) = spDivMod (fctx, sp, cmp) (fjSp, gDivs)
                        val baRow = liftThroughA bRow
                        val diff = cofSub rCtx (ejRow, baRow)
                      in
                        if List.null diff then NONE else SOME diff
                      end
                  end) (List.tabulate (k, fn j => j))

              val allSyzElts =
                List.map (fn row => cofToModElt (sp, k, row)) (liftedSchreyer @ idMinusBA)
              (* Remove exact zero vectors and reduce via module GB to keep generators compact *)
              val nzSyz = List.filter (fn v => not (isZeroModElt v)) allSyzElts
            in
              if List.null nzSyz then MathError.Decided []
              else
                case computeModuleGbCore (bdg, fctx, sp, TOP (baseOrderOf mOrd), k, nzSyz, false, true) of
                  MathError.Undetermined _ => MathError.Decided nzSyz
                | MathError.Decided gbEntries =>
                    MathError.Decided (List.map (fn e => spToModElt (rCtx, sp, k, #sp e)) gbEntries)
            end
    end

  fun syzygyModule (bdg : budget) (m : 'a pmodule)
        : ('a pmodule, 'a mod_elt list) MathError.decision =
    let
      val () = validateBudget ("PModule.syzygyModule", bdg)
      val fctx = #fctx m
      val sp = #spec m
      val mOrd = #order m
      val r = rank m
      val targetGens = activeGenerators m
      val k = List.length targetGens
      val syzShifts = Vector.tabulate (k, fn i => weightedModDeg (List.nth (targetGens, i), #shifts m))
      val ambFree = free (fctx, sp, mOrd, syzShifts)
    in
      case computeSyzygiesOfList (bdg, fctx, sp, mOrd, r, targetGens) of
        MathError.Undetermined u => MathError.Undetermined u
      | MathError.Decided syzGens => MathError.Decided (submodule (ambFree, syzGens))
    end

  fun intersect (bdg : budget) (m1 : 'a pmodule, m2 : 'a pmodule)
        : ('a pmodule, 'a mod_elt list) MathError.decision =
    let
      val () = validateBudget ("PModule.intersect", bdg)
      val () =
        if equalSpec (#spec m1, #spec m2) then ()
        else MathError.raiseError (MathError.RingMismatch, "PModule.intersect",
               "modules belong to different polynomial rings")
      val () =
        if rank m1 = rank m2 then ()
        else MathError.raiseError (MathError.DimensionMismatch, "PModule.intersect",
               "modules have different ambient ranks")
      val fctx = #fctx m1
      val rCtx = #ring fctx
      val sp = #spec m1
      val r = rank m1
      val g1 = List.filter (fn v => not (isZeroModElt v)) (activeGenerators m1)
      val g2 = List.filter (fn v => not (isZeroModElt v)) (activeGenerators m2)
      val a = List.length g1
      val ambFree = free (fctx, sp, #order m1, #shifts m1)
    in
      if a = 0 orelse List.null g2 then MathError.Decided (submodule (ambFree, []))
      else
        case computeSyzygiesOfList (bdg, fctx, sp, #order m1, r, g1 @ g2) of
          MathError.Undetermined u => MathError.Undetermined u
        | MathError.Decided syzs =>
            let
              val g1Vec = Vector.fromList g1
              val interGens =
                List.mapPartial (fn syz =>
                  let
                    fun comb (i, acc) =
                      if i >= a then acc
                      else
                        let val c = Vector.sub (syz, i) in
                          if MPoly.isZero c then comb (i + 1, acc)
                          else comb (i + 1, modEltAdd rCtx (acc, modEltScalePoly rCtx (c, Vector.sub (g1Vec, i))))
                        end
                    val v = comb (0, zeroModElt (sp, r))
                  in
                    if isZeroModElt v then NONE else SOME v
                  end) syzs
            in
              MathError.Decided (submodule (ambFree, interGens))
            end
    end

  (* ---- Presentation Helpers, Schur-Complement Minimalization, and Free Resolutions ---- *)

  fun matrixMulMPoly (rCtx : 'a RingCtx.ring_ctx, sp : MPoly.ring_spec)
        (a : 'a MPoly.mpoly vector vector, b : 'a MPoly.mpoly vector vector)
        : 'a MPoly.mpoly vector vector =
    let
      val m = Vector.length a
      val k = if m = 0 then 0 else Vector.length (Vector.sub (a, 0))
      val p = if Vector.length b = 0 then 0 else Vector.length (Vector.sub (b, 0))
      val zP = MPoly.zero sp
    in
      Vector.tabulate (m, fn i =>
        let val rowA = Vector.sub (a, i) in
          Vector.tabulate (p, fn j =>
            let
              fun dot (t, acc) =
                if t >= k then acc
                else
                  let val ait = Vector.sub (rowA, t) in
                    if MPoly.isZero ait then dot (t + 1, acc)
                    else
                      let val btj = Vector.sub (Vector.sub (b, t), j) in
                        if MPoly.isZero btj then dot (t + 1, acc)
                        else dot (t + 1, MPoly.add rCtx (acc, MPoly.mul rCtx (ait, btj)))
                      end
                  end
            in
              dot (0, zP)
            end)
        end)
    end

  fun isZeroMatrixMPoly (mat : 'a MPoly.mpoly vector vector) : bool =
    Vector.all (fn row => Vector.all MPoly.isZero row) mat

  fun isNonzeroConstMPoly (p : 'a MPoly.mpoly) : 'a option =
    if MPoly.totalDegree p = 0 then
      case MPoly.toTerms p of
        [(c, _)] => SOME c
      | _ => NONE
    else NONE

  fun deleteRow (mat : 'a MPoly.mpoly vector vector, delR : int) : 'a MPoly.mpoly vector vector =
    let val m = Vector.length mat in
      Vector.tabulate (m - 1, fn i => Vector.sub (mat, if i < delR then i else i + 1))
    end

  fun deleteCol (mat : 'a MPoly.mpoly vector vector, delC : int) : 'a MPoly.mpoly vector vector =
    Vector.map (fn row =>
      let val n = Vector.length row in
        Vector.tabulate (n - 1, fn j => Vector.sub (row, if j < delC then j else j + 1))
      end) mat

  fun deleteShift (sh : int vector, delIdx : int) : int vector =
    let val m = Vector.length sh in
      Vector.tabulate (m - 1, fn i => Vector.sub (sh, if i < delIdx then i else i + 1))
    end

  fun schurEliminateUnit (fctx : 'a RingCtx.field_ctx)
        (mat : 'a MPoly.mpoly vector vector, pivR : int, pivC : int, c : 'a)
        : 'a MPoly.mpoly vector vector =
    let
      val rCtx = #ring fctx
      val invC = #inv fctx c
      val m = Vector.length mat
      val n = if m = 0 then 0 else Vector.length (Vector.sub (mat, 0))
      val pivRow = Vector.sub (mat, pivR)
    in
      Vector.tabulate (m - 1, fn rNew =>
        let
          val rOld = if rNew < pivR then rNew else rNew + 1
          val rowOld = Vector.sub (mat, rOld)
          val a = Vector.sub (rowOld, pivC)
        in
          Vector.tabulate (n - 1, fn cNew =>
            let
              val cOld = if cNew < pivC then cNew else cNew + 1
              val cur = Vector.sub (rowOld, cOld)
            in
              if MPoly.isZero a then cur
              else
                let val b = Vector.sub (pivRow, cOld) in
                  if MPoly.isZero b then cur
                  else
                    MPoly.sub rCtx (cur, MPoly.scale rCtx (invC, MPoly.mul rCtx (a, b)))
                end
            end)
        end)
    end

  fun findUnitEntry (mat : 'a MPoly.mpoly vector vector) : (int * int * 'a) option =
    let
      val m = Vector.length mat
      fun scanR r =
        if r >= m then NONE
        else
          let
            val row = Vector.sub (mat, r)
            val n = Vector.length row
            fun scanC c =
              if c >= n then scanR (r + 1)
              else
                case isNonzeroConstMPoly (Vector.sub (row, c)) of
                  SOME v => SOME (r, c, v)
                | NONE => scanC (c + 1)
          in
            scanC 0
          end
    in
      scanR 0
    end

  (* Minimize a graded free resolution `(shiftsList, diffsList)` by cancelling ALL nonzero constant unit entries
     via exact Schur complements, preserving `d_{k+1} * d_k = 0`, exactness, and `H_0 = M`. *)
  fun minimizeResolution (fctx : 'a RingCtx.field_ctx)
        (shifts0 : int vector list, diffs0 : 'a MPoly.mpoly vector vector list)
        : int vector vector * 'a MPoly.mpoly vector vector vector =
    let
      val shArr = Array.fromList shifts0
      val dArr = Array.fromList diffs0
      val numDiffs = Array.length dArr

      fun sweep (k : int, changed : bool) : bool =
        if k >= numDiffs then changed
        else
          let val dk = Array.sub (dArr, k) in
            case findUnitEntry dk of
              NONE => sweep (k + 1, changed)
            | SOME (pivR, pivC, cVal) =>
                let
                  val dk' = schurEliminateUnit fctx (dk, pivR, pivC, cVal)
                  val () = Array.update (dArr, k, dk')
                  (* Delete col pivR from d_{k+1} (index k+1) if present *)
                  val () =
                    if k + 1 < numDiffs then
                      Array.update (dArr, k + 1, deleteCol (Array.sub (dArr, k + 1), pivR))
                    else ()
                  (* Delete row pivC from d_{k-1} (index k-1) if present *)
                  val () =
                    if k > 0 then
                      Array.update (dArr, k - 1, deleteRow (Array.sub (dArr, k - 1), pivC))
                    else ()
                  (* Delete shifts: pivR from shifts[k+1] and pivC from shifts[k] *)
                  val () = Array.update (shArr, k + 1, deleteShift (Array.sub (shArr, k + 1), pivR))
                  val () = Array.update (shArr, k, deleteShift (Array.sub (shArr, k), pivC))
                in
                  sweep (k, true)
                end
          end

      fun fixpoint () =
        if sweep (0, false) then fixpoint () else ()
      val () = fixpoint ()

      (* Trim trailing zero-rank free modules *)
      fun findLastNonzero i =
        if i < 0 then ~1
        else if Vector.length (Array.sub (shArr, i)) > 0 then i
        else findLastNonzero (i - 1)
      val lastNz = findLastNonzero (Array.length shArr - 1)
    in
      if lastNz < 0 then (Vector.fromList [], Vector.fromList [])
      else
        (Vector.tabulate (lastNz + 1, fn i => Array.sub (shArr, i)),
         Vector.tabulate (lastNz, fn i => Array.sub (dArr, i)))
    end

  fun buildBettiTable (shiftsVec : int vector vector) : betti_table =
    let
      val len = Vector.length shiftsVec
    in
      if len = 0 then
        {minShift = 0, maxShift = 0, maxHomDeg = ~1, entries = Vector.fromList []}
      else
        let
          val pairs =
            Vector.foldli (fn (col, shV, acc) =>
              Vector.foldl (fn (degJ, a2) => (col, degJ - col) :: a2) acc shV) [] shiftsVec
        in
          case pairs of
            [] => {minShift = 0, maxShift = 0, maxHomDeg = ~1, entries = Vector.fromList []}
          | (_, s0) :: rest =>
              let
                val (minS, maxS) =
                  List.foldl (fn ((_, s), (mn, mx)) => (Int.min (mn, s), Int.max (mx, s))) (s0, s0) rest
                val nRows = maxS - minS + 1
                val nCols = len
                val grid = Array.tabulate (nRows, fn _ => Array.array (nCols, 0))
                val () =
                  List.app (fn (col, s) =>
                    let val rIdx = s - minS in
                      Array.update (Array.sub (grid, rIdx), col, Array.sub (Array.sub (grid, rIdx), col) + 1)
                    end) pairs
              in
                {
                  minShift = minS,
                  maxShift = maxS,
                  maxHomDeg = len - 1,
                  entries = Vector.tabulate (nRows, fn r => Array.vector (Array.sub (grid, r)))
                }
              end
        end
    end

  (* Obtain an initial finite presentation `(F0_shifts, d1_rows)` of any `pmodule` *)
  fun initialPresentation (bdg : budget) (m : 'a pmodule)
        : (int vector * 'a mod_elt list, 'a mod_elt list) MathError.decision =
    let
      val fctx = #fctx m
      val sp = #spec m
      val mOrd = #order m
      val r = rank m
    in
      case #kind m of
        Free => MathError.Decided (#shifts m, [])
      | Quot =>
          if List.null (#gens m) then MathError.Decided (Vector.fromList [], [])
          else
            let
              (* Check if `gens` is the standard basis [e_0..e_{r-1}] of F *)
              val isStdFree =
                List.length (#gens m) = r
                andalso List.all (fn i =>
                  let val gi = List.nth (#gens m, i) in
                    Vector.length gi = r
                    andalso Option.isSome (isNonzeroConstMPoly (Vector.sub (gi, i)))
                    andalso List.all (fn j => j = i orelse MPoly.isZero (Vector.sub (gi, j)))
                              (List.tabulate (r, fn j => j))
                  end) (List.tabulate (r, fn i => i))
            in
              if isStdFree then
                let val nzRels = List.filter (fn v => not (isZeroModElt v)) (#relations m) in
                  MathError.Decided (#shifts m, nzRels)
                end
              else
                (* General subquotient <gs> / <rels>: project Syz(gs @ rels) onto first |gs| coords *)
                let
                  val nzGs = List.filter (fn v => not (isZeroModElt v)) (#gens m)
                  val nzRels = List.filter (fn v => not (isZeroModElt v)) (#relations m)
                  val kG = List.length nzGs
                  val gShifts = Vector.tabulate (kG, fn i => weightedModDeg (List.nth (nzGs, i), #shifts m))
                in
                  if kG = 0 then MathError.Decided (Vector.fromList [], [])
                  else
                    case computeSyzygiesOfList (bdg, fctx, sp, mOrd, r, nzGs @ nzRels) of
                      MathError.Undetermined u => MathError.Undetermined u
                    | MathError.Decided syzs =>
                        let
                          val projRels =
                            List.filter (fn v => not (isZeroModElt v))
                              (List.map (fn v => Vector.tabulate (kG, fn i => Vector.sub (v, i))) syzs)
                        in
                          MathError.Decided (gShifts, projRels)
                        end
                end
            end
      | Sub =>
          let
            val nzGs = List.filter (fn v => not (isZeroModElt v)) (#gens m)
            val nzRels = List.filter (fn v => not (isZeroModElt v)) (#relations m)
            val kG = List.length nzGs
            val gShifts = Vector.tabulate (kG, fn i => weightedModDeg (List.nth (nzGs, i), #shifts m))
          in
            if kG = 0 then MathError.Decided (Vector.fromList [], [])
            else
              case computeSyzygiesOfList (bdg, fctx, sp, mOrd, r, nzGs @ nzRels) of
                MathError.Undetermined u => MathError.Undetermined u
              | MathError.Decided syzs =>
                  let
                    val projRels =
                      List.filter (fn v => not (isZeroModElt v))
                        (List.map (fn v => Vector.tabulate (kG, fn i => Vector.sub (v, i))) syzs)
                  in
                    MathError.Decided (gShifts, projRels)
                  end
          end
    end

  (* Minimize a single presentation `(sh0, rows)` by cancelling constant unit entries before iterating syzygies *)
  fun minimizeSingleStep (fctx : 'a RingCtx.field_ctx)
        (sh0 : int vector, rows : 'a mod_elt list) : int vector * 'a mod_elt list =
    let
      val nzRows = List.filter (fn v => not (isZeroModElt v)) rows
    in
      if List.null nzRows then (sh0, [])
      else
        let
          val sh1 = Vector.tabulate (List.length nzRows, fn i => weightedModDeg (List.nth (nzRows, i), sh0))
          val mat0 = Vector.fromList nzRows
          val (shVec, dVec) = minimizeResolution fctx ([sh0, sh1], [mat0])
        in
          if Vector.length shVec = 0 then (Vector.fromList [], [])
          else if Vector.length dVec = 0 then (Vector.sub (shVec, 0), [])
          else
            let
              val d0 = Vector.sub (dVec, 0)
              val rows' = List.filter (fn v => not (isZeroModElt v)) (Vector.foldr (op ::) [] d0)
            in
              (Vector.sub (shVec, 0), rows')
            end
        end
    end

  fun minimalFreeResolution (bdg : budget) (m : 'a pmodule)
        : ('a free_resolution, 'a mod_elt list) MathError.decision =
    let
      val () = validateBudget ("PModule.minimalFreeResolution", bdg)
      val fctx = #fctx m
      val sp = #spec m
      val mOrd = #order m
      val n = Vector.length (#vars sp)
    in
      case initialPresentation bdg m of
        MathError.Undetermined u => MathError.Undetermined u
      | MathError.Decided (sh0Raw, rels0Raw) =>
          let
            val (sh0, rels0) = minimizeSingleStep fctx (sh0Raw, rels0Raw)
          in
            if Vector.length sh0 = 0 then
              MathError.Decided {
                ranks = Vector.fromList [],
                shifts = Vector.fromList [],
                differentials = Vector.fromList [],
                betti = buildBettiTable (Vector.fromList []),
                isMinimal = true
              }
            else if List.null rels0 then
              let
                val shVec = Vector.fromList [sh0]
              in
                MathError.Decided {
                  ranks = Vector.fromList [Vector.length sh0],
                  shifts = shVec,
                  differentials = Vector.fromList [],
                  betti = buildBettiTable shVec,
                  isMinimal = true
                }
              end
            else
              let
                val maxSteps = n + 3
                val d1Mat = Vector.fromList rels0
                val sh1 = Vector.tabulate (List.length rels0, fn i => weightedModDeg (List.nth (rels0, i), sh0))

                fun buildChain (step : int, curRows : 'a mod_elt list, curSh : int vector,
                                shiftsRev : int vector list, diffsRev : 'a MPoly.mpoly vector vector list)
                      : (int vector list * 'a MPoly.mpoly vector vector list, 'a mod_elt list) MathError.decision =
                  if step > maxSteps then
                    MathError.Undetermined {
                      reason = "free resolution exceeded Hilbert syzygy length bound",
                      partial = curRows
                    }
                  else
                    let
                      val curRank = Vector.length curSh
                      val targetRank =
                        case curRows of
                          [] => 0
                        | r0 :: _ => Vector.length r0
                    in
                      case computeSyzygiesOfList (bdg, fctx, sp, TOP (baseOrderOf mOrd), targetRank, curRows) of
                        MathError.Undetermined u => MathError.Undetermined u
                      | MathError.Decided syzs0 =>
                          let
                            val nzSyzs = List.filter (fn v => not (isZeroModElt v)) syzs0
                          in
                            if List.null nzSyzs then
                              MathError.Decided (List.rev shiftsRev, List.rev diffsRev)
                            else
                              let
                                val nextSh = Vector.tabulate (List.length nzSyzs, fn i =>
                                  weightedModDeg (List.nth (nzSyzs, i), curSh))
                                val nextMat = Vector.fromList nzSyzs
                                (* Incrementally minimize the growing chain to keep syzygy matrices small *)
                                val (minShVec, minDVec) =
                                  minimizeResolution fctx
                                    (List.rev (nextSh :: shiftsRev), List.rev (nextMat :: diffsRev))
                                val lenSh = Vector.length minShVec
                                val lenD = Vector.length minDVec
                                val _ = curRank
                              in
                                if lenSh <= 1 orelse lenD = 0 then
                                  MathError.Decided (Vector.foldr (op ::) [] minShVec,
                                                     Vector.foldr (op ::) [] minDVec)
                                else if lenD < step + 1 then
                                  (* Top syzygy cancelled completely *)
                                  MathError.Decided (Vector.foldr (op ::) [] minShVec,
                                                     Vector.foldr (op ::) [] minDVec)
                                else
                                  let
                                    val topMat = Vector.sub (minDVec, lenD - 1)
                                    val topSh = Vector.sub (minShVec, lenSh - 1)
                                    val topRows = Vector.foldr (op ::) [] topMat
                                  in
                                    if List.null topRows then
                                      MathError.Decided (Vector.foldr (op ::) [] minShVec,
                                                         Vector.foldr (op ::) [] minDVec)
                                    else
                                      buildChain (step + 1, topRows, topSh,
                                        List.rev (Vector.foldr (op ::) [] minShVec),
                                        List.rev (Vector.foldr (op ::) [] minDVec))
                                  end
                              end
                          end
                    end
              in
                case buildChain (1, rels0, sh1, [sh1, sh0], [d1Mat]) of
                  MathError.Undetermined u => MathError.Undetermined u
                | MathError.Decided (allSh, allDiffs) =>
                    let
                      val (finalSh, finalDiffs) = minimizeResolution fctx (allSh, allDiffs)
                      val ranks = Vector.map Vector.length finalSh
                      val betti = buildBettiTable finalSh
                      val isMin = Vector.all (fn d => not (Option.isSome (findUnitEntry d))) finalDiffs
                    in
                      MathError.Decided {
                        ranks = ranks,
                        shifts = finalSh,
                        differentials = finalDiffs,
                        betti = betti,
                        isMinimal = isMin
                      }
                    end
              end
          end
    end

  fun verifyResolutionExact (bdg : budget) (fctx : 'a RingCtx.field_ctx, res : 'a free_resolution) : bool =
    let
      val () = validateBudget ("PModule.verifyResolutionExact", bdg)
      val rCtx = #ring fctx
      val ranks = #ranks res
      val shs = #shifts res
      val diffs = #differentials res
      val nMod = Vector.length ranks
      val nDiff = Vector.length diffs
    in
      if nMod = 0 then nDiff = 0 andalso Vector.length shs = 0
      else if Vector.length shs <> nMod orelse nDiff <> nMod - 1 then false
      else
        let
          (* Check ranks match shifts and differential dimensions *)
          val shapesOk =
            List.all (fn i => Vector.length (Vector.sub (shs, i)) = Vector.sub (ranks, i))
              (List.tabulate (nMod, fn i => i))
            andalso
            List.all (fn k =>
              let
                val dk = Vector.sub (diffs, k)
                val rSrc = Vector.sub (ranks, k + 1)
                val rDst = Vector.sub (ranks, k)
              in
                Vector.length dk = rSrc
                andalso Vector.all (fn row => Vector.length row = rDst) dk
              end) (List.tabulate (nDiff, fn k => k))
        in
          if not shapesOk then false
          else if nDiff = 0 then true
          else
            let
              (* Extract ring spec from first differential entry *)
              fun findSpec () =
                let
                  fun go k =
                    if k >= nDiff then NONE
                    else
                      let val dk = Vector.sub (diffs, k) in
                        if Vector.length dk = 0 then go (k + 1)
                        else
                          let val row0 = Vector.sub (dk, 0) in
                            if Vector.length row0 = 0 then go (k + 1)
                            else SOME (MPoly.spec (Vector.sub (row0, 0)))
                          end
                      end
                in
                  go 0
                end
            in
              case findSpec () of
                NONE => true
              | SOME sp =>
                  let
                    val mOrd = TOP GroebnerCtx.GrevLex
                    (* 1. Complex condition: d_{k+1} * d_k = 0 in row-vector convention *)
                    val complexOk =
                      List.all (fn k =>
                        let
                          val dk = Vector.sub (diffs, k)
                          val dk1 = Vector.sub (diffs, k + 1)
                        in
                          isZeroMatrixMPoly (matrixMulMPoly (rCtx, sp) (dk1, dk))
                        end) (List.tabulate (Int.max (0, nDiff - 1), fn k => k))
                    (* 2. Exactness at every F_{k+1} for k = 0 .. nDiff-1: ker(d_{k+1}) = im(d_{k+2}) *)
                    fun checkExact k =
                      if k >= nDiff then true
                      else
                        let
                          val dk = Vector.sub (diffs, k)
                          val rowsK = Vector.foldr (op ::) [] dk
                          val rSrc = Vector.sub (ranks, k + 1)
                          val rDst = Vector.sub (ranks, k)
                        in
                          case computeSyzygiesOfList (bdg, fctx, sp, mOrd, rDst, rowsK) of
                            MathError.Undetermined _ => false
                          | MathError.Decided kerGens =>
                              let
                                val freeK = free (fctx, sp, mOrd, Vector.sub (shs, k + 1))
                                val kerMod = submodule (freeK, kerGens)
                                val imRows =
                                  if k + 1 < nDiff then Vector.foldr (op ::) [] (Vector.sub (diffs, k + 1))
                                  else []
                                val imMod = submodule (freeK, imRows)
                                val _ = rSrc
                              in
                                equal bdg (kerMod, imMod) andalso checkExact (k + 1)
                              end
                        end
                  in
                    complexOk andalso checkExact 0
                  end
            end
        end
    end

  (* ---- Betti Table, Regularity, Projective Dimension, Depth, Hilbert Series ---- *)

  fun bettiTable (bdg : budget) (m : 'a pmodule) : (betti_table, 'a mod_elt list) MathError.decision =
    case minimalFreeResolution bdg m of
      MathError.Undetermined u => MathError.Undetermined u
    | MathError.Decided res => MathError.Decided (#betti res)

  fun regularity (bdg : budget) (m : 'a pmodule) : (int, 'a mod_elt list) MathError.decision =
    case bettiTable bdg m of
      MathError.Undetermined u => MathError.Undetermined u
    | MathError.Decided bt =>
        if #maxHomDeg bt < 0 then MathError.Decided ~1
        else MathError.Decided (#maxShift bt)

  fun projectiveDimension (bdg : budget) (m : 'a pmodule) : (int, 'a mod_elt list) MathError.decision =
    case minimalFreeResolution bdg m of
      MathError.Undetermined u => MathError.Undetermined u
    | MathError.Decided res =>
        let val len = Vector.length (#ranks res) in
          if len = 0 then MathError.Decided ~1
          else MathError.Decided (len - 1)
        end

  fun depth (bdg : budget) (m : 'a pmodule) : (int, 'a mod_elt list) MathError.decision =
    case projectiveDimension bdg m of
      MathError.Undetermined u => MathError.Undetermined u
    | MathError.Decided pdim =>
        let val n = Vector.length (#vars (#spec m)) in
          if pdim < 0 then MathError.Decided n
          else MathError.Decided (n - pdim)
        end

  fun polyShiftT (p : IntPoly.t, k : int) : IntPoly.t =
    if IntPoly.isZero p orelse k <= 0 then p
    else
      let
        val cs = IntPoly.toCoeffs p
        val len = Vector.length cs
      in
        IntPoly.fromCoeffs (Vector.tabulate (len + k, fn i =>
          if i < k then zeroI else Vector.sub (cs, i - k)))
      end

  fun reduceHilbert (num0 : IntPoly.t, denExp0 : int) : {numerator : IntPoly.t, denominatorExp : int} =
    if IntPoly.isZero num0 then {numerator = IntPoly.zero, denominatorExp = 0}
    else
      let
        fun loop (p, d) =
          if d <= 0 then {numerator = p, denominatorExp = 0}
          else if IntPoly.eval (p, oneI) = zeroI then
            (case IntPoly.exactDiv (p, oneMinusT) of
               SOME q => loop (q, d - 1)
             | NONE => {numerator = p, denominatorExp = d})
          else {numerator = p, denominatorExp = d}
      in
        loop (num0, denExp0)
      end

  fun hilbertSeries (bdg : budget) (m : 'a pmodule)
        : ({numerator : IntPoly.t, denominatorExp : int}, 'a mod_elt list) MathError.decision =
    let
      val () = validateBudget ("PModule.hilbertSeries", bdg)
      val n = Vector.length (#vars (#spec m))
    in
      case minimalFreeResolution bdg m of
        MathError.Undetermined u => MathError.Undetermined u
      | MathError.Decided res =>
          let
            val shVec = #shifts res
            val minShiftVal =
              Vector.foldl (fn (shs, acc) =>
                Vector.foldl (fn (a, mn) => Int.min (a, mn)) acc shs) 0 shVec
            val offset = if minShiftVal < 0 then ~minShiftVal else 0
            val num =
              Vector.foldli (fn (i, shs, acc) =>
                let
                  val sign = if i mod 2 = 0 then oneI else negOneI
                in
                  Vector.foldl (fn (a, aAcc) =>
                    let
                      val term = IntPoly.scale (sign, polyShiftT (IntPoly.one, a + offset))
                    in
                      IntPoly.add (aAcc, term)
                    end) acc shs
                end) IntPoly.zero shVec
          in
            MathError.Decided (reduceHilbert (num, n))
          end
    end

  (* ---- Annihilator and Fitting Ideals ---- *)

  fun annihilator (bdg : budget) (m : 'a pmodule)
        : ('a MPoly.mpoly list, 'a mod_elt list) MathError.decision =
    let
      val () = validateBudget ("PModule.annihilator", bdg)
      val fctx = #fctx m
      val rCtx = #ring fctx
      val sp = #spec m
      val pRing : GroebnerCtx.ring = {spec = sp, order = GroebnerCtx.GrevLex}
      val oneP = MPoly.const rCtx (sp, #one rCtx)
    in
      case #kind m of
        Free =>
          if rank m = 0 then MathError.Decided [oneP]
          else MathError.Decided []
      | Sub =>
          if List.null (#relations m) then
            if isZero bdg m then MathError.Decided [oneP]
            else MathError.Decided []
          else
            (* Subquotient <gs> / <rels>: cap_{g in gs} (rels :_P g) *)
            let
              val r = rank m
              val rels = List.filter (fn v => not (isZeroModElt v)) (#relations m)
              val gs = List.filter (fn v => not (isZeroModElt v)) (#gens m)
              fun colonIdealForVec (v : 'a mod_elt) =
                case computeSyzygiesOfList (bdg, fctx, sp, #order m, r, v :: rels) of
                  MathError.Undetermined u => MathError.Undetermined u
                | MathError.Decided syzs =>
                    let
                      val idealGens =
                        List.filter (fn p => not (MPoly.isZero p))
                          (List.map (fn s => Vector.sub (s, 0)) syzs)
                    in
                      MathError.Decided (PolyIdeal.fromGens fctx (pRing, idealGens))
                    end
              fun loop ([], accId) =
                    (case PolyIdeal.groebnerBasis bdg fctx accId of
                       MathError.Undetermined {reason, ...} =>
                         MathError.Undetermined {reason = reason, partial = []}
                     | MathError.Decided (_, gb) =>
                         MathError.Decided (List.map (GroebnerCtx.toMPoly rCtx) gb))
                | loop (g :: rest, accId) =
                    case colonIdealForVec g of
                      MathError.Undetermined u => MathError.Undetermined u
                    | MathError.Decided cId =>
                        (case PolyIdeal.intersect bdg fctx (accId, cId) of
                           MathError.Undetermined {reason, ...} =>
                             MathError.Undetermined {reason = reason, partial = []}
                         | MathError.Decided acc' => loop (rest, acc'))
            in
              loop (gs, PolyIdeal.fromGens fctx (pRing, [oneP]))
            end
      | Quot =>
          let
            val r = rank m
            val rels = List.filter (fn v => not (isZeroModElt v)) (#relations m)
            val gs = List.filter (fn v => not (isZeroModElt v)) (#gens m)
            fun colonIdealForVec (v : 'a mod_elt) =
              case computeSyzygiesOfList (bdg, fctx, sp, #order m, r, v :: rels) of
                MathError.Undetermined u => MathError.Undetermined u
              | MathError.Decided syzs =>
                  let
                    val idealGens =
                      List.filter (fn p => not (MPoly.isZero p))
                        (List.map (fn s => Vector.sub (s, 0)) syzs)
                  in
                    MathError.Decided (PolyIdeal.fromGens fctx (pRing, idealGens))
                  end
            fun loop ([], accId) =
                  (case PolyIdeal.groebnerBasis bdg fctx accId of
                     MathError.Undetermined {reason, ...} =>
                       MathError.Undetermined {reason = reason, partial = []}
                   | MathError.Decided (_, gb) =>
                       MathError.Decided (List.map (GroebnerCtx.toMPoly rCtx) gb))
              | loop (g :: rest, accId) =
                  case colonIdealForVec g of
                    MathError.Undetermined u => MathError.Undetermined u
                  | MathError.Decided cId =>
                      (case PolyIdeal.intersect bdg fctx (accId, cId) of
                         MathError.Undetermined {reason, ...} =>
                           MathError.Undetermined {reason = reason, partial = []}
                       | MathError.Decided acc' => loop (rest, acc'))
          in
            loop (gs, PolyIdeal.fromGens fctx (pRing, [oneP]))
          end
    end

  fun detMPoly (rCtx : 'a RingCtx.ring_ctx, sp : MPoly.ring_spec,
                mat : 'a MPoly.mpoly vector vector) : 'a MPoly.mpoly =
    let
      val k = Vector.length mat
    in
      if k = 0 then MPoly.const rCtx (sp, #one rCtx)
      else if k = 1 then Vector.sub (Vector.sub (mat, 0), 0)
      else if k = 2 then
        let
          val a = Vector.sub (Vector.sub (mat, 0), 0)
          val b = Vector.sub (Vector.sub (mat, 0), 1)
          val c = Vector.sub (Vector.sub (mat, 1), 0)
          val d = Vector.sub (Vector.sub (mat, 1), 1)
        in
          MPoly.sub rCtx (MPoly.mul rCtx (a, d), MPoly.mul rCtx (b, c))
        end
      else
        let
          fun loop (col, acc) =
            if col >= k then acc
            else
              let val entry = Vector.sub (Vector.sub (mat, 0), col) in
                if MPoly.isZero entry then loop (col + 1, acc)
                else
                  let
                    val subMat =
                      Vector.tabulate (k - 1, fn r =>
                        Vector.tabulate (k - 1, fn c =>
                          Vector.sub (Vector.sub (mat, r + 1), if c < col then c else c + 1)))
                    val minor = detMPoly (rCtx, sp, subMat)
                    val prod = MPoly.mul rCtx (entry, minor)
                    val acc' = if col mod 2 = 0 then MPoly.add rCtx (acc, prod)
                               else MPoly.sub rCtx (acc, prod)
                  in
                    loop (col + 1, acc')
                  end
              end
        in
          loop (0, MPoly.zero sp)
        end
    end

  fun chooseK (n : int, k : int) : int list list =
    if k = 0 then [[]]
    else if k > n then []
    else
      let
        fun go (start, left) =
          if left = 0 then [[]]
          else if start > n - left then []
          else
            List.map (fn rs => start :: rs) (go (start + 1, left - 1))
            @ go (start + 1, left)
      in
        go (0, k)
      end

  fun fittingIdeal (bdg : budget) (m : 'a pmodule, k : int)
        : ('a MPoly.mpoly list, 'a mod_elt list) MathError.decision =
    let
      val () = validateBudget ("PModule.fittingIdeal", bdg)
      val () =
        if k < 0 then
          MathError.raiseError (MathError.Domain, "PModule.fittingIdeal", "index k must be >= 0")
        else ()
      val fctx = #fctx m
      val rCtx = #ring fctx
      val sp = #spec m
      val pRing : GroebnerCtx.ring = {spec = sp, order = GroebnerCtx.GrevLex}
      val oneP = MPoly.const rCtx (sp, #one rCtx)
    in
      case initialPresentation bdg m of
        MathError.Undetermined u => MathError.Undetermined u
      | MathError.Decided (sh0, rels) =>
          let
            val rPres = Vector.length sh0
            val sz = rPres - k
          in
            if sz <= 0 then MathError.Decided [oneP]
            else
              let
                val mat = Vector.fromList rels
                val numRows = Vector.length mat
              in
                if numRows < sz then MathError.Decided []
                else
                  let
                    val rCombs = chooseK (numRows, sz)
                    val cCombs = chooseK (rPres, sz)
                    val minors =
                      List.foldl (fn (rs, accR) =>
                        let val rV = Vector.fromList rs in
                          List.foldl (fn (cs, accC) =>
                            let
                              val cV = Vector.fromList cs
                              val subM =
                                Vector.tabulate (sz, fn i =>
                                  let val row = Vector.sub (mat, Vector.sub (rV, i)) in
                                    Vector.tabulate (sz, fn j => Vector.sub (row, Vector.sub (cV, j)))
                                  end)
                              val d = detMPoly (rCtx, sp, subM)
                            in
                              if MPoly.isZero d then accC else d :: accC
                            end) accR cCombs
                        end) [] rCombs
                  in
                    case PolyIdeal.groebnerBasis bdg fctx (PolyIdeal.fromGens fctx (pRing, minors)) of
                      MathError.Undetermined {reason, ...} =>
                        MathError.Undetermined {reason = reason, partial = []}
                    | MathError.Decided (_, gb) =>
                        MathError.Decided (List.map (GroebnerCtx.toMPoly rCtx) gb)
                  end
              end
          end
    end

  (* ---- Homological Algebra: Hom_P(M, N), Ext^k_P(M, N), Tor_k^P(M, N) ---- *)

  fun matTranspose (rows : int, cols : int, mat : 'a MPoly.mpoly vector vector)
        : 'a MPoly.mpoly vector vector =
    Vector.tabulate (cols, fn j =>
      Vector.tabulate (rows, fn i => Vector.sub (Vector.sub (mat, i), j)))

  fun matNeg (rCtx : 'a RingCtx.ring_ctx) (mat : 'a MPoly.mpoly vector vector)
        : 'a MPoly.mpoly vector vector =
    Vector.map (Vector.map (fn p => MPoly.neg rCtx p)) mat

  (* `A (x) I_q`: if A is m x n, returns (m*q) x (n*q) block matrix *)
  fun kronRightId (sp : MPoly.ring_spec)
        (m : int, n : int, a : 'a MPoly.mpoly vector vector, q : int)
        : 'a MPoly.mpoly vector vector =
    let val zP = MPoly.zero sp in
      Vector.tabulate (m * q, fn rIdx =>
        let
          val i = rIdx div q
          val u = rIdx mod q
          val rowA = Vector.sub (a, i)
        in
          Vector.tabulate (n * q, fn cIdx =>
            let val j = cIdx div q val v = cIdx mod q in
              if u = v then Vector.sub (rowA, j) else zP
            end)
        end)
    end

  (* `I_p (x) B`: if B is m x n, returns (p*m) x (p*n) block-diagonal matrix *)
  fun kronLeftId (sp : MPoly.ring_spec)
        (p : int, m : int, n : int, b : 'a MPoly.mpoly vector vector)
        : 'a MPoly.mpoly vector vector =
    let val zP = MPoly.zero sp in
      Vector.tabulate (p * m, fn rIdx =>
        let
          val block = rIdx div m
          val i = rIdx mod m
          val rowB = Vector.sub (b, i)
        in
          Vector.tabulate (p * n, fn cIdx =>
            let val cBlock = cIdx div n val j = cIdx mod n in
              if block = cBlock then Vector.sub (rowB, j) else zP
            end)
        end)
    end

  (* Compute quotient module `Z / (Z cap W)` where `Z` and `W` are row lists in `P^d` with shifts `shAmbient` *)
  fun buildSubquotientPresentation (bdg : budget, fctx : 'a RingCtx.field_ctx,
                                    sp : MPoly.ring_spec, mOrd : module_order,
                                    d : int, shAmbient : int vector,
                                    zRows0 : 'a mod_elt list, wRows0 : 'a mod_elt list)
        : ('a pmodule, 'a mod_elt list) MathError.decision =
    let
      val zRows = List.filter (fn v => not (isZeroModElt v)) zRows0
      val wRows = List.filter (fn v => not (isZeroModElt v)) wRows0
      val s = List.length zRows
    in
      if s = 0 orelse d = 0 then
        MathError.Decided (quotient (free (fctx, sp, mOrd, Vector.fromList []), []))
      else
        let
          val zSh = Vector.tabulate (s, fn i => weightedModDeg (List.nth (zRows, i), shAmbient))
        in
          case computeSyzygiesOfList (bdg, fctx, sp, TOP (baseOrderOf mOrd), d, zRows @ wRows) of
            MathError.Undetermined u => MathError.Undetermined u
          | MathError.Decided syzs =>
              let
                val relsRaw =
                  List.filter (fn v => not (isZeroModElt v))
                    (List.map (fn v => Vector.tabulate (s, fn i => Vector.sub (v, i))) syzs)
                val (minSh, minRels) = minimizeSingleStep fctx (zSh, relsRaw)
              in
                MathError.Decided (quotient (free (fctx, sp, mOrd, minSh), minRels))
              end
        end
    end

  fun homModule (bdg : budget) (m : 'a pmodule, nMod : 'a pmodule)
        : ('a pmodule, 'a mod_elt list) MathError.decision =
    let
      val () = validateBudget ("PModule.homModule", bdg)
      val () =
        if equalSpec (#spec m, #spec nMod) then ()
        else MathError.raiseError (MathError.RingMismatch, "PModule.homModule",
               "modules belong to different polynomial rings")
      val fctx = #fctx m
      val rCtx = #ring fctx
      val sp = #spec m
      val mOrd = #order m
    in
      case initialPresentation bdg m of
        MathError.Undetermined u => MathError.Undetermined u
      | MathError.Decided (shM0, relsM0) =>
          (case initialPresentation bdg nMod of
             MathError.Undetermined u => MathError.Undetermined u
           | MathError.Decided (shN0, relsN0) =>
               let
                 val (shM, relsM) = minimizeSingleStep fctx (shM0, relsM0)
                 val (shN, relsN) = minimizeSingleStep fctx (shN0, relsN0)
                 val p0 = Vector.length shM
                 val p1 = List.length relsM
                 val q0 = Vector.length shN
                 val q1 = List.length relsN
               in
                 if p0 = 0 orelse q0 = 0 then
                   MathError.Decided (quotient (free (fctx, sp, mOrd, Vector.fromList []), []))
                 else
                   let
                     val homAmbSh =
                       Vector.tabulate (p0 * q0, fn idx =>
                         Vector.sub (shN, idx mod q0) - Vector.sub (shM, idx div q0))
                     val matB = Vector.fromList relsN
                     val wMat = kronLeftId sp (p0, q1, q0, matB)
                     val wRows = Vector.foldr (op ::) [] wMat
                   in
                     if p1 = 0 then
                       (* M is free P^{p0}, so Hom(M, N) = N^{p0} *)
                       let
                         val (minSh, minRels) = minimizeSingleStep fctx (homAmbSh, wRows)
                       in
                         MathError.Decided (quotient (free (fctx, sp, mOrd, minSh), minRels))
                       end
                     else
                       let
                         val matA = Vector.fromList relsM
                         val matAT = matTranspose (p1, p0, matA)
                         val topBlock = kronRightId sp (p0, p1, matAT, q0)
                         val botBlock = matNeg rCtx (kronLeftId sp (p1, q1, q0, matB))
                         val stacked = Vector.foldr (op ::) (Vector.foldr (op ::) [] botBlock) topBlock
                       in
                         case computeSyzygiesOfList (bdg, fctx, sp, TOP (baseOrderOf mOrd), p1 * q0, stacked) of
                           MathError.Undetermined u => MathError.Undetermined u
                         | MathError.Decided syzs =>
                             let
                               val zRows =
                                 List.map (fn v => Vector.tabulate (p0 * q0, fn i => Vector.sub (v, i))) syzs
                             in
                               buildSubquotientPresentation (bdg, fctx, sp, mOrd, p0 * q0, homAmbSh, zRows, wRows)
                             end
                       end
                   end
               end)
    end

  fun extModule (bdg : budget) (k : int, m : 'a pmodule, nMod : 'a pmodule)
        : ('a pmodule, 'a mod_elt list) MathError.decision =
    let
      val () = validateBudget ("PModule.extModule", bdg)
      val () =
        if k < 0 then
          MathError.raiseError (MathError.Domain, "PModule.extModule", "homological degree k must be >= 0")
        else ()
      val () =
        if equalSpec (#spec m, #spec nMod) then ()
        else MathError.raiseError (MathError.RingMismatch, "PModule.extModule",
               "modules belong to different polynomial rings")
      val fctx = #fctx m
      val rCtx = #ring fctx
      val sp = #spec m
      val mOrd = #order m
    in
      if k = 0 then homModule bdg (m, nMod)
      else
        case minimalFreeResolution bdg m of
          MathError.Undetermined u => MathError.Undetermined u
        | MathError.Decided res =>
            let
              val pLen = Vector.length (#ranks res) - 1
            in
              if k > pLen then
                MathError.Decided (quotient (free (fctx, sp, mOrd, Vector.fromList []), []))
              else
                case initialPresentation bdg nMod of
                  MathError.Undetermined u => MathError.Undetermined u
                | MathError.Decided (shN0, relsN0) =>
                    let
                      val (shN, relsN) = minimizeSingleStep fctx (shN0, relsN0)
                      val q0 = Vector.length shN
                      val q1 = List.length relsN
                    in
                      if q0 = 0 then
                        MathError.Decided (quotient (free (fctx, sp, mOrd, Vector.fromList []), []))
                      else
                        let
                          val rk = Vector.sub (#ranks res, k)
                          val rkMinus1 = Vector.sub (#ranks res, k - 1)
                          val shK = Vector.sub (#shifts res, k)
                          val ambDim = rk * q0
                          val ambSh =
                            Vector.tabulate (ambDim, fn idx =>
                              Vector.sub (shN, idx mod q0) - Vector.sub (shK, idx div q0))
                          val matB = Vector.fromList relsN
                          (* d_k : F_k -> F_{k-1} is rk x rkMinus1; d_k^T (x) I_{q0} is (rkMinus1*q0) x (rk*q0) *)
                          val dk = Vector.sub (#differentials res, k - 1)
                          val dkT = matTranspose (rk, rkMinus1, dk)
                          val coboundRows = Vector.foldr (op ::) [] (kronRightId sp (rkMinus1, rk, dkT, q0))
                          val zeroNRows = Vector.foldr (op ::) [] (kronLeftId sp (rk, q1, q0, matB))
                          val wRows = coboundRows @ zeroNRows
                        in
                          if k = pLen then
                            (* No d_{k+1}, so all of P^{rk * q0} are cocycles *)
                            let
                              val (minSh, minRels) = minimizeSingleStep fctx (ambSh, wRows)
                            in
                              MathError.Decided (quotient (free (fctx, sp, mOrd, minSh), minRels))
                            end
                          else
                            let
                              val rkPlus1 = Vector.sub (#ranks res, k + 1)
                              val dk1 = Vector.sub (#differentials res, k)
                              val dk1T = matTranspose (rkPlus1, rk, dk1)
                              val topBlock = kronRightId sp (rk, rkPlus1, dk1T, q0)
                              val botBlock = matNeg rCtx (kronLeftId sp (rkPlus1, q1, q0, matB))
                              val stacked =
                                Vector.foldr (op ::) (Vector.foldr (op ::) [] botBlock) topBlock
                            in
                              case computeSyzygiesOfList (bdg, fctx, sp, TOP (baseOrderOf mOrd), rkPlus1 * q0, stacked) of
                                MathError.Undetermined u => MathError.Undetermined u
                              | MathError.Decided syzs =>
                                  let
                                    val zRows =
                                      List.map (fn v => Vector.tabulate (ambDim, fn i => Vector.sub (v, i))) syzs
                                  in
                                    buildSubquotientPresentation (bdg, fctx, sp, mOrd, ambDim, ambSh, zRows, wRows)
                                  end
                            end
                        end
                    end
            end
    end

  fun torModule (bdg : budget) (k : int, m : 'a pmodule, nMod : 'a pmodule)
        : ('a pmodule, 'a mod_elt list) MathError.decision =
    let
      val () = validateBudget ("PModule.torModule", bdg)
      val () =
        if k < 0 then
          MathError.raiseError (MathError.Domain, "PModule.torModule", "homological degree k must be >= 0")
        else ()
      val () =
        if equalSpec (#spec m, #spec nMod) then ()
        else MathError.raiseError (MathError.RingMismatch, "PModule.torModule",
               "modules belong to different polynomial rings")
      val fctx = #fctx m
      val rCtx = #ring fctx
      val sp = #spec m
      val mOrd = #order m
    in
      case minimalFreeResolution bdg m of
        MathError.Undetermined u => MathError.Undetermined u
      | MathError.Decided res =>
          let
            val pLen = Vector.length (#ranks res) - 1
          in
            if k > pLen then
              MathError.Decided (quotient (free (fctx, sp, mOrd, Vector.fromList []), []))
            else
              case initialPresentation bdg nMod of
                MathError.Undetermined u => MathError.Undetermined u
              | MathError.Decided (shN0, relsN0) =>
                  let
                    val (shN, relsN) = minimizeSingleStep fctx (shN0, relsN0)
                    val q0 = Vector.length shN
                    val q1 = List.length relsN
                  in
                    if q0 = 0 then
                      MathError.Decided (quotient (free (fctx, sp, mOrd, Vector.fromList []), []))
                    else
                      let
                        val rk = Vector.sub (#ranks res, k)
                        val shK = Vector.sub (#shifts res, k)
                        val ambDim = rk * q0
                        val ambSh =
                          Vector.tabulate (ambDim, fn idx =>
                            Vector.sub (shK, idx div q0) + Vector.sub (shN, idx mod q0))
                        val matB = Vector.fromList relsN
                        val zeroNRows = Vector.foldr (op ::) [] (kronLeftId sp (rk, q1, q0, matB))
                        val boundRows =
                          if k < pLen then
                            let
                              val rkPlus1 = Vector.sub (#ranks res, k + 1)
                              val dk1 = Vector.sub (#differentials res, k)
                            in
                              Vector.foldr (op ::) [] (kronRightId sp (rkPlus1, rk, dk1, q0))
                            end
                          else []
                        val wRows = boundRows @ zeroNRows
                      in
                        if k = 0 then
                          (* Tor_0(M, N) = M (x)_P N = P^{r0 * q0} / (im(d1 (x) I_{q0}) + I_{r0} (x) B) *)
                          let
                            val (minSh, minRels) = minimizeSingleStep fctx (ambSh, wRows)
                          in
                            MathError.Decided (quotient (free (fctx, sp, mOrd, minSh), minRels))
                          end
                        else
                          let
                            val rkMinus1 = Vector.sub (#ranks res, k - 1)
                            val dk = Vector.sub (#differentials res, k - 1)
                            val topBlock = kronRightId sp (rk, rkMinus1, dk, q0)
                            val botBlock = matNeg rCtx (kronLeftId sp (rkMinus1, q1, q0, matB))
                            val stacked =
                              Vector.foldr (op ::) (Vector.foldr (op ::) [] botBlock) topBlock
                          in
                            case computeSyzygiesOfList (bdg, fctx, sp, TOP (baseOrderOf mOrd), rkMinus1 * q0, stacked) of
                              MathError.Undetermined u => MathError.Undetermined u
                            | MathError.Decided syzs =>
                                let
                                  val zRows =
                                    List.map (fn v => Vector.tabulate (ambDim, fn i => Vector.sub (v, i))) syzs
                                in
                                  buildSubquotientPresentation (bdg, fctx, sp, mOrd, ambDim, ambSh, zRows, wRows)
                                end
                          end
                      end
                  end
          end
    end
end
