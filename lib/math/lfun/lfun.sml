(* General motivic L-functions built on `LSeries`: constructors for Riemann
   zeta, Dirichlet L-functions, Dedekind zeta, Hecke L-functions, Artin
   L-functions, elliptic curves, genus-2 curves, modular forms, eta quotients,
   quadratic forms, twists, symmetric powers, large-height evaluation, and
   reconstruction of modular forms from L-functions (`mffromlfun`).

   Implements: LFUN *)

structure LFun :> LFUN =
struct
  val z0 : IntInf.int = IntInf.fromInt 0
  val z1 : IntInf.int = IntInf.fromInt 1
  val z2 : IntInf.int = IntInf.fromInt 2
  val z3 : IntInf.int = IntInf.fromInt 3
  val z4 : IntInf.int = IntInf.fromInt 4
  val z6 : IntInf.int = IntInf.fromInt 6
  val z12 : IntInf.int = IntInf.fromInt 12

  datatype meta =
      Zeta
    | Dirichlet of ZnStar.group * ZnStar.dchar
    | EllCurve of Ell.curve_q
    | ModFormObj of ModForm.space * ModForm.form
    | NfObj of Nf.t
    | Artin
    | Generic

  type t = {
    spec : LSeries.spec,
    meta : meta
  }

  (* ---- Small integer and arithmetic helpers ---- *)

  fun checkPrec (oper : string, prec : int) : unit =
    if prec <= 0 then
      MathError.raiseError (MathError.Precision, oper, "precision must be positive")
    else if prec > BigFloat.maxPrecBits then
      MathError.raiseError (MathError.Budget, oper, "precision exceeds BigFloat.maxPrecBits")
    else ()

  fun gcdInf (a : IntInf.int, b : IntInf.int) : IntInf.int =
    let
      fun go (x, y) = if y = z0 then x else go (y, IntInf.rem (x, y))
    in
      go (IntInf.abs a, IntInf.abs b)
    end

  fun lcmInf (a : IntInf.int, b : IntInf.int) : IntInf.int =
    if a = z0 orelse b = z0 then z0
    else IntInf.* (IntInf.quot (IntInf.abs a, gcdInf (a, b)), IntInf.abs b)

  fun gcdInt (a : int, b : int) : int =
    let
      fun go (x, y) = if y = 0 then x else go (y, x mod y)
    in
      go (Int.abs a, Int.abs b)
    end

  fun powInf (b : IntInf.int, e : int) : IntInf.int =
    let
      fun go (base, k, acc) =
        if k <= 0 then acc
        else
          let val acc' = if k mod 2 = 1 then IntInf.* (acc, base) else acc
          in go (IntInf.* (base, base), k div 2, acc') end
    in
      go (b, e, z1)
    end

  fun valInt (n : IntInf.int, p : IntInf.int) : int option =
    if n = z0 then NONE
    else
      let
        fun go (x, v) =
          if IntInf.rem (x, p) = z0 then go (IntInf.quot (x, p), v + 1)
          else SOME v
      in
        go (IntInf.abs n, 0)
      end

  fun valRat (r : Rational.t, p : IntInf.int) : int option =
    if Rational.isZero r then NONE
    else
      case (valInt (Rational.num r, p), valInt (Rational.den r, p)) of
        (SOME vn, SOME vd) => SOME (vn - vd)
      | _ => NONE

  fun modPos (a : IntInf.int, m : IntInf.int) : IntInf.int =
    let val r = IntInf.rem (a, m)
    in if IntInf.< (r, z0) then IntInf.+ (r, m) else r end

  fun invModP (oper : string, a : IntInf.int, p : IntInf.int) : IntInf.int =
    let val {g, u, ...} = FactorInt.gcdExt (modPos (a, p), p)
    in
      if g <> z1 then MathError.raiseError (MathError.DivByZero, oper, "not invertible mod p")
      else modPos (u, p)
    end

  fun realMagUpper (x : RealBall.t) : Mag.t =
    Mag.add (BigFloat.magUpper (RealBall.mid x), RealBall.rad x)

  fun complexMagUpper (z : ComplexBall.t) : Mag.t =
    Mag.sqrt (Mag.add (Mag.sqr (realMagUpper (ComplexBall.re z)),
                       Mag.sqr (realMagUpper (ComplexBall.im z))))

  fun ratIsSquare (r : Rational.t) : Rational.t option =
    if Rational.< (r, Rational.zero) then NONE
    else if Rational.isZero r then SOME Rational.zero
    else
      case (MathBits.isSquare (Rational.num r), MathBits.isSquare (Rational.den r)) of
        (SOME sn, SOME sd) => SOME (Rational.make (sn, sd))
      | _ => NONE

  (* Invert polynomial P(T) = 1 + c_1 T + ... + c_d T^d mod T^(maxE + 1) over Z *)
  fun invUnitIntPolyTrunc (coeffs : IntInf.int vector, maxE : int) : IntInf.int vector =
    let
      val d = Vector.length coeffs - 1
      val arr = Array.array (maxE + 1, z0)
      val () = Array.update (arr, 0, z1)
      fun fill e =
        if e > maxE then ()
        else
          let
            val lim = Int.min (e, d)
            fun sumK (k, acc) =
              if k > lim then acc
              else sumK (k + 1, IntInf.- (acc, IntInf.* (Vector.sub (coeffs, k), Array.sub (arr, e - k))))
          in
            Array.update (arr, e, sumK (1, z0));
            fill (e + 1)
          end
      val () = fill 1
    in
      Array.vector arr
    end

  (* Invert polynomial P(T) = 1 + c_1 T + ... + c_d T^d mod T^(maxE + 1) over ComplexBall.t *)
  fun invUnitComplexPolyTrunc (wp : int, coeffs : ComplexBall.t vector, maxE : int) : ComplexBall.t vector =
    let
      val d = Vector.length coeffs - 1
      val arr = Array.array (maxE + 1, ComplexBall.zero)
      val () = Array.update (arr, 0, ComplexBall.one)
      fun fill e =
        if e > maxE then ()
        else
          let
            val lim = Int.min (e, d)
            fun sumK (k, acc) =
              if k > lim then acc
              else sumK (k + 1, ComplexBall.sub wp (acc, ComplexBall.mul wp (Vector.sub (coeffs, k), Array.sub (arr, e - k))))
          in
            Array.update (arr, e, sumK (1, ComplexBall.zero));
            fill (e + 1)
          end
      val () = fill 1
    in
      Array.vector arr
    end

  (* Build Dirichlet coefficients from local prime-power inverse Euler factors *)
  fun sieveFromLocalComplex (wp : int, nMax : int,
                             localSeriesFn : IntInf.int * int -> ComplexBall.t vector) : ComplexBall.t vector =
    if nMax <= 0 then Vector.fromList []
    else
      let
        val arr = Array.array (nMax + 1, ComplexBall.zero)
        val () = Array.update (arr, 1, ComplexBall.one)
        val nMaxInf = IntInf.fromInt nMax
        val primes = Prime.primesInRange (z2, nMaxInf)
        fun doPrime (p : IntInf.int) =
          let
            val pInt = IntInf.toInt p
            val maxE = #1 (MathBits.logInt (nMaxInf, p))
            val loc = localSeriesFn (p, maxE)
            fun collect (e, pe, acc) =
              if e > maxE orelse IntInf.> (pe, nMaxInf) then List.rev acc
              else
                let val c = Vector.sub (loc, e) in
                  if ComplexBall.isZero c then collect (e + 1, IntInf.* (pe, p), acc)
                  else collect (e + 1, IntInf.* (pe, p), (IntInf.toInt pe, c) :: acc)
                end
            val pPows = collect (1, p, [])
          in
            if List.null pPows then ()
            else
              let
                val maxM = nMax div pInt
                fun loopM m =
                  if m < 1 then ()
                  else
                    (if m mod pInt <> 0 andalso not (ComplexBall.isZero (Array.sub (arr, m))) then
                       let val am = Array.sub (arr, m) in
                         List.app (fn (peInt, ape) =>
                           let val target = m * peInt in
                             if target <= nMax then
                               Array.update (arr, target, ComplexBall.mul wp (am, ape))
                             else ()
                           end) pPows
                       end
                     else ();
                     loopM (m - 1))
              in
                loopM maxM;
                List.app (fn (peInt, ape) =>
                  if peInt <= nMax then Array.update (arr, peInt, ape) else ()) pPows
              end
          end
        val () = Vector.app doPrime primes
      in
        Vector.tabulate (nMax, fn i => Array.sub (arr, i + 1))
      end

  fun sieveFromLocalInt (nMax : int, localSeriesFn : IntInf.int * int -> IntInf.int vector) : IntInf.int vector =
    if nMax <= 0 then Vector.fromList []
    else
      let
        val arr = Array.array (nMax + 1, z0)
        val () = Array.update (arr, 1, z1)
        val nMaxInf = IntInf.fromInt nMax
        val primes = Prime.primesInRange (z2, nMaxInf)
        fun doPrime (p : IntInf.int) =
          let
            val pInt = IntInf.toInt p
            val maxE = #1 (MathBits.logInt (nMaxInf, p))
            val loc = localSeriesFn (p, maxE)
            fun collect (e, pe, acc) =
              if e > maxE orelse IntInf.> (pe, nMaxInf) then List.rev acc
              else
                let val c = Vector.sub (loc, e) in
                  if c = z0 then collect (e + 1, IntInf.* (pe, p), acc)
                  else collect (e + 1, IntInf.* (pe, p), (IntInf.toInt pe, c) :: acc)
                end
            val pPows = collect (1, p, [])
          in
            if List.null pPows then ()
            else
              let
                val maxM = nMax div pInt
                fun loopM m =
                  if m < 1 then ()
                  else
                    (if m mod pInt <> 0 andalso Array.sub (arr, m) <> z0 then
                       let val am = Array.sub (arr, m) in
                         List.app (fn (peInt, ape) =>
                           let val target = m * peInt in
                             if target <= nMax then
                               Array.update (arr, target, IntInf.* (am, ape))
                             else ()
                           end) pPows
                       end
                     else ();
                     loopM (m - 1))
              in
                loopM maxM;
                List.app (fn (peInt, ape) =>
                  if peInt <= nMax then Array.update (arr, peInt, ape) else ()) pPows
              end
          end
        val () = Vector.app doPrime primes
      in
        Vector.tabulate (nMax, fn i => Array.sub (arr, i + 1))
      end

  (* ---- Core wrappers: create, toSpec, an, params ---- *)

  fun create (s : LSeries.spec) : t =
    if List.null (#gammaShifts s) then
      MathError.raiseError (MathError.Domain, "LFun.create", "gammaShifts cannot be empty")
    else if not (List.all ComplexBall.isFinite (#gammaShifts s)) then
      MathError.raiseError (MathError.Domain, "LFun.create", "gammaShifts must be finite")
    else if not (RealBall.isFinite (#conductor s)) orelse not (RealBall.isPositive (#conductor s)) then
      MathError.raiseError (MathError.Domain, "LFun.create", "conductor must be finite and positive")
    else
      {spec = s, meta = Generic}

  fun toSpec (l : t) : LSeries.spec = #spec l

  fun an (prec : int) (l : t, n : int) : ComplexBall.t vector =
    let
      val () = checkPrec ("LFun.an", prec)
    in
      if n < 0 then
        MathError.raiseError (MathError.Domain, "LFun.an", "n must be >= 0")
      else if n = 0 then Vector.fromList []
      else (#an (#spec l)) prec n
    end

  fun params (l : t) : {conductor : RealBall.t, weight : int, gammaShifts : ComplexBall.t list, rootNumber : ComplexBall.t option} =
    let val s = #spec l in
      {conductor = #conductor s, weight = #weight s, gammaShifts = #gammaShifts s, rootNumber = #rootNumber s}
    end

  (* ---- 1. riemannZeta ---- *)

  fun riemannZeta () : t =
    let
      val spec : LSeries.spec = {
        an = fn _ => fn n =>
          if n <= 0 then Vector.fromList []
          else Vector.tabulate (n, fn _ => ComplexBall.one),
        dualAn = NONE,
        gammaShifts = [ComplexBall.zero],
        weight = 1,
        conductor = RealBall.one,
        rootNumber = SOME ComplexBall.one,
        poles = [{pole = ComplexBall.one, principalPart = [ComplexBall.one]}]
      }
    in
      {spec = spec, meta = Zeta}
    end

  (* ---- 2. fromDirichlet ---- *)

  fun dirichletAnFn (gPrim : ZnStar.group, chiPrim : ZnStar.dchar) : int -> int -> ComplexBall.t vector =
    let
      val f = ZnStar.modulus gPrim
      val ord = ZnStar.charOrder (gPrim, chiPrim)
      val ordInt = IntInf.toInt ord
      val fIntOpt = if IntInf.<= (f, IntInf.fromInt 1000000) then SOME (IntInf.toInt f) else NONE
      val lastWp = ref 0
      val lastN = ref 0
      val lastVec : ComplexBall.t vector ref = ref (Vector.fromList [])
    in
      fn wp => fn nMax =>
        if nMax <= 0 then Vector.fromList []
        else if wp <= !lastWp andalso nMax <= !lastN then
          Vector.tabulate (nMax, fn i => Vector.sub (!lastVec, i))
        else
          let
            val twoPi = RealConst.tau wp
            val rootsU = Vector.tabulate (ordInt, fn j =>
              if j = 0 then ComplexBall.one
              else
                let
                  val ang = RealBall.mul wp (twoPi, RealBall.fromRational wp
                    (Rational.make (IntInf.fromInt j, ord)))
                in
                  ComplexElem.exp wp (ComplexBall.rect (RealBall.zero, ang))
                end)
            fun evalAt (x : IntInf.int) : ComplexBall.t =
              if gcdInf (x, f) <> z1 then ComplexBall.zero
              else
                let
                  val r = ZnStar.charEvalRat (gPrim, chiPrim, x)
                  val idx = Rational.num (Rational.* (r, Rational.fromIntInf ord))
                in
                  Vector.sub (rootsU, IntInf.toInt (modPos (idx, ord)))
                end
            val vec =
              case fIntOpt of
                SOME fInt =>
                  let
                    val periodLen = Int.min (fInt, nMax)
                    val base = Vector.tabulate (periodLen, fn i => evalAt (IntInf.fromInt (i + 1)))
                  in
                    Vector.tabulate (nMax, fn i => Vector.sub (base, i mod fInt))
                  end
              | NONE =>
                  sieveFromLocalComplex (wp, nMax, fn (p, maxE) =>
                    let val cp = evalAt p in
                      Vector.tabulate (maxE + 1, fn e =>
                        if e = 0 then ComplexBall.one
                        else ComplexBall.powInt wp (cp, IntInf.fromInt e))
                    end)
          in
            lastWp := wp;
            lastN := nMax;
            lastVec := vec;
            vec
          end
    end

  fun fromDirichlet (g : ZnStar.group, chi : ZnStar.dchar) : t =
    let
      val (gPrim, chiPrim) = ZnStar.charToPrimitive (g, chi)
      val f = ZnStar.modulus gPrim
    in
      if f = z1 then riemannZeta ()
      else
        let
          val isOdd = ZnStar.charIsOdd (gPrim, chiPrim)
          val ord = ZnStar.charOrder (gPrim, chiPrim)
          val isReal = IntInf.<= (ord, z2)
          val gammaShifts = [if isOdd then ComplexBall.one else ComplexBall.zero]
          val rootNumOpt = if isReal then SOME ComplexBall.one else NONE
          val anFn = dirichletAnFn (gPrim, chiPrim)
          val spec : LSeries.spec = {
            an = anFn,
            dualAn = NONE,
            gammaShifts = gammaShifts,
            weight = 1,
            conductor = RealBall.fromIntInf f,
            rootNumber = rootNumOpt,
            poles = []
          }
        in
          {spec = spec, meta = Dirichlet (gPrim, chiPrim)}
        end
    end

  (* ---- 3. fromNf ---- *)

  fun fromNf (k : Nf.t) : t =
    if Nf.degree k = 1 then riemannZeta ()
    else
      let
        val (r1, r2) = Nf.sign k
        val gammaShifts =
          List.tabulate (r1 + r2, fn _ => ComplexBall.zero) @
          List.tabulate (r2, fn _ => ComplexBall.one)
        val discAbs = IntInf.abs (Nf.fieldDisc k)
        val lastMax = ref 0
        val lastVec : ComplexBall.t vector ref = ref (Vector.fromList [])
        fun anFn (_ : int) (n : int) : ComplexBall.t vector =
          if n <= 0 then Vector.fromList []
          else if n <= !lastMax then
            Vector.tabulate (n, fn i => Vector.sub (!lastVec, i))
          else
            let
              val cs = Bnf.dirZetaK (k, n)
              val v = Vector.map ComplexBall.fromIntInf cs
            in
              lastMax := n;
              lastVec := v;
              v
            end
        val spec : LSeries.spec = {
          an = anFn,
          dualAn = NONE,
          gammaShifts = gammaShifts,
          weight = 1,
          conductor = RealBall.fromIntInf discAbs,
          rootNumber = SOME ComplexBall.one,
          poles = [{pole = ComplexBall.one, principalPart = []}]
        }
      in
        {spec = spec, meta = NfObj k}
      end

  (* ---- 4. fromHecke ---- *)

  fun solveIntSystemLocal (aMat : IntMat.t, rhs : IntInf.int vector) : IntInf.int vector option =
    let
      val m = IntMat.rows aMat
      val n = IntMat.cols aMat
      val {u, v, d} = IntMat.snfWithTransforms aMat
      val r = Vector.length d
      fun dotRow (mat, rowIdx, vec) =
        let
          fun go (j, acc) =
            if j >= Vector.length vec then acc
            else go (j + 1, IntInf.+ (acc, IntInf.* (IntMat.sub (mat, rowIdx, j), Vector.sub (vec, j))))
        in
          go (0, z0)
        end
      val uRhs = Vector.tabulate (m, fn i => dotRow (u, i, rhs))
      fun checkRow (i, acc) =
        if i >= m then SOME (List.rev acc)
        else
          let val ui = Vector.sub (uRhs, i) in
            if i >= r then
              if ui = z0 then checkRow (i + 1, acc) else NONE
            else
              let val di = Vector.sub (d, i) in
                if di = z0 then
                  if ui = z0 then checkRow (i + 1, z0 :: acc) else NONE
                else if IntInf.rem (ui, di) = z0 then
                  checkRow (i + 1, IntInf.quot (ui, di) :: acc)
                else NONE
              end
          end
    in
      case checkRow (0, []) of
        NONE => NONE
      | SOME yList =>
          let
            val yVec = Vector.tabulate (n, fn i => if i < List.length yList then List.nth (yList, i) else z0)
          in
            SOME (Vector.tabulate (n, fn i => dotRow (v, i, yVec)))
          end
    end

  fun projectRayChar (r : Bnr.t, chi : Bnr.ray_char, rPrim : Bnr.t) : Bnr.ray_char =
    let
      val g = Bnr.group r
      val gPrim = Bnr.group rPrim
      val cycPrim = AbelianGroup.cyc gPrim
      val rankPrim = List.length cycPrim
      val rankR = List.length (AbelianGroup.cyc g)
    in
      if rankPrim = 0 then []
      else
        let
          val mMap = Bnr.map (r, rPrim)
          val diagPrim = IntMat.diagonal (Vector.fromList cycPrim)
          val sysMat = IntMat.concatBlocks (Vector.fromList [Vector.fromList [mMap, diagPrim]])
        in
          List.tabulate (rankPrim, fn i =>
            let
              val rhs = Vector.tabulate (rankPrim, fn row => if row = i then z1 else z0)
              val sol =
                case solveIntSystemLocal (sysMat, rhs) of
                  SOME v => v
                | NONE => MathError.raiseError (MathError.Singular, "LFun.fromHecke",
                            "ray class projection failed")
              val preimage = List.tabulate (rankR, fn j => Vector.sub (sol, j))
              val q = AbelianGroup.charEvalRational (g, chi, preimage)
              val di = List.nth (cycPrim, i)
              val prod = Rational.* (q, Rational.fromIntInf di)
            in
              IntInf.mod (Rational.num prod, di)
            end)
        end
    end

  fun fromHecke (bnr : Bnr.t, chi : Bnr.ray_char) : t =
    let
      val bnf = Bnr.bnf bnr
      val k = Bnf.nf bnf
      val m0 = Bnr.conductorOfChar (bnr, chi)
      val rPrim =
        if m0 = Bnr.modulus bnr then bnr
        else Bnr.init (bnf, m0, false)
      val chiPrim =
        if m0 = Bnr.modulus bnr then chi
        else projectRayChar (bnr, chi, rPrim)
      val (f0, arch0) = m0
      val isTriv =
        Ideal.norm (k, f0) = Rational.one andalso
        not (Vector.exists (fn b => b) arch0) andalso
        List.all (fn c => c = z0) chiPrim
    in
      if isTriv then fromNf k
      else
        let
          val (r1, r2) = Nf.sign k
          val qRam = Vector.foldl (fn (b, acc) => if b then acc + 1 else acc) 0 arch0
          val zerosCount = (r1 - qRam) + r2
          val onesCount = qRam + r2
          val gammaShifts =
            List.tabulate (zerosCount, fn _ => ComplexBall.zero) @
            List.tabulate (onesCount, fn _ => ComplexBall.one)
          val dKAbs = IntInf.abs (Nf.fieldDisc k)
          val nF0 = Rational.num (Ideal.norm (k, f0))
          val condL = IntInf.* (dKAbs, nF0)
          val grpPrim = Bnr.group rPrim
          val cycPrim = AbelianGroup.cyc grpPrim
          val ordLcm = List.foldl lcmInf z1 cycPrim
          val ordInt = IntInf.toInt ordLcm
          val f0Facs = Ideal.factor (k, f0)
          fun isDivF0 (pr : Nf.prime_ideal) : bool =
            List.exists (fn (pr2, _) => pr2 = pr) f0Facs
          val primeCache : (IntInf.int * (int * int) list) list ref = ref []
          fun lookupPrimePairs (p : IntInf.int) : (int * int) list =
            case List.find (fn (q, _) => q = p) (!primeCache) of
              SOME (_, pairs) => pairs
            | NONE =>
                let
                  val prs = Ideal.primeDec (k, p, NONE)
                  val coprime = IntInf.rem (nF0, p) <> z0
                  val pairs = List.mapPartial (fn pr =>
                    if not coprime andalso isDivF0 pr then NONE
                    else
                      let
                        val coords = #coords (Bnr.isPrincipal (rPrim, Ideal.fromPrime (k, pr)))
                        val q = AbelianGroup.charEvalRational (grpPrim, chiPrim, coords)
                        val idx = Rational.num (Rational.* (q, Rational.fromIntInf ordLcm))
                      in
                        SOME (#f pr, IntInf.toInt (modPos (idx, ordLcm)))
                      end) prs
                in
                  primeCache := (p, pairs) :: (!primeCache);
                  pairs
                end
          val lastWp = ref 0
          val lastN = ref 0
          val lastVec : ComplexBall.t vector ref = ref (Vector.fromList [])
          fun anFn (wp : int) (nMax : int) : ComplexBall.t vector =
            if nMax <= 0 then Vector.fromList []
            else if wp <= !lastWp andalso nMax <= !lastN then
              Vector.tabulate (nMax, fn i => Vector.sub (!lastVec, i))
            else
              let
                val twoPi = RealConst.tau wp
                val rootsU = Vector.tabulate (ordInt, fn j =>
                  if j = 0 then ComplexBall.one
                  else
                    let
                      val ang = RealBall.mul wp (twoPi, RealBall.fromRational wp
                        (Rational.make (IntInf.fromInt j, ordLcm)))
                    in
                      ComplexElem.exp wp (ComplexBall.rect (RealBall.zero, ang))
                    end)
                val vec = sieveFromLocalComplex (wp, nMax, fn (p, maxE) =>
                  let
                    val pairs = List.filter (fn (fDeg, _) => fDeg <= maxE) (lookupPrimePairs p)
                    val loc = Array.array (maxE + 1, ComplexBall.zero)
                    val () = Array.update (loc, 0, ComplexBall.one)
                    val () = List.app (fn (fDeg, cIdx) =>
                      let
                        val cVal = Vector.sub (rootsU, cIdx)
                        fun upd e =
                          if e > maxE then ()
                          else
                            (Array.update (loc, e, ComplexBall.add wp (Array.sub (loc, e),
                               ComplexBall.mul wp (cVal, Array.sub (loc, e - fDeg))));
                             upd (e + 1))
                      in
                        upd fDeg
                      end) pairs
                  in
                    Array.vector loc
                  end)
              in
                lastWp := wp;
                lastN := nMax;
                lastVec := vec;
                vec
              end
          val spec : LSeries.spec = {
            an = anFn,
            dualAn = NONE,
            gammaShifts = gammaShifts,
            weight = 1,
            conductor = RealBall.fromIntInf condL,
            rootNumber = NONE,
            poles = []
          }
        in
          {spec = spec, meta = Generic}
        end
    end

  (* ---- 5. fromGChar ---- *)

  fun inferNfFromGChar (gc : GChar.t, chi : GChar.chi) : Nf.t =
    let
      val condIdl = GChar.conductor (gc, chi)
      val (hMat, _) = Ideal.toMatrix condIdl
      val deg = IntMat.rows hMat
      fun nfQ () = Nf.init {poly = IntPoly.x, prec = 128, partialMaxOrder = false}
      fun nfQi () = Nf.init {poly = IntPoly.fromCoeffs (Vector.fromList [z1, z0, z1]), prec = 128, partialMaxOrder = false}
      fun nfQz3 () = Nf.init {poly = IntPoly.fromCoeffs (Vector.fromList [z1, z1, z1]), prec = 128, partialMaxOrder = false}
      fun diffLogs (kTry : Nf.t, p : IntInf.int) : bool option =
        case Ideal.primeDec (kTry, p, NONE) of
          [prA, prB] =>
            (let
               val vA = GChar.log 128 (gc, Ideal.fromPrime (kTry, prA))
               val vB = GChar.log 128 (gc, Ideal.fromPrime (kTry, prB))
               val nLen = Int.min (Vector.length vA, Vector.length vB)
               fun anyDiff i =
                 if i >= nLen then false
                 else if not (RealBall.overlaps (Vector.sub (vA, i), Vector.sub (vB, i))) then true
                 else anyDiff (i + 1)
             in
               SOME (anyDiff 0)
             end handle _ => NONE)
        | _ => NONE
      fun testFieldMod12 (kTry : Nf.t, rem12 : IntInf.int, modulusSkip : IntInf.int) : bool =
        let
          fun go (p, tried) =
            if tried >= 20 then false
            else if IntInf.rem (modulusSkip, p) <> z0 andalso Prime.isPrime p then
              case diffLogs (kTry, p) of
                SOME b => b
              | NONE => go (IntInf.+ (p, IntInf.fromInt 12), Int.+ (tried, 1))
            else go (IntInf.+ (p, IntInf.fromInt 12), tried)
        in
          go (rem12, 0)
        end
    in
      if deg = 1 then nfQ ()
      else if deg = 2 then
        let
          val isMod1 =
            IntMat.sub (hMat, 0, 0) = z1 andalso IntMat.sub (hMat, 1, 1) = z1 andalso
            IntMat.sub (hMat, 0, 1) = z0 andalso IntMat.sub (hMat, 1, 0) = z0
          val fastOpt =
            if not isMod1 then NONE
            else
              case GChar.isAlgebraic (gc, chi) of
                SOME algVec =>
                  if Vector.length algVec = 2 then
                    let
                      val p = Vector.sub (algVec, 0)
                      val q = Vector.sub (algVec, 1)
                      val idVec = GChar.identify 128 (gc, chi)
                      val c0 = Vector.sub (idVec, 0)
                    in
                      if p = q then NONE
                      else
                        case RealBall.roundInt c0 of
                          SOME cInt =>
                            if cInt = z0 then NONE
                            else
                              let val ratio = IntInf.abs (IntInf.quot (IntInf.fromInt (q - p), cInt)) in
                                if ratio = z4 then SOME (nfQi ())
                                else if ratio = z6 orelse ratio = z3 then SOME (nfQz3 ())
                                else NONE
                              end
                        | NONE => NONE
                    end
                  else NONE
              | NONE => NONE
        in
          case fastOpt of
            SOME k => k
          | NONE =>
              let
                val condNorm = IntInf.abs (IntInf.* (IntMat.sub (hMat, 0, 0), IntMat.sub (hMat, 1, 1)))
                val kI = nfQi ()
              in
                if testFieldMod12 (kI, IntInf.fromInt 5, condNorm) then kI
                else
                  let
                    val k3 = nfQz3 ()
                  in
                    if testFieldMod12 (k3, IntInf.fromInt 7, condNorm) then k3
                    else
                      MathError.raiseError (MathError.Unsupported, "LFun.fromGChar",
                        "GChar.t does not expose Nf.t for general fields")
                  end
              end
        end
      else
        MathError.raiseError (MathError.Unsupported, "LFun.fromGChar",
          "GChar.t does not expose Nf.t for degree > 2")
    end

  fun fromGChar (gc : GChar.t, chi : GChar.chi) : t =
    let
      val k = inferNfFromGChar (gc, chi)
      val (r1, r2) = Nf.sign k
      val condIdl = GChar.conductor (gc, chi)
      val condNorm = Rational.num (Ideal.norm (k, condIdl))
      val condN = IntInf.* (IntInf.abs (Nf.fieldDisc k), condNorm)
      val dl = GChar.dualLog 128 (gc, chi)
      val lenDl = Vector.length dl
      val normSBall = Vector.sub (dl, lenDl - 1)
      val normSRat = PolyFactor.bestAppr (normSBall, IntInf.fromInt 1000000)
      val twoS = Rational.* (Rational.fromInt (~2), normSRat)
      val () =
        if Rational.isInt twoS then ()
        else MathError.raiseError (MathError.Domain, "LFun.fromGChar",
               "Grossencharacter 2*normS must be an integer")
      val shiftD = Rational.~ normSRat
      val wt = 1 + IntInf.toInt (Rational.num twoS)
      val nInfPlaces = r1 + r2
      val startPhi = lenDl - 1 - r2 - nInfPlaces
      val startK = lenDl - 1 - r2
      fun snapHalfRat (x : RealBall.t) : Rational.t option =
        let
          val x2 = RealBall.mul2Exp (x, z1)
          val tol = RealBall.mul2Exp (RealBall.one, IntInf.fromInt ~64)
        in
          case RealBall.roundInt x2 of
            SOME m =>
              let
                val r = Rational.make (m, z2)
                val diff = RealBall.abs (RealBall.sub 128 (x, RealBall.fromRational 128 r))
              in
                if RealBall.provablyLe (diff, tol) then SOME r else NONE
              end
          | NONE => NONE
        end
      fun snapZero (x : RealBall.t) : RealBall.t =
        let
          val tol = RealBall.mul2Exp (RealBall.one, IntInf.fromInt ~64)
        in
          if RealBall.containsZero x andalso RealBall.provablyLe (RealBall.abs x, tol) then RealBall.zero
          else x
        end
      fun mkExactOrBall (reBall : RealBall.t, imBall : RealBall.t) : ComplexBall.t =
        let
          val im0 = snapZero imBall
        in
          case (snapHalfRat reBall, RealBall.isZero im0) of
            (SOME r, true) => ComplexBall.fromRational 256 r
          | _ => ComplexBall.rect (reBall, im0)
        end
      val (qParity, realShifts) =
        if r1 = 1 andalso r2 = 0 then
          let
            val eOdd =
              if IntInf.<= (condNorm, z2) then 0
              else
                let
                  val m = IntInf.- (condNorm, z1)
                  val ev = GChar.eval 128 (gc, chi, Ideal.fromInt (k, m))
                  val unNorm = RealElem.exp 128 (RealBall.mul 128 (normSBall, RealElem.ln 128 (RealBall.fromIntInf m)))
                  val finVal = ComplexBall.scale 128 (unNorm, ev)
                in
                  if RealBall.isNegative (ComplexBall.re finVal) then 1 else 0
                end
            val reB = RealBall.sub 128 (RealBall.fromInt eOdd, RealBall.fromRational 128 shiftD)
          in
            (eOdd, [mkExactOrBall (reB, RealBall.zero)])
          end
        else
          (0, List.tabulate (r1, fn j =>
            let
              val phi = Vector.sub (dl, startPhi + j)
              val imShift = RealBall.mul 128 (RealConst.tau 128, phi)
              val reBall = RealBall.neg (RealBall.fromRational 128 shiftD)
            in
              mkExactOrBall (reBall, imShift)
            end))
      val cpxShifts = List.concat (List.tabulate (r2, fn j =>
        let
          val phi = Vector.sub (dl, startPhi + r1 + j)
          val kj = RealBall.abs (Vector.sub (dl, startK + j))
          val halfK = RealBall.mul2Exp (kj, IntInf.fromInt ~1)
          val reBall = RealBall.sub 128 (halfK, RealBall.fromRational 128 shiftD)
          val imShift = RealBall.mul 128 (RealConst.tau 128, phi)
          val v0 = mkExactOrBall (reBall, imShift)
          val v1 =
            case (snapHalfRat reBall, RealBall.isZero (snapZero imShift)) of
              (SOME r, true) => ComplexBall.fromRational 256 (Rational.+ (r, Rational.one))
            | _ => ComplexBall.add 128 (v0, ComplexBall.one)
        in
          [v0, v1]
        end))
      val gammaShifts = realShifts @ cpxShifts
      val isTrivialChar =
        condNorm = z1 andalso
        (if r1 = 1 andalso r2 = 0 then qParity = 0
         else
           let
             val kZero = r2 = 0 orelse RealBall.isZero (snapZero (Vector.sub (dl, startK)))
             val pZero = RealBall.isZero (snapZero (Vector.sub (dl, startPhi)))
           in
             kZero andalso pZero
           end)
      val poleLoc = ComplexBall.fromRational 256 (Rational.- (Rational.one, normSRat))
      val (polesSpec, rootOptSpec) =
        if isTrivialChar then
          let
            val pp = if r1 = 1 andalso r2 = 0 then [ComplexBall.one] else []
          in
            ([{pole = poleLoc, principalPart = pp}], SOME ComplexBall.one)
          end
        else ([], NONE)
      val gcRef = ref (gc, 128)
      fun ensureGcPrec wp =
        let val (curGc, curP) = !gcRef in
          if wp <= curP then curGc
          else
            let val nextGc = GChar.newPrec (curGc, wp) in
              gcRef := (nextGc, wp);
              nextGc
            end
        end
      val lastWp = ref 0
      val lastN = ref 0
      val lastVec : ComplexBall.t vector ref = ref (Vector.fromList [])
      fun anFn (wp : int) (nMax : int) : ComplexBall.t vector =
        if nMax <= 0 then Vector.fromList []
        else if wp <= !lastWp andalso nMax <= !lastN then
          Vector.tabulate (nMax, fn i => Vector.sub (!lastVec, i))
        else
          let
            val gcUse = ensureGcPrec (wp + 32)
            val vec = sieveFromLocalComplex (wp, nMax, fn (p, maxE) =>
              let
                val prs = Ideal.primeDec (k, p, NONE)
                val loc = Array.array (maxE + 1, ComplexBall.zero)
                val () = Array.update (loc, 0, ComplexBall.one)
                val () = List.app (fn pr =>
                  let val fDeg = #f pr in
                    if fDeg > maxE then ()
                    else
                      let
                        val prIdl = Ideal.fromPrime (k, pr)
                        val cVal =
                          if Ideal.valAt (k, condIdl, pr) > 0 then ComplexBall.zero
                          else GChar.eval wp (gcUse, chi, prIdl)
                        fun upd e =
                          if e > maxE then ()
                          else
                            (Array.update (loc, e, ComplexBall.add wp (Array.sub (loc, e),
                               ComplexBall.mul wp (cVal, Array.sub (loc, e - fDeg))));
                             upd (e + 1))
                      in
                        if ComplexBall.isZero cVal then () else upd fDeg
                      end
                  end) prs
              in
                Array.vector loc
              end)
          in
            lastWp := wp;
            lastN := nMax;
            lastVec := vec;
            vec
          end
      val spec : LSeries.spec = {
        an = anFn,
        dualAn = NONE,
        gammaShifts = gammaShifts,
        weight = wt,
        conductor = RealBall.fromIntInf condN,
        rootNumber = rootOptSpec,
        poles = polesSpec
      }
    in
      {spec = spec, meta = Generic}
    end

  (* ---- 6. fromEll ---- *)

  fun fromEll (e : Ell.curve_q) : t =
    {spec = Ell.lSeriesSpec e, meta = EllCurve e}

  (* ---- 7. fromGenus2 ---- *)

  fun intPolyFromRat (p : Rational.t vector) : IntPoly.t =
    IntPoly.fromCoeffs (Vector.map Rational.num p)

  fun ratPolyToFp (p : IntPoly.t, q : IntInf.int) : IntInf.int vector =
    let
      val d = IntPoly.degree p
      val cs = Vector.tabulate (d + 1, fn i => modPos (IntPoly.coeff (p, i), q))
      fun strip k =
        if k < 0 then Vector.fromList []
        else if Vector.sub (cs, k) <> z0 then Vector.tabulate (k + 1, fn i => Vector.sub (cs, i))
        else strip (k - 1)
    in
      if d < 0 then Vector.fromList [] else strip d
    end

  fun polyFromIntVec (cs : IntInf.int vector) : IntPoly.t =
    IntPoly.fromCoeffs cs

  fun fpPolyMul (a : IntInf.int vector, b : IntInf.int vector, p : IntInf.int) : IntInf.int vector =
    let
      val la = Vector.length a
      val lb = Vector.length b
    in
      if la = 0 orelse lb = 0 then Vector.fromList []
      else
        let
          val arr = Array.array (la + lb - 1, z0)
          fun li i =
            if i >= la then ()
            else
              let
                val ai = Vector.sub (a, i)
                fun lj j =
                  if j >= lb then ()
                  else
                    (Array.update (arr, i + j, modPos (IntInf.+ (Array.sub (arr, i + j),
                       IntInf.* (ai, Vector.sub (b, j))), p));
                     lj (j + 1))
              in
                lj 0; li (i + 1)
              end
          val () = li 0
          fun trim k =
            if k < 0 then Vector.fromList []
            else if Array.sub (arr, k) <> z0 then Vector.tabulate (k + 1, fn i => Array.sub (arr, i))
            else trim (k - 1)
        in
          trim (la + lb - 2)
        end
    end

  fun fpPolyRem (a : IntInf.int vector, b : IntInf.int vector, p : IntInf.int) : IntInf.int vector =
    let
      val db = Vector.length b - 1
      val invLb = invModP ("fpPolyRem", Vector.sub (b, db), p)
      val arr = Array.tabulate (Vector.length a, fn i => modPos (Vector.sub (a, i), p))
      fun loop k =
        if k < db then ()
        else
          let val ak = Array.sub (arr, k) in
            if ak <> z0 then
              let
                val qk = modPos (IntInf.* (ak, invLb), p)
                fun subJ j =
                  if j > db then ()
                  else
                    (Array.update (arr, k - db + j,
                       modPos (IntInf.- (Array.sub (arr, k - db + j), IntInf.* (qk, Vector.sub (b, j))), p));
                     subJ (j + 1))
              in
                subJ 0
              end
            else ();
            loop (k - 1)
          end
      val () = loop (Vector.length a - 1)
      fun trim k =
        if k < 0 then Vector.fromList []
        else if Array.sub (arr, k) <> z0 then Vector.tabulate (k + 1, fn i => Array.sub (arr, i))
        else trim (k - 1)
    in
      trim (Int.min (db - 1, Vector.length a - 1))
    end

  fun fpPolyIsSquare (e : IntInf.int vector, fIrr : IntInf.int vector, p : IntInf.int) : bool =
    let
      val ff = FiniteField.fromPoly (p, fIrr)
      val eElt = FiniteField.fromCoeffs (ff, e)
    in
      Option.isSome (FiniteField.sqrtOpt (ff, eElt))
    end

  fun ellCharPolyModP (coeffs : IntInf.int vector, p : IntInf.int) : IntPoly.t =
    (* Curve y^2 = Q(x) mod p with deg Q in {3, 4} -> elliptic curve L-factor *)
    let
      val ff = FiniteField.init (p, 1)
      val degQ = Vector.length coeffs - 1
      fun mkElt c = FiniteField.ofInt (ff, c)
      (* Count affine + infinity points over F_p *)
      val pInt = IntInf.toInt p
      fun evalAt x =
        let
          fun go (i, acc) =
            if i < 0 then acc
            else go (i - 1, modPos (IntInf.+ (IntInf.* (acc, x), Vector.sub (coeffs, i)), p))
        in
          go (degQ, z0)
        end
      val nPts =
        let
          fun loop (x, acc) =
            if x >= pInt then acc
            else
              let
                val y2 = evalAt (IntInf.fromInt x)
                val add =
                  if y2 = z0 then 1
                  else
                    case FiniteField.sqrtOpt (ff, mkElt y2) of
                      SOME _ => 2
                    | NONE => 0
              in
                loop (x + 1, acc + add)
              end
          val nAff = loop (0, 0)
          val nInf =
            if degQ = 3 then 1
            else
              let val lc = Vector.sub (coeffs, 4) in
                case FiniteField.sqrtOpt (ff, mkElt lc) of
                  SOME _ => 2
                | NONE => 0
              end
        in
          IntInf.fromInt (nAff + nInf)
        end
      val ap = IntInf.- (IntInf.+ (p, z1), nPts)
    in
      (* Euler factor 1 - ap*T + p*T^2 *)
      IntPoly.fromCoeffs (Vector.fromList [z1, IntInf.~ ap, p])
    end

  fun parseGenus2RankFromType (stStr : string, nuStr : string) : int * int =
    (* Determine abelian rank ra and toric rank rt from Liu's local type *)
    if String.isPrefix "[I{0-0-0}]" nuStr then (2, 0)
    else if String.isPrefix "[I{0}-I{0}-" nuStr then (2, 0)
    else if String.isPrefix "[I{0}-II" nuStr orelse
            String.isPrefix "[I{0}-III" nuStr orelse
            String.isPrefix "[I{0}-IV" nuStr orelse
            String.isPrefix "[I{0}-I*{0}" nuStr orelse
            String.isPrefix "[II]" nuStr orelse
            String.isPrefix "[2I{0}-" nuStr then (1, 0)
    else if String.isPrefix "[I{0}-I{" nuStr then (1, 1)
    else if String.isPrefix "[I{" nuStr then
      (* [I{n-0-0}] -> (1,1); [I{n-m-0}] / [I{n-m-k}] -> (0,2); [I{n}-...] -> (0,1) *)
      if String.isSubstring "-0-0}]" nuStr then (1, 1)
      else if String.isSubstring "}-" nuStr then
        if String.isSubstring "I*{0}" nuStr then (1, 0) else (0, 1)
      else (0, 2)
    else if String.isPrefix "[2I{" nuStr then (0, 1)
    else if String.isPrefix "[II{" nuStr orelse
            String.isPrefix "[IV-II{" nuStr orelse
            String.isPrefix "[IV*-II{" nuStr then
      if String.isSubstring "}-II" nuStr orelse String.isSubstring "}-III" nuStr orelse
         String.isSubstring "}-IV" nuStr then (0, 1)
      else if String.isPrefix "[II{" nuStr andalso not (String.isSubstring "}-" nuStr) then (0, 1)
      else if String.isPrefix "[IV-II{" nuStr orelse String.isPrefix "[IV*-II{" nuStr then (0, 1)
      else (0, 0)
    else if String.isPrefix "[wild-2]" nuStr then
      if stStr = "2" then (1, 1) else (0, 1)
    else (0, 0)

  fun genus2SemistableEulerOdd (hPoly : IntPoly.t, p : IntInf.int) : IntPoly.t =
    (* Port of PARI genus2_eulerfact_semistable for odd prime p *)
    let
      val hRed = ratPolyToFp (hPoly, p)
      val degH = Vector.length hRed - 1
      val dMiss = 6 - degH
      val vMiss = dMiss div 2
      val wMiss = dMiss mod 2
      val (lc, facs) = PolyCtx.factorModPrime (p, polyFromIntVec hRed)
      val leadH = modPos (lc, p)
      val (sqPartFactors, oddMultFactors) = List.foldr (fn ((fi, e), (sqAcc, oddAcc)) =>
        let
          val sqA = if e >= 2 then fi :: sqAcc else sqAcc
          val odA = if e mod 2 = 1 then fi :: oddAcc else oddAcc
        in
          (sqA, odA)
        end) ([], []) facs
      val qPoly = List.foldl (fn (fi, acc) => IntPoly.mul (acc, fi)) (IntPoly.const leadH) oddMultFactors
      val qVec = ratPolyToFp (qPoly, p)
      val degQ = Vector.length qVec - 1
      fun oneMinusXd d =
        IntPoly.fromCoeffs (Vector.tabulate (d + 1, fn i => if i = 0 then z1 else if i = d then IntInf.~ z1 else z0))
      val abe =
        if degQ >= 5 then
          let
            val cp = Hyperell.charPoly ({p = Vector.map Rational.fromIntInf qVec, q = Vector.fromList []}, p)
          in
            IntPoly.recip cp
          end
        else if degQ >= 3 then ellCharPolyModP (qVec, p)
        else IntPoly.one
      val ki =
        if degQ <> 0 then oneMinusXd 1
        else if Option.isSome (FiniteField.sqrtOpt (FiniteField.init (p, 1), FiniteField.ofInt (FiniteField.init (p, 1), Vector.sub (qVec, 0)))) then
          IntPoly.pow (oneMinusXd 1, 2)
        else oneMinusXd 2
      val (kp, kq) = List.foldl (fn (fi, (kpAcc, kqAcc)) =>
        let
          val d = IntPoly.degree fi
          val fiVec = ratPolyToFp (fi, p)
          val rem = fpPolyRem (qVec, fiVec, p)
          val kqf =
            if Vector.length rem = 0 then oneMinusXd d
            else if fpPolyIsSquare (rem, fiVec, p) then IntPoly.pow (oneMinusXd d, 2)
            else oneMinusXd (2 * d)
        in
          (IntPoly.mul (kpAcc, oneMinusXd d), IntPoly.mul (kqAcc, kqf))
        end) (IntPoly.one, IntPoly.one) sqPartFactors
      val (kpFin, kqFin) =
        if vMiss > 0 then
          let
            val kqoo =
              if wMiss = 1 then oneMinusXd 1
              else
                let val ff = FiniteField.init (p, 1) in
                  if Option.isSome (FiniteField.sqrtOpt (ff, FiniteField.ofInt (ff, Vector.sub (qVec, degQ)))) then
                    IntPoly.pow (oneMinusXd 1, 2)
                  else oneMinusXd 2
                end
          in
            (IntPoly.mul (kp, oneMinusXd 1), IntPoly.mul (kq, kqoo))
          end
        else (kp, kq)
      val numTor = IntPoly.mul (oneMinusXd 1, kqFin)
      val denTor = IntPoly.mul (ki, kpFin)
    in
      case IntPoly.exactDiv (numTor, denTor) of
        SOME tor => IntPoly.mul (abe, tor)
      | NONE => abe
    end

  fun genus2BadEulerOdd (cMin : Rational.t Hyperell.curve, p : IntInf.int, ra : int, rt : int) : IntPoly.t =
    let
      val targetDeg = 2 * ra + rt
    in
      if targetDeg = 0 then IntPoly.one
      else
        let
          val pZ = intPolyFromRat (#p cMin)
          val qZ = intPolyFromRat (#q cMin)
          val hPoly = IntPoly.add (IntPoly.scale (z4, pZ), IntPoly.mul (qZ, qZ))
          val cand = genus2SemistableEulerOdd (hPoly, p)
        in
          if IntPoly.degree cand = targetDeg then cand
          else
            (* Try extremal integral models at p *)
            let
              val extModels = Hyperell.extremalModels (cMin, p)
              val res = List.foldl (fn ((cm, _), acc) =>
                let
                  val pm = intPolyFromRat (#p cm)
                  val qm = intPolyFromRat (#q cm)
                  val hm = IntPoly.add (IntPoly.scale (z4, pm), IntPoly.mul (qm, qm))
                in
                  IntPoly.mul (acc, genus2SemistableEulerOdd (hm, p))
                end) IntPoly.one extModels
            in
              if IntPoly.degree res = targetDeg then res else cand
            end
        end
    end

  fun genus2BadEuler2 (cMin : Rational.t Hyperell.curve, ra : int, rt : int) : IntPoly.t =
    let
      val targetDeg = 2 * ra + rt
    in
      if targetDeg = 0 then IntPoly.one
      else
        let
          val extModels = Hyperell.extremalModels (cMin, z2)
          fun eulerOne (c : Rational.t Hyperell.curve) : IntPoly.t =
            let
              val pZ = intPolyFromRat (#p c)
              val qZ = intPolyFromRat (#q c)
              (* Try direct charPoly if semistable over F_2 *)
              fun oneMinusXd d =
                IntPoly.fromCoeffs (Vector.tabulate (d + 1, fn i => if i = 0 then z1 else if i = d then IntInf.~ z1 else z0))
              val qF2 = ratPolyToFp (qZ, z2)
              val pF2 = ratPolyToFp (pZ, z2)
              val dQ = Vector.length qF2 - 1
              val dP = Vector.length pF2 - 1
            in
              if dQ < 0 then IntPoly.one
              else if (dQ = 3 orelse dP >= 5) andalso
                      (Hyperell.charPoly (c, z2) handle MathError.Error _ => IntPoly.zero) <> IntPoly.zero then
                IntPoly.recip (Hyperell.charPoly (c, z2))
              else oneMinusXd (Int.min (targetDeg, 1))
            end
          val res = List.foldl (fn ((cm, _), acc) => IntPoly.mul (acc, eulerOne cm)) IntPoly.one extModels
        in
          if IntPoly.degree res = targetDeg then res
          else IntPoly.one
        end
    end

  fun fromGenus2 (c : Rational.t Hyperell.curve) : t =
    let
      val gr = Hyperell.genus2Red (c, NONE)
      val cMin = #minimalModel gr
      val cond = #conductor gr
      val badMap = List.map (fn (p, stStr, nuStr) =>
        let
          val (ra, rt) = parseGenus2RankFromType (stStr, nuStr)
          val lp = if p = z2 then genus2BadEuler2 (cMin, ra, rt) else genus2BadEulerOdd (cMin, p, ra, rt)
        in
          (p, lp)
        end) (#localTypes gr)
      val minDisc = Rational.num (Hyperell.discQ cMin)
      val primeCache : (IntInf.int * IntPoly.t) list ref = ref badMap
      fun eulerAt (p : IntInf.int) : IntPoly.t =
        case List.find (fn (q, _) => q = p) (!primeCache) of
          SOME (_, ep) => ep
        | NONE =>
            let
              val ep =
                if IntInf.rem (minDisc, p) = z0 then IntPoly.one
                else IntPoly.recip (Hyperell.genus2CharPoly (cMin, p))
            in
              primeCache := (p, ep) :: (!primeCache);
              ep
            end
      val lastMax = ref 0
      val lastVec : ComplexBall.t vector ref = ref (Vector.fromList [])
      fun anFn (_ : int) (nMax : int) : ComplexBall.t vector =
        if nMax <= 0 then Vector.fromList []
        else if nMax <= !lastMax then
          Vector.tabulate (nMax, fn i => Vector.sub (!lastVec, i))
        else
          let
            val cs = sieveFromLocalInt (nMax, fn (p, maxE) =>
              let val ep = eulerAt p in
                invUnitIntPolyTrunc (IntPoly.toCoeffs ep, maxE)
              end)
            val v = Vector.map ComplexBall.fromIntInf cs
          in
            lastMax := nMax;
            lastVec := v;
            v
          end
      val spec : LSeries.spec = {
        an = anFn,
        dualAn = NONE,
        gammaShifts = [ComplexBall.zero, ComplexBall.zero, ComplexBall.one, ComplexBall.one],
        weight = 2,
        conductor = RealBall.fromIntInf cond,
        rootNumber = NONE,
        poles = []
      }
    in
      {spec = spec, meta = Generic}
    end

  (* ---- 8. fromMf ---- *)

  fun fromMf (s : ModForm.space, f : ModForm.form) : t =
    {spec = ModForm.lSeriesSpec (s, f), meta = ModFormObj (s, f)}

  (* ---- 9. fromEtaQuo ---- *)

  fun fromEtaQuo (pairs : (int * int) list) : t =
    let
      val f = ModForm.fromEtaQuo pairs
      val (p, _) = ModForm.params f
      val w = #weight p
      val lvl = #level p
      val () =
        if Rational.isInt w andalso Rational.>= (w, Rational.one) then ()
        else MathError.raiseError (MathError.Domain, "LFun.fromEtaQuo", "weight must be a positive integer")
      val k = IntInf.toInt (Rational.num w)
      (* Merge pairs and check cuspidality and self-duality *)
      fun insertP ((d, r), acc) =
        case acc of
          [] => if r = 0 then [] else [(d, r)]
        | (d', r') :: rest =>
            if d = d' then
              let val s = r + r' in if s = 0 then rest else (d, s) :: rest end
            else if d < d' then (d, r) :: acc
            else (d', r') :: insertP ((d, r), rest)
      val merged = List.foldl insertP [] pairs
      val lvlDivs = FactorInt.divisors (IntInf.fromInt lvl)
      val isCuspidal =
        let
          fun chk idx =
            if idx >= Vector.length lvlDivs then true
            else
              let
                val c = IntInf.toInt (Vector.sub (lvlDivs, idx))
                val s = List.foldl (fn ((d, r), acc) =>
                  let val g = gcdInt (c, d) in
                    Rational.+ (acc, Rational.make (IntInf.fromInt (g * g * r), IntInf.fromInt d))
                  end) Rational.zero merged
              in
                Rational.> (s, Rational.zero) andalso chk (idx + 1)
              end
        in
          chk 0
        end
      val () =
        if isCuspidal then ()
        else MathError.raiseError (MathError.Domain, "LFun.fromEtaQuo", "eta quotient must be cuspidal")
      val invMerged = List.foldl (fn ((d, r), acc) => insertP ((lvl div d, r), acc)) [] merged
      val () =
        if merged = invMerged then ()
        else MathError.raiseError (MathError.Domain, "LFun.fromEtaQuo", "eta quotient must be self-dual")
      val lastMax = ref 0
      val lastVec : ComplexBall.t vector ref = ref (Vector.fromList [])
      fun anFn (prec : int) (nMax : int) : ComplexBall.t vector =
        if nMax <= 0 then Vector.fromList []
        else if nMax <= !lastMax then
          Vector.tabulate (nMax, fn i => Vector.sub (!lastVec, i))
        else
          let
            val cs = ModForm.coefs (f, nMax, NONE)
            val v = Vector.tabulate (nMax, fn i =>
              let val c = Vector.sub (cs, i + 1) in
                ComplexBall.fromRational prec (RatPoly.coeff (c, 0))
              end)
          in
            lastMax := nMax;
            lastVec := v;
            v
          end
      val spec : LSeries.spec = {
        an = anFn,
        dualAn = NONE,
        gammaShifts = [ComplexBall.zero, ComplexBall.one],
        weight = k,
        conductor = RealBall.fromInt lvl,
        rootNumber = SOME ComplexBall.one,
        poles = []
      }
    in
      {spec = spec, meta = Generic}
    end

  (* ---- 10. fromQf ---- *)

  fun matIsEven (m : IntMat.t) : bool =
    let
      val n = IntMat.rows m
      fun chk i =
        if i >= n then true
        else IntInf.rem (IntMat.sub (m, i, i), z2) = z0 andalso chk (i + 1)
    in
      chk 0
    end

  fun fromQf (gram : IntMat.t) : t =
    let
      val n = IntMat.rows gram
      val cols = IntMat.cols gram
      val () =
        if n < 1 orelse n <> cols then
          MathError.raiseError (MathError.Domain, "LFun.fromQf", "gram matrix must be non-empty square")
        else if n mod 2 <> 0 then
          MathError.raiseError (MathError.Domain, "LFun.fromQf", "gram matrix rank must be even")
        else ()
      val isSym =
        let
          fun chk (i, j) =
            if i >= n then true
            else if j >= n then chk (i + 1, 0)
            else IntMat.sub (gram, i, j) = IntMat.sub (gram, j, i) andalso chk (i, j + 1)
        in
          chk (0, 0)
        end
      val () =
        if isSym then ()
        else MathError.raiseError (MathError.Domain, "LFun.fromQf", "gram matrix must be symmetric")
      val (pos, neg) = QuadForm.sign (RatMat.fromIntMat gram)
      val () =
        if pos = n andalso neg = 0 then ()
        else MathError.raiseError (MathError.Domain, "LFun.fromQf", "gram matrix must be positive definite")
      (* Primitive part *)
      val content =
        let
          fun go (i, j, g) =
            if i >= n then g
            else if j >= n then go (i + 1, 0, g)
            else go (i, j + 1, gcdInf (g, IntMat.sub (gram, i, j)))
        in
          go (0, 0, z0)
        end
      val m0 =
        if content <= z1 then gram
        else IntMat.tabulate (n, n, fn (i, j) => IntInf.quot (IntMat.sub (gram, i, j), content))
      val mEven = if matIsEven m0 then m0 else IntMat.scale (z2, m0)
      val detM = IntMat.det mEven
      val adjM = IntMat.adjoint mEven
      val adjContent =
        let
          fun go (i, j, g) =
            if i >= n then g
            else if j >= n then go (i + 1, 0, g)
            else go (i, j + 1, gcdInf (g, IntMat.sub (adjM, i, j)))
        in
          go (0, 0, z0)
        end
      val gDiv = gcdInf (detM, adjContent)
      val mi0 = IntMat.tabulate (n, n, fn (i, j) => IntInf.quot (IntMat.sub (adjM, i, j), gDiv))
      val d0 = IntInf.quot (detM, gDiv)
      val (mi, d) =
        if matIsEven mi0 then (mi0, d0)
        else (IntMat.scale (z2, mi0), IntInf.* (z2, d0))
      val k = n div 2
      val dRat = Rational./ (Rational.pow (Rational.fromIntInf d, k), Rational.fromIntInf detM)
      val eno =
        case ratIsSquare dRat of
          SOME r => ComplexBall.fromRational 256 r
        | NONE => ComplexBall.fromRealBall (RealBall.sqrt 256 (RealBall.fromRational 256 dRat))
      fun makeQfAn (mat : IntMat.t) : int -> int -> ComplexBall.t vector =
        let
          val lastN = ref 0
          val lastVec : ComplexBall.t vector ref = ref (Vector.fromList [])
        in
          fn _ => fn nMax =>
            if nMax <= 0 then Vector.fromList []
            else if nMax <= !lastN then
              Vector.tabulate (nMax, fn i => Vector.sub (!lastVec, i))
            else
              let
                val reps = Lattice.qfRep {gram = mat, bound = nMax, oddOnly = false}
                val v = Vector.map (fn c => ComplexBall.fromIntInf (IntInf.* (z2, c))) reps
              in
                lastN := nMax;
                lastVec := v;
                v
              end
        end
      val anFn = makeQfAn mEven
      val dualAnOpt = if mi = mEven then NONE else SOME (makeQfAn mi)
      val poles = [
        {pole = ComplexBall.fromInt k, principalPart = [ComplexBall.mul2Exp (eno, z1)]},
        {pole = ComplexBall.zero, principalPart = [ComplexBall.fromInt (~2)]}
      ]
      val spec : LSeries.spec = {
        an = anFn,
        dualAn = dualAnOpt,
        gammaShifts = [ComplexBall.zero, ComplexBall.one],
        weight = k,
        conductor = RealBall.fromIntInf d,
        rootNumber = SOME eno,
        poles = poles
      }
    in
      {spec = spec, meta = Generic}
    end

  (* ---- 11. fromArtin ---- *)

  fun findConjElem (k : Nf.t, gal : Galois.t) : Perm.t =
    let
      val grp = Galois.group gal
      val ord2 = List.filter (fn g => Perm.order g = z2) grp
      fun hasRealRoot (g : Perm.t) : bool =
        let
          val (pol, _) = Galois.fixedField (gal, {gens = [g], orders = [2]})
        in
          PolyFactor.sturmCount (RatPoly.fromIntPoly pol, NONE) > 0
        end
    in
      case List.find hasRealRoot ord2 of
        SOME g => g
      | NONE => MathError.raiseError (MathError.Domain, "LFun.fromArtin", "cannot find complex conjugation in Galois group")
    end

  fun fastRamGroups (k : Nf.t, grp : Perm.t list, galAutos : RatPoly.t list,
                     getAutoImg : int * int -> Nf.elt, basis : Nf.elt vector,
                     pr : Nf.prime_ideal) : Perm.t list list =
    let
      val n = Nf.degree k
      val p = #p pr
      val eRam = #e pr
      val eInf = IntInf.fromInt eRam
      val mp = Nf.modPrInit (k, pr)
      val basisMod = Vector.tabulate (n, fn j => Nf.modPr (k, Vector.sub (basis, j), mp))
      fun isInInertia (idx : int) : bool =
        let
          fun chk j =
            if j >= n then true
            else Nf.modPr (k, getAutoImg (idx, j), mp) = Vector.sub (basisMod, j) andalso chk (j + 1)
        in
          chk 0
        end
      val indexed = ListPair.zip (List.tabulate (List.length grp, fn i => i), grp)
      val g0Pairs =
        if eRam <= 1 then
          List.filter (fn (_, gp) => Perm.order gp = z1) indexed
        else
          let
            fun collect (_, acc) = acc
            fun scan ([], acc) = List.rev acc
              | scan ((idx, gp) :: rest, acc) =
                  if List.length acc >= eRam then List.rev acc
                  else
                    let val ord = Perm.order gp in
                      if ord = z1 orelse (IntInf.rem (eInf, ord) = z0 andalso isInInertia idx) then
                        scan (rest, (idx, gp) :: acc)
                      else scan (rest, acc)
                    end
            val _ = collect
          in
            scan (indexed, [])
          end
      val g0 = List.map #2 g0Pairs
      val antiRaw = #antiUniformizer pr
      val antiCoords = Nf.toCoords antiRaw
      val hasAnti = not (Vector.all Rational.isZero antiCoords)
      val tauOpt =
        if not hasAnti then NONE
        else
          let
            val pElt = Nf.algToBasis (k, RatPoly.const (Rational.fromIntInf p))
          in
            if Vector.all (fn r => Rational.den r = z1) antiCoords then SOME (Nf.eltDiv (k, antiRaw, pElt))
            else SOME antiRaw
          end
      fun fastEltVal (x : Nf.elt) : int option =
        case tauOpt of
          NONE => Nf.eltVal (k, x, pr)
        | SOME tau =>
            let
              val cs = Nf.toCoords x
            in
              if Vector.all Rational.isZero cs then NONE
              else if not (Vector.all (fn r => Rational.den r = z1) cs) then Nf.eltVal (k, x, pr)
              else
                let
                  fun stripP (curCoords, vAcc) =
                    if Vector.all (fn r => IntInf.rem (Rational.num r, p) = z0) curCoords then
                      stripP (Vector.map (fn r => Rational.fromIntInf (IntInf.quot (Rational.num r, p))) curCoords, vAcc + eRam)
                    else (Nf.fromCoords curCoords, vAcc)
                  val (x0, v0) = stripP (cs, 0)
                  fun stepTau (cur, vAcc) =
                    let
                      val nxt = Nf.eltMul (k, cur, tau)
                      val nxtCs = Nf.toCoords nxt
                    in
                      if Vector.all (fn r => Rational.den r = z1) nxtCs then
                        stepTau (nxt, vAcc + 1)
                      else vAcc
                    end
                in
                  SOME (stepTau (x0, v0))
                end
            end
      val ramCache : (Perm.t * int option) list ref = ref []
      fun ramVal (idx : int, gp : Perm.t) : int option =
        case List.find (fn (g, _) => g = gp) (!ramCache) of
          SOME (_, v) => v
        | NONE =>
            let
              val ord = Perm.order gp
              val res =
                if ord = z1 then NONE
                else if IntInf.rem (ord, p) <> z0 then SOME 1
                else
                  let
                    fun loop (j, minV) =
                      if j >= n then minV
                      else
                        let
                          val wj = Vector.sub (basis, j)
                          val diff = Nf.eltSub (k, getAutoImg (idx, j), wj)
                        in
                          case fastEltVal diff of
                            NONE => loop (j + 1, minV)
                          | SOME v =>
                              let
                                val nextMin =
                                  case minV of
                                    NONE => SOME v
                                  | SOME cur => SOME (Int.min (cur, v))
                              in
                                if nextMin = SOME 1 then SOME 1 else loop (j + 1, nextMin)
                              end
                        end
                  in
                    loop (0, NONE)
                  end
              val gpInv = Perm.inv gp
            in
              ramCache := (gp, res) :: (gpInv, res) :: (!ramCache);
              res
            end
      val g0Vals = List.map (fn (idx, gp) => (gp, ramVal (idx, gp))) g0Pairs
      val vMax = List.foldl (fn ((_, vOpt), acc) =>
        case vOpt of NONE => acc | SOME v => Int.max (acc, v)) 0 g0Vals
      fun buildHigher i =
        if i >= vMax then []
        else
          let
            val gi = List.mapPartial (fn (gp, vOpt) =>
              case vOpt of
                NONE => SOME gp
              | SOME v => if v >= i + 1 then SOME gp else NONE) g0Vals
          in
            gi :: buildHigher (i + 1)
          end
      val _ = galAutos
    in
      g0 :: buildHigher 1
    end

  fun findRamFrob (k : Nf.t, grp : Perm.t list, galAutos : RatPoly.t list,
                   getAutoImg : int * int -> Nf.elt, basis : Nf.elt vector,
                   pr : Nf.prime_ideal) : Perm.t =
    let
      val n = Nf.degree k
      val p = #p pr
      val fDeg = #f pr
      val eRam = #e pr
      val mp = Nf.modPrInit (k, pr)
      val basisPows = Vector.tabulate (n, fn j =>
        Nf.modPr (k, Nf.eltPowModPr (k, Vector.sub (basis, j), p, mp), mp))
      val fullDecomp = Int.* (eRam, fDeg) = n
      val genPr = #gen pr
      fun isInDecomp (sigma : RatPoly.t) : bool =
        if fullDecomp then true
        else
          let val img = Nf.galoisApply (k, sigma, genPr) in
            case Nf.eltVal (k, img, pr) of
              SOME v => v >= 1
            | NONE => true
          end
      val fInf = IntInf.fromInt fDeg
      fun isFrob (idx : int, gp : Perm.t, sigma : RatPoly.t) : bool =
        if IntInf.rem (Perm.order gp, fInf) <> z0 then false
        else
          let
            fun chk j =
              if j >= n then true
              else Nf.modPr (k, getAutoImg (idx, j), mp) = Vector.sub (basisPows, j) andalso chk (j + 1)
          in
            chk 0 andalso isInDecomp sigma
          end
      val indexed = ListPair.zip (List.tabulate (List.length grp, fn i => i), ListPair.zip (grp, galAutos))
    in
      case List.find (fn (idx, (gp, sigma)) => isFrob (idx, gp, sigma)) indexed of
        SOME (_, (gp, _)) => gp
      | NONE => MathError.raiseError (MathError.Domain, "LFun.fromArtin", "Frobenius lift not found in decomposition group")
    end

  (* Fast F_p[x] unramified Frobenius finder when p does not divide disc(pol_K) or auto denoms. *)
  fun fpTrim (p : IntInf.int, v : IntInf.int vector) : IntInf.int vector =
    let
      val v0 = Vector.map (fn c => modPos (c, p)) v
      fun top k = if k < 0 then 0 else if Vector.sub (v0, k) <> z0 then k + 1 else top (k - 1)
      val n = top (Vector.length v0 - 1)
    in
      Vector.tabulate (n, fn i => Vector.sub (v0, i))
    end

  fun fpDeriv (p : IntInf.int, v : IntInf.int vector) : IntInf.int vector =
    let
      val n = Vector.length v
    in
      if n <= 1 then Vector.fromList []
      else fpTrim (p, Vector.tabulate (n - 1, fn i => IntInf.* (IntInf.fromInt (i + 1), Vector.sub (v, i + 1))))
    end

  fun fpRem (p : IntInf.int, a : IntInf.int vector, b : IntInf.int vector) : IntInf.int vector =
    let
      val b0 = fpTrim (p, b)
      val db = Vector.length b0 - 1
      val invLb = invModP ("LFun.fromArtin", Vector.sub (b0, db), p)
      val arr = Array.tabulate (Vector.length a, fn i => modPos (Vector.sub (a, i), p))
      fun step k =
        if k < db then ()
        else
          let val ck = Array.sub (arr, k) in
            if ck <> z0 then
              let
                val q = IntInf.mod (IntInf.* (ck, invLb), p)
                fun subJ j =
                  if j > db then ()
                  else
                    let
                      val idx = k - db + j
                      val nv = IntInf.mod (IntInf.- (Array.sub (arr, idx), IntInf.* (q, Vector.sub (b0, j))), p)
                    in
                      Array.update (arr, idx, nv);
                      subJ (j + 1)
                    end
              in
                subJ 0
              end
            else ();
            step (k - 1)
          end
    in
      step (Vector.length a - 1);
      fpTrim (p, Array.vector arr)
    end

  fun fpGcdDeg (p : IntInf.int, a : IntInf.int vector, b : IntInf.int vector) : int =
    let
      fun go (x, y) =
        let val y0 = fpTrim (p, y) in
          if Vector.length y0 = 0 then Vector.length (fpTrim (p, x)) - 1
          else go (y0, fpRem (p, x, y0))
        end
    in
      go (fpTrim (p, a), b)
    end

  fun fpMulMod (p : IntInf.int, a : IntInf.int vector, b : IntInf.int vector, m : IntInf.int vector) : IntInf.int vector =
    let
      val la = Vector.length a
      val lb = Vector.length b
    in
      if la = 0 orelse lb = 0 then Vector.fromList []
      else
        let
          val arr = Array.array (la + lb - 1, z0)
          fun li i =
            if i >= la then ()
            else
              let val ai = Vector.sub (a, i)
                  fun lj j =
                    if j >= lb then ()
                    else
                      (Array.update (arr, i + j, IntInf.+ (Array.sub (arr, i + j), IntInf.* (ai, Vector.sub (b, j))));
                       lj (j + 1))
              in
                if ai <> z0 then lj 0 else ();
                li (i + 1)
              end
        in
          li 0;
          fpRem (p, Array.vector arr, m)
        end
    end

  fun fpPowXMod (p : IntInf.int, m : IntInf.int vector) : IntInf.int vector =
    let
      val xVec = Vector.fromList [z0, z1]
      fun go (_, k, acc) =
        if k = z0 then acc
        else
          let
            val acc' = if IntInf.rem (k, z2) = z1 then fpMulMod (p, acc, xVec, m) else acc
          in
            go (xVec, IntInf.quot (k, z2), acc')
          end
      fun sqLoop (b, k, acc) =
        if k = z0 then acc
        else
          let
            val acc' = if IntInf.rem (k, z2) = z1 then fpMulMod (p, acc, b, m) else acc
            val k' = IntInf.quot (k, z2)
          in
            if k' = z0 then acc'
            else sqLoop (fpMulMod (p, b, b, m), k', acc')
          end
      val _ = go
    in
      sqLoop (xVec, p, Vector.fromList [z1])
    end

  fun ratPolyModOpt (p : IntInf.int, rp : RatPoly.t) : IntInf.int vector option =
    let
      val cs = RatPoly.toCoeffs rp
      val n = Vector.length cs
      fun ok i =
        if i >= n then true
        else IntInf.rem (Rational.den (Vector.sub (cs, i)), p) <> z0 andalso ok (i + 1)
    in
      if not (ok 0) then NONE
      else
        SOME (fpTrim (p, Vector.tabulate (n, fn i =>
          let val r = Vector.sub (cs, i) in
            IntInf.mod (IntInf.* (Rational.num r, invModP ("LFun.fromArtin", Rational.den r, p)), p)
          end)))
    end

  fun fromArtin (k : Nf.t, gal : Galois.t, repMatrices : BallLinAlg.complex_mat list, order : int) : t =
    let
      val grp = Galois.group gal
      val ordG = Galois.order gal
      val () =
        if order < 1 then
          MathError.raiseError (MathError.Domain, "LFun.fromArtin", "cyclotomic order must be >= 1")
        else if Nf.degree k <> ordG then
          MathError.raiseError (MathError.Domain, "LFun.fromArtin", "number field degree must equal Galois group order")
        else if List.length repMatrices <> ordG then
          MathError.raiseError (MathError.DimensionMismatch, "LFun.fromArtin", "repMatrices length must equal Galois group order")
        else ()
      val d =
        case repMatrices of
          [] => MathError.raiseError (MathError.Domain, "LFun.fromArtin", "empty repMatrices")
        | m0 :: _ =>
            let val r = BallLinAlg.complexRows m0 in
              if r < 1 orelse List.exists (fn m => BallLinAlg.complexRows m <> r orelse BallLinAlg.complexCols m <> r) repMatrices then
                MathError.raiseError (MathError.DimensionMismatch, "LFun.fromArtin", "representation matrices must be non-empty square of equal dimension")
              else r
            end
      val wpInit = 128
      val rawChi = ListPair.map (fn (g, m) => (g, BallLinAlg.complexTrace wpInit m)) (grp, repMatrices)
      fun rawChiOf (g : Perm.t) : ComplexBall.t =
        case List.find (fn (gp, _) => gp = g) rawChi of
          SOME (_, v) => v
        | NONE => ComplexBall.zero
      (* Decompose representation into irreducible characters of Galois.charTable *)
      val ctInit = Galois.charTable wpInit gal
      val classes = #conjClasses ctInit
      val tblInit = #table ctInit
      val nClasses = List.length classes
      fun classIndexOf (g : Perm.t) : int =
        let
          fun go (i, []) = 0
            | go (i, cls :: rest) =
                if List.exists (fn x => x = g) cls then i else go (i + 1, rest)
        in
          go (0, classes)
        end
      val grpClassIdx = List.map (fn g => (g, classIndexOf g)) grp
      val rawChiByClass = Vector.tabulate (nClasses, fn c =>
        let val rep = List.hd (List.nth (classes, c)) in rawChiOf rep end)
      val multsOpt : int list option =
        let
          val ordGBall = ComplexBall.fromInt ordG
          val tol = Mag.from2Exp (IntInf.fromInt ~24)
          fun computeMult r =
            let
              val chiR = Vector.sub (tblInit, r)
              fun sumC (c, acc) =
                if c >= nClasses then acc
                else
                  let
                    val sz = ComplexBall.fromInt (List.length (List.nth (classes, c)))
                    val term = ComplexBall.mul wpInit (sz,
                      ComplexBall.mul wpInit (Vector.sub (rawChiByClass, c), ComplexBall.conj (Vector.sub (chiR, c))))
                  in
                    sumC (c + 1, ComplexBall.add wpInit (acc, term))
                  end
              val ip = ComplexBall.divide wpInit (sumC (0, ComplexBall.zero), ordGBall)
              val imOk = Mag.compare (realMagUpper (ComplexBall.im ip), tol) <> GREATER
            in
              case (imOk, RealBall.roundInt (ComplexBall.re ip)) of
                (true, SOME mInt) =>
                  let val m = IntInf.toInt mInt in
                    if m >= 0 andalso Mag.compare (realMagUpper (RealBall.sub wpInit (ComplexBall.re ip, RealBall.fromInt m)), tol) <> GREATER then
                      SOME m
                    else NONE
                  end
              | _ => NONE
            end
          fun gather (r, acc) =
            if r >= nClasses then SOME (List.rev acc)
            else
              case computeMult r of
                NONE => NONE
              | SOME m => gather (r + 1, m :: acc)
        in
          gather (0, [])
        end
      val ctCache : (int * Galois.char_table) list ref = ref [(wpInit, ctInit)]
      fun getCharTable (wp : int) : Galois.char_table =
        case List.find (fn (p, _) => wp <= p) (!ctCache) of
          SOME (_, ct) => ct
        | NONE =>
            let val ct = Galois.charTable wp gal in
              ctCache := (wp, ct) :: (!ctCache);
              ct
            end
      (* Identify trivial character row *)
      val trivRowOpt =
        let
          fun isTriv r =
            let val row = Vector.sub (tblInit, r) in
              List.all (fn c => ComplexBall.contains (Vector.sub (row, c), ComplexBall.one))
                (List.tabulate (nClasses, fn i => i))
            end
          fun go r = if r >= nClasses then NONE else if isTriv r then SOME r else go (r + 1)
        in
          go 0
        end
      val (trivMult, multsNoTrivOpt) =
        case (multsOpt, trivRowOpt) of
          (SOME ms, SOME tr) =>
            let
              val tm = List.nth (ms, tr)
              val ms' = List.tabulate (nClasses, fn i => if i = tr then 0 else List.nth (ms, i))
            in
              (tm, SOME ms')
            end
        | (SOME ms, NONE) => (0, SOME ms)
        | (NONE, _) => (0, NONE)
      val dEff = d - trivMult
    in
      if dEff = 0 then
        let
          fun powZeta 1 = riemannZeta ()
            | powZeta n =
                let val s1 = powZeta (n - 1)
                in {spec = LSeries.mul (#spec s1, #spec (riemannZeta ())), meta = Artin} end
        in
          powZeta trivMult
        end
      else
        let
          fun chiValAt (wp : int, g : Perm.t) : ComplexBall.t =
            case multsNoTrivOpt of
              SOME ms =>
                let
                  val ct = getCharTable wp
                  val tbl = #table ct
                  val ci =
                    case List.find (fn (gp, _) => gp = g) grpClassIdx of
                      SOME (_, idx) => idx
                    | NONE => classIndexOf g
                  fun sumR (r, acc) =
                    if r >= nClasses then acc
                    else
                      let val mr = List.nth (ms, r) in
                        if mr = 0 then sumR (r + 1, acc)
                        else
                          let val v = ComplexBall.mul wp (ComplexBall.fromInt mr, Vector.sub (Vector.sub (tbl, r), ci)) in
                            sumR (r + 1, ComplexBall.add wp (acc, v))
                          end
                      end
                in
                  sumR (0, ComplexBall.zero)
                end
            | NONE =>
                let
                  val raw = rawChiOf g
                in
                  if trivMult = 0 then raw
                  else ComplexBall.sub wp (raw, ComplexBall.fromInt trivMult)
                end
          val (_, r2) = Nf.sign k
          val gammaShifts =
            if r2 = 0 then List.tabulate (dEff, fn _ => ComplexBall.zero)
            else
              let
                val cConj = findConjElem (k, gal)
                val trVal = ComplexBall.re (chiValAt (wpInit, cConj))
                val t =
                  case RealBall.roundInt trVal of
                    SOME ti => IntInf.toInt ti
                  | NONE => MathError.raiseError (MathError.Precision, "LFun.fromArtin", "non-integral trace on complex conjugation")
                val n0 = (dEff + t) div 2
                val n1 = (dEff - t) div 2
              in
                List.tabulate (n0, fn _ => ComplexBall.zero) @ List.tabulate (n1, fn _ => ComplexBall.one)
              end
          val galAutos = List.map (fn g => Galois.permToPol (gal, g)) grp
          val basis = Vector.tabulate (ordG, fn j =>
            Nf.fromCoords (Vector.tabulate (ordG, fn i => if i = j then Rational.one else Rational.zero)))
          val autoImgCache : Nf.elt option array array = Array.tabulate (ordG, fn _ => Array.array (ordG, NONE))
          val galAutoVec = Vector.fromList galAutos
          fun getAutoImg (i : int, j : int) : Nf.elt =
            case Array.sub (Array.sub (autoImgCache, i), j) of
              SOME v => v
            | NONE =>
                let val v = Nf.galoisApply (k, Vector.sub (galAutoVec, i), Vector.sub (basis, j)) in
                  Array.update (Array.sub (autoImgCache, i), j, SOME v);
                  v
                end
          val polK = IntPoly.toCoeffs (Nf.pol k)
          val discFacs = FactorInt.factorInt (IntInf.abs (Nf.fieldDisc k))
          val ramPrimes = List.map #1 (#factors discFacs)
          fun dimFixed (wp : int, gs : Perm.t list) : int =
            if List.null gs then dEff
            else
              let
                val sumChi = List.foldl (fn (g, acc) => ComplexBall.add wp (acc, chiValAt (wp, g))) ComplexBall.zero gs
                val avg = ComplexBall.divide wp (sumChi, ComplexBall.fromInt (List.length gs))
              in
                case RealBall.roundInt (ComplexBall.re avg) of
                  SOME v => IntInf.toInt v
                | NONE => MathError.raiseError (MathError.Precision, "LFun.fromArtin", "non-integral invariant dimension")
              end
          fun eulerPolyAt (wp : int, frob : Perm.t, g0 : Perm.t list, degLoc : int) : ComplexBall.t vector =
            if degLoc = 0 then Vector.fromList [ComplexBall.one]
            else if List.length g0 <= 1 andalso Option.isSome multsNoTrivOpt then
              let
                val ms = Option.valOf multsNoTrivOpt
                val ct = getCharTable wp
                val tbl = #table ct
                fun polyMul (a : ComplexBall.t vector, b : ComplexBall.t vector) : ComplexBall.t vector =
                  let
                    val la = Vector.length a
                    val lb = Vector.length b
                    val arr = Array.array (la + lb - 1, ComplexBall.zero)
                    fun li i =
                      if i >= la then ()
                      else
                        let val ai = Vector.sub (a, i)
                            fun lj j = if j >= lb then () else (Array.update (arr, i + j, ComplexBall.add wp (Array.sub (arr, i + j), ComplexBall.mul wp (ai, Vector.sub (b, j)))); lj (j + 1))
                        in lj 0; li (i + 1) end
                  in
                    li 0;
                    Array.vector arr
                  end
                fun polyPow (p, e) =
                  let
                    fun go (b, k, acc) =
                      if k <= 0 then acc
                      else go (polyMul (b, b), k div 2, if k mod 2 = 1 then polyMul (acc, b) else acc)
                  in
                    go (p, e, Vector.fromList [ComplexBall.one])
                  end
                fun foldR (r, acc) =
                  if r >= nClasses then acc
                  else
                    let val mr = List.nth (ms, r) in
                      if mr = 0 then foldR (r + 1, acc)
                      else
                        let
                          val cp = Galois.charPoly wp (gal, Vector.sub (tbl, r), frob)
                        in
                          foldR (r + 1, polyMul (acc, polyPow (cp, mr)))
                        end
                    end
              in
                foldR (0, Vector.fromList [ComplexBall.one])
              end
            else
              (* Compute exp(-sum_{j=1}^{degLoc} c_j T^j / j) mod T^{degLoc+1} *)
              let
                val g0Len = ComplexBall.fromInt (List.length g0)
                val logDer = Vector.tabulate (degLoc, fn j =>
                  let
                    fun powP (b, e, acc) = if e <= 0 then acc else powP (b, e - 1, Perm.compose (b, acc))
                    val fPow = powP (frob, j + 1, Perm.identity (Perm.degree frob))
                    val s = List.foldl (fn (g, acc) =>
                      ComplexBall.add wp (acc, chiValAt (wp, Perm.compose (g, fPow)))) ComplexBall.zero g0
                  in
                    ComplexBall.neg (ComplexBall.divide wp (ComplexBall.divide wp (s, g0Len), ComplexBall.fromInt (j + 1)))
                  end)
                val expSer = BallSeries.complexExp wp (degLoc + 1,
                  BallSeries.complexFromList (ComplexBall.zero :: Vector.foldr op:: [] logDer))
              in
                Vector.tabulate (degLoc + 1, fn i => BallSeries.complexCoeff (expSer, i))
              end
          val (artinCond, badData) =
            List.foldl (fn (p, (condAcc, badAcc)) =>
              let
                val pr = List.hd (Ideal.primeDec (k, p, NONE))
                val ramGs = fastRamGroups (k, grp, galAutos, getAutoImg, basis, pr)
              in
                case ramGs of
                  [] => (condAcc, badAcc)
                | g0 :: higherGs =>
                    let
                      val n0 = List.length g0
                      val sDec = dimFixed (wpInit, g0)
                      val v0 = n0 * (dEff - sDec)
                      val vTot = List.foldl (fn (gi, acc) =>
                        acc + List.length gi * (dEff - dimFixed (wpInit, gi))) v0 higherGs
                      val expP = vTot div n0
                      val frob = findRamFrob (k, grp, galAutos, getAutoImg, basis, pr)
                    in
                      (IntInf.* (condAcc, powInf (p, expP)), (p, (frob, g0, sDec)) :: badAcc)
                    end
              end) (z1, []) ramPrimes
          val unramCache : (IntInf.int * int) list ref = ref []
          val grpVec = Vector.fromList grp
          fun lookupUnramClass (p : IntInf.int) : int =
            case List.find (fn (q, _) => q = p) (!unramCache) of
              SOME (_, ci) => ci
            | NONE =>
                let
                  val polP = fpTrim (p, polK)
                  val fastOpt =
                    if Vector.length polP <> ordG + 1 then NONE
                    else if fpGcdDeg (p, polP, fpDeriv (p, polP)) <> 0 then NONE
                    else
                      let
                        val xp = fpPowXMod (p, polP)
                        fun scan i =
                          if i >= ordG then NONE
                          else
                            case ratPolyModOpt (p, Vector.sub (galAutoVec, i)) of
                              NONE => NONE
                            | SOME sP => if sP = xp then SOME (Vector.sub (grpVec, i)) else scan (i + 1)
                      in
                        scan 0
                      end
                  val ci =
                    case fastOpt of
                      SOME gp => classIndexOf gp
                    | NONE =>
                        let
                          val prs = Ideal.primeDec (k, p, NONE)
                          val pr = List.hd prs
                          val fDeg = #f pr
                        in
                          if fDeg = 1 then classIndexOf (Perm.identity ordG)
                          else
                            let
                              val mp = Nf.modPrInit (k, pr)
                              val basisPows = Vector.tabulate (ordG, fn j =>
                                Nf.modPr (k, Nf.eltPowModPr (k, Vector.sub (basis, j), p, mp), mp))
                              val fInf = IntInf.fromInt fDeg
                              fun isFrobIdx i =
                                let
                                  fun chk j =
                                    if j >= ordG then true
                                    else Nf.modPr (k, getAutoImg (i, j), mp) = Vector.sub (basisPows, j) andalso chk (j + 1)
                                in
                                  Perm.order (Vector.sub (grpVec, i)) = fInf andalso chk 0
                                end
                              fun scanIdx i =
                                if i >= ordG then
                                  MathError.raiseError (MathError.Domain, "LFun.fromArtin", "unramified Frobenius not found")
                                else if isFrobIdx i then classIndexOf (Vector.sub (grpVec, i))
                                else scanIdx (i + 1)
                            in
                              scanIdx 0
                            end
                        end
                in
                  unramCache := (p, ci) :: (!unramCache);
                  ci
                end
          val classPolyCache : (int * ComplexBall.t vector vector) list ref = ref []
          fun getUnramClassPolys (wp : int) : ComplexBall.t vector vector =
            case List.find (fn (p, _) => wp <= p) (!classPolyCache) of
              SOME (_, vec) => vec
            | NONE =>
                let
                  val vec = Vector.tabulate (nClasses, fn c =>
                    let val rep = List.hd (List.nth (classes, c)) in
                      eulerPolyAt (wp, rep, [Perm.identity ordG], dEff)
                    end)
                in
                  classPolyCache := (wp, vec) :: (!classPolyCache);
                  vec
                end
          val lastWp = ref 0
          val lastN = ref 0
          val lastVec : ComplexBall.t vector ref = ref (Vector.fromList [])
          fun anEffFn (wp : int) (nMax : int) : ComplexBall.t vector =
            if nMax <= 0 then Vector.fromList []
            else if wp <= !lastWp andalso nMax <= !lastN then
              Vector.tabulate (nMax, fn i => Vector.sub (!lastVec, i))
            else
              let
                val classPolys = getUnramClassPolys wp
                val vec = sieveFromLocalComplex (wp, nMax, fn (p, maxE) =>
                  case List.find (fn (q, _) => q = p) badData of
                    SOME (_, (frob, g0, sDec)) =>
                      let val ep = eulerPolyAt (wp, frob, g0, sDec) in
                        invUnitComplexPolyTrunc (wp, ep, maxE)
                      end
                  | NONE =>
                      let
                        val ci = lookupUnramClass p
                        val ep = Vector.sub (classPolys, ci)
                      in
                        invUnitComplexPolyTrunc (wp, ep, maxE)
                      end)
              in
                lastWp := wp;
                lastN := nMax;
                lastVec := vec;
                vec
              end
          val baseSpec : LSeries.spec = {
            an = anEffFn,
            dualAn = NONE,
            gammaShifts = gammaShifts,
            weight = 1,
            conductor = RealBall.fromIntInf artinCond,
            rootNumber = NONE,
            poles = []
          }
          fun addTriv (0, s) = s
            | addTriv (m, s) = addTriv (m - 1, LSeries.mul (s, #spec (riemannZeta ())))
        in
          {spec = addTriv (trivMult, baseSpec), meta = Artin}
        end
    end

  (* ---- 12. Algebraic combinators: mul, divL, dual, shift, twist ---- *)

  fun mul (l1 : t, l2 : t) : t =
    {spec = LSeries.mul (#spec l1, #spec l2), meta = Generic}

  fun divL (l1 : t, l2 : t) : t =
    {spec = LSeries.divL (#spec l1, #spec l2), meta = Generic}

  fun dual (l : t) : t =
    {spec = LSeries.dual (#spec l), meta = Generic}

  fun shift (l : t, d : Rational.t) : t =
    {spec = LSeries.shift (#spec l, d), meta = Generic}

  fun gammaImagChi (gam : ComplexBall.t list, wMinus1 : int) : ComplexBall.t list =
    case gam of
      [a] =>
        if wMinus1 = 0 then
          if ComplexBall.overlaps (a, ComplexBall.zero) then [ComplexBall.one]
          else if ComplexBall.overlaps (a, ComplexBall.one) then [ComplexBall.zero]
          else [ComplexBall.add 128 (a, ComplexBall.one)]
        else
          let
            val nVal = ComplexBall.add 128 (ComplexBall.fromInt wMinus1, ComplexBall.mul2Exp (a, z1))
          in
            if ComplexBall.overlaps (nVal, ComplexBall.zero) then [ComplexBall.add 128 (a, ComplexBall.one)]
            else if ComplexBall.overlaps (nVal, ComplexBall.one) then [ComplexBall.sub 128 (a, ComplexBall.one)]
            else MathError.raiseError (MathError.Unsupported, "LFun.twist", "unsupported gammaShifts for odd twist")
          end
    | _ =>
        let
          val arr = Array.fromList (List.map SOME gam)
          val n = Array.length arr
          val wBall = ComplexBall.fromInt wMinus1
          val twoBall = ComplexBall.fromInt 2
          fun process (i, acc) =
            if i < 0 then acc
            else
              case Array.sub (arr, i) of
                NONE => process (i - 1, acc)
              | SOME al =>
                  let
                    val nVal = ComplexBall.add 128 (wBall, ComplexBall.mul2Exp (al, z1))
                    val nRe = RealBall.toReal (ComplexBall.re nVal)
                  in
                    if nRe > 2.0001 then
                      let
                        val bl = ComplexBall.sub 128 (al, ComplexBall.one)
                        fun findPartner j =
                          if j < 0 then NONE
                          else
                            case Array.sub (arr, j) of
                              SOME bj => if ComplexBall.overlaps (bj, bl) then SOME j else findPartner (j - 1)
                            | NONE => findPartner (j - 1)
                      in
                        case findPartner (i - 1) of
                          SOME pj => (Array.update (arr, pj, NONE); process (i - 1, bl :: al :: acc))
                        | NONE => MathError.raiseError (MathError.Unsupported, "LFun.twist", "unpaired gammaShift for odd twist")
                      end
                    else if ComplexBall.overlaps (nVal, ComplexBall.zero) then
                      process (i - 1, ComplexBall.add 128 (al, ComplexBall.one) :: acc)
                    else if ComplexBall.overlaps (nVal, ComplexBall.one) then
                      process (i - 1, ComplexBall.sub 128 (al, ComplexBall.one) :: acc)
                    else
                      MathError.raiseError (MathError.Unsupported, "LFun.twist", "unsupported gammaShift for odd twist")
                  end
        in
          process (n - 1, [])
        end

  fun twist (l : t, g : ZnStar.group, chi : ZnStar.dchar) : t =
    let
      val (gPrim, chiPrim) = ZnStar.charToPrimitive (g, chi)
      val n2 = ZnStar.modulus gPrim
    in
      if n2 = z1 then l
      else
        let
          val s = #spec l
          val n1Opt = RealBall.roundInt (#conductor s)
          val n1 =
            case n1Opt of
              SOME v => if RealBall.contains (#conductor s, RealBall.fromIntInf v) then v
                        else MathError.raiseError (MathError.Domain, "LFun.twist", "conductor must be an integer")
            | NONE => MathError.raiseError (MathError.Domain, "LFun.twist", "conductor must be an integer")
          val () =
            if gcdInf (n1, n2) = z1 then ()
            else MathError.raiseError (MathError.Domain, "LFun.twist", "conductors must be coprime")
          val d1 = List.length (#gammaShifts s)
          val newN = IntInf.* (n1, powInf (n2, d1))
          val chiOdd = ZnStar.charIsOdd (gPrim, chiPrim)
          val newGam =
            if not chiOdd then #gammaShifts s
            else gammaImagChi (#gammaShifts s, #weight s - 1)
          val chiAn = dirichletAnFn (gPrim, chiPrim)
          val isChiReal = IntInf.<= (ZnStar.charOrder (gPrim, chiPrim), z2)
          fun twAn (fAn : int -> int -> ComplexBall.t vector) : int -> int -> ComplexBall.t vector =
            fn wp => fn nMax =>
              let
                val v1 = fAn wp nMax
                val v2 = chiAn wp nMax
              in
                Vector.tabulate (nMax, fn i => ComplexBall.mul wp (Vector.sub (v1, i), Vector.sub (v2, i)))
              end
          fun conjChiAn wp nMax = Vector.map ComplexBall.conj (chiAn wp nMax)
          val newDual =
            case #dualAn s of
              NONE =>
                if isChiReal then NONE
                else SOME (fn wp => fn nMax =>
                  let
                    val v1 = Vector.map ComplexBall.conj (#an s wp nMax)
                    val v2 = conjChiAn wp nMax
                  in
                    Vector.tabulate (nMax, fn i => ComplexBall.mul wp (Vector.sub (v1, i), Vector.sub (v2, i)))
                  end)
            | SOME dAn =>
                SOME (fn wp => fn nMax =>
                  let
                    val v1 = dAn wp nMax
                    val v2 = conjChiAn wp nMax
                  in
                    Vector.tabulate (nMax, fn i => ComplexBall.mul wp (Vector.sub (v1, i), Vector.sub (v2, i)))
                  end)
          val newSpec : LSeries.spec = {
            an = twAn (#an s),
            dualAn = newDual,
            gammaShifts = newGam,
            weight = #weight s,
            conductor = RealBall.fromIntInf newN,
            rootNumber = NONE,
            poles = []
          }
        in
          {spec = newSpec, meta = Generic}
        end
    end

  (* ---- 13. symPow (Elliptic curves, Martin-Watkins ANTS VII) ---- *)

  fun symPowGamma (m : int) : ComplexBall.t list =
    let
      val start = if m mod 2 = 0 then [ComplexBall.fromInt (~2 * (m div 4))] else []
      val pairs = (m + 1) div 2
      fun go (j, acc) =
        if j <= 0 then acc
        else go (j - 1, ComplexBall.fromInt (1 - j) :: ComplexBall.fromInt (2 - j) :: acc)
    in
      start @ List.rev (go (pairs, []))
    end

  fun symPowAbelian (p : IntInf.int, ap : IntInf.int, m : int, oOrder : int) : IntPoly.t =
    let
      val (mStart, oEff) = if oOrder mod 2 = 0 then (m div 2, oOrder div 2) else (m * ((oOrder + 1) div 2), oOrder)
      val halfM = (m + 1) div 2
    in
      if oOrder mod 2 = 0 andalso m mod 2 = 1 then IntPoly.one
      else
        let
          val pk = Vector.tabulate (halfM + 1, fn i => powInf (p, i))
          val pn = Vector.sub (pk, halfM)
          val tv = Array.array (m + 1, z0)
          val () = Array.update (tv, 0, z2)
          val () = if m >= 1 then Array.update (tv, 1, ap) else ()
          fun fillT i =
            if i > m then ()
            else
              (Array.update (tv, i, IntInf.- (IntInf.* (ap, Array.sub (tv, i - 1)),
                                              IntInf.* (p, Array.sub (tv, i - 2))));
               fillT (i + 1))
          val () = fillT 2
          val pm = if m mod 2 = 1 then IntInf.* (Vector.sub (pk, halfM - 1), pn) else IntInf.* (pn, pn)
          val initV =
            if m mod 2 = 1 then IntPoly.one
            else IntPoly.fromCoeffs (Vector.fromList [z1, IntInf.~ pn])
          fun loop (i, v) =
            if i >= halfM then v
            else
              let
                val c1 = IntInf.~ (IntInf.* (Array.sub (tv, m - 2 * i), Vector.sub (pk, i)))
                val f = IntPoly.fromCoeffs (Vector.fromList [z1, c1, pm])
              in
                loop (i + oEff, IntPoly.mul (v, f))
              end
        in
          loop (mStart mod oEff, initV)
        end
    end

  fun symPowBetam (oOrder : int, m : int) : int =
    if oOrder mod 2 = 0 andalso m mod 2 = 1 then 0
    else
      case oOrder of
        1 => m + 1
      | 2 => m + 1
      | 3 => (m + (case m mod 3 of 0 => 3 | 1 => ~1 | _ => 1)) div 3
      | 6 => (m + (case m mod 3 of 0 => 3 | 1 => ~1 | _ => 1)) div 3
      | 4 => if m mod 4 = 0 then (m + 2) div 2 else m div 2
      | 8 => if m mod 4 = 0 then (m + 4) div 4 else (m - 2) div 4
      | 12 =>
          let val c = case (m mod 12) div 2 of 0 => 6 | 1 => ~2 | 2 => 2 | 3 => 0 | 4 => 4 | _ => ~4
          in (m + c) div 6 end
      | 24 =>
          let val c = case (m mod 12) div 2 of 0 => 12 | 1 => ~2 | 2 => ~4 | 3 => 6 | 4 => 4 | _ => ~10
          in (m + c) div 12 end
      | _ => 0

  fun symPowEpsm (oOrder : int, m : int) : int = m + 1 - symPowBetam (oOrder, m)

  fun symPowNonAbelian (p : IntInf.int, m : int, bet : int) : IntPoly.t =
    let
      val q = powInf (p, m div 2)
      val q2 = IntInf.* (q, q)
    in
      if m mod 2 = 1 then
        let
          val q2p = IntInf.* (q2, p)
          val f = IntPoly.fromCoeffs (Vector.fromList [z1, z0, q2p])
        in
          IntPoly.pow (f, bet div 2)
        end
      else
        let
          val f = IntPoly.fromCoeffs (Vector.fromList [z1, z0, IntInf.~ q2])
          val fPow = IntPoly.pow (f, bet div 2)
        in
          if bet mod 2 = 0 then fPow
          else
            let val c = if m mod 4 <> 2 then IntInf.~ q else q in
              IntPoly.mul (fPow, IntPoly.fromCoeffs (Vector.fromList [z1, c]))
            end
        end
    end

  fun symPowMultRed (e : Ell.curve_q, p : IntInf.int, m : int, vN : int) : IntPoly.t * int * int =
    if vN = 1 orelse m mod 2 = 0 then
      let
        val s = if m mod 2 = 1 andalso Ell.ap (e, p) < z0 then z1 else IntInf.~ z1
        val wp = if m mod 2 = 1 then Ell.rootNo (e, SOME p) else 1
      in
        (IntPoly.fromCoeffs (Vector.fromList [z1, s]), m, wp)
      end
    else
      let
        val cnd = if p = z2 then ((m + 1) div 2) * vN else m + 1
        val wp = if m mod 4 = 1 then Ell.rootNo (e, SOME p) else 1
      in
        (IntPoly.one, cnd, wp)
      end

  fun symPowGoodRed (e : Ell.curve_q, p : IntInf.int, m : int) : IntPoly.t * int * int =
    let
      val invs = Ell.invariantsCtx RingCtx.ratFieldCtx (Ell.modelQ e)
      val vD = case valRat (#disc invs, p) of SOME v => v | NONE => 0
      val oOrder = 12 div gcdInt (12, vD)
      val bet = symPowBetam (oOrder, m)
      val eps = m + 1 - bet
      val wp = if m mod 2 = 1 andalso (eps div 2) mod 2 = 1 then Ell.rootNo (e, SOME p) else 1
      val eul =
        if IntInf.rem (p, IntInf.fromInt oOrder) = z1 then
          let
            val c4Q = #c4 invs
            val c6Q = #c6 invs
            val c4Z = Rational.num c4Q
            val c6Z = Rational.num c6Q
            val v4 = valInt (c4Z, p)
            val v6 = valInt (c6Z, p)
            val c4t = case v4 of SOME k => IntInf.quot (c4Z, powInf (p, k)) | NONE => z0
            val c6t = case v6 of SOME k => IntInf.quot (c6Z, powInf (p, k)) | NONE => z0
            val c4Use = case (v4, v6) of
                          (SOME k4, SOME k6) => if 3 * k4 <= 2 * k6 then c4t else c4Z
                        | (SOME _, NONE) => c4t
                        | _ => c4Z
            val c6Use = case (v4, v6) of
                          (SOME k4, SOME k6) => if 3 * k4 >= 2 * k6 then c6t else c6Z
                        | (NONE, SOME _) => c6t
                        | _ => c6Z
            val ff = FiniteField.init (p, 1)
            val a4F = FiniteField.ofInt (ff, IntInf.* (IntInf.fromInt (~27), c4Use))
            val a6F = FiniteField.ofInt (ff, IntInf.* (IntInf.fromInt (~54), c6Use))
            val eFf = Ell.initFf (ff, {a1 = FiniteField.zero ff, a2 = FiniteField.zero ff,
                                        a3 = FiniteField.zero ff, a4 = a4F, a6 = a6F})
            val apTwist = Ell.traceFf (MathData.defaultConfig, eFf)
          in
            symPowAbelian (p, apTwist, m, oOrder)
          end
        else symPowNonAbelian (p, m, bet)
    in
      (eul, eps, wp)
    end

  fun symPowGoodRed3 (e : Ell.curve_q, et : Ell.curve_q, m : int, vN : int) : IntPoly.t * int * int =
    let
      val invsE = Ell.invariantsCtx RingCtx.ratFieldCtx (Ell.modelQ e)
      val vD = case valRat (#disc invsE, z3) of SOME v => v | NONE => 0
      val oOrder =
        if vN = 2 then (if vD mod 2 = 0 then 2 else 4)
        else if vN = 4 then (if vD mod 4 = 0 then 3 else 6)
        else if vN = 3 orelse vN = 5 then 12
        else 0
      val bet = symPowBetam (oOrder, m)
      val delta3 =
        if oOrder = 3 orelse oOrder = 6 then symPowEpsm (3, m)
        else if oOrder = 12 andalso vN = 3 then symPowEpsm (3, m) div 2
        else if oOrder = 12 andalso vN = 5 then (symPowEpsm (3, m) * 3) div 2
        else 0
      val cnd = m + 1 - bet + delta3
      val w = Ell.rootNo (e, SOME z3)
      val mm = (m mod 12) div 2
      val wp =
        if m mod 2 = 0 then 1
        else
          case oOrder of
            2 => if m mod 4 = 1 then ~1 else 1
          | 6 =>
              if w = 1 then (case mm of 0 => 1 | 4 => 1 | 5 => 1 | _ => ~1)
              else (case mm of 1 => 1 | 3 => 1 | 5 => 1 | _ => ~1)
          | 12 =>
              if w = 1 then (if mm = 2 then ~1 else 1)
              else (if mm = 5 then 1 else ~1)
          | _ => 1
      val invsF = Ell.invariantsCtx RingCtx.ratFieldCtx (Ell.modelQ et)
      val c4Mod81 = modPos (Rational.num (#c4 invsF), IntInf.fromInt 81)
      val c6Mod243 = modPos (Rational.num (#c6 invsF), IntInf.fromInt 243)
      val isAbelian3 =
        c4Mod81 = IntInf.fromInt 27 orelse
        (IntInf.rem (c4Mod81, IntInf.fromInt 27) = IntInf.fromInt 9 andalso
         (c6Mod243 = IntInf.fromInt 108 orelse c6Mod243 = IntInf.fromInt 135))
      val eul =
        if oOrder = 1 orelse oOrder = 2 then symPowAbelian (z3, Ell.ap (et, z3), m, oOrder)
        else if (oOrder = 3 orelse oOrder = 6) andalso isAbelian3 then symPowAbelian (z3, z3, m, oOrder)
        else symPowNonAbelian (z3, m, bet)
    in
      (eul, cnd, wp)
    end

  fun symPowGoodRed2 (e : Ell.curve_q, et : Ell.curve_q, m : int, vN : int) : IntPoly.t * int * int =
    let
      val vM = #condExp (Ell.localRed (et, z2))
      val invsF = Ell.invariantsCtx RingCtx.ratFieldCtx (Ell.modelQ et)
      val c6Z = Rational.num (#c6 invsF)
      val v6 = case valInt (c6Z, z2) of SOME v => v | NONE => 24
      val oOrder =
        if vM = 0 then (if vN = 0 then 1 else 2)
        else if vM = 2 then (if vN = 2 then 3 else 6)
        else if vM = 5 then 8
        else if vM = 8 then (if v6 >= 9 then 8 else 4)
        else if vM = 3 orelse vN = 7 then 24
        else 0
      val bet = symPowBetam (oOrder, m)
      val delta2 =
        if (oOrder = 2 orelse oOrder = 6) andalso vN = 4 then symPowEpsm (2, m)
        else if (oOrder = 2 orelse oOrder = 6) andalso vN = 6 then 2 * symPowEpsm (2, m)
        else if oOrder = 4 then 2 * symPowEpsm (4, m) + symPowEpsm (2, m)
        else if oOrder = 8 andalso vN = 5 then symPowEpsm (8, m) + symPowEpsm (2, m) div 2
        else if oOrder = 8 andalso vN = 6 then symPowEpsm (8, m) + symPowEpsm (2, m)
        else if oOrder = 8 andalso vN = 8 then symPowEpsm (8, m) + symPowEpsm (4, m) + symPowEpsm (2, m)
        else if oOrder = 24 andalso vN = 3 then (2 * symPowEpsm (8, m) + symPowEpsm (2, m)) div 6
        else if oOrder = 24 andalso vN = 4 then (symPowEpsm (8, m) + 2 * symPowEpsm (2, m)) div 3
        else if oOrder = 24 andalso vN = 6 then (symPowEpsm (8, m) + 5 * symPowEpsm (2, m)) div 3
        else if oOrder = 24 andalso vN = 7 then (10 * symPowEpsm (8, m) + 5 * symPowEpsm (2, m)) div 6
        else 0
      val cnd = m + 1 - bet + delta2
      val wp =
        if m mod 2 = 0 then 1
        else
          let
            val eps2 = (m + 1 - bet) div 2
            val eta = if vN mod 2 = 1 andalso m mod 8 = 3 then ~1 else 1
            val w2 = if eps2 mod 2 = 1 then Ell.rootNo (e, SOME z2) else 1
          in
            if eta = w2 then 1 else ~1
          end
      val c4Mod128 = modPos (Rational.num (#c4 invsF), IntInf.fromInt 128)
      val isAbelian2 = (c4Mod128 = IntInf.fromInt 96)
      val eul =
        if oOrder = 1 orelse oOrder = 2 then symPowAbelian (z2, Ell.ap (et, z2), m, oOrder)
        else if oOrder = 4 andalso isAbelian2 then symPowAbelian (z2, z2, m, oOrder)
        else symPowNonAbelian (z2, m, bet)
    in
      (eul, cnd, wp)
    end

  fun symPow (l : t, m : int) : t =
    if m < 0 then
      MathError.raiseError (MathError.Domain, "LFun.symPow", "symmetric power m must be >= 0")
    else
      case #meta l of
        EllCurve e =>
          if m = 0 then riemannZeta ()
          else if m = 1 then l
          else
            let
              val (eMin, _) = Ell.minimalModel e
              val invs = Ell.invariantsCtx RingCtx.ratFieldCtx (Ell.modelQ eMin)
              val jDen = Rational.den (#j invs)
              val isCm = Option.isSome (Ell.isCmQ eMin)
              val mero = (m mod 4 = 0) andalso isCm
              val gr = Ell.globalRed eMin
              val condN = #conductor gr
              val nFacs = #factors (FactorInt.factorInt condN)
              val etOpt =
                if gcdInf (condN, z6) = z1 then NONE
                else
                  let
                    val dTw = Ell.minimalTwist eMin
                    val (etMin, _) = Ell.minimalModel (Ell.twist (eMin, dTw))
                  in
                    SOME etMin
                  end
              val wInit = if m mod 8 = 1 orelse m mod 8 = 3 then ~1 else 1
              val (condB, wTot, badList) =
                List.foldl (fn ((p, vN), (bAcc, wAcc, badAcc)) =>
                  let
                    val (eul, cnd, wp) =
                      if IntInf.rem (jDen, p) = z0 then symPowMultRed (eMin, p, m, vN)
                      else if p = z2 then symPowGoodRed2 (eMin, Option.valOf etOpt, m, vN)
                      else if p = z3 then symPowGoodRed3 (eMin, Option.valOf etOpt, m, vN)
                      else symPowGoodRed (eMin, p, m)
                  in
                    (IntInf.* (bAcc, powInf (p, cnd)), wAcc * wp, (p, eul) :: badAcc)
                  end) (z1, wInit, []) nFacs
              val poles =
                if mero then [{pole = ComplexBall.fromInt (1 + m div 2), principalPart = []}]
                else []
              val lastMax = ref 0
              val lastVec : ComplexBall.t vector ref = ref (Vector.fromList [])
              fun anFn (_ : int) (nMax : int) : ComplexBall.t vector =
                if nMax <= 0 then Vector.fromList []
                else if nMax <= !lastMax then
                  Vector.tabulate (nMax, fn i => Vector.sub (!lastVec, i))
                else
                  let
                    val cs = sieveFromLocalInt (nMax, fn (p, maxE) =>
                      let
                        val eul =
                          case List.find (fn (q, _) => q = p) badList of
                            SOME (_, poly) => poly
                          | NONE => symPowAbelian (p, Ell.ap (eMin, p), m, 1)
                      in
                        invUnitIntPolyTrunc (IntPoly.toCoeffs eul, maxE)
                      end)
                    val v = Vector.map ComplexBall.fromIntInf cs
                  in
                    lastMax := nMax;
                    lastVec := v;
                    v
                  end
              val spec : LSeries.spec = {
                an = anFn,
                dualAn = NONE,
                gammaShifts = symPowGamma m,
                weight = m + 1,
                conductor = RealBall.fromIntInf condB,
                rootNumber = SOME (ComplexBall.fromInt wTot),
                poles = poles
              }
            in
              {spec = spec, meta = Generic}
            end
      | _ =>
          MathError.raiseError (MathError.Domain, "LFun.symPow",
            "symPow requires an elliptic curve L-function")

  (* ---- 14. conductor (numerical recovery) ---- *)

  fun conductor (prec : int) (l : t, setOpt : (IntInf.int * IntInf.int) option) : IntInf.int option =
    let
      val () = checkPrec ("LFun.conductor", prec)
      val s = #spec l
      val (nMin, nMax) =
        case setOpt of
          SOME (lo, hi) =>
            if lo < z1 orelse lo > hi then
              MathError.raiseError (MathError.Domain, "LFun.conductor", "invalid conductor search range [lo, hi]")
            else (lo, hi)
        | NONE => (z1, IntInf.fromInt 10000)
      val wp = Int.min (BigFloat.maxPrecBits, Int.+ (Int.max (prec, 48), 16))
      val wpScan = Int.min (28, wp)
      val k = #weight s
      fun makeSpecN (nVal : RealBall.t) : LSeries.spec = {
        an = #an s,
        dualAn = #dualAn s,
        gammaShifts = #gammaShifts s,
        weight = k,
        conductor = nVal,
        rootNumber = #rootNumber s,
        poles = #poles s
      }
      val t1 = ComplexBall.fromRational wpScan (Rational.make (IntInf.fromInt 11, IntInf.fromInt 10))
      val t1Inv = ComplexBall.inv wpScan t1
      val t2 = ComplexBall.fromRational wpScan (Rational.make (IntInf.fromInt 13, IntInf.fromInt 11))
      val t2Inv = ComplexBall.inv wpScan t2
      val tMin = ComplexBall.abs wpScan t2Inv
      val maxSpec = makeSpecN (RealBall.fromIntInf nMax)
      val nTermsMax = LSeries.thetaCost wpScan (maxSpec, tMin, 0)
      val anVec = #an s wpScan nTermsMax
      val bnVecOpt = Option.map (fn fDual => fDual wpScan nTermsMax) (#dualAn s)
      val vga = #gammaShifts s
      val d = List.length vga
      val pair2ShiftOpt : ComplexBall.t option =
        case vga of
          [a0, a1] =>
            if ComplexBall.overlaps (ComplexBall.add wpScan (a0, ComplexBall.one), a1) then SOME a0
            else if ComplexBall.overlaps (ComplexBall.add wpScan (a1, ComplexBall.one), a0) then SOME a1
            else NONE
        | _ => NONE
      val mellinData =
        if d = 1 orelse Option.isSome pair2ShiftOpt then
          SpecialBall.gammaMellinInvInit wpScan {gammaShifts = [ComplexBall.zero], derivOrder = 0}
        else SpecialBall.gammaMellinInvInit wpScan {gammaShifts = #gammaShifts s, derivOrder = 0}
      fun evalThetaAtN (nBall : RealBall.t, coefsVec : ComplexBall.t vector, t : ComplexBall.t) : ComplexBall.t =
        let
          val isqrtN = RealBall.rsqrt wpScan nBall
          val tScaled = ComplexBall.scale wpScan (isqrtN, t)
          val nUse = Int.min (nTermsMax, LSeries.thetaCost wpScan (makeSpecN nBall, ComplexBall.abs wpScan t, 0))
        in
          case pair2ShiftOpt of
            SOME a0 =>
              let
                val qStep = ComplexElem.exp wpScan (ComplexBall.neg (ComplexBall.scale wpScan (RealConst.tau wpScan, tScaled)))
                val a0Zero = ComplexBall.isZero a0
                fun loop2 (n, qPow, acc) =
                  if n > nUse then ComplexBall.mul2Exp (acc, z1)
                  else
                    let
                      val an = Vector.sub (coefsVec, n - 1)
                      val nextQ = ComplexBall.mul wpScan (qPow, qStep)
                    in
                      if ComplexBall.isZero an then loop2 (n + 1, nextQ, acc)
                      else
                        let
                          val term =
                            if a0Zero then ComplexBall.mul wpScan (an, qPow)
                            else
                              let val nt = ComplexBall.scale wpScan (RealBall.fromInt n, tScaled)
                              in ComplexBall.mul wpScan (an, ComplexBall.mul wpScan (ComplexElem.pow wpScan (nt, a0), qPow)) end
                        in
                          loop2 (n + 1, nextQ, ComplexBall.add wpScan (acc, term))
                        end
                    end
              in
                loop2 (1, qStep, ComplexBall.zero)
              end
          | NONE =>
              let
                fun loop (n, acc) =
                  if n > nUse then acc
                  else
                    let val an = Vector.sub (coefsVec, n - 1) in
                      if ComplexBall.isZero an then loop (n + 1, acc)
                      else
                        let
                          val nt = ComplexBall.scale wpScan (RealBall.fromInt n, tScaled)
                          val kv =
                            if d = 1 then
                              let
                                val a0 = List.hd vga
                                val piC = ComplexBall.fromRealBall (RealConst.pi wpScan)
                                val tPow = if ComplexBall.isZero a0 then ComplexBall.one else ComplexElem.pow wpScan (nt, a0)
                              in
                                ComplexBall.mul2Exp (ComplexBall.mul wpScan (tPow,
                                  ComplexElem.exp wpScan (ComplexBall.neg (ComplexBall.mul wpScan (piC, ComplexBall.sqr wpScan nt)))), z1)
                              end
                            else SpecialBall.gammaMellinInv wpScan (mellinData, nt)
                        in
                          loop (n + 1, ComplexBall.add wpScan (acc, ComplexBall.mul wpScan (an, kv)))
                        end
                    end
              in
                loop (1, ComplexBall.zero)
              end
        end
      val t1PowK = ComplexBall.powInt wpScan (t1, IntInf.fromInt k)
      val t2PowK = ComplexBall.powInt wpScan (t2, IntInf.fromInt k)
      val hasPoles = not (List.null (#poles s))
      (* Smooth scalar objective whose roots include the conductor: PARI wrap1 / wrap2 *)
      fun feqScalarAtN (nVal : RealBall.t) : RealBall.t =
        if not hasPoles then
          let
            val s0i = evalThetaAtN (nVal, anVec, t1Inv)
            val s0 =
              case bnVecOpt of
                NONE => ComplexBall.conj (evalThetaAtN (nVal, anVec, ComplexBall.conj t1))
              | SOME bnVec => evalThetaAtN (nVal, bnVec, t1)
            val denom = ComplexBall.mul wpScan (s0, t1PowK)
          in
            if ComplexBall.containsZero denom orelse ComplexBall.containsZero s0i then
              RealBall.fromInt 100
            else
              RealElem.ln wpScan (ComplexBall.abs wpScan (ComplexBall.divide wpScan (s0i, denom)))
          end
        else
          let
            val p1 =
              case bnVecOpt of
                NONE => evalThetaAtN (nVal, anVec, t1)
              | SOME bnVec => evalThetaAtN (nVal, bnVec, t1)
            val p2 =
              case bnVecOpt of
                NONE => evalThetaAtN (nVal, anVec, t2)
              | SOME bnVec => evalThetaAtN (nVal, bnVec, t2)
            val p1i = evalThetaAtN (nVal, anVec, t1Inv)
            val p2i = evalThetaAtN (nVal, anVec, t2Inv)
          in
            case #poles s of
              [pp] =>
                let
                  val be = #pole pp
                  val kCB = ComplexBall.fromInt k
                  val twoBe = ComplexBall.mul2Exp (be, z1)
                  val bePow1 = ComplexElem.pow wpScan (t1, be)
                  val bePow2 = ComplexElem.pow wpScan (t2, be)
                  val twoBe1 = ComplexBall.sqr wpScan bePow1
                  val twoBe2 = ComplexBall.sqr wpScan bePow2
                  val t1bemk = ComplexBall.divide wpScan (twoBe1, t1PowK)
                  val t2bemk = ComplexBall.divide wpScan (twoBe2, t2PowK)
                  val t1kmbe = ComplexBall.divide wpScan (t1PowK, bePow1)
                  val t2kmbe = ComplexBall.divide wpScan (t2PowK, bePow2)
                  val p1Term = ComplexBall.sub wpScan (ComplexBall.mul wpScan (t1bemk, bePow1), t1kmbe)
                  val p2Term = ComplexBall.sub wpScan (ComplexBall.mul wpScan (t2bemk, bePow2), t2kmbe)
                  val f11 = ComplexBall.conj (ComplexBall.sub wpScan (ComplexBall.mul wpScan (twoBe1, p1), p1i))
                  val f12 = ComplexBall.conj (ComplexBall.sub wpScan (ComplexBall.mul wpScan (twoBe2, p2), p2i))
                  val f21 = ComplexBall.sub wpScan (ComplexBall.mul wpScan (t1PowK, p1), ComplexBall.mul wpScan (t1bemk, p1i))
                  val f22 = ComplexBall.sub wpScan (ComplexBall.mul wpScan (t2PowK, p2), ComplexBall.mul wpScan (t2bemk, p2i))
                  val num = ComplexBall.sub wpScan (ComplexBall.mul wpScan (p2Term, f21), ComplexBall.mul wpScan (p1Term, f22))
                  val den = ComplexBall.sub wpScan (ComplexBall.mul wpScan (p2Term, f11), ComplexBall.mul wpScan (p1Term, f12))
                in
                  if ComplexBall.overlaps (twoBe, kCB) orelse ComplexBall.containsZero den orelse ComplexBall.containsZero num then
                    RealBall.fromInt (LSeries.checkFeq wpScan (
                      LSeries.init wpScan (makeSpecN nVal, {center = RealBall.fromRational wpScan (Rational.make (z1, z2)),
                                                            halfWidth = RealBall.zero, tMax = RealBall.zero, derivOrder = 0}), NONE))
                  else
                    RealElem.ln wpScan (ComplexBall.abs wpScan (ComplexBall.divide wpScan (num, den)))
                end
            | _ =>
                RealBall.fromInt (LSeries.checkFeq wpScan (
                  LSeries.init wpScan (makeSpecN nVal, {center = RealBall.fromRational wpScan (Rational.make (z1, z2)),
                                                        halfWidth = RealBall.zero, tMax = RealBall.zero, derivOrder = 0}), NONE))
          end
      fun verifyInteger (cand : IntInf.int) : int =
        let
          val specC = makeSpecN (RealBall.fromIntInf cand)
          val box = {center = RealBall.fromRational prec (Rational.make (z1, z2)),
                     halfWidth = RealBall.zero, tMax = RealBall.zero, derivOrder = 0}
          val h = LSeries.init prec (specC, box)
        in
          LSeries.checkFeq prec (h, NONE)
        end
    in
      if IntInf.<= (IntInf.- (nMax, nMin), IntInf.fromInt 250) then
        if not hasPoles then
          let
            fun scan (nCur, best) =
              if IntInf.> (nCur, nMax) then best
              else
                let
                  val res = RealBall.abs (feqScalarAtN (RealBall.fromIntInf nCur))
                  val resReal = RealBall.toReal res
                  val nextBest =
                    case best of
                      NONE => SOME (nCur, resReal)
                    | SOME (_, bestVal) => if resReal < bestVal then SOME (nCur, resReal) else best
                in
                  scan (IntInf.+ (nCur, z1), nextBest)
                end
          in
            case scan (nMin, NONE) of
              NONE => NONE
            | SOME (cand, _) =>
                let val err = verifyInteger cand in
                  if err < ~(Int.max (12, prec div 4)) then SOME cand else NONE
                end
          end
        else
          let
            val boxScan = {center = RealBall.fromRational wpScan (Rational.make (z1, z2)),
                           halfWidth = RealBall.zero, tMax = RealBall.zero, derivOrder = 0}
            fun scanP (nCur, best) =
              if IntInf.> (nCur, nMax) then best
              else
                let
                  val hC = LSeries.init wpScan (makeSpecN (RealBall.fromIntInf nCur), boxScan)
                  val errB = LSeries.checkFeq wpScan (hC, NONE)
                  val nextBest =
                    case best of
                      NONE => SOME (nCur, errB)
                    | SOME (_, bestErr) => if errB < bestErr then SOME (nCur, errB) else best
                in
                  scanP (IntInf.+ (nCur, z1), nextBest)
                end
          in
            case scanP (nMin, NONE) of
              NONE => NONE
            | SOME (cand, _) =>
                let val err = verifyInteger cand in
                  if err < ~(Int.max (12, prec div 4)) then SOME cand else NONE
                end
          end
      else
        (* Root-finding scan over [nMin, nMax] at wpScan *)
        let
          val nMinR = Real.fromInt (IntInf.toInt nMin)
          val nMaxR = Real.fromInt (IntInf.toInt (IntInf.min (nMax, IntInf.fromInt 1000000)))
          fun stepNext cur =
            let val nx = Real.max (cur + 0.8, cur * 1.15)
            in if nx > nMaxR then nMaxR else nx end
          fun fBall _ x = feqScalarAtN x
          fun addCand (nCand, acc) =
            if IntInf.>= (nCand, nMin) andalso IntInf.<= (nCand, nMax) andalso not (List.exists (fn y => y = nCand) acc)
            then nCand :: acc
            else acc
          fun collectCands (x0, f0, acc) =
            let
              val acc0 =
                if Real.abs (RealBall.toReal f0) < 0.05 then
                  addCand (IntInf.fromInt (Real.round x0), acc)
                else acc
            in
              if x0 >= nMaxR then List.rev acc0
              else
                let
                  val x1 = stepNext x0
                  val x1B = RealBall.fromBigFloat (BigFloat.fromRealExact x1)
                  val f1 = fBall wpScan x1B
                  val acc' =
                    if (RealBall.isPositive f0 andalso RealBall.isNegative f1) orelse
                       (RealBall.isNegative f0 andalso RealBall.isPositive f1) then
                      let
                        val x0B = RealBall.fromBigFloat (BigFloat.fromRealExact x0)
                        val {value = r, ...} = BallAnalysis.solveReal wpScan (fBall, x0B, x1B)
                      in
                        case RealBall.roundInt r of
                          SOME nCand => addCand (nCand, acc0)
                        | NONE => acc0
                      end
                    else acc0
                in
                  collectCands (x1, f1, acc')
                end
            end
          val xStartB = RealBall.fromIntInf nMin
          val cands = collectCands (nMinR, fBall wpScan xStartB, [])
          val verified = List.mapPartial (fn c =>
            let val e = verifyInteger c in
              if e < ~(Int.max (12, prec div 4)) then SOME (c, e) else NONE
            end) cands
        in
          case verified of
            [] => NONE
          | (c0, e0) :: rest =>
              let
                val (bestC, _) = List.foldl (fn ((c, e), (bc, be)) => if e < be then (c, e) else (bc, be)) (c0, e0) rest
              in
                SOME bestC
              end
        end
    end

  (* ---- 15. large ---- *)

  fun large (prec : int) (l : t, s : ComplexBall.t) : ComplexBall.t BallAnalysis.approx =
    let
      val () = checkPrec ("LFun.large", prec)
      val () =
        if not (ComplexBall.isFinite s) then
          MathError.raiseError (MathError.Domain, "LFun.large", "s must be finite")
        else ()
    in
      case #meta l of
        Zeta =>
          {value = SpecialBall.zetaComplex prec s, rigor = MathError.Certified}
      | Dirichlet (gPrim, chiPrim) =>
          let
            val f = ZnStar.modulus gPrim
            val imAbs = RealBall.toReal (RealBall.abs (ComplexBall.im s))
          in
            if IntInf.<= (f, IntInf.fromInt 120) andalso imAbs <= 200.0 then
              let
                val wp = Int.min (BigFloat.maxPrecBits, prec + 48)
                val fInt = IntInf.toInt f
                val fBall = ComplexBall.fromInt fInt
                val twoPi = RealConst.tau wp
                val ord = ZnStar.charOrder (gPrim, chiPrim)
                val ordInt = IntInf.toInt ord
                val rootsU = Vector.tabulate (ordInt, fn j =>
                  if j = 0 then ComplexBall.one
                  else
                    let val ang = RealBall.mul wp (twoPi, RealBall.fromRational wp (Rational.make (IntInf.fromInt j, ord)))
                    in ComplexElem.exp wp (ComplexBall.rect (RealBall.zero, ang)) end)
                fun sumA (a, acc) =
                  if a >= fInt then acc
                  else if gcdInf (IntInf.fromInt a, f) <> z1 then sumA (a + 1, acc)
                  else
                    let
                      val r = ZnStar.charEvalRat (gPrim, chiPrim, IntInf.fromInt a)
                      val idx = IntInf.toInt (modPos (Rational.num (Rational.* (r, Rational.fromIntInf ord)), ord))
                      val chiA = Vector.sub (rootsU, idx)
                      val af = ComplexBall.fromRational wp (Rational.make (IntInf.fromInt a, f))
                      val hz = SpecialBall.hurwitzZetaComplex wp (s, af)
                    in
                      sumA (a + 1, ComplexBall.add wp (acc, ComplexBall.mul wp (chiA, hz)))
                    end
                val raw = sumA (1, ComplexBall.zero)
                val scale = ComplexElem.pow wp (fBall, ComplexBall.neg s)
              in
                {value = ComplexBall.mul prec (scale, raw), rigor = MathError.Certified}
              end
            else
              let
                val box : LSeries.domain_box = {
                  center = ComplexBall.re s,
                  halfWidth = RealBall.zero,
                  tMax = RealBall.abs (ComplexBall.im s),
                  derivOrder = 0
                }
                val h = LSeries.init prec (#spec l, box)
              in
                LSeries.eval prec (h, s, 0)
              end
          end
      | _ =>
          let
            val box : LSeries.domain_box = {
              center = ComplexBall.re s,
              halfWidth = RealBall.zero,
              tMax = RealBall.abs (ComplexBall.im s),
              derivOrder = 0
            }
            val h = LSeries.init prec (#spec l, box)
          in
            LSeries.eval prec (h, s, 0)
          end
    end

  (* ---- 16. mfSpec ---- *)

  fun isModFormGamma (gam : ComplexBall.t list) : bool =
    case gam of
      [a, b] =>
        (ComplexBall.overlaps (a, ComplexBall.zero) andalso ComplexBall.overlaps (b, ComplexBall.one)) orelse
        (ComplexBall.overlaps (a, ComplexBall.one) andalso ComplexBall.overlaps (b, ComplexBall.zero))
    | _ => false

  fun mfSpec (prec : int) (l : t, _ : ModForm.space) : ComplexBall.t vector * ComplexBall.t vector =
    let
      val () = checkPrec ("LFun.mfSpec", prec)
      val spec = #spec l
      val () =
        if isModFormGamma (#gammaShifts spec) then ()
        else MathError.raiseError (MathError.Domain, "LFun.mfSpec", "L-function must have modular-form gammaShifts [0, 1]")
      val k = #weight spec
    in
      if k < 1 then
        MathError.raiseError (MathError.Domain, "LFun.mfSpec", "weight must be >= 1")
      else if k = 1 then
        (Vector.fromList [], Vector.fromList [ComplexBall.one])
      else
        let
          val box : LSeries.domain_box = {
            center = RealBall.fromRational prec (Rational.make (IntInf.fromInt k, z2)),
            halfWidth = RealBall.fromRational prec (Rational.make (IntInf.fromInt (k - 2), z2)),
            tMax = RealBall.zero,
            derivOrder = 0
          }
          val h = LSeries.init prec (spec, box)
          val vals = Vector.tabulate (k - 1, fn j =>
            #value (LSeries.lambda prec (h, ComplexBall.fromInt (j + 1), 0)))
        in
          if k mod 2 = 1 then
            (vals, Vector.fromList [ComplexBall.one])
          else
            let
              val k2 = k div 2
              val ve = Vector.tabulate (k2 - 1, fn j => Vector.sub (vals, 2 * j + 1))
              val vo = Vector.tabulate (k2, fn j => Vector.sub (vals, 2 * j))
            in
              (ve, vo)
            end
        end
    end

  (* ---- 17. mfFromLfun ---- *)

  fun evalRatPolyAtC (prec : int, p : RatPoly.t, z : ComplexBall.t) : ComplexBall.t =
    let
      val d = RatPoly.degree p
      fun go (i, acc) =
        if i < 0 then acc
        else
          let val ci = ComplexBall.fromRational prec (RatPoly.coeff (p, i)) in
            go (i - 1, ComplexBall.add prec (ComplexBall.mul prec (acc, z), ci))
          end
    in
      if d < 0 then ComplexBall.zero else go (d, ComplexBall.zero)
    end

  fun mfFromLfun (l : t, space : ModForm.space) : ModForm.form option =
    let
      val spec = #spec l
    in
      if not (isModFormGamma (#gammaShifts spec)) then NONE
      else
        let
          val eigs = ModForm.eigenBasis space
          val bForms = ModForm.basis space
          val formsToCheck = if not (List.null eigs) then eigs else bForms
        in
          case formsToCheck of
            [] => NONE
          | f0 :: _ =>
              let
                val (mp, _) = ModForm.params f0
                val nTerms = Int.max (24, #level mp * 3 + 12)
                val lAn = an 96 (l, nTerms)
                val tol = Mag.from2Exp (IntInf.fromInt ~36)
                fun approxZero z = Mag.compare (complexMagUpper z, tol) <> GREATER
                fun matchesForm (f : ModForm.form) : bool =
                  let
                    val (_, fPoly) = ModForm.params f
                    val degF = IntPoly.degree fPoly
                    val cs = ModForm.coefs (f, nTerms, NONE)
                  in
                    if degF <= 1 then
                      let
                        val embs = ModForm.embed 96 (f, NONE)
                        val r0 = Vector.sub (embs, 0)
                        fun chk i =
                          if i >= nTerms then true
                          else
                            let
                              val fi = evalRatPolyAtC (96, Vector.sub (cs, i + 1), r0)
                              val diff = ComplexBall.sub 96 (fi, Vector.sub (lAn, i))
                            in
                              approxZero diff andalso chk (i + 1)
                            end
                      in
                        chk 0
                      end
                    else
                      let
                        val embs = ModForm.embed 96 (f, NONE)
                        fun tryEmb idx =
                          if idx >= Vector.length embs then false
                          else
                            let
                              val r = Vector.sub (embs, idx)
                              fun chk i =
                                if i >= nTerms then true
                                else
                                  let
                                    val fi = evalRatPolyAtC (96, Vector.sub (cs, i + 1), r)
                                    val diff = ComplexBall.sub 96 (fi, Vector.sub (lAn, i))
                                  in
                                    approxZero diff andalso chk (i + 1)
                                  end
                            in
                              chk 0 orelse tryEmb (idx + 1)
                            end
                      in
                        tryEmb 0
                      end
                  end
              in
                case List.find matchesForm eigs of
                  SOME f => SOME f
                | NONE =>
                    (* Try general linear combination in basis bForms *)
                    let
                      val dimB = List.length bForms
                    in
                      if dimB = 0 then NONE
                      else
                        let
                          val checkN = Int.max (dimB + 12, nTerms)
                          val lAn2 = an 96 (l, checkN)
                          val csList = List.map (fn bf => ModForm.coefs (bf, checkN, NONE)) bForms
                          val mat = BallLinAlg.complexFromLists (List.tabulate (dimB, fn r =>
                            let val csr = List.nth (csList, r) in
                              List.tabulate (dimB, fn c =>
                                ComplexBall.fromRational 96 (RatPoly.coeff (Vector.sub (csr, c + 1), 0)))
                            end))
                          val rhs = BallLinAlg.complexFromLists (List.tabulate (dimB, fn r =>
                            [Vector.sub (lAn2, r)]))
                          val matT = BallLinAlg.complexTranspose mat
                        in
                          case BallLinAlg.complexSolve 96 (matT, rhs) of
                            NONE => NONE
                          | SOME sol =>
                              let
                                val cVec = Vector.tabulate (dimB, fn i => BallLinAlg.complexSub (sol, i, 0))
                                val allReal = Vector.foldl (fn (z, ok) =>
                                  ok andalso Mag.compare (realMagUpper (ComplexBall.im z), tol) <> GREATER) true cVec
                              in
                                if not allReal then NONE
                                else
                                  let
                                    val cRats = List.tabulate (dimB, fn i =>
                                      PolyFactor.bestAppr (RealBall.add 96 (ComplexBall.re (Vector.sub (cVec, i)), RealBall.zero),
                                                           IntInf.fromInt 100000))
                                    val candF = ModForm.linear (bForms, cRats)
                                    val candCs = ModForm.coefs (candF, checkN, NONE)
                                    fun chk i =
                                      if i >= checkN then true
                                      else
                                        let
                                          val fv = ComplexBall.fromRational 96 (RatPoly.coeff (Vector.sub (candCs, i + 1), 0))
                                        in
                                          approxZero (ComplexBall.sub 96 (fv, Vector.sub (lAn2, i))) andalso chk (i + 1)
                                        end
                                  in
                                    if chk 0 then SOME candF else NONE
                                  end
                              end
                        end
                    end
              end
        end
    end
end
