(* Quantum stabilizer error-correcting codes `[[n, k, d]]_q` via the
   Calderbank-Rains-Shor-Sloane (CRSS) symplectic framework `(H_x | H_z)` and
   additive `F_{q^2}` Hermitian view, CSS constructions, famous built-in
   stabilizer codes, symplectic weight enumerators `(A(z), B(z))` with the
   quantum MacWilliams identity, exact quantum minimum distance, and BKQC
   bounds (Magma V2.30 Chapter `H171`).

   Implements: QUANTUM_CODE *)
structure QuantumCode :> QUANTUM_CODE =
struct
  structure FF = FiniteField
  structure MC = MatCtx
  structure PC = PolyCtx

  val z0 : IntInf.int = IntInf.fromInt 0
  val z1 : IntInf.int = IntInf.fromInt 1
  val z2 : IntInf.int = IntInf.fromInt 2

  type pauli_vec = FF.elt vector * FF.elt vector
  type poly = FF.elt PC.poly
  type weight_dist = (int * IntInf.int) list

  type quantum_weight_dist = {
    aDist : weight_dist,
    bDist : weight_dist
  }

  type min_dist_result = {
    distance : int,
    isPure : bool,
    witness : pauli_vec option
  }

  type min_dist_partial = {
    lowerBound : int,
    upperBound : int,
    bestWitness : pauli_vec option,
    nodesVisited : int
  }

  type bkqc_entry = {
    q : IntInf.int,
    n : int,
    k : int,
    dMin : int,
    dMax : int
  }

  datatype t = QC of {
    f : FF.field,
    n : int,
    s : int,
    hx : FF.elt MC.mat,       (* s x n *)
    hz : FF.elt MC.mat,       (* s x n *)
    stabRref : FF.elt MC.mat, (* s x 2n canonical RREF *)
    normRref : FF.elt MC.mat  (* (2n - s) x 2n canonical RREF of C^perp_s *)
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

  fun gf2 () : FF.field = FF.init (z2, 1)

  fun validatePair (oper : string, hx : FF.elt MC.mat, hz : FF.elt MC.mat) : int * int =
    let
      val r1 = Vector.length hx
      val r2 = Vector.length hz
    in
      if r1 <> r2 then
        MathError.raiseError (MathError.DimensionMismatch, oper, "hx and hz must have equal row counts")
      else if r1 = 0 then (0, 0)
      else
        let
          val n = Vector.length (Vector.sub (hx, 0))
          fun chk m =
            Vector.app (fn row =>
              if Vector.length row <> n then
                MathError.raiseError (MathError.DimensionMismatch, oper, "ragged or mismatched stabilizer matrix")
              else ()) m
        in
          chk hx;
          chk hz;
          MathBudget.checkMatrixDim (MathBudget.default, oper, r1, 2 * n);
          (r1, n)
        end
    end

  fun symplecticInner (f : FF.field, (ux, uz) : pauli_vec, (vx, vz) : pauli_vec) : FF.elt =
    let
      val n = Vector.length ux
    in
      if Vector.length uz <> n orelse Vector.length vx <> n orelse Vector.length vz <> n then
        MathError.raiseError (MathError.DimensionMismatch, "QuantumCode.symplecticInner", "Pauli vector lengths differ")
      else
        let
          fun go (j, acc) =
            if j >= n then acc
            else
              let
                val t1 = FF.mul (f, Vector.sub (ux, j), Vector.sub (vz, j))
                val t2 = FF.mul (f, Vector.sub (uz, j), Vector.sub (vx, j))
              in
                go (j + 1, FF.add (f, acc, FF.sub (f, t1, t2)))
              end
        in
          go (0, FF.zero f)
        end
    end

  fun isCommuting (f : FF.field, hx : FF.elt MC.mat, hz : FF.elt MC.mat) : bool =
    let
      val (r, _) = validatePair ("QuantumCode.isCommuting", hx, hz)
      fun chkI i =
        if i >= r then true
        else
          let
            val ui = (Vector.sub (hx, i), Vector.sub (hz, i))
            fun chkJ j =
              if j >= r then chkI (i + 1)
              else
                let val vj = (Vector.sub (hx, j), Vector.sub (hz, j))
                in
                  if FF.isZero (symplecticInner (f, ui, vj)) then chkJ (j + 1)
                  else false
                end
          in
            chkJ i
          end
    in
      chkI 0
    end

  fun splitRows (n : int, mat : FF.elt MC.mat) : FF.elt MC.mat * FF.elt MC.mat =
    let
      val left = Vector.map (fn row => Vector.tabulate (n, fn j => Vector.sub (row, j))) mat
      val right = Vector.map (fn row => Vector.tabulate (n, fn j => Vector.sub (row, n + j))) mat
    in
      (left, right)
    end

  fun joinRows (hx : FF.elt MC.mat, hz : FF.elt MC.mat) : FF.elt MC.mat =
    Vector.tabulate (Vector.length hx, fn i =>
      let
        val rx = Vector.sub (hx, i)
        val rz = Vector.sub (hz, i)
        val n = Vector.length rx
      in
        Vector.tabulate (2 * n, fn j => if j < n then Vector.sub (rx, j) else Vector.sub (rz, j - n))
      end)

  fun computeNormalizer (f : FF.field, n : int, hx : FF.elt MC.mat, hz : FF.elt MC.mat) : FF.elt MC.mat =
    let
      val s = Vector.length hx
    in
      if n = 0 then Vector.fromList []
      else if s = 0 then
        Vector.tabulate (2 * n, fn i =>
          Vector.tabulate (2 * n, fn j => if i = j then FF.one f else FF.zero f))
      else
        let
          (* (a | b) * [H_z^T ; -H_x^T] = 0 *)
          val rhsMat = Vector.tabulate (2 * n, fn j =>
            if j < n then Vector.tabulate (s, fn i => Vector.sub (Vector.sub (hz, i), j))
            else Vector.tabulate (s, fn i => FF.neg (f, Vector.sub (Vector.sub (hx, i), j - n))))
          val ker = MC.ker (FF.fieldCtx f) rhsMat
          val {echelon, rank, ...} = MC.echelonForm (FF.fieldCtx f) ker
        in
          Vector.tabulate (rank, fn i => Vector.sub (echelon, i))
        end
    end

  fun fromStabilizer (f : FF.field, hx : FF.elt MC.mat, hz : FF.elt MC.mat) : t =
    let
      val (r, n) = validatePair ("QuantumCode.fromStabilizer", hx, hz)
      val () =
        if not (isCommuting (f, hx, hz)) then
          MathError.raiseError (MathError.Domain, "QuantumCode.fromStabilizer", "stabilizer rows do not satisfy Pauli commutation")
        else ()
    in
      if r = 0 then
        QC {
          f = f, n = n, s = 0,
          hx = Vector.fromList [], hz = Vector.fromList [],
          stabRref = Vector.fromList [],
          normRref = computeNormalizer (f, n, Vector.fromList [], Vector.fromList [])
        }
      else
        let
          val joined = joinRows (hx, hz)
          val {echelon, rank, ...} = MC.echelonForm (FF.fieldCtx f) joined
          val stabRref = Vector.tabulate (rank, fn i => Vector.sub (echelon, i))
          val (hxR, hzR) = splitRows (n, stabRref)
          val normRref = computeNormalizer (f, n, hxR, hzR)
        in
          QC {f = f, n = n, s = rank, hx = hxR, hz = hzR, stabRref = stabRref, normRref = normRref}
        end
    end

  fun toAdditiveCode (QC {f, n, hx, hz, ...}) : AddCode.t =
    let
      val p = FF.prime f
      val d = FF.degree f
      val extF = FF.init (p, 2 * d)
      val emb = FF.embed (f, extF)
      val alpha = FF.gen extF
      val gens = List.tabulate (Vector.length hx, fn i =>
        let
          val rx = Vector.sub (hx, i)
          val rz = Vector.sub (hz, i)
        in
          Vector.tabulate (n, fn j =>
            FF.add (extF, FF.applyMap (emb, Vector.sub (rx, j)),
                    FF.mul (extF, alpha, FF.applyMap (emb, Vector.sub (rz, j)))))
        end)
    in
      AddCode.fromGenerators {extField = extF, baseField = f, length = n, gens = gens}
    end

  fun fromAdditiveCode (ac : AddCode.t) : t =
    if AddCode.extDegree ac <> 2 then
      MathError.raiseError (MathError.Domain, "QuantumCode.fromAdditiveCode", "additive code must have extension degree [F:K] = 2")
    else if not (AddCode.isSelfOrthogonal (AddCode.Symplectic, ac)) then
      MathError.raiseError (MathError.Domain, "QuantumCode.fromAdditiveCode", "additive code must be symplectic self-orthogonal")
    else
      let
        val f = AddCode.baseField ac
        val n = AddCode.length ac
        val bMat = AddCode.baseMatrix ac
        val s = Vector.length bMat
        val hx = Vector.tabulate (s, fn i =>
          let val row = Vector.sub (bMat, i)
          in Vector.tabulate (n, fn j => Vector.sub (row, 2 * j)) end)
        val hz = Vector.tabulate (s, fn i =>
          let val row = Vector.sub (bMat, i)
          in Vector.tabulate (n, fn j => Vector.sub (row, 2 * j + 1)) end)
      in
        fromStabilizer (f, hx, hz)
      end

  fun cssCode (c1 : LinCode.t, c2 : LinCode.t) : t =
    if not (LinCode.isSubcode (c2, c1)) then
      MathError.raiseError (MathError.Domain, "QuantumCode.cssCode", "CSS construction requires c2 <= c1 over the same field and length")
    else
      let
        val f = LinCode.field c1
        val n = LinCode.length c1
        val zeroRow = Vector.tabulate (n, fn _ => FF.zero f)
        val g2 = LinCode.generatorMatrix c2
        val h1 = LinCode.parityCheckMatrix c1
        val k2 = Vector.length g2
        val r1 = Vector.length h1
        val hx = Vector.tabulate (k2 + r1, fn i => if i < k2 then Vector.sub (g2, i) else zeroRow)
        val hz = Vector.tabulate (k2 + r1, fn i => if i < k2 then zeroRow else Vector.sub (h1, i - k2))
      in
        fromStabilizer (f, hx, hz)
      end

  fun cssCodeFromDualOrthogonal (c : LinCode.t) : t =
    cssCode (c, LinCode.dual c)

  (* ---- Built-in famous quantum codes ---- *)

  fun binMat (rows : int list list) : FF.elt MC.mat =
    let
      val f2 = gf2 ()
      val o0 = FF.zero f2
      val o1 = FF.one f2
    in
      Vector.fromList (List.map (fn r => Vector.fromList (List.map (fn b => if b = 0 then o0 else o1) r)) rows)
    end

  (* [[5, 1, 3]]_2 perfect 5-qubit Laflamme code: XZZXI, IXZZX, XIXZZ, ZXIXZ *)
  fun fiveQubitCode () : t =
    let
      val hx = binMat [
        [1, 0, 0, 1, 0],
        [0, 1, 0, 0, 1],
        [1, 0, 1, 0, 0],
        [0, 1, 0, 1, 0]
      ]
      val hz = binMat [
        [0, 1, 1, 0, 0],
        [0, 0, 1, 1, 0],
        [0, 0, 0, 1, 1],
        [1, 0, 0, 0, 1]
      ]
    in
      fromStabilizer (gf2 (), hx, hz)
    end

  (* [[7, 1, 3]]_2 Steane CSS code from binary [7, 4, 3] Hamming *)
  fun steaneCode () : t =
    cssCodeFromDualOrthogonal (LinCode.hammingCode (gf2 (), 3))

  (* [[9, 1, 3]]_2 degenerate Shor CSS code *)
  fun shorCode () : t =
    let
      val f2 = gf2 ()
      val rep3 = LinCode.repetitionCode (f2, 3)
      val c1 = LinCode.directSum (rep3, LinCode.directSum (rep3, rep3))
      val c2 = LinCode.fromGeneratorMatrix (f2, binMat [
        [1, 1, 1, 1, 1, 1, 0, 0, 0],
        [0, 0, 0, 1, 1, 1, 1, 1, 1]
      ])
    in
      cssCode (c1, c2)
    end

  (* [[23, 1, 7]]_2 quantum Golay CSS code from binary Golay G_23 *)
  fun golayQuantumCode () : t =
    cssCodeFromDualOrthogonal (LinCode.binaryGolay23 ())

  (* Kitaev [[2*l^2, 2, l]]_2 periodic toric code *)
  fun toricCode (l : int) : t =
    if l < 2 then
      MathError.raiseError (MathError.Domain, "QuantumCode.toricCode", "lattice size l must be >= 2")
    else
      let
        val n = 2 * l * l
        val () = MathBudget.checkMatrixDim (MathBudget.default, "QuantumCode.toricCode", 2 * l * l, 2 * n)
        val f2 = gf2 ()
        val o0 = FF.zero f2
        val o1 = FF.one f2
        fun hEdge (r, c) = ((r mod l) * l + (c mod l))
        fun vEdge (r, c) = l * l + ((r mod l) * l + (c mod l))
        fun makeVec (ones : int list) : FF.elt vector =
          let
            val arr = Array.array (n, o0)
            val () = List.app (fn idx => Array.update (arr, idx, o1)) ones
          in Array.vector arr end
        val zeroVec = Vector.tabulate (n, fn _ => o0)
        (* l^2 - 1 independent star X-stabilizers and l^2 - 1 independent plaquette Z-stabilizers *)
        val total = l * l - 1
        val hxRows = List.tabulate (total, fn idx =>
          let val r = idx div l val c = idx mod l
          in makeVec [hEdge (r, c), hEdge (r, c - 1), vEdge (r, c), vEdge (r - 1, c)] end)
        val hzRows = List.tabulate (total, fn idx =>
          let val r = idx div l val c = idx mod l
          in makeVec [hEdge (r, c), hEdge (r + 1, c), vEdge (r, c), vEdge (r, c + 1)] end)
        val hx = Vector.fromList (hxRows @ List.tabulate (total, fn _ => zeroVec))
        val hz = Vector.fromList (List.tabulate (total, fn _ => zeroVec) @ hzRows)
      in
        fromStabilizer (f2, hx, hz)
      end

  (* Planar [[l^2 + (l-1)^2, 1, l]]_2 surface code *)
  fun surfaceCode (l : int) : t =
    if l < 2 then
      MathError.raiseError (MathError.Domain, "QuantumCode.surfaceCode", "distance l must be >= 2")
    else
      let
        val nH = l * l
        val nV = (l - 1) * (l - 1)
        val n = nH + nV
        val numEach = l * (l - 1)
        val () = MathBudget.checkMatrixDim (MathBudget.default, "QuantumCode.surfaceCode", 2 * numEach, 2 * n)
        val f2 = gf2 ()
        val o0 = FF.zero f2
        val o1 = FF.one f2
        fun hIdx (r, c) = r * l + c
        fun vIdx (r, c) = nH + r * (l - 1) + c
        fun makeVec ones =
          let
            val arr = Array.array (n, o0)
            val () = List.app (fn idx => Array.update (arr, idx, o1)) ones
          in Array.vector arr end
        val zeroVec = Vector.tabulate (n, fn _ => o0)
        (* X-stars for 0 <= r < l, 0 <= c < l - 1 *)
        val hxRows = List.tabulate (numEach, fn idx =>
          let
            val r = idx div (l - 1)
            val c = idx mod (l - 1)
            val vs =
              (if r > 0 then [vIdx (r - 1, c)] else []) @
              (if r < l - 1 then [vIdx (r, c)] else [])
          in
            makeVec (hIdx (r, c) :: hIdx (r, c + 1) :: vs)
          end)
        (* Z-plaquettes for 0 <= r < l - 1, 0 <= c < l *)
        val hzRows = List.tabulate (numEach, fn idx =>
          let
            val r = idx div l
            val c = idx mod l
            val vs =
              (if c > 0 then [vIdx (r, c - 1)] else []) @
              (if c < l - 1 then [vIdx (r, c)] else [])
          in
            makeVec (hIdx (r, c) :: hIdx (r + 1, c) :: vs)
          end)
        val hx = Vector.fromList (hxRows @ List.tabulate (numEach, fn _ => zeroVec))
        val hz = Vector.fromList (List.tabulate (numEach, fn _ => zeroVec) @ hzRows)
      in
        fromStabilizer (f2, hx, hz)
      end

  (* Generalized-bicycle quasi-cyclic CSS quantum code: H_x = [A | B], H_z = [B^T | -A^T] *)
  fun quasiCyclicQuantum {field = f, circulantSize = l, polyA, polyB} : t =
    if l < 1 then
      MathError.raiseError (MathError.Domain, "QuantumCode.quasiCyclicQuantum", "circulantSize must be >= 1")
    else
      let
        val n = 2 * l
        val () = MathBudget.checkMatrixDim (MathBudget.default, "QuantumCode.quasiCyclicQuantum", 2 * l, 2 * n)
        val zeroE = FF.zero f
        fun polyToCircRow (p : poly) : FF.elt vector =
          let
            val arr = Array.array (l, zeroE)
            val () = Vector.appi (fn (deg, c) =>
              let val idx = deg mod l
              in Array.update (arr, idx, FF.add (f, Array.sub (arr, idx), c)) end) p
          in Array.vector arr end
        val aRow = polyToCircRow polyA
        val bRow = polyToCircRow polyB
        fun circEntry (row0, r, c) = Vector.sub (row0, (c - r) mod l)
        val zeroVec = Vector.tabulate (n, fn _ => zeroE)
        val hxRows = List.tabulate (l, fn r =>
          Vector.tabulate (n, fn c =>
            if c < l then circEntry (aRow, r, c)
            else circEntry (bRow, r, c - l)))
        val hzRows = List.tabulate (l, fn r =>
          Vector.tabulate (n, fn c =>
            if c < l then circEntry (bRow, c, r)
            else FF.neg (f, circEntry (aRow, c - l, r))))
        val hx = Vector.fromList (hxRows @ List.tabulate (l, fn _ => zeroVec))
        val hz = Vector.fromList (List.tabulate (l, fn _ => zeroVec) @ hzRows)
      in
        fromStabilizer (f, hx, hz)
      end

  (* ---- Inspection, stabilizer/normalizer membership, and CSS detection ---- *)

  fun field (QC {f, ...}) = f
  fun length (QC {n, ...}) = n
  fun stabilizerRank (QC {s, ...}) = s
  fun dimension (QC {n, s, ...}) = n - s
  fun stabilizerMatrix (QC {hx, hz, ...}) = (hx, hz)
  fun normalizerMatrix (QC {n, normRref, ...}) = splitRows (n, normRref)

  fun isCss (QC {hx, hz, ...}) : bool =
    let
      val s = Vector.length hx
      fun chk i =
        if i >= s then true
        else
          let
            val xZero = Vector.all FF.isZero (Vector.sub (hx, i))
            val zZero = Vector.all FF.isZero (Vector.sub (hz, i))
          in
            if xZero orelse zZero then chk (i + 1) else false
          end
    in
      chk 0
    end

  fun symplecticWeight ((vx, vz) : pauli_vec) : int =
    let
      val n = Vector.length vx
    in
      if Vector.length vz <> n then
        MathError.raiseError (MathError.DimensionMismatch, "QuantumCode.symplecticWeight", "x and z parts have different lengths")
      else
        let
          fun go (j, acc) =
            if j >= n then acc
            else if FF.isZero (Vector.sub (vx, j)) andalso FF.isZero (Vector.sub (vz, j)) then go (j + 1, acc)
            else go (j + 1, acc + 1)
        in go (0, 0) end
    end

  fun inRrefSpace (f : FF.field, rref : FF.elt MC.mat, vec : FF.elt vector) : bool =
    let
      val r = Vector.length rref
      val m = Vector.length vec
    in
      if r = 0 then Vector.all FF.isZero vec
      else
        let
          val arr = Array.tabulate (m, fn j => Vector.sub (vec, j))
          fun red i =
            if i >= r then ()
            else
              let
                val row = Vector.sub (rref, i)
                fun findP j =
                  if j >= m then ~1
                  else if not (FF.isZero (Vector.sub (row, j))) then j
                  else findP (j + 1)
                val p = findP 0
              in
                if p >= 0 then
                  let val fac = Array.sub (arr, p)
                  in
                    if not (FF.isZero fac) then
                      let
                        fun subJ j =
                          if j >= m then ()
                          else
                            let val rj = Vector.sub (row, j)
                            in
                              if not (FF.isZero rj) then
                                Array.update (arr, j, FF.sub (f, Array.sub (arr, j), FF.mul (f, fac, rj)))
                              else ();
                              subJ (j + 1)
                            end
                      in subJ p end
                    else ()
                  end
                else ();
                red (i + 1)
              end
          val () = red 0
          fun allZ j = if j >= m then true else if FF.isZero (Array.sub (arr, j)) then allZ (j + 1) else false
        in
          allZ 0
        end
    end

  fun joinPauli (n : int, (vx, vz) : pauli_vec) : FF.elt vector =
    if Vector.length vx <> n orelse Vector.length vz <> n then
      MathError.raiseError (MathError.DimensionMismatch, "QuantumCode", "Pauli vector length <> code length")
    else
      Vector.tabulate (2 * n, fn j => if j < n then Vector.sub (vx, j) else Vector.sub (vz, j - n))

  fun inStabilizer (QC {f, n, stabRref, ...}, v : pauli_vec) : bool =
    inRrefSpace (f, stabRref, joinPauli (n, v))

  fun inNormalizer (QC {f, n, hx, hz, ...}, v : pauli_vec) : bool =
    let
      val _ = joinPauli (n, v)
      val s = Vector.length hx
      fun chk i =
        if i >= s then true
        else if FF.isZero (symplecticInner (f, v, (Vector.sub (hx, i), Vector.sub (hz, i)))) then chk (i + 1)
        else false
    in
      chk 0
    end

  (* ---- Quantum MacWilliams, weight enumerators, and minimum distance ---- *)

  fun quantumMacWilliams {q, length = n, stabilizerCard, aDist} : weight_dist =
    LinCode.macWilliams {q = IntInf.* (q, q), length = n, card = stabilizerCard, weightDist = aDist}

  fun allFieldElems (f : FF.field, cap : int) : FF.elt vector =
    let
      val q = FF.order f
      val () =
        if IntInf.> (q, IntInf.fromInt cap) then
          MathError.raiseError (MathError.Budget, "QuantumCode", "field size exceeds budget")
        else ()
      val pInt = IntInf.toInt (FF.prime f)
      val d = FF.degree f
      val qInt = IntInf.toInt q
    in
      Vector.tabulate (qInt, fn idx =>
        let
          fun coeffs (j, rem, acc) =
            if j >= d then Vector.fromList (List.rev acc)
            else coeffs (j + 1, rem div pInt, IntInf.fromInt (rem mod pInt) :: acc)
        in FF.fromCoeffs (f, coeffs (0, idx, [])) end)
    end

  fun enumSymplecticWeightDist (bdg : CodeBudget.t, f : FF.field, n : int, mat : FF.elt MC.mat) : weight_dist =
    let
      val r = Vector.length mat
      val q = FF.order f
      val () =
        case powInfChecked (q, r, IntInf.fromInt (#maxCodewords bdg)) of
          NONE => MathError.raiseError (MathError.Budget, "QuantumCode.weightDistributions", "stabilizer size exceeds budget")
        | SOME _ => ()
      val counts = Array.array (n + 1, z0)
    in
      if r = 0 then [(0, z1)]
      else
        let
          val elems = allFieldElems (f, #maxCodewords bdg)
          val qInt = Vector.length elems
          val zeroE = FF.zero f
          fun sympWt2n (v : FF.elt vector) : int =
            let
              fun go (j, acc) =
                if j >= n then acc
                else if FF.isZero (Vector.sub (v, j)) andalso FF.isZero (Vector.sub (v, n + j)) then go (j + 1, acc)
                else go (j + 1, acc + 1)
            in go (0, 0) end
          fun enum (idx, cur) =
            if idx >= r then
              let val w = sympWt2n cur
              in Array.update (counts, w, IntInf.+ (Array.sub (counts, w), z1)) end
            else
              let
                val row = Vector.sub (mat, idx)
                fun lp si =
                  if si >= qInt then ()
                  else
                    let
                      val sc = Vector.sub (elems, si)
                      val next =
                        if FF.isZero sc then cur
                        else Vector.tabulate (2 * n, fn j =>
                          let val rj = Vector.sub (row, j)
                          in if FF.isZero rj then Vector.sub (cur, j)
                             else FF.add (f, Vector.sub (cur, j), FF.mul (f, sc, rj)) end)
                    in enum (idx + 1, next); lp (si + 1) end
              in lp 0 end
          val () = enum (0, Vector.tabulate (2 * n, fn _ => zeroE))
          fun collect (w, acc) =
            if w > n then List.rev acc
            else
              let val cnt = Array.sub (counts, w)
              in if cnt = z0 then collect (w + 1, acc) else collect (w + 1, (w, cnt) :: acc) end
        in
          collect (0, [])
        end
    end

  fun weightDistributions (bdg : CodeBudget.t) (QC {f, n, s, stabRref, ...}) : quantum_weight_dist =
    let
      val aDist = enumSymplecticWeightDist (bdg, f, n, stabRref)
      val stabCard = powInf (FF.order f, s)
      val bDist = quantumMacWilliams {q = FF.order f, length = n, stabilizerCard = stabCard, aDist = aDist}
    in
      {aDist = aDist, bDist = bDist}
    end

  fun distToPoly (n : int, dist : weight_dist) : IntPoly.t =
    let
      val arr = Array.array (n + 1, z0)
      val () = List.app (fn (w, cnt) => Array.update (arr, w, cnt)) dist
    in
      IntPoly.fromCoeffs (Array.vector arr)
    end

  fun weightEnumerators (bdg : CodeBudget.t) (qc as QC {n, ...}) : IntPoly.t * IntPoly.t =
    let
      val {aDist, bDist} = weightDistributions bdg qc
    in
      (distToPoly (n, aDist), distToPoly (n, bDist))
    end

  (* ---- Exact Quantum Minimum Distance (CSS Brouwer-Zimmermann + General MacWilliams/Search) ---- *)

  fun popcount64 (w0 : Word64.word) : int =
    let
      val w1 = Word64.- (w0, Word64.andb (Word64.>> (w0, 0w1), 0wx5555555555555555))
      val w2 = Word64.+ (Word64.andb (w1, 0wx3333333333333333),
                         Word64.andb (Word64.>> (w1, 0w2), 0wx3333333333333333))
      val w3 = Word64.andb (Word64.+ (w2, Word64.>> (w2, 0w4)), 0wx0f0f0f0f0f0f0f0f)
    in
      Word64.toInt (Word64.>> (Word64.* (w3, 0wx0101010101010101), 0w56))
    end

  (* Brouwer-Zimmermann minimum weight of A \ B for classical linear codes B < A *)
  fun minWeightCosetDiff (bdg : CodeBudget.t, bigC : LinCode.t, smallC : LinCode.t)
      : (int * FF.elt vector option, {lb : int, ub : int, best : FF.elt vector option, vis : int}) MathError.decision =
    let
      val f = LinCode.field bigC
      val n = LinCode.length bigC
      val k = LinCode.dimension bigC
      val gen = LinCode.generatorMatrix bigC
      val maxNodes = #maxMinWeightNodes bdg
      (* Build disjoint systematic info sets of bigC *)
      val used = Array.array (n, false)
      val fctx = FF.fieldCtx f
      fun buildSets (remCount, acc) =
        if remCount <= 0 then Vector.fromList (List.rev acc)
        else
          let
            val colOrder =
              let
                fun col (j, fr, us) =
                  if j >= n then Vector.fromList (List.revAppend (fr, List.rev us))
                  else if Array.sub (used, j) then col (j + 1, fr, j :: us)
                  else col (j + 1, j :: fr, us)
              in col (0, [], []) end
            val permG = Vector.tabulate (k, fn i =>
              let val row = Vector.sub (gen, i)
              in Vector.tabulate (n, fn t => Vector.sub (row, Vector.sub (colOrder, t))) end)
            val {echelon, pivots, ...} = MC.echelonForm fctx permG
            val newRank = Vector.foldl (fn (p, c) => if p < remCount then c + 1 else c) 0 pivots
          in
            if newRank = 0 then Vector.fromList (List.rev acc)
            else
              let
                val () = Vector.app (fn p =>
                  if p < remCount then Array.update (used, Vector.sub (colOrder, p), true) else ()) pivots
                val invCol = Array.array (n, 0)
                val () = Vector.appi (fn (t, origJ) => Array.update (invCol, origJ, t)) colOrder
                val origG = Vector.tabulate (k, fn i =>
                  let val row = Vector.sub (echelon, i)
                  in Vector.tabulate (n, fn j => Vector.sub (row, Array.sub (invCol, j))) end)
              in
                buildSets (remCount - newRank, {rows = origG, newRank = newRank} :: acc)
              end
          end
      val infoSets = buildSets (n, [])
      val m = Vector.length infoSets
      val newRanks = Vector.map #newRank infoSets
      val completedW = Array.array (m, 0)
      fun lbNow () =
        let
          fun go (s, acc) =
            if s >= m then acc
            else
              let val contrib = Array.sub (completedW, s) + 1 - (k - Vector.sub (newRanks, s))
              in go (s + 1, acc + (if contrib > 0 then contrib else 0)) end
        in Int.max (1, go (0, 0)) end
      val elems = allFieldElems (f, Int.max (2, maxNodes))
      val nz = Vector.tabulate (Vector.length elems - 1, fn i => Vector.sub (elems, i + 1))
      val nNz = Vector.length nz
      val zeroVec = Vector.tabulate (n, fn _ => FF.zero f)
      fun searchMat (s, w, ub0, best0, vis0) =
        let
          val rows = #rows (Vector.sub (infoSets, s))
          fun recComb (startI, left, isFirst, cur, ub, best, vis) =
            if vis >= maxNodes then (ub, best, vis, true)
            else if left = 0 then
              let
                val wt = LinCode.hammingWeight cur
                val vis' = vis + 1
              in
                if wt > 0 andalso wt < ub andalso not (LinCode.member (smallC, cur)) then
                  (wt, SOME cur, vis', false)
                else (ub, best, vis', false)
              end
            else
              let
                val maxI = k - left
                fun loopI (i, ubA, bestA, visA) =
                  if i > maxI then (ubA, bestA, visA, false)
                  else if visA >= maxNodes then (ubA, bestA, visA, true)
                  else
                    let val row = Vector.sub (rows, i)
                    in
                      if isFirst then
                        let
                          val next = Vector.tabulate (n, fn j => FF.add (f, Vector.sub (cur, j), Vector.sub (row, j)))
                          val (ub1, best1, vis1, hit) = recComb (i + 1, left - 1, false, next, ubA, bestA, visA)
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
                                val sc = Vector.sub (nz, si)
                                val next = Vector.tabulate (n, fn j =>
                                  FF.add (f, Vector.sub (cur, j), FF.mul (f, sc, Vector.sub (row, j))))
                                val (ub1, best1, vis1, hit) = recComb (i + 1, left - 1, false, next, ubB, bestB, visB)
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
        in
          recComb (0, w, true, zeroVec, ub0, best0, vis0)
        end
      fun outerW (w, ub, best, vis) =
        if lbNow () >= ub orelse w > k then MathError.Decided (ub, best)
        else
          let
            fun eachMat (s, ubA, bestA, visA) =
              if s >= m then outerW (w + 1, ubA, bestA, visA)
              else if lbNow () >= ubA then MathError.Decided (ubA, bestA)
              else
                let val (ub1, best1, vis1, hit) = searchMat (s, w, ubA, bestA, visA)
                in
                  if hit then
                    MathError.Undetermined {
                      reason = "quantum CSS minimum distance node budget exceeded",
                      partial = {lb = lbNow (), ub = ub1, best = best1, vis = vis1}
                    }
                  else (Array.update (completedW, s, w); eachMat (s + 1, ub1, best1, vis1))
                end
          in eachMat (0, ub, best, vis) end
    in
      outerW (1, n + 1, NONE, 0)
    end

  fun lookupWeight (dist : weight_dist, w : int) : IntInf.int =
    case List.find (fn (wt, _) => wt = w) dist of
      NONE => z0
    | SOME (_, c) => c

  fun minimumDistance (bdg : CodeBudget.t) (qc as QC {f, n, s, hx, hz, normRref, ...})
      : (min_dist_result, min_dist_partial) MathError.decision =
    if n = 0 then MathError.Decided {distance = 0, isPure = true, witness = NONE}
    else
      let
        val k = n - s
        val zeroVec = Vector.tabulate (n, fn _ => FF.zero f)
      in
        if isCss qc andalso k >= 1 then
          (* Exact CSS decomposition: C_2 = rowSpan(X-only), C_1^perp = rowSpan(Z-only) *)
          let
            val xRows =
              let
                fun collect (i, acc) =
                  if i >= s then Vector.fromList (List.rev acc)
                  else
                    let val rx = Vector.sub (hx, i)
                    in if Vector.all FF.isZero rx then collect (i + 1, acc) else collect (i + 1, rx :: acc) end
              in collect (0, []) end
            val zRows =
              let
                fun collect (i, acc) =
                  if i >= s then Vector.fromList (List.rev acc)
                  else
                    let val rz = Vector.sub (hz, i)
                    in if Vector.all FF.isZero rz then collect (i + 1, acc) else collect (i + 1, rz :: acc) end
              in collect (0, []) end
            val c2 = if Vector.length xRows = 0 then LinCode.zeroCode (f, n) else LinCode.fromGeneratorMatrix (f, xRows)
            val c1Perp = if Vector.length zRows = 0 then LinCode.zeroCode (f, n) else LinCode.fromGeneratorMatrix (f, zRows)
            val c1 = LinCode.dual c1Perp
            val c2Perp = LinCode.dual c2
            val resX = minWeightCosetDiff (bdg, c1, c2)
            val resZ = minWeightCosetDiff (bdg, c2Perp, c1Perp)
          in
            case (resX, resZ) of
              (MathError.Decided (dx, wx), MathError.Decided (dz, wz)) =>
                let
                  val (dMin, wit) =
                    if dx <= dz then (dx, Option.map (fn v => (v, zeroVec)) wx)
                    else (dz, Option.map (fn v => (zeroVec, v)) wz)
                  (* Check purity: no nonzero element of c2 or c1Perp has weight < dMin *)
                  fun stabPure (cStab : LinCode.t) : bool =
                    if LinCode.dimension cStab = 0 then true
                    else
                      case LinCode.minimumWeight bdg cStab of
                        MathError.Decided {distance, ...} => distance >= dMin
                      | MathError.Undetermined {partial, ...} => #lowerBound partial >= dMin
                  val pure = stabPure c2 andalso stabPure c1Perp
                in
                  MathError.Decided {distance = dMin, isPure = pure, witness = wit}
                end
            | (MathError.Undetermined {reason, partial = px}, MathError.Decided (dz, wz)) =>
                MathError.Undetermined {
                  reason = reason,
                  partial = {
                    lowerBound = Int.min (#lb px, dz),
                    upperBound = Int.min (#ub px, dz),
                    bestWitness =
                      if #ub px <= dz then Option.map (fn v => (v, zeroVec)) (#best px)
                      else Option.map (fn v => (zeroVec, v)) wz,
                    nodesVisited = #vis px
                  }
                }
            | (MathError.Decided (dx, wx), MathError.Undetermined {reason, partial = pz}) =>
                MathError.Undetermined {
                  reason = reason,
                  partial = {
                    lowerBound = Int.min (dx, #lb pz),
                    upperBound = Int.min (dx, #ub pz),
                    bestWitness =
                      if dx <= #ub pz then Option.map (fn v => (v, zeroVec)) wx
                      else Option.map (fn v => (zeroVec, v)) (#best pz),
                    nodesVisited = #vis pz
                  }
                }
            | (MathError.Undetermined {reason, partial = px}, MathError.Undetermined {partial = pz, ...}) =>
                MathError.Undetermined {
                  reason = reason,
                  partial = {
                    lowerBound = Int.min (#lb px, #lb pz),
                    upperBound = Int.min (#ub px, #ub pz),
                    bestWitness =
                      if #ub px <= #ub pz then Option.map (fn v => (v, zeroVec)) (#best px)
                      else Option.map (fn v => (zeroVec, v)) (#best pz),
                    nodesVisited = #vis px + #vis pz
                  }
                }
          end
        else
          (* General stabilizer code: exact MacWilliams when q^s <= maxCodewords, else budgeted search *)
          let
            val q = FF.order f
            val cap = IntInf.fromInt (#maxCodewords bdg)
          in
            case powInfChecked (q, s, cap) of
              SOME _ =>
                let
                  val {aDist, bDist} = weightDistributions bdg qc
                  fun findD w =
                    if w > n then 0
                    else if k = 0 then
                      if IntInf.> (lookupWeight (aDist, w), z0) then w else findD (w + 1)
                    else
                      if IntInf.> (lookupWeight (bDist, w), lookupWeight (aDist, w)) then w else findD (w + 1)
                  val d = findD 1
                  fun checkPure w =
                    if w >= d then true
                    else if IntInf.> (lookupWeight (aDist, w), z0) then false
                    else checkPure (w + 1)
                  val pure = if k = 0 then true else checkPure 1
                  (* Find an explicit logical witness of weight d when normalizer size is small *)
                  val witnessOpt =
                    case powInfChecked (q, n + k, cap) of
                      NONE => NONE
                    | SOME _ =>
                        let
                          val rN = Vector.length normRref
                          val elems = allFieldElems (f, #maxCodewords bdg)
                          val qInt = Vector.length elems
                          fun findWit (idx, cur) =
                            if idx >= rN then
                              let
                                val pv = (Vector.tabulate (n, fn j => Vector.sub (cur, j)),
                                          Vector.tabulate (n, fn j => Vector.sub (cur, n + j)))
                              in
                                if symplecticWeight pv = d andalso (k = 0 orelse not (inStabilizer (qc, pv))) then
                                  SOME pv
                                else NONE
                              end
                            else
                              let
                                val row = Vector.sub (normRref, idx)
                                fun lp si =
                                  if si >= qInt then NONE
                                  else
                                    let
                                      val sc = Vector.sub (elems, si)
                                      val next =
                                        if FF.isZero sc then cur
                                        else Vector.tabulate (2 * n, fn j =>
                                          FF.add (f, Vector.sub (cur, j), FF.mul (f, sc, Vector.sub (row, j))))
                                    in
                                      case findWit (idx + 1, next) of
                                        SOME w => SOME w
                                      | NONE => lp (si + 1)
                                    end
                              in lp 0 end
                        in
                          findWit (0, Vector.tabulate (2 * n, fn _ => FF.zero f))
                        end
                in
                  MathError.Decided {distance = d, isPure = pure, witness = witnessOpt}
                end
            | NONE =>
                (* Bounded search over normalizer rows up to maxMinWeightNodes *)
                let
                  val maxNodes = #maxMinWeightNodes bdg
                  val rN = Vector.length normRref
                  val zero2n = Vector.tabulate (2 * n, fn _ => FF.zero f)
                  fun searchW (w, ub, best, vis) =
                    if w > rN orelse vis >= maxNodes then
                      MathError.Undetermined {
                        reason = "quantum minimum distance budget exceeded",
                        partial = {lowerBound = 1, upperBound = ub, bestWitness = best, nodesVisited = vis}
                      }
                    else
                      let
                        fun pick (startI, left, cur, ubA, bestA, visA) =
                          if visA >= maxNodes then (ubA, bestA, visA, true)
                          else if left = 0 then
                            let
                              val pv = (Vector.tabulate (n, fn j => Vector.sub (cur, j)),
                                        Vector.tabulate (n, fn j => Vector.sub (cur, n + j)))
                              val wt = symplecticWeight pv
                              val vis' = visA + 1
                            in
                              if wt > 0 andalso wt < ubA andalso (k = 0 orelse not (inStabilizer (qc, pv))) then
                                (wt, SOME pv, vis', false)
                              else (ubA, bestA, vis', false)
                            end
                          else
                            let
                              val maxI = rN - left
                              fun lp (i, ubB, bestB, visB) =
                                if i > maxI then (ubB, bestB, visB, false)
                                else if visB >= maxNodes then (ubB, bestB, visB, true)
                                else
                                  let
                                    val row = Vector.sub (normRref, i)
                                    val next = Vector.tabulate (2 * n, fn j =>
                                      FF.add (f, Vector.sub (cur, j), Vector.sub (row, j)))
                                    val (u1, b1, v1, hit) = pick (i + 1, left - 1, next, ubB, bestB, visB)
                                  in
                                    if hit then (u1, b1, v1, true) else lp (i + 1, u1, b1, v1)
                                  end
                            in lp (startI, ubA, bestA, visA) end
                        val (u1, b1, v1, hit) = pick (0, w, zero2n, ub, best, vis)
                      in
                        if hit then
                          MathError.Undetermined {
                            reason = "quantum minimum distance budget exceeded",
                            partial = {lowerBound = 1, upperBound = u1, bestWitness = b1, nodesVisited = v1}
                          }
                        else searchW (w + 1, u1, b1, v1)
                      end
                in
                  searchW (1, n + 1, NONE, 0)
                end
          end
      end

  (* ---- Quantum bounds and built-in BKQC table ---- *)

  fun quantumSingletonBound (n : int, k : int) : int =
    if n < 0 orelse k < 0 orelse k > n then
      MathError.raiseError (MathError.Domain, "QuantumCode.quantumSingletonBound", "require 0 <= k <= n")
    else ((n - k) div 2) + 1

  fun quantumHammingBound (q : IntInf.int, n : int, k : int) : int =
    if IntInf.< (q, z2) orelse n < 0 orelse k < 0 orelse k > n then
      MathError.raiseError (MathError.Domain, "QuantumCode.quantumHammingBound", "invalid parameters")
    else
      let
        val limit = powInf (q, n - k)
        val q2m1 = IntInf.- (IntInf.* (q, q), z1)
        val sing = quantumSingletonBound (n, k)
        fun findT (t, vol) =
          if 2 * t + 1 >= sing then t
          else
            let
              val nextTerm = IntInf.* (Comb.binomial (IntInf.fromInt n, t + 1), powInf (q2m1, t + 1))
              val vol' = IntInf.+ (vol, nextTerm)
            in
              if IntInf.<= (vol', limit) then findT (t + 1, vol') else t
            end
        val tMax = findT (0, z1)
      in
        Int.min (sing, 2 * tMax + 2)
      end

  val builtinBkqc : bkqc_entry list = [
    {q = z2, n = 4, k = 2, dMin = 2, dMax = 2},
    {q = z2, n = 5, k = 1, dMin = 3, dMax = 3},
    {q = z2, n = 6, k = 0, dMin = 4, dMax = 4},
    {q = z2, n = 7, k = 1, dMin = 3, dMax = 3},
    {q = z2, n = 8, k = 3, dMin = 3, dMax = 3},
    {q = z2, n = 9, k = 1, dMin = 3, dMax = 3},
    {q = z2, n = 10, k = 2, dMin = 4, dMax = 4},
    {q = z2, n = 11, k = 1, dMin = 5, dMax = 5},
    {q = z2, n = 12, k = 0, dMin = 6, dMax = 6},
    {q = z2, n = 13, k = 1, dMin = 5, dMax = 5},
    {q = z2, n = 15, k = 7, dMin = 3, dMax = 3},
    {q = z2, n = 17, k = 1, dMin = 7, dMax = 7},
    {q = z2, n = 18, k = 2, dMin = 6, dMax = 6},
    {q = z2, n = 23, k = 1, dMin = 7, dMax = 9},
    {q = z2, n = 25, k = 1, dMin = 9, dMax = 9},
    {q = IntInf.fromInt 3, n = 5, k = 1, dMin = 3, dMax = 3}
  ]

  fun bkqcBounds (q : IntInf.int, n : int, k : int) : bkqc_entry =
    if IntInf.< (q, z2) orelse n < 0 orelse k < 0 orelse k > n then
      MathError.raiseError (MathError.Domain, "QuantumCode.bkqcBounds", "invalid parameters")
    else if n = 0 then {q = q, n = 0, k = 0, dMin = 0, dMax = 0}
    else if k = n then {q = q, n = n, k = n, dMin = 1, dMax = 1}
    else
      case List.find (fn e => #q e = q andalso #n e = n andalso #k e = k) builtinBkqc of
        SOME entry => entry
      | NONE =>
          let
            val dMax = quantumSingletonBound (n, k)
          in
            {q = q, n = n, k = k, dMin = 1, dMax = dMax}
          end
end
