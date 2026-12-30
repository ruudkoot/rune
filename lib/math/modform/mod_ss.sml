(* Mestre-Oesterle supersingular modules over F_{p^2}: Hasse invariant
   polynomial, all supersingular j-invariants, Eichler-Deuring mass,
   monodromy pairing, Hecke operators via modular polynomials, Frobenius,
   and Conrad-Stein Neron component groups.

   Implements: MOD_SS *)

structure ModSS :> MOD_SS =
struct
  val i0 : IntInf.int = IntInf.fromInt 0
  val i1 : IntInf.int = IntInf.fromInt 1
  val i2 : IntInf.int = IntInf.fromInt 2
  val i3 : IntInf.int = IntInf.fromInt 3
  val i4 : IntInf.int = IntInf.fromInt 4
  val i6 : IntInf.int = IntInf.fromInt 6
  val i12 : IntInf.int = IntInf.fromInt 12
  val i24 : IntInf.int = IntInf.fromInt 24
  val r0 = Rational.zero
  val r1 = Rational.one

  type ss_point = {
    jInv : FiniteField.elt option,
    autOrder : int,
    weight : int
  }

  type component_group_data = {
    geomGroup : AbelianGroup.t,
    ratGroup : AbelianGroup.t,
    tamagawa : IntInf.int
  }

  datatype backend =
      Level1 of {
        jVec : FiniteField.elt vector,
        frobMat : IntMat.t
      }
    | AuxBrandt of BrandtMod.t

  type t_rec = {
    p : IntInf.int,
    auxN : int,
    ff : FiniteField.field,
    pts : ss_point vector,
    mass : Rational.t,
    impl : backend
  }

  type t = t_rec

  type subspace = {
    p : IntInf.int,
    auxN : int,
    ambientRank : int,
    basis : RatMat.t (* r x ambientRank row basis *)
  }

  (* ---- Helpers ---- *)

  fun modPos (a : IntInf.int, m : IntInf.int) : IntInf.int =
    let val r = IntInf.mod (a, m)
    in if IntInf.< (r, i0) then IntInf.+ (r, m) else r end

  fun cmpFfElt (f : FiniteField.field) (a : FiniteField.elt, b : FiniteField.elt) : order =
    let
      val ca = FiniteField.toCoeffs (f, a)
      val cb = FiniteField.toCoeffs (f, b)
      val la = Vector.length ca
      val lb = Vector.length cb
    in
      if la < lb then LESS
      else if la > lb then GREATER
      else
        let
          fun go i =
            if i >= la then EQUAL
            else
              case IntInf.compare (Vector.sub (ca, i), Vector.sub (cb, i)) of
                EQUAL => go (i + 1)
              | ord => ord
        in
          go 0
        end
    end

  fun sortDedup (cmp : 'a * 'a -> order) (xs : 'a list) : 'a list =
    let
      fun split [] = ([], [])
        | split [a] = ([a], [])
        | split (a :: b :: rest) =
            let val (l, r) = split rest in (a :: l, b :: r) end
      fun merge ([], ys) = ys
        | merge (xs0, []) = xs0
        | merge (x :: xs0, y :: ys0) =
            case cmp (x, y) of
              LESS => x :: merge (xs0, y :: ys0)
            | GREATER => y :: merge (x :: xs0, ys0)
            | EQUAL => x :: merge (xs0, ys0)
      fun msort [] = []
        | msort [a] = [a]
        | msort ys = let val (l, r) = split ys in merge (msort l, msort r) end
    in
      msort xs
    end

  (* ---- Hasse invariant polynomial H_p(x) ---- *)

  fun hassePoly (p : IntInf.int) : IntPoly.t =
    if not (Prime.isPrime p) then
      MathError.raiseError (MathError.NotPrime, "ModSS.hassePoly", "p must be prime")
    else if p = i2 then
      MathError.raiseError (MathError.Domain, "ModSS.hassePoly", "Legendre Hasse polynomial requires odd prime p")
    else
      let
        val mInf = IntInf.div (IntInf.- (p, i1), i2)
        val m =
          IntInf.toInt mInf
          handle Overflow =>
            MathError.raiseError (MathError.Budget, "ModSS.hassePoly", "prime exceeds Hasse polynomial degree budget")
        fun invModP (x : IntInf.int) : IntInf.int =
          let val {u, ...} = FactorInt.gcdExt (modPos (x, p), p) in modPos (u, p) end
        fun build (k : int, binomCur : IntInf.int, acc : IntInf.int list) : IntInf.int list =
          let
            val c = modPos (IntInf.* (binomCur, binomCur), p)
            val acc' = c :: acc
          in
            if k >= m then List.rev acc'
            else
              let
                val num = modPos (IntInf.* (binomCur, IntInf.fromInt (m - k)), p)
                val nextBinom = modPos (IntInf.* (num, invModP (IntInf.fromInt (k + 1))), p)
              in
                build (k + 1, nextBinom, acc')
              end
          end
      in
        IntPoly.fromCoeffs (Vector.fromList (build (0, i1, [])))
      end

  (* ---- Level-1 pure F_{p^2} supersingular module constructor ---- *)

  fun init (p : IntInf.int) : t =
    if not (Prime.isPrime p) then
      MathError.raiseError (MathError.NotPrime, "ModSS.init", "p must be prime")
    else
      let
        val fp2 = FiniteField.init (p, 2)
        val targetMass = Rational.make (IntInf.- (p, i1), i24)
      in
        if p = i2 then
          let
            val j0 = FiniteField.zero fp2
            val pt : ss_point = {jInv = SOME j0, autOrder = 24, weight = 12}
          in
            {
              p = p,
              auxN = 1,
              ff = fp2,
              pts = Vector.fromList [pt],
              mass = targetMass,
              impl = Level1 {jVec = Vector.fromList [j0], frobMat = IntMat.identity 1}
            }
          end
        else if p = i3 then
          let
            val j0 = FiniteField.zero fp2
            val pt : ss_point = {jInv = SOME j0, autOrder = 12, weight = 6}
          in
            {
              p = p,
              auxN = 1,
              ff = fp2,
              pts = Vector.fromList [pt],
              mass = targetMass,
              impl = Level1 {jVec = Vector.fromList [j0], frobMat = IntMat.identity 1}
            }
          end
        else
          let
            val hp = hassePoly p
            val hpCoeffs = IntPoly.toCoeffs hp
            val hpFf = Vector.map (fn c => FiniteField.ofInt (fp2, c)) hpCoeffs
            val ffCtx = FiniteField.finiteFieldCtx fp2
            val roots = PolyCtx.rootsFiniteField ffCtx hpFf
            val c256 = FiniteField.ofInt (fp2, IntInf.fromInt 256)
            val oneF = FiniteField.one fp2
            val zeroF = FiniteField.zero fp2
            val j1728 = FiniteField.ofInt (fp2, IntInf.fromInt 1728)
            fun jFromLambda (lam : FiniteField.elt) : FiniteField.elt =
              let
                val lam2 = FiniteField.mul (fp2, lam, lam)
                val base = FiniteField.add (fp2, FiniteField.sub (fp2, lam2, lam), oneF)
                val num = FiniteField.mul (fp2, c256, FiniteField.mul (fp2, base, FiniteField.mul (fp2, base, base)))
                val lm1 = FiniteField.sub (fp2, lam, oneF)
                val den = FiniteField.mul (fp2, lam2, FiniteField.mul (fp2, lm1, lm1))
              in
                FiniteField.divF (fp2, num, den)
              end
            val rawJs = List.map (fn (lam, _) => jFromLambda lam) roots
            val ssJs = sortDedup (cmpFfElt fp2) rawJs
            val jVec = Vector.fromList ssJs
            val h = Vector.length jVec
            val pts = Vector.map (fn j =>
              let
                val autOrd =
                  if j = zeroF then 6
                  else if j = j1728 then 4
                  else 2
              in
                {jInv = SOME j, autOrder = autOrd, weight = autOrd div 2}
              end) jVec
            (* Self-verify exact Eichler-Deuring mass formula! *)
            val actualMass = Vector.foldl (fn (pt, acc) =>
              Rational.+ (acc, Rational.make (i1, IntInf.fromInt (#autOrder pt)))) r0 pts
            val () =
              if actualMass <> targetMass then
                MathError.raiseError (MathError.Domain, "ModSS.init",
                  "supersingular j-invariant mass failed Eichler-Deuring check")
              else ()
            (* Build exact Frobenius permutation matrix F_p: j_i |-> j_i^p *)
            fun findJIdx (target : FiniteField.elt) : int =
              let
                fun go i =
                  if i >= h then
                    MathError.raiseError (MathError.Domain, "ModSS.init", "Frobenius image missing from supersingular set")
                  else if Vector.sub (jVec, i) = target then i
                  else go (i + 1)
              in
                go 0
              end
            val frobPerm = Vector.map (fn j => findJIdx (FiniteField.frobenius (fp2, j, 1))) jVec
            val frobMat = IntMat.tabulate (h, h, fn (i, k) =>
              if Vector.sub (frobPerm, i) = k then i1 else i0)
          in
            {
              p = p,
              auxN = 1,
              ff = fp2,
              pts = pts,
              mass = actualMass,
              impl = Level1 {jVec = jVec, frobMat = frobMat}
            }
          end
      end

  fun initWithLevel {prime : IntInf.int, auxLevel : int} : t =
    if not (Prime.isPrime prime) then
      MathError.raiseError (MathError.NotPrime, "ModSS.initWithLevel", "prime must be prime")
    else if auxLevel < 1 then
      MathError.raiseError (MathError.Domain, "ModSS.initWithLevel", "auxLevel must be >= 1")
    else if auxLevel = 1 then init prime
    else if FactorInt.gcd (prime, IntInf.fromInt auxLevel) <> i1 then
      MathError.raiseError (MathError.Domain, "ModSS.initWithLevel", "auxLevel must be coprime to prime")
    else
      let
        val fp2 = FiniteField.init (prime, 2)
        val bm = BrandtMod.init {disc = prime, level = IntInf.fromInt auxLevel, weight = 2}
        val ws = BrandtMod.unitWeights bm
        val pts = Vector.map (fn w => {jInv = NONE, autOrder = 2 * w, weight = w}) ws
      in
        {
          p = prime,
          auxN = auxLevel,
          ff = fp2,
          pts = pts,
          mass = BrandtMod.mass bm,
          impl = AuxBrandt bm
        }
      end

  (* ---- Accessors ---- *)

  fun prime (ms : t) : IntInf.int = #p ms
  fun auxLevel (ms : t) : int = #auxN ms
  fun field (ms : t) : FiniteField.field = #ff ms
  fun rank (ms : t) : int = Vector.length (#pts ms)
  fun points (ms : t) : ss_point vector = #pts ms
  fun monodromyWeights (ms : t) : int vector = Vector.map #weight (#pts ms)
  fun eichlerDeuringMass (ms : t) : Rational.t = #mass ms

  fun jInvariants (ms : t) : FiniteField.elt list =
    case #impl ms of
      Level1 {jVec, ...} => Vector.foldr op:: [] jVec
    | AuxBrandt _ =>
        MathError.raiseError (MathError.Domain, "ModSS.jInvariants",
          "jInvariants requires auxLevel = 1")

  fun monodromyPairing (ms : t) : IntMat.t =
    IntMat.diagonal (Vector.map (fn pt => IntInf.fromInt (#weight pt)) (#pts ms))

  fun frobeniusOperator (ms : t) : IntMat.t =
    case #impl ms of
      Level1 {frobMat, ...} => frobMat
    | AuxBrandt bm =>
        let val pInt = IntInf.toInt (#p ms) in
          BrandtMod.brandtMatrix (bm, pInt)
        end

  (* ---- Exact Hecke operator T_ell via Phi_ell(j_i, Y) = 0 in F_{p^2} ---- *)

  fun heckePrimeLevel1 (ms : t, jVec : FiniteField.elt vector, frobMat : IntMat.t, ell : int) : IntMat.t =
    let
      val p = #p ms
      val ellInf = IntInf.fromInt ell
      val h = Vector.length jVec
    in
      if ellInf = p then frobMat
      else if h = 1 then
        IntMat.fromRows (Vector.fromList [Vector.fromList [IntInf.+ (ellInf, i1)]])
      else
        let
          val fp2 = #ff ms
          val fctx = FiniteField.fieldCtx fp2
          val rctx = #ring fctx
          val zeroF = FiniteField.zero fp2
          val oneF = FiniteField.one fp2
          (* Classical modular polynomial Phi_ell(X, Y) in Z[X, Y] *)
          val phiCols : IntPoly.t vector = SpecialPoly.modularPoly {
            level = ell,
            inv = SpecialPoly.InvJ,
            seadataHook = NONE
          }
          val degX = Vector.length phiCols - 1
          (* Reduce coefficients of Phi_ell into F_{p^2} once *)
          val phiFf : FiniteField.elt PolyCtx.poly vector = Vector.map (fn yPoly =>
            PolyCtx.normalize rctx (Vector.map (fn c => FiniteField.ofInt (fp2, c)) (IntPoly.toCoeffs yPoly))) phiCols
          fun scalePolyFf (c : FiniteField.elt, poly : FiniteField.elt PolyCtx.poly) : FiniteField.elt PolyCtx.poly =
            if FiniteField.isZero c then Vector.fromList []
            else PolyCtx.normalize rctx (Vector.map (fn a => FiniteField.mul (fp2, c, a)) poly)
          (* Evaluate Phi_ell(j_i, Y) in F_{p^2}[Y] via Horner in X *)
          fun evalAtJi (ji : FiniteField.elt) : FiniteField.elt PolyCtx.poly =
            let
              fun horner (r : int, acc : FiniteField.elt PolyCtx.poly) : FiniteField.elt PolyCtx.poly =
                if r < 0 then acc
                else
                  let
                    val scaled = scalePolyFf (ji, acc)
                    val cur = PolyCtx.add rctx (scaled, Vector.sub (phiFf, r))
                  in
                    horner (r - 1, cur)
                  end
            in
              horner (degX, Vector.fromList [])
            end
          (* Count exact root multiplicity of jk in f(Y) via repeated exact division by (Y - jk) *)
          fun multAndDiv (f : FiniteField.elt PolyCtx.poly, jk : FiniteField.elt)
                : int * FiniteField.elt PolyCtx.poly =
            let
              val lin = Vector.fromList [FiniteField.neg (fp2, jk), oneF]
              fun go (cur, cnt) =
                if PolyCtx.degree cur <= 0 then (cnt, cur)
                else if FiniteField.isZero (PolyCtx.eval rctx (cur, jk)) then
                  case PolyCtx.exactDiv fctx (cur, lin) of
                    SOME q => go (q, cnt + 1)
                  | NONE => (cnt, cur)
                else (cnt, cur)
            in
              go (f, 0)
            end
          fun computeRow (i : int) : IntInf.int vector =
            let
              val fi = evalAtJi (Vector.sub (jVec, i))
              fun go (k, curF, accRev) =
                if k >= h then Vector.fromList (List.rev accRev)
                else
                  let val (m, nextF) = multAndDiv (curF, Vector.sub (jVec, k)) in
                    go (k + 1, nextF, IntInf.fromInt m :: accRev)
                  end
              val row = go (0, fi, [])
              val rowSum = Vector.foldl IntInf.+ i0 row
              val () =
                if rowSum <> IntInf.+ (ellInf, i1) then
                  MathError.raiseError (MathError.Domain, "ModSS.heckeOperator",
                    "Phi_ell(j_i, Y) did not split completely over supersingular j-invariants")
                else ()
            in
              row
            end
        in
          IntMat.fromRows (Vector.tabulate (h, computeRow))
        end
    end

  fun heckeOperator (ms : t, m : int) : IntMat.t =
    if m < 1 then
      MathError.raiseError (MathError.Domain, "ModSS.heckeOperator", "index m must be >= 1")
    else
      case #impl ms of
        AuxBrandt bm => BrandtMod.brandtMatrix (bm, m)
      | Level1 {jVec, frobMat} =>
          let
            val h = Vector.length jVec
          in
            if m = 1 then IntMat.identity h
            else
              let
                val {factors, ...} = FactorInt.factorInt (IntInf.fromInt m)
                fun primePow (ellInf : IntInf.int, e : int) : IntMat.t =
                  let
                    val ell = IntInf.toInt ellInf
                    val tEll = heckePrimeLevel1 (ms, jVec, frobMat, ell)
                  in
                    if e = 1 then tEll
                    else if ellInf = #p ms then IntMat.pow (tEll, IntInf.fromInt e)
                    else
                      let
                        fun recStep (k, tPrev2, tPrev1) =
                          if k > e then tPrev1
                          else
                            let
                              val tCur = IntMat.subMat (IntMat.mul (tEll, tPrev1), IntMat.scale (ellInf, tPrev2))
                            in
                              recStep (k + 1, tPrev1, tCur)
                            end
                      in
                        recStep (2, IntMat.identity h, tEll)
                      end
                  end
              in
                List.foldl (fn ((ellInf, e), acc) => IntMat.mul (acc, primePow (ellInf, e)))
                  (IntMat.identity h) factors
              end
          end

  (* ---- Subspaces, restriction, Hecke decomposition ---- *)

  fun mkSub (ms : t, basis : RatMat.t) : subspace =
    {p = #p ms, auxN = #auxN ms, ambientRank = rank ms, basis = basis}

  fun checkSub (ms : t, sub : subspace, oper : string) : unit =
    if #p sub <> #p ms orelse #auxN sub <> #auxN ms orelse #ambientRank sub <> rank ms then
      MathError.raiseError (MathError.RingMismatch, oper, "subspace does not belong to supersingular module")
    else ()

  fun eisensteinSubspace (ms : t) : subspace =
    let
      val h = rank ms
      val ws = monodromyWeights ms
      val row = Vector.tabulate (h, fn j => Rational.make (i1, IntInf.fromInt (Vector.sub (ws, j))))
    in
      mkSub (ms, RatMat.fromRows (Vector.fromList [row]))
    end

  fun cuspidalSubspace (ms : t) : subspace =
    let val h = rank ms in
      if h <= 1 then mkSub (ms, RatMat.fromRows (Vector.fromList []))
      else
        mkSub (ms, RatMat.fromRows (Vector.tabulate (h - 1, fn i =>
          Vector.tabulate (h, fn j =>
            if j = 0 then Rational.fromInt (~1)
            else if j = i + 1 then r1
            else r0))))
    end

  fun subspaceDim (sub : subspace) : int = RatMat.rows (#basis sub)
  fun subspaceBasis (sub : subspace) : RatMat.t = #basis sub

  fun restrictHecke (ms : t, sub : subspace, m : int) : RatMat.t =
    let
      val () = checkSub (ms, sub, "ModSS.restrictHecke")
      val () =
        if m < 1 then
          MathError.raiseError (MathError.Domain, "ModSS.restrictHecke", "m must be >= 1")
        else ()
      val u = #basis sub
    in
      if RatMat.rows u = 0 then RatMat.identity 0
      else
        let
          val tm = RatMat.fromIntMat (heckeOperator (ms, m))
          val uTm = RatMat.mul (u, tm)
        in
          case RatMat.inverseImage (u, uTm) of
            SOME tSub => tSub
          | NONE =>
              MathError.raiseError (MathError.DimensionMismatch, "ModSS.restrictHecke",
                "subspace is not Hecke-invariant")
        end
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

  fun decompose (ms : t, subOpt : subspace option) : subspace list =
    let
      val initSubs =
        case subOpt of
          SOME sub =>
            let val () = checkSub (ms, sub, "ModSS.decompose") in
              if subspaceDim sub = 0 then [] else [sub]
            end
        | NONE =>
            let
              val eSub = eisensteinSubspace ms
              val cSub = cuspidalSubspace ms
            in
              (if subspaceDim eSub > 0 then [eSub] else []) @
              (if subspaceDim cSub > 0 then [cSub] else [])
            end
      val p = #p ms
      val auxN = IntInf.fromInt (#auxN ms)
      val fullLev = IntInf.* (p, auxN)
      val maxSplitP = if #auxN ms = 1 then 11 else 29
      val allPrimes = Vector.foldr op:: [] (Prime.primesInRange (i2, IntInf.fromInt maxSplitP))
      val (goodP, badP) = List.partition (fn q => IntInf.rem (fullLev, q) <> i0) allPrimes
      val primeList = List.map IntInf.toInt (goodP @ badP)

      (* Track (subspace, isIrred) so irreducible subspaces of dim >= 2 stop refining immediately! *)
      fun refine ([], subs) = List.map #1 subs
        | refine (q :: qs, subs) =
            if List.all (fn (s, done) => done orelse subspaceDim s <= 1) subs then List.map #1 subs
            else
              let
                val nextSubs = List.concat (List.map (fn (s, done) =>
                  if done orelse subspaceDim s <= 1 then [(s, true)]
                  else
                    let
                      val tq = restrictHecke (ms, s, q)
                      val cp = RatMat.charPoly tq
                      val (_, facs) = PolyFactor.factorRatPoly cp
                    in
                      case facs of
                        [(_, 1)] => [(s, true)]
                      | [_] => [(s, false)]
                      | _ =>
                          List.foldr (fn ((irred, mult), acc) =>
                            let
                              val polyPow = RatPoly.pow (irred, mult)
                              val kerRows = RatMat.ker (evalPolyMat (polyPow, tq))
                            in
                              if RatMat.rows kerRows > 0 then
                                (mkSub (ms, RatMat.mul (kerRows, #basis s)), mult = 1) :: acc
                              else acc
                            end) [] facs
                    end) subs)
              in
                refine (qs, nextSubs)
              end
    in
      refine (primeList, List.map (fn s => (s, subspaceDim s <= 1)) initSubs)
    end

  (* ---- Conrad-Stein Component Group & Tamagawa Number via Monodromy Pairing ---- *)

  fun componentGroup (ms : t, subOpt : subspace option) : component_group_data =
    let
      val h = rank ms
      val triv = {
        geomGroup = AbelianGroup.fromInvariants (0, []),
        ratGroup = AbelianGroup.fromInvariants (0, []),
        tamagawa = i1
      }
    in
      if h <= 1 then triv
      else
        let
          val bX = IntMat.tabulate (h - 1, h, fn (i, j) =>
            if j = 0 then IntInf.fromInt (~1)
            else if j = i + 1 then i1
            else i0)
          val bXf : IntMat.t =
            case subOpt of
              NONE => bX
            | SOME sub =>
                let
                  val () = checkSub (ms, sub, "ModSS.componentGroup")
                  val u = #basis sub
                  val r = RatMat.rows u
                in
                  if r = 0 then IntMat.zero (0, h)
                  else
                    let
                      (* Check every row lies in Div^0 (row sum = 0) *)
                      val () =
                        let
                          fun checkRow i =
                            if i >= r then ()
                            else
                              let
                                fun sumJ (j, acc) =
                                  if j >= h then acc
                                  else sumJ (j + 1, Rational.+ (acc, RatMat.sub (u, i, j)))
                              in
                                if not (Rational.isZero (sumJ (0, r0))) then
                                  MathError.raiseError (MathError.Domain, "ModSS.componentGroup",
                                    "subspace must lie inside cuspidal degree-0 subspace")
                                else checkRow (i + 1)
                              end
                        in
                          checkRow 0
                        end
                      val uIndep = RatMat.image u
                      val (uInt, _) = RatMat.clearDenom uIndep
                    in
                      IntMat.saturate (uInt, i0)
                    end
                end
          val r = IntMat.rows bXf
        in
          if r = 0 then triv
          else
            let
              val wMat = monodromyPairing ms
              (* M = B_{X_f} * W * B_X^T (r x (h-1)); relation rows for Z^r are rows of M^T *)
              val mMat = IntMat.mul (IntMat.mul (bXf, wMat), IntMat.transpose bX)
              val mTrans = IntMat.transpose mMat (* (h-1) x r *)
              val {group = geomGroup, ...} = AbelianGroup.fromRelations (r, IntMat.toRows mTrans)
              val geomOrd = AbelianGroup.order geomGroup
            in
              if geomOrd = i1 then triv
              else
                let
                  (* Compute Frobenius action F_p on saturated X_f: B_{X_f} * F_p = F_f * B_{X_f} *)
                  val frob = frobeniusOperator ms
                  val bXfRat = RatMat.fromIntMat bXf
                  val rhsRat = RatMat.mul (bXfRat, RatMat.fromIntMat frob)
                  val fSubRat =
                    case RatMat.inverseImage (bXfRat, rhsRat) of
                      SOME x => x
                    | NONE =>
                        MathError.raiseError (MathError.Domain, "ModSS.componentGroup",
                          "subspace is not Frobenius-invariant")
                  val (fSubInt, fDen) = RatMat.clearDenom fSubRat
                  val () =
                    if fDen <> i1 then
                      MathError.raiseError (MathError.Domain, "ModSS.componentGroup",
                        "Frobenius action on saturated lattice is not integral")
                    else ()
                  (* In row coordinates on Z^r / rowSpace(M^T), Frobenius acts on the right by F_f^T.
                     Use SNF of M^T: U * M^T * V = diag(d_1, ..., d_r) (with zero rows below). *)
                  val {v = vMat, d = dVec, ...} = IntMat.snfWithTransforms mTrans
                  (* Unimodular inverse V^{-1} = det(V) * adj(V) *)
                  val detV = IntMat.det vMat
                  val vInv = IntMat.scale (detV, IntMat.adjoint vMat)
                  val dDiag = Vector.tabulate (r, fn i => Vector.sub (dVec, i))
                  val dMat = IntMat.diagonal dDiag
                  val diffMat = IntMat.subMat (IntMat.transpose fSubInt, IntMat.identity r)
                  (* A = V^{-1} * (F_f^T - I) * V; fixed elements satisfy z * A + w * D = 0 *)
                  val aMat = IntMat.mul (IntMat.mul (vInv, diffMat), vMat)
                  val stacked = IntMat.fromRows (Vector.tabulate (2 * r, fn i =>
                    if i < r then Vector.sub (IntMat.toRows aMat, i)
                    else Vector.sub (IntMat.toRows dMat, i - r)))
                  val kerAll = IntMat.kerInt stacked (* rows of length 2*r *)
                  val nKer = IntMat.rows kerAll
                  (* Project to first r coordinates and take row HNF -> full-rank r x r lattice L_fix *)
                  val kz = IntMat.tabulate (nKer, r, fn (i, j) => IntMat.sub (kerAll, i, j))
                  val lFixHnf = IntMat.hnf kz
                  val lFix = IntMat.tabulate (r, r, fn (i, j) => IntMat.sub (lFixHnf, i, j))
                  (* Quotient L_fix / D * Z^r: solve Q * L_fix = D => Q in M_r(Z), Phi_p(F_p) = coker(Q) *)
                  val qRat =
                    case RatMat.solveOpt (RatMat.fromIntMat lFix, RatMat.fromIntMat dMat) of
                      SOME q => q
                    | NONE =>
                        MathError.raiseError (MathError.Domain, "ModSS.componentGroup",
                          "internal failure solving fixed-subgroup quotient")
                  val (qInt, qDen) = RatMat.clearDenom qRat
                  val () =
                    if qDen <> i1 then
                      MathError.raiseError (MathError.Domain, "ModSS.componentGroup",
                        "fixed-subgroup index matrix is not integral")
                    else ()
                  val {group = ratGroup, ...} = AbelianGroup.fromRelations (r, IntMat.toRows qInt)
                  val tam = AbelianGroup.order ratGroup
                in
                  {geomGroup = geomGroup, ratGroup = ratGroup, tamagawa = tam}
                end
            end
        end
    end
end
