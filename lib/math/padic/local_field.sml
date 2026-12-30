(* General finite extensions `L / Q_p` defined by arbitrary irreducible
   polynomials, decomposed into maximal unramified plus totally ramified
   Eisenstein towers via Round-2 `p`-maximal orders and Hensel lifting, with
   ramification filtrations (lower/upper numbering, Herbrand `phi`/`psi`),
   automorphism groups, subfields, Krasner isomorphism testing, and number
   field completions.

   Implements: LOCAL_FIELD *)

structure LocalField :> LOCAL_FIELD =
struct
  type elt = PadicExt.elt

  type field = {
    p : IntInf.int,
    qp : Padic.field,
    defPoly : RatPoly.t,
    tower : PadicExt.ext,
    genTower : PadicExt.elt,
    discVal : int,
    diffVal : int,
    intBasisPolys : RatPoly.t vector,
    intBasisElts : PadicExt.elt vector
  }

  type auto = {
    tower : PadicExt.ext,
    frobK : int,
    tImg : PadicExt.elt,
    piImg : PadicExt.elt,
    genImg : PadicExt.elt
  }

  type auto_group = {
    order : int,
    isGalois : bool,
    elements : auto vector,
    mulTable : int vector vector,
    permGens : Perm.t list,
    permElements : Perm.t vector
  }

  type ram_step = {
    lowerIndex : int,
    upperIndex : Rational.t,
    subgroupIndices : int list,
    order : int
  }

  type ram_filtration = {
    isGalois : bool,
    ramIndex : int,
    inertiaDeg : int,
    inertiaIndices : int list,
    wildInertiaIndices : int list,
    lowerJumps : int list,
    upperJumps : Rational.t list,
    steps : ram_step list,
    conductorExpOpt : int option
  }

  type subfield_info = {
    subfield : field,
    degree : int,
    definingPoly : RatPoly.t,
    primitiveElt : elt,
    embedding : (elt, elt) MathMap.hom
  }

  type completion_info = {
    localField : field,
    factor : Padic.t PolyCtx.poly,
    ramIndex : int,
    inertiaDeg : int,
    embed : RatPoly.t -> elt
  }

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val twoI : IntInf.int = IntInf.fromInt 2

  (* ---- Small integer and modular matrix helpers ---- *)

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

  fun vpInt (n : IntInf.int, p : IntInf.int) : int =
    case MathBits.valuation (n, p) of
      NONE => 0
    | SOME (v, _) => v

  fun ceilDiv (a : int, b : int) : int =
    if a >= 0 then (a + b - 1) div b else a div b

  fun modePrec (mode : PadicExt.prec_mode) : int =
    case mode of
      PadicExt.FixedPrec n => n
    | PadicExt.FreePrec n => n

  fun fpFieldCtx (p : IntInf.int) : IntInf.int RingCtx.field_ctx =
    let
      fun norm x = IntInf.mod (x, p)
      fun invP x =
        let
          val a = norm x
          val {g, u, ...} = FactorInt.gcdExt (a, p)
        in
          if g <> oneI then
            MathError.raiseError (MathError.DivByZero, "LocalField.fpInv",
              "division by zero in F_p")
          else norm u
        end
      val rCtx : IntInf.int RingCtx.ring_ctx = {
        name = "F_" ^ IntInf.toString p,
        isCommutative = true,
        characteristic = p,
        zero = zeroI,
        one = oneI,
        isZero = fn x => norm x = zeroI,
        equal = fn (a, b) => norm (IntInf.- (a, b)) = zeroI,
        compare = fn (a, b) => IntInf.compare (norm a, norm b),
        toString = fn x => IntInf.toString (norm x),
        add = fn (a, b) => norm (IntInf.+ (a, b)),
        sub = fn (a, b) => norm (IntInf.- (a, b)),
        neg = fn a => norm (IntInf.~ a),
        mul = fn (a, b) => norm (IntInf.* (a, b)),
        fromInt = norm,
        invOpt = fn x => if norm x = zeroI then NONE else SOME (invP x)
      }
    in
      {
        ring = rCtx,
        inv = invP,
        divF = fn (a, b) => norm (IntInf.* (a, invP b)),
        fromRational = fn r => norm (IntInf.* (Rational.num r, invP (Rational.den r)))
      }
    end

  (* Matrix multiply mod m *)
  fun matMulMod (a : IntInf.int vector vector, b : IntInf.int vector vector, m : IntInf.int)
        : IntInf.int vector vector =
    let
      val rA = Vector.length a
      val cA = if rA = 0 then 0 else Vector.length (Vector.sub (a, 0))
      val cB = if Vector.length b = 0 then 0 else Vector.length (Vector.sub (b, 0))
    in
      Vector.tabulate (rA, fn i =>
        let val rowA = Vector.sub (a, i)
        in
          Vector.tabulate (cB, fn j =>
            let
              fun go (k, acc) =
                if k >= cA then acc
                else go (k + 1, IntInf.mod (IntInf.+ (acc,
                  IntInf.* (Vector.sub (rowA, k), Vector.sub (Vector.sub (b, k), j))), m))
            in
              go (0, zeroI)
            end)
        end)
    end

  fun vecMatMulMod (v : IntInf.int vector, mat : IntInf.int vector vector, m : IntInf.int)
        : IntInf.int vector =
    let
      val n = Vector.length v
      val c = if Vector.length mat = 0 then 0 else Vector.length (Vector.sub (mat, 0))
    in
      Vector.tabulate (c, fn j =>
        let
          fun go (i, acc) =
            if i >= n then acc
            else go (i + 1, IntInf.mod (IntInf.+ (acc,
              IntInf.* (Vector.sub (v, i), Vector.sub (Vector.sub (mat, i), j))), m))
        in
          go (0, zeroI)
        end)
    end

  (* Quadratic Hensel inversion of a matrix B invertible mod p to precision p^mExp *)
  fun matInvModPrimePow (p : IntInf.int, mExp : int, mat : IntInf.int vector vector)
        : IntInf.int vector vector =
    let
      val n = Vector.length mat
      val fCtx = fpFieldCtx p
      val matFp = Vector.map (fn row => Vector.map (fn c => IntInf.mod (c, p)) row) mat
      val inv0 =
        case MatCtx.invOpt fCtx matFp of
          SOME invM => invM
        | NONE =>
            MathError.raiseError (MathError.Singular, "LocalField.matInvModPrimePow",
              "matrix not invertible modulo p")
      fun lift (cur : IntInf.int vector vector, curExp : int) : IntInf.int vector vector =
        if curExp >= mExp then
          let val m = powInf (p, mExp)
          in Vector.map (fn row => Vector.map (fn c => IntInf.mod (c, m)) row) cur end
        else
          let
            val nextExp = Int.min (mExp, 2 * curExp)
            val mNext = powInf (p, nextExp)
            val bLoc = Vector.map (fn row => Vector.map (fn c => IntInf.mod (c, mNext)) row) mat
            val bx = matMulMod (bLoc, cur, mNext)
            val twoIminusBx = Vector.tabulate (n, fn i =>
              Vector.tabulate (n, fn j =>
                let val entry = Vector.sub (Vector.sub (bx, i), j)
                in
                  if i = j then IntInf.mod (IntInf.- (twoI, entry), mNext)
                  else IntInf.mod (IntInf.~ entry, mNext)
                end))
            val curNext = matMulMod (cur, twoIminusBx, mNext)
          in
            lift (curNext, nextExp)
          end
    in
      lift (inv0, 1)
    end

  (* ---- Dedekind-Zassenhaus Round-2 algorithm at a single prime p ---- *)

  fun mulPolyModMonicQ (a : Rational.t vector, b : Rational.t vector, fInt : IntPoly.t)
        : Rational.t vector =
    let
      val n = IntPoly.degree fInt
      val prod = Array.array (2 * n, Rational.zero)
      fun outer i =
        if i >= n then ()
        else
          let
            val ai = Vector.sub (a, i)
            fun inner j =
              if j >= n then ()
              else
                (Array.update (prod, i + j,
                   Rational.+ (Array.sub (prod, i + j), Rational.* (ai, Vector.sub (b, j))));
                 inner (j + 1))
          in
            if not (Rational.isZero ai) then inner 0 else ();
            outer (i + 1)
          end
      val () = outer 0
      fun red d =
        if d < n then ()
        else
          let val cd = Array.sub (prod, d)
          in
            if Rational.isZero cd then red (d - 1)
            else
              let
                val sh = d - n
                fun subJ j =
                  if j >= n then ()
                  else
                    (Array.update (prod, sh + j,
                       Rational.- (Array.sub (prod, sh + j),
                                   Rational.* (cd, Rational.fromIntInf (IntPoly.coeff (fInt, j)))));
                     subJ (j + 1))
              in
                subJ 0; Array.update (prod, d, Rational.zero); red (d - 1)
              end
          end
      val () = red (2 * n - 1)
    in
      Vector.tabulate (n, fn i => Array.sub (prod, i))
    end

  type p_order = {
    denom : IntInf.int,
    basis : IntMat.t,                         (* rows omega_i = (1/denom) * sum basis[i][j] theta^j *)
    mulMats : IntInf.int vector vector vector, (* mulMats[a] has row r = coords of omega_a * omega_r *)
    oneCoords : IntInf.int vector,            (* coords of 1 in O *)
    thetaCoords : IntInf.int vector,          (* coords of theta in O *)
    pRadical : IntMat.t                       (* n x n HNF matrix J of prime ideal P in O-coords *)
  }

  fun buildOrderData (fInt : IntPoly.t, denom : IntInf.int, basis : IntMat.t)
        : IntInf.int vector vector vector * IntInf.int vector * IntInf.int vector =
    let
      val n = IntPoly.degree fInt
      val invDen = Rational.make (oneI, denom)
      val basisQ = RatMat.scale (invDen, RatMat.fromIntMat basis)
      val basisInvQ = Option.valOf (RatMat.invOpt basisQ)
      fun toOrderCoords (v : Rational.t vector) : IntInf.int vector =
        let
          val rowM = RatMat.fromRows (Vector.fromList [v])
          val cMat = RatMat.mul (rowM, basisInvQ)
        in
          Vector.tabulate (n, fn j =>
            let val r = RatMat.sub (cMat, 0, j)
            in
              if Rational.den r = oneI then Rational.num r
              else IntInf.quot (Rational.num r, Rational.den r)
            end)
        end
      val omegaVecs = Vector.tabulate (n, fn i =>
        Vector.tabulate (n, fn j => Rational.make (IntMat.sub (basis, i, j), denom)))
      val mulMats = Vector.tabulate (n, fn a =>
        let val oa = Vector.sub (omegaVecs, a)
        in
          Vector.tabulate (n, fn r =>
            toOrderCoords (mulPolyModMonicQ (oa, Vector.sub (omegaVecs, r), fInt)))
        end)
      val oneQ = Vector.tabulate (n, fn j => if j = 0 then Rational.one else Rational.zero)
      val thetaQ =
        if n = 1 then Vector.fromList [Rational.fromIntInf (IntInf.~ (IntPoly.coeff (fInt, 0)))]
        else Vector.tabulate (n, fn j => if j = 1 then Rational.one else Rational.zero)
    in
      (mulMats, toOrderCoords oneQ, toOrderCoords thetaQ)
    end

  fun orderMulMod (mulMats : IntInf.int vector vector vector, m : IntInf.int,
                   a : IntInf.int vector, b : IntInf.int vector) : IntInf.int vector =
    let
      val n = Vector.length a
      val acc = Array.array (n, zeroI)
      fun outer i =
        if i >= n then ()
        else
          let
            val ai = IntInf.mod (Vector.sub (a, i), m)
          in
            if ai = zeroI then outer (i + 1)
            else
              let
                val mi = Vector.sub (mulMats, i)
                fun inner j =
                  if j >= n then ()
                  else
                    let
                      val bj = IntInf.mod (Vector.sub (b, j), m)
                    in
                      if bj = zeroI then inner (j + 1)
                      else
                        let
                          val ab = IntInf.mod (IntInf.* (ai, bj), m)
                          val row = Vector.sub (mi, j)
                          fun addK k =
                            if k >= n then ()
                            else
                              (Array.update (acc, k,
                                 IntInf.mod (IntInf.+ (Array.sub (acc, k),
                                                       IntInf.* (ab, Vector.sub (row, k))), m));
                               addK (k + 1))
                        in
                          addK 0;
                          inner (j + 1)
                        end
                    end
              in
                inner 0;
                outer (i + 1)
              end
          end
      val () = outer 0
    in
      Array.vector acc
    end

  fun orderPowMod (mulMats : IntInf.int vector vector vector, oneC : IntInf.int vector,
                   m : IntInf.int, a : IntInf.int vector, exp : IntInf.int) : IntInf.int vector =
    let
      fun go (base, e, acc) =
        if e <= zeroI then acc
        else
          let
            val acc' =
              if IntInf.andb (e, oneI) <> zeroI then orderMulMod (mulMats, m, acc, base)
              else acc
          in
            go (orderMulMod (mulMats, m, base, base), IntInf.~>> (e, 0w1), acc')
          end
    in
      go (Vector.map (fn c => IntInf.mod (c, m)) a, exp, Vector.map (fn c => IntInf.mod (c, m)) oneC)
    end

  fun topNRows (mat : IntMat.t, n : int) : IntMat.t =
    let
      val rows = IntMat.toRows mat
    in
      IntMat.fromRows (Vector.tabulate (n, fn i => Vector.sub (rows, i)))
    end

  fun computePMaximalOrder (p : IntInf.int, fInt : IntPoly.t) : p_order =
    let
      val n = IntPoly.degree fInt
      val fCtx = fpFieldCtx p
      (* Smallest power q = p^r >= n *)
      fun findQ cur = if IntInf.>= (cur, IntInf.fromInt n) then cur else findQ (IntInf.* (cur, p))
      val qPow = findQ p

      fun iterate (denom : IntInf.int, basis : IntMat.t) : p_order =
        let
          val (mulMats, oneC, thetaC) = buildOrderData (fInt, denom, basis)
          (* 1. p-radical I_p = ker(x |-> x^q mod p) + p*O *)
          val frobRows = Vector.tabulate (n, fn i =>
            let
              val ei = Vector.tabulate (n, fn j => if i = j then oneI else zeroI)
            in
              orderPowMod (mulMats, oneC, p, ei, qPow)
            end)
          val kerFrob = MatCtx.ker fCtx frobRows
          val pIdRows = List.tabulate (n, fn i =>
            Vector.tabulate (n, fn j => if i = j then p else zeroI))
          val radGenRows = Vector.foldr (op ::) pIdRows kerFrob
          val jMat = topNRows (IntMat.hnf (IntMat.fromRows (Vector.fromList radGenRows)), n)

          (* 2. Multiplier ring (I_p : I_p) *)
          val jQ = RatMat.fromIntMat jMat
          val jInvQ = Option.valOf (RatMat.invOpt jQ)
          (* Build n x n^2 matrix A over F_p where row a is flattened (J * M_a * J^{-1} mod p) *)
          val bigA = Vector.tabulate (n, fn a =>
            let
              val mA = RatMat.fromIntMat (IntMat.fromRows (Vector.sub (mulMats, a)))
              val nA = RatMat.mul (RatMat.mul (jQ, mA), jInvQ)
            in
              Vector.tabulate (n * n, fn idx =>
                let val r = RatMat.sub (nA, idx div n, idx mod n)
                in IntInf.mod (Rational.num r, p) end)
            end)
          val kerMult = MatCtx.ker fCtx bigA
        in
          if Vector.length kerMult = 0 then
            {
              denom = denom,
              basis = basis,
              mulMats = mulMats,
              oneCoords = oneC,
              thetaCoords = thetaC,
              pRadical = jMat
            }
          else
            let
              val extRows = Vector.foldr (op ::) pIdRows kerMult
              val uMat = IntMat.fromRows (Vector.fromList extRows)
              val rawBasis = topNRows (IntMat.hnf (IntMat.mul (uMat, basis)), n)
              val newDenom = IntInf.* (p, denom)
              (* Strip common factors of p from rawBasis and newDenom *)
              fun stripP (d : IntInf.int, m : IntMat.t) : IntInf.int * IntMat.t =
                if IntInf.rem (d, p) <> zeroI then (d, m)
                else
                  let
                    val rows = IntMat.toRows m
                    val allDiv = Vector.all (fn row =>
                      Vector.all (fn c => IntInf.rem (c, p) = zeroI) row) rows
                  in
                    if not allDiv then (d, m)
                    else
                      let
                        val mDiv = IntMat.fromRows (Vector.map (fn row =>
                          Vector.map (fn c => IntInf.quot (c, p)) row) rows)
                      in
                        stripP (IntInf.quot (d, p), mDiv)
                      end
                  end
              val (dClean, bClean) = stripP (newDenom, rawBasis)
            in
              iterate (dClean, bClean)
            end
        end
    in
      iterate (oneI, IntMat.identity n)
    end

  (* ---- Building canonical PadicExt tower from Round-2 p-maximal order ---- *)

  fun buildLocalFieldFromIntPoly (p : IntInf.int, fOrigQ : RatPoly.t, fInt : IntPoly.t,
                                  scaleD : IntInf.int, mode : PadicExt.prec_mode) : field =
    let
      val qp = Padic.makeField p
      val n = IntPoly.degree fInt
      val () =
        if n < 1 then
          MathError.raiseError (MathError.Domain, "LocalField.fromIntPoly",
            "defining polynomial degree must be >= 1")
        else ()
      val fCtx = fpFieldCtx p
      val ord = computePMaximalOrder (p, fInt)
      val mulMats = #mulMats ord
      val oneC = #oneCoords ord
      val thetaC = #thetaCoords ord
      val jMat = #pRadical ord
      val detJ = IntInf.abs (IntMat.det jMat)
      val f = vpInt (detJ, p)
      val e = n div f
      val indexVP = n * vpInt (#denom ord, p) - vpInt (IntInf.abs (IntMat.det (#basis ord)), p)
      val dVal = vpInt (IntInf.abs (IntPoly.disc fInt), p) - 2 * indexVP
      val diffV = dVal div f

      (* Integral basis in terms of original alpha = theta / scaleD *)
      val intBasisPolys = Vector.tabulate (n, fn i =>
        let
          val coeffs = Vector.tabulate (n, fn j =>
            let
              val wij = IntMat.sub (#basis ord, i, j)
              val scalePow = powInf (scaleD, j)
            in
              Rational.make (IntInf.* (wij, scalePow), #denom ord)
            end)
        in
          RatPoly.fromCoeffs coeffs
        end)

      val reqPrec = modePrec mode
      val workM = Int.max (ceilDiv (reqPrec, e) + 6, 2 * dVal + 12)
      val mMod = powInf (p, workM)

      (* 1. Exact uniformizer pi in O_p-coords *)
      val piCoords : IntInf.int vector =
        if e = 1 then
          Vector.map (fn c => IntInf.* (p, c)) oneC
        else
          let
            val jRows = IntMat.toRows jMat
            (* Products b_i * b_j mod p span P^2 / p O_p *)
            fun collectP2 (i, acc) =
              if i >= n then acc
              else
                let
                  val bi = Vector.sub (jRows, i)
                  fun inner (j, acc2) =
                    if j >= n then acc2
                    else inner (j + 1, orderMulMod (mulMats, p, bi, Vector.sub (jRows, j)) :: acc2)
                in
                  collectP2 (i + 1, inner (i, acc))
                end
            val p2Rows = Vector.fromList (collectP2 (0, []))
            val p2Img = MatCtx.image fCtx p2Rows
            fun findPi i =
              if i >= n then
                MathError.raiseError (MathError.Domain, "LocalField.fromIntPoly",
                  "failed to locate uniformizer in prime ideal")
              else
                let
                  val bi = Vector.sub (jRows, i)
                  val biMod = Vector.map (fn c => IntInf.mod (c, p)) bi
                in
                  if Vector.all (fn c => c = zeroI) biMod then findPi (i + 1)
                  else if Vector.length p2Img = 0 then bi
                  else
                    case MatCtx.inverseImage fCtx (p2Img, Vector.fromList [biMod]) of
                      NONE => bi
                    | SOME _ => findPi (i + 1)
                end
          in
            findPi 0
          end

      (* 2. Unramified Conway generator t in O_p / p^{workM} O_p *)
      val ffConway = FiniteField.init (p, f)
      val uMod = FiniteField.modulusPoly ffConway
      val tCoordsMod : IntInf.int vector =
        if f = 1 then Vector.tabulate (n, fn _ => zeroI)
        else
          let
            val jFp = Vector.map (fn row => Vector.map (fn c => IntInf.mod (c, p)) row) (IntMat.toRows jMat)
            val {echelon = jRref, pivots = pivVec, ...} = MatCtx.echelonForm fCtx jFp
            val pivSet = Vector.foldr (op ::) [] pivVec
            fun isPiv c = List.exists (fn x => x = c) pivSet
            val freeCols = Vector.fromList (List.filter (fn c => not (isPiv c)) (List.tabulate (n, fn i => i)))

            (* Project v in F_p^n to residue field coordinates F_p^f *)
            fun projRes (v : IntInf.int vector) : IntInf.int vector =
              let
                val arr = Array.tabulate (n, fn i => IntInf.mod (Vector.sub (v, i), p))
                val numPivs = Vector.length pivVec
                fun redP r =
                  if r >= numPivs then ()
                  else
                    let
                      val pc = Vector.sub (pivVec, r)
                      val coeff = Array.sub (arr, pc)
                    in
                      if coeff = zeroI then redP (r + 1)
                      else
                        let
                          val row = Vector.sub (jRref, r)
                          fun subC c =
                            if c >= n then ()
                            else
                              (Array.update (arr, c,
                                 IntInf.mod (IntInf.- (Array.sub (arr, c),
                                                       IntInf.* (coeff, Vector.sub (row, c))), p));
                               subC (c + 1))
                        in
                          subC pc;
                          redP (r + 1)
                        end
                    end
                val () = redP 0
              in
                Vector.tabulate (f, fn j => Array.sub (arr, Vector.sub (freeCols, j)))
              end

            fun liftRes (v : IntInf.int vector) : IntInf.int vector =
              let
                val arr = Array.array (n, zeroI)
                fun fill j =
                  if j >= f then ()
                  else (Array.update (arr, Vector.sub (freeCols, j), Vector.sub (v, j));
                        fill (j + 1))
                val () = fill 0
              in
                Array.vector arr
              end

            fun resMul (a : IntInf.int vector, b : IntInf.int vector) : IntInf.int vector =
              projRes (orderMulMod (mulMats, p, liftRes a, liftRes b))

            val resOne = projRes oneC

            (* Minimal polynomial of candidate gamma in residue field O_p/P over F_p *)
            fun resMinPoly (g : IntInf.int vector) : IntInf.int vector =
              let
                fun build (d, curPow, rowsRev) =
                  let
                    val rows = Vector.fromList (List.rev rowsRev)
                  in
                    if d = 0 then build (1, resMul (curPow, g), [curPow])
                    else
                      case MatCtx.inverseImage fCtx (rows, Vector.fromList [curPow]) of
                        SOME sol =>
                          let val solRow = Vector.sub (sol, 0)
                          in
                            Vector.tabulate (d + 1, fn i =>
                              if i = d then oneI
                              else IntInf.mod (IntInf.~ (Vector.sub (solRow, i)), p))
                          end
                      | NONE => build (d + 1, resMul (curPow, g), curPow :: rowsRev)
                  end
              in
                build (0, resOne, [])
              end

            (* Deterministic search for a primitive element of residue field O_p/P *)
            val pIntOpt = if IntInf.<= (p, IntInf.fromInt 17) then SOME (IntInf.toInt p) else NONE
            fun findPrim () : IntInf.int vector * IntInf.int vector =
              let
                val basisCands = List.tabulate (f, fn i =>
                  Vector.tabulate (f, fn j => if i = j then oneI else zeroI))
                val pairCands = List.concat (List.tabulate (f, fn i =>
                  List.concat (List.tabulate (f, fn j =>
                    if j <= i then []
                    else
                      List.tabulate (5, fn c =>
                        let val cInf = IntInf.mod (IntInf.fromInt (c + 1), p)
                        in
                          Vector.tabulate (f, fn k =>
                            if k = i then oneI
                            else if k = j then cInf
                            else zeroI)
                        end)))))
                fun tryList [] =
                      let
                        (* Exhaustive deterministic scan of F_p^f if small *)
                        val bound = case pIntOpt of SOME pi => pi | NONE => 7
                        fun enum idx =
                          let
                            fun dec (j, rem, acc) =
                              if j >= f then Vector.fromList (List.rev acc)
                              else dec (j + 1, rem div bound, IntInf.fromInt (rem mod bound) :: acc)
                            val cand = dec (0, idx, [])
                            val mp = resMinPoly cand
                          in
                            if Vector.length mp - 1 = f then (cand, mp)
                            else enum (idx + 1)
                          end
                      in
                        enum 1
                      end
                  | tryList (cand :: rest) =
                      let val mp = resMinPoly cand
                      in
                        if Vector.length mp - 1 = f then (cand, mp)
                        else tryList rest
                      end
              in
                tryList (basisCands @ pairCands)
              end

            val (gammaRes, gammaMinPoly) = findPrim ()
            val ffAlt = FiniteField.fromPoly (p, gammaMinPoly)
            val emb = FiniteField.embed (ffConway, ffAlt)
            val tInAlt = FiniteField.applyMap (emb, FiniteField.gen ffConway)
            val tAltCoeffs = FiniteField.toCoeffs (ffAlt, tInAlt)
            (* Evaluate tInAlt(gammaRes) in residue field and lift to O_p *)
            fun evalPolyRes (cs : IntInf.int vector, x : IntInf.int vector) : IntInf.int vector =
              let
                val len = Vector.length cs
                fun go (i, acc) =
                  if i < 0 then acc
                  else
                    let
                      val ci = Vector.sub (cs, i)
                      val prod = resMul (acc, x)
                      val next = Vector.tabulate (f, fn j =>
                        IntInf.mod (IntInf.+ (Vector.sub (prod, j),
                                              IntInf.* (ci, Vector.sub (resOne, j))), p))
                    in
                      go (i - 1, next)
                    end
              in
                go (len - 1, Vector.tabulate (f, fn _ => zeroI))
              end
            val t0 = liftRes (evalPolyRes (tAltCoeffs, gammaRes))

            (* Hensel lift U(t) = 0 in O_p / p^{workM} O_p *)
            fun orderAddMod (m, a, b) =
              Vector.tabulate (n, fn i => IntInf.mod (IntInf.+ (Vector.sub (a, i), Vector.sub (b, i)), m))
            fun orderSubMod (m, a, b) =
              Vector.tabulate (n, fn i => IntInf.mod (IntInf.- (Vector.sub (a, i), Vector.sub (b, i)), m))
            fun orderScaleMod (m, s, a) =
              Vector.map (fn c => IntInf.mod (IntInf.* (s, c), m)) a

            fun evalUAndDerivOrd (m : IntInf.int, x : IntInf.int vector)
                  : IntInf.int vector * IntInf.int vector =
              let
                fun go (i, accU, accD) =
                  if i < 0 then (accU, accD)
                  else
                    let
                      val ci = IntInf.mod (Vector.sub (uMod, i), m)
                      val accU' = orderAddMod (m, orderMulMod (mulMats, m, accU, x),
                                               orderScaleMod (m, ci, oneC))
                      val accD' =
                        if i > 0 then
                          let val di = IntInf.mod (IntInf.* (IntInf.fromInt i, ci), m)
                          in
                            orderAddMod (m, orderMulMod (mulMats, m, accD, x),
                                         orderScaleMod (m, di, oneC))
                          end
                        else accD
                    in
                      go (i - 1, accU', accD')
                    end
                val zOrd = Vector.tabulate (n, fn _ => zeroI)
              in
                go (f, zOrd, zOrd)
              end

            fun invertInOrd (curExp : int, x : IntInf.int vector) : IntInf.int vector =
              let
                val m = powInf (p, curExp)
                (* Multiplication matrix of x: row r = coords of x * omega_r *)
                val matX = Vector.tabulate (n, fn r =>
                  let val er = Vector.tabulate (n, fn j => if j = r then oneI else zeroI)
                  in orderMulMod (mulMats, m, x, er) end)
                val invMat = matInvModPrimePow (p, curExp, matX)
              in
                vecMatMulMod (oneC, invMat, m)
              end

            fun liftT (cur : IntInf.int vector, curExp : int) : IntInf.int vector =
              if curExp >= workM then
                Vector.map (fn c => IntInf.mod (c, mMod)) cur
              else
                let
                  val nextExp = Int.min (workM, 2 * curExp)
                  val mNext = powInf (p, nextExp)
                  val (uVal, duVal) = evalUAndDerivOrd (mNext, cur)
                  val duInv = invertInOrd (nextExp, duVal)
                  val step = orderMulMod (mulMats, mNext, uVal, duInv)
                  val next = orderSubMod (mNext, cur, step)
                in
                  liftT (next, nextExp)
                end
          in
            liftT (t0, 1)
          end

      (* 3. Change-of-basis matrix B: row (i*f + j) = coords of pi^i * t^j in O_p mod p^{workM} *)
      val piPows =
        let
          fun build (i, cur, acc) =
            if i >= e then Vector.fromList (List.rev acc)
            else build (i + 1, orderMulMod (mulMats, mMod, cur, piCoords), cur :: acc)
        in
          build (0, Vector.map (fn c => IntInf.mod (c, mMod)) oneC, [])
        end
      val tPows =
        let
          fun build (j, cur, acc) =
            if j >= f then Vector.fromList (List.rev acc)
            else build (j + 1, orderMulMod (mulMats, mMod, cur, tCoordsMod), cur :: acc)
        in
          build (0, Vector.map (fn c => IntInf.mod (c, mMod)) oneC, [])
        end
      val matB = Vector.tabulate (n, fn idx =>
        orderMulMod (mulMats, mMod, Vector.sub (piPows, idx div f), Vector.sub (tPows, idx mod f)))
      val matBInv = matInvModPrimePow (p, workM, matB)

      fun ordToTowerMatrix (v : IntInf.int vector) : IntInf.int vector vector =
        let
          val flat = vecMatMulMod (v, matBInv, mMod)
        in
          Vector.tabulate (e, fn i =>
            Vector.tabulate (f, fn j => Vector.sub (flat, i * f + j)))
        end

      (* 4. Construct canonical PadicExt tower *)
      val baseMode =
        case mode of
          PadicExt.FixedPrec k => PadicExt.FixedPrec (Int.max (1, ceilDiv (k, e)))
        | PadicExt.FreePrec k => PadicExt.FreePrec (Int.max (1, ceilDiv (k, e)))
      val baseUr =
        if f = 1 then PadicExt.baseField (p, baseMode)
        else PadicExt.unramified (p, f, baseMode)
      val tower =
        if e = 1 then baseUr
        else
          let
            val piE = orderMulMod (mulMats, mMod, Vector.sub (piPows, e - 1), piCoords)
            val piECoords = ordToTowerMatrix piE
            val half = IntInf.quot (mMod, twoI)
            fun negCenter c =
              let val nc = IntInf.mod (IntInf.~ c, mMod)
              in if IntInf.> (nc, half) then IntInf.- (nc, mMod) else nc end
            val eisenPoly = Vector.tabulate (e + 1, fn i =>
              if i = e then PadicExt.one baseUr
              else
                let
                  val row = Vector.map negCenter (Vector.sub (piECoords, i))
                in
                  PadicExt.fromTowerCoeffs (baseUr, Vector.fromList [row], workM)
                end)
          in
            PadicExt.totallyRamifiedOver (baseUr, eisenPoly)
          end

      (* 5. Express original generator alpha = theta / scaleD and integral basis in tower *)
      val towerPrec = Int.max (PadicExt.defaultPrec tower, workM * e)
      val thetaTower = PadicExt.fromTowerCoeffs (tower, ordToTowerMatrix thetaC, towerPrec)
      val genTowerRaw =
        if scaleD = oneI then thetaTower
        else PadicExt.divF (tower, thetaTower, PadicExt.fromIntPrec (tower, scaleD, towerPrec))
      val genTower = PadicExt.changePrec (tower, genTowerRaw, PadicExt.defaultPrec tower)

      val intBasisElts = Vector.tabulate (n, fn i =>
        let
          val ei = Vector.tabulate (n, fn j => if i = j then oneI else zeroI)
          val raw = PadicExt.fromTowerCoeffs (tower, ordToTowerMatrix ei, towerPrec)
        in
          PadicExt.changePrec (tower, raw, PadicExt.defaultPrec tower)
        end)
    in
      {
        p = p,
        qp = qp,
        defPoly = fOrigQ,
        tower = tower,
        genTower = genTower,
        discVal = dVal,
        diffVal = diffV,
        intBasisPolys = intBasisPolys,
        intBasisElts = intBasisElts
      }
    end

  fun fromRatPoly (p : IntInf.int, poly : RatPoly.t, mode : PadicExt.prec_mode) : field =
    let
      val qp = Padic.makeField p
      val d = RatPoly.degree poly
      val () =
        if d < 1 then
          MathError.raiseError (MathError.Domain, "LocalField.fromRatPoly",
            "defining polynomial degree must be >= 1")
        else ()
      val monicQ = RatPoly.makeMonic poly
      val (_, denom) = RatPoly.clearDenom monicQ
      (* Scale variable: fInt(Y) = denom^d * monicQ(Y / denom) is monic in Z[Y] *)
      val fInt = IntPoly.fromCoeffs (Vector.tabulate (d + 1, fn i =>
        let
          val ci = RatPoly.coeff (monicQ, i)
          val scaled = Rational.* (ci, Rational.fromIntInf (powInf (denom, d - i)))
        in
          Rational.num scaled
        end))
      (* Verify irreducibility over Q_p *)
      val checkPrec = Int.max (10, 2 * vpInt (IntInf.abs (IntPoly.disc fInt), p) + 8)
      val facs = PadicPoly.factorPadic (qp, fInt, checkPrec)
      val () =
        case facs of
          [(_, 1)] => ()
        | _ =>
            MathError.raiseError (MathError.NotIrreducible, "LocalField.fromRatPoly",
              "defining polynomial is reducible over Q_p")
    in
      buildLocalFieldFromIntPoly (p, monicQ, fInt, denom, mode)
    end

  fun fromIntPoly (p : IntInf.int, poly : IntPoly.t, mode : PadicExt.prec_mode) : field =
    fromRatPoly (p, RatPoly.fromIntPoly poly, mode)

  fun fromPadicPoly (qp : Padic.field, poly : Padic.t PolyCtx.poly, mode : PadicExt.prec_mode) : field =
    let
      val deg =
        let
          fun lastNz i =
            if i < 0 then ~1
            else if Padic.isZero (Vector.sub (poly, i)) then lastNz (i - 1)
            else i
        in
          lastNz (Vector.length poly - 1)
        end
      val () =
        if deg < 1 then
          MathError.raiseError (MathError.Domain, "LocalField.fromPadicPoly",
            "defining polynomial degree must be >= 1")
        else ()
      val ratCoeffs = Vector.tabulate (deg + 1, fn i =>
        Padic.lift (qp, Vector.sub (poly, i)))
      val rPoly = RatPoly.fromCoeffs ratCoeffs
    in
      fromRatPoly (Padic.prime qp, rPoly, mode)
    end

  fun fromTower (ext : PadicExt.ext) : field =
    let
      val p = PadicExt.prime ext
      val qp = Padic.makeField p
      val e = PadicExt.ramIndex ext
      val f = PadicExt.inertiaDeg ext
      val n = e * f
      val piE = PadicExt.uniformizer ext
      val tE = PadicExt.unramGen ext
      (* Find a primitive element theta = pi + c * t (or t if e=1, pi if f=1) *)
      fun findPrim (cTry : int) : PadicExt.elt * RatPoly.t =
        let
          val cand =
            if e = 1 then tE
            else if f = 1 then piE
            else PadicExt.add (ext, piE,
                   PadicExt.mul (ext, PadicExt.fromInt (ext, IntInf.fromInt cTry), tE))
          val mp = PadicExt.minPoly (ext, cand)
        in
          if Vector.length mp - 1 = n then
            let
              val rPoly = RatPoly.fromCoeffs (Vector.map (fn c => Padic.lift (qp, c)) mp)
            in
              (cand, rPoly)
            end
          else findPrim (cTry + 1)
        end
      val (genElt, defPoly) = findPrim 1
      val intBasisElts = Vector.tabulate (n, fn idx =>
        let
          val i = idx div f
          val j = idx mod f
          val piI = if i = 0 then PadicExt.one ext else PadicExt.pow (ext, piE, IntInf.fromInt i)
          val tJ = if j = 0 then PadicExt.one ext else PadicExt.pow (ext, tE, IntInf.fromInt j)
        in
          PadicExt.mul (ext, piI, tJ)
        end)
      val intBasisPolys = Vector.tabulate (n, fn i => RatPoly.pow (RatPoly.x, i))
    in
      {
        p = p,
        qp = qp,
        defPoly = defPoly,
        tower = ext,
        genTower = genElt,
        discVal = PadicExt.discVal ext,
        diffVal = PadicExt.differentVal ext,
        intBasisPolys = intBasisPolys,
        intBasisElts = intBasisElts
      }
    end

  (* ---- Inspection and element arithmetic ---- *)

  fun prime (k : field) : IntInf.int = #p k
  fun degree (k : field) : int = PadicExt.degree (#tower k)
  fun ramIndex (k : field) : int = PadicExt.ramIndex (#tower k)
  fun inertiaDeg (k : field) : int = PadicExt.inertiaDeg (#tower k)
  fun discVal (k : field) : int = #discVal k
  fun differentVal (k : field) : int = #diffVal k
  fun definingPoly (k : field) : RatPoly.t = #defPoly k
  fun tower (k : field) : PadicExt.ext = #tower k
  fun residueField (k : field) : FiniteField.field = PadicExt.residueField (#tower k)
  fun uniformizer (k : field) : elt = PadicExt.uniformizer (#tower k)
  fun gen (k : field) : elt = #genTower k
  fun integralBasis (k : field) : RatPoly.t vector = #intBasisPolys k
  fun integralBasisElts (k : field) : elt vector = #intBasisElts k

  fun fromRatPolyElt (k : field, poly : RatPoly.t) : elt =
    let
      val tw = #tower k
      val d = RatPoly.degree poly
    in
      if d < 0 then PadicExt.zero (tw, PadicExt.defaultPrec tw)
      else
        let
          val g = #genTower k
          fun horner (i, acc) =
            if i < 0 then acc
            else
              let
                val ci = PadicExt.fromRat (tw, RatPoly.coeff (poly, i))
              in
                horner (i - 1, PadicExt.add (tw, PadicExt.mul (tw, acc, g), ci))
              end
        in
          horner (d - 1, PadicExt.fromRat (tw, RatPoly.coeff (poly, d)))
        end
    end

  fun fromPadic (k : field, x : Padic.t) : elt = PadicExt.fromPadic (#tower k, x)
  fun valuation (x : elt) : int = PadicExt.valuation x
  fun add (k : field, a : elt, b : elt) : elt = PadicExt.add (#tower k, a, b)
  fun sub (k : field, a : elt, b : elt) : elt = PadicExt.sub (#tower k, a, b)
  fun mul (k : field, a : elt, b : elt) : elt = PadicExt.mul (#tower k, a, b)
  fun inv (k : field, a : elt) : elt = PadicExt.inv (#tower k, a)
  fun norm (k : field, x : elt) : Padic.t = PadicExt.norm (#tower k, x)
  fun trace (k : field, x : elt) : Padic.t = PadicExt.trace (#tower k, x)
  fun minPoly (k : field, x : elt) : Padic.t PolyCtx.poly = PadicExt.minPoly (#tower k, x)
  fun fieldCtx (k : field) : elt RingCtx.field_ctx = PadicExt.fieldCtx (#tower k)
  fun valuedFieldCtx (k : field) : elt RingCtx.valued_field_ctx = PadicExt.valuedFieldCtx (#tower k)

  (* ---- Automorphisms and right-action permutation group ---- *)

  fun evalTowerMap (tw : PadicExt.ext, tImg : elt, piImg : elt, x : elt) : elt =
    if PadicExt.isZero x then x
    else
      let
        val e = PadicExt.ramIndex tw
        val f = PadicExt.inertiaDeg tw
        val v = PadicExt.valuation x
        val rp = PadicExt.relPrec x
        val workP = Int.max (rp + 2 * e, PadicExt.defaultPrec tw)
        val tW = PadicExt.changePrec (tw, tImg, workP)
        val piW = PadicExt.changePrec (tw, piImg, workP)
        val uMat = PadicExt.toUnitCoeffs (tw, x)
        fun sumI (i, piPow, accI) =
          if i >= e then accI
          else
            let
              val row = Vector.sub (uMat, i)
              fun sumJ (j, tPow, accJ) =
                if j >= f then accJ
                else
                  let
                    val cij = Vector.sub (row, j)
                    val accJ' =
                      if cij = zeroI then accJ
                      else
                        PadicExt.add (tw, accJ,
                          PadicExt.mul (tw, PadicExt.fromIntPrec (tw, cij, workP), tPow))
                  in
                    sumJ (j + 1, PadicExt.mul (tw, tPow, tW), accJ')
                  end
              val okVal = sumJ (0, PadicExt.fromIntPrec (tw, oneI, workP), PadicExt.zero (tw, workP))
              val accI' = PadicExt.add (tw, accI, PadicExt.mul (tw, okVal, piPow))
            in
              sumI (i + 1, PadicExt.mul (tw, piPow, piW), accI')
            end
        val uImg = sumI (0, PadicExt.fromIntPrec (tw, oneI, workP), PadicExt.zero (tw, workP))
        val res =
          if v = 0 then uImg
          else PadicExt.mul (tw, PadicExt.pow (tw, piW, IntInf.fromInt v), uImg)
      in
        PadicExt.changePrec (tw, res, rp)
      end

  fun autoApply (sigma : auto, x : elt) : elt =
    evalTowerMap (#tower sigma, #tImg sigma, #piImg sigma, x)

  fun autoGenImage (sigma : auto) : elt = #genImg sigma

  fun autoToHom (k : field, sigma : auto) : (elt, elt) MathMap.hom =
    let
      val name = "LocalField(Q_" ^ IntInf.toString (#p k) ^ ")"
      val m = MathMap.totalMap {
        domainName = name,
        codomainName = name,
        apply = fn x => autoApply (sigma, x),
        preimageOpt = NONE
      }
    in
      MathMap.makeHom {
        kind = MathMap.FieldHom,
        map = m,
        isInjectiveOpt = SOME true,
        isSurjectiveOpt = SOME true,
        kernelGensOpt = SOME [],
        imageGensOpt = NONE
      }
    end

  fun automorphismGroup (k : field) : auto_group =
    let
      val tw = #tower k
      val e = PadicExt.ramIndex tw
      val f = PadicExt.inertiaDeg tw
      val n = e * f
      val baseUr = PadicExt.unramSubfield tw
      val eisen = PadicExt.eisensteinPoly tw
      val piE = PadicExt.uniformizer tw
      val tE = PadicExt.unramGen tw
      val dp = PadicExt.defaultPrec tw
      val tol = Int.max (1, dp - 3)

      val idAuto : auto = {
        tower = tw,
        frobK = 0,
        tImg = tE,
        piImg = piE,
        genImg = #genTower k
      }

      fun collectForK (frobK : int) : auto list =
        let
          val tImgUr =
            if f = 1 then PadicExt.zero (baseUr, PadicExt.defaultPrec baseUr)
            else PadicExt.frobenius (baseUr, PadicExt.unramGen baseUr, frobK)
          val tImg = PadicExt.embedFromUnram (tw, tImgUr)
        in
          if e = 1 then
            if frobK = 0 then []
            else [{
              tower = tw,
              frobK = frobK,
              tImg = tImg,
              piImg = piE,
              genImg = evalTowerMap (tw, tImg, piE, #genTower k)
            }]
          else
            let
              val eisenTwisted = Vector.map (fn c =>
                PadicExt.embedFromUnram (tw, PadicExt.frobenius (baseUr, c, frobK))) eisen
              val rts = PadicExt.roots (tw, eisenTwisted)
              fun makeAuto (piImg : elt, _ : int) : auto option =
                if frobK = 0 andalso PadicExt.equalToPrec (tw, piImg, piE, tol) then NONE
                else
                  SOME {
                    tower = tw,
                    frobK = frobK,
                    tImg = tImg,
                    piImg = piImg,
                    genImg = evalTowerMap (tw, tImg, piImg, #genTower k)
                  }
            in
              List.mapPartial makeAuto rts
            end
        end

      val nonId = List.concat (List.tabulate (f, collectForK))
      val elems = Vector.fromList (idAuto :: nonId)
      val m = Vector.length elems

      fun findAutoIdx (fK : int, piI : elt) : int =
        let
          fun scan i =
            if i >= m then 0
            else
              let val s = Vector.sub (elems, i)
              in
                if #frobK s = fK andalso PadicExt.equalToPrec (tw, #piImg s, piI, tol) then i
                else scan (i + 1)
              end
        in
          scan 0
        end

      (* Right-action composition: (sigma_i * sigma_j)(x) = sigma_j(sigma_i(x)) *)
      val mulTable = Vector.tabulate (m, fn i =>
        let val si = Vector.sub (elems, i)
        in
          Vector.tabulate (m, fn j =>
            let
              val sj = Vector.sub (elems, j)
              val fkOut = (#frobK si + #frobK sj) mod f
              val piOut = autoApply (sj, #piImg si)
            in
              findAutoIdx (fkOut, piOut)
            end)
        end)

      (* Regular right-action permutation representation rho(g_j) : (i+1) |-> (mulTable[i][j] + 1) *)
      val permElements = Vector.tabulate (m, fn j =>
        Perm.fromImages (Vector.tabulate (m, fn i =>
          Vector.sub (Vector.sub (mulTable, i), j) + 1)))

      (* Extract irredundant generating set of Perm.t *)
      val permGens =
        let
          val generated = Array.array (m, false)
          val () = Array.update (generated, 0, true)
          fun closeWith (newIdx : int) : unit =
            let
              fun collectGen () =
                let
                  fun go (i, acc) =
                    if i >= m then acc
                    else if Array.sub (generated, i) then go (i + 1, i :: acc)
                    else go (i + 1, acc)
                in
                  go (0, [])
                end
              fun bfs queue =
                case queue of
                  [] => ()
                | cur :: rest =>
                    let
                      val curList = collectGen ()
                      fun pushIfNew (idx, q) =
                        if Array.sub (generated, idx) then q
                        else (Array.update (generated, idx, true); idx :: q)
                      val q1 = List.foldl (fn (g, q) =>
                        let
                          val p1 = Vector.sub (Vector.sub (mulTable, cur), g)
                          val p2 = Vector.sub (Vector.sub (mulTable, g), cur)
                        in
                          pushIfNew (p2, pushIfNew (p1, q))
                        end) rest curList
                    in
                      bfs q1
                    end
            in
              Array.update (generated, newIdx, true);
              bfs [newIdx]
            end
          fun pick (i, acc) =
            if i >= m then List.rev acc
            else if Array.sub (generated, i) then pick (i + 1, acc)
            else (closeWith i; pick (i + 1, Vector.sub (permElements, i) :: acc))
        in
          pick (1, [])
        end
    in
      {
        order = m,
        isGalois = (m = n),
        elements = elems,
        mulTable = mulTable,
        permGens = permGens,
        permElements = permElements
      }
    end

  (* ---- Ramification filtration and Herbrand phi / psi ---- *)

  fun ramificationIndexOf (k : field, sigma : auto) : int option =
    let
      val tw = #tower k
      val piE = PadicExt.uniformizer tw
      val dp = PadicExt.defaultPrec tw
      val tol = Int.max (1, dp - 3)
    in
      if #frobK sigma <> 0 then SOME 0
      else if PadicExt.equalToPrec (tw, #piImg sigma, piE, tol) then NONE
      else SOME (PadicExt.valuation (PadicExt.sub (tw, #piImg sigma, piE)))
    end

  (* Compute lower filtration orders |G_0|, |G_1|, ..., |G_{maxI}| *)
  fun lowerFiltrationData (k : field) : auto_group * int option vector * int * int vector =
    let
      val ag = automorphismGroup k
      val elems = #elements ag
      val m = Vector.length elems
      val iVals = Vector.tabulate (m, fn idx =>
        if idx = 0 then NONE else ramificationIndexOf (k, Vector.sub (elems, idx)))
      val maxVal =
        Vector.foldl (fn (opt, mx) =>
          case opt of
            NONE => mx
          | SOME v => Int.max (mx, v)) 0 iVals
      (* G_i = { sigma : i_G(sigma) >= i + 1 }, non-trivial up to i = maxVal - 1 *)
      val maxIdx = Int.max (0, maxVal)
      val orders = Vector.tabulate (maxIdx + 1, fn i =>
        let
          fun cnt (idx, acc) =
            if idx >= m then acc
            else
              case Vector.sub (iVals, idx) of
                NONE => cnt (idx + 1, acc + 1)
              | SOME v => cnt (idx + 1, if v >= i + 1 then acc + 1 else acc)
        in
          cnt (0, 0)
        end)
    in
      (ag, iVals, maxIdx, orders)
    end

  fun evalPhiFromOrders (orders : int vector, u : Rational.t) : Rational.t =
    let
      val negOne = Rational.fromInt (~1)
      val () =
        if Rational.< (u, negOne) then
          MathError.raiseError (MathError.Domain, "LocalField.herbrandPhi",
            "Herbrand phi requires u >= -1")
        else ()
    in
      if Rational.<= (u, Rational.zero) then u
      else
        let
          val g0 = Rational.fromIntInf (IntInf.fromInt (Vector.sub (orders, 0)))
          val len = Vector.length orders
          fun gAt (idx : int) : Rational.t =
            if idx < len then Rational.fromIntInf (IntInf.fromInt (Vector.sub (orders, idx)))
            else Rational.one
          val mFloor = IntInf.toInt (IntInf.quot (Rational.num u, Rational.den u))
          val frac = Rational.- (u, Rational.fromInt mFloor)
          fun sumK (idx, acc) =
            if idx > mFloor then acc
            else sumK (idx + 1, Rational.+ (acc, gAt idx))
          val numer = Rational.+ (sumK (1, Rational.zero), Rational.* (frac, gAt (mFloor + 1)))
        in
          Rational./ (numer, g0)
        end
    end

  fun evalPsiFromOrders (orders : int vector, v : Rational.t) : Rational.t =
    let
      val negOne = Rational.fromInt (~1)
      val () =
        if Rational.< (v, negOne) then
          MathError.raiseError (MathError.Domain, "LocalField.herbrandPsi",
            "Herbrand psi requires v >= -1")
        else ()
    in
      if Rational.<= (v, Rational.zero) then v
      else
        let
          val g0 = Rational.fromIntInf (IntInf.fromInt (Vector.sub (orders, 0)))
          val len = Vector.length orders
          fun gAt (idx : int) : Rational.t =
            if idx < len then Rational.fromIntInf (IntInf.fromInt (Vector.sub (orders, idx)))
            else Rational.one
          (* Walk segments [k-1, k] where phi rises by gAt(k) / g0 *)
          fun walk (idx : int, phiCur : Rational.t) : Rational.t =
            let
              val slope = Rational./ (gAt idx, g0)
            in
              if idx >= len then
                (* Beyond last nontrivial jump, slope is 1 / g0 *)
                Rational.+ (Rational.fromInt (idx - 1), Rational./ (Rational.- (v, phiCur), slope))
              else
                let
                  val phiNext = Rational.+ (phiCur, slope)
                in
                  if Rational.<= (v, phiNext) then
                    Rational.+ (Rational.fromInt (idx - 1), Rational./ (Rational.- (v, phiCur), slope))
                  else
                    walk (idx + 1, phiNext)
                end
            end
        in
          walk (1, Rational.zero)
        end
    end

  fun herbrandPhi (k : field, u : Rational.t) : Rational.t =
    let
      val (_, _, _, orders) = lowerFiltrationData k
    in
      evalPhiFromOrders (orders, u)
    end

  fun herbrandPsi (k : field, v : Rational.t) : Rational.t =
    let
      val (_, _, _, orders) = lowerFiltrationData k
    in
      evalPsiFromOrders (orders, v)
    end

  fun upperSubgroup (k : field, v : Rational.t) : int list =
    let
      val (ag, iVals, _, orders) = lowerFiltrationData k
      val u = evalPsiFromOrders (orders, v)
      val m = Vector.length (#elements ag)
      (* ceil(u) *)
      val ceilU =
        let
          val num = Rational.num u
          val den = Rational.den u
        in
          if IntInf.>= (num, zeroI) then IntInf.toInt (IntInf.quot (IntInf.+ (num, IntInf.- (den, oneI)), den))
          else IntInf.toInt (IntInf.quot (num, den))
        end
      fun collect (idx, acc) =
        if idx >= m then List.rev acc
        else
          case Vector.sub (iVals, idx) of
            NONE => collect (idx + 1, idx :: acc)
          | SOME iv =>
              if iv >= ceilU + 1 then collect (idx + 1, idx :: acc)
              else collect (idx + 1, acc)
    in
      collect (0, [])
    end

  fun ramificationFiltration (k : field) : ram_filtration =
    let
      val (ag, iVals, maxIdx, orders) = lowerFiltrationData k
      val m = Vector.length (#elements ag)
      fun subAt (i : int) : int list =
        let
          fun go (idx, acc) =
            if idx >= m then List.rev acc
            else
              case Vector.sub (iVals, idx) of
                NONE => go (idx + 1, idx :: acc)
              | SOME v => go (idx + 1, if v >= i + 1 then idx :: acc else acc)
        in
          go (0, [])
        end
      val inertiaIdx = subAt 0
      val wildIdx = subAt 1

      fun collectSteps (i : int, acc : ram_step list) : ram_step list =
        if i > maxIdx then List.rev acc
        else
          let
            val sIdx = subAt i
            val step : ram_step = {
              lowerIndex = i,
              upperIndex = evalPhiFromOrders (orders, Rational.fromInt i),
              subgroupIndices = sIdx,
              order = List.length sIdx
            }
          in
            collectSteps (i + 1, step :: acc)
          end
      val steps = collectSteps (~1, [])

      fun collectJumps (i : int, acc : int list) : int list =
        if i >= maxIdx then List.rev acc
        else
          let
            val ordI = Vector.sub (orders, i)
            val ordNext = if i + 1 < Vector.length orders then Vector.sub (orders, i + 1) else 1
          in
            if ordI > ordNext then collectJumps (i + 1, i :: acc)
            else collectJumps (i + 1, acc)
          end
      val lowerJumps = collectJumps (0, [])
      val upperJumps = List.map (fn j => evalPhiFromOrders (orders, Rational.fromInt j)) lowerJumps

      (* Check if abelian Galois to report conductor exponent *)
      val mulT = #mulTable ag
      val isAbelian =
        let
          fun chkI i =
            if i >= m then true
            else
              let
                fun chkJ j =
                  if j >= m then chkI (i + 1)
                  else Vector.sub (Vector.sub (mulT, i), j) = Vector.sub (Vector.sub (mulT, j), i)
                       andalso chkJ (j + 1)
              in
                chkJ (i + 1)
              end
        in
          chkI 0
        end

      val condOpt =
        if not (#isGalois ag andalso isAbelian) then NONE
        else if ramIndex k = 1 then SOME 0
        else
          case List.rev upperJumps of
            [] => SOME 0
          | vMax :: _ =>
              if Rational.den vMax = oneI then SOME (IntInf.toInt (Rational.num vMax) + 1)
              else NONE
    in
      {
        isGalois = #isGalois ag,
        ramIndex = ramIndex k,
        inertiaDeg = inertiaDeg k,
        inertiaIndices = inertiaIdx,
        wildInertiaIndices = wildIdx,
        lowerJumps = lowerJumps,
        upperJumps = upperJumps,
        steps = steps,
        conductorExpOpt = condOpt
      }
    end

  (* ---- Isomorphism testing (Krasner's lemma + Panayi root finding) ---- *)

  fun isomorphismOpt (k1 : field, k2 : field) : (elt, elt) MathMap.iso option =
    if #p k1 <> #p k2 orelse degree k1 <> degree k2 orelse
       ramIndex k1 <> ramIndex k2 orelse inertiaDeg k1 <> inertiaDeg k2 orelse
       #discVal k1 <> #discVal k2 then
      NONE
    else
      let
        val tw1 = #tower k1
        val tw2 = #tower k2
        val e = PadicExt.ramIndex tw1
        val f = PadicExt.inertiaDeg tw1
        val base1 = PadicExt.unramSubfield tw1
        val base2 = PadicExt.unramSubfield tw2
        val eisen1 = PadicExt.eisensteinPoly tw1

        (* Map element of unramSubfield k1 into unramSubfield k2 via residue field isomorphism + Hensel *)
        val u1Poly = PadicExt.unramPoly tw1
        val u2Poly = PadicExt.unramPoly tw2
        val t1InTw2 =
          if f = 1 then PadicExt.zero (tw2, PadicExt.defaultPrec tw2)
          else if u1Poly = u2Poly then PadicExt.unramGen tw2
          else
            let
              val u1InTw2 = Vector.tabulate (f + 1, fn i =>
                PadicExt.fromInt (tw2, IntPoly.coeff (u1Poly, i)))
            in
              case PadicExt.roots (tw2, u1InTw2) of
                (rt, _) :: _ => rt
              | [] => PadicExt.unramGen tw2
            end

        fun mapBase1ToTw2 (frobK : int, x : elt) : elt =
          let
            val xTwisted = PadicExt.frobenius (base1, x, frobK)
          in
            if PadicExt.isZero xTwisted then PadicExt.zero (tw2, PadicExt.valuation xTwisted * e)
            else if u1Poly = u2Poly then PadicExt.embedFromUnram (tw2, xTwisted)
            else
              let
                val v = PadicExt.valuation xTwisted
                val rp = PadicExt.relPrec xTwisted * e
                val uRow = Vector.sub (PadicExt.toUnitCoeffs (base1, xTwisted), 0)
                val pElt = PadicExt.fromIntPrec (tw2, #p k2, rp + 2 * e)
                fun horner (j, acc) =
                  if j < 0 then acc
                  else
                    let val cj = PadicExt.fromIntPrec (tw2, Vector.sub (uRow, j), rp + 2 * e)
                    in horner (j - 1, PadicExt.add (tw2, PadicExt.mul (tw2, acc, t1InTw2), cj)) end
                val uVal = horner (f - 1, PadicExt.zero (tw2, rp + 2 * e))
              in
                PadicExt.mul (tw2, uVal, PadicExt.pow (tw2, pElt, IntInf.fromInt v))
              end
          end

        fun tryK (frobK : int) : (elt * elt) option =
          if frobK >= f then NONE
          else
            let
              val tImg =
                if f = 1 then PadicExt.zero (tw2, PadicExt.defaultPrec tw2)
                else mapBase1ToTw2 (frobK, PadicExt.unramGen base1)
            in
              if e = 1 then SOME (tImg, PadicExt.uniformizer tw2)
              else
                let
                  val eisenInTw2 = Vector.map (fn c => mapBase1ToTw2 (frobK, c)) eisen1
                  val rts = PadicExt.roots (tw2, eisenInTw2)
                in
                  case rts of
                    (piImg, _) :: _ => SOME (tImg, piImg)
                  | [] => tryK (frobK + 1)
                end
            end
      in
        case tryK 0 of
          NONE => NONE
        | SOME (t1Img, pi1Img) =>
            let
              fun forwardFn (x : elt) : elt =
                if PadicExt.isZero x then x
                else
                  let
                    val v = PadicExt.valuation x
                    val rp = PadicExt.relPrec x
                    val workP = Int.max (rp + 2 * e, PadicExt.defaultPrec tw2)
                    val tW = PadicExt.changePrec (tw2, t1Img, workP)
                    val piW = PadicExt.changePrec (tw2, pi1Img, workP)
                    val uMat = PadicExt.toUnitCoeffs (tw1, x)
                    fun sumI (i, piPow, accI) =
                      if i >= e then accI
                      else
                        let
                          val row = Vector.sub (uMat, i)
                          fun sumJ (j, tPow, accJ) =
                            if j >= f then accJ
                            else
                              let val cij = Vector.sub (row, j)
                              in
                                if cij = zeroI then sumJ (j + 1, PadicExt.mul (tw2, tPow, tW), accJ)
                                else sumJ (j + 1, PadicExt.mul (tw2, tPow, tW),
                                           PadicExt.add (tw2, accJ,
                                             PadicExt.mul (tw2, PadicExt.fromIntPrec (tw2, cij, workP), tPow)))
                              end
                          val okV = sumJ (0, PadicExt.fromIntPrec (tw2, oneI, workP),
                                          PadicExt.zero (tw2, workP))
                        in
                          sumI (i + 1, PadicExt.mul (tw2, piPow, piW),
                                PadicExt.add (tw2, accI, PadicExt.mul (tw2, okV, piPow)))
                        end
                    val uImg = sumI (0, PadicExt.fromIntPrec (tw2, oneI, workP),
                                     PadicExt.zero (tw2, workP))
                  in
                    PadicExt.changePrec (tw2,
                      if v = 0 then uImg
                      else PadicExt.mul (tw2, PadicExt.pow (tw2, piW, IntInf.fromInt v), uImg), rp)
                  end

              (* Build backward map by solving linear system over Q_p for images of t2, pi2 *)
              val n = e * f
              val dp = PadicExt.defaultPrec tw2
              val mExp = Int.max (ceilDiv (dp, e) + 4, 8)
              val mMod = powInf (#p k1, mExp)
              (* Express forwardFn(pi1^i t1^j) in tw2 integral basis {pi2^a t2^b} mod p^{mExp} *)
              fun eltToFlatMod (tw : PadicExt.ext, x : elt) : IntInf.int vector =
                if PadicExt.isZero x then Vector.tabulate (n, fn _ => zeroI)
                else
                  let
                    val v = PadicExt.valuation x
                    val uMat = PadicExt.toUnitCoeffs (tw, x)
                    val xPiV =
                      if v = 0 then x
                      else PadicExt.changePrec (tw, x, mExp * e + 2)
                    val _ = uMat
                    val shifted =
                      if v = 0 then PadicExt.toUnitCoeffs (tw, xPiV)
                      else
                        (* x has v >= 0 for integral basis elements *)
                        let
                          val oneP = PadicExt.fromIntPrec (tw, oneI, mExp * e + 4)
                          val sum1 = PadicExt.add (tw, xPiV, oneP)
                          val m1 = PadicExt.toUnitCoeffs (tw, sum1)
                        in
                          Vector.tabulate (e, fn a =>
                            Vector.tabulate (f, fn b =>
                              let val c = Vector.sub (Vector.sub (m1, a), b)
                              in
                                if a = 0 andalso b = 0 then IntInf.mod (IntInf.- (c, oneI), mMod)
                                else IntInf.mod (c, mMod)
                              end))
                        end
                  in
                    Vector.tabulate (n, fn idx =>
                      IntInf.mod (Vector.sub (Vector.sub (shifted, idx div f), idx mod f), mMod))
                  end

              val fwdMat = Vector.tabulate (n, fn idx =>
                let
                  val i = idx div f
                  val j = idx mod f
                  val b1 = PadicExt.mul (tw1,
                    PadicExt.pow (tw1, PadicExt.uniformizer tw1, IntInf.fromInt i),
                    if j = 0 then PadicExt.one tw1
                    else PadicExt.pow (tw1, PadicExt.unramGen tw1, IntInf.fromInt j))
                in
                  eltToFlatMod (tw2, forwardFn b1)
                end)
              val bwdMat = matInvModPrimePow (#p k1, mExp, fwdMat)
              fun flatToTw1 (flat : IntInf.int vector) : elt =
                let
                  val mat = Vector.tabulate (e, fn i =>
                    Vector.tabulate (f, fn j => Vector.sub (flat, i * f + j)))
                in
                  PadicExt.fromTowerCoeffs (tw1, mat, dp)
                end
              val t2Img =
                if f = 1 then PadicExt.zero (tw1, dp)
                else flatToTw1 (Vector.sub (bwdMat, 1))
              val pi2Img =
                if e = 1 then PadicExt.uniformizer tw1
                else flatToTw1 (Vector.sub (bwdMat, f))

              fun backwardFn (y : elt) : elt =
                if PadicExt.isZero y then y
                else
                  let
                    val v = PadicExt.valuation y
                    val rp = PadicExt.relPrec y
                    val workP = Int.max (rp + 2 * e, dp)
                    val tW = PadicExt.changePrec (tw1, t2Img, workP)
                    val piW = PadicExt.changePrec (tw1, pi2Img, workP)
                    val uMat = PadicExt.toUnitCoeffs (tw2, y)
                    fun sumI (i, piPow, accI) =
                      if i >= e then accI
                      else
                        let
                          val row = Vector.sub (uMat, i)
                          fun sumJ (j, tPow, accJ) =
                            if j >= f then accJ
                            else
                              let val cij = Vector.sub (row, j)
                              in
                                if cij = zeroI then sumJ (j + 1, PadicExt.mul (tw1, tPow, tW), accJ)
                                else sumJ (j + 1, PadicExt.mul (tw1, tPow, tW),
                                           PadicExt.add (tw1, accJ,
                                             PadicExt.mul (tw1, PadicExt.fromIntPrec (tw1, cij, workP), tPow)))
                              end
                          val okV = sumJ (0, PadicExt.fromIntPrec (tw1, oneI, workP),
                                          PadicExt.zero (tw1, workP))
                        in
                          sumI (i + 1, PadicExt.mul (tw1, piPow, piW),
                                PadicExt.add (tw1, accI, PadicExt.mul (tw1, okV, piPow)))
                        end
                    val uImg = sumI (0, PadicExt.fromIntPrec (tw1, oneI, workP),
                                     PadicExt.zero (tw1, workP))
                  in
                    PadicExt.changePrec (tw1,
                      if v = 0 then uImg
                      else PadicExt.mul (tw1, PadicExt.pow (tw1, piW, IntInf.fromInt v), uImg), rp)
                  end

              val n1 = "LocalField1"
              val n2 = "LocalField2"
              val fwdHom = MathMap.makeHom {
                kind = MathMap.FieldHom,
                map = MathMap.totalMap {
                  domainName = n1, codomainName = n2,
                  apply = forwardFn, preimageOpt = SOME (fn y => SOME (backwardFn y))
                },
                isInjectiveOpt = SOME true,
                isSurjectiveOpt = SOME true,
                kernelGensOpt = SOME [],
                imageGensOpt = NONE
              }
              val bwdHom = MathMap.makeHom {
                kind = MathMap.FieldHom,
                map = MathMap.totalMap {
                  domainName = n2, codomainName = n1,
                  apply = backwardFn, preimageOpt = SOME (fn x => SOME (forwardFn x))
                },
                isInjectiveOpt = SOME true,
                isSurjectiveOpt = SOME true,
                kernelGensOpt = SOME [],
                imageGensOpt = NONE
              }
            in
              SOME (MathMap.makeIso (fwdHom, bwdHom))
            end
      end

  fun isIsomorphic (k1 : field, k2 : field) : bool =
    Option.isSome (isomorphismOpt (k1, k2))

  (* ---- Subfields via van Hoeij-Klueners factorization + Galois fixed fields ---- *)

  fun subfields (k : field) : subfield_info list =
    let
      val p = #p k
      val qp = #qp k
      val tw = #tower k
      val e = PadicExt.ramIndex tw
      val f = PadicExt.inertiaDeg tw
      val n = e * f
      val mode = PadicExt.precMode tw
      val dp = PadicExt.defaultPrec tw
      val tol = Int.max (1, dp - 3)

      fun makeEmbedding (subK : field, primInL : elt) : (elt, elt) MathMap.hom =
        let
          val subTw = #tower subK
          val subE = PadicExt.ramIndex subTw
          val subF = PadicExt.inertiaDeg subTw
          val subN = subE * subF
          (* Express subK basis {subPi^i subT^j} in terms of powers of subK.gen, then evaluate at primInL *)
          val mExp = Int.max (ceilDiv (dp, e) + 4, 8)
          val mMod = powInf (p, mExp)
          (* Simple evaluation via subK.gen -> primInL when subK is built from definingPoly *)
          fun evalInL (x : elt) : elt =
            if subN = 1 then
              if PadicExt.isZero x then PadicExt.zero (tw, PadicExt.valuation x * e)
              else
                let
                  val v = PadicExt.valuation x
                  val u0 = Vector.sub (Vector.sub (PadicExt.toUnitCoeffs (subTw, x), 0), 0)
                  val rp = PadicExt.relPrec x * e
                in
                  PadicExt.mul (tw, PadicExt.fromIntPrec (tw, u0, rp),
                    PadicExt.pow (tw, PadicExt.fromIntPrec (tw, p, rp + 2), IntInf.fromInt v))
                end
            else
              (* Express x in Q_p-basis {1, alpha_M, ..., alpha_M^{d-1}} using minPoly / linear system *)
              let
                val mp = PadicExt.minPoly (tw, primInL)
                val _ = mp
                (* Build matrix M whose row r is flat coeffs of gen_M^r in subTw *)
                val subGen = #genTower subK
                fun flatSub (z : elt) : Padic.t vector =
                  let
                    val qpP = Int.max (1, ceilDiv (PadicExt.defaultPrec subTw, subE))
                    val pQ = Padic.fromInt (qp, p, qpP + 4)
                  in
                    if PadicExt.isZero z then Vector.tabulate (subN, fn _ => Padic.zero (qp, qpP))
                    else
                      let
                        val zv = PadicExt.valuation z
                        val zq = if zv >= 0 then zv div subE else ~((~zv + subE - 1) div subE)
                        val zr = zv - zq * subE
                        val zScale = PadicExt.mul (subTw, z,
                          PadicExt.pow (subTw, PadicExt.fromIntPrec (subTw, p, PadicExt.relPrec z + 2 * subE),
                                        IntInf.fromInt (~zq)))
                        (* Now 0 <= v(zScale) < subE *)
                        val oneS = PadicExt.fromIntPrec (subTw, oneI, PadicExt.relPrec zScale + 2 * subE)
                        val uS =
                          if PadicExt.valuation zScale = 0 then PadicExt.toUnitCoeffs (subTw, zScale)
                          else
                            let val s1 = PadicExt.toUnitCoeffs (subTw, PadicExt.add (subTw, zScale, oneS))
                            in
                              Vector.tabulate (subE, fn a =>
                                Vector.tabulate (subF, fn b =>
                                  let val c = Vector.sub (Vector.sub (s1, a), b)
                                  in if a = 0 andalso b = 0 then IntInf.- (c, oneI) else c end))
                            end
                        val pPow = Padic.pow (qp, pQ, IntInf.fromInt zq)
                      in
                        Vector.tabulate (subN, fn idx =>
                          let
                            val c = Vector.sub (Vector.sub (uS, idx div subF), idx mod subF)
                          in
                            Padic.mul (qp, Padic.fromInt (qp, c, qpP), pPow)
                          end)
                      end
                  end
                val vf = Padic.valuedFieldCtx (qp, Int.max (6, ceilDiv (dp, e)))
                val fCtxQ = #field vf
                val powMat = Vector.tabulate (subN, fn r =>
                  flatSub (PadicExt.pow (subTw, subGen, IntInf.fromInt r)))
                val rhs = Vector.fromList [flatSub x]
                val _ = mMod
              in
                case MatCtx.solveOpt fCtxQ (powMat, rhs) of
                  NONE => primInL
                | SOME sol =>
                    let
                      val cs = Vector.sub (sol, 0)
                      fun horner (r, acc) =
                        if r < 0 then acc
                        else
                          let val cr = PadicExt.fromPadic (tw, Vector.sub (cs, r))
                          in horner (r - 1, PadicExt.add (tw, PadicExt.mul (tw, acc, primInL), cr)) end
                    in
                      horner (subN - 1, PadicExt.zero (tw, dp))
                    end
              end
        in
          MathMap.makeHom {
            kind = MathMap.FieldHom,
            map = MathMap.totalMap {
              domainName = "Subfield", codomainName = "LocalField",
              apply = evalInL, preimageOpt = NONE
            },
            isInjectiveOpt = SOME true,
            isSurjectiveOpt = SOME (subN = n),
            kernelGensOpt = SOME [],
            imageGensOpt = NONE
          }
        end

      (* Test if two candidate primitive elements generate the same subfield of L *)
      fun sameSubfield (d : int, a : elt, b : elt) : bool =
        if d = 1 orelse d = n then true
        else
          let
            (* b lies in Q_p(a) iff minPoly(b) has a root in Q_p(a), or span{1,a,...,a^{d-1},b} has rank d *)
            val mpB = PadicExt.minPoly (tw, b)
            val _ = mpB
            val qpP = Int.max (6, ceilDiv (dp, e))
            val vf = Padic.valuedFieldCtx (qp, qpP)
            val fCtxQ = #field vf
            fun toQpRow (z : elt) : Padic.t vector =
              if PadicExt.isZero z then Vector.tabulate (n, fn _ => Padic.zero (qp, qpP))
              else
                let
                  val zv = PadicExt.valuation z
                  val zq = if zv >= 0 then zv div e else ~((~zv + e - 1) div e)
                  val zSc = PadicExt.mul (tw, z,
                    PadicExt.pow (tw, PadicExt.fromIntPrec (tw, p, dp + 2 * e), IntInf.fromInt (~zq)))
                  val oneS = PadicExt.fromIntPrec (tw, oneI, dp + 2 * e)
                  val uS =
                    if PadicExt.valuation zSc = 0 then PadicExt.toUnitCoeffs (tw, zSc)
                    else
                      let val s1 = PadicExt.toUnitCoeffs (tw, PadicExt.add (tw, zSc, oneS))
                      in
                        Vector.tabulate (e, fn ii =>
                          Vector.tabulate (f, fn jj =>
                            let val c = Vector.sub (Vector.sub (s1, ii), jj)
                            in if ii = 0 andalso jj = 0 then IntInf.- (c, oneI) else c end))
                      end
                  val pPow = Padic.pow (qp, Padic.fromInt (qp, p, qpP + 2), IntInf.fromInt zq)
                in
                  Vector.tabulate (n, fn idx =>
                    Padic.mul (qp, Padic.fromInt (qp, Vector.sub (Vector.sub (uS, idx div f), idx mod f), qpP),
                               pPow))
                end
            val rows = Vector.tabulate (d + 1, fn i =>
              if i < d then toQpRow (PadicExt.pow (tw, a, IntInf.fromInt i))
              else toQpRow b)
            val rk = MatCtx.rank fCtxQ rows
          in
            rk <= d
          end

      (* Candidate primitive elements from:
         1. Base Q_p and full field L
         2. Subfields of maximal unramified subextension K_ur (divisors of f)
         3. Fixed fields L^H of subgroups H <= Aut(L / Q_p)
         4. Van Hoeij-Klueners factor subsets of definingPoly over L[X] *)
      val candidates : (int * elt * RatPoly.t) list =
        let
          val baseEntry = (1, PadicExt.one tw, RatPoly.sub (RatPoly.x, RatPoly.one))
          val fullEntry = (n, #genTower k, #defPoly k)

          (* Unramified subfields for every divisor d | f *)
          val unramCands : (int * elt * RatPoly.t) list =
            if f <= 1 then []
            else
              let
                val divs = FactorInt.divisors (IntInf.fromInt f)
                val baseUr = PadicExt.unramSubfield tw
                val tUr = PadicExt.unramGen baseUr
                fun forDiv (dInf : IntInf.int, acc) =
                  let val d = IntInf.toInt dInf
                  in
                    if d <= 1 orelse d = n then acc
                    else
                      let
                        (* Trace from F_{p^f} to F_{p^d} of tUr^r *)
                        fun tryR r =
                          if r > f + 2 then acc
                          else
                            let
                              val x0 = PadicExt.pow (baseUr, tUr, IntInf.fromInt r)
                              fun sumFrob (s, sAcc) =
                                if s >= f then sAcc
                                else sumFrob (s + d, PadicExt.add (baseUr, sAcc,
                                       PadicExt.frobenius (baseUr, x0, s)))
                              val candUr = sumFrob (0, PadicExt.zero (baseUr, PadicExt.defaultPrec baseUr))
                              val cand = PadicExt.embedFromUnram (tw, candUr)
                              val mp = PadicExt.minPoly (tw, cand)
                            in
                              if Vector.length mp - 1 = d then
                                let val rp = RatPoly.fromCoeffs (Vector.map (fn c => Padic.lift (qp, c)) mp)
                                in (d, cand, rp) :: acc end
                              else tryR (r + 1)
                            end
                      in
                        tryR 1
                      end
                  end
              in
                Vector.foldl forDiv [] divs
              end

          (* Fixed fields L^H for subgroups H <= Aut(L/Q_p) *)
          val ag = automorphismGroup k
          val galoisCands : (int * elt * RatPoly.t) list =
            let
              val m = #order ag
              val elems = #elements ag
              val mulT = #mulTable ag
              fun closeSub (seed : int list) : int list =
                let
                  val inS = Array.array (m, false)
                  val () = Array.update (inS, 0, true)
                  val () = List.app (fn x => Array.update (inS, x, true)) seed
                  fun collect () =
                    List.filter (fn i => Array.sub (inS, i)) (List.tabulate (m, fn i => i))
                  fun loop changed =
                    if not changed then collect ()
                    else
                      let
                        val cur = collect ()
                        val ch = List.foldl (fn (a, c1) =>
                          List.foldl (fn (b, c2) =>
                            let val pIdx = Vector.sub (Vector.sub (mulT, a), b)
                            in
                              if Array.sub (inS, pIdx) then c2
                              else (Array.update (inS, pIdx, true); true)
                            end) c1 cur) false cur
                      in
                        loop ch
                      end
                in
                  loop true
                end
              (* Enumerate subgroups by iterative closure of cyclic subgroups *)
              val cycs = List.tabulate (m, fn i => closeSub [i])
              fun dedupLists [] = []
                | dedupLists (x :: xs) =
                    if List.exists (fn y => y = x) xs then dedupLists xs
                    else x :: dedupLists xs
              fun growSubs (cur : int list list) : int list list =
                let
                  val next = dedupLists (cur @ List.concat (List.map (fn h =>
                    List.map (fn g => closeSub (g :: h)) (List.tabulate (m, fn i => i))) cur))
                in
                  if List.length next = List.length cur then cur
                  else growSubs next
                end
              val allSubs = if m <= 24 then growSubs (dedupLists cycs) else dedupLists cycs
              fun fixedFieldOf (h : int list) : (int * elt * RatPoly.t) option =
                let
                  val hOrd = List.length h
                in
                  if hOrd <= 1 orelse hOrd = n then NONE
                  else
                    let
                      val targetD = n div hOrd
                      val piE = PadicExt.uniformizer tw
                      val tE = PadicExt.unramGen tw
                      val seeds = [
                        #genTower k,
                        piE,
                        tE,
                        PadicExt.add (tw, piE, tE),
                        PadicExt.mul (tw, piE, tE),
                        PadicExt.add (tw, PadicExt.pow (tw, piE, twoI), tE)
                      ]
                      fun trySeeds [] = NONE
                        | trySeeds (sd :: rest) =
                            let
                              (* Try trace and norm over H *)
                              val trH = List.foldl (fn (idx, acc) =>
                                PadicExt.add (tw, acc, autoApply (Vector.sub (elems, idx), sd)))
                                (PadicExt.zero (tw, dp)) h
                              val mpTr = PadicExt.minPoly (tw, trH)
                            in
                              if Vector.length mpTr - 1 = targetD then
                                SOME (targetD, trH,
                                      RatPoly.fromCoeffs (Vector.map (fn c => Padic.lift (qp, c)) mpTr))
                              else
                                let
                                  val nmH = List.foldl (fn (idx, acc) =>
                                    PadicExt.mul (tw, acc, autoApply (Vector.sub (elems, idx), sd)))
                                    (PadicExt.one tw) h
                                  val mpNm = PadicExt.minPoly (tw, nmH)
                                in
                                  if Vector.length mpNm - 1 = targetD then
                                    SOME (targetD, nmH,
                                          RatPoly.fromCoeffs (Vector.map (fn c => Padic.lift (qp, c)) mpNm))
                                  else trySeeds rest
                                end
                            end
                    in
                      trySeeds seeds
                    end
                end
            in
              List.mapPartial fixedFieldOf allSubs
            end

          (* Van Hoeij-Klueners factorization of defPoly over L[X] for non-Galois intermediate subfields *)
          val factorCands : (int * elt * RatPoly.t) list =
            if #isGalois ag orelse n <= 2 orelse n > 8 then []
            else
              let
                val defInL = Vector.tabulate (n + 1, fn i =>
                  PadicExt.fromRat (tw, RatPoly.coeff (#defPoly k, i)))
                val (_, facs) = PadicExt.factor (tw, defInL)
                val facPolys = List.map #1 facs
                val gL = #genTower k
                (* Identify the factor (X - gen) and the remaining factors *)
                val (linFacs, otherFacs) = List.partition (fn fp =>
                  Vector.length fp = 2 andalso
                  PadicExt.isZero (PadicExt.evalPoly (tw, fp, gL))) facPolys
                val _ = tol
              in
                case linFacs of
                  [] => []
                | linF :: _ =>
                    if List.length otherFacs > 8 then []
                    else
                      let
                        val ringL = #ring (PadicExt.fieldCtx tw)
                        fun subsets [] = [[]]
                          | subsets (x :: xs) =
                              let val ss = subsets xs
                              in ss @ List.map (fn s => x :: s) ss end
                        val subSets = subsets otherFacs
                        fun checkSub (fs : elt PolyCtx.poly list) : (int * elt * RatPoly.t) option =
                          let
                            val h = List.foldl (fn (fp, acc) => PolyCtx.mul ringL (acc, fp)) linF fs
                            val dh = Vector.length h - 1
                          in
                            if dh <= 1 orelse dh >= n orelse n mod dh <> 0 then NONE
                            else
                              let
                                val targetD = n div dh
                                fun tryCoeffs i =
                                  if i >= dh then NONE
                                  else
                                    let
                                      val ci = Vector.sub (h, i)
                                      val mp = PadicExt.minPoly (tw, ci)
                                    in
                                      if Vector.length mp - 1 = targetD then
                                        SOME (targetD, ci,
                                              RatPoly.fromCoeffs (Vector.map (fn c => Padic.lift (qp, c)) mp))
                                      else tryCoeffs (i + 1)
                                    end
                              in
                                tryCoeffs 0
                              end
                          end
                      in
                        List.mapPartial checkSub subSets
                      end
              end
        in
          baseEntry :: fullEntry :: (unramCands @ galoisCands @ factorCands)
        end

      (* Deduplicate candidates generating the same subfield of L *)
      fun dedup ([], acc) = List.rev acc
        | dedup ((d, prim, rp) :: rest, acc) =
            if List.exists (fn (d0, prim0, _) => d0 = d andalso sameSubfield (d, prim, prim0)) acc then
              dedup (rest, acc)
            else
              dedup (rest, (d, prim, rp) :: acc)

      val uniqueCands = dedup (candidates, [])

      fun buildInfo (d : int, prim : elt, rp : RatPoly.t) : subfield_info =
        let
          val sf =
            if d = 1 then fromTower (PadicExt.baseField (p, mode))
            else if d = n then k
            else
              fromRatPoly (p, rp, mode)
              handle MathError.Error _ => fromTower (PadicExt.baseField (p, mode))
        in
          {
            subfield = sf,
            degree = d,
            definingPoly = rp,
            primitiveElt = prim,
            embedding = makeEmbedding (sf, prim)
          }
        end

      val infos = List.map buildInfo uniqueCands
      (* Sort by ascending degree *)
      fun insertSort (x : subfield_info, []) = [x]
        | insertSort (x, y :: ys) =
            if #degree x <= #degree y then x :: y :: ys
            else y :: insertSort (x, ys)
    in
      List.foldl insertSort [] infos
    end

  (* ---- Completions of a number field Q[x]/(F) at prime p ---- *)

  fun completionsAtPrime (poly : IntPoly.t, p : IntInf.int, mode : PadicExt.prec_mode)
        : completion_info list =
    let
      val qp = Padic.makeField p
      val d = IntPoly.degree poly
      val () =
        if d < 1 then
          MathError.raiseError (MathError.Domain, "LocalField.completionsAtPrime",
            "polynomial degree must be >= 1")
        else ()
      val reqPrec = modePrec mode
      val discP = vpInt (IntInf.abs (IntPoly.disc poly), p)
      val facPrec = Int.max (reqPrec + 6, 2 * discP + 10)
      val facs = PadicPoly.factorPadic (qp, poly, facPrec)
      fun makeComp (fp : Padic.t PolyCtx.poly, _ : int) : completion_info =
        let
          val lf = fromPadicPoly (qp, fp, mode)
        in
          {
            localField = lf,
            factor = fp,
            ramIndex = ramIndex lf,
            inertiaDeg = inertiaDeg lf,
            embed = fn g => fromRatPolyElt (lf, g)
          }
        end
    in
      List.map makeComp facs
    end
end
