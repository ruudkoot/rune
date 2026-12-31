(* Sparse second-order cone programming (SOCP) and convex QCQP solver via
   Homogeneous Self-Dual Embedding (HSDE) primal-dual interior-point method
   with Nesterov-Todd scaling over `SparseLdlt`.

   Implements: OPT_SOCP *)
structure OptSocp :> OPT_SOCP =
struct
  structure E = OptError
  structure L = OptLimits
  structure C = OptCommon

  datatype status = datatype OptLp.status
  datatype sense = datatype OptLp.sense

  datatype cone =
      Zero of int
    | NonNeg of int
    | Soc of int
    | RotatedSoc of int

  type problem = {
    sense : sense,
    c : RealVector.vector,
    objOffset : real,
    a : SparseMat.f64 option,
    b : RealVector.vector option,
    g : SparseMat.f64,
    h : RealVector.vector,
    cones : cone list
  }

  type quad_ineq = {
    p : SparseMat.f64,
    q : RealVector.vector,
    r : real
  }

  type qcqp_problem = {
    sense : sense,
    p0 : SparseMat.f64 option,
    c : RealVector.vector,
    objOffset : real,
    quadCons : quad_ineq list,
    a : SparseMat.f64 option,
    rowLower : RealVector.vector option,
    rowUpper : RealVector.vector option,
    colLower : RealVector.vector,
    colUpper : RealVector.vector
  }

  type options = {
    tolFeas : real,
    tolGap : real,
    tolInfeas : real,
    maxIter : int,
    limits : OptLimits.t
  }

  type solution = {
    status : status,
    objVal : real,
    dualObjVal : real,
    x : RealVector.vector,
    y : RealVector.vector,
    z : RealVector.vector,
    s : RealVector.vector,
    primalRes : real,
    dualRes : real,
    dualityGap : real,
    iterations : int,
    infeasibleCert : RealVector.vector option,
    unboundedCert : RealVector.vector option
  }

  val defaultOptions : options = {
    tolFeas = 1.0e~8,
    tolGap = 1.0e~8,
    tolInfeas = 1.0e~8,
    maxIter = 150,
    limits = L.default
  }

  val invSqrt2 : real = 1.0 / Math.sqrt 2.0
  val sqrt2 : real = Math.sqrt 2.0

  fun coneDim (cn : cone) : int =
    case cn of
      Zero k => if k < 1 then E.fail (E.InvalidModel, "Zero cone dimension must be >= 1") else k
    | NonNeg k => if k < 1 then E.fail (E.InvalidModel, "NonNeg cone dimension must be >= 1") else k
    | Soc k => if k < 2 then E.fail (E.InvalidModel, "Soc cone dimension must be >= 2") else k
    | RotatedSoc k => if k < 3 then E.fail (E.InvalidModel, "RotatedSoc cone dimension must be >= 3") else k

  fun validateOptions (opts : options) : unit =
    let
      val () = L.validate (#limits opts)
    in
      if not (Real.isFinite (#tolFeas opts)) orelse #tolFeas opts <= 0.0 then
        E.fail (E.InvalidConfig, "tolFeas must be finite and positive")
      else if not (Real.isFinite (#tolGap opts)) orelse #tolGap opts <= 0.0 then
        E.fail (E.InvalidConfig, "tolGap must be finite and positive")
      else if not (Real.isFinite (#tolInfeas opts)) orelse #tolInfeas opts <= 0.0 then
        E.fail (E.InvalidConfig, "tolInfeas must be finite and positive")
      else if #maxIter opts <= 0 then
        E.fail (E.InvalidConfig, "maxIter must be positive")
      else ()
    end

  (* Internal normalized cone block: either NonNeg slice or standard Soc slice *)
  datatype norm_cone =
      NcNonNeg of {offset : int, dim : int}
    | NcSoc of {offset : int, dim : int, auxIdx : int}

  (* Nesterov-Todd scaling per block *)
  datatype nt_block =
      NtNonNeg of {offset : int, dim : int, w : RealVector.vector}
    | NtSoc of {offset : int, dim : int, auxIdx : int, eta : real, w0 : real, w1 : RealVector.vector}

  (* Apply W * v (when inv = false) or W^{-1} * v (when inv = true) across all blocks *)
  fun applyW (blocks : nt_block list, inv : bool, v : RealVector.vector) : RealVector.vector =
    let
      val m = RealVector.length v
      val out = RealArray.array (m, 0.0)
      val () = List.app (fn blk =>
        case blk of
          NtNonNeg {offset, dim, w} =>
            let
              fun loop i =
                if i >= dim then ()
                else
                  let
                    val wi = RealVector.sub (w, i)
                    val vi = RealVector.sub (v, offset + i)
                  in
                    RealArray.update (out, offset + i, if inv then vi / wi else wi * vi);
                    loop (i + 1)
                  end
            in loop 0 end
        | NtSoc {offset, dim, eta, w0, w1, ...} =>
            (* W_bar = [w0, w1^T; w1, I + w1 w1^T / (w0 + 1)]
               W_bar^{-1} = [w0, -w1^T; -w1, I + w1 w1^T / (w0 + 1)] *)
            let
              val sc = if inv then 1.0 / eta else eta
              val sgn = if inv then ~1.0 else 1.0
              val v0 = RealVector.sub (v, offset)
              fun dotTail (i, acc) =
                if i >= dim - 1 then acc
                else dotTail (i + 1, acc + RealVector.sub (w1, i) * RealVector.sub (v, offset + 1 + i))
              val w1v1 = dotTail (0, 0.0)
              val out0 = sc * (w0 * v0 + sgn * w1v1)
              val alpha = sgn * v0 + w1v1 / (w0 + 1.0)
              fun loop i =
                if i >= dim - 1 then ()
                else
                  let
                    val vi = RealVector.sub (v, offset + 1 + i)
                    val wi = RealVector.sub (w1, i)
                  in
                    RealArray.update (out, offset + 1 + i, sc * (vi + alpha * wi));
                    loop (i + 1)
                  end
            in
              RealArray.update (out, offset, out0);
              loop 0
            end) blocks
    in
      RealArray.vector out
    end

  (* Apply W^2 * v directly (for iterative refinement / residual checks) *)
  fun applyW2 (blocks : nt_block list, v : RealVector.vector) : RealVector.vector =
    applyW (blocks, false, applyW (blocks, false, v))

  (* Jordan product u o v on normalized cones *)
  fun jordanProd (cones : norm_cone list, u : RealVector.vector, v : RealVector.vector) : RealVector.vector =
    let
      val m = RealVector.length u
      val out = RealArray.array (m, 0.0)
      val () = List.app (fn cn =>
        case cn of
          NcNonNeg {offset, dim} =>
            let
              fun loop i =
                if i >= dim then ()
                else (RealArray.update (out, offset + i,
                        RealVector.sub (u, offset + i) * RealVector.sub (v, offset + i));
                      loop (i + 1))
            in loop 0 end
        | NcSoc {offset, dim, ...} =>
            let
              val u0 = RealVector.sub (u, offset)
              val v0 = RealVector.sub (v, offset)
              fun loop (i, dotT) =
                if i >= dim then dotT
                else
                  let
                    val ui = RealVector.sub (u, offset + i)
                    val vi = RealVector.sub (v, offset + i)
                  in
                    RealArray.update (out, offset + i, u0 * vi + v0 * ui);
                    loop (i + 1, dotT + ui * vi)
                  end
              val d = loop (1, 0.0)
            in
              RealArray.update (out, offset, u0 * v0 + d)
            end) cones
    in
      RealArray.vector out
    end

  (* Jordan inverse lam^{-1} o w on normalized cones *)
  fun jordanInvProd (cones : norm_cone list, lam : RealVector.vector, w : RealVector.vector) : RealVector.vector =
    let
      val m = RealVector.length lam
      val out = RealArray.array (m, 0.0)
      val () = List.app (fn cn =>
        case cn of
          NcNonNeg {offset, dim} =>
            let
              fun loop i =
                if i >= dim then ()
                else (RealArray.update (out, offset + i,
                        RealVector.sub (w, offset + i) / Real.max (1.0e~30, RealVector.sub (lam, offset + i)));
                      loop (i + 1))
            in loop 0 end
        | NcSoc {offset, dim, ...} =>
            let
              val l0 = RealVector.sub (lam, offset)
              val w0 = RealVector.sub (w, offset)
              fun sums (i, l1sq, l1w1) =
                if i >= dim then (l1sq, l1w1)
                else
                  let
                    val li = RealVector.sub (lam, offset + i)
                    val wi = RealVector.sub (w, offset + i)
                  in sums (i + 1, l1sq + li * li, l1w1 + li * wi) end
              val (l1sq, l1w1) = sums (1, 0.0, 0.0)
              val det = Real.max (1.0e~30, l0 * l0 - l1sq)
              val y0 = (l0 * w0 - l1w1) / det
              val invL0 = 1.0 / Real.max (1.0e~30, l0)
              fun fill i =
                if i >= dim then ()
                else
                  (RealArray.update (out, offset + i,
                     (RealVector.sub (w, offset + i) - y0 * RealVector.sub (lam, offset + i)) * invL0);
                   fill (i + 1))
            in
              RealArray.update (out, offset, y0);
              fill 1
            end) cones
    in
      RealArray.vector out
    end

  (* Cone identity element e (1 on NonNeg, (1, 0, ..., 0) on Soc) *)
  fun coneIdentity (m : int, cones : norm_cone list) : RealVector.vector =
    let
      val e = RealArray.array (m, 0.0)
      val () = List.app (fn cn =>
        case cn of
          NcNonNeg {offset, dim} =>
            let fun loop i = if i >= dim then () else (RealArray.update (e, offset + i, 1.0); loop (i + 1))
            in loop 0 end
        | NcSoc {offset, ...} => RealArray.update (e, offset, 1.0)) cones
    in
      RealArray.vector e
    end

  (* Maximum step alpha in [0, 1] such that v + alpha * dv remains in cone K *)
  fun coneStepToBoundary (cones : norm_cone list, v : RealVector.vector, dv : RealVector.vector) : real =
    let
      fun blockStep (cn, aCur) =
        case cn of
          NcNonNeg {offset, dim} =>
            let
              fun loop (i, a) =
                if i >= dim then a
                else
                  let val di = RealVector.sub (dv, offset + i)
                  in
                    if di < ~1.0e~20 then
                      loop (i + 1, Real.min (a, ~(RealVector.sub (v, offset + i)) / di))
                    else loop (i + 1, a)
                  end
            in loop (0, aCur) end
        | NcSoc {offset, dim, ...} =>
            let
              val v0 = RealVector.sub (v, offset)
              val d0 = RealVector.sub (dv, offset)
              fun sums (i, v1sq, d1sq, v1d1) =
                if i >= dim then (v1sq, d1sq, v1d1)
                else
                  let
                    val vi = RealVector.sub (v, offset + i)
                    val di = RealVector.sub (dv, offset + i)
                  in sums (i + 1, v1sq + vi * vi, d1sq + di * di, v1d1 + vi * di) end
              val (v1sq, d1sq, v1d1) = sums (1, 0.0, 0.0, 0.0)
              val a1 = if d0 < ~1.0e~20 then Real.min (aCur, (~v0) / d0) else aCur
              val qa = d0 * d0 - d1sq
              val qb = 2.0 * (v0 * d0 - v1d1)
              val qc = Real.max (0.0, v0 * v0 - v1sq)
            in
              if Real.abs qa <= 1.0e~18 * (Real.abs qb + qc + 1.0e~30) then
                if qb < ~1.0e~20 then Real.min (a1, (~qc) / qb) else a1
              else
                let val disc = qb * qb - 4.0 * qa * qc
                in
                  if disc < 0.0 then a1
                  else
                    let val sd = Math.sqrt disc
                    in
                      if qa < 0.0 then
                        (* Unique positive root: 2 c / (-b + sd) *)
                        let val denom = (~qb) + sd
                        in if denom > 1.0e~30 then Real.min (a1, (2.0 * qc) / denom) else a1 end
                      else if qb < 0.0 then
                        (* Smaller positive root: 2 c / (-b + sd) *)
                        let val denom = (~qb) + sd
                        in if denom > 1.0e~30 then Real.min (a1, (2.0 * qc) / denom) else a1 end
                      else a1
                    end
                end
            end
    in
      Real.max (0.0, List.foldl blockStep 1.0 cones)
    end

  (* Compute Nesterov-Todd scaling blocks and scaled variable lambda = W z *)
  fun computeNtScaling (cones : norm_cone list, s : RealVector.vector, z : RealVector.vector)
      : nt_block list * RealVector.vector =
    let
      val m = RealVector.length s
      val lamA = RealArray.array (m, 0.0)
      fun makeBlk cn =
        case cn of
          NcNonNeg {offset, dim} =>
            let
              val w = RealVector.tabulate (dim, fn i =>
                let
                  val si = Real.max (1.0e~20, RealVector.sub (s, offset + i))
                  val zi = Real.max (1.0e~20, RealVector.sub (z, offset + i))
                in
                  RealArray.update (lamA, offset + i, Math.sqrt (si * zi));
                  Math.sqrt (si / zi)
                end)
            in NtNonNeg {offset = offset, dim = dim, w = w} end
        | NcSoc {offset, dim, auxIdx} =>
            let
              val s0 = RealVector.sub (s, offset)
              val z0 = RealVector.sub (z, offset)
              fun sums (i, s1sq, z1sq) =
                if i >= dim then (s1sq, z1sq)
                else
                  let
                    val si = RealVector.sub (s, offset + i)
                    val zi = RealVector.sub (z, offset + i)
                  in sums (i + 1, s1sq + si * si, z1sq + zi * zi) end
              val (s1sq, z1sq) = sums (1, 0.0, 0.0)
              val sRes = Real.max (1.0e~24, s0 * s0 - s1sq)
              val zRes = Real.max (1.0e~24, z0 * z0 - z1sq)
              val sNorm = Math.sqrt sRes
              val zNorm = Math.sqrt zRes
              val sb0 = s0 / sNorm
              val zb0 = z0 / zNorm
              fun dotBar (i, acc) =
                if i >= dim then acc
                else dotBar (i + 1, acc + (RealVector.sub (s, offset + i) / sNorm)
                                        * (RealVector.sub (z, offset + i) / zNorm))
              val sbzb = sb0 * zb0 + dotBar (1, 0.0)
              val gamma = Math.sqrt (Real.max (1.0, 0.5 * (1.0 + sbzb)))
              val inv2g = 0.5 / gamma
              val w0 = (sb0 + zb0) * inv2g
              val w1 = RealVector.tabulate (dim - 1, fn i =>
                ((RealVector.sub (s, offset + 1 + i) / sNorm)
                 - (RealVector.sub (z, offset + 1 + i) / zNorm)) * inv2g)
              val eta = Math.sqrt (sNorm / zNorm)
              val blk = NtSoc {offset = offset, dim = dim, auxIdx = auxIdx, eta = eta, w0 = w0, w1 = w1}
              (* lambda = W z *)
              val w1z1 =
                let
                  fun go (i, acc) =
                    if i >= dim - 1 then acc
                    else go (i + 1, acc + RealVector.sub (w1, i) * RealVector.sub (z, offset + 1 + i))
                in go (0, 0.0) end
              val lam0 = eta * (w0 * z0 + w1z1)
              val alpha = z0 + w1z1 / (w0 + 1.0)
              fun fillLam i =
                if i >= dim - 1 then ()
                else
                  (RealArray.update (lamA, offset + 1 + i,
                     eta * (RealVector.sub (z, offset + 1 + i) + alpha * RealVector.sub (w1, i)));
                   fillLam (i + 1))
            in
              RealArray.update (lamA, offset, lam0);
              fillLam 0;
              blk
            end
      val blks = List.map makeBlk cones
    in
      (blks, RealArray.vector lamA)
    end

  (* Core HSDE SOCP Solver *)
  fun solve (opts : options) (prob : problem) : solution =
    let
      val () = validateOptions opts
      val lim = #limits opts
      val (mOrig, n) = SparseMat.shape (#g prob)
      val () =
        if RealVector.length (#c prob) <> n then
          E.fail (E.ShapeMismatch, "c length must equal cols(G)")
        else if RealVector.length (#h prob) <> mOrig then
          E.fail (E.ShapeMismatch, "h length must equal rows(G)")
        else ()
      val coneSum = List.foldl (fn (cn, acc) => acc + coneDim cn) 0 (#cones prob)
      val () =
        if coneSum <> mOrig then
          E.fail (E.ShapeMismatch, "sum of cone dimensions must equal rows(G)")
        else ()
      val (pOrig, aOrig, bOrig) =
        case (#a prob, #b prob) of
          (NONE, NONE) => (0, SparseMat.empty TensorDtype.f64 (0, n), C.zerosVec 0)
        | (SOME aM, SOME bV) =>
            let
              val (pa, na) = SparseMat.shape aM
            in
              if na <> n orelse RealVector.length bV <> pa then
                E.fail (E.ShapeMismatch, "equality A and b shapes do not match problem")
              else (pa, aM, bV)
            end
        | _ => E.fail (E.InvalidModel, "A and b must either both be SOME or both be NONE")

      val nnzTot = SparseMat.nnz (#g prob) + SparseMat.nnz aOrig
      val () =
        if n > #maxVars lim then E.fail (E.LimitExceeded, "variables exceed maxVars")
        else if mOrig + pOrig > #maxCons lim then E.fail (E.LimitExceeded, "constraints exceed maxCons")
        else if nnzTot > #maxNnz lim then E.fail (E.LimitExceeded, "nonzeros exceed maxNnz")
        else ()
      val () = C.checkFinite ("objOffset", #objOffset prob)
      val () = C.checkFiniteVec ("c", #c prob)
      val () = C.checkFiniteSparse ("G", #g prob)
      val () = C.checkFiniteVec ("h", #h prob)
      val () = C.checkFiniteSparse ("A", aOrig)
      val () = C.checkFiniteVec ("b", bOrig)

      val isMax = (#sense prob = Maximize)
      val sign = if isMax then ~1.0 else 1.0
      val cMin = if isMax then RealVector.map (fn v => ~v) (#c prob) else #c prob
      val offsetMin = sign * (#objOffset prob)

      (* Extract Zero cones into A_eq, and orthogonally map RotatedSoc -> Soc!
         Keep original-to-internal row mapping for exact recovery of (s, z). *)
      val gCsr = SparseMat.toCsr (#g prob)
      val gRp = SparseMat.rowPtr gCsr
      val gCi = SparseMat.colIdx gCsr
      val gVal = SparseMat.valuesReal gCsr

      fun gRowEntries (r : int) : (int * real) list =
        let
          val s = Vector.sub (gRp, r)
          val e = Vector.sub (gRp, r + 1)
          fun go (p, acc) =
            if p >= e then List.rev acc
            else go (p + 1, (Vector.sub (gCi, p), RealVector.sub (gVal, p)) :: acc)
        in go (s, []) end

      val eqTrips = ref (C.sparseToTriplets aOrig)
      val eqBList = ref (List.rev (List.tabulate (pOrig, fn i => RealVector.sub (bOrig, i))))
      val pCur = ref pOrig

      val gNormTrips = ref ([] : (int * int * real) list)
      val hNormList = ref ([] : real list)
      val mCur = ref 0
      val auxCount = ref 0
      val normConesRev = ref ([] : norm_cone list)

      (* Map each original cone block so we can invert RotatedSoc & Zero cleanly *)
      datatype orig_map =
          MapZero of {origOff : int, eqOff : int, dim : int}
        | MapNonNeg of {origOff : int, normOff : int, dim : int}
        | MapSoc of {origOff : int, normOff : int, dim : int}
        | MapRotSoc of {origOff : int, normOff : int, dim : int}

      val origMapsRev = ref ([] : orig_map list)
      val () =
        let
          fun procCones ([], origOff) = ()
            | procCones (cn :: rest, origOff) =
                case cn of
                  Zero k =>
                    let
                      val eqOff = !pCur
                      fun addR i =
                        if i >= k then ()
                        else
                          let
                            val r = origOff + i
                            val eqR = eqOff + i
                          in
                            List.app (fn (col, v) => eqTrips := (eqR, col, v) :: !eqTrips) (gRowEntries r);
                            eqBList := RealVector.sub (#h prob, r) :: !eqBList;
                            addR (i + 1)
                          end
                    in
                      addR 0;
                      pCur := eqOff + k;
                      origMapsRev := MapZero {origOff = origOff, eqOff = eqOff, dim = k} :: !origMapsRev;
                      procCones (rest, origOff + k)
                    end
                | NonNeg k =>
                    let
                      val nOff = !mCur
                      fun addR i =
                        if i >= k then ()
                        else
                          let
                            val r = origOff + i
                            val nr = nOff + i
                          in
                            List.app (fn (col, v) => gNormTrips := (nr, col, v) :: !gNormTrips) (gRowEntries r);
                            hNormList := RealVector.sub (#h prob, r) :: !hNormList;
                            addR (i + 1)
                          end
                    in
                      addR 0;
                      mCur := nOff + k;
                      normConesRev := NcNonNeg {offset = nOff, dim = k} :: !normConesRev;
                      origMapsRev := MapNonNeg {origOff = origOff, normOff = nOff, dim = k} :: !origMapsRev;
                      procCones (rest, origOff + k)
                    end
                | Soc k =>
                    let
                      val nOff = !mCur
                      val auxId = !auxCount
                      fun addR i =
                        if i >= k then ()
                        else
                          let
                            val r = origOff + i
                            val nr = nOff + i
                          in
                            List.app (fn (col, v) => gNormTrips := (nr, col, v) :: !gNormTrips) (gRowEntries r);
                            hNormList := RealVector.sub (#h prob, r) :: !hNormList;
                            addR (i + 1)
                          end
                    in
                      addR 0;
                      mCur := nOff + k;
                      auxCount := auxId + 1;
                      normConesRev := NcSoc {offset = nOff, dim = k, auxIdx = auxId} :: !normConesRev;
                      origMapsRev := MapSoc {origOff = origOff, normOff = nOff, dim = k} :: !origMapsRev;
                      procCones (rest, origOff + k)
                    end
                | RotatedSoc k =>
                    (* Orthogonal isometric map:
                       row 0' = (row 0 + row 1) / sqrt(2)
                       row 1' = (row 0 - row 1) / sqrt(2)
                       row i' = row i (i >= 2) *)
                    let
                      val nOff = !mCur
                      val auxId = !auxCount
                      val r0 = gRowEntries origOff
                      val r1 = gRowEntries (origOff + 1)
                      val h0 = RealVector.sub (#h prob, origOff)
                      val h1 = RealVector.sub (#h prob, origOff + 1)
                      val () = List.app (fn (col, v) =>
                        gNormTrips := (nOff, col, invSqrt2 * v) :: (nOff + 1, col, invSqrt2 * v) :: !gNormTrips) r0
                      val () = List.app (fn (col, v) =>
                        gNormTrips := (nOff, col, invSqrt2 * v) :: (nOff + 1, col, ~invSqrt2 * v) :: !gNormTrips) r1
                      val () = hNormList := (invSqrt2 * (h0 - h1)) :: (invSqrt2 * (h0 + h1)) :: !hNormList
                      fun addTail i =
                        if i >= k then ()
                        else
                          let
                            val r = origOff + i
                            val nr = nOff + i
                          in
                            List.app (fn (col, v) => gNormTrips := (nr, col, v) :: !gNormTrips) (gRowEntries r);
                            hNormList := RealVector.sub (#h prob, r) :: !hNormList;
                            addTail (i + 1)
                          end
                    in
                      addTail 2;
                      mCur := nOff + k;
                      auxCount := auxId + 1;
                      normConesRev := NcSoc {offset = nOff, dim = k, auxIdx = auxId} :: !normConesRev;
                      origMapsRev := MapRotSoc {origOff = origOff, normOff = nOff, dim = k} :: !origMapsRev;
                      procCones (rest, origOff + k)
                    end
        in procCones (#cones prob, 0) end

      val p = !pCur
      val m = !mCur
      val nAux = !auxCount
      val normCones = List.rev (!normConesRev)
      val origMaps = List.rev (!origMapsRev)
      val aMat = SparseMat.fromTriplets TensorDtype.f64 {rows = p, cols = n, entries = !eqTrips}
      val bVec = RealVector.fromList (List.rev (!eqBList))
      val gMat = SparseMat.fromTriplets TensorDtype.f64 {rows = m, cols = n, entries = !gNormTrips}
      val hVec = RealVector.fromList (List.rev (!hNormList))

      (* Helper to map internal (yEq, sNorm, zNorm) back to original (yOrig, sOrig, zOrig) *)
      fun unmapSolution (yEq : RealVector.vector, sNorm : RealVector.vector, zNorm : RealVector.vector)
          : RealVector.vector * RealVector.vector * RealVector.vector =
        let
          val yOut = RealVector.tabulate (pOrig, fn i => RealVector.sub (yEq, i))
          val sOut = RealArray.array (mOrig, 0.0)
          val zOut = RealArray.array (mOrig, 0.0)
          val () = List.app (fn mp =>
            case mp of
              MapZero {origOff, eqOff, dim} =>
                let
                  fun loop i =
                    if i >= dim then ()
                    else
                      (RealArray.update (sOut, origOff + i, 0.0);
                       RealArray.update (zOut, origOff + i, RealVector.sub (yEq, eqOff + i));
                       loop (i + 1))
                in loop 0 end
            | MapNonNeg {origOff, normOff, dim} =>
                let
                  fun loop i =
                    if i >= dim then ()
                    else
                      (RealArray.update (sOut, origOff + i, RealVector.sub (sNorm, normOff + i));
                       RealArray.update (zOut, origOff + i, RealVector.sub (zNorm, normOff + i));
                       loop (i + 1))
                in loop 0 end
            | MapSoc {origOff, normOff, dim} =>
                let
                  fun loop i =
                    if i >= dim then ()
                    else
                      (RealArray.update (sOut, origOff + i, RealVector.sub (sNorm, normOff + i));
                       RealArray.update (zOut, origOff + i, RealVector.sub (zNorm, normOff + i));
                       loop (i + 1))
                in loop 0 end
            | MapRotSoc {origOff, normOff, dim} =>
                let
                  val s0 = RealVector.sub (sNorm, normOff)
                  val s1 = RealVector.sub (sNorm, normOff + 1)
                  val z0 = RealVector.sub (zNorm, normOff)
                  val z1 = RealVector.sub (zNorm, normOff + 1)
                  fun loop i =
                    if i >= dim then ()
                    else
                      (RealArray.update (sOut, origOff + i, RealVector.sub (sNorm, normOff + i));
                       RealArray.update (zOut, origOff + i, RealVector.sub (zNorm, normOff + i));
                       loop (i + 1))
                in
                  RealArray.update (sOut, origOff, invSqrt2 * (s0 + s1));
                  RealArray.update (sOut, origOff + 1, invSqrt2 * (s0 - s1));
                  RealArray.update (zOut, origOff, invSqrt2 * (z0 + z1));
                  RealArray.update (zOut, origOff + 1, invSqrt2 * (z0 - z1));
                  loop 2
                end) origMaps
        in
          (yOut, RealArray.vector sOut, RealArray.vector zOut)
        end
    in
      if m = 0 then
        (* Pure linear equality problem: delegate to OptLp *)
        let
          val lpSol = OptLp.solve {
            method = OptLp.DualSimplex,
            presolve = true,
            scale = true,
            crossover = false,
            tolFeas = #tolFeas opts,
            tolOpt = #tolFeas opts,
            tolGap = #tolGap opts,
            maxIter = #maxIter opts,
            refactorFreq = 40,
            limits = lim
          } {
            sense = #sense prob,
            c = #c prob,
            objOffset = #objOffset prob,
            a = aMat,
            rowLower = bVec,
            rowUpper = bVec,
            colLower = RealVector.tabulate (n, fn _ => C.negInf),
            colUpper = RealVector.tabulate (n, fn _ => C.inf)
          }
          val (yO, sO, zO) = unmapSolution (RealVector.map (fn v => ~v) (#y lpSol), C.zerosVec 0, C.zerosVec 0)
        in
          {status = #status lpSol, objVal = #objVal lpSol, dualObjVal = #objVal lpSol,
           x = #x lpSol, y = yO, z = zO, s = sO,
           primalRes = #primalRes lpSol, dualRes = #dualRes lpSol, dualityGap = #dualityGap lpSol,
           iterations = #iterations lpSol, infeasibleCert = NONE, unboundedCert = #unboundedRay lpSol}
        end
      else
        let
          (* Total symmetric KKT dimension: n (x) + p (y) + m (z) + nAux (xi) *)
          val nKkt = n + p + m + nAux
          val aTrips = C.sparseToTriplets aMat
          val gTrips = C.sparseToTriplets gMat
          val ldltOpts : SparseLdlt.options = {
            mode = SparseLdlt.LdltIndefinite,
            ordering = SparseOrder.Amd,
            pivTol = 0.01,
            refineSteps = 1,
            limits = C.toSparseLimits lim
          }

          fun buildKkt (blks : nt_block list, regP : real, regD : real) : SparseMat.f64 =
            let
              (* x diagonal +regP, y diagonal -regD *)
              fun addX (j, acc) = if j >= n then acc else addX (j + 1, (j, j, regP) :: acc)
              fun addY (i, acc) = if i >= p then acc else addY (i + 1, (n + i, n + i, ~regD) :: acc)
              val offA = List.foldl (fn ((r, col, v), acc) =>
                (n + r, col, v) :: (col, n + r, v) :: acc) [] aTrips
              val offG = List.foldl (fn ((r, col, v), acc) =>
                (n + p + r, col, v) :: (col, n + p + r, v) :: acc) offA gTrips
              val withCones = List.foldl (fn (blk, acc) =>
                case blk of
                  NtNonNeg {offset, dim, w} =>
                    let
                      fun loop (i, a2) =
                        if i >= dim then a2
                        else
                          let val wi = RealVector.sub (w, i)
                              val idx = n + p + offset + i
                          in loop (i + 1, (idx, idx, ~(wi * wi + regD)) :: a2) end
                    in loop (0, acc) end
                | NtSoc {offset, dim, auxIdx, eta, w0, w1} =>
                    (* -W^2 = diag(+eta^2, -eta^2, ..., -eta^2) - (sqrt2*eta*w_bar)(sqrt2*eta*w_bar)^T *)
                    let
                      val eta2 = eta * eta
                      val xi = n + p + m + auxIdx
                      val z0 = n + p + offset
                      val c0 = ~(sqrt2 * eta * w0)
                      val acc0 = (z0, z0, eta2 - regD) :: (xi, xi, 1.0) :: (z0, xi, c0) :: (xi, z0, c0) :: acc
                      fun loop (i, a2) =
                        if i >= dim - 1 then a2
                        else
                          let
                            val zi = n + p + offset + 1 + i
                            val ci = ~(sqrt2 * eta * RealVector.sub (w1, i))
                          in
                            loop (i + 1, (zi, zi, ~(eta2 + regD)) :: (zi, xi, ci) :: (xi, zi, ci) :: a2)
                          end
                    in loop (0, acc0) end) offG blks
              val all = addY (0, addX (0, withCones))
            in
              SparseMat.fromTriplets TensorDtype.f64 {rows = nKkt, cols = nKkt, entries = all}
            end

          (* Initial cone identity e and symbolic KKT analysis *)
          val eCone = coneIdentity (m, normCones)
          val coneDegree = List.foldl (fn (cn, acc) =>
            case cn of NcNonNeg {dim, ...} => acc + dim | NcSoc _ => acc + 1) 0 normCones
          val (initBlks, _) = computeNtScaling (normCones, eCone, eCone)
          val kktSym = SparseLdlt.analyze ldltOpts (buildKkt (initBlks, 1.0e~8, 1.0e~8))

          (* Solve K [dx; dy; dz; dxi] = [rx; ry; rz; 0] with iterative refinement against exact W^2 *)
          fun kktSolve (fac : real SparseLdlt.factor, blks : nt_block list,
                        rx : RealVector.vector, ry : RealVector.vector, rz : RealVector.vector)
              : RealVector.vector * RealVector.vector * RealVector.vector =
            let
              fun solveOnce (bx, by, bz) =
                let
                  val rhs = RealVector.tabulate (nKkt, fn k =>
                    if k < n then RealVector.sub (bx, k)
                    else if k < n + p then RealVector.sub (by, k - n)
                    else if k < n + p + m then RealVector.sub (bz, k - n - p)
                    else 0.0)
                  val sol = Tensor.toRealVector (SparseLdlt.solveVec (fac, C.vecToTensor1 rhs))
                  val dx = RealVector.tabulate (n, fn j => RealVector.sub (sol, j))
                  val dy = RealVector.tabulate (p, fn i => RealVector.sub (sol, n + i))
                  val dz = RealVector.tabulate (m, fn i => RealVector.sub (sol, n + p + i))
                in (dx, dy, dz) end
              val (dx0, dy0, dz0) = solveOnce (rx, ry, rz)
              (* 1 step of iterative refinement against exact K *)
              val aty = C.spmvTSafe (aMat, dy0)
              val gtz = C.spmvTSafe (gMat, dz0)
              val ax = C.spmvSafe (aMat, dx0)
              val gx = C.spmvSafe (gMat, dx0)
              val w2z = applyW2 (blks, dz0)
              val ex = RealVector.tabulate (n, fn j => RealVector.sub (rx, j) - (RealVector.sub (aty, j) + RealVector.sub (gtz, j)))
              val ey = RealVector.tabulate (p, fn i => RealVector.sub (ry, i) - RealVector.sub (ax, i))
              val ez = RealVector.tabulate (m, fn i => RealVector.sub (rz, i) - (RealVector.sub (gx, i) - RealVector.sub (w2z, i)))
              val rNorm = C.normInf ex + C.normInf ey + C.normInf ez
            in
              if rNorm <= 1.0e~12 * (1.0 + C.normInf rx + C.normInf ry + C.normInf rz) then
                (dx0, dy0, dz0)
              else
                let
                  val (ddx, ddy, ddz) = solveOnce (ex, ey, ez)
                  val dx1 = RealVector.tabulate (n, fn j => RealVector.sub (dx0, j) + RealVector.sub (ddx, j))
                  val dy1 = RealVector.tabulate (p, fn i => RealVector.sub (dy0, i) + RealVector.sub (ddy, i))
                  val dz1 = RealVector.tabulate (m, fn i => RealVector.sub (dz0, i) + RealVector.sub (ddz, i))
                in (dx1, dy1, dz1) end
            end

          (* Starting point: primal/dual projection with strict interior shift *)
          val xA = RealArray.array (n, 0.0)
          val yA = RealArray.array (p, 0.0)
          val sA = C.vecToArr eCone
          val zA = C.vecToArr eCone
          val tauRef = ref 1.0
          val kappaRef = ref 1.0

          val () =
            (let
               val fac0 = SparseLdlt.factorize (kktSym, buildKkt (initBlks, 1.0e~8, 1.0e~8))
               val (x0, y0, z0) = kktSolve (fac0, initBlks, RealVector.map (fn v => ~v) cMin, bVec, hVec)
               val s0 = RealVector.map (fn v => ~v) z0
               (* Shift s0 and z0 strictly inside K *)
               fun shiftIntoCone (v : RealVector.vector) : RealVector.vector =
                 let
                   val alpha = ref 0.0
                   val () = List.app (fn cn =>
                     case cn of
                       NcNonNeg {offset, dim} =>
                         let
                           fun go i =
                             if i >= dim then ()
                             else
                               (let val vi = RealVector.sub (v, offset + i)
                                in if ~vi > !alpha then alpha := ~vi else () end;
                                go (i + 1))
                         in go 0 end
                     | NcSoc {offset, dim, ...} =>
                         let
                           val v0 = RealVector.sub (v, offset)
                           val tail = RealVector.tabulate (dim - 1, fn i => RealVector.sub (v, offset + 1 + i))
                           val nrm = C.norm2 tail
                           val need = nrm - v0
                         in if need > !alpha then alpha := need else () end) normCones
                   val shift = 1.0 + !alpha
                 in
                   RealVector.tabulate (m, fn i => RealVector.sub (v, i) + shift * RealVector.sub (eCone, i))
                 end
               val sInit = shiftIntoCone s0
               val zInit = shiftIntoCone z0
               fun copyArr (dst, src, len) =
                 let fun loop i = if i >= len then () else (RealArray.update (dst, i, RealVector.sub (src, i)); loop (i + 1))
                 in loop 0 end
             in
               copyArr (xA, x0, n);
               copyArr (yA, y0, p);
               copyArr (sA, sInit, m);
               copyArr (zA, zInit, m)
             end)
            handle _ => ()

          val normB = Real.max (1.0, C.norm2 bVec)
          val normH = Real.max (1.0, C.norm2 hVec)
          val normC = Real.max (1.0, C.norm2 cMin)
          val tolFeas = #tolFeas opts
          val tolGap = #tolGap opts
          val tolInfeas = #tolInfeas opts
          val maxIters = Int.min (#maxIter opts, #maxIter lim)
          val negC = RealVector.map (fn v => ~v) cMin

          fun solveHsdeDir (fac : real SparseLdlt.factor, blks : nt_block list,
                            dx2 : RealVector.vector, dy2 : RealVector.vector, dz2 : RealVector.vector,
                            denom : real,
                            bx : RealVector.vector, by : RealVector.vector, bz : RealVector.vector,
                            btau : real, dsScaled : RealVector.vector, dtk : real)
              : RealVector.vector * RealVector.vector * RealVector.vector * RealVector.vector * real * real =
            let
              val tau = !tauRef
              val kappa = !kappaRef
              val wDs = applyW (blks, false, dsScaled)
              val rhsY = RealVector.map (fn v => ~v) by
              val rhsZ = RealVector.tabulate (m, fn i => ~(RealVector.sub (bz, i)) - RealVector.sub (wDs, i))
              val (dx1, dy1, dz1) = kktSolve (fac, blks, bx, rhsY, rhsZ)
              val num = btau - dtk / tau - (C.dot (cMin, dx1) + C.dot (bVec, dy1) + C.dot (hVec, dz1))
              val dtau = num / denom
              val dx = RealVector.tabulate (n, fn j => RealVector.sub (dx1, j) + dtau * RealVector.sub (dx2, j))
              val dy = RealVector.tabulate (p, fn i => RealVector.sub (dy1, i) + dtau * RealVector.sub (dy2, i))
              val dz = RealVector.tabulate (m, fn i => RealVector.sub (dz1, i) + dtau * RealVector.sub (dz2, i))
              val wdz = applyW (blks, false, dz)
              val ds = applyW (blks, false, RealVector.tabulate (m, fn i =>
                RealVector.sub (dsScaled, i) - RealVector.sub (wdz, i)))
              val dkappa = (dtk - kappa * dtau) / tau
            in
              (dx, dy, dz, ds, dtau, dkappa)
            end

          fun ipmLoop (iter : int, reg : real)
              : status * RealVector.vector * RealVector.vector * RealVector.vector * RealVector.vector
                * real * real * real * int * RealVector.vector option * RealVector.vector option =
            let
              val xV = RealArray.vector xA
              val yV = RealArray.vector yA
              val sV = RealArray.vector sA
              val zV = RealArray.vector zA
              val tau = !tauRef
              val kappa = !kappaRef

              val ax = C.spmvSafe (aMat, xV)
              val gx = C.spmvSafe (gMat, xV)
              val aty = C.spmvTSafe (aMat, yV)
              val gtz = C.spmvTSafe (gMat, zV)

              (* HSDE residuals *)
              val rx = RealVector.tabulate (n, fn j =>
                RealVector.sub (aty, j) + RealVector.sub (gtz, j) + tau * RealVector.sub (cMin, j))
              val ry = RealVector.tabulate (p, fn i => ~(RealVector.sub (ax, i)) + tau * RealVector.sub (bVec, i))
              val rz = RealVector.tabulate (m, fn i =>
                ~(RealVector.sub (gx, i)) - RealVector.sub (sV, i) + tau * RealVector.sub (hVec, i))
              val cx = C.dot (cMin, xV)
              val by = C.dot (bVec, yV)
              val hz = C.dot (hVec, zV)
              val rtau = cx + by + hz + kappa

              val invTau = 1.0 / Real.max (1.0e~30, tau)
              val pObj = cx * invTau
              val dObj = (~(by + hz)) * invTau
              val pRes = (C.norm2 ry + C.norm2 rz) * invTau / Real.max (normB, normH)
              val dRes = C.norm2 rx * invTau / normC
              val relGap = Real.abs (pObj - dObj) / (1.0 + Real.max (Real.abs pObj, Real.abs dObj))

              (* Primal/Dual infeasibility certificate tests *)
              val pinfDen = ~(by + hz)
              val pinfCert =
                if pinfDen > 1.0e~12 then
                  let
                    val dualNorm = C.norm2 (RealVector.tabulate (n, fn j =>
                      RealVector.sub (aty, j) + RealVector.sub (gtz, j)))
                  in dualNorm / pinfDen end
                else C.inf
              val dinfDen = ~cx
              val dinfCert =
                if dinfDen > 1.0e~12 then
                  let
                    val primNorm = C.norm2 ax + C.norm2 (RealVector.tabulate (m, fn i =>
                      RealVector.sub (gx, i) + RealVector.sub (sV, i)))
                  in primNorm / dinfDen end
                else C.inf
            in
              if pRes <= tolFeas andalso dRes <= tolFeas andalso relGap <= tolGap andalso tau > 1.0e~12 then
                let
                  val xS = RealVector.map (fn v => v * invTau) xV
                  val yS = RealVector.map (fn v => v * invTau) yV
                  val sS = RealVector.map (fn v => v * invTau) sV
                  val zS = RealVector.map (fn v => v * invTau) zV
                in (Optimal, xS, yS, sS, zS, pRes, dRes, relGap, iter, NONE, NONE) end
              else if pinfCert <= tolInfeas andalso tau < 1.0e~6 * kappa then
                let
                  val zCert = RealVector.map (fn v => v / pinfDen) zV
                  val yCert = RealVector.map (fn v => v / pinfDen) yV
                in (Infeasible, C.zerosVec n, yCert, C.zerosVec m, zCert, pRes, dRes, relGap, iter, SOME zCert, NONE) end
              else if dinfCert <= tolInfeas andalso tau < 1.0e~6 * kappa then
                let
                  val xCert = RealVector.map (fn v => v / dinfDen) xV
                in (Unbounded, xCert, C.zerosVec p, C.zerosVec m, C.zerosVec m, pRes, dRes, relGap, iter, NONE, SOME xCert) end
              else if iter >= maxIters then
                let
                  val xS = RealVector.map (fn v => v * invTau) xV
                  val yS = RealVector.map (fn v => v * invTau) yV
                  val sS = RealVector.map (fn v => v * invTau) sV
                  val zS = RealVector.map (fn v => v * invTau) zV
                  val st =
                    if pRes <= 100.0 * tolFeas andalso dRes <= 100.0 * tolFeas andalso relGap <= 100.0 * tolGap then
                      Suboptimal
                    else MaxIter
                in (st, xS, yS, sS, zS, pRes, dRes, relGap, iter, NONE, NONE) end
              else
                let
                  val (blks, lam) = computeNtScaling (normCones, sV, zV)
                  val mu = (C.dot (sV, zV) + tau * kappa) / Real.fromInt (coneDegree + 1)
                  fun tryFac (rCur, tries) =
                    (SOME (SparseLdlt.factorize (kktSym, buildKkt (blks, rCur, rCur))))
                    handle _ =>
                      if tries <= 0 then NONE
                      else tryFac (rCur * 100.0, tries - 1)
                in
                  case tryFac (reg, 4) of
                    NONE =>
                      let
                        val xS = RealVector.map (fn v => v * invTau) xV
                        val yS = RealVector.map (fn v => v * invTau) yV
                        val sS = RealVector.map (fn v => v * invTau) sV
                        val zS = RealVector.map (fn v => v * invTau) zV
                      in (Stalled, xS, yS, sS, zS, pRes, dRes, relGap, iter, NONE, NONE) end
                  | SOME fac =>
                      let
                        val (dx2, dy2, dz2) = kktSolve (fac, blks, negC, bVec, hVec)
                        val denom = C.dot (cMin, dx2) + C.dot (bVec, dy2) + C.dot (hVec, dz2) - kappa / tau
                        val safeDenom = if Real.abs denom < 1.0e~20 then ~1.0e~20 else denom

                        (* 1. Affine-scaling predictor *)
                        val bxAff = RealVector.map (fn v => ~v) rx
                        val byAff = RealVector.map (fn v => ~v) ry
                        val bzAff = RealVector.map (fn v => ~v) rz
                        val dsAffRhs = RealVector.map (fn v => ~v) lam
                        val (_, _, dzAff, dsAff, dtauAff, dkappaAff) =
                          solveHsdeDir (fac, blks, dx2, dy2, dz2, safeDenom,
                                        bxAff, byAff, bzAff, ~rtau, dsAffRhs, ~(tau * kappa))
                        val wInvDsAff = applyW (blks, true, dsAff)
                        val wDzAff = applyW (blks, false, dzAff)
                        val aS = coneStepToBoundary (normCones, lam, wInvDsAff)
                        val aZ = coneStepToBoundary (normCones, lam, wDzAff)
                        val aTau = if dtauAff < ~1.0e~20 then Real.min (1.0, (~tau) / dtauAff) else 1.0
                        val aKap = if dkappaAff < ~1.0e~20 then Real.min (1.0, (~kappa) / dkappaAff) else 1.0
                        val aAff = Real.min (Real.min (aS, aZ), Real.min (aTau, aKap))
                        val rhoSigma = 1.0 - aAff
                        val sigma = C.clamp (1.0e~4, 0.99, rhoSigma * rhoSigma * rhoSigma)

                        (* 2. Combined Mehrotra corrector + centering step *)
                        val omSig = 1.0 - sigma
                        val bxCor = RealVector.map (fn v => ~omSig * v) rx
                        val byCor = RealVector.map (fn v => ~omSig * v) ry
                        val bzCor = RealVector.map (fn v => ~omSig * v) rz
                        val btauCor = ~omSig * rtau
                        val lamSq = jordanProd (normCones, lam, lam)
                        val affProd = jordanProd (normCones, wInvDsAff, wDzAff)
                        val dsNum = RealVector.tabulate (m, fn i =>
                          ~(RealVector.sub (lamSq, i)) - RealVector.sub (affProd, i)
                          + sigma * mu * RealVector.sub (eCone, i))
                        val dsCorRhs = jordanInvProd (normCones, lam, dsNum)
                        val dtkCor = ~(tau * kappa) - dtauAff * dkappaAff + sigma * mu
                        val (dx, dy, dz, ds, dtau, dkappa) =
                          solveHsdeDir (fac, blks, dx2, dy2, dz2, safeDenom,
                                        bxCor, byCor, bzCor, btauCor, dsCorRhs, dtkCor)

                        (* Compute unified step length preserving strict cone interior *)
                        val wInvDs = applyW (blks, true, ds)
                        val wDz = applyW (blks, false, dz)
                        val aS2 = coneStepToBoundary (normCones, lam, wInvDs)
                        val aZ2 = coneStepToBoundary (normCones, lam, wDz)
                        val aSraw = coneStepToBoundary (normCones, sV, ds)
                        val aZraw = coneStepToBoundary (normCones, zV, dz)
                        val aTau2 = if dtau < ~1.0e~20 then Real.min (1.0, (~tau) / dtau) else 1.0
                        val aKap2 = if dkappa < ~1.0e~20 then Real.min (1.0, (~kappa) / dkappa) else 1.0
                        val aMax = Real.min (Real.min (Real.min (aS2, aZ2), Real.min (aSraw, aZraw)),
                                             Real.min (aTau2, aKap2))
                        val step = Real.min (1.0, 0.99 * aMax)
                      in
                        if step < 1.0e~12 then
                          let
                            val xS = RealVector.map (fn v => v * invTau) xV
                            val yS = RealVector.map (fn v => v * invTau) yV
                            val sS = RealVector.map (fn v => v * invTau) sV
                            val zS = RealVector.map (fn v => v * invTau) zV
                            val st =
                              if pRes <= 1.0e~5 andalso dRes <= 1.0e~5 andalso relGap <= 1.0e~5 then Suboptimal
                              else Stalled
                          in (st, xS, yS, sS, zS, pRes, dRes, relGap, iter, NONE, NONE) end
                        else
                          let
                            fun upd (arr, d, len) =
                              let fun go i = if i >= len then () else (RealArray.update (arr, i, RealArray.sub (arr, i) + step * RealVector.sub (d, i)); go (i + 1))
                              in go 0 end
                          in
                            upd (xA, dx, n);
                            upd (yA, dy, p);
                            upd (sA, ds, m);
                            upd (zA, dz, m);
                            tauRef := Real.max (1.0e~16, tau + step * dtau);
                            kappaRef := Real.max (1.0e~16, kappa + step * dkappa);
                            ipmLoop (iter + 1, Real.max (1.0e~10, reg * 0.5))
                          end
                      end
                end
            end

          val (st, xS, yEqS, sNormS, zNormS, pRes, dRes, gap, iters, infCertNorm, unbCert) =
            ipmLoop (0, 1.0e~8)
          val (yOrig, sOrig, zOrig) = unmapSolution (yEqS, sNormS, zNormS)
          val pObjMin = C.dot (cMin, xS) + offsetMin
          val dObjMin = ~(C.dot (bVec, yEqS) + C.dot (hVec, zNormS)) + offsetMin
          val infCertOrig = Option.map (fn zN => #3 (unmapSolution (yEqS, sNormS, zN))) infCertNorm
        in
          {status = st,
           objVal = sign * pObjMin,
           dualObjVal = sign * dObjMin,
           x = xS,
           y = yOrig,
           z = zOrig,
           s = sOrig,
           primalRes = pRes,
           dualRes = dRes,
           dualityGap = gap,
           iterations = iters,
           infeasibleCert = infCertOrig,
           unboundedCert = unbCert}
        end
    end

  (* ================================================================
     Convex QCQP -> Exact Rotated-SOCP Lifting
     ================================================================ *)

  (* Factor symmetric PSD matrix P = F^T F via Lapack.eigh, rejecting indefinite P *)
  fun factorPsdMatrix (label : string, n : int, pMat : SparseMat.f64) : (int * RealVector.vector) =
    let
      val (r1, r2) = SparseMat.shape pMat
      val () =
        if r1 <> n orelse r2 <> n then
          E.fail (E.ShapeMismatch, label ^ " must be square [n, n]")
        else C.checkFiniteSparse (label, pMat)
      val pSym = C.symmetrizeTensor (C.matToTensor2 pMat)
      val {values, vectors} = Lapack.eigh {uplo = Lapack.Lower} pSym
      val evals = Tensor.toRealVector values
      val evecs = Tensor.toRealVector vectors
      val minEig = if n = 0 then 0.0 else RealVector.sub (evals, 0)
      val maxEig = if n = 0 then 0.0 else RealVector.sub (evals, n - 1)
      val tolNeg = ~1.0e~7 * Real.max (1.0, Real.abs maxEig)
      val () =
        if minEig < tolNeg then
          E.fail (E.NonConvexProblem, label ^ " is not positive semidefinite (min eig = " ^ Real.toString minEig ^ ")")
        else ()
      val posTol = 1.0e~12 * Real.max (1.0, Real.abs maxEig)
      val kept = ref ([] : (real * int) list)
      val () =
        let
          fun loop k =
            if k >= n then ()
            else
              let val lk = RealVector.sub (evals, k)
              in
                if lk > posTol then kept := (Math.sqrt lk, k) :: !kept else ();
                loop (k + 1)
              end
        in loop 0 end
      val keptVec = Vector.fromList (List.rev (!kept))
      val rank = Vector.length keptVec
      (* F has shape [rank, n] with row r = sqrt(lam_k) * v_k^T *)
      val fFlat = RealVector.tabulate (rank * n, fn idx =>
        let
          val r = idx div n
          val j = idx mod n
          val (sLam, k) = Vector.sub (keptVec, r)
        in sLam * RealVector.sub (evecs, j * n + k) end)
    in
      (rank, fFlat)
    end

  fun solveQcqp (opts : options) (prob : qcqp_problem) : solution =
    let
      val () = validateOptions opts
      val n = RealVector.length (#c prob)
      val () = C.checkFiniteVec ("c", #c prob)
      val () = C.checkFinite ("objOffset", #objOffset prob)
      val () = C.checkBoundVecs ("col", #colLower prob, #colUpper prob, n)
      val isMax = (#sense prob = Maximize)
      val sign = if isMax then ~1.0 else 1.0
      val cMin = if isMax then RealVector.map (fn v => ~v) (#c prob) else #c prob
      val offsetMin = sign * (#objOffset prob)

      (* If p0 is present, introduce epigraph variable t = x[n]:
         min t  s.t.  0.5 x^T P0 x + c^T x <= t  <=>  (t - c^T x, 1, F0 x) in RotatedSoc *)
      val hasQuadObj = isSome (#p0 prob)
      val nLift = if hasQuadObj then n + 1 else n
      val cLift =
        if hasQuadObj then RealVector.tabulate (nLift, fn j => if j = n then 1.0 else 0.0)
        else cMin

      val eqTrips = ref ([] : (int * int * real) list)
      val eqBList = ref ([] : real list)
      val eqCount = ref 0

      val gTrips = ref ([] : (int * int * real) list)
      val hList = ref ([] : real list)
      val gCount = ref 0
      val conesRev = ref ([] : cone list)

      fun addNonNegRow (entries : (int * real) list, rhs : real) : unit =
        let val r = !gCount
        in
          List.app (fn (col, v) => gTrips := (r, col, v) :: !gTrips) entries;
          hList := rhs :: !hList;
          gCount := r + 1
        end

      fun addEqRow (entries : (int * real) list, rhs : real) : unit =
        let val r = !eqCount
        in
          List.app (fn (col, v) => eqTrips := (r, col, v) :: !eqTrips) entries;
          eqBList := rhs :: !eqBList;
          eqCount := r + 1
        end

      (* 1. Linear constraints and variable bounds -> Equalities + NonNeg block *)
      val nonNegStart = !gCount
      val () =
        case (#a prob, #rowLower prob, #rowUpper prob) of
          (NONE, NONE, NONE) => ()
        | (SOME aMat, SOME rL, SOME rU) =>
            let
              val (mLin, nA) = SparseMat.shape aMat
              val () =
                if nA <> n then E.fail (E.ShapeMismatch, "QCQP linear A cols must equal n")
                else (C.checkFiniteSparse ("A", aMat); C.checkBoundVecs ("row", rL, rU, mLin))
              val csr = SparseMat.toCsr aMat
              val rp = SparseMat.rowPtr csr
              val ci = SparseMat.colIdx csr
              val rv = SparseMat.valuesReal csr
              fun rowLoop i =
                if i >= mLin then ()
                else
                  let
                    val s = Vector.sub (rp, i)
                    val e = Vector.sub (rp, i + 1)
                    fun collect (p, acc) =
                      if p >= e then acc else collect (p + 1, (Vector.sub (ci, p), RealVector.sub (rv, p)) :: acc)
                    val ents = collect (s, [])
                    val lo = RealVector.sub (rL, i)
                    val hi = RealVector.sub (rU, i)
                  in
                    if Real.isFinite lo andalso Real.isFinite hi andalso (hi - lo) <= 1.0e~12 then
                      addEqRow (ents, 0.5 * (lo + hi))
                    else
                      (if Real.isFinite hi then addNonNegRow (ents, hi) else ();
                       if Real.isFinite lo then
                         addNonNegRow (List.map (fn (c, v) => (c, ~v)) ents, ~lo)
                       else ());
                    rowLoop (i + 1)
                  end
            in rowLoop 0 end
        | _ => E.fail (E.InvalidModel, "QCQP a, rowLower, and rowUpper must all be SOME or all NONE")

      (* Variable bounds *)
      val () =
        let
          fun colLoop j =
            if j >= n then ()
            else
              let
                val lo = RealVector.sub (#colLower prob, j)
                val hi = RealVector.sub (#colUpper prob, j)
              in
                if Real.isFinite lo andalso Real.isFinite hi andalso (hi - lo) <= 1.0e~12 then
                  addEqRow ([(j, 1.0)], 0.5 * (lo + hi))
                else
                  (if Real.isFinite hi then addNonNegRow ([(j, 1.0)], hi) else ();
                   if Real.isFinite lo then addNonNegRow ([(j, ~1.0)], ~lo) else ());
                colLoop (j + 1)
              end
        in colLoop 0 end

      val nLinNonNeg = !gCount - nonNegStart
      val () = if nLinNonNeg > 0 then conesRev := NonNeg nLinNonNeg :: !conesRev else ()

      (* Helper: add rotated SOC for 0.5 ||F x||^2 + q^T x + r <= uTerm
         u = -q^T x - r + uTerm, v = 1, w = F x
         In G x + s = h (s = h - G x in Q_r):
           s_0 = -r + uTerm - q^T x  => G_0 = q^T - uCoeff, h_0 = -r
           s_1 = 1                   => G_1 = 0,            h_1 = 1
           s_{2..} = F x             => G_{2..} = -F,       h_{2..} = 0 *)
      fun addQuadSoc (rank : int, fFlat : RealVector.vector, qVec : RealVector.vector,
                      rConst : real, epiVarOpt : int option) : unit =
        if rank = 0 then
          (* Pure linear inequality q^T x + r <= t (or 0) *)
          let
            val row0 =
              let
                fun go (j, acc) =
                  if j >= n then acc
                  else
                    let val qj = RealVector.sub (qVec, j)
                    in if Real.abs qj > 0.0 then go (j + 1, (j, qj) :: acc) else go (j + 1, acc) end
                val base = go (0, [])
              in case epiVarOpt of SOME tIdx => (tIdx, ~1.0) :: base | NONE => base end
          in
            addNonNegRow (row0, ~rConst);
            conesRev := NonNeg 1 :: !conesRev
          end
        else
          let
            val r0 = !gCount
            (* Row 0: s_0 = -r + t - q^T x *)
            val () =
              let
                fun go j =
                  if j >= n then ()
                  else
                    (let val qj = RealVector.sub (qVec, j)
                     in if Real.abs qj > 0.0 then gTrips := (r0, j, qj) :: !gTrips else () end;
                     go (j + 1))
              in go 0 end
            val () = case epiVarOpt of SOME tIdx => gTrips := (r0, tIdx, ~1.0) :: !gTrips | NONE => ()
            val () = hList := (~rConst) :: !hList
            (* Row 1: s_1 = 1 *)
            val () = hList := 1.0 :: !hList
            (* Rows 2 .. 2+rank-1: s_{2+k} = (F x)_k => G = -F, h = 0 *)
            val () =
              let
                fun rowK k =
                  if k >= rank then ()
                  else
                    let
                      fun colJ j =
                        if j >= n then ()
                        else
                          (let val v = RealVector.sub (fFlat, k * n + j)
                           in if Real.abs v > 1.0e~15 then gTrips := (r0 + 2 + k, j, ~v) :: !gTrips else () end;
                           colJ (j + 1))
                    in
                      colJ 0;
                      hList := 0.0 :: !hList;
                      rowK (k + 1)
                    end
              in rowK 0 end
          in
            gCount := r0 + 2 + rank;
            conesRev := RotatedSoc (2 + rank) :: !conesRev
          end

      (* 2. Quadratic objective epigraph *)
      val () =
        case #p0 prob of
          NONE => ()
        | SOME p0Raw =>
            let
              val p0Use = if isMax then SparseMat.neg p0Raw else p0Raw
              val (rank0, f0) = factorPsdMatrix ("QCQP objective P0", n, p0Use)
            in
              addQuadSoc (rank0, f0, cMin, 0.0, SOME n)
            end

      (* 3. Quadratic inequality constraints *)
      val () = C.listAppi (fn (idx, {p, q, r}) =>
        let
          val () =
            if RealVector.length q <> n then
              E.fail (E.ShapeMismatch, "quadCon[" ^ Int.toString idx ^ "] q length mismatch")
            else (C.checkFiniteVec ("quadCon q", q); C.checkFinite ("quadCon r", r))
          val (rk, fk) = factorPsdMatrix ("quadCon[" ^ Int.toString idx ^ "] P", n, p)
        in
          addQuadSoc (rk, fk, q, r, NONE)
        end) (#quadCons prob)

      val mSoc = !gCount
      val pEq = !eqCount
      val gSoc = SparseMat.fromTriplets TensorDtype.f64 {rows = mSoc, cols = nLift, entries = !gTrips}
      val hSoc = RealVector.fromList (List.rev (!hList))
      val aSocOpt =
        if pEq = 0 then NONE
        else SOME (SparseMat.fromTriplets TensorDtype.f64 {rows = pEq, cols = nLift, entries = !eqTrips})
      val bSocOpt =
        if pEq = 0 then NONE
        else SOME (RealVector.fromList (List.rev (!eqBList)))

      val socSol = solve opts {
        sense = Minimize,
        c = cLift,
        objOffset = offsetMin,
        a = aSocOpt,
        b = bSocOpt,
        g = gSoc,
        h = hSoc,
        cones = List.rev (!conesRev)
      }
      val xOrig = RealVector.tabulate (n, fn j => RealVector.sub (#x socSol, j))
      val objMin =
        let
          val qTerm =
            case #p0 prob of
              NONE => 0.0
            | SOME p0Raw =>
                let val p0Use = if isMax then SparseMat.neg p0Raw else p0Raw
                in 0.5 * C.dot (xOrig, C.spmvSafe (p0Use, xOrig)) end
        in qTerm + C.dot (cMin, xOrig) + offsetMin end
    in
      {status = #status socSol,
       objVal = sign * objMin,
       dualObjVal = sign * (#dualObjVal socSol),
       x = xOrig,
       y = #y socSol,
       z = #z socSol,
       s = #s socSol,
       primalRes = #primalRes socSol,
       dualRes = #dualRes socSol,
       dualityGap = #dualityGap socSol,
       iterations = #iterations socSol,
       infeasibleCert = #infeasibleCert socSol,
       unboundedCert = Option.map (fn u => RealVector.tabulate (n, fn j => RealVector.sub (u, j))) (#unboundedCert socSol)}
    end
end
