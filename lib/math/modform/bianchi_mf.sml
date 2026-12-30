(* Cremona / Gunnells-Yasaki Bianchi modular forms over imaginary quadratic
   fields via hyperbolic 3-space ideal polyhedral tessellations and M-symbols:
   cusps, relative and cuspidal homology, Euclidean continued-fraction Hecke
   operators T_p, Atkin-Lehner involutions W_p, and newform splitting.

   Implements: BIANCHI_MF *)

structure BianchiMF :> BIANCHI_MF =
struct
  val i0 : IntInf.int = IntInf.fromInt 0
  val i1 : IntInf.int = IntInf.fromInt 1
  val i2 : IntInf.int = IntInf.fromInt 2
  val i3 : IntInf.int = IntInf.fromInt 3
  val r0 = Rational.zero
  val r1 = Rational.one

  (* ---- Exact arithmetic in norm-Euclidean O_K = Z[w], w^2 - t*w + n = 0 ---- *)

  type ok_params = {
    disc : IntInf.int,
    tr : IntInf.int,    (* 0 or 1 *)
    nrm : IntInf.int,   (* 1, 2, or 3 *)
    unitOrder : int     (* 2, 4, or 6 *)
  }

  type ok = IntInf.int * IntInf.int (* a + b*w *)

  type mat2 = {a : ok, b : ok, c : ok, d : ok}

  val okZero : ok = (i0, i0)
  val okOne : ok = (i1, i0)
  val okNegOne : ok = (IntInf.fromInt ~1, i0)
  val okW : ok = (i0, i1)

  fun okParamsForDisc (d : IntInf.int) : ok_params option =
    if d = IntInf.fromInt ~3 then SOME {disc = d, tr = i1, nrm = i1, unitOrder = 6}
    else if d = IntInf.fromInt ~4 then SOME {disc = d, tr = i0, nrm = i1, unitOrder = 4}
    else if d = IntInf.fromInt ~7 then SOME {disc = d, tr = i1, nrm = i2, unitOrder = 2}
    else if d = IntInf.fromInt ~8 then SOME {disc = d, tr = i0, nrm = i2, unitOrder = 2}
    else if d = IntInf.fromInt ~11 then SOME {disc = d, tr = i1, nrm = i3, unitOrder = 2}
    else NONE

  fun okAdd ((a0, a1) : ok, (b0, b1) : ok) : ok = (IntInf.+ (a0, b0), IntInf.+ (a1, b1))
  fun okSub ((a0, a1) : ok, (b0, b1) : ok) : ok = (IntInf.- (a0, b0), IntInf.- (a1, b1))
  fun okNeg ((a0, a1) : ok) : ok = (IntInf.~ a0, IntInf.~ a1)

  fun okMul (p : ok_params) ((a0, a1) : ok, (b0, b1) : ok) : ok =
    let
      val ab1 = IntInf.* (a1, b1)
      val c0 = IntInf.- (IntInf.* (a0, b0), IntInf.* (#nrm p, ab1))
      val c1 = IntInf.+ (IntInf.+ (IntInf.* (a0, b1), IntInf.* (a1, b0)), IntInf.* (#tr p, ab1))
    in
      (c0, c1)
    end

  fun okConj (p : ok_params) ((a0, a1) : ok) : ok =
    (IntInf.+ (a0, IntInf.* (#tr p, a1)), IntInf.~ a1)

  fun okNorm (p : ok_params) ((a0, a1) : ok) : IntInf.int =
    IntInf.+ (IntInf.+ (IntInf.* (a0, a0), IntInf.* (#tr p, IntInf.* (a0, a1))),
              IntInf.* (#nrm p, IntInf.* (a1, a1)))

  fun okUnits (p : ok_params) : ok list =
    case #unitOrder p of
      6 => [(i1, i0), (i0, i1), (IntInf.fromInt ~1, i1),
            (IntInf.fromInt ~1, i0), (i0, IntInf.fromInt ~1), (i1, IntInf.fromInt ~1)]
    | 4 => [(i1, i0), (i0, i1), (IntInf.fromInt ~1, i0), (i0, IntInf.fromInt ~1)]
    | _ => [(i1, i0), (IntInf.fromInt ~1, i0)]

  fun okUnitGen (p : ok_params) : ok =
    case #unitOrder p of
      6 => (i0, i1) (* w, order 6 *)
    | 4 => (i0, i1) (* i, order 4 *)
    | _ => (IntInf.fromInt ~1, i0) (* -1, order 2 *)

  fun okInvUnit (p : ok_params) (u : ok) : ok =
    (* For unit u, N(u) = 1 so u^-1 = conj(u) *)
    okConj p u

  fun floorDiv (a : IntInf.int, b : IntInf.int) : IntInf.int =
    let
      val q = IntInf.quot (a, b)
      val r = IntInf.rem (a, b)
    in
      if r <> i0 andalso (IntInf.< (a, i0) <> IntInf.< (b, i0)) then IntInf.- (q, i1)
      else q
    end

  fun roundDiv (a : IntInf.int, b : IntInf.int) : IntInf.int =
    (* b > 0 *)
    floorDiv (IntInf.+ (IntInf.* (i2, a), b), IntInf.* (i2, b))

  (* Exact nearest-lattice-point Euclidean division in norm-Euclidean O_K *)
  fun okDivRem (p : ok_params) (x : ok, y : ok) : ok * ok =
    let
      val ny = okNorm p y
      val () =
        if ny = i0 then
          MathError.raiseError (MathError.DivByZero, "BianchiMF.okDivRem", "division by zero in O_K")
        else ()
      val (u0, u1) = okMul p (x, okConj p y)
      val q0Base = roundDiv (u0, ny)
      val q1Base = roundDiv (u1, ny)
      fun evalCand (d0, d1) =
        let
          val q = (IntInf.+ (q0Base, IntInf.fromInt d0), IntInf.+ (q1Base, IntInf.fromInt d1))
          val r = okSub (x, okMul p (q, y))
        in
          (q, r, okNorm p r)
        end
      val cands = [
        (0, 0), (1, 0), (~1, 0), (0, 1), (0, ~1),
        (1, 1), (1, ~1), (~1, 1), (~1, ~1)
      ]
      val init = evalCand (0, 0)
      val (bestQ, bestR, _) = List.foldl (fn (d, cur as (_, _, bn)) =>
        let val cand as (_, _, cn) = evalCand d in
          if IntInf.< (cn, bn) then cand else cur
        end) init (tl cands)
    in
      (bestQ, bestR)
    end

  fun okDivExact (p : ok_params) (x : ok, y : ok) : ok option =
    let val (q, r) = okDivRem p (x, y) in
      if r = okZero then SOME q else NONE
    end

  (* Extended Euclidean algorithm in O_K: returns (g, u, v) with u*a + v*b = g *)
  fun okGcdExt (p : ok_params) (a : ok, b : ok) : ok * ok * ok =
    let
      fun loop (r0, r1, s0, s1, t0, t1) =
        if r1 = okZero then (r0, s0, t0)
        else
          let
            val (q, r2) = okDivRem p (r0, r1)
            val s2 = okSub (s0, okMul p (q, s1))
            val t2 = okSub (t0, okMul p (q, t1))
          in
            loop (r1, r2, s1, s2, t1, t2)
          end
    in
      loop (a, b, okOne, okZero, okZero, okOne)
    end

  fun okGcd (p : ok_params) (a : ok, b : ok) : ok = #1 (okGcdExt p (a, b))

  (* 2x2 column HNF of principal ideal (g) in Z-basis (1, w):
     columns are g = (g0, g1) and g*w = (-n*g1, g0 + t*g1).
     Returns (h00, h01, h11) with h00 > 0, h11 > 0, 0 <= h01 < h00, h00 * h11 = N(g). *)
  type ideal_hnf = {h00 : IntInf.int, h01 : IntInf.int, h11 : IntInf.int, norm : IntInf.int}

  fun principalHnf (p : ok_params) (g : ok) : ideal_hnf =
    let
      val (g0, g1) = g
      val (gw0, gw1) = okMul p (g, okW)
      val m = IntMat.fromCols (Vector.fromList [
        Vector.fromList [g0, g1],
        Vector.fromList [gw0, gw1]
      ])
      val h = IntMat.colHnf m
      val h00 = IntMat.sub (h, 0, 0)
      val h01 = IntMat.sub (h, 0, 1)
      val h11 = IntMat.sub (h, 1, 1)
    in
      {h00 = h00, h01 = h01, h11 = h11, norm = IntInf.* (h00, h11)}
    end

  fun modHnf (hnf : ideal_hnf) ((a, b) : ok) : ok =
    let
      val q1 = floorDiv (b, #h11 hnf)
      val b' = IntInf.- (b, IntInf.* (q1, #h11 hnf))
      val a1 = IntInf.- (a, IntInf.* (q1, #h01 hnf))
      val q0 = floorDiv (a1, #h00 hnf)
      val a' = IntInf.- (a1, IntInf.* (q0, #h00 hnf))
    in
      (a', b')
    end

  fun hnfToIdx (hnf : ideal_hnf) (x : ok) : int =
    let val (a', b') = modHnf hnf x in
      IntInf.toInt (IntInf.+ (IntInf.* (b', #h00 hnf), a'))
    end

  fun idxToHnf (hnf : ideal_hnf) (idx : int) : ok =
    let
      val iInf = IntInf.fromInt idx
      val h00 = #h00 hnf
      val b' = IntInf.quot (iInf, h00)
      val a' = IntInf.rem (iInf, h00)
    in
      (a', b')
    end

  fun okCmp ((a0, a1) : ok, (b0, b1) : ok) : order =
    case IntInf.compare (a0, b0) of
      EQUAL => IntInf.compare (a1, b1)
    | ord => ord

  fun okPow (p : ok_params) (x : ok, e : int) : ok =
    if e <= 0 then okOne
    else
      let
        fun go (base, k, acc) =
          if k = 0 then acc
          else
            let val acc' = if k mod 2 = 1 then okMul p (acc, base) else acc
            in go (okMul p (base, base), k div 2, acc') end
      in
        go (x, e, okOne)
      end

  fun okMatMul (p : ok_params) (m1 : mat2, m2 : mat2) : mat2 =
    let
      val mul = okMul p
    in
      {
        a = okAdd (mul (#a m1, #a m2), mul (#b m1, #c m2)),
        b = okAdd (mul (#a m1, #b m2), mul (#b m1, #d m2)),
        c = okAdd (mul (#c m1, #a m2), mul (#d m1, #c m2)),
        d = okAdd (mul (#c m1, #b m2), mul (#d m1, #d m2))
      }
    end

  (* ---- Bridge between Nf.t and canonical O_K = Z[w] ---- *)

  type nf_bridge = {
    fld : Nf.t,
    params : ok_params,
    wInNf : Nf.elt,
    nfToOkMat : RatMat.t (* 2x2: [1, w] coordinates from Nf.toCoords *)
  }

  fun buildNfBridge (k : Nf.t) : nf_bridge =
    let
      val (r1, r2) = Nf.sign k
      val () =
        if r1 <> 0 orelse r2 <> 1 then
          MathError.raiseError (MathError.Domain, "BianchiMF.fromField",
            "base field must be an imaginary quadratic number field")
        else ()
      val d = Nf.fieldDisc k
      val params =
        case okParamsForDisc d of
          SOME p => p
        | NONE =>
            MathError.raiseError (MathError.Unsupported, "BianchiMF.fromField",
              "Bianchi modular symbols currently support Euclidean imaginary quadratic discriminants -3, -4, -7, -8, -11")
      val qPoly = QuadField.poly d
      val fctx = Nf.fieldCtx k
      val polyOverK = PolyCtx.normalize (#ring fctx) (Vector.tabulate (3, fn i =>
        let val c = IntPoly.coeff (qPoly, i) in
          Nf.fromCoords (Vector.fromList [Rational.fromIntInf c, r0])
        end))
      val roots = Nf.rootsPoly (k, polyOverK)
      val wInNf =
        case roots of
          r :: _ => r
        | [] => MathError.raiseError (MathError.Domain, "BianchiMF.fromField",
                  "failed to embed canonical quadratic integer w into field")
      val oneCs = Nf.toCoords (Nf.one k)
      val wCs = Nf.toCoords wInNf
      (* Rows of basisMat are coords of 1 and w in Z_K-basis; its inverse maps Z_K coords -> (1, w) coords *)
      val basisMat = RatMat.fromRows (Vector.fromList [oneCs, wCs])
      val nfToOkMat =
        case RatMat.invOpt basisMat of
          SOME inv => inv
        | NONE => MathError.raiseError (MathError.Singular, "BianchiMF.fromField",
                    "degenerate integral basis mapping")
    in
      {fld = k, params = params, wInNf = wInNf, nfToOkMat = nfToOkMat}
    end

  fun okToNf (br : nf_bridge) ((a, b) : ok) : Nf.elt =
    let
      val k = #fld br
      val aNf = Nf.fromCoords (Vector.fromList [Rational.fromIntInf a, r0])
      val bNf = Nf.fromCoords (Vector.fromList [Rational.fromIntInf b, r0])
    in
      Nf.eltAdd (k, aNf, Nf.eltMul (k, bNf, #wInNf br))
    end

  fun nfToOkRat (br : nf_bridge) (x : Nf.elt) : Rational.t * Rational.t =
    let
      val v = RatMat.fromRows (Vector.fromList [Nf.toCoords x])
      val res = RatMat.mul (v, #nfToOkMat br)
    in
      (RatMat.sub (res, 0, 0), RatMat.sub (res, 0, 1))
    end

  fun nfToOkInt (br : nf_bridge) (x : Nf.elt) : ok =
    let val (c0, c1) = nfToOkRat br x in
      if Rational.den c0 <> i1 orelse Rational.den c1 <> i1 then
        MathError.raiseError (MathError.Domain, "BianchiMF", "element is not in O_K")
      else (Rational.num c0, Rational.num c1)
    end

  (* Extract canonical generator of any integral ideal in Euclidean O_K *)
  fun idealToOkGen (br : nf_bridge) (idl : Ideal.t) : ok =
    let
      val k = #fld br
      val (hM, den) = Ideal.toMatrix idl
      val () =
        if den <> i1 then
          MathError.raiseError (MathError.Domain, "BianchiMF", "ideal must be integral")
        else ()
      val col0 = Nf.fromCoords (Vector.fromList [
        Rational.fromIntInf (IntMat.sub (hM, 0, 0)),
        Rational.fromIntInf (IntMat.sub (hM, 1, 0))
      ])
      val col1 = Nf.fromCoords (Vector.fromList [
        Rational.fromIntInf (IntMat.sub (hM, 0, 1)),
        Rational.fromIntInf (IntMat.sub (hM, 1, 1))
      ])
      val g0 = nfToOkInt br col0
      val g1 = nfToOkInt br col1
    in
      okGcd (#params br) (g0, g1)
    end

  (* ---- P^1(O_K / N) via prime-power CRT indexing ---- *)

  type pp_factor = {
    pr : Nf.prime_ideal,
    pi : ok,
    exp : int,
    piPow : ok,
    hnfPow : ideal_hnf,      (* O_K / pi^e *)
    hnfPrev : ideal_hnf,     (* O_K / pi^(e-1) *)
    normPow : int,
    normPrev : int,
    p1Size : int,            (* normPow + normPrev *)
    crtIdemp : ok            (* = 1 mod pi^e, = 0 mod N / pi^e *)
  }

  type p1_table = {
    params : ok_params,
    nGen : ok,
    nHnf : ideal_hnf,
    factors : pp_factor vector,
    totalSize : int,
    lifts : mat2 vector      (* SL_2(O_K) lift for every P^1 element *)
  }

  (* Deterministic lift of (c, d) with gcd(c, d, nGen) = 1 to M = [a, b; c', d'] in SL_2(O_K) *)
  fun liftToSL2 (p : ok_params, nGen : ok) (c : ok, d : ok) : mat2 =
    let
      val (c', d') =
        if c = okZero then (nGen, d)
        else
          let
            fun stripN cur =
              let val g = okGcd p (cur, nGen) in
                if okNorm p g = i1 then cur
                else
                  case okDivExact p (cur, g) of
                    SOME q => stripN q
                  | NONE => cur
              end
            val c1 = stripN c
          in
            if okNorm p c1 = i1 then (c, d)
            else
              let
                val (g, s, _) = okGcdExt p (nGen, c1)
                val sUnit = okMul p (s, okInvUnit p g)
                val k = okMul p (sUnit, okSub (okOne, d))
                val dNew = okAdd (d, okMul p (k, nGen))
              in
                (c, dNew)
              end
          end
      val (g, u, v) = okGcdExt p (d', c')
      val () =
        if okNorm p g <> i1 then
          MathError.raiseError (MathError.Domain, "BianchiMF.liftToSL2",
            "failed to lift projective pair to SL_2(O_K)")
        else ()
      val gInv = okInvUnit p g
      val a = okMul p (u, gInv)
      val b = okNeg (okMul p (v, gInv))
    in
      {a = a, b = b, c = c', d = d'}
    end

  fun buildP1Table (br : nf_bridge, lev : Ideal.t, budget : MathBudget.t) : p1_table =
    let
      val k = #fld br
      val p = #params br
      val nGen = idealToOkGen br lev
      val nHnf = principalHnf p nGen
      val rawFacs = if lev = Ideal.fromInt (k, i1) then [] else Ideal.factor (k, lev)
      val estPsi = List.foldl (fn ((pr, e), acc) =>
        let
          val q = IntInf.toInt (let fun pw (b, m) = if m <= 0 then i1 else IntInf.* (b, pw (b, m - 1)) in pw (#p pr, #f pr) end)
          val pe = let fun pw (b, m) = if m <= 0 then 1 else b * pw (b, m - 1) in pw (q, e - 1) end
        in
          acc * pe * (q + 1)
        end) 1 rawFacs
      val () =
        if estPsi > #maxMatrixDim budget then
          MathError.raiseError (MathError.Budget, "BianchiMF.bianchiSpace",
            "P^1(O_K / N) size exceeds matrix dimension budget")
        else ()
      val ppList = List.map (fn (pr, e) =>
        let
          val pi = idealToOkGen br (Ideal.fromPrime (k, pr))
          val piPow = okPow p (pi, e)
          val piPrev = okPow p (pi, e - 1)
          val hnfPow = principalHnf p piPow
          val hnfPrev = principalHnf p piPrev
          val cofac =
            case okDivExact p (nGen, piPow) of
              SOME cf => cf
            | NONE => MathError.raiseError (MathError.Domain, "BianchiMF", "prime power does not divide level")
          val (g, _, t) = okGcdExt p (piPow, cofac)
          val crtIdemp = modHnf nHnf (okMul p (okMul p (t, okInvUnit p g), cofac))
          val normPow = IntInf.toInt (#norm hnfPow)
          val normPrev = IntInf.toInt (#norm hnfPrev)
        in
          {
            pr = pr, pi = pi, exp = e, piPow = piPow,
            hnfPow = hnfPow, hnfPrev = hnfPrev,
            normPow = normPow, normPrev = normPrev,
            p1Size = normPow + normPrev,
            crtIdemp = crtIdemp
          }
        end) rawFacs
      val factors = Vector.fromList ppList
      val nFacs = Vector.length factors
      fun decodeIndex (idx : int) : ok * ok =
        if nFacs = 0 then (okZero, okOne)
        else
          let
            fun loop (i, rem, accC, accD) =
              if i >= nFacs then (modHnf nHnf accC, modHnf nHnf accD)
              else
                let
                  val f = Vector.sub (factors, i)
                  val loc = rem mod (#p1Size f)
                  val rem' = rem div (#p1Size f)
                  val (ci, di) =
                    if loc < #normPow f then (idxToHnf (#hnfPow f) loc, okOne)
                    else
                      let val y = idxToHnf (#hnfPrev f) (loc - #normPow f) in
                        (okOne, okMul p (#pi f, y))
                      end
                  val idemp = #crtIdemp f
                in
                  loop (i + 1, rem',
                    okAdd (accC, okMul p (ci, idemp)),
                    okAdd (accD, okMul p (di, idemp)))
                end
          in
            loop (0, idx, okZero, okZero)
          end
      val lifts = Vector.tabulate (estPsi, fn idx =>
        let val (c, d) = decodeIndex idx in
          liftToSL2 (p, nGen) (c, d)
        end)
    in
      {params = p, nGen = nGen, nHnf = nHnf, factors = factors, totalSize = estPsi, lifts = lifts}
    end

  fun p1Index (tbl : p1_table) (c : ok, d : ok) : int =
    let
      val p = #params tbl
      val facs = #factors tbl
      val nFacs = Vector.length facs
      fun loop (i, mult, acc) =
        if i >= nFacs then acc
        else
          let
            val f = Vector.sub (facs, i)
            val piPow = #piPow f
            val (gd, ud, _) = okGcdExt p (d, piPow)
            val loc =
              if okNorm p gd = i1 then
                let
                  val dInv = okMul p (ud, okInvUnit p gd)
                  val x = modHnf (#hnfPow f) (okMul p (c, dInv))
                in
                  hnfToIdx (#hnfPow f) x
                end
              else
                let
                  val (gc, uc, _) = okGcdExt p (c, piPow)
                  val cInv = okMul p (uc, okInvUnit p gc)
                  val yFull = modHnf (#hnfPow f) (okMul p (d, cInv))
                  val yDiv =
                    case okDivExact p (yFull, #pi f) of
                      SOME q => q
                    | NONE => MathError.raiseError (MathError.Domain, "BianchiMF.p1Index",
                                "invalid projective coordinates")
                in
                  #normPow f + hnfToIdx (#hnfPrev f) yDiv
                end
          in
            loop (i + 1, mult * (#p1Size f), acc + loc * mult)
          end
    in
      loop (0, 1, 0)
    end

  fun actP1 (tbl : p1_table, idx : int, m : mat2) : int =
    let
      val p = #params tbl
      val l = Vector.sub (#lifts tbl, idx)
      val c' = okAdd (okMul p (#c l, #a m), okMul p (#d l, #c m))
      val d' = okAdd (okMul p (#c l, #b m), okMul p (#d l, #d m))
    in
      p1Index tbl (c', d')
    end

  (* ---- Cusps of Gamma_0^{GL}(N) \ P^1(K) ---- *)

  type cusp_key = int list * ok

  fun cuspKey (tbl : p1_table) (aIn : ok, cIn : ok) : cusp_key =
    let
      val p = #params tbl
      val g = okGcd p (aIn, cIn)
      val a = valOf (okDivExact p (aIn, g))
      val c = valOf (okDivExact p (cIn, g))
      val facs = #factors tbl
      val nFacs = Vector.length facs
      fun valAtPi (x : ok, pi : ok, cap : int) : int =
        if x = okZero then cap
        else
          let
            fun go (cur, v) =
              if v >= cap then cap
              else
                case okDivExact p (cur, pi) of
                  SOME q => go (q, v + 1)
                | NONE => v
          in
            go (x, 0)
          end
      val vList = List.tabulate (nFacs, fn i =>
        let val f = Vector.sub (facs, i) in valAtPi (c, #pi f, #exp f) end)
      val delta = List.foldl (fn ((i, vi), acc) =>
        okMul p (acc, okPow p (#pi (Vector.sub (facs, i)), vi))) okOne
        (List.tabulate (nFacs, fn i => (i, List.nth (vList, i))))
      val mu = List.foldl (fn ((i, vi), acc) =>
        let val f = Vector.sub (facs, i) in
          okMul p (acc, okPow p (#pi f, Int.min (vi, #exp f - vi)))
        end) okOne (List.tabulate (nFacs, fn i => (i, List.nth (vList, i))))
      val c' = if c = okZero then okOne else valOf (okDivExact p (c, delta))
      val muHnf = principalHnf p mu
      val prod = okMul p (a, c')
      val units = okUnits p
      val cands = List.map (fn u => modHnf muHnf (okMul p (u, prod))) units
      val best = List.foldl (fn (x, b) =>
        case okCmp (x, b) of LESS => x | _ => b) (hd cands) (tl cands)
    in
      (vList, best)
    end

  fun sameCuspKey ((v1, r1) : cusp_key, (v2, r2) : cusp_key) : bool =
    v1 = v2 andalso r1 = r2

  (* ---- Hyperbolic 3-space polyhedral face relations for D in {-3, -4, -7, -8, -11} ---- *)

  fun faceRelations (p : ok_params) : (int * mat2) list list =
    let
      val z = okZero
      val o1 = okOne
      val m1 = okNegOne
      val w = okW
      val mw = okNeg w
      val oneMw = okSub (o1, w)
      val two = (i2, i0)
      val idM : mat2 = {a = o1, b = z, c = z, d = o1}
      (* Standard 3-term triangle {oo, 0, 1}: [M] + [M T] + [M T^2] = 0 *)
      val t1 : mat2 = {a = z, b = m1, c = o1, d = m1}
      val t2 : mat2 = okMatMul p (t1, t1)
      val triRel = [(1, idM), (1, t1), (1, t2)]
    in
      if #disc p = IntInf.fromInt ~3 orelse #disc p = IntInf.fromInt ~4 then
        (* D = -3: regular ideal tetrahedra; D = -4: regular ideal octahedra (all triangular faces) *)
        [triRel]
      else if #disc p = IntInf.fromInt ~8 then
        (* D = -8 (w = sqrt(-2)): 4-term ideal square {oo, 0, w/2, w} via B = [w, 1; 1, 0], B^4 = -I *)
        let
          val b1 : mat2 = {a = w, b = o1, c = o1, d = z}
          val b2 = okMatMul p (b1, b1)
          val b3 = okMatMul p (b2, b1)
        in
          [triRel, [(1, idM), (1, b1), (1, b2), (1, b3)]]
        end
      else if #disc p = IntInf.fromInt ~7 then
        (* D = -7 (w = (1+sqrt(-7))/2): 4-term square {oo, 0, 1/(1-w), w} *)
        let
          val q1 : mat2 = {a = o1, b = z, c = oneMw, d = o1}
          val q2 : mat2 = {a = w, b = o1, c = o1, d = oneMw}
          val q3 : mat2 = {a = o1, b = w, c = z, d = o1}
        in
          [triRel, [(~1, idM), (1, q1), (1, q2), (1, q3)]]
        end
      else
        (* D = -11 (w = (1+sqrt(-11))/2): 6-term ideal hexagon {oo, 0, 1/(1-w), w/2, 2/(1-w), w} *)
        let
          val h1 : mat2 = {a = o1, b = z, c = oneMw, d = o1}
          val h2 : mat2 = {a = w, b = o1, c = two, d = oneMw}
          val h3 : mat2 = {a = two, b = w, c = oneMw, d = two}
          val h4 : mat2 = {a = w, b = two, c = o1, d = oneMw}
          val h5 : mat2 = {a = o1, b = w, c = z, d = o1}
          val _ = mw
        in
          [triRel, [(~1, idM), (1, h1), (1, h2), (1, h3), (1, h4), (1, h5)]]
        end
    end

  (* ---- Bianchi space representation ---- *)

  type newform = {
    dimension : int,
    basis : RatMat.t,
    eigenvalue : Ideal.t -> Rational.t option,
    minPoly : Ideal.t -> RatPoly.t
  }

  type t = {
    bridge : nf_bridge,
    lev : Ideal.t,
    wt : int,
    p1 : p1_table,
    cuspList : Nf.elt option list,
    cuspKeys : cusp_key vector,
    homDim : int,
    cuspDim : int,
    (* projMat : totalSize x homDim maps M-symbol coords (row vector v) -> v * projMat in H_1(rel cusps) *)
    projMat : RatMat.t,
    (* liftMat : homDim x totalSize maps H_1(rel cusps) coords back to canonical M-symbol representative *)
    liftMat : RatMat.t,
    (* cuspBasisInHom : cuspDim x homDim spans ker(boundary) inside H_1(rel cusps) *)
    cuspBasisInHom : RatMat.t,
    (* cuspReps : cuspDim x totalSize gives explicit M-symbol linear combination for each cuspidal basis cycle *)
    cuspReps : RatMat.t,
    budget : MathBudget.t
  }

  fun fromField {field = k, level = lev, weight = wt, budget} : t =
    let
      val () =
        if wt <> 2 then
          MathError.raiseError (MathError.Unsupported, "BianchiMF.fromField",
            "Bianchi modular symbols currently support weight 2")
        else ()
      val (numIdl, denIdl) = Ideal.numDen (k, lev)
      val () =
        if Ideal.norm (k, lev) = r0 orelse Ideal.norm (k, denIdl) <> r1 then
          MathError.raiseError (MathError.Domain, "BianchiMF.fromField",
            "level must be a nonzero integral ideal")
        else ()
      val br = buildNfBridge k
      val p = #params br
      val tbl = buildP1Table (br, numIdl, budget)
      val nSym = #totalSize tbl

      (* Step 1: Quotient by unit-stabilizer J_u: (u*c : d) = (c : d) and S: (c : d) + (d : c) = 0!
         First build quotient directly via exact sparse-to-dense relation matrix over Q.
         Because J_u and S identify symbols directly, we compress symbols into J_u/S orbits first
         so the linear system is 2x-12x smaller! *)
      val uGen = okUnitGen p
      val jMat : mat2 = {a = uGen, b = okZero, c = okZero, d = okOne}
      val sMat : mat2 = {a = okZero, b = okNegOne, c = okOne, d = okZero}

      (* Each symbol i maps to (orbId, sign in {~1, 0, 1}) under <J_u, S> *)
      val symOrb = Array.array (nSym, ~1)
      val symSign = Array.array (nSym, 0)
      fun buildOrbits (i, nextId) =
        if i >= nSym then nextId
        else if Array.sub (symOrb, i) >= 0 then buildOrbits (i + 1, nextId)
        else
          let
            fun bfs ([], members, killed) = (members, killed)
              | bfs ((idx, sgn) :: rest, members, killed) =
                  let
                    val jIdx = actP1 (tbl, idx, jMat)
                    val sIdx = actP1 (tbl, idx, sMat)
                    fun visit (nxt, nsgn, (q, ms, kl)) =
                      case List.find (fn (x, _) => x = nxt) ms of
                        SOME (_, oldS) => (q, ms, kl orelse (oldS <> nsgn))
                      | NONE => (q @ [(nxt, nsgn)], (nxt, nsgn) :: ms, kl)
                    val st1 = visit (jIdx, sgn, (rest, members, killed))
                    val (q2, ms2, kl2) = visit (sIdx, ~sgn, st1)
                  in
                    bfs (q2, ms2, kl2)
                  end
            val (members, killed) = bfs ([(i, 1)], [(i, 1)], false)
          in
            if killed then
              (List.app (fn (idx, _) => (Array.update (symOrb, idx, 0); Array.update (symSign, idx, 0))) members;
               buildOrbits (i + 1, nextId))
            else
              (List.app (fn (idx, sg) => (Array.update (symOrb, idx, nextId); Array.update (symSign, idx, sg))) members;
               buildOrbits (i + 1, nextId + 1))
          end
      val nOrb = buildOrbits (0, 0)

      (* Step 2: Build face-relation matrix on the nOrb surviving generators! *)
      val fRels = faceRelations p
      val relRowsList =
        if nOrb = 0 then []
        else
          let
            fun addFaceRel (terms : (int * mat2) list, symIdx : int, acc) =
              let
                val row = Array.array (nOrb, 0)
                val () = List.app (fn (coef, m) =>
                  let
                    val tgt = actP1 (tbl, symIdx, m)
                    val sg = Array.sub (symSign, tgt)
                  in
                    if sg <> 0 then
                      let val oid = Array.sub (symOrb, tgt) in
                        Array.update (row, oid, Array.sub (row, oid) + coef * sg)
                      end
                    else ()
                  end) terms
                val isZero = Array.all (fn x => x = 0) row
              in
                if isZero then acc
                else Vector.tabulate (nOrb, fn j => Rational.fromInt (Array.sub (row, j))) :: acc
              end
            fun loopF ([], acc) = acc
              | loopF (rel :: rs, acc) =
                  let
                    fun loopS (i, a) =
                      if i >= nSym then a
                      else loopS (i + 1, addFaceRel (rel, i, a))
                  in
                    loopF (rs, loopS (0, acc))
                  end
          in
            loopF (fRels, [])
          end

      (* Compute RREF of face relations -> free pivot-complement coordinates give H_1(rel cusps) *)
      val (homDim, orbToHom, homToOrb) =
        if nOrb = 0 then
          (0, RatMat.fromRows (Vector.fromList []), RatMat.fromRows (Vector.fromList []))
        else if List.null relRowsList then
          (nOrb, RatMat.identity nOrb, RatMat.identity nOrb)
        else
          let
            val relMat = RatMat.fromRows (Vector.fromList relRowsList)
            val {echelon, pivots, rank, ...} = RatMat.echelonForm relMat
            val freeCols =
              let
                val isPiv = Array.array (nOrb, false)
                val () = Vector.app (fn c => Array.update (isPiv, c, true)) pivots
                fun go (c, acc) =
                  if c >= nOrb then Vector.fromList (List.rev acc)
                  else if Array.sub (isPiv, c) then go (c + 1, acc)
                  else go (c + 1, c :: acc)
              in
                go (0, [])
              end
            val hDim = Vector.length freeCols
            (* Pivot row map: pivot col pCol = -sum_{f in freeCols} echelon[r, f] * free_f *)
            val pivRowOf = Array.array (nOrb, ~1)
            val () = Vector.appi (fn (r, c) => Array.update (pivRowOf, c, r)) pivots
            val o2h = RatMat.fromRows (Vector.tabulate (nOrb, fn j =>
              let val pr = Array.sub (pivRowOf, j) in
                if pr >= 0 then
                  Vector.tabulate (hDim, fn k =>
                    Rational.~ (RatMat.sub (echelon, pr, Vector.sub (freeCols, k))))
                else
                  Vector.tabulate (hDim, fn k =>
                    if Vector.sub (freeCols, k) = j then r1 else r0)
              end))
            val h2o = RatMat.fromRows (Vector.tabulate (hDim, fn k =>
              let val fc = Vector.sub (freeCols, k) in
                Vector.tabulate (nOrb, fn j => if j = fc then r1 else r0)
              end))
            val _ = rank
          in
            (hDim, o2h, h2o)
          end

      (* Pick one concrete M-symbol index per surviving orbit (with sign +1) *)
      val orbRepSym = Array.array (nOrb, 0)
      val orbRepSign = Array.array (nOrb, 1)
      val () =
        let
          val seen = Array.array (nOrb, false)
          fun go i =
            if i >= nSym then ()
            else
              let val sg = Array.sub (symSign, i) in
                if sg <> 0 then
                  let val oid = Array.sub (symOrb, i) in
                    if not (Array.sub (seen, oid)) then
                      (Array.update (seen, oid, true);
                       Array.update (orbRepSym, oid, i);
                       Array.update (orbRepSign, oid, sg))
                    else ()
                  end
                else ();
                go (i + 1)
              end
        in
          go 0
        end

      (* Build projMat : nSym x homDim and liftMat : homDim x nSym *)
      val projMat =
        if homDim = 0 then RatMat.fromRows (Vector.tabulate (nSym, fn _ => Vector.fromList []))
        else
          RatMat.fromRows (Vector.tabulate (nSym, fn i =>
            let val sg = Array.sub (symSign, i) in
              if sg = 0 then Vector.tabulate (homDim, fn _ => r0)
              else
                let
                  val oid = Array.sub (symOrb, i)
                  val sRat = Rational.fromInt sg
                in
                  Vector.tabulate (homDim, fn k => Rational.* (sRat, RatMat.sub (orbToHom, oid, k)))
                end
            end))

      val liftMat =
        if homDim = 0 then RatMat.fromRows (Vector.fromList [])
        else
          RatMat.fromRows (Vector.tabulate (homDim, fn hIdx =>
            let
              val row = Array.array (nSym, r0)
              fun addOrb j =
                if j >= nOrb then ()
                else
                  let val c = RatMat.sub (homToOrb, hIdx, j) in
                    if not (Rational.isZero c) then
                      let
                        val sIdx = Array.sub (orbRepSym, j)
                        val sg = Rational.fromInt (Array.sub (orbRepSign, j))
                      in
                        Array.update (row, sIdx, Rational.+ (Array.sub (row, sIdx), Rational.* (c, sg)))
                      end
                    else ();
                    addOrb (j + 1)
                  end
              val () = addOrb 0
            in
              Array.vector row
            end))

      (* Step 3: Enumerate all cusps touched by M-symbols (guaranteed ALL cusps of Gamma_0(N)!)
         and build exact boundary map partial : H_1(rel cusps) -> Q[cusps] *)
      fun collectCusps () : (cusp_key * Nf.elt option) list =
        let
          fun addIfNew (a : ok, c : ok, acc : (cusp_key * Nf.elt option) list) =
            let val ck = cuspKey tbl (a, c) in
              if List.exists (fn (k0, _) => sameCuspKey (k0, ck)) acc then acc
              else
                let
                  val repOpt =
                    if c = okZero then NONE
                    else SOME (Nf.eltDiv (k, okToNf br a, okToNf br c))
                in
                  (ck, repOpt) :: acc
                end
            end
          fun loop (i, acc) =
            if i >= nSym then List.rev acc
            else
              let
                val l = Vector.sub (#lifts tbl, i)
                val acc1 = addIfNew (#a l, #c l, acc)
                val acc2 = addIfNew (#b l, #d l, acc1)
              in
                loop (i + 1, acc2)
              end
        in
          loop (0, addIfNew (okOne, okZero, []))
        end
      val cuspEntries = collectCusps ()
      val cuspKeys = Vector.fromList (List.map #1 cuspEntries)
      val cuspList = List.map #2 cuspEntries
      val nCusps = Vector.length cuspKeys
      fun cuspIdx (a : ok, c : ok) : int =
        let
          val ck = cuspKey tbl (a, c)
          fun go i =
            if i >= nCusps then
              MathError.raiseError (MathError.Domain, "BianchiMF.fromField", "cusp key not found")
            else if sameCuspKey (Vector.sub (cuspKeys, i), ck) then i
            else go (i + 1)
        in
          go 0
        end

      (* Boundary matrix bdMat : homDim x nCusps (row h = partial(liftMat[h])) *)
      val (cuspBasisInHom, cuspReps) =
        if homDim = 0 then
          (RatMat.fromRows (Vector.fromList []), RatMat.fromRows (Vector.fromList []))
        else
          let
            val bdMat = RatMat.fromRows (Vector.tabulate (homDim, fn hIdx =>
              let
                val row = Array.array (nCusps, r0)
                fun loopS i =
                  if i >= nSym then ()
                  else
                    let val coef = RatMat.sub (liftMat, hIdx, i) in
                      if not (Rational.isZero coef) then
                        let
                          val l = Vector.sub (#lifts tbl, i)
                          (* [M] = {M(0), M(oo)} = {b/d, a/c}, boundary = cusp(a/c) - cusp(b/d) *)
                          val cInf = cuspIdx (#a l, #c l)
                          val cZero = cuspIdx (#b l, #d l)
                        in
                          Array.update (row, cInf, Rational.+ (Array.sub (row, cInf), coef));
                          Array.update (row, cZero, Rational.- (Array.sub (row, cZero), coef))
                        end
                      else ();
                      loopS (i + 1)
                    end
                val () = loopS 0
              in
                Array.vector row
              end))
            val cBas = RatMat.ker bdMat (* cuspDim x homDim *)
            val cReps =
              if RatMat.rows cBas = 0 then RatMat.fromRows (Vector.fromList [])
              else RatMat.mul (cBas, liftMat) (* cuspDim x nSym *)
          in
            (cBas, cReps)
          end
    in
      {
        bridge = br,
        lev = numIdl,
        wt = wt,
        p1 = tbl,
        cuspList = cuspList,
        cuspKeys = cuspKeys,
        homDim = homDim,
        cuspDim = RatMat.rows cuspBasisInHom,
        projMat = projMat,
        liftMat = liftMat,
        cuspBasisInHom = cuspBasisInHom,
        cuspReps = cuspReps,
        budget = budget
      }
    end

  fun bianchiSpace {disc, level, weight, budget} : t =
    let
      val () =
        case okParamsForDisc disc of
          SOME _ => ()
        | NONE =>
            MathError.raiseError (MathError.Unsupported, "BianchiMF.bianchiSpace",
              "Bianchi modular symbols currently support Euclidean imaginary quadratic discriminants -3, -4, -7, -8, -11")
      val fld = Nf.init {poly = QuadField.poly disc, prec = 64, partialMaxOrder = false}
    in
      fromField {field = fld, level = level, weight = weight, budget = budget}
    end

  (* ---- Accessors ---- *)

  fun field (sp : t) : Nf.t = #fld (#bridge sp)
  fun discriminant (sp : t) : IntInf.int = #disc (#params (#bridge sp))
  fun level (sp : t) : Ideal.t = #lev sp
  fun weight (sp : t) : int = #wt sp
  fun cusps (sp : t) : Nf.elt option list = #cuspList sp
  fun cuspCount (sp : t) : int = List.length (#cuspList sp)
  fun homologyDim (sp : t) : int = #homDim sp
  fun cuspidalDimension (sp : t) : int = #cuspDim sp

  (* ---- Exact Euclidean continued-fraction path reduction {oo, num/den} -> H_1(rel cusps) ---- *)

  (* Accumulates scale * {oo, num/den} into homAcc (length homDim) *)
  fun addPathFromInf (sp : t, numIn : ok, denIn : ok, scale : Rational.t, homAcc : Rational.t array) : unit =
    if denIn = okZero then ()
    else
      let
        val tbl = #p1 sp
        val p = #params tbl
        val proj = #projMat sp
        val hDim = #homDim sp
        (* Euclidean algorithm on (numIn, denIn) produces convergents p_k / q_k with
           det([p_k, p_{k-1}; q_k, q_{k-1}]) = (-1)^k, and
           {oo, num/den} = sum_{k>=1} [q_k : q_{k-1}] *)
        fun addSymbol (qk : ok, qPrev : ok) =
          let
            val idx = p1Index tbl (qk, qPrev)
            fun loopH h =
              if h >= hDim then ()
              else
                let val v = RatMat.sub (proj, idx, h) in
                  if not (Rational.isZero v) then
                    Array.update (homAcc, h, Rational.+ (Array.sub (homAcc, h), Rational.* (scale, v)))
                  else ();
                  loopH (h + 1)
                end
          in
            loopH 0
          end
        fun cfLoop (rPrev : ok, rCur : ok, qPrev : ok, qCur : ok) =
          let
            val (a, rNext) = okDivRem p (rPrev, rCur)
            val qNext = okAdd (okMul p (a, qCur), qPrev)
            val () = addSymbol (qNext, qCur)
          in
            if rNext = okZero then ()
            else cfLoop (rCur, rNext, qCur, qNext)
          end
        (* Reduce (numIn, denIn) by their gcd first so (qNext, qCur) is always coprime *)
        val g = okGcd p (numIn, denIn)
        val num = valOf (okDivExact p (numIn, g))
        val den = valOf (okDivExact p (denIn, g))
        val (a1, r1) = okDivRem p (num, den)
        (* First step: {oo, a1} = [1 : 0] *)
        val () = addSymbol (okOne, okZero)
        val _ = a1
      in
        if r1 = okZero then ()
        else cfLoop (den, r1, okZero, okOne)
      end

  (* Apply a list of GL_2(O_K) / M_2(O_K) matrices gs to cuspidal homology S_2(Gamma_0(N)) *)
  fun applyMatrixSumToCuspidal (oper : string, sp : t, gs : mat2 list) : RatMat.t =
    let
      val cDim = #cuspDim sp
      val hDim = #homDim sp
      val tbl = #p1 sp
      val p = #params tbl
      val nSym = #totalSize tbl
      val cReps = #cuspReps sp
      val cBas = #cuspBasisInHom sp
    in
      if cDim = 0 then RatMat.identity 0
      else
        let
          fun imgRow (r : int) : Rational.t vector =
            let
              val homAcc = Array.array (hDim, r0)
              fun loopS i =
                if i >= nSym then ()
                else
                  let val coef = RatMat.sub (cReps, r, i) in
                    if not (Rational.isZero coef) then
                      let
                        val m = Vector.sub (#lifts tbl, i)
                        val negCoef = Rational.~ coef
                      in
                        List.app (fn g =>
                          let
                            val gm = okMatMul p (g, m)
                            (* {g(M(0)), g(M(oo))} = {oo, g(M(oo))} - {oo, g(M(0))}
                                                   = {oo, gm.a / gm.c} - {oo, gm.b / gm.d} *)
                          in
                            addPathFromInf (sp, #a gm, #c gm, coef, homAcc);
                            addPathFromInf (sp, #b gm, #d gm, negCoef, homAcc)
                          end) gs
                      end
                    else ();
                    loopS (i + 1)
                  end
              val () = loopS 0
            in
              Array.vector homAcc
            end
          val imgMat = RatMat.fromRows (Vector.tabulate (cDim, imgRow))
          (* Express each image row in the cuspidal basis cBas: X * cBas = imgMat *)
        in
          case RatMat.inverseImage (cBas, imgMat) of
            SOME opRowMat => opRowMat
          | NONE =>
              MathError.raiseError (MathError.Domain, oper,
                "operator image did not preserve cuspidal homology subspace")
        end
    end

  (* ---- Hecke operators T_p and Atkin-Lehner W_p ---- *)

  fun heckeOperator (sp : t, primeIdeal : Ideal.t) : RatMat.t =
    let
      val br = #bridge sp
      val k = #fld br
      val p = #params br
      val pr =
        case Ideal.isMaximal (k, primeIdeal) of
          SOME pr0 => pr0
        | NONE => MathError.raiseError (MathError.NotPrime, "BianchiMF.heckeOperator",
                    "ideal must be a nonzero prime ideal")
      val () =
        if Ideal.valAt (k, #lev sp, pr) > 0 then
          MathError.raiseError (MathError.Domain, "BianchiMF.heckeOperator",
            "prime ideal must not divide level")
        else ()
      val pi = idealToOkGen br primeIdeal
      val piHnf = principalHnf p pi
      val nPi = IntInf.toInt (#norm piHnf)
      val () =
        if nPi > #maxIters (#budget sp) then
          MathError.raiseError (MathError.Budget, "BianchiMF.heckeOperator",
            "prime ideal norm exceeds budget")
        else ()
      val gInf : mat2 = {a = pi, b = okZero, c = okZero, d = okOne}
      val gFin = List.tabulate (nPi, fn idx =>
        {a = okOne, b = idxToHnf piHnf idx, c = okZero, d = pi})
    in
      applyMatrixSumToCuspidal ("BianchiMF.heckeOperator", sp, gInf :: gFin)
    end

  fun atkinLehner (sp : t, primeIdeal : Ideal.t) : RatMat.t =
    let
      val br = #bridge sp
      val k = #fld br
      val p = #params br
      val pr =
        case Ideal.isMaximal (k, primeIdeal) of
          SOME pr0 => pr0
        | NONE => MathError.raiseError (MathError.NotPrime, "BianchiMF.atkinLehner",
                    "ideal must be a nonzero prime ideal")
      val e = Ideal.valAt (k, #lev sp, pr)
      val () =
        if e = 0 then
          MathError.raiseError (MathError.Domain, "BianchiMF.atkinLehner",
            "prime ideal must divide level")
        else ()
      val pi = idealToOkGen br primeIdeal
      val qGen = okPow p (pi, e)
      val nGen = #nGen (#p1 sp)
      val mGen = valOf (okDivExact p (nGen, qGen))
      (* Solve x * qGen - y * mGen = 1 in O_K -> W_q = [qGen*x, y; nGen, qGen] *)
      val (g, u, v) = okGcdExt p (qGen, mGen)
      val gInv = okInvUnit p g
      val x = okMul p (u, gInv)
      val y = okNeg (okMul p (v, gInv))
      val wMat : mat2 = {a = okMul p (qGen, x), b = y, c = nGen, d = qGen}
    in
      applyMatrixSumToCuspidal ("BianchiMF.atkinLehner", sp, [wMat])
    end

  (* ---- Newform decomposition (row-action matrices on S_2(Gamma_0(N))) ---- *)

  fun evalPolyMat (p : RatPoly.t, a : RatMat.t) : RatMat.t =
    let
      val n = RatMat.rows a
      val deg = RatPoly.degree p
    in
      if n = 0 then a
      else if deg < 0 then RatMat.scale (r0, a)
      else
        let
          val idN = RatMat.identity n
          fun loop (k, acc) =
            if k < 0 then acc
            else
              let
                val ck = RatPoly.coeff (p, k)
                val acc' = RatMat.add (RatMat.mul (acc, a), RatMat.scale (ck, idN))
              in
                loop (k - 1, acc')
              end
        in
          loop (deg - 1, RatMat.scale (RatPoly.coeff (p, deg), idN))
        end
    end

  fun powMat (a : RatMat.t, e : int) : RatMat.t =
    if e <= 1 then a
    else
      let
        fun go (base, k, acc) =
          if k = 0 then acc
          else
            let val acc' = if k mod 2 = 1 then RatMat.mul (acc, base) else acc
            in go (RatMat.mul (base, base), k div 2, acc') end
      in
        go (a, e, RatMat.identity (RatMat.rows a))
      end

  fun restrictRowAction (oper : string, u : RatMat.t, opMat : RatMat.t) : RatMat.t =
    if RatMat.rows u = 0 then RatMat.identity 0
    else
      case RatMat.inverseImage (u, RatMat.mul (u, opMat)) of
        SOME res => res
      | NONE =>
          MathError.raiseError (MathError.DimensionMismatch, oper,
            "subspace is not Hecke-invariant")

  fun splitSubspace (u : RatMat.t, opMat : RatMat.t) : RatMat.t list =
    if RatMat.rows u <= 1 then [u]
    else
      let
        val a = restrictRowAction ("BianchiMF.newformDecomposition", u, opMat)
        val cp = RatMat.charPoly a
        val (_, facs) = PolyFactor.factorRatPoly cp
      in
        if List.length facs <= 1 then [u]
        else
          List.mapPartial (fn (f, e) =>
            let
              val fa = powMat (evalPolyMat (f, a), e)
              val kerRows = RatMat.ker fa
            in
              if RatMat.rows kerRows = 0 then NONE
              else SOME (RatMat.mul (kerRows, u))
            end) facs
      end

  fun newformDecomposition (sp : t, primes : Ideal.t list) : newform list =
    let
      val cDim = #cuspDim sp
    in
      if cDim = 0 then []
      else
        let
          val ops = List.map (fn pIdl => heckeOperator (sp, pIdl)) primes
          val subs = List.foldl (fn (opM, curSubs) =>
            List.concat (List.map (fn u => splitSubspace (u, opM)) curSubs)) [RatMat.identity cDim] ops
          fun mkNewform (u : RatMat.t) : newform =
            let
              val dimU = RatMat.rows u
              fun minP (pIdl : Ideal.t) : RatPoly.t =
                let
                  val tp = heckeOperator (sp, pIdl)
                  val a = restrictRowAction ("BianchiMF.newformMinPoly", u, tp)
                in
                  RatPoly.makeMonic (RatMat.minPoly a)
                end
              fun eig (pIdl : Ideal.t) : Rational.t option =
                let val mp = minP pIdl in
                  if RatPoly.degree mp = 1 then
                    SOME (Rational.~ (RatPoly.coeff (mp, 0)))
                  else NONE
                end
            in
              {dimension = dimU, basis = u, eigenvalue = eig, minPoly = minP}
            end
        in
          List.map mkNewform subs
        end
    end
end
