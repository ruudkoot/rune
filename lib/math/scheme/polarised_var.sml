(* Brown-Kasprzyk polarised varieties, Reid / Buckley-Reid-Zhou orbifold
   Riemann-Roch, cyclic quotient singularity baskets, Hilbert series and
   numerator extraction, Gorenstein symmetry, and canonical K3, Fano 3-fold,
   and Calabi-Yau 3-fold graded ring families.

   Implements: POLARISED_VAR *)

structure PolarisedVar :> POLARISED_VAR =
struct
  structure R = Rational
  structure P = IntPoly

  type budget = {
    math : MathBudget.t,
    maxAmbientDim : int,
    maxDegree : int,
    maxBasisSize : int,
    maxBlowupSteps : int,
    maxTwistRange : int,
    maxPoints : int,
    maxPrecisionBits : int,
    maxQuadratureNodes : int,
    maxFanCones : int
  }

  type quotient_sing = {
    index : int,
    weights : int list,
    multiplicity : int
  }

  type curve_sing = {
    index : int,
    weights : int list,
    degree : R.t,
    normalNum : int
  }

  type basket = {
    points : quotient_sing list,
    curves : curve_sing list
  }

  type hilbert_series = {
    numerator : P.t,
    weights : int list
  }

  datatype variety_family =
      K3Surface
    | FanoThreefold
    | CalabiYauThreefold
    | CanonicalCurve
    | GeneralPolarised

  type polarised_var = {
    family : variety_family,
    dim : int,
    canonicalWeight : int,
    weights : int list,
    hilbert : hilbert_series,
    basket : basket
  }

  type graded_ring_family = {
    family : variety_family,
    name : string,
    codimension : int,
    weights : int list,
    equationDegrees : int list,
    basket : basket,
    hilbert : hilbert_series
  }

  val z0 = IntInf.fromInt 0
  val z1 = IntInf.fromInt 1

  (* ---- Integer helpers ---- *)

  fun intGcd (a : int, b : int) : int =
    let
      fun go (x, y) = if y = 0 then x else go (y, x mod y)
      val ax = if a < 0 then ~a else a
      val bx = if b < 0 then ~b else b
    in
      go (ax, bx)
    end

  fun intLcm (a : int, b : int) : int =
    if a = 0 orelse b = 0 then 0
    else
      let
        val ax = if a < 0 then ~a else a
        val bx = if b < 0 then ~b else b
        val g = intGcd (ax, bx)
      in
        (ax div g) * bx
      end

  fun posMod (a : int, r : int) : int =
    let val m = a mod r in if m < 0 then m + r else m end

  fun listCompare (cmp : 'a * 'a -> order) (xs : 'a list, ys : 'a list) : order =
    case (xs, ys) of
      ([], []) => EQUAL
    | ([], _ :: _) => LESS
    | (_ :: _, []) => GREATER
    | (x :: xs', y :: ys') =>
        (case cmp (x, y) of
           EQUAL => listCompare cmp (xs', ys')
         | ord => ord)

  fun intSum (xs : int list) : int = List.foldl op + 0 xs

  fun ratPow (x : R.t, e : int) : R.t = R.pow (x, e)

  fun dedupInts (xs : int list) : int list =
    let
      val sorted = ListSort.sort Int.compare xs
      fun go ([], acc) = List.rev acc
        | go (x :: rest, []) = go (rest, [x])
        | go (x :: rest, y :: ys) =
            if x = y then go (rest, y :: ys)
            else go (rest, x :: y :: ys)
    in
      go (sorted, [])
    end

  (* ---- Baskets of cyclic quotient singularities ---- *)

  val emptyBasket : basket = {points = [], curves = []}

  fun validatePointRaw (oper : string, r : int, ws : int list, mult : int) : quotient_sing =
    let
      val () =
        if r < 2 then
          MathError.raiseError (MathError.Domain, oper, "singularity index must be >= 2")
        else if List.null ws then
          MathError.raiseError (MathError.Domain, oper, "singularity weight list must be non-empty")
        else if mult < 1 then
          MathError.raiseError (MathError.Domain, oper, "singularity multiplicity must be >= 1")
        else if List.exists (fn w => w <= 0) ws then
          MathError.raiseError (MathError.Domain, oper, "singularity weights must be strictly positive")
        else ()
      val reduced = List.map (fn w => w mod r) ws
      val () =
        if List.exists (fn w => w = 0) reduced then
          MathError.raiseError (MathError.Domain, oper, "singularity weight is divisible by index")
        else ()
      val gAll = List.foldl intGcd r reduced
      val () =
        if gAll <> 1 then
          MathError.raiseError (MathError.Domain, oper, "cyclic quotient action is not faithful (gcd > 1)")
        else ()
      val sorted = ListSort.sort Int.compare reduced
    in
      {index = r, weights = sorted, multiplicity = mult}
    end

  fun validatePoint (oper : string, pt : quotient_sing) : quotient_sing =
    validatePointRaw (oper, #index pt, #weights pt, #multiplicity pt)

  fun validateCurve (oper : string, crv : curve_sing) : curve_sing =
    let
      val r = #index crv
      val ws = #weights crv
      val () =
        if r < 2 then
          MathError.raiseError (MathError.Domain, oper, "curve singularity index must be >= 2")
        else if List.null ws then
          MathError.raiseError (MathError.Domain, oper, "curve singularity weight list must be non-empty")
        else if List.exists (fn w => w <= 0) ws then
          MathError.raiseError (MathError.Domain, oper, "curve singularity weights must be strictly positive")
        else ()
      val reduced = List.map (fn w => w mod r) ws
      val () =
        if List.exists (fn w => w = 0) reduced then
          MathError.raiseError (MathError.Domain, oper, "curve singularity weight is divisible by index")
        else ()
      val gAll = List.foldl intGcd r reduced
      val () =
        if gAll <> 1 then
          MathError.raiseError (MathError.Domain, oper, "curve quotient action is not faithful (gcd > 1)")
        else ()
    in
      {
        index = r,
        weights = ListSort.sort Int.compare reduced,
        degree = #degree crv,
        normalNum = #normalNum crv
      }
    end

  fun pointSingularity (r : int, ws : int list) : quotient_sing =
    validatePointRaw ("PolarisedVar.pointSingularity", r, ws, 1)

  fun pointKeyCmp (p1 : quotient_sing, p2 : quotient_sing) : order =
    case Int.compare (#index p1, #index p2) of
      EQUAL => listCompare Int.compare (#weights p1, #weights p2)
    | ord => ord

  fun curveKeyCmp (c1 : curve_sing, c2 : curve_sing) : order =
    case Int.compare (#index c1, #index c2) of
      EQUAL =>
        (case listCompare Int.compare (#weights c1, #weights c2) of
           EQUAL =>
             (case R.compare (#degree c1, #degree c2) of
                EQUAL => Int.compare (#normalNum c1, #normalNum c2)
              | ord => ord)
         | ord => ord)
    | ord => ord

  fun insertPointSorted (pt : quotient_sing, pts : quotient_sing list) : quotient_sing list =
    case pts of
      [] => [pt]
    | q :: qs =>
        (case pointKeyCmp (pt, q) of
           LESS => pt :: q :: qs
         | EQUAL =>
             {
               index = #index q,
               weights = #weights q,
               multiplicity = #multiplicity q + #multiplicity pt
             } :: qs
         | GREATER => q :: insertPointSorted (pt, qs))

  fun basketAddPoint (b : basket, pt : quotient_sing) : basket =
    let
      val normPt = validatePoint ("PolarisedVar.basketAddPoint", pt)
    in
      {points = insertPointSorted (normPt, #points b), curves = #curves b}
    end

  fun basketAddCurve (b : basket, crv : curve_sing) : basket =
    let
      val normCrv = validateCurve ("PolarisedVar.basketAddCurve", crv)
      val curves' = ListSort.sort curveKeyCmp (normCrv :: #curves b)
    in
      {points = #points b, curves = curves'}
    end

  fun basketFromPoints (pts : (int * int list) list) : basket =
    List.foldl
      (fn ((r, ws), acc) =>
        let val pt = validatePointRaw ("PolarisedVar.basketFromPoints", r, ws, 1)
        in {points = insertPointSorted (pt, #points acc), curves = #curves acc} end)
      emptyBasket
      pts

  (* Reid-Tai age check: for every m = 1..r-1, age(g^m) = (1/r) * sum (m * a_i mod r).
     Terminal iff sum > r for all m = 1..r-1; Canonical iff sum >= r for all m = 1..r-1. *)
  fun reidTaiCheck (strict : bool, pt : quotient_sing) : bool =
    let
      val normPt = validatePoint ("PolarisedVar.reidTaiCheck", pt)
      val r = #index normPt
      val ws = #weights normPt
      fun check m =
        if m >= r then true
        else
          let
            val s = List.foldl (fn (a, acc) => acc + ((m * a) mod r)) 0 ws
            val ok = if strict then s > r else s >= r
          in
            ok andalso check (m + 1)
          end
    in
      check 1
    end

  fun isTerminalPoint (pt : quotient_sing) : bool = reidTaiCheck (true, pt)

  fun isCanonicalPoint (pt : quotient_sing) : bool = reidTaiCheck (false, pt)

  fun isGorensteinBasket (b : basket) : bool =
    let
      fun ptGor (pt : quotient_sing) : bool =
        let val p = validatePoint ("PolarisedVar.isGorensteinBasket", pt)
        in (intSum (#weights p)) mod (#index p) = 0 end
      fun crvGor (c : curve_sing) : bool =
        let val c' = validateCurve ("PolarisedVar.isGorensteinBasket", c)
        in (intSum (#weights c')) mod (#index c') = 0 end
    in
      List.all ptGor (#points b) andalso List.all crvGor (#curves b)
    end

  fun basketIndex (b : basket) : int =
    let
      val idx1 = List.foldl (fn (p, acc) => intLcm (acc, #index (validatePoint ("PolarisedVar.basketIndex", p)))) 1 (#points b)
      val idx2 = List.foldl (fn (c, acc) => intLcm (acc, #index (validateCurve ("PolarisedVar.basketIndex", c)))) idx1 (#curves b)
    in
      idx2
    end

  (* ---- Exact Kawasaki / Reid Orbifold Dedekind Tables ---- *)

  (* Exact rational table tbl[n] = (1/r) * sum_{j=1}^{r-1} eps^{-j*n} / prod_{a in ws} (1 - eps^{j*a})
     for isolated cyclic quotient singularity (1/r)(ws) with gcd(r, a) = 1 for every a in ws.
     Uses the algebraic identity (1 - t^a)^{-1} = (1/r) sum_{m=0}^{r-1} (r - 1 - m) t^{m*a mod r}
     in Q[t]/(1 + t + ... + t^{r-1}), giving exact integer cyclic convolution with zero floating point. *)
  fun dedekindTableIsolated (oper : string, r : int, ws : int list) : R.t vector =
    let
      val () =
        if List.exists (fn a => intGcd (r, a) <> 1) ws then
          MathError.raiseError
            (MathError.Domain, oper,
             "isolated quotient point requires gcd(index, weight) = 1 for every weight")
        else ()
      val d = List.length ws
      val initPoly = Vector.tabulate (r, fn i => if i = 0 then z1 else z0)
      fun mulFactor (a : int, poly : IntInf.int vector) : IntInf.int vector =
        let
          val fac = Array.array (r, z0)
          fun fillFac m =
            if m >= r then ()
            else
              let
                val idx = (m * a) mod r
                val cur = Array.sub (fac, idx)
              in
                Array.update (fac, idx, IntInf.+ (cur, IntInf.fromInt (r - 1 - m)));
                fillFac (m + 1)
              end
          val () = fillFac 0
          val res = Array.array (r, z0)
          fun loopI i =
            if i >= r then ()
            else
              let val pi = Vector.sub (poly, i)
              in
                if IntInf.compare (pi, z0) = EQUAL then loopI (i + 1)
                else
                  let
                    fun loopJ j =
                      if j >= r then ()
                      else
                        let
                          val fj = Array.sub (fac, j)
                        in
                          if IntInf.compare (fj, z0) = EQUAL then loopJ (j + 1)
                          else
                            let
                              val idx = (i + j) mod r
                              val cur = Array.sub (res, idx)
                            in
                              Array.update (res, idx, IntInf.+ (cur, IntInf.* (pi, fj)));
                              loopJ (j + 1)
                            end
                        end
                  in
                    loopJ 0;
                    loopI (i + 1)
                  end
              end
          val () = loopI 0
        in
          Array.vector res
        end
      val prodPoly = List.foldl mulFactor initPoly ws
      val total = Vector.foldl IntInf.+ z0 prodPoly
      val rInf = IntInf.fromInt r
      fun powInf (base : IntInf.int, e : int) : IntInf.int =
        let
          fun go (k, acc) = if k <= 0 then acc else go (k - 1, IntInf.* (acc, base))
        in
          go (e, z1)
        end
      val denom = powInf (rInf, d + 1)
    in
      Vector.tabulate (r, fn n =>
        R.make (IntInf.- (IntInf.* (rInf, Vector.sub (prodPoly, n)), total), denom))
    end

  (* Reid's zero-normalized orbifold Riemann-Roch contribution c_Q(n) = mult * (tbl[n mod r] - tbl[0]).
     Check:
       - For K3 (d=2): c_Q(n) = - mult * (b*n mod r) * (r - (b*n mod r)) / (2r).
       - For terminal 3-fold 1/r(1, a, r-a): c_Q(n) = mult * sum_{j=1}^{n mod r} ((r^2-1)/(12r) - (bj mod r)(r - (bj mod r))/(2r)).
       - Always vanishes at n = 0. *)
  fun orbifoldCorrection (pt : quotient_sing, canonicalWeight : int, n : int) : R.t =
    let
      val normPt = validatePoint ("PolarisedVar.orbifoldCorrection", pt)
      val r = #index normPt
      val ws = #weights normPt
      val mult = IntInf.fromInt (#multiplicity normPt)
      val _ = canonicalWeight
      val tbl = dedekindTableIsolated ("PolarisedVar.orbifoldCorrection", r, ws)
      val idx = posMod (n, r)
      val diff = R.- (Vector.sub (tbl, idx), Vector.sub (tbl, 0))
    in
      R.* (R.fromIntInf mult, diff)
    end

  (* Raw (unshifted) orbifold contribution of a basket at twist n:
     sum_{Q in points} mult_Q * tbl_Q[n mod r_Q] + sum_{C in curves} (deg(C) * n + N_C / 2) * tbl_C[n mod r_C]. *)
  type prepared_basket = {
    pointTables : (int * IntInf.int * R.t vector) list,
    curveTables : (int * R.t * R.t * R.t vector) list,
    denomWeights : int list
  }

  fun prepareBasket (oper : string, d : int, canonicalWeight : int, b : basket) : prepared_basket =
    let
      val normPts = List.map (fn p => validatePoint (oper, p)) (#points b)
      val normCrvs = List.map (fn c => validateCurve (oper, c)) (#curves b)
      val () =
        List.app (fn p =>
          let
            val r = #index p
            val ws = #weights p
          in
            if List.length ws <> d then
              MathError.raiseError
                (MathError.Domain, oper,
                 "quotient point weight count does not match variety dimension")
            else if posMod (intSum ws + canonicalWeight, r) <> 0 then
              MathError.raiseError
                (MathError.Domain, oper,
                 "quotient point violates local canonical weight condition sum(a_i) = -k mod r")
            else ()
          end)
          normPts
      val () =
        if not (List.null normCrvs) andalso d <> 3 then
          MathError.raiseError
            (MathError.Domain, oper, "curve singularities are only defined on 3-folds")
        else ()
      val () =
        List.app (fn c =>
          if List.length (#weights c) <> 2 then
            MathError.raiseError
              (MathError.Domain, oper, "curve singularity must have 2 transverse weights")
          else ())
          normCrvs
      val ptTbls =
        List.map (fn p =>
          (#index p, IntInf.fromInt (#multiplicity p), dedekindTableIsolated (oper, #index p, #weights p)))
          normPts
      val crvTbls =
        List.map (fn c =>
          (#index c, #degree c, R.make (IntInf.fromInt (#normalNum c), IntInf.fromInt 2),
           dedekindTableIsolated (oper, #index c, #weights c)))
          normCrvs
      val ptIndices = dedupInts (List.map #1 ptTbls)
      val crvIndices = dedupInts (List.map #1 crvTbls)
      (* Denominator weights clearing (1-t)^{d+1}, each (1-t^{r_p}), and each (1-t^{r_c})^2. *)
      val extraWeights =
        let
          fun addCurves ([], acc) = acc
            | addCurves (r :: rs, acc) = addCurves (rs, r :: r :: acc)
          val onlyPts = List.filter (fn r => not (List.exists (fn rc => rc = r) crvIndices)) ptIndices
        in
          ListSort.sort Int.compare (addCurves (crvIndices, onlyPts))
        end
      val baseOnes =
        if List.null extraWeights then List.tabulate (d + 1, fn _ => 1)
        else List.tabulate (d, fn _ => 1)
    in
      {
        pointTables = ptTbls,
        curveTables = crvTbls,
        denomWeights = baseOnes @ extraWeights
      }
    end

  fun evalRawBasket (pb : prepared_basket, n : int) : R.t =
    let
      val ptSum =
        List.foldl
          (fn ((r, mult, tbl), acc) =>
            R.+ (acc, R.* (R.fromIntInf mult, Vector.sub (tbl, posMod (n, r)))))
          R.zero
          (#pointTables pb)
      val nQ = R.fromInt n
      val crvSum =
        List.foldl
          (fn ((r, degC, halfN, tbl), acc) =>
            let
              val factor = R.+ (R.* (degC, nQ), halfN)
              val tv = Vector.sub (tbl, posMod (n, r))
            in
              R.+ (acc, R.* (factor, tv))
            end)
          ptSum
          (#curveTables pb)
    in
      crvSum
    end

  (* ---- Rational Hilbert series polynomial algebra ---- *)

  (* Build product_{w in ws} (1 - t^w) in Z[t]. *)
  fun denomPoly (ws : int list) : P.t =
    List.foldl
      (fn (w, acc) =>
        let
          val fac = P.fromCoeffs (Vector.tabulate (w + 1, fn i =>
            if i = 0 then z1 else if i = w then IntInf.~ z1 else z0))
        in
          P.mul (acc, fac)
        end)
      P.one
      ws

  fun validateWeights (oper : string, ws : int list) : unit =
    if List.null ws then
      MathError.raiseError (MathError.Domain, oper, "weight list must be non-empty")
    else if List.exists (fn w => w <= 0) ws then
      MathError.raiseError (MathError.Domain, oper, "all weights must be strictly positive")
    else ()

  (* Assemble exact hilbert_series = {numerator, weights} from denominator weights and a
     sequence generator seqFn(n) for n >= 0, checking integer exactness and zero tail. *)
  fun assembleSeries (oper : string, denomWs : int list, seqFn : int -> R.t) : hilbert_series =
    let
      val den = denomPoly denomWs
      val degDen = P.degree den
      val checkN = degDen + 8
      val seqVec = Vector.tabulate (checkN, seqFn)
      val () =
        Vector.app (fn v =>
          if not (R.isInt v) then
            MathError.raiseError
              (MathError.Domain, oper,
               "inconsistent orbifold Riemann-Roch data: non-integer Hilbert coefficient " ^ R.toString v)
          else ())
          seqVec
      val seqInt = Vector.map R.num seqVec
      val denCoeffs = P.toCoeffs den
      val denLen = Vector.length denCoeffs
      val numCoeffs = Vector.tabulate (checkN, fn k =>
        let
          val maxJ = Int.min (k, denLen - 1)
          fun go (j, acc) =
            if j > maxJ then acc
            else
              let
                val cj = Vector.sub (denCoeffs, j)
              in
                if IntInf.compare (cj, z0) = EQUAL then go (j + 1, acc)
                else go (j + 1, IntInf.+ (acc, IntInf.* (Vector.sub (seqInt, k - j), cj)))
              end
        in
          go (0, z0)
        end)
      (* Verify tail strictly beyond degree degDen + 2 vanishes (Wait: for k > 0 initial overrides
         the numerator can have degree degDen + k, so check the last 5 entries vanish!). *)
      val tailStart = checkN - 5
      fun checkTail i =
        if i >= checkN then ()
        else if IntInf.compare (Vector.sub (numCoeffs, i), z0) <> EQUAL then
          MathError.raiseError (MathError.Domain, oper, "Hilbert series did not close as a rational function")
        else checkTail (i + 1)
      val () = checkTail tailStart
    in
      {numerator = P.fromCoeffs numCoeffs, weights = ListSort.sort Int.compare denomWs}
    end

  (* ---- Hilbert series constructors ---- *)

  (* General polarised variety of dimension d, canonical weight k, initial genera, and basket.
     Uses Serre duality chi(nD) = P_n + (-1)^d * P_{k - n} (with P_m = 0 for m < 0) to
     recover the smooth Riemann-Roch polynomial P_sm(n) = sum alpha_j (n - k/2)^{parity + 2j}. *)
  fun hilbertSeriesFromData (bdg : budget)
      ({dim, canonicalWeight, initialGenera, basket}
       : {dim : int, canonicalWeight : int, initialGenera : IntInf.int list, basket : basket})
      : hilbert_series =
    let
      val oper = "PolarisedVar.hilbertSeriesFromData"
      val () = SchemeBudget.validate (bdg, oper)
      val () = SchemeBudget.checkAmbientDim (bdg, oper, dim)
      val () =
        if dim < 1 then
          MathError.raiseError (MathError.Domain, oper, "variety dimension must be >= 1")
        else if List.null initialGenera then
          MathError.raiseError (MathError.Domain, oper, "initialGenera must be non-empty")
        else if IntInf.compare (List.hd initialGenera, z1) <> EQUAL then
          MathError.raiseError (MathError.Domain, oper, "initialGenera must begin with P_0 = 1")
        else if List.exists (fn x => IntInf.sign x < 0) initialGenera then
          MathError.raiseError (MathError.Domain, oper, "initialGenera entries must be non-negative")
        else ()
      val pb = prepareBasket (oper, dim, canonicalWeight, basket)
      val gVec = Vector.fromList initialGenera
      val gLen = Vector.length gVec
      val signD = if dim mod 2 = 0 then z1 else IntInf.~ z1
      fun getP (m : int) : IntInf.int option =
        if m < 0 then SOME z0
        else if m < gLen then SOME (Vector.sub (gVec, m))
        else NONE
      val numUnknowns = (dim div 2) + 1
      val parity = dim mod 2
      val halfK = R.make (IntInf.fromInt canonicalWeight, IntInf.fromInt 2)
      (* Gather all n in 0..gLen-1 where both P_n and P_{k-n} are known. *)
      fun collectNodes (n, acc) =
        if n >= gLen then List.rev acc
        else
          case (getP n, getP (canonicalWeight - n)) of
            (SOME pn, SOME pkn) =>
              let
                val chiN = R.fromIntInf (IntInf.+ (pn, IntInf.* (signD, pkn)))
                val smVal = R.- (chiN, evalRawBasket (pb, n))
                val u = R.- (R.fromInt n, halfK)
                val u2 = R.* (u, u)
              in
                if parity = 1 andalso R.isZero u then
                  if R.isZero smVal then collectNodes (n + 1, acc)
                  else MathError.raiseError
                    (MathError.Domain, oper, "inconsistent middle Serre duality value at n = k/2")
                else collectNodes (n + 1, (n, u, u2, smVal) :: acc)
              end
          | _ => collectNodes (n + 1, acc)
      val allNodes = collectNodes (0, [])
      (* Pick first numUnknowns nodes with distinct u^2 values. *)
      fun pickUnique ([], chosen) = List.rev chosen
        | pickUnique (node :: rest, chosen) =
            if List.length chosen = numUnknowns then List.rev chosen
            else
              let
                val (_, _, u2, _) = node
                val seen = List.exists (fn (_, _, v2, _) => R.compare (u2, v2) = EQUAL) chosen
              in
                if seen then pickUnique (rest, chosen)
                else pickUnique (rest, node :: chosen)
              end
      val chosenNodes = pickUnique (allNodes, [])
      val () =
        if List.length chosenNodes < numUnknowns then
          MathError.raiseError
            (MathError.Domain, oper,
             "insufficient initialGenera to determine smooth Riemann-Roch polynomial (need "
             ^ Int.toString numUnknowns ^ " independent nodes, got "
             ^ Int.toString (List.length chosenNodes) ^ ")")
        else ()
      val matRows =
        Vector.fromList
          (List.map (fn (_, u, _, _) =>
            Vector.tabulate (numUnknowns, fn j => ratPow (u, parity + 2 * j)))
            chosenNodes)
      val rhsRows =
        Vector.fromList
          (List.map (fn (_, _, _, smVal) => Vector.fromList [smVal]) chosenNodes)
      val matA = RatMat.fromRows matRows
      val matB = RatMat.fromRows rhsRows
      val alphas =
        case RatMat.solveRightOpt (matA, matB) of
          NONE =>
            MathError.raiseError (MathError.Domain, oper, "singular Riemann-Roch interpolation system")
        | SOME sol =>
            Vector.tabulate (numUnknowns, fn j => RatMat.sub (sol, j, 0))
      val leadAlpha = Vector.sub (alphas, numUnknowns - 1)
      val () =
        if R.sign leadAlpha <= 0 then
          MathError.raiseError
            (MathError.Domain, oper, "polarised variety degree D^d must be strictly positive")
        else ()
      fun evalSmooth (n : int) : R.t =
        let
          val u = R.- (R.fromInt n, halfK)
          fun go (j, acc) =
            if j >= numUnknowns then acc
            else go (j + 1, R.+ (acc, R.* (Vector.sub (alphas, j), ratPow (u, parity + 2 * j))))
        in
          go (0, R.zero)
        end
      (* Verify consistency against all known nodes in initialGenera. *)
      val () =
        List.app (fn (n, _, _, smVal) =>
          if R.compare (evalSmooth n, smVal) <> EQUAL then
            MathError.raiseError
              (MathError.Domain, oper,
               "initialGenera inconsistent with Riemann-Roch at n = " ^ Int.toString n)
          else ())
          allNodes
      (* Verify also that if canonicalWeight >= 0, all P_0..P_k are provided in initialGenera. *)
      val () =
        if canonicalWeight >= 0 andalso gLen <= canonicalWeight then
          MathError.raiseError
            (MathError.Domain, oper,
             "initialGenera must cover twists 0..canonicalWeight when canonicalWeight >= 0")
        else ()
      fun seqFn (n : int) : R.t =
        if n <= canonicalWeight then R.fromIntInf (Vector.sub (gVec, n))
        else R.+ (evalSmooth n, evalRawBasket (pb, n))
      (* Ensure extra denominator degree if canonicalWeight > 0 so tail check covers override degrees. *)
      val degCheck = List.foldl op + 0 (#denomWeights pb) + Int.max (0, canonicalWeight)
      val () = SchemeBudget.checkDegree (bdg, oper, degCheck)
    in
      let
        val den = denomPoly (#denomWeights pb)
        val degDen = P.degree den
        val checkN = degDen + Int.max (0, canonicalWeight) + 8
        val seqVec = Vector.tabulate (checkN, seqFn)
        val () =
          Vector.app (fn v =>
            if not (R.isInt v) then
              MathError.raiseError
                (MathError.Domain, oper,
                 "non-integer Hilbert series coefficient: " ^ R.toString v)
            else ())
            seqVec
        val seqInt = Vector.map R.num seqVec
        val denCoeffs = P.toCoeffs den
        val denLen = Vector.length denCoeffs
        val numCoeffs = Vector.tabulate (checkN, fn k =>
          let
            val maxJ = Int.min (k, denLen - 1)
            fun go (j, acc) =
              if j > maxJ then acc
              else
                let val cj = Vector.sub (denCoeffs, j)
                in
                  if IntInf.compare (cj, z0) = EQUAL then go (j + 1, acc)
                  else go (j + 1, IntInf.+ (acc, IntInf.* (Vector.sub (seqInt, k - j), cj)))
                end
          in
            go (0, z0)
          end)
        fun checkTail i =
          if i >= checkN then ()
          else if IntInf.compare (Vector.sub (numCoeffs, i), z0) <> EQUAL then
            MathError.raiseError (MathError.Domain, oper, "Hilbert series failed rational closure check")
          else checkTail (i + 1)
        val () = checkTail (checkN - 5)
      in
        {numerator = P.fromCoeffs numCoeffs, weights = ListSort.sort Int.compare (#denomWeights pb)}
      end
    end

  fun k3HilbertSeries (bdg : budget) ({genus, basket} : {genus : int, basket : basket}) : hilbert_series =
    let
      val oper = "PolarisedVar.k3HilbertSeries"
      val () = SchemeBudget.validate (bdg, oper)
      val () =
        if genus < ~1 then
          MathError.raiseError (MathError.Domain, oper, "K3 genus must be >= -1")
        else if not (List.null (#curves basket)) then
          MathError.raiseError (MathError.Domain, oper, "K3 surface basket cannot contain curve singularities")
        else ()
      val () =
        List.app (fn pt =>
          let val p = validatePoint (oper, pt)
          in
            if List.length (#weights p) <> 2 then
              MathError.raiseError (MathError.Domain, oper, "K3 point singularity must have dimension 2")
            else if (intSum (#weights p)) mod (#index p) <> 0 then
              MathError.raiseError (MathError.Domain, oper, "K3 point singularity must be Gorenstein (a_1 + a_2 = 0 mod r)")
            else ()
          end)
          (#points basket)
      val p1 = IntInf.fromInt (genus + 1)
    in
      hilbertSeriesFromData bdg {
        dim = 2,
        canonicalWeight = 0,
        initialGenera = [z1, p1],
        basket = basket
      }
    end

  fun fanoThreefoldHilbertSeries (bdg : budget)
      ({fanoIndex, initialGenera, basket}
       : {fanoIndex : int, initialGenera : IntInf.int list, basket : basket})
      : hilbert_series =
    let
      val oper = "PolarisedVar.fanoThreefoldHilbertSeries"
      val () = SchemeBudget.validate (bdg, oper)
      val () =
        if fanoIndex < 1 then
          MathError.raiseError (MathError.Domain, oper, "Fano index must be >= 1")
        else if not (List.null (#curves basket)) then
          MathError.raiseError (MathError.Domain, oper, "terminal Q-Fano 3-fold cannot have curve singularities")
        else ()
      val () =
        List.app (fn pt =>
          let val p = validatePoint (oper, pt)
          in
            if List.length (#weights p) <> 3 then
              MathError.raiseError (MathError.Domain, oper, "Fano 3-fold singularity must have dimension 3")
            else if not (isTerminalPoint p) then
              MathError.raiseError (MathError.Domain, oper, "Fano 3-fold basket point must be terminal")
            else if posMod (intSum (#weights p) - fanoIndex, #index p) <> 0 then
              MathError.raiseError (MathError.Domain, oper, "Fano 3-fold singularity fails sum(a_i) = fanoIndex mod r")
            else ()
          end)
          (#points basket)
      (* Accept either [P_0 = 1, P_1, ...] or shorthand [P_1] (prepending P_0 = 1). *)
      val normGenera =
        case initialGenera of
          [] => MathError.raiseError (MathError.Domain, oper, "initialGenera must be non-empty")
        | [p1] => [z1, p1]
        | gs => gs
    in
      hilbertSeriesFromData bdg {
        dim = 3,
        canonicalWeight = ~fanoIndex,
        initialGenera = normGenera,
        basket = basket
      }
    end

  fun calabiYauThreefoldHilbertSeries (bdg : budget)
      ({h0, degree, c2DotD, basket}
       : {h0 : int, degree : R.t, c2DotD : R.t, basket : basket})
      : hilbert_series =
    let
      val oper = "PolarisedVar.calabiYauThreefoldHilbertSeries"
      val () = SchemeBudget.validate (bdg, oper)
      val () =
        if h0 < 0 then
          MathError.raiseError (MathError.Domain, oper, "h0 must be non-negative")
        else if R.sign degree <= 0 then
          MathError.raiseError (MathError.Domain, oper, "Calabi-Yau 3-fold degree D^3 must be positive")
        else ()
      val pb = prepareBasket (oper, 3, 0, basket)
      val degCheck = List.foldl op + 0 (#denomWeights pb)
      val () = SchemeBudget.checkDegree (bdg, oper, degCheck)
      val sixth = R.make (z1, IntInf.fromInt 6)
      val twelfth = R.make (z1, IntInf.fromInt 12)
      val a3 = R.* (degree, sixth)
      val a1 = R.* (c2DotD, twelfth)
      fun seqFn (n : int) : R.t =
        if n = 0 then R.one
        else
          let
            val nQ = R.fromInt n
            val n3 = R.* (nQ, R.* (nQ, nQ))
          in
            R.+ (R.+ (R.* (a3, n3), R.* (a1, nQ)), evalRawBasket (pb, n))
          end
      val p1Val = seqFn 1
      val () =
        if not (R.isInt p1Val) orelse R.sign p1Val < 0 then
          MathError.raiseError (MathError.Domain, oper, "invalid Calabi-Yau invariants: P_1 is not a non-negative integer")
        else if h0 <> 1 andalso IntInf.compare (IntInf.fromInt h0, R.num p1Val) <> EQUAL then
          MathError.raiseError
            (MathError.Domain, oper,
             "h0 disagrees with both h^0(O_X) = 1 and Riemann-Roch P_1 = " ^ R.toString p1Val)
        else ()
    in
      assembleSeries (oper, #denomWeights pb, seqFn)
    end

  (* ---- Hilbert numerator, expansion, symmetry, and generator search ---- *)

  (* Cancel identical weights between two sorted positive integer lists. *)
  fun cancelWeights (xs : int list, ys : int list) : int list * int list =
    let
      val sx = ListSort.sort Int.compare xs
      val sy = ListSort.sort Int.compare ys
      fun go ([], bs, accA, accB) = (List.rev accA, List.rev accB @ bs)
        | go (as', [], accA, accB) = (List.rev accA @ as', List.rev accB)
        | go (a :: as', b :: bs', accA, accB) =
            (case Int.compare (a, b) of
               EQUAL => go (as', bs', accA, accB)
             | LESS => go (as', b :: bs', a :: accA, accB)
             | GREATER => go (a :: as', bs', accA, b :: accB))
    in
      go (sx, sy, [], [])
    end

  fun tryHilbertNumerator (hs : hilbert_series, candWeights : int list) : P.t option =
    let
      val () = validateWeights ("PolarisedVar.hilbertNumerator", #weights hs)
      val () = validateWeights ("PolarisedVar.hilbertNumerator", candWeights)
      val (remCand, remBase) = cancelWeights (candWeights, #weights hs)
      val numScaled = P.mul (#numerator hs, denomPoly remCand)
      val denRem = denomPoly remBase
    in
      P.exactDiv (numScaled, denRem)
    end

  fun hilbertNumerator (hs : hilbert_series, candWeights : int list) : P.t =
    case tryHilbertNumerator (hs, candWeights) of
      SOME q => q
    | NONE =>
        MathError.raiseError
          (MathError.Domain, "PolarisedVar.hilbertNumerator",
           "candidate weights do not clear the denominator of the Hilbert series")

  fun expandSeriesRaw (hs : hilbert_series, maxDeg : int) : IntInf.int vector =
    let
      val () = validateWeights ("PolarisedVar.hilbertCoeffs", #weights hs)
      val arr = Array.array (maxDeg + 1, z0)
      val numCoeffs = P.toCoeffs (#numerator hs)
      val nLim = Int.min (maxDeg + 1, Vector.length numCoeffs)
      fun init i =
        if i >= nLim then ()
        else (Array.update (arr, i, Vector.sub (numCoeffs, i)); init (i + 1))
      val () = init 0
      fun divByFactor (w : int) : unit =
        let
          fun loop i =
            if i > maxDeg then ()
            else
              let
                val cur = Array.sub (arr, i)
                val prev = Array.sub (arr, i - w)
              in
                Array.update (arr, i, IntInf.+ (cur, prev));
                loop (i + 1)
              end
        in
          loop w
        end
      val () = List.app divByFactor (#weights hs)
    in
      Array.vector arr
    end

  fun hilbertCoeffs (bdg : budget) (hs : hilbert_series, maxDeg : int) : IntInf.int vector =
    let
      val oper = "PolarisedVar.hilbertCoeffs"
      val () = SchemeBudget.checkDegree (bdg, oper, maxDeg)
    in
      expandSeriesRaw (hs, maxDeg)
    end

  fun isGorensteinSeries (hs : hilbert_series) : bool =
    let
      val () = validateWeights ("PolarisedVar.isGorensteinSeries", #weights hs)
      val num = #numerator hs
    in
      if P.isZero num then false
      else if IntInf.compare (P.coeff (num, 0), z0) = EQUAL then false
      else
        let
          val r = P.recip num
        in
          r = num orelse r = P.neg num
        end
    end

  (* Returns true iff polynomial p = 1 + sum_{k>=1} c_k t^k has no positive term before
     its first negative term (or is identically 1), meaning no further minimal generators
     are forced before relations begin. *)
  fun isClearedWithNoPendingGens (p : P.t) : bool =
    let
      val deg = P.degree p
      fun scan k =
        if k > deg then true
        else
          let val s = IntInf.sign (P.coeff (p, k))
          in
            if s < 0 then true
            else if s > 0 then false
            else scan (k + 1)
          end
    in
      deg >= 0 andalso IntInf.compare (P.coeff (p, 0), z1) = EQUAL andalso scan 1
    end

  fun findFirstGenerators (bdg : budget) (hs : hilbert_series, maxWeight : int) : int list =
    let
      val oper = "PolarisedVar.findFirstGenerators"
      val () = SchemeBudget.checkDegree (bdg, oper, maxWeight)
      val () = validateWeights (oper, #weights hs)
      val initVec = expandSeriesRaw (hs, maxWeight)
      val cur = Array.tabulate (maxWeight + 1, fn i => Vector.sub (initVec, i))
      fun multBy1MinusTd (d : int) : unit =
        let
          fun loop i =
            if i < d then ()
            else
              let
                val v = IntInf.- (Array.sub (cur, i), Array.sub (cur, i - d))
              in
                Array.update (cur, i, v);
                loop (i - 1)
              end
        in
          loop maxWeight
        end
      fun addGenCopies (d : int, count : int, gensRev : int list) : int list =
        if count <= 0 then gensRev
        else
          let
            val () = multBy1MinusTd d
            val gensRev' = d :: gensRev
            val () =
              if List.length gensRev' > #maxBasisSize bdg then
                MathError.raiseError (MathError.Budget, oper, "generator count exceeds maxBasisSize")
              else ()
          in
            addGenCopies (d, count - 1, gensRev')
          end
      fun step (d : int, gensRev : int list) : int list =
        if d > maxWeight then List.rev gensRev
        else
          let
            val doneNow =
              if List.null gensRev then false
              else
                case tryHilbertNumerator (hs, List.rev gensRev) of
                  SOME poly => isClearedWithNoPendingGens poly
                | NONE => false
          in
            if doneNow then List.rev gensRev
            else
              let
                val cd = Array.sub (cur, d)
              in
                if IntInf.sign cd > 0 then
                  let
                    val cnt = IntInf.toInt cd
                      handle Overflow =>
                        MathError.raiseError (MathError.Budget, oper, "generator multiplicity overflow")
                    val gensRev' = addGenCopies (d, cnt, gensRev)
                  in
                    step (d + 1, gensRev')
                  end
                else step (d + 1, gensRev)
              end
          end
    in
      step (1, [])
    end

  (* ---- Polarised variety handles and invariants ---- *)

  (* Extract (poleOrderAtOne, leadingPoleCoeff) of hs(t) = N(t) / prod (1 - t^{w_i}) as t -> 1.
     Factor out all (1 - t) roots from N(t): N(t) = (1 - t)^m * M(t) with M(1) <> 0.
     Then pole order is s - m (which equals dim + 1) and D^d = M(1) / prod w_i. *)
  fun poleDataAtOne (oper : string, hs : hilbert_series) : int * R.t =
    let
      val () = validateWeights (oper, #weights hs)
      val oneMinusT = P.fromCoeffs (Vector.fromList [z1, IntInf.~ z1])
      fun strip (p : P.t, mult : int) : P.t * int =
        if P.isZero p then
          MathError.raiseError (MathError.Domain, oper, "Hilbert series numerator cannot be zero")
        else if IntInf.compare (P.eval (p, z1), z0) = EQUAL then
          (case P.exactDiv (p, oneMinusT) of
             SOME q => strip (q, mult + 1)
           | NONE => MathError.raiseError (MathError.Domain, oper, "internal exactDiv failure at t = 1"))
        else (p, mult)
      val (mPoly, mMult) = strip (#numerator hs, 0)
      val s = List.length (#weights hs)
      val poleOrder = s - mMult
      val mAt1 = P.eval (mPoly, z1)
      val prodW = List.foldl (fn (w, acc) => IntInf.* (acc, IntInf.fromInt w)) z1 (#weights hs)
    in
      (poleOrder, R.make (mAt1, prodW))
    end

  fun create (bdg : budget)
      ({family, dim, canonicalWeight, weights, hilbert, basket}
       : {family : variety_family, dim : int, canonicalWeight : int,
          weights : int list, hilbert : hilbert_series, basket : basket})
      : polarised_var =
    let
      val oper = "PolarisedVar.create"
      val () = SchemeBudget.validate (bdg, oper)
      val () = SchemeBudget.checkAmbientDim (bdg, oper, dim)
      val () =
        if dim < 1 then
          MathError.raiseError (MathError.Domain, oper, "variety dimension must be >= 1")
        else ()
      val () = validateWeights (oper, weights)
      val () = validateWeights (oper, #weights hilbert)
      val () =
        if List.length weights < dim + 1 then
          MathError.raiseError (MathError.Domain, oper, "need at least dim + 1 ambient weights")
        else ()
      val _ = prepareBasket (oper, dim, canonicalWeight, basket)
      val (poleOrder, degQ) = poleDataAtOne (oper, hilbert)
      val () =
        if poleOrder <> dim + 1 then
          MathError.raiseError
            (MathError.Domain, oper,
             "Hilbert series pole order " ^ Int.toString poleOrder
             ^ " does not match dim + 1 = " ^ Int.toString (dim + 1))
        else if R.sign degQ <= 0 then
          MathError.raiseError (MathError.Domain, oper, "polarised degree must be positive")
        else ()
      val _ = hilbertNumerator (hilbert, weights)
    in
      {
        family = family,
        dim = dim,
        canonicalWeight = canonicalWeight,
        weights = ListSort.sort Int.compare weights,
        hilbert = hilbert,
        basket = basket
      }
    end

  fun familyOf (v : polarised_var) : variety_family = #family v
  fun dimension (v : polarised_var) : int = #dim v
  fun codimension (v : polarised_var) : int = List.length (#weights v) - 1 - #dim v
  fun canonicalWeight (v : polarised_var) : int = #canonicalWeight v
  fun weights (v : polarised_var) : int list = #weights v
  fun basketOf (v : polarised_var) : basket = #basket v
  fun hilbertOf (v : polarised_var) : hilbert_series = #hilbert v

  fun degree (v : polarised_var) : R.t =
    #2 (poleDataAtOne ("PolarisedVar.degree", #hilbert v))

  fun expectedEquationDegrees (v : polarised_var) : int list =
    let
      val c = codimension v
      val num = hilbertNumerator (#hilbert v, #weights v)
      val degN = P.degree num
      fun repeat (x : int, k : int, acc : int list) : int list =
        if k <= 0 then acc else repeat (x, k - 1, x :: acc)
    in
      if c <= 0 orelse degN <= 0 then []
      else if c = 1 then
        let
          fun scan (k, acc) =
            if k > degN then List.rev acc
            else
              let val ck = P.coeff (num, k)
              in
                if IntInf.sign ck < 0 then
                  scan (k + 1, repeat (k, IntInf.toInt (IntInf.~ ck), acc))
                else scan (k + 1, acc)
              end
        in
          scan (1, [])
        end
      else
        let
          fun scan (k, seenNeg, acc) =
            if k >= degN then List.rev acc
            else
              let val ck = P.coeff (num, k)
              in
                if IntInf.sign ck < 0 then
                  scan (k + 1, true, repeat (k, IntInf.toInt (IntInf.~ ck), acc))
                else if IntInf.sign ck > 0 andalso seenNeg then
                  List.rev acc
                else
                  scan (k + 1, seenNeg, acc)
              end
        in
          scan (1, false, [])
        end
    end

  fun checkHilbertConsistency (bdg : budget) (v : polarised_var, maxDeg : int) : bool =
    let
      val oper = "PolarisedVar.checkHilbertConsistency"
      val () = SchemeBudget.checkDegree (bdg, oper, maxDeg)
      val d = #dim v
      val k = #canonicalWeight v
      val coeffs = hilbertCoeffs bdg (#hilbert v, maxDeg)
      val pb = prepareBasket (oper, d, k, #basket v)
      val signD = if d mod 2 = 0 then z1 else IntInf.~ z1
      (* Check that for all n > k (up to maxDeg), P_n - rawBasket(n) is a polynomial in n
         of degree d whose leading coefficient is degree(v) / d! and which matches
         Serre duality P_n + (-1)^d P_{k-n} for small n >= 0. *)
      val minStart = Int.max (0, k + 1)
      val sampleCount = maxDeg - minStart + 1
    in
      if sampleCount < d + 2 then
        (* Too few twists requested to check polynomiality; verify P_0 = 1 and non-negativity. *)
        IntInf.compare (Vector.sub (coeffs, 0), z1) = EQUAL
        andalso Vector.all (fn x => IntInf.sign x >= 0) coeffs
      else
        let
          val smooth = Vector.tabulate (sampleCount, fn i =>
            let val n = minStart + i
            in R.- (R.fromIntInf (Vector.sub (coeffs, n)), evalRawBasket (pb, n)) end)
          (* Take d-th finite difference of smooth: must be constant = d! * (D^d / d!) = D^d! *)
          fun diffStep (vec : R.t vector) : R.t vector =
            Vector.tabulate (Vector.length vec - 1, fn i =>
              R.- (Vector.sub (vec, i + 1), Vector.sub (vec, i)))
          fun iterDiff (step, vec) =
            if step = 0 then vec else iterDiff (step - 1, diffStep vec)
          val dthDiff = iterDiff (d, smooth)
          val expectedLead = degree v
          val leadOk = Vector.all (fn x => R.compare (x, expectedLead) = EQUAL) dthDiff
          (* Also check Serre duality symmetry at n = 0 when k <= 0 or k < maxDeg. *)
          val serreOk =
            if k > maxDeg then true
            else
              let
                fun getP m =
                  if m < 0 then z0 else Vector.sub (coeffs, m)
                val chi0 = R.fromIntInf (IntInf.+ (getP 0, IntInf.* (signD, getP k)))
                (* Extrapolate smooth polynomial back to n = 0 via backward finite-difference inversion. *)
                fun backwardStep (nTarget : int, curVec : R.t vector, curStart : int) : R.t =
                  if curStart = nTarget then Vector.sub (curVec, 0)
                  else
                    (* Build differences at curStart: smooth(curStart - 1) = sum_{j=0}^d (-1)^j Delta^j(curStart) *)
                    let
                      fun buildDeltas (j, v, acc) =
                        if j > d then acc
                        else
                          let
                            val dj = Vector.sub (v, 0)
                            val signed = if j mod 2 = 0 then dj else R.~ dj
                          in
                            buildDeltas (j + 1, if j = d then v else diffStep v, R.+ (acc, signed))
                          end
                      val prevVal = buildDeltas (0, curVec, R.zero)
                      val nextVec = Vector.tabulate (Vector.length curVec, fn i =>
                        if i = 0 then prevVal else Vector.sub (curVec, i - 1))
                    in
                      backwardStep (nTarget, nextVec, curStart - 1)
                    end
                val sm0 = backwardStep (0, smooth, minStart)
              in
                R.compare (R.+ (sm0, evalRawBasket (pb, 0)), chi0) = EQUAL
              end
        in
          IntInf.compare (Vector.sub (coeffs, 0), z1) = EQUAL
          andalso Vector.all (fn x => IntInf.sign x >= 0) coeffs
          andalso leadOk
          andalso serreOk
        end
    end

  (* ---- Built-in canonical graded ring families ---- *)

  fun makePointBasket (specs : (int * int list * int) list) : basket =
    List.foldl
      (fn ((r, ws, m), acc) =>
        basketAddPoint (acc, {index = r, weights = ws, multiplicity = m}))
      emptyBasket
      specs

  fun completeIntersectionSeries (ws : int list, eqDegs : int list) : hilbert_series =
    {numerator = denomPoly eqDegs, weights = ListSort.sort Int.compare ws}

  fun mkK3CI (name : string, ws : int list, degs : int list, bSpec : (int * int list * int) list)
      : int * graded_ring_family =
    let
      val b = makePointBasket bSpec
      val hs = completeIntersectionSeries (ws, degs)
      val c1 = Vector.sub (expandSeriesRaw (hs, 1), 1)
      val g = IntInf.toInt c1 - 1
    in
      (g, {
        family = K3Surface,
        name = name,
        codimension = List.length ws - 3,
        weights = ws,
        equationDegrees = degs,
        basket = b,
        hilbert = hs
      })
    end

  (* Complete Reid-Yonemura table of all 95 quasismooth K3 weighted hypersurfaces
     X_d in P(w_0, w_1, w_2, w_3) (d = w_0 + w_1 + w_2 + w_3) with exact Du Val baskets. *)
  val reid95K3Table : (int list * int * (int * int list * int) list) list = [
    ([1, 1, 1, 1], 4, []),
    ([1, 1, 1, 2], 5, [(2, [1, 1], 1)]),
    ([1, 1, 1, 3], 6, []),
    ([1, 1, 2, 2], 6, [(2, [1, 1], 3)]),
    ([1, 1, 2, 3], 7, [(2, [1, 1], 1), (3, [1, 2], 1)]),
    ([1, 1, 2, 4], 8, [(2, [1, 1], 2)]),
    ([1, 2, 2, 3], 8, [(2, [1, 1], 4), (3, [1, 2], 1)]),
    ([1, 1, 3, 4], 9, [(4, [1, 3], 1)]),
    ([1, 2, 3, 3], 9, [(2, [1, 1], 1), (3, [1, 2], 3)]),
    ([1, 1, 3, 5], 10, [(3, [1, 2], 1)]),
    ([1, 2, 2, 5], 10, [(2, [1, 1], 5)]),
    ([1, 2, 3, 4], 10, [(2, [1, 1], 2), (3, [1, 2], 1), (4, [1, 3], 1)]),
    ([1, 2, 3, 5], 11, [(2, [1, 1], 1), (3, [1, 2], 1), (5, [2, 3], 1)]),
    ([1, 1, 4, 6], 12, [(2, [1, 1], 1)]),
    ([1, 2, 3, 6], 12, [(2, [1, 1], 2), (3, [1, 2], 2)]),
    ([1, 2, 4, 5], 12, [(2, [1, 1], 3), (5, [1, 4], 1)]),
    ([1, 3, 4, 4], 12, [(4, [1, 3], 3)]),
    ([2, 2, 3, 5], 12, [(2, [1, 1], 6), (5, [2, 3], 1)]),
    ([2, 3, 3, 4], 12, [(2, [1, 1], 3), (3, [1, 2], 4)]),
    ([1, 3, 4, 5], 13, [(3, [1, 2], 1), (4, [1, 3], 1), (5, [1, 4], 1)]),
    ([1, 2, 4, 7], 14, [(2, [1, 1], 3), (4, [1, 3], 1)]),
    ([2, 2, 3, 7], 14, [(2, [1, 1], 7), (3, [1, 2], 1)]),
    ([2, 3, 4, 5], 14, [(2, [1, 1], 3), (3, [1, 2], 1), (4, [1, 3], 1), (5, [2, 3], 1)]),
    ([1, 2, 5, 7], 15, [(2, [1, 1], 1), (7, [2, 5], 1)]),
    ([1, 3, 4, 7], 15, [(4, [1, 3], 1), (7, [3, 4], 1)]),
    ([1, 3, 5, 6], 15, [(3, [1, 2], 2), (6, [1, 5], 1)]),
    ([2, 3, 5, 5], 15, [(2, [1, 1], 1), (5, [2, 3], 3)]),
    ([3, 3, 4, 5], 15, [(3, [1, 2], 5), (4, [1, 3], 1)]),
    ([1, 2, 5, 8], 16, [(2, [1, 1], 2), (5, [2, 3], 1)]),
    ([1, 3, 4, 8], 16, [(3, [1, 2], 1), (4, [1, 3], 2)]),
    ([1, 4, 5, 6], 16, [(2, [1, 1], 1), (5, [1, 4], 1), (6, [1, 5], 1)]),
    ([2, 3, 4, 7], 16, [(2, [1, 1], 4), (3, [1, 2], 1), (7, [3, 4], 1)]),
    ([2, 3, 5, 7], 17, [(2, [1, 1], 1), (3, [1, 2], 1), (5, [2, 3], 1), (7, [2, 5], 1)]),
    ([1, 2, 6, 9], 18, [(2, [1, 1], 3), (3, [1, 2], 1)]),
    ([1, 3, 5, 9], 18, [(3, [1, 2], 2), (5, [1, 4], 1)]),
    ([1, 4, 6, 7], 18, [(2, [1, 1], 1), (4, [1, 3], 1), (7, [1, 6], 1)]),
    ([2, 3, 4, 9], 18, [(2, [1, 1], 4), (3, [1, 2], 2), (4, [1, 3], 1)]),
    ([2, 3, 5, 8], 18, [(2, [1, 1], 2), (5, [2, 3], 1), (8, [3, 5], 1)]),
    ([3, 4, 5, 6], 18, [(2, [1, 1], 1), (3, [1, 2], 3), (4, [1, 3], 1), (5, [1, 4], 1)]),
    ([3, 4, 5, 7], 19, [(3, [1, 2], 1), (4, [1, 3], 1), (5, [2, 3], 1), (7, [3, 4], 1)]),
    ([1, 4, 5, 10], 20, [(2, [1, 1], 1), (5, [1, 4], 2)]),
    ([2, 3, 5, 10], 20, [(2, [1, 1], 2), (3, [1, 2], 1), (5, [2, 3], 2)]),
    ([2, 4, 5, 9], 20, [(2, [1, 1], 5), (9, [4, 5], 1)]),
    ([2, 5, 6, 7], 20, [(2, [1, 1], 3), (6, [1, 5], 1), (7, [2, 5], 1)]),
    ([3, 4, 5, 8], 20, [(3, [1, 2], 1), (4, [1, 3], 2), (8, [3, 5], 1)]),
    ([1, 3, 7, 10], 21, [(10, [3, 7], 1)]),
    ([1, 5, 7, 8], 21, [(5, [2, 3], 1), (8, [1, 7], 1)]),
    ([2, 3, 7, 9], 21, [(2, [1, 1], 1), (3, [1, 2], 2), (9, [2, 7], 1)]),
    ([3, 5, 6, 7], 21, [(3, [1, 2], 3), (5, [2, 3], 1), (6, [1, 5], 1)]),
    ([1, 3, 7, 11], 22, [(3, [1, 2], 1), (7, [3, 4], 1)]),
    ([1, 4, 6, 11], 22, [(2, [1, 1], 1), (4, [1, 3], 1), (6, [1, 5], 1)]),
    ([2, 4, 5, 11], 22, [(2, [1, 1], 5), (4, [1, 3], 1), (5, [1, 4], 1)]),
    ([1, 3, 8, 12], 24, [(3, [1, 2], 2), (4, [1, 3], 1)]),
    ([1, 6, 8, 9], 24, [(2, [1, 1], 1), (3, [1, 2], 1), (9, [1, 8], 1)]),
    ([2, 3, 7, 12], 24, [(2, [1, 1], 2), (3, [1, 2], 2), (7, [2, 5], 1)]),
    ([2, 3, 8, 11], 24, [(2, [1, 1], 3), (11, [3, 8], 1)]),
    ([3, 4, 5, 12], 24, [(3, [1, 2], 2), (4, [1, 3], 2), (5, [2, 3], 1)]),
    ([3, 4, 7, 10], 24, [(2, [1, 1], 1), (7, [3, 4], 1), (10, [3, 7], 1)]),
    ([3, 6, 7, 8], 24, [(2, [1, 1], 1), (3, [1, 2], 4), (7, [1, 6], 1)]),
    ([4, 5, 6, 9], 24, [(2, [1, 1], 2), (3, [1, 2], 1), (5, [1, 4], 1), (9, [4, 5], 1)]),
    ([4, 5, 7, 9], 25, [(4, [1, 3], 1), (7, [2, 5], 1), (9, [4, 5], 1)]),
    ([1, 5, 7, 13], 26, [(5, [2, 3], 1), (7, [1, 6], 1)]),
    ([2, 3, 8, 13], 26, [(2, [1, 1], 3), (3, [1, 2], 1), (8, [3, 5], 1)]),
    ([2, 5, 6, 13], 26, [(2, [1, 1], 4), (5, [2, 3], 1), (6, [1, 5], 1)]),
    ([2, 5, 9, 11], 27, [(2, [1, 1], 1), (5, [1, 4], 1), (11, [2, 9], 1)]),
    ([5, 6, 7, 9], 27, [(3, [1, 2], 1), (5, [1, 4], 1), (6, [1, 5], 1), (7, [2, 5], 1)]),
    ([1, 4, 9, 14], 28, [(2, [1, 1], 1), (9, [4, 5], 1)]),
    ([3, 4, 7, 14], 28, [(2, [1, 1], 1), (3, [1, 2], 1), (7, [3, 4], 2)]),
    ([4, 6, 7, 11], 28, [(2, [1, 1], 2), (6, [1, 5], 1), (11, [4, 7], 1)]),
    ([1, 4, 10, 15], 30, [(2, [1, 1], 1), (4, [1, 3], 1), (5, [1, 4], 1)]),
    ([1, 6, 8, 15], 30, [(2, [1, 1], 1), (3, [1, 2], 1), (8, [1, 7], 1)]),
    ([2, 3, 10, 15], 30, [(2, [1, 1], 3), (3, [1, 2], 2), (5, [2, 3], 1)]),
    ([2, 6, 7, 15], 30, [(2, [1, 1], 5), (3, [1, 2], 1), (7, [1, 6], 1)]),
    ([3, 4, 10, 13], 30, [(2, [1, 1], 1), (4, [1, 3], 1), (13, [3, 10], 1)]),
    ([4, 5, 6, 15], 30, [(2, [1, 1], 2), (3, [1, 2], 1), (4, [1, 3], 1), (5, [1, 4], 2)]),
    ([5, 6, 8, 11], 30, [(2, [1, 1], 1), (8, [3, 5], 1), (11, [5, 6], 1)]),
    ([2, 5, 9, 16], 32, [(2, [1, 1], 2), (5, [1, 4], 1), (9, [2, 7], 1)]),
    ([4, 5, 7, 16], 32, [(4, [1, 3], 2), (5, [1, 4], 1), (7, [2, 5], 1)]),
    ([3, 5, 11, 14], 33, [(5, [1, 4], 1), (14, [3, 11], 1)]),
    ([3, 4, 10, 17], 34, [(2, [1, 1], 1), (3, [1, 2], 1), (4, [1, 3], 1), (10, [3, 7], 1)]),
    ([4, 6, 7, 17], 34, [(2, [1, 1], 2), (4, [1, 3], 1), (6, [1, 5], 1), (7, [3, 4], 1)]),
    ([1, 5, 12, 18], 36, [(5, [2, 3], 1), (6, [1, 5], 1)]),
    ([3, 4, 11, 18], 36, [(2, [1, 1], 1), (3, [1, 2], 2), (11, [4, 7], 1)]),
    ([7, 8, 9, 12], 36, [(3, [1, 2], 1), (4, [1, 3], 1), (7, [2, 5], 1), (8, [1, 7], 1)]),
    ([3, 5, 11, 19], 38, [(3, [1, 2], 1), (5, [1, 4], 1), (11, [3, 8], 1)]),
    ([5, 6, 8, 19], 38, [(2, [1, 1], 1), (5, [1, 4], 1), (6, [1, 5], 1), (8, [3, 5], 1)]),
    ([5, 7, 8, 20], 40, [(4, [1, 3], 1), (5, [2, 3], 2), (7, [1, 6], 1)]),
    ([1, 6, 14, 21], 42, [(2, [1, 1], 1), (3, [1, 2], 1), (7, [1, 6], 1)]),
    ([2, 5, 14, 21], 42, [(2, [1, 1], 3), (5, [1, 4], 1), (7, [2, 5], 1)]),
    ([3, 4, 14, 21], 42, [(2, [1, 1], 1), (3, [1, 2], 2), (4, [1, 3], 1), (7, [3, 4], 1)]),
    ([4, 5, 13, 22], 44, [(2, [1, 1], 1), (5, [2, 3], 1), (13, [4, 9], 1)]),
    ([3, 5, 16, 24], 48, [(3, [1, 2], 2), (5, [1, 4], 1), (8, [3, 5], 1)]),
    ([7, 8, 10, 25], 50, [(2, [1, 1], 1), (5, [2, 3], 1), (7, [3, 4], 1), (8, [1, 7], 1)]),
    ([4, 5, 18, 27], 54, [(2, [1, 1], 1), (4, [1, 3], 1), (5, [2, 3], 1), (9, [4, 5], 1)]),
    ([5, 6, 22, 33], 66, [(2, [1, 1], 1), (3, [1, 2], 1), (5, [2, 3], 1), (11, [5, 6], 1)])
  ]

  fun k3HypName (ws : int list, deg : int) : string =
    "K3(" ^ String.concatWith "," (List.map Int.toString ws) ^ ")_" ^ Int.toString deg

  fun countOnes (ws : int list) : int =
    List.foldl (fn (w, acc) => if w = 1 then acc + 1 else acc) 0 ws

  fun k3Families (bdg : budget) ({maxCodimension, maxGenus} : {maxCodimension : int, maxGenus : int})
      : graded_ring_family list =
    let
      val oper = "PolarisedVar.k3Families"
      val () = SchemeBudget.validate (bdg, oper)
      val () =
        if maxCodimension < 0 then
          MathError.raiseError (MathError.Domain, oper, "maxCodimension must be non-negative")
        else if maxGenus < ~1 then
          MathError.raiseError (MathError.Domain, oper, "maxGenus must be >= -1")
        else ()
      val codim1 =
        if maxCodimension < 1 then []
        else
          List.mapPartial (fn (ws, deg, bSpec) =>
            let val g = countOnes ws - 1
            in
              if g <= maxGenus then
                SOME {
                  family = K3Surface,
                  name = k3HypName (ws, deg),
                  codimension = 1,
                  weights = ws,
                  equationDegrees = [deg],
                  basket = makePointBasket bSpec,
                  hilbert = completeIntersectionSeries (ws, [deg])
                }
              else NONE
            end)
            reid95K3Table
      val k3g6Hs : hilbert_series = {
        numerator = P.fromCoeffs (Vector.fromList
          (List.map IntInf.fromInt [1, 0, ~6, 5, 5, ~6, 0, 1])),
        weights = [1, 1, 1, 1, 1, 1, 1]
      }
      val higherCodim : (int * graded_ring_family) list = [
        mkK3CI ("K3(1,1,1,1,1)_{2,3}", [1, 1, 1, 1, 1], [2, 3], []),
        mkK3CI ("K3(1,1,1,2,2)_{3,4}", [1, 1, 1, 2, 2], [3, 4], [(2, [1, 1], 2)]),
        mkK3CI ("K3(1,1,1,2,3)_{4,4}", [1, 1, 1, 2, 3], [4, 4], [(3, [1, 2], 1)]),
        mkK3CI ("K3(1,1,1,1,1,1)_{2,2,2}", [1, 1, 1, 1, 1, 1], [2, 2, 2], []),
        (6, {
          family = K3Surface,
          name = "K3(1,1,1,1,1,1,1)_g6",
          codimension = 4,
          weights = [1, 1, 1, 1, 1, 1, 1],
          equationDegrees = [2, 2, 2, 2, 2, 2],
          basket = emptyBasket,
          hilbert = k3g6Hs
        })
      ]
      val higherFiltered =
        List.map #2
          (List.filter (fn (g, entry) => #codimension entry <= maxCodimension andalso g <= maxGenus) higherCodim)
    in
      codim1 @ higherFiltered
    end

  fun mkFanoCI (fIdx : int, name : string, ws : int list, degs : int list, bSpec : (int * int list * int) list)
      : int * graded_ring_family =
    (fIdx, {
      family = FanoThreefold,
      name = name,
      codimension = List.length ws - 4,
      weights = ws,
      equationDegrees = degs,
      basket = makePointBasket bSpec,
      hilbert = completeIntersectionSeries (ws, degs)
    })

  fun fanoThreefoldFamilies (bdg : budget)
      ({fanoIndex, maxCodimension} : {fanoIndex : int, maxCodimension : int})
      : graded_ring_family list =
    let
      val oper = "PolarisedVar.fanoThreefoldFamilies"
      val () = SchemeBudget.validate (bdg, oper)
      val () =
        if fanoIndex < 1 then
          MathError.raiseError (MathError.Domain, oper, "fanoIndex must be >= 1")
        else if maxCodimension < 0 then
          MathError.raiseError (MathError.Domain, oper, "maxCodimension must be non-negative")
        else ()
      val v5Hs : hilbert_series = {
        numerator = P.fromCoeffs (Vector.fromList
          (List.map IntInf.fromInt [1, 0, ~5, 5, 0, ~1])),
        weights = [1, 1, 1, 1, 1, 1, 1]
      }
      val all : (int * graded_ring_family) list = [
        (* Index 1 Fano 3-folds *)
        mkFanoCI (1, "Fano3(1,1,1,1,1)_4", [1, 1, 1, 1, 1], [4], []),
        mkFanoCI (1, "Fano3(1,1,1,1,3)_6", [1, 1, 1, 1, 3], [6], []),
        mkFanoCI (1, "Fano3(1,1,1,1,2)_5", [1, 1, 1, 1, 2], [5], [(2, [1, 1, 1], 1)]),
        mkFanoCI (1, "Fano3(1,1,1,2,2)_6", [1, 1, 1, 2, 2], [6], [(2, [1, 1, 1], 3)]),
        mkFanoCI (1, "Fano3(1,1,1,2,3)_7", [1, 1, 1, 2, 3], [7], [(2, [1, 1, 1], 1), (3, [1, 1, 2], 1)]),
        mkFanoCI (1, "Fano3(1,1,2,2,5)_10", [1, 1, 2, 2, 5], [10], [(2, [1, 1, 1], 5)]),
        mkFanoCI (1, "Fano3(1,1,1,1,1,1)_{2,3}", [1, 1, 1, 1, 1, 1], [2, 3], []),
        mkFanoCI (1, "Fano3(1,1,1,1,1,1,1)_{2,2,2}", [1, 1, 1, 1, 1, 1, 1], [2, 2, 2], []),
        (* Index 2 del Pezzo / Q-Fano 3-folds *)
        mkFanoCI (2, "Fano3(1,1,1,1,1)_3", [1, 1, 1, 1, 1], [3], []),
        mkFanoCI (2, "Fano3(1,1,1,1,2)_4", [1, 1, 1, 1, 2], [4], []),
        mkFanoCI (2, "Fano3(1,1,1,2,3)_6", [1, 1, 1, 2, 3], [6], []),
        mkFanoCI (2, "Fano3(1,1,2,3,5)_10", [1, 1, 2, 3, 5], [10], [(3, [1, 2, 2], 1)]),
        mkFanoCI (2, "Fano3(1,1,1,1,1,1)_{2,2}", [1, 1, 1, 1, 1, 1], [2, 2], []),
        (2, {
          family = FanoThreefold,
          name = "Fano3(1,1,1,1,1,1,1)_V5",
          codimension = 3,
          weights = [1, 1, 1, 1, 1, 1, 1],
          equationDegrees = [2, 2, 2, 2, 2],
          basket = emptyBasket,
          hilbert = v5Hs
        }),
        (* Index 3 Fano 3-folds *)
        mkFanoCI (3, "Fano3(1,1,1,1,1)_2", [1, 1, 1, 1, 1], [2], []),
        mkFanoCI (3, "Fano3(1,2,3,4,5)_12", [1, 2, 3, 4, 5], [12], [(2, [1, 1, 1], 3), (5, [1, 3, 4], 1)]),
        (* Index 4 Fano 3-fold (P^3) *)
        mkFanoCI (4, "Fano3(1,1,1,1)_P3", [1, 1, 1, 1], [], [])
      ]
    in
      List.map #2
        (List.filter (fn (fi, entry) => fi = fanoIndex andalso #codimension entry <= maxCodimension) all)
    end

  fun mkCYCI (name : string, ws : int list, degs : int list, bSpec : (int * int list * int) list)
      : graded_ring_family = {
    family = CalabiYauThreefold,
    name = name,
    codimension = List.length ws - 4,
    weights = ws,
    equationDegrees = degs,
    basket = makePointBasket bSpec,
    hilbert = completeIntersectionSeries (ws, degs)
  }

  fun calabiYauFamilies (bdg : budget) ({maxCodimension} : {maxCodimension : int})
      : graded_ring_family list =
    let
      val oper = "PolarisedVar.calabiYauFamilies"
      val () = SchemeBudget.validate (bdg, oper)
      val () =
        if maxCodimension < 0 then
          MathError.raiseError (MathError.Domain, oper, "maxCodimension must be non-negative")
        else ()
      val all : graded_ring_family list = [
        mkCYCI ("CY3(1,1,1,1,1)_5", [1, 1, 1, 1, 1], [5], []),
        mkCYCI ("CY3(1,1,1,1,2)_6", [1, 1, 1, 1, 2], [6], []),
        mkCYCI ("CY3(1,1,1,1,4)_8", [1, 1, 1, 1, 4], [8], []),
        mkCYCI ("CY3(1,1,1,2,5)_10", [1, 1, 1, 2, 5], [10], []),
        mkCYCI ("CY3(1,1,1,3,3)_9", [1, 1, 1, 3, 3], [9], [(3, [1, 1, 1], 3)]),
        mkCYCI ("CY3(1,1,1,1,1,1)_{2,4}", [1, 1, 1, 1, 1, 1], [2, 4], []),
        mkCYCI ("CY3(1,1,1,1,1,1)_{3,3}", [1, 1, 1, 1, 1, 1], [3, 3], []),
        mkCYCI ("CY3(1,1,1,1,1,1,1)_{2,2,3}", [1, 1, 1, 1, 1, 1, 1], [2, 2, 3], []),
        mkCYCI ("CY3(1,1,1,1,1,1,1,1)_{2,2,2,2}", [1, 1, 1, 1, 1, 1, 1, 1], [2, 2, 2, 2], [])
      ]
    in
      List.filter (fn entry => #codimension entry <= maxCodimension) all
    end
end
