(* p-adic polynomial operations: Newton polygons, Hensel root lifting,
   p-adic root finding, Round-4 / Montes OM-factorization over `Q_p[x]`,
   Teichmuller polynomials, and Pauli-Roblot local field enumeration.

   Implements: PADIC_POLY *)

structure PadicPoly :> PADIC_POLY =
struct
  type local_ext = {
    definingPoly : IntPoly.t,
    ramIndex : int,
    inertiaDeg : int,
    discVal : int,
    numAuto : int
  }

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val twoI : IntInf.int = IntInf.fromInt 2

  (* ---- General integer and IntPoly helpers ---- *)

  fun powInf (b : IntInf.int, e : int) : IntInf.int =
    let
      fun go (base, k, acc) =
        if k <= 0 then acc
        else
          let
            val acc' = if k mod 2 = 1 then IntInf.* (acc, base) else acc
          in
            go (IntInf.* (base, base), k div 2, acc')
          end
    in
      go (b, e, oneI)
    end

  fun gcdInf (a : IntInf.int, b : IntInf.int) : IntInf.int =
    let
      fun go (x, y) = if y = zeroI then x else go (y, IntInf.rem (x, y))
    in
      go (IntInf.abs a, IntInf.abs b)
    end

  fun extGcdInf (a : IntInf.int, b : IntInf.int)
        : {g : IntInf.int, u : IntInf.int, v : IntInf.int} =
    let
      fun go (r0, r1, s0, s1, t0, t1) =
        if r1 = zeroI then {g = r0, u = s0, v = t0}
        else
          let
            val (q, r2) = IntInf.quotRem (r0, r1)
          in
            go (r1, r2, s1, IntInf.- (s0, IntInf.* (q, s1)),
                t1, IntInf.- (t0, IntInf.* (q, t1)))
          end
      val {g, u = u0, v = v0} =
        go (IntInf.abs a, IntInf.abs b, oneI, zeroI, zeroI, oneI)
      val u = if IntInf.< (a, zeroI) then IntInf.~ u0 else u0
      val v = if IntInf.< (b, zeroI) then IntInf.~ v0 else v0
    in
      {g = g, u = u, v = v}
    end

  fun invMod (a : IntInf.int, m : IntInf.int) : IntInf.int =
    let
      val {g, u, ...} = extGcdInf (IntInf.mod (a, m), m)
    in
      if g <> oneI then
        MathError.raiseError (MathError.DivByZero, "PadicPoly.invMod",
          "element not invertible modulo p^k")
      else
        IntInf.mod (u, m)
    end

  fun modPowInf (b : IntInf.int, e : IntInf.int, m : IntInf.int) : IntInf.int =
    let
      fun go (base, exp, acc) =
        if exp <= zeroI then acc
        else
          let
            val acc' =
              if IntInf.andb (exp, oneI) <> zeroI then IntInf.mod (IntInf.* (acc, base), m)
              else acc
            val base' = IntInf.mod (IntInf.* (base, base), m)
          in
            go (base', IntInf.~>> (exp, 0w1), acc')
          end
    in
      if m = oneI then zeroI else go (IntInf.mod (b, m), e, oneI)
    end

  val maxBitBudget : int = 4000000

  fun checkPrecBudget (oper : string, p : IntInf.int, prec : int) : unit =
    let
      val bitsP = Int.max (1, IntInf.log2 p + 1)
    in
      if prec > Int.max (1, maxBitBudget div bitsP) then
        MathError.raiseError (MathError.Precision, oper,
          "requested p-adic precision exceeds bit budget")
      else ()
    end

  fun checkPrime (oper : string, p : IntInf.int) : unit =
    if IntInf.< (p, twoI) orelse not (Prime.isPrime p) then
      MathError.raiseError (MathError.NotPrime, oper, "modulus must be prime")
    else ()

  fun vpInt (n : IntInf.int, p : IntInf.int) : int option =
    case MathBits.valuation (n, p) of
      NONE => NONE
    | SOME (v, _) => SOME v

  fun vpSmall (n : int, p : IntInf.int) : int =
    case MathBits.valuation (IntInf.fromInt n, p) of
      NONE => 0
    | SOME (v, _) => v

  fun ceilDiv (a : int, b : int) : int =
    if a >= 0 then (a + b - 1) div b else a div b

  (* Shift polynomial: g(x + a) *)
  fun shiftPoly (g : IntPoly.t, a : IntInf.int) : IntPoly.t =
    if a = zeroI orelse IntPoly.degree g <= 0 then g
    else
      let
        val d = IntPoly.degree g
        val xa = IntPoly.fromCoeffs (Vector.fromList [a, oneI])
        fun horner (k, acc) =
          if k < 0 then acc
          else
            let
              val ck = IntPoly.coeff (g, k)
              val prod = IntPoly.mul (acc, xa)
              val acc' = if ck = zeroI then prod else IntPoly.add (prod, IntPoly.const ck)
            in
              horner (k - 1, acc')
            end
      in
        horner (d - 1, IntPoly.const (IntPoly.coeff (g, d)))
      end

  (* Scale variable: g(p^s * y) *)
  fun scalePowP (g : IntPoly.t, p : IntInf.int, s : int) : IntPoly.t =
    if s = 0 orelse IntPoly.isZero g then g
    else
      let
        val ps = powInf (p, s)
        val cs = IntPoly.toCoeffs g
        val n = Vector.length cs
        val arr = Array.array (n, zeroI)
        fun fill (i, pPow) =
          if i >= n then ()
          else
            (Array.update (arr, i, IntInf.* (Vector.sub (cs, i), pPow));
             fill (i + 1, IntInf.* (pPow, ps)))
        val () = fill (0, oneI)
      in
        IntPoly.fromCoeffs (Array.vector arr)
      end

  (* Strip maximal power of p dividing all coefficients of g *)
  fun stripPContent (g : IntPoly.t, p : IntInf.int) : IntPoly.t * int =
    if IntPoly.isZero g then (g, 0)
    else
      let
        val cs = IntPoly.toCoeffs g
        val minV =
          Vector.foldl (fn (c, best) =>
            case vpInt (c, p) of
              NONE => best
            | SOME v =>
                case best of
                  NONE => SOME v
                | SOME b => SOME (Int.min (v, b))) NONE cs
      in
        case minV of
          NONE => (g, 0)
        | SOME 0 => (g, 0)
        | SOME m =>
            let
              val pm = powInf (p, m)
            in
              (IntPoly.fromCoeffs (Vector.map (fn c => IntInf.quot (c, pm)) cs), m)
            end
      end

  (* Exact division of IntPoly by monic IntPoly *)
  fun divRemMonicZ (f : IntPoly.t, m : IntPoly.t) : IntPoly.t * IntPoly.t =
    let
      val df = IntPoly.degree f
      val dm = IntPoly.degree m
    in
      if df < dm then (IntPoly.zero, f)
      else
        let
          val rem = Array.tabulate (df + 1, fn i => IntPoly.coeff (f, i))
          val qArr = Array.array (df - dm + 1, zeroI)
          fun step k =
            if k < dm then ()
            else
              let
                val ck = Array.sub (rem, k)
              in
                if ck = zeroI then step (k - 1)
                else
                  let
                    val shift = k - dm
                    val () = Array.update (qArr, shift, ck)
                    fun subLoop j =
                      if j > dm then ()
                      else
                        let
                          val idx = shift + j
                        in
                          Array.update (rem, idx,
                            IntInf.- (Array.sub (rem, idx),
                                      IntInf.* (ck, IntPoly.coeff (m, j))));
                          subLoop (j + 1)
                        end
                  in
                    subLoop 0;
                    step (k - 1)
                  end
              end
          val () = step df
          val rVec = Vector.tabulate (dm, fn i => Array.sub (rem, i))
        in
          (IntPoly.fromCoeffs (Array.vector qArr), IntPoly.fromCoeffs rVec)
        end
    end

  fun modPolyCoeffs (f : IntPoly.t, m : IntInf.int) : IntPoly.t =
    IntPoly.fromCoeffs (Vector.map (fn c => IntInf.mod (c, m)) (IntPoly.toCoeffs f))

  (* ---- Newton polygon ---- *)

  fun newtonPoly (poly : IntPoly.t, p : IntInf.int) : Rational.t list =
    let
      val () = checkPrime ("PadicPoly.newtonPoly", p)
      val d = IntPoly.degree poly
    in
      if d <= 0 then []
      else
        let
          val cs = IntPoly.toCoeffs poly
          fun collectPts (i, acc) =
            if i > d then List.rev acc
            else
              case vpInt (Vector.sub (cs, i), p) of
                NONE => collectPts (i + 1, acc)
              | SOME v => collectPts (i + 1, (i, v) :: acc)
          val pts = collectPts (0, [])

          (* Lower convex hull: keep only vertices where slope strictly increases *)
          fun cross ((x1, y1), (x2, y2), (x3, y3)) : IntInf.int =
            IntInf.- (
              IntInf.* (IntInf.fromInt (x2 - x1), IntInf.fromInt (y3 - y1)),
              IntInf.* (IntInf.fromInt (y2 - y1), IntInf.fromInt (x3 - x1)))

          fun addPt (pt, hull) =
            case hull of
              b :: a :: rest =>
                if IntInf.<= (cross (a, b, pt), zeroI) then addPt (pt, a :: rest)
                else pt :: hull
            | _ => pt :: hull

          val hullRev = List.foldl addPt [] pts
          val hull = List.rev hullRev

          fun buildSlopes ([], acc) = List.rev acc
            | buildSlopes ([_], acc) = List.rev acc
            | buildSlopes ((x1, y1) :: (p2 as (x2, y2)) :: rest, acc) =
                let
                  val dx = x2 - x1
                  val slope = Rational.make (IntInf.fromInt (y1 - y2), IntInf.fromInt dx)
                  fun rep (0, a) = a
                    | rep (k, a) = rep (k - 1, slope :: a)
                in
                  buildSlopes (p2 :: rest, rep (dx, acc))
                end
        in
          buildSlopes (hull, [])
        end
    end

  (* ---- Root finding and Hensel lifting (rootsPadic, padicAppr) ---- *)

  fun squareFreeParts (poly : IntPoly.t) : (IntPoly.t * int) list =
    if IntPoly.degree poly <= 0 then []
    else
      let
        (* Yun's squarefree factorization over Q[x] via RatPoly *)
        val pQ = RatPoly.makeMonic (RatPoly.fromIntPoly poly)
        val dpQ = RatPoly.deriv pQ
        val g = RatPoly.gcd (pQ, dpQ)
        fun toPrimInt (r : RatPoly.t) : IntPoly.t =
          IntPoly.primitivePart (#1 (RatPoly.clearDenom r))
      in
        if RatPoly.degree g = 0 then [(IntPoly.primitivePart poly, 1)]
        else
          let
            val w0 = #1 (RatPoly.divRem (pQ, g))
            val y0 = #1 (RatPoly.divRem (dpQ, g))
            val z0 = RatPoly.sub (y0, RatPoly.deriv w0)
            fun loop (w, z, i, acc) =
              if RatPoly.isZero z then
                if RatPoly.degree w >= 1 then List.rev ((toPrimInt w, i) :: acc)
                else List.rev acc
              else
                let
                  val a = RatPoly.gcd (w, z)
                  val w' = #1 (RatPoly.divRem (w, a))
                  val y' = #1 (RatPoly.divRem (z, a))
                  val z' = RatPoly.sub (y', RatPoly.deriv w')
                  val acc' = if RatPoly.degree a >= 1 then (toPrimInt a, i) :: acc else acc
                in
                  loop (w', z', i + 1, acc')
                end
          in
            loop (w0, z0, 1, [])
          end
      end

  fun stripXFactor (g : IntPoly.t) : int * IntPoly.t =
    let
      val cs = IntPoly.toCoeffs g
      val n = Vector.length cs
      fun firstNonZero i =
        if i >= n then n
        else if Vector.sub (cs, i) <> zeroI then i
        else firstNonZero (i + 1)
      val m = firstNonZero 0
    in
      if m = 0 then (0, g)
      else (m, IntPoly.fromCoeffs (Vector.tabulate (n - m, fn i => Vector.sub (cs, i + m))))
    end

  (* Hensel-lifts simple root c mod p of h(y) = 0 (where h'(c) != 0 mod p) to precision targetYPrec *)
  fun henselLiftSimpleY (p : IntInf.int, h : IntPoly.t, c : IntInf.int, targetYPrec : int) : IntInf.int =
    if targetYPrec <= 1 then IntInf.mod (c, p)
    else
      let
        val hp = IntPoly.deriv h
        fun step (y, k) =
          if k >= targetYPrec then y
          else
            let
              val kNext = Int.min (targetYPrec, 2 * k)
              val m = powInf (p, kNext)
              val hMod = modPolyCoeffs (h, m)
              val hpMod = modPolyCoeffs (hp, m)
              fun evalMod (poly, v) =
                let
                  val d = IntPoly.degree poly
                  fun go (i, acc) =
                    if i < 0 then acc
                    else go (i - 1, IntInf.mod (IntInf.+ (IntInf.* (acc, v), IntPoly.coeff (poly, i)), m))
                in
                  if d < 0 then zeroI else go (d, zeroI)
                end
              val fv = evalMod (hMod, y)
              val fpv = evalMod (hpMod, y)
              val corr = IntInf.mod (IntInf.* (fv, invMod (fpv, m)), m)
              val yNext = IntInf.mod (IntInf.- (y, corr), m)
            in
              step (yNext, kNext)
            end
      in
        step (IntInf.mod (c, p), 1)
      end

  (* Finds all roots in Z_p of squarefree g (with g(0) <> 0) matching x = a + p^k * y,
     returned as Padic.t values with relative precision relPrec. *)
  fun rootsTreeZp (f : Padic.field, gOrig : IntPoly.t, aInit : IntInf.int, kInit : int,
                   hInitOpt : IntPoly.t option, relPrec : int) : Padic.t list =
    let
      val p = Padic.prime f

      fun solve (gCur : IntPoly.t, a : IntInf.int, k : int, hOpt : IntPoly.t option,
                 requireUnit : bool) : Padic.t list =
        let
          val (hRaw, _) =
            case hOpt of
              SOME hh => stripPContent (hh, p)
            | NONE => stripPContent (scalePowP (shiftPoly (gCur, a), p, k), p)
          val (xMult, h) = stripXFactor hRaw
          val exactRoots =
            if xMult > 0 andalso not requireUnit then [Padic.fromInt (f, a, relPrec)]
            else []
        in
          if IntPoly.degree h <= 0 then exactRoots
          else
            let
              val hDeriv = IntPoly.deriv h
              val csAll = PolyCtx.rootsModPrime (p, h)
              val cs =
                if requireUnit then List.filter (fn c => c <> zeroI) csAll
                else csAll
              fun handleResidue (c : IntInf.int) : Padic.t list =
                let
                  val derC = IntInf.mod (IntPoly.eval (hDeriv, c), p)
                  val pk = powInf (p, k)
                  val aNext = IntInf.+ (a, IntInf.* (pk, c))
                in
                  if derC <> zeroI then
                    (* Simple root: Hensel applies directly *)
                    if aNext <> zeroI then
                      let
                        val va = Option.valOf (vpInt (aNext, p))
                        val targetAbs = va + relPrec
                        val yNeed = targetAbs - k
                      in
                        if yNeed <= 0 then
                          [Padic.fromInt (f, aNext, relPrec)]
                        else
                          let
                            val yLifted = henselLiftSimpleY (p, h, c, yNeed)
                            val xFull = IntInf.+ (a, IntInf.* (pk, yLifted))
                          in
                            [Padic.fromInt (f, xFull, relPrec)]
                          end
                      end
                    else
                      (* a = 0 and c = 0: simple root with v_p(y) = v_p(h(0)) *)
                      let
                        val h0 = IntPoly.coeff (h, 0)
                      in
                        case vpInt (h0, p) of
                          NONE => [Padic.fromInt (f, zeroI, relPrec)]
                        | SOME v0 =>
                            let
                              val yLifted = henselLiftSimpleY (p, h, zeroI, v0 + relPrec)
                              val xFull = IntInf.* (pk, yLifted)
                            in
                              [Padic.fromInt (f, xFull, relPrec)]
                            end
                      end
                  else
                    (* Multiple root mod p: use Newton polygon of h(c + z) to jump *)
                    let
                      val hz = shiftPoly (h, c)
                      val (xm, hzRem) = stripXFactor hz
                      val exactHere =
                        if xm > 0 then [Padic.fromInt (f, aNext, relPrec)]
                        else []
                    in
                      if IntPoly.degree hzRem <= 0 then exactHere
                      else
                        let
                          val slopes = newtonPoly (hzRem, p)
                          fun collectIntSlopes ([], acc) = List.rev acc
                            | collectIntSlopes (s :: ss, acc) =
                                if Rational.isInt s andalso Rational.sign s > 0 then
                                  let
                                    val si = IntInf.toInt (Rational.num s)
                                  in
                                    if List.exists (fn x => x = si) acc then collectIntSlopes (ss, acc)
                                    else collectIntSlopes (ss, si :: acc)
                                  end
                                else
                                  collectIntSlopes (ss, acc)
                          val intSlopes = collectIntSlopes (slopes, [])
                          fun branchSlope s =
                            let
                              val (hScaled, _) = stripPContent (scalePowP (hzRem, p, s), p)
                            in
                              solve (hzRem, aNext, k + s, SOME hScaled, true)
                            end
                        in
                          exactHere @ List.concat (List.map branchSlope intSlopes)
                        end
                    end
                end
            in
              exactRoots @ List.concat (List.map handleResidue cs)
            end
        end
    in
      solve (gOrig, aInit, kInit, hInitOpt, false)
    end

  fun rootsPadic (f : Padic.field, poly : IntPoly.t, relPrec : int) : Padic.t list =
    if relPrec < 1 then
      MathError.raiseError (MathError.Precision, "PadicPoly.rootsPadic",
        "relPrec must be >= 1")
    else if IntPoly.isZero poly then
      MathError.raiseError (MathError.Domain, "PadicPoly.rootsPadic",
        "cannot find roots of zero polynomial")
    else
      let
        val p = Padic.prime f
        val () = checkPrecBudget ("PadicPoly.rootsPadic", p, relPrec)
      in
        if IntPoly.degree poly <= 0 then
          []
        else
          let
            val sfParts = squareFreeParts poly
            fun rootsOfSqf (sf : IntPoly.t) : Padic.t list =
              let
                val (xm, g) = stripXFactor sf
                val zeroRoot = if xm > 0 then [Padic.zero (f, relPrec)] else []
              in
                if IntPoly.degree g <= 0 then zeroRoot
                else
                  let
                    val zpRoots = rootsTreeZp (f, g, zeroI, 0, NONE, relPrec)
                    val negValRoots =
                      if IntInf.rem (IntPoly.lead g, p) <> zeroI then []
                      else
                        let
                          val gRec = IntPoly.primitivePart (IntPoly.recip g)
                          val invRoots = rootsTreeZp (f, gRec, zeroI, 1, NONE, relPrec)
                        in
                          List.map (fn u => Padic.inv (f, u)) invRoots
                        end
                  in
                    zeroRoot @ zpRoots @ negValRoots
                  end
              end
          in
            List.concat (List.map (fn (g, _) => rootsOfSqf g) sfParts)
          end
      end

  fun padicAppr (f : Padic.field, poly : IntPoly.t, approxRoot : Padic.t, relPrec : int)
        : Padic.t list =
    if relPrec < 1 then
      MathError.raiseError (MathError.Precision, "PadicPoly.padicAppr",
        "relPrec must be >= 1")
    else if IntPoly.isZero poly then
      MathError.raiseError (MathError.Domain, "PadicPoly.padicAppr",
        "cannot refine roots of zero polynomial")
    else
      let
        val p = Padic.prime f
        val () = checkPrecBudget ("PadicPoly.padicAppr", p, relPrec)
      in
        if IntPoly.degree poly <= 0 then
          []
        else
          let
            val sfParts = squareFreeParts poly
            val v = Padic.valuation approxRoot
            val rp = Padic.relPrec approxRoot
            val absP = v + rp

            fun apprOfSqf (sf : IntPoly.t) : Padic.t list =
              let
                val (xm, g) = stripXFactor sf
              in
                if Padic.isZero approxRoot then
                  let
                    val zRoot = if xm > 0 then [Padic.zero (f, relPrec)] else []
                  in
                    if IntPoly.degree g <= 0 then zRoot
                    else if v >= 0 then
                      zRoot @ rootsTreeZp (f, g, zeroI, v, NONE, relPrec)
                    else
                      let
                        val zpRoots = rootsTreeZp (f, g, zeroI, 0, NONE, relPrec)
                        val gRec = IntPoly.primitivePart (IntPoly.recip g)
                        val invRoots = rootsTreeZp (f, gRec, zeroI, 1, NONE, relPrec)
                        val negRoots =
                          List.mapPartial (fn u =>
                            let
                              val r = Padic.inv (f, u)
                            in
                              if Padic.valuation r >= v then SOME r else NONE
                            end) invRoots
                      in
                        zRoot @ zpRoots @ negRoots
                      end
                  end
                else if IntPoly.degree g <= 0 then
                  []
                else if v >= 0 then
                  let
                    val aInt = Rational.num (Padic.lift (f, approxRoot))
                  in
                    rootsTreeZp (f, g, aInt, absP, NONE, relPrec)
                  end
                else
                  (* v < 0: solve for 1/x near 1/approxRoot in p Z_p *)
                  let
                    val gRec = IntPoly.primitivePart (IntPoly.recip g)
                    val invApprox = Padic.inv (f, approxRoot)
                    val invInt = Rational.num (Padic.lift (f, invApprox))
                    val invAbs = Padic.valuation invApprox + Padic.relPrec invApprox
                    val invRoots = rootsTreeZp (f, gRec, invInt, invAbs, NONE, relPrec)
                  in
                    List.map (fn u => Padic.inv (f, u)) invRoots
                  end
              end
          in
            List.concat (List.map (fn (g, _) => apprOfSqf g) sfParts)
          end
      end

  (* ---- Montes OM-factorization + Single-Factor Lifting (factorPadic) ---- *)

  (* Finite field tower level for Montes residual polynomials *)
  datatype ff_tower =
      FFBase of {
        ff : FiniteField.field,
        ctx : FiniteField.elt RingCtx.finite_field_ctx
      }
    | FFStep of {
        parent : ff_tower,
        ff : FiniteField.field,
        ctx : FiniteField.elt RingCtx.finite_field_ctx,
        degRel : int,         (* f_r *)
        yGen : FiniteField.elt,
        emb : FiniteField.morphism option,  (* NONE when degRel = 1 *)
        invMat : IntInf.int vector vector   (* D_{r+1} x D_{r+1} inverse basis matrix over F_p *)
      }

  fun towerField (FFBase {ff, ...}) = ff
    | towerField (FFStep {ff, ...}) = ff

  fun towerCtx (FFBase {ctx, ...}) = ctx
    | towerCtx (FFStep {ctx, ...}) = ctx

  fun invertMatFp (p : IntInf.int, n : int, cols : IntInf.int vector vector) : IntInf.int vector vector =
    let
      val mat = Array.tabulate (n, fn i =>
        Array.tabulate (2 * n, fn j =>
          if j < n then
            let val c = Vector.sub (cols, j)
            in if i < Vector.length c then IntInf.mod (Vector.sub (c, i), p) else zeroI end
          else if j - n = i then oneI
          else zeroI))

      fun swapRows (r1, r2) =
        if r1 = r2 then ()
        else
          let val tmp = Array.sub (mat, r1)
          in Array.update (mat, r1, Array.sub (mat, r2)); Array.update (mat, r2, tmp) end

      fun elim col =
        if col >= n then ()
        else
          let
            fun findPiv r =
              if r >= n then ~1
              else if Array.sub (Array.sub (mat, r), col) <> zeroI then r
              else findPiv (r + 1)
            val piv = findPiv col
          in
            if piv < 0 then
              MathError.raiseError (MathError.Singular, "PadicPoly.invertMatFp",
                "singular finite-field basis matrix")
            else
              let
                val () = swapRows (col, piv)
                val rp = Array.sub (mat, col)
                val invP = invMod (Array.sub (rp, col), p)
                fun scale j =
                  if j >= 2 * n then ()
                  else (Array.update (rp, j, IntInf.mod (IntInf.* (Array.sub (rp, j), invP), p));
                        scale (j + 1))
                val () = scale col
                fun elimOther r =
                  if r >= n then ()
                  else
                    let
                      val rr = Array.sub (mat, r)
                      val f = Array.sub (rr, col)
                      fun subJ j =
                        if j >= 2 * n then ()
                        else
                          (Array.update (rr, j,
                             IntInf.mod (IntInf.- (Array.sub (rr, j), IntInf.* (f, Array.sub (rp, j))), p));
                           subJ (j + 1))
                    in
                      if r <> col andalso f <> zeroI then subJ col else ();
                      elimOther (r + 1)
                    end
              in
                elimOther 0;
                elim (col + 1)
              end
          end
      val () = elim 0
    in
      Vector.tabulate (n, fn i =>
        Vector.tabulate (n, fn j => Array.sub (Array.sub (mat, i), n + j)))
    end

  fun extendTower (parent : ff_tower, psi : FiniteField.elt vector) : ff_tower =
    let
      val fParent = towerField parent
      val p = FiniteField.prime fParent
      val degRel = Vector.length psi - 1
    in
      if degRel = 1 then
        let
          val yGen = FiniteField.neg (fParent, Vector.sub (psi, 0))
        in
          FFStep {
            parent = parent,
            ff = fParent,
            ctx = towerCtx parent,
            degRel = 1,
            yGen = yGen,
            emb = NONE,
            invMat = Vector.fromList []
          }
        end
      else
        let
          val (fExt, emb) = FiniteField.extend (fParent, psi)
          val extCtx = FiniteField.finiteFieldCtx fExt
          val psiExt = Vector.map (fn c => FiniteField.applyMap (emb, c)) psi
          val roots = PolyCtx.rootsFiniteField extCtx psiExt
          val yGen = #1 (List.hd roots)
          val dParent = FiniteField.degree fParent
          val dExt = FiniteField.degree fExt
          val genParent = FiniteField.gen fParent
          val cols = Array.array (dExt, Vector.fromList [])
          fun fillK (k, yPow) =
            if k >= degRel then ()
            else
              let
                fun fillJ (j, gPow) =
                  if j >= dParent then ()
                  else
                    let
                      val basisElt = FiniteField.mul (fExt, FiniteField.applyMap (emb, gPow), yPow)
                      val vec = FiniteField.toCoeffs (fExt, basisElt)
                    in
                      Array.update (cols, k * dParent + j, vec);
                      fillJ (j + 1, FiniteField.mul (fParent, gPow, genParent))
                    end
              in
                fillJ (0, FiniteField.one fParent);
                fillK (k + 1, FiniteField.mul (fExt, yPow, yGen))
              end
          val () = fillK (0, FiniteField.one fExt)
          val invM = invertMatFp (p, dExt, Array.vector cols)
        in
          FFStep {
            parent = parent,
            ff = fExt,
            ctx = extCtx,
            degRel = degRel,
            yGen = yGen,
            emb = SOME emb,
            invMat = invM
          }
        end
    end

  fun embedParent (step : ff_tower, x : FiniteField.elt) : FiniteField.elt =
    case step of
      FFBase _ => x
    | FFStep {emb = NONE, ...} => x
    | FFStep {emb = SOME m, ...} => FiniteField.applyMap (m, x)

  fun decomposeTower (step : ff_tower, z : FiniteField.elt) : FiniteField.elt vector =
    case step of
      FFBase _ => Vector.fromList [z]
    | FFStep {degRel = 1, ...} => Vector.fromList [z]
    | FFStep {parent, ff, degRel, invMat, ...} =>
        let
          val fParent = towerField parent
          val p = FiniteField.prime ff
          val dParent = FiniteField.degree fParent
          val dExt = FiniteField.degree ff
          val zVec = FiniteField.toCoeffs (ff, z)
          fun coeffAt row =
            let
              val r = Vector.sub (invMat, row)
              fun dot (c, acc) =
                if c >= Vector.length zVec then IntInf.mod (acc, p)
                else dot (c + 1, IntInf.+ (acc, IntInf.* (Vector.sub (r, c), Vector.sub (zVec, c))))
            in
              dot (0, zeroI)
            end
          val coords = Vector.tabulate (dExt, coeffAt)
        in
          Vector.tabulate (degRel, fn k =>
            FiniteField.fromCoeffs (fParent,
              Vector.tabulate (dParent, fn j => Vector.sub (coords, k * dParent + j))))
        end

  (* Montes OM-type node *)
  datatype om_type =
      OMLevel1 of {
        p : IntInf.int,
        phi : IntPoly.t,
        tower : ff_tower
      }
    | OMStep of {
        parent : om_type,
        p : IntInf.int,
        phi : IntPoly.t,       (* phi_{r+1} *)
        phiPrev : IntPoly.t,   (* phi_r *)
        e : int,               (* e_r *)
        h : int,               (* h_r *)
        vPhiPrev : int,        (* V_r = e_r * w_r + h_r *)
        lInv : int,            (* l_r in [0, e_r) with l_r * V_r = 1 mod e_r *)
        wCur : int,            (* w_{r+1} = v_r(phi_{r+1}) = f_r * e_r * V_r *)
        fRel : int,            (* f_r *)
        tower : ff_tower       (* F_{r+1} *)
      }

  fun omPrime (OMLevel1 {p, ...}) = p
    | omPrime (OMStep {p, ...}) = p

  fun omPhi (OMLevel1 {phi, ...}) = phi
    | omPhi (OMStep {phi, ...}) = phi

  fun omTower (OMLevel1 {tower, ...}) = tower
    | omTower (OMStep {tower, ...}) = tower

  fun omW (OMLevel1 _) = 0
    | omW (OMStep {wCur, ...}) = wCur

  (* Expand g in base phi: g = sum a_j * phi^j with deg(a_j) < deg(phi) *)
  fun expandBasePhi (g : IntPoly.t, phi : IntPoly.t) : IntPoly.t vector =
    if IntPoly.isZero g then Vector.fromList []
    else
      let
        fun go (cur, acc) =
          if IntPoly.isZero cur then Vector.fromList (List.rev acc)
          else
            let
              val (q, r) = divRemMonicZ (cur, phi)
            in
              go (q, r :: acc)
            end
      in
        go (g, [])
      end

  (* Valuation v_{r-1}(a) for an om_type at level r *)
  fun omValPrev (om : om_type, a : IntPoly.t) : int option =
    if IntPoly.isZero a then NONE
    else
      case om of
        OMLevel1 {p, ...} =>
          Vector.foldl (fn (c, best) =>
            case vpInt (c, p) of
              NONE => best
            | SOME v =>
                case best of
                  NONE => SOME v
                | SOME b => SOME (Int.min (v, b))) NONE (IntPoly.toCoeffs a)
      | OMStep {parent, phiPrev, e, vPhiPrev, ...} =>
          let
            val coeffs = expandBasePhi (a, phiPrev)
            val n = Vector.length coeffs
            fun scan (j, best) =
              if j >= n then best
              else
                case omValPrev (parent, Vector.sub (coeffs, j)) of
                  NONE => scan (j + 1, best)
                | SOME vp =>
                    let
                      val total = e * vp + j * vPhiPrev
                      val best' =
                        case best of
                          NONE => SOME total
                        | SOME b => SOME (Int.min (total, b))
                    in
                      scan (j + 1, best')
                    end
          in
            scan (0, NONE)
          end

  (* Residual map res(r, a, targetV) -> element in F_r *)
  fun omRes (om : om_type, a : IntPoly.t, targetV : int) : FiniteField.elt =
    case om of
      OMLevel1 {p, tower, ...} =>
        let
          val ff = towerField tower
        in
          case omValPrev (om, a) of
            NONE => FiniteField.zero ff
          | SOME v =>
              if v > targetV then FiniteField.zero ff
              else
                let
                  val pt = powInf (p, targetV)
                  val cs = Vector.map (fn c => IntInf.mod (IntInf.quot (c, pt), p)) (IntPoly.toCoeffs a)
                in
                  FiniteField.fromCoeffs (ff, cs)
                end
        end
    | OMStep {parent, phiPrev, e, vPhiPrev, lInv, fRel, tower, ...} =>
        let
          val ff = towerField tower
        in
          case omValPrev (om, a) of
            NONE => FiniteField.zero ff
          | SOME v =>
              if v > targetV then FiniteField.zero ff
              else
                let
                  val prod = targetV * lInv
                  val q = prod div e
                  val j0 = prod mod e
                  val bjVec = expandBasePhi (a, phiPrev)
                  val nb = Vector.length bjVec

                  val yGen =
                    case tower of
                      FFStep {yGen, ...} => yGen
                    | FFBase _ => FiniteField.zero ff

                  fun buildPoly (k, yPow, acc) =
                    if k >= fRel then acc
                    else
                      let
                        val j = j0 + k * e
                        val acc' =
                          if j >= nb then acc
                          else
                            let
                              val bj = Vector.sub (bjVec, j)
                              val uj = (targetV - j * vPhiPrev) div e
                              val ck = omRes (parent, bj, uj)
                            in
                              if FiniteField.isZero ck then acc
                              else FiniteField.add (ff, acc,
                                     FiniteField.mul (ff, embedParent (tower, ck), yPow))
                            end
                      in
                        buildPoly (k + 1, FiniteField.mul (ff, yPow, yGen), acc')
                      end
                  val raw = buildPoly (0, FiniteField.one ff, FiniteField.zero ff)
                in
                  if FiniteField.isZero raw orelse q = 0 then raw
                  else FiniteField.mul (ff, raw, FiniteField.pow (ff, yGen, IntInf.fromInt (~q)))
                end
        end

  (* Lift c in F_r back to IntPoly.t of deg < deg(phi_r) with v_{r-1} >= targetV *)
  fun omLift (om : om_type, c : FiniteField.elt, targetV : int) : IntPoly.t =
    if FiniteField.isZero c then IntPoly.zero
    else
      case om of
        OMLevel1 {p, tower, ...} =>
          let
            val ff = towerField tower
            val cs = FiniteField.toCoeffs (ff, c)
            val pt = powInf (p, targetV)
          in
            IntPoly.fromCoeffs (Vector.map (fn ci => IntInf.* (ci, pt)) cs)
          end
      | OMStep {parent, phiPrev, e, vPhiPrev, lInv, fRel, tower, ...} =>
          let
            val ff = towerField tower
            val prod = targetV * lInv
            val q = prod div e
            val j0 = prod mod e
            val yGen =
              case tower of
                FFStep {yGen, ...} => yGen
              | FFBase _ => FiniteField.zero ff
            val shifted =
              if q = 0 then c
              else FiniteField.mul (ff, c, FiniteField.pow (ff, yGen, IntInf.fromInt q))
            val coords = decomposeTower (tower, shifted)

            fun build (k, phiPow, acc) =
              if k >= fRel then acc
              else
                let
                  val dk = Vector.sub (coords, k)
                  val j = j0 + k * e
                  val acc' =
                    if FiniteField.isZero dk then acc
                    else
                      let
                        val uj = (targetV - j * vPhiPrev) div e
                        val bPoly = omLift (parent, dk, uj)
                      in
                        IntPoly.add (acc, IntPoly.mul (bPoly, phiPow))
                      end
                in
                  build (k + 1, IntPoly.mul (phiPow, IntPoly.pow (phiPrev, e)), acc')
                end
          in
            build (0, IntPoly.pow (phiPrev, j0), IntPoly.zero)
          end

  (* Computes strictly-negative-slope sides of N_r(f) (up to j <= maxJ) *)
  fun omNegativeSides (om : om_type, f : IntPoly.t, maxJOpt : int option)
        : IntPoly.t option * (int * int * int * int * int * int) list * IntPoly.t vector =
    let
      val phi = omPhi om
      val wCur = omW om
      val coeffs = expandBasePhi (f, phi)
      val maxJ =
        case maxJOpt of
          SOME m => Int.min (m, Vector.length coeffs - 1)
        | NONE => Vector.length coeffs - 1

      (* Collect (j, v_{r-1}(a_j) + j * wCur) for j = 0..maxJ *)
      fun collect (j, acc) =
        if j > maxJ then List.rev acc
        else
          case omValPrev (om, Vector.sub (coeffs, j)) of
            NONE => collect (j + 1, acc)
          | SOME vp => collect (j + 1, (j, vp + j * wCur) :: acc)
      val pts = collect (0, [])

      val exactFactor =
        case pts of
          (j0, _) :: _ => if j0 > 0 then SOME phi else NONE
        | [] => NONE

      fun cross ((x1, y1), (x2, y2), (x3, y3)) : IntInf.int =
        IntInf.- (
          IntInf.* (IntInf.fromInt (x2 - x1), IntInf.fromInt (y3 - y1)),
          IntInf.* (IntInf.fromInt (y2 - y1), IntInf.fromInt (x3 - x1)))

      fun addPt (pt, hull) =
        case hull of
          b :: a :: rest =>
            if IntInf.<= (cross (a, b, pt), zeroI) then addPt (pt, a :: rest)
            else pt :: hull
        | _ => pt :: hull

      val hull = List.rev (List.foldl addPt [] pts)

      fun extractNegSides ([], acc) = List.rev acc
        | extractNegSides ([_], acc) = List.rev acc
        | extractNegSides ((x1, y1) :: (p2 as (x2, y2)) :: rest, acc) =
            if y2 < y1 then
              let
                val dx = x2 - x1
                val dy = y1 - y2
                val g = IntInf.toInt (gcdInf (IntInf.fromInt dx, IntInf.fromInt dy))
                val e = dx div g
                val h = dy div g
                (* Side tuple: (j0, y0, j1, d = g, e, h) *)
              in
                extractNegSides (p2 :: rest, (x1, y1, x2, g, e, h) :: acc)
              end
            else
              List.rev acc
    in
      (exactFactor, extractNegSides (hull, []), coeffs)
    end

  (* Collects leaf approximations (exactFactors, approxFactors) from Montes tree *)
  fun montesLeaves (p : IntInf.int, f : IntPoly.t) : IntPoly.t list * IntPoly.t list =
    let
      val (_, fpFacs) = PolyCtx.factorModPrime (p, f)

      fun exploreNode (om : om_type, maxJOpt : int option) : IntPoly.t list * IntPoly.t list =
        let
          val (exactOpt, negSides, coeffs) = omNegativeSides (om, f, maxJOpt)
          val exactList = case exactOpt of SOME ep => [ep] | NONE => []
          val wCur = omW om
          val phi = omPhi om
          val tower = omTower om
          val ffCtx = towerCtx tower

          fun handleSide (j0, y0, _, d, e, h) : IntPoly.t list * IntPoly.t list =
            let
              val vPhi = e * wCur + h
              val cTotal = e * y0 + j0 * h
              val resCoeffs = Vector.tabulate (d + 1, fn k =>
                let
                  val j = j0 + k * e
                  val targetV = (cTotal - j * vPhi) div e
                in
                  omRes (om, Vector.sub (coeffs, j), targetV)
                end)
              val (_, psiFacs) = PolyCtx.factorFiniteField ffCtx resCoeffs

              fun handlePsi (psi : FiniteField.elt vector, mult : int) =
                let
                  val fRel = Vector.length psi - 1
                  val (_, lInv0, _) =
                    let val r = extGcdInf (IntInf.fromInt vPhi, IntInf.fromInt e)
                    in (#g r, #u r, #v r) end
                  val lInv = IntInf.toInt (IntInf.mod (lInv0, IntInf.fromInt e))
                  val phiBase = IntPoly.pow (phi, fRel * e)
                  fun buildPhi (k, phiPow, acc) =
                    if k >= fRel then acc
                    else
                      let
                        val ck = Vector.sub (psi, k)
                        val acc' =
                          if FiniteField.isZero ck then acc
                          else
                            let
                              val term = omLift (om, ck, (fRel - k) * vPhi)
                            in
                              IntPoly.add (acc, IntPoly.mul (term, phiPow))
                            end
                      in
                        buildPhi (k + 1, IntPoly.mul (phiPow, IntPoly.pow (phi, e)), acc')
                      end
                  val phiNext = buildPhi (0, IntPoly.one, phiBase)
                in
                  if mult = 1 then ([], [phiNext])
                  else
                    let
                      val nextTower = extendTower (tower, psi)
                      val nextOm = OMStep {
                        parent = om,
                        p = p,
                        phi = phiNext,
                        phiPrev = phi,
                        e = e,
                        h = h,
                        vPhiPrev = vPhi,
                        lInv = lInv,
                        wCur = fRel * e * vPhi,
                        fRel = fRel,
                        tower = nextTower
                      }
                    in
                      exploreNode (nextOm, SOME mult)
                    end
                end

              val subResults = List.map handlePsi psiFacs
            in
              (List.concat (List.map #1 subResults),
               List.concat (List.map #2 subResults))
            end

          val sideResults = List.map handleSide negSides
        in
          (exactList @ List.concat (List.map #1 sideResults),
           List.concat (List.map #2 sideResults))
        end

      val allResults =
        List.map (fn (phi1, e1) =>
          let
            val ff1 = FiniteField.fromPoly (p, IntPoly.toCoeffs phi1)
            val ctx1 = FiniteField.finiteFieldCtx ff1
            val om1 = OMLevel1 {
              p = p,
              phi = phi1,
              tower = FFBase {ff = ff1, ctx = ctx1}
            }
          in
            if e1 = 1 then ([], [phi1])
            else exploreNode (om1, SOME e1)
          end) fpFacs
    in
      (List.concat (List.map #1 allResults),
       List.concat (List.map #2 allResults))
    end

  (* Single-factor quadratic Newton lifting in Z_p[x] *)
  fun liftMonicFactor (p : IntInf.int, f : IntPoly.t, phiInit : IntPoly.t, targetPrec : int)
        : IntPoly.t =
    let
      val dPhi = IntPoly.degree phiInit
      fun liftLoop (phi : IntPoly.t, iter : int) : IntPoly.t =
        if iter > targetPrec + 64 then
          MathError.raiseError (MathError.Budget, "PadicPoly.factorPadic",
            "Hensel factor lifting exceeded iteration budget")
        else
          let
            val (q, r) = divRemMonicZ (f, phi)
          in
            if IntPoly.isZero r then modPolyCoeffs (phi, powInf (p, targetPrec))
            else
              let
                val {res, u, ...} = IntPoly.resultantExt (q, phi)
              in
                case MathBits.valuation (res, p) of
                  NONE =>
                    let
                      val bump = IntPoly.const (powInf (p, targetPrec + iter + 1))
                    in
                      liftLoop (IntPoly.add (phi, bump), iter + 1)
                    end
                | SOME (w, uRes) =>
                    let
                      val keepPrec = targetPrec + w + 4
                      val mKeep = powInf (p, keepPrec)
                      val mMod = powInf (p, keepPrec + w + 2)
                      val uResInv = invMod (uRes, mMod)
                      val (_, ru) = divRemMonicZ (IntPoly.mul (r, u), phi)
                      val pw = powInf (p, w)
                      val corr = IntPoly.fromCoeffs (Vector.map (fn c =>
                        let
                          val cMod = IntInf.mod (c, mMod)
                          val scaled = IntInf.mod (IntInf.* (cMod, uResInv), mMod)
                          val qDiv = IntInf.quot (scaled, pw)
                          val half = IntInf.quot (mKeep, twoI)
                          val rKeep = IntInf.mod (qDiv, mKeep)
                        in
                          if IntInf.> (rKeep, half) then IntInf.- (rKeep, mKeep) else rKeep
                        end) (IntPoly.toCoeffs ru))
                      val vc =
                        if IntPoly.isZero corr then targetPrec + 1
                        else
                          let
                            val minV =
                              Vector.foldl (fn (c, best) =>
                                case vpInt (c, p) of
                                  NONE => best
                                | SOME v =>
                                    case best of
                                      NONE => SOME v
                                    | SOME b => SOME (Int.min (v, b))) NONE (IntPoly.toCoeffs corr)
                          in
                            case minV of NONE => targetPrec + 1 | SOME v => v
                          end
                    in
                      if vc >= targetPrec then
                        modPolyCoeffs (IntPoly.add (phi, corr), powInf (p, targetPrec))
                      else
                        let
                          val phiNext = IntPoly.add (phi, corr)
                          val fixedCoeffs = Vector.tabulate (dPhi + 1, fn i =>
                            if i = dPhi then oneI
                            else
                              let
                                val ci = IntInf.mod (IntPoly.coeff (phiNext, i), mKeep)
                                val half = IntInf.quot (mKeep, twoI)
                              in
                                if IntInf.> (ci, half) then IntInf.- (ci, mKeep) else ci
                              end)
                        in
                          liftLoop (IntPoly.fromCoeffs fixedCoeffs, iter + 1)
                        end
                    end
              end
          end
    in
      liftLoop (phiInit, 0)
    end

  fun factorPadic (f : Padic.field, poly : IntPoly.t, relPrec : int)
        : (Padic.t PolyCtx.poly * int) list =
    if relPrec < 1 then
      MathError.raiseError (MathError.Precision, "PadicPoly.factorPadic",
        "relPrec must be >= 1")
    else if IntPoly.isZero poly then
      MathError.raiseError (MathError.Domain, "PadicPoly.factorPadic",
        "cannot factor zero polynomial")
    else
      let
        val p = Padic.prime f
        val () = checkPrecBudget ("PadicPoly.factorPadic", p, relPrec)
      in
        if IntPoly.degree poly <= 0 then
          []
        else
          let
            val sfParts = squareFreeParts poly

            fun factorSqf (sf : IntPoly.t) : Padic.t PolyCtx.poly list =
              let
                val (xm, g0) = stripXFactor sf
                val xFac =
                  if xm > 0 then [Vector.fromList [Padic.zero (f, relPrec), Padic.fromInt (f, oneI, relPrec)]]
                  else []
              in
                if IntPoly.degree g0 <= 0 then xFac
                else
                  let
                    val lc = IntPoly.lead g0
                    val kLead = Option.getOpt (vpInt (lc, p), 0)
                    val gMonic = if lc = oneI then g0 else IntPoly.toMonic g0
                    val vConst = Int.min (Option.getOpt (vpInt (IntPoly.coeff (gMonic, 0), p), 0), 256)
                    val workPrec = relPrec + kLead * IntPoly.degree g0 + vConst + 2
                    val () = checkPrecBudget ("PadicPoly.factorPadic", p, workPrec)
                    val mWork = powInf (p, workPrec)
                    val (exactMonic, approxMonic) = montesLeaves (p, gMonic)
                    val totalCount = List.length exactMonic + List.length approxMonic
                    val taggedMonic : (bool * IntPoly.t) list =
                      if totalCount <= 1 then
                        [(true, gMonic)]
                      else
                        List.map (fn h => (true, h)) exactMonic @
                        List.map (fn phi => (false, liftMonicFactor (p, gMonic, phi, workPrec))) approxMonic

                    (* Un-substitute y = lc * x and make monic in Q_p[x] without fabricating precision *)
                    fun unsubFactor (isExact : bool, h : IntPoly.t) : Padic.t PolyCtx.poly =
                      let
                        val d = IntPoly.degree h
                        val lcPadic = Padic.fromInt (f, lc, workPrec)
                        val ctx = Padic.valuedFieldCtx (f, relPrec)
                        fun coeffAt i =
                          if i = d then Padic.fromInt (f, oneI, relPrec)
                          else
                            let
                              val hRaw = IntPoly.coeff (h, i)
                              val ci =
                                if isExact then
                                  Padic.fromInt (f, hRaw, workPrec)
                                else
                                  let
                                    val cMod = IntInf.mod (hRaw, mWork)
                                  in
                                    case vpInt (cMod, p) of
                                      NONE => Padic.zero (f, workPrec)
                                    | SOME vc =>
                                        if vc >= workPrec then Padic.zero (f, workPrec)
                                        else Padic.fromInt (f, cMod, workPrec - vc)
                                  end
                              val scale = Padic.pow (f, lcPadic, IntInf.fromInt (i - d))
                              val prod = Padic.mul (f, ci, scale)
                            in
                              if Padic.isZero prod then
                                if isExact then Padic.zero (f, relPrec) else prod
                              else
                                Padic.changePrec (f, prod, Int.min (Padic.relPrec prod, relPrec))
                            end
                      in
                        PolyCtx.normalize (#ring (#field ctx)) (Vector.tabulate (d + 1, coeffAt))
                      end
                  in
                    xFac @ List.map unsubFactor taggedMonic
                  end
              end
          in
            List.concat (List.map (fn (g, mult) =>
              List.map (fn fac => (fac, mult)) (factorSqf g)) sfParts)
          end
      end

  (* ---- Berkowitz division-free charpoly over Z/M Z and over Z ---- *)

  fun berkowitzCharPolyMod (m : IntInf.int, mat : IntInf.int vector vector) : IntInf.int vector =
    let
      val n = Vector.length mat
      fun addM (a, b) = IntInf.mod (IntInf.+ (a, b), m)
      fun subM (a, b) = IntInf.mod (IntInf.- (a, b), m)
      fun negM a = IntInf.mod (IntInf.~ a, m)
      fun mulM (a, b) = IntInf.mod (IntInf.* (a, b), m)

      fun recChar (off : int) : IntInf.int vector =
        let
          val sz = n - off
        in
          if sz = 0 then Vector.fromList [oneI]
          else if sz = 1 then
            Vector.fromList [oneI, negM (Vector.sub (Vector.sub (mat, off), off))]
          else
            let
              val pSub = recChar (off + 1)
              val a11 = Vector.sub (Vector.sub (mat, off), off)
              val subSz = sz - 1
              val cVec = Vector.tabulate (subSz, fn i => Vector.sub (Vector.sub (mat, off + 1 + i), off))
              val rVec = Vector.tabulate (subSz, fn j => Vector.sub (Vector.sub (mat, off), off + 1 + j))

              fun mulSub v =
                Vector.tabulate (subSz, fn i =>
                  let
                    val row = Vector.sub (mat, off + 1 + i)
                    fun sum (j, acc) =
                      if j >= subSz then acc
                      else sum (j + 1, addM (acc, mulM (Vector.sub (row, off + 1 + j), Vector.sub (v, j))))
                  in
                    sum (0, zeroI)
                  end)

              fun dotR v =
                let
                  fun sum (j, acc) =
                    if j >= subSz then acc
                    else sum (j + 1, addM (acc, mulM (Vector.sub (rVec, j), Vector.sub (v, j))))
                in
                  sum (0, zeroI)
                end

              val tArr = Array.array (sz + 1, zeroI)
              val () = Array.update (tArr, 0, oneI)
              val () = Array.update (tArr, 1, negM a11)
              fun fillT (k, vCur) =
                if k > sz then ()
                else
                  let
                    val () = Array.update (tArr, k, negM (dotR vCur))
                  in
                    if k < sz then fillT (k + 1, mulSub vCur) else ()
                  end
              val () = fillT (2, cVec)

              (* Multiply T-vector by pSub (descending coeffs) *)
              val out = Array.array (sz + 1, zeroI)
              fun conv i =
                if i > sz then ()
                else
                  let
                    fun sumJ (j, acc) =
                      if j > i orelse j >= Vector.length pSub then acc
                      else sumJ (j + 1, addM (acc, mulM (Array.sub (tArr, i - j), Vector.sub (pSub, j))))
                  in
                    Array.update (out, i, sumJ (0, zeroI));
                    conv (i + 1)
                  end
              val () = conv 0
            in
              Array.vector out
            end
        end

      val desc = recChar 0
    in
      Vector.tabulate (n + 1, fn i => Vector.sub (desc, n - i))
    end

  fun berkowitzCharPolyZ (mat : IntInf.int vector vector) : IntPoly.t =
    let
      val n = Vector.length mat
      fun recChar (off : int) : IntInf.int vector =
        let
          val sz = n - off
        in
          if sz = 0 then Vector.fromList [oneI]
          else if sz = 1 then
            Vector.fromList [oneI, IntInf.~ (Vector.sub (Vector.sub (mat, off), off))]
          else
            let
              val pSub = recChar (off + 1)
              val a11 = Vector.sub (Vector.sub (mat, off), off)
              val subSz = sz - 1
              val cVec = Vector.tabulate (subSz, fn i => Vector.sub (Vector.sub (mat, off + 1 + i), off))
              val rVec = Vector.tabulate (subSz, fn j => Vector.sub (Vector.sub (mat, off), off + 1 + j))

              fun mulSub v =
                Vector.tabulate (subSz, fn i =>
                  let
                    val row = Vector.sub (mat, off + 1 + i)
                    fun sum (j, acc) =
                      if j >= subSz then acc
                      else sum (j + 1, IntInf.+ (acc, IntInf.* (Vector.sub (row, off + 1 + j), Vector.sub (v, j))))
                  in
                    sum (0, zeroI)
                  end)

              fun dotR v =
                let
                  fun sum (j, acc) =
                    if j >= subSz then acc
                    else sum (j + 1, IntInf.+ (acc, IntInf.* (Vector.sub (rVec, j), Vector.sub (v, j))))
                in
                  sum (0, zeroI)
                end

              val tArr = Array.array (sz + 1, zeroI)
              val () = Array.update (tArr, 0, oneI)
              val () = Array.update (tArr, 1, IntInf.~ a11)
              fun fillT (k, vCur) =
                if k > sz then ()
                else
                  let
                    val () = Array.update (tArr, k, IntInf.~ (dotR vCur))
                  in
                    if k < sz then fillT (k + 1, mulSub vCur) else ()
                  end
              val () = fillT (2, cVec)

              val out = Array.array (sz + 1, zeroI)
              fun conv i =
                if i > sz then ()
                else
                  let
                    fun sumJ (j, acc) =
                      if j > i orelse j >= Vector.length pSub then acc
                      else sumJ (j + 1, IntInf.+ (acc, IntInf.* (Array.sub (tArr, i - j), Vector.sub (pSub, j))))
                  in
                    Array.update (out, i, sumJ (0, zeroI));
                    conv (i + 1)
                  end
              val () = conv 0
            in
              Array.vector out
            end
        end
      val desc = recChar 0
    in
      IntPoly.fromCoeffs (Vector.tabulate (n + 1, fn i => Vector.sub (desc, n - i)))
    end

  (* ---- Polynomial ring arithmetic in (Z/M Z)[t] / (T(t)) ---- *)

  fun modRingPolyMul (m : IntInf.int, tMod : IntInf.int vector,
                      a : IntInf.int vector, b : IntInf.int vector) : IntInf.int vector =
    let
      val deg = Vector.length tMod - 1
      val prod = Array.array (2 * deg, zeroI)
      fun outer i =
        if i >= deg then ()
        else
          let
            val ai = Vector.sub (a, i)
            fun inner j =
              if j >= deg then ()
              else
                let
                  val idx = i + j
                  val v = IntInf.mod (IntInf.+ (Array.sub (prod, idx), IntInf.* (ai, Vector.sub (b, j))), m)
                in
                  Array.update (prod, idx, v);
                  inner (j + 1)
                end
          in
            if ai <> zeroI then inner 0 else ();
            outer (i + 1)
          end
      val () = outer 0
      fun reduce k =
        if k < deg then ()
        else
          let
            val ck = Array.sub (prod, k)
          in
            if ck = zeroI then reduce (k - 1)
            else
              let
                val shift = k - deg
                fun subLoop j =
                  if j >= deg then ()
                  else
                    let
                      val idx = shift + j
                      val v = IntInf.mod (IntInf.- (Array.sub (prod, idx), IntInf.* (ck, Vector.sub (tMod, j))), m)
                    in
                      Array.update (prod, idx, v);
                      subLoop (j + 1)
                    end
              in
                subLoop 0;
                Array.update (prod, k, zeroI);
                reduce (k - 1)
              end
          end
      val () = reduce (2 * deg - 1)
    in
      Vector.tabulate (deg, fn i => Array.sub (prod, i))
    end

  fun modRingPolyAdd (m : IntInf.int, a : IntInf.int vector, b : IntInf.int vector) : IntInf.int vector =
    Vector.tabulate (Vector.length a, fn i => IntInf.mod (IntInf.+ (Vector.sub (a, i), Vector.sub (b, i)), m))

  fun modRingPolySub (m : IntInf.int, a : IntInf.int vector, b : IntInf.int vector) : IntInf.int vector =
    Vector.tabulate (Vector.length a, fn i => IntInf.mod (IntInf.- (Vector.sub (a, i), Vector.sub (b, i)), m))

  fun modRingPolyScale (m : IntInf.int, s : IntInf.int, a : IntInf.int vector) : IntInf.int vector =
    Vector.map (fn c => IntInf.mod (IntInf.* (s, c), m)) a

  fun modRingPolyPow (m : IntInf.int, tMod : IntInf.int vector,
                      base : IntInf.int vector, exp : IntInf.int) : IntInf.int vector =
    let
      val deg = Vector.length tMod - 1
      val oneV = Vector.tabulate (deg, fn i => if i = 0 then oneI else zeroI)
      fun go (b, e, acc) =
        if e <= zeroI then acc
        else
          let
            val acc' =
              if IntInf.andb (e, oneI) <> zeroI then modRingPolyMul (m, tMod, acc, b)
              else acc
            val b' = modRingPolyMul (m, tMod, b, b)
          in
            go (b', IntInf.~>> (e, 0w1), acc')
          end
    in
      go (base, exp, oneV)
    end

  (* Newton-lifts w in (Z/p^r Z)[t]/(tMod(t)) satisfying w^q = w (mod p^r) from w0 mod p *)
  fun liftTeichmullerInQuot (p : IntInf.int, relPrec : int, tMod : IntInf.int vector,
                             w0 : IntInf.int vector) : IntInf.int vector =
    let
      val deg = Vector.length tMod - 1
      val q = powInf (p, deg)
      val qMinus1 = IntInf.- (q, oneI)
      val oneV = Vector.tabulate (deg, fn i => if i = 0 then oneI else zeroI)
      val twoV = Vector.tabulate (deg, fn i => if i = 0 then twoI else zeroI)
      val negOneV = Vector.tabulate (deg, fn i => if i = 0 then IntInf.~ oneI else zeroI)

      (* Invert a in (Z/m Z)[t]/(tMod) when a == -1 (mod p) via Hensel z <- z*(2 - a*z) *)
      fun invNearNegOne (m : IntInf.int, targetK : int, a : IntInf.int vector) : IntInf.int vector =
        let
          fun loop (z, curK) =
            if curK >= targetK then z
            else
              let
                val az = modRingPolyMul (m, tMod, a, z)
                val diff = modRingPolySub (m, twoV, az)
                val zNext = modRingPolyMul (m, tMod, z, diff)
              in
                loop (zNext, 2 * curK)
              end
        in
          loop (Vector.map (fn c => IntInf.mod (c, m)) negOneV, 1)
        end

      fun liftLoop (w : IntInf.int vector, curK : int) : IntInf.int vector =
        if curK >= relPrec then w
        else
          let
            val kNext = Int.min (relPrec, 2 * curK)
            val m = powInf (p, kNext)
            val wRed = Vector.map (fn c => IntInf.mod (c, m)) w
            val u = modRingPolyPow (m, tMod, wRed, qMinus1)
            val wq = modRingPolyMul (m, tMod, wRed, u)
            val fVal = modRingPolySub (m, wq, wRed)
            val fpVal = modRingPolySub (m, modRingPolyScale (m, q, u), Vector.map (fn c => IntInf.mod (c, m)) oneV)
            val fpInv = invNearNegOne (m, kNext, fpVal)
            val step = modRingPolyMul (m, tMod, fVal, fpInv)
            val wNext = modRingPolySub (m, wRed, step)
          in
            liftLoop (wNext, kNext)
          end
    in
      liftLoop (w0, 1)
    end

  fun polTeichmuller (p : IntInf.int, deg : int, relPrec : int) : IntPoly.t =
    let
      val () = checkPrime ("PadicPoly.polTeichmuller", p)
    in
      if deg < 1 then
        MathError.raiseError (MathError.Domain, "PadicPoly.polTeichmuller",
          "degree must be >= 1")
      else if relPrec < 1 then
        MathError.raiseError (MathError.Precision, "PadicPoly.polTeichmuller",
          "relPrec must be >= 1")
      else
        let
          val () = checkPrecBudget ("PadicPoly.polTeichmuller", p, relPrec)
        in
          if deg = 1 then
            let
              val m = powInf (p, relPrec)
            in
              IntPoly.fromCoeffs (Vector.fromList [IntInf.mod (IntInf.~ oneI, m), oneI])
            end
          else
            let
              val ff = FiniteField.init (p, deg)
              val tMod = FiniteField.modulusPoly ff
              val m = powInf (p, relPrec)
              val w0 = Vector.tabulate (deg, fn i => if i = 1 then oneI else zeroI)
              val w = liftTeichmullerInQuot (p, relPrec, tMod, w0)
              (* Multiplication matrix of w in basis 1, t, ..., t^(deg-1) *)
              val cols = Array.array (deg, Vector.fromList [])
              fun fill (j, cur) =
                if j >= deg then ()
                else
                  let
                    val () = Array.update (cols, j, cur)
                    val tMul = Vector.tabulate (deg, fn i =>
                      if i = 0 then zeroI else Vector.sub (cur, i - 1))
                    val top = Vector.sub (cur, deg - 1)
                    val next =
                      if top = zeroI then tMul
                      else
                        Vector.tabulate (deg, fn i =>
                          IntInf.mod (IntInf.- (Vector.sub (tMul, i), IntInf.* (top, Vector.sub (tMod, i))), m))
                  in
                    fill (j + 1, next)
                  end
              val () = fill (0, w)
              val mat = Vector.tabulate (deg, fn i =>
                Vector.tabulate (deg, fn j => Vector.sub (Array.sub (cols, j), i)))
              val coeffs = berkowitzCharPolyMod (m, mat)
            in
              IntPoly.fromCoeffs coeffs
            end
        end
    end

  (* ---- Local field enumeration (Pauli-Roblot) ---- *)

  (* Represents an element of O_K / p^workPrec O_K where O_K = Z_p[t] / (tMod) *)
  type ok_elt = IntInf.int vector

  fun okZero (f : int) : ok_elt = Vector.tabulate (f, fn _ => zeroI)
  fun okOne (f : int) : ok_elt = Vector.tabulate (f, fn i => if i = 0 then oneI else zeroI)

  fun okIsZero (a : ok_elt) : bool = Vector.all (fn c => c = zeroI) a

  fun okAdd (m : IntInf.int, a : ok_elt, b : ok_elt) : ok_elt =
    Vector.tabulate (Vector.length a, fn i => IntInf.mod (IntInf.+ (Vector.sub (a, i), Vector.sub (b, i)), m))

  fun okSub (m : IntInf.int, a : ok_elt, b : ok_elt) : ok_elt =
    Vector.tabulate (Vector.length a, fn i => IntInf.mod (IntInf.- (Vector.sub (a, i), Vector.sub (b, i)), m))

  fun okNeg (m : IntInf.int, a : ok_elt) : ok_elt =
    Vector.map (fn c => IntInf.mod (IntInf.~ c, m)) a

  fun okScale (m : IntInf.int, s : IntInf.int, a : ok_elt) : ok_elt =
    Vector.map (fn c => IntInf.mod (IntInf.* (s, c), m)) a

  fun okMul (m : IntInf.int, tMod : IntInf.int vector, a : ok_elt, b : ok_elt) : ok_elt =
    if Vector.length a = 1 then
      Vector.fromList [IntInf.mod (IntInf.* (Vector.sub (a, 0), Vector.sub (b, 0)), m)]
    else
      modRingPolyMul (m, tMod, a, b)

  fun okPow (m : IntInf.int, tMod : IntInf.int vector, a : ok_elt, e : int) : ok_elt =
    let
      val f = Vector.length a
      fun go (base, k, acc) =
        if k <= 0 then acc
        else
          let
            val acc' = if k mod 2 = 1 then okMul (m, tMod, acc, base) else acc
          in
            go (okMul (m, tMod, base, base), k div 2, acc')
          end
    in
      go (a, e, okOne f)
    end

  fun okVal (p : IntInf.int, a : ok_elt) : int option =
    Vector.foldl (fn (c, best) =>
      case vpInt (c, p) of
        NONE => best
      | SOME v =>
          case best of
            NONE => SOME v
          | SOME b => SOME (Int.min (v, b))) NONE a

  fun okDivPowP (p : IntInf.int, a : ok_elt, k : int) : ok_elt =
    if k = 0 then a
    else
      let val pk = powInf (p, k)
      in Vector.map (fn c => IntInf.quot (c, pk)) a end

  fun okFromFp (p : IntInf.int, ff : FiniteField.field, e : FiniteField.elt) : ok_elt =
    let
      val f = FiniteField.degree ff
      val v = FiniteField.toCoeffs (ff, e)
    in
      Vector.tabulate (f, fn i =>
        if i < Vector.length v then IntInf.mod (Vector.sub (v, i), p) else zeroI)
    end

  fun okToFp (p : IntInf.int, ff : FiniteField.field, a : ok_elt) : FiniteField.elt =
    FiniteField.fromCoeffs (ff, Vector.map (fn c => IntInf.mod (c, p)) a)

  (* O_{L1} = O_K[pi] / (P1(pi)) element as vector of e ok_elt coefficients *)
  type ol_elt = ok_elt vector

  fun olZero (e : int, f : int) : ol_elt = Vector.tabulate (e, fn _ => okZero f)
  fun olOne (e : int, f : int) : ol_elt = Vector.tabulate (e, fn i => if i = 0 then okOne f else okZero f)

  fun olAdd (m : IntInf.int, a : ol_elt, b : ol_elt) : ol_elt =
    Vector.tabulate (Vector.length a, fn i => okAdd (m, Vector.sub (a, i), Vector.sub (b, i)))

  fun olMul (m : IntInf.int, tMod : IntInf.int vector, p1 : ok_elt vector,
             a : ol_elt, b : ol_elt) : ol_elt =
    let
      val e = Vector.length a
      val f = Vector.length (Vector.sub (a, 0))
      val prod = Array.array (2 * e, okZero f)
      fun outer i =
        if i >= e then ()
        else
          let
            val ai = Vector.sub (a, i)
            fun inner j =
              if j >= e then ()
              else
                let
                  val idx = i + j
                  val term = okMul (m, tMod, ai, Vector.sub (b, j))
                in
                  Array.update (prod, idx, okAdd (m, Array.sub (prod, idx), term));
                  inner (j + 1)
                end
          in
            if not (okIsZero ai) then inner 0 else ();
            outer (i + 1)
          end
      val () = outer 0
      fun reduce k =
        if k < e then ()
        else
          let
            val ck = Array.sub (prod, k)
          in
            if okIsZero ck then reduce (k - 1)
            else
              let
                val shift = k - e
                fun subLoop j =
                  if j >= e then ()
                  else
                    let
                      val idx = shift + j
                      val term = okMul (m, tMod, ck, Vector.sub (p1, j))
                    in
                      Array.update (prod, idx, okSub (m, Array.sub (prod, idx), term));
                      subLoop (j + 1)
                    end
              in
                subLoop 0;
                Array.update (prod, k, okZero f);
                reduce (k - 1)
              end
          end
      val () = reduce (2 * e - 1)
    in
      Vector.tabulate (e, fn i => Array.sub (prod, i))
    end

  fun olValAndLead (p : IntInf.int, ff : FiniteField.field, negU0Inv : FiniteField.elt, a : ol_elt)
        : (int * FiniteField.elt) option =
    let
      val e = Vector.length a
      fun scan (i, best) =
        if i >= e then best
        else
          case okVal (p, Vector.sub (a, i)) of
            NONE => scan (i + 1, best)
          | SOME vk =>
              let
                val vl = e * vk + i
                val best' =
                  case best of
                    NONE => SOME (vl, vk, i)
                  | SOME (bv, _, _) => if vl < bv then SOME (vl, vk, i) else best
              in
                scan (i + 1, best')
              end
    in
      case scan (0, NONE) of
        NONE => NONE
      | SOME (vl, vk, idx) =>
          let
            val scaled = okDivPowP (p, Vector.sub (a, idx), vk)
            val rawFp = okToFp (p, ff, scaled)
            val adj =
              if vk = 0 then rawFp
              else FiniteField.mul (ff, rawFp, FiniteField.pow (ff, negU0Inv, IntInf.fromInt vk))
          in
            SOME (vl, adj)
          end
    end

  (* Hasse derivatives H_s(P2)(alpha) in O_{L1} via Horner shift P2(alpha + Y) *)
  fun olHasseEval (m : IntInf.int, tMod : IntInf.int vector, p1 : ok_elt vector,
                   p2 : ok_elt vector, alpha : ol_elt) : ol_elt vector =
    let
      val e = Vector.length alpha
      val f = Vector.length (Vector.sub (alpha, 0))
      val oneL = olOne (e, f)
      val zeroL = olZero (e, f)

      fun embedOk (c : ok_elt) : ol_elt =
        Vector.tabulate (e, fn i => if i = 0 then c else okZero f)

      (* Multiply poly(Y) by (alpha + Y) *)
      fun mulLinearY (acc : ol_elt list) : ol_elt list =
        let
          val shifted = zeroL :: acc
          val scaled = List.map (fn c => olMul (m, tMod, p1, alpha, c)) acc @ [zeroL]
        in
          ListPair.map (fn (x, y) => olAdd (m, x, y)) (shifted, scaled)
        end

      fun horner (i, acc) =
        if i < 0 then Vector.fromList acc
        else
          let
            val ci = embedOk (Vector.sub (p2, i))
            val prod = mulLinearY acc
            val acc' =
              case prod of
                [] => [ci]
              | p0 :: ps => olAdd (m, p0, ci) :: ps
          in
            horner (i - 1, acc')
          end
    in
      horner (e - 1, [oneL])
    end

  (* Counts roots (or checks existence if stopAtFirst) of Eisenstein P2 in O_{L1} = O_K[pi]/(P1(pi)) *)
  fun solveRootsInOL (p : IntInf.int, m : IntInf.int, tMod : IntInf.int vector,
                      ff : FiniteField.field, p1 : ok_elt vector, p2 : ok_elt vector,
                      dRel : int, stopAtFirst : bool) : int =
    let
      val e = Vector.length p1
      val f = FiniteField.degree ff
      val ffCtx = FiniteField.finiteFieldCtx ff
      val u0Fp = okToFp (p, ff, okDivPowP (p, Vector.sub (p1, 0), 1))
      val negU0Inv = FiniteField.inv (ff, FiniteField.neg (ff, u0Fp))
      val oneL = olOne (e, f)

      (* Lazy pi^k in O_{L1} up to maxK *)
      val pi1 = Vector.tabulate (e, fn i => if i = 1 then okOne f else okZero f)
      val maxK = 2 * dRel + 4
      val piPows = Array.array (maxK + 1, oneL)
      val piBuilt = ref 0
      fun getPiPow (k : int) : ol_elt =
        let
          fun build i =
            if i > k then ()
            else
              (Array.update (piPows, i, olMul (m, tMod, p1, Array.sub (piPows, i - 1), pi1));
               piBuilt := i;
               build (i + 1))
        in
          if k > !piBuilt then build (!piBuilt + 1) else ();
          Array.sub (piPows, k)
        end

      fun scalePiPow (rFp : FiniteField.elt, k : int) : ol_elt =
        let
          val rOk = okFromFp (p, ff, rFp)
          val pk = getPiPow k
        in
          Vector.map (fn c => okMul (m, tMod, rOk, c)) pk
        end

      fun embedOk (c : ok_elt) : ol_elt =
        Vector.tabulate (e, fn i => if i = 0 then c else okZero f)

      val p2HasseAt0 = Vector.tabulate (e + 1, fn i =>
        if i = e then oneL else embedOk (Vector.sub (p2, i)))

      val smallFqElts : FiniteField.elt list option =
        let
          val qInf = powInf (p, f)
        in
          if IntInf.> (qInf, IntInf.fromInt 25) then NONE
          else
            let
              val pInt = IntInf.toInt p
              val qInt = IntInf.toInt qInf
              fun dec (idx, j, rem, acc) =
                if j >= f then FiniteField.fromCoeffs (ff, Vector.fromList (List.rev acc))
                else dec (idx, j + 1, rem div pInt, IntInf.fromInt (rem mod pInt) :: acc)
            in
              SOME (List.tabulate (qInt, fn idx => dec (idx, 0, idx, [])))
            end
        end

      fun findEqRoots (eqPoly : FiniteField.elt vector) : FiniteField.elt list =
        let
          val degEq = Vector.length eqPoly - 1
        in
          if degEq <= 0 then []
          else if degEq = 1 then
            [FiniteField.neg (ff, FiniteField.divF (ff, Vector.sub (eqPoly, 0), Vector.sub (eqPoly, 1)))]
          else
            case smallFqElts of
              SOME elts =>
                List.filter (fn r =>
                  let
                    fun horner (i, acc) =
                      if i < 0 then FiniteField.isZero acc
                      else horner (i - 1, FiniteField.add (ff, FiniteField.mul (ff, acc, r), Vector.sub (eqPoly, i)))
                  in
                    horner (degEq, FiniteField.zero ff)
                  end) elts
            | NONE => List.map #1 (PolyCtx.rootsFiniteField ffCtx eqPoly)
        end

      fun dfs (alpha : ol_elt, k : int) : int =
        let
          val hs = if k = 1 then p2HasseAt0 else olHasseEval (m, tMod, p1, p2, alpha)
          val h0 = Vector.sub (hs, 0)
          val vErrOpt = olValAndLead (p, ff, negU0Inv, h0)
          val doneHensel =
            k > dRel andalso
            (case vErrOpt of NONE => true | SOME (vErr, _) => vErr > 2 * dRel)
        in
          if doneHensel then 1
          else if k > maxK then 0
          else
            let
              val sVals = Vector.tabulate (e + 1, fn s =>
                case olValAndLead (p, ff, negU0Inv, Vector.sub (hs, s)) of
                  NONE => NONE
                | SOME (vs, lds) => SOME (vs + s * k, lds))
              val minMOpt =
                Vector.foldl (fn (entry, best) =>
                  case entry of
                    NONE => best
                  | SOME (tot, _) =>
                      case best of
                        NONE => SOME tot
                      | SOME b => SOME (Int.min (tot, b))) NONE sVals
            in
              case minMOpt of
                NONE => 0
              | SOME minM =>
                  let
                    val eqCoeffs = Vector.tabulate (e + 1, fn s =>
                      case Vector.sub (sVals, s) of
                        SOME (tot, lds) => if tot = minM then lds else FiniteField.zero ff
                      | NONE => FiniteField.zero ff)
                    val eqPoly = PolyCtx.normalize (#ring (#field ffCtx)) eqCoeffs
                  in
                    if PolyCtx.degree eqPoly <= 0 then 0
                    else
                      let
                        val roots = findEqRoots eqPoly
                        fun tryList ([], acc) = acc
                          | tryList (rFp :: rest, acc) =
                              if stopAtFirst andalso acc > 0 then acc
                              else if k = 1 andalso FiniteField.isZero rFp then tryList (rest, acc)
                              else
                                let
                                  val delta =
                                    if FiniteField.isZero rFp then olZero (e, f)
                                    else scalePiPow (rFp, k)
                                  val alphaNext = olAdd (m, alpha, delta)
                                  val c = dfs (alphaNext, k + 1)
                                in
                                  tryList (rest, acc + c)
                                end
                      in
                        tryList (roots, 0)
                      end
                  end
            end
        end
    in
      dfs (olZero (e, f), 1)
    end

  fun countRootsInOL (p, m, tMod, ff, p1, p2, dRel) =
    solveRootsInOL (p, m, tMod, ff, p1, p2, dRel, false)

  fun existsRootInOL (p, m, tMod, ff, p1, p2, dRel) =
    solveRootsInOL (p, m, tMod, ff, p1, p2, dRel, true) > 0

  (* Applies Frobenius sigma^j to ok_elt using sigma(t) = frobT *)
  fun applyFrobOk (m : IntInf.int, tMod : IntInf.int vector, frobT : ok_elt, a : ok_elt) : ok_elt =
    let
      val f = Vector.length a
    in
      if f = 1 then a
      else
        let
          fun horner (i, acc) =
            if i < 0 then acc
            else
              let
                val ci = Vector.sub (a, i)
                val mulF = okMul (m, tMod, acc, frobT)
                val acc' = Vector.tabulate (f, fn j =>
                  if j = 0 then IntInf.mod (IntInf.+ (Vector.sub (mulF, 0), ci), m)
                  else Vector.sub (mulF, j))
              in
                horner (i - 1, acc')
              end
        in
          horner (f - 1, okZero f)
        end
    end

  fun applyFrobPoly (m : IntInf.int, tMod : IntInf.int vector, frobT : ok_elt, pPoly : ok_elt vector)
        : ok_elt vector =
    Vector.map (fn c => applyFrobOk (m, tMod, frobT, c)) pPoly

  (* Builds defining polynomial of L / Q_p over Q via Berkowitz charpoly of alpha + c*t *)
  fun makeDefiningPoly (m : IntInf.int, tMod : IntInf.int vector, pPoly : ok_elt vector,
                        p : IntInf.int, e : int, f : int) : IntPoly.t =
    if f = 1 then
      IntPoly.fromCoeffs (Vector.tabulate (e + 1, fn i =>
        if i = e then oneI
        else
          let
            val c = Vector.sub (Vector.sub (pPoly, i), 0)
            val half = IntInf.quot (m, twoI)
          in
            if IntInf.> (c, half) then IntInf.- (c, m) else c
          end))
    else
      let
        val n = e * f
        val half = IntInf.quot (m, twoI)
        fun center c = if IntInf.> (c, half) then IntInf.- (c, m) else c
        val tModZ = Vector.map center tMod
        val pPolyZ = Vector.map (fn ok => Vector.map center ok) pPoly

        (* Exact multiplication in Q[t, alpha]/(tModZ(t), pPolyZ(alpha)) *)
        fun okMulZ (a : IntInf.int vector, b : IntInf.int vector) : IntInf.int vector =
          let
            val prod = Array.array (2 * f, zeroI)
            fun outer i =
              if i >= f then ()
              else
                let
                  val ai = Vector.sub (a, i)
                  fun inner j =
                    if j >= f then ()
                    else
                      (Array.update (prod, i + j, IntInf.+ (Array.sub (prod, i + j), IntInf.* (ai, Vector.sub (b, j))));
                       inner (j + 1))
                in
                  if ai <> zeroI then inner 0 else ();
                  outer (i + 1)
                end
            val () = outer 0
            fun reduce k =
              if k < f then ()
              else
                let val ck = Array.sub (prod, k)
                in
                  if ck = zeroI then reduce (k - 1)
                  else
                    let
                      val sh = k - f
                      fun subJ j =
                        if j >= f then ()
                        else (Array.update (prod, sh + j, IntInf.- (Array.sub (prod, sh + j), IntInf.* (ck, Vector.sub (tModZ, j))));
                              subJ (j + 1))
                    in
                      subJ 0; Array.update (prod, k, zeroI); reduce (k - 1)
                    end
                end
            val () = reduce (2 * f - 1)
          in
            Vector.tabulate (f, fn i => Array.sub (prod, i))
          end

        fun tryC (cVal : int) : IntPoly.t =
          let
            val cInf = IntInf.fromInt cVal
            (* Basis b_{i*f + j} = alpha^i * t^j. Multiplication by (alpha + c*t): *)
            val cols = Array.array (n, Vector.fromList [])
            fun fillCol (i, j) =
              let
                val colVec = Array.array (n, zeroI)
                (* c*t * alpha^i * t^j *)
                val () =
                  if j + 1 < f then
                    Array.update (colVec, i * f + j + 1, cInf)
                  else
                    let
                      fun addRed k =
                        if k >= f then ()
                        else
                          (Array.update (colVec, i * f + k, IntInf.~ (IntInf.* (cInf, Vector.sub (tModZ, k))));
                           addRed (k + 1))
                    in
                      addRed 0
                    end
                (* alpha * alpha^i * t^j *)
                val () =
                  if i + 1 < e then
                    Array.update (colVec, (i + 1) * f + j,
                      IntInf.+ (Array.sub (colVec, (i + 1) * f + j), oneI))
                  else
                    let
                      val tj = Vector.tabulate (f, fn idx => if idx = j then oneI else zeroI)
                      fun addP k =
                        if k >= e then ()
                        else
                          let
                            val negPkTj = okMulZ (Vector.map IntInf.~ (Vector.sub (pPolyZ, k)), tj)
                            fun addT r =
                              if r >= f then ()
                              else
                                (Array.update (colVec, k * f + r,
                                   IntInf.+ (Array.sub (colVec, k * f + r), Vector.sub (negPkTj, r)));
                                 addT (r + 1))
                          in
                            addT 0;
                            addP (k + 1)
                          end
                    in
                      addP 0
                    end
              in
                Array.update (cols, i * f + j, Array.vector colVec)
              end
            fun fillAll i =
              if i >= e then ()
              else
                let
                  fun fillJ j = if j >= f then () else (fillCol (i, j); fillJ (j + 1))
                in
                  fillJ 0;
                  fillAll (i + 1)
                end
            val () = fillAll 0
            val mat = Vector.tabulate (n, fn row =>
              Vector.tabulate (n, fn col => Vector.sub (Array.sub (cols, col), row)))
            val poly = berkowitzCharPolyZ mat
            val g = IntPoly.gcd (poly, IntPoly.deriv poly)
          in
            if IntPoly.degree g = 0 then poly
            else tryC (cVal + 1)
          end
      in
        tryC 1
      end

  (* Enumerate coset representatives of (O_K / p^k O_K)^* modulo e-th powers *)
  fun a0UnitCosets (p : IntInf.int, _ : IntInf.int, tMod : IntInf.int vector,
                    ff : FiniteField.field, e : int, kDigits : int) : ok_elt list =
    let
      val f = FiniteField.degree ff
      val q = powInf (p, f)
      val vpE = vpSmall (e, p)
      val stopDigit = Int.min (kDigits, vpE + (if p = twoI then 2 else 1))
      val mSmall = powInf (p, stopDigit)
      val mSmallSizeInf = powInf (p, stopDigit * f)
    in
      if stopDigit = 0 then [okOne f]
      else if IntInf.<= (mSmallSizeInf, IntInf.fromInt 2048) then
        (* Exact cosets of (O_K / p^stopDigit O_K)^x / (O_K^x)^e *)
        let
          val mSmallSize = IntInf.toInt mSmallSizeInf
          val pkInt = IntInf.toInt mSmall
          fun encode (v : ok_elt) : int =
            let
              fun go (i, mul, acc) =
                if i >= f then acc
                else go (i + 1, mul * pkInt, acc + IntInf.toInt (IntInf.mod (Vector.sub (v, i), mSmall)) * mul)
            in
              go (0, 1, 0)
            end
          fun decode (code : int) : ok_elt =
            let
              fun go (i, rem, acc) =
                if i >= f then Vector.fromList (List.rev acc)
                else go (i + 1, rem div pkInt, IntInf.fromInt (rem mod pkInt) :: acc)
            in
              go (0, code, [])
            end
          fun isUnit (v : ok_elt) : bool =
            not (Vector.all (fn c => IntInf.rem (c, p) = zeroI) v)

          val powSet = Array.array (mSmallSize, false)
          fun collectPows code =
            if code >= mSmallSize then ()
            else
              let
                val v = decode code
                val () =
                  if isUnit v then
                    let
                      val pe = okPow (mSmall, tMod, v, e)
                    in
                      Array.update (powSet, encode pe, true)
                    end
                  else ()
              in
                collectPows (code + 1)
              end
          val () = collectPows 0

          val powList =
            let
              fun go (i, acc) =
                if i >= mSmallSize then List.rev acc
                else if Array.sub (powSet, i) then go (i + 1, decode i :: acc)
                else go (i + 1, acc)
            in
              go (0, [])
            end

          val seen = Array.array (mSmallSize, false)
          fun collectCosets (code, acc) =
            if code >= mSmallSize then List.rev acc
            else if Array.sub (seen, code) then collectCosets (code + 1, acc)
            else
              let
                val v = decode code
              in
                if not (isUnit v) then collectCosets (code + 1, acc)
                else
                  let
                    val () = List.app (fn pw =>
                      Array.update (seen, encode (okMul (mSmall, tMod, v, pw)), true)) powList
                  in
                    collectCosets (code + 1, v :: acc)
                  end
              end
        in
          collectCosets (0, [])
        end
      else
        (* General fallback for very large residue rings: F_q^* cosets + higher digits up to stopDigit *)
        let
          val qInt = IntInf.toInt q
          val g = IntInf.toInt (gcdInf (IntInf.fromInt e, q - oneI))
          val {gen = prFp, ...} = FiniteField.primRoot ff
          val prOk = okFromFp (p, ff, prFp)
          val fqCosets = List.tabulate (g, fn r => okPow (mSmall, tMod, prOk, r))
          val remDigits = stopDigit - 1
          fun expandDigits (0, cur) = cur
            | expandDigits (d, cur) =
                let
                  val pPow = powInf (p, stopDigit - d)
                  (* Enumerate all F_q residues for this digit *)
                  val pInt = IntInf.toInt p
                  fun enumFq (idx, acc) =
                    if idx >= qInt then acc
                    else
                      let
                        fun dec (j, rem, cs) =
                          if j >= f then Vector.fromList (List.rev cs)
                          else dec (j + 1, rem div pInt, IntInf.fromInt (rem mod pInt) :: cs)
                        val elt = dec (0, idx, [])
                      in
                        enumFq (idx + 1, elt :: acc)
                      end
                  val allFq = enumFq (0, [])
                  val next = List.concat (List.map (fn base =>
                    List.map (fn dg => okAdd (mSmall, base, okScale (mSmall, pPow, dg))) allFq) cur)
                in
                  expandDigits (d - 1, next)
                end
        in
          expandDigits (remDigits, fqCosets)
        end
    end

  fun padicFields (p : IntInf.int, deg : int, onlyPols : bool) : local_ext list =
    let
      val () = checkPrime ("PadicPoly.padicFields", p)
      val _ = onlyPols
    in
      if deg < 1 then
        MathError.raiseError (MathError.Domain, "PadicPoly.padicFields",
          "degree must be >= 1")
      else if deg = 1 then
        [{
          definingPoly = IntPoly.x,
          ramIndex = 1,
          inertiaDeg = 1,
          discVal = 0,
          numAuto = 1
        }]
      else
        let
          val divs = FactorInt.divisors (IntInf.fromInt deg)
          val fList = Vector.foldr (fn (dInf, acc) => IntInf.toInt dInf :: acc) [] divs

          fun forInertia (f : int) : local_ext list =
            let
              val e = deg div f
              val workPrec = 2 * deg + 10
              val mWork = powInf (p, workPrec)
              val tfPoly = polTeichmuller (p, f, workPrec)
              val ff =
                if f = 1 then FiniteField.init (p, 1)
                else FiniteField.fromPoly (p, Vector.map (fn c => IntInf.mod (c, p)) (Vector.tabulate (f + 1, fn i => IntPoly.coeff (tfPoly, i))))
              val tGen = Vector.tabulate (f, fn i => if i = 1 then oneI else zeroI)
              val frobT =
                if f = 1 then okOne 1
                else modRingPolyPow (mWork, Vector.tabulate (f + 1, fn i => IntPoly.coeff (tfPoly, i)), tGen, p)
              val tModVec = Vector.tabulate (f + 1, fn i =>
                if i = f then oneI else IntPoly.coeff (tfPoly, i))

              fun buildFrobShifts (j, cur, acc) =
                if j >= f then List.rev acc
                else buildFrobShifts (j + 1, applyFrobPoly (mWork, tModVec, frobT, cur), cur :: acc)
            in
              if e = 1 then
                [{
                  definingPoly = tfPoly,
                  ramIndex = 1,
                  inertiaDeg = f,
                  discVal = 0,
                  numAuto = f
                }]
              else if IntInf.rem (IntInf.fromInt e, p) <> zeroI then
                (* Tame ramification *)
                let
                  val q = powInf (p, f)
                  val g = IntInf.toInt (gcdInf (IntInf.fromInt e, q - oneI))
                  val pModG = IntInf.toInt (IntInf.mod (p, IntInf.fromInt g))
                  val {gen = prFp, ...} = FiniteField.primRoot ff
                  val zeta0 = okFromFp (p, ff, prFp)
                  (* Lift zeta0 to a (q-1)-st root of unity in O_K when f >= 2 *)
                  val zetaK =
                    if f = 1 then
                      let
                        fun liftZ (x, k) =
                          if k >= workPrec then x
                          else
                            let
                              val kN = Int.min (workPrec, 2 * k)
                              val mN = powInf (p, kN)
                              val xp1 = modPowInf (x, IntInf.- (p, twoI), mN)
                              val xp = IntInf.mod (IntInf.* (xp1, IntInf.* (x, x)), mN)
                              val fV = IntInf.mod (IntInf.- (xp, x), mN)
                              val fpV = IntInf.mod (IntInf.- (IntInf.* (p, IntInf.mod (IntInf.* (xp1, x), mN)), oneI), mN)
                              val xN = IntInf.mod (IntInf.- (x, IntInf.* (fV, invMod (fpV, mN))), mN)
                            in
                              liftZ (xN, kN)
                            end
                      in
                        Vector.fromList [liftZ (Vector.sub (zeta0, 0), 1)]
                      end
                    else
                      liftTeichmullerInQuot (p, workPrec, tModVec, zeta0)

                  val seenR = Array.array (g, false)
                  fun collectOrbits (r, acc) =
                    if r >= g then List.rev acc
                    else if Array.sub (seenR, r) then collectOrbits (r + 1, acc)
                    else
                      let
                        fun markOrb (j, cur, stab) =
                          if j >= f then stab
                          else
                            let
                              val () = Array.update (seenR, cur, true)
                              val stab' = if cur = r then stab + 1 else stab
                            in
                              markOrb (j + 1, (cur * pModG) mod g, stab')
                            end
                        val stab = markOrb (0, r, 0)
                        val negPZetaR = okNeg (mWork, okScale (mWork, p, okPow (mWork, tModVec, zetaK, r)))
                        val pPoly = Vector.tabulate (e, fn i => if i = 0 then negPZetaR else okZero f)
                        val defPoly = makeDefiningPoly (mWork, tModVec, pPoly, p, e, f)
                        val ext = {
                          definingPoly = defPoly,
                          ramIndex = e,
                          inertiaDeg = f,
                          discVal = f * (e - 1),
                          numAuto = g * stab
                        }
                      in
                        collectOrbits (r + 1, ext :: acc)
                      end
                in
                  collectOrbits (0, [])
                end
              else
                (* Wild ramification: Ore + Krasner + Pauli-Roblot *)
                let
                  val vpE = vpSmall (e, p)
                  val jMax = e * vpE
                  val jVals =
                    let
                      fun addB (b, acc) =
                        if b >= e then acc
                        else
                          let
                            val vb = vpSmall (b, p)
                            fun addA (a, acc2) =
                              if a >= vpE then acc2
                              else addA (a + 1, (a * e + b, b, a) :: acc2)
                          in
                            addB (b + 1, addA (vb, acc))
                          end
                    in
                      List.rev ((jMax, 0, vpE) :: addB (1, []))
                    end

                  val qInt = IntInf.toInt (powInf (p, f))
                  val pInt = IntInf.toInt p
                  fun enumAllFq () : ok_elt list =
                    let
                      fun go (idx, acc) =
                        if idx >= qInt then List.rev acc
                        else
                          let
                            fun dec (j, rem, cs) =
                              if j >= f then Vector.fromList (List.rev cs)
                              else dec (j + 1, rem div pInt, IntInf.fromInt (rem mod pInt) :: cs)
                          in
                            go (idx + 1, dec (0, idx, []) :: acc)
                          end
                    in
                      go (0, [])
                    end
                  val allFq = enumAllFq ()
                  val nzFq = List.filter (fn v => not (okIsZero v)) allFq

                  fun enumCoeff (lExp : int, mExp : int, mustBeNonZeroAtL : bool) : ok_elt list =
                    if lExp >= mExp then [okZero f]
                    else
                      let
                        val mLoc = powInf (p, mExp)
                        fun step (d, cur) =
                          if d >= mExp then cur
                          else
                            let
                              val pPow = powInf (p, d)
                              val digits = if d = lExp andalso mustBeNonZeroAtL then nzFq else allFq
                              val next = List.concat (List.map (fn base =>
                                List.map (fn dg => okAdd (mLoc, base, okScale (mLoc, pPow, dg))) digits) cur)
                            in
                              step (d + 1, next)
                            end
                      in
                        step (lExp, [okZero f])
                      end

                  fun forJ (j : int, b : int, a : int) : local_ext list =
                    let
                      val dRel = e - 1 + j
                      val discVal = f * dRel
                      val mBounds = Vector.tabulate (e, fn i => (2 * dRel + 2 - i) div e)
                      val m0 = Vector.sub (mBounds, 0)
                      val lBounds = Vector.tabulate (e, fn i =>
                        if i = 0 then 1
                        else
                          let val vi = vpSmall (i, p)
                          in Int.max (1, ceilDiv (j - i, e) + 1 - vi) end)

                      val a0Cosets = a0UnitCosets (p, mWork, tModVec, ff, e, m0 - 1)
                      val a0Choices = List.map (fn u => okScale (mWork, p, u)) a0Cosets

                      (* Shift reduction on a_{e-1}: x -> x + p^t * w kills digit L_{e-1} if safe *)
                      val lLast = Vector.sub (lBounds, e - 1)
                      val mLast = Vector.sub (mBounds, e - 1)
                      val killLastDigit =
                        lLast >= 1 + vpE andalso e * (lLast - vpE) >= m0 andalso lLast < mLast

                      val aiChoiceLists = Vector.tabulate (e, fn i =>
                        if i = 0 then a0Choices
                        else
                          let
                            val li = Vector.sub (lBounds, i)
                            val mi = Vector.sub (mBounds, i)
                          in
                            if i = e - 1 andalso killLastDigit then
                              enumCoeff (li + 1, mi, false)
                            else
                              enumCoeff (li, mi, b <> 0 andalso i = b)
                          end)

                      val workM = powInf (p, m0 + 4)
                      val accepted : (ok_elt vector * ok_elt vector list * int) list ref = ref []

                      (* Shift P(x) by p^t * w and reduce to grid mods mBounds *)
                      fun shiftOkPoly (pPoly : ok_elt vector, shiftElt : ok_elt) : ok_elt vector =
                        let
                          val arr = Array.tabulate (e + 1, fn i =>
                            if i = e then okOne f else Vector.sub (pPoly, i))
                          (* Synthetic shift: for k = e - 1 down to 0, for i = k .. e - 1: arr[i] += shiftElt * arr[i+1] *)
                          fun outer k =
                            if k < 0 then ()
                            else
                              let
                                fun inner i =
                                  if i >= e then ()
                                  else
                                    let
                                      val term = okMul (workM, tModVec, shiftElt, Array.sub (arr, i + 1))
                                    in
                                      Array.update (arr, i, okAdd (workM, Array.sub (arr, i), term));
                                      inner (i + 1)
                                    end
                              in
                                inner k;
                                outer (k - 1)
                              end
                          val () = outer (e - 1)
                        in
                          Vector.tabulate (e, fn i =>
                            let
                              val mi = powInf (p, Vector.sub (mBounds, i))
                              val v = Array.sub (arr, i)
                            in
                              Vector.map (fn c => IntInf.mod (c, mi)) v
                            end)
                        end

                      fun cmpOkPoly (a : ok_elt vector, b : ok_elt vector) : order =
                        let
                          fun go i =
                            if i >= e then EQUAL
                            else
                              let
                                val va = Vector.sub (a, i)
                                val vb = Vector.sub (b, i)
                                fun goJ j =
                                  if j >= f then go (i + 1)
                                  else
                                    case IntInf.compare (Vector.sub (va, j), Vector.sub (vb, j)) of
                                      EQUAL => goJ (j + 1)
                                    | ord => ord
                              in
                                goJ 0
                              end
                        in
                          go 0
                        end

                      fun isShiftMinimal (pPoly : ok_elt vector) : bool =
                        let
                          val minM0 = Vector.sub (lBounds, 0)
                          val _ = minM0
                          val a0 = Vector.sub (pPoly, 0)
                          fun checkT (t : int) : bool =
                            if t >= m0 then true
                            else
                              let
                                val pt = powInf (p, t)
                                fun checkW [] = true
                                  | checkW (w :: ws) =
                                      let
                                        val sh = okScale (workM, pt, w)
                                        val qPoly = shiftOkPoly (pPoly, sh)
                                      in
                                        if Vector.sub (qPoly, 0) = a0 andalso
                                           not (killLastDigit andalso
                                                case okVal (p, Vector.sub (qPoly, e - 1)) of
                                                  NONE => false
                                                | SOME vl => vl = lLast) andalso
                                           cmpOkPoly (qPoly, pPoly) = LESS then
                                          false
                                        else
                                          checkW ws
                                      end
                              in
                                checkW nzFq andalso checkT (t + 1)
                              end
                        in
                          (* Only check t=1 when L_1 + 1 >= m0 (guarantees a_0 preserved) *)
                          if Vector.sub (lBounds, 1) + 1 >= m0 then checkT 1
                          else true
                        end

                      fun testAndAccept (pPoly : ok_elt vector) =
                        if not (isShiftMinimal pPoly) then ()
                        else
                          let
                            val existing = !accepted
                            val isDup =
                              List.exists (fn (_, shifts, _) =>
                                List.exists (fn pShift =>
                                  existsRootInOL (p, workM, tModVec, ff, pShift, pPoly, dRel)) shifts)
                              existing
                          in
                            if isDup then ()
                            else
                              let
                                val shifts = buildFrobShifts (0, pPoly, [])
                                val nAut = List.foldl (fn (pSh, acc) =>
                                  acc + countRootsInOL (p, workM, tModVec, ff, pPoly, pSh, dRel)) 0 shifts
                              in
                                accepted := (pPoly, shifts, nAut) :: existing
                              end
                          end

                      fun iterCoeffs (i, chosenRev) =
                        if i >= e then
                          testAndAccept (Vector.fromList (List.rev chosenRev))
                        else
                          List.app (fn ci => iterCoeffs (i + 1, ci :: chosenRev))
                                   (Vector.sub (aiChoiceLists, i))

                      val () = iterCoeffs (0, [])
                    in
                      List.map (fn (pPoly, _, nAut) => {
                        definingPoly = makeDefiningPoly (mWork, tModVec, pPoly, p, e, f),
                        ramIndex = e,
                        inertiaDeg = f,
                        discVal = discVal,
                        numAuto = nAut
                      }) (List.rev (!accepted))
                    end
                in
                  List.concat (List.map forJ jVals)
                end
            end
        in
          List.concat (List.map forInertia fList)
        end
    end
end
