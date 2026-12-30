(* Extended lattice constructions (root lattices A_n, D_n, E_6, E_7, E_8,
   Leech Lambda_24, Coxeter-Todd K_12, Barnes-Wall BW_16), sublattices,
   duals, overlays, exact Voronoi cells, Conway-Sloane local Jordan
   decompositions and genus symbols, exact Smith-Minkowski-Siegel mass
   formula, and Kneser p-neighbor genus enumeration (Magma V2.30 H31).

   Implements: LATTICE_EXT *)
structure LatticeExt :> LATTICE_EXT =
struct
  structure E = MathError
  structure Q = Rational

  (* ---- Types ---- *)

  type t = {
    rank : int,
    degree : int,
    basis : RatMat.t,
    inner : RatMat.t,
    gram : RatMat.t
  }

  datatype root_type =
      RootA of int
    | RootD of int
    | RootE6
    | RootE7
    | RootE8

  type voronoi_cell = {
    relevantVectors : IntInf.int vector list,
    vertices : Q.t vector list,
    coveringRadiusSq : Q.t
  }

  type jordan_block = {
    scale : int,
    dim : int,
    sign : int,
    isTypeII : bool,
    detMod8 : int option,
    oddity : int option
  }

  type local_jordan = {
    prime : IntInf.int,
    blocks : jordan_block list
  }

  type two_adic_compartment = {
    startScale : int,
    endScale : int,
    oddity : int
  }

  type two_adic_train = {
    startScale : int,
    endScale : int,
    signProd : int,
    compartments : two_adic_compartment list
  }

  type genus_symbol = {
    rank : int,
    discriminant : IntInf.int,
    inertia : int * int,
    isEven : bool,
    twoAdicBlocks : jordan_block list,
    twoAdicTrains : two_adic_train list,
    oddSymbols : local_jordan list
  }

  type genus_opts = {
    maxReps : int,
    maxSteps : int,
    maxPrime : IntInf.int
  }

  val defaultGenusOpts : genus_opts = {
    maxReps = 128,
    maxSteps = 4096,
    maxPrime = IntInf.fromInt 31
  }

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val twoI : IntInf.int = IntInf.fromInt 2
  val threeI : IntInf.int = IntInf.fromInt 3
  val fourI : IntInf.int = IntInf.fromInt 4
  val eightI : IntInf.int = IntInf.fromInt 8

  (* ---- Small arithmetic & vector/matrix helpers ---- *)

  fun powInf (b : IntInf.int, e : int) : IntInf.int =
    let
      fun go (base, k, acc) =
        if k <= 0 then acc
        else
          let val acc' = if k mod 2 = 1 then IntInf.* (acc, base) else acc in
            go (IntInf.* (base, base), k div 2, acc')
          end
    in
      go (b, e, oneI)
    end

  fun powRat (x : Q.t, e : int) : Q.t = Q.pow (x, e)

  fun invModPrime (a : IntInf.int, p : IntInf.int) : IntInf.int =
    let
      val {g, u, ...} = FactorInt.gcdExt (IntInf.mod (a, p), p)
    in
      if g = oneI then IntInf.mod (u, p)
      else E.raiseError (E.DivByZero, "LatticeExt.invModPrime", "non-invertible residue mod p")
    end

  fun checkRatSymPosDef (oper : string, g : RatMat.t) : int =
    let
      val r = RatMat.rows g
      val c = RatMat.cols g
      val () =
        if r <> c then
          E.raiseError (E.DimensionMismatch, oper, "Gram/inner-product matrix must be square")
        else ()
      fun chkSym (i, j) =
        if i >= r then ()
        else if j >= r then chkSym (i + 1, i + 2)
        else if RatMat.sub (g, i, j) <> RatMat.sub (g, j, i) then
          E.raiseError (E.Domain, oper, "Gram/inner-product matrix must be symmetric")
        else chkSym (i, j + 1)
      val () = chkSym (0, 1)
      val (pos, _) = QuadForm.sign g
      val () =
        if pos <> r then
          E.raiseError (E.Domain, oper, "Gram/inner-product matrix must be positive definite")
        else ()
    in
      r
    end

  fun ratMatEqual (a : RatMat.t, b : RatMat.t) : bool =
    a = b

  fun evalQuadInt (g : IntMat.t, v : IntInf.int vector) : IntInf.int =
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
                  else inner (j + 1, IntInf.+ (s, IntInf.* (IntMat.sub (g, i, j), Vector.sub (v, j))))
              in
                outer (i + 1, IntInf.+ (acc, IntInf.* (vi, inner (0, zeroI))))
              end
          end
    in
      outer (0, zeroI)
    end

  fun evalQuadRat (g : RatMat.t, v : Q.t vector) : Q.t =
    let
      val n = Vector.length v
      fun outer (i, acc) =
        if i >= n then acc
        else
          let val vi = Vector.sub (v, i) in
            if Q.isZero vi then outer (i + 1, acc)
            else
              let
                fun inner (j, s) =
                  if j >= n then s
                  else inner (j + 1, Q.+ (s, Q.* (RatMat.sub (g, i, j), Vector.sub (v, j))))
              in
                outer (i + 1, Q.+ (acc, Q.* (vi, inner (0, Q.zero))))
              end
          end
    in
      outer (0, Q.zero)
    end

  fun vecMatMulInt (v : IntInf.int vector, m : IntMat.t) : IntInf.int vector =
    let
      val r = IntMat.rows m
      val c = IntMat.cols m
    in
      Vector.tabulate (c, fn j =>
        let
          fun go (i, acc) =
            if i >= r then acc
            else go (i + 1, IntInf.+ (acc, IntInf.* (Vector.sub (v, i), IntMat.sub (m, i, j))))
        in
          go (0, zeroI)
        end)
    end

  fun vecMatMulRat (v : Q.t vector, m : RatMat.t) : Q.t vector =
    let
      val r = RatMat.rows m
      val c = RatMat.cols m
    in
      Vector.tabulate (c, fn j =>
        let
          fun go (i, acc) =
            if i >= r then acc
            else go (i + 1, Q.+ (acc, Q.* (Vector.sub (v, i), RatMat.sub (m, i, j))))
        in
          go (0, Q.zero)
        end)
    end

  fun cmpIntVec (a : IntInf.int vector, b : IntInf.int vector) : order =
    let
      val n = Vector.length a
      val m = Vector.length b
    in
      case Int.compare (n, m) of
        EQUAL =>
          let
            fun go i =
              if i >= n then EQUAL
              else
                case IntInf.compare (Vector.sub (a, i), Vector.sub (b, i)) of
                  EQUAL => go (i + 1)
                | ord => ord
          in
            go 0
          end
      | ord => ord
    end

  fun cmpRatVec (a : Q.t vector, b : Q.t vector) : order =
    let
      val n = Vector.length a
      val m = Vector.length b
    in
      case Int.compare (n, m) of
        EQUAL =>
          let
            fun go i =
              if i >= n then EQUAL
              else
                case Q.compare (Vector.sub (a, i), Vector.sub (b, i)) of
                  EQUAL => go (i + 1)
                | ord => ord
          in
            go 0
          end
      | ord => ord
    end

  fun isPositiveLexVec (v : IntInf.int vector) : bool =
    let
      val n = Vector.length v
      fun go i =
        if i >= n then false
        else
          let val x = Vector.sub (v, i) in
            if x = zeroI then go (i + 1)
            else IntInf.> (x, zeroI)
          end
    in
      go 0
    end

  fun negIntVec (v : IntInf.int vector) : IntInf.int vector =
    Vector.map IntInf.~ v

  (* Strip trailing zero rows from row-HNF matrix *)
  fun stripZeroRowsInt (m : IntMat.t) : IntMat.t =
    let
      val r = IntMat.rows m
      val c = IntMat.cols m
      val rows = IntMat.toRows m
      fun keep (i, acc) =
        if i >= r then List.rev acc
        else
          let val row = Vector.sub (rows, i) in
            if Vector.all (fn x => x = zeroI) row then keep (i + 1, acc)
            else keep (i + 1, row :: acc)
          end
      val kept = keep (0, [])
    in
      if List.null kept then IntMat.zero (0, c)
      else IntMat.fromRows (Vector.fromList kept)
    end

  (* ---- Construction and inspection ---- *)

  fun fromRatGram (g : RatMat.t) : t =
    let
      val n = checkRatSymPosDef ("LatticeExt.fromRatGram", g)
      val idN = RatMat.identity n
    in
      {rank = n, degree = n, basis = idN, inner = g, gram = g}
    end

  fun fromGram (g : IntMat.t) : t =
    fromRatGram (RatMat.fromIntMat g)

  fun fromBasisWithInner (basis : RatMat.t, inner : RatMat.t) : t =
    let
      val r = RatMat.rows basis
      val d = RatMat.cols basis
      val dIn = checkRatSymPosDef ("LatticeExt.fromBasisWithInner", inner)
      val () =
        if d <> dIn then
          E.raiseError (E.DimensionMismatch, "LatticeExt.fromBasisWithInner",
            "basis column count must equal inner-product dimension")
        else ()
      val () =
        if RatMat.rank basis <> r then
          E.raiseError (E.Singular, "LatticeExt.fromBasisWithInner",
            "basis rows must be linearly independent")
        else ()
      val gram =
        if r = 0 then RatMat.identity 0
        else RatMat.mul (RatMat.mul (basis, inner), RatMat.transpose basis)
    in
      {rank = r, degree = d, basis = basis, inner = inner, gram = gram}
    end

  fun fromBasis (basis : RatMat.t) : t =
    fromBasisWithInner (basis, RatMat.identity (RatMat.cols basis))

  fun rank (l : t) : int = #rank l
  fun degree (l : t) : int = #degree l
  fun basisMatrix (l : t) : RatMat.t = #basis l
  fun innerProductMatrix (l : t) : RatMat.t = #inner l
  fun gramMatrix (l : t) : RatMat.t = #gram l

  fun isIntegral (l : t) : bool =
    let
      val g = #gram l
      val n = #rank l
      fun chk (i, j) =
        if i >= n then true
        else if j >= n then chk (i + 1, 0)
        else Q.isInt (RatMat.sub (g, i, j)) andalso chk (i, j + 1)
    in
      chk (0, 0)
    end

  fun intGramMatrix (l : t) : IntMat.t =
    if not (isIntegral l) then
      E.raiseError (E.Domain, "LatticeExt.intGramMatrix", "lattice is not integral")
    else
      let
        val g = #gram l
        val n = #rank l
      in
        IntMat.tabulate (n, n, fn (i, j) => Q.num (RatMat.sub (g, i, j)))
      end

  fun isEven (l : t) : bool =
    isIntegral l andalso
    let
      val g = #gram l
      val n = #rank l
      fun chk i =
        if i >= n then true
        else IntInf.rem (Q.num (RatMat.sub (g, i, i)), twoI) = zeroI andalso chk (i + 1)
    in
      chk 0
    end

  fun discriminant (l : t) : Q.t =
    if #rank l = 0 then Q.one
    else RatMat.det (#gram l)

  fun isUnimodular (l : t) : bool =
    isIntegral l andalso discriminant l = Q.one

  fun level (l : t) : IntInf.int =
    if not (isIntegral l) orelse #rank l = 0 then
      E.raiseError (E.Domain, "LatticeExt.level", "requires nonzero-rank integral lattice")
    else
      let
        val gInv =
          case RatMat.invOpt (#gram l) of
            SOME m => m
          | NONE => E.raiseError (E.Singular, "LatticeExt.level", "singular Gram matrix")
        val (numMat, den) = RatMat.clearDenom gInv
        val n = #rank l
        fun allDiagEven i =
          if i >= n then true
          else IntInf.rem (IntMat.sub (numMat, i, i), twoI) = zeroI andalso allDiagEven (i + 1)
      in
        if allDiagEven 0 then den
        else IntInf.* (twoI, den)
      end

  fun scale (c : Q.t, l : t) : t =
    if Q.<= (c, Q.zero) then
      E.raiseError (E.Domain, "LatticeExt.scale", "scale factor must be positive")
    else
      {rank = #rank l,
       degree = #degree l,
       basis = #basis l,
       inner = RatMat.scale (c, #inner l),
       gram = RatMat.scale (c, #gram l)}

  fun lllReduce (l : t) : t =
    if #rank l <= 1 then l
    else
      let
        val (gInt, _) = RatMat.clearDenom (#gram l)
        val delta = Q.make (IntInf.fromInt 99, IntInf.fromInt 100)
        val tMat = Lattice.lllGram {delta = delta} gInt
        val tRat = RatMat.fromIntMat tMat
        val bNew = RatMat.mul (tRat, #basis l)
        val gNew = RatMat.mul (RatMat.mul (tRat, #gram l), RatMat.transpose tRat)
      in
        {rank = #rank l, degree = #degree l, basis = bNew, inner = #inner l, gram = gNew}
      end

  (* ---- Standard, root, and exceptional lattices ---- *)

  fun standardLattice (n : int) : t =
    if n < 0 then
      E.raiseError (E.Domain, "LatticeExt.standardLattice", "rank must be >= 0")
    else
      let val idN = RatMat.identity n in
        {rank = n, degree = n, basis = idN, inner = idN, gram = idN}
      end

  fun rootLattice (rt : root_type) : t =
    case rt of
      RootA n =>
        if n < 1 then
          E.raiseError (E.Domain, "LatticeExt.rootLattice", "A_n requires n >= 1")
        else
          let
            val basis = RatMat.fromRows (Vector.tabulate (n, fn i =>
              Vector.tabulate (n + 1, fn j =>
                if j = i then Q.one
                else if j = i + 1 then Q.fromInt ~1
                else Q.zero)))
          in
            fromBasis basis
          end
    | RootD n =>
        if n < 3 then
          E.raiseError (E.Domain, "LatticeExt.rootLattice", "D_n requires n >= 3")
        else
          let
            val basis = RatMat.fromRows (Vector.tabulate (n, fn i =>
              Vector.tabulate (n, fn j =>
                if i < n - 1 then
                  (if j = i then Q.one else if j = i + 1 then Q.fromInt ~1 else Q.zero)
                else
                  (if j = n - 2 orelse j = n - 1 then Q.one else Q.zero))))
          in
            fromBasis basis
          end
    | RootE8 =>
        let
          val negHalf = Q.make (IntInf.fromInt ~1, twoI)
          val rows = Vector.tabulate (8, fn i =>
            if i < 6 then
              Vector.tabulate (8, fn j =>
                if j = i then Q.one else if j = i + 1 then Q.fromInt ~1 else Q.zero)
            else if i = 6 then
              Vector.tabulate (8, fn j =>
                if j = 5 orelse j = 6 then Q.one else Q.zero)
            else
              Vector.tabulate (8, fn _ => negHalf))
        in
          fromBasis (RatMat.fromRows rows)
        end
    | RootE7 =>
        let
          val negHalf = Q.make (IntInf.fromInt ~1, twoI)
          val rows = Vector.tabulate (7, fn i =>
            if i < 5 then
              Vector.tabulate (8, fn j =>
                if j = i + 1 then Q.one else if j = i + 2 then Q.fromInt ~1 else Q.zero)
            else if i = 5 then
              Vector.tabulate (8, fn j =>
                if j = 5 orelse j = 6 then Q.one else Q.zero)
            else
              Vector.tabulate (8, fn _ => negHalf))
        in
          fromBasis (RatMat.fromRows rows)
        end
    | RootE6 =>
        let
          val negHalf = Q.make (IntInf.fromInt ~1, twoI)
          val rows = Vector.tabulate (6, fn i =>
            if i < 4 then
              Vector.tabulate (8, fn j =>
                if j = i + 2 then Q.one else if j = i + 3 then Q.fromInt ~1 else Q.zero)
            else if i = 4 then
              Vector.tabulate (8, fn j =>
                if j = 5 orelse j = 6 then Q.one else Q.zero)
            else
              Vector.tabulate (8, fn _ => negHalf))
        in
          fromBasis (RatMat.fromRows rows)
        end

  (* Extended binary Golay [24, 12, 8] generator matrix -> Leech lattice Lambda_24 *)
  fun leechLattice () : t =
    let
      val eleven = IntInf.fromInt 11
      fun golayEntry (i : int, j : int) : IntInf.int =
        if j < 12 then
          (if i = j then oneI else zeroI)
        else
          let val c = j - 12 in
            if i = 0 andalso c = 0 then zeroI
            else if i = 0 orelse c = 0 then oneI
            else
              let val d = (c - i) mod 11 in
                if d = 0 orelse ArithFn.kronecker (IntInf.fromInt d, eleven) = 1 then oneI
                else zeroI
              end
          end
      val negThree = IntInf.fromInt ~3
      val negFour = IntInf.fromInt ~4
      val genRows = Vector.tabulate (37, fn r =>
        if r < 12 then
          Vector.tabulate (24, fn j => IntInf.* (twoI, golayEntry (r, j)))
        else if r < 35 then
          let val idx = r - 11 in
            Vector.tabulate (24, fn j =>
              if j = 0 then negFour else if j = idx then fourI else zeroI)
          end
        else if r = 35 then
          Vector.tabulate (24, fn j => if j = 0 then negThree else oneI)
        else
          Vector.tabulate (24, fn j => if j = 0 then eightI else zeroI))
      val hBasis = stripZeroRowsInt (IntMat.hnf (IntMat.fromRows genRows))
      val inner = RatMat.scale (Q.make (oneI, eightI), RatMat.identity 24)
    in
      lllReduce (fromBasisWithInner (RatMat.fromIntMat hBasis, inner))
    end

  (* Coxeter-Todd K_12 from Eisenstein congruence in Z[w]^6 with inner product (1/3)*A_2^6 *)
  fun coxeterToddK12 () : t =
    let
      val negOne = IntInf.fromInt ~1
      val negTwo = IntInf.fromInt ~2
      val genRows = Vector.tabulate (14, fn r =>
        if r = 0 then
          Vector.tabulate (12, fn j => if j mod 2 = 0 then oneI else zeroI)
        else if r = 1 then
          Vector.tabulate (12, fn j => if j mod 2 = 1 then oneI else zeroI)
        else if r < 7 then
          let val k = r - 1 in
            Vector.tabulate (12, fn j =>
              if j = 0 then negOne
              else if j = 1 then oneI
              else if j = 2 * k then oneI
              else if j = 2 * k + 1 then negOne
              else zeroI)
          end
        else if r < 12 then
          let val k = r - 6 in
            Vector.tabulate (12, fn j =>
              if j = 0 then negOne
              else if j = 1 then negTwo
              else if j = 2 * k then oneI
              else if j = 2 * k + 1 then twoI
              else zeroI)
          end
        else if r = 12 then
          Vector.tabulate (12, fn j => if j = 0 then threeI else zeroI)
        else
          Vector.tabulate (12, fn j => if j = 1 then threeI else zeroI))
      val hBasis = stripZeroRowsInt (IntMat.hnf (IntMat.fromRows genRows))
      val gramA2_6 =
        IntMat.tabulate (12, 12, fn (i, j) =>
          if (i div 2) <> (j div 2) then zeroI
          else if i = j then twoI
          else negOne)
      val inner = RatMat.scale (Q.make (oneI, threeI), RatMat.fromIntMat gramA2_6)
    in
      lllReduce (fromBasisWithInner (RatMat.fromIntMat hBasis, inner))
    end

  (* Barnes-Wall BW_16 from first-order Reed-Muller RM(1, 4) with inner product (1/2)*I_16 *)
  fun barnesWallBW16 () : t =
    let
      val negTwo = IntInf.fromInt ~2
      fun rmBit (row : int, col : int) : IntInf.int =
        if row = 0 then oneI
        else
          let
            val mask = Word.<< (0w1, Word.fromInt (row - 1))
          in
            if Word.andb (Word.fromInt col, mask) <> 0w0 then oneI else zeroI
          end
      val genRows = Vector.tabulate (21, fn r =>
        if r < 5 then
          Vector.tabulate (16, fn j => rmBit (r, j))
        else if r < 20 then
          let val idx = r - 4 in
            Vector.tabulate (16, fn j =>
              if j = 0 then negTwo else if j = idx then twoI else zeroI)
          end
        else
          Vector.tabulate (16, fn j => if j = 0 then fourI else zeroI))
      val hBasis = stripZeroRowsInt (IntMat.hnf (IntMat.fromRows genRows))
      val inner = RatMat.scale (Q.make (oneI, twoI), RatMat.identity 16)
    in
      lllReduce (fromBasisWithInner (RatMat.fromIntMat hBasis, inner))
    end

  (* ---- Sublattices, duals, overlays, direct sums, tensor products, index ---- *)

  fun sublattice (l : t, coords : IntMat.t) : t =
    let
      val r = #rank l
    in
      if IntMat.cols coords <> r then
        E.raiseError (E.DimensionMismatch, "LatticeExt.sublattice",
          "coordinate matrix column count must equal lattice rank")
      else
        let
          val h = stripZeroRowsInt (IntMat.hnf coords)
          val k = IntMat.rows h
        in
          if k = 0 then
            {rank = 0, degree = #degree l,
             basis = RatMat.fromRows (Vector.fromList []),
             inner = #inner l, gram = RatMat.identity 0}
          else
            let
              val hRat = RatMat.fromIntMat h
              val bNew = RatMat.mul (hRat, #basis l)
              val gNew = RatMat.mul (RatMat.mul (hRat, #gram l), RatMat.transpose hRat)
            in
              {rank = k, degree = #degree l, basis = bNew, inner = #inner l, gram = gNew}
            end
        end
    end

  fun evenSublattice (l : t) : t =
    if not (isIntegral l) then
      E.raiseError (E.Domain, "LatticeExt.evenSublattice", "lattice must be integral")
    else if isEven l then l
    else
      let
        val g = intGramMatrix l
        val n = #rank l
        fun findOddDiag i =
          if i >= n then ~1
          else if IntInf.rem (IntMat.sub (g, i, i), twoI) <> zeroI then i
          else findOddDiag (i + 1)
        val i0 = findOddDiag 0
        val coords =
          IntMat.tabulate (n, n, fn (r, c) =>
            if r = i0 then
              (if c = i0 then twoI else zeroI)
            else if IntInf.rem (IntMat.sub (g, r, r), twoI) <> zeroI then
              (if c = r orelse c = i0 then oneI else zeroI)
            else
              (if c = r then oneI else zeroI))
      in
        sublattice (l, coords)
      end

  fun dualLattice (l : t) : t =
    let
      val r = #rank l
    in
      if r = 0 then l
      else
        let
          val gInv =
            case RatMat.invOpt (#gram l) of
              SOME m => m
            | NONE => E.raiseError (E.Singular, "LatticeExt.dualLattice", "Gram matrix is singular")
          val bDual = RatMat.mul (gInv, #basis l)
        in
          {rank = r, degree = #degree l, basis = bDual, inner = #inner l, gram = gInv}
        end
    end

  fun overlayLattice (l : t, glueVecs : Q.t vector list) : t =
    let
      val r = #rank l
      val () =
        List.app (fn v =>
          if Vector.length v <> r then
            E.raiseError (E.DimensionMismatch, "LatticeExt.overlayLattice",
              "glue vector length must equal lattice rank")
          else ()) glueVecs
    in
      if r = 0 orelse List.null glueVecs then l
      else
        let
          val idRows = List.tabulate (r, fn i =>
            Vector.tabulate (r, fn j => if i = j then Q.one else Q.zero))
          val combined = RatMat.fromRows (Vector.fromList (idRows @ glueVecs))
          val (numMat, den) = RatMat.clearDenom combined
          val h = stripZeroRowsInt (IntMat.hnf numMat)
          val pRat = RatMat.scale (Q.make (oneI, den), RatMat.fromIntMat h)
          val bNew = RatMat.mul (pRat, #basis l)
          val gNew = RatMat.mul (RatMat.mul (pRat, #gram l), RatMat.transpose pRat)
        in
          {rank = r, degree = #degree l, basis = bNew, inner = #inner l, gram = gNew}
        end
    end

  fun directSumList (ls : t list) : t =
    case ls of
      [] => standardLattice 0
    | [l] => l
    | _ =>
        let
          val totR = List.foldl (fn (l, acc) => acc + #rank l) 0 ls
          val totD = List.foldl (fn (l, acc) => acc + #degree l) 0 ls
          val nonEmptyB = List.filter (fn l => #rank l > 0) ls
          val basis =
            if totR = 0 then RatMat.fromRows (Vector.fromList [])
            else RatMat.directSum (List.map #basis ls)
          val inner = RatMat.directSum (List.map #inner ls)
          val gram =
            if totR = 0 then RatMat.identity 0
            else RatMat.directSum (List.map #gram nonEmptyB)
        in
          {rank = totR, degree = totD, basis = basis, inner = inner, gram = gram}
        end

  fun directSum (l1 : t, l2 : t) : t =
    directSumList [l1, l2]

  fun tensorProduct (l1 : t, l2 : t) : t =
    let
      val r = #rank l1 * #rank l2
      val d = #degree l1 * #degree l2
      val inner = RatMat.kronecker (#inner l1, #inner l2)
      val basis =
        if r = 0 then RatMat.fromRows (Vector.fromList [])
        else RatMat.kronecker (#basis l1, #basis l2)
      val gram =
        if r = 0 then RatMat.identity 0
        else RatMat.kronecker (#gram l1, #gram l2)
    in
      {rank = r, degree = d, basis = basis, inner = inner, gram = gram}
    end

  fun index (superL : t, subL : t) : IntInf.int =
    let
      val r1 = #rank superL
      val r2 = #rank subL
    in
      if r1 <> r2 then
        E.raiseError (E.DimensionMismatch, "LatticeExt.index", "lattices must have equal rank")
      else if #degree superL <> #degree subL orelse not (ratMatEqual (#inner superL, #inner subL)) then
        E.raiseError (E.Domain, "LatticeExt.index", "lattices must share ambient space and inner product")
      else if r1 = 0 then oneI
      else
        case RatMat.inverseImage (#basis superL, #basis subL) of
          NONE =>
            E.raiseError (E.Domain, "LatticeExt.index", "second lattice does not lie in the span of the first")
        | SOME x =>
            let
              val (numMat, den) = RatMat.clearDenom x
            in
              if den <> oneI then
                E.raiseError (E.Domain, "LatticeExt.index", "second lattice is not a sublattice of the first")
              else
                IntInf.abs (IntMat.det numMat)
            end
    end

  (* ---- Exact Voronoi cell (coset CVP + exact Double Description) ---- *)

  local
    (* Exact rational LDL^T Cholesky of positive-definite integer Gram matrix G:
       v * G * v^T = sum_{k=0}^{n-1} d[k] * (v[k] + sum_{i=k+1}^{n-1} L[i, k] * v[i])^2 *)
    fun exactCholeskyLDL (g : IntMat.t) : Q.t vector * Q.t vector vector =
      let
        val n = IntMat.rows g
        val dArr = Array.array (n, Q.zero)
        val lArr = Array.tabulate (n, fn i =>
          Array.tabulate (n, fn j => if i = j then Q.one else Q.zero))
        fun loopK k =
          if k >= n then ()
          else
            let
              fun sumD (r, acc) =
                if r >= k then acc
                else
                  let val lkr = Array.sub (Array.sub (lArr, k), r) in
                    sumD (r + 1, Q.+ (acc, Q.* (Q.* (lkr, lkr), Array.sub (dArr, r))))
                  end
              val dk = Q.- (Q.fromIntInf (IntMat.sub (g, k, k)), sumD (0, Q.zero))
              val () = Array.update (dArr, k, dk)
              fun loopI i =
                if i >= n then ()
                else
                  let
                    fun sumL (r, acc) =
                      if r >= k then acc
                      else
                        sumL (r + 1, Q.+ (acc, Q.* (Q.* (Array.sub (Array.sub (lArr, i), r),
                                                         Array.sub (Array.sub (lArr, k), r)),
                                                    Array.sub (dArr, r))))
                    val lik = Q./ (Q.- (Q.fromIntInf (IntMat.sub (g, i, k)), sumL (0, Q.zero)), dk)
                  in
                    Array.update (Array.sub (lArr, i), k, lik);
                    loopI (i + 1)
                  end
            in
              loopI (k + 1);
              loopK (k + 1)
            end
        val () = loopK 0
      in
        (Array.vector dArr, Vector.tabulate (n, fn i => Array.vector (Array.sub (lArr, i))))
      end

    (* Exact rational upper bound on sqrt(q) for q >= 0 *)
    fun ratSqrtUpper (q : Q.t) : Q.t =
      if Q.<= (q, Q.zero) then Q.zero
      else
        let
          val num = Q.num q
          val den = Q.den q
          val (s, rem) = MathBits.sqrtInt (IntInf.* (num, den))
          val sCeil = if rem = zeroI then s else IntInf.+ (s, oneI)
        in
          Q.make (sCeil, den)
        end

    (* Nearest integer x with x == parity (mod 2) to rational target r *)
    fun nearestWithParity (r : Q.t, parity : int) : IntInf.int =
      let
        val pInf = IntInf.fromInt parity
        val k = Q.round (Q./ (Q.- (r, Q.fromIntInf pInf), Q.fromInt 2))
      in
        IntInf.+ (IntInf.* (twoI, k), pInf)
      end

    (* All shortest vectors in coset c + 2*Z^n (returning at most 4 vectors and exact count) *)
    fun shortestInCoset (g : IntMat.t, dVec : Q.t vector, lMat : Q.t vector vector, cBits : int vector)
        : IntInf.int * IntInf.int vector list * int =
      let
        val n = Vector.length cBits
        (* Babai nearest-plane initial vector in c + 2*Z^n *)
        val babaiArr = Array.array (n, zeroI)
        fun fillBabai k =
          if k < 0 then ()
          else
            let
              fun sumS (i, acc) =
                if i >= n then acc
                else sumS (i + 1, Q.+ (acc, Q.* (Vector.sub (Vector.sub (lMat, i), k),
                                                 Q.fromIntInf (Array.sub (babaiArr, i)))))
              val sk = sumS (k + 1, Q.zero)
              val vk = nearestWithParity (Q.~ sk, Vector.sub (cBits, k))
            in
              Array.update (babaiArr, k, vk);
              fillBabai (k - 1)
            end
        val () = fillBabai (n - 1)
        val initVec = Array.vector babaiArr
        val initNorm = evalQuadInt (g, initVec)

        (* Pure functional DFS state: (bestNorm, bestVecs, count) *)
        fun search (k : int, curVec : IntInf.int list, usedNorm : Q.t,
                    state as (bestNorm, bestVecs, count)) =
          if k < 0 then
            let
              val v = Vector.fromList curVec
              val norm = evalQuadInt (g, v)
            in
              if IntInf.< (norm, bestNorm) then (norm, [v], 1)
              else if norm = bestNorm then
                (bestNorm, if count < 4 then v :: bestVecs else bestVecs, count + 1)
              else state
            end
          else
            let
              val rem = Q.- (Q.fromIntInf bestNorm, usedNorm)
            in
              if Q.< (rem, Q.zero) then state
              else
                let
                  val dk = Vector.sub (dVec, k)
                  (* curVec holds [v_{k+1}, v_{k+2}, ..., v_{n-1}] *)
                  fun sumS (_, [], acc) = acc
                    | sumS (i, vi :: rest, acc) =
                        sumS (i + 1, rest,
                              if vi = zeroI then acc
                              else Q.+ (acc, Q.* (Vector.sub (Vector.sub (lMat, i), k), Q.fromIntInf vi)))
                  val sk = sumS (k + 1, curVec, Q.zero)
                  val rad = ratSqrtUpper (Q./ (rem, dk))
                  val lo = Q.ceil (Q.- (Q.~ sk, rad))
                  val hi = Q.floor (Q.+ (Q.~ sk, rad))
                  val par = IntInf.fromInt (Vector.sub (cBits, k))
                  val loAligned =
                    if IntInf.mod (lo, twoI) = par then lo else IntInf.+ (lo, oneI)
                  val hiAligned =
                    if IntInf.mod (hi, twoI) = par then hi else IntInf.- (hi, oneI)
                in
                  if IntInf.> (loAligned, hiAligned) then state
                  else
                    let
                      val center = nearestWithParity (Q.~ sk, Vector.sub (cBits, k))
                      val c0 =
                        if IntInf.< (center, loAligned) then loAligned
                        else if IntInf.> (center, hiAligned) then hiAligned
                        else center
                      fun tryVal (vk : IntInf.int, st as (bn, _, _)) =
                        let
                          val diff = Q.+ (Q.fromIntInf vk, sk)
                          val term = Q.* (dk, Q.* (diff, diff))
                          val nextUsed = Q.+ (usedNorm, term)
                        in
                          if Q.> (nextUsed, Q.fromIntInf bn) then st
                          else search (k - 1, vk :: curVec, nextUsed, st)
                        end
                      fun zigzag (step : IntInf.int, st) =
                        let
                          val hiC = IntInf.+ (c0, step)
                          val loC = IntInf.- (c0, step)
                          val hasHi = IntInf.<= (hiC, hiAligned)
                          val hasLo = IntInf.>= (loC, loAligned)
                        in
                          if not hasHi andalso not hasLo then st
                          else
                            let
                              val st1 = if hasHi then tryVal (hiC, st) else st
                              val st2 = if hasLo then tryVal (loC, st1) else st1
                            in
                              zigzag (IntInf.+ (step, twoI), st2)
                            end
                        end
                      val st0 = tryVal (c0, state)
                    in
                      zigzag (twoI, st0)
                    end
                end
            end
      in
        search (n - 1, [], Q.zero, (initNorm, [], 0))
      end

    fun popcountInf (x : IntInf.int) : int =
      let
        fun go (n, acc) =
          if n = zeroI then acc
          else go (IntInf.andb (n, IntInf.- (n, oneI)), acc + 1)
      in
        go (x, 0)
      end

    fun dotRatVec (a : Q.t vector, b : Q.t vector) : Q.t =
      let
        val n = Vector.length a
        fun go (i, acc) =
          if i >= n then acc
          else go (i + 1, Q.+ (acc, Q.* (Vector.sub (a, i), Vector.sub (b, i))))
      in
        go (0, Q.zero)
      end

    (* Select n linearly independent indices from candidate normal rows *)
    fun selectBasisIndices (normals : Q.t vector vector, n : int) : int list * int list =
      let
        val k = Vector.length normals
        fun go (i, chosen, chosenRows, rest) =
          if i >= k then (List.rev chosen, List.rev rest)
          else if List.length chosen = n then (List.rev chosen, List.rev rest @ List.tabulate (k - i, fn d => i + d))
          else
            let
              val cand = Vector.sub (normals, i)
              val testMat = RatMat.fromRows (Vector.fromList (cand :: chosenRows))
            in
              if RatMat.rank testMat = List.length chosen + 1 then
                go (i + 1, i :: chosen, cand :: chosenRows, rest)
              else
                go (i + 1, chosen, chosenRows, i :: rest)
            end
      in
        go (0, [], [], [])
      end

    fun sortUniqueRatVecs (xs : Q.t vector list) : Q.t vector list =
      let
        fun merge ([], ys) = ys
          | merge (xs, []) = xs
          | merge (x :: xs', y :: ys') =
              (case cmpRatVec (x, y) of
                 LESS => x :: merge (xs', y :: ys')
               | GREATER => y :: merge (x :: xs', ys')
               | EQUAL => x :: merge (xs', ys'))
        fun msort [] = []
          | msort [x] = [x]
          | msort ys =
              let
                fun split ([], a, b) = (a, b)
                  | split ([x], a, b) = (x :: a, b)
                  | split (x :: y :: rest, a, b) = split (rest, x :: a, y :: b)
                val (l, r) = split (ys, [], [])
              in
                merge (msort l, msort r)
              end
      in
        msort xs
      end

    (* Double Description vertex enumeration for centrally symmetric Voronoi polytope *)
    fun enumerateVoronoiVertices (g : IntMat.t, posRelevant : IntInf.int vector list) : Q.t vector list =
      let
        val n = IntMat.rows g
        val halfQ = Q.make (oneI, twoI)
        val gRat = RatMat.fromIntMat g
        val pairs =
          Vector.fromList (List.map (fn v =>
            let
              val vRat = Vector.map Q.fromIntInf v
              val normal = vecMatMulRat (vRat, gRat)
              val rhs = Q.* (halfQ, Q.fromIntInf (evalQuadInt (g, v)))
            in
              (normal, rhs)
            end) posRelevant)
        val normals = Vector.map #1 pairs
        val (baseIdxs, extraIdxs) = selectBasisIndices (normals, n)
        val () =
          if List.length baseIdxs <> n then
            E.raiseError (E.Singular, "LatticeExt.voronoiCell", "relevant vectors failed to span lattice")
          else ()
        val orderedPairs = Vector.fromList (List.map (fn idx => Vector.sub (pairs, idx)) (baseIdxs @ extraIdxs))
        val a0 = RatMat.fromRows (Vector.tabulate (n, fn i => #1 (Vector.sub (orderedPairs, i))))
        val a0InvT =
          case RatMat.invOpt a0 of
            SOME invM => RatMat.transpose invM
          | NONE => E.raiseError (E.Singular, "LatticeExt.voronoiCell", "singular basis facet matrix")
        val numInit = IntInf.toInt (IntInf.<< (oneI, Word.fromInt n))
        (* Initial 2^n vertices of bounding parallelotope; half-space indices 2*i (+), 2*i+1 (-) *)
        val initVerts : (Q.t vector * IntInf.int) list =
          List.tabulate (numInit, fn mask =>
            let
              val wMask = Word.fromInt mask
              val rVec = Vector.tabulate (n, fn i =>
                let val bi = #2 (Vector.sub (orderedPairs, i)) in
                  if Word.andb (wMask, Word.<< (0w1, Word.fromInt i)) = 0w0 then bi else Q.~ bi
                end)
              val u = vecMatMulRat (rVec, a0InvT)
              val zMask =
                let
                  fun mkZ (i, acc) =
                    if i >= n then acc
                    else
                      let
                        val hBit =
                          if Word.andb (wMask, Word.<< (0w1, Word.fromInt i)) = 0w0 then 2 * i
                          else 2 * i + 1
                      in
                        mkZ (i + 1, IntInf.orb (acc, IntInf.<< (oneI, Word.fromInt hBit)))
                      end
                in
                  mkZ (0, zeroI)
                end
            in
              (u, zMask)
            end)

        val maxVerts = 2000
        (* Cut polytope by a single half-space hIdx: x * normal <= rhs *)
        fun cutHalfSpace (verts : (Q.t vector * IntInf.int) list, normal : Q.t vector, rhs : Q.t, hIdx : int)
            : (Q.t vector * IntInf.int) list =
          let
            val hBit = IntInf.<< (oneI, Word.fromInt hIdx)
            val tagged =
              Vector.fromList (List.map (fn (u, z) =>
                let val slack = Q.- (rhs, dotRatVec (u, normal)) in
                  (u, z, slack)
                end) verts)
            val totalV = Vector.length tagged
            fun part (i, pos, zero, neg) =
              if i >= totalV then (List.rev pos, List.rev zero, List.rev neg)
              else
                let
                  val (u, z, s) = Vector.sub (tagged, i)
                  val sg = Q.sign s
                in
                  if sg > 0 then part (i + 1, (i, u, z, s) :: pos, zero, neg)
                  else if sg = 0 then part (i + 1, pos, (u, IntInf.orb (z, hBit)) :: zero, neg)
                  else part (i + 1, pos, zero, (i, u, z, s) :: neg)
                end
            val (vPos, vZero, vNeg) = part (0, [], [], [])
          in
            if List.null vNeg then
              List.map (fn (_, u, z, _) => (u, z)) vPos @ vZero
            else
              let
                fun isAdjacent (i1 : int, z1 : IntInf.int, i2 : int, z2 : IntInf.int) : bool =
                  let
                    val common = IntInf.andb (z1, z2)
                  in
                    if popcountInf common < n - 1 then false
                    else
                      let
                        fun checkOther j =
                          if j >= totalV then true
                          else if j = i1 orelse j = i2 then checkOther (j + 1)
                          else
                            let val (_, zj, _) = Vector.sub (tagged, j) in
                              if IntInf.andb (common, zj) = common then false
                              else checkOther (j + 1)
                            end
                      in
                        checkOther 0
                      end
                  end
                val newVerts =
                  List.foldl (fn ((i1, u1, z1, s1), acc1) =>
                    List.foldl (fn ((i2, u2, z2, s2), acc2) =>
                      if isAdjacent (i1, z1, i2, z2) then
                        let
                          (* s1 > 0, s2 < 0; d1 = s1, d2 = -s2, uNew = (d2*u1 + d1*u2)/(d1 + d2) *)
                          val d1 = s1
                          val d2 = Q.~ s2
                          val denom = Q.+ (d1, d2)
                          val uNew = Vector.tabulate (n, fn c =>
                            Q./ (Q.+ (Q.* (d2, Vector.sub (u1, c)), Q.* (d1, Vector.sub (u2, c))), denom))
                          val zNew = IntInf.orb (IntInf.andb (z1, z2), hBit)
                        in
                          (uNew, zNew) :: acc2
                        end
                      else acc2) acc1 vNeg) [] vPos
                val out = List.map (fn (_, u, z, _) => (u, z)) vPos @ vZero @ newVerts
              in
                if List.length out > maxVerts then
                  E.raiseError (E.Budget, "LatticeExt.voronoiCell",
                    "Voronoi polytope vertex count exceeded budget")
                else out
              end
          end

        val kPairs = Vector.length orderedPairs
        fun applyExtras (idx, verts) =
          if idx >= kPairs then verts
          else
            let
              val (norm, rhs) = Vector.sub (orderedPairs, idx)
              val v1 = cutHalfSpace (verts, norm, rhs, 2 * idx)
              val negNorm = Vector.map Q.~ norm
              val v2 = cutHalfSpace (v1, negNorm, rhs, 2 * idx + 1)
            in
              applyExtras (idx + 1, v2)
            end
        val finalVerts = applyExtras (n, initVerts)
      in
        sortUniqueRatVecs (List.map #1 finalVerts)
      end
  in
    fun voronoiCell (l : t) : voronoi_cell =
      let
        val n = #rank l
      in
        if n <= 0 then
          E.raiseError (E.Domain, "LatticeExt.voronoiCell", "Voronoi cell requires rank >= 1")
        else if n > 8 then
          E.raiseError (E.Budget, "LatticeExt.voronoiCell",
            "exact Voronoi cell enumeration is budgeted to rank <= 8")
        else
          let
            val (gInt, _) = RatMat.clearDenom (#gram l)
            val delta = Q.make (IntInf.fromInt 99, IntInf.fromInt 100)
            val tMat = Lattice.lllGram {delta = delta} gInt
            val gRed = IntMat.mul (IntMat.mul (tMat, gInt), IntMat.transpose tMat)
            val (dVec, lMat) = exactCholeskyLDL gRed
            val totalCosets = IntInf.toInt (IntInf.<< (oneI, Word.fromInt n)) - 1
            fun scanCosets (mask, posAcc) =
              if mask > totalCosets then List.rev posAcc
              else
                let
                  val w = Word.fromInt mask
                  val cBits = Vector.tabulate (n, fn i =>
                    if Word.andb (w, Word.<< (0w1, Word.fromInt i)) <> 0w0 then 1 else 0)
                  val (_, vecs, cnt) = shortestInCoset (gRed, dVec, lMat, cBits)
                in
                  if cnt = 2 then
                    let
                      val v0 = hd vecs
                      val vPos = if isPositiveLexVec v0 then v0 else negIntVec v0
                    in
                      scanCosets (mask + 1, vPos :: posAcc)
                    end
                  else scanCosets (mask + 1, posAcc)
                end
            val posRelRed = scanCosets (1, [])
            val vertsRed = enumerateVoronoiVertices (gRed, posRelRed)
            val tRat = RatMat.fromIntMat tMat
            val relOrig =
              List.concat (List.map (fn v =>
                let val vo = vecMatMulInt (v, tMat) in
                  [vo, negIntVec vo]
                end) posRelRed)
            val vertsOrig = List.map (fn u => vecMatMulRat (u, tRat)) vertsRed
            val gOrig = #gram l
            val maxNormSq =
              List.foldl (fn (u, mx) =>
                let val nv = evalQuadRat (gOrig, u) in
                  if Q.> (nv, mx) then nv else mx
                end) Q.zero vertsOrig
          in
            {relevantVectors = relOrig, vertices = vertsOrig, coveringRadiusSq = maxNormSq}
          end
      end
  end

  (* ---- Conway-Sloane local Jordan decomposition, canonical genus, and exact mass ---- *)

  local
    fun ratValP (r : Q.t, p : IntInf.int) : int =
      let
        val (vn, _) = Option.valOf (MathBits.valuation (Q.num r, p))
        val (vd, _) = Option.valOf (MathBits.valuation (Q.den r, p))
      in
        vn - vd
      end

    fun ratMod8 (r : Q.t) : int =
      IntInf.toInt (IntInf.mod (IntInf.* (Q.num r, Q.den r), eightI))

    fun ratLegendre (r : Q.t, p : IntInf.int) : int =
      ArithFn.kronecker (IntInf.* (Q.num r, Q.den r), p)

    fun sign2FromDet8 (d8 : int) : int =
      if d8 = 1 orelse d8 = 7 then 1 else ~1

    (* Sort and merge blocks by scale *)
    fun sortBlocksByScale (xs : jordan_block list) : jordan_block list =
      let
        fun ins (b : jordan_block, []) = [b]
          | ins (b, y :: ys) =
              if #scale b < #scale y then b :: y :: ys
              else y :: ins (b, ys)
      in
        List.foldl ins [] xs
      end

    (* Exact odd-prime p-adic Jordan decomposition over Z_(p) *)
    fun jordanOddGram (g : IntMat.t, p : IntInf.int) : jordan_block list =
      let
        val n0 = IntMat.rows g
        val m0 = Vector.tabulate (n0, fn i =>
          Vector.tabulate (n0, fn j => Q.fromIntInf (IntMat.sub (g, i, j))))
        fun addUnit (q : int, eps : int, acc : (int * int * int) list) : (int * int * int) list =
          case acc of
            [] => [(q, 1, eps)]
          | (q0, d0, e0) :: rest =>
              if q0 = q then (q0, d0 + 1, e0 * eps) :: rest
              else (q0, d0, e0) :: addUnit (q, eps, rest)

        fun loop (m : Q.t vector vector, acc : (int * int * int) list) : (int * int * int) list =
          let val n = Vector.length m in
            if n = 0 then acc
            else
              let
                fun findMin (i, j, bestOpt) =
                  if i >= n then Option.valOf bestOpt
                  else if j >= n then findMin (i + 1, i + 1, bestOpt)
                  else
                    let val x = Vector.sub (Vector.sub (m, i), j) in
                      if Q.isZero x then findMin (i, j + 1, bestOpt)
                      else
                        let val v = ratValP (x, p) in
                          case bestOpt of
                            NONE => findMin (i, j + 1, SOME (v, i, j))
                          | SOME (bv, _, _) =>
                              if v < bv then findMin (i, j + 1, SOME (v, i, j))
                              else findMin (i, j + 1, bestOpt)
                        end
                    end
                val (q, bi, bj) = findMin (0, 0, NONE)
                val pQ = powRat (Q.fromIntInf p, q)
                val pNegQ = Q.inv pQ
                val a0 = Vector.map (Vector.map (fn x => Q.* (x, pNegQ))) m
                fun findDiagUnit i =
                  if i >= n then NONE
                  else
                    let val x = Vector.sub (Vector.sub (a0, i), i) in
                      if not (Q.isZero x) andalso ratValP (x, p) = 0 then SOME i
                      else findDiagUnit (i + 1)
                    end
                val (a1, di) =
                  case findDiagUnit 0 of
                    SOME i => (a0, i)
                  | NONE =>
                      (* Shear row/col bi += row/col bj *)
                      let
                        val aSh = Vector.tabulate (n, fn i =>
                          Vector.tabulate (n, fn j =>
                            let
                              val base = Vector.sub (Vector.sub (a0, i), j)
                              val r1 = if i = bi then Q.+ (base, Vector.sub (Vector.sub (a0, bj), j)) else base
                              val r2 =
                                if j = bi then
                                  let
                                    val colAdd =
                                      if i = bi then Q.+ (Vector.sub (Vector.sub (a0, bi), bj),
                                                          Vector.sub (Vector.sub (a0, bj), bj))
                                      else Vector.sub (Vector.sub (a0, i), bj)
                                  in Q.+ (r1, colAdd) end
                                else r1
                            in r2 end))
                      in
                        (aSh, bi)
                      end
                fun idxMap k = if k = 0 then di else if k = di then 0 else k
                val a2 = Vector.tabulate (n, fn i =>
                  let val ri = Vector.sub (a1, idxMap i) in
                    Vector.tabulate (n, fn j => Vector.sub (ri, idxMap j))
                  end)
                val piv = Vector.sub (Vector.sub (a2, 0), 0)
                val eps = ratLegendre (piv, p)
                val acc' = addUnit (q, eps, acc)
              in
                if n = 1 then acc'
                else
                  let
                    val invPiv = Q.inv piv
                    val mNext = Vector.tabulate (n - 1, fn i =>
                      let
                        val ai0 = Vector.sub (Vector.sub (a2, i + 1), 0)
                        val fac = Q.* (ai0, invPiv)
                      in
                        Vector.tabulate (n - 1, fn j =>
                          let
                            val raw = Q.- (Vector.sub (Vector.sub (a2, i + 1), j + 1),
                                           Q.* (fac, Vector.sub (Vector.sub (a2, 0), j + 1)))
                          in
                            Q.* (raw, pQ)
                          end)
                      end)
                  in
                    loop (mNext, acc')
                  end
              end
          end
        val raw = loop (m0, [])
        val blocks =
          List.map (fn (q, dim, sgn) =>
            {scale = q, dim = dim, sign = sgn, isTypeII = false, detMod8 = NONE, oddity = NONE}) raw
      in
        sortBlocksByScale blocks
      end

    (* Exact 2-adic Jordan decomposition over Z_(2) *)
    fun jordan2Gram (g : IntMat.t) : jordan_block list =
      let
        val n0 = IntMat.rows g
        val m0 = Vector.tabulate (n0, fn i =>
          Vector.tabulate (n0, fn j => Q.fromIntInf (IntMat.sub (g, i, j))))
        (* acc entries: (scale, dim, isTypeII, detMod8, traceMod8) *)
        fun addBlock (q : int, dAdd : int, blkIsII : bool, d8 : int, t8Add : int,
                      acc : (int * int * bool * int * int) list) =
          case acc of
            [] => [(q, dAdd, blkIsII, d8, t8Add)]
          | (q0, dim0, ii0, dm0, tr0) :: rest =>
              if q0 = q then
                (q0, dim0 + dAdd, ii0 andalso blkIsII, (dm0 * d8) mod 8, (tr0 + t8Add) mod 8) :: rest
              else (q0, dim0, ii0, dm0, tr0) :: addBlock (q, dAdd, blkIsII, d8, t8Add, rest)

        fun loop (m : Q.t vector vector, acc : (int * int * bool * int * int) list) =
          let val n = Vector.length m in
            if n = 0 then acc
            else
              let
                fun findMin (i, j, bestOpt) =
                  if i >= n then Option.valOf bestOpt
                  else if j >= n then findMin (i + 1, i + 1, bestOpt)
                  else
                    let val x = Vector.sub (Vector.sub (m, i), j) in
                      if Q.isZero x then findMin (i, j + 1, bestOpt)
                      else
                        let val v = ratValP (x, twoI) in
                          case bestOpt of
                            NONE => findMin (i, j + 1, SOME (v, i, j))
                          | SOME (bv, _, _) =>
                              if v < bv then findMin (i, j + 1, SOME (v, i, j))
                              else findMin (i, j + 1, bestOpt)
                        end
                    end
                val (q, bi, bj) = findMin (0, 0, NONE)
                val twoQ = powRat (Q.fromInt 2, q)
                val twoNegQ = Q.inv twoQ
                val a0 = Vector.map (Vector.map (fn x => Q.* (x, twoNegQ))) m
                fun findDiagUnit i =
                  if i >= n then NONE
                  else
                    let val x = Vector.sub (Vector.sub (a0, i), i) in
                      if not (Q.isZero x) andalso ratValP (x, twoI) = 0 then SOME i
                      else findDiagUnit (i + 1)
                    end
              in
                case findDiagUnit 0 of
                  SOME di =>
                    let
                      fun idxMap k = if k = 0 then di else if k = di then 0 else k
                      val a1 = Vector.tabulate (n, fn i =>
                        let val ri = Vector.sub (a0, idxMap i) in
                          Vector.tabulate (n, fn j => Vector.sub (ri, idxMap j))
                        end)
                      val piv = Vector.sub (Vector.sub (a1, 0), 0)
                      val u8 = ratMod8 piv
                      val acc' = addBlock (q, 1, false, u8, u8, acc)
                    in
                      if n = 1 then acc'
                      else
                        let
                          val invPiv = Q.inv piv
                          val mNext = Vector.tabulate (n - 1, fn i =>
                            let
                              val fac = Q.* (Vector.sub (Vector.sub (a1, i + 1), 0), invPiv)
                            in
                              Vector.tabulate (n - 1, fn j =>
                                Q.* (Q.- (Vector.sub (Vector.sub (a1, i + 1), j + 1),
                                          Q.* (fac, Vector.sub (Vector.sub (a1, 0), j + 1))), twoQ))
                            end)
                        in
                          loop (mNext, acc')
                        end
                    end
                | NONE =>
                    (* 2x2 even unimodular block at (bi, bj) with bi < bj *)
                    let
                      val (p0, p1) = if bi < bj then (bi, bj) else (bj, bi)
                      (* Build permutation putting p0 -> 0 and p1 -> 1 *)
                      val restIdxs =
                        List.filter (fn k => k <> p0 andalso k <> p1) (List.tabulate (n, fn k => k))
                      val perm = Vector.fromList (p0 :: p1 :: restIdxs)
                      val a1 = Vector.tabulate (n, fn i =>
                        let val ri = Vector.sub (a0, Vector.sub (perm, i)) in
                          Vector.tabulate (n, fn j => Vector.sub (ri, Vector.sub (perm, j)))
                        end)
                      val aa = Vector.sub (Vector.sub (a1, 0), 0)
                      val bb = Vector.sub (Vector.sub (a1, 0), 1)
                      val cc = Vector.sub (Vector.sub (a1, 1), 1)
                      val detB = Q.- (Q.* (aa, cc), Q.* (bb, bb))
                      val d8 = ratMod8 detB
                      val acc' = addBlock (q, 2, true, d8, 0, acc)
                    in
                      if n = 2 then acc'
                      else
                        let
                          val invDet = Q.inv detB
                          val bi00 = Q.* (cc, invDet)
                          val bi01 = Q.* (Q.~ bb, invDet)
                          val bi11 = Q.* (aa, invDet)
                          val mNext = Vector.tabulate (n - 2, fn i =>
                            let
                              val c0 = Vector.sub (Vector.sub (a1, i + 2), 0)
                              val c1 = Vector.sub (Vector.sub (a1, i + 2), 1)
                              val cb0 = Q.+ (Q.* (c0, bi00), Q.* (c1, bi01))
                              val cb1 = Q.+ (Q.* (c0, bi01), Q.* (c1, bi11))
                            in
                              Vector.tabulate (n - 2, fn j =>
                                let
                                  val sub = Q.+ (Q.* (cb0, Vector.sub (Vector.sub (a1, 0), j + 2)),
                                                 Q.* (cb1, Vector.sub (Vector.sub (a1, 1), j + 2)))
                                in
                                  Q.* (Q.- (Vector.sub (Vector.sub (a1, i + 2), j + 2), sub), twoQ)
                                end)
                            end)
                        in
                          loop (mNext, acc')
                        end
                    end
              end
          end

        val raw = loop (m0, [])
        val blocks =
          List.map (fn (q, dim, isII, d8, tr8) =>
            {scale = q, dim = dim, sign = sign2FromDet8 d8, isTypeII = isII,
             detMod8 = SOME d8, oddity = if isII then NONE else SOME tr8}) raw
      in
        sortBlocksByScale blocks
      end

    (* Canonical Conway-Sloane 2-adic train/compartment sign-walking normalization *)
    fun canonicalTwoAdicTrains (blocks : jordan_block list) : two_adic_train list =
      case blocks of
        [] => []
      | _ =>
          let
            val qMin = #scale (hd blocks)
            val qMax = List.foldl (fn (b, mx) => Int.max (#scale b, mx)) qMin blocks
            fun lookup q = List.find (fn b => #scale b = q) blocks
            fun isTypeI q =
              case lookup q of
                SOME b => not (#isTypeII b)
              | NONE => false
            fun isOccupied q = Option.isSome (lookup q)
            fun getSign q =
              case lookup q of
                SOME b => #sign b
              | NONE => 1
            fun getOdd q =
              case lookup q of
                SOME b => Option.getOpt (#oddity b, 0)
              | NONE => 0

            (* Split occupied scales into maximal trains: scales q and q+1 are linked iff at least one is Type I *)
            fun buildTrains (q, curStartOpt, acc) =
              if q > qMax then
                case curStartOpt of
                  NONE => List.rev acc
                | SOME st => List.rev ((st, qMax) :: acc)
              else
                case curStartOpt of
                  NONE =>
                    if isOccupied q then buildTrains (q + 1, SOME q, acc)
                    else buildTrains (q + 1, NONE, acc)
                | SOME st =>
                    (* Link (q-1, q) holds iff isTypeI(q-1) orelse isTypeI(q); also trim trailing empty scale *)
                    if isTypeI (q - 1) orelse isTypeI q then
                      buildTrains (q + 1, SOME st, acc)
                    else
                      let
                        (* Trim any trailing empty scale from [st, q-1] *)
                        fun trimEnd e = if e >= st andalso not (isOccupied e) then trimEnd (e - 1) else e
                        val trEnd = trimEnd (q - 1)
                        val acc' = if trEnd >= st then (st, trEnd) :: acc else acc
                      in
                        if isOccupied q then buildTrains (q + 1, SOME q, acc')
                        else buildTrains (q + 1, NONE, acc')
                      end

            val trainSpans = buildTrains (qMin, NONE, [])

            fun normalizeTrain (st : int, en : int) : two_adic_train =
              let
                (* Identify compartments (maximal contiguous Type I intervals) within [st, en] *)
                fun findComps (q, cStartOpt, acc) =
                  if q > en then
                    case cStartOpt of
                      NONE => List.rev acc
                    | SOME cs => List.rev ((cs, en) :: acc)
                  else if isTypeI q then
                    case cStartOpt of
                      NONE => findComps (q + 1, SOME q, acc)
                    | SOME cs => findComps (q + 1, SOME cs, acc)
                  else
                    case cStartOpt of
                      NONE => findComps (q + 1, NONE, acc)
                    | SOME cs => findComps (q + 1, NONE, (cs, q - 1) :: acc)

                val compSpans = findComps (st, NONE, [])
                val initCompOdds =
                  List.map (fn (cs, ce) =>
                    let
                      fun sumT (q, s) = if q > ce then s mod 8 else sumT (q + 1, s + getOdd q)
                    in
                      (cs, ce, sumT (cs, 0))
                    end) compSpans

                (* Walk all minus signs from right (en) to left (st):
                   each step (q -> q-1) when carrying a minus sign adds 4 mod 8 to the unique compartment
                   containing q or q-1! *)
                fun flipComp (stepHi : int, comps : (int * int * int) list) =
                  List.map (fn (cs, ce, od) =>
                    if (stepHi >= cs andalso stepHi <= ce) orelse (stepHi - 1 >= cs andalso stepHi - 1 <= ce) then
                      (cs, ce, (od + 4) mod 8)
                    else (cs, ce, od)) comps

                fun walkLeft (q : int, carryNeg : bool, comps : (int * int * int) list) =
                  let
                    val curNeg = (getSign q = ~1) <> carryNeg
                  in
                    if q <= st then
                      (if curNeg then ~1 else 1, comps)
                    else
                      let
                        val comps' = if curNeg then flipComp (q, comps) else comps
                      in
                        walkLeft (q - 1, curNeg, comps')
                      end
                  end

                val (signProd, finalComps) = walkLeft (en, false, initCompOdds)
              in
                {startScale = st,
                 endScale = en,
                 signProd = signProd,
                 compartments =
                   List.map (fn (cs, ce, od) => {startScale = cs, endScale = ce, oddity = od}) finalComps}
              end
          in
            List.map normalizeTrain trainSpans
          end

    (* Exact rational part C of Dirichlet L(k, chi_D) = C * pi^k / sqrt(|D|) for fundamental D <> 1 with sign(D) = (-1)^k *)
    fun dirichletLRatPart (k : int, d0 : IntInf.int) : Q.t =
      if k = 1 then
        let
          val h = Qfb.classNo d0
          val w =
            if d0 = IntInf.fromInt ~3 then IntInf.fromInt 6
            else if d0 = IntInf.fromInt ~4 then fourI
            else twoI
        in
          Q.make (IntInf.* (twoI, h), w)
        end
      else
        let
          val f = IntInf.abs d0
          val cap = IntInf.fromInt (#maxIters MathBudget.default)
          val () =
            if IntInf.> (f, cap) then
              E.raiseError (E.Budget, "LatticeExt.mass",
                "Dirichlet conductor exceeds exact Bernoulli evaluation budget")
            else ()
          val fInt = IntInf.toInt f
          (* Compute power sums S_r = sum_{a=1}^{f-1} chi(a) * a^r for r = 0..k using integer arithmetic *)
          val sums = Array.array (k + 1, zeroI)
          fun loopA a =
            if a >= fInt then ()
            else
              let
                val aInf = IntInf.fromInt a
                val chi = ArithFn.kronecker (d0, aInf)
              in
                if chi <> 0 then
                  let
                    val chiInf = IntInf.fromInt chi
                    fun updR (r, pwr) =
                      if r > k then ()
                      else
                        (Array.update (sums, r, IntInf.+ (Array.sub (sums, r), IntInf.* (chiInf, pwr)));
                         updR (r + 1, IntInf.* (pwr, aInf)))
                  in
                    updR (0, oneI)
                  end
                else ();
                loopA (a + 1)
              end
          val () = loopA 1
          (* B_{k, chi} = sum_{j=0}^k C(k, j) * B_j * f^(j - 1) * S_{k - j} *)
          val kInf = IntInf.fromInt k
          fun sumJ (j, acc) =
            if j > k then acc
            else
              let
                val bj = Comb.bernFrac j
              in
                if Q.isZero bj then sumJ (j + 1, acc)
                else
                  let
                    val bin = Q.fromIntInf (Comb.binomial (kInf, j))
                    val fPow = powRat (Q.fromIntInf f, j - 1)
                    val sr = Q.fromIntInf (Array.sub (sums, k - j))
                    val term = Q.* (Q.* (bin, bj), Q.* (fPow, sr))
                  in
                    sumJ (j + 1, Q.+ (acc, term))
                  end
              end
          val bkChi = Q.abs (sumJ (0, Q.zero))
          val facK = Comb.factorial k
          val numFac = Q.fromIntInf (powInf (twoI, k - 1))
          val denFac = Q.fromIntInf (IntInf.* (facK, powInf (f, k - 1)))
        in
          Q./ (Q.* (bkChi, numFac), denFac)
        end

    fun gammaStdRat (n : int, d0 : IntInf.int) : Q.t =
      let
        val g0 = Q.fromInt (if n = 1 then 1 else 2)
        fun mulGamma (j, acc) =
          if j > n then acc
          else if j mod 2 = 0 then
            mulGamma (j + 1, Q.* (acc, Q.fromIntInf (Comb.factorial (j div 2 - 1))))
          else
            let
              val k = (j - 1) div 2
              val num = Comb.factorial (2 * k)
              val den = IntInf.* (powInf (fourI, k), Comb.factorial k)
            in
              mulGamma (j + 1, Q.* (acc, Q.make (num, den)))
            end
        val g1 = mulGamma (1, g0)
        val s = (n - 1) div 2
        fun mulZeta (i, acc) =
          if i > s then acc
          else
            let
              val b2i = Q.abs (Comb.bernFrac (2 * i))
              val factor = Q.make (powInf (twoI, 2 * i - 1), Comb.factorial (2 * i))
            in
              mulZeta (i + 1, Q.* (acc, Q.* (b2i, factor)))
            end
        val g2 = mulZeta (1, g1)
      in
        if n mod 2 = 1 then g2
        else
          let val m = n div 2 in
            if d0 = oneI then
              let
                val bm = Q.abs (Comb.bernFrac m)
                val factor = Q.make (powInf (twoI, m - 1), Comb.factorial m)
              in
                Q.* (g2, Q.* (bm, factor))
              end
            else
              Q.* (g2, dirichletLRatPart (m, d0))
          end
      end

    fun stdP (n : int, d0 : IntInf.int, p : IntInf.int) : Q.t =
      let
        val pQ = Q.fromIntInf p
        fun prodEven (i, lim, acc) =
          if i > lim then acc
          else
            let val p2i = powRat (pQ, ~ (2 * i)) in
              prodEven (i + 1, lim, Q./ (acc, Q.- (Q.one, p2i)))
            end
      in
        if n mod 2 = 1 then
          prodEven (1, (n - 1) div 2, Q.one)
        else
          let
            val m = n div 2
            val chi = ArithFn.kronecker (d0, p)
            val lFac =
              if chi = 0 then Q.one
              else Q./ (Q.one, Q.- (Q.one, Q.* (Q.fromInt chi, powRat (pQ, ~ m))))
          in
            prodEven (1, m - 1, lFac)
          end
      end

    fun m2Spec (k : int, sgn : int) : Q.t =
      if k <= 0 then Q.one
      else if k mod 2 = 1 then
        let
          val s = (k + 1) div 2
          fun prodI (i, acc) =
            if i >= s then acc
            else prodI (i + 1, Q./ (acc, Q.- (Q.one, powRat (Q.fromInt 2, ~ (2 * i)))))
        in
          prodI (1, Q.make (oneI, twoI))
        end
      else
        let
          val s = k div 2
          val base = Q./ (Q.one, Q.* (Q.fromInt 2, Q.- (Q.one, Q.* (Q.fromInt sgn, powRat (Q.fromInt 2, ~ s)))))
          fun prodI (i, acc) =
            if i >= s then acc
            else prodI (i + 1, Q./ (acc, Q.- (Q.one, powRat (Q.fromInt 2, ~ (2 * i)))))
        in
          prodI (1, base)
        end

    fun mpOddMass (g : IntMat.t, p : IntInf.int) : Q.t * int =
      let
        val blocks = jordanOddGram (g, p)
        val pQ = Q.fromIntInf p
        fun prodEven (i, lim, acc) =
          if i > lim then acc
          else prodEven (i + 1, lim, Q./ (acc, Q.- (Q.one, powRat (pQ, ~ (2 * i)))))
        val diagM =
          List.foldl (fn (b, acc) =>
            let
              val m = #dim b
              val s = m div 2
              val factor =
                if m mod 2 = 1 then
                  prodEven (1, s, Q.make (oneI, twoI))
                else
                  let
                    val neg1Leg = if IntInf.mod (p, fourI) = threeI then ~1 else 1
                    val neg1Pow = if s mod 2 = 1 then neg1Leg else 1
                    val sigma = #sign b * neg1Pow
                    val base = Q./ (Q.one, Q.* (Q.fromInt 2, Q.- (Q.one, Q.* (Q.fromInt sigma, powRat (pQ, ~ s)))))
                  in
                    prodEven (1, s - 1, base)
                  end
            in
              Q.* (acc, factor)
            end) Q.one blocks
        val bVec = Vector.fromList blocks
        val nb = Vector.length bVec
        fun sumCross (i, j, acc) =
          if i >= nb then acc
          else if j >= nb then sumCross (i + 1, i + 2, acc)
          else
            let
              val bi = Vector.sub (bVec, i)
              val bj = Vector.sub (bVec, j)
            in
              sumCross (i, j + 1, acc + (#scale bj - #scale bi) * (#dim bi) * (#dim bj))
            end
        val cross2 = sumCross (0, 1, 0)
      in
        (Q.* (diagM, powRat (pQ, cross2 div 2)), cross2 mod 2)
      end

    fun m2Mass (g : IntMat.t) : Q.t * int =
      let
        val blocks = jordan2Gram g
        val qMin = #scale (hd blocks)
        val qMax = List.foldl (fn (b, mx) => Int.max (#scale b, mx)) qMin blocks
        fun getQ q =
          case List.find (fn b => #scale b = q) blocks of
            SOME b => b
          | NONE => {scale = q, dim = 0, sign = 1, isTypeII = true, detMod8 = SOME 1, oddity = NONE}
        fun loopQ (q, mAcc, nII, nAdjI) =
          if q > qMax + 1 then (mAcc, nII, nAdjI)
          else
            let
              val cur = getQ q
              val prev = getQ (q - 1)
              val nxt = getQ (q + 1)
              val dim = #dim cur
              val bound = (not (#isTypeII prev)) orelse (not (#isTypeII nxt))
            in
              if #isTypeII cur then
                let
                  val fac = if bound then m2Spec (dim + 1, 0) else m2Spec (dim, #sign cur)
                in
                  loopQ (q + 1, Q.* (mAcc, fac), nII + dim, nAdjI)
                end
              else
                let
                  val nAdj' = if not (#isTypeII nxt) then nAdjI + 1 else nAdjI
                  val fac =
                    if bound then
                      m2Spec (2 * ((dim - 1) div 2) + 1, 0)
                    else
                      let
                        val t8 = Option.getOpt (#oddity cur, 0)
                        val oct = (t8 + (if #sign cur = ~1 then 4 else 0)) mod 8
                      in
                        if dim mod 2 = 1 then
                          let val s = (dim - 1) div 2 in
                            if oct = 1 orelse oct = 7 then m2Spec (2 * s, 1)
                            else m2Spec (2 * s, ~1)
                          end
                        else
                          if oct = 0 then m2Spec (dim - 2, 1)
                          else if oct = 4 then m2Spec (dim - 2, ~1)
                          else m2Spec (dim - 1, 0)
                      end
                in
                  loopQ (q + 1, Q.* (mAcc, fac), nII, nAdj')
                end
            end
        val (mDiag, nII, nAdjI) = loopQ (qMin - 1, Q.one, 0, 0)
        val bVec = Vector.fromList blocks
        val nb = Vector.length bVec
        fun sumCross (i, j, acc) =
          if i >= nb then acc
          else if j >= nb then sumCross (i + 1, i + 2, acc)
          else
            let
              val bi = Vector.sub (bVec, i)
              val bj = Vector.sub (bVec, j)
            in
              sumCross (i, j + 1, acc + (#scale bj - #scale bi) * (#dim bi) * (#dim bj))
            end
        val cross2 = sumCross (0, 1, 0)
        val exp2 = nAdjI - nII + (cross2 div 2)
      in
        (Q.* (mDiag, powRat (Q.fromInt 2, exp2)), cross2 mod 2)
      end

    fun massIntGram (g : IntMat.t) : Q.t =
      let
        val n = IntMat.rows g
      in
        if n <= 0 then
          E.raiseError (E.Domain, "LatticeExt.mass", "mass requires rank >= 1")
        else if n = 1 then
          Q.make (oneI, twoI)
        else
          let
            val d = IntMat.det g
            val d0 =
              if n mod 2 = 1 then oneI
              else
                let
                  val halfN = n div 2
                  val signedD = if halfN mod 2 = 1 then IntInf.~ d else d
                  val (coreD, _) = ArithFn.core signedD
                in
                  if IntInf.mod (coreD, fourI) = oneI then coreD
                  else IntInf.* (fourI, coreD)
                end
            val base = gammaStdRat (n, d0)
            val {factors, ...} = FactorInt.factorInt d
            val (oddCorr, sqrtOdd) =
              List.foldl (fn ((p, _), (cAcc, sqAcc)) =>
                if p = twoI then (cAcc, sqAcc)
                else
                  let
                    val (mp, hasSqrt) = mpOddMass (g, p)
                    val ratio = Q./ (Q.* (Q.fromInt 2, mp), stdP (n, d0, p))
                    val sqAcc' = if hasSqrt = 1 then IntInf.* (sqAcc, p) else sqAcc
                  in
                    (Q.* (cAcc, ratio), sqAcc')
                  end) (Q.one, oneI) factors
            val (m2, hasSqrt2) = m2Mass g
            val corr2 = Q./ (Q.* (Q.fromInt 2, m2), stdP (n, d0, twoI))
            val sqrtNum = if hasSqrt2 = 1 then IntInf.* (sqrtOdd, twoI) else sqrtOdd
            val sqrtFactor =
              if n mod 2 = 1 then Q.one
              else
                let
                  val ratio = Q.make (sqrtNum, IntInf.abs d0)
                  val sn = Option.valOf (MathBits.isSquare (Q.num ratio))
                  val sd = Option.valOf (MathBits.isSquare (Q.den ratio))
                in
                  Q.make (sn, sd)
                end
          in
            Q.* (Q.* (Q.* (base, oddCorr), corr2), sqrtFactor)
          end
      end
  in
    fun localJordan (l : t, p : IntInf.int) : local_jordan =
      if not (isIntegral l) then
        E.raiseError (E.Domain, "LatticeExt.localJordan", "lattice must be integral")
      else if IntInf.< (p, twoI) orelse not (Prime.isPrime p) then
        E.raiseError (E.Domain, "LatticeExt.localJordan", "p must be prime")
      else
        let val g = intGramMatrix l in
          if p = twoI then {prime = twoI, blocks = jordan2Gram g}
          else {prime = p, blocks = jordanOddGram (g, p)}
        end

    fun genusSymbol (l : t) : genus_symbol =
      if not (isIntegral l) then
        E.raiseError (E.Domain, "LatticeExt.genusSymbol", "lattice must be integral")
      else
        let
          val g = intGramMatrix l
          val n = #rank l
          val d = if n = 0 then oneI else IntMat.det g
          val twoBlocks = if n = 0 then [] else jordan2Gram g
          val trains = canonicalTwoAdicTrains twoBlocks
          val oddPs =
            if IntInf.<= (d, oneI) then []
            else List.filter (fn p => p <> twoI) (List.map #1 (#factors (FactorInt.factorInt d)))
          val oddSyms = List.map (fn p => {prime = p, blocks = jordanOddGram (g, p)}) oddPs
        in
          {rank = n,
           discriminant = d,
           inertia = (n, 0),
           isEven = isEven l,
           twoAdicBlocks = twoBlocks,
           twoAdicTrains = trains,
           oddSymbols = oddSyms}
        end

    fun isSameGenus (l1 : t, l2 : t) : bool =
      let
        val s1 = genusSymbol l1
        val s2 = genusSymbol l2
        fun sameTwoShape (bs1 : jordan_block list, bs2 : jordan_block list) : bool =
          List.length bs1 = List.length bs2 andalso
          ListPair.all (fn (a, b) =>
            #scale a = #scale b andalso #dim a = #dim b andalso #isTypeII a = #isTypeII b) (bs1, bs2)
      in
        #rank s1 = #rank s2 andalso
        #discriminant s1 = #discriminant s2 andalso
        #inertia s1 = #inertia s2 andalso
        #isEven s1 = #isEven s2 andalso
        sameTwoShape (#twoAdicBlocks s1, #twoAdicBlocks s2) andalso
        #twoAdicTrains s1 = #twoAdicTrains s2 andalso
        #oddSymbols s1 = #oddSymbols s2
      end

    fun mass (l : t) : Q.t =
      if #rank l <= 0 then
        E.raiseError (E.Domain, "LatticeExt.mass", "mass requires rank >= 1")
      else
        let
          (* Mass is invariant under positive rational scaling of the inner product *)
          val (gInt, _) = RatMat.clearDenom (#gram l)
        in
          massIntGram gInt
        end
  end

  (* ---- Kneser p-neighbor method and mass-certified genus enumeration ---- *)

  local
    fun buildNeighborForVec (l : t, g : IntMat.t, p : IntInf.int, v : IntInf.int vector) : t =
      let
        val n = #rank l
        val rVec = vecMatMulInt (v, g)
        fun findNz k =
          if k >= n then
            E.raiseError (E.Singular, "LatticeExt.pNeighbours", "degenerate vector mod p")
          else if IntInf.rem (Vector.sub (rVec, k), p) <> zeroI then k
          else findNz (k + 1)
        val k = findNz 0
        val rk = Vector.sub (rVec, k)
        val qv = evalQuadInt (g, v)
        val vTilde =
          if p = twoI then
            (* Even lattice at p = 2: need vTilde * G * vTilde^T == 0 (mod 8) *)
            let
              val halfQ = IntInf.quot (qv, twoI) (* even *)
              val t = IntInf.mod (IntInf.quot (halfQ, twoI), twoI)
            in
              Vector.tabulate (n, fn i =>
                if i = k then IntInf.+ (Vector.sub (v, i), IntInf.* (twoI, t))
                else Vector.sub (v, i))
            end
          else
            (* Odd prime p: need vTilde * G * vTilde^T == 0 (mod p^2) *)
            let
              val qDivP = IntInf.quot (qv, p)
              val inv2rk = invModPrime (IntInf.* (twoI, rk), p)
              val t = IntInf.mod (IntInf.* (IntInf.~ qDivP, inv2rk), p)
            in
              Vector.tabulate (n, fn i =>
                if i = k then IntInf.+ (Vector.sub (v, i), IntInf.* (p, t))
                else Vector.sub (v, i))
            end
        val r2 = vecMatMulInt (vTilde, g)
        val invRk = invModPrime (Vector.sub (r2, k), p)
        (* Build (n + 1) x n integer matrix for p * L(vTilde) = p * L_v + Z * vTilde *)
        val pSq = IntInf.* (p, p)
        val rows = Vector.tabulate (n + 1, fn i =>
          if i < n then
            if i = k then
              Vector.tabulate (n, fn j => if j = k then pSq else zeroI)
            else
              let
                val coeff = IntInf.mod (IntInf.* (Vector.sub (r2, i), invRk), p)
                val negPcoeff = IntInf.~ (IntInf.* (p, coeff))
              in
                Vector.tabulate (n, fn j =>
                  if j = i then p else if j = k then negPcoeff else zeroI)
              end
          else vTilde)
        val h = stripZeroRowsInt (IntMat.hnf (IntMat.fromRows rows))
        val pRat = RatMat.scale (Q.make (oneI, p), RatMat.fromIntMat h)
        val bNew = RatMat.mul (pRat, #basis l)
        val gNew = RatMat.mul (RatMat.mul (pRat, #gram l), RatMat.transpose pRat)
      in
        lllReduce {rank = n, degree = #degree l, basis = bNew, inner = #inner l, gram = gNew}
      end

    type rep_entry = {
      lat : t,
      gram : IntMat.t,
      minNorm : IntInf.int,
      kissing : IntInf.int,
      isom : Lattice.isom_data,
      autOrder : IntInf.int
    }

    fun makeRepEntry (l : t) : rep_entry =
      let
        val lRed = lllReduce l
        val g = intGramMatrix lRed
        val mr = Lattice.qfMinim {gram = g, boundOpt = NONE, maxVecsOpt = SOME 0}
        val minN = Q.num (#maxNorm mr)
        val kiss = #count mr
        val isom = Lattice.qfIsomInit (g, NONE)
        val aut = #order (Lattice.qfAuto (g, []))
      in
        {lat = lRed, gram = g, minNorm = minN, kissing = kiss, isom = isom, autOrder = aut}
      end

    fun isKnownRep (reps : rep_entry list, candG : IntMat.t, candMin : IntInf.int, candKiss : IntInf.int) : bool =
      List.exists (fn r =>
        #minNorm r = candMin andalso #kissing r = candKiss andalso
        Option.isSome (Lattice.qfIsom (#isom r, candG))) reps

    fun isIsotropicModP (g : IntMat.t, p : IntInf.int, v : IntInf.int vector) : bool =
      let val qv = evalQuadInt (g, v) in
        if p = twoI then IntInf.rem (qv, fourI) = zeroI
        else IntInf.rem (qv, p) = zeroI
      end

    (* Projective line enumeration P^(n-1)(F_p) with early-stop fold *)
    fun foldIsotropicLines (g : IntMat.t, p : IntInf.int, maxLines : int,
                            init : 'a, f : IntInf.int vector * 'a -> 'a * bool) : 'a =
      let
        val n = IntMat.rows g
        val pInt = IntInf.toInt p
        fun loopLead (lead, count, acc) =
          if lead >= n orelse count >= maxLines then acc
          else
            let
              val tailLen = n - lead - 1
              fun recTail (pos, tailAcc, cnt, acc0) =
                if cnt >= maxLines then (cnt, acc0, true)
                else if pos = tailLen then
                  let
                    val v = Vector.tabulate (n, fn i =>
                      if i < lead then zeroI
                      else if i = lead then oneI
                      else List.nth (tailAcc, i - lead - 1))
                  in
                    if isIsotropicModP (g, p, v) then
                      let val (acc1, stop) = f (v, acc0) in
                        (cnt + 1, acc1, stop)
                      end
                    else (cnt + 1, acc0, false)
                  end
                else
                  let
                    fun loopDigit (d, cCur, aCur) =
                      if d >= pInt then (cCur, aCur, false)
                      else
                        let val (c1, a1, stop) = recTail (pos + 1, tailAcc @ [IntInf.fromInt d], cCur, aCur) in
                          if stop then (c1, a1, true)
                          else loopDigit (d + 1, c1, a1)
                        end
                  in
                    loopDigit (0, cnt, acc0)
                  end
              val (cnt', acc', stopped) = recTail (0, [], count, acc)
            in
              if stopped then acc'
              else loopLead (lead + 1, cnt', acc')
            end
      in
        loopLead (0, 0, init)
      end

    fun checkGoodNeighborPrime (oper : string, l : t, p : IntInf.int) : IntMat.t =
      if not (isIntegral l) then
        E.raiseError (E.Domain, oper, "lattice must be integral")
      else if #rank l < 2 then
        E.raiseError (E.Domain, oper, "p-neighbors require lattice rank >= 2")
      else if IntInf.< (p, twoI) orelse not (Prime.isPrime p) then
        E.raiseError (E.Domain, oper, "p must be prime")
      else
        let
          val g = intGramMatrix l
          val d = IntMat.det g
        in
          if IntInf.rem (d, p) = zeroI then
            E.raiseError (E.Domain, oper, "prime p must not divide discriminant")
          else if p = twoI andalso not (isEven l) then
            E.raiseError (E.Domain, oper, "2-neighbors require an even lattice with odd discriminant")
          else g
        end
  in
    fun pNeighbours (l : t, p : IntInf.int) : t list =
      let
        val g = checkGoodNeighborPrime ("LatticeExt.pNeighbours", l, p)
        val n = #rank l
        val cap = #maxIters MathBudget.default
        val estLines =
          if IntInf.> (p, IntInf.fromInt 1000) then IntInf.fromInt (cap + 1)
          else IntInf.quot (IntInf.- (powInf (p, n), oneI), IntInf.- (p, oneI))
        val () =
          if IntInf.> (estLines, IntInf.fromInt cap) then
            E.raiseError (E.Budget, "LatticeExt.pNeighbours",
              "projective isotropic space P^(n-1)(F_p) exceeds budget")
          else ()
        val reps =
          foldIsotropicLines (g, p, cap, [], fn (v, accReps) =>
            let
              val nb = buildNeighborForVec (l, g, p, v)
              val nbG = intGramMatrix nb
              val mr = Lattice.qfMinim {gram = nbG, boundOpt = NONE, maxVecsOpt = SOME 0}
              val mn = Q.num (#maxNorm mr)
              val ks = #count mr
            in
              if isKnownRep (accReps, nbG, mn, ks) then (accReps, false)
              else
                let
                  val entry = {
                    lat = nb, gram = nbG, minNorm = mn, kissing = ks,
                    isom = Lattice.qfIsomInit (nbG, NONE), autOrder = oneI
                  }
                in
                  (entry :: accReps, false)
                end
            end)
      in
        List.rev (List.map #lat reps)
      end

    fun genusRepresentatives (opts : genus_opts) (l : t) : (t list, t list) E.decision =
      if not (isIntegral l) then
        E.raiseError (E.Domain, "LatticeExt.genusRepresentatives", "lattice must be integral")
      else if #rank l <= 0 then
        E.raiseError (E.Domain, "LatticeExt.genusRepresentatives", "requires rank >= 1")
      else if #rank l = 1 then
        E.Decided [lllReduce l]
      else
        let
          val targetMass = mass l
          val firstEntry = makeRepEntry l
          val initMass = Q.make (oneI, #autOrder firstEntry)
        in
          if initMass = targetMass then
            E.Decided [#lat firstEntry]
          else
            let
              val n = #rank l
              val d = IntMat.det (intGramMatrix l)
              val evenFlag = isEven l
              val maxReps = #maxReps opts
              val maxSteps = #maxSteps opts
              val maxPrime = #maxPrime opts

              fun isUsablePrime (p : IntInf.int) : bool =
                if IntInf.rem (d, p) = zeroI then false
                else if p = twoI then evenFlag
                else if n = 2 then ArithFn.kronecker (IntInf.~ d, p) = 1
                else true

              (* Expand BFS queue using prime p until mass reached, queue empty, or budget hit *)
              fun exploreWithPrime (p : IntInf.int, reps : rep_entry list, curMass : Q.t, steps : int)
                  : rep_entry list * Q.t * int * bool =
                let
                  fun bfs (queue : rep_entry list, allReps : rep_entry list, mCur : Q.t, st : int) =
                    if mCur = targetMass then (allReps, mCur, st, true)
                    else if st >= maxSteps orelse List.length allReps >= maxReps then (allReps, mCur, st, false)
                    else
                      case queue of
                        [] => (allReps, mCur, st, false)
                      | cur :: restQ =>
                          let
                            val (allReps', newQRev, mCur', st', doneFlag) =
                              foldIsotropicLines (#gram cur, p, maxSteps - st,
                                (allReps, [], mCur, st, false),
                                fn (v, (rs, nq, m0, s0, _)) =>
                                  if m0 = targetMass then ((rs, nq, m0, s0, true), true)
                                  else if s0 >= maxSteps orelse List.length rs >= maxReps then
                                    ((rs, nq, m0, s0, false), true)
                                  else
                                    let
                                      val nb = buildNeighborForVec (#lat cur, #gram cur, p, v)
                                      val nbG = intGramMatrix nb
                                      val mr = Lattice.qfMinim {gram = nbG, boundOpt = NONE, maxVecsOpt = SOME 0}
                                      val mn = Q.num (#maxNorm mr)
                                      val ks = #count mr
                                    in
                                      if isKnownRep (rs, nbG, mn, ks) then
                                        ((rs, nq, m0, s0 + 1, false), false)
                                      else
                                        let
                                          val aut = #order (Lattice.qfAuto (nbG, []))
                                          val ent = {
                                            lat = nb, gram = nbG, minNorm = mn, kissing = ks,
                                            isom = Lattice.qfIsomInit (nbG, NONE), autOrder = aut
                                          }
                                          val m1 = Q.+ (m0, Q.make (oneI, aut))
                                          val reached = (m1 = targetMass)
                                          val stopNow = reached orelse (List.length rs + 1 >= maxReps)
                                        in
                                          ((ent :: rs, ent :: nq, m1, s0 + 1, reached), stopNow)
                                        end
                                    end)
                          in
                            if doneFlag then (allReps', mCur', st', true)
                            else bfs (restQ @ List.rev newQRev, allReps', mCur', st')
                          end
                in
                  bfs (List.rev reps, reps, curMass, steps)
                end

              fun tryPrimes (pCand : IntInf.int, reps : rep_entry list, curMass : Q.t, steps : int) =
                if curMass = targetMass then
                  E.Decided (List.rev (List.map #lat reps))
                else if IntInf.> (pCand, maxPrime) orelse steps >= maxSteps orelse List.length reps >= maxReps then
                  E.Undetermined {
                    reason = "genus enumeration budget exhausted before reaching exact mass " ^ Q.toString targetMass
                             ^ " (covered " ^ Q.toString curMass ^ ")",
                    partial = List.rev (List.map #lat reps)
                  }
                else if not (isUsablePrime pCand) then
                  tryPrimes (Prime.nextPrime (IntInf.+ (pCand, oneI)), reps, curMass, steps)
                else
                  let
                    val (reps', curMass', steps', done) = exploreWithPrime (pCand, reps, curMass, steps)
                  in
                    if done orelse curMass' = targetMass then
                      E.Decided (List.rev (List.map #lat reps'))
                    else
                      tryPrimes (Prime.nextPrime (IntInf.+ (pCand, oneI)), reps', curMass', steps')
                  end
            in
              tryPrimes (twoI, [firstEntry], initMass, 0)
            end
        end
  end
end
