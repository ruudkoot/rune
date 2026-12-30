(* `K`-additive codes over finite extension fields `F_{q^r}` (`K = F_q`), with
   trace-Euclidean, trace-Hermitian, and symplectic inner products, duals,
   self-orthogonality, exact weight enumerators, minimum Hamming weights, and
   nauty permutation automorphism groups (Magma V2.30 Chapter `H170`).

   Implements: ADD_CODE *)
structure AddCode :> ADD_CODE =
struct
  structure FF = FiniteField
  structure MC = MatCtx

  val z0 : IntInf.int = IntInf.fromInt 0
  val z1 : IntInf.int = IntInf.fromInt 1
  val z2 : IntInf.int = IntInf.fromInt 2

  type codeword = FF.elt vector
  type weight_dist = (int * IntInf.int) list

  datatype inner_product =
      TraceEuclidean
    | TraceHermitian
    | Symplectic

  type min_weight_result = {
    distance : int,
    witness : codeword option
  }

  type min_weight_partial = {
    upperBound : int,
    bestWitness : codeword option,
    nodesVisited : int
  }

  type aut_group = {
    generators : Perm.t list,
    order : IntInf.int,
    orbits : int list list
  }

  type ext_bridge = {
    extF : FF.field,
    baseF : FF.field,
    r : int,
    emb : FF.morphism,
    invEmb : FF.morphism,
    toBase : FF.elt -> FF.elt vector,
    fromBase : FF.elt vector -> FF.elt
  }

  datatype t = AC of {
    bridge : ext_bridge,
    n : int,
    kDim : int,
    baseMat : FF.elt MC.mat,  (* canonical RREF kDim x (n*r) over baseF *)
    extMat : FF.elt MC.mat    (* kDim x n over extF *)
  }

  fun powInf (b : IntInf.int, e : int) : IntInf.int =
    if e <= 0 then z1
    else
      let
        fun go (base, k, acc) =
          let
            val acc' = if k mod 2 = 1 then IntInf.* (acc, base) else acc
            val k' = k div 2
          in
            if k' = 0 then acc'
            else go (IntInf.* (base, base), k', acc')
          end
      in go (b, e, z1) end

  fun powInfChecked (b : IntInf.int, e : int, cap : IntInf.int) : IntInf.int option =
    if e < 0 then NONE
    else if e = 0 then if IntInf.<= (z1, cap) then SOME z1 else NONE
    else
      let
        fun go (base, k, acc) =
          if IntInf.> (acc, cap) then NONE
          else if k = 0 then SOME acc
          else
            let val acc' = if k mod 2 = 1 then IntInf.* (acc, base) else acc
            in
              if IntInf.> (acc', cap) then NONE
              else
                let val k' = k div 2
                in if k' = 0 then SOME acc' else go (IntInf.* (base, base), k', acc') end
            end
      in go (b, e, z1) end

  fun sameField (f1 : FF.field, f2 : FF.field) : bool =
    FF.prime f1 = FF.prime f2 andalso
    FF.degree f1 = FF.degree f2 andalso
    FF.modulusPoly f1 = FF.modulusPoly f2

  fun makeBridge (oper : string, baseF : FF.field, extF : FF.field) : ext_bridge =
    let
      val p = FF.prime baseF
      val baseDeg = FF.degree baseF
      val extDeg = FF.degree extF
      val () =
        if p <> FF.prime extF orelse extDeg mod baseDeg <> 0 then
          MathError.raiseError (MathError.Domain, oper, "baseField does not embed into extField")
        else ()
      val r = extDeg div baseDeg
      val emb = FF.embed (baseF, extF)
      val invEmb = FF.invMap emb
    in
      if r = 1 then
        {
          extF = extF,
          baseF = baseF,
          r = 1,
          emb = emb,
          invEmb = invEmb,
          toBase = fn x => Vector.fromList [FF.applyMap (invEmb, x)],
          fromBase = fn v => FF.applyMap (emb, Vector.sub (v, 0))
        }
      else
        let
          val pField = FF.init (p, 1)
          val pFctx = FF.fieldCtx pField
          val baseGen = FF.gen baseF
          val extGen = FF.gen extF
          val extPows = Vector.tabulate (r, fn j => FF.pow (extF, extGen, IntInf.fromInt j))
          fun toFpVec (x : FF.elt) : FF.elt vector =
            let val cs = FF.toCoeffs (extF, x)
            in Vector.tabulate (extDeg, fn i =>
              if i < Vector.length cs then FF.ofInt (pField, Vector.sub (cs, i)) else FF.zero pField) end
          val basisMat = Vector.tabulate (extDeg, fn idx =>
            let
              val j = idx div baseDeg
              val i = idx mod baseDeg
              val bi = FF.pow (baseF, baseGen, IntInf.fromInt i)
            in
              toFpVec (FF.mul (extF, FF.applyMap (emb, bi), Vector.sub (extPows, j)))
            end)
          val invBasis =
            case MC.invOpt pFctx basisMat of
              SOME m => m
            | NONE => MathError.raiseError (MathError.Singular, oper, "failed to invert relative field basis")
          fun toBase (x : FF.elt) : FF.elt vector =
            let
              val v = toFpVec x
              val prod = Vector.sub (MC.mul (#ring pFctx) (Vector.fromList [v], invBasis), 0)
            in
              Vector.tabulate (r, fn j =>
                let
                  val cs = Vector.tabulate (baseDeg, fn i =>
                    let val c = FF.toCoeffs (pField, Vector.sub (prod, j * baseDeg + i))
                    in if Vector.length c = 0 then z0 else Vector.sub (c, 0) end)
                in
                  FF.fromCoeffs (baseF, cs)
                end)
            end
          fun fromBase (v : FF.elt vector) : FF.elt =
            let
              fun go (j, acc) =
                if j >= r then acc
                else
                  let val cj = Vector.sub (v, j)
                  in
                    if FF.isZero cj then go (j + 1, acc)
                    else go (j + 1, FF.add (extF, acc, FF.mul (extF, FF.applyMap (emb, cj), Vector.sub (extPows, j))))
                  end
            in
              go (0, FF.zero extF)
            end
        in
          {extF = extF, baseF = baseF, r = r, emb = emb, invEmb = invEmb, toBase = toBase, fromBase = fromBase}
        end
    end

  fun flattenWord (br : ext_bridge, n : int, w : codeword) : FF.elt vector =
    let
      val r = #r br
      val arr = Array.array (n * r, FF.zero (#baseF br))
      fun fill j =
        if j >= n then ()
        else
          let val cs = (#toBase br) (Vector.sub (w, j))
          in
            Vector.appi (fn (a, c) => Array.update (arr, j * r + a, c)) cs;
            fill (j + 1)
          end
      val () = fill 0
    in
      Array.vector arr
    end

  fun unflattenWord (br : ext_bridge, n : int, v : FF.elt vector) : codeword =
    let
      val r = #r br
    in
      Vector.tabulate (n, fn j =>
        (#fromBase br) (Vector.tabulate (r, fn a => Vector.sub (v, j * r + a))))
    end

  fun buildFromBaseMat (br : ext_bridge, n : int, rawBase : FF.elt MC.mat) : t =
    let
      val r = #r br
      val nr = n * r
      val baseMat =
        if Vector.length rawBase = 0 orelse nr = 0 then Vector.fromList []
        else
          let
            val {echelon, rank, ...} = MC.echelonForm (FF.fieldCtx (#baseF br)) rawBase
          in
            Vector.tabulate (rank, fn i => Vector.sub (echelon, i))
          end
      val kDim = Vector.length baseMat
      val extMat = Vector.map (fn row => unflattenWord (br, n, row)) baseMat
    in
      AC {bridge = br, n = n, kDim = kDim, baseMat = baseMat, extMat = extMat}
    end

  fun fromGenerators {extField, baseField, length = n, gens} : t =
    if n < 0 then
      MathError.raiseError (MathError.Domain, "AddCode.fromGenerators", "length must be >= 0")
    else
      let
        val br = makeBridge ("AddCode.fromGenerators", baseField, extField)
        val () = MathBudget.checkMatrixDim (MathBudget.default, "AddCode.fromGenerators", List.length gens, n * #r br)
        val () = List.app (fn v =>
          if Vector.length v <> n then
            MathError.raiseError (MathError.DimensionMismatch, "AddCode.fromGenerators", "generator length <> code length")
          else ()) gens
        val rawBase = Vector.fromList (List.map (fn w => flattenWord (br, n, w)) gens)
      in
        buildFromBaseMat (br, n, rawBase)
      end

  fun fromLinearCode (baseField : FF.field, lc : LinCode.t) : t =
    let
      val extField = LinCode.field lc
      val br = makeBridge ("AddCode.fromLinearCode", baseField, extField)
      val r = #r br
      val n = LinCode.length lc
      val g = LinCode.generatorMatrix lc
      val extGen = FF.gen extField
      val pows = Vector.tabulate (r, fn j => FF.pow (extField, extGen, IntInf.fromInt j))
      val gens =
        List.concat (List.tabulate (Vector.length g, fn i =>
          let val row = Vector.sub (g, i)
          in List.tabulate (r, fn j =>
               let val pj = Vector.sub (pows, j)
               in Vector.map (fn x => FF.mul (extField, pj, x)) row end) end))
    in
      fromGenerators {extField = extField, baseField = baseField, length = n, gens = gens}
    end

  fun extField (AC {bridge, ...}) = #extF bridge
  fun baseField (AC {bridge, ...}) = #baseF bridge
  fun extDegree (AC {bridge, ...}) = #r bridge
  fun length (AC {n, ...}) = n
  fun kDimension (AC {kDim, ...}) = kDim
  fun cardinality (AC {bridge, kDim, ...}) = powInf (FF.order (#baseF bridge), kDim)
  fun generatorMatrix (AC {extMat, ...}) = extMat
  fun baseMatrix (AC {baseMat, ...}) = baseMat

  fun equal (AC a, AC b) : bool =
    sameField (#extF (#bridge a), #extF (#bridge b)) andalso
    sameField (#baseF (#bridge a), #baseF (#bridge b)) andalso
    #n a = #n b andalso
    #kDim a = #kDim b andalso
    #baseMat a = #baseMat b

  fun member (AC {bridge, n, kDim, baseMat, ...}, v : codeword) : bool =
    if Vector.length v <> n then false
    else if kDim = 0 then Vector.all FF.isZero v
    else
      let
        val fv = flattenWord (bridge, n, v)
        val nr = n * #r bridge
        val arr = Array.tabulate (nr, fn j => Vector.sub (fv, j))
        val bf = #baseF bridge
        fun reduceRow i =
          if i >= kDim then ()
          else
            let
              val row = Vector.sub (baseMat, i)
              fun findPiv j =
                if j >= nr then ~1
                else if not (FF.isZero (Vector.sub (row, j))) then j
                else findPiv (j + 1)
              val p = findPiv 0
            in
              if p >= 0 then
                let val factor = Array.sub (arr, p)
                in
                  if not (FF.isZero factor) then
                    let
                      fun subJ j =
                        if j >= nr then ()
                        else
                          let val rj = Vector.sub (row, j)
                          in
                            if not (FF.isZero rj) then
                              Array.update (arr, j, FF.sub (bf, Array.sub (arr, j), FF.mul (bf, factor, rj)))
                            else ();
                            subJ (j + 1)
                          end
                    in subJ p end
                  else ()
                end
              else ();
              reduceRow (i + 1)
            end
        val () = reduceRow 0
        fun allZero j =
          if j >= nr then true
          else if FF.isZero (Array.sub (arr, j)) then allZero (j + 1)
          else false
      in
        allZero 0
      end

  fun isSubcode (subC as AC a, supC as AC b) : bool =
    sameField (#extF (#bridge a), #extF (#bridge b)) andalso
    sameField (#baseF (#bridge a), #baseF (#bridge b)) andalso
    #n a = #n b andalso
    #kDim a <= #kDim b andalso
    Vector.all (fn row => member (supC, row)) (#extMat a)

  fun hammingWeight (v : codeword) : int =
    Vector.foldl (fn (x, acc) => if FF.isZero x then acc else acc + 1) 0 v

  (* ---- Relative trace and the three inner products ---- *)

  fun relTrace (br : ext_bridge, x : FF.elt) : FF.elt =
    let
      val r = #r br
      val extF = #extF br
      val q = FF.order (#baseF br)
      fun go (i, cur, acc) =
        if i >= r then FF.applyMap (#invEmb br, acc)
        else go (i + 1, FF.pow (extF, cur, q), FF.add (extF, acc, cur))
    in
      go (0, x, FF.zero extF)
    end

  fun sympEta (br : ext_bridge) : FF.elt =
    let
      val extF = #extF br
      val baseF = #baseF br
    in
      if FF.prime baseF = z2 then FF.one extF
      else
        let
          val {gen = prim, ...} = FF.primRoot extF
          val q = FF.order baseF
        in
          FF.pow (extF, prim, IntInf.quot (IntInf.+ (q, z1), z2))
        end
    end

  fun innerProduct (AC {bridge, n, ...}, ip : inner_product, u : codeword, v : codeword) : FF.elt =
    if Vector.length u <> n orelse Vector.length v <> n then
      MathError.raiseError (MathError.DimensionMismatch, "AddCode.innerProduct", "vector length <> code length")
    else
      let
        val extF = #extF bridge
        val baseF = #baseF bridge
        val r = #r bridge
      in
        case ip of
          TraceEuclidean =>
            let
              fun sum (j, acc) =
                if j >= n then relTrace (bridge, acc)
                else sum (j + 1, FF.add (extF, acc, FF.mul (extF, Vector.sub (u, j), Vector.sub (v, j))))
            in sum (0, FF.zero extF) end
        | TraceHermitian =>
            if r mod 2 <> 0 then
              MathError.raiseError (MathError.Domain, "AddCode.innerProduct", "TraceHermitian requires even extension degree [F:K]")
            else
              let
                val conjExp = powInf (FF.order baseF, r div 2)
                fun sum (j, acc) =
                  if j >= n then relTrace (bridge, acc)
                  else
                    let val vjConj = FF.pow (extF, Vector.sub (v, j), conjExp)
                    in sum (j + 1, FF.add (extF, acc, FF.mul (extF, Vector.sub (u, j), vjConj))) end
              in sum (0, FF.zero extF) end
        | Symplectic =>
            if r = 2 then
              let
                val eta = sympEta bridge
                val q = FF.order baseF
                fun sum (j, acc) =
                  if j >= n then relTrace (bridge, FF.mul (extF, eta, acc))
                  else
                    let val vjConj = FF.pow (extF, Vector.sub (v, j), q)
                    in sum (j + 1, FF.add (extF, acc, FF.mul (extF, Vector.sub (u, j), vjConj))) end
              in sum (0, FF.zero extF) end
            else if n mod 2 = 0 then
              let
                val m = n div 2
                fun sum (j, acc) =
                  if j >= m then relTrace (bridge, acc)
                  else
                    let
                      val term = FF.sub (extF,
                        FF.mul (extF, Vector.sub (u, j), Vector.sub (v, m + j)),
                        FF.mul (extF, Vector.sub (u, m + j), Vector.sub (v, j)))
                    in sum (j + 1, FF.add (extF, acc, term)) end
              in sum (0, FF.zero extF) end
            else
              MathError.raiseError (MathError.Domain, "AddCode.innerProduct", "Symplectic inner product requires [F:K] = 2 or even length")
      end

  fun dual (ip : inner_product, c as AC {bridge, n, kDim, extMat, ...}) : t =
    let
      val r = #r bridge
      val nr = n * r
      val baseF = #baseF bridge
      val extF = #extF bridge
      val () =
        case ip of
          TraceEuclidean => ()
        | TraceHermitian =>
            if r mod 2 <> 0 then
              MathError.raiseError (MathError.Domain, "AddCode.dual", "TraceHermitian requires even extension degree [F:K]")
            else ()
        | Symplectic =>
            if r <> 2 andalso n mod 2 <> 0 then
              MathError.raiseError (MathError.Domain, "AddCode.dual", "Symplectic dual requires [F:K] = 2 or even length")
            else ()
    in
      if nr = 0 then buildFromBaseMat (bridge, n, Vector.fromList [])
      else if kDim = 0 then
        let
          val idMat = Vector.tabulate (nr, fn i =>
            Vector.tabulate (nr, fn j => if i = j then FF.one baseF else FF.zero baseF))
        in
          buildFromBaseMat (bridge, n, idMat)
        end
      else
        let
          val zeroK = FF.zero baseF
          val oneK = FF.one baseF
          (* Standard K-basis vectors e_a in F^n for a = 0 .. nr - 1 *)
          val stdBasis = Vector.tabulate (nr, fn a =>
            let
              val kv = Vector.tabulate (nr, fn t => if t = a then oneK else zeroK)
            in
              unflattenWord (bridge, n, kv)
            end)
          (* Build (nr x kDim) matrix A where A[a, i] = ip(stdBasis[a], extMat[i]);
             then v_K in C^perp iff v_K * A = 0 over baseF! *)
          val matA = Vector.tabulate (nr, fn a =>
            let val ea = Vector.sub (stdBasis, a)
            in Vector.tabulate (kDim, fn i => innerProduct (c, ip, ea, Vector.sub (extMat, i))) end)
          val kerBase = MC.ker (FF.fieldCtx baseF) matA
        in
          buildFromBaseMat (bridge, n, kerBase)
        end
    end

  fun isSelfOrthogonal (ip : inner_product, c : t) : bool = isSubcode (c, dual (ip, c))
  fun isSelfDual (ip : inner_product, c : t) : bool = equal (c, dual (ip, c))

  (* ---- Weight enumerator and minimum weight ---- *)

  fun allBaseElems (baseF : FF.field, cap : int) : FF.elt vector =
    let
      val q = FF.order baseF
      val () =
        if IntInf.> (q, IntInf.fromInt cap) then
          MathError.raiseError (MathError.Budget, "AddCode", "base field size exceeds budget")
        else ()
      val pInt = IntInf.toInt (FF.prime baseF)
      val d = FF.degree baseF
      val qInt = IntInf.toInt q
    in
      Vector.tabulate (qInt, fn idx =>
        let
          fun coeffs (j, rem, acc) =
            if j >= d then Vector.fromList (List.rev acc)
            else coeffs (j + 1, rem div pInt, IntInf.fromInt (rem mod pInt) :: acc)
        in FF.fromCoeffs (baseF, coeffs (0, idx, [])) end)
    end

  fun directWeightDist (bdg : CodeBudget.t, AC {bridge, n, kDim, extMat, ...}) : weight_dist =
    let
      val baseF = #baseF bridge
      val extF = #extF bridge
      val emb = #emb bridge
      val q = FF.order baseF
      val cap = IntInf.fromInt (#maxCodewords bdg)
      val () =
        case powInfChecked (q, kDim, cap) of
          NONE => MathError.raiseError (MathError.Budget, "AddCode.weightDistribution", "code size exceeds budget")
        | SOME _ => ()
      val counts = Array.array (n + 1, z0)
    in
      if kDim = 0 then [(0, z1)]
      else
        let
          val elemsK = allBaseElems (baseF, #maxCodewords bdg)
          val elemsExt = Vector.map (fn a => FF.applyMap (emb, a)) elemsK
          val qInt = Vector.length elemsExt
          fun enum (idx, cur) =
            if idx >= kDim then
              let val w = hammingWeight cur
              in Array.update (counts, w, IntInf.+ (Array.sub (counts, w), z1)) end
            else
              let
                val row = Vector.sub (extMat, idx)
                fun lp si =
                  if si >= qInt then ()
                  else
                    let
                      val sc = Vector.sub (elemsExt, si)
                      val next =
                        if FF.isZero sc then cur
                        else Vector.tabulate (n, fn j =>
                          FF.add (extF, Vector.sub (cur, j), FF.mul (extF, sc, Vector.sub (row, j))))
                    in
                      enum (idx + 1, next);
                      lp (si + 1)
                    end
              in lp 0 end
          val () = enum (0, Vector.tabulate (n, fn _ => FF.zero extF))
          fun collect (w, acc) =
            if w > n then List.rev acc
            else
              let val cnt = Array.sub (counts, w)
              in if cnt = z0 then collect (w + 1, acc) else collect (w + 1, (w, cnt) :: acc) end
        in
          collect (0, [])
        end
    end

  fun weightDistribution (bdg : CodeBudget.t) (c as AC {bridge, n, kDim, ...}) : weight_dist =
    let
      val nr = n * #r bridge
    in
      if kDim <= nr - kDim then directWeightDist (bdg, c)
      else
        let
          val d = dual (TraceEuclidean, c)
          val dDist = directWeightDist (bdg, d)
        in
          LinCode.macWilliams {q = FF.order (#extF bridge), length = n, card = cardinality d, weightDist = dDist}
        end
    end

  fun weightEnumerator (bdg : CodeBudget.t) (c as AC {n, ...}) : IntPoly.t =
    let
      val dist = weightDistribution bdg c
      val arr = Array.array (n + 1, z0)
      val () = List.app (fn (w, cnt) => Array.update (arr, w, cnt)) dist
    in
      IntPoly.fromCoeffs (Array.vector arr)
    end

  fun minimumWeight (bdg : CodeBudget.t) (c as AC {bridge, n, kDim, extMat, ...})
      : (min_weight_result, min_weight_partial) MathError.decision =
    if kDim = 0 then MathError.Decided {distance = 0, witness = NONE}
    else
      let
        val baseF = #baseF bridge
        val extF = #extF bridge
        val emb = #emb bridge
        val q = FF.order baseF
        val maxNodes = #maxMinWeightNodes bdg
        val elemsK = allBaseElems (baseF, Int.max (2, maxNodes))
        val nzExt = Vector.tabulate (Vector.length elemsK - 1, fn i => FF.applyMap (emb, Vector.sub (elemsK, i + 1)))
        val nNz = Vector.length nzExt
        val zeroVec = Vector.tabulate (n, fn _ => FF.zero extF)
        (* Search combinations of w = 1 .. kDim rows, fixing first nonzero scalar = 1 *)
        fun searchW (w : int, ub0 : int, best0 : codeword option, vis0 : int) =
          if w > kDim then MathError.Decided {distance = ub0, witness = best0}
          else
            let
              fun recPick (startI, left, isFirst, cur, ub, best, vis) =
                if vis >= maxNodes then (ub, best, vis, true)
                else if left = 0 then
                  let
                    val wt = hammingWeight cur
                    val vis' = vis + 1
                  in
                    if wt > 0 andalso wt < ub then (wt, SOME cur, vis', false)
                    else (ub, best, vis', false)
                  end
                else
                  let
                    val maxI = kDim - left
                    fun loopI (i, ubA, bestA, visA) =
                      if i > maxI then (ubA, bestA, visA, false)
                      else if visA >= maxNodes then (ubA, bestA, visA, true)
                      else
                        let val row = Vector.sub (extMat, i)
                        in
                          if isFirst then
                            let
                              val next = Vector.tabulate (n, fn j => FF.add (extF, Vector.sub (cur, j), Vector.sub (row, j)))
                              val (ub1, best1, vis1, hit) = recPick (i + 1, left - 1, false, next, ubA, bestA, visA)
                            in
                              if hit then (ub1, best1, vis1, true)
                              else loopI (i + 1, ub1, best1, vis1)
                            end
                          else
                            let
                              fun loopSc (si, ubB, bestB, visB) =
                                if si >= nNz then (ubB, bestB, visB, false)
                                else if visB >= maxNodes then (ubB, bestB, visB, true)
                                else
                                  let
                                    val sc = Vector.sub (nzExt, si)
                                    val next = Vector.tabulate (n, fn j =>
                                      FF.add (extF, Vector.sub (cur, j), FF.mul (extF, sc, Vector.sub (row, j))))
                                    val (ub1, best1, vis1, hit) = recPick (i + 1, left - 1, false, next, ubB, bestB, visB)
                                  in
                                    if hit then (ub1, best1, vis1, true)
                                    else loopSc (si + 1, ub1, best1, vis1)
                                  end
                              val (ub1, best1, vis1, hit) = loopSc (0, ubA, bestA, visA)
                            in
                              if hit then (ub1, best1, vis1, true)
                              else loopI (i + 1, ub1, best1, vis1)
                            end
                        end
                  in loopI (startI, ub, best, vis) end
              val (ub1, best1, vis1, hit) = recPick (0, w, true, zeroVec, ub0, best0, vis0)
            in
              if hit then
                MathError.Undetermined {
                  reason = "additive minimum weight node budget exceeded",
                  partial = {upperBound = ub1, bestWitness = best1, nodesVisited = vis1}
                }
              else if ub1 = 1 then
                MathError.Decided {distance = 1, witness = best1}
              else
                searchW (w + 1, ub1, best1, vis1)
            end
      in
        searchW (1, n + 1, NONE, 0)
      end

  (* ---- Coordinate permutation automorphism group via nauty ---- *)

  fun orbitsFromPerms (deg : int, gens : Perm.t list) : int list list =
    if deg = 0 then []
    else
      let
        val visited = Array.array (deg, false)
        fun bfs start =
          let
            fun loop ([], acc) = ListSort.sort Int.compare acc
              | loop (x :: q, acc) =
                  let
                    fun step ([], qA, aA) = loop (qA, aA)
                      | step (g :: gs, qA, aA) =
                          let
                            val y1 = Perm.apply (g, x)
                            val y2 = Perm.apply (Perm.inv g, x)
                            val (q1, a1) =
                              if not (Array.sub (visited, y1 - 1)) then
                                (Array.update (visited, y1 - 1, true); (y1 :: qA, y1 :: aA))
                              else (qA, aA)
                            val (q2, a2) =
                              if not (Array.sub (visited, y2 - 1)) then
                                (Array.update (visited, y2 - 1, true); (y2 :: q1, y2 :: a1))
                              else (q1, a1)
                          in step (gs, q2, a2) end
                  in step (gens, q, acc) end
            val () = Array.update (visited, start - 1, true)
          in loop ([start], [start]) end
        fun allOrbs (i, acc) =
          if i > deg then List.rev acc
          else if Array.sub (visited, i - 1) then allOrbs (i + 1, acc)
          else allOrbs (i + 1, bfs i :: acc)
      in allOrbs (1, []) end

  fun dedupPerms (ps : Perm.t list) : Perm.t list =
    let
      fun go ([], acc) = List.rev acc
        | go (p :: rest, acc) =
            if Perm.isIdentity p orelse List.exists (fn q => q = p) acc then go (rest, acc)
            else go (rest, p :: acc)
    in go (ps, []) end

  fun symGroupGens (n : int) : Perm.t list =
    if n <= 1 then []
    else if n = 2 then [Perm.fromCycles (2, [[1, 2]])]
    else [Perm.fromCycles (n, [[1, 2]]), Perm.fromCycles (n, [List.tabulate (n, fn i => i + 1)])]

  fun automorphismGroup (bdg : CodeBudget.t) (c as AC {bridge, n, kDim, ...}) : aut_group =
    let
      val nr = n * #r bridge
    in
      if n = 0 then {generators = [], order = z1, orbits = []}
      else if kDim = 0 orelse kDim = nr then
        let val gens = symGroupGens n
        in {generators = gens, order = Comb.factorial n, orbits = orbitsFromPerms (n, gens)} end
      else
        let
          val target as AC {extMat, kDim = tk, ...} =
            if kDim <= nr - kDim then c else dual (TraceEuclidean, c)
          val baseF = #baseF bridge
          val extF = #extF bridge
          val emb = #emb bridge
          val qK = FF.order baseF
          val () =
            case powInfChecked (qK, tk, IntInf.fromInt (#maxCodewords bdg)) of
              NONE => MathError.raiseError (MathError.Budget, "AddCode.automorphismGroup", "code size exceeds budget")
            | SOME _ => ()
          val buckets = Array.array (n + 1, [] : codeword list)
          val elemsK = allBaseElems (baseF, #maxCodewords bdg)
          val elemsExt = Vector.map (fn a => FF.applyMap (emb, a)) elemsK
          val qInt = Vector.length elemsExt
          fun enum (idx, cur) =
            if idx >= tk then
              let val w = hammingWeight cur
              in if w > 0 then Array.update (buckets, w, cur :: Array.sub (buckets, w)) else () end
            else
              let
                val row = Vector.sub (extMat, idx)
                fun lp si =
                  if si >= qInt then ()
                  else
                    let
                      val sc = Vector.sub (elemsExt, si)
                      val next =
                        if FF.isZero sc then cur
                        else Vector.tabulate (n, fn j =>
                          FF.add (extF, Vector.sub (cur, j), FF.mul (extF, sc, Vector.sub (row, j))))
                    in enum (idx + 1, next); lp (si + 1) end
              in lp 0 end
          val () = enum (0, Vector.tabulate (n, fn _ => FF.zero extF))
          (* Collect smallest-weight K-spanning codeword set incrementally (no matrix row limit) *)
          val nr = n * #r bridge
          fun insertBase (v : FF.elt vector, basis : (int * FF.elt vector) list) : (int * FF.elt vector) list * bool =
            let
              val arr = Array.tabulate (nr, fn j => Vector.sub (v, j))
              fun red [] = ()
                | red ((p, bRow) :: rest) =
                    let val fac = Array.sub (arr, p)
                    in
                      if not (FF.isZero fac) then
                        let
                          fun subJ j =
                            if j >= nr then ()
                            else
                              let val bj = Vector.sub (bRow, j)
                              in
                                if not (FF.isZero bj) then
                                  Array.update (arr, j, FF.sub (baseF, Array.sub (arr, j), FF.mul (baseF, fac, bj)))
                                else ();
                                subJ (j + 1)
                              end
                        in subJ p end
                      else ();
                      red rest
                    end
              val () = red basis
              fun findP j =
                if j >= nr then ~1
                else if not (FF.isZero (Array.sub (arr, j))) then j
                else findP (j + 1)
              val p = findP 0
            in
              if p < 0 then (basis, false)
              else
                let
                  val invP = FF.inv (baseF, Array.sub (arr, p))
                  val normRow = Vector.tabulate (nr, fn j =>
                    if j < p then FF.zero baseF
                    else FF.mul (baseF, invP, Array.sub (arr, j)))
                in
                  ((p, normRow) :: basis, true)
                end
            end
          fun addBuckets (w, acc, basis, curRank) =
            if curRank >= tk orelse w > n then acc
            else
              let val ws = Array.sub (buckets, w)
              in
                if null ws then addBuckets (w + 1, acc, basis, curRank)
                else
                  let
                    fun scan ([], b, rk) = (b, rk)
                      | scan (cw :: rest, b, rk) =
                          if rk >= tk then (b, rk)
                          else
                            let val (b', added) = insertBase (flattenWord (bridge, n, cw), b)
                            in scan (rest, b', if added then rk + 1 else rk) end
                    val (newBasis, newRank) = scan (ws, basis, curRank)
                  in
                    addBuckets (w + 1, ws @ acc, newBasis, newRank)
                  end
              end
          val words = addBuckets (1, [], [], 0)
          val allExt = allBaseElems (extF, #maxCodewords bdg)
          val nzExt = Vector.tabulate (Vector.length allExt - 1, fn i => Vector.sub (allExt, i + 1))
          val qExt1 = Vector.length nzExt
          fun extIdx a =
            let fun lp i = if Vector.sub (nzExt, i) = a then i else lp (i + 1)
            in lp 0 end
          val numW = List.length words
          (* Node layout: 0..n-1 coord hubs (color 0), n..n+n*qExt1-1 value nodes v(j,a) (color a+1), words (color qExt1+2) *)
          val valBase = n
          val wordBase = n + n * qExt1
          val nodeCount = wordBase + numW
          val colors = Vector.tabulate (nodeCount, fn u =>
            if u < valBase then 0
            else if u < wordBase then ((u - valBase) mod qExt1) + 1
            else qExt1 + 2)
          val edges =
            let
              fun addHubs (j, acc) =
                if j >= n then acc
                else
                  let
                    fun addVals (a, eAcc) =
                      if a >= qExt1 then eAcc
                      else addVals (a + 1, (j, valBase + j * qExt1 + a) :: eAcc)
                  in addHubs (j + 1, addVals (0, acc)) end
              fun addWords (_, [], acc) = acc
                | addWords (wi, cw :: rest, acc) =
                    let
                      val wn = wordBase + wi
                      fun cols (j, eAcc) =
                        if j >= n then eAcc
                        else
                          let val cj = Vector.sub (cw, j)
                          in
                            if FF.isZero cj then cols (j + 1, eAcc)
                            else cols (j + 1, (wn, valBase + j * qExt1 + extIdx cj) :: eAcc)
                          end
                    in addWords (wi + 1, rest, cols (0, acc)) end
            in
              addWords (0, words, addHubs (0, []))
            end
          val g = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = nodeCount, edges = edges}
          val lim : GraphLimits.limits = {
            maxNodes = #maxNodes GraphLimits.defaultLimits,
            maxEdges = #maxEdges GraphLimits.defaultLimits,
            maxCrossings = #maxCrossings GraphLimits.defaultLimits,
            maxIsoStates = Int.max (200000, #maxMinWeightNodes bdg * 4),
            exactBudget = #exactBudget GraphLimits.defaultLimits
          }
          val res =
            (GraphIso.canonicalNauty {limits = lim, nodeColors = SOME colors} (GraphCsr.fullView g))
            handle GraphError.GraphError {code = GraphError.LimitExceeded, message} =>
              MathError.raiseError (MathError.Budget, "AddCode.automorphismGroup", message)
          val gens = dedupPerms (List.map (fn gVec =>
            Perm.fromImages (Vector.tabulate (n, fn j => Vector.sub (gVec, j) + 1))) (#generators res))
        in
          {generators = gens, order = #groupSize res, orbits = orbitsFromPerms (n, gens)}
        end
    end
end
