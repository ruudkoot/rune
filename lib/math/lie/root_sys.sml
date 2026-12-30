(* Finite crystallographic and non-crystallographic root systems (`H106`) over
   `Q`, real cyclotomic subfields, and `AlgClosure`.

   Generates exact roots and coroots (including `E_8` with 240 roots inside
   16 MiB and non-crystallographic `H_3`, `H_4`, `I_2(m)` over exact cyclotomic
   numbers with zero `lib/math/nf` dependency), positive/negative/simple roots,
   heights, root strings, Chevalley extraspecial signs and structure constants
   `N_{alpha,beta}`, Weyl-invariant Coxeter form, simple reflections, root/
   weight/coroot/coweight lattices, Weyl orbits, and dominance reduction.

   Implements: ROOT_SYS where type cartan_t = Cartan.t and type cartan_name = Cartan.cartan_name *)
structure RootSys :>
  ROOT_SYS
    where type cartan_t = Cartan.t
    and type cartan_name = Cartan.cartan_name =
struct
  structure E = MathError
  structure Q = Rational

  type budget = {
    math : MathBudget.t,
    maxLieDim : int,
    maxRoots : int,
    maxWeylOrder : int,
    maxPbwDegree : int,
    maxWeightDim : int,
    maxKlLength : int,
    maxKmHeight : int
  }

  type cyc_val = {
    conductor : int,
    coeffs : Rational.t vector
  }

  type cartan_t = Cartan.t
  type cartan_name = Cartan.cartan_name

  datatype scalar_domain =
      RationalDomain
    | CyclotomicDomain
    | AlgClosureDomain

  type root_info = {
    index : int,
    rootCoords : Rational.t vector,
    corootCoords : Rational.t vector,
    simpleCoords : Rational.t vector,
    height : IntInf.int,
    isPositive : bool,
    isSimple : bool,
    isShort : bool,
    isLong : bool
  }

  type root_string = {
    p : int,
    q : int,
    indices : int list
  }

  val z0 : IntInf.int = IntInf.fromInt 0
  val z1 : IntInf.int = IntInf.fromInt 1
  val z2 : IntInf.int = IntInf.fromInt 2
  fun zi (n : int) : IntInf.int = IntInf.fromInt n

  (* ---- Persistent polymorphic AVL map (zero mutable refs) ---- *)

  datatype ('k, 'v) avl =
      Leaf
    | Node of int * 'k * 'v * ('k, 'v) avl * ('k, 'v) avl

  fun avlH Leaf = 0
    | avlH (Node (h, _, _, _, _)) = h

  fun avlMk (k, v, l, r) =
    let val hl = avlH l val hr = avlH r
    in Node ((if hl > hr then hl else hr) + 1, k, v, l, r)
    end

  fun avlRotL (Node (_, k, v, l, Node (_, rk, rv, rl, rr))) =
        avlMk (rk, rv, avlMk (k, v, l, rl), rr)
    | avlRotL t = t

  fun avlRotR (Node (_, k, v, Node (_, lk, lv, ll, lr), r)) =
        avlMk (lk, lv, ll, avlMk (k, v, lr, r))
    | avlRotR t = t

  fun avlBal (k, v, l, r) =
    let val d = avlH l - avlH r
    in
      if d > 1 then
        case l of
          Node (_, _, _, ll, lr) =>
            if avlH ll >= avlH lr then avlRotR (avlMk (k, v, l, r))
            else avlRotR (avlMk (k, v, avlRotL l, r))
        | Leaf => avlMk (k, v, l, r)
      else if d < ~1 then
        case r of
          Node (_, _, _, rl, rr) =>
            if avlH rr >= avlH rl then avlRotL (avlMk (k, v, l, r))
            else avlRotL (avlMk (k, v, l, avlRotR r))
        | Leaf => avlMk (k, v, l, r)
      else avlMk (k, v, l, r)
    end

  fun avlFind _ (Leaf, _) = NONE
    | avlFind cmp (Node (_, k, v, l, r), key) =
        case cmp (key, k) of
          EQUAL => SOME v
        | LESS => avlFind cmp (l, key)
        | GREATER => avlFind cmp (r, key)

  fun avlInsert _ (Leaf, key, value) = Node (1, key, value, Leaf, Leaf)
    | avlInsert cmp (Node (_, k, v, l, r), key, value) =
        case cmp (key, k) of
          EQUAL => avlMk (key, value, l, r)
        | LESS => avlBal (k, v, avlInsert cmp (l, key, value), r)
        | GREATER => avlBal (k, v, l, avlInsert cmp (r, key, value))

  (* ---- Exact cyclotomic arithmetic in Q(zeta_m) modulo Phi_m(x) ---- *)

  fun gcdInt (a : int, b : int) : int =
    let
      fun lp (x, 0) = if x < 0 then ~x else x
        | lp (x, y) = lp (y, x mod y)
    in
      lp (if a < 0 then ~a else a, if b < 0 then ~b else b)
    end

  fun lcmInt (a : int, b : int) : int =
    if a = 0 orelse b = 0 then 0
    else (a div gcdInt (a, b)) * b

  fun gcdExtInt (a : int, b : int) : int * int * int =
    if b = 0 then (a, 1, 0)
    else
      let val (g, x, y) = gcdExtInt (b, a mod b)
      in (g, y, x - (a div b) * y)
      end

  fun primeFactors (n : int) : int list =
    let
      fun go (m, d, acc) =
        if d * d > m then
          if m > 1 then List.rev (m :: acc) else List.rev acc
        else if m mod d = 0 then
          let
            fun divOut k = if k mod d = 0 then divOut (k div d) else k
          in
            go (divOut m, d + 1, d :: acc)
          end
        else go (m, if d = 2 then 3 else d + 2, acc)
    in
      go (n, 2, [])
    end

  fun phiPoly (m : int) : RatPoly.t =
    RatPoly.fromIntPoly (SpecialPoly.cyclo m)

  fun padCoeffs (p : RatPoly.t, deg : int) : Q.t vector =
    Vector.tabulate (deg, fn i => RatPoly.coeff (p, i))

  fun cycReduceRaw (m : int, p : RatPoly.t) : cyc_val =
    let
      val phi = phiPoly m
      val d = RatPoly.degree phi
      val (_, rem) = RatPoly.divRem (p, phi)
    in
      {conductor = m, coeffs = padCoeffs (rem, d)}
    end

  val cycZero : cyc_val = {conductor = 1, coeffs = Vector.fromList [Q.zero]}
  val cycOne : cyc_val = {conductor = 1, coeffs = Vector.fromList [Q.one]}

  fun cycFromRat (r : Q.t) : cyc_val =
    {conductor = 1, coeffs = Vector.fromList [r]}

  fun cycFromInt (n : int) : cyc_val = cycFromRat (Q.fromInt n)

  fun cycEmbedRaw (a : cyc_val, targetM : int) : cyc_val =
    if #conductor a = targetM then a
    else
      let
        val m = #conductor a
        val step = targetM div m
        val cs = #coeffs a
        val len = Vector.length cs
        val phiT = phiPoly targetM
        val dT = RatPoly.degree phiT
        fun build (i, acc) =
          if i >= len then acc
          else
            let val c = Vector.sub (cs, i)
            in
              if Q.isZero c then build (i + 1, acc)
              else
                let
                  val deg = i * step
                  val term = RatPoly.fromCoeffs
                    (Vector.tabulate (deg + 1, fn k => if k = deg then c else Q.zero))
                in
                  build (i + 1, RatPoly.add (acc, term))
                end
            end
        val (_, rem) = RatPoly.divRem (build (0, RatPoly.zero), phiT)
      in
        {conductor = targetM, coeffs = padCoeffs (rem, dT)}
      end

  fun cycIsRat (a : cyc_val) : Q.t option =
    let
      val cs = #coeffs a
      val n = Vector.length cs
      fun allZeroRest i =
        if i >= n then true
        else Q.isZero (Vector.sub (cs, i)) andalso allZeroRest (i + 1)
    in
      if n = 0 then SOME Q.zero
      else if allZeroRest 1 then SOME (Vector.sub (cs, 0))
      else NONE
    end

  fun cycShrink (a : cyc_val) : cyc_val =
    case cycIsRat a of
      SOME r => cycFromRat r
    | NONE =>
        let
          fun tryShrink (cur : cyc_val) : cyc_val =
            let
              val m = #conductor cur
              val cs = #coeffs cur
              val len = Vector.length cs
            in
              if m = 1 then cur
              else if m mod 2 = 0 andalso (m div 2) mod 2 = 1 then
                (* m = 2*k, k odd: zeta_{2k} = -zeta_k^{(k+1)/2} *)
                let
                  val k = m div 2
                  val h = (k + 1) div 2
                  val phiK = phiPoly k
                  val dK = RatPoly.degree phiK
                  fun build (i, acc) =
                    if i >= len then acc
                    else
                      let val c = Vector.sub (cs, i)
                      in
                        if Q.isZero c then build (i + 1, acc)
                        else
                          let
                            val sgn = if i mod 2 = 1 then Q.~ c else c
                            val exp = (i * h) mod k
                            val term = RatPoly.fromCoeffs
                              (Vector.tabulate (exp + 1, fn j => if j = exp then sgn else Q.zero))
                          in
                            build (i + 1, RatPoly.add (acc, term))
                          end
                      end
                  val (_, rem) = RatPoly.divRem (build (0, RatPoly.zero), phiK)
                  val cand = {conductor = k, coeffs = padCoeffs (rem, dK)}
                in
                  tryShrink cand
                end
              else
                let
                  val ps = primeFactors m
                  fun tryPrimes [] = cur
                    | tryPrimes (p :: rest) =
                        let val d = m div p
                        in
                          if d mod p = 0 then
                            (* Phi_m(x) = Phi_d(x^p): element in Q(zeta_d) iff only indices mult of p nonzero *)
                            let
                              fun ok i =
                                if i >= len then true
                                else (i mod p = 0 orelse Q.isZero (Vector.sub (cs, i))) andalso ok (i + 1)
                            in
                              if ok 0 then
                                let
                                  val phiD = phiPoly d
                                  val dD = RatPoly.degree phiD
                                  val cD = Vector.tabulate (dD, fn i =>
                                    if i * p < len then Vector.sub (cs, i * p) else Q.zero)
                                in
                                  tryShrink {conductor = d, coeffs = cD}
                                end
                              else tryPrimes rest
                            end
                          else if p = 2 then
                            tryPrimes rest
                          else
                            (* p odd, gcd(p, d) = 1: exact trace projection + exact re-embed verification *)
                            let
                              val (_, u, v) = gcdExtInt (d, p)
                              val phiD = phiPoly d
                              val dD = RatPoly.degree phiD
                              val invPm1 = Q.make (z1, zi (p - 1))
                              val pm1Q = Q.fromInt (p - 1)
                              val m1Q = Q.fromInt ~1
                              fun build (r, acc) =
                                if r >= len then acc
                                else
                                  let val c = Vector.sub (cs, r)
                                  in
                                    if Q.isZero c then build (r + 1, acc)
                                    else
                                      let
                                        val tr = if (r * u) mod p = 0 then pm1Q else m1Q
                                        val coeff = Q.* (Q.* (c, tr), invPm1)
                                        val rawE = (r * v) mod d
                                        val exp = if rawE < 0 then rawE + d else rawE
                                        val term = RatPoly.fromCoeffs
                                          (Vector.tabulate (exp + 1, fn j => if j = exp then coeff else Q.zero))
                                      in
                                        build (r + 1, RatPoly.add (acc, term))
                                      end
                                  end
                              val (_, rem) = RatPoly.divRem (build (0, RatPoly.zero), phiD)
                              val cand = {conductor = d, coeffs = padCoeffs (rem, dD)}
                              val reEmb = cycEmbedRaw (cand, m)
                            in
                              if #coeffs reEmb = #coeffs cur then
                                tryShrink cand
                              else
                                tryPrimes rest
                            end
                        end
                in
                  tryPrimes ps
                end
            end
          val shrunk = tryShrink a
        in
          case cycIsRat shrunk of
            SOME r => cycFromRat r
          | NONE => shrunk
        end

  fun cycRootOfUnity (m : int, k : int) : cyc_val =
    if m < 1 then E.raiseError (E.Domain, "RootSys.cycRootOfUnity", "conductor must be >= 1")
    else
      let
        val r0 = k mod m
        val r = if r0 < 0 then r0 + m else r0
        val g = gcdInt (m, r)
        val m' = m div g
        val r' = r div g
        val term = RatPoly.fromCoeffs
          (Vector.tabulate (r' + 1, fn j => if j = r' then Q.one else Q.zero))
      in
        cycShrink (cycReduceRaw (m', term))
      end

  fun cycEqual (a : cyc_val, b : cyc_val) : bool =
    if #conductor a = #conductor b then #coeffs a = #coeffs b
    else
      let
        val m = lcmInt (#conductor a, #conductor b)
      in
        #coeffs (cycEmbedRaw (a, m)) = #coeffs (cycEmbedRaw (b, m))
      end

  fun cycCompare (a : cyc_val, b : cyc_val) : order =
    let
      val sa = cycShrink a
      val sb = cycShrink b
    in
      case Int.compare (#conductor sa, #conductor sb) of
        EQUAL =>
          let
            val ca = #coeffs sa
            val cb = #coeffs sb
            val n = Vector.length ca
            fun lp i =
              if i >= n then EQUAL
              else
                case Q.compare (Vector.sub (ca, i), Vector.sub (cb, i)) of
                  EQUAL => lp (i + 1)
                | ord => ord
          in
            lp 0
          end
      | ord => ord
    end

  fun cycIsZero (a : cyc_val) : bool =
    let
      val cs = #coeffs a
      val n = Vector.length cs
      fun lp i = if i >= n then true else Q.isZero (Vector.sub (cs, i)) andalso lp (i + 1)
    in
      lp 0
    end

  fun cycAdd (a : cyc_val, b : cyc_val) : cyc_val =
    let
      val m = lcmInt (#conductor a, #conductor b)
      val ea = #coeffs (cycEmbedRaw (a, m))
      val eb = #coeffs (cycEmbedRaw (b, m))
      val n = Vector.length ea
    in
      cycShrink {conductor = m, coeffs = Vector.tabulate (n, fn i => Q.+ (Vector.sub (ea, i), Vector.sub (eb, i)))}
    end

  fun cycSub (a : cyc_val, b : cyc_val) : cyc_val =
    let
      val m = lcmInt (#conductor a, #conductor b)
      val ea = #coeffs (cycEmbedRaw (a, m))
      val eb = #coeffs (cycEmbedRaw (b, m))
      val n = Vector.length ea
    in
      cycShrink {conductor = m, coeffs = Vector.tabulate (n, fn i => Q.- (Vector.sub (ea, i), Vector.sub (eb, i)))}
    end

  fun cycNeg (a : cyc_val) : cyc_val =
    {conductor = #conductor a, coeffs = Vector.map Q.~ (#coeffs a)}

  fun cycMul (a : cyc_val, b : cyc_val) : cyc_val =
    let
      val m = lcmInt (#conductor a, #conductor b)
      val ea = RatPoly.fromCoeffs (#coeffs (cycEmbedRaw (a, m)))
      val eb = RatPoly.fromCoeffs (#coeffs (cycEmbedRaw (b, m)))
    in
      cycShrink (cycReduceRaw (m, RatPoly.mul (ea, eb)))
    end

  fun cycInvOpt (a : cyc_val) : cyc_val option =
    if cycIsZero a then NONE
    else
      let
        val m = #conductor a
        val pa = RatPoly.fromCoeffs (#coeffs a)
        val phi = phiPoly m
        val {g, u, ...} = RatPoly.gcdExt (pa, phi)
      in
        if RatPoly.degree g <> 0 then NONE
        else
          let val invG = Q.inv (RatPoly.lead g)
          in SOME (cycShrink (cycReduceRaw (m, RatPoly.scale (invG, u))))
          end
      end

  fun cycInv (a : cyc_val) : cyc_val =
    case cycInvOpt a of
      SOME v => v
    | NONE => E.raiseError (E.DivByZero, "RootSys.cycInv", "division by zero in cyclotomic field")

  fun cycToString (a : cyc_val) : string =
    let
      val s = cycShrink a
      val m = #conductor s
      val cs = #coeffs s
    in
      if m = 1 then Q.toString (Vector.sub (cs, 0))
      else
        "Cyc(" ^ Int.toString m ^ ", ["
        ^ String.concatWith "," (Vector.foldr (fn (r, acc) => Q.toString r :: acc) [] cs)
        ^ "])"
    end

  val cycRingCtx : cyc_val RingCtx.ring_ctx = {
    name = "Q(zeta)",
    isCommutative = true,
    characteristic = z0,
    zero = cycZero,
    one = cycOne,
    isZero = cycIsZero,
    equal = cycEqual,
    compare = cycCompare,
    toString = cycToString,
    add = cycAdd,
    sub = cycSub,
    neg = cycNeg,
    mul = cycMul,
    fromInt = fn k => cycFromRat (Q.fromIntInf k),
    invOpt = cycInvOpt
  }

  val cycFieldCtx : cyc_val RingCtx.field_ctx = {
    ring = cycRingCtx,
    inv = cycInv,
    divF = fn (a, b) => cycMul (a, cycInv b),
    fromRational = cycFromRat
  }

  (* Exact -2 * cos(pi / m) = -(zeta_{2m} + zeta_{2m}^{-1}) *)
  fun negTwoCosPiOver (m : int) : cyc_val =
    if m = 1 then cycFromInt 2
    else if m = 2 then cycZero
    else if m = 3 then cycFromInt ~1
    else
      cycNeg (cycAdd (cycRootOfUnity (2 * m, 1), cycRootOfUnity (2 * m, 2 * m - 1)))

  (* ---- Vector comparison helpers ---- *)

  fun cmpRatVec (u : Q.t vector, v : Q.t vector) : order =
    let
      val lu = Vector.length u
      val lv = Vector.length v
    in
      case Int.compare (lu, lv) of
        EQUAL =>
          let
            fun lp i =
              if i >= lu then EQUAL
              else
                case Q.compare (Vector.sub (u, i), Vector.sub (v, i)) of
                  EQUAL => lp (i + 1)
                | ord => ord
          in
            lp 0
          end
      | ord => ord
    end

  fun cmpCycVec (u : cyc_val vector, v : cyc_val vector) : order =
    let
      val lu = Vector.length u
      val lv = Vector.length v
    in
      case Int.compare (lu, lv) of
        EQUAL =>
          let
            fun lp i =
              if i >= lu then EQUAL
              else
                case cycCompare (Vector.sub (u, i), Vector.sub (v, i)) of
                  EQUAL => lp (i + 1)
                | ord => ord
          in
            lp 0
          end
      | ord => ord
    end

  fun cmpIntPair ((a1, b1), (a2, b2)) : order =
    case Int.compare (a1, a2) of
      EQUAL => Int.compare (b1, b2)
    | ord => ord

  (* ---- Internal representation of RootSys.t ---- *)

  type rat_data = {
    cartanMat : IntMat.t,
    cartanInv : RatMat.t,
    simpleRoots : RatMat.t,
    simpleCoroots : RatMat.t,
    roots : Q.t vector vector,        (* length 2*N *)
    coroots : Q.t vector vector,      (* length 2*N *)
    simpleCoords : Q.t vector vector, (* length 2*N *)
    heights : IntInf.int vector,      (* length 2*N *)
    rootMap : (Q.t vector, int) avl,        (* ambient root -> idx *)
    simpleMap : (Q.t vector, int) avl,      (* simpleCoords -> idx *)
    coxForm : RatMat.t,
    rootNorms : Q.t vector,           (* length 2*N *)
    shortFlags : bool vector,         (* length 2*N *)
    longFlags : bool vector,          (* length 2*N *)
    extraspecial : (int * int) vector,      (* length N - rank (or 0 if rank = N) *)
    specialSigns : (int * int, int) avl     (* (i, j) with 0 <= i < j < N and alpha_i+alpha_j in Phi+ -> +-1 *)
  }

  type cyc_data = {
    simpleRoots : cyc_val MatCtx.mat,
    simpleCoroots : cyc_val MatCtx.mat,
    roots : cyc_val vector vector,
    coroots : cyc_val vector vector,
    rootMap : (cyc_val vector, int) avl
  }

  type t = {
    rank : int,
    dim : int,
    cartan : Cartan.t,
    domain : scalar_domain,
    numPos : int,
    ratOpt : rat_data option,
    cycOpt : cyc_data option,
    simplePerms : Perm.t vector
  }

  (* ---- Rational vector/matrix arithmetic helpers ---- *)

  fun ratDot (u : Q.t vector, v : Q.t vector) : Q.t =
    let
      val n = Vector.length u
      fun lp i acc =
        if i >= n then acc
        else lp (i + 1) (Q.+ (acc, Q.* (Vector.sub (u, i), Vector.sub (v, i))))
    in
      lp 0 Q.zero
    end

  fun ratVecAdd (u : Q.t vector, v : Q.t vector) : Q.t vector =
    Vector.tabulate (Vector.length u, fn i => Q.+ (Vector.sub (u, i), Vector.sub (v, i)))

  fun ratVecSub (u : Q.t vector, v : Q.t vector) : Q.t vector =
    Vector.tabulate (Vector.length u, fn i => Q.- (Vector.sub (u, i), Vector.sub (v, i)))

  fun ratVecNeg (u : Q.t vector) : Q.t vector =
    Vector.map Q.~ u

  fun ratVecScale (c : Q.t, u : Q.t vector) : Q.t vector =
    Vector.map (fn x => Q.* (c, x)) u

  fun ratRowMulMat (v : Q.t vector, m : RatMat.t) : Q.t vector =
    let
      val r = RatMat.rows m
      val c = RatMat.cols m
    in
      Vector.tabulate (c, fn j =>
        let
          fun lp i acc =
            if i >= r then acc
            else lp (i + 1) (Q.+ (acc, Q.* (Vector.sub (v, i), RatMat.sub (m, i, j))))
        in
          lp 0 Q.zero
        end)
    end

  fun cycDot (u : cyc_val vector, v : cyc_val vector) : cyc_val =
    let
      val n = Vector.length u
      fun lp i acc =
        if i >= n then acc
        else lp (i + 1) (cycAdd (acc, cycMul (Vector.sub (u, i), Vector.sub (v, i))))
    in
      lp 0 cycZero
    end

  fun cycVecAdd (u : cyc_val vector, v : cyc_val vector) : cyc_val vector =
    Vector.tabulate (Vector.length u, fn i => cycAdd (Vector.sub (u, i), Vector.sub (v, i)))

  fun cycVecSub (u : cyc_val vector, v : cyc_val vector) : cyc_val vector =
    Vector.tabulate (Vector.length u, fn i => cycSub (Vector.sub (u, i), Vector.sub (v, i)))

  fun cycVecNeg (u : cyc_val vector) : cyc_val vector =
    Vector.map cycNeg u

  fun cycVecScale (c : cyc_val, u : cyc_val vector) : cyc_val vector =
    Vector.map (fn x => cycMul (c, x)) u

  (* ---- Crystallographic root system construction ---- *)

  fun buildCoxeterForm (c : Cartan.t, simpleR : RatMat.t, simpleCR : RatMat.t) : RatMat.t * Q.t vector =
    let
      val r = Cartan.rank c
      val d = RatMat.cols simpleR
    in
      if r = 0 then (RatMat.identity d, Vector.fromList [])
      else
        let
          val cmat = Cartan.cartanMatrix c
          (* Compute per-component symmetrizer so long/short ratios are clean per component *)
          val sym = valOf (Cartan.symmetrizerOpt c)
          val maxD = Vector.foldl (fn (x, acc) => if IntInf.> (x, acc) then x else acc) z1 sym
          (* g_i = 2 * maxD / sym_i, normalized so every component has min g_i = 2 *)
          val rawG = Vector.map (fn di => Q.make (IntInf.* (z2, maxD), di)) sym
          (* Gram matrix in simple-root basis: G_{ij} = (1/2) * C_{ij} * g_j *)
          val gSimple =
            RatMat.fromRows (Vector.tabulate (r, fn i =>
              Vector.tabulate (r, fn j =>
                Q.* (Q.make (IntMat.sub (cmat, i, j), z2), Vector.sub (rawG, j)))))
          val gAmb =
            if d = r then
              let
                val aInv = valOf (RatMat.invOpt simpleR)
              in
                RatMat.mul (RatMat.mul (aInv, gSimple), RatMat.transpose aInv)
              end
            else
              (* Extend simpleR with a basis K of left kernel of simpleCR^T (orthogonal to coroots) *)
              let
                val kMat = RatMat.ker (RatMat.transpose simpleCR)
                val kRows = RatMat.toRows kMat
                val aRows = RatMat.toRows simpleR
                val mMat = RatMat.fromRows (Vector.concat [aRows, kRows])
                val mInv = valOf (RatMat.invOpt mMat)
                val block = RatMat.directSum [gSimple, RatMat.identity (d - r)]
              in
                RatMat.mul (RatMat.mul (mInv, block), RatMat.transpose mInv)
              end
        in
          (gAmb, rawG)
        end
    end

  fun computeExtraspecialAndSigns
        (r : int,
         nPos : int,
         isReduced : bool,
         simpleCoords : Q.t vector vector,
         simpleMap : (Q.t vector, int) avl,
         rootNorms : Q.t vector) : (int * int) vector * (int * int, int) avl =
    if not isReduced orelse nPos <= r then
      (Vector.fromList [], Leaf)
    else
      let
        fun sumIdx (i, j) =
          avlFind cmpRatVec (simpleMap, ratVecAdd (Vector.sub (simpleCoords, i), Vector.sub (simpleCoords, j)))
        fun negIdx i = if i < nPos then i + nPos else i - nPos
        fun pVal (alphaIdx, betaIdx) =
          let
            val a = Vector.sub (simpleCoords, alphaIdx)
            fun loop (cur, p) =
              let val nxt = ratVecSub (cur, a)
              in
                case avlFind cmpRatVec (simpleMap, nxt) of
                  SOME _ => loop (nxt, p + 1)
                | NONE => p
              end
          in
            loop (Vector.sub (simpleCoords, betaIdx), 0)
          end

        (* For each non-simple positive root k in r..nPos-1, find minimal i < j with alpha_i + alpha_j = alpha_k *)
        val extraspecialArr =
          Vector.tabulate (nPos - r, fn offset =>
            let
              val k = r + offset
              val vk = Vector.sub (simpleCoords, k)
              fun findMin i =
                if i >= nPos then (0, 0)
                else
                  let val diff = ratVecSub (vk, Vector.sub (simpleCoords, i))
                  in
                    case avlFind cmpRatVec (simpleMap, diff) of
                      SOME j =>
                        if j < nPos andalso i < j then (i, j)
                        else findMin (i + 1)
                    | NONE => findMin (i + 1)
                  end
            in
              findMin 0
            end)

        (* Sign lookup from currently known specialSigns map for ANY pair (u, v) in 0..2*nPos-1 *)
        fun lookupSign (sMap : (int * int, int) avl, u : int, v : int) : int =
          case sumIdx (u, v) of
            NONE => 0
          | SOME w =>
              let
                val uPos = u < nPos
                val vPos = v < nPos
                val wPos = w < nPos
                fun specialEps (a, b) =
                  if a < b then Option.getOpt (avlFind cmpIntPair (sMap, (a, b)), 0)
                  else ~(Option.getOpt (avlFind cmpIntPair (sMap, (b, a)), 0))
              in
                if uPos andalso vPos then specialEps (u, v)
                else if (not uPos) andalso (not vPos) then ~(specialEps (u - nPos, v - nPos))
                else if uPos andalso (not vPos) then
                  let val v' = v - nPos
                  in
                    if wPos then ~(specialEps (v', w))
                    else ~(specialEps (u, w - nPos))
                  end
                else
                  ~(lookupSign (sMap, v, u))
              end

        fun lookupN (sMap : (int * int, int) avl, u : int, v : int) : IntInf.int =
          let val eps = lookupSign (sMap, u, v)
          in
            if eps = 0 then z0
            else IntInf.* (zi eps, zi (pVal (u, v) + 1))
          end

        (* Populate specialSigns in order of increasing root index k = r .. nPos - 1 (non-decreasing height!) *)
        fun processRoot (k : int, sMap0 : (int * int, int) avl) : (int * int, int) avl =
          if k >= nPos then sMap0
          else
            let
              val (r1, s1) = Vector.sub (extraspecialArr, k - r)
              (* Canonical choice: extraspecial sign = +1 *)
              val sMap1 = avlInsert cmpIntPair (sMap0, (r1, s1), 1)
              val vk = Vector.sub (simpleCoords, k)
              val nr1MinusK = lookupN (sMap1, r1, negIdx k)
              fun scanPairs (i, curMap) =
                if i >= k then curMap
                else
                  let val diff = ratVecSub (vk, Vector.sub (simpleCoords, i))
                  in
                    case avlFind cmpRatVec (simpleMap, diff) of
                      SOME j =>
                        if j < nPos andalso i < j andalso (i <> r1 orelse j <> s1) then
                          let
                            val negI = negIdx i
                            val negJ = negIdx j
                            val t2 =
                              case sumIdx (negJ, r1) of
                                NONE => z0
                              | SOME d1 => IntInf.* (lookupN (curMap, negJ, r1), lookupN (curMap, negI, d1))
                            val t3 =
                              case sumIdx (r1, negI) of
                                NONE => z0
                              | SOME d2 => IntInf.* (lookupN (curMap, r1, negI), lookupN (curMap, negJ, d2))
                            val num = IntInf.+ (t2, t3)
                            val nIJ = IntInf.quot (num, nr1MinusK)
                            val sgn = if IntInf.> (nIJ, z0) then 1 else if IntInf.< (nIJ, z0) then ~1 else 0
                          in
                            scanPairs (i + 1, avlInsert cmpIntPair (curMap, (i, j), sgn))
                          end
                        else scanPairs (i + 1, curMap)
                    | NONE => scanPairs (i + 1, curMap)
                  end
            in
              processRoot (k + 1, scanPairs (0, sMap1))
            end

        val finalSigns = processRoot (r, Leaf)
      in
        (extraspecialArr, finalSigns)
      end

  fun buildRationalRootSys
        (bdg : budget,
         c : Cartan.t,
         simpleR : RatMat.t,
         simpleCR : RatMat.t,
         isRed : bool) : t =
    let
      val r = Cartan.rank c
      val d = RatMat.cols simpleR
      val cmat = Cartan.cartanMatrix c
      val cRat = RatMat.fromIntMat cmat
      val cInv =
        if r = 0 then RatMat.identity 0
        else
          case RatMat.invOpt cRat of
            SOME inv => inv
          | NONE => E.raiseError (E.Domain, "RootSys", "Cartan matrix is singular (infinite type)")

      val aRows = RatMat.toRows simpleR
      val bRows = RatMat.toRows simpleCR
      val simpleUnits = Vector.tabulate (r, fn i =>
        Vector.tabulate (r, fn j => if i = j then Q.one else Q.zero))

      fun reflectSimple (sc : Q.t vector, i : int) : Q.t vector =
        let
          (* <v, alpha_i^v> = sum_k sc[k] * C[k, i] *)
          fun dot k acc =
            if k >= r then acc
            else dot (k + 1) (Q.+ (acc, Q.* (Vector.sub (sc, k), Q.fromIntInf (IntMat.sub (cmat, k, i)))))
          val pairing = dot 0 Q.zero
        in
          Vector.tabulate (r, fn j =>
            if j = i then Q.- (Vector.sub (sc, i), pairing)
            else Vector.sub (sc, j))
        end

      fun reflectAmbRoot (v : Q.t vector, i : int) : Q.t vector =
        let
          val bi = Vector.sub (bRows, i)
          val ai = Vector.sub (aRows, i)
          val p = ratDot (v, bi)
        in
          ratVecSub (v, ratVecScale (p, ai))
        end

      fun reflectAmbCoroot (u : Q.t vector, i : int) : Q.t vector =
        let
          val ai = Vector.sub (aRows, i)
          val bi = Vector.sub (bRows, i)
          val p = ratDot (ai, u)
        in
          ratVecSub (u, ratVecScale (p, bi))
        end

      fun vecHeight (sc : Q.t vector) : IntInf.int =
        let
          val s = Vector.foldl Q.+ Q.zero sc
        in
          Q.num s
        end

      (* Initial positive seeds: simple roots (plus 2*alpha_i for non-reduced BC_n short simple roots) *)
      val halfQ = Q.make (z1, z2)
      val twoQ = Q.fromInt 2
      val initSeeds : (Q.t vector * Q.t vector * Q.t vector) list =
        let
          val simples = List.tabulate (r, fn i =>
            (Vector.sub (simpleUnits, i), Vector.sub (aRows, i), Vector.sub (bRows, i)))
          val doubled =
            if isRed then []
            else
              (* In BC_n (or direct sum containing BC_k), find short simple roots of BC components *)
              let
                fun addBC ([], _, acc) = List.rev acc
                  | addBC (cp :: rest, off, acc) =
                      let
                        val k = if #family cp = Cartan.T then 0 else #rank cp
                      in
                        if #family cp = Cartan.BC then
                          let
                            val idx = off + k - 1
                            val sc2 = ratVecScale (twoQ, Vector.sub (simpleUnits, idx))
                            val a2 = ratVecScale (twoQ, Vector.sub (aRows, idx))
                            val b2 = ratVecScale (halfQ, Vector.sub (bRows, idx))
                          in
                            addBC (rest, off + k, (sc2, a2, b2) :: acc)
                          end
                        else addBC (rest, off + k, acc)
                      end
              in
                addBC (Cartan.name c, 0, [])
              end
        in
          simples @ doubled
        end

      val maxPos = #maxRoots bdg div 2
      val () = LieBudget.checkRoots (bdg, "RootSys", 2 * List.length initSeeds)

      (* BFS over positive roots: s_i(Phi+ \ {alpha_i, 2*alpha_i}) = Phi+ \ {alpha_i, 2*alpha_i} *)
      fun isFixedNeg (sc : Q.t vector, i : int) : bool =
        let
          val si = Vector.sub (simpleUnits, i)
        in
          sc = si orelse ((not isRed) andalso sc = ratVecScale (twoQ, si))
        end

      fun bfs (queue : (Q.t vector * Q.t vector * Q.t vector) list,
               seen : (Q.t vector, Q.t vector * Q.t vector) avl,
               count : int,
               items : (Q.t vector * Q.t vector * Q.t vector) list)
          : (Q.t vector * Q.t vector * Q.t vector) list =
        case queue of
          [] => items
        | (sc, rc, crc) :: qs =>
            let
              fun tryGen (i, qAcc, sAcc, cnt, itAcc) =
                if i >= r then (qAcc, sAcc, cnt, itAcc)
                else if isFixedNeg (sc, i) then tryGen (i + 1, qAcc, sAcc, cnt, itAcc)
                else
                  let
                    val sc' = reflectSimple (sc, i)
                  in
                    case avlFind cmpRatVec (sAcc, sc') of
                      SOME _ => tryGen (i + 1, qAcc, sAcc, cnt, itAcc)
                    | NONE =>
                        let
                          val cnt' = cnt + 1
                          val () =
                            if cnt' > maxPos then
                              E.raiseError (E.Budget, "RootSys", "root count exceeds maxRoots budget")
                            else ()
                          val rc' = reflectAmbRoot (rc, i)
                          val crc' = reflectAmbCoroot (crc, i)
                          val entry = (sc', rc', crc')
                        in
                          tryGen (i + 1, entry :: qAcc, avlInsert cmpRatVec (sAcc, sc', (rc', crc')), cnt', entry :: itAcc)
                        end
                  end
              val (qs', seen', cnt', items') = tryGen (0, qs, seen, count, items)
            in
              bfs (qs', seen', cnt', items')
            end

      val initSeen =
        List.foldl (fn ((sc, rc, crc), acc) => avlInsert cmpRatVec (acc, sc, (rc, crc))) Leaf initSeeds
      val allPosUnsorted = bfs (initSeeds, initSeen, List.length initSeeds, initSeeds)

      (* Separate simple roots 0..r-1 in exact order, then sort remaining positive roots by (height, simpleCoords) *)
      val simpleSet =
        List.foldl (fn (i, acc) => avlInsert cmpRatVec (acc, Vector.sub (simpleUnits, i), i))
                   Leaf (List.tabulate (r, fn i => i))
      val nonSimples =
        List.filter (fn (sc, _, _) => not (Option.isSome (avlFind cmpRatVec (simpleSet, sc)))) allPosUnsorted
      fun cmpPos ((sc1, _, _), (sc2, _, _)) =
        case IntInf.compare (vecHeight sc1, vecHeight sc2) of
          EQUAL => cmpRatVec (sc1, sc2)
        | ord => ord
      val simpleOrdered = List.tabulate (r, fn i => (Vector.sub (simpleUnits, i), Vector.sub (aRows, i), Vector.sub (bRows, i)))
      val posOrdered = simpleOrdered @ ListSort.sort cmpPos nonSimples
      val nPos = List.length posOrdered
      val () = LieBudget.checkRoots (bdg, "RootSys", 2 * nPos)

      val negOrdered =
        List.map (fn (sc, rc, crc) => (ratVecNeg sc, ratVecNeg rc, ratVecNeg crc)) posOrdered
      val allOrdered = posOrdered @ negOrdered

      val simpleCoordsVec = Vector.fromList (List.map #1 allOrdered)
      val rootsVec = Vector.fromList (List.map #2 allOrdered)
      val corootsVec = Vector.fromList (List.map #3 allOrdered)
      val heightsVec = Vector.map vecHeight simpleCoordsVec

      val (rootMap, simpleMap) =
        let
          fun loop (idx, rm, sm) =
            if idx >= 2 * nPos then (rm, sm)
            else
              loop (idx + 1,
                    avlInsert cmpRatVec (rm, Vector.sub (rootsVec, idx), idx),
                    avlInsert cmpRatVec (sm, Vector.sub (simpleCoordsVec, idx), idx))
        in
          loop (0, Leaf, Leaf)
        end

      val (coxForm, _) = buildCoxeterForm (c, simpleR, simpleCR)
      val rootNorms =
        Vector.tabulate (2 * nPos, fn idx =>
          let val v = Vector.sub (rootsVec, idx)
          in ratDot (v, ratRowMulMat (v, coxForm))
          end)

      (* Short/long classification per irreducible component *)
      val compOfSimple : int vector =
        let
          val cox = Cartan.coxeterMatrix c
          (* Find connected component ID of each simple root *)
          fun bfsComp (start, cid, cidVec) =
            let
              fun setV (v, i, x) = Vector.tabulate (r, fn k => if k = i then x else Vector.sub (v, k))
              fun go ([], cv) = cv
                | go (u :: qs, cv) =
                    let
                      fun scan (v, qAcc, cvAcc) =
                        if v >= r then (qAcc, cvAcc)
                        else if u <> v andalso Vector.sub (cvAcc, v) < 0
                                andalso IntMat.sub (cox, u, v) <> z2 then
                          scan (v + 1, v :: qAcc, setV (cvAcc, v, cid))
                        else scan (v + 1, qAcc, cvAcc)
                      val (qs', cv') = scan (0, qs, cv)
                    in
                      go (qs', cv')
                    end
            in
              go ([start], setV (cidVec, start, cid))
            end
          fun assignAll (i, cid, cv) =
            if i >= r then cv
            else if Vector.sub (cv, i) >= 0 then assignAll (i + 1, cid, cv)
            else assignAll (i + 1, cid + 1, bfsComp (i, cid, cv))
        in
          assignAll (0, 0, Vector.tabulate (r, fn _ => ~1))
        end

      fun rootComp idx =
        let
          val sc = Vector.sub (simpleCoordsVec, idx)
          fun findNz i =
            if i >= r then 0
            else if not (Q.isZero (Vector.sub (sc, i))) then Vector.sub (compOfSimple, i)
            else findNz (i + 1)
        in
          findNz 0
        end

      val numComps =
        if r = 0 then 0
        else 1 + Vector.foldl Int.max 0 compOfSimple
      val compMinMax : (Q.t * Q.t) vector =
        Vector.tabulate (numComps, fn cid =>
          let
            fun scan (idx, accOpt) =
              if idx >= nPos then Option.getOpt (accOpt, (Q.zero, Q.zero))
              else if rootComp idx = cid then
                let val nm = Vector.sub (rootNorms, idx)
                in
                  case accOpt of
                    NONE => scan (idx + 1, SOME (nm, nm))
                  | SOME (mn, mx) => scan (idx + 1, SOME (Q.min (mn, nm), Q.max (mx, nm)))
                end
              else scan (idx + 1, accOpt)
          in
            scan (0, NONE)
          end)

      val shortFlags =
        Vector.tabulate (2 * nPos, fn idx =>
          if numComps = 0 then false
          else
            let val (mn, _) = Vector.sub (compMinMax, rootComp idx)
            in Vector.sub (rootNorms, idx) = mn
            end)
      val longFlags =
        Vector.tabulate (2 * nPos, fn idx =>
          if numComps = 0 then false
          else
            let val (_, mx) = Vector.sub (compMinMax, rootComp idx)
            in Vector.sub (rootNorms, idx) = mx
            end)

      val (extraspecialArr, specialSignsMap) =
        computeExtraspecialAndSigns (r, nPos, isRed, simpleCoordsVec, simpleMap, rootNorms)

      val simplePerms =
        Vector.tabulate (r, fn i =>
          let
            val imgs = Vector.tabulate (2 * nPos, fn idx =>
              let
                val sc' = reflectSimple (Vector.sub (simpleCoordsVec, idx), i)
              in
                1 + valOf (avlFind cmpRatVec (simpleMap, sc'))
              end)
          in
            Perm.fromImages imgs
          end)

      val rData : rat_data = {
        cartanMat = cmat,
        cartanInv = cInv,
        simpleRoots = simpleR,
        simpleCoroots = simpleCR,
        roots = rootsVec,
        coroots = corootsVec,
        simpleCoords = simpleCoordsVec,
        heights = heightsVec,
        rootMap = rootMap,
        simpleMap = simpleMap,
        coxForm = coxForm,
        rootNorms = rootNorms,
        shortFlags = shortFlags,
        longFlags = longFlags,
        extraspecial = extraspecialArr,
        specialSigns = specialSignsMap
      }
    in
      {
        rank = r,
        dim = d,
        cartan = c,
        domain = RationalDomain,
        numPos = nPos,
        ratOpt = SOME rData,
        cycOpt = NONE,
        simplePerms = simplePerms
      }
    end

  (* ---- Non-crystallographic / general cyclotomic root system construction ---- *)

  fun buildCyclotomicRootSys
        (bdg : budget,
         c : Cartan.t,
         simpleR : cyc_val MatCtx.mat,
         simpleCR : cyc_val MatCtx.mat) : t =
    let
      val r = Vector.length simpleR
      val d = if r = 0 then 0 else Vector.length (Vector.sub (simpleR, 0))
      val maxPos = #maxRoots bdg div 2
      val () = LieBudget.checkRoots (bdg, "RootSys", 2 * r)

      fun reflectAmbRoot (v : cyc_val vector, i : int) : cyc_val vector =
        let
          val bi = Vector.sub (simpleCR, i)
          val ai = Vector.sub (simpleR, i)
          val p = cycDot (v, bi)
        in
          cycVecSub (v, cycVecScale (p, ai))
        end

      fun reflectAmbCoroot (u : cyc_val vector, i : int) : cyc_val vector =
        let
          val ai = Vector.sub (simpleR, i)
          val bi = Vector.sub (simpleCR, i)
          val p = cycDot (ai, u)
        in
          cycVecSub (u, cycVecScale (p, bi))
        end

      val initSeeds = List.tabulate (r, fn i => (Vector.sub (simpleR, i), Vector.sub (simpleCR, i)))
      val initSeen =
        List.foldl (fn ((rc, crc), acc) => avlInsert cmpCycVec (acc, rc, crc)) Leaf initSeeds

      fun bfs (queue : (cyc_val vector * cyc_val vector) list,
               seen : (cyc_val vector, cyc_val vector) avl,
               count : int,
               items : (cyc_val vector * cyc_val vector) list)
          : (cyc_val vector * cyc_val vector) list =
        case queue of
          [] => items
        | (rc, crc) :: qs =>
            let
              fun tryGen (i, qAcc, sAcc, cnt, itAcc) =
                if i >= r then (qAcc, sAcc, cnt, itAcc)
                else if cmpCycVec (rc, Vector.sub (simpleR, i)) = EQUAL then
                  tryGen (i + 1, qAcc, sAcc, cnt, itAcc)
                else
                  let
                    val rc' = reflectAmbRoot (rc, i)
                  in
                    case avlFind cmpCycVec (sAcc, rc') of
                      SOME _ => tryGen (i + 1, qAcc, sAcc, cnt, itAcc)
                    | NONE =>
                        let
                          val cnt' = cnt + 1
                          val () =
                            if cnt' > maxPos then
                              E.raiseError (E.Budget, "RootSys", "cyclotomic root count exceeds maxRoots budget")
                            else ()
                          val crc' = reflectAmbCoroot (crc, i)
                          val entry = (rc', crc')
                        in
                          tryGen (i + 1, entry :: qAcc, avlInsert cmpCycVec (sAcc, rc', crc'), cnt', entry :: itAcc)
                        end
                  end
              val (qs', seen', cnt', items') = tryGen (0, qs, seen, count, items)
            in
              bfs (qs', seen', cnt', items')
            end

      val allPosUnsorted = bfs (initSeeds, initSeen, r, initSeeds)
      val simpleSet =
        List.foldl (fn (i, acc) => avlInsert cmpCycVec (acc, Vector.sub (simpleR, i), i))
                   Leaf (List.tabulate (r, fn i => i))
      val nonSimples =
        List.filter (fn (rc, _) => not (Option.isSome (avlFind cmpCycVec (simpleSet, rc)))) allPosUnsorted
      val posOrdered =
        initSeeds @ ListSort.sort (fn ((a, _), (b, _)) => cmpCycVec (a, b)) nonSimples
      val nPos = List.length posOrdered
      val () = LieBudget.checkRoots (bdg, "RootSys", 2 * nPos)

      val negOrdered = List.map (fn (rc, crc) => (cycVecNeg rc, cycVecNeg crc)) posOrdered
      val allOrdered = posOrdered @ negOrdered
      val rootsVec = Vector.fromList (List.map #1 allOrdered)
      val corootsVec = Vector.fromList (List.map #2 allOrdered)

      val rootMap =
        let
          fun loop (idx, rm) =
            if idx >= 2 * nPos then rm
            else loop (idx + 1, avlInsert cmpCycVec (rm, Vector.sub (rootsVec, idx), idx))
        in
          loop (0, Leaf)
        end

      val simplePerms =
        Vector.tabulate (r, fn i =>
          let
            val imgs = Vector.tabulate (2 * nPos, fn idx =>
              let val rc' = reflectAmbRoot (Vector.sub (rootsVec, idx), i)
              in 1 + valOf (avlFind cmpCycVec (rootMap, rc'))
              end)
          in
            Perm.fromImages imgs
          end)

      val cData : cyc_data = {
        simpleRoots = simpleR,
        simpleCoroots = simpleCR,
        roots = rootsVec,
        coroots = corootsVec,
        rootMap = rootMap
      }
    in
      {
        rank = r,
        dim = d,
        cartan = c,
        domain = CyclotomicDomain,
        numPos = nPos,
        ratOpt = NONE,
        cycOpt = SOME cData,
        simplePerms = simplePerms
      }
    end

  (* ---- Public constructors ---- *)

  fun fromCartan (bdg : budget) (c : Cartan.t) : t =
    if not (Cartan.isFinite c) then
      E.raiseError (E.Domain, "RootSys.fromCartan", "root system requires a finite Coxeter/Cartan type")
    else
      let
        val r = Cartan.rank c
        val () =
          case Cartan.numPositiveRootsOpt c of
            SOME nPos => LieBudget.checkRoots (bdg, "RootSys.fromCartan", 2 * nPos)
          | NONE => ()
      in
        case Cartan.cartanMatrixOpt c of
          SOME cm =>
            (* Adjoint basis: simpleRoots = I_r, simpleCoroots = C^T so simpleRoots * simpleCoroots^T = C *)
            buildRationalRootSys
              (bdg, c, RatMat.identity r, RatMat.fromIntMat (IntMat.transpose cm), Cartan.isReduced c)
        | NONE =>
            (* Non-crystallographic finite type (H_3, H_4, I_2(m)): simpleRoots = I_r, simpleCoroots = G *)
            let
              val cox = Cartan.coxeterMatrix c
              val idCyc = Vector.tabulate (r, fn i =>
                Vector.tabulate (r, fn j => if i = j then cycOne else cycZero))
              val gramCyc = Vector.tabulate (r, fn i =>
                Vector.tabulate (r, fn j =>
                  negTwoCosPiOver (IntInf.toInt (IntMat.sub (cox, i, j)))))
            in
              buildCyclotomicRootSys (bdg, c, idCyc, gramCyc)
            end
      end

  fun fromName (bdg : budget) (text : string) : t =
    fromCartan bdg (Cartan.fromNameString text)

  fun fromCartanMatrix (bdg : budget) (mat : IntMat.t) : t =
    fromCartan bdg (Cartan.fromCartanMatrix mat)

  fun fromRootsAndCoroots (bdg : budget) ({simpleRoots, simpleCoroots} : {simpleRoots : RatMat.t, simpleCoroots : RatMat.t}) : t =
    let
      val r1 = RatMat.rows simpleRoots
      val d1 = RatMat.cols simpleRoots
      val r2 = RatMat.rows simpleCoroots
      val d2 = RatMat.cols simpleCoroots
      val () =
        if r1 <> r2 orelse d1 <> d2 then
          E.raiseError (E.DimensionMismatch, "RootSys.fromRootsAndCoroots", "simpleRoots and simpleCoroots dimensions differ")
        else if r1 > d1 then
          E.raiseError (E.Domain, "RootSys.fromRootsAndCoroots", "rank exceeds ambient dimension")
        else ()
      val pairMat = RatMat.mul (simpleRoots, RatMat.transpose simpleCoroots)
      val cmat =
        IntMat.tabulate (r1, r1, fn (i, j) =>
          let val q = RatMat.sub (pairMat, i, j)
          in
            if Q.isInt q then Q.num q
            else E.raiseError (E.Domain, "RootSys.fromRootsAndCoroots", "root-coroot pairing is not integral")
          end)
      val c = Cartan.fromCartanMatrix cmat
      val () =
        if not (Cartan.isFinite c) then
          E.raiseError (E.Domain, "RootSys.fromRootsAndCoroots", "pairing does not define a finite Cartan matrix")
        else ()
    in
      buildRationalRootSys (bdg, c, simpleRoots, simpleCoroots, true)
    end

  fun cycMatEqual (a : cyc_val MatCtx.mat, b : cyc_val MatCtx.mat) : bool =
    let
      val r = Vector.length a
    in
      r = Vector.length b andalso
      let
        fun row i =
          if i >= r then true
          else
            let
              val ra = Vector.sub (a, i)
              val rb = Vector.sub (b, i)
              val c = Vector.length ra
              fun col j =
                if j >= c then true
                else cycEqual (Vector.sub (ra, j), Vector.sub (rb, j)) andalso col (j + 1)
            in
              c = Vector.length rb andalso col 0 andalso row (i + 1)
            end
      in
        row 0
      end
    end

  fun cycMatId (n : int) : cyc_val MatCtx.mat =
    Vector.tabulate (n, fn i => Vector.tabulate (n, fn j => if i = j then cycOne else cycZero))

  fun cycReflMat (rootV : cyc_val vector, corootV : cyc_val vector) : cyc_val MatCtx.mat =
    let val d = Vector.length rootV
    in
      Vector.tabulate (d, fn k =>
        Vector.tabulate (d, fn j =>
          let val prod = cycMul (Vector.sub (corootV, k), Vector.sub (rootV, j))
          in if k = j then cycSub (cycOne, prod) else cycNeg prod
          end))
    end

  fun fromCyclotomicRoots
        (bdg : budget)
        ({simpleRoots, simpleCoroots} : {simpleRoots : cyc_val MatCtx.mat, simpleCoroots : cyc_val MatCtx.mat}) : t =
    let
      val r = Vector.length simpleRoots
      val r2 = Vector.length simpleCoroots
      val d = if r = 0 then 0 else Vector.length (Vector.sub (simpleRoots, 0))
      val d2 = if r2 = 0 then 0 else Vector.length (Vector.sub (simpleCoroots, 0))
      val () =
        if r <> r2 orelse d <> d2 then
          E.raiseError (E.DimensionMismatch, "RootSys.fromCyclotomicRoots", "simpleRoots and simpleCoroots dimensions differ")
        else if r > d then
          E.raiseError (E.Domain, "RootSys.fromCyclotomicRoots", "rank exceeds ambient dimension")
        else ()
    in
      if r = 0 then
        buildCyclotomicRootSys (bdg, Cartan.fromName [], simpleRoots, simpleCoroots)
      else
        let
      val pairMat = MatCtx.mul cycRingCtx (simpleRoots, MatCtx.transpose simpleCoroots)
      (* Verify diagonal entries are 2 *)
      val () =
        let
          fun chk i =
            if i >= r then ()
            else if cycEqual (Vector.sub (Vector.sub (pairMat, i), i), cycFromInt 2) then chk (i + 1)
            else E.raiseError (E.Domain, "RootSys.fromCyclotomicRoots", "diagonal pairing <alpha_i, alpha_i^v> must equal 2")
        in
          chk 0
        end
      (* Compute Coxeter matrix by exact order of s_i * s_j *)
      val reflMats = Vector.tabulate (r, fn i => cycReflMat (Vector.sub (simpleRoots, i), Vector.sub (simpleCoroots, i)))
      val idM = cycMatId d
      val maxOrder = Int.max (64, #maxRoots bdg)
      fun pairOrder (i, j) =
        if i = j then 1
        else
          let
            val prod = MatCtx.mul cycRingCtx (Vector.sub (reflMats, i), Vector.sub (reflMats, j))
            fun lp (cur, k) =
              if cycMatEqual (cur, idM) then k
              else if k >= maxOrder then 0
              else lp (MatCtx.mul cycRingCtx (cur, prod), k + 1)
          in
            lp (prod, 1)
          end
      val cox = IntMat.tabulate (r, r, fn (i, j) => zi (pairOrder (i, j)))
      val c = Cartan.fromCoxeterMatrix cox
      val () =
        if not (Cartan.isFinite c) then
          E.raiseError (E.Domain, "RootSys.fromCyclotomicRoots", "generators do not form a finite reflection system")
        else ()
    in
      buildCyclotomicRootSys (bdg, c, simpleRoots, simpleCoroots)
        end
    end

  fun directSum (r1 : t, r2 : t) : t =
    let
      val c = Cartan.directSum (#cartan r1, #cartan r2)
      val bdg = {
        math = MathBudget.default,
        maxLieDim = 100000,
        maxRoots = Int.max (4096, 2 * (#numPos r1 + #numPos r2) + 16),
        maxWeylOrder = 200000,
        maxPbwDegree = 64,
        maxWeightDim = 100000,
        maxKlLength = 64,
        maxKmHeight = 128
      }
    in
      case (#ratOpt r1, #ratOpt r2) of
        (SOME d1, SOME d2) =>
          buildRationalRootSys
            (bdg, c,
             RatMat.directSum [#simpleRoots d1, #simpleRoots d2],
             RatMat.directSum [#simpleCoroots d1, #simpleCoroots d2],
             Cartan.isReduced c)
      | _ =>
          let
            fun toCycMat (rs : t) =
              case #cycOpt rs of
                SOME cd => (#simpleRoots cd, #simpleCoroots cd)
              | NONE =>
                  let
                    val rd = valOf (#ratOpt rs)
                    val conv = fn m => Vector.map (Vector.map cycFromRat) (RatMat.toRows m)
                  in
                    (conv (#simpleRoots rd), conv (#simpleCoroots rd))
                  end
            val (a1, b1) = toCycMat r1
            val (a2, b2) = toCycMat r2
          in
            buildCyclotomicRootSys
              (bdg, c,
               MatCtx.directSum cycRingCtx [a1, a2],
               MatCtx.directSum cycRingCtx [b1, b2])
          end
    end

  fun dual (r : t) : t =
    let
      val bdg = {
        math = MathBudget.default,
        maxLieDim = 100000,
        maxRoots = Int.max (4096, 2 * #numPos r + 16),
        maxWeylOrder = 200000,
        maxPbwDegree = 64,
        maxWeightDim = 100000,
        maxKlLength = 64,
        maxKmHeight = 128
      }
    in
      case #ratOpt r of
        SOME rd =>
          buildRationalRootSys (bdg, Cartan.dual (#cartan r), #simpleCoroots rd, #simpleRoots rd, Cartan.isReduced (#cartan r))
      | NONE =>
          let val cd = valOf (#cycOpt r)
          in buildCyclotomicRootSys (bdg, Cartan.dual (#cartan r), #simpleCoroots cd, #simpleRoots cd)
          end
    end

  (* ---- Basic accessors and root/coroot inspection ---- *)

  fun rank (r : t) : int = #rank r
  fun dimension (r : t) : int = #dim r
  fun cartan (r : t) : cartan_t = #cartan r
  fun cartanName (r : t) : cartan_name = Cartan.name (#cartan r)

  fun cartanMatrix (r : t) : IntMat.t =
    case #ratOpt r of
      SOME rd => #cartanMat rd
    | NONE => E.raiseError (E.Domain, "RootSys.cartanMatrix", "non-crystallographic root system has no integral Cartan matrix")

  fun coxeterMatrix (r : t) : IntMat.t = Cartan.coxeterMatrix (#cartan r)
  fun scalarDomain (r : t) : scalar_domain = #domain r
  fun isCrystallographic (r : t) : bool = Option.isSome (#ratOpt r)
  fun isIrreducible (r : t) : bool = Cartan.isIrreducible (#cartan r)
  fun isReduced (r : t) : bool = Cartan.isReduced (#cartan r)
  fun numPosRoots (r : t) : int = #numPos r
  fun numRoots (r : t) : int = 2 * #numPos r

  fun requireRat (oper : string) (r : t) : rat_data =
    case #ratOpt r of
      SOME rd => rd
    | NONE => E.raiseError (E.Domain, oper, "operation requires crystallographic (rational) root system")

  fun checkRootIdx (oper : string, r : t, idx : int) : unit =
    if idx < 0 orelse idx >= 2 * #numPos r then
      E.raiseError (E.Domain, oper, "root index out of range: " ^ Int.toString idx)
    else ()

  fun checkSimpleIdx (oper : string, r : t, i : int) : unit =
    if i < 1 orelse i > #rank r then
      E.raiseError (E.Domain, oper, "simple index out of range: " ^ Int.toString i)
    else ()

  fun simpleRoots (r : t) : RatMat.t = #simpleRoots (requireRat "RootSys.simpleRoots" r)
  fun simpleCoroots (r : t) : RatMat.t = #simpleCoroots (requireRat "RootSys.simpleCoroots" r)

  fun simpleRootsCyc (r : t) : cyc_val MatCtx.mat =
    case #cycOpt r of
      SOME cd => #simpleRoots cd
    | NONE => Vector.map (Vector.map cycFromRat) (RatMat.toRows (#simpleRoots (valOf (#ratOpt r))))

  fun simpleCorootsCyc (r : t) : cyc_val MatCtx.mat =
    case #cycOpt r of
      SOME cd => #simpleCoroots cd
    | NONE => Vector.map (Vector.map cycFromRat) (RatMat.toRows (#simpleCoroots (valOf (#ratOpt r))))

  fun simpleRootsAlgClosure (r : t) : Q.t AlgClosure.closure * Q.t AlgClosure.elt MatCtx.mat =
    let
      val ac0 = AlgClosure.init (MathBudget.default, RingCtx.ratFieldCtx)
      val mCyc = simpleRootsCyc r
      val lcmCond =
        Vector.foldl (fn (row, acc) =>
          Vector.foldl (fn (c, a) => lcmInt (a, #conductor c)) acc row) 1 mCyc
      val (ac1, zetaOpt) =
        if lcmCond = 1 then (ac0, NONE)
        else
          let
            val phi = SpecialPoly.cyclo lcmCond
            val coeffs = Vector.map (fn c => AlgClosure.fromBase (ac0, Q.fromIntInf c)) (IntPoly.toCoeffs phi)
            val (ac', z) = AlgClosure.adjoinRoot (ac0, coeffs)
          in
            (ac', SOME z)
          end
      fun evalCyc (c : cyc_val) : Q.t AlgClosure.elt =
        case zetaOpt of
          NONE => AlgClosure.fromBase (ac1, Vector.sub (#coeffs c, 0))
        | SOME z =>
            let
              val emb = cycEmbedRaw (c, lcmCond)
              val cs = #coeffs emb
              val n = Vector.length cs
              (* Horner evaluation of sum c_k z^k *)
              fun horner (k, acc) =
                if k < 0 then acc
                else
                  let val ck = AlgClosure.fromBase (ac1, Vector.sub (cs, k))
                  in horner (k - 1, AlgClosure.add (ac1, AlgClosure.mul (ac1, acc, z), ck))
                  end
            in
              horner (n - 1, AlgClosure.zero ac1)
            end
    in
      (ac1, Vector.map (Vector.map evalCyc) mCyc)
    end

  fun roots (r : t) : Q.t vector vector = #roots (requireRat "RootSys.roots" r)
  fun coroots (r : t) : Q.t vector vector = #coroots (requireRat "RootSys.coroots" r)

  fun rootsCyc (r : t) : cyc_val vector vector =
    case #cycOpt r of
      SOME cd => #roots cd
    | NONE => Vector.map (Vector.map cycFromRat) (#roots (valOf (#ratOpt r)))

  fun corootsCyc (r : t) : cyc_val vector vector =
    case #cycOpt r of
      SOME cd => #coroots cd
    | NONE => Vector.map (Vector.map cycFromRat) (#coroots (valOf (#ratOpt r)))

  fun positiveRoots (r : t) : Q.t vector vector =
    let val rs = #roots (requireRat "RootSys.positiveRoots" r)
    in Vector.tabulate (#numPos r, fn i => Vector.sub (rs, i))
    end

  fun negativeRoots (r : t) : Q.t vector vector =
    let
      val rs = #roots (requireRat "RootSys.negativeRoots" r)
      val nPos = #numPos r
    in
      Vector.tabulate (nPos, fn i => Vector.sub (rs, nPos + i))
    end

  fun rootInfo (r : t, idx : int) : root_info =
    let
      val () = checkRootIdx ("RootSys.rootInfo", r, idx)
      val nPos = #numPos r
    in
      case #ratOpt r of
        SOME rd =>
          {
            index = idx,
            rootCoords = Vector.sub (#roots rd, idx),
            corootCoords = Vector.sub (#coroots rd, idx),
            simpleCoords = Vector.sub (#simpleCoords rd, idx),
            height = Vector.sub (#heights rd, idx),
            isPositive = idx < nPos,
            isSimple = idx < #rank r,
            isShort = Vector.sub (#shortFlags rd, idx),
            isLong = Vector.sub (#longFlags rd, idx)
          }
      | NONE =>
          {
            index = idx,
            rootCoords = Vector.fromList [],
            corootCoords = Vector.fromList [],
            simpleCoords =
              if idx < #rank r then
                Vector.tabulate (#rank r, fn j => if j = idx then Q.one else Q.zero)
              else Vector.fromList [],
            height = if idx < #rank r then z1 else z0,
            isPositive = idx < nPos,
            isSimple = idx < #rank r,
            isShort = true,
            isLong = true
          }
    end

  fun rootPosition (r : t, v : Q.t vector) : int option =
    case #ratOpt r of
      SOME rd => avlFind cmpRatVec (#rootMap rd, v)
    | NONE => avlFind cmpCycVec (#rootMap (valOf (#cycOpt r)), Vector.map cycFromRat v)

  fun rootPositionCyc (r : t, v : cyc_val vector) : int option =
    case #cycOpt r of
      SOME cd => avlFind cmpCycVec (#rootMap cd, Vector.map cycShrink v)
    | NONE =>
        let
          val n = Vector.length v
          fun toRatList (i, acc) =
            if i >= n then SOME (Vector.fromList (List.rev acc))
            else
              case cycIsRat (cycShrink (Vector.sub (v, i))) of
                SOME q => toRatList (i + 1, q :: acc)
              | NONE => NONE
        in
          case toRatList (0, []) of
            SOME rv => avlFind cmpRatVec (#rootMap (valOf (#ratOpt r)), rv)
          | NONE => NONE
        end

  fun rootHeight (r : t, idx : int) : IntInf.int =
    let
      val rd = requireRat "RootSys.rootHeight" r
      val () = checkRootIdx ("RootSys.rootHeight", r, idx)
    in
      Vector.sub (#heights rd, idx)
    end

  fun highestRootIndex (r : t) : int option =
    case (#ratOpt r, Cartan.highestRootOpt (#cartan r)) of
      (SOME rd, SOME hv) =>
        avlFind cmpRatVec (#simpleMap rd, Vector.map Q.fromIntInf hv)
    | _ => NONE

  fun highestShortRootIndex (r : t) : int option =
    case (#ratOpt r, Cartan.highestShortRootOpt (#cartan r)) of
      (SOME rd, SOME hv) =>
        avlFind cmpRatVec (#simpleMap rd, Vector.map Q.fromIntInf hv)
    | _ => NONE

  fun isPositiveRoot (r : t, idx : int) : bool =
    idx >= 0 andalso idx < #numPos r

  fun negateRootIndex (r : t, idx : int) : int =
    let
      val () = checkRootIdx ("RootSys.negateRootIndex", r, idx)
      val nPos = #numPos r
    in
      if idx < nPos then idx + nPos else idx - nPos
    end

  fun sumRootIndex (r : t, i : int, j : int) : int option =
    let
      val () = checkRootIdx ("RootSys.sumRootIndex", r, i)
      val () = checkRootIdx ("RootSys.sumRootIndex", r, j)
    in
      case #ratOpt r of
        SOME rd =>
          avlFind cmpRatVec
            (#simpleMap rd, ratVecAdd (Vector.sub (#simpleCoords rd, i), Vector.sub (#simpleCoords rd, j)))
      | NONE =>
          let val cd = valOf (#cycOpt r)
          in avlFind cmpCycVec (#rootMap cd, cycVecAdd (Vector.sub (#roots cd, i), Vector.sub (#roots cd, j)))
          end
    end

  fun rootString (r : t, alphaIdx : int, betaIdx : int) : root_string =
    let
      val rd = requireRat "RootSys.rootString" r
      val () = checkRootIdx ("RootSys.rootString", r, alphaIdx)
      val () = checkRootIdx ("RootSys.rootString", r, betaIdx)
      val a = Vector.sub (#simpleCoords rd, alphaIdx)
      val b = Vector.sub (#simpleCoords rd, betaIdx)
      fun walkDown (cur, p, acc) =
        let val nxt = ratVecSub (cur, a)
        in
          case avlFind cmpRatVec (#simpleMap rd, nxt) of
            SOME idx => walkDown (nxt, p + 1, idx :: acc)
          | NONE => (p, acc)
        end
      fun walkUp (cur, q, acc) =
        let val nxt = ratVecAdd (cur, a)
        in
          case avlFind cmpRatVec (#simpleMap rd, nxt) of
            SOME idx => walkUp (nxt, q + 1, idx :: acc)
          | NONE => (q, List.rev acc)
        end
      val (p, downIdxs) = walkDown (b, 0, [])
      val (q, upIdxs) = walkUp (b, 0, [])
    in
      {p = p, q = q, indices = downIdxs @ (betaIdx :: upIdxs)}
    end

  fun extraspecialPairs (r : t) : (int * int) vector =
    case #ratOpt r of
      SOME rd => #extraspecial rd
    | NONE => Vector.fromList []

  fun extraspecialSign (r : t, i : int, j : int) : int =
    let
      val () = checkRootIdx ("RootSys.extraspecialSign", r, i)
      val () = checkRootIdx ("RootSys.extraspecialSign", r, j)
      val nPos = #numPos r
    in
      case #ratOpt r of
        NONE => 0
      | SOME rd =>
          if not (Cartan.isReduced (#cartan r)) then 0
          else
            let
              val sMap = #specialSigns rd
              fun specialEps (a, b) =
                if a < b then Option.getOpt (avlFind cmpIntPair (sMap, (a, b)), 0)
                else ~(Option.getOpt (avlFind cmpIntPair (sMap, (b, a)), 0))
              fun lookup (u, v) =
                case sumRootIndex (r, u, v) of
                  NONE => 0
                | SOME w =>
                    let
                      val uPos = u < nPos
                      val vPos = v < nPos
                      val wPos = w < nPos
                    in
                      if uPos andalso vPos then specialEps (u, v)
                      else if (not uPos) andalso (not vPos) then ~(specialEps (u - nPos, v - nPos))
                      else if uPos andalso (not vPos) then
                        let val v' = v - nPos
                        in
                          if wPos then ~(specialEps (v', w))
                          else ~(specialEps (u, w - nPos))
                        end
                      else ~(lookup (v, u))
                    end
            in
              lookup (i, j)
            end
    end

  fun lieConstantN (r : t, i : int, j : int) : IntInf.int =
    let
      val eps = extraspecialSign (r, i, j)
    in
      if eps = 0 then z0
      else
        let val {p, ...} = rootString (r, i, j)
        in IntInf.* (zi eps, zi (p + 1))
        end
    end

  fun coxeterForm (r : t) : RatMat.t =
    #coxForm (requireRat "RootSys.coxeterForm" r)

  fun rootNorm (r : t, idx : int) : Q.t =
    let
      val rd = requireRat "RootSys.rootNorm" r
      val () = checkRootIdx ("RootSys.rootNorm", r, idx)
    in
      Vector.sub (#rootNorms rd, idx)
    end

  fun isShortRoot (r : t, idx : int) : bool =
    let val () = checkRootIdx ("RootSys.isShortRoot", r, idx)
    in
      case #ratOpt r of
        SOME rd => Vector.sub (#shortFlags rd, idx)
      | NONE => true
    end

  fun isLongRoot (r : t, idx : int) : bool =
    let val () = checkRootIdx ("RootSys.isLongRoot", r, idx)
    in
      case #ratOpt r of
        SOME rd => Vector.sub (#longFlags rd, idx)
      | NONE => true
    end

  (* ---- Reflections, lattices, Weyl orbits, dominance, and subsystems ---- *)

  fun ratReflMatrix (rootV : Q.t vector, corootV : Q.t vector) : RatMat.t =
    let val d = Vector.length rootV
    in
      RatMat.fromRows (Vector.tabulate (d, fn k =>
        Vector.tabulate (d, fn j =>
          let val prod = Q.* (Vector.sub (corootV, k), Vector.sub (rootV, j))
          in if k = j then Q.- (Q.one, prod) else Q.~ prod
          end)))
    end

  fun reflectionMatrix (r : t, idx : int) : RatMat.t =
    let
      val rd = requireRat "RootSys.reflectionMatrix" r
      val () = checkRootIdx ("RootSys.reflectionMatrix", r, idx)
    in
      ratReflMatrix (Vector.sub (#roots rd, idx), Vector.sub (#coroots rd, idx))
    end

  fun simpleReflectionMatrix (r : t, i : int) : RatMat.t =
    let val () = checkSimpleIdx ("RootSys.simpleReflectionMatrix", r, i)
    in reflectionMatrix (r, i - 1)
    end

  fun simpleReflectionMatrixCyc (r : t, i : int) : cyc_val MatCtx.mat =
    let
      val () = checkSimpleIdx ("RootSys.simpleReflectionMatrixCyc", r, i)
      val sr = simpleRootsCyc r
      val scr = simpleCorootsCyc r
    in
      cycReflMat (Vector.sub (sr, i - 1), Vector.sub (scr, i - 1))
    end

  fun reflectionPerm (r : t, idx : int) : Perm.t =
    let
      val () = checkRootIdx ("RootSys.reflectionPerm", r, idx)
      val n = 2 * #numPos r
    in
      if idx < #rank r then Vector.sub (#simplePerms r, idx)
      else
        case #ratOpt r of
          SOME rd =>
            let
              val a = Vector.sub (#roots rd, idx)
              val av = Vector.sub (#coroots rd, idx)
              val imgs = Vector.tabulate (n, fn j =>
                let
                  val v = Vector.sub (#roots rd, j)
                  val v' = ratVecSub (v, ratVecScale (ratDot (v, av), a))
                in
                  1 + valOf (avlFind cmpRatVec (#rootMap rd, v'))
                end)
            in
              Perm.fromImages imgs
            end
        | NONE =>
            let
              val cd = valOf (#cycOpt r)
              val a = Vector.sub (#roots cd, idx)
              val av = Vector.sub (#coroots cd, idx)
              val imgs = Vector.tabulate (n, fn j =>
                let
                  val v = Vector.sub (#roots cd, j)
                  val v' = cycVecSub (v, cycVecScale (cycDot (v, av), a))
                in
                  1 + valOf (avlFind cmpCycVec (#rootMap cd, v'))
                end)
            in
              Perm.fromImages imgs
            end
    end

  fun simpleReflectionPerms (r : t) : Perm.t vector = #simplePerms r

  fun reflectRoot (r : t, i : int, v : Q.t vector) : Q.t vector =
    let
      val rd = requireRat "RootSys.reflectRoot" r
      val () = checkSimpleIdx ("RootSys.reflectRoot", r, i)
      val () =
        if Vector.length v <> #dim r then
          E.raiseError (E.DimensionMismatch, "RootSys.reflectRoot", "vector length does not match dimension")
        else ()
      val ai = Vector.sub (RatMat.toRows (#simpleRoots rd), i - 1)
      val bi = Vector.sub (RatMat.toRows (#simpleCoroots rd), i - 1)
    in
      ratVecSub (v, ratVecScale (ratDot (v, bi), ai))
    end

  fun reflectWeight (r : t, i : int, w : Q.t vector) : Q.t vector =
    let
      val rd = requireRat "RootSys.reflectWeight" r
      val () = checkSimpleIdx ("RootSys.reflectWeight", r, i)
      val rk = #rank r
      val () =
        if Vector.length w <> rk then
          E.raiseError (E.DimensionMismatch, "RootSys.reflectWeight", "weight length does not match rank")
        else ()
      val wi = Vector.sub (w, i - 1)
      val cmat = #cartanMat rd
    in
      Vector.tabulate (rk, fn j =>
        Q.- (Vector.sub (w, j), Q.* (wi, Q.fromIntInf (IntMat.sub (cmat, i - 1, j)))))
    end

  fun rootLatticeBasis (r : t) : RatMat.t =
    #simpleRoots (requireRat "RootSys.rootLatticeBasis" r)

  fun corootLatticeBasis (r : t) : RatMat.t =
    #simpleCoroots (requireRat "RootSys.corootLatticeBasis" r)

  fun weightLatticeBasis (r : t) : RatMat.t =
    let val rd = requireRat "RootSys.weightLatticeBasis" r
    in RatMat.mul (#cartanInv rd, #simpleRoots rd)
    end

  fun coweightLatticeBasis (r : t) : RatMat.t =
    let val rd = requireRat "RootSys.coweightLatticeBasis" r
    in RatMat.mul (RatMat.transpose (#cartanInv rd), #simpleCoroots rd)
    end

  fun rootToWeightCoords (r : t, v : Q.t vector) : Q.t vector =
    let
      val rd = requireRat "RootSys.rootToWeightCoords" r
      val () =
        if Vector.length v <> #rank r then
          E.raiseError (E.DimensionMismatch, "RootSys.rootToWeightCoords", "vector length does not match rank")
        else ()
    in
      ratRowMulMat (v, RatMat.fromIntMat (#cartanMat rd))
    end

  fun weightToRootCoords (r : t, w : Q.t vector) : Q.t vector =
    let
      val rd = requireRat "RootSys.weightToRootCoords" r
      val () =
        if Vector.length w <> #rank r then
          E.raiseError (E.DimensionMismatch, "RootSys.weightToRootCoords", "vector length does not match rank")
        else ()
    in
      ratRowMulMat (w, #cartanInv rd)
    end

  fun isDominantWeight (r : t, w : Q.t vector) : bool =
    let
      val () =
        if Vector.length w <> #rank r then
          E.raiseError (E.DimensionMismatch, "RootSys.isDominantWeight", "weight length does not match rank")
        else ()
      val rk = #rank r
      fun lp i =
        if i >= rk then true
        else Q.>= (Vector.sub (w, i), Q.zero) andalso lp (i + 1)
    in
      lp 0
    end

  fun dominantWeight (r : t, w : Q.t vector) : {dominant : Q.t vector, word : int vector} =
    let
      val _ = requireRat "RootSys.dominantWeight" r
      val rk = #rank r
      val () =
        if Vector.length w <> rk then
          E.raiseError (E.DimensionMismatch, "RootSys.dominantWeight", "weight length does not match rank")
        else ()
      fun firstNeg (cur, i) =
        if i >= rk then NONE
        else if Q.< (Vector.sub (cur, i), Q.zero) then SOME (i + 1)
        else firstNeg (cur, i + 1)
      fun loop (cur, accWord) =
        case firstNeg (cur, 0) of
          NONE => {dominant = cur, word = Vector.fromList (List.rev accWord)}
        | SOME i => loop (reflectWeight (r, i, cur), i :: accWord)
    in
      loop (w, [])
    end

  fun weylOrbit (bdg : budget) (r : t, w : Q.t vector) : (Q.t vector list, Q.t vector list) E.decision =
    let
      val _ = requireRat "RootSys.weylOrbit" r
      val rk = #rank r
      val () =
        if Vector.length w <> rk then
          E.raiseError (E.DimensionMismatch, "RootSys.weylOrbit", "weight length does not match rank")
        else ()
      val limit = #maxWeylOrder bdg
      fun bfs ([], _, _, acc) = E.Decided (List.rev acc)
        | bfs (cur :: qs, seen, cnt, acc) =
            let
              fun step (i, qAcc, sAcc, cAcc, outAcc) =
                if i > rk then (false, qAcc, sAcc, cAcc, outAcc)
                else
                  let val nxt = reflectWeight (r, i, cur)
                  in
                    case avlFind cmpRatVec (sAcc, nxt) of
                      SOME _ => step (i + 1, qAcc, sAcc, cAcc, outAcc)
                    | NONE =>
                        if cAcc + 1 > limit then
                          (true, qAcc, sAcc, cAcc, outAcc)
                        else
                          step (i + 1, nxt :: qAcc, avlInsert cmpRatVec (sAcc, nxt, ()), cAcc + 1, nxt :: outAcc)
                  end
              val (exceeded, qs', seen', cnt', acc') = step (1, qs, seen, cnt, acc)
            in
              if exceeded then
                E.Undetermined {reason = "Weyl orbit size exceeds maxWeylOrder budget", partial = List.rev acc'}
              else bfs (qs', seen', cnt', acc')
            end
    in
      if limit < 1 then
        E.Undetermined {reason = "maxWeylOrder budget < 1", partial = []}
      else
        bfs ([w], avlInsert cmpRatVec (Leaf, w, ()), 1, [w])
    end

  fun weylOrbitSize (r : t, w : Q.t vector) : IntInf.int =
    let
      val {dominant, ...} = dominantWeight (r, w)
      val rk = #rank r
      val totalOrder = valOf (Cartan.weylOrderOpt (#cartan r))
      (* Stabilizer of dominant weight is parabolic subgroup W_J where J = {i : dominant[i] = 0} *)
      val zeroIdxs =
        let
          fun lp i acc =
            if i >= rk then List.rev acc
            else if Q.isZero (Vector.sub (dominant, i)) then lp (i + 1) (i :: acc)
            else lp (i + 1) acc
        in
          lp 0 []
        end
    in
      if List.null zeroIdxs then totalOrder
      else
        let
          val jVec = Vector.fromList zeroIdxs
          val k = Vector.length jVec
          val cox = Cartan.coxeterMatrix (#cartan r)
          val subCox = IntMat.tabulate (k, k, fn (i, j) =>
            IntMat.sub (cox, Vector.sub (jVec, i), Vector.sub (jVec, j)))
          val stabOrder = valOf (Cartan.weylOrderOpt (Cartan.fromCoxeterMatrix subCox))
        in
          IntInf.quot (totalOrder, stabOrder)
        end
    end

  fun halfSumPosRoots (r : t) : Q.t vector =
    Vector.tabulate (#rank r, fn _ => Q.one)

  (* ---- Closed root subsystem generated by a set of root indices ---- *)

  fun subSystem (bdg : budget) (r : t, rootIndices : int list) : t =
    let
      val nPos = #numPos r
      val nTot = 2 * nPos
      val () = List.app (fn idx => checkRootIdx ("RootSys.subSystem", r, idx)) rootIndices
      (* Close rootIndices under reflections s_alpha for alpha in the subset *)
      fun closeSet (seeds : int list) : int list =
        let
          val initSet = List.foldl (fn (idx, acc) =>
            let val ni = negateRootIndex (r, idx)
            in avlInsert Int.compare (avlInsert Int.compare (acc, idx, ()), ni, ())
            end) Leaf seeds
          val initList =
            let
              fun toList (Leaf, acc) = acc
                | toList (Node (_, k, _, l, rt), acc) = toList (l, k :: toList (rt, acc))
            in
              toList (initSet, [])
            end
          fun loop (curList, curSet) =
            let
              val refls = List.map (fn idx => reflectionPerm (r, idx)) curList
              fun applyAll (p :: ps, sAcc, added) =
                    let
                      fun scan ([], sA, addA) = (sA, addA)
                        | scan (x :: xs, sA, addA) =
                            let val y = Perm.apply (p, x + 1) - 1
                            in
                              case avlFind Int.compare (sA, y) of
                                SOME _ => scan (xs, sA, addA)
                              | NONE => scan (xs, avlInsert Int.compare (sA, y, ()), y :: addA)
                            end
                      val (sAcc', added') = scan (curList, sAcc, added)
                    in
                      applyAll (ps, sAcc', added')
                    end
                | applyAll ([], sAcc, added) = (sAcc, added)
              val (nextSet, newlyAdded) = applyAll (refls, curSet, [])
            in
              if List.null newlyAdded then curList
              else
                let val nextList = newlyAdded @ curList
                in
                  if List.length nextList > #maxRoots bdg then
                    E.raiseError (E.Budget, "RootSys.subSystem", "closed subsystem exceeds maxRoots budget")
                  else loop (nextList, nextSet)
                end
            end
        in
          loop (initList, initSet)
        end

      val closed = closeSet rootIndices
      val posClosed = ListSort.sort Int.compare (List.filter (fn idx => idx < nPos) closed)
      (* Filter out doubled roots (for BC_n) before finding simple roots of Psi *)
      val isReducedPos =
        if Cartan.isReduced (#cartan r) then posClosed
        else
          let
            val rd = valOf (#ratOpt r)
            val posSet = List.foldl (fn (idx, a) => avlInsert Int.compare (a, idx, ())) Leaf posClosed
          in
            List.filter (fn idx =>
              let
                val half = ratVecScale (Q.make (z1, z2), Vector.sub (#simpleCoords rd, idx))
              in
                case avlFind cmpRatVec (#simpleMap rd, half) of
                  SOME hIdx => not (Option.isSome (avlFind Int.compare (posSet, hIdx)))
                | NONE => true
              end) posClosed
          end

      (* A root beta in Psi+ is simple in Psi iff s_beta(Psi+ \ {beta}) subseteq Psi+ *)
      val posSet = List.foldl (fn (idx, a) => avlInsert Int.compare (a, idx, ())) Leaf isReducedPos
      val simpleIdxs =
        List.filter (fn beta =>
          let val p = reflectionPerm (r, beta)
          in
            List.all (fn x =>
              x = beta orelse Option.isSome (avlFind Int.compare (posSet, Perm.apply (p, x + 1) - 1)))
              isReducedPos
          end) isReducedPos
    in
      case #ratOpt r of
        SOME rd =>
          if List.null simpleIdxs then
            buildRationalRootSys (bdg, Cartan.fromName [], RatMat.fromRows (Vector.fromList []), RatMat.fromRows (Vector.fromList []), true)
          else
            let
              val sr = RatMat.fromRows (Vector.fromList (List.map (fn idx => Vector.sub (#roots rd, idx)) simpleIdxs))
              val scr = RatMat.fromRows (Vector.fromList (List.map (fn idx => Vector.sub (#coroots rd, idx)) simpleIdxs))
            in
              fromRootsAndCoroots bdg {simpleRoots = sr, simpleCoroots = scr}
            end
      | NONE =>
          let
            val cd = valOf (#cycOpt r)
            val sr = Vector.fromList (List.map (fn idx => Vector.sub (#roots cd, idx)) simpleIdxs)
            val scr = Vector.fromList (List.map (fn idx => Vector.sub (#coroots cd, idx)) simpleIdxs)
          in
            fromCyclotomicRoots bdg {simpleRoots = sr, simpleCoroots = scr}
          end
    end
end
