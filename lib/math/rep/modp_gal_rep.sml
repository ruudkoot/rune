(* Mod-`p` local Galois representations (`H102`): finite-height `phi`-modules,
   Breuil-Kisin modules over `W(k)[[u]]`, Wach modules over `W(k)[[pi]]`,
   Fontaine-Laffaille modules, and mod-`p` reductions of crystalline and
   semistable local Galois representations via Fontaine-Edixhoven, Breuil,
   Berger-Li-Zhu, and Breuil-Mezard / Bergdall-Levin-Liu theorems.

   Built directly over `lib/math/padic` (`Padic`, `PadicExt`, `LocalField`,
   `LocalGalRep`), `NewtonPoly`, `PowerSeries`, `GaloisRing`, and `FiniteField`
   with zero primitives, zero FFI, zero top-level open, and zero mutable state.

   Implements: MODP_GAL_REP *)

structure ModPGalRep :> MODP_GAL_REP =
struct
  (* ---- Types ---- *)

  type budget = {
    math : MathBudget.t,
    maxAlgDim : int,
    maxGbDegree : int,
    maxGbPolys : int,
    maxGbOverlaps : int,
    maxResolutionDeg : int,
    maxCliffordDim : int,
    maxGroupOrder : int
  }

  type kisin_series = GaloisRing.elt vector

  type kisin_ring = {
    p : IntInf.int,
    f : int,
    e : int,
    pPrec : int,
    uPrec : int,
    coeffRing : GaloisRing.ring,
    resField : FiniteField.field,
    eisenFull : GaloisRing.elt vector,
    eisenTrunc : kisin_series
  }

  type bk_module = {
    ring : kisin_ring,
    rank : int,
    height : int,
    frobMat : kisin_series MatCtx.mat
  }

  type phi_module = {
    resField : FiniteField.field,
    uPrec : int,
    rank : int,
    frobMat : FiniteField.elt PowerSeries.ser MatCtx.mat
  }

  type wach_module = {
    prime : IntInf.int,
    inertiaDeg : int,
    pPrec : int,
    uPrec : int,
    rank : int,
    height : int,
    ring : kisin_ring,
    frobMat : kisin_series MatCtx.mat,
    gammaMat : kisin_series MatCtx.mat,
    gammaExp : IntInf.int
  }

  type fl_module = {
    prime : IntInf.int,
    inertiaDeg : int,
    pPrec : int,
    coeffRing : GaloisRing.ring,
    resField : FiniteField.field,
    dim : int,
    weights : int list,
    phiDivMats : GaloisRing.elt MatCtx.mat list
  }

  type crystalline_spec = {
    prime : IntInf.int,
    inertiaDeg : int,
    hodgeTateWeights : int list,
    frobCharPoly : Padic.t PolyCtx.poly,
    lInvariantOpt : Padic.t option
  }

  type modp_constituent = {
    dim : int,
    tameWeights : int list,
    unramifiedEigenvalue : FiniteField.elt,
    residueField : FiniteField.field
  }

  type modp_gal_rep = {
    prime : IntInf.int,
    dim : int,
    constituents : modp_constituent list
  }

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val twoI : IntInf.int = IntInf.fromInt 2

  (* ---- Small integer and sorting helpers ---- *)

  fun checkPrime (oper : string, p : IntInf.int) : unit =
    if IntInf.< (p, twoI) orelse not (Prime.isPrime p) then
      MathError.raiseError (MathError.NotPrime, oper, "modulus must be a prime integer")
    else ()

  fun powInf (b : IntInf.int, e : int) : IntInf.int =
    let
      fun go (base, k, acc) =
        if k <= 0 then acc
        else
          let val acc' = if k mod 2 = 1 then IntInf.* (acc, base) else acc
          in go (IntInf.* (base, base), k div 2, acc') end
    in
      go (b, e, oneI)
    end

  fun sortAscInt (xs : int list) : int list =
    let
      fun ins (x, []) = [x]
        | ins (x, y :: ys) = if x <= y then x :: y :: ys else y :: ins (x, ys)
    in
      List.foldl ins [] xs
    end

  fun modPosInf (a : IntInf.int, m : IntInf.int) : IntInf.int =
    let val r = IntInf.mod (a, m)
    in if IntInf.< (r, zeroI) then IntInf.+ (r, m) else r end

  fun modPm1 (p : IntInf.int, w : int) : int =
    let val pm1 = IntInf.- (p, oneI)
    in
      if pm1 = oneI then 0
      else IntInf.toInt (modPosInf (IntInf.fromInt w, pm1))
    end

  fun liftFpToGr (gr : GaloisRing.ring, ff : FiniteField.field, x : FiniteField.elt) : GaloisRing.elt =
    GaloisRing.fromCoeffs (gr, FiniteField.toCoeffs (ff, x))

  fun equalFiniteFields (f1 : FiniteField.field, f2 : FiniteField.field) : bool =
    FiniteField.prime f1 = FiniteField.prime f2 andalso
    FiniteField.degree f1 = FiniteField.degree f2 andalso
    FiniteField.modulusPoly f1 = FiniteField.modulusPoly f2

  (* ---- Breuil-Kisin ring `S = W(k)[[u]] / (p^pPrec, u^uPrec)` ---- *)

  fun trimKisin (uPrec : int, cs : GaloisRing.elt vector) : kisin_series =
    let
      val lim = Int.min (uPrec, Vector.length cs)
      fun findTop i =
        if i < 0 then ~1
        else if GaloisRing.isZero (Vector.sub (cs, i)) then findTop (i - 1)
        else i
      val top = findTop (lim - 1)
    in
      if top < 0 then Vector.fromList []
      else Vector.tabulate (top + 1, fn i => Vector.sub (cs, i))
    end

  fun kisinZero () : kisin_series = Vector.fromList []

  fun kisinOne (r : kisin_ring) : kisin_series =
    Vector.fromList [GaloisRing.one (#coeffRing r)]

  fun kisinCoeff (r : kisin_ring, s : kisin_series, i : int) : GaloisRing.elt =
    if i >= 0 andalso i < Vector.length s then Vector.sub (s, i)
    else GaloisRing.zero (#coeffRing r)

  fun kisinEqual (a : kisin_series, b : kisin_series) : bool =
    Vector.length a = Vector.length b andalso
    let
      fun go i =
        if i >= Vector.length a then true
        else Vector.sub (a, i) = Vector.sub (b, i) andalso go (i + 1)
    in
      go 0
    end

  fun kisinFromCoeffs (r : kisin_ring, cs : GaloisRing.elt vector) : kisin_series =
    trimKisin (#uPrec r, cs)

  fun kisinToCoeffs (s : kisin_series) : GaloisRing.elt vector = s

  fun kisinAdd (r : kisin_ring, a : kisin_series, b : kisin_series) : kisin_series =
    let
      val gr = #coeffRing r
      val len = Int.min (#uPrec r, Int.max (Vector.length a, Vector.length b))
    in
      trimKisin (#uPrec r, Vector.tabulate (len, fn i =>
        GaloisRing.add (gr, kisinCoeff (r, a, i), kisinCoeff (r, b, i))))
    end

  fun kisinSub (r : kisin_ring, a : kisin_series, b : kisin_series) : kisin_series =
    let
      val gr = #coeffRing r
      val len = Int.min (#uPrec r, Int.max (Vector.length a, Vector.length b))
    in
      trimKisin (#uPrec r, Vector.tabulate (len, fn i =>
        GaloisRing.sub (gr, kisinCoeff (r, a, i), kisinCoeff (r, b, i))))
    end

  fun kisinNeg (r : kisin_ring, a : kisin_series) : kisin_series =
    let val gr = #coeffRing r
    in Vector.map (fn c => GaloisRing.neg (gr, c)) a end

  fun kisinMul (r : kisin_ring, a : kisin_series, b : kisin_series) : kisin_series =
    let
      val na = Vector.length a
      val nb = Vector.length b
      val uPrec = #uPrec r
      val gr = #coeffRing r
    in
      if na = 0 orelse nb = 0 then kisinZero ()
      else
        let
          val len = Int.min (uPrec, na + nb - 1)
          val arr = Array.array (len, GaloisRing.zero gr)
          fun outer i =
            if i >= na then ()
            else
              let
                val ai = Vector.sub (a, i)
                fun inner j =
                  if j >= nb orelse i + j >= len then ()
                  else
                    let
                      val bj = Vector.sub (b, j)
                      val prod = GaloisRing.mul (gr, ai, bj)
                      val cur = Array.sub (arr, i + j)
                    in
                      Array.update (arr, i + j, GaloisRing.add (gr, cur, prod));
                      inner (j + 1)
                    end
              in
                if not (GaloisRing.isZero ai) then inner 0 else ();
                outer (i + 1)
              end
          val () = outer 0
        in
          trimKisin (uPrec, Vector.tabulate (len, fn i => Array.sub (arr, i)))
        end
    end

  fun kisinPow (r : kisin_ring, a : kisin_series, e : int) : kisin_series =
    if e <= 0 then kisinOne r
    else
      let
        fun go (base, k, acc) =
          let
            val acc' = if k mod 2 = 1 then kisinMul (r, acc, base) else acc
            val k' = k div 2
          in
            if k' = 0 then acc'
            else go (kisinMul (r, base, base), k', acc')
          end
      in
        go (a, e, kisinOne r)
      end

  fun kisinFrobenius (r : kisin_ring, s : kisin_series) : kisin_series =
    let
      val gr = #coeffRing r
      val p = #p r
      val uPrec = #uPrec r
      val uPrecInf = IntInf.fromInt uPrec
      val len = Vector.length s
    in
      if len = 0 then kisinZero ()
      else
        let
          val arr = Array.array (uPrec, GaloisRing.zero gr)
          fun go i =
            if i >= len then ()
            else
              let val degInf = IntInf.* (IntInf.fromInt i, p)
              in
                if IntInf.>= (degInf, uPrecInf) then ()
                else
                  let
                    val ci = Vector.sub (s, i)
                    val deg = IntInf.toInt degInf
                  in
                    if not (GaloisRing.isZero ci) then
                      Array.update (arr, deg, GaloisRing.frobenius (gr, ci, 1))
                    else ();
                    go (i + 1)
                  end
              end
          val () = go 0
        in
          trimKisin (uPrec, Vector.tabulate (uPrec, fn i => Array.sub (arr, i)))
        end
    end

  fun makeKisinRing {localField : LocalField.field, pPrec : int, uPrec : int} : kisin_ring =
    let
      val () =
        if pPrec < 1 orelse uPrec < 1 then
          MathError.raiseError (MathError.Precision, "ModPGalRep.makeKisinRing",
            "pPrec and uPrec must be >= 1")
        else ()
      val tower = LocalField.tower localField
      val p = LocalField.prime localField
      val f = LocalField.inertiaDeg localField
      val e = LocalField.ramIndex localField
      val unram = PadicExt.unramSubfield tower
      val uPoly = PadicExt.unramPoly tower
      val uModVec = Vector.tabulate (f + 1, fn i => IntPoly.coeff (uPoly, i))
      val coeffRing = GaloisRing.fromPoly (p, pPrec, uModVec)
      val resField = GaloisRing.residueField coeffRing
      val eisenPadic = PadicExt.eisensteinPoly tower

      fun convertCoeff (x : PadicExt.elt) : GaloisRing.elt =
        if PadicExt.isZero x then GaloisRing.zero coeffRing
        else
          let
            val v = PadicExt.valuation x
          in
            if v >= pPrec then GaloisRing.zero coeffRing
            else if v < 0 then
              MathError.raiseError (MathError.Domain, "ModPGalRep.makeKisinRing",
                "Eisenstein polynomial coefficient is not integral")
            else
              let
                val rp = PadicExt.relPrec x
                val unitMat = PadicExt.toUnitCoeffs (unram, x)
                val row0 = Vector.sub (unitMat, 0)
                val pv = powInf (p, v)
                val needRp = pPrec - v
                val modRp = if rp < needRp then SOME (powInf (p, rp)) else NONE
                val cs =
                  Vector.map (fn c =>
                    let
                      val cLifted =
                        case modRp of
                          NONE => c
                        | SOME m =>
                            if IntInf.> (IntInf.* (twoI, c), m) then IntInf.- (c, m)
                            else c
                    in
                      IntInf.* (cLifted, pv)
                    end) row0
              in
                GaloisRing.fromCoeffs (coeffRing, cs)
              end
          end

      val eisenFull = Vector.map convertCoeff eisenPadic
      val eisenTrunc = trimKisin (uPrec, eisenFull)
    in
      {
        p = p,
        f = f,
        e = e,
        pPrec = pPrec,
        uPrec = uPrec,
        coeffRing = coeffRing,
        resField = resField,
        eisenFull = eisenFull,
        eisenTrunc = eisenTrunc
      }
    end

  fun makeUnramifiedKisinRing {prime : IntInf.int, inertiaDeg : int, pPrec : int, uPrec : int}
      : kisin_ring =
    let
      val () = checkPrime ("ModPGalRep.makeUnramifiedKisinRing", prime)
      val () =
        if inertiaDeg < 1 then
          MathError.raiseError (MathError.Domain, "ModPGalRep.makeUnramifiedKisinRing",
            "inertiaDeg must be >= 1")
        else if pPrec < 1 orelse uPrec < 1 then
          MathError.raiseError (MathError.Precision, "ModPGalRep.makeUnramifiedKisinRing",
            "pPrec and uPrec must be >= 1")
        else ()
      val coeffRing = GaloisRing.init (prime, pPrec, inertiaDeg)
      val resField = GaloisRing.residueField coeffRing
      val eisenFull = Vector.fromList [GaloisRing.ofInt (coeffRing, prime), GaloisRing.one coeffRing]
      val eisenTrunc = trimKisin (uPrec, eisenFull)
    in
      {
        p = prime,
        f = inertiaDeg,
        e = 1,
        pPrec = pPrec,
        uPrec = uPrec,
        coeffRing = coeffRing,
        resField = resField,
        eisenFull = eisenFull,
        eisenTrunc = eisenTrunc
      }
    end

  fun kisinPrime (r : kisin_ring) = #p r
  fun kisinInertiaDeg (r : kisin_ring) = #f r
  fun kisinRamIndex (r : kisin_ring) = #e r
  fun kisinCoeffRing (r : kisin_ring) = #coeffRing r
  fun kisinResidueField (r : kisin_ring) = #resField r
  fun kisinEisenstein (r : kisin_ring) = #eisenTrunc r

  (* ---- Matrix helpers over GaloisRing, kisin_ring, and PowerSeries ---- *)

  fun checkSquareMat (oper : string, rank : int, m : 'a MatCtx.mat) : unit =
    if rank < 0 then
      MathError.raiseError (MathError.Domain, oper, "rank must be >= 0")
    else if Vector.length m <> rank orelse
            not (Vector.all (fn row => Vector.length row = rank) m) then
      MathError.raiseError (MathError.DimensionMismatch, oper,
        "matrix dimensions do not match rank")
    else ()

  fun kisinMatId (r : kisin_ring, d : int) : kisin_series MatCtx.mat =
    let
      val z = kisinZero ()
      val o1 = kisinOne r
    in
      Vector.tabulate (d, fn i => Vector.tabulate (d, fn j => if i = j then o1 else z))
    end

  fun kisinMatMul (r : kisin_ring, a : kisin_series MatCtx.mat, b : kisin_series MatCtx.mat)
      : kisin_series MatCtx.mat =
    let
      val d = Vector.length a
    in
      Vector.tabulate (d, fn i =>
        Vector.tabulate (d, fn j =>
          let
            fun dot (k, acc) =
              if k >= d then acc
              else
                let
                  val aik = Vector.sub (Vector.sub (a, i), k)
                  val bkj = Vector.sub (Vector.sub (b, k), j)
                in
                  if Vector.length aik = 0 orelse Vector.length bkj = 0 then dot (k + 1, acc)
                  else dot (k + 1, kisinAdd (r, acc, kisinMul (r, aik, bkj)))
                end
          in
            dot (0, kisinZero ())
          end))
    end

  fun kisinMatSub (r : kisin_ring, a : kisin_series MatCtx.mat, b : kisin_series MatCtx.mat)
      : kisin_series MatCtx.mat =
    let val d = Vector.length a
    in
      Vector.tabulate (d, fn i =>
        Vector.tabulate (d, fn j =>
          kisinSub (r, Vector.sub (Vector.sub (a, i), j), Vector.sub (Vector.sub (b, i), j))))
    end

  fun kisinMatEqual (a : kisin_series MatCtx.mat, b : kisin_series MatCtx.mat) : bool =
    let val d = Vector.length a
    in
      d = Vector.length b andalso
      let
        fun rowEq i =
          if i >= d then true
          else
            let
              val ra = Vector.sub (a, i)
              val rb = Vector.sub (b, i)
              fun colEq j =
                if j >= d then true
                else kisinEqual (Vector.sub (ra, j), Vector.sub (rb, j)) andalso colEq (j + 1)
            in
              Vector.length ra = d andalso Vector.length rb = d andalso colEq 0 andalso rowEq (i + 1)
            end
      in
        rowEq 0
      end
    end

  fun grMatMul (gr : GaloisRing.ring, a : GaloisRing.elt MatCtx.mat, b : GaloisRing.elt MatCtx.mat)
      : GaloisRing.elt MatCtx.mat =
    let val d = Vector.length a
    in
      Vector.tabulate (d, fn i =>
        Vector.tabulate (d, fn j =>
          let
            fun dot (k, acc) =
              if k >= d then acc
              else
                dot (k + 1, GaloisRing.add (gr, acc,
                  GaloisRing.mul (gr, Vector.sub (Vector.sub (a, i), k),
                                      Vector.sub (Vector.sub (b, k), j))))
          in
            dot (0, GaloisRing.zero gr)
          end))
    end

  fun grMatSub (gr : GaloisRing.ring, a : GaloisRing.elt MatCtx.mat, b : GaloisRing.elt MatCtx.mat)
      : GaloisRing.elt MatCtx.mat =
    let val d = Vector.length a
    in
      Vector.tabulate (d, fn i =>
        Vector.tabulate (d, fn j =>
          GaloisRing.sub (gr, Vector.sub (Vector.sub (a, i), j), Vector.sub (Vector.sub (b, i), j))))
    end

  fun grMatId (gr : GaloisRing.ring, d : int) : GaloisRing.elt MatCtx.mat =
    let
      val z = GaloisRing.zero gr
      val o1 = GaloisRing.one gr
    in
      Vector.tabulate (d, fn i => Vector.tabulate (d, fn j => if i = j then o1 else z))
    end

  fun grMatTwoId (gr : GaloisRing.ring, d : int) : GaloisRing.elt MatCtx.mat =
    let
      val z = GaloisRing.zero gr
      val two = GaloisRing.ofInt (gr, twoI)
    in
      Vector.tabulate (d, fn i => Vector.tabulate (d, fn j => if i = j then two else z))
    end

  (* Invert `P` in `M_d(W(k)/(p^pPrec))` via quadratic Hensel lifting from `GL_d(k)`. *)
  fun grMatInvOpt (gr : GaloisRing.ring, pPrec : int, a : GaloisRing.elt MatCtx.mat)
      : GaloisRing.elt MatCtx.mat option =
    let
      val d = Vector.length a
    in
      if d = 0 then SOME a
      else
        let
          val ff = GaloisRing.residueField gr
          val ffCtx = FiniteField.fieldCtx ff
          val aModP =
            Vector.map (fn row =>
              Vector.map (fn x => GaloisRing.reduceToResidue (gr, x)) row) a
        in
          case MatCtx.invOpt ffCtx aModP of
            NONE => NONE
          | SOME invFp =>
              let
                val q0 =
                  Vector.map (fn row =>
                    Vector.map (fn x => liftFpToGr (gr, ff, x)) row) invFp
                val twoId = grMatTwoId (gr, d)
                fun lift (q, prec) =
                  if prec >= pPrec then q
                  else
                    let
                      val aq = grMatMul (gr, a, q)
                      val diff = grMatSub (gr, twoId, aq)
                      val qNext = grMatMul (gr, q, diff)
                    in
                      lift (qNext, prec * 2)
                    end
              in
                SOME (lift (q0, 1))
              end
        end
    end

  (* Invert `P` in `M_d(W(k)[[u]] / (p^pPrec, u^uPrec))` via two-stage Newton lifting. *)
  fun kisinMatInvOpt (r : kisin_ring, pMat : kisin_series MatCtx.mat)
      : kisin_series MatCtx.mat option =
    let
      val d = Vector.length pMat
    in
      if d = 0 then SOME pMat
      else
        let
          val gr = #coeffRing r
          val p0 =
            Vector.map (fn row =>
              Vector.map (fn s => kisinCoeff (r, s, 0)) row) pMat
        in
          case grMatInvOpt (gr, #pPrec r, p0) of
            NONE => NONE
          | SOME inv0 =>
              let
                val w0 =
                  Vector.map (fn row =>
                    Vector.map (fn c => kisinFromCoeffs (r, Vector.fromList [c])) row) inv0
                val twoS = kisinFromCoeffs (r, Vector.fromList [GaloisRing.ofInt (gr, twoI)])
                val twoId =
                  Vector.tabulate (d, fn i =>
                    Vector.tabulate (d, fn j => if i = j then twoS else kisinZero ()))
                fun lift (w, prec) =
                  if prec >= #uPrec r then w
                  else
                    let
                      val pw = kisinMatMul (r, pMat, w)
                      val diff = kisinMatSub (r, twoId, pw)
                      val wNext = kisinMatMul (r, w, diff)
                    in
                      lift (wNext, prec * 2)
                    end
              in
                SOME (lift (w0, 1))
              end
        end
    end

  (* ---- Valuation-pivoted linear algebra & Berkowitz charpoly over k((u)) ---- *)

  fun psIsZero (s : FiniteField.elt PowerSeries.ser) : bool =
    PowerSeries.relPrec s = 0

  fun psValOpt (s : FiniteField.elt PowerSeries.ser) : int option =
    if PowerSeries.relPrec s = 0 then NONE
    else SOME (PowerSeries.valuation s)

  fun psOne (ffCtx : FiniteField.elt RingCtx.field_ctx, uPrec : int)
      : FiniteField.elt PowerSeries.ser =
    PowerSeries.fromPoly (#ring ffCtx) (Vector.fromList [#one (#ring ffCtx)], uPrec)

  fun psZero (uPrec : int) : FiniteField.elt PowerSeries.ser =
    PowerSeries.zero uPrec

  fun psMatMul (ffCtx : FiniteField.elt RingCtx.field_ctx,
                uPrec : int,
                a : FiniteField.elt PowerSeries.ser MatCtx.mat,
                b : FiniteField.elt PowerSeries.ser MatCtx.mat)
      : FiniteField.elt PowerSeries.ser MatCtx.mat =
    let
      val r = #ring ffCtx
      val m = Vector.length a
    in
      if m = 0 then a
      else
        let
          val k = Vector.length (Vector.sub (a, 0))
          val n = if Vector.length b = 0 then 0 else Vector.length (Vector.sub (b, 0))
        in
          Vector.tabulate (m, fn i =>
            Vector.tabulate (n, fn j =>
              let
                fun dot (t, acc) =
                  if t >= k then acc
                  else
                    let
                      val aij = Vector.sub (Vector.sub (a, i), t)
                      val btj = Vector.sub (Vector.sub (b, t), j)
                    in
                      if psIsZero aij orelse psIsZero btj then dot (t + 1, acc)
                      else dot (t + 1, PowerSeries.add r (acc, PowerSeries.mul r (aij, btj)))
                    end
              in
                dot (0, psZero uPrec)
              end))
        end
    end

  (* Invert `d x d` matrix over `k((u))` using minimum-valuation pivoting to
     avoid unnecessary precision loss. *)
  fun psMatInvOpt (ffCtx : FiniteField.elt RingCtx.field_ctx,
                   uPrec : int,
                   mat : FiniteField.elt PowerSeries.ser MatCtx.mat)
      : FiniteField.elt PowerSeries.ser MatCtx.mat option =
    let
      val d = Vector.length mat
      val r = #ring ffCtx
    in
      if d = 0 then SOME mat
      else
        let
          val zS = psZero uPrec
          val oneS = psOne (ffCtx, uPrec)
          val aug =
            Array.tabulate (d, fn i =>
              Array.tabulate (2 * d, fn j =>
                if j < d then Vector.sub (Vector.sub (mat, i), j)
                else if j - d = i then oneS
                else zS))

          fun findPivot (col : int) : int option =
            let
              fun go (row, bestOpt) =
                if row >= d then Option.map #1 bestOpt
                else
                  let val entry = Array.sub (Array.sub (aug, row), col)
                  in
                    case psValOpt entry of
                      NONE => go (row + 1, bestOpt)
                    | SOME v =>
                        (case bestOpt of
                           NONE => go (row + 1, SOME (row, v))
                         | SOME (_, bv) =>
                             if v < bv then go (row + 1, SOME (row, v))
                             else go (row + 1, bestOpt))
                  end
            in
              go (col, NONE)
            end

          fun swapRows (r1, r2) =
            if r1 = r2 then ()
            else
              let
                val tmp = Array.sub (aug, r1)
              in
                Array.update (aug, r1, Array.sub (aug, r2));
                Array.update (aug, r2, tmp)
              end

          fun elim col =
            if col >= d then true
            else
              case findPivot col of
                NONE => false
              | SOME pivRow =>
                  let
                    val () = swapRows (col, pivRow)
                    val pivRowArr = Array.sub (aug, col)
                    val pivVal = Array.sub (pivRowArr, col)
                    val pivInv = PowerSeries.inv ffCtx pivVal
                    fun scaleRow j =
                      if j >= 2 * d then ()
                      else
                        (Array.update (pivRowArr, j,
                           PowerSeries.mul r (Array.sub (pivRowArr, j), pivInv));
                         scaleRow (j + 1))
                    val () = scaleRow col
                    fun elimRow row =
                      if row >= d then ()
                      else if row = col then elimRow (row + 1)
                      else
                        let
                          val rowArr = Array.sub (aug, row)
                          val fac = Array.sub (rowArr, col)
                        in
                          if psIsZero fac then elimRow (row + 1)
                          else
                            let
                              fun subCols j =
                                if j >= 2 * d then ()
                                else
                                  let
                                    val v =
                                      PowerSeries.sub r (
                                        Array.sub (rowArr, j),
                                        PowerSeries.mul r (fac, Array.sub (pivRowArr, j)))
                                  in
                                    Array.update (rowArr, j, v);
                                    subCols (j + 1)
                                  end
                            in
                              subCols col;
                              elimRow (row + 1)
                            end
                        end
                    val () = elimRow 0
                  in
                    elim (col + 1)
                  end
        in
          if elim 0 then
            SOME (Vector.tabulate (d, fn i =>
              let val rowArr = Array.sub (aug, i)
              in Vector.tabulate (d, fn j => Array.sub (rowArr, d + j)) end))
          else NONE
        end
    end

  (* Division-free Berkowitz algorithm for `Q(T) = det(I - T * A)` (ascending in `T`)
     over `k((u))`: zero divisions, zero precision loss, works in all characteristics. *)
  fun psRevCharPoly (ffCtx : FiniteField.elt RingCtx.field_ctx,
                     uPrec : int,
                     mat : FiniteField.elt PowerSeries.ser MatCtx.mat)
      : FiniteField.elt PowerSeries.ser vector =
    let
      val r = #ring ffCtx
      val zS = psZero uPrec
      val oneS = psOne (ffCtx, uPrec)
      val d = Vector.length mat

      fun addS (a, b) = PowerSeries.add r (a, b)
      fun negS a = PowerSeries.neg r a
      fun mulS (a, b) = PowerSeries.mul r (a, b)

      (* Apply `(n+1) x n` lower-triangular Toeplitz matrix with first column `tCol` to `v`. *)
      fun applyToeplitz (tCol : FiniteField.elt PowerSeries.ser vector,
                         v : FiniteField.elt PowerSeries.ser vector)
          : FiniteField.elt PowerSeries.ser vector =
        let
          val n = Vector.length v
          val m = Vector.length tCol (* = n + 1 *)
        in
          Vector.tabulate (m, fn i =>
            let
              val hi = Int.min (i, n - 1)
              fun sumJ (j, acc) =
                if j > hi then acc
                else sumJ (j + 1, addS (acc, mulS (Vector.sub (tCol, i - j), Vector.sub (v, j))))
            in
              sumJ (0, zS)
            end)
        end

      fun berkowitz (subMat : FiniteField.elt PowerSeries.ser MatCtx.mat)
          : FiniteField.elt PowerSeries.ser vector =
        let
          val n = Vector.length subMat
        in
          if n = 0 then Vector.fromList [oneS]
          else if n = 1 then
            Vector.fromList [oneS, negS (Vector.sub (Vector.sub (subMat, 0), 0))]
          else
            let
              val a00 = Vector.sub (Vector.sub (subMat, 0), 0)
              val rVec = Vector.tabulate (n - 1, fn j => Vector.sub (Vector.sub (subMat, 0), j + 1))
              val cVec = Vector.tabulate (n - 1, fn i => Vector.sub (Vector.sub (subMat, i + 1), 0))
              val mSub =
                Vector.tabulate (n - 1, fn i =>
                  Vector.tabulate (n - 1, fn j =>
                    Vector.sub (Vector.sub (subMat, i + 1), j + 1)))

              fun dotRC (rv, cv) =
                let
                  fun go (i, acc) =
                    if i >= n - 1 then acc
                    else go (i + 1, addS (acc, mulS (Vector.sub (rv, i), Vector.sub (cv, i))))
                in
                  go (0, zS)
                end

              fun matVecMul (mMat, cv) =
                Vector.tabulate (n - 1, fn i =>
                  let val row = Vector.sub (mMat, i)
                  in
                    let
                      fun go (j, acc) =
                        if j >= n - 1 then acc
                        else go (j + 1, addS (acc, mulS (Vector.sub (row, j), Vector.sub (cv, j))))
                    in
                      go (0, zS)
                    end
                  end)

              (* Build Toeplitz first column: [1, -a00, -(R*C), -(R*M*C), ..., -(R*M^(n-2)*C)] *)
              fun buildCol (k, curC, accRev) =
                if k > n then Vector.fromList (List.rev accRev)
                else
                  let
                    val term = negS (dotRC (rVec, curC))
                    val nextC = if k < n then matVecMul (mSub, curC) else curC
                  in
                    buildCol (k + 1, nextC, term :: accRev)
                  end
              val tCol = buildCol (2, cVec, [negS a00, oneS])
              val pM = berkowitz mSub
            in
              applyToeplitz (tCol, pM)
            end
        end
    in
      if d = 0 then Vector.fromList [oneS] else berkowitz mat
    end

  (* ---- Breuil-Kisin height validation and conversion ---- *)

  fun kisinToPowerSeries (r : kisin_ring, s : kisin_series) : FiniteField.elt PowerSeries.ser =
    let
      val gr = #coeffRing r
      val ff = #resField r
      val ffRing = #ring (FiniteField.fieldCtx ff)
      val uPrec = #uPrec r
      val cs =
        Vector.tabulate (uPrec, fn i =>
          if i < Vector.length s then GaloisRing.reduceToResidue (gr, Vector.sub (s, i))
          else FiniteField.zero ff)
    in
      PowerSeries.fromCoeffs ffRing {valuation = 0, coeffs = cs}
    end

  fun powerSeriesToKisin (r : kisin_ring, s : FiniteField.elt PowerSeries.ser) : kisin_series =
    let
      val gr = #coeffRing r
      val ff = #resField r
      val ffRing = #ring (FiniteField.fieldCtx ff)
      val uPrec = #uPrec r
      val valn = PowerSeries.valuation s
      val rp = PowerSeries.relPrec s
      val absP = valn + rp
      val lim = Int.min (uPrec, absP)
      val cs =
        Vector.tabulate (Int.max (0, lim), fn i =>
          if i < valn orelse rp = 0 then GaloisRing.zero gr
          else liftFpToGr (gr, ff, PowerSeries.coeff ffRing (s, i)))
    in
      trimKisin (uPrec, cs)
    end

  (* Validate finite `E(u)`-height `<= h`: `E(u)^h * Phi^{-1} in M_d(W(k)[[u]])`
     via mod-`p` Laurent inversion plus `p`-adic Hensel lifting up to `pPrec`. *)
  fun validateKisinHeight (oper : string, r : kisin_ring, rank : int, height : int,
                           frobMat : kisin_series MatCtx.mat) : unit =
    let
      val () = checkSquareMat (oper, rank, frobMat)
      val () =
        if height < 0 then
          MathError.raiseError (MathError.Domain, oper, "E(u)-height must be >= 0")
        else ()
    in
      if rank = 0 then ()
      else
        let
          val ff = #resField r
          val ffCtx = FiniteField.fieldCtx ff
          val ffRing = #ring ffCtx
          val gr = #coeffRing r
          val p = #p r
          val e = #e r
          val pPrec = #pPrec r
          val uPrec = #uPrec r
          val eh = e * height

          val phiBar =
            Vector.map (fn row =>
              Vector.map (fn s => kisinToPowerSeries (r, s)) row) frobMat

          val phiBarInv =
            case psMatInvOpt (ffCtx, uPrec, phiBar) of
              NONE =>
                MathError.raiseError (MathError.Domain, oper,
                  "Frobenius matrix is singular over k((u))")
            | SOME invM => invM

          (* Check every entry of `u^(e*h) * Phi_bar^{-1}` has `u`-valuation >= 0. *)
          val minInvVal =
            Vector.foldl (fn (row, acc) =>
              Vector.foldl (fn (s, a) =>
                case psValOpt s of
                  NONE => a
                | SOME v => Int.min (v, a)) acc row) 0 phiBarInv

          val () =
            if minInvVal + eh < 0 then
              MathError.raiseError (MathError.Domain, oper,
                "Frobenius matrix exceeds declared E(u)-height bound")
            else ()
        in
          if pPrec <= 1 then ()
          else
            let
              (* Compute `Psi_bar = u^(e*h) * Phi_bar^{-1}` in `M_d(k[[u]])` and lift
                 modulo `p^2, ..., p^pPrec` to verify `E(u)^h * I = Phi * Psi` over `W(k)[[u]]`. *)
              val shiftSer = PowerSeries.fromCoeffs ffRing {
                valuation = eh,
                coeffs = Vector.tabulate (Int.max (1, uPrec), fn i =>
                  if i = 0 then FiniteField.one ff else FiniteField.zero ff)
              }
              val psiBar =
                Vector.map (fn row =>
                  Vector.map (fn s => PowerSeries.mul ffRing (shiftSer, s)) row) phiBarInv
              val psi1 =
                Vector.map (fn row =>
                  Vector.map (fn s => powerSeriesToKisin (r, s)) row) psiBar

              val ehPoly = kisinPow (r, #eisenTrunc r, height)
              val ehId =
                Vector.tabulate (rank, fn i =>
                  Vector.tabulate (rank, fn j => if i = j then ehPoly else kisinZero ()))

              (* Pole depth of `Phi_bar^{-1}` determines trustworthy `u`-precision at each lift step *)
              val poleDepth = Int.max (0, ~minInvVal)

              fun divByPmModP (pm : IntInf.int, lim : int, s : kisin_series) : FiniteField.elt PowerSeries.ser =
                let
                  val cs =
                    Vector.tabulate (Int.max (1, lim), fn i =>
                      if i >= lim orelse i >= Vector.length s then FiniteField.zero ff
                      else
                        let
                          val c = Vector.sub (s, i)
                          val coeffs = GaloisRing.toCoeffs (gr, c)
                          val qCoeffs =
                            Vector.map (fn z =>
                              let val (q, rem) = IntInf.quotRem (z, pm)
                              in
                                if rem <> zeroI then
                                  MathError.raiseError (MathError.Domain, oper,
                                    "E(u)-height divisibility failed modulo p^m")
                                else IntInf.mod (q, p)
                              end) coeffs
                        in
                          FiniteField.fromCoeffs (ff, qCoeffs)
                        end)
                in
                  if lim <= 0 then PowerSeries.zero 0
                  else PowerSeries.fromCoeffs ffRing {valuation = 0, coeffs = cs}
                end

              fun addScaled (psi : kisin_series MatCtx.mat, pm : IntInf.int,
                             delta : kisin_series MatCtx.mat) : kisin_series MatCtx.mat =
                let
                  val pmGr = GaloisRing.ofInt (gr, pm)
                  val pmSer = kisinFromCoeffs (r, Vector.fromList [pmGr])
                in
                  Vector.tabulate (rank, fn i =>
                    Vector.tabulate (rank, fn j =>
                      kisinAdd (r,
                        Vector.sub (Vector.sub (psi, i), j),
                        kisinMul (r, pmSer, Vector.sub (Vector.sub (delta, i), j)))))
                end

              fun henselLoop (m : int, psi : kisin_series MatCtx.mat) : unit =
                let
                  val curCheckPrec = Int.max (0, uPrec - m * poleDepth)
                in
                  if m >= pPrec orelse curCheckPrec <= 0 then ()
                  else
                    let
                      val pm = powInf (p, m)
                      val remMat = kisinMatSub (r, ehId, kisinMatMul (r, frobMat, psi))
                      val rBar =
                        Vector.map (fn row =>
                          Vector.map (fn s => divByPmModP (pm, curCheckPrec, s)) row) remMat
                      val deltaBar = psMatMul (ffCtx, uPrec, phiBarInv, rBar)
                      (* Every entry of `deltaBar = Phi_bar^{-1} * R_bar` must have u-val >= 0 *)
                      val hasPole =
                        Vector.exists (fn row =>
                          Vector.exists (fn s =>
                            case psValOpt s of
                              NONE => false
                            | SOME v => v < 0) row) deltaBar
                    in
                      if hasPole then
                        MathError.raiseError (MathError.Domain, oper,
                          "E(u)^height * Phi^{-1} does not lie in M_d(W(k)[[u]])")
                      else
                        let
                          val deltaLift =
                            Vector.map (fn row =>
                              Vector.map (fn s => powerSeriesToKisin (r, s)) row) deltaBar
                        in
                          henselLoop (m + 1, addScaled (psi, pm, deltaLift))
                        end
                    end
                end
            in
              henselLoop (1, psi1)
            end
        end
    end

  fun makeBkModule {ring : kisin_ring, rank : int, height : int,
                    frobMat : kisin_series MatCtx.mat} : bk_module =
    let
      val () = validateKisinHeight ("ModPGalRep.makeBkModule", ring, rank, height, frobMat)
    in
      {ring = ring, rank = rank, height = height, frobMat = frobMat}
    end

  fun bkRing (m : bk_module) = #ring m
  fun bkRank (m : bk_module) = #rank m
  fun bkHeight (m : bk_module) = #height m
  fun bkFrobMatrix (m : bk_module) = #frobMat m

  fun bkChangeBasis (m : bk_module, pMat : kisin_series MatCtx.mat) : bk_module =
    let
      val r = #ring m
      val d = #rank m
      val () = checkSquareMat ("ModPGalRep.bkChangeBasis", d, pMat)
      val () =
        case kisinMatInvOpt (r, pMat) of
          NONE =>
            MathError.raiseError (MathError.Singular, "ModPGalRep.bkChangeBasis",
              "basis change matrix is not invertible over kisin_ring")
        | SOME _ => ()
      val phiP =
        Vector.map (fn row => Vector.map (fn s => kisinFrobenius (r, s)) row) pMat
      val phiPInv =
        case kisinMatInvOpt (r, phiP) of
          NONE =>
            MathError.raiseError (MathError.Singular, "ModPGalRep.bkChangeBasis",
              "phi(P) is not invertible over kisin_ring")
        | SOME invM => invM
      val newPhi = kisinMatMul (r, kisinMatMul (r, pMat, #frobMat m), phiPInv)
    in
      {ring = r, rank = d, height = #height m, frobMat = newPhi}
    end

  (* ---- Etale phi-modules over k((u)) ---- *)

  fun makeEtalePhiModule {residueField : FiniteField.field, uPrec : int, rank : int,
                          frobMat : FiniteField.elt PowerSeries.ser MatCtx.mat} : phi_module =
    let
      val () =
        if uPrec < 1 then
          MathError.raiseError (MathError.Precision, "ModPGalRep.makeEtalePhiModule",
            "uPrec must be >= 1")
        else ()
      val () = checkSquareMat ("ModPGalRep.makeEtalePhiModule", rank, frobMat)
      val ffCtx = FiniteField.fieldCtx residueField
      val () =
        if rank = 0 then ()
        else
          case psMatInvOpt (ffCtx, uPrec, frobMat) of
            NONE =>
              MathError.raiseError (MathError.Singular, "ModPGalRep.makeEtalePhiModule",
                "Frobenius matrix is not invertible over k((u))")
          | SOME _ => ()
    in
      {resField = residueField, uPrec = uPrec, rank = rank, frobMat = frobMat}
    end

  fun bkToEtalePhiModule (m : bk_module) : phi_module =
    let
      val r = #ring m
      val ff = #resField r
      val uPrec = #uPrec r
      val phiBar =
        Vector.map (fn row =>
          Vector.map (fn s => kisinToPowerSeries (r, s)) row) (#frobMat m)
    in
      makeEtalePhiModule {
        residueField = ff,
        uPrec = uPrec,
        rank = #rank m,
        frobMat = phiBar
      }
    end

  fun phiRank (m : phi_module) = #rank m
  fun phiResidueField (m : phi_module) = #resField m
  fun phiFrobMatrix (m : phi_module) = #frobMat m

  fun phiDirectSum (m1 : phi_module, m2 : phi_module) : phi_module =
    let
      val () =
        if not (equalFiniteFields (#resField m1, #resField m2)) then
          MathError.raiseError (MathError.RingMismatch, "ModPGalRep.phiDirectSum",
            "etale phi-modules must share the same residue field")
        else ()
      val d1 = #rank m1
      val d2 = #rank m2
      val uPrec = Int.min (#uPrec m1, #uPrec m2)
      val zS = psZero uPrec
      val mat1 = #frobMat m1
      val mat2 = #frobMat m2
      val mat =
        Vector.tabulate (d1 + d2, fn i =>
          Vector.tabulate (d1 + d2, fn j =>
            if i < d1 andalso j < d1 then Vector.sub (Vector.sub (mat1, i), j)
            else if i >= d1 andalso j >= d1 then Vector.sub (Vector.sub (mat2, i - d1), j - d1)
            else zS))
    in
      {resField = #resField m1, uPrec = uPrec, rank = d1 + d2, frobMat = mat}
    end

  fun phiTensor (m1 : phi_module, m2 : phi_module) : phi_module =
    let
      val () =
        if not (equalFiniteFields (#resField m1, #resField m2)) then
          MathError.raiseError (MathError.RingMismatch, "ModPGalRep.phiTensor",
            "etale phi-modules must share the same residue field")
        else ()
      val ffRing = #ring (FiniteField.fieldCtx (#resField m1))
      val d1 = #rank m1
      val d2 = #rank m2
      val uPrec = Int.min (#uPrec m1, #uPrec m2)
      val mat1 = #frobMat m1
      val mat2 = #frobMat m2
      val mat =
        Vector.tabulate (d1 * d2, fn i =>
          let val i1 = i div d2 val i2 = i mod d2
          in
            Vector.tabulate (d1 * d2, fn j =>
              let val j1 = j div d2 val j2 = j mod d2
              in
                PowerSeries.mul ffRing (
                  Vector.sub (Vector.sub (mat1, i1), j1),
                  Vector.sub (Vector.sub (mat2, i2), j2))
              end)
          end)
    in
      {resField = #resField m1, uPrec = uPrec, rank = d1 * d2, frobMat = mat}
    end

  fun phiDual (m : phi_module) : phi_module =
    let
      val d = #rank m
      val ffCtx = FiniteField.fieldCtx (#resField m)
      val invMat =
        case psMatInvOpt (ffCtx, #uPrec m, #frobMat m) of
          NONE =>
            MathError.raiseError (MathError.Singular, "ModPGalRep.phiDual",
              "Frobenius matrix is singular")
        | SOME invM => invM
      val dualMat =
        Vector.tabulate (d, fn i =>
          Vector.tabulate (d, fn j => Vector.sub (Vector.sub (invMat, j), i)))
    in
      {resField = #resField m, uPrec = #uPrec m, rank = d, frobMat = dualMat}
    end

  (* Newton slopes of `Q(T) = det(I - T * Phi)` via `NewtonPoly.fromUnivarValuations`. *)
  fun phiNewtonSlopes (m : phi_module) : (Rational.t * int) list =
    let
      val d = #rank m
    in
      if d = 0 then []
      else
        let
          val ffCtx = FiniteField.fieldCtx (#resField m)
          val revChar = psRevCharPoly (ffCtx, #uPrec m, #frobMat m)
          fun collect (i, acc) =
            if i > d then List.rev acc
            else
              let val ci = Vector.sub (revChar, i)
              in
                case psValOpt ci of
                  NONE => collect (i + 1, acc)
                | SOME v => collect (i + 1, (i, Rational.fromInt v) :: acc)
              end
          val pts = collect (0, [])
          val poly = NewtonPoly.fromUnivarValuations pts
          val faces = NewtonPoly.faces poly
        in
          List.map (fn face =>
            let
              val dx = Rational.- (#1 (#right face), #1 (#left face))
              val mult = IntInf.toInt (Rational.num dx)
            in
              (#slope face, mult)
            end) faces
        end
    end

  (* ---- Wach modules over W(k)[[pi]] ---- *)

  (* Build the cyclotomic Eisenstein polynomial `q(pi) = ((1 + pi)^p - 1) / pi` truncated to `uPrec`. *)
  fun cyclotomicQTrunc (gr : GaloisRing.ring, p : IntInf.int, uPrec : int) : GaloisRing.elt vector =
    let
      val len =
        if IntInf.<= (p, IntInf.fromInt uPrec) then IntInf.toInt p
        else uPrec
    in
      Vector.tabulate (len, fn j => GaloisRing.ofInt (gr, Comb.binomial (p, j + 1)))
    end

  (* Build `(1 + pi)^exp - 1 mod pi^uPrec` in `kisin_ring` via binary exponentiation. *)
  fun onePlusPiPowMinusOne (r : kisin_ring, exp : IntInf.int) : kisin_series =
    let
      val gr = #coeffRing r
      val onePlusPi = kisinFromCoeffs (r, Vector.fromList [GaloisRing.one gr, GaloisRing.one gr])
      fun powSeries (base, e, acc) =
        if e <= zeroI then acc
        else
          let
            val acc' = if IntInf.andb (e, oneI) <> zeroI then kisinMul (r, acc, base) else acc
            val e' = IntInf.~>> (e, 0w1)
          in
            if e' = zeroI then acc'
            else powSeries (kisinMul (r, base, base), e', acc')
          end
      val pwr = powSeries (onePlusPi, exp, kisinOne r)
    in
      kisinSub (r, pwr, kisinOne r)
    end

  (* Substitute `pi |-> target` (where `target` has zero constant term) into `s`,
     optionally applying Witt Frobenius `phi_W` to coefficients. *)
  fun substKisinSeries (r : kisin_ring, applyFrobW : bool,
                        target : kisin_series, s : kisin_series) : kisin_series =
    let
      val gr = #coeffRing r
      val len = Vector.length s
    in
      if len = 0 then kisinZero ()
      else
        let
          fun horner (i, acc) =
            if i < 0 then acc
            else
              let
                val ci = Vector.sub (s, i)
                val cMap = if applyFrobW then GaloisRing.frobenius (gr, ci, 1) else ci
                val cSer = kisinFromCoeffs (r, Vector.fromList [cMap])
              in
                horner (i - 1, kisinAdd (r, kisinMul (r, acc, target), cSer))
              end
        in
          horner (len - 1, kisinZero ())
        end
    end

  fun wachGammaExp (p : IntInf.int) : IntInf.int =
    if p = twoI then IntInf.fromInt 5 else IntInf.+ (oneI, p)

  fun verifyWachCompatibility (w : wach_module) : bool =
    let
      val r = #ring w
      val gr = #coeffRing r
      val d = #rank w
      val frobMat = #frobMat w
      val gammaMat = #gammaMat w

      (* Condition 1: `(gamma - 1)(N) <= pi * N`, i.e. `G mod pi = I_d`. *)
      val oneGr = GaloisRing.one gr
      val zeroGr = GaloisRing.zero gr
      fun checkModPi i =
        if i >= d then true
        else
          let
            fun checkCol j =
              if j >= d then true
              else
                let
                  val c0 = kisinCoeff (r, Vector.sub (Vector.sub (gammaMat, i), j), 0)
                  val expected = if i = j then oneGr else zeroGr
                in
                  c0 = expected andalso checkCol (j + 1)
                end
          in
            checkCol 0 andalso checkModPi (i + 1)
          end

      (* Condition 2: `Phi * phi_Wach(G) = G * gamma_Wach(Phi)`. *)
      val phiPi = onePlusPiPowMinusOne (r, #prime w)
      val gamPi = onePlusPiPowMinusOne (r, #gammaExp w)
      val phiG =
        Vector.map (fn row =>
          Vector.map (fn s => substKisinSeries (r, true, phiPi, s)) row) gammaMat
      val gamPhi =
        Vector.map (fn row =>
          Vector.map (fn s => substKisinSeries (r, false, gamPi, s)) row) frobMat
      val lhs = kisinMatMul (r, frobMat, phiG)
      val rhs = kisinMatMul (r, gammaMat, gamPhi)
    in
      checkModPi 0 andalso kisinMatEqual (lhs, rhs)
    end

  fun makeWachModule {prime : IntInf.int, inertiaDeg : int, pPrec : int, uPrec : int,
                      rank : int, height : int,
                      frobMat : kisin_series MatCtx.mat,
                      gammaMat : kisin_series MatCtx.mat} : wach_module =
    let
      val () = checkPrime ("ModPGalRep.makeWachModule", prime)
      val () =
        if inertiaDeg < 1 orelse rank < 0 orelse height < 0 then
          MathError.raiseError (MathError.Domain, "ModPGalRep.makeWachModule",
            "inertiaDeg >= 1, rank >= 0, height >= 0 required")
        else if pPrec < 1 orelse uPrec < 1 then
          MathError.raiseError (MathError.Precision, "ModPGalRep.makeWachModule",
            "pPrec and uPrec must be >= 1")
        else ()
      val () = checkSquareMat ("ModPGalRep.makeWachModule", rank, frobMat)
      val () = checkSquareMat ("ModPGalRep.makeWachModule", rank, gammaMat)

      val coeffRing = GaloisRing.init (prime, pPrec, inertiaDeg)
      val resField = GaloisRing.residueField coeffRing
      val qFull = cyclotomicQTrunc (coeffRing, prime, uPrec)
      val qTrunc = trimKisin (uPrec, qFull)
      val eVal =
        if IntInf.<= (IntInf.- (prime, oneI), IntInf.fromInt uPrec) then
          IntInf.toInt (IntInf.- (prime, oneI))
        else uPrec + 1
      val ring : kisin_ring = {
        p = prime,
        f = inertiaDeg,
        e = eVal,
        pPrec = pPrec,
        uPrec = uPrec,
        coeffRing = coeffRing,
        resField = resField,
        eisenFull = qFull,
        eisenTrunc = qTrunc
      }
      val () = validateKisinHeight ("ModPGalRep.makeWachModule", ring, rank, height, frobMat)
      val w : wach_module = {
        prime = prime,
        inertiaDeg = inertiaDeg,
        pPrec = pPrec,
        uPrec = uPrec,
        rank = rank,
        height = height,
        ring = ring,
        frobMat = frobMat,
        gammaMat = gammaMat,
        gammaExp = wachGammaExp prime
      }
      val () =
        if verifyWachCompatibility w then ()
        else
          MathError.raiseError (MathError.Domain, "ModPGalRep.makeWachModule",
            "Wach module failed phi-Gamma commutation or (gamma - 1)(N) <= pi*N")
    in
      w
    end

  fun wachToBkModule (w : wach_module) : bk_module =
    {
      ring = #ring w,
      rank = #rank w,
      height = #height w,
      frobMat = #frobMat w
    }

  (* ---- Fontaine-Laffaille modules ---- *)

  fun matModP (gr : GaloisRing.ring, m : GaloisRing.elt MatCtx.mat) : FiniteField.elt MatCtx.mat =
    Vector.map (fn row => Vector.map (fn c => GaloisRing.reduceToResidue (gr, c)) row) m

  fun matDims (m : 'a MatCtx.mat) : int * int =
    let val r = Vector.length m
    in (r, if r = 0 then 0 else Vector.length (Vector.sub (m, 0))) end

  fun validateFlAdmissible (oper : string, prime : IntInf.int, gr : GaloisRing.ring,
                            ff : FiniteField.field, dim : int, weights : int list,
                            phiDivMats : GaloisRing.elt MatCtx.mat list) : bool =
    if dim = 0 then true
    else
      let
        val sortedW = sortAscInt weights
        val a = List.hd sortedW
        val b = List.last sortedW
        val spreadOk = IntInf.< (IntInf.fromInt (b - a), IntInf.- (prime, oneI))
      in
        if not spreadOk orelse List.null phiDivMats then false
        else
          let
            val ffCtx = FiniteField.fieldCtx ff
            val allSquareD =
              List.all (fn m =>
                let val (r, c) = matDims m
                in r = dim andalso c = dim end) phiDivMats
          in
            if allSquareD then
              (* Either every `d x d` divided-Frobenius matrix is invertible mod p
                 (single adapted `Phi_div` or `f` partial Frobenii), OR the combined
                 image of filtration-step maps spans `M / pM` with rank `d`. *)
              let
                val allInv =
                  List.all (fn m => MatCtx.rank ffCtx (matModP (gr, m)) = dim) phiDivMats
              in
                if allInv then true
                else
                  (* Stack all rows mod p and check rank = dim *)
                  let
                    val stacked =
                      Vector.fromList (List.concat (List.map (fn m =>
                        let val mp = matModP (gr, m)
                        in List.tabulate (Vector.length mp, fn i => Vector.sub (mp, i)) end)
                        phiDivMats))
                  in
                    MatCtx.rank ffCtx stacked = dim
                  end
              end
            else
              (* Rectangular filtration-block matrices: verify column/row compatibility
                 and full rank `dim` mod `p`. *)
              let
                val allColD = List.all (fn m => #2 (matDims m) = dim) phiDivMats
                val allRowD = List.all (fn m => #1 (matDims m) = dim) phiDivMats
              in
                if allColD then
                  let
                    val stacked =
                      Vector.fromList (List.concat (List.map (fn m =>
                        let val mp = matModP (gr, m)
                        in List.tabulate (Vector.length mp, fn i => Vector.sub (mp, i)) end)
                        phiDivMats))
                  in
                    MatCtx.rank ffCtx stacked = dim
                  end
                else if allRowD then
                  let
                    val stackedT =
                      Vector.fromList (List.concat (List.map (fn m =>
                        let val mpt = MatCtx.transpose (matModP (gr, m))
                        in List.tabulate (Vector.length mpt, fn i => Vector.sub (mpt, i)) end)
                        phiDivMats))
                  in
                    MatCtx.rank ffCtx stackedT = dim
                  end
                else
                  MathError.raiseError (MathError.DimensionMismatch, oper,
                    "phiDivMats entries have incompatible dimensions for Fontaine-Laffaille module")
              end
          end
      end

  fun makeFontaineLaffaille {prime : IntInf.int, inertiaDeg : int, pPrec : int,
                             dim : int, weights : int list,
                             phiDivMats : GaloisRing.elt MatCtx.mat list} : fl_module =
    let
      val () = checkPrime ("ModPGalRep.makeFontaineLaffaille", prime)
      val () =
        if inertiaDeg < 1 orelse pPrec < 1 orelse dim < 0 then
          MathError.raiseError (MathError.Domain, "ModPGalRep.makeFontaineLaffaille",
            "inertiaDeg >= 1, pPrec >= 1, dim >= 0 required")
        else if List.length weights <> dim then
          MathError.raiseError (MathError.DimensionMismatch, "ModPGalRep.makeFontaineLaffaille",
            "weights length must equal module dimension")
        else ()
      val coeffRing = GaloisRing.init (prime, pPrec, inertiaDeg)
      val resField = GaloisRing.residueField coeffRing
      val () =
        if validateFlAdmissible ("ModPGalRep.makeFontaineLaffaille", prime, coeffRing,
                                 resField, dim, weights, phiDivMats) then ()
        else
          MathError.raiseError (MathError.Domain, "ModPGalRep.makeFontaineLaffaille",
            "Fontaine-Laffaille admissibility failed (weight spread >= p - 1 or non-surjective divided Frobenius)")
    in
      {
        prime = prime,
        inertiaDeg = inertiaDeg,
        pPrec = pPrec,
        coeffRing = coeffRing,
        resField = resField,
        dim = dim,
        weights = sortAscInt weights,
        phiDivMats = phiDivMats
      }
    end

  fun flIsAdmissible (m : fl_module) : bool =
    validateFlAdmissible ("ModPGalRep.flIsAdmissible", #prime m, #coeffRing m,
                          #resField m, #dim m, #weights m, #phiDivMats m)

  fun flTameInertiaWeights (m : fl_module) : int list =
    #weights m

  (* ---- p-adic helpers for crystalline / semistable mod-p reduction ---- *)

  fun padicDivPowP (qp : Padic.field, x : Padic.t, shift : int) : Padic.t =
    if shift = 0 then x
    else
      let
        val rp = Int.max (1, Padic.relPrec x)
        val pPow = Padic.pow (qp, Padic.fromInt (qp, Padic.prime qp, rp + 2), IntInf.fromInt shift)
      in
        Padic.divF (qp, x, pPow)
      end

  fun padicModP (qp : Padic.field, x : Padic.t) : IntInf.int =
    if Padic.isZero x then zeroI
    else
      let
        val v = Padic.valuation x
      in
        if v > 0 then zeroI
        else if v < 0 then
          MathError.raiseError (MathError.Domain, "ModPGalRep.padicModP",
            "non-integral p-adic element")
        else
          let
            val p = Padic.prime qp
            val r = Padic.lift (qp, x)
            val num = Rational.num r
            val den = Rational.den r
            val ff = FiniteField.init (p, 1)
            val nFp = FiniteField.ofInt (ff, num)
            val dFp = FiniteField.ofInt (ff, den)
            val qFp = FiniteField.divF (ff, nFp, dFp)
            val cs = FiniteField.toCoeffs (ff, qFp)
          in
            if Vector.length cs = 0 then zeroI else Vector.sub (cs, 0)
          end
      end

  fun padicToGr (qp : Padic.field, gr : GaloisRing.ring, x : Padic.t) : GaloisRing.elt =
    if Padic.isZero x then GaloisRing.zero gr
    else
      let
        val v = Padic.valuation x
        val pPrec = GaloisRing.precision gr
      in
        if v >= pPrec then GaloisRing.zero gr
        else if v < 0 then
          MathError.raiseError (MathError.Domain, "ModPGalRep.padicToGr",
            "non-integral p-adic coefficient")
        else
          let
            val r = Padic.lift (qp, x)
            val num = Rational.num r
            val den = Rational.den r
            val nGr = GaloisRing.ofInt (gr, num)
            val dGr = GaloisRing.ofInt (gr, den)
          in
            case GaloisRing.invOpt (gr, dGr) of
              SOME dInv => GaloisRing.mul (gr, nGr, dInv)
            | NONE =>
                MathError.raiseError (MathError.Domain, "ModPGalRep.padicToGr",
                  "denominator not coprime to p")
          end
      end

  (* Normalize monic Frobenius characteristic polynomial and validate weak admissibility. *)
  fun normalizeAndCheckSpec (oper : string, spec : crystalline_spec)
      : Padic.field * int * int list * Padic.t PolyCtx.poly =
    let
      val p = #prime spec
      val () = checkPrime (oper, p)
      val () =
        if #inertiaDeg spec < 1 then
          MathError.raiseError (MathError.Domain, oper, "inertiaDeg must be >= 1")
        else ()
      val qp = Padic.makeField p
      val d = List.length (#hodgeTateWeights spec)
      val ws = sortAscInt (#hodgeTateWeights spec)
      val cpRaw = #frobCharPoly spec
      val deg = Vector.length cpRaw - 1
      val () =
        if deg <> d then
          MathError.raiseError (MathError.Domain, oper,
            "frobCharPoly degree must equal number of Hodge-Tate weights")
        else ()
    in
      if d = 0 then (qp, 0, [], cpRaw)
      else
        let
          val lead = Vector.sub (cpRaw, d)
          val () =
            if Padic.isZero lead then
              MathError.raiseError (MathError.Domain, oper, "frobCharPoly leading coeff is zero")
            else ()
          val cp = Vector.map (fn c => Padic.divF (qp, c, lead)) cpRaw
          val c0 = Vector.sub (cp, 0)
          val () =
            if Padic.isZero c0 then
              MathError.raiseError (MathError.Domain, oper,
                "Frobenius characteristic polynomial cannot have zero constant term")
            else ()
          (* Check weak admissibility: Newton polygon lies on/above Hodge polygon with same endpoints. *)
          val sumW = List.foldl op+ 0 ws
          val vDet = Padic.valuation c0
          val () =
            if vDet <> sumW then
              MathError.raiseError (MathError.Domain, oper,
                "filtered phi-module fails weak admissibility (v_p(det) <> sum of Hodge-Tate weights)")
            else ()
          fun checkPrefix ([], _, _) = ()
            | checkPrefix (w :: rest, k, hSum) =
                if k >= d then ()
                else
                  let
                    val hNext = hSum + w
                    val ck = Vector.sub (cp, d - k)
                  in
                    if not (Padic.isZero ck) andalso Padic.valuation ck < hNext then
                      MathError.raiseError (MathError.Domain, oper,
                        "filtered phi-module fails weak admissibility (Newton polygon dips below Hodge polygon)")
                    else checkPrefix (rest, k + 1, hNext)
                  end
          val () = checkPrefix (ws, 1, 0)
        in
          (qp, d, ws, cp)
        end
    end

  fun crystallineToFl (spec : crystalline_spec) : fl_module option =
    let
      val (qp, d, ws, cp) = normalizeAndCheckSpec ("ModPGalRep.crystallineToFl", spec)
      val p = #prime spec
      val f = #inertiaDeg spec
    in
      if d = 0 then
        SOME (makeFontaineLaffaille {
          prime = p, inertiaDeg = f, pPrec = 1, dim = 0, weights = [], phiDivMats = []
        })
      else
        let
          val spread = List.last ws - List.hd ws
        in
          if IntInf.>= (IntInf.fromInt spread, IntInf.- (p, oneI)) then NONE
          else
            let
              (* Choose working p-adic precision from polynomial coefficients (capped cleanly). *)
              val minRp =
                Vector.foldl (fn (c, acc) =>
                  if Padic.isZero c then acc else Int.min (acc, Padic.relPrec c)) 8 cp
              val pPrec = Int.max (1, Int.min (8, minRp))
              val gr = GaloisRing.init (p, pPrec, f)

              (* Descending weights `v_1 >= ... >= v_d`:
                 Adapted companion divided-Frobenius matrix `Phi_div` satisfies
                 `Phi_div * diag(p^{v_1}, ..., p^{v_d})` has charpoly = `cp` and
                 `det(Phi_div) = +/- (c_0 / p^{sum ws})` which is always a unit! *)
              val descW = Vector.fromList (List.rev ws)
              fun suffixSum j =
                let
                  fun go (idx, acc) =
                    if idx >= d then acc else go (idx + 1, acc + Vector.sub (descW, idx))
                in
                  go (j, 0)
                end

              val zGr = GaloisRing.zero gr
              val oGr = GaloisRing.one gr
              val phiDiv =
                Vector.tabulate (d, fn i =>
                  Vector.tabulate (d, fn j =>
                    if j = d - 1 then
                      let
                        val ci = Vector.sub (cp, i)
                        val scaled = padicDivPowP (qp, ci, suffixSum i)
                      in
                        GaloisRing.neg (gr, padicToGr (qp, gr, scaled))
                      end
                    else if i = j + 1 then oGr
                    else zGr))
            in
              SOME (makeFontaineLaffaille {
                prime = p,
                inertiaDeg = f,
                pPrec = pPrec,
                dim = d,
                weights = ws,
                phiDivMats = [phiDiv]
              })
            end
        end
    end

  (* Find roots of monic quadratic `X^2 - b*X + c` over `k_res = F_{p^f}`, extending
     to `F_{p^{2f}}` if irreducible over `k_res`. *)
  fun solveQuadInFiniteField (p : IntInf.int, f : int,
                              b : FiniteField.elt, c : FiniteField.elt)
      : FiniteField.field * FiniteField.elt * FiniteField.elt =
    let
      val ff = FiniteField.init (p, f)
      val ffCtx = FiniteField.finiteFieldCtx ff
      val poly = Vector.fromList [c, FiniteField.neg (ff, b), FiniteField.one ff]
      val rts = PolyCtx.rootsFiniteField ffCtx poly
    in
      case rts of
        [(r1, 2)] => (ff, r1, r1)
      | [(r1, 1), (r2, 1)] => (ff, r1, r2)
      | _ =>
          let
            val ff2 = FiniteField.init (p, 2 * f)
            val emb = FiniteField.embed (ff, ff2)
            val b2 = FiniteField.applyMap (emb, b)
            val c2 = FiniteField.applyMap (emb, c)
            val ff2Ctx = FiniteField.finiteFieldCtx ff2
            val poly2 = Vector.fromList [c2, FiniteField.neg (ff2, b2), FiniteField.one ff2]
          in
            case PolyCtx.rootsFiniteField ff2Ctx poly2 of
              [(r1, 2)] => (ff2, r1, r1)
            | (r1, _) :: (r2, _) :: _ => (ff2, r1, r2)
            | _ =>
                MathError.raiseError (MathError.Domain, "ModPGalRep.solveQuadInFiniteField",
                  "quadratic failed to split over quadratic extension")
          end
    end

  (* Compute square root of `u_bar in F_{p^f}^*` (staying in `F_{p^f}` if square, else `F_{p^{2f}}`). *)
  fun sqrtInFiniteField (p : IntInf.int, f : int, u : FiniteField.elt)
      : FiniteField.field * FiniteField.elt =
    let val ff = FiniteField.init (p, f)
    in
      if u = FiniteField.one ff then (ff, FiniteField.one ff)
      else
        case FiniteField.sqrtOpt (ff, u) of
          SOME rt => (ff, rt)
        | NONE =>
            let
              val ff2 = FiniteField.init (p, 2 * f)
              val emb = FiniteField.embed (ff, ff2)
              val u2 = FiniteField.applyMap (emb, u)
            in
              case FiniteField.sqrtOpt (ff2, u2) of
                SOME rt2 => (ff2, rt2)
              | NONE =>
                  MathError.raiseError (MathError.Domain, "ModPGalRep.sqrtInFiniteField",
                    "square root missing in quadratic extension")
            end
    end

  (* Construct the mod-`p` representation `Ind_{Q_{p^2}/Q_p}(omega_2^{exp2}) * unr(sqrt(u_bar))`
     (splitting into two 1D constituents when `(p + 1) | exp2`). *)
  fun buildIndOmega2 (p : IntInf.int, f : int, exp2Raw : IntInf.int, uBar : FiniteField.elt)
      : modp_constituent list =
    let
      val p2m1 = IntInf.- (IntInf.* (p, p), oneI)
      val pp1 = IntInf.+ (p, oneI)
      val eMod = modPosInf (exp2Raw, p2m1)
      val (q, rem) = IntInf.quotRem (eMod, pp1)
    in
      if rem = zeroI then
        (* `omega_2^{q*(p+1)} = omega^q` factors through `G_{Q_p}` -> splits with roots of `X^2 + u_bar = 0` *)
        let
          val ff = FiniteField.init (p, f)
          val (ffR, r1, r2) = solveQuadInFiniteField (p, f, FiniteField.zero ff, uBar)
          val w = modPm1 (p, IntInf.toInt q)
        in
          [
            {dim = 1, tameWeights = [w], unramifiedEigenvalue = r1, residueField = ffR},
            {dim = 1, tameWeights = [w], unramifiedEigenvalue = r2, residueField = ffR}
          ]
        end
      else
        let
          val d0 = IntInf.toInt (IntInf.mod (eMod, p))
          val d1 = IntInf.toInt (IntInf.quot (eMod, p))
          val weights = if d0 <= d1 then [d0, d1] else [d1, d0]
          val (ffC, cVal) = sqrtInFiniteField (p, f, uBar)
        in
          [{dim = 2, tameWeights = weights, unramifiedEigenvalue = cVal, residueField = ffC}]
        end
    end

  (* Reduce ordinary crystalline spec of arbitrary dimension `d >= 1` whose Newton
     polygon coincides with its Hodge polygon (`v_p(c_{d-k}) = H(k)` at every break). *)
  fun reduceOrdinaryAnyDim (qp : Padic.field, p : IntInf.int, f : int,
                            ws : int list, cp : Padic.t PolyCtx.poly)
      : modp_constituent list option =
    let
      val d = List.length ws
      val ff = FiniteField.init (p, f)
      val ffCtx = FiniteField.finiteFieldCtx ff

      (* Group consecutive equal Hodge-Tate weights `(w, mult, startIdx)` *)
      fun groupWeights ([], _, acc) = List.rev acc
        | groupWeights (w :: rest, idx, acc) =
            let
              fun takeEq ([], m) = (m, [])
                | takeEq (x :: xs, m) = if x = w then takeEq (xs, m + 1) else (m, x :: xs)
              val (mult, rem) = takeEq (rest, 1)
            in
              groupWeights (rem, idx + mult, (w, mult, idx) :: acc)
            end
      val groups = groupWeights (ws, 0, [])

      (* Check `v_p(c_{d - k}) = H(k)` at every group boundary `k = startIdx + mult`. *)
      fun hodgeAt k =
        let
          fun go ([], _, acc) = acc
            | go (x :: xs, i, acc) = if i >= k then acc else go (xs, i + 1, acc + x)
        in
          go (ws, 0, 0)
        end

      val isOrdinary =
        List.all (fn (_, mult, startIdx) =>
          let
            val kEnd = startIdx + mult
            val ck = Vector.sub (cp, d - kEnd)
          in
            not (Padic.isZero ck) andalso Padic.valuation ck = hodgeAt kEnd
          end) groups
    in
      if not isOrdinary then NONE
      else
        (* For each weight block `(w, m, k0)` with `k1 = k0 + m`, extract the degree-`m`
           residual face polynomial over `F_p` and split into 1D unramified constituents. *)
        let
          fun processGroup ((w, m, k0), accRev) =
            let
              val h0 = hodgeAt k0
              val polyVec =
                Vector.tabulate (m + 1, fn j =>
                  (* Coefficient of `Y^{m - j}` is `(-1)^j * c_{d - (k0 + j)} / p^{h0 + j*w} mod p`
                     Wait: `prod (X - alpha) = X^d + c_{d-1} X^{d-1} + ...`; at slope `w`
                     the face polynomial in `X / p^w` has coeff of `Y^{m - j}` equal to
                     `c_{d - (k0 + j)} / p^{h0 + j * w}` divided by `c_{d - k0} / p^{h0}`! *)
                  let
                    val idx = m - j
                    val cIdx = Vector.sub (cp, d - (k0 + idx))
                    val cStart = Vector.sub (cp, d - k0)
                    val ratio = Padic.divF (qp, cIdx, cStart)
                    val shifted = padicDivPowP (qp, ratio, idx * w)
                    val resInt = padicModP (qp, shifted)
                  in
                    FiniteField.ofInt (ff, resInt)
                  end)
              val (_, facs) = PolyCtx.factorFiniteField ffCtx polyVec
              val wtMod = modPm1 (p, w)
              fun extractFac ((irred, mult), cAcc) =
                let val degF = Vector.length irred - 1
                in
                  if degF = 1 then
                    let
                      val rt = FiniteField.neg (ff, Vector.sub (irred, 0))
                      val c1 = {dim = 1, tameWeights = [wtMod], unramifiedEigenvalue = rt, residueField = ff}
                      fun rep (0, a) = a | rep (n, a) = rep (n - 1, c1 :: a)
                    in
                      rep (mult, cAcc)
                    end
                  else
                    let
                      val ffExt = FiniteField.init (p, f * degF)
                      val emb = FiniteField.embed (ff, ffExt)
                      val irredExt = Vector.map (fn x => FiniteField.applyMap (emb, x)) irred
                      val rts = PolyCtx.rootsFiniteField (FiniteField.finiteFieldCtx ffExt) irredExt
                      fun addRoots ([], a) = a
                        | addRoots ((rt, rMult) :: rs, a) =
                            let
                              val c1 = {dim = 1, tameWeights = [wtMod], unramifiedEigenvalue = rt, residueField = ffExt}
                              fun rep (0, b) = b | rep (n, b) = rep (n - 1, c1 :: b)
                            in
                              addRoots (rs, rep (mult * rMult, a))
                            end
                    in
                      addRoots (rts, cAcc)
                    end
                end
            in
              List.foldl extractFac accRev facs
            end
        in
          SOME (List.rev (List.foldl processGroup [] groups))
        end
    end

  fun reduceCrystallineModP (bdg : budget) (spec : crystalline_spec) : modp_gal_rep =
    let
      val (qp, d, ws, cp) = normalizeAndCheckSpec ("ModPGalRep.reduceCrystallineModP", spec)
      val p = #prime spec
      val f = #inertiaDeg spec
      val () =
        if d > #maxAlgDim bdg then
          MathError.raiseError (MathError.Budget, "ModPGalRep.reduceCrystallineModP",
            "representation dimension exceeds budget maxAlgDim")
        else ()
    in
      if d = 0 then {prime = p, dim = 0, constituents = []}
      else if d = 1 then
        let
          val w = List.hd ws
          val alpha = Padic.neg (qp, Vector.sub (cp, 0))
          val unitP = padicDivPowP (qp, alpha, w)
          val ff = FiniteField.init (p, f)
          val lam = FiniteField.ofInt (ff, padicModP (qp, unitP))
        in
          {
            prime = p,
            dim = 1,
            constituents = [{dim = 1, tameWeights = [modPm1 (p, w)], unramifiedEigenvalue = lam, residueField = ff}]
          }
        end
      else if d = 2 then
        let
          val w1 = List.nth (ws, 0)
          val w2 = List.nth (ws, 1)
          val k = w2 - w1 + 1
          (* cp(X) = X^2 - t*X + detVal *)
          val t = Padic.neg (qp, Vector.sub (cp, 1))
          val detVal = Vector.sub (cp, 0)
          val ap = padicDivPowP (qp, t, w1)
          val u = padicDivPowP (qp, detVal, w1 + w2)
          val ff = FiniteField.init (p, f)
          val uBar = FiniteField.ofInt (ff, padicModP (qp, u))
        in
          if k = 1 then
            (* Weight spread 0: unramified twist of `omega^{w1}`. *)
            let
              val apBar = FiniteField.ofInt (ff, padicModP (qp, ap))
              val (ffR, r1, r2) = solveQuadInFiniteField (p, f, apBar, uBar)
              val wm = modPm1 (p, w1)
            in
              {
                prime = p,
                dim = 2,
                constituents = [
                  {dim = 1, tameWeights = [wm], unramifiedEigenvalue = r1, residueField = ffR},
                  {dim = 1, tameWeights = [wm], unramifiedEigenvalue = r2, residueField = ffR}
                ]
              }
            end
          else if not (Padic.isZero ap) andalso Padic.valuation ap = 0 then
            (* Ordinary (`v_p(a_p) = 0`, all weights `k >= 2`): Deligne's theorem. *)
            let
              val aBar = FiniteField.ofInt (ff, padicModP (qp, ap))
              val bBar = FiniteField.divF (ff, uBar, aBar)
            in
              {
                prime = p,
                dim = 2,
                constituents = [
                  {dim = 1, tameWeights = [modPm1 (p, w1)], unramifiedEigenvalue = aBar, residueField = ff},
                  {dim = 1, tameWeights = [modPm1 (p, w2)], unramifiedEigenvalue = bBar, residueField = ff}
                ]
              }
            end
          else
            (* Supersingular (`v_p(a_p) > 0`):
               - `2 <= k <= p + 1`: Fontaine-Edixhoven / Breuil (Sym^{k-2} F_p^2 irreducible)
                 gives `Ind(omega_2^{k-1}) * omega^{w1} * unr(sqrt(u_bar))`.
               - `k = p + 2`, `v_p(a_p) = 1`: Breuil (2003) reducible `omega^{w1+1} (+) omega^{w1+1}`
                 with unramified eigenvalues roots of `X^2 - (a_p/p)_bar * X + u_bar = 0`.
               - `k > p + 1`, `v_p(a_p) > floor((k - 2) / (p - 1))`: Berger-Li-Zhu (2004, Thm 1.1.1)
                 gives `Ind(omega_2^{k-1}) * omega^{w1} * unr(sqrt(u_bar))`. *)
            let
              val kInf = IntInf.fromInt k
              val pp1 = IntInf.+ (p, oneI)
              val pm1 = IntInf.- (p, oneI)
              val pp2 = IntInf.+ (p, twoI)
              val exp2 = IntInf.+ (IntInf.* (pp1, IntInf.fromInt w1), IntInf.fromInt (k - 1))
            in
              if IntInf.<= (kInf, pp1) then
                {prime = p, dim = 2, constituents = buildIndOmega2 (p, f, exp2, uBar)}
              else if Padic.isZero ap then
                {prime = p, dim = 2, constituents = buildIndOmega2 (p, f, exp2, uBar)}
              else
                let
                  val vap = Padic.valuation ap
                  val blzBound = IntInf.toInt (IntInf.quot (IntInf.fromInt (k - 2), pm1))
                in
                  if vap > blzBound then
                    {prime = p, dim = 2, constituents = buildIndOmega2 (p, f, exp2, uBar)}
                  else if kInf = pp2 andalso vap = 1 then
                    let
                      val cBar = FiniteField.ofInt (ff, padicModP (qp, padicDivPowP (qp, ap, 1)))
                      val (ffR, r1, r2) = solveQuadInFiniteField (p, f, cBar, uBar)
                      val wm = modPm1 (p, w1 + 1)
                    in
                      {
                        prime = p,
                        dim = 2,
                        constituents = [
                          {dim = 1, tameWeights = [wm], unramifiedEigenvalue = r1, residueField = ffR},
                          {dim = 1, tameWeights = [wm], unramifiedEigenvalue = r2, residueField = ffR}
                        ]
                      }
                    end
                  else
                    MathError.raiseError (MathError.Unsupported, "ModPGalRep.reduceCrystallineModP",
                      "weight exceeds p + 1 and v_p(a_p) does not exceed Berger-Li-Zhu bound")
                end
            end
        end
      else
        (* Higher dimension `d >= 3`: handle ordinary case for all weights, and pure-slope
           irreducible Fontaine-Laffaille case for weight spread < p - 1. *)
        case reduceOrdinaryAnyDim (qp, p, f, ws, cp) of
          SOME cs => {prime = p, dim = d, constituents = cs}
        | NONE =>
            let
              val spread = List.last ws - List.hd ws
            in
              if IntInf.< (IntInf.fromInt spread, IntInf.- (p, oneI)) then
                let
                  val sumW = List.foldl op+ 0 ws
                  val isPureSlope =
                    let
                      fun check i =
                        if i >= d then true
                        else
                          let val ci = Vector.sub (cp, i)
                          in
                            (Padic.isZero ci orelse
                             Padic.valuation ci * d >= (d - i) * sumW) andalso check (i + 1)
                          end
                    in
                      check 1
                    end
                in
                  if isPureSlope andalso Rational.gcd (IntInf.fromInt sumW, IntInf.fromInt d) = oneI then
                    let
                      val ff = FiniteField.init (p, f)
                      val u = padicDivPowP (qp, Vector.sub (cp, 0), sumW)
                      val uBar = FiniteField.ofInt (ff, padicModP (qp, u))
                    in
                      {
                        prime = p,
                        dim = d,
                        constituents = [{
                          dim = d,
                          tameWeights = ws,
                          unramifiedEigenvalue = uBar,
                          residueField = ff
                        }]
                      }
                    end
                  else
                    MathError.raiseError (MathError.Unsupported, "ModPGalRep.reduceCrystallineModP",
                      "non-ordinary higher-dimensional reduction not supported in this regime")
                end
              else
                MathError.raiseError (MathError.Unsupported, "ModPGalRep.reduceCrystallineModP",
                  "higher-dimensional non-ordinary representation outside Fontaine-Laffaille range")
            end
    end

  fun vpFactorial (n : int, p : IntInf.int) : int =
    let
      val pInt = if IntInf.> (p, IntInf.fromInt n) then n + 1 else IntInf.toInt p
      fun go (k, acc) =
        if k < pInt then acc else go (k div pInt, acc + (k div pInt))
    in
      if n <= 1 then 0 else go (n, 0)
    end

  fun reduceSemistableModP (bdg : budget) (spec : crystalline_spec) : modp_gal_rep =
    case #lInvariantOpt spec of
      NONE => reduceCrystallineModP bdg spec
    | SOME lInv =>
        let
          val (qp, d, ws, cp) = normalizeAndCheckSpec ("ModPGalRep.reduceSemistableModP", spec)
          val p = #prime spec
          val f = #inertiaDeg spec
          val () =
            if d > #maxAlgDim bdg then
              MathError.raiseError (MathError.Budget, "ModPGalRep.reduceSemistableModP",
                "representation dimension exceeds budget maxAlgDim")
            else ()
        in
          if d <> 2 then
            MathError.raiseError (MathError.Unsupported, "ModPGalRep.reduceSemistableModP",
              "semistable non-crystalline reduction requires dimension 2")
          else
            let
              val w1 = List.nth (ws, 0)
              val w2 = List.nth (ws, 1)
              val k = w2 - w1 + 1
              val () =
                if k < 2 orelse k mod 2 <> 0 then
                  MathError.raiseError (MathError.Domain, "ModPGalRep.reduceSemistableModP",
                    "2-dimensional semistable non-crystalline representation over Q_p requires even weight k >= 2")
                else ()
              val m = (k - 2) div 2
              val ff = FiniteField.init (p, f)
              (* For `N * phi = p * phi * N`, eigenvalues are `alpha, p * alpha` with
                 `v_p(alpha) = w1 + m`, `det = p * alpha^2 = c^2 * p^{2*w1 + k - 1}`,
                 `tr = (1 + p) * alpha`. Extract `c_bar = (alpha / p^{w1 + m}) mod p`. *)
              val trVal = Padic.neg (qp, Vector.sub (cp, 1))
              val onePlusP = Padic.fromInt (qp, IntInf.+ (oneI, p), 16)
              val alpha = Padic.divF (qp, trVal, onePlusP)
              val cPadic = padicDivPowP (qp, alpha, w1 + m)
              val () =
                if Padic.isZero cPadic orelse Padic.valuation cPadic <> 0 then
                  MathError.raiseError (MathError.Domain, "ModPGalRep.reduceSemistableModP",
                    "Frobenius characteristic polynomial is incompatible with semistable monodromy N <> 0")
                else ()
              val cBar = FiniteField.ofInt (ff, padicModP (qp, cPadic))
              val uBar = FiniteField.mul (ff, cBar, cBar)
              val pp1 = IntInf.+ (p, oneI)
              val kInf = IntInf.fromInt k
            in
              if k = 2 then
                (* Tate curve / Steinberg weight 2: `unr(c_bar)*omega^{w1} (+) unr(c_bar)*omega^{w1+1}`. *)
                {
                  prime = p,
                  dim = 2,
                  constituents = [
                    {dim = 1, tameWeights = [modPm1 (p, w1)], unramifiedEigenvalue = cBar, residueField = ff},
                    {dim = 1, tameWeights = [modPm1 (p, w2)], unramifiedEigenvalue = cBar, residueField = ff}
                  ]
                }
              else if Padic.isZero lInv then
                (* `v_p(L) = +oo` (> 0): in `4 <= k <= p + 1`, Breuil-Mezard gives `omega^{w1 + m} * Ind(omega_2)`. *)
                if IntInf.<= (kInf, pp1) then
                  let
                    val exp2 = IntInf.+ (IntInf.* (pp1, IntInf.fromInt (w1 + m)), oneI)
                  in
                    {prime = p, dim = 2, constituents = buildIndOmega2 (p, f, exp2, uBar)}
                  end
                else
                  MathError.raiseError (MathError.Unsupported, "ModPGalRep.reduceSemistableModP",
                    "semistable reduction with L = 0 unsupported for k > p + 1")
              else
                let
                  val vL = Padic.valuation lInv
                  val bllThresh = 2 - (k div 2) - vpFactorial (k - 2, p)
                in
                  if vL < bllThresh then
                    (* Large L-invariant (Bergdall-Levin-Liu / Breuil-Mezard): `Ind(omega_2^{k-1}) * omega^{w1}`. *)
                    let
                      val exp2 = IntInf.+ (IntInf.* (pp1, IntInf.fromInt w1), IntInf.fromInt (k - 1))
                    in
                      {prime = p, dim = 2, constituents = buildIndOmega2 (p, f, exp2, uBar)}
                    end
                  else if IntInf.<= (kInf, pp1) then
                    if vL > 0 then
                      (* Small L-invariant (`v_p(L) > 0`): `omega^{w1 + m} * Ind(omega_2)`. *)
                      let
                        val exp2 = IntInf.+ (IntInf.* (pp1, IntInf.fromInt (w1 + m)), oneI)
                      in
                        {prime = p, dim = 2, constituents = buildIndOmega2 (p, f, exp2, uBar)}
                      end
                    else
                      (* Critical boundary (`2 - k/2 <= v_p(L) <= 0`): reducible transition
                         between `Ind(omega_2^{k-1})` and `omega^m * Ind(omega_2)`. *)
                      let
                        val j = Int.max (1, Int.min (m, m + vL))
                        val wA = modPm1 (p, w1 + j)
                        val wB = modPm1 (p, w1 + k - 1 - j)
                      in
                        {
                          prime = p,
                          dim = 2,
                          constituents = [
                            {dim = 1, tameWeights = [wA], unramifiedEigenvalue = cBar, residueField = ff},
                            {dim = 1, tameWeights = [wB], unramifiedEigenvalue = cBar, residueField = ff}
                          ]
                        }
                      end
                  else
                    MathError.raiseError (MathError.Unsupported, "ModPGalRep.reduceSemistableModP",
                      "semistable reduction outside Breuil-Mezard / Bergdall-Levin-Liu range")
                end
            end
        end

  (* ---- Weil-Deligne bridge ---- *)

  fun fromWeilDeligneSpec {wdRep : LocalGalRep.rep, hodgeTateWeights : int list} : crystalline_spec =
    let
      val p = LocalGalRep.prime wdRep
      val d = LocalGalRep.dimension wdRep
      val () =
        if List.length hodgeTateWeights <> d then
          MathError.raiseError (MathError.Domain, "ModPGalRep.fromWeilDeligneSpec",
            "hodgeTateWeights length must equal LocalGalRep dimension")
        else ()
      val qp = Padic.makeField p
      val inDim = LocalGalRep.inertiaDim wdRep
      val monoDim = LocalGalRep.inertiaMonodromyDim wdRep
      val () =
        if inDim < d then
          MathError.raiseError (MathError.Domain, "ModPGalRep.fromWeilDeligneSpec",
            "Weil-Deligne representation is ramified on inertia (not crystalline/semistable over Q_p)")
        else ()
      val eulerRat =
        case LocalGalRep.eulerFactorRatOpt wdRep of
          SOME poly => poly
        | NONE =>
            MathError.raiseError (MathError.Unsupported, "ModPGalRep.fromWeilDeligneSpec",
              "Weil-Deligne representation has non-rational Frobenius Euler factor")
      val prec = 16
      val sumW = List.foldl op+ 0 hodgeTateWeights
      fun ratPolyToGeomCharPoly (ep : RatPoly.t) : Padic.t PolyCtx.poly =
        let
          val deg = RatPoly.degree ep
        in
          Vector.tabulate (deg + 1, fn i =>
            Padic.fromRat (qp, RatPoly.coeff (ep, deg - i), prec))
        end
      fun ratPolyToArithCharPoly (ep : RatPoly.t) : Padic.t PolyCtx.poly =
        let
          val epMonic = RatPoly.makeMonic ep
          val deg = RatPoly.degree epMonic
        in
          Vector.tabulate (deg + 1, fn i =>
            Padic.fromRat (qp, RatPoly.coeff (epMonic, i), prec))
        end
    in
      if monoDim = d then
        (* Crystalline (`N = 0`): `P_p(T) = det(1 - T * Frob_geom)`.
           Prefer geometric Frobenius `X^d * P_p(1/X)` if its determinant valuation matches `sumW`,
           else arithmetic Frobenius `monic(P_p(X))` (roots = `Frob_geom^{-1}`, e.g. `cyclotomicChar`). *)
        let
          val geomCp = ratPolyToGeomCharPoly eulerRat
          val c0Geom = Vector.sub (geomCp, 0)
          val cp =
            if d = 0 then geomCp
            else if not (Padic.isZero c0Geom) andalso Padic.valuation c0Geom = sumW then geomCp
            else
              let
                val arithCp = ratPolyToArithCharPoly eulerRat
                val c0Arith = Vector.sub (arithCp, 0)
              in
                if not (Padic.isZero c0Arith) andalso Padic.valuation c0Arith = sumW then arithCp
                else geomCp
              end
        in
          {
            prime = p,
            inertiaDeg = 1,
            hodgeTateWeights = hodgeTateWeights,
            frobCharPoly = cp,
            lInvariantOpt = NONE
          }
        end
      else if d = 2 andalso monoDim = 1 then
        (* 2D semistable (`N <> 0`, e.g. Steinberg `Sp(2) (x) unr(alpha)`):
           `P_p(T) = 1 - alpha_ker * T` where `alpha_ker` is geometric Frobenius on `ker N`.
           Try geometric `(alpha_ker, p * alpha_ker)` and arithmetic `(p^-1 * alpha_ker^-1, alpha_ker^-1)`
           selecting the orientation matching `v_p(det) = sumW`. *)
        let
          val alphaGeom = Rational.~ (RatPoly.coeff (eulerRat, 1))
          val pRat = Rational.fromIntInf p
          fun pairMatches (aR, bR) =
            let
              val detP = Padic.fromRat (qp, Rational.* (aR, bR), prec)
            in
              not (Padic.isZero detP) andalso Padic.valuation detP = sumW
            end
          val (eig1, eig2) =
            let
              val gPair = (alphaGeom, Rational.* (alphaGeom, pRat))
              val invA = Rational.inv alphaGeom
              val aPair = (Rational./ (invA, pRat), invA)
            in
              if pairMatches gPair then gPair
              else if pairMatches aPair then aPair
              else gPair
            end
          val tr = Rational.+ (eig1, eig2)
          val detR = Rational.* (eig1, eig2)
          val cp = Vector.fromList [
            Padic.fromRat (qp, detR, prec),
            Padic.fromRat (qp, Rational.~ tr, prec),
            Padic.fromInt (qp, oneI, prec)
          ]
        in
          {
            prime = p,
            inertiaDeg = 1,
            hodgeTateWeights = hodgeTateWeights,
            frobCharPoly = cp,
            lInvariantOpt = SOME (Padic.zero (qp, prec))
          }
        end
      else
        MathError.raiseError (MathError.Unsupported, "ModPGalRep.fromWeilDeligneSpec",
          "higher-rank semistable monodromy lift not supported")
    end

  (* ---- Mod-p Galois representation inspection ---- *)

  fun repPrime (r : modp_gal_rep) = #prime r
  fun repDim (r : modp_gal_rep) = #dim r
  fun repIsIrreducible (r : modp_gal_rep) = List.length (#constituents r) = 1
  fun repConstituents (r : modp_gal_rep) = #constituents r

  fun repTameWeights (r : modp_gal_rep) : int list =
    sortAscInt (List.concat (List.map #tameWeights (#constituents r)))

  fun repToString (r : modp_gal_rep) : string =
    let
      val p = #prime r
      fun fmtConst (c : modp_constituent) : string =
        let
          val ff = #residueField c
          val lam = #unramifiedEigenvalue c
          val lamStr = FiniteField.toString (ff, "a", lam)
          val isOneLam = (lam = FiniteField.one ff)
        in
          if #dim c = 1 then
            let
              val w = case #tameWeights c of x :: _ => x | [] => 0
              val wPart =
                if w = 0 then ""
                else if w = 1 then "omega"
                else "omega^" ^ Int.toString w
            in
              if w = 0 then "unr(" ^ lamStr ^ ")"
              else if isOneLam then wPart
              else "unr(" ^ lamStr ^ ")*" ^ wPart
            end
          else if #dim c = 2 then
            let
              val (d0, d1) =
                case #tameWeights c of
                  [a, b] => (a, b)
                | _ => (0, 1)
              val expVal = IntInf.+ (IntInf.fromInt d1, IntInf.* (p, IntInf.fromInt d0))
              val indStr = "Ind(omega_2^" ^ IntInf.toString expVal ^ ")"
            in
              if isOneLam then indStr
              else indStr ^ "*unr(" ^ lamStr ^ ")"
            end
          else
            "Irred_" ^ Int.toString (#dim c) ^ "(weights=[" ^
            String.concatWith "," (List.map Int.toString (#tameWeights c)) ^ "])"
        end
    in
      case #constituents r of
        [] => "0"
      | cs => String.concatWith " (+) " (List.map fmtConst cs)
    end
end
