(* William Stein's modular abelian varieties J_0(N), J_1(N), and A_f backed by
   ModSym homology lattices, ModForm Nebentypus spaces, and ModSS monodromy
   pairings: isogeny decomposition, Hecke and Atkin-Lehner operators,
   endomorphism algebra dimension, torsion bounds, component groups,
   Tamagawa numbers, modular degree, and L-series.

   Implements: MOD_AB_VAR *)

structure ModAbVar :> MOD_AB_VAR =
struct
  val i0 : IntInf.int = IntInf.fromInt 0
  val i1 : IntInf.int = IntInf.fromInt 1
  val i2 : IntInf.int = IntInf.fromInt 2
  val i12 : IntInf.int = IntInf.fromInt 12
  val r0 = Rational.zero
  val r1 = Rational.one

  (* ---- Internal representation ---- *)

  (* A non-trivial Nebentypus simple factor A_f arising from ModForm eigenform f in S_2(N, chi) *)
  type neb_factor = {
    newLevel : int,
    multiplicity : int,
    group : ZnStar.group,
    chi : ZnStar.dchar,
    form : ModForm.form,
    fieldPoly : IntPoly.t, (* irreducible polynomial of Q(f) of degree d_f *)
    deg : int,
    isRatChar : bool
  }

  datatype variety_impl =
      JZeroImpl of {
        lev : int,
        dimVal : int,
        isFullJ0 : bool,
        msPlus : ModSym.space,
        subPlus : ModSym.subspace
      }
    | JOneImpl of {
        lev : int,
        dimVal : int,
        j0Part : {msPlus : ModSym.space, subPlus : ModSym.subspace, dimJ0 : int},
        nebFactors : neb_factor list
      }

  type t = variety_impl

  type isogeny_factor = {
    variety : t,
    multiplicity : int,
    newLevel : int
  }

  type l_series_data = {
    conductor : IntInf.int,
    degree : int,
    rootNumber : int option,
    spec : LSeries.spec
  }

  (* ---- Helpers ---- *)

  fun powInf (b : IntInf.int, e : int) : IntInf.int =
    if e <= 0 then i1
    else
      let
        fun go (base, k, acc) =
          if k = 0 then acc
          else
            let val acc' = if k mod 2 = 1 then IntInf.* (acc, base) else acc
            in go (IntInf.* (base, base), k div 2, acc') end
      in
        go (b, e, i1)
      end

  fun evalPolyMat (p : RatPoly.t, a : RatMat.t) : RatMat.t =
    let
      val n = RatMat.rows a
      val d = RatPoly.degree p
    in
      if n = 0 then a
      else if d < 0 then RatMat.scale (r0, a)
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
          loop (d - 1, RatMat.scale (RatPoly.coeff (p, d), idN))
        end
    end

  fun subDim (ms : ModSym.space, sub : ModSym.subspace) : int =
    RatMat.rows (ModSym.hecke (ms, 1, SOME sub))

  (* Multiplication-by-poly matrix on Q[y]/(modPoly) (row-action: row j is y^j * elt mod modPoly) *)
  fun multMatInField (modPoly : RatPoly.t, elt : RatPoly.t) : RatMat.t =
    let
      val d = RatPoly.degree modPoly
    in
      if d <= 1 then
        let
          val v =
            if d = 1 then
              RatPoly.eval (elt, Rational./ (Rational.~ (RatPoly.coeff (modPoly, 0)), RatPoly.lead modPoly))
            else RatPoly.coeff (elt, 0)
        in
          RatMat.fromRows (Vector.fromList [Vector.fromList [v]])
        end
      else
        let
          val eRed = #2 (RatPoly.divRem (elt, modPoly))
          fun rowJ j =
            let
              val prod = #2 (RatPoly.divRem (RatPoly.mul (RatPoly.pow (RatPoly.x, j), eRed), modPoly))
            in
              Vector.tabulate (d, fn k => RatPoly.coeff (prod, k))
            end
        in
          RatMat.fromRows (Vector.tabulate (d, rowJ))
        end
    end

  (* Enumerate all Galois-conjugacy orbit representatives of even nontrivial Dirichlet characters mod N *)
  fun evenNontrivialCharOrbits (n : int) : (ZnStar.group * ZnStar.dchar) list =
    let
      val g = ZnStar.init (IntInf.fromInt n)
      val cyc = AbelianGroup.invariants (ZnStar.abelianGroup g)
      fun enumExps [] = [[]]
        | enumExps (ord :: rest) =
            let
              val tails = enumExps rest
              val kMax = IntInf.toInt ord
              fun addK (k, acc) =
                if k >= kMax then acc
                else
                  let val kInf = IntInf.fromInt k in
                    addK (k + 1, acc @ List.map (fn t => kInf :: t) tails)
                  end
            in
              addK (0, [])
            end
      val allChars = List.map (fn exps => ZnStar.charFromVec (g, exps)) (enumExps cyc)
      val evenNonTriv = List.filter (fn c =>
        not (ZnStar.charIsOdd (g, c)) andalso ZnStar.charOrder (g, c) <> i1) allChars
      fun dedupOrbits ([], seenConreys, acc) = List.rev acc
        | dedupOrbits (c :: rest, seen, acc) =
            let val ce = ZnStar.conreyExp (g, c) in
              if List.exists (fn x => x = ce) seen then dedupOrbits (rest, seen, acc)
              else
                let
                  val orb = ZnStar.charGalois (g, c)
                  val orbIds = List.map (fn oc => ZnStar.conreyExp (g, oc)) orb
                in
                  dedupOrbits (rest, orbIds @ seen, (g, c) :: acc)
                end
            end
    in
      dedupOrbits (evenNonTriv, [], [])
    end

  (* ---- Constructors ---- *)

  fun jZero (lev : int) : t =
    if lev < 1 then
      MathError.raiseError (MathError.Domain, "ModAbVar.jZero", "level must be >= 1")
    else
      let
        val msPlus = ModSym.init {level = lev, weight = 2, sign = 1}
        val cusp = ModSym.cuspidal msPlus
        val d = subDim (msPlus, cusp)
      in
        JZeroImpl {lev = lev, dimVal = d, isFullJ0 = true, msPlus = msPlus, subPlus = cusp}
      end

  fun fromNewform (ms : ModSym.space, eigSub : ModSym.subspace) : t =
    if ModSym.getWeight ms <> 2 orelse ModSym.getSign ms <> 1 then
      MathError.raiseError (MathError.Domain, "ModAbVar.fromNewform",
        "fromNewform requires weight 2 and sign +1")
    else
      let
        val d = subDim (ms, eigSub)
      in
        if d = 0 then
          MathError.raiseError (MathError.Domain, "ModAbVar.fromNewform", "subspace is zero-dimensional")
        else
          let
            val lev = ModSym.getLevel ms
            val fullDim = subDim (ms, ModSym.cuspidal ms)
          in
            JZeroImpl {
              lev = lev,
              dimVal = d,
              isFullJ0 = (d = fullDim),
              msPlus = ms,
              subPlus = eigSub
            }
          end
      end

  fun jOne (lev : int) : t =
    if lev < 1 then
      MathError.raiseError (MathError.Domain, "ModAbVar.jOne", "level must be >= 1")
    else
      let
        val msPlus = ModSym.init {level = lev, weight = 2, sign = 1}
        val cusp = ModSym.cuspidal msPlus
        val dimJ0 = subDim (msPlus, cusp)
        val orbits = evenNontrivialCharOrbits lev
        val divsN = Vector.foldr op:: [] (FactorInt.divisors (IntInf.fromInt lev))
        (* For each nontrivial even character orbit [chi] mod N, collect newform factors at all
           divisors M | N divisible by cond(chi), with multiplicity numDiv(N / M)! *)
        val nebFactors = List.concat (List.map (fn (gN, chiN) =>
          let
            val (gPrim, chiPrim) = ZnStar.charToPrimitive (gN, chiN)
            val cond = ZnStar.modulus gPrim
          in
            List.concat (List.map (fn mInf =>
              if IntInf.rem (mInf, cond) <> i0 then []
              else
                let
                  val m = IntInf.toInt mInf
                  val (gM, chiM) =
                    if mInf = cond then (gPrim, chiPrim)
                    else ZnStar.charInduce (gPrim, chiPrim, mInf)
                  val params : ModForm.params = {
                    level = m,
                    weight = Rational.fromInt 2,
                    nebentypus = (gM, chiM)
                  }
                  val dimNew = ModForm.dim (params, ModForm.NewCuspidal)
                in
                  if dimNew = 0 then []
                  else
                    let
                      val sp = ModForm.init (params, ModForm.NewCuspidal)
                      val eigs = ModForm.eigenBasis sp
                      val mult = IntInf.toInt (ArithFn.numDiv (IntInf.div (IntInf.fromInt lev, mInf)))
                      val ordChi = IntInf.toInt (ZnStar.charOrder (gM, chiM))
                    in
                      List.map (fn f =>
                        let
                          val (_, fPoly) = ModForm.params f
                          val degF = Int.max (1, IntPoly.degree fPoly)
                        in
                          {
                            newLevel = m,
                            multiplicity = mult,
                            group = gM,
                            chi = chiM,
                            form = f,
                            fieldPoly = fPoly,
                            deg = degF,
                            isRatChar = (ordChi <= 2)
                          }
                        end) eigs
                    end
                end) divsN)
          end) orbits)
        val dimNeb = List.foldl (fn (nf, acc) => acc + #multiplicity nf * #deg nf) 0 nebFactors
      in
        if List.null nebFactors then
          JZeroImpl {lev = lev, dimVal = dimJ0, isFullJ0 = true, msPlus = msPlus, subPlus = cusp}
        else
          JOneImpl {
            lev = lev,
            dimVal = dimJ0 + dimNeb,
            j0Part = {msPlus = msPlus, subPlus = cusp, dimJ0 = dimJ0},
            nebFactors = nebFactors
          }
      end

  (* ---- Accessors & Integral Homology ---- *)

  fun dimension (a : t) : int =
    case a of
      JZeroImpl {dimVal, ...} => dimVal
    | JOneImpl {dimVal, ...} => dimVal

  fun level (a : t) : int =
    case a of
      JZeroImpl {lev, ...} => lev
    | JOneImpl {lev, ...} => lev

  fun integralHomology (a : t) : IntMat.t =
    case a of
      JZeroImpl {msPlus, subPlus, ...} => ModSym.lattice (msPlus, subPlus)
    | JOneImpl _ =>
        MathError.raiseError (MathError.Unsupported, "ModAbVar.integralHomology",
          "integralHomology is supported for J_0-varieties")

  (* ---- Hecke and Atkin-Lehner operators ---- *)

  fun evalChiInField (nf : neb_factor, ell : IntInf.int) : RatPoly.t =
    let
      val g = #group nf
      val chi = #chi nf
      val m = ZnStar.modulus g
    in
      if FactorInt.gcd (ell, m) <> i1 then RatPoly.zero
      else
        let
          val ord = IntInf.toInt (ZnStar.charOrder (g, chi))
          val r = ZnStar.charEvalRat (g, chi, ell)
        in
          if ord <= 2 then
            if Rational.isZero r then RatPoly.one else RatPoly.const (Rational.fromInt (~1))
          else
            (* Embed zeta_ord^e into Q[y]/(fieldPoly) by checking root of Phi_ord or using direct power if fieldPoly = Phi_ord *)
            let
              val fPoly = RatPoly.fromIntPoly (#fieldPoly nf)
              val prod = Rational.* (r, Rational.fromInt ord)
              val e = IntInf.toInt (IntInf.mod (Rational.num prod, IntInf.fromInt ord))
              val cyclo = RatPoly.fromIntPoly (SpecialPoly.cyclo ord)
            in
              if fPoly = cyclo then
                #2 (RatPoly.divRem (RatPoly.pow (RatPoly.x, e), fPoly))
              else
                (* General case: find root of cyclo in Q[y]/(fPoly) by factoring cyclo over Q(alpha) *)
                let
                  val (_, facs) = PolyFactor.factorAlgExtQ (fPoly,
                    Vector.tabulate (RatPoly.degree cyclo + 1, fn i => Vector.fromList [RatPoly.coeff (cyclo, i)]))
                  fun findLin [] = RatPoly.one
                    | findLin ((linP, _) :: rest) =
                        if Vector.length linP = 2 then
                          let
                            val c0 = RatPoly.neg (RatPoly.fromCoeffs (Vector.sub (linP, 0)))
                            val z = #2 (RatPoly.divRem (c0, fPoly))
                          in
                            #2 (RatPoly.divRem (RatPoly.pow (z, e), fPoly))
                          end
                        else findLin rest
                in
                  findLin facs
                end
            end
        end
    end

  fun heckeOnNebFactor (nf : neb_factor, m : int) : RatMat.t =
    let
      val am = ModForm.coef (#form nf, m)
      val fPoly = RatPoly.fromIntPoly (#fieldPoly nf)
      val mat1 = multMatInField (fPoly, am)
    in
      if #multiplicity nf = 1 then mat1
      else RatMat.directSum (List.tabulate (#multiplicity nf, fn _ => mat1))
    end

  fun heckeOperator (a : t, m : int) : RatMat.t =
    if m < 1 then
      MathError.raiseError (MathError.Domain, "ModAbVar.heckeOperator", "m must be >= 1")
    else if dimension a = 0 then RatMat.identity 0
    else
      case a of
        JZeroImpl {msPlus, subPlus, ...} => ModSym.hecke (msPlus, m, SOME subPlus)
      | JOneImpl {j0Part, nebFactors, ...} =>
          let
            val j0Blocks =
              if #dimJ0 j0Part = 0 then []
              else [ModSym.hecke (#msPlus j0Part, m, SOME (#subPlus j0Part))]
            val nebBlocks = List.map (fn nf => heckeOnNebFactor (nf, m)) nebFactors
          in
            RatMat.directSum (j0Blocks @ nebBlocks)
          end

  fun atkinLehner (a : t, q : int) : RatMat.t =
    case a of
      JZeroImpl {lev, dimVal, msPlus, subPlus, ...} =>
        if q < 1 orelse lev mod q <> 0 orelse FactorInt.gcd (IntInf.fromInt q, IntInf.fromInt (lev div q)) <> i1 then
          MathError.raiseError (MathError.Domain, "ModAbVar.atkinLehner",
            "q must be an exact Hall divisor of level")
        else if dimVal = 0 then RatMat.identity 0
        else ModSym.atkinLehner (msPlus, q, SOME subPlus)
    | JOneImpl _ =>
        MathError.raiseError (MathError.Unsupported, "ModAbVar.atkinLehner",
          "Atkin-Lehner involution requires a J_0-variety")

  (* ---- Isogeny Decomposition & Endomorphism Algebra Dimension ---- *)

  fun decomposeJ0Full (lev : int) : isogeny_factor list =
    let
      val levInf = IntInf.fromInt lev
      val divs = Vector.foldr op:: [] (FactorInt.divisors levInf)
    in
      List.concat (List.map (fn mInf =>
        let
          val m = IntInf.toInt mInf
          val msM = ModSym.init {level = m, weight = 2, sign = 1}
          val newM = ModSym.newSpace msM
          val dNew = subDim (msM, newM)
        in
          if dNew = 0 then []
          else
            let
              val parts = ModSym.split (msM, SOME newM, NONE)
              val mult = IntInf.toInt (ArithFn.numDiv (IntInf.div (levInf, mInf)))
            in
              List.map (fn part =>
                {variety = fromNewform (msM, part), multiplicity = mult, newLevel = m}) parts
            end
        end) divs)
    end

  fun isogenyDecomposition (a : t) : isogeny_factor list =
    if dimension a = 0 then []
    else
      case a of
        JZeroImpl {lev, isFullJ0, msPlus, subPlus, ...} =>
          if isFullJ0 then decomposeJ0Full lev
          else
            let
              (* Split subPlus into Hecke-irreducible parts and identify each part's newform level
                 by matching good Hecke characteristic polynomials against full J_0(lev) newforms! *)
              val allNew = decomposeJ0Full lev
              val parts = ModSym.split (msPlus, SOME subPlus, NONE)
              val goodPrimes =
                List.filter (fn p => lev mod p <> 0)
                  (List.map IntInf.toInt (Vector.foldr op:: [] (Prime.primesInRange (i2, IntInf.fromInt 19))))
              fun fpSig (v : t, ps : int list) : RatPoly.t list =
                List.map (fn p => RatMat.charPoly (heckeOperator (v, p))) ps
              fun subSig (s : ModSym.subspace, ps : int list) : RatPoly.t list =
                List.map (fn p => RatMat.charPoly (ModSym.hecke (msPlus, p, SOME s))) ps
              val initPrimes = List.take (goodPrimes, Int.min (3, List.length goodPrimes))
              val allNewWithSig = List.map (fn fac => (fac, fpSig (#variety fac, initPrimes))) allNew
              (* Group matched parts by their newform representative *)
              fun matchOne (s : ModSym.subspace) : isogeny_factor =
                let
                  val sigS = subSig (s, initPrimes)
                  val dS = subDim (msPlus, s)
                  fun find [] = {variety = fromNewform (msPlus, s), multiplicity = 1, newLevel = lev}
                    | find ((fac, sigF) :: rest) =
                        let val dF = dimension (#variety fac) in
                          if dS mod dF = 0 andalso
                             ListPair.all (fn (pS, pF) => pS = RatPoly.pow (pF, dS div dF)) (sigS, sigF)
                          then
                            {variety = #variety fac, multiplicity = dS div dF, newLevel = #newLevel fac}
                          else find rest
                        end
                in
                  find allNewWithSig
                end
              val matched = List.map matchOne parts
              (* Merge identical simple factors (same newLevel and good Hecke signature) *)
              fun merge ([], acc) = List.rev acc
                | merge (fac :: rest, acc) =
                    let
                      val sigF = fpSig (#variety fac, initPrimes)
                      fun addTo [] = [fac]
                        | addTo (x :: xs) =
                            if #newLevel x = #newLevel fac andalso fpSig (#variety x, initPrimes) = sigF then
                              {variety = #variety x,
                               multiplicity = #multiplicity x + #multiplicity fac,
                               newLevel = #newLevel x} :: xs
                            else x :: addTo xs
                    in
                      merge (rest, addTo acc)
                    end
            in
              merge (matched, [])
            end
      | JOneImpl {lev, j0Part, nebFactors, ...} =>
          let
            val j0Facs = if #dimJ0 j0Part = 0 then [] else decomposeJ0Full lev
            val nebFacs = List.map (fn nf =>
              let
                val singleNf : neb_factor = {
                  newLevel = #newLevel nf, multiplicity = 1,
                  group = #group nf, chi = #chi nf, form = #form nf,
                  fieldPoly = #fieldPoly nf, deg = #deg nf, isRatChar = #isRatChar nf
                }
                val emptyMs = ModSym.init {level = 1, weight = 2, sign = 1}
                val v = JOneImpl {
                  lev = #newLevel nf,
                  dimVal = #deg nf,
                  j0Part = {msPlus = emptyMs, subPlus = ModSym.cuspidal emptyMs, dimJ0 = 0},
                  nebFactors = [singleNf]
                }
              in
                {variety = v, multiplicity = #multiplicity nf, newLevel = #newLevel nf}
              end) nebFactors
          in
            j0Facs @ nebFacs
          end

  fun isSimple (a : t) : bool =
    case isogenyDecomposition a of
      [{multiplicity = 1, ...}] => true
    | _ => false

  fun endomorphismAlgebraDim (a : t) : int =
    List.foldl (fn ({variety, multiplicity, ...}, acc) =>
      acc + multiplicity * multiplicity * dimension variety) 0 (isogenyDecomposition a)

  (* ---- Frobenius Point Counts & Torsion Bounds ---- *)

  fun frobeniusCard (a : t, ell : int) : IntInf.int =
    let
      val ellInf = IntInf.fromInt ell
      val lev = level a
      val () =
        if not (Prime.isPrime ellInf) then
          MathError.raiseError (MathError.NotPrime, "ModAbVar.frobeniusCard", "ell must be prime")
        else if lev mod ell = 0 then
          MathError.raiseError (MathError.Domain, "ModAbVar.frobeniusCard", "ell divides level (bad reduction)")
        else ()
      val d = dimension a
    in
      if d = 0 then i1
      else
        case a of
          JZeroImpl _ =>
            let
              val tEll = heckeOperator (a, ell)
              val m = RatMat.subMat (RatMat.scale (Rational.fromInt (1 + ell), RatMat.identity d), tEll)
              val detR = RatMat.det m
            in
              if Rational.den detR <> i1 then
                MathError.raiseError (MathError.Domain, "ModAbVar.frobeniusCard", "non-integral Frobenius card")
              else Rational.num detR
            end
        | JOneImpl {j0Part, nebFactors, ...} =>
            let
              val j0Card =
                if #dimJ0 j0Part = 0 then i1
                else
                  let
                    val d0 = #dimJ0 j0Part
                    val t0 = ModSym.hecke (#msPlus j0Part, ell, SOME (#subPlus j0Part))
                    val m0 = RatMat.subMat (RatMat.scale (Rational.fromInt (1 + ell), RatMat.identity d0), t0)
                  in
                    Rational.num (RatMat.det m0)
                  end
              val nebCard = List.foldl (fn (nf, acc) =>
                let
                  val fPoly = RatPoly.fromIntPoly (#fieldPoly nf)
                  val aEll = ModForm.coef (#form nf, ell)
                  val chiEll = evalChiInField (nf, ellInf)
                  (* 1 - a_ell + chi(ell) * ell in Q[y]/(fPoly) *)
                  val elt = RatPoly.add (RatPoly.sub (RatPoly.one, aEll),
                              RatPoly.scale (Rational.fromInt ell, chiEll))
                  val mat = multMatInField (fPoly, elt)
                  val normR = RatMat.det mat
                  val normI =
                    if Rational.den normR <> i1 then
                      MathError.raiseError (MathError.Domain, "ModAbVar.frobeniusCard",
                        "non-integral Nebentypus Frobenius card")
                    else IntInf.abs (Rational.num normR)
                in
                  IntInf.* (acc, powInf (normI, #multiplicity nf))
                end) i1 nebFactors
            in
              IntInf.* (j0Card, nebCard)
            end
    end

  fun torsionMultiple (a : t, primeBound : int) : IntInf.int =
    if primeBound < 3 then
      MathError.raiseError (MathError.Domain, "ModAbVar.torsionMultiple", "primeBound must be >= 3")
    else if dimension a = 0 then i1
    else
      let
        val lev = level a
        val oddPrimes = Vector.foldr op:: [] (Prime.primesInRange (IntInf.fromInt 3, IntInf.fromInt primeBound))
        val goodOdd = List.filter (fn p => lev mod IntInf.toInt p <> 0) oddPrimes
      in
        case goodOdd of
          [] =>
            (* Find next good odd prime beyond primeBound so we always return a valid positive multiple *)
            let
              fun nextGood p =
                let val p' = Prime.nextPrime p in
                  if lev mod IntInf.toInt p' <> 0 then p' else nextGood (IntInf.+ (p', i1))
                end
            in
              frobeniusCard (a, IntInf.toInt (nextGood (IntInf.fromInt (primeBound + 1))))
            end
        | _ =>
            List.foldl (fn (p, acc) =>
              let val c = frobeniusCard (a, IntInf.toInt p) in
                if acc = i0 then c else FactorInt.gcd (acc, c)
              end) i0 goodOdd
      end

  fun cuspidalTorsionOrder (a : t) : IntInf.int =
    if dimension a = 0 then i1
    else
      case a of
        JZeroImpl {lev, isFullJ0, msPlus, subPlus, ...} =>
          let
            val levInf = IntInf.fromInt lev
          in
            if isFullJ0 andalso Prime.isPrime levInf then
              (* Exact Ogg-Mazur theorem: |J_0(p)(Q)_tors| = numerator((p - 1) / 12) *)
              Rational.num (Rational.make (IntInf.- (levInf, i1), i12))
            else
              let
                val {cuspidalOrder, ...} =
                  ModFormExt.windingElement (msPlus, if isFullJ0 then NONE else SOME subPlus)
              in
                cuspidalOrder
              end
          end
      | JOneImpl {j0Part, ...} =>
          if #dimJ0 j0Part = 0 then i1
          else
            let val {cuspidalOrder, ...} = ModFormExt.windingElement (#msPlus j0Part, NONE) in
              cuspidalOrder
            end

  (* ---- Component Groups & Tamagawa Numbers via ModSS ---- *)

  fun componentGroup (a : t, p : IntInf.int) : ModSS.component_group_data =
    if not (Prime.isPrime p) then
      MathError.raiseError (MathError.NotPrime, "ModAbVar.componentGroup", "p must be prime")
    else
      case a of
        JOneImpl _ =>
          MathError.raiseError (MathError.Unsupported, "ModAbVar.componentGroup",
            "componentGroup via ModSS monodromy pairing requires a J_0-variety")
      | JZeroImpl {lev, dimVal, isFullJ0, ...} =>
          let
            val levInf = IntInf.fromInt lev
            val () =
              if IntInf.rem (levInf, p) <> i0 orelse IntInf.rem (levInf, IntInf.* (p, p)) = i0 then
                MathError.raiseError (MathError.Domain, "ModAbVar.componentGroup",
                  "prime p must exactly divide level (p || N)")
              else ()
            val triv = {
              geomGroup = AbelianGroup.fromInvariants (0, []),
              ratGroup = AbelianGroup.fromInvariants (0, []),
              tamagawa = i1
            }
          in
            if dimVal = 0 then triv
            else
              let
                val auxM = IntInf.toInt (IntInf.div (levInf, p))
                val msSS = ModSS.initWithLevel {prime = p, auxLevel = auxM}
              in
                if isFullJ0 then ModSS.componentGroup (msSS, NONE)
                else
                  (* Match optimal quotient a inside ModSS cuspidal subspace incrementally on small primes! *)
                  let
                    val ssParts = ModSS.decompose (msSS, SOME (ModSS.cuspidalSubspace msSS))
                    val goodPrimes =
                      List.filter (fn q => lev mod q <> 0)
                        (List.map IntInf.toInt (Vector.foldr op:: [] (Prime.primesInRange (i2, IntInf.fromInt 19))))
                    fun filterParts ([], cands) = cands
                      | filterParts (q :: qs, cands) =
                          let
                            val totD = List.foldl (fn (s, acc) => acc + ModSS.subspaceDim s) 0 cands
                          in
                            if totD <= dimVal then cands
                            else
                              let
                                val cpA = RatMat.charPoly (heckeOperator (a, q))
                                val nextCands = List.filter (fn sPart =>
                                  let val cpS = RatMat.charPoly (ModSS.restrictHecke (msSS, sPart, q)) in
                                    RatPoly.isZero (#2 (RatPoly.divRem (cpA, cpS)))
                                  end) cands
                              in
                                filterParts (qs, nextCands)
                              end
                          end
                    (* Always check at least the first good prime to detect p-old varieties with 0 match *)
                    val matchedParts =
                      case goodPrimes of
                        [] => ssParts
                      | q0 :: qs =>
                          let
                            val cpA0 = RatMat.charPoly (heckeOperator (a, q0))
                            val cands0 = List.filter (fn sPart =>
                              let val cpS = RatMat.charPoly (ModSS.restrictHecke (msSS, sPart, q0)) in
                                RatPoly.isZero (#2 (RatPoly.divRem (cpA0, cpS)))
                              end) ssParts
                          in
                            filterParts (qs, cands0)
                          end
                  in
                    case matchedParts of
                      [] => triv (* a is p-old => good reduction at p => trivial component group *)
                    | [singleSub] => ModSS.componentGroup (msSS, SOME singleSub)
                    | _ =>
                        let
                          val totalMatched = List.foldl (fn (s, acc) => acc + ModSS.subspaceDim s) 0 matchedParts
                        in
                          if totalMatched = ModSS.subspaceDim (ModSS.cuspidalSubspace msSS) then
                            ModSS.componentGroup (msSS, NONE)
                          else
                            let
                              val cgs = List.map (fn s => ModSS.componentGroup (msSS, SOME s)) matchedParts
                              val gSum = List.foldl (fn (c, acc) => AbelianGroup.directSum (acc, #geomGroup c))
                                (AbelianGroup.fromInvariants (0, [])) cgs
                              val rSum = List.foldl (fn (c, acc) => AbelianGroup.directSum (acc, #ratGroup c))
                                (AbelianGroup.fromInvariants (0, [])) cgs
                              val tProd = List.foldl (fn (c, acc) => IntInf.* (acc, #tamagawa c)) i1 cgs
                            in
                              {geomGroup = gSum, ratGroup = rSum, tamagawa = tProd}
                            end
                        end
                  end
              end
          end

  (* ---- Exact Algebraic Modular Degree ---- *)

  fun modularDegree (a : t) : IntInf.int =
    case a of
      JOneImpl _ =>
        MathError.raiseError (MathError.Unsupported, "ModAbVar.modularDegree",
          "modularDegree requires a J_0-variety")
    | JZeroImpl {lev, dimVal, isFullJ0, ...} =>
        if dimVal = 0 then
          MathError.raiseError (MathError.Domain, "ModAbVar.modularDegree",
            "modularDegree is undefined for zero-dimensional variety")
        else if isFullJ0 then i1
        else
          let
            val ms0 = ModSym.init {level = lev, weight = 2, sign = 0}
            val goodPrimes =
              List.filter (fn p => lev mod p <> 0)
                (List.map IntInf.toInt (Vector.foldr op:: [] (Prime.primesInRange (i2, IntInf.fromInt 29))))
            val targetDim0 = 2 * dimVal
            fun isolate ([], accConstraints) = ModSym.fromHecke (ms0, List.rev accConstraints)
              | isolate (p :: ps, accConstraints) =
                  let
                    val cp = RatMat.charPoly (heckeOperator (a, p))
                    val (primP, _) = RatPoly.clearDenom cp
                    val nextConstraints = (p, primP) :: accConstraints
                    val subCand = ModSym.fromHecke (ms0, List.rev nextConstraints)
                  in
                    if subDim (ms0, subCand) <= targetDim0 then subCand
                    else isolate (ps, nextConstraints)
                  end
            val sub0 = isolate (goodPrimes, [])
          in
            ModFormExt.modularDegree (ms0, sub0)
          end

  (* ---- L-Series Data ---- *)

  fun lSeriesData (a : t) : l_series_data =
    let
      val d = dimension a
      val facs = isogenyDecomposition a
      val cond = List.foldl (fn ({variety, multiplicity, newLevel}, acc) =>
        IntInf.* (acc, powInf (IntInf.fromInt newLevel, multiplicity * dimension variety))) i1 facs
      fun trivialSpec () : LSeries.spec =
        {
          an = fn _ => fn n => Vector.tabulate (n, fn i => if i = 0 then ComplexBall.one else ComplexBall.zero),
          dualAn = NONE,
          gammaShifts = [],
          weight = 2,
          conductor = RealBall.one,
          rootNumber = SOME ComplexBall.one,
          poles = []
        }
      (* Build LSeries.spec for a simple factor via ModForm.lSeriesSpec or Euler product *)
      fun specForSimple ({variety, newLevel, ...} : isogeny_factor) : LSeries.spec * int option =
        case variety of
          JZeroImpl _ =>
            let
              val g = ZnStar.init (IntInf.fromInt newLevel)
              val triv = ZnStar.conreyChar (g, i1)
              val params : ModForm.params = {
                level = newLevel,
                weight = Rational.fromInt 2,
                nebentypus = (g, triv)
              }
              val spMf = ModForm.init (params, ModForm.NewCuspidal)
              val eigs = ModForm.eigenBasis spMf
              val dV = dimension variety
              val goodPrimes =
                List.filter (fn p => newLevel mod p <> 0)
                  (List.map IntInf.toInt (Vector.foldr op:: [] (Prime.primesInRange (i2, IntInf.fromInt 19))))
              fun matchesForm (f : ModForm.form) : bool =
                let
                  val (_, fPoly) = ModForm.params f
                  val fRat = RatPoly.fromIntPoly fPoly
                in
                  Int.max (1, IntPoly.degree fPoly) = dV andalso
                  List.all (fn p =>
                    let
                      val apMat = multMatInField (fRat, ModForm.coef (f, p))
                      val cpF = RatMat.charPoly apMat
                      val cpV = RatMat.charPoly (heckeOperator (variety, p))
                    in
                      cpF = cpV
                    end) goodPrimes
                end
              val wN = atkinLehner (variety, newLevel)
              (* Global root number of weight-2 newform f on Gamma_0(N) is eps = -w_N! *)
              val rootNoOpt =
                let
                  val w00 = RatMat.sub (wN, 0, 0)
                  val isScalar =
                    let
                      val idD = RatMat.identity dV
                    in
                      wN = RatMat.scale (w00, idD)
                    end
                in
                  if isScalar andalso (w00 = r1 orelse w00 = Rational.fromInt (~1)) then
                    let
                      val epsSingle = if w00 = r1 then ~1 else 1
                      val epsTot = if dV mod 2 = 0 then 1 else epsSingle
                    in
                      SOME epsTot
                    end
                  else NONE
                end
            in
              case List.find matchesForm eigs of
                SOME f => (ModForm.lSeriesSpec (spMf, f), rootNoOpt)
              | NONE =>
                  (* Direct Euler-product fallback from Hecke operators *)
                  let
                    val specDirect : LSeries.spec = {
                      an = fn prec => fn maxN =>
                        let
                          val anVec = Vector.tabulate (maxN, fn i =>
                            let val tm = heckeOperator (variety, i + 1) in
                              (* Trace of T_m gives a_m when dV = 1, or direct sum over embeddings *)
                              ComplexBall.fromRational prec (RatMat.sub (tm, 0, 0))
                            end)
                        in
                          anVec
                        end,
                      dualAn = NONE,
                      gammaShifts = List.concat (List.tabulate (dV, fn _ => [ComplexBall.zero, ComplexBall.one])),
                      weight = 2,
                      conductor = RealBall.fromIntInf (powInf (IntInf.fromInt newLevel, dV)),
                      rootNumber = Option.map (fn s => ComplexBall.fromInt s) rootNoOpt,
                      poles = []
                    }
                  in
                    (specDirect, rootNoOpt)
                  end
            end
        | JOneImpl {nebFactors = [nf], ...} =>
            let
              val params : ModForm.params = {
                level = #newLevel nf,
                weight = Rational.fromInt 2,
                nebentypus = (#group nf, #chi nf)
              }
              val spMf = ModForm.init (params, ModForm.NewCuspidal)
            in
              (ModForm.lSeriesSpec (spMf, #form nf), NONE)
            end
        | _ => (trivialSpec (), NONE)

      fun powSpec (s : LSeries.spec, mult : int) : LSeries.spec =
        if mult <= 1 then s
        else LSeries.mul (s, powSpec (s, mult - 1))

      val (fullSpec, fullRootOpt) =
        case facs of
          [] => (trivialSpec (), SOME 1)
        | f0 :: rest =>
            let
              val (s0, r0Opt) = specForSimple f0
              val initS = powSpec (s0, #multiplicity f0)
              val initR =
                case r0Opt of
                  NONE => NONE
                | SOME sgn => SOME (if #multiplicity f0 mod 2 = 0 then 1 else sgn)
            in
              List.foldl (fn (fac, (accS, accR)) =>
                let
                  val (sF, rFOpt) = specForSimple fac
                  val nextS = LSeries.mul (accS, powSpec (sF, #multiplicity fac))
                  val nextR =
                    case (accR, rFOpt) of
                      (SOME a1, SOME a2) =>
                        let val a2Pow = if #multiplicity fac mod 2 = 0 then 1 else a2 in
                          SOME (a1 * a2Pow)
                        end
                    | _ => NONE
                in
                  (nextS, nextR)
                end) (initS, initR) rest
            end
    in
      {
        conductor = cond,
        degree = 2 * d,
        rootNumber = fullRootOpt,
        spec = fullSpec
      }
    end
end
