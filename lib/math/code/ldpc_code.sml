(* Low-Density Parity-Check (LDPC) binary codes stored directly in
   `SparseExactCore.csr`, with Gallager, Margulis, and quasi-cyclic
   constructions, Tanner graphs, exact girth, and bounded LLR sum-product and
   min-sum belief-propagation decoding (Magma V2.30 Chapter `H167`).

   Implements: LDPC_CODE *)
structure LdpcCode :> LDPC_CODE =
struct
  structure SE = SparseExactCore

  val gf2Fctx : bool RingCtx.field_ctx = #field RingCtx.gf2FiniteFieldCtx
  val gf2Rctx : bool RingCtx.ring_ctx = #ring gf2Fctx

  datatype t = L of {
    h : bool SE.csr
  }

  type bp_result = {
    codeword : bool vector,
    converged : bool,
    iterations : int,
    syndromeWeight : int
  }

  type degree_dist = {
    varDegrees : (int * int) list,
    checkDegrees : (int * int) list
  }

  fun fromParityCheck (h : bool SE.csr) : t = L {h = h}

  fun fromTriplets {rows, cols, ones} : t =
    let
      val entries = List.map (fn (i, j) => (i, j, true)) ones
      val csr = SE.fromTriplets gf2Rctx {rows = rows, cols = cols, entries = entries}
    in
      L {h = csr}
    end

  fun gallager (bdg : CodeBudget.t) {n, colWeight, rowWeight, seed} : t =
    if n < 1 orelse colWeight < 2 orelse rowWeight < 2 orelse n mod rowWeight <> 0 then
      MathError.raiseError (MathError.Domain, "LdpcCode.gallager", "require n >= 1, colWeight >= 2, rowWeight >= 2, rowWeight | n")
    else
      let
        val mBlock = n div rowWeight
        val m = colWeight * mBlock
        val () = CodeBudget.checkCodewords (bdg, "LdpcCode.gallager", n)
        val () = CodeBudget.checkCodewords (bdg, "LdpcCode.gallager", m)
        (* Fisher-Yates shuffle using Random.fromSeed *)
        fun shuffle (rng0 : Random.gen) : int vector * Random.gen =
          let
            val arr = Array.tabulate (n, fn i => i)
            fun loop (i, rng) =
              if i <= 0 then (Array.vector arr, rng)
              else
                let
                  val (j, rng') = Random.int (0, i) rng
                  val tmp = Array.sub (arr, i)
                in
                  Array.update (arr, i, Array.sub (arr, j));
                  Array.update (arr, j, tmp);
                  loop (i - 1, rng')
                end
          in
            loop (n - 1, rng0)
          end
        fun buildBlocks (blk, rng, acc) =
          if blk >= colWeight then acc
          else
            let
              val (perm, rng') =
                if blk = 0 then (Vector.tabulate (n, fn i => i), rng)
                else shuffle rng
              val rowOff = blk * mBlock
              fun addRows (r, eAcc) =
                if r >= mBlock then eAcc
                else
                  let
                    val base = r * rowWeight
                    fun addCols (c, cAcc) =
                      if c >= rowWeight then cAcc
                      else addCols (c + 1, (rowOff + r, Vector.sub (perm, base + c)) :: cAcc)
                  in
                    addRows (r + 1, addCols (0, eAcc))
                  end
            in
              buildBlocks (blk + 1, rng', addRows (0, acc))
            end
        val ones = buildBlocks (0, Random.fromSeed seed, [])
      in
        fromTriplets {rows = m, cols = n, ones = ones}
      end

  (* Algebraic (3, 6)-regular Margulis LDPC code over PSL_2(F_p) (p >= 5 prime) *)
  fun margulis (bdg : CodeBudget.t) (p : int) : t =
    let
      val pInf = IntInf.fromInt p
    in
      if p < 5 then
        MathError.raiseError (MathError.Domain, "LdpcCode.margulis", "prime p must be >= 5")
      else if not (Prime.isPrime pInf) then
        MathError.raiseError (MathError.NotPrime, "LdpcCode.margulis", "p must be prime")
      else
        let
          val gSizeInf = IntInf.quot (IntInf.* (pInf, IntInf.- (IntInf.* (pInf, pInf), IntInf.fromInt 1)), IntInf.fromInt 2)
          val nInf = IntInf.* (IntInf.fromInt 2, gSizeInf)
          val () = CodeBudget.checkCodeSize (bdg, "LdpcCode.margulis", nInf)
          val m = IntInf.toInt gSizeInf
          val n = 2 * m
          fun modP x = x mod p
          (* Canonical representative of {M, -M} in PSL_2(F_p): first nonzero entry in (a,b,c,d) lies in 1..(p-1)/2 *)
          val halfP = (p - 1) div 2
          fun canon (a0, b0, c0, d0) =
            let
              val a = modP a0 val b = modP b0 val c = modP c0 val d = modP d0
              val flip =
                if a <> 0 then a > halfP
                else if b <> 0 then b > halfP
                else if c <> 0 then c > halfP
                else d > halfP
            in
              if flip then (modP (~a), modP (~b), modP (~c), modP (~d))
              else (a, b, c, d)
            end
          fun mul2 ((a1, b1, c1, d1), (a2, b2, c2, d2)) =
            canon (a1 * a2 + b1 * c2, a1 * b2 + b1 * d2,
                   c1 * a2 + d1 * c2, c1 * b2 + d1 * d2)
          fun encodeKey (a, b, c, d) = ((a * p + b) * p + c) * p + d
          (* Enumerate all m elements of PSL_2(F_p) deterministically *)
          val elemsDyn = DynArray.new (m, (1, 0, 0, 1))
          val seen = Array.array (p * p * p * p, ~1)
          fun enumA a =
            if a >= p then ()
            else
              let
                fun enumB b =
                  if b >= p then ()
                  else
                    let
                      fun enumC c =
                        if c >= p then ()
                        else
                          let
                            fun enumD d =
                              if d >= p then ()
                              else
                                (if modP (a * d - b * c) = 1 then
                                   let
                                     val g = canon (a, b, c, d)
                                     val key = encodeKey g
                                   in
                                     if Array.sub (seen, key) < 0 then
                                       let val idx = DynArray.length elemsDyn
                                       in Array.update (seen, key, idx); DynArray.push (elemsDyn, g) end
                                     else ()
                                   end
                                 else ();
                                 enumD (d + 1))
                          in enumD 0; enumC (c + 1) end
                    in enumC 0; enumB (b + 1) end
              in enumB 0; enumA (a + 1) end
          val () = enumA 0
          (* Generators A = [[1, 2], [0, 1]], B = [[1, 0], [2, 1]] in PSL_2(F_p) *)
          val genA = canon (1, 2, 0, 1)
          val genAInv = canon (1, ~2, 0, 1)
          val genB = canon (1, 0, 2, 1)
          val genBInv = canon (1, 0, ~2, 1)
          val s0a = mul2 (genA, genA)
          val s0b = mul2 (mul2 (genA, genB), genAInv)
          val s0c = genB
          val s1a = mul2 (genAInv, genAInv)
          val s1b = mul2 (mul2 (genAInv, genBInv), genA)
          val s1c = genBInv
          fun idxOf g = Array.sub (seen, encodeKey g)
          val ones =
            let
              fun build (i, acc) =
                if i >= m then acc
                else
                  let
                    val g = DynArray.sub (elemsDyn, i)
                    val c0 = idxOf (mul2 (g, s0a))
                    val c1 = idxOf (mul2 (g, s0b))
                    val c2 = idxOf (mul2 (g, s0c))
                    val c3 = m + idxOf (mul2 (g, s1a))
                    val c4 = m + idxOf (mul2 (g, s1b))
                    val c5 = m + idxOf (mul2 (g, s1c))
                  in
                    build (i + 1, (i, c0) :: (i, c1) :: (i, c2) :: (i, c3) :: (i, c4) :: (i, c5) :: acc)
                  end
            in
              build (0, [])
            end
        in
          fromTriplets {rows = m, cols = n, ones = ones}
        end
    end

  fun quasiCyclic (bdg : CodeBudget.t) {circulantSize = z, shifts} : t =
    if z < 1 then
      MathError.raiseError (MathError.Domain, "LdpcCode.quasiCyclic", "circulantSize must be >= 1")
    else
      let
        val mb = Vector.length shifts
      in
        if mb = 0 then fromTriplets {rows = 0, cols = 0, ones = []}
        else
          let
            val nb = Vector.length (Vector.sub (shifts, 0))
            val () = Vector.app (fn row =>
              if Vector.length row <> nb then
                MathError.raiseError (MathError.DimensionMismatch, "LdpcCode.quasiCyclic", "ragged shift matrix")
              else ()) shifts
            val m = mb * z
            val n = nb * z
            val () = CodeBudget.checkCodewords (bdg, "LdpcCode.quasiCyclic", m)
            val () = CodeBudget.checkCodewords (bdg, "LdpcCode.quasiCyclic", n)
            fun build (bi, acc) =
              if bi >= mb then acc
              else
                let
                  val row = Vector.sub (shifts, bi)
                  fun cols (bj, cAcc) =
                    if bj >= nb then cAcc
                    else
                      case Vector.sub (row, bj) of
                        NONE => cols (bj + 1, cAcc)
                      | SOME s =>
                          let
                            val sMod = s mod z
                            fun addCirc (r, eAcc) =
                              if r >= z then eAcc
                              else addCirc (r + 1, (bi * z + r, bj * z + ((r + sMod) mod z)) :: eAcc)
                          in
                            cols (bj + 1, addCirc (0, cAcc))
                          end
                in
                  build (bi + 1, cols (0, acc))
                end
          in
            fromTriplets {rows = m, cols = n, ones = build (0, [])}
          end
      end

  (* ---- Inspection, Tanner graph, girth, and syndromes ---- *)

  fun parityCheckMatrix (L {h}) = h
  fun length (L {h}) = SE.cols h
  fun numChecks (L {h}) = SE.rows h
  fun nnz (L {h}) = SE.nnz h

  fun density (L {h}) : Rational.t =
    let
      val denom = IntInf.* (IntInf.fromInt (SE.rows h), IntInf.fromInt (SE.cols h))
    in
      if denom = IntInf.fromInt 0 then Rational.zero
      else Rational.make (IntInf.fromInt (SE.nnz h), denom)
    end

  fun designRate (L {h}) : Rational.t =
    let
      val n = SE.cols h
      val m = SE.rows h
    in
      if n = 0 then Rational.zero
      else Rational.make (IntInf.fromInt (Int.max (0, n - m)), IntInf.fromInt n)
    end

  fun exactRank (bdg : CodeBudget.t) (L {h}) : int =
    let
      val spBdg : SE.budget = {
        maxNnz = Int.max (#maxNnz SE.defaultBudget, #maxCodewords bdg * 4),
        maxFillFactor = #maxFillFactor SE.defaultBudget,
        maxIters = #maxIters (#math bdg)
      }
    in
      SE.rank spBdg gf2Fctx h
    end

  fun tannerGraph (L {h}) : GraphCsr.t =
    let
      val m = SE.rows h
      val n = SE.cols h
      val trips = SE.toTriplets h
      val edges = List.map (fn (i, j, _) => (j, n + i)) trips
    in
      GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Undirected,
        nodeCount = n + m,
        edges = edges
      }
    end

  (* Exact shortest cycle length in bipartite Tanner graph via BFS *)
  fun girth (c : t) : int option =
    let
      val g = tannerGraph c
      val numV = GraphCsr.nodeCount g
      val n = length c
      val dist = Array.array (numV, ~1)
      val parent = Array.array (numV, ~1)
      val queue = Array.array (numV, 0)
      val touched = Array.array (numV, 0)
      (* Only need to start BFS from variable nodes 0 .. n-1 because every cycle in a bipartite graph visits a variable node! *)
      fun bfsFrom (src : int, best : int) : int =
        let
          val () = Array.update (dist, src, 0)
          val () = Array.update (parent, src, ~1)
          val () = Array.update (queue, 0, src)
          val () = Array.update (touched, 0, src)
          fun loop (qHead, qTail, tCount, curBest) =
            if qHead >= qTail then (tCount, curBest)
            else
              let
                val u = Array.sub (queue, qHead)
                val du = Array.sub (dist, u)
              in
                if 2 * du + 1 >= curBest then (tCount, curBest)
                else
                  let
                    val {offsets = (lo, hi), dst, ...} = GraphCsr.outNeighbors (g, u)
                    val pu = Array.sub (parent, u)
                    fun scan (idx, qt, tc, b) =
                      if idx >= hi then (qt, tc, b)
                      else
                        let
                          val v = Vector.sub (dst, idx)
                          val dv = Array.sub (dist, v)
                        in
                          if dv < 0 then
                            (Array.update (dist, v, du + 1);
                             Array.update (parent, v, u);
                             Array.update (queue, qt, v);
                             Array.update (touched, tc, v);
                             scan (idx + 1, qt + 1, tc + 1, b))
                          else if v <> pu then
                            let val cyc = du + dv + 1
                            in scan (idx + 1, qt, tc, Int.min (b, cyc)) end
                          else
                            scan (idx + 1, qt, tc, b)
                        end
                    val (qt', tc', b') = scan (lo, qTail, tCount, curBest)
                  in
                    if b' <= 4 then (tc', b')
                    else loop (qHead + 1, qt', tc', b')
                  end
              end
          val (tc, newBest) = loop (0, 1, 1, best)
          fun clear i =
            if i >= tc then ()
            else (Array.update (dist, Array.sub (touched, i), ~1); clear (i + 1))
          val () = clear 0
        in
          newBest
        end
      val inf = numV + 5
      fun allVars (v, best) =
        if v >= n orelse best <= 4 then best
        else allVars (v + 1, bfsFrom (v, best))
      val res = allVars (0, inf)
    in
      if res >= inf then NONE else SOME res
    end

  fun histogram (arr : int array) : (int * int) list =
    let
      val len = Array.length arr
      fun ins (i, mp) =
        if i >= len then IntMap.toList mp
        else
          let
            val d = Array.sub (arr, i)
            val prev = Option.getOpt (IntMap.find (mp, d), 0)
          in
            ins (i + 1, IntMap.insert (mp, d, prev + 1))
          end
    in
      ins (0, IntMap.empty)
    end

  fun degreeDistribution (L {h}) : degree_dist =
    let
      val m = SE.rows h
      val n = SE.cols h
      val vDeg = Array.array (n, 0)
      val cDeg = Array.array (m, 0)
      val () = List.app (fn (i, j, _) =>
        (Array.update (cDeg, i, Array.sub (cDeg, i) + 1);
         Array.update (vDeg, j, Array.sub (vDeg, j) + 1))) (SE.toTriplets h)
    in
      {varDegrees = histogram vDeg, checkDegrees = histogram cDeg}
    end

  fun syndrome (L {h}, v : bool vector) : bool vector =
    if Vector.length v <> SE.cols h then
      MathError.raiseError (MathError.DimensionMismatch, "LdpcCode.syndrome", "vector length <> code length")
    else
      SE.spmvRight gf2Rctx (h, v)

  fun isCodeword (c : t, v : bool vector) : bool =
    Vector.all (fn b => not b) (syndrome (c, v))

  fun toLinCode (bdg : CodeBudget.t) (L {h}) : LinCode.t =
    let
      val m = SE.rows h
      val n = SE.cols h
      val () = MathBudget.checkMatrixDim (#math bdg, "LdpcCode.toLinCode", m, n)
      val f2 = FiniteField.init (IntInf.fromInt 2, 1)
      val o0 = FiniteField.zero f2
      val o1 = FiniteField.one f2
      val grid = Array.tabulate (m, fn _ => Array.array (n, o0))
      val () = List.app (fn (i, j, _) => Array.update (Array.sub (grid, i), j, o1)) (SE.toTriplets h)
      val mat = Vector.tabulate (m, fn i => Array.vector (Array.sub (grid, i)))
    in
      if m = 0 then LinCode.universeCode (f2, n)
      else LinCode.fromParityCheckMatrix (f2, mat)
    end

  (* ---- Belief-Propagation Decoding (LLR Sum-Product and Normalized Min-Sum) ---- *)

  fun bscLlrs {crossover = p, received} : real vector =
    if p <= 0.0 orelse p >= 0.5 orelse not (Real.isFinite p) then
      MathError.raiseError (MathError.Domain, "LdpcCode.bscLlrs", "crossover probability must lie in (0, 0.5)")
    else
      let
        val mag = Math.ln ((1.0 - p) / p)
      in
        Vector.map (fn bit => if bit then ~mag else mag) received
      end

  fun clamp (x : real, lo : real, hi : real) : real =
    if x < lo then lo else if x > hi then hi else x

  fun buildEdgeLists (h : bool SE.csr) =
    let
      val m = SE.rows h
      val n = SE.cols h
      val trips = Vector.fromList (SE.toTriplets h)
      val numE = Vector.length trips
      val edgeRow = Vector.tabulate (numE, fn e => #1 (Vector.sub (trips, e)))
      val edgeCol = Vector.tabulate (numE, fn e => #2 (Vector.sub (trips, e)))
      val checkLists = Array.array (m, [] : int list)
      val varLists = Array.array (n, [] : int list)
      fun fill e =
        if e < 0 then ()
        else
          let
            val r = Vector.sub (edgeRow, e)
            val c = Vector.sub (edgeCol, e)
          in
            Array.update (checkLists, r, e :: Array.sub (checkLists, r));
            Array.update (varLists, c, e :: Array.sub (varLists, c));
            fill (e - 1)
          end
      val () = fill (numE - 1)
    in
      {
        m = m,
        n = n,
        numE = numE,
        edgeCol = edgeCol,
        checkEdges = Vector.tabulate (m, fn i => Vector.fromList (Array.sub (checkLists, i))),
        varEdges = Vector.tabulate (n, fn j => Vector.fromList (Array.sub (varLists, j)))
      }
    end

  fun countUnsat (m : int, checkEdges : int vector vector, edgeCol : int vector, bits : bool array) : int =
    let
      fun chk (i, acc) =
        if i >= m then acc
        else
          let
            val es = Vector.sub (checkEdges, i)
            val deg = Vector.length es
            fun parity (k, p) =
              if k >= deg then p
              else
                let val b = Array.sub (bits, Vector.sub (edgeCol, Vector.sub (es, k)))
                in parity (k + 1, if b then not p else p) end
          in
            chk (i + 1, if parity (0, false) then acc + 1 else acc)
          end
    in
      chk (0, 0)
    end

  fun decodeBPCore (bdg : CodeBudget.t, L {h}, channelLlrs : real vector, minSumScaleOpt : real option) : bp_result =
    let
      val n = SE.cols h
      val maxIters = #maxBpIters bdg
      val () =
        if Vector.length channelLlrs <> n then
          MathError.raiseError (MathError.DimensionMismatch, "LdpcCode.decodeBP", "LLR vector length <> code length")
        else CodeBudget.checkBpIters (bdg, "LdpcCode.decodeBP", maxIters)
      val {m, numE, edgeCol, checkEdges, varEdges, ...} = buildEdgeLists h
      val bits = Array.tabulate (n, fn j => Vector.sub (channelLlrs, j) < 0.0)
      val initSw = countUnsat (m, checkEdges, edgeCol, bits)
    in
      if initSw = 0 then
        {codeword = Array.vector bits, converged = true, iterations = 0, syndromeWeight = 0}
      else
        let
          (* qMsg: variable -> check, rMsg: check -> variable *)
          val qMsg = Array.tabulate (numE, fn e => Vector.sub (channelLlrs, Vector.sub (edgeCol, e)))
          val rMsg = Array.array (numE, 0.0)

          fun updateChecksSumProd i =
            if i >= m then ()
            else
              let
                val es = Vector.sub (checkEdges, i)
                val d = Vector.length es
              in
                if d = 0 then updateChecksSumProd (i + 1)
                else
                  let
                    val tanhVals = Array.tabulate (d, fn k =>
                      let
                        val q = clamp (Array.sub (qMsg, Vector.sub (es, k)), ~30.0, 30.0)
                        val th = Math.tanh (0.5 * q)
                      in
                        clamp (th, ~0.999999999999999, 0.999999999999999)
                      end)
                    val pref = Array.array (d, 1.0)
                    fun buildPref (k, p) =
                      if k >= d then ()
                      else (Array.update (pref, k, p); buildPref (k + 1, p * Array.sub (tanhVals, k)))
                    val () = buildPref (0, 1.0)
                    fun fillBack (k, suff) =
                      if k < 0 then ()
                      else
                        let
                          val prod = clamp (Array.sub (pref, k) * suff, ~0.999999999999999, 0.999999999999999)
                          val rVal = Math.ln ((1.0 + prod) / (1.0 - prod))
                        in
                          Array.update (rMsg, Vector.sub (es, k), clamp (rVal, ~40.0, 40.0));
                          fillBack (k - 1, suff * Array.sub (tanhVals, k))
                        end
                    val () = fillBack (d - 1, 1.0)
                  in
                    updateChecksSumProd (i + 1)
                  end
              end

          fun updateChecksMinSum (scale : real) i =
            if i >= m then ()
            else
              let
                val es = Vector.sub (checkEdges, i)
                val d = Vector.length es
              in
                if d = 0 then updateChecksMinSum scale (i + 1)
                else
                  let
                    fun scan (k, sgnProd, min1, idx1, min2) =
                      if k >= d then (sgnProd, min1, idx1, min2)
                      else
                        let
                          val q = Array.sub (qMsg, Vector.sub (es, k))
                          val sgn' = if q < 0.0 then ~sgnProd else sgnProd
                          val mag = Real.abs q
                        in
                          if mag < min1 then scan (k + 1, sgn', mag, k, min1)
                          else if mag < min2 then scan (k + 1, sgn', min1, idx1, mag)
                          else scan (k + 1, sgn', min1, idx1, min2)
                        end
                    val (sgnAll, min1, idx1, min2) = scan (0, 1.0, 1.0e300, ~1, 1.0e300)
                    fun writeOut k =
                      if k >= d then ()
                      else
                        let
                          val e = Vector.sub (es, k)
                          val q = Array.sub (qMsg, e)
                          val sgn = if q < 0.0 then ~sgnAll else sgnAll
                          val mag = if k = idx1 then (if d = 1 then 0.0 else min2) else min1
                        in
                          Array.update (rMsg, e, clamp (scale * sgn * mag, ~40.0, 40.0));
                          writeOut (k + 1)
                        end
                    val () = writeOut 0
                  in
                    updateChecksMinSum scale (i + 1)
                  end
              end

          fun updateVars j =
            if j >= n then ()
            else
              let
                val es = Vector.sub (varEdges, j)
                val d = Vector.length es
                val total =
                  let
                    fun sumR (k, acc) =
                      if k >= d then acc
                      else sumR (k + 1, acc + Array.sub (rMsg, Vector.sub (es, k)))
                  in
                    sumR (0, Vector.sub (channelLlrs, j))
                  end
                fun setQ k =
                  if k >= d then ()
                  else
                    let val e = Vector.sub (es, k)
                    in Array.update (qMsg, e, clamp (total - Array.sub (rMsg, e), ~40.0, 40.0)); setQ (k + 1) end
              in
                Array.update (bits, j, total < 0.0);
                setQ 0;
                updateVars (j + 1)
              end

          fun iterLoop iter =
            if iter > maxIters then
              {codeword = Array.vector bits, converged = false, iterations = maxIters,
               syndromeWeight = countUnsat (m, checkEdges, edgeCol, bits)}
            else
              let
                val () =
                  case minSumScaleOpt of
                    NONE => updateChecksSumProd 0
                  | SOME sc => updateChecksMinSum sc 0
                val () = updateVars 0
                val sw = countUnsat (m, checkEdges, edgeCol, bits)
              in
                if sw = 0 then
                  {codeword = Array.vector bits, converged = true, iterations = iter, syndromeWeight = 0}
                else iterLoop (iter + 1)
              end
        in
          iterLoop 1
        end
    end

  fun decodeBP (bdg : CodeBudget.t) (c : t, channelLlrs : real vector) : bp_result =
    decodeBPCore (bdg, c, channelLlrs, NONE)

  fun decodeMinSum (bdg : CodeBudget.t) {scale} (c : t, channelLlrs : real vector) : bp_result =
    if scale <= 0.0 orelse not (Real.isFinite scale) then
      MathError.raiseError (MathError.Domain, "LdpcCode.decodeMinSum", "normalization scale must be > 0")
    else
      decodeBPCore (bdg, c, channelLlrs, SOME scale)
end
