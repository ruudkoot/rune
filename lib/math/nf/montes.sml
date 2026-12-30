(* Guardia-Montes-Nart OM / Montes algorithm for prime ideal decomposition and
   `p`-maximal orders of number fields `K = Q[x]/(f)` at arbitrary primes, plus
   general non-maximal orders `O <= O_K`, conductors, colon ideals,
   multiplicator rings, invertibility, and non-maximal Picard groups.

   Implements: MONTES *)

structure Montes :> MONTES =
struct
  structure R = Rational

  (* ---- Public types ---- *)

  type om_level = {
    orderLevel : int,
    phi : IntPoly.t,
    slopeNum : int,
    slopeDen : int,
    inertiaStep : int,
    residualField : FiniteField.field,
    residualPoly : FiniteField.elt vector
  }

  type om_type = {
    prime : IntInf.int,
    omOrder : int,
    ramIndex : int,
    inertiaDeg : int,
    localDeg : int,
    levels : om_level list,
    localFactorApprox : IntPoly.t,
    liftPrec : int,
    okutsuBasis : RatPoly.t vector
  }

  type prime_dec_entry = {
    omType : om_type,
    ramIndex : int,
    inertiaDeg : int,
    norm : IntInf.int,
    twoEltGen : RatPoly.t,
    ideal : Ideal.t option,
    primeIdeal : Nf.prime_ideal option
  }

  type max_order_result = {
    poly : IntPoly.t,
    basis : RatPoly.t vector,
    basisMat : IntMat.t,
    basisDen : IntInf.int,
    index : IntInf.int,
    disc : IntInf.int,
    polyDisc : IntInf.int,
    certified : bool
  }

  type order = {
    nf : Nf.t,
    deg : int,
    basisMat : IntMat.t,
    index : IntInf.int
  }

  datatype ord_ideal = OrdIdl of {
    hnf : IntMat.t,
    den : IntInf.int
  }

  type picard_data = {
    order : order,
    group : AbelianGroup.t,
    gens : ord_ideal list,
    classMap : ord_ideal -> AbelianGroup.elt,
    isPrincipal : ord_ideal -> Nf.elt option
  }

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val twoI : IntInf.int = IntInf.fromInt 2

  (* ---- Basic integer, modular, and F_p linear algebra helpers ---- *)

  fun powInf (b : IntInf.int, e : int) : IntInf.int =
    let
      fun go (base, k, acc) =
        if k <= 0 then acc
        else
          let val acc' = if k mod 2 = 1 then IntInf.* (acc, base) else acc in
            if k = 1 then acc' else go (IntInf.* (base, base), k div 2, acc')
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

  fun lcmInf (a : IntInf.int, b : IntInf.int) : IntInf.int =
    if a = zeroI orelse b = zeroI then zeroI
    else IntInf.* (IntInf.quot (IntInf.abs a, gcdInf (a, b)), IntInf.abs b)

  fun valPInt (p : IntInf.int, n : IntInf.int) : int option =
    if n = zeroI then NONE
    else
      let
        fun go (x, acc) =
          let val (q, r) = IntInf.quotRem (x, p) in
            if r = zeroI then go (q, acc + 1) else acc
          end
      in
        SOME (go (IntInf.abs n, 0))
      end

  fun valPRat (p : IntInf.int, q : R.t) : int option =
    if R.isZero q then NONE
    else
      let
        val vn = Option.getOpt (valPInt (p, R.num q), 0)
        val vd = Option.getOpt (valPInt (p, R.den q), 0)
      in
        SOME (vn - vd)
      end

  fun valPIntPoly (p : IntInf.int, g : IntPoly.t) : int option =
    let
      val d = IntPoly.degree g
      fun go (i, best) =
        if i > d then best
        else
          case valPInt (p, IntPoly.coeff (g, i)) of
            NONE => go (i + 1, best)
          | SOME v =>
              (case best of
                 NONE => go (i + 1, SOME v)
               | SOME b => go (i + 1, SOME (Int.min (b, v))))
    in
      if d < 0 then NONE else go (0, NONE)
    end

  fun valPRatPoly (p : IntInf.int, g : RatPoly.t) : int option =
    let
      val d = RatPoly.degree g
      fun go (i, best) =
        if i > d then best
        else
          case valPRat (p, RatPoly.coeff (g, i)) of
            NONE => go (i + 1, best)
          | SOME v =>
              (case best of
                 NONE => go (i + 1, SOME v)
               | SOME b => go (i + 1, SOME (Int.min (b, v))))
    in
      if d < 0 then NONE else go (0, NONE)
    end

  fun invModInf (a : IntInf.int, m : IntInf.int) : IntInf.int =
    let
      val {g, u, ...} = FactorInt.gcdExt (IntInf.mod (a, m), m)
    in
      if g <> oneI then
        MathError.raiseError (MathError.DivByZero, "Montes.invModInf",
          "element is not invertible modulo modulus")
      else IntInf.mod (u, m)
    end

  fun fpFieldCtx (p : IntInf.int) : IntInf.int RingCtx.field_ctx =
    let
      fun norm x = IntInf.mod (x, p)
      val ring : IntInf.int RingCtx.ring_ctx = {
        name = "F_" ^ IntInf.toString p,
        isCommutative = true,
        characteristic = p,
        zero = zeroI,
        one = oneI,
        isZero = fn x => norm x = zeroI,
        equal = fn (a, b) => norm a = norm b,
        compare = fn (a, b) => IntInf.compare (norm a, norm b),
        toString = fn x => IntInf.toString (norm x),
        add = fn (a, b) => norm (IntInf.+ (a, b)),
        sub = fn (a, b) => norm (IntInf.- (a, b)),
        neg = fn a => norm (IntInf.~ a),
        mul = fn (a, b) => norm (IntInf.* (a, b)),
        fromInt = norm,
        invOpt = fn a =>
          let val x = norm a in
            if x = zeroI then NONE else SOME (invModInf (x, p))
          end
      }
    in
      {
        ring = ring,
        inv = fn a => invModInf (norm a, p),
        divF = fn (a, b) => norm (IntInf.* (a, invModInf (norm b, p))),
        fromRational = fn q =>
          norm (IntInf.* (R.num q, invModInf (R.den q, p)))
      }
    end

  (* Exact division of IntPoly by monic IntPoly in Z[x] *)
  fun divRemMonicInt (a : IntPoly.t, b : IntPoly.t) : IntPoly.t * IntPoly.t =
    let
      val db = IntPoly.degree b
      val da = IntPoly.degree a
    in
      if db < 0 then
        MathError.raiseError (MathError.DivByZero, "Montes.divRemMonicInt",
          "division by zero polynomial")
      else if IntPoly.lead b <> oneI then
        MathError.raiseError (MathError.Domain, "Montes.divRemMonicInt",
          "divisor must be monic")
      else if da < db then (IntPoly.zero, a)
      else
        let
          val qArr = Array.array (da - db + 1, zeroI)
          val rArr = Array.tabulate (da + 1, fn i => IntPoly.coeff (a, i))
          fun step (i : int) : unit =
            if i < db then ()
            else
              let
                val c = Array.sub (rArr, i)
                val shift = i - db
              in
                if c <> zeroI then
                  let
                    val () = Array.update (qArr, shift, c)
                    fun subLoop j =
                      if j > db then ()
                      else
                        let
                          val idx = shift + j
                          val bj = IntPoly.coeff (b, j)
                        in
                          Array.update (rArr, idx, IntInf.- (Array.sub (rArr, idx), IntInf.* (c, bj)));
                          subLoop (j + 1)
                        end
                  in
                    subLoop 0
                  end
                else ();
                step (i - 1)
              end
          val () = step da
          val qVec = Vector.tabulate (da - db + 1, fn i => Array.sub (qArr, i))
          val rVec = Vector.tabulate (db, fn i => Array.sub (rArr, i))
        in
          (IntPoly.fromCoeffs qVec, IntPoly.fromCoeffs rVec)
        end
    end

  fun phiExpand (g : IntPoly.t, phi : IntPoly.t) : IntPoly.t vector =
    if IntPoly.isZero g then Vector.fromList []
    else
      let
        fun go (cur : IntPoly.t, acc : IntPoly.t list) : IntPoly.t vector =
          if IntPoly.isZero cur then Vector.fromList (List.rev acc)
          else
            let val (q, r) = divRemMonicInt (cur, phi) in
              go (q, r :: acc)
            end
      in
        go (g, [])
      end

  fun modPolyKeepMonic (g : IntPoly.t, degG : int, modulus : IntInf.int) : IntPoly.t =
    IntPoly.fromCoeffs (Vector.tabulate (degG + 1, fn i =>
      if i = degG then oneI
      else IntInf.mod (IntPoly.coeff (g, i), modulus)))

  fun modPolyCoeffs (g : IntPoly.t, modulus : IntInf.int) : IntPoly.t =
    let
      val d = IntPoly.degree g
    in
      if d < 0 then IntPoly.zero
      else IntPoly.fromCoeffs (Vector.tabulate (d + 1, fn i =>
        IntInf.mod (IntPoly.coeff (g, i), modulus)))
    end

  fun divIntPolyByPow (g : IntPoly.t, pPow : IntInf.int) : IntPoly.t =
    let
      val d = IntPoly.degree g
    in
      if d < 0 then IntPoly.zero
      else IntPoly.fromCoeffs (Vector.tabulate (d + 1, fn i =>
        IntInf.quot (IntPoly.coeff (g, i), pPow)))
    end

  fun mulModPoly (a : IntPoly.t, b : IntPoly.t, modulus : IntInf.int) : IntPoly.t =
    modPolyCoeffs (IntPoly.mul (a, b), modulus)

  fun powIntPoly (a : IntPoly.t, e : int) : IntPoly.t =
    IntPoly.pow (a, e)

  (* ---- Part 1: Guardia-Montes-Nart OM / Montes engine ---- *)

  datatype om_chain =
      Level0 of {
        p : IntInf.int,
        ff1 : FiniteField.field
      }
    | LevelK of {
        parent : om_chain,
        orderLevel : int,
        p : IntInf.int,
        phi : IntPoly.t,
        mK : int,
        wK : int,
        hK : int,
        eK : int,
        hTilde : int,
        bK : int,
        cK : int,
        ffBase : FiniteField.field,
        psi : FiniteField.elt vector,
        fK : int,
        ffNext : FiniteField.field,
        emb : FiniteField.morphism,
        zK : FiniteField.elt,
        zKInv : FiniteField.elt,
        decompInvFp : IntInf.int vector vector option
      }

  fun chainPrime (Level0 {p, ...}) = p
    | chainPrime (LevelK {p, ...}) = p

  fun chainField (Level0 {ff1, ...}) = ff1
    | chainField (LevelK {ffNext, ...}) = ffNext

  fun chainEvalVal (chain : om_chain, g : IntPoly.t) : int option =
    if IntPoly.isZero g then NONE
    else
      case chain of
        Level0 {p, ...} => valPIntPoly (p, g)
      | LevelK {parent, phi, eK, hTilde, ...} =>
          let
            val terms = phiExpand (g, phi)
            val len = Vector.length terms
            fun go (s, best) =
              if s >= len then best
              else
                let val aS = Vector.sub (terms, s) in
                  case chainEvalVal (parent, aS) of
                    NONE => go (s + 1, best)
                  | SOME vPrev =>
                      let val vCur = eK * vPrev + s * hTilde in
                        case best of
                          NONE => go (s + 1, SOME vCur)
                        | SOME b => go (s + 1, SOME (Int.min (b, vCur)))
                      end
                end
          in
            go (0, NONE)
          end

  fun ffPowSigned (ff : FiniteField.field, z : FiniteField.elt, zInv : FiniteField.elt, t : int)
        : FiniteField.elt =
    if t = 0 then FiniteField.one ff
    else if t > 0 then FiniteField.pow (ff, z, IntInf.fromInt t)
    else FiniteField.pow (ff, zInv, IntInf.fromInt (~t))

  fun chainEvalRes (chain : om_chain, g : IntPoly.t) : FiniteField.elt =
    case chain of
      Level0 {p, ff1} =>
        (case valPIntPoly (p, g) of
           NONE => FiniteField.zero ff1
         | SOME v0 =>
             let
               val pPow = powInf (p, v0)
               val d = IntPoly.degree g
               val cs = Vector.tabulate (d + 1, fn i =>
                 IntInf.mod (IntInf.quot (IntPoly.coeff (g, i), pPow), p))
             in
               FiniteField.fromCoeffs (ff1, cs)
             end)
    | LevelK {parent, phi, eK, hTilde, bK, ffNext, emb, zK, zKInv, ...} =>
        (case chainEvalVal (chain, g) of
           NONE => FiniteField.zero ffNext
         | SOME u =>
             let
               val terms = phiExpand (g, phi)
               val len = Vector.length terms
               fun go (s, acc) =
                 if s >= len then acc
                 else
                   let val aS = Vector.sub (terms, s) in
                     case chainEvalVal (parent, aS) of
                       NONE => go (s + 1, acc)
                     | SOME vPrev =>
                         if eK * vPrev + s * hTilde <> u then go (s + 1, acc)
                         else
                           let
                             val numT = s - u * bK
                             val t = Int.quot (numT, eK)
                             val rPrev = chainEvalRes (parent, aS)
                             val rLift = FiniteField.applyMap (emb, rPrev)
                             val term = FiniteField.mul (ffNext, rLift, ffPowSigned (ffNext, zK, zKInv, t))
                           in
                             go (s + 1, FiniteField.add (ffNext, acc, term))
                           end
                   end
             in
               go (0, FiniteField.zero ffNext)
             end)

  fun padFFCoeffs (ff : FiniteField.field, x : FiniteField.elt) : IntInf.int vector =
    let
      val d = FiniteField.degree ff
      val cs = FiniteField.toCoeffs (ff, x)
      val len = Vector.length cs
    in
      Vector.tabulate (d, fn i => if i < len then Vector.sub (cs, i) else zeroI)
    end

  fun buildDecompInvFp (p : IntInf.int, ffBase : FiniteField.field, ffNext : FiniteField.field,
                        emb : FiniteField.morphism, zK : FiniteField.elt, fK : int)
        : IntInf.int vector vector option =
    if fK <= 1 then NONE
    else
      let
        val dBase = FiniteField.degree ffBase
        val dNext = FiniteField.degree ffNext
        val rows = Vector.tabulate (dNext, fn rowIdx =>
          let
            val j = rowIdx div dBase
            val i = rowIdx mod dBase
            val ei = FiniteField.fromCoeffs (ffBase,
              Vector.tabulate (i + 1, fn k => if k = i then oneI else zeroI))
            val zPow = FiniteField.pow (ffNext, zK, IntInf.fromInt j)
            val prod = FiniteField.mul (ffNext, FiniteField.applyMap (emb, ei), zPow)
          in
            padFFCoeffs (ffNext, prod)
          end)
      in
        case MatCtx.invOpt (fpFieldCtx p) rows of
          SOME invM => SOME invM
        | NONE => MathError.raiseError (MathError.Singular, "Montes.buildDecompInvFp",
                    "finite field extension basis matrix is singular")
      end

  fun decomposeInBase (p : IntInf.int, ffBase : FiniteField.field, ffNext : FiniteField.field,
                       fK : int, decompInvFp : IntInf.int vector vector option,
                       beta : FiniteField.elt) : FiniteField.elt vector =
    case decompInvFp of
      NONE => Vector.fromList [beta]
    | SOME invM =>
        let
          val dBase = FiniteField.degree ffBase
          val dNext = FiniteField.degree ffNext
          val v = padFFCoeffs (ffNext, beta)
          val coords = Vector.tabulate (dNext, fn col =>
            let
              fun dot (k, acc) =
                if k >= dNext then IntInf.mod (acc, p)
                else
                  let
                    val vk = Vector.sub (v, k)
                    val mk = Vector.sub (Vector.sub (invM, k), col)
                  in
                    dot (k + 1, IntInf.+ (acc, IntInf.* (vk, mk)))
                  end
            in
              dot (0, zeroI)
            end)
        in
          Vector.tabulate (fK, fn j =>
            FiniteField.fromCoeffs (ffBase,
              Vector.tabulate (dBase, fn i => Vector.sub (coords, j * dBase + i))))
        end

  fun chainConstruct (chain : om_chain, u : int, beta : FiniteField.elt) : IntPoly.t =
    if FiniteField.isZero beta then IntPoly.zero
    else
      case chain of
        Level0 {p, ff1} =>
          let
            val () =
              if u < 0 then
                MathError.raiseError (MathError.Domain, "Montes.chainConstruct",
                  "negative p-valuation in base level construction")
              else ()
            val cs = FiniteField.toCoeffs (ff1, beta)
            val pPow = powInf (p, u)
          in
            IntPoly.fromCoeffs (Vector.map (fn c => IntInf.* (c, pPow)) cs)
          end
      | LevelK {parent, p, phi, eK, hTilde, bK, ffBase, fK, ffNext, zK, zKInv, decompInvFp, ...} =>
          let
            val s0 = (u * bK) mod eK
            val t0 = Int.quot (s0 - u * bK, eK)
            val betaAdj = FiniteField.mul (ffNext, beta, ffPowSigned (ffNext, zK, zKInv, ~t0))
            val gammas = decomposeInBase (p, ffBase, ffNext, fK, decompInvFp, betaAdj)
            fun go (j, acc) =
              if j >= fK then acc
              else
                let val gj = Vector.sub (gammas, j) in
                  if FiniteField.isZero gj then go (j + 1, acc)
                  else
                    let
                      val s = s0 + j * eK
                      val uJ = Int.quot (u - s * hTilde, eK)
                      val cJ = chainConstruct (parent, uJ, gj)
                      val term = IntPoly.mul (cJ, powIntPoly (phi, s))
                    in
                      go (j + 1, IntPoly.add (acc, term))
                    end
                end
          in
            go (0, IntPoly.zero)
          end

  fun makeNextLevel (parent : om_chain, orderLevel : int, phi : IntPoly.t, wK : int,
                     hK : int, eK : int, ffBase : FiniteField.field,
                     psi : FiniteField.elt vector) : om_chain * IntPoly.t * int =
    let
      val p = chainPrime parent
      val mK = IntPoly.degree phi
      val fK = Vector.length psi - 1
      val hTilde = eK * wK + hK
      val {g, u = bInf, v = cInf} = FactorInt.gcdExt (IntInf.fromInt hTilde, IntInf.fromInt eK)
      val () =
        if g <> oneI then
          MathError.raiseError (MathError.Domain, "Montes.makeNextLevel",
            "slope numerator and denominator are not coprime")
        else ()
      val bK = IntInf.toInt bInf
      val cK = IntInf.toInt cInf
      val (ffNext, emb, zK) =
        if fK = 1 then
          let
            val (_, idMor) = FiniteField.extend (ffBase, psi)
            val root = FiniteField.neg (ffBase, Vector.sub (psi, 0))
          in
            (ffBase, idMor, root)
          end
        else
          let
            val (extF, mor) = FiniteField.extend (ffBase, psi)
            val psiLifted = Vector.map (fn c => FiniteField.applyMap (mor, c)) psi
            val roots = PolyCtx.rootsFiniteField (FiniteField.finiteFieldCtx extF) psiLifted
          in
            case roots of
              (r, _) :: _ => (extF, mor, r)
            | [] => MathError.raiseError (MathError.Domain, "Montes.makeNextLevel",
                      "failed to locate root of residual factor in extension field")
          end
      val zKInv = FiniteField.inv (ffNext, zK)
      val decompInvFp = buildDecompInvFp (p, ffBase, ffNext, emb, zK, fK)
      val nextChain = LevelK {
        parent = parent,
        orderLevel = orderLevel,
        p = p,
        phi = phi,
        mK = mK,
        wK = wK,
        hK = hK,
        eK = eK,
        hTilde = hTilde,
        bK = bK,
        cK = cK,
        ffBase = ffBase,
        psi = psi,
        fK = fK,
        ffNext = ffNext,
        emb = emb,
        zK = zK,
        zKInv = zKInv,
        decompInvFp = decompInvFp
      }
      (* Construct representative key polynomial phi_{k+1} of degree eK * fK * mK *)
      val leadTerm = powIntPoly (phi, eK * fK)
      fun buildPhi (j, acc) =
        if j >= fK then acc
        else
          let val bj = Vector.sub (psi, j) in
            if FiniteField.isZero bj then buildPhi (j + 1, acc)
            else
              let
                val uTarget = (fK - j) * hTilde
                val aJ = chainConstruct (parent, uTarget, bj)
                val term = IntPoly.mul (aJ, powIntPoly (phi, j * eK))
              in
                buildPhi (j + 1, IntPoly.add (acc, term))
              end
          end
      val phiNext = buildPhi (0, leadTerm)
      val wNext = eK * fK * hTilde
    in
      (nextChain, phiNext, wNext)
    end

  datatype raw_branch =
      InertBranch of {
        p : IntInf.int,
        f : IntPoly.t,
        ff1 : FiniteField.field
      }
    | CompleteBranch of {
        chain : om_chain,
        phiRep : IntPoly.t,
        wRep : int
      }

  fun collectOmLevels (chain : om_chain) : om_level list =
    let
      fun go (Level0 _, acc) = acc
        | go (LevelK {parent, orderLevel, phi, hK, eK, fK, ffBase, psi, ...}, acc) =
            let
              val lvl : om_level = {
                orderLevel = orderLevel,
                phi = phi,
                slopeNum = hK,
                slopeDen = eK,
                inertiaStep = fK,
                residualField = ffBase,
                residualPoly = psi
              }
            in
              go (parent, lvl :: acc)
            end
    in
      go (chain, [])
    end

  fun branchRamInertia (b : raw_branch) : int * int =
    case b of
      InertBranch {f, ...} => (1, IntPoly.degree f)
    | CompleteBranch {chain, ...} =>
        let
          fun go (Level0 {ff1, ...}, eAcc, fAcc) = (eAcc, fAcc * FiniteField.degree ff1)
            | go (LevelK {parent, eK, fK, ...}, eAcc, fAcc) =
                go (parent, eAcc * eK, fAcc * fK)
        in
          go (chain, 1, 1)
        end

  fun expandBranch (f : IntPoly.t, chain : om_chain, phiCur : IntPoly.t, wCur : int,
                    ffCur : FiniteField.field, orderLvl : int) : raw_branch list =
    let
      val terms = phiExpand (f, phiCur)
      val len = Vector.length terms
      val valArr = Vector.tabulate (len, fn s =>
        case chainEvalVal (chain, Vector.sub (terms, s)) of
          NONE => NONE
        | SOME vPrev => SOME (vPrev + s * wCur))
      val pts =
        let
          fun gather (s, acc) =
            if s >= len then List.rev acc
            else
              case Vector.sub (valArr, s) of
                NONE => gather (s + 1, acc)
              | SOME y => gather (s + 1, (s, y) :: acc)
        in
          gather (0, [])
        end
      val polyNP = NewtonPoly.fromIntPoints pts
      val negFaces = NewtonPoly.lowerFaces polyNP
      val ffCtx = FiniteField.finiteFieldCtx ffCur
      fun processFace (face : NewtonPoly.face) : raw_branch list =
        let
          val slope = #slope face
          (* slope = -h / e < 0 *)
          val hK = IntInf.toInt (IntInf.~ (R.num slope))
          val eK = IntInf.toInt (R.den slope)
          val (x0Rat, y0Rat) = #left face
          val (x1Rat, _) = #right face
          val s0 = IntInf.toInt (R.num x0Rat)
          val y0 = IntInf.toInt (R.num y0Rat)
          val s1 = IntInf.toInt (R.num x1Rat)
          val lSeg = Int.quot (s1 - s0, eK)
          val resCoeffs = Vector.tabulate (lSeg + 1, fn j =>
            let
              val s = s0 + j * eK
              val yExpected = y0 - j * hK
            in
              case Vector.sub (valArr, s) of
                SOME yActual =>
                  if yActual = yExpected then chainEvalRes (chain, Vector.sub (terms, s))
                  else FiniteField.zero ffCur
              | NONE => FiniteField.zero ffCur
            end)
          val (_, factors) = PolyCtx.factorFiniteField ffCtx resCoeffs
        in
          List.concat (List.map (fn (psi, mult) =>
            let
              val (nextChain, phiNext, wNext) =
                makeNextLevel (chain, orderLvl, phiCur, wCur, hK, eK, ffCur, psi)
            in
              if mult = 1 then
                [CompleteBranch {chain = nextChain, phiRep = phiNext, wRep = wNext}]
              else
                expandBranch (f, nextChain, phiNext, wNext, chainField nextChain, orderLvl + 1)
            end) factors)
        end
    in
      List.concat (List.map processFace negFaces)
    end

  fun runMontesTree (f : IntPoly.t, p : IntInf.int) : raw_branch list =
    let
      val (_, modFacs) = PolyCtx.factorModPrime (p, f)
    in
      List.concat (List.map (fn (phi1Raw, _) =>
        let
          val f0 = IntPoly.degree phi1Raw
          val psi0Coeffs = Vector.tabulate (f0 + 1, fn i =>
            IntInf.mod (IntPoly.coeff (phi1Raw, i), p))
          val phi1 = IntPoly.fromCoeffs psi0Coeffs
          val ff1 = FiniteField.fromPoly (p, psi0Coeffs)
        in
          if f0 = IntPoly.degree f then
            [InertBranch {p = p, f = f, ff1 = ff1}]
          else
            let val baseChain = Level0 {p = p, ff1 = ff1} in
              expandBranch (f, baseChain, phi1, 0, ff1, 1)
            end
        end) modFacs)
    end

  (* ---- Okutsu local integral basis & uniformizer ---- *)

  fun buildOkutsuLocal (b : raw_branch)
        : {basis : RatPoly.t vector, indexExp : int, uniformizer : RatPoly.t, maxDenExp : int} =
    case b of
      InertBranch {p, f, ...} =>
        let
          val n = IntPoly.degree f
          val basis = Vector.tabulate (n, fn j =>
            RatPoly.fromCoeffs (Vector.tabulate (j + 1, fn i => if i = j then R.one else R.zero)))
        in
          {basis = basis, indexExp = 0, uniformizer = RatPoly.const (R.fromIntInf p), maxDenExp = 0}
        end
    | CompleteBranch {chain, ...} =>
        let
          val p = chainPrime chain
          (* Collect (phi_k, radix_k = e_k * f_k, hTilde_k, e_k) from level 1 .. r *)
          fun gatherLevels (Level0 {ff1, ...}, acc) = (FiniteField.degree ff1, acc)
            | gatherLevels (LevelK {parent, phi, eK, fK, hTilde, ...}, acc) =
                gatherLevels (parent, (phi, eK * fK, hTilde, eK) :: acc)
          val (m1, lvls) = gatherLevels (chain, [])
          val r = List.length lvls
          val lvlVec = Vector.fromList lvls
          (* Compute total E = prod e_k and v_r(phi_k) = hTilde_k * prod_{j > k} e_j *)
          val suffixE = Array.array (r + 1, 1)
          fun fillSuffix i =
            if i < 0 then ()
            else
              let val (_, _, _, eK) = Vector.sub (lvlVec, i) in
                Array.update (suffixE, i, eK * Array.sub (suffixE, i + 1));
                fillSuffix (i - 1)
              end
          val () = fillSuffix (r - 1)
          val totalE = Array.sub (suffixE, 0)
          val phiVals = Vector.tabulate (r, fn k =>
            let val (_, _, hTilde, _) = Vector.sub (lvlVec, k) in
              hTilde * Array.sub (suffixE, k + 1)
            end)
          val localDeg = List.foldl (fn ((_, rad, _, _), acc) => acc * rad) m1 lvls
          fun makeElem (j : int) : RatPoly.t * int * int =
            let
              val j0 = j mod m1
              val rem0 = j div m1
              val basePoly =
                IntPoly.fromCoeffs (Vector.tabulate (j0 + 1, fn i => if i = j0 then oneI else zeroI))
              fun loop (k : int, rem : int, polyAcc : IntPoly.t, valAcc : int) =
                if k >= r then (polyAcc, valAcc)
                else
                  let
                    val (phiK, radK, _, _) = Vector.sub (lvlVec, k)
                    val digit = rem mod radK
                    val nextRem = rem div radK
                    val polyAcc' =
                      if digit = 0 then polyAcc
                      else IntPoly.mul (polyAcc, powIntPoly (phiK, digit))
                    val valAcc' = valAcc + digit * Vector.sub (phiVals, k)
                  in
                    loop (k + 1, nextRem, polyAcc', valAcc')
                  end
              val (gInt, vTotal) = loop (0, rem0, basePoly, 0)
              val dExp = vTotal div totalE
              val remVal = vTotal mod totalE
              val gRat =
                if dExp = 0 then RatPoly.fromIntPoly gInt
                else RatPoly.scale (R.make (oneI, powInf (p, dExp)), RatPoly.fromIntPoly gInt)
            in
              (gRat, dExp, remVal)
            end
          val items = Vector.tabulate (localDeg, makeElem)
          val basis = Vector.map #1 items
          val indexExp = Vector.foldl (fn ((_, d, _), acc) => acc + d) 0 items
          val maxDenExp = Vector.foldl (fn ((_, d, _), acc) => Int.max (acc, d)) 0 items
          val uniformizer =
            if totalE = 1 then RatPoly.const (R.fromIntInf p)
            else
              let
                fun findUnif j =
                  if j >= localDeg then RatPoly.const (R.fromIntInf p)
                  else
                    let val (g, _, rv) = Vector.sub (items, j) in
                      if rv = 1 then g else findUnif (j + 1)
                    end
              in
                findUnif 0
              end
        in
          {basis = basis, indexExp = indexExp, uniformizer = uniformizer, maxDenExp = maxDenExp}
        end

  (* ---- Single-factor lifting (Montes linear refinement + quadratic Newton-Hensel) ---- *)

  fun ratPolyToIntModP (p : IntInf.int, pMod : IntInf.int, g : RatPoly.t) : IntPoly.t =
    let
      val d = RatPoly.degree g
    in
      if d < 0 then IntPoly.zero
      else
        IntPoly.fromCoeffs (Vector.tabulate (d + 1, fn i =>
          let
            val c = RatPoly.coeff (g, i)
            val num = R.num c
            val den = R.den c
            val () =
              if IntInf.mod (den, p) = zeroI then
                MathError.raiseError (MathError.Domain, "Montes.ratPolyToIntModP",
                  "polynomial is not p-integral")
              else ()
          in
            IntInf.mod (IntInf.* (num, invModInf (den, pMod)), pMod)
          end))
    end

  fun liftLocalFactor (f : IntPoly.t, b : raw_branch, targetPrec : int) : IntPoly.t =
    case b of
      InertBranch {f = f0, ...} => f0
    | CompleteBranch {chain, phiRep, ...} =>
        let
          val p = chainPrime chain
          val degPhi = IntPoly.degree phiRep
          val workPrec = Int.max (targetPrec + 8, 16)
          val workMod = powInf (p, workPrec)
          val outMod = powInf (p, targetPrec)
          val maxIter = targetPrec * degPhi + 200
          fun loop (curPhi : IntPoly.t, iter : int) : IntPoly.t =
            if iter > maxIter then
              MathError.raiseError (MathError.Budget, "Montes.liftLocalFactor",
                "exceeded single-factor lifting iteration budget")
            else
              let
                val (q, r) = divRemMonicInt (f, curPhi)
              in
                case valPIntPoly (p, r) of
                  NONE => modPolyKeepMonic (curPhi, degPhi, outMod)
                | SOME vr =>
                    if vr >= targetPrec then modPolyKeepMonic (curPhi, degPhi, outMod)
                    else
                      let
                        (* Try quadratic Hensel step if in Hensel basin *)
                        val qMod = modPolyCoeffs (q, workMod)
                        val {g, u = uBez, v = vBez} =
                          RatPoly.gcdExt (RatPoly.fromIntPoly curPhi, RatPoly.fromIntPoly qMod)
                        val henselDone =
                          if RatPoly.degree g <> 0 then NONE
                          else
                            let
                              val invG = R.inv (RatPoly.lead g)
                              val uNorm = RatPoly.scale (invG, uBez)
                              val vNorm = RatPoly.scale (invG, vBez)
                              val vu = Option.getOpt (valPRatPoly (p, uNorm), 0)
                              val vv = Option.getOpt (valPRatPoly (p, vNorm), 0)
                              val kappa = Int.max (0, Int.max (~vu, ~vv))
                            in
                              if vr > 2 * kappa then
                                let
                                  val rv = RatPoly.mul (RatPoly.fromIntPoly r, vNorm)
                                  val (_, deltaRat) = RatPoly.divRem (rv, RatPoly.fromIntPoly curPhi)
                                  val stepPrec = Int.min (workPrec, 2 * vr - 2 * kappa + 2)
                                  val deltaInt = ratPolyToIntModP (p, powInf (p, stepPrec), deltaRat)
                                  val nextPhi = modPolyKeepMonic (IntPoly.add (curPhi, deltaInt), degPhi, workMod)
                                in
                                  SOME nextPhi
                                end
                              else NONE
                            end
                      in
                        case henselDone of
                          SOME nextPhi => loop (nextPhi, iter + 1)
                        | NONE =>
                            (* Montes linear refinement step *)
                            let
                              val (_, a1) = divRemMonicInt (q, curPhi)
                              val u0 =
                                case chainEvalVal (chain, r) of
                                  SOME v => v
                                | NONE => 0
                              val u1 =
                                case chainEvalVal (chain, a1) of
                                  SOME v => v
                                | NONE => 0
                              val ffTop = chainField chain
                              val b0 = chainEvalRes (chain, r)
                              val b1 = chainEvalRes (chain, a1)
                              val ratio = FiniteField.divF (ffTop, b0, b1)
                              val delta = chainConstruct (chain, u0 - u1, ratio)
                              val nextPhi = modPolyKeepMonic (IntPoly.add (curPhi, delta), degPhi, workMod)
                            in
                              loop (nextPhi, iter + 1)
                            end
                      end
              end
        in
          loop (modPolyKeepMonic (phiRep, degPhi, workMod), 0)
        end

  (* ---- Local CRT idempotents and p-maximal order assembly ---- *)

  fun ratPolyModPowP (p : IntInf.int, pMod : IntInf.int, g : RatPoly.t) : RatPoly.t =
    (* Clears only non-p denominators modulo pMod while keeping p-power denominators exact *)
    let
      val d = RatPoly.degree g
    in
      if d < 0 then RatPoly.zero
      else
        RatPoly.fromCoeffs (Vector.tabulate (d + 1, fn i =>
          let
            val c = RatPoly.coeff (g, i)
          in
            if R.isZero c then R.zero
            else
              let
                val vn = Option.getOpt (valPInt (p, R.num c), 0)
                val vd = Option.getOpt (valPInt (p, R.den c), 0)
                val v = vn - vd
                val numPart = IntInf.quot (R.num c, powInf (p, vn))
                val denPart = IntInf.quot (R.den c, powInf (p, vd))
                val redNum = IntInf.mod (IntInf.* (numPart, invModInf (denPart, pMod)), pMod)
              in
                if v >= 0 then
                  R.fromIntInf (IntInf.mod (IntInf.* (redNum, powInf (p, v)), pMod))
                else
                  R.make (redNum, powInf (p, ~v))
              end
          end))
    end

  fun mulRatPolyModF (a : RatPoly.t, b : RatPoly.t, fRat : RatPoly.t) : RatPoly.t =
    #2 (RatPoly.divRem (RatPoly.mul (a, b), fRat))

  fun computeOrderDisc (f : IntPoly.t, basis : RatPoly.t vector) : IntInf.int =
    let
      val n = IntPoly.degree f
      val fRat = RatPoly.fromIntPoly f
      val syms = IntPoly.newtonSym (f, Int.max (0, 2 * n - 2))
      fun tracePoly (p : RatPoly.t) : R.t =
        let
          val d = RatPoly.degree p
          fun go (i, acc) =
            if i > d then acc
            else
              let
                val ci = RatPoly.coeff (p, i)
                val si = R.fromIntInf (Vector.sub (syms, i))
              in
                go (i + 1, R.+ (acc, R.* (ci, si)))
              end
        in
          if d < 0 then R.zero else go (0, R.zero)
        end
      val gram = RatMat.fromRows (Vector.tabulate (n, fn i =>
        let val wi = Vector.sub (basis, i) in
          Vector.tabulate (n, fn j =>
            tracePoly (mulRatPolyModF (wi, Vector.sub (basis, j), fRat)))
        end))
      val detR = RatMat.det gram
    in
      if R.den detR <> oneI then
        MathError.raiseError (MathError.Domain, "Montes.computeOrderDisc",
          "order discriminant is not an integer")
      else R.num detR
    end

  fun checkMonicIrred (oper : string, poly : IntPoly.t) : unit =
    let
      val d = IntPoly.degree poly
    in
      if d < 1 then
        MathError.raiseError (MathError.Domain, oper,
          "defining polynomial must have degree >= 1")
      else if IntPoly.lead poly <> oneI then
        MathError.raiseError (MathError.Domain, oper,
          "defining polynomial must be monic in Z[x]")
      else if not (PolyFactor.isIrreducibleInt poly) then
        MathError.raiseError (MathError.NotIrreducible, oper,
          "defining polynomial is reducible over Q")
      else ()
    end

  fun normalizeLatticeRows (n : int, gens : RatPoly.t list)
        : IntMat.t * IntInf.int * RatPoly.t vector * IntInf.int =
    let
      val commonDen = List.foldl (fn (g, acc) =>
        let val (_, d) = RatPoly.clearDenom g in lcmInf (acc, d) end) oneI gens
      val intRows = Vector.fromList (List.map (fn g =>
        Vector.tabulate (n, fn j =>
          let val c = R.* (RatPoly.coeff (g, j), R.fromIntInf commonDen) in
            R.num c
          end)) gens)
      val hFull = IntMat.hnf (IntMat.fromRows intRows)
      val h = IntMat.fromRows (Vector.tabulate (n, fn i => Vector.sub (IntMat.toRows hFull, i)))
      val matGcd =
        let
          fun scanRow (i, acc) =
            if i >= n orelse acc = oneI then acc
            else
              let
                fun scanCol (j, a2) =
                  if j >= n orelse a2 = oneI then a2
                  else scanCol (j + 1, gcdInf (a2, IntMat.sub (h, i, j)))
              in
                scanRow (i + 1, scanCol (0, acc))
              end
        in
          scanRow (0, commonDen)
        end
      val denOut = IntInf.quot (commonDen, matGcd)
      val hOut =
        if matGcd = oneI then h
        else IntMat.tabulate (n, n, fn (i, j) => IntInf.quot (IntMat.sub (h, i, j), matGcd))
      val basis = Vector.tabulate (n, fn i =>
        RatPoly.fromCoeffs (Vector.tabulate (n, fn j =>
          R.make (IntMat.sub (hOut, i, j), denOut))))
      val detH = IntInf.abs (IntMat.det hOut)
      val index = IntInf.quot (powInf (denOut, n), detH)
    in
      (hOut, denOut, basis, index)
    end

  fun assembleLocalAtPrime (f : IntPoly.t, p : IntInf.int)
        : {branches : raw_branch list,
           omTypes : om_type list,
           twoEltGens : RatPoly.t list,
           maxOrder : max_order_result} =
    let
      val n = IntPoly.degree f
      val fRat = RatPoly.fromIntPoly f
      val pDisc = IntPoly.disc f
      val delta = Option.getOpt (valPInt (p, pDisc), 0)
      val branches = runMontesTree (f, p)
      val locals = List.map buildOkutsuLocal branches
      val maxLocalDen = List.foldl (fn (loc, acc) => Int.max (acc, #maxDenExp loc)) 0 locals
      val targetPrec = Int.max (2 * delta + maxLocalDen + 8, 12)
      val factors = List.map (fn b => liftLocalFactor (f, b, targetPrec)) branches
      val gCount = List.length branches

      fun buildOmType (b : raw_branch, loc, fac : IntPoly.t) : om_type =
        let
          val (e, fDeg) = branchRamInertia b
          val lvls =
            case b of
              InertBranch {f = f0, ff1, ...} =>
                [{
                  orderLevel = 1,
                  phi = f0,
                  slopeNum = 1,
                  slopeDen = 1,
                  inertiaStep = 1,
                  residualField = ff1,
                  residualPoly = Vector.fromList [FiniteField.zero ff1, FiniteField.one ff1]
                }]
            | CompleteBranch {chain, ...} => collectOmLevels chain
        in
          {
            prime = p,
            omOrder = List.length lvls,
            ramIndex = e,
            inertiaDeg = fDeg,
            localDeg = e * fDeg,
            levels = lvls,
            localFactorApprox = fac,
            liftPrec = targetPrec,
            okutsuBasis = #basis loc
          }
        end

      val omTypes = ListPair.map (fn ((b, loc), fac) => buildOmType (b, loc, fac))
        (ListPair.zip (branches, locals), factors)

      val eqBasis = List.tabulate (n, fn j =>
        RatPoly.fromCoeffs (Vector.tabulate (j + 1, fn i => if i = j then R.one else R.zero)))

      val (allGens, twoEltGens) =
        if gCount = 1 then
          let
            val loc = List.hd locals
            val bList = List.tabulate (Vector.length (#basis loc), fn i => Vector.sub (#basis loc, i))
          in
            (bList @ eqBasis, [#uniformizer loc])
          end
        else
          let
            val facVec = Vector.fromList factors
            val locVec = Vector.fromList locals
            val pMod = powInf (p, targetPrec)
            fun prodExcept (skipIdx : int) : IntPoly.t =
              let
                fun go (k, acc) =
                  if k >= gCount then acc
                  else if k = skipIdx then go (k + 1, acc)
                  else go (k + 1, mulModPoly (acc, Vector.sub (facVec, k), pMod))
              in
                go (0, IntPoly.one)
              end
            fun processComp (i : int) : RatPoly.t list * RatPoly.t =
              let
                val fi = Vector.sub (facVec, i)
                val hi = prodExcept i
                val {g, v, ...} = RatPoly.gcdExt (RatPoly.fromIntPoly fi, RatPoly.fromIntPoly hi)
                val () =
                  if RatPoly.degree g <> 0 then
                    MathError.raiseError (MathError.Singular, "Montes.pMaximalOrder",
                      "local factors failed coprimality check")
                  else ()
                val invG = R.inv (RatPoly.lead g)
                val vNorm = RatPoly.scale (invG, v)
                val eRaw = mulRatPolyModF (vNorm, RatPoly.fromIntPoly hi, fRat)
                val eIdem = ratPolyModPowP (p, pMod, eRaw)
                val loc = Vector.sub (locVec, i)
                val localBas = #basis loc
                val lifted = List.tabulate (Vector.length localBas, fn j =>
                  ratPolyModPowP (p, pMod, mulRatPolyModF (eIdem, Vector.sub (localBas, j), fRat)))
                (* Two-element generator alpha_i = (1 - e_i) + e_i * pi_i *)
                val oneMinusE = RatPoly.sub (RatPoly.one, eIdem)
                val ePi = mulRatPolyModF (eIdem, #uniformizer loc, fRat)
                val alphaRaw = RatPoly.add (oneMinusE, ePi)
                val alphaGen = ratPolyModPowP (p, powInf (p, 2 + maxLocalDen + delta), alphaRaw)
              in
                (lifted, alphaGen)
              end
            val compRes = List.tabulate (gCount, processComp)
            val liftedGens = List.concat (List.map #1 compRes)
            val twoGens = List.map #2 compRes
          in
            (liftedGens @ eqBasis, twoGens)
          end

      val (basisMat, basisDen, basis, index) = normalizeLatticeRows (n, allGens)
      val disc = computeOrderDisc (f, basis)
      val cert = IntInf.* (disc, IntInf.* (index, index)) = pDisc
      val maxRes : max_order_result = {
        poly = f,
        basis = basis,
        basisMat = basisMat,
        basisDen = basisDen,
        index = index,
        disc = disc,
        polyDisc = pDisc,
        certified = cert
      }
    in
      {branches = branches, omTypes = omTypes, twoEltGens = twoEltGens, maxOrder = maxRes}
    end

  fun omTypes (poly : IntPoly.t, p : IntInf.int) : om_type list =
    let
      val () = checkMonicIrred ("Montes.omTypes", poly)
      val () =
        if not (Prime.isPrime p) then
          MathError.raiseError (MathError.NotPrime, "Montes.omTypes",
            "modulus must be a rational prime")
        else ()
    in
      #omTypes (assembleLocalAtPrime (poly, p))
    end

  fun primeDecomposition (poly : IntPoly.t, p : IntInf.int) : prime_dec_entry list =
    let
      val () = checkMonicIrred ("Montes.primeDecomposition", poly)
      val () =
        if not (Prime.isPrime p) then
          MathError.raiseError (MathError.NotPrime, "Montes.primeDecomposition",
            "modulus must be a rational prime")
        else ()
      val {omTypes = oms, twoEltGens = gens, ...} = assembleLocalAtPrime (poly, p)
    in
      ListPair.map (fn (om, g) =>
        {
          omType = om,
          ramIndex = #ramIndex om,
          inertiaDeg = #inertiaDeg om,
          norm = powInf (p, #inertiaDeg om),
          twoEltGen = g,
          ideal = NONE,
          primeIdeal = NONE
        }) (oms, gens)
    end

  fun primeDecompositionNf (k : Nf.t, p : IntInf.int) : prime_dec_entry list =
    let
      val () =
        if not (Prime.isPrime p) then
          MathError.raiseError (MathError.NotPrime, "Montes.primeDecompositionNf",
            "modulus must be a rational prime")
        else ()
      val f = Nf.pol k
      val {omTypes = oms, twoEltGens = gens, ...} = assembleLocalAtPrime (f, p)
      val pElt = Nf.algToBasis (k, RatPoly.const (R.fromIntInf p))
      val nfPrimes = Ideal.primeDec (k, p, NONE)
      fun matchPrime (idl : Ideal.t) : Nf.prime_ideal option =
        List.find (fn pr => Ideal.fromPrime (k, pr) = idl) nfPrimes
    in
      ListPair.map (fn (om, g) =>
        let
          val gElt = Nf.algToBasis (k, g)
          val idl = Ideal.fromTwoElt (k, pElt, gElt)
        in
          {
            omType = om,
            ramIndex = #ramIndex om,
            inertiaDeg = #inertiaDeg om,
            norm = powInf (p, #inertiaDeg om),
            twoEltGen = g,
            ideal = SOME idl,
            primeIdeal = matchPrime idl
          }
        end) (oms, gens)
    end

  fun pMaximalOrder (poly : IntPoly.t, p : IntInf.int) : max_order_result =
    let
      val () = checkMonicIrred ("Montes.pMaximalOrder", poly)
      val () =
        if not (Prime.isPrime p) then
          MathError.raiseError (MathError.NotPrime, "Montes.pMaximalOrder",
            "modulus must be a rational prime")
        else ()
    in
      #maxOrder (assembleLocalAtPrime (poly, p))
    end

  fun maximalOrder (poly : IntPoly.t) : max_order_result =
    let
      val () = checkMonicIrred ("Montes.maximalOrder", poly)
      val n = IntPoly.degree poly
      val (pDisc, discFac) = IntPoly.discFactors (poly, false)
      val eqBasis = List.tabulate (n, fn j =>
        RatPoly.fromCoeffs (Vector.tabulate (j + 1, fn i => if i = j then R.one else R.zero)))
      val sqPrimes = List.mapPartial (fn (p, e) => if e >= 2 then SOME p else NONE) (#factors discFac)
      val localGens = List.concat (List.map (fn p =>
        let
          val res = #maxOrder (assembleLocalAtPrime (poly, p))
          val b = #basis res
        in
          List.tabulate (Vector.length b, fn i => Vector.sub (b, i))
        end) sqPrimes)
      val (basisMat, basisDen, basis, index) = normalizeLatticeRows (n, localGens @ eqBasis)
      val disc = computeOrderDisc (poly, basis)
      val cert = IntInf.* (disc, IntInf.* (index, index)) = pDisc
    in
      {
        poly = poly,
        basis = basis,
        basisMat = basisMat,
        basisDen = basisDen,
        index = index,
        disc = disc,
        polyDisc = pDisc,
        certified = cert
      }
    end

  (* ---- Part 2: Non-maximal orders O <= O_K, ideals, colon, Picard group ---- *)

  fun eltIsIntegral (x : Nf.elt) : bool =
    Vector.all (fn c => R.den c = oneI) (Nf.toCoords x)

  fun eltToIntRow (x : Nf.elt) : IntInf.int vector =
    Vector.map (fn c =>
      if R.den c <> oneI then
        MathError.raiseError (MathError.Domain, "Montes.eltToIntRow",
          "element is not integral in O_K")
      else R.num c) (Nf.toCoords x)

  fun intRowToElt (row : IntInf.int vector) : Nf.elt =
    Nf.fromCoords (Vector.map R.fromIntInf row)

  fun scaledRowToElt (row : IntInf.int vector, den : IntInf.int) : Nf.elt =
    Nf.fromCoords (Vector.map (fn c => R.make (c, den)) row)

  fun canonicalOrdIdeal (n : int, gens : Nf.elt list) : ord_ideal =
    let
      val commonDen = List.foldl (fn (x, acc) =>
        Vector.foldl (fn (c, a) => lcmInf (a, R.den c)) acc (Nf.toCoords x)) oneI gens
      val rows = Vector.fromList (List.map (fn x =>
        Vector.map (fn c => R.num (R.* (c, R.fromIntInf commonDen))) (Nf.toCoords x)) gens)
      val hFull = IntMat.hnf (IntMat.fromRows rows)
      val rk = IntMat.rank hFull
      val () =
        if rk <> n then
          MathError.raiseError (MathError.Domain, "Montes.canonicalOrdIdeal",
            "generators do not span a full-rank lattice")
        else ()
      val h = IntMat.fromRows (Vector.tabulate (n, fn i => Vector.sub (IntMat.toRows hFull, i)))
      val g =
        let
          fun scanR (i, acc) =
            if i >= n orelse acc = oneI then acc
            else
              let
                fun scanC (j, a2) =
                  if j >= n orelse a2 = oneI then a2
                  else scanC (j + 1, gcdInf (a2, IntMat.sub (h, i, j)))
              in
                scanR (i + 1, scanC (0, acc))
              end
        in
          scanR (0, commonDen)
        end
      val denOut = IntInf.quot (commonDen, g)
      val hOut =
        if g = oneI then h
        else IntMat.tabulate (n, n, fn (i, j) => IntInf.quot (IntMat.sub (h, i, j), g))
    in
      OrdIdl {hnf = hOut, den = denOut}
    end

  fun ordIdealBasisElts (OrdIdl {hnf, den} : ord_ideal) : Nf.elt vector =
    let
      val rows = IntMat.toRows hnf
    in
      Vector.map (fn r => scaledRowToElt (r, den)) rows
    end

  fun ratRowMatOfOrdIdeal (OrdIdl {hnf, den} : ord_ideal) : RatMat.t =
    let
      val invD = R.make (oneI, den)
    in
      RatMat.fromRows (Vector.map (fn row =>
        Vector.map (fn c => R.* (R.fromIntInf c, invD)) row) (IntMat.toRows hnf))
    end

  fun ordIdealContains (idl as OrdIdl {hnf, den} : ord_ideal, x : Nf.elt) : bool =
    let
      val n = IntMat.rows hnf
      val cs = Nf.toCoords x
    in
      if Vector.length cs <> n then false
      else
        let
          val bMat = ratRowMatOfOrdIdeal idl
          val xRow = RatMat.fromRows (Vector.fromList [cs])
        in
          case RatMat.solveOpt (bMat, xRow) of
            NONE => false
          | SOME sol =>
              Vector.all (fn c => R.den c = oneI) (Vector.sub (RatMat.toRows sol, 0))
        end
    end

  fun ordIdealToMaxIdeal (k : Nf.t, OrdIdl {hnf, den} : ord_ideal) : Ideal.t =
    let
      val elts = List.tabulate (IntMat.rows hnf, fn i =>
        scaledRowToElt (Vector.sub (IntMat.toRows hnf, i), den))
    in
      Ideal.hnf (k, elts)
    end

  fun ordIdealFromMax (ord : order, idl : Ideal.t) : ord_ideal =
    let
      val (hCol, den) = Ideal.toMatrix idl
      val n = #deg ord
      val () =
        if IntMat.rows hCol <> n orelse IntMat.cols hCol <> n then
          MathError.raiseError (MathError.DimensionMismatch, "Montes.ordIdealFromMax",
            "ideal dimension does not match order degree")
        else ()
      val gens = List.tabulate (n, fn j =>
        Nf.fromCoords (Vector.tabulate (n, fn i => R.make (IntMat.sub (hCol, i, j), den))))
    in
      canonicalOrdIdeal (n, gens)
    end

  fun ordIdealToMatrix (OrdIdl {hnf, den}) : IntMat.t * IntInf.int = (hnf, den)

  fun ordIdealEqual (i1 : ord_ideal, i2 : ord_ideal) : bool = i1 = i2

  fun maximalOrderOfNf (k : Nf.t) : order =
    let val n = Nf.degree k in
      {nf = k, deg = n, basisMat = IntMat.identity n, index = oneI}
    end

  fun equationOrder (k : Nf.t) : order =
    let
      val n = Nf.degree k
      val rows = Vector.tabulate (n, fn i =>
        let
          val xPow = RatPoly.fromCoeffs (Vector.tabulate (i + 1, fn j => if j = i then R.one else R.zero))
        in
          eltToIntRow (Nf.algToBasis (k, xPow))
        end)
      val h = IntMat.hnf (IntMat.fromRows rows)
      val idx = IntInf.abs (IntMat.det h)
    in
      {nf = k, deg = n, basisMat = h, index = idx}
    end

  fun orderFromBasis (k : Nf.t, basisMat : IntMat.t) : order =
    let
      val n = Nf.degree k
      val () =
        if IntMat.rows basisMat <> n orelse IntMat.cols basisMat <> n then
          MathError.raiseError (MathError.DimensionMismatch, "Montes.orderFromBasis",
            "basis matrix must be n-by-n")
        else ()
      val h = IntMat.hnf basisMat
      val idx = IntInf.abs (IntMat.det h)
      val () =
        if idx = zeroI then
          MathError.raiseError (MathError.Domain, "Montes.orderFromBasis",
            "order basis matrix is singular")
        else ()
      val asIdl = OrdIdl {hnf = h, den = oneI}
      val () =
        if not (ordIdealContains (asIdl, Nf.one k)) then
          MathError.raiseError (MathError.Domain, "Montes.orderFromBasis",
            "order must contain 1")
        else ()
      val elts = ordIdealBasisElts asIdl
      fun checkClosed (i, j) =
        if i >= n then ()
        else if j >= n then checkClosed (i + 1, i + 1)
        else if not (ordIdealContains (asIdl, Nf.eltMul (k, Vector.sub (elts, i), Vector.sub (elts, j)))) then
          MathError.raiseError (MathError.Domain, "Montes.orderFromBasis",
            "lattice is not closed under multiplication")
        else checkClosed (i, j + 1)
      val () = checkClosed (0, 0)
    in
      {nf = k, deg = n, basisMat = h, index = idx}
    end

  fun suborder (k : Nf.t, gens : Nf.elt list) : order =
    let
      val n = Nf.degree k
      val () = List.app (fn g =>
        if not (eltIsIntegral g) then
          MathError.raiseError (MathError.Domain, "Montes.suborder",
            "order generator must be integral in O_K")
        else ()) gens
      val initRows = eltToIntRow (Nf.one k) :: List.map eltToIntRow gens
      fun hnfNonZero (rs : IntInf.int vector list) : IntInf.int vector list =
        let
          val m = IntMat.hnf (IntMat.fromRows (Vector.fromList rs))
          val rCount = IntMat.rows m
          val rowsVec = IntMat.toRows m
          fun collect (i, acc) =
            if i >= rCount then List.rev acc
            else
              let val row = Vector.sub (rowsVec, i) in
                if Vector.all (fn x => x = zeroI) row then collect (i + 1, acc)
                else collect (i + 1, row :: acc)
              end
        in
          collect (0, [])
        end
      fun closeLoop (curRows : IntInf.int vector list, iter : int) : IntInf.int vector list =
        if iter > 200 then
          MathError.raiseError (MathError.Budget, "Montes.suborder",
            "order multiplicative closure exceeded budget")
        else
          let
            val elts = List.map intRowToElt curRows
            val prods = List.concat (List.map (fn a =>
              List.map (fn b => eltToIntRow (Nf.eltMul (k, a, b))) elts) elts)
            val nextRows = hnfNonZero (curRows @ prods)
          in
            if nextRows = curRows then curRows
            else closeLoop (nextRows, iter + 1)
          end
      val finalRows = closeLoop (hnfNonZero initRows, 0)
    in
      if List.length finalRows <> n then
        MathError.raiseError (MathError.Domain, "Montes.suborder",
          "generated subring does not have full rank [K : Q]")
      else
        let
          val h = IntMat.fromRows (Vector.fromList finalRows)
          val idx = IntInf.abs (IntMat.det h)
        in
          {nf = k, deg = n, basisMat = h, index = idx}
        end
    end

  fun orderFromConductor (k : Nf.t, c : IntInf.int) : order =
    if IntInf.< (c, oneI) then
      MathError.raiseError (MathError.Domain, "Montes.orderFromConductor",
        "conductor integer must be >= 1")
    else if c = oneI then maximalOrderOfNf k
    else
      let
        val n = Nf.degree k
        val oneRow = eltToIntRow (Nf.one k)
        val scaledRows = List.tabulate (n, fn i =>
          Vector.tabulate (n, fn j => if i = j then c else zeroI))
        val hFull = IntMat.hnf (IntMat.fromRows (Vector.fromList (oneRow :: scaledRows)))
        val h = IntMat.fromRows (Vector.tabulate (n, fn i => Vector.sub (IntMat.toRows hFull, i)))
      in
        orderFromBasis (k, h)
      end

  fun orderNf (ord : order) : Nf.t = #nf ord
  fun orderBasisMat (ord : order) : IntMat.t = #basisMat ord
  fun orderIndex (ord : order) : IntInf.int = #index ord
  fun orderDisc (ord : order) : IntInf.int =
    IntInf.* (IntInf.* (#index ord, #index ord), Nf.fieldDisc (#nf ord))

  fun orderAsIdeal (ord : order) : ord_ideal =
    OrdIdl {hnf = #basisMat ord, den = oneI}

  fun orderBasis (ord : order) : Nf.elt vector =
    ordIdealBasisElts (orderAsIdeal ord)

  fun orderEqual (o1 : order, o2 : order) : bool =
    Nf.pol (#nf o1) = Nf.pol (#nf o2) andalso #basisMat o1 = #basisMat o2

  fun orderContains (ord : order, x : Nf.elt) : bool =
    ordIdealContains (orderAsIdeal ord, x)

  fun isMaximalOrder (ord : order) : bool = #index ord = oneI

  (* ---- Fractional order ideals, colon ideals, multiplicator rings ---- *)

  fun ordIdealFromGens (ord : order, gens : Nf.elt list) : ord_ideal =
    let
      val k = #nf ord
      val n = #deg ord
      val ob = orderBasis ord
      val prodGens = List.concat (List.map (fn g =>
        List.tabulate (n, fn i => Nf.eltMul (k, g, Vector.sub (ob, i)))) gens)
    in
      canonicalOrdIdeal (n, prodGens)
    end

  fun ordIdealAdd (ord : order, i1 : ord_ideal, i2 : ord_ideal) : ord_ideal =
    let
      val e1 = ordIdealBasisElts i1
      val e2 = ordIdealBasisElts i2
      val l1 = List.tabulate (Vector.length e1, fn i => Vector.sub (e1, i))
      val l2 = List.tabulate (Vector.length e2, fn i => Vector.sub (e2, i))
    in
      canonicalOrdIdeal (#deg ord, l1 @ l2)
    end

  fun ordIdealMul (ord : order, i1 : ord_ideal, i2 : ord_ideal) : ord_ideal =
    let
      val k = #nf ord
      val n = #deg ord
      val e1 = ordIdealBasisElts i1
      val e2 = ordIdealBasisElts i2
      val prods = List.concat (List.tabulate (n, fn i =>
        List.tabulate (n, fn j => Nf.eltMul (k, Vector.sub (e1, i), Vector.sub (e2, j)))))
    in
      canonicalOrdIdeal (n, prods)
    end

  fun ordIdealIntersect (ord : order, OrdIdl {hnf = h1, den = d1}, OrdIdl {hnf = h2, den = d2})
        : ord_ideal =
    let
      val n = #deg ord
      val d = lcmInf (d1, d2)
      val s1 = IntInf.quot (d, d1)
      val s2 = IntInf.quot (d, d2)
      val m1 = IntMat.scale (s1, h1)
      val m2 = IntMat.scale (s2, h2)
      (* Intersection via block row HNF of [m1, m1; m2, 0] *)
      val blk = IntMat.tabulate (2 * n, 2 * n, fn (i, j) =>
        if i < n then
          if j < n then IntMat.sub (m1, i, j) else IntMat.sub (m1, i, j - n)
        else
          if j < n then IntMat.sub (m2, i - n, j) else zeroI)
      val hBlk = IntMat.hnf blk
      val interRows = List.tabulate (n, fn i =>
        scaledRowToElt (Vector.tabulate (n, fn j => IntMat.sub (hBlk, n + i, n + j)), d))
    in
      canonicalOrdIdeal (n, interRows)
    end

  fun ordIdealNorm (ord : order, OrdIdl {hnf, den}) : R.t =
    let
      val n = #deg ord
      val detI = IntInf.abs (IntMat.det hnf)
      val detO = #index ord
    in
      R.make (detI, IntInf.* (detO, powInf (den, n)))
    end

  fun rightMulMat (k : Nf.t, b : Nf.elt) : RatMat.t =
    (* Row i is coordinates of (omega_i * b) in O_K-basis, so (x * b) = x * M_b *)
    let
      val n = Nf.degree k
    in
      RatMat.fromRows (Vector.tabulate (n, fn i =>
        let
          val ei = Nf.fromCoords (Vector.tabulate (n, fn j => if i = j then R.one else R.zero))
        in
          Nf.toCoords (Nf.eltMul (k, ei, b))
        end))
    end

  fun colonIdeal (ord : order, i1 : ord_ideal, i2 : ord_ideal) : ord_ideal =
    (* (i1 : i2) = {x in K : x * i2 <= i1} via exact dual lattice *)
    let
      val k = #nf ord
      val n = #deg ord
      val b1 = ratRowMatOfOrdIdeal i1
      val b1Inv =
        case RatMat.invOpt b1 of
          SOME m => m
        | NONE => MathError.raiseError (MathError.Singular, "Montes.colonIdeal",
                    "ideal basis matrix is singular")
      val gens2 = ordIdealBasisElts i2
      val cMats = List.tabulate (n, fn j =>
        RatMat.mul (rightMulMat (k, Vector.sub (gens2, j)), b1Inv))
      (* Stack columns of all C_j as rows of C^T (size n^2 x n) *)
      val allRows = Vector.fromList (List.concat (List.map (fn cm =>
        let val ct = RatMat.transpose cm in
          List.tabulate (n, fn i => Vector.sub (RatMat.toRows ct, i))
        end) cMats))
      val ctMat = RatMat.fromRows allRows
      val (ctInt, denC) = RatMat.clearDenom ctMat
      val hFull = IntMat.hnf ctInt
      val gInt = IntMat.fromRows (Vector.tabulate (n, fn i => Vector.sub (IntMat.toRows hFull, i)))
      val gRat = RatMat.scale (R.make (oneI, denC), RatMat.fromIntMat gInt)
      val dualMat =
        case RatMat.invOpt gRat of
          SOME invG => RatMat.transpose invG
        | NONE => MathError.raiseError (MathError.Singular, "Montes.colonIdeal",
                    "colon lattice matrix is singular")
      val basisElts = List.tabulate (n, fn i =>
        Nf.fromCoords (Vector.sub (RatMat.toRows dualMat, i)))
    in
      canonicalOrdIdeal (n, basisElts)
    end

  fun conductor (ord : order) : {ordIdeal : ord_ideal, maxIdeal : Ideal.t} =
    let
      val k = #nf ord
      val n = #deg ord
      val maxIdlLat = OrdIdl {hnf = IntMat.identity n, den = oneI}
      val condOrd = colonIdeal (ord, orderAsIdeal ord, maxIdlLat)
      val condMax = ordIdealToMaxIdeal (k, condOrd)
    in
      {ordIdeal = condOrd, maxIdeal = condMax}
    end

  fun multiplicatorRing (ord : order, idl : ord_ideal) : order =
    let
      val OrdIdl {hnf, den} = colonIdeal (ord, idl, idl)
      val () =
        if den <> oneI then
          MathError.raiseError (MathError.Domain, "Montes.multiplicatorRing",
            "multiplicator ring must be integral in O_K")
        else ()
    in
      orderFromBasis (#nf ord, hnf)
    end

  fun isInvertibleIdeal (ord : order, idl : ord_ideal) : bool =
    let
      val oIdl = orderAsIdeal ord
      val invCand = colonIdeal (ord, oIdl, idl)
      val prod = ordIdealMul (ord, idl, invCand)
    in
      ordIdealEqual (prod, oIdl)
    end

  (* ---- Finite commutative F_p-algebra splitting & unit generators of (O / f)^* ---- *)

  fun matVecMulFp (p : IntInf.int, v : IntInf.int vector, m : IntInf.int vector vector)
        : IntInf.int vector =
    let
      val r = Vector.length v
      val c = if Vector.length m = 0 then 0 else Vector.length (Vector.sub (m, 0))
    in
      Vector.tabulate (c, fn j =>
        let
          fun go (i, acc) =
            if i >= r then IntInf.mod (acc, p)
            else go (i + 1, IntInf.+ (acc, IntInf.* (Vector.sub (v, i), Vector.sub (Vector.sub (m, i), j))))
        in
          go (0, zeroI)
        end)
    end

  fun fpAlgPow (p : IntInf.int, mulFn : IntInf.int vector * IntInf.int vector -> IntInf.int vector,
                oneV : IntInf.int vector, a : IntInf.int vector, e : IntInf.int)
        : IntInf.int vector =
    let
      fun go (base, k, acc) =
        if IntInf.<= (k, zeroI) then acc
        else
          let
            val acc' = if IntInf.andb (k, oneI) <> zeroI then mulFn (acc, base) else acc
            val half = IntInf.~>> (k, 0w1)
          in
            if IntInf.<= (half, zeroI) then acc'
            else go (mulFn (base, base), half, acc')
          end
    in
      go (a, e, oneV)
    end

  fun findFieldPrimRoot (p : IntInf.int, dim : int,
                         mulFn : IntInf.int vector * IntInf.int vector -> IntInf.int vector,
                         oneV : IntInf.int vector) : IntInf.int vector =
    let
      val qMinus1 = IntInf.- (powInf (p, dim), oneI)
    in
      if qMinus1 = oneI then oneV
      else
        let
          val facs = #factors (FactorInt.factorInt qMinus1)
          fun isPrim (x : IntInf.int vector) : bool =
            if Vector.all (fn c => IntInf.mod (c, p) = zeroI) x then false
            else
              List.all (fn (q, _) =>
                fpAlgPow (p, mulFn, oneV, x, IntInf.quot (qMinus1, q)) <> oneV) facs
          (* Deterministic enumeration of candidates over F_p^dim *)
          val basisVecs = Vector.tabulate (dim, fn i =>
            Vector.tabulate (dim, fn j => if i = j then oneI else zeroI))
          fun isZeroVec v = Vector.all (fn c => IntInf.mod (c, p) = zeroI) v
          fun scaleAdd (c : IntInf.int, u : IntInf.int vector, v : IntInf.int vector) =
            Vector.tabulate (dim, fn i => IntInf.mod (IntInf.+ (IntInf.* (c, Vector.sub (u, i)), Vector.sub (v, i)), p))
          (* Build an element of order q^e for each prime power q^e || (p^dim - 1) and multiply *)
          fun elemOfPrimePowerOrder (q : IntInf.int, e : int) : IntInf.int vector =
            let
              val qe = powInf (q, e)
              val cofac = IntInf.quot (qMinus1, qe)
              val qePrev = IntInf.quot (qe, q)
              fun testCand (x : IntInf.int vector) : IntInf.int vector option =
                if isZeroVec x then NONE
                else
                  let val y = fpAlgPow (p, mulFn, oneV, x, cofac) in
                    if fpAlgPow (p, mulFn, oneV, y, qePrev) <> oneV then SOME y else NONE
                  end
              fun trySeed (seed : int) : IntInf.int vector =
                let
                  (* Deterministic pseudo-random / mixed-radix vector from seed *)
                  fun build (idx, rem, acc) =
                    if idx >= dim then acc
                    else
                      let
                        val coeff = IntInf.mod (IntInf.fromInt (rem + 1 + idx * 7), p)
                        val v = Vector.sub (basisVecs, idx)
                      in
                        build (idx + 1, (rem * 1103515245 + 12345) mod 2147483647,
                               scaleAdd (coeff, v, acc))
                      end
                  val cand =
                    if seed < dim then Vector.sub (basisVecs, seed)
                    else if seed < dim + 20 then
                      scaleAdd (IntInf.fromInt (seed - dim + 1), oneV, Vector.sub (basisVecs, seed mod dim))
                    else build (0, seed, Vector.tabulate (dim, fn _ => zeroI))
                in
                  case testCand cand of
                    SOME y => y
                  | NONE => trySeed (seed + 1)
                end
            in
              trySeed 0
            end
          val candidate = List.foldl (fn ((q, e), acc) =>
            mulFn (acc, elemOfPrimePowerOrder (q, e))) oneV facs
        in
          if isPrim candidate then candidate
          else
            MathError.raiseError (MathError.Domain, "Montes.findFieldPrimRoot",
              "failed to find primitive root of finite field factor")
        end
    end

  fun splitEtaleFpAlgebraWithIdems (p : IntInf.int, dim : int,
                                    mulFn : IntInf.int vector * IntInf.int vector -> IntInf.int vector,
                                    oneV : IntInf.int vector)
        : (IntInf.int vector * IntInf.int vector) list =
    (* Returns (primitiveIdempotent, unitGen) pairs for etale F_p-algebra A_0 = prod F_{p^{d_j}} *)
    let
      val fpCtx = fpFieldCtx p
      fun splitSub (basis : IntInf.int vector vector, subOne : IntInf.int vector)
            : (IntInf.int vector * IntInf.int vector) list =
        let
          val d = Vector.length basis
        in
          if d = 0 then []
          else
            let
              fun toSubCoords (v : IntInf.int vector) : IntInf.int vector =
                case MatCtx.inverseImage fpCtx (basis, Vector.fromList [v]) of
                  SOME sol => Vector.sub (sol, 0)
                | NONE => MathError.raiseError (MathError.Domain, "Montes.splitSub",
                            "element outside subalgebra")
              fun fromSubCoords (cs : IntInf.int vector) : IntInf.int vector =
                matVecMulFp (p, cs, basis)
              fun subMul (a : IntInf.int vector, b : IntInf.int vector) : IntInf.int vector =
                toSubCoords (mulFn (fromSubCoords a, fromSubCoords b))
              val subOneC = toSubCoords subOne
              val frobMinusId = Vector.tabulate (d, fn i =>
                let
                  val ei = Vector.tabulate (d, fn j => if i = j then oneI else zeroI)
                  val eiP = fpAlgPow (p, subMul, subOneC, ei, p)
                in
                  Vector.tabulate (d, fn j =>
                    IntInf.mod (IntInf.- (Vector.sub (eiP, j), Vector.sub (ei, j)), p))
                end)
              val kerE = MatCtx.ker fpCtx frobMinusId
              val t = Vector.length kerE
            in
              if t <= 1 then
                let
                  val primC = findFieldPrimRoot (p, d, subMul, subOneC)
                  val primFull = fromSubCoords primC
                  val unitFull = Vector.tabulate (dim, fn i =>
                    IntInf.mod (IntInf.+ (Vector.sub (primFull, i),
                      IntInf.- (Vector.sub (oneV, i), Vector.sub (subOne, i))), p))
                in
                  [(subOne, unitFull)]
                end
              else
                let
                  fun isScalar (v : IntInf.int vector) : bool =
                    case MatCtx.inverseImage fpCtx (Vector.fromList [subOneC], Vector.fromList [v]) of
                      SOME _ => true
                    | NONE => false
                  fun findNonScalar i =
                    if i >= t then
                      MathError.raiseError (MathError.Domain, "Montes.splitSub",
                        "expected non-scalar element in Frobenius fixed subalgebra")
                    else
                      let val v = Vector.sub (kerE, i) in
                        if isScalar v then findNonScalar (i + 1) else v
                      end
                  val v = findNonScalar 0
                  val mv = Vector.tabulate (d, fn i =>
                    let val ei = Vector.tabulate (d, fn j => if i = j then oneI else zeroI) in
                      subMul (ei, v)
                    end)
                  val mp = MatCtx.minPoly fpCtx mv
                  val ffP = FiniteField.init (p, 1)
                  val mpFF = Vector.map (fn c => FiniteField.ofInt (ffP, c)) mp
                  val roots = PolyCtx.rootsFiniteField (FiniteField.finiteFieldCtx ffP) mpFF
                  val c0 =
                    case roots of
                      (r, _) :: _ =>
                        let val cs = FiniteField.toCoeffs (ffP, r) in
                          if Vector.length cs = 0 then zeroI else Vector.sub (cs, 0)
                        end
                    | [] => MathError.raiseError (MathError.Domain, "Montes.splitSub",
                              "split element minimal polynomial has no F_p root")
                  val mShift = Vector.tabulate (d, fn i =>
                    Vector.tabulate (d, fn j =>
                      let val entry = Vector.sub (Vector.sub (mv, i), j) in
                        if i = j then IntInf.mod (IntInf.- (entry, c0), p) else entry
                      end))
                  val kBasC = MatCtx.ker fpCtx mShift
                  val iBasC = MatCtx.image fpCtx mShift
                  val kBas = Vector.map fromSubCoords kBasC
                  val iBas = Vector.map fromSubCoords iBasC
                  val combined = Vector.concat [kBas, iBas]
                  val solOne =
                    case MatCtx.inverseImage fpCtx (combined, Vector.fromList [subOne]) of
                      SOME s => Vector.sub (s, 0)
                    | NONE => MathError.raiseError (MathError.Singular, "Montes.splitSub",
                                "direct sum decomposition of identity failed")
                  val dk = Vector.length kBas
                  val e1 = matVecMulFp (p, Vector.tabulate (dk, fn i => Vector.sub (solOne, i)), kBas)
                  val e2 = Vector.tabulate (dim, fn i =>
                    IntInf.mod (IntInf.- (Vector.sub (subOne, i), Vector.sub (e1, i)), p))
                in
                  splitSub (kBas, e1) @ splitSub (iBas, e2)
                end
            end
        end
      val fullBasis = Vector.tabulate (dim, fn i =>
        Vector.tabulate (dim, fn j => if i = j then oneI else zeroI))
    in
      splitSub (fullBasis, oneV)
    end

  fun orderModIdealUnitsAndPrimesAtPrime (ord : order, p : IntInf.int, ipIdl : ord_ideal)
        : Nf.elt list * ord_ideal list =
    (* Returns (generators of (O / ipIdl)^*, maximal ideals of O containing ipIdl) *)
    let
      val k = #nf ord
      val n = #deg ord
      val oIdl = orderAsIdeal ord
      val oBas = ordIdealBasisElts oIdl
      val oMat = ratRowMatOfOrdIdeal oIdl
      fun toOCoords (x : Nf.elt) : IntInf.int vector =
        let
          val sol =
            case RatMat.solveOpt (oMat, RatMat.fromRows (Vector.fromList [Nf.toCoords x])) of
              SOME s => Vector.sub (RatMat.toRows s, 0)
            | NONE => MathError.raiseError (MathError.Domain, "Montes.toOCoords", "element not in O")
        in
          Vector.map (fn c => R.num c) sol
        end
      fun fromOCoords (cs : IntInf.int vector) : Nf.elt =
        let
          fun go (i, acc) =
            if i >= n then acc
            else
              let val ci = Vector.sub (cs, i) in
                if ci = zeroI then go (i + 1, acc)
                else
                  let
                    val term = Nf.eltMul (k, Nf.algToBasis (k, RatPoly.const (R.fromIntInf ci)),
                                          Vector.sub (oBas, i))
                  in
                    go (i + 1, Nf.eltAdd (k, acc, term))
                  end
              end
        in
          go (0, Nf.zero k)
        end
      val pOIdl = ordIdealFromGens (ord, [Nf.algToBasis (k, RatPoly.const (R.fromIntInf p))])
      val modPIdl = ordIdealAdd (ord, ipIdl, pOIdl)
      val ipRowsInO = Vector.map toOCoords (ordIdealBasisElts modPIdl)
      val fpCtx = fpFieldCtx p
      val ech = MatCtx.echelonForm fpCtx ipRowsInO
      val pivs = #pivots ech
      val pivSet = List.tabulate (Vector.length pivs, fn i => Vector.sub (pivs, i))
      val freeCols = List.filter (fn j => not (List.exists (fn pv => pv = j) pivSet))
        (List.tabulate (n, fn j => j))
      val dBar = List.length freeCols
    in
      if dBar = 0 then ([], [])
      else
        let
          val freeVec = Vector.fromList freeCols
          val echMat = #echelon ech
          val rkEch = #rank ech
          fun reduceToBar (oCoords : IntInf.int vector) : IntInf.int vector =
            let
              val arr = Array.tabulate (n, fn i => IntInf.mod (Vector.sub (oCoords, i), p))
              fun elim r =
                if r >= rkEch then ()
                else
                  let
                    val pv = Vector.sub (pivs, r)
                    val c = Array.sub (arr, pv)
                  in
                    if c <> zeroI then
                      let
                        val row = Vector.sub (echMat, r)
                        fun subJ j =
                          if j >= n then ()
                          else
                            (Array.update (arr, j, IntInf.mod (IntInf.- (Array.sub (arr, j),
                               IntInf.* (c, Vector.sub (row, j))), p));
                             subJ (j + 1))
                      in
                        subJ 0
                      end
                    else ();
                    elim (r + 1)
                  end
              val () = elim 0
            in
              Vector.tabulate (dBar, fn i => Array.sub (arr, Vector.sub (freeVec, i)))
            end
          fun liftFromBar (vBar : IntInf.int vector) : Nf.elt =
            let
              val arr = Array.array (n, zeroI)
              val () = Vector.appi (fn (i, c) => Array.update (arr, Vector.sub (freeVec, i), c)) vBar
            in
              fromOCoords (Vector.tabulate (n, fn i => Array.sub (arr, i)))
            end
          fun mulBar (u : IntInf.int vector, v : IntInf.int vector) : IntInf.int vector =
            reduceToBar (toOCoords (Nf.eltMul (k, liftFromBar u, liftFromBar v)))
          val oneBar = reduceToBar (toOCoords (Nf.one k))
          val pPowM =
            let
              fun findPow (cur : IntInf.int) =
                if IntInf.>= (cur, IntInf.fromInt dBar) then cur
                else findPow (IntInf.* (cur, p))
            in
              findPow p
            end
          val frobM = Vector.tabulate (dBar, fn i =>
            let val ei = Vector.tabulate (dBar, fn j => if i = j then oneI else zeroI) in
              fpAlgPow (p, mulBar, oneBar, ei, pPowM)
            end)
          val jBar = MatCtx.ker fpCtx frobM
          val jBarDim = Vector.length jBar
          val echJ = MatCtx.echelonForm fpCtx jBar
          val jPivs = #pivots echJ
          val jPivList = List.tabulate (Vector.length jPivs, fn i => Vector.sub (jPivs, i))
          val etCols = List.filter (fn j => not (List.exists (fn pv => pv = j) jPivList))
            (List.tabulate (dBar, fn j => j))
          val dEt = List.length etCols
          val etVec = Vector.fromList etCols
          val echJMat = #echelon echJ
          val rkJ = #rank echJ
          fun projToEt (vBar : IntInf.int vector) : IntInf.int vector =
            let
              val arr = Array.tabulate (dBar, fn i => IntInf.mod (Vector.sub (vBar, i), p))
              fun elim r =
                if r >= rkJ then ()
                else
                  let
                    val pv = Vector.sub (jPivs, r)
                    val c = Array.sub (arr, pv)
                  in
                    if c <> zeroI then
                      let
                        val row = Vector.sub (echJMat, r)
                        fun subJ j =
                          if j >= dBar then ()
                          else
                            (Array.update (arr, j, IntInf.mod (IntInf.- (Array.sub (arr, j),
                               IntInf.* (c, Vector.sub (row, j))), p));
                             subJ (j + 1))
                      in
                        subJ 0
                      end
                    else ();
                    elim (r + 1)
                  end
              val () = elim 0
            in
              Vector.tabulate (dEt, fn i => Array.sub (arr, Vector.sub (etVec, i)))
            end
          fun liftEtToBar (vEt : IntInf.int vector) : IntInf.int vector =
            let
              val arr = Array.array (dBar, zeroI)
              val () = Vector.appi (fn (i, c) => Array.update (arr, Vector.sub (etVec, i), c)) vEt
            in
              Vector.tabulate (dBar, fn i => Array.sub (arr, i))
            end
          fun mulEt (u : IntInf.int vector, v : IntInf.int vector) : IntInf.int vector =
            projToEt (mulBar (liftEtToBar u, liftEtToBar v))
          val oneEt = projToEt oneBar
          val idemUnits = splitEtaleFpAlgebraWithIdems (p, dEt, mulEt, oneEt)
          val semisimpleUnits = List.map (fn (_, u) => liftFromBar (liftEtToBar u)) idemUnits

          val jBarLifts = List.tabulate (jBarDim, fn i => liftFromBar (Vector.sub (jBar, i)))
          val jO =
            if List.null jBarLifts then modPIdl
            else ordIdealAdd (ord, modPIdl, ordIdealFromGens (ord, jBarLifts))

          (* Maximal ideal for each primitive idempotent e_j: jO + (1 - e_j) * O *)
          val maxIdeals = List.map (fn (eEt, _) =>
            let
              val compEt = Vector.tabulate (dEt, fn i =>
                IntInf.mod (IntInf.- (Vector.sub (oneEt, i), Vector.sub (eEt, i)), p))
              val compElt = liftFromBar (liftEtToBar compEt)
            in
              if Vector.all (fn c => c = zeroI) compEt then jO
              else ordIdealAdd (ord, jO, ordIdealFromGens (ord, [compElt]))
            end) idemUnits

          fun collectOneUnits (curJ : ord_ideal, acc : Nf.elt list, step : int) : Nf.elt list =
            if step > 200 orelse ordIdealEqual (curJ, ipIdl) then acc
            else
              let
                val bas = ordIdealBasisElts curJ
                val oneK = Nf.one k
                val newGens = List.tabulate (Vector.length bas, fn i =>
                  Nf.eltAdd (k, oneK, Vector.sub (bas, i)))
                val nextJ = ordIdealAdd (ord, ordIdealMul (ord, curJ, jO), ipIdl)
              in
                collectOneUnits (nextJ, newGens @ acc, step + 1)
              end
          val oneUnits = collectOneUnits (jO, [], 0)
        in
          (semisimpleUnits @ oneUnits, maxIdeals)
        end
    end

  fun orderModConductorUnitsAndPrimes (ord : order, fMax : Ideal.t)
        : Nf.elt list * ord_ideal list =
    let
      val k = #nf ord
      val fFacs = Ideal.factor (k, fMax)
      fun groupByP ([], acc) = List.rev acc
        | groupByP ((pr, e) :: rest, acc) =
            let
              val p = #p pr
              val (same, other) = List.partition (fn (q, _) => #p q = p) rest
            in
              groupByP (other, (p, (pr, e) :: same) :: acc)
            end
      val pGroups = groupByP (fFacs, [])
      val pComps = List.map (fn (p, prs) =>
        let
          val fpMax = List.foldl (fn ((pr, e), acc) =>
            Ideal.mul (k, acc, Ideal.pow (k, Ideal.fromPrime (k, pr), IntInf.fromInt e)))
            (Ideal.fromInt (k, oneI)) prs
          val fpOrd = ordIdealIntersect (ord, orderAsIdeal ord, ordIdealFromMax (ord, fpMax))
          val expZ = R.num (Ideal.down (k, fpMax))
        in
          (p, fpOrd, expZ)
        end) pGroups
      val totalExpZ = List.foldl (fn ((_, _, e), acc) => IntInf.* (acc, e)) oneI pComps
      val res = List.map (fn (p, fpOrd, expP) =>
        let
          val (localGens, localPrimes) = orderModIdealUnitsAndPrimesAtPrime (ord, p, fpOrd)
          val otherExp = IntInf.quot (totalExpZ, expP)
          val liftedGens =
            if otherExp = oneI then localGens
            else
              let
                val {u = r, v = s, ...} = FactorInt.gcdExt (expP, otherExp)
                val sM = Nf.algToBasis (k, RatPoly.const (R.fromIntInf (IntInf.* (s, otherExp))))
                val rP = Nf.algToBasis (k, RatPoly.const (R.fromIntInf (IntInf.* (r, expP))))
              in
                List.map (fn u => Nf.eltAdd (k, Nf.eltMul (k, sM, u), rP)) localGens
              end
        in
          (liftedGens, localPrimes)
        end) pComps
    in
      (List.concat (List.map #1 res), List.concat (List.map #2 res))
    end

  fun picardGroup (bnf : Bnf.t, ord : order) : picard_data =
    let
      val k = Bnf.nf bnf
      val () =
        if Nf.pol k <> Nf.pol (#nf ord) then
          MathError.raiseError (MathError.RingMismatch, "Montes.picardGroup",
            "order does not belong to the given Bnf number field")
        else ()
      val oIdl = orderAsIdeal ord
      val {ordIdeal = fOrd, maxIdeal = fMax} = conductor ord
    in
      if isMaximalOrder ord then
        let
          val {group = clGrp, gens = clGens} = Bnf.classGroup bnf
          val ordGens = List.map (fn g => ordIdealFromMax (ord, g)) clGens
          fun clMap (idl : ord_ideal) : AbelianGroup.elt =
            let
              val {classCoords, ...} = Bnf.isPrincipal (bnf, ordIdealToMaxIdeal (k, idl))
            in
              AbelianGroup.fromCoords (clGrp, Vector.fromList classCoords)
            end
          fun isPrinc (idl : ord_ideal) : Nf.elt option =
            #generator (Bnf.isPrincipal (bnf, ordIdealToMaxIdeal (k, idl)))
        in
          {order = ord, group = clGrp, gens = ordGens, classMap = clMap, isPrincipal = isPrinc}
        end
      else
        let
          val (r1, _) = Nf.sign k
          val archMask = Vector.tabulate (r1, fn _ => false)
          val bid = Ideal.star (k, (fMax, archMask))
          val gGrp = Ideal.bidGroup bid
          val gInvs = AbelianGroup.invariants gGrp
          val gGens = Ideal.bidGens bid
          val s = List.length gInvs

          val {group = clGrp, gens = clGens} = Bnf.classGroup bnf
          val clInvs = AbelianGroup.invariants clGrp
          val t = List.length clInvs

          (* Replace Cl(O_K) generators by coprime integral ideals A'_j *)
          val clGensCop = List.map (fn a =>
            let val beta = Ideal.coprime (k, a, fMax) in
              Ideal.mul (k, Ideal.hnf (k, [beta]), a)
            end) clGens
          val clOrdGens = List.map (fn a' =>
            ordIdealIntersect (ord, ordIdealFromMax (ord, a'), oIdl)) clGensCop
          val clPowers = ListPair.map (fn (a', c) =>
            case #generator (Bnf.isPrincipal (bnf, Ideal.pow (k, a', c))) of
              SOME alpha => alpha
            | NONE => MathError.raiseError (MathError.Domain, "Montes.picardGroup",
                        "class group generator power must be principal")) (clGensCop, clInvs)

          val gOrdGens = List.map (fn g =>
            ordIdealIntersect (ord, ordIdealFromMax (ord, Ideal.hnf (k, [g])), oIdl)) gGens

          val numGen = s + t
          val unitGensK = #2 (Bnf.torsionUnit bnf) :: Bnf.fundUnits bnf
          val (unitGensO, condMaxPrimes) = orderModConductorUnitsAndPrimes (ord, fMax)

          fun padRight (xs : IntInf.int list, total : int) : IntInf.int vector =
            let val v = Vector.fromList xs in
              Vector.tabulate (total, fn i => if i < Vector.length v then Vector.sub (v, i) else zeroI)
            end

          val relBid = List.tabulate (s, fn i =>
            Vector.tabulate (numGen, fn j => if i = j then List.nth (gInvs, i) else zeroI))
          val relUnitsK = List.map (fn u => padRight (Ideal.log (k, u, bid), numGen)) unitGensK
          val relUnitsO = List.map (fn u => padRight (Ideal.log (k, u, bid), numGen)) unitGensO
          val relCl = List.tabulate (t, fn j =>
            let
              val alphaJ = List.nth (clPowers, j)
              val logA = Vector.fromList (Ideal.log (k, alphaJ, bid))
              val cj = List.nth (clInvs, j)
            in
              Vector.tabulate (numGen, fn i =>
                if i < s then IntInf.~ (Vector.sub (logA, i))
                else if i = s + j then cj
                else zeroI)
            end)
          val allRels = Vector.fromList (relBid @ relUnitsK @ relUnitsO @ relCl)

          val {group = picGrp, project, lift} = AbelianGroup.fromRelations (numGen, allRels)
          val rawGensVec = Vector.fromList (gOrdGens @ clOrdGens)

          fun powOrdIdl (idl : ord_ideal, e : IntInf.int) : ord_ideal =
            let
              fun posPow (base : ord_ideal, exp : IntInf.int, acc : ord_ideal) =
                if IntInf.<= (exp, zeroI) then acc
                else
                  let
                    val acc' = if IntInf.andb (exp, oneI) <> zeroI then ordIdealMul (ord, acc, base) else acc
                    val half = IntInf.~>> (exp, 0w1)
                  in
                    if IntInf.<= (half, zeroI) then acc'
                    else posPow (ordIdealMul (ord, base, base), half, acc')
                  end
            in
              if e = zeroI then oIdl
              else if IntInf.> (e, zeroI) then posPow (idl, e, oIdl)
              else posPow (colonIdeal (ord, oIdl, idl), IntInf.~ e, oIdl)
            end

          fun evalRawProd (exps : IntInf.int vector) : ord_ideal =
            let
              fun go (i, acc) =
                if i >= numGen then acc
                else
                  let val e = Vector.sub (exps, i) in
                    if e = zeroI then go (i + 1, acc)
                    else go (i + 1, ordIdealMul (ord, acc, powOrdIdl (Vector.sub (rawGensVec, i), e)))
                  end
            in
              go (0, oIdl)
            end

          val picInvs = AbelianGroup.invariants picGrp
          val kPic = List.length picInvs
          val picGens = List.tabulate (kPic, fn j =>
            let
              val eUnit = AbelianGroup.fromCoords (picGrp,
                Vector.tabulate (kPic, fn i => if i = j then oneI else zeroI))
              val lifted = lift eUnit
            in
              evalRawProd lifted
            end)

          (* Find gamma in I^-1 = (O : I) making gamma * I <= O integral and coprime to fOrd *)
          fun makeCoprime (idl : ord_ideal) : Nf.elt * ord_ideal =
            let
              val isSubO = ordIdealEqual (ordIdealAdd (ord, idl, oIdl), oIdl)
            in
              if isSubO andalso ordIdealEqual (ordIdealAdd (ord, idl, fOrd), oIdl) then
                (Nf.one k, idl)
              else
                let
                  val invI = colonIdeal (ord, oIdl, idl)
                  val invBas = ordIdealBasisElts invI
                  val invList = List.tabulate (Vector.length invBas, fn i => Vector.sub (invBas, i))
                  fun isGoodGamma (g : Nf.elt) : ord_ideal option =
                    if Vector.all R.isZero (Nf.toCoords g) then NONE
                    else
                      let val sc = ordIdealMul (ord, ordIdealFromGens (ord, [g]), idl) in
                        if ordIdealEqual (ordIdealAdd (ord, sc, fOrd), oIdl) then SOME sc
                        else NONE
                      end
                  fun tryList [] = NONE
                    | tryList (g :: gs) =
                        (case isGoodGamma g of
                           SOME sc => SOME (g, sc)
                         | NONE => tryList gs)
                in
                  case tryList invList of
                    SOME res => res
                  | NONE =>
                      (* Exact prime-avoidance CRT across maximal ideals of O dividing f *)
                      let
                        val mPrimes = List.length condMaxPrimes
                        val prVec = Vector.fromList condMaxPrimes
                        fun buildTerm (idx : int) : Nf.elt =
                          let
                            val pK = Vector.sub (prVec, idx)
                            (* Find basis element b in invI with b * idl not <= pK *)
                            val bK =
                              case List.find (fn b =>
                                     not (ordIdealEqual (ordIdealAdd (ord,
                                       ordIdealMul (ord, ordIdealFromGens (ord, [b]), idl), pK), pK))) invList of
                                SOME b => b
                              | NONE => MathError.raiseError (MathError.Domain, "Montes.makeCoprime",
                                          "invertible ideal failed local surjectivity")
                            (* Find eK in (cap_{l <> idx} p_l) \ pK *)
                            val otherInter =
                              let
                                fun go (l, acc) =
                                  if l >= mPrimes then acc
                                  else if l = idx then go (l + 1, acc)
                                  else go (l + 1, ordIdealIntersect (ord, acc, Vector.sub (prVec, l)))
                              in
                                go (0, oIdl)
                              end
                            val oBasInter = ordIdealBasisElts otherInter
                            val oList = List.tabulate (Vector.length oBasInter, fn i => Vector.sub (oBasInter, i))
                            val eK =
                              case List.find (fn e => not (ordIdealContains (pK, e))) oList of
                                SOME e => e
                              | NONE => MathError.raiseError (MathError.Domain, "Montes.makeCoprime",
                                          "comaximal prime ideals CRT element missing")
                          in
                            Nf.eltMul (k, eK, bK)
                          end
                        val gamma =
                          let
                            fun sumTerms (i, acc) =
                              if i >= mPrimes then acc
                              else sumTerms (i + 1, Nf.eltAdd (k, acc, buildTerm i))
                          in
                            sumTerms (0, Nf.zero k)
                          end
                        val scaled = ordIdealMul (ord, ordIdealFromGens (ord, [gamma]), idl)
                      in
                        (gamma, scaled)
                      end
                end
            end

          fun rawCoordsOfInvertible (idl : ord_ideal) : Nf.elt * IntInf.int vector * Nf.elt =
            let
              val (gamma, iCop) = makeCoprime idl
              val extMax = ordIdealToMaxIdeal (k, iCop)
              val {classCoords, generator} = Bnf.isPrincipal (bnf, extMax)
              (* extMax = prod (clGens_j)^e_j * principal; express using clGensCop *)
              val prodCop = List.foldl (fn ((a', e), acc) =>
                Ideal.mul (k, acc, Ideal.pow (k, a', e))) (Ideal.fromInt (k, oneI))
                (ListPair.zip (clGensCop, classCoords))
              val quotMax = Ideal.divI (k, extMax, prodCop)
              val beta =
                case #generator (Bnf.isPrincipal (bnf, quotMax)) of
                  SOME b => b
                | NONE =>
                    (case generator of
                       SOME b => b
                     | NONE => MathError.raiseError (MathError.Domain, "Montes.picardGroup",
                                 "failed to express ideal quotient as principal in O_K"))
              val logBeta = Ideal.log (k, beta, bid)
              val rawVec = Vector.fromList (logBeta @ classCoords)
            in
              (gamma, rawVec, beta)
            end

          fun classMapFn (idl : ord_ideal) : AbelianGroup.elt =
            let
              val () =
                if not (isInvertibleIdeal (ord, idl)) then
                  MathError.raiseError (MathError.Domain, "Montes.picardGroup.classMap",
                    "ideal is not invertible in order")
                else ()
              val (_, rawVec, _) = rawCoordsOfInvertible idl
            in
              project rawVec
            end

          (* Principal test returning explicit alpha in K^* with alpha * O = idl *)
          fun isPrincipalFn (idl : ord_ideal) : Nf.elt option =
            if not (isInvertibleIdeal (ord, idl)) then NONE
            else
              let
                val (gamma, rawVec, beta) = rawCoordsOfInvertible idl
                val cls = project rawVec
              in
                if cls <> AbelianGroup.zero picGrp then NONE
                else
                  (* Class is trivial in Pic(O) -> also trivial in Cl(O_K), so extMax = beta * O_K *)
                  (* Solve log_G(u_K) * x + log_G(u_O) * y = log_G(beta) (mod d_i) for unit u_K in O_K^* *)
                  let
                    val logB = Vector.fromList (Ideal.log (k, beta, bid))
                    val nUK = List.length unitGensK
                    val nUO = List.length unitGensO
                    val nCols = s + nUK + nUO
                    (* Solve v * M = logB where rows of M are [diag(gInvs); log(unitGensK); log(unitGensO)] *)
                    val mMat = IntMat.fromRows (Vector.fromList (
                      List.tabulate (s, fn i =>
                        Vector.tabulate (s, fn j => if i = j then List.nth (gInvs, i) else zeroI))
                      @ List.map (fn u => Vector.fromList (Ideal.log (k, u, bid))) unitGensK
                      @ List.map (fn u => Vector.fromList (Ideal.log (k, u, bid))) unitGensO))
                    (* Left integer solve: x * mMat = logB -> rightKer of [mMat^T | -logB^T] *)
                    val aug = IntMat.tabulate (s, nCols + 1, fn (i, j) =>
                      if j < nCols then IntMat.sub (mMat, j, i)
                      else IntInf.~ (Vector.sub (logB, i)))
                    val ker = IntMat.rightKerInt aug
                    val kc = IntMat.cols ker
                    val lastRow = Vector.tabulate (kc, fn j => IntMat.sub (ker, nCols, j))
                    val {h = hLast, u = uLast} = IntMat.colHnfWithTransform (IntMat.fromRows (Vector.fromList [lastRow]))
                    val solOpt =
                      if IntMat.cols hLast = 0 then NONE
                      else
                        let val gLast = IntMat.sub (hLast, 0, IntMat.cols hLast - 1) in
                          if gLast <> oneI andalso gLast <> IntInf.~ oneI then NONE
                          else
                            let
                              val sign = if gLast = oneI then oneI else IntInf.~ oneI
                              val fullSol = IntMat.mul (ker, uLast)
                              val colIdx = IntMat.cols hLast - 1
                            in
                              SOME (Vector.tabulate (nCols, fn i =>
                                IntInf.* (sign, IntMat.sub (fullSol, i, colIdx))))
                            end
                        end
                  in
                    case solOpt of
                      NONE => NONE
                    | SOME sol =>
                        let
                          val uK = List.foldl (fn ((idx, u), acc) =>
                            let val e = Vector.sub (sol, s + idx) in
                              if e = zeroI then acc
                              else Nf.eltMul (k, acc, Nf.eltPow (k, u, e))
                            end) (Nf.one k) (ListPair.zip (List.tabulate (nUK, fn i => i), unitGensK))
                          (* beta * uK^-1 lies in O^* mod f, so beta * uK^-1 generates gamma * idl in O! *)
                          val genCop = Nf.eltDiv (k, beta, uK)
                          val alpha = Nf.eltDiv (k, genCop, gamma)
                        in
                          if ordIdealEqual (ordIdealFromGens (ord, [alpha]), idl) then SOME alpha
                          else NONE
                        end
                  end
              end
        in
          {
            order = ord,
            group = picGrp,
            gens = picGens,
            classMap = classMapFn,
            isPrincipal = isPrincipalFn
          }
        end
    end
end
