(* Lattices with group action (`H33`, Plesken-Souvignier algorithms):
   immutable `G`-lattices `Z^n` with finite right row-action matrix group
   generators `G <= GL_n(Z)`, exact invariant bilinear/symmetric/skew forms,
   positive-definite invariant Gram matrices, `Hom_{Z[G]}` / `End_{Z[G]}`,
   `G`-lattice isomorphism & crystallographic `Z`-class equivalence,
   mod-`p` MeatAxe maximal sublattices and dual minimal superlattices,
   Plesken-Souvignier centering trees, and Bravais groups.

   Pure SML '97 with zero primitives, zero `ref`, zero FFI, zero top-level
   `open`, and zero `io`.

   Implements: G_LATTICE *)

structure GLattice :> G_LATTICE =
struct
  (* ---- Types ---- *)

  type t = {
    dim : int,
    gens : IntMat.t list,
    gramOpt : IntMat.t option,
    orderOpt : IntInf.int option
  }

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val negOneI : IntInf.int = IntInf.fromInt ~1
  val twoI : IntInf.int = IntInf.fromInt 2
  val threeI : IntInf.int = IntInf.fromInt 3

  val mtxBudget : MeatAxe.budget = {
    math = MathBudget.strict16MiB,
    maxAlgDim = 64,
    maxGbDegree = 16,
    maxGbPolys = 64,
    maxGbOverlaps = 128,
    maxResolutionDeg = 8,
    maxCliffordDim = 8,
    maxGroupOrder = 4096
  }

  (* ---- Polymorphic persistent AVL map (pure, zero ref) ---- *)

  datatype ('k, 'v) avl =
      Leaf
    | Node of int * 'k * 'v * ('k, 'v) avl * ('k, 'v) avl

  fun avlHeight Leaf = 0
    | avlHeight (Node (h, _, _, _, _)) = h

  fun mkNode (k, v, l, r) =
    let
      val hl = avlHeight l
      val hr = avlHeight r
    in
      Node ((if hl > hr then hl else hr) + 1, k, v, l, r)
    end

  fun rotRight (Node (_, k, v, Node (_, lk, lv, ll, lr), r)) =
        mkNode (lk, lv, ll, mkNode (k, v, lr, r))
    | rotRight tr = tr

  fun rotLeft (Node (_, k, v, l, Node (_, rk, rv, rl, rr))) =
        mkNode (rk, rv, mkNode (k, v, l, rl), rr)
    | rotLeft tr = tr

  fun balance (k, v, l, r) =
    let
      val hl = avlHeight l
      val hr = avlHeight r
    in
      if hl > hr + 1 then
        case l of
          Node (_, _, _, ll, lr) =>
            if avlHeight ll >= avlHeight lr then rotRight (mkNode (k, v, l, r))
            else rotRight (mkNode (k, v, rotLeft l, r))
        | Leaf => mkNode (k, v, l, r)
      else if hr > hl + 1 then
        case r of
          Node (_, _, _, rl, rr) =>
            if avlHeight rr >= avlHeight rl then rotLeft (mkNode (k, v, l, r))
            else rotLeft (mkNode (k, v, l, rotRight r))
        | Leaf => mkNode (k, v, l, r)
      else mkNode (k, v, l, r)
    end

  fun avlFind cmp (tr, key) =
    case tr of
      Leaf => NONE
    | Node (_, k, v, l, r) =>
        case cmp (key, k) of
          EQUAL => SOME v
        | LESS => avlFind cmp (l, key)
        | GREATER => avlFind cmp (r, key)

  fun avlInsert cmp (tr, key, value) =
    case tr of
      Leaf => Node (1, key, value, Leaf, Leaf)
    | Node (_, k, v, l, r) =>
        case cmp (key, k) of
          EQUAL => mkNode (k, value, l, r)
        | LESS => balance (k, v, avlInsert cmp (l, key, value), r)
        | GREATER => balance (k, v, l, avlInsert cmp (r, key, value))

  fun avlValues tr =
    let
      fun go (Leaf, acc) = acc
        | go (Node (_, _, v, l, r), acc) = go (l, v :: go (r, acc))
    in
      go (tr, [])
    end

  (* ---- Core IntMat and RatMat helpers ---- *)

  fun powInf (b : IntInf.int, e : int) : IntInf.int =
    let
      fun go (base, exp, acc) =
        if exp <= 0 then acc
        else if exp mod 2 = 1 then go (IntInf.* (base, base), exp div 2, IntInf.* (acc, base))
        else go (IntInf.* (base, base), exp div 2, acc)
    in
      go (b, e, oneI)
    end

  fun modPos (x : IntInf.int, p : IntInf.int) : IntInf.int =
    let val r = IntInf.rem (x, p) in
      if IntInf.< (r, zeroI) then IntInf.+ (r, p) else r
    end

  fun compareIntMat (a : IntMat.t, b : IntMat.t) : order =
    let
      val ra = IntMat.rows a
      val rb = IntMat.rows b
      val ca = IntMat.cols a
      val cb = IntMat.cols b
    in
      case Int.compare (ra, rb) of
        EQUAL =>
          (case Int.compare (ca, cb) of
             EQUAL =>
               let
                 fun go (i, j) =
                   if i >= ra then EQUAL
                   else if j >= ca then go (i + 1, 0)
                   else
                     case IntInf.compare (IntMat.sub (a, i, j), IntMat.sub (b, i, j)) of
                       EQUAL => go (i, j + 1)
                     | c => c
               in
                 go (0, 0)
               end
           | c => c)
      | c => c
    end

  fun intMatMod (m : IntMat.t, p : IntInf.int) : IntMat.t =
    IntMat.tabulate (IntMat.rows m, IntMat.cols m, fn (i, j) => modPos (IntMat.sub (m, i, j), p))

  fun intMatMulMod (a : IntMat.t, b : IntMat.t, p : IntInf.int) : IntMat.t =
    intMatMod (IntMat.mul (a, b), p)

  fun primitiveIntMat (m : IntMat.t) : IntMat.t =
    let
      val r = IntMat.rows m
      val c = IntMat.cols m
      fun scan (i, j, g) =
        if i >= r then g
        else if j >= c then scan (i + 1, 0, g)
        else
          let val v = IntInf.abs (IntMat.sub (m, i, j)) in
            if v = zeroI then scan (i, j + 1, g)
            else if g = zeroI then scan (i, j + 1, v)
            else scan (i, j + 1, FactorInt.gcd (g, v))
          end
      val g = scan (0, 0, zeroI)
    in
      if IntInf.<= (g, oneI) then m
      else IntMat.tabulate (r, c, fn (i, j) => IntInf.quot (IntMat.sub (m, i, j), g))
    end

  fun invUnimodular (oper : string, m : IntMat.t) : IntMat.t =
    let val n = IntMat.rows m in
      if n = 0 then m
      else
        case RatMat.invOpt (RatMat.fromIntMat m) of
          NONE => MathError.raiseError (MathError.Domain, oper, "matrix is singular")
        | SOME rm =>
            IntMat.tabulate (n, n, fn (i, j) =>
              let val q = RatMat.sub (rm, i, j) in
                if Rational.den q = oneI then Rational.num q
                else MathError.raiseError (MathError.Domain, oper, "matrix is not unimodular")
              end)
    end

  fun invRatOrFail (oper : string, m : RatMat.t) : RatMat.t =
    case RatMat.invOpt m of
      SOME iv => iv
    | NONE => MathError.raiseError (MathError.Singular, oper, "matrix is singular")

  fun isPositiveDefinite (gram : IntMat.t) : bool =
    let val n = IntMat.rows gram in
      if n <= 0 orelse IntMat.cols gram <> n then false
      else if IntMat.transpose gram <> gram then false
      else
        let
          fun chk k =
            if k > n then true
            else
              let
                val subM = IntMat.tabulate (k, k, fn (i, j) => IntMat.sub (gram, i, j))
              in
                IntInf.> (IntMat.det subM, zeroI) andalso chk (k + 1)
              end
        in
          chk 1
        end
    end

  fun preservesForm (g : IntMat.t, f : IntMat.t) : bool =
    IntMat.mul (IntMat.mul (g, f), IntMat.transpose g) = f

  fun dualGramInt (f : IntMat.t) : IntMat.t =
    let
      val (fInvInt, _) = RatMat.clearDenom (Lattice.dualGram f)
    in
      primitiveIntMat fInvInt
    end

  fun dedupNonId (n : int, mats : IntMat.t list) : IntMat.t list =
    let
      val idM = IntMat.identity n
      fun go ([], _, acc) = List.rev acc
        | go (m :: ms, seen, acc) =
            if m = idM then go (ms, seen, acc)
            else
              case avlFind compareIntMat (seen, m) of
                SOME _ => go (ms, seen, acc)
              | NONE => go (ms, avlInsert compareIntMat (seen, m, ()), m :: acc)
    in
      go (mats, Leaf, [])
    end

  fun validateUnimodular (oper : string, n : int, m : IntMat.t) : unit =
    if IntMat.rows m <> n orelse IntMat.cols m <> n then
      MathError.raiseError
        (MathError.DimensionMismatch, oper,
         "expected " ^ Int.toString n ^ "x" ^ Int.toString n ^ " generator matrix")
    else if IntInf.abs (IntMat.det m) <> oneI then
      MathError.raiseError
        (MathError.Domain, oper, "generator matrix is not unimodular (|det| <> 1)")
    else ()

  fun validatePrime (oper : string, p : IntInf.int) : unit =
    if IntInf.< (p, twoI) orelse not (Prime.isPrime p) then
      MathError.raiseError (MathError.NotPrime, oper, "expected a prime modulus")
    else ()

  fun evalQuadVec (gram : IntMat.t, v : IntInf.int vector) : IntInf.int =
    let
      val n = Vector.length v
      fun outer (i, acc) =
        if i >= n then acc
        else
          let val vi = Vector.sub (v, i) in
            if vi = zeroI then outer (i + 1, acc)
            else
              let
                fun inner (j, s) =
                  if j >= n then s
                  else inner (j + 1, IntInf.+ (s, IntInf.* (IntMat.sub (gram, i, j), Vector.sub (v, j))))
              in
                outer (i + 1, IntInf.+ (acc, IntInf.* (vi, inner (0, zeroI))))
              end
          end
    in
      outer (0, zeroI)
    end

  (* ---- Constructors and functorial operations ---- *)

  fun fromGenerators (gens : IntMat.t list) : t =
    case gens of
      [] =>
        MathError.raiseError
          (MathError.Domain, "GLattice.fromGenerators", "generator list must be non-empty")
    | g0 :: _ =>
        let
          val n = IntMat.rows g0
          val () =
            if n < 1 then
              MathError.raiseError
                (MathError.Domain, "GLattice.fromGenerators", "lattice dimension must be >= 1")
            else ()
          val () = List.app (fn g => validateUnimodular ("GLattice.fromGenerators", n, g)) gens
        in
          {dim = n, gens = gens, gramOpt = NONE, orderOpt = NONE}
        end

  fun fromGeneratorsWithForm (gens : IntMat.t list, gram : IntMat.t) : t =
    let
      val n = IntMat.rows gram
      val () =
        if n < 1 orelse IntMat.cols gram <> n then
          MathError.raiseError
            (MathError.DimensionMismatch, "GLattice.fromGeneratorsWithForm",
             "Gram matrix must be square of dimension >= 1")
        else if not (isPositiveDefinite gram) then
          MathError.raiseError
            (MathError.Domain, "GLattice.fromGeneratorsWithForm",
             "Gram matrix must be symmetric positive definite")
        else ()
      fun chk g =
        (validateUnimodular ("GLattice.fromGeneratorsWithForm", n, g);
         if not (preservesForm (g, gram)) then
           MathError.raiseError
             (MathError.Domain, "GLattice.fromGeneratorsWithForm",
              "generator does not preserve the Gram matrix (g * F * g^T <> F)")
         else ())
      val () = List.app chk gens
      val ordOpt = if List.null gens then SOME oneI else NONE
    in
      {dim = n, gens = gens, gramOpt = SOME gram, orderOpt = ordOpt}
    end

  fun permToIntMat (n : int, p : Perm.t) : IntMat.t =
    IntMat.tabulate (n, n, fn (i, j) =>
      if Perm.apply (p, i + 1) - 1 = j then oneI else zeroI)

  fun fromPermGroup (grp : PermGroup.t) : t =
    let
      val n = PermGroup.degree grp
      val () =
        if n < 1 then
          MathError.raiseError
            (MathError.Domain, "GLattice.fromPermGroup", "permutation group degree must be >= 1")
        else ()
      val pGens = PermGroup.generators grp
      val mats = List.map (fn p => permToIntMat (n, p)) pGens
    in
      {dim = n, gens = mats, gramOpt = SOME (IntMat.identity n), orderOpt = SOME (PermGroup.order grp)}
    end

  fun fromGram (gram : IntMat.t) : t =
    let
      val n = IntMat.rows gram
      val () =
        if n < 1 orelse IntMat.cols gram <> n then
          MathError.raiseError
            (MathError.DimensionMismatch, "GLattice.fromGram",
             "Gram matrix must be square of dimension >= 1")
        else if not (isPositiveDefinite gram) then
          MathError.raiseError
            (MathError.Domain, "GLattice.fromGram",
             "Gram matrix must be symmetric positive definite")
        else ()
      val {order = autOrd, generators = autGens} = Lattice.qfAuto (gram, [])
      val cleanGens = dedupNonId (n, autGens)
    in
      {dim = n, gens = cleanGens, gramOpt = SOME gram, orderOpt = SOME autOrd}
    end

  fun fromLattice (lat : LatticeExt.t) : t =
    let
      val n = LatticeExt.rank lat
      val () =
        if n < 1 then
          MathError.raiseError
            (MathError.Domain, "GLattice.fromLattice", "lattice rank must be >= 1")
        else ()
      val gRat = LatticeExt.gramMatrix lat
      val (gInt, _) = RatMat.clearDenom gRat
      val {order = autOrd, generators = autGens} = Lattice.qfAuto (gInt, [])
      val cleanGens = dedupNonId (n, autGens)
    in
      {dim = n, gens = cleanGens, gramOpt = SOME gInt, orderOpt = SOME autOrd}
    end

  fun natural (grp : MatGroupQZ.int_mat_group) : t =
    let
      val n = MatGroupQZ.degreeInt grp
      val () =
        if n < 1 then
          MathError.raiseError
            (MathError.Domain, "GLattice.natural", "matrix group degree must be >= 1")
        else ()
      val gs = MatGroupQZ.generatorsInt grp
      val (gOpt, oOpt) =
        if List.null gs then (SOME (IntMat.identity n), SOME oneI)
        else (NONE, NONE)
    in
      {dim = n, gens = gs, gramOpt = gOpt, orderOpt = oOpt}
    end

  fun trivial (n : int) : t =
    if n < 1 then
      MathError.raiseError (MathError.Domain, "GLattice.trivial", "dimension must be >= 1")
    else
      {dim = n, gens = [], gramOpt = SOME (IntMat.identity n), orderOpt = SOME oneI}

  fun dual (lat : t) : t =
    let
      val dGens =
        List.map (fn g => IntMat.transpose (invUnimodular ("GLattice.dual", g))) (#gens lat)
      val dGramOpt = Option.map dualGramInt (#gramOpt lat)
    in
      {dim = #dim lat, gens = dGens, gramOpt = dGramOpt, orderOpt = #orderOpt lat}
    end

  fun checkMatchingGenCount (oper : string, l1 : t, l2 : t) : unit =
    if List.length (#gens l1) <> List.length (#gens l2) then
      MathError.raiseError
        (MathError.Domain, oper, "G-lattices must have matching generator counts")
    else ()

  fun directSum (l1 : t, l2 : t) : t =
    let
      val () = checkMatchingGenCount ("GLattice.directSum", l1, l2)
      val dGens = ListPair.map (fn (g1, g2) => IntMat.directSum [g1, g2]) (#gens l1, #gens l2)
      val gOpt =
        case (#gramOpt l1, #gramOpt l2) of
          (SOME f1, SOME f2) => SOME (IntMat.directSum [f1, f2])
        | _ => NONE
    in
      {dim = #dim l1 + #dim l2, gens = dGens, gramOpt = gOpt, orderOpt = NONE}
    end

  fun tensorProduct (l1 : t, l2 : t) : t =
    let
      val () = checkMatchingGenCount ("GLattice.tensorProduct", l1, l2)
      val tGens = ListPair.map (fn (g1, g2) => IntMat.kronecker (g1, g2)) (#gens l1, #gens l2)
      val gOpt =
        case (#gramOpt l1, #gramOpt l2) of
          (SOME f1, SOME f2) => SOME (IntMat.kronecker (f1, f2))
        | _ => NONE
    in
      {dim = #dim l1 * #dim l2, gens = tGens, gramOpt = gOpt, orderOpt = NONE}
    end

  fun symPairs (n : int) : (int * int) vector =
    let
      fun buildI (i, acc) =
        if i >= n then Vector.fromList (List.rev acc)
        else
          let
            fun buildJ (j, a) =
              if j >= n then buildI (i + 1, a)
              else buildJ (j + 1, (i, j) :: a)
          in
            buildJ (i, acc)
          end
    in
      buildI (0, [])
    end

  fun symmetricSquare (lat : t) : t =
    let
      val n = #dim lat
      val pairs = symPairs n
      val m = Vector.length pairs
      fun actSym (g : IntMat.t) : IntMat.t =
        IntMat.tabulate (m, m, fn (rIdx, cIdx) =>
          let
            val (i, j) = Vector.sub (pairs, rIdx)
            val (a, b) = Vector.sub (pairs, cIdx)
          in
            if a = b then
              IntInf.* (IntMat.sub (g, i, a), IntMat.sub (g, j, a))
            else
              IntInf.+ (
                IntInf.* (IntMat.sub (g, i, a), IntMat.sub (g, j, b)),
                IntInf.* (IntMat.sub (g, i, b), IntMat.sub (g, j, a)))
          end)
      fun gramSym (f : IntMat.t) : IntMat.t =
        primitiveIntMat (IntMat.tabulate (m, m, fn (rIdx, cIdx) =>
          let
            val (i, j) = Vector.sub (pairs, rIdx)
            val (k, l) = Vector.sub (pairs, cIdx)
          in
            IntInf.+ (
              IntInf.* (IntMat.sub (f, i, k), IntMat.sub (f, j, l)),
              IntInf.* (IntMat.sub (f, i, l), IntMat.sub (f, j, k)))
          end))
    in
      {
        dim = m,
        gens = List.map actSym (#gens lat),
        gramOpt = Option.map gramSym (#gramOpt lat),
        orderOpt = NONE
      }
    end

  fun extPairs (n : int) : (int * int) vector =
    let
      fun buildI (i, acc) =
        if i >= n then Vector.fromList (List.rev acc)
        else
          let
            fun buildJ (j, a) =
              if j >= n then buildI (i + 1, a)
              else buildJ (j + 1, (i, j) :: a)
          in
            buildJ (i + 1, acc)
          end
    in
      buildI (0, [])
    end

  fun exteriorSquare (lat : t) : t =
    let
      val n = #dim lat
      val () =
        if n < 2 then
          MathError.raiseError
            (MathError.Domain, "GLattice.exteriorSquare",
             "exterior square requires lattice dimension >= 2")
        else ()
      val pairs = extPairs n
      val m = Vector.length pairs
      fun actExt (g : IntMat.t) : IntMat.t =
        IntMat.tabulate (m, m, fn (rIdx, cIdx) =>
          let
            val (i, j) = Vector.sub (pairs, rIdx)
            val (a, b) = Vector.sub (pairs, cIdx)
          in
            IntInf.- (
              IntInf.* (IntMat.sub (g, i, a), IntMat.sub (g, j, b)),
              IntInf.* (IntMat.sub (g, i, b), IntMat.sub (g, j, a)))
          end)
      fun gramExt (f : IntMat.t) : IntMat.t =
        primitiveIntMat (IntMat.tabulate (m, m, fn (rIdx, cIdx) =>
          let
            val (i, j) = Vector.sub (pairs, rIdx)
            val (k, l) = Vector.sub (pairs, cIdx)
          in
            IntInf.- (
              IntInf.* (IntMat.sub (f, i, k), IntMat.sub (f, j, l)),
              IntInf.* (IntMat.sub (f, i, l), IntMat.sub (f, j, k)))
          end))
    in
      {
        dim = m,
        gens = List.map actExt (#gens lat),
        gramOpt = Option.map gramExt (#gramOpt lat),
        orderOpt = NONE
      }
    end

  (* ---- Basic accessors and group enumeration ---- *)

  fun dimension (lat : t) : int = #dim lat
  fun generators (lat : t) : IntMat.t list = #gens lat
  fun gramMatrix (lat : t) : IntMat.t option = #gramOpt lat
  fun toMatGroup (lat : t) : MatGroupQZ.int_mat_group =
    MatGroupQZ.fromIntGens (#dim lat, #gens lat)

  (* Minkowski universal order bound M(n) for finite subgroups of GL_n(Z). *)
  fun minkowskiBound (n : int) : IntInf.int =
    if n <= 0 then oneI
    else
      let
        val primes = Prime.primesInRange (twoI, IntInf.fromInt (n + 1))
        val nI = IntInf.fromInt n
        fun primeContrib (p : IntInf.int) : IntInf.int =
          let
            val pm1 = IntInf.- (p, oneI)
            fun sumExps (pk, acc) =
              let val denom = IntInf.* (pk, pm1) in
                if IntInf.> (denom, nI) then acc
                else sumExps (IntInf.* (pk, p), acc + IntInf.toInt (IntInf.quot (nI, denom)))
              end
          in
            powInf (p, sumExps (oneI, 0))
          end
      in
        Vector.foldl (fn (p, acc) => IntInf.* (acc, primeContrib p)) oneI primes
      end

  fun isFiniteOrderIntMat (n : int, m : IntMat.t, mBound : IntInf.int) : bool =
    let val idM = IntMat.identity n in
      if m = idM then true
      else
        let
          val m3 = intMatMod (m, threeI)
          val id3 = IntMat.identity n
          val cap = IntInf.toInt (IntInf.min (mBound, IntInf.fromInt 2048))
          fun findMod3Ord (k, cur) =
            if cur = id3 then SOME k
            else if k > cap then NONE
            else findMod3Ord (k + 1, intMatMulMod (cur, m3, threeI))
        in
          case findMod3Ord (1, m3) of
            NONE => false
          | SOME k => IntMat.pow (m, IntInf.fromInt k) = idM
        end
    end

  datatype enum_outcome =
      EnumInfinite
    | EnumComplete of IntMat.t list
    | EnumPartial of IntMat.t list

  fun enumGroupBfs (cap : int, lat : t) : enum_outcome =
    let
      val n = #dim lat
      val gens = dedupNonId (n, #gens lat)
      val idM = IntMat.identity n
    in
      if List.null gens then EnumComplete [idM]
      else if cap < 1 then EnumPartial []
      else
        let
          val knownFinite = Option.isSome (#gramOpt lat) orelse Option.isSome (#orderOpt lat)
          val mBound = minkowskiBound n
          val quickOk =
            if knownFinite then true
            else
              List.all (fn m => isFiniteOrderIntMat (n, m, mBound)) gens andalso
              let
                fun pairsOk [] = true
                  | pairsOk (x :: xs) =
                      List.all (fn y => isFiniteOrderIntMat (n, IntMat.mul (x, y), mBound)) xs
                      andalso pairsOk xs
              in
                pairsOk gens
              end
        in
          if not quickOk then EnumInfinite
          else
            let
              val gensAndInvs =
                dedupNonId (n, List.foldr (fn (m, acc) => m :: invUnimodular ("GLattice.groupElements", m) :: acc) [] gens)
              val id3 = intMatMod (idM, threeI)
              fun bfs (front, back, modMap, cnt) =
                case (front, back) of
                  ([], []) => EnumComplete (avlValues modMap)
                | ([], _) => bfs (List.rev back, [], modMap, cnt)
                | (cur :: rest, _) =>
                    let
                      fun step ([], bk, mp, c) = bfs (rest, bk, mp, c)
                        | step (s :: ss, bk, mp, c) =
                            let
                              val nxt = IntMat.mul (cur, s)
                              val nxt3 = intMatMod (nxt, threeI)
                            in
                              case avlFind compareIntMat (mp, nxt3) of
                                SOME prev =>
                                  if prev = nxt then step (ss, bk, mp, c)
                                  else EnumInfinite
                              | NONE =>
                                  let val c' = c + 1 in
                                    if IntInf.> (IntInf.fromInt c', mBound) then EnumInfinite
                                    else if c' > cap then EnumPartial (avlValues mp)
                                    else step (ss, nxt :: bk, avlInsert compareIntMat (mp, nxt3, nxt), c')
                                  end
                            end
                    in
                      step (gensAndInvs, back, modMap, cnt)
                    end
            in
              bfs ([idM], [], avlInsert compareIntMat (Leaf, id3, idM), 1)
            end
        end
    end

  fun groupElements (bdg : GroupBudget.t) (lat : t)
      : (IntMat.t list, IntMat.t list) MathError.decision =
    case enumGroupBfs (#maxCosets bdg, lat) of
      EnumInfinite =>
        MathError.raiseError
          (MathError.Domain, "GLattice.groupElements", "matrix group is infinite")
    | EnumComplete elems => MathError.Decided elems
    | EnumPartial partial =>
        MathError.Undetermined {
          reason = "group order exceeded maxCosets budget",
          partial = partial
        }

  fun groupOrder (bdg : GroupBudget.t) (lat : t)
      : (IntInf.int, unit) MathError.decision =
    case #orderOpt lat of
      SOME ord => MathError.Decided ord
    | NONE =>
        let
          val n = #dim lat
          val bfsCap = Int.min (4096, #maxCosets bdg)
        in
          case enumGroupBfs (bfsCap, lat) of
            EnumInfinite =>
              MathError.raiseError
                (MathError.Domain, "GLattice.groupOrder", "matrix group is infinite")
          | EnumComplete elems =>
              MathError.Decided (IntInf.fromInt (List.length elems))
          | EnumPartial _ =>
              if #maxCosets bdg < 512 then
                MathError.Undetermined {
                  reason = "group order exceeded maxCosets budget",
                  partial = ()
                }
              else
                (* Fall back to mod-3 permutation BSGS lift for large finite groups *)
                let
                  val gens = dedupNonId (n, #gens lat)
                  val mBound = minkowskiBound n
                  val f3 = FiniteField.init (threeI, 1)
                  val f3Ctx = FiniteField.finiteFieldCtx f3
                  val f3Ring = #ring (#field f3Ctx)
                  fun toF3 m =
                    Vector.tabulate (n, fn i =>
                      Vector.tabulate (n, fn j =>
                        FiniteField.ofInt (f3, modPos (IntMat.sub (m, i, j), threeI))))
                  val mg3 = MatGroup.fromGens (f3Ring, n, List.map toF3 gens)
                  val permRes =
                    (SOME (MatGroup.permRep bdg mg3))
                    handle MathError.Error {kind = MathError.Budget, ...} => NONE
                in
                  case permRes of
                    NONE =>
                      MathError.Undetermined {
                        reason = "group order exceeded BSGS budget",
                        partial = ()
                      }
                  | SOME (MathError.Undetermined {reason, ...}) =>
                      MathError.Undetermined {reason = reason, partial = ()}
                  | SOME (MathError.Decided {permGroup = pg, ...}) =>
                      let val pOrd = PermGroup.order pg in
                        if IntInf.rem (mBound, pOrd) <> zeroI then
                          MathError.raiseError
                            (MathError.Domain, "GLattice.groupOrder", "matrix group is infinite")
                        else if Option.isSome (#gramOpt lat) then
                          (* Known finite => mod-3 reduction is unconditionally faithful by Minkowski *)
                          MathError.Decided pOrd
                        else
                          let
                            val idM = IntMat.identity n
                            val glzCtx : IntMat.t RingCtx.group_ctx = {
                              name = "GL(" ^ Int.toString n ^ ", Z)",
                              isAbelian = n <= 1,
                              identity = idM,
                              isIdentity = fn x => x = idM,
                              equal = fn (a, b) => a = b,
                              compare = compareIntMat,
                              toString = fn _ => "IntMat",
                              mul = IntMat.mul,
                              inv = fn m => invUnimodular ("GLattice.groupOrder", m),
                              pow = fn (m, k) =>
                                if IntInf.< (k, zeroI) then
                                  IntMat.pow (invUnimodular ("GLattice.groupOrder", m), IntInf.~ k)
                                else IntMat.pow (m, k),
                              orderOpt = NONE,
                              randomOpt = NONE
                            }
                            val liftOk =
                              (ignore (PermGroup.homFromImages bdg (pg, glzCtx, gens)); true)
                              handle MathError.Error _ => false
                          in
                            if liftOk then MathError.Decided pOrd
                            else
                              MathError.raiseError
                                (MathError.Domain, "GLattice.groupOrder", "matrix group is infinite")
                          end
                      end
                end
        end

  (* ---- Invariant bilinear, symmetric, skew-symmetric, and positive-definite forms ---- *)

  fun invariantForms (lat : t) : IntMat.t list =
    let
      val n = #dim lat
      val gens = #gens lat
      val nVars = n * n
      fun varIdx (i, j) = i * n + j
      val eqCols =
        List.concat
          (List.map
            (fn x =>
              List.concat
                (List.tabulate (n, fn p =>
                  List.tabulate (n, fn q =>
                    let
                      val col = Array.array (nVars, zeroI)
                      fun fillA a =
                        if a >= n then ()
                        else
                          let
                            val xpa = IntMat.sub (x, p, a)
                            fun fillB b =
                              if b >= n then ()
                              else
                                let
                                  val idx = varIdx (a, b)
                                  val term = IntInf.* (xpa, IntMat.sub (x, q, b))
                                in
                                  Array.update (col, idx, IntInf.+ (Array.sub (col, idx), term));
                                  fillB (b + 1)
                                end
                          in
                            if xpa <> zeroI then fillB 0 else ();
                            fillA (a + 1)
                          end
                      val () = fillA 0
                      val pqIdx = varIdx (p, q)
                      val () = Array.update (col, pqIdx, IntInf.- (Array.sub (col, pqIdx), oneI))
                    in
                      Array.vector col
                    end))))
            gens)
      val nzCols = List.filter (fn col => Vector.exists (fn v => v <> zeroI) col) eqCols
      fun unflatten (row : IntInf.int vector) : IntMat.t =
        IntMat.tabulate (n, n, fn (i, j) => Vector.sub (row, varIdx (i, j)))
    in
      if List.null nzCols then
        List.tabulate (nVars, fn k =>
          unflatten (Vector.tabulate (nVars, fn j => if j = k then oneI else zeroI)))
      else
        let
          val aMat = IntMat.fromCols (Vector.fromList nzCols)
          val ker = IntMat.kerInt aMat
          val kRows = IntMat.rows ker
        in
          List.tabulate (kRows, fn i =>
            unflatten (Vector.tabulate (nVars, fn j => IntMat.sub (ker, i, j))))
        end
    end

  fun symInvariantForms (lat : t) : IntMat.t list =
    let
      val n = #dim lat
      val gens = #gens lat
      val nVars = (n * (n + 1)) div 2
      fun symIdx (i, j) =
        let val (a, b) = if i <= j then (i, j) else (j, i) in
          a * n - (a * (a - 1)) div 2 + (b - a)
        end
      val eqCols =
        List.concat
          (List.map
            (fn x =>
              List.concat
                (List.tabulate (n, fn p =>
                  List.tabulate (n - p, fn off =>
                    let
                      val q = p + off
                      val col = Array.array (nVars, zeroI)
                      fun fillA a =
                        if a >= n then ()
                        else
                          let
                            val xpa = IntMat.sub (x, p, a)
                            fun fillB b =
                              if b >= n then ()
                              else
                                let
                                  val idx = symIdx (a, b)
                                  val term = IntInf.* (xpa, IntMat.sub (x, q, b))
                                in
                                  Array.update (col, idx, IntInf.+ (Array.sub (col, idx), term));
                                  fillB (b + 1)
                                end
                          in
                            if xpa <> zeroI then fillB 0 else ();
                            fillA (a + 1)
                          end
                      val () = fillA 0
                      val pqIdx = symIdx (p, q)
                      val () = Array.update (col, pqIdx, IntInf.- (Array.sub (col, pqIdx), oneI))
                    in
                      Array.vector col
                    end))))
            gens)
      val nzCols = List.filter (fn col => Vector.exists (fn v => v <> zeroI) col) eqCols
      fun unflatten (row : IntInf.int vector) : IntMat.t =
        IntMat.tabulate (n, n, fn (i, j) => Vector.sub (row, symIdx (i, j)))
    in
      if List.null nzCols then
        List.tabulate (nVars, fn k =>
          unflatten (Vector.tabulate (nVars, fn j => if j = k then oneI else zeroI)))
      else
        let
          val aMat = IntMat.fromCols (Vector.fromList nzCols)
          val ker = IntMat.kerInt aMat
          val kRows = IntMat.rows ker
        in
          List.tabulate (kRows, fn i =>
            unflatten (Vector.tabulate (nVars, fn j => IntMat.sub (ker, i, j))))
        end
    end

  fun skewInvariantForms (lat : t) : IntMat.t list =
    let
      val n = #dim lat
      val gens = #gens lat
    in
      if n < 2 then []
      else
        let
          val nVars = (n * (n - 1)) div 2
          (* Map (a, b) with 0 <= a < b < n to 0..nVars-1 *)
          fun skewIdx (a, b) =
            a * (n - 1) - (a * (a - 1)) div 2 + (b - a - 1)
          val eqCols =
            List.concat
              (List.map
                (fn x =>
                  List.concat
                    (List.tabulate (n - 1, fn p =>
                      List.tabulate (n - 1 - p, fn off =>
                        let
                          val q = p + 1 + off
                          val col = Array.array (nVars, zeroI)
                          fun fillA a =
                            if a >= n - 1 then ()
                            else
                              let
                                val xpa = IntMat.sub (x, p, a)
                                val xqa = IntMat.sub (x, q, a)
                                fun fillB b =
                                  if b >= n then ()
                                  else
                                    let
                                      val idx = skewIdx (a, b)
                                      val minor =
                                        IntInf.- (
                                          IntInf.* (xpa, IntMat.sub (x, q, b)),
                                          IntInf.* (IntMat.sub (x, p, b), xqa))
                                    in
                                      Array.update (col, idx, IntInf.+ (Array.sub (col, idx), minor));
                                      fillB (b + 1)
                                    end
                              in
                                fillB (a + 1);
                                fillA (a + 1)
                              end
                          val () = fillA 0
                          val pqIdx = skewIdx (p, q)
                          val () = Array.update (col, pqIdx, IntInf.- (Array.sub (col, pqIdx), oneI))
                        in
                          Array.vector col
                        end))))
                gens)
          val nzCols = List.filter (fn col => Vector.exists (fn v => v <> zeroI) col) eqCols
          fun unflatten (row : IntInf.int vector) : IntMat.t =
            IntMat.tabulate (n, n, fn (i, j) =>
              if i = j then zeroI
              else if i < j then Vector.sub (row, skewIdx (i, j))
              else IntInf.~ (Vector.sub (row, skewIdx (j, i))))
        in
          if List.null nzCols then
            List.tabulate (nVars, fn k =>
              unflatten (Vector.tabulate (nVars, fn j => if j = k then oneI else zeroI)))
          else
            let
              val aMat = IntMat.fromCols (Vector.fromList nzCols)
              val ker = IntMat.kerInt aMat
              val kRows = IntMat.rows ker
            in
              List.tabulate (kRows, fn i =>
                unflatten (Vector.tabulate (nVars, fn j => IntMat.sub (ker, i, j))))
            end
        end
    end

  fun findPdSingle (forms : IntMat.t list) : IntMat.t option =
    case forms of
      [] => NONE
    | f :: fs =>
        if isPositiveDefinite f then SOME (primitiveIntMat f)
        else if isPositiveDefinite (IntMat.neg f) then SOME (primitiveIntMat (IntMat.neg f))
        else findPdSingle fs

  fun findPdCombo (n : int, forms : IntMat.t list) : IntMat.t option =
    let val k = List.length forms in
      if k <= 1 then NONE
      else
        let
          val sumAll =
            List.foldl (fn (f, acc) => IntMat.add (acc, f)) (IntMat.zero (n, n)) forms
        in
          if isPositiveDefinite sumAll then SOME (primitiveIntMat sumAll)
          else if isPositiveDefinite (IntMat.neg sumAll) then SOME (primitiveIntMat (IntMat.neg sumAll))
          else if k <= 5 then
            let
              val fVec = Vector.fromList forms
              fun search (i, acc) =
                if i >= k then
                  if isPositiveDefinite acc then SOME (primitiveIntMat acc)
                  else if isPositiveDefinite (IntMat.neg acc) then SOME (primitiveIntMat (IntMat.neg acc))
                  else NONE
                else
                  let
                    val fi = Vector.sub (fVec, i)
                    fun tryW [] = NONE
                      | tryW (w :: ws) =
                          case search (i + 1, IntMat.add (acc, IntMat.scale (IntInf.fromInt w, fi))) of
                            SOME res => SOME res
                          | NONE => tryW ws
                  in
                    tryW [1, ~1, 2, ~2, 0]
                  end
            in
              search (0, IntMat.zero (n, n))
            end
          else NONE
        end
    end

  fun positiveDefiniteForm (bdg : GroupBudget.t) (lat : t)
      : (IntMat.t, unit) MathError.decision =
    case #gramOpt lat of
      SOME f => MathError.Decided f
    | NONE =>
        let
          val n = #dim lat
          val forms = symInvariantForms lat
          val idM = IntMat.identity n
        in
          case forms of
            [] =>
              MathError.raiseError
                (MathError.Domain, "GLattice.positiveDefiniteForm",
                 "no nonzero symmetric invariant form exists (group is infinite)")
          | [f0] =>
              if isPositiveDefinite f0 then MathError.Decided (primitiveIntMat f0)
              else if isPositiveDefinite (IntMat.neg f0) then MathError.Decided (primitiveIntMat (IntMat.neg f0))
              else
                MathError.raiseError
                  (MathError.Domain, "GLattice.positiveDefiniteForm",
                   "unique symmetric invariant form is indefinite (group is infinite)")
          | _ =>
              if List.all (fn g => IntMat.mul (g, IntMat.transpose g) = idM) (#gens lat) then
                MathError.Decided idM
              else
                case findPdSingle forms of
                  SOME f => MathError.Decided f
                | NONE =>
                    (* Exact Reynolds average sum_{g in G} g * g^T *)
                    case enumGroupBfs (Int.min (4096, #maxCosets bdg), lat) of
                      EnumInfinite =>
                        MathError.raiseError
                          (MathError.Domain, "GLattice.positiveDefiniteForm",
                           "matrix group is infinite")
                    | EnumComplete elems =>
                        let
                          val sumG =
                            List.foldl
                              (fn (g, acc) => IntMat.add (acc, IntMat.mul (g, IntMat.transpose g)))
                              (IntMat.zero (n, n))
                              elems
                        in
                          MathError.Decided (primitiveIntMat sumG)
                        end
                    | EnumPartial _ =>
                        (case findPdCombo (n, forms) of
                           SOME f => MathError.Decided f
                         | NONE =>
                             (* Bounded deterministic random search in the symmetric invariant cone *)
                             let
                               val fVec = Vector.fromList forms
                               val k = Vector.length fVec
                               val tries = Int.min (200, #maxBacktrackNodes bdg)
                               fun randLoop (0, _) =
                                     MathError.Undetermined {
                                       reason = "could not find positive-definite invariant form within budget",
                                       partial = ()
                                     }
                                 | randLoop (rem, rng) =
                                     let
                                       fun combine (i, acc, gr) =
                                         if i >= k then (acc, gr)
                                         else
                                           let val (c, gr') = Random.int (~5, 5) gr in
                                             combine (i + 1, IntMat.add (acc, IntMat.scale (IntInf.fromInt c, Vector.sub (fVec, i))), gr')
                                           end
                                       val (cand, rng') = combine (0, IntMat.zero (n, n), rng)
                                     in
                                       if isPositiveDefinite cand then MathError.Decided (primitiveIntMat cand)
                                       else if isPositiveDefinite (IntMat.neg cand) then MathError.Decided (primitiveIntMat (IntMat.neg cand))
                                       else randLoop (rem - 1, rng')
                                     end
                             in
                               randLoop (tries, Random.fromSeed 0w13372026)
                             end)
        end

  (* ---- Homomorphisms, endomorphisms, and G-isomorphism ---- *)

  fun homSpace (l1 : t, l2 : t) : IntMat.t list =
    let
      val () = checkMatchingGenCount ("GLattice.homSpace", l1, l2)
      val m = #dim l1
      val n = #dim l2
      val gens1 = #gens l1
      val gens2 = #gens l2
      val nVars = m * n
      fun varIdx (i, j) = i * n + j
      val eqCols =
        List.concat
          (ListPair.map
            (fn (x, y) =>
              List.concat
                (List.tabulate (m, fn p =>
                  List.tabulate (n, fn q =>
                    let
                      val col = Array.array (nVars, zeroI)
                      fun addL a =
                        if a >= m then ()
                        else
                          let
                            val xpa = IntMat.sub (x, p, a)
                            val idx = varIdx (a, q)
                          in
                            if xpa <> zeroI then
                              Array.update (col, idx, IntInf.+ (Array.sub (col, idx), xpa))
                            else ();
                            addL (a + 1)
                          end
                      fun subR b =
                        if b >= n then ()
                        else
                          let
                            val ybq = IntMat.sub (y, b, q)
                            val idx = varIdx (p, b)
                          in
                            if ybq <> zeroI then
                              Array.update (col, idx, IntInf.- (Array.sub (col, idx), ybq))
                            else ();
                            subR (b + 1)
                          end
                      val () = addL 0
                      val () = subR 0
                    in
                      Array.vector col
                    end))))
            (gens1, gens2))
      val nzCols = List.filter (fn col => Vector.exists (fn v => v <> zeroI) col) eqCols
      fun unflatten (row : IntInf.int vector) : IntMat.t =
        IntMat.tabulate (m, n, fn (i, j) => Vector.sub (row, varIdx (i, j)))
    in
      if List.null nzCols then
        List.tabulate (nVars, fn k =>
          unflatten (Vector.tabulate (nVars, fn j => if j = k then oneI else zeroI)))
      else
        let
          val aMat = IntMat.fromCols (Vector.fromList nzCols)
          val ker = IntMat.kerInt aMat
          val kRows = IntMat.rows ker
        in
          List.tabulate (kRows, fn i =>
            unflatten (Vector.tabulate (nVars, fn j => IntMat.sub (ker, i, j))))
        end
    end

  fun endomorphismRing (lat : t) : IntMat.t list = homSpace (lat, lat)

  fun isIntertwiner (l1 : t, l2 : t, mat : IntMat.t) : bool =
    ListPair.all (fn (g1, g2) => IntMat.mul (g1, mat) = IntMat.mul (mat, g2)) (#gens l1, #gens l2)

  (* ---- Canonical Q-isotypic decomposition for exact G-isomorphism ---- *)

  fun evalRatPolyMat (p : RatPoly.t, m : RatMat.t) : RatMat.t =
    let
      val n = RatMat.rows m
      val deg = RatPoly.degree p
      val cs = RatPoly.toCoeffs p
      val idM = RatMat.identity n
    in
      if deg < 0 then RatMat.fromIntMat (IntMat.zero (n, n))
      else
        let
          fun horner (i, acc) =
            if i < 0 then acc
            else
              let val ci = Vector.sub (cs, i) in
                horner (i - 1, RatMat.add (RatMat.mul (acc, m), RatMat.scale (ci, idM)))
              end
        in
          horner (deg - 1, RatMat.scale (Vector.sub (cs, deg), idM))
        end
    end

  fun restrictRatGens (gens : RatMat.t list, basis : RatMat.t) : RatMat.t list =
    List.map
      (fn g =>
        case RatMat.inverseImage (basis, RatMat.mul (basis, g)) of
          SOME m => m
        | NONE =>
            MathError.raiseError (MathError.Domain, "GLattice.isGIsomorphic", "subspace not invariant"))
      gens

  fun homSpaceRat (d1 : int, gens1 : RatMat.t list, d2 : int, gens2 : RatMat.t list) : RatMat.t list =
    let
      val nVars = d1 * d2
      fun varIdx (i, j) = i * d2 + j
      val eqCols =
        List.concat
          (ListPair.map
            (fn (x, y) =>
              List.concat
                (List.tabulate (d1, fn p =>
                  List.tabulate (d2, fn q =>
                    let
                      val col = Array.array (nVars, Rational.zero)
                      fun addL a =
                        if a >= d1 then ()
                        else
                          let val idx = varIdx (a, q) in
                            Array.update (col, idx, Rational.+ (Array.sub (col, idx), RatMat.sub (x, p, a)));
                            addL (a + 1)
                          end
                      fun subR b =
                        if b >= d2 then ()
                        else
                          let val idx = varIdx (p, b) in
                            Array.update (col, idx, Rational.- (Array.sub (col, idx), RatMat.sub (y, b, q)));
                            subR (b + 1)
                          end
                      val () = addL 0
                      val () = subR 0
                    in
                      Array.vector col
                    end))))
            (gens1, gens2))
      val nzCols = List.filter (fn col => Vector.exists (fn v => not (Rational.isZero v)) col) eqCols
      fun unflatten (row : Rational.t vector) : RatMat.t =
        RatMat.fromRows (Vector.tabulate (d1, fn i =>
          Vector.tabulate (d2, fn j => Vector.sub (row, varIdx (i, j)))))
    in
      if List.null nzCols then
        List.tabulate (nVars, fn k =>
          unflatten (Vector.tabulate (nVars, fn j => if j = k then Rational.one else Rational.zero)))
      else
        let
          val aMat = RatMat.transpose (RatMat.fromRows (Vector.fromList nzCols))
          val ker = RatMat.ker aMat
          val kRows = RatMat.rows ker
        in
          List.tabulate (kRows, fn i =>
            unflatten (Vector.tabulate (nVars, fn j => RatMat.sub (ker, i, j))))
        end
    end

  fun splitQIrreducibles (lat : t, f0 : IntMat.t, forms : IntMat.t list) : RatMat.t list =
    let
      val n = #dim lat
      val rGens = List.map RatMat.fromIntMat (#gens lat)
      val f0Inv = invRatOrFail ("GLattice.isGIsomorphic", RatMat.fromIntMat f0)
      val selfAdjs = List.map (fn f => RatMat.mul (RatMat.fromIntMat f, f0Inv)) forms

      fun splitSub (basis : RatMat.t) : RatMat.t list =
        let val k = RatMat.rows basis in
          if k <= 1 then [basis]
          else
            let
              val subGens = restrictRatGens (rGens, basis)
              val subEndos = homSpaceRat (k, subGens, k, subGens)
              val restrictedSelf =
                List.mapPartial (fn e => RatMat.inverseImage (basis, RatMat.mul (basis, e))) selfAdjs
              val cands0 = restrictedSelf @ subEndos
              val extraCands =
                case subEndos of
                  e1 :: e2 :: _ =>
                    [RatMat.add (e1, e2), RatMat.add (e1, RatMat.scale (Rational.fromInt 2, e2)),
                     RatMat.add (e1, RatMat.scale (Rational.fromInt 3, e2))]
                | _ => []
              fun tryList [] = [basis]
                | tryList (e :: es) =
                    let
                      val cp = RatMat.charPoly e
                      val (_, facs) = PolyFactor.factorRatPoly cp
                    in
                      if List.length facs <= 1 then tryList es
                      else
                        let
                          val parts =
                            List.mapPartial
                              (fn (fi, mi) =>
                                let
                                  fun powP (0, acc) = acc
                                    | powP (t, acc) = powP (t - 1, RatPoly.mul (acc, fi))
                                  val fPow = powP (mi, RatPoly.one)
                                  val kMat = RatMat.ker (evalRatPolyMat (fPow, e))
                                in
                                  if RatMat.rows kMat > 0 then SOME (RatMat.mul (kMat, basis))
                                  else NONE
                                end)
                              facs
                        in
                          if List.length parts > 1 then
                            List.concat (List.map splitSub parts)
                          else tryList es
                        end
                    end
            in
              tryList (cands0 @ extraCands)
            end
        end
    in
      splitSub (RatMat.identity n)
    end

  fun saturateComponent (lat : t, basisRat : RatMat.t) : (IntMat.t * IntMat.t) option =
    let
      val (bInt, _) = RatMat.clearDenom basisRat
      val satB = IntMat.saturate (bInt, zeroI)
      val d = IntMat.rows satB
      val satRat = RatMat.fromIntMat satB
      val subGens =
        List.map
          (fn x =>
            case RatMat.inverseImage (satRat, RatMat.mul (satRat, RatMat.fromIntMat x)) of
              SOME rm =>
                IntMat.tabulate (d, d, fn (i, j) => Rational.num (RatMat.sub (rm, i, j)))
            | NONE =>
                MathError.raiseError
                  (MathError.Domain, "GLattice.isGIsomorphic", "saturated component not invariant"))
          (#gens lat)
      val subLat = {dim = d, gens = subGens, gramOpt = NONE, orderOpt = NONE}
      val subForms = symInvariantForms subLat
    in
      case subForms of
        [f] =>
          if isPositiveDefinite f then SOME (satB, primitiveIntMat f)
          else if isPositiveDefinite (IntMat.neg f) then SOME (satB, primitiveIntMat (IntMat.neg f))
          else NONE
      | _ => NONE
    end

  datatype canon_pair_result =
      CanonDisproved
    | CanonPaired of IntMat.t * IntMat.t
    | CanonUnavailable

  fun canonicalPairedForms (l1 : t, f1Raw : IntMat.t, forms1 : IntMat.t list,
                            l2 : t, f2Raw : IntMat.t, forms2 : IntMat.t list) : canon_pair_result =
    if List.length forms1 <> List.length forms2 then CanonDisproved
    else
      case (forms1, forms2) of
        ([f1], [f2]) =>
          let
            val c1 = if isPositiveDefinite f1 then primitiveIntMat f1 else primitiveIntMat (IntMat.neg f1)
            val c2 = if isPositiveDefinite f2 then primitiveIntMat f2 else primitiveIntMat (IntMat.neg f2)
          in
            CanonPaired (c1, c2)
          end
      | _ =>
          let
            val n = #dim l1
            val comps1 = splitQIrreducibles (l1, f1Raw, forms1)
            val comps2 = splitQIrreducibles (l2, f2Raw, forms2)
            val s1 = List.length comps1
            val s2 = List.length comps2
            val rGens1 = List.map RatMat.fromIntMat (#gens l1)
            val rGens2 = List.map RatMat.fromIntMat (#gens l2)
            val sum1 = List.foldl (fn (b, a) => a + RatMat.rows b) 0 comps1
            val sum2 = List.foldl (fn (b, a) => a + RatMat.rows b) 0 comps2
          in
            if sum1 <> n orelse sum2 <> n then CanonUnavailable
            else
              let
                val acts1 = List.map (fn b => (b, RatMat.rows b, restrictRatGens (rGens1, b))) comps1
                val acts2 = List.map (fn b => (b, RatMat.rows b, restrictRatGens (rGens2, b))) comps2
                fun pairwiseNonIso [] = true
                  | pairwiseNonIso ((_, d1, g1) :: rest) =
                      List.all (fn (_, d2, g2) => List.null (homSpaceRat (d1, g1, d2, g2))) rest
                      andalso pairwiseNonIso rest
              in
                if not (pairwiseNonIso acts1) orelse not (pairwiseNonIso acts2) then
                  CanonUnavailable
                else if s1 <> s2 then
                  CanonDisproved
                else
                  (* Match each irreducible component of l1 to its unique isomorphic partner in l2 *)
                  let
                    fun matchAll ([], acc) = SOME (List.rev acc)
                      | matchAll ((b1, d1, g1) :: rest, acc) =
                          let
                            val hits =
                              List.filter (fn (_, d2, g2) =>
                                d1 = d2 andalso not (List.null (homSpaceRat (d1, g1, d2, g2)))) acts2
                          in
                            case hits of
                              [(b2, _, _)] => matchAll (rest, (b1, b2) :: acc)
                            | _ => NONE
                          end
                  in
                    case matchAll (acts1, []) of
                      NONE => CanonDisproved
                    | SOME matched =>
                        let
                          fun satPairs ([], acc1, acc2) = SOME (List.rev acc1, List.rev acc2)
                            | satPairs ((b1, b2) :: rest, acc1, acc2) =
                                case (saturateComponent (l1, b1), saturateComponent (l2, b2)) of
                                  (SOME p1, SOME p2) => satPairs (rest, p1 :: acc1, p2 :: acc2)
                                | _ => NONE
                        in
                          case satPairs (matched, [], []) of
                            NONE => CanonUnavailable
                          | SOME (pairs1, pairs2) =>
                              let
                                fun stackSat pairs =
                                  let
                                    val allRows =
                                      List.concat (List.map (fn (sb, _) =>
                                        List.tabulate (IntMat.rows sb, fn i =>
                                          Vector.tabulate (n, fn j => IntMat.sub (sb, i, j)))) pairs)
                                  in
                                    IntMat.fromRows (Vector.fromList allRows)
                                  end
                                val p1Int = stackSat pairs1
                                val p2Int = stackSat pairs2
                              in
                                if IntMat.snf p1Int <> IntMat.snf p2Int then
                                  CanonDisproved
                                else
                                  let
                                    val p1Inv = invRatOrFail ("GLattice.isGIsomorphic", RatMat.fromIntMat p1Int)
                                    val p2Inv = invRatOrFail ("GLattice.isGIsomorphic", RatMat.fromIntMat p2Int)
                                    val fDiag1 = RatMat.fromIntMat (IntMat.directSum (List.map #2 pairs1))
                                    val fDiag2 = RatMat.fromIntMat (IntMat.directSum (List.map #2 pairs2))
                                    val gRat1 = RatMat.mul (RatMat.mul (p1Inv, fDiag1), RatMat.transpose p1Inv)
                                    val gRat2 = RatMat.mul (RatMat.mul (p2Inv, fDiag2), RatMat.transpose p2Inv)
                                    val (gInt1, den1) = RatMat.clearDenom gRat1
                                    val (gInt2, den2) = RatMat.clearDenom gRat2
                                  in
                                    if den1 <> den2 then CanonDisproved
                                    else CanonPaired (gInt1, gInt2)
                                  end
                              end
                        end
                  end
              end
          end

  fun buildHomGram (f1InvInt : IntMat.t, f2 : IntMat.t, basis : IntMat.t list) : IntMat.t =
    let
      val k = List.length basis
      val bVec = Vector.fromList basis
      val leftProd = Vector.tabulate (k, fn a =>
        IntMat.mul (IntMat.mul (f1InvInt, Vector.sub (bVec, a)), f2))
      val bTrans = Vector.map IntMat.transpose bVec
    in
      IntMat.tabulate (k, k, fn (a, b) =>
        IntMat.trace (IntMat.mul (Vector.sub (leftProd, a), Vector.sub (bTrans, b))))
    end

  fun combineHomBasis (n : int, bVec : IntMat.t vector, v : IntInf.int vector) : IntMat.t =
    let
      val k = Vector.length bVec
      fun go (i, acc) =
        if i >= k then acc
        else
          let val ci = Vector.sub (v, i) in
            if ci = zeroI then go (i + 1, acc)
            else go (i + 1, IntMat.add (acc, IntMat.scale (ci, Vector.sub (bVec, i))))
          end
    in
      go (0, IntMat.zero (n, n))
    end

  fun hasInvertibleOverQ (n : int, basis : IntMat.t list) : bool =
    let
      fun scan [] = false
        | scan (m :: ms) = IntMat.det m <> zeroI orelse scan ms
    in
      if scan basis then true
      else if List.null basis then false
      else
        let
          val bVec = Vector.fromList basis
          val k = Vector.length bVec
          fun randLoop (0, _) = false
            | randLoop (rem, rng) =
                let
                  fun build (i, acc, gr) =
                    if i >= k then (acc, gr)
                    else
                      let val (c, gr') = Random.int (~5, 5) gr in
                        build (i + 1, IntMat.add (acc, IntMat.scale (IntInf.fromInt c, Vector.sub (bVec, i))), gr')
                      end
                  val (cand, rng') = build (0, IntMat.zero (n, n), rng)
                in
                  if IntMat.det cand <> zeroI then true
                  else randLoop (rem - 1, rng')
                end
        in
          randLoop (40, Random.fromSeed 0w918273)
        end
    end

  fun isGIsomorphic (bdg : GroupBudget.t) (l1 : t, l2 : t)
      : (IntMat.t option, unit) MathError.decision =
    let
      val () = checkMatchingGenCount ("GLattice.isGIsomorphic", l1, l2)
      val n = #dim l1
    in
      if n <> #dim l2 then MathError.Decided NONE
      else if #gens l1 = #gens l2 then MathError.Decided (SOME (IntMat.identity n))
      else if not (ListPair.all (fn (g1, g2) =>
                IntMat.trace g1 = IntMat.trace g2
                andalso IntMat.det g1 = IntMat.det g2
                andalso IntMat.charPoly g1 = IntMat.charPoly g2) (#gens l1, #gens l2)) then
        MathError.Decided NONE
      else
        let
          val homBasis = homSpace (l1, l2)
          fun scanUnimod [] = NONE
            | scanUnimod (x :: xs) =
                if IntInf.abs (IntMat.det x) = oneI then SOME x else scanUnimod xs
        in
          case homBasis of
            [] => MathError.Decided NONE
          | _ =>
              (case scanUnimod homBasis of
                 SOME tMat => MathError.Decided (SOME tMat)
               | NONE =>
                   let
                     val forms1 = symInvariantForms l1
                     val forms2 = symInvariantForms l2
                     val skew1 = skewInvariantForms l1
                     val skew2 = skewInvariantForms l2
                     val endo1 = endomorphismRing l1
                     val endo2 = endomorphismRing l2
                   in
                     if List.length forms1 <> List.length forms2
                        orelse List.length skew1 <> List.length skew2
                        orelse List.length endo1 <> List.length endo2
                        orelse List.length homBasis <> List.length endo1 then
                       MathError.Decided NONE
                     else
                       case (positiveDefiniteForm bdg l1, positiveDefiniteForm bdg l2) of
                         (MathError.Undetermined {reason, ...}, _) =>
                           MathError.Undetermined {reason = reason, partial = ()}
                       | (_, MathError.Undetermined {reason, ...}) =>
                           MathError.Undetermined {reason = reason, partial = ()}
                       | (MathError.Decided f1Raw, MathError.Decided f2Raw) =>
                           if not (hasInvertibleOverQ (n, homBasis)) then
                             MathError.Decided NONE
                           else
                             case canonicalPairedForms (l1, f1Raw, forms1, l2, f2Raw, forms2) of
                               CanonDisproved => MathError.Decided NONE
                             | CanonPaired (can1, can2) =>
                                 (* Every G-isomorphism T satisfies T * can2 * T^T = can1! *)
                                 (case Lattice.qfIsom (Lattice.qfIsomInit (can2, NONE), can1) of
                                    NONE => MathError.Decided NONE
                                  | SOME t0 =>
                                      if isIntertwiner (l1, l2, t0) then
                                        MathError.Decided (SOME t0)
                                      else
                                        (* Exact Hom-lattice enumeration at norm c * n *)
                                        let
                                          val (can1InvInt, c) = RatMat.clearDenom (Lattice.dualGram can1)
                                          val qH = buildHomGram (can1InvInt, can2, homBasis)
                                          val target = IntInf.* (c, IntInf.fromInt n)
                                          val maxV = Int.max (64, #maxBacktrackNodes bdg)
                                          val {count, vectors, ...} =
                                            Lattice.qfMinim {
                                              gram = qH,
                                              boundOpt = SOME target,
                                              maxVecsOpt = SOME maxV
                                            }
                                          val bVec = Vector.fromList homBasis
                                          fun checkVecs [] = NONE
                                            | checkVecs (v :: vs) =
                                                if evalQuadVec (qH, v) <> target then checkVecs vs
                                                else
                                                  let val cand = combineHomBasis (n, bVec, v) in
                                                    if IntInf.abs (IntMat.det cand) = oneI
                                                       andalso isIntertwiner (l1, l2, cand) then
                                                      SOME cand
                                                    else checkVecs vs
                                                  end
                                        in
                                          case checkVecs vectors of
                                            SOME tMat => MathError.Decided (SOME tMat)
                                          | NONE =>
                                              if IntInf.> (count, IntInf.* (twoI, IntInf.fromInt maxV)) then
                                                MathError.Undetermined {
                                                  reason = "Hom-lattice short vector count exceeded budget",
                                                  partial = ()
                                                }
                                              else MathError.Decided NONE
                                        end)
                             | CanonUnavailable =>
                                 (* Non-canonical multiplicity >= 2 fallback: try qfIsom + short Hom vectors *)
                                 let
                                   val qfHit =
                                     case Lattice.qfIsom (Lattice.qfIsomInit (f2Raw, NONE), f1Raw) of
                                       SOME t0 => if isIntertwiner (l1, l2, t0) then SOME t0 else NONE
                                     | NONE => NONE
                                 in
                                   case qfHit of
                                     SOME tMat => MathError.Decided (SOME tMat)
                                   | NONE =>
                                       let
                                         val (f1InvInt, c) = RatMat.clearDenom (Lattice.dualGram f1Raw)
                                         val qH = buildHomGram (f1InvInt, f2Raw, homBasis)
                                         val {maxNorm = minNormQ, ...} =
                                           Lattice.qfMinim {gram = qH, boundOpt = NONE, maxVecsOpt = SOME 1}
                                         val searchBound =
                                           IntInf.max (IntInf.* (c, IntInf.fromInt (2 * n)),
                                                       IntInf.* (IntInf.fromInt 4, Rational.num minNormQ))
                                         val maxV = Int.min (512, #maxBacktrackNodes bdg)
                                         val {vectors, ...} =
                                           Lattice.qfMinim {
                                             gram = qH,
                                             boundOpt = SOME searchBound,
                                             maxVecsOpt = SOME maxV
                                           }
                                         val bVec = Vector.fromList homBasis
                                         fun checkVecs [] = NONE
                                           | checkVecs (v :: vs) =
                                               let val cand = combineHomBasis (n, bVec, v) in
                                                 if IntInf.abs (IntMat.det cand) = oneI
                                                    andalso isIntertwiner (l1, l2, cand) then
                                                   SOME cand
                                                 else checkVecs vs
                                               end
                                       in
                                         case checkVecs vectors of
                                           SOME tMat => MathError.Decided (SOME tMat)
                                         | NONE =>
                                             MathError.Undetermined {
                                               reason = "multiplicity >= 2 G-isomorphism search exceeded budget",
                                               partial = ()
                                             }
                                       end
                                 end
                   end)
        end
    end

  fun isZClassEquivalent (bdg : GroupBudget.t) (l1 : t, l2 : t)
      : (IntMat.t option, unit) MathError.decision =
    let val n = #dim l1 in
      if n <> #dim l2 then MathError.Decided NONE
      else
        let
          (* Fast path: if generator counts match and strict G-isomorphism succeeds, done! *)
          val fastIso =
            if List.length (#gens l1) = List.length (#gens l2) then
              case isGIsomorphic bdg (l1, l2) of
                MathError.Decided (SOME tMat) => SOME tMat
              | _ => NONE
            else NONE
        in
          case fastIso of
            SOME tMat => MathError.Decided (SOME tMat)
          | NONE =>
              case (groupOrder bdg l1, groupOrder bdg l2) of
                (MathError.Undetermined {reason, ...}, _) =>
                  MathError.Undetermined {reason = reason, partial = ()}
              | (_, MathError.Undetermined {reason, ...}) =>
                  MathError.Undetermined {reason = reason, partial = ()}
              | (MathError.Decided o1, MathError.Decided o2) =>
                  if o1 <> o2 then MathError.Decided NONE
                  else if o1 = oneI then MathError.Decided (SOME (IntMat.identity n))
                  else
                    let
                      val forms1 = symInvariantForms l1
                      val forms2 = symInvariantForms l2
                    in
                      if List.length forms1 <> List.length forms2 then MathError.Decided NONE
                      else
                        let
                          (* Fast path for dim(F_sym) = 1: check qfIsom on unique primitive PD form *)
                          fun tryUniqueFormFast () : (IntMat.t option, unit) MathError.decision option =
                            case (forms1, forms2) of
                              ([f1], [f2]) =>
                                let
                                  val c1 = if isPositiveDefinite f1 then primitiveIntMat f1 else primitiveIntMat (IntMat.neg f1)
                                  val c2 = if isPositiveDefinite f2 then primitiveIntMat f2 else primitiveIntMat (IntMat.neg f2)
                                in
                                  case Lattice.qfIsom (Lattice.qfIsomInit (c2, NONE), c1) of
                                    NONE => SOME (MathError.Decided NONE)
                                  | SOME u0 =>
                                      let
                                        val u0Inv = invUnimodular ("GLattice.isZClassEquivalent", u0)
                                        val conjGens = List.map (fn h => IntMat.mul (IntMat.mul (u0, h), u0Inv)) (#gens l2)
                                        val {order = autOrd, ...} = Lattice.qfAuto (c1, [])
                                      in
                                        if o1 = autOrd then
                                          (* Both groups equal full Aut(c1) after conjugation by u0! *)
                                          SOME (MathError.Decided (SOME u0))
                                        else
                                          (* Check if u0 * G2 * u0^-1 is already contained in G1 *)
                                          case enumGroupBfs (Int.min (512, #maxCosets bdg), l1) of
                                            EnumComplete elems1 =>
                                              let
                                                val s1 =
                                                  List.foldl (fn (m, mp) => avlInsert compareIntMat (mp, m, ())) Leaf elems1
                                                val allIn =
                                                  List.all (fn cg => Option.isSome (avlFind compareIntMat (s1, cg))) conjGens
                                              in
                                                if allIn then SOME (MathError.Decided (SOME u0))
                                                else NONE
                                              end
                                          | _ => NONE
                                      end
                                end
                            | _ => NONE
                        in
                          case tryUniqueFormFast () of
                            SOME res => res
                          | NONE =>
                              let
                                val mg1 = toMatGroup l1
                                val mg2 = toMatGroup l2
                              in
                                (MathError.Decided (MatGroupQZ.isConjugateGLZ bdg (mg1, mg2)))
                                handle MathError.Error {kind = MathError.Budget, msg, ...} =>
                                  MathError.Undetermined {reason = msg, partial = ()}
                              end
                        end
                    end
        end
    end

  (* ---- Plesken-Souvignier sublattice, superlattice, and centering algorithms ---- *)

  fun sublatticeFromBasis (lat : t, basis : IntMat.t) : t =
    let
      val n = #dim lat
      val () =
        if IntMat.rows basis <> n orelse IntMat.cols basis <> n then
          MathError.raiseError
            (MathError.DimensionMismatch, "GLattice.sublatticeFromBasis",
             "sublattice basis must be " ^ Int.toString n ^ "x" ^ Int.toString n)
        else ()
      val bRat = RatMat.fromIntMat basis
      val bInv =
        case RatMat.invOpt bRat of
          SOME iv => iv
        | NONE =>
            MathError.raiseError
              (MathError.Singular, "GLattice.sublatticeFromBasis",
               "sublattice basis matrix is singular")
      fun conjGen (g : IntMat.t) : IntMat.t =
        let
          val prod = RatMat.mul (RatMat.mul (bRat, RatMat.fromIntMat g), bInv)
        in
          IntMat.tabulate (n, n, fn (i, j) =>
            let val q = RatMat.sub (prod, i, j) in
              if Rational.den q = oneI then Rational.num q
              else
                MathError.raiseError
                  (MathError.Domain, "GLattice.sublatticeFromBasis",
                   "sublattice is not G-invariant (B * g * B^-1 is not integral)")
            end)
        end
      val subGens = List.map conjGen (#gens lat)
      val subGramOpt =
        Option.map (fn f => IntMat.mul (IntMat.mul (basis, f), IntMat.transpose basis)) (#gramOpt lat)
    in
      {dim = n, gens = subGens, gramOpt = subGramOpt, orderOpt = #orderOpt lat}
    end

  fun maximalSublattices (p : IntInf.int) (lat : t) : (IntMat.t * t) list =
    let
      val () = validatePrime ("GLattice.maximalSublattices", p)
      val n = #dim lat
      val ff = FiniteField.init (p, 1)
      val ffCtx = FiniteField.finiteFieldCtx ff
      val fCtx = #field ffCtx
      val idFp =
        Vector.tabulate (n, fn i =>
          Vector.tabulate (n, fn j =>
            if i = j then FiniteField.one ff else FiniteField.zero ff))
      fun toFpMat (m : IntMat.t) : FiniteField.elt MatCtx.mat =
        Vector.tabulate (n, fn i =>
          Vector.tabulate (n, fn j =>
            FiniteField.ofInt (ff, modPos (IntMat.sub (m, i, j), p))))
      val fpGens =
        case #gens lat of
          [] => [idFp]
        | gs => List.map toFpMat gs
      val modP = ModAlg.fromGroupActionMatrices (fCtx, n, fpGens)
      val (maxSubs, _) = MeatAxe.maximalSubmodules mtxBudget ffCtx (Random.fromSeed 0w20261230, modP)
      fun liftSub (sub : FiniteField.elt MeatAxe.subspace) : IntMat.t =
        let val k = #dim sub in
          if k = 0 then IntMat.scale (p, IntMat.identity n)
          else
            let
              val basisFp = #basis sub
              val liftInt =
                IntMat.tabulate (k, n, fn (i, j) =>
                  let
                    val cs = FiniteField.toCoeffs (ff, Vector.sub (Vector.sub (basisFp, i), j))
                  in
                    if Vector.length cs = 0 then zeroI else Vector.sub (cs, 0)
                  end)
            in
              IntMat.hnfModId (liftInt, p)
            end
        end
      val rawBases = List.map liftSub maxSubs
      val sortedBases = ListSort.sort compareIntMat rawBases
      fun dedup ([], acc) = List.rev acc
        | dedup ([b], acc) = List.rev (b :: acc)
        | dedup (b1 :: b2 :: rest, acc) =
            if b1 = b2 then dedup (b2 :: rest, acc)
            else dedup (b2 :: rest, b1 :: acc)
      val uniqBases = dedup (sortedBases, [])
    in
      List.map (fn b => (b, sublatticeFromBasis (lat, b))) uniqBases
    end

  fun minimalSuperlattices (p : IntInf.int) (lat : t) : (IntMat.t * t) list =
    let
      val () = validatePrime ("GLattice.minimalSuperlattices", p)
      val n = #dim lat
      val dLat = dual lat
      val dualMaxSubs = maximalSublattices p dLat
      val pRat = Rational.fromIntInf p
      fun dualizeBasis (cMat : IntMat.t) : IntMat.t =
        let
          val cInv = invRatOrFail ("GLattice.minimalSuperlattices", RatMat.fromIntMat cMat)
          val scaledT = RatMat.transpose (RatMat.scale (pRat, cInv))
          val sInt =
            IntMat.tabulate (n, n, fn (i, j) =>
              let val q = RatMat.sub (scaledT, i, j) in
                if Rational.den q = oneI then Rational.num q
                else
                  MathError.raiseError
                    (MathError.Domain, "GLattice.minimalSuperlattices",
                     "internal dual superlattice scaling failed")
              end)
        in
          IntMat.hnf sInt
        end
      val rawBases = List.map (fn (cMat, _) => dualizeBasis cMat) dualMaxSubs
      val sortedBases = ListSort.sort compareIntMat rawBases
      fun dedup ([], acc) = List.rev acc
        | dedup ([b], acc) = List.rev (b :: acc)
        | dedup (b1 :: b2 :: rest, acc) =
            if b1 = b2 then dedup (b2 :: rest, acc)
            else dedup (b2 :: rest, b1 :: acc)
      val uniqBases = dedup (sortedBases, [])
    in
      List.map (fn b => (b, sublatticeFromBasis (lat, b))) uniqBases
    end

  fun dedupPrimes (primes : IntInf.int list) : IntInf.int list =
    let
      val () = List.app (fn p => validatePrime ("GLattice.centeredSublattices", p)) primes
      val sorted = ListSort.sort IntInf.compare primes
      fun uniq ([], acc) = List.rev acc
        | uniq ([x], acc) = List.rev (x :: acc)
        | uniq (x :: y :: rest, acc) =
            if x = y then uniq (y :: rest, acc) else uniq (y :: rest, x :: acc)
    in
      uniq (sorted, [])
    end

  fun centeredSublattices (bdg : GroupBudget.t) (primes : IntInf.int list) (lat : t)
      : ((IntMat.t * t) list, (IntMat.t * t) list) MathError.decision =
    let
      val ps = dedupPrimes primes
      val n = #dim lat
      val limit = #maxSubgroups bdg
      val rootB = IntMat.identity n
      val rootItem = (rootB, lat)
    in
      if limit < 1 then
        MathError.Undetermined {
          reason = "maxSubgroups budget is less than 1",
          partial = []
        }
      else
        let
          fun normBasis (b : IntMat.t) : IntMat.t =
            IntMat.hnf (primitiveIntMat b)

          fun bfs (front, back, seen, acc, cnt) =
            case (front, back) of
              ([], []) => MathError.Decided (List.rev acc)
            | ([], _) => bfs (List.rev back, [], seen, acc, cnt)
            | ((bCur, lCur) :: rest, _) =>
                let
                  fun stepPrimes ([], bk, sn, ac, c) = bfs (rest, bk, sn, ac, c)
                    | stepPrimes (p :: pRest, bk, sn, ac, c) =
                        let
                          val maxSubs = maximalSublattices p lCur
                          fun stepSubs ([], bk2, sn2, ac2, c2) =
                                stepPrimes (pRest, bk2, sn2, ac2, c2)
                            | stepSubs ((mRel, _) :: sRest, bk2, sn2, ac2, c2) =
                                let
                                  val bNext = normBasis (IntMat.mul (mRel, bCur))
                                in
                                  case avlFind compareIntMat (sn2, bNext) of
                                    SOME _ => stepSubs (sRest, bk2, sn2, ac2, c2)
                                  | NONE =>
                                      if c2 + 1 > limit then
                                        MathError.Undetermined {
                                          reason = "centered sublattice tree exceeded maxSubgroups budget",
                                          partial = List.rev ac2
                                        }
                                      else
                                        let
                                          val lNext = sublatticeFromBasis (lat, bNext)
                                          val item = (bNext, lNext)
                                        in
                                          stepSubs (
                                            sRest,
                                            item :: bk2,
                                            avlInsert compareIntMat (sn2, bNext, ()),
                                            item :: ac2,
                                            c2 + 1)
                                        end
                                end
                        in
                          stepSubs (maxSubs, bk, sn, ac, c)
                        end
                in
                  stepPrimes (ps, back, seen, acc, cnt)
                end
        in
          bfs ([rootItem], [], avlInsert compareIntMat (Leaf, rootB, ()), [rootItem], 1)
        end
    end

  fun dedupByEquiv (equivFn : t * t -> (IntMat.t option, unit) MathError.decision)
      (items : (IntMat.t * t) list)
      : ((IntMat.t * t) list, (IntMat.t * t) list) MathError.decision =
    let
      fun go ([], repsRev) = MathError.Decided (List.rev repsRev)
        | go ((b, l) :: rest, repsRev) =
            let
              fun chk [] = MathError.Decided false
                | chk ((_, rLat) :: rs) =
                    case equivFn (l, rLat) of
                      MathError.Undetermined {reason, ...} =>
                        MathError.Undetermined {reason = reason, partial = ()}
                    | MathError.Decided (SOME _) => MathError.Decided true
                    | MathError.Decided NONE => chk rs
            in
              case chk repsRev of
                MathError.Undetermined {reason, ...} =>
                  MathError.Undetermined {reason = reason, partial = List.rev repsRev}
              | MathError.Decided true => go (rest, repsRev)
              | MathError.Decided false => go (rest, (b, l) :: repsRev)
            end
    in
      go (items, [])
    end

  fun zClassRepresentatives (bdg : GroupBudget.t) (primes : IntInf.int list) (lat : t)
      : ((IntMat.t * t) list, (IntMat.t * t) list) MathError.decision =
    case centeredSublattices bdg primes lat of
      MathError.Undetermined u => MathError.Undetermined u
    | MathError.Decided subs => dedupByEquiv (isZClassEquivalent bdg) subs

  fun gIsomRepresentatives (bdg : GroupBudget.t) (primes : IntInf.int list) (lat : t)
      : ((IntMat.t * t) list, (IntMat.t * t) list) MathError.decision =
    case centeredSublattices bdg primes lat of
      MathError.Undetermined u => MathError.Undetermined u
    | MathError.Decided subs => dedupByEquiv (isGIsomorphic bdg) subs

  (* ---- Bravais groups ---- *)

  fun bravaisGroup (bdg : GroupBudget.t) (lat : t) : (t, unit) MathError.decision =
    let
      val n = #dim lat
      val forms = symInvariantForms lat
    in
      if List.null forms then
        MathError.raiseError
          (MathError.Domain, "GLattice.bravaisGroup",
           "no nonzero symmetric invariant form exists (group is infinite)")
      else
        case positiveDefiniteForm bdg lat of
          MathError.Undetermined u => MathError.Undetermined u
        | MathError.Decided f0 =>
            let
              val {order = bOrd, generators = bGens} = Lattice.qfAuto (f0, forms)
              val cleanGens = dedupNonId (n, bGens)
              val () =
                List.app (fn g =>
                  List.app (fn f =>
                    if not (preservesForm (g, f)) then
                      MathError.raiseError
                        (MathError.Domain, "GLattice.bravaisGroup",
                         "internal Bravais generator failed invariant-form check")
                    else ()) forms) cleanGens
            in
              MathError.Decided {
                dim = n,
                gens = cleanGens,
                gramOpt = SOME f0,
                orderOpt = SOME bOrd
              }
            end
    end

  fun bravaisDual (bdg : GroupBudget.t) (lat : t) : (t, unit) MathError.decision =
    case bravaisGroup bdg lat of
      MathError.Undetermined u => MathError.Undetermined u
    | MathError.Decided bLat => MathError.Decided (dual bLat)

  fun isBravaisGroup (bdg : GroupBudget.t) (lat : t) : (bool, unit) MathError.decision =
    case bravaisGroup bdg lat of
      MathError.Undetermined u => MathError.Undetermined u
    | MathError.Decided bLat =>
        (case groupOrder bdg lat of
           MathError.Undetermined u => MathError.Undetermined u
         | MathError.Decided gOrd =>
             let
               val bOrd =
                 case #orderOpt bLat of
                   SOME oVal => oVal
                 | NONE =>
                     MathError.raiseError
                       (MathError.Domain, "GLattice.isBravaisGroup", "missing Bravais order")
             in
               MathError.Decided (gOrd = bOrd)
             end)
end
