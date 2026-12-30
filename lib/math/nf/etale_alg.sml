(* Finite etale Q-algebras `A = prod_{i=1}^r K_i`, orders, fractional ideals,
   colon ideals, multiplicator rings, overorders, weak equivalence classes,
   Picard groups, ideal class monoids `ICM(O)`, and exact ideal isomorphism
   testing (Magma V2.29 Chapter H42, Stefano Marseglia's algorithms).

   Implements: ETALE_ALG *)

structure EtaleAlg :> ETALE_ALG =
struct
  structure R = Rational

  (* ---- Public types ---- *)

  datatype elt = Elt of Nf.elt vector

  type t = {
    fields : Nf.t vector,
    degs : int vector,
    offsets : int vector,
    dim : int,
    defPoly : IntPoly.t option,
    primElt : elt option,
    disc : IntInf.int
  }

  type order = {
    alg : t,
    basisMat : IntMat.t,
    index : IntInf.int
  }

  datatype ideal = Idl of {
    hnf : IntMat.t,
    den : IntInf.int
  }

  type picard_data = {
    order : order,
    group : AbelianGroup.t,
    gens : ideal list,
    elements : ideal list,
    isPrincipal : ideal -> elt option
  }

  type icm_entry = {
    ideal : ideal,
    multiplicatorRing : order,
    isInvertibleInOrder : bool
  }

  type icm_data = {
    order : order,
    overorders : order list,
    weakClasses : ideal list,
    classes : icm_entry list,
    size : int
  }

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val twoI : IntInf.int = IntInf.fromInt 2
  val threeI : IntInf.int = IntInf.fromInt 3

  (* ---- Integer & F_p helpers ---- *)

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

  fun invModInf (a : IntInf.int, m : IntInf.int) : IntInf.int =
    let
      val {g, u, ...} = FactorInt.gcdExt (IntInf.mod (a, m), m)
    in
      if g <> oneI then
        MathError.raiseError (MathError.DivByZero, "EtaleAlg.invModInf",
          "residue is not invertible modulo modulus")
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
        fromRational = fn q => norm (IntInf.* (R.num q, invModInf (R.den q, p)))
      }
    end

  (* ---- Algebra construction & inspection ---- *)

  fun buildAlg (fields : Nf.t list, defPoly : IntPoly.t option, primElt : elt option) : t =
    if List.null fields then
      MathError.raiseError (MathError.Domain, "EtaleAlg.fromFields",
        "etale algebra requires at least one component field")
    else
      let
        val fVec = Vector.fromList fields
        val degs = Vector.map Nf.degree fVec
        val r = Vector.length fVec
        val offsArr = Array.array (r, 0)
        fun fillOff (i, acc) =
          if i >= r then acc
          else (Array.update (offsArr, i, acc); fillOff (i + 1, acc + Vector.sub (degs, i)))
        val dim = fillOff (0, 0)
        val offsets = Vector.tabulate (r, fn i => Array.sub (offsArr, i))
        val disc = Vector.foldl (fn (k, acc) => IntInf.* (acc, Nf.fieldDisc k)) oneI fVec
      in
        {
          fields = fVec,
          degs = degs,
          offsets = offsets,
          dim = dim,
          defPoly = defPoly,
          primElt = primElt,
          disc = disc
        }
      end

  fun fromFields (fields : Nf.t list) : t =
    buildAlg (fields, NONE, NONE)

  fun fromPoly (poly : IntPoly.t, prec : int) : t =
    if IntPoly.degree poly < 1 then
      MathError.raiseError (MathError.Domain, "EtaleAlg.fromPoly",
        "defining polynomial must have degree >= 1")
    else
      let
        val (_, facs) = PolyFactor.factorIntPoly poly
        val () = List.app (fn (_, mult) =>
          if mult <> 1 then
            MathError.raiseError (MathError.Domain, "EtaleAlg.fromPoly",
              "defining polynomial of an etale algebra must be squarefree")
          else ()) facs
        val compPairs = List.map (fn (fi, _) =>
          let
            val lc = IntPoly.lead fi
            val fiMonic = if lc = oneI then fi else IntPoly.toMonic fi
            val ki = Nf.init {poly = fiMonic, prec = prec, partialMaxOrder = false}
            (* Root of fi is (root of fiMonic) / lc *)
            val rootI = Nf.algToBasis (ki, RatPoly.scale (R.make (oneI, lc), RatPoly.x))
          in
            (ki, rootI)
          end) facs
        val fields = List.map #1 compPairs
        val prim = Elt (Vector.fromList (List.map #2 compPairs))
      in
        buildAlg (fields, SOME poly, SOME prim)
      end

  fun fromRatPoly (poly : RatPoly.t, prec : int) : t =
    if RatPoly.degree poly < 1 then
      MathError.raiseError (MathError.Domain, "EtaleAlg.fromRatPoly",
        "defining polynomial must have degree >= 1")
    else
      let val (pInt, _) = RatPoly.clearDenom poly in
        fromPoly (pInt, prec)
      end

  fun dimension (a : t) : int = #dim a
  fun numComponents (a : t) : int = Vector.length (#fields a)
  fun components (a : t) : Nf.t list =
    List.tabulate (Vector.length (#fields a), fn i => Vector.sub (#fields a, i))
  fun definingPolyOpt (a : t) : IntPoly.t option = #defPoly a
  fun primitiveEltOpt (a : t) : elt option = #primElt a
  fun discriminant (a : t) : IntInf.int = #disc a

  (* ---- Elements and componentwise arithmetic ---- *)

  fun zero (a : t) : elt = Elt (Vector.map Nf.zero (#fields a))
  fun one (a : t) : elt = Elt (Vector.map Nf.one (#fields a))

  fun idempotents (a : t) : elt list =
    let
      val r = numComponents a
      val fs = #fields a
    in
      List.tabulate (r, fn i =>
        Elt (Vector.tabulate (r, fn j =>
          if i = j then Nf.one (Vector.sub (fs, j)) else Nf.zero (Vector.sub (fs, j)))))
    end

  fun fromRat (a : t, q : R.t) : elt =
    Elt (Vector.map (fn k => Nf.algToBasis (k, RatPoly.const q)) (#fields a))

  fun fromInt (a : t, n : IntInf.int) : elt =
    fromRat (a, R.fromIntInf n)

  fun fromComponents (a : t, cs : Nf.elt list) : elt =
    let
      val r = numComponents a
      val () =
        if List.length cs <> r then
          MathError.raiseError (MathError.DimensionMismatch, "EtaleAlg.fromComponents",
            "component count does not match algebra")
        else ()
      val v = Vector.fromList cs
      val () = Vector.appi (fn (i, x) =>
        if Vector.length (Nf.toCoords x) <> Vector.sub (#degs a, i) then
          MathError.raiseError (MathError.DimensionMismatch, "EtaleAlg.fromComponents",
            "component element degree does not match component field")
        else ()) v
    in
      Elt v
    end

  fun toComponents (Elt v : elt) : Nf.elt list =
    List.tabulate (Vector.length v, fn i => Vector.sub (v, i))

  fun toCoords (Elt v : elt) : R.t vector =
    Vector.concat (List.tabulate (Vector.length v, fn i => Nf.toCoords (Vector.sub (v, i))))

  fun fromCoords (a : t, coords : R.t vector) : elt =
    if Vector.length coords <> #dim a then
      MathError.raiseError (MathError.DimensionMismatch, "EtaleAlg.fromCoords",
        "coordinate vector length does not match algebra dimension")
    else
      Elt (Vector.tabulate (numComponents a, fn i =>
        let
          val off = Vector.sub (#offsets a, i)
          val d = Vector.sub (#degs a, i)
        in
          Nf.fromCoords (Vector.tabulate (d, fn j => Vector.sub (coords, off + j)))
        end))

  fun nfIsZero (x : Nf.elt) : bool =
    Vector.all R.isZero (Nf.toCoords x)

  fun isZero (Elt v : elt) : bool = Vector.all nfIsZero v
  fun equal (Elt x : elt, Elt y : elt) : bool = x = y

  fun isUnit (Elt v : elt) : bool =
    Vector.all (fn x => not (nfIsZero x)) v

  fun add (a : t, Elt x : elt, Elt y : elt) : elt =
    Elt (Vector.tabulate (numComponents a, fn i =>
      Nf.eltAdd (Vector.sub (#fields a, i), Vector.sub (x, i), Vector.sub (y, i))))

  fun sub (a : t, Elt x : elt, Elt y : elt) : elt =
    Elt (Vector.tabulate (numComponents a, fn i =>
      Nf.eltSub (Vector.sub (#fields a, i), Vector.sub (x, i), Vector.sub (y, i))))

  fun neg (a : t, x : elt) : elt = sub (a, zero a, x)

  fun scale (a : t, q : R.t, x : elt) : elt =
    fromCoords (a, Vector.map (fn c => R.* (q, c)) (toCoords x))

  fun mul (a : t, Elt x : elt, Elt y : elt) : elt =
    Elt (Vector.tabulate (numComponents a, fn i =>
      Nf.eltMul (Vector.sub (#fields a, i), Vector.sub (x, i), Vector.sub (y, i))))

  fun invOpt (a : t, Elt x : elt) : elt option =
    if not (isUnit (Elt x)) then NONE
    else
      SOME (Elt (Vector.tabulate (numComponents a, fn i =>
        let val k = Vector.sub (#fields a, i) in
          Nf.eltDiv (k, Nf.one k, Vector.sub (x, i))
        end)))

  fun inv (a : t, x : elt) : elt =
    case invOpt (a, x) of
      SOME y => y
    | NONE => MathError.raiseError (MathError.DivByZero, "EtaleAlg.inv",
                "element is a zero-divisor and not invertible in etale algebra")

  fun pow (a : t, x : elt, e : IntInf.int) : elt =
    let
      fun go (base, k, acc) =
        if IntInf.<= (k, zeroI) then acc
        else
          let
            val acc' = if IntInf.andb (k, oneI) <> zeroI then mul (a, acc, base) else acc
            val half = IntInf.~>> (k, 0w1)
          in
            if IntInf.<= (half, zeroI) then acc'
            else go (mul (a, base, base), half, acc')
          end
    in
      if e = zeroI then one a
      else if IntInf.< (e, zeroI) then go (inv (a, x), IntInf.~ e, one a)
      else go (x, e, one a)
    end

  fun trace (a : t, Elt x : elt) : R.t =
    let
      val r = numComponents a
      fun go (i, acc) =
        if i >= r then acc
        else go (i + 1, R.+ (acc, Nf.eltTrace (Vector.sub (#fields a, i), Vector.sub (x, i))))
    in
      go (0, R.zero)
    end

  fun norm (a : t, Elt x : elt) : R.t =
    let
      val r = numComponents a
      fun go (i, acc) =
        if i >= r then acc
        else go (i + 1, R.* (acc, Nf.eltNorm (Vector.sub (#fields a, i), Vector.sub (x, i))))
    in
      go (0, R.one)
    end

  fun rightMulMat (a : t, b : elt) : RatMat.t =
    let
      val n = #dim a
    in
      RatMat.fromRows (Vector.tabulate (n, fn i =>
        let
          val ei = fromCoords (a, Vector.tabulate (n, fn j => if i = j then R.one else R.zero))
        in
          toCoords (mul (a, ei, b))
        end))
    end

  fun charPoly (a : t, x : elt) : RatPoly.t =
    RatMat.charPoly (rightMulMat (a, x))

  fun minPoly (a : t, x : elt) : RatPoly.t =
    RatMat.minPoly (rightMulMat (a, x))

  fun compareElt (x : elt, y : elt) : General.order =
    let
      val cx = toCoords x
      val cy = toCoords y
      val n = Vector.length cx
      fun go i =
        if i >= n then EQUAL
        else
          case R.compare (Vector.sub (cx, i), Vector.sub (cy, i)) of
            EQUAL => go (i + 1)
          | ord => ord
    in
      case Int.compare (n, Vector.length cy) of
        EQUAL => go 0
      | ord => ord
    end

  fun eltToString (x : elt) : string =
    let
      val cs = toCoords x
      val n = Vector.length cs
      val parts = List.tabulate (n, fn i => R.toString (Vector.sub (cs, i)))
    in
      "(" ^ String.concatWith ", " parts ^ ")"
    end

  fun ringCtx (a : t) : elt RingCtx.ring_ctx =
    {
      name = "EtaleAlg(dim=" ^ Int.toString (#dim a) ^ ")",
      isCommutative = true,
      characteristic = zeroI,
      zero = zero a,
      one = one a,
      isZero = isZero,
      equal = equal,
      compare = compareElt,
      toString = eltToString,
      add = fn (x, y) => add (a, x, y),
      sub = fn (x, y) => sub (a, x, y),
      neg = fn x => neg (a, x),
      mul = fn (x, y) => mul (a, x, y),
      fromInt = fn n => fromInt (a, n),
      invOpt = fn x => invOpt (a, x)
    }

  (* ---- Lattices, ideals, orders, colon ideals, and trace dual ---- *)

  fun eltIsIntegral (x : elt) : bool =
    Vector.all (fn c => R.den c = oneI) (toCoords x)

  fun eltToIntRow (x : elt) : IntInf.int vector =
    Vector.map (fn c =>
      if R.den c <> oneI then
        MathError.raiseError (MathError.Domain, "EtaleAlg.eltToIntRow",
          "element is not integral in O_A")
      else R.num c) (toCoords x)

  fun intRowToElt (a : t, row : IntInf.int vector) : elt =
    fromCoords (a, Vector.map R.fromIntInf row)

  fun scaledRowToElt (a : t, row : IntInf.int vector, den : IntInf.int) : elt =
    fromCoords (a, Vector.map (fn c => R.make (c, den)) row)

  fun canonicalIdeal (a : t, gens : elt list) : ideal =
    let
      val n = #dim a
      val commonDen = List.foldl (fn (x, acc) =>
        Vector.foldl (fn (c, ac) => lcmInf (ac, R.den c)) acc (toCoords x)) oneI gens
      val rows = Vector.fromList (List.map (fn x =>
        Vector.map (fn c => R.num (R.* (c, R.fromIntInf commonDen))) (toCoords x)) gens)
      val hFull = IntMat.hnf (IntMat.fromRows rows)
      val rk = IntMat.rank hFull
      val () =
        if rk <> n then
          MathError.raiseError (MathError.Domain, "EtaleAlg.canonicalIdeal",
            "generators do not span a full-rank lattice in A")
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
      Idl {hnf = hOut, den = denOut}
    end

  fun idealBasisElts (a : t, Idl {hnf, den} : ideal) : elt vector =
    Vector.map (fn r => scaledRowToElt (a, r, den)) (IntMat.toRows hnf)

  fun ratRowMatOfIdeal (Idl {hnf, den} : ideal) : RatMat.t =
    let val invD = R.make (oneI, den) in
      RatMat.fromRows (Vector.map (fn row =>
        Vector.map (fn c => R.* (R.fromIntInf c, invD)) row) (IntMat.toRows hnf))
    end

  fun idealToMatrix (Idl {hnf, den} : ideal) : IntMat.t * IntInf.int = (hnf, den)
  fun idealEqual (i1 : ideal, i2 : ideal) : bool = i1 = i2

  fun idealContains (idl as Idl {hnf, ...} : ideal, x : elt) : bool =
    let
      val n = IntMat.rows hnf
      val cs = toCoords x
    in
      if Vector.length cs <> n then false
      else
        let
          val bMat = ratRowMatOfIdeal idl
          val xRow = RatMat.fromRows (Vector.fromList [cs])
        in
          case RatMat.solveOpt (bMat, xRow) of
            NONE => false
          | SOME sol =>
              Vector.all (fn c => R.den c = oneI) (Vector.sub (RatMat.toRows sol, 0))
        end
    end

  fun idealSubset (i1 as Idl {hnf = h1, ...}, i2 as Idl {hnf = h2, ...}) : bool =
    let
      val n = IntMat.rows h1
    in
      if IntMat.rows h2 <> n then false
      else
        let
          val b1 = ratRowMatOfIdeal i1
          val b2 = ratRowMatOfIdeal i2
        in
          case RatMat.solveOpt (b2, b1) of
            NONE => false
          | SOME sol =>
              Vector.all (fn row => Vector.all (fn c => R.den c = oneI) row) (RatMat.toRows sol)
        end
    end

  fun idealAdd (a : t, i1 : ideal, i2 : ideal) : ideal =
    let
      val e1 = idealBasisElts (a, i1)
      val e2 = idealBasisElts (a, i2)
      val l1 = List.tabulate (Vector.length e1, fn i => Vector.sub (e1, i))
      val l2 = List.tabulate (Vector.length e2, fn i => Vector.sub (e2, i))
    in
      canonicalIdeal (a, l1 @ l2)
    end

  fun idealMul (a : t, i1 : ideal, i2 : ideal) : ideal =
    let
      val n = #dim a
      val e1 = idealBasisElts (a, i1)
      val e2 = idealBasisElts (a, i2)
      val prods = List.concat (List.tabulate (n, fn i =>
        List.tabulate (n, fn j => mul (a, Vector.sub (e1, i), Vector.sub (e2, j)))))
    in
      canonicalIdeal (a, prods)
    end

  fun idealIntersect (a : t, Idl {hnf = h1, den = d1}, Idl {hnf = h2, den = d2}) : ideal =
    let
      val n = #dim a
      val d = lcmInf (d1, d2)
      val s1 = IntInf.quot (d, d1)
      val s2 = IntInf.quot (d, d2)
      val m1 = IntMat.scale (s1, h1)
      val m2 = IntMat.scale (s2, h2)
      val blk = IntMat.tabulate (2 * n, 2 * n, fn (i, j) =>
        if i < n then
          if j < n then IntMat.sub (m1, i, j) else IntMat.sub (m1, i, j - n)
        else
          if j < n then IntMat.sub (m2, i - n, j) else zeroI)
      val hBlk = IntMat.hnf blk
      val interElts = List.tabulate (n, fn i =>
        scaledRowToElt (a, Vector.tabulate (n, fn j => IntMat.sub (hBlk, n + i, n + j)), d))
    in
      canonicalIdeal (a, interElts)
    end

  fun idealScale (a : t, x : elt, idl : ideal) : ideal =
    if not (isUnit x) then
      MathError.raiseError (MathError.DivByZero, "EtaleAlg.idealScale",
        "scaling element must be a unit in A^*")
    else
      let
        val bas = idealBasisElts (a, idl)
        val scaled = List.tabulate (Vector.length bas, fn i => mul (a, x, Vector.sub (bas, i)))
      in
        canonicalIdeal (a, scaled)
      end

  fun idealIndex (Idl {hnf = h1, den = d1}, Idl {hnf = h2, den = d2}) : R.t =
    let
      val n = IntMat.rows h1
      val det1 = IntInf.abs (IntMat.det h1)
      val det2 = IntInf.abs (IntMat.det h2)
      (* vol(i2) / vol(i1) = (det2 / d2^n) / (det1 / d1^n) = det2 * d1^n / (det1 * d2^n) *)
    in
      R.make (IntInf.* (det2, powInf (d1, n)), IntInf.* (det1, powInf (d2, n)))
    end

  fun colonIdeal (a : t, i1 : ideal, i2 : ideal) : ideal =
    let
      val n = #dim a
      val b1 = ratRowMatOfIdeal i1
      val b1Inv =
        case RatMat.invOpt b1 of
          SOME m => m
        | NONE => MathError.raiseError (MathError.Singular, "EtaleAlg.colonIdeal",
                    "ideal basis matrix is singular")
      val gens2 = idealBasisElts (a, i2)
      val cMats = List.tabulate (n, fn j =>
        RatMat.mul (rightMulMat (a, Vector.sub (gens2, j)), b1Inv))
      val allRows = Vector.fromList (List.concat (List.map (fn cm =>
        let val ct = RatMat.transpose cm in
          List.tabulate (n, fn i => Vector.sub (RatMat.toRows ct, i))
        end) cMats))
      val (ctInt, denC) = RatMat.clearDenom (RatMat.fromRows allRows)
      val hFull = IntMat.hnf ctInt
      val gInt = IntMat.fromRows (Vector.tabulate (n, fn i => Vector.sub (IntMat.toRows hFull, i)))
      val gRat = RatMat.scale (R.make (oneI, denC), RatMat.fromIntMat gInt)
      val dualMat =
        case RatMat.invOpt gRat of
          SOME invG => RatMat.transpose invG
        | NONE => MathError.raiseError (MathError.Singular, "EtaleAlg.colonIdeal",
                    "colon dual lattice matrix is singular")
      val basisElts = List.tabulate (n, fn i =>
        fromCoords (a, Vector.sub (RatMat.toRows dualMat, i)))
    in
      canonicalIdeal (a, basisElts)
    end

  fun maximalOrder (a : t) : order =
    {alg = a, basisMat = IntMat.identity (#dim a), index = oneI}

  fun orderAsIdeal (ord : order) : ideal =
    Idl {hnf = #basisMat ord, den = oneI}

  fun isOrder (a : t, mat : RatMat.t) : bool =
    let
      val n = #dim a
    in
      if RatMat.cols mat <> n orelse RatMat.rows mat < n then false
      else
        let
          val elts = List.tabulate (RatMat.rows mat, fn i =>
            fromCoords (a, Vector.sub (RatMat.toRows mat, i)))
        in
          if not (List.all eltIsIntegral elts) then false
          else
            let
              val intRows = Vector.fromList (List.map eltToIntRow elts)
              val hFull = IntMat.hnf (IntMat.fromRows intRows)
            in
              if IntMat.rank hFull <> n then false
              else
                let
                  val h = IntMat.fromRows (Vector.tabulate (n, fn i =>
                    Vector.sub (IntMat.toRows hFull, i)))
                  val idl = Idl {hnf = h, den = oneI}
                in
                  if not (idealContains (idl, one a)) then false
                  else
                    let
                      val bas = idealBasisElts (a, idl)
                      fun chk (i, j) =
                        if i >= n then true
                        else if j >= n then chk (i + 1, i + 1)
                        else if idealContains (idl, mul (a, Vector.sub (bas, i), Vector.sub (bas, j))) then
                          chk (i, j + 1)
                        else false
                    in
                      chk (0, 0)
                    end
                end
            end
        end
    end

  fun orderFromIntHnf (a : t, h : IntMat.t) : order =
    let
      val n = #dim a
      val hCanon = IntMat.hnf h
      val () =
        if IntMat.rows hCanon < n orelse IntMat.cols hCanon <> n orelse IntMat.rank hCanon <> n then
          MathError.raiseError (MathError.Domain, "EtaleAlg.orderFromIntHnf",
            "order lattice does not have full rank")
        else ()
      val hSq = IntMat.fromRows (Vector.tabulate (n, fn i => Vector.sub (IntMat.toRows hCanon, i)))
      val idx = IntInf.abs (IntMat.det hSq)
    in
      {alg = a, basisMat = hSq, index = idx}
    end

  fun orderFromBasis (a : t, mat : RatMat.t) : order =
    if not (isOrder (a, mat)) then
      MathError.raiseError (MathError.Domain, "EtaleAlg.orderFromBasis",
        "matrix does not span a valid unital full-rank order in A")
    else
      let
        val (mInt, den) = RatMat.clearDenom mat
        val mExact =
          if den = oneI then mInt
          else IntMat.tabulate (IntMat.rows mInt, IntMat.cols mInt, fn (i, j) =>
            IntInf.quot (IntMat.sub (mInt, i, j), den))
      in
        orderFromIntHnf (a, mExact)
      end

  fun orderFromGens (a : t, gens : elt list) : order =
    let
      val n = #dim a
      val () = List.app (fn g =>
        if not (eltIsIntegral g) then
          MathError.raiseError (MathError.Domain, "EtaleAlg.orderFromGens",
            "order generator must be integral in O_A")
        else ()) gens
      val initRows = eltToIntRow (one a) :: List.map eltToIntRow gens
      fun hnfNonZero (rs : IntInf.int vector list) : IntInf.int vector list =
        let
          val m = IntMat.hnf (IntMat.fromRows (Vector.fromList rs))
          val rCount = IntMat.rows m
          val rowsVec = IntMat.toRows m
          fun collect (i, acc) =
            if i >= rCount then List.rev acc
            else
              let val rw = Vector.sub (rowsVec, i) in
                if Vector.all (fn x => x = zeroI) rw then collect (i + 1, acc)
                else collect (i + 1, rw :: acc)
              end
        in
          collect (0, [])
        end
      fun closeLoop (curRows : IntInf.int vector list, iter : int) : IntInf.int vector list =
        if iter > 200 then
          MathError.raiseError (MathError.Budget, "EtaleAlg.orderFromGens",
            "order closure exceeded iteration budget")
        else
          let
            val elts = List.map (fn r => intRowToElt (a, r)) curRows
            val prods = List.concat (List.map (fn x =>
              List.map (fn y => eltToIntRow (mul (a, x, y))) elts) elts)
            val nextRows = hnfNonZero (curRows @ prods)
          in
            if nextRows = curRows then curRows
            else closeLoop (nextRows, iter + 1)
          end
      val finalRows = closeLoop (hnfNonZero initRows, 0)
    in
      if List.length finalRows <> n then
        MathError.raiseError (MathError.Domain, "EtaleAlg.orderFromGens",
          "generated subring does not have full rank dim_Q(A)")
      else
        orderFromIntHnf (a, IntMat.fromRows (Vector.fromList finalRows))
    end

  fun equationOrder (a : t) : order =
    case (#defPoly a, #primElt a) of
      (SOME poly, SOME alpha) =>
        if IntPoly.lead poly <> oneI then
          MathError.raiseError (MathError.Domain, "EtaleAlg.equationOrder",
            "defining polynomial must be monic for equation order Z[x]/(f)")
        else
          let
            val n = #dim a
            val powers = List.tabulate (n, fn i => pow (a, alpha, IntInf.fromInt i))
          in
            orderFromGens (a, powers)
          end
    | _ =>
        MathError.raiseError (MathError.Domain, "EtaleAlg.equationOrder",
          "equationOrder requires an algebra constructed from a monic integral polynomial")

  fun orderAlg (ord : order) : t = #alg ord
  fun orderBasisMat (ord : order) : IntMat.t = #basisMat ord
  fun orderBasis (ord : order) : elt vector = idealBasisElts (#alg ord, orderAsIdeal ord)
  fun orderIndex (ord : order) : IntInf.int = #index ord
  fun orderDisc (ord : order) : IntInf.int =
    IntInf.* (IntInf.* (#index ord, #index ord), #disc (#alg ord))

  fun orderEqual (o1 : order, o2 : order) : bool =
    #basisMat o1 = #basisMat o2

  fun orderSubset (o1 : order, o2 : order) : bool =
    idealSubset (orderAsIdeal o1, orderAsIdeal o2)

  fun orderContains (ord : order, x : elt) : bool =
    idealContains (orderAsIdeal ord, x)

  fun idealFromGens (ord : order, gens : elt list) : ideal =
    let
      val a = #alg ord
      val ob = orderBasis ord
      val n = #dim a
      val allGens = List.concat (List.map (fn g =>
        List.tabulate (n, fn i => mul (a, g, Vector.sub (ob, i)))) gens)
    in
      canonicalIdeal (a, allGens)
    end

  fun idealAddGens (ord : order, baseIdl : ideal, extraGens : elt list) : ideal =
    let
      val a = #alg ord
      val ob = orderBasis ord
      val n = #dim a
      val baseBas = idealBasisElts (a, baseIdl)
      val baseList = List.tabulate (Vector.length baseBas, fn i => Vector.sub (baseBas, i))
      val extraProds = List.concat (List.map (fn g =>
        List.tabulate (n, fn i => mul (a, g, Vector.sub (ob, i)))) extraGens)
    in
      canonicalIdeal (a, baseList @ extraProds)
    end

  fun idealFromBasis (ord : order, mat : RatMat.t) : ideal =
    let
      val a = #alg ord
      val n = #dim a
      val () =
        if RatMat.cols mat <> n orelse RatMat.rows mat < n then
          MathError.raiseError (MathError.DimensionMismatch, "EtaleAlg.idealFromBasis",
            "basis matrix dimensions do not match algebra dimension")
        else ()
      val elts = List.tabulate (RatMat.rows mat, fn i =>
        fromCoords (a, Vector.sub (RatMat.toRows mat, i)))
      val idl = canonicalIdeal (a, elts)
      val ob = orderBasis ord
      val bas = idealBasisElts (a, idl)
      fun checkClosed (i, j) =
        if i >= n then ()
        else if j >= n then checkClosed (i + 1, 0)
        else if not (idealContains (idl, mul (a, Vector.sub (ob, i), Vector.sub (bas, j)))) then
          MathError.raiseError (MathError.Domain, "EtaleAlg.idealFromBasis",
            "lattice is not closed under multiplication by order")
        else checkClosed (i, j + 1)
      val () = checkClosed (0, 0)
    in
      idl
    end

  fun conductor (ord : order) : ideal =
    let
      val a = #alg ord
      val maxIdl = Idl {hnf = IntMat.identity (#dim a), den = oneI}
    in
      colonIdeal (a, orderAsIdeal ord, maxIdl)
    end

  fun multiplicatorRing (a : t, idl : ideal) : order =
    let
      val Idl {hnf, den} = colonIdeal (a, idl, idl)
      val () =
        if den <> oneI then
          MathError.raiseError (MathError.Domain, "EtaleAlg.multiplicatorRing",
            "multiplicator ring must lie inside maximal order O_A")
        else ()
    in
      orderFromIntHnf (a, hnf)
    end

  fun isInvertible (ord : order, idl : ideal) : bool =
    let
      val a = #alg ord
      val oIdl = orderAsIdeal ord
      val invCand = colonIdeal (a, oIdl, idl)
    in
      idealEqual (idealMul (a, idl, invCand), oIdl)
    end

  fun traceDual (ord : order) : ideal =
    let
      val a = #alg ord
      val n = #dim a
      val stdBas = Vector.tabulate (n, fn i =>
        fromCoords (a, Vector.tabulate (n, fn j => if i = j then R.one else R.zero)))
      val gram = RatMat.fromRows (Vector.tabulate (n, fn i =>
        Vector.tabulate (n, fn j => trace (a, mul (a, Vector.sub (stdBas, i), Vector.sub (stdBas, j))))))
      val bMat = RatMat.fromIntMat (#basisMat ord)
      val gBt = RatMat.mul (gram, RatMat.transpose bMat)
      val invGBt =
        case RatMat.invOpt gBt of
          SOME m => m
        | NONE => MathError.raiseError (MathError.Singular, "EtaleAlg.traceDual",
                    "trace Gram matrix is singular")
      val rows = List.tabulate (n, fn i => fromCoords (a, Vector.sub (RatMat.toRows invGBt, i)))
    in
      canonicalIdeal (a, rows)
    end

  fun isGorenstein (ord : order) : bool =
    isInvertible (ord, traceDual ord)

  fun isWeaklyEquivalent (a : t, i1 : ideal, i2 : ideal) : bool =
    let
      val c1 = colonIdeal (a, i1, i2)
      val c2 = colonIdeal (a, i2, i1)
    in
      idealContains (idealMul (a, c1, c2), one a)
    end

  (* ---- Finite F_p-algebra machinery (shared by overorders, weak classes, Picard) ---- *)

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
                oneV : IntInf.int vector, x : IntInf.int vector, e : IntInf.int)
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
      go (x, e, oneV)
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
          val basisVecs = Vector.tabulate (dim, fn i =>
            Vector.tabulate (dim, fn j => if i = j then oneI else zeroI))
          fun isZeroVec v = Vector.all (fn c => IntInf.mod (c, p) = zeroI) v
          fun scaleAdd (c : IntInf.int, u : IntInf.int vector, v : IntInf.int vector) =
            Vector.tabulate (dim, fn i =>
              IntInf.mod (IntInf.+ (IntInf.* (c, Vector.sub (u, i)), Vector.sub (v, i)), p))
          fun elemOfOrder (q : IntInf.int, e : int) : IntInf.int vector =
            let
              val qe = powInf (q, e)
              val cofac = IntInf.quot (qMinus1, qe)
              val qePrev = IntInf.quot (qe, q)
              fun trySeed seed =
                let
                  fun build (idx, rem, acc) =
                    if idx >= dim then acc
                    else
                      let
                        val coeff = IntInf.mod (IntInf.fromInt (rem + 1 + idx * 7), p)
                      in
                        build (idx + 1, (rem * 1103515245 + 12345) mod 2147483647,
                               scaleAdd (coeff, Vector.sub (basisVecs, idx), acc))
                      end
                  val cand =
                    if seed < dim then Vector.sub (basisVecs, seed)
                    else if seed < dim + 20 then
                      scaleAdd (IntInf.fromInt (seed - dim + 1), oneV, Vector.sub (basisVecs, seed mod dim))
                    else build (0, seed, Vector.tabulate (dim, fn _ => zeroI))
                in
                  if isZeroVec cand then trySeed (seed + 1)
                  else
                    let val y = fpAlgPow (p, mulFn, oneV, cand, cofac) in
                      if fpAlgPow (p, mulFn, oneV, y, qePrev) <> oneV then y
                      else trySeed (seed + 1)
                    end
                end
            in
              trySeed 0
            end
        in
          List.foldl (fn ((q, e), acc) => mulFn (acc, elemOfOrder (q, e))) oneV facs
        end
    end

  type etale_fp_comp = {
    idem : IntInf.int vector,
    primRootInComp : IntInf.int vector,
    unitInAlg : IntInf.int vector,
    deg : int
  }

  fun splitEtaleFpAlgebra (p : IntInf.int, dim : int,
                           mulFn : IntInf.int vector * IntInf.int vector -> IntInf.int vector,
                           oneV : IntInf.int vector) : etale_fp_comp list =
    let
      val fpCtx = fpFieldCtx p
      fun splitSub (basis : IntInf.int vector vector, subOne : IntInf.int vector) : etale_fp_comp list =
        let val d = Vector.length basis in
          if d = 0 then []
          else
            let
              fun toSubCoords v =
                case MatCtx.inverseImage fpCtx (basis, Vector.fromList [v]) of
                  SOME sol => Vector.sub (sol, 0)
                | NONE => MathError.raiseError (MathError.Domain, "EtaleAlg.splitSub", "outside subalgebra")
              fun fromSubCoords cs = matVecMulFp (p, cs, basis)
              fun subMul (u, v) = toSubCoords (mulFn (fromSubCoords u, fromSubCoords v))
              val subOneC = toSubCoords subOne
              val frobMinusId = Vector.tabulate (d, fn i =>
                let
                  val ei = Vector.tabulate (d, fn j => if i = j then oneI else zeroI)
                  val eiP = fpAlgPow (p, subMul, subOneC, ei, p)
                in
                  Vector.tabulate (d, fn j => IntInf.mod (IntInf.- (Vector.sub (eiP, j), Vector.sub (ei, j)), p))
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
                  [{idem = subOne, primRootInComp = primFull, unitInAlg = unitFull, deg = d}]
                end
              else
                let
                  fun isScalar v =
                    Option.isSome (MatCtx.inverseImage fpCtx (Vector.fromList [subOneC], Vector.fromList [v]))
                  fun findNonScalar i =
                    if i >= t then
                      MathError.raiseError (MathError.Domain, "EtaleAlg.splitSub", "no non-scalar in kerE")
                    else
                      let val v = Vector.sub (kerE, i) in
                        if isScalar v then findNonScalar (i + 1) else v
                      end
                  val v = findNonScalar 0
                  val mv = Vector.tabulate (d, fn i =>
                    subMul (Vector.tabulate (d, fn j => if i = j then oneI else zeroI), v))
                  val mp = MatCtx.minPoly fpCtx mv
                  val ffP = FiniteField.init (p, 1)
                  val mpFF = Vector.map (fn c => FiniteField.ofInt (ffP, c)) mp
                  val c0 =
                    case PolyCtx.rootsFiniteField (FiniteField.finiteFieldCtx ffP) mpFF of
                      (r, _) :: _ =>
                        let val cs = FiniteField.toCoeffs (ffP, r) in
                          if Vector.length cs = 0 then zeroI else Vector.sub (cs, 0)
                        end
                    | [] => MathError.raiseError (MathError.Domain, "EtaleAlg.splitSub", "no root in F_p")
                  val mShift = Vector.tabulate (d, fn i =>
                    Vector.tabulate (d, fn j =>
                      let val entry = Vector.sub (Vector.sub (mv, i), j) in
                        if i = j then IntInf.mod (IntInf.- (entry, c0), p) else entry
                      end))
                  val kBas = Vector.map fromSubCoords (MatCtx.ker fpCtx mShift)
                  val iBas = Vector.map fromSubCoords (MatCtx.image fpCtx mShift)
                  val combined = Vector.concat [kBas, iBas]
                  val solOne =
                    case MatCtx.inverseImage fpCtx (combined, Vector.fromList [subOne]) of
                      SOME s => Vector.sub (s, 0)
                    | NONE => MathError.raiseError (MathError.Singular, "EtaleAlg.splitSub", "split failed")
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

  (* Build quotient F_p-vector-space / F_p-algebra helper for lattice M / N where p*M <= N <= M *)
  fun makeFpQuotientSpace (a : t, p : IntInf.int, mIdl : ideal, nIdl : ideal)
        : {dim : int,
           reduce : elt -> IntInf.int vector,
           lift : IntInf.int vector -> elt,
           basisLifts : elt vector} =
    let
      val n = #dim a
      val mBas = idealBasisElts (a, mIdl)
      val mMat = ratRowMatOfIdeal mIdl
      fun toMCoords (x : elt) : IntInf.int vector =
        case RatMat.solveOpt (mMat, RatMat.fromRows (Vector.fromList [toCoords x])) of
          SOME s => Vector.map R.num (Vector.sub (RatMat.toRows s, 0))
        | NONE => MathError.raiseError (MathError.Domain, "EtaleAlg.toMCoords", "element outside lattice")
      fun fromMCoords (cs : IntInf.int vector) : elt =
        let
          fun go (i, acc) =
            if i >= n then acc
            else
              let val ci = Vector.sub (cs, i) in
                if ci = zeroI then go (i + 1, acc)
                else go (i + 1, add (a, acc, scale (a, R.fromIntInf ci, Vector.sub (mBas, i))))
              end
        in
          go (0, zero a)
        end
      val nRows = Vector.map toMCoords (idealBasisElts (a, nIdl))
      val fpCtx = fpFieldCtx p
      val ech = MatCtx.echelonForm fpCtx nRows
      val pivs = #pivots ech
      val pivList = List.tabulate (Vector.length pivs, fn i => Vector.sub (pivs, i))
      val freeCols = List.filter (fn j => not (List.exists (fn pv => pv = j) pivList))
        (List.tabulate (n, fn j => j))
      val d = List.length freeCols
      val freeVec = Vector.fromList freeCols
      val echMat = #echelon ech
      val rkEch = #rank ech
      fun reduceFn (x : elt) : IntInf.int vector =
        let
          val cs = toMCoords x
          val arr = Array.tabulate (n, fn i => IntInf.mod (Vector.sub (cs, i), p))
          fun elim r =
            if r >= rkEch then ()
            else
              let
                val pv = Vector.sub (pivs, r)
                val c = Array.sub (arr, pv)
              in
                if c <> zeroI then
                  let
                    val rw = Vector.sub (echMat, r)
                    fun subJ j =
                      if j >= n then ()
                      else
                        (Array.update (arr, j, IntInf.mod (IntInf.- (Array.sub (arr, j),
                           IntInf.* (c, Vector.sub (rw, j))), p));
                         subJ (j + 1))
                  in
                    subJ 0
                  end
                else ();
                elim (r + 1)
              end
          val () = elim 0
        in
          Vector.tabulate (d, fn i => Array.sub (arr, Vector.sub (freeVec, i)))
        end
      fun liftFn (v : IntInf.int vector) : elt =
        let
          val arr = Array.array (n, zeroI)
          val () = Vector.appi (fn (i, c) => Array.update (arr, Vector.sub (freeVec, i), c)) v
        in
          fromMCoords (Vector.tabulate (n, fn i => Array.sub (arr, i)))
        end
      val basLifts = Vector.tabulate (d, fn i => Vector.sub (mBas, Vector.sub (freeVec, i)))
    in
      {dim = d, reduce = reduceFn, lift = liftFn, basisLifts = basLifts}
    end

  fun orderModIdealUnitsAndPrimesAtPrime (ord : order, p : IntInf.int, ipIdl : ideal)
        : elt list * (ideal * int) list =
    (* Returns (unit gens of (ord / ipIdl)^*, list of (maxIdeal, resDegOverFp)) *)
    let
      val a = #alg ord
      val oIdl = orderAsIdeal ord
      val pOIdl = idealFromGens (ord, [fromInt (a, p)])
      val modPIdl = idealAdd (a, ipIdl, pOIdl)
      val qSpace = makeFpQuotientSpace (a, p, oIdl, modPIdl)
      val dBar = #dim qSpace
    in
      if dBar = 0 then ([], [])
      else
        let
          val fpCtx = fpFieldCtx p
          val redBar = #reduce qSpace
          val liftBar = #lift qSpace
          fun mulBar (u, v) = redBar (mul (a, liftBar u, liftBar v))
          val oneBar = redBar (one a)
          val pPowM =
            let
              fun findPow cur =
                if IntInf.>= (cur, IntInf.fromInt dBar) then cur else findPow (IntInf.* (cur, p))
            in
              findPow p
            end
          val frobM = Vector.tabulate (dBar, fn i =>
            fpAlgPow (p, mulBar, oneBar,
              Vector.tabulate (dBar, fn j => if i = j then oneI else zeroI), pPowM))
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
                        val rw = Vector.sub (echJMat, r)
                        fun subJ j =
                          if j >= dBar then ()
                          else
                            (Array.update (arr, j, IntInf.mod (IntInf.- (Array.sub (arr, j),
                               IntInf.* (c, Vector.sub (rw, j))), p));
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
          fun mulEt (u, v) = projToEt (mulBar (liftEtToBar u, liftEtToBar v))
          val oneEt = projToEt oneBar
          val comps = splitEtaleFpAlgebra (p, dEt, mulEt, oneEt)
          val semisimpleUnits = List.map (fn c => liftBar (liftEtToBar (#unitInAlg c))) comps
          val jBarLifts = List.tabulate (jBarDim, fn i => liftBar (Vector.sub (jBar, i)))
          val jO =
            if List.null jBarLifts then modPIdl
            else idealAddGens (ord, modPIdl, jBarLifts)
          val maxIdeals = List.map (fn c =>
            let
              val compEt = Vector.tabulate (dEt, fn i =>
                IntInf.mod (IntInf.- (Vector.sub (oneEt, i), Vector.sub (#idem c, i)), p))
              val idlP =
                if Vector.all (fn x => x = zeroI) compEt then jO
                else idealAddGens (ord, jO, [liftBar (liftEtToBar compEt)])
            in
              (idlP, #deg c)
            end) comps
          fun collectOneUnits (curJ : ideal, acc : elt list, step : int) : elt list =
            if step > 200 orelse idealEqual (curJ, ipIdl) then acc
            else
              let
                val bas = idealBasisElts (a, curJ)
                val oneA = one a
                val newGens = List.tabulate (Vector.length bas, fn i =>
                  add (a, oneA, Vector.sub (bas, i)))
                val nextJ = idealAdd (a, idealMul (a, curJ, jO), ipIdl)
              in
                collectOneUnits (nextJ, newGens @ acc, step + 1)
              end
          val oneUnits = collectOneUnits (jO, [], 0)
        in
          (semisimpleUnits @ oneUnits, maxIdeals)
        end
    end

  fun singularPrimesAtPrime (ord : order, p : IntInf.int) : (ideal * int * order) list =
    (* Returns (maxIdeal, resDegOverFp, multiplicatorRing(maxIdeal)) for singular primes above p *)
    let
      val a = #alg ord
      val pO = idealFromGens (ord, [fromInt (a, p)])
      val (_, maxPrimes) = orderModIdealUnitsAndPrimesAtPrime (ord, p, pO)
    in
      List.mapPartial (fn (pIdl, degFp) =>
        let val rp = multiplicatorRing (a, pIdl) in
          if orderEqual (rp, ord) then NONE else SOME (pIdl, degFp, rp)
        end) maxPrimes
    end

  (* ---- Hofmann-Sircana Minimal Overorders & OverOrders(O) ---- *)

  fun liftIdempotentInFpAlg (p : IntInf.int, dim : int,
                             mulFn : IntInf.int vector * IntInf.int vector -> IntInf.int vector,
                             e0 : IntInf.int vector) : IntInf.int vector =
    (* Quadratic Hensel lift: e <- 3*e^2 - 2*e^3 (works in ALL characteristics including p = 2) *)
    let
      fun step (e : IntInf.int vector, iter : int) : IntInf.int vector =
        let val e2 = mulFn (e, e) in
          if e2 = e orelse iter > dim + 5 then e
          else
            let
              val e3 = mulFn (e2, e)
              val next = Vector.tabulate (dim, fn i =>
                IntInf.mod (IntInf.- (IntInf.* (threeI, Vector.sub (e2, i)),
                                      IntInf.* (twoI, Vector.sub (e3, i))), p))
            in
              step (next, iter + 1)
            end
        end
    in
      step (e0, 0)
    end

  fun enumerateFpVectors (p : IntInf.int, basis : IntInf.int vector vector) : IntInf.int vector list =
    (* Enumerates canonical projective representatives of nonzero F_p-combinations of `basis` *)
    let
      val k = Vector.length basis
      val pInt = IntInf.toInt p
    in
      if k = 0 then []
      else
        let
          val dim = Vector.length (Vector.sub (basis, 0))
          fun addScaled (v : IntInf.int vector, c : IntInf.int, w : IntInf.int vector) =
            Vector.tabulate (dim, fn i =>
              IntInf.mod (IntInf.+ (Vector.sub (v, i), IntInf.* (c, Vector.sub (w, i))), p))
          (* Pivot at position pivIdx has coeff 1; positions > pivIdx range over 0..p-1 *)
          fun buildFrom (pivIdx : int) : IntInf.int vector list =
            let
              fun recFill (idx : int, acc : IntInf.int vector) : IntInf.int vector list =
                if idx >= k then [acc]
                else
                  List.concat (List.tabulate (pInt, fn c =>
                    recFill (idx + 1, addScaled (acc, IntInf.fromInt c, Vector.sub (basis, idx)))))
            in
              recFill (pivIdx + 1, Vector.sub (basis, pivIdx))
            end
        in
          List.concat (List.tabulate (k, buildFrom))
        end
    end

  fun minimalOverordersAtPrime (ord : order, p : IntInf.int, pIdl : ideal, degFp : int, rp : order)
        : order list =
    let
      val a = #alg ord
      val qSpace = makeFpQuotientSpace (a, p, orderAsIdeal rp, pIdl)
      val m = #dim qSpace
      val dOverK = m div degFp
    in
      if dOverK <= 1 then []
      else if dOverK = 2 then [rp]
      else
        let
          val fpCtx = fpFieldCtx p
          val redV = #reduce qSpace
          val liftV = #lift qSpace
          fun mulV (u, v) = redV (mul (a, liftV u, liftV v))
          val oneV = redV (one a)
          val ordBasisList =
            let val ob = orderBasis ord in
              List.tabulate (Vector.length ob, fn i => Vector.sub (ob, i))
            end
          fun orderAdding (v : IntInf.int vector) : order option =
            let
              val cand = orderFromGens (a, liftV v :: ordBasisList)
            in
              if orderEqual (cand, ord) then NONE else SOME cand
            end
          (* Nilradical N = ker(x |-> x^{p^r}) inside V *)
          val pPowR =
            let
              fun findPow cur =
                if IntInf.>= (cur, IntInf.fromInt m) then cur else findPow (IntInf.* (cur, p))
            in
              findPow p
            end
          val frobR = Vector.tabulate (m, fn i =>
            fpAlgPow (p, mulV, oneV,
              Vector.tabulate (m, fn j => if i = j then oneI else zeroI), pPowR))
          val nilBas = MatCtx.ker fpCtx frobR
          val nilDim = Vector.length nilBas
          (* Type 1: square-zero nilpotents in N *)
          val nilCands : order list =
            if nilDim = 0 then []
            else
              let
                val estSize = if IntInf.> (p, IntInf.fromInt 100) then 99999
                              else IntInf.toInt (powInf (p, Int.min (nilDim, 12)))
                val testVecs =
                  if estSize <= 4096 then enumerateFpVectors (p, nilBas)
                  else List.tabulate (nilDim, fn i => Vector.sub (nilBas, i))
                val sqZero = List.filter (fn v =>
                  Vector.all (fn c => c = zeroI) (mulV (v, v))) testVecs
              in
                List.mapPartial orderAdding sqZero
              end
          (* Type 2: Semisimple quotient V / N *)
          val echN = MatCtx.echelonForm fpCtx nilBas
          val nPivs = #pivots echN
          val nPivList = List.tabulate (Vector.length nPivs, fn i => Vector.sub (nPivs, i))
          val etCols = List.filter (fn j => not (List.exists (fn pv => pv = j) nPivList))
            (List.tabulate (m, fn j => j))
          val dEt = List.length etCols
          val etVec = Vector.fromList etCols
          val echNMat = #echelon echN
          val rkN = #rank echN
          fun projToEt v =
            let
              val arr = Array.tabulate (m, fn i => IntInf.mod (Vector.sub (v, i), p))
              fun elim r =
                if r >= rkN then ()
                else
                  let
                    val pv = Vector.sub (nPivs, r)
                    val c = Array.sub (arr, pv)
                  in
                    if c <> zeroI then
                      let
                        val rw = Vector.sub (echNMat, r)
                        fun subJ j =
                          if j >= m then ()
                          else
                            (Array.update (arr, j, IntInf.mod (IntInf.- (Array.sub (arr, j),
                               IntInf.* (c, Vector.sub (rw, j))), p));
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
          fun liftEtToV vEt =
            let
              val arr = Array.array (m, zeroI)
              val () = Vector.appi (fn (i, c) => Array.update (arr, Vector.sub (etVec, i), c)) vEt
            in
              Vector.tabulate (m, fn i => Array.sub (arr, i))
            end
          fun mulEt (u, v) = projToEt (mulV (liftEtToV u, liftEtToV v))
          val oneEt = projToEt oneV
          val comps = splitEtaleFpAlgebra (p, dEt, mulEt, oneEt)
          val tComps = List.length comps
          val exactIdems = Vector.fromList (List.map (fn c =>
            liftIdempotentInFpAlg (p, m, mulV, liftEtToV (#idem c))) comps)
          (* Split minimal overorders for tComps >= 2: subsets containing index 0, not full *)
          val splitCands : order list =
            if tComps < 2 then []
            else
              let
                fun addVecs (u, v) =
                  Vector.tabulate (m, fn i => IntInf.mod (IntInf.+ (Vector.sub (u, i), Vector.sub (v, i)), p))
                fun subsets (idx : int, count : int, acc : IntInf.int vector) : IntInf.int vector list =
                  if idx >= tComps then
                    if count < tComps then [acc] else []
                  else
                    subsets (idx + 1, count, acc) @
                    subsets (idx + 1, count + 1, addVecs (acc, Vector.sub (exactIdems, idx)))
                val idems = subsets (1, 1, Vector.sub (exactIdems, 0))
              in
                List.mapPartial orderAdding idems
              end
          (* Inert minimal overorders when tComps = 1 and deg(L_1 / k_p) > 1 *)
          val inertCands : order list =
            if tComps <> 1 then []
            else
              let
                val comp = List.hd comps
                val relDeg = #deg comp div degFp
              in
                if relDeg <= 1 then []
                else
                  let
                    val q = powInf (p, degFp)
                    val qRel = powInf (q, relDeg)
                    val primeFacs = #factors (FactorInt.factorInt (IntInf.fromInt relDeg))
                    val primLift = liftEtToV (#primRootInComp comp)
                  in
                    List.mapPartial (fn (ellInf, _) =>
                      let
                        val ell = IntInf.toInt ellInf
                        val qEll = powInf (q, ell)
                        val exp = IntInf.quot (IntInf.- (qRel, oneI), IntInf.- (qEll, oneI))
                        (* Teichmuller lift: raise to qEll^m so nilpotent part vanishes *)
                        val g0 = fpAlgPow (p, mulV, oneV, primLift, exp)
                        val gTeich = fpAlgPow (p, mulV, oneV, g0, powInf (qEll, m))
                      in
                        orderAdding gTeich
                      end) primeFacs
                  end
              end
          val allCands = nilCands @ splitCands @ inertCands
          (* Deduplicate *)
          fun dedup ([], acc) = List.rev acc
            | dedup (x :: xs, acc) =
                if List.exists (fn y => orderEqual (x, y)) acc then dedup (xs, acc)
                else dedup (xs, x :: acc)
        in
          dedup (allCands, [])
        end
    end

  fun overorders (ord : order) : order list =
    let
      fun directOverorders (cur : order) : order list =
        if #index cur = oneI then []
        else
          let
            val idxFacs = #factors (FactorInt.factorInt (#index cur))
          in
            List.concat (List.map (fn (p, _) =>
              let val singPrimes = singularPrimesAtPrime (cur, p) in
                List.concat (List.map (fn (pIdl, degFp, rp) =>
                  minimalOverordersAtPrime (cur, p, pIdl, degFp, rp)) singPrimes)
              end) idxFacs)
          end
      fun bfs (queue : order list, visited : order list) : order list =
        case queue of
          [] => List.rev visited
        | cur :: rest =>
            let
              val nexts = directOverorders cur
              fun addNew ([], qAcc, vAcc) = (qAcc, vAcc)
                | addNew (cand :: cs, qAcc, vAcc) =
                    if List.exists (fn x => orderEqual (x, cand)) vAcc then
                      addNew (cs, qAcc, vAcc)
                    else addNew (cs, qAcc @ [cand], cand :: vAcc)
              val (q', v') = addNew (nexts, rest, visited)
            in
              bfs (q', v')
            end
    in
      bfs ([ord], [ord])
    end

  fun isBass (ord : order) : bool =
    List.all isGorenstein (overorders ord)

  (* ---- Weak Equivalence Classes WKICM(O) (Marseglia 2020 Algorithm 2) ---- *)

  fun maximalSSubmodules (sOrd : order, p : IntInf.int, pIdl : ideal, mIdl : ideal, floorIdl : ideal)
        : ideal list =
    (* All maximal S-submodules M' < M containing (pIdl * M + floorIdl) via F_p-hyperplanes *)
    let
      val a = #alg sOrd
      val subFloor = idealAdd (a, idealMul (a, pIdl, mIdl), floorIdl)
    in
      if idealEqual (subFloor, mIdl) then []
      else
        let
          val qSpace = makeFpQuotientSpace (a, p, mIdl, subFloor)
          val d = #dim qSpace
        in
          if d = 0 then []
          else if d = 1 then [subFloor]
          else
            let
              val fpCtx = fpFieldCtx p
              val redW = #reduce qSpace
              val liftW = #lift qSpace
              val sBas = orderBasis sOrd
              val nS = Vector.length sBas
              (* Action of each generator of S on W = M / (pIdl*M + floorIdl) *)
              (* Since pIdl annihilates W, W is a k_p-vector space where k_p = S / pIdl *)
              val sActMats = List.tabulate (nS, fn idx =>
                let val sb = Vector.sub (sBas, idx) in
                  Vector.tabulate (d, fn i =>
                    redW (mul (a, sb, liftW (Vector.tabulate (d, fn j => if i = j then oneI else zeroI)))))
                end)
              (* Enumerate projective F_p-hyperplanes (codim 1) or k_p-hyperplanes of W:
                 A subspace H < W is an S-submodule iff it is invariant under all sActMats!
                 Dual view: H = ker(phi) for nonzero linear form phi: W -> k_p, or for degFp = 1
                 H = {v in W : v . w = 0} with w in P(dual W). If degFp = 1,
                 every S-scalar acts as a scalar in F_p, so EVERY F_p-hyperplane is an S-submodule!
                 In general, compute the S-submodule generated by each hyperplane or enumerate dual forms. *)
              val stdDualBas = Vector.tabulate (d, fn i =>
                Vector.tabulate (d, fn j => if i = j then oneI else zeroI))
              val dualForms = enumerateFpVectors (p, stdDualBas)
              fun hyperplaneSubmod (w : IntInf.int vector) : ideal option =
                let
                  (* Dual orbit under transpose of S-action: all forms w * M_s^T *)
                  val formRows = Vector.fromList (w :: List.map (fn mat =>
                    (* (mat * w^T)^T *)
                    Vector.tabulate (d, fn i =>
                      let
                        val rw = Vector.sub (mat, i)
                        fun dot (j, acc) =
                          if j >= d then IntInf.mod (acc, p)
                          else dot (j + 1, IntInf.+ (acc, IntInf.* (Vector.sub (rw, j), Vector.sub (w, j))))
                      in
                        dot (0, zeroI)
                      end)) sActMats)
                  (* Kernel of formRows^T: {v in W : v . f = 0 for all f in formRows} *)
                  val formT = MatCtx.transpose formRows
                  val kerH = MatCtx.ker fpCtx formT
                  val rkKer = Vector.length kerH
                in
                  if rkKer = d then NONE
                  else if rkKer = 0 then SOME subFloor
                  else
                    let
                      val lifts = List.tabulate (rkKer, fn i => liftW (Vector.sub (kerH, i)))
                    in
                      SOME (idealAddGens (sOrd, subFloor, lifts))
                    end
                end
              val rawSubs = List.mapPartial hyperplaneSubmod dualForms
              (* Keep only maximal proper S-submodules among rawSubs *)
              fun dedup ([], acc) = List.rev acc
                | dedup (x :: xs, acc) =
                    if List.exists (fn y => idealEqual (x, y)) acc then dedup (xs, acc)
                    else dedup (xs, x :: acc)
              val uniq = dedup (rawSubs, [])
            in
              List.filter (fn cand =>
                not (List.exists (fn other =>
                  not (idealEqual (cand, other)) andalso idealSubset (cand, other)) uniq)) uniq
            end
        end
    end

  fun weakClassesFixedMultRing (sOrd : order) : ideal list =
    let
      val a = #alg sOrd
      val sIdl = orderAsIdeal sOrd
    in
      if isGorenstein sOrd then [sIdl]
      else
        let
          val maxIdl = orderAsIdeal (maximalOrder a)
          val fS = conductor sOrd
          val idxFacs = #factors (FactorInt.factorInt (#index sOrd))
          val Idl {hnf = fHnf, ...} = fS
          val fExp = IntInf.abs (IntMat.det fHnf)
          fun pPartOfInt (p : IntInf.int, x : IntInf.int) : IntInf.int =
            let
              fun go (cur, acc) =
                let val (q, r) = IntInf.quotRem (cur, p) in
                  if r = zeroI then go (q, IntInf.* (acc, p)) else acc
                end
            in
              go (x, oneI)
            end
          fun localWeakAtPrime (p : IntInf.int) : ideal list =
            let
              val pPow = pPartOfInt (p, fExp)
              val fpIdl = idealAdd (a, fS, idealFromGens (maximalOrder a, [fromInt (a, pPow)]))
              val singPrimes = singularPrimesAtPrime (sOrd, p)
              fun explore (queue : ideal list, visited : ideal list, cands : ideal list) : ideal list =
                case queue of
                  [] => cands
                | cur :: rest =>
                    let
                      val multS = multiplicatorRing (a, cur)
                      val cands' =
                        if orderEqual (multS, sOrd) andalso
                           not (List.exists (fn prev => isWeaklyEquivalent (a, prev, cur)) cands) then
                          cur :: cands
                        else cands
                      val children = List.concat (List.map (fn (pIdl, _, _) =>
                        maximalSSubmodules (sOrd, p, pIdl, cur, fpIdl)) singPrimes)
                      val validChildren = List.filter (fn ch =>
                        idealEqual (idealMul (a, ch, maxIdl), maxIdl)) children
                      fun enqueue ([], qAcc, vAcc) = (qAcc, vAcc)
                        | enqueue (ch :: cs, qAcc, vAcc) =
                            if List.exists (fn v => idealEqual (v, ch)) vAcc then
                              enqueue (cs, qAcc, vAcc)
                            else enqueue (cs, qAcc @ [ch], ch :: vAcc)
                      val (q', v') = enqueue (validChildren, rest, visited)
                    in
                      explore (q', v', cands')
                    end
              val raw = explore ([maxIdl], [maxIdl], [])
              val withS =
                if List.exists (fn prev => isWeaklyEquivalent (a, prev, sIdl)) raw then raw
                else sIdl :: raw
            in
              withS
            end
          val perPrime = List.map (fn (p, _) => localWeakAtPrime p) idxFacs
          fun combineAll [] = [sIdl]
            | combineAll [xs] = xs
            | combineAll (xs :: rest) =
                let val tail = combineAll rest in
                  List.concat (List.map (fn x =>
                    List.map (fn y => idealIntersect (a, x, y)) tail) xs)
                end
          val combined = combineAll perPrime
          fun dedupWeak ([], acc) = List.rev acc
            | dedupWeak (x :: xs, acc) =
                if List.exists (fn y => isWeaklyEquivalent (a, x, y)) acc then dedupWeak (xs, acc)
                else dedupWeak (xs, x :: acc)
        in
          dedupWeak (combined, [])
        end
    end

  fun weakEquivalenceClasses (ord : order) : ideal list =
    List.concat (List.map weakClassesFixedMultRing (overorders ord))

  (* ---- Picard Group Pic(O) via Componentwise Conductor Exact Sequence ---- *)

  fun projectIdealToComp (a : t, idl : ideal, compIdx : int) : Ideal.t =
    let
      val k = Vector.sub (#fields a, compIdx)
      val bas = idealBasisElts (a, idl)
      val compGens = List.tabulate (Vector.length bas, fn i =>
        let val Elt cs = Vector.sub (bas, i) in Vector.sub (cs, compIdx) end)
    in
      Ideal.hnf (k, compGens)
    end

  fun liftCompElt (a : t, compIdx : int, x : Nf.elt, fillVal : Nf.elt -> Nf.elt) : elt =
    let
      val r = numComponents a
      val fs = #fields a
    in
      Elt (Vector.tabulate (r, fn i =>
        if i = compIdx then x else fillVal (Nf.one (Vector.sub (fs, i)))))
    end

  fun liftCompIdeal (a : t, compIdx : int, idlK : Ideal.t) : ideal =
    (* Ideal prod_j I_j with I_{compIdx} = idlK and I_j = O_{K_j} for j <> compIdx *)
    let
      val r = numComponents a
      val fs = #fields a
      val gens = List.concat (List.tabulate (r, fn j =>
        let
          val kj = Vector.sub (fs, j)
          val idlJ = if j = compIdx then idlK else Ideal.fromInt (kj, oneI)
          val (hCol, den) = Ideal.toMatrix idlJ
          val dj = Nf.degree kj
        in
          List.tabulate (dj, fn col =>
            let
              val xj = Nf.fromCoords (Vector.tabulate (dj, fn row =>
                R.make (IntMat.sub (hCol, row, col), den)))
            in
              Elt (Vector.tabulate (r, fn i =>
                if i = j then xj else Nf.zero (Vector.sub (fs, i))))
            end)
        end))
    in
      canonicalIdeal (a, gens)
    end

  fun orderModConductorUnitsAndPrimes (ord : order, fIdl : ideal) : elt list * ideal list =
    let
      val a = #alg ord
      val oIdl = orderAsIdeal ord
      val Idl {hnf = fHnf, ...} = fIdl
      val fDet = IntInf.abs (IntMat.det fHnf)
      val facs = #factors (FactorInt.factorInt fDet)
      fun pPartOfInt (p : IntInf.int, x : IntInf.int) : IntInf.int =
        let
          fun go (cur, acc) =
            let val (q, r) = IntInf.quotRem (cur, p) in
              if r = zeroI then go (q, IntInf.* (acc, p)) else acc
            end
        in
          go (x, oneI)
        end
      val pComps = List.map (fn (p, _) =>
        let
          val pPow = pPartOfInt (p, fDet)
          val fp = idealIntersect (a, oIdl, idealAdd (a, fIdl, idealFromGens (maximalOrder a, [fromInt (a, pPow)])))
        in
          (p, fp, pPow)
        end) facs
      val totalExp = List.foldl (fn ((_, _, e), acc) => IntInf.* (acc, e)) oneI pComps
      val res = List.map (fn (p, fp, expP) =>
        let
          val (localGens, localPrimesPairs) = orderModIdealUnitsAndPrimesAtPrime (ord, p, fp)
          val otherExp = IntInf.quot (totalExp, expP)
          val lifted =
            if otherExp = oneI then localGens
            else
              let
                val {u = r, v = s, ...} = FactorInt.gcdExt (expP, otherExp)
                val sM = fromInt (a, IntInf.* (s, otherExp))
                val rP = fromInt (a, IntInf.* (r, expP))
              in
                List.map (fn u => add (a, mul (a, sM, u), rP)) localGens
              end
        in
          (lifted, List.map #1 localPrimesPairs)
        end) pComps
    in
      (List.concat (List.map #1 res), List.concat (List.map #2 res))
    end

  fun enumerateAbelianGroupCoords (invs : IntInf.int list) : IntInf.int vector list =
    let
      fun go [] = [[]]
        | go (d :: ds) =
            let
              val dInt = IntInf.toInt d
              val tail = go ds
            in
              List.concat (List.tabulate (dInt, fn k =>
                List.map (fn rest => IntInf.fromInt k :: rest) tail))
            end
    in
      List.map Vector.fromList (go invs)
    end

  fun picardGroup (ord : order) : picard_data =
    let
      val a = #alg ord
      val r = numComponents a
      val fs = #fields a
      val oIdl = orderAsIdeal ord
      val fIdl = conductor ord

      (* Componentwise Bnf & Ideal.star data (special-casing degree 1 = Q!) *)
      datatype comp_data =
          CompQ of {
            k : Nf.t,
            fMod : IntInf.int,
            znOpt : ZnStar.group option,
            gInvs : IntInf.int list,
            gGens : Nf.elt list
          }
        | CompNf of {
            k : Nf.t,
            bnf : Bnf.t,
            fK : Ideal.t,
            bidOpt : Ideal.bid option,
            gInvs : IntInf.int list,
            gGens : Nf.elt list,
            clInvs : IntInf.int list,
            clGensCop : Ideal.t list,
            clPowers : Nf.elt list,
            unitGensK : Nf.elt list
          }

      fun initComp (idx : int) : comp_data =
        let
          val k = Vector.sub (fs, idx)
          val fK = projectIdealToComp (a, fIdl, idx)
          val oneKIdl = Ideal.fromInt (k, oneI)
        in
          if Nf.degree k = 1 then
            let
              val m = R.num (Ideal.down (k, fK))
            in
              if m <= oneI then
                CompQ {k = k, fMod = oneI, znOpt = NONE, gInvs = [], gGens = []}
              else
                let
                  val zn = ZnStar.init m
                  val invs = AbelianGroup.invariants (ZnStar.abelianGroup zn)
                  val gens = List.map (fn g => Nf.algToBasis (k, RatPoly.const (R.fromIntInf g))) (ZnStar.gens zn)
                in
                  CompQ {k = k, fMod = m, znOpt = SOME zn, gInvs = invs, gGens = gens}
                end
            end
          else
            let
              val bnf = Bnf.init {poly = Nf.pol k, prec = 128, tech = NONE}
              val {group = clGrp, gens = clGens} = Bnf.classGroup bnf
              val clInvs = AbelianGroup.invariants clGrp
              val unitGensK = #2 (Bnf.torsionUnit bnf) :: Bnf.fundUnits bnf
              val (bidOpt, gInvs, gGens) =
                if fK = oneKIdl then (NONE, [], [])
                else
                  let
                    val (r1, _) = Nf.sign k
                    val bid = Ideal.star (k, (fK, Vector.tabulate (r1, fn _ => false)))
                  in
                    (SOME bid, AbelianGroup.invariants (Ideal.bidGroup bid), Ideal.bidGens bid)
                  end
              val clGensCop = List.map (fn clg =>
                if fK = oneKIdl then clg
                else
                  let val beta = Ideal.coprime (k, clg, fK) in
                    Ideal.mul (k, Ideal.hnf (k, [beta]), clg)
                  end) clGens
              val clPowers = ListPair.map (fn (a', c) =>
                case #generator (Bnf.isPrincipal (bnf, Ideal.pow (k, a', c))) of
                  SOME alpha => alpha
                | NONE => MathError.raiseError (MathError.Domain, "EtaleAlg.picardGroup",
                            "class group generator power must be principal")) (clGensCop, clInvs)
            in
              CompNf {
                k = k, bnf = bnf, fK = fK, bidOpt = bidOpt,
                gInvs = gInvs, gGens = gGens,
                clInvs = clInvs, clGensCop = clGensCop, clPowers = clPowers,
                unitGensK = unitGensK
              }
            end
        end

      val comps = Vector.tabulate (r, initComp)

      fun logComp (idx : int, x : Nf.elt) : IntInf.int list =
        case Vector.sub (comps, idx) of
          CompQ {znOpt = NONE, ...} => []
        | CompQ {fMod, znOpt = SOME zn, ...} =>
            let
              val rVal = Vector.sub (Nf.toCoords x, 0)
              val numM = IntInf.mod (R.num rVal, fMod)
              val denInv = invModInf (R.den rVal, fMod)
              val res = IntInf.mod (IntInf.* (numM, denInv), fMod)
              (* Map res to ZnStar.gens zn coordinates via ZnStar.conreyLog or discrete log *)
              val znInvs = AbelianGroup.invariants (ZnStar.abelianGroup zn)
              val znGens = ZnStar.gens zn
              val sZ = List.length znInvs
            in
              if sZ = 0 then []
              else
                (* Exact discrete log in (Z/fMod Z)^* aligned with ZnStar.gens *)
                let
                  val allCoords = enumerateAbelianGroupCoords znInvs
                  val gensVec = Vector.fromList znGens
                  fun evalMod (cs : IntInf.int vector) : IntInf.int =
                    let
                      fun go (j, acc) =
                        if j >= sZ then acc
                        else
                          let
                            val g = Vector.sub (gensVec, j)
                            val e = Vector.sub (cs, j)
                            fun modPow (b, k, ac) =
                              if IntInf.<= (k, zeroI) then ac
                              else
                                let
                                  val ac' = if IntInf.andb (k, oneI) <> zeroI then IntInf.mod (IntInf.* (ac, b), fMod) else ac
                                  val h = IntInf.~>> (k, 0w1)
                                in
                                  if IntInf.<= (h, zeroI) then ac'
                                  else modPow (IntInf.mod (IntInf.* (b, b), fMod), h, ac')
                                end
                          in
                            go (j + 1, IntInf.mod (IntInf.* (acc, modPow (g, e, oneI)), fMod))
                          end
                    in
                      go (0, oneI)
                    end
                in
                  case List.find (fn cs => evalMod cs = res) allCoords of
                    SOME cs => List.tabulate (sZ, fn i => Vector.sub (cs, i))
                  | NONE => MathError.raiseError (MathError.Domain, "EtaleAlg.logComp",
                              "residue not found in (Z/mZ)^*")
                end
            end
        | CompNf {bidOpt = NONE, ...} => []
        | CompNf {k, bidOpt = SOME bid, ...} => Ideal.log (k, x, bid)

      fun logAlgElt (Elt xs : elt) : IntInf.int list =
        List.concat (List.tabulate (r, fn i => logComp (i, Vector.sub (xs, i))))

      (* Collect all (O_A / f)^* invariants & ideal generators, plus Cl(O_A) invariants & generators *)
      val gInvsAll : IntInf.int list =
        List.concat (List.tabulate (r, fn i =>
          case Vector.sub (comps, i) of
            CompQ {gInvs, ...} => gInvs
          | CompNf {gInvs, ...} => gInvs))
      val gOrdGensAll : ideal list =
        List.concat (List.tabulate (r, fn i =>
          let
            val gs =
              case Vector.sub (comps, i) of
                CompQ {gGens, ...} => gGens
              | CompNf {gGens, ...} => gGens
          in
            List.map (fn g =>
              let
                val k = Vector.sub (fs, i)
                val fullIdl = liftCompIdeal (a, i, Ideal.hnf (k, [g]))
              in
                idealIntersect (a, fullIdl, oIdl)
              end) gs
          end))
      val sTotal = List.length gInvsAll

      val clEntriesAll : (int * IntInf.int * Ideal.t * Nf.elt) list =
        List.concat (List.tabulate (r, fn i =>
          case Vector.sub (comps, i) of
            CompQ _ => []
          | CompNf {clInvs, clGensCop, clPowers, ...} =>
              List.tabulate (List.length clInvs, fn j =>
                (i, List.nth (clInvs, j), List.nth (clGensCop, j), List.nth (clPowers, j)))))
      val tTotal = List.length clEntriesAll
      val clOrdGensAll : ideal list =
        List.map (fn (i, _, a', _) =>
          idealIntersect (a, liftCompIdeal (a, i, a'), oIdl)) clEntriesAll

      val numGen = sTotal + tTotal
      val unitGensA : elt list =
        List.concat (List.tabulate (r, fn i =>
          case Vector.sub (comps, i) of
            CompQ {k, ...} =>
              [liftCompElt (a, i, Nf.algToBasis (k, RatPoly.const (R.fromInt ~1)), fn x => x)]
          | CompNf {unitGensK, ...} =>
              List.map (fn u => liftCompElt (a, i, u, fn x => x)) unitGensK))

      val (unitGensO, condMaxPrimes) =
        if #index ord = oneI then ([], [])
        else orderModConductorUnitsAndPrimes (ord, fIdl)

      fun padRight (xs : IntInf.int list, total : int) : IntInf.int vector =
        let val v = Vector.fromList xs in
          Vector.tabulate (total, fn i => if i < Vector.length v then Vector.sub (v, i) else zeroI)
        end

      val relG = List.tabulate (sTotal, fn i =>
        Vector.tabulate (numGen, fn j => if i = j then List.nth (gInvsAll, i) else zeroI))
      val relUnitsA = List.map (fn u => padRight (logAlgElt u, numGen)) unitGensA
      val relUnitsO = List.map (fn u => padRight (logAlgElt u, numGen)) unitGensO
      val relCl = List.tabulate (tTotal, fn j =>
        let
          val (compIdx, cj, _, alphaJ) = List.nth (clEntriesAll, j)
          val alphaLift = liftCompElt (a, compIdx, alphaJ, fn x => x)
          val logA = Vector.fromList (logAlgElt alphaLift)
        in
          Vector.tabulate (numGen, fn i =>
            if i < sTotal then IntInf.~ (Vector.sub (logA, i))
            else if i = sTotal + j then cj
            else zeroI)
        end)
      val allRels = Vector.fromList (relG @ relUnitsA @ relUnitsO @ relCl)

      val {group = picGrp, project, lift} =
        if numGen = 0 then
          {
            group = AbelianGroup.fromInvariants (0, []),
            project = fn _ => AbelianGroup.zero (AbelianGroup.fromInvariants (0, [])),
            lift = fn _ => Vector.fromList []
          }
        else AbelianGroup.fromRelations (numGen, allRels)

      val rawGensVec = Vector.fromList (gOrdGensAll @ clOrdGensAll)

      fun powIdl (idl : ideal, e : IntInf.int) : ideal =
        let
          fun posPow (base, exp, acc) =
            if IntInf.<= (exp, zeroI) then acc
            else
              let
                val acc' = if IntInf.andb (exp, oneI) <> zeroI then idealMul (a, acc, base) else acc
                val half = IntInf.~>> (exp, 0w1)
              in
                if IntInf.<= (half, zeroI) then acc'
                else posPow (idealMul (a, base, base), half, acc')
              end
        in
          if e = zeroI then oIdl
          else if IntInf.> (e, zeroI) then posPow (idl, e, oIdl)
          else posPow (colonIdeal (a, oIdl, idl), IntInf.~ e, oIdl)
        end

      fun evalRawProd (exps : IntInf.int vector) : ideal =
        let
          fun go (i, acc) =
            if i >= numGen then acc
            else
              let val e = Vector.sub (exps, i) in
                if e = zeroI then go (i + 1, acc)
                else go (i + 1, idealMul (a, acc, powIdl (Vector.sub (rawGensVec, i), e)))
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
        in
          evalRawProd (lift eUnit)
        end)

      val picElements =
        if kPic = 0 then [oIdl]
        else
          let
            val picGensVec = Vector.fromList picGens
            val coordsList = enumerateAbelianGroupCoords picInvs
          in
            List.map (fn cs =>
              let
                fun go (j, acc) =
                  if j >= kPic then acc
                  else
                    let val e = Vector.sub (cs, j) in
                      if e = zeroI then go (j + 1, acc)
                      else go (j + 1, idealMul (a, acc, powIdl (Vector.sub (picGensVec, j), e)))
                    end
              in
                go (0, oIdl)
              end) coordsList
          end

      (* Make invertible ideal coprime to fIdl inside O using gamma in (O : I) *)
      fun makeCoprime (idl : ideal) : elt * ideal =
        if #index ord = oneI then (one a, idl)
        else if idealSubset (idl, oIdl) andalso idealEqual (idealAdd (a, idl, fIdl), oIdl) then
          (one a, idl)
        else
          let
            val invI = colonIdeal (a, oIdl, idl)
            val invBas = idealBasisElts (a, invI)
            val invList = List.tabulate (Vector.length invBas, fn i => Vector.sub (invBas, i))
            fun isGood (g : elt) : ideal option =
              if not (isUnit g) then NONE
              else
                let val sc = idealScale (a, g, idl) in
                  if idealSubset (sc, oIdl) andalso idealEqual (idealAdd (a, sc, fIdl), oIdl) then
                    SOME sc
                  else NONE
                end
            fun tryList [] = NONE
              | tryList (g :: gs) =
                  (case isGood g of SOME sc => SOME (g, sc) | NONE => tryList gs)
          in
            case tryList invList of
              SOME res => res
            | NONE =>
                let
                  val mPrimes = List.length condMaxPrimes
                  val prVec = Vector.fromList condMaxPrimes
                  fun buildTerm (idx : int) : elt =
                    let
                      val pK = Vector.sub (prVec, idx)
                      val idlBas = idealBasisElts (a, idl)
                      val idlBasList = List.tabulate (Vector.length idlBas, fn i => Vector.sub (idlBas, i))
                      val bK =
                        case List.find (fn b =>
                               List.exists (fn x => not (idealContains (pK, mul (a, b, x)))) idlBasList) invList of
                          SOME b => b
                        | NONE => MathError.raiseError (MathError.Domain, "EtaleAlg.makeCoprime",
                                    "invertible ideal failed local surjectivity")
                      val otherInter =
                        let
                          fun go (l, acc) =
                            if l >= mPrimes then acc
                            else if l = idx then go (l + 1, acc)
                            else go (l + 1, idealIntersect (a, acc, Vector.sub (prVec, l)))
                        in
                          go (0, oIdl)
                        end
                      val oBasInter = idealBasisElts (a, otherInter)
                      val oList = List.tabulate (Vector.length oBasInter, fn i => Vector.sub (oBasInter, i))
                      val eK =
                        case List.find (fn e => not (idealContains (pK, e))) oList of
                          SOME e => e
                        | NONE => MathError.raiseError (MathError.Domain, "EtaleAlg.makeCoprime",
                                    "CRT element missing")
                    in
                      mul (a, eK, bK)
                    end
                  val gamma0 =
                    let
                      fun sumT (i, acc) =
                        if i >= mPrimes then acc
                        else sumT (i + 1, add (a, acc, buildTerm i))
                    in
                      sumT (0, zero a)
                    end
                  (* Ensure gamma is a unit in A^* (add a multiple of fIdl*invI if any component vanished) *)
                  val gamma =
                    if isUnit gamma0 then gamma0
                    else
                      let
                        val shiftIdl = idealMul (a, fIdl, invI)
                        val sBas = idealBasisElts (a, shiftIdl)
                        fun fix (k : int) : elt =
                          let
                            val cand = add (a, gamma0, scale (a, R.fromInt k, Vector.sub (sBas, k mod Vector.length sBas)))
                          in
                            if isUnit cand then cand else fix (k + 1)
                          end
                      in
                        fix 1
                      end
                in
                  (gamma, idealScale (a, gamma, idl))
                end
          end

      (* Principality test returning explicit unit alpha in A^* with alpha * ord = idl *)
      fun isPrincipalFn (idl : ideal) : elt option =
        if not (isInvertible (ord, idl)) then NONE
        else
          let
            val (gamma, iCop) = makeCoprime idl
            (* Check principality in each component maximal order O_{K_i} *)
            fun compPrincipal (idx : int) : Nf.elt option =
              let val projIdl = projectIdealToComp (a, iCop, idx) in
                case Vector.sub (comps, idx) of
                  CompQ {k, ...} =>
                    let val qGen = Ideal.down (k, projIdl) in
                      SOME (Nf.algToBasis (k, RatPoly.const qGen))
                    end
                | CompNf {bnf, ...} => #generator (Bnf.isPrincipal (bnf, projIdl))
              end
            val compGensOpts = List.tabulate (r, compPrincipal)
          in
            if List.exists (fn opt => not (Option.isSome opt)) compGensOpts then NONE
            else
              let
                val beta = Elt (Vector.fromList (List.map Option.valOf compGensOpts))
              in
                if #index ord = oneI then
                  let val alpha = mul (a, beta, inv (a, gamma)) in
                    if isUnit alpha andalso idealEqual (idealScale (a, alpha, oIdl), idl) then SOME alpha
                    else NONE
                  end
                else if sTotal = 0 then
                  let val alpha = mul (a, beta, inv (a, gamma)) in
                    if isUnit alpha andalso idealEqual (idealScale (a, alpha, oIdl), idl) then SOME alpha
                    else NONE
                  end
                else
                  let
                    val logB = Vector.fromList (logAlgElt beta)
                    val nUA = List.length unitGensA
                    val nUO = List.length unitGensO
                    val nCols = sTotal + nUA + nUO
                    val mMat = IntMat.fromRows (Vector.fromList (
                      List.tabulate (sTotal, fn i =>
                        Vector.tabulate (sTotal, fn j => if i = j then List.nth (gInvsAll, i) else zeroI))
                      @ List.map (fn u => Vector.fromList (logAlgElt u)) unitGensA
                      @ List.map (fn u => Vector.fromList (logAlgElt u)) unitGensO))
                    val aug = IntMat.tabulate (sTotal, nCols + 1, fn (i, j) =>
                      if j < nCols then IntMat.sub (mMat, j, i)
                      else IntInf.~ (Vector.sub (logB, i)))
                    val ker = IntMat.rightKerInt aug
                    val kc = IntMat.cols ker
                  in
                    if kc = 0 then NONE
                    else
                      let
                        val lastRow = Vector.tabulate (kc, fn j => IntMat.sub (ker, nCols, j))
                        val {h = hLast, u = uLast} =
                          IntMat.colHnfWithTransform (IntMat.fromRows (Vector.fromList [lastRow]))
                      in
                        if IntMat.cols hLast = 0 then NONE
                        else
                          let val gLast = IntMat.sub (hLast, 0, IntMat.cols hLast - 1) in
                            if gLast <> oneI andalso gLast <> IntInf.~ oneI then NONE
                            else
                              let
                                val sign = if gLast = oneI then oneI else IntInf.~ oneI
                                val fullSol = IntMat.mul (ker, uLast)
                                val colIdx = IntMat.cols hLast - 1
                                val sol = Vector.tabulate (nCols, fn i =>
                                  IntInf.* (sign, IntMat.sub (fullSol, i, colIdx)))
                                val uA = List.foldl (fn ((idx, u), acc) =>
                                  let val e = Vector.sub (sol, sTotal + idx) in
                                    if e = zeroI then acc else mul (a, acc, pow (a, u, e))
                                  end) (one a) (ListPair.zip (List.tabulate (nUA, fn i => i), unitGensA))
                                val genCop = mul (a, beta, inv (a, uA))
                                val alpha = mul (a, genCop, inv (a, gamma))
                              in
                                if isUnit alpha andalso idealEqual (idealScale (a, alpha, oIdl), idl) then
                                  SOME alpha
                                else NONE
                              end
                          end
                      end
                  end
              end
          end
      val _ = project
    in
      {
        order = ord,
        group = picGrp,
        gens = picGens,
        elements = picElements,
        isPrincipal = isPrincipalFn
      }
    end

  (* ---- Ideal Class Monoid ICM(O) & Exact Ideal Isomorphism ---- *)

  fun idealClassMonoid (ord : order) : icm_data =
    let
      val a = #alg ord
      val overs = overorders ord
      val perOver = List.map (fn sOrd =>
        let
          val wClasses = weakClassesFixedMultRing sOrd
          val picS = picardGroup sOrd
          val picElts = #elements picS
          val entries = List.concat (List.map (fn wIdl =>
            List.map (fn pIdl =>
              let
                val prod = idealMul (a, wIdl, pIdl)
                val invInO = orderEqual (sOrd, ord) andalso isInvertible (ord, prod)
              in
                {ideal = prod, multiplicatorRing = sOrd, isInvertibleInOrder = invInO}
              end) picElts) wClasses)
        in
          (wClasses, entries)
        end) overs
      val allWeak = List.concat (List.map #1 perOver)
      val allClasses = List.concat (List.map #2 perOver)
    in
      {
        order = ord,
        overorders = overs,
        weakClasses = allWeak,
        classes = allClasses,
        size = List.length allClasses
      }
    end

  fun isIsomorphicIdeal (ord : order, i1 : ideal, i2 : ideal) : elt option =
    let
      val a = #alg ord
    in
      if not (isWeaklyEquivalent (a, i1, i2)) then NONE
      else
        let
          val s1 = multiplicatorRing (a, i1)
          val s2 = multiplicatorRing (a, i2)
        in
          if not (orderEqual (s1, s2)) then NONE
          else
            let
              val cIdl = colonIdeal (a, i2, i1)
              val picS = picardGroup s1
            in
              case #isPrincipal picS cIdl of
                NONE => NONE
              | SOME alpha =>
                  if isUnit alpha andalso idealEqual (idealScale (a, alpha, i1), i2) then
                    SOME alpha
                  else NONE
            end
        end
    end
end
