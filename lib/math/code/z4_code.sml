(* Linear codes over `Z_4 = Z/4Z`: type `(k1, k2)` standard form, dual codes,
   exact Gray map isometry `Z_4^n -> F_2^(2n)`, Lee/Euclidean/symmetrized
   weight enumerators, Octacode (Nordstrom-Robinson), Kerdock, Preparata,
   `Z_4`-Reed-Muller, and `Z_4`-Hadamard constructions, and nauty automorphism
   groups (Magma V2.30 Chapter `H169`).

   Implements: Z4_CODE *)
structure Z4Code :> Z4_CODE =
struct
  structure MC = MatCtx

  val z0 : IntInf.int = IntInf.fromInt 0
  val z1 : IntInf.int = IntInf.fromInt 1
  val z2 : IntInf.int = IntInf.fromInt 2
  val z4 : IntInf.int = IntInf.fromInt 4

  type codeword = int vector
  type weight_dist = (int * IntInf.int) list

  type swe_term = {
    n0 : int,
    n13 : int,
    n2 : int,
    count : IntInf.int
  }

  type aut_group = {
    generators : Perm.t list,
    order : IntInf.int,
    orbits : int list list
  }

  datatype t = Z4 of {
    n : int,
    k1 : int,
    k2 : int,
    howell : IntMat.t,       (* (k1 + k2) x n canonical row-Howell mod 4 *)
    pivCols : int vector,    (* pivot columns *)
    pivVals : int vector,    (* 1 or 2 *)
    dualHowell : IntMat.t,   (* canonical row-Howell of dual *)
    card : IntInf.int
  }

  type standard_form = {
    code : t,
    perm : Perm.t,
    k1 : int,
    k2 : int,
    generator : IntMat.t
  }

  fun powInf (b : IntInf.int, e : int) : IntInf.int =
    if e <= 0 then z1
    else
      let
        fun go (base, k, acc) =
          let
            val acc' = if k mod 2 = 1 then IntInf.* (acc, base) else acc
            val k' = k div 2
          in
            if k' = 0 then acc'
            else go (IntInf.* (base, base), k', acc')
          end
      in go (b, e, z1) end

  (* Pivot columns of G mod 2 over F_2 give the exact order-4 rank k1 and unit-pivot columns *)
  fun mod2Pivots (n : int, hMat : IntMat.t) : int vector =
    let
      val r = IntMat.rows hMat
    in
      if r = 0 orelse n = 0 then Vector.fromList []
      else
        let
          val f2Ctx = #field RingCtx.gf2FiniteFieldCtx
          val binMat = Vector.tabulate (r, fn i =>
            Vector.tabulate (n, fn j => IntInf.mod (IntMat.sub (hMat, i, j), z2) = z1))
          val {pivots, ...} = MC.echelonForm f2Ctx binMat
        in
          pivots
        end
    end

  fun howellZ4 (n : int, mat : IntMat.t)
      : IntMat.t * int vector * int vector * int * int * IntInf.int =
    if n = 0 then (IntMat.zero (0, 0), Vector.fromList [], Vector.fromList [], 0, 0, z1)
    else if IntMat.rows mat = 0 then (IntMat.zero (0, n), Vector.fromList [], Vector.fromList [], 0, 0, z1)
    else
      let
        val hFull = IntMat.hnfModId (mat, z4)
        fun collect (i, rowsAcc, colsAcc, valsAcc, log2Card) =
          if i >= n then
            let
              val rList = List.rev rowsAcc
              val hMat = if null rList then IntMat.zero (0, n) else IntMat.fromRows (Vector.fromList rList)
              val k1 = Vector.length (mod2Pivots (n, hMat))
              val k2 = log2Card - 2 * k1
              val card = powInf (z2, log2Card)
            in
              (hMat, Vector.fromList (List.rev colsAcc), Vector.fromList (List.rev valsAcc), k1, k2, card)
            end
          else
            let
              val diag = IntInf.toInt (IntMat.sub (hFull, i, i))
            in
              if diag < 4 then
                let
                  val row = Vector.tabulate (n, fn j => IntInf.mod (IntMat.sub (hFull, i, j), z4))
                  val addBits = if diag = 1 then 2 else 1
                in
                  collect (i + 1, row :: rowsAcc, i :: colsAcc, diag :: valsAcc, log2Card + addBits)
                end
              else
                collect (i + 1, rowsAcc, colsAcc, valsAcc, log2Card)
            end
      in
        collect (0, [], [], [], 0)
      end

  fun fromGeneratorMatrix (g : IntMat.t) : t =
    let
      val r = IntMat.rows g
      val n = IntMat.cols g
      val () = MathBudget.checkMatrixDim (MathBudget.default, "Z4Code.fromGeneratorMatrix", r, n)
      val (h, pCols, pVals, k1, k2, card) = howellZ4 (n, g)
      val dH = if n = 0 then IntMat.zero (0, 0)
               else if IntMat.rows h = 0 then IntMat.identity n
               else MC.kerMod (IntMat.transpose h, z4)
    in
      Z4 {n = n, k1 = k1, k2 = k2, howell = h, pivCols = pCols, pivVals = pVals, dualHowell = dH, card = card}
    end

  fun fromParityCheckMatrix (h : IntMat.t) : t =
    let
      val n = IntMat.cols h
      val gen = if IntMat.rows h = 0 then IntMat.identity n else MC.kerMod (IntMat.transpose h, z4)
    in
      fromGeneratorMatrix gen
    end

  fun length (Z4 {n, ...}) = n
  fun z4Type (Z4 {k1, k2, ...}) = (k1, k2)
  fun cardinality (Z4 {card, ...}) = card
  fun generatorMatrix (Z4 {howell, ...}) = howell
  fun parityCheckMatrix (Z4 {dualHowell, ...}) = dualHowell

  fun dual (Z4 {n, howell, dualHowell, ...}) : t =
    let
      val (dh, pCols, pVals, k1, k2, card) = howellZ4 (n, dualHowell)
    in
      Z4 {n = n, k1 = k1, k2 = k2, howell = dh, pivCols = pCols, pivVals = pVals, dualHowell = howell, card = card}
    end

  fun equal (Z4 a, Z4 b) : bool = #n a = #n b andalso #howell a = #howell b

  fun member (Z4 {n, dualHowell, ...}, v : codeword) : bool =
    if Vector.length v <> n then false
    else
      let
        val rD = IntMat.rows dualHowell
        fun chkRow i =
          if i >= rD then true
          else
            let
              fun dot (j, acc) =
                if j >= n then acc mod 4 = 0
                else dot (j + 1, acc + (Vector.sub (v, j) mod 4) * IntInf.toInt (IntMat.sub (dualHowell, i, j)))
            in
              if dot (0, 0) then chkRow (i + 1) else false
            end
      in
        chkRow 0
      end

  fun isSelfOrthogonal (c as Z4 {howell, ...}) : bool =
    let
      val d = dual c
      val r = IntMat.rows howell
      val n = IntMat.cols howell
      fun chk i =
        if i >= r then true
        else
          let val row = Vector.tabulate (n, fn j => IntInf.toInt (IntMat.sub (howell, i, j)))
          in if member (d, row) then chk (i + 1) else false end
    in
      chk 0
    end

  fun isSelfDual (c : t) : bool = equal (c, dual c)

  fun standardForm (Z4 {n, k1, k2, howell, ...}) : standard_form =
    let
      (* Step 1: permute F_2 pivot columns of (howell mod 2) to 0 .. k1 - 1 *)
      val unitPivs = mod2Pivots (n, howell)
      val isUnit = Array.array (n, false)
      val () = Vector.app (fn p => Array.update (isUnit, p, true)) unitPivs
      val step1Order =
        let
          fun restCols (j, acc) =
            if j >= n then List.rev acc
            else if Array.sub (isUnit, j) then restCols (j + 1, acc)
            else restCols (j + 1, j :: acc)
        in
          Vector.fromList (Vector.foldr (op ::) [] unitPivs @ restCols (0, []))
        end
      val rH = IntMat.rows howell
      val mat1 =
        if rH = 0 then IntMat.zero (0, n)
        else IntMat.tabulate (rH, n, fn (i, j) => IntMat.sub (howell, i, Vector.sub (step1Order, j)))
      val (h1, pCols1, _, _, _, _) = howellZ4 (n, mat1)
      (* Step 2: after placing k1 unit pivots first, remaining pivot columns of h1 are the k2 order-2 pivots *)
      val isTwo = Array.array (n, false)
      val twoCols1 =
        let
          fun go (i, acc) =
            if i >= Vector.length pCols1 then List.rev acc
            else
              let val p = Vector.sub (pCols1, i)
              in if p >= k1 then (Array.update (isTwo, p, true); go (i + 1, p :: acc)) else go (i + 1, acc) end
        in go (0, []) end
      val freeCols1 =
        let
          fun go (j, acc) =
            if j >= n then List.rev acc
            else if Array.sub (isTwo, j) then go (j + 1, acc)
            else go (j + 1, j :: acc)
        in go (k1, []) end
      val step2Order = Vector.fromList (List.tabulate (k1, fn i => i) @ twoCols1 @ freeCols1)
      val colOrder = Vector.tabulate (n, fn j => Vector.sub (step1Order, Vector.sub (step2Order, j)))
      val imgArr = Array.array (n, 0)
      val () = Vector.appi (fn (newIdx, oldCol) => Array.update (imgArr, oldCol, newIdx + 1)) colOrder
      val perm = Perm.fromImages (Array.vector imgArr)
      val permRows =
        if rH = 0 then IntMat.zero (0, n)
        else IntMat.tabulate (rH, n, fn (i, newCol) =>
          IntMat.sub (howell, i, Vector.sub (colOrder, newCol)))
      val stdCode as Z4 {howell = stdG, ...} = fromGeneratorMatrix permRows
    in
      {code = stdCode, perm = perm, k1 = k1, k2 = k2, generator = stdG}
    end

  (* ---- Enumeration ---- *)

  fun foldCodewords (bdg : CodeBudget.t, oper : string, Z4 {n, howell, pivVals, card, ...}, fFold : codeword * 'a -> 'a, init : 'a) : 'a =
    let
      val () = CodeBudget.checkCodeSize (bdg, oper, card)
      val s = IntMat.rows howell
      val rowsInt = Vector.tabulate (s, fn i =>
        Vector.tabulate (n, fn j => IntInf.toInt (IntMat.sub (howell, i, j)) mod 4))
      val zeroVec = Vector.tabulate (n, fn _ => 0)
      fun enum (idx : int, cur : codeword, acc : 'a) : 'a =
        if idx >= s then fFold (cur, acc)
        else
          let
            val lim = if Vector.sub (pivVals, idx) = 1 then 4 else 2
            val row = Vector.sub (rowsInt, idx)
            fun step (c, a) =
              if c >= lim then a
              else
                let
                  val next =
                    if c = 0 then cur
                    else Vector.tabulate (n, fn j => (Vector.sub (cur, j) + c * Vector.sub (row, j)) mod 4)
                in
                  step (c + 1, enum (idx + 1, next, a))
                end
          in
            step (0, acc)
          end
    in
      enum (0, zeroVec, init)
    end

  fun codewords (bdg : CodeBudget.t) (c : t) : codeword list =
    List.rev (foldCodewords (bdg, "Z4Code.codewords", c, op ::, []))

  (* ---- Exact Gray map and weights ---- *)

  (* 0 -> 00, 1 -> 01, 2 -> 11, 3 -> 10 *)
  fun grayMap (v : codeword) : bool vector =
    let
      val n = Vector.length v
    in
      Vector.tabulate (2 * n, fn idx =>
        let
          val x = Vector.sub (v, idx div 2) mod 4
        in
          if idx mod 2 = 0 then (x = 2 orelse x = 3)
          else (x = 1 orelse x = 2)
        end)
    end

  fun grayInverse (b : bool vector) : codeword =
    let
      val len = Vector.length b
    in
      if len mod 2 <> 0 then
        MathError.raiseError (MathError.DimensionMismatch, "Z4Code.grayInverse", "binary vector length must be even")
      else
        Vector.tabulate (len div 2, fn i =>
          case (Vector.sub (b, 2 * i), Vector.sub (b, 2 * i + 1)) of
            (false, false) => 0
          | (false, true) => 1
          | (true, true) => 2
          | (true, false) => 3)
    end

  fun grayImage (bdg : CodeBudget.t) (c : t) : bool vector list =
    List.rev (foldCodewords (bdg, "Z4Code.grayImage", c, fn (cw, acc) => grayMap cw :: acc, []))

  (* Hammons et al. Theorem 5: Phi(C) is binary linear iff 2*(g_i * g_j) in C for all generators g_i, g_j *)
  fun hasLinearGrayImage (c as Z4 {n, howell, ...}) : bool =
    let
      val s = IntMat.rows howell
      fun chkI i =
        if i >= s then true
        else
          let
            fun chkJ j =
              if j >= s then chkI (i + 1)
              else
                let
                  val prod2 = Vector.tabulate (n, fn col =>
                    let
                      val a = IntInf.toInt (IntMat.sub (howell, i, col)) mod 2
                      val b = IntInf.toInt (IntMat.sub (howell, j, col)) mod 2
                    in
                      2 * a * b
                    end)
                in
                  if member (c, prod2) then chkJ (j + 1) else false
                end
          in
            chkJ i
          end
    in
      chkI 0
    end

  fun leeOfDigit (x : int) : int =
    case x mod 4 of
      0 => 0
    | 2 => 2
    | _ => 1

  fun euclOfDigit (x : int) : int =
    case x mod 4 of
      0 => 0
    | 2 => 4
    | _ => 1

  fun leeWeight (v : codeword) : int =
    Vector.foldl (fn (x, acc) => acc + leeOfDigit x) 0 v

  fun leeDistance (u : codeword, v : codeword) : int =
    let
      val n = Vector.length u
    in
      if Vector.length v <> n then
        MathError.raiseError (MathError.DimensionMismatch, "Z4Code.leeDistance", "codeword lengths differ")
      else
        let
          fun go (i, acc) =
            if i >= n then acc
            else go (i + 1, acc + leeOfDigit (Vector.sub (u, i) - Vector.sub (v, i)))
        in
          go (0, 0)
        end
    end

  fun euclideanWeight (v : codeword) : int =
    Vector.foldl (fn (x, acc) => acc + euclOfDigit x) 0 v

  (* Exact Z_4 Lee MacWilliams transform: W^L_{C^perp}(x, y) = (1/|C|) W^L_C(x + y, x - y) = binary Krawtchouk at length 2n! *)
  fun macWilliamsLee {length = n, card, leeDist} : weight_dist =
    LinCode.macWilliams {q = z2, length = 2 * n, card = card, weightDist = leeDist}

  fun directLeeDist (bdg : CodeBudget.t, c : t) : weight_dist =
    let
      val mp =
        foldCodewords (bdg, "Z4Code.leeWeightDistribution", c, fn (cw, m) =>
          let
            val w = leeWeight cw
            val prev = Option.getOpt (IntMap.find (m, w), z0)
          in
            IntMap.insert (m, w, IntInf.+ (prev, z1))
          end, IntMap.empty)
    in
      IntMap.toList mp
    end

  fun leeWeightDistribution (bdg : CodeBudget.t) (c : t) : weight_dist =
    let
      val d = dual c
    in
      if IntInf.<= (cardinality c, cardinality d) then directLeeDist (bdg, c)
      else
        let val dDist = directLeeDist (bdg, d)
        in macWilliamsLee {length = length c, card = cardinality d, leeDist = dDist} end
    end

  fun leeWeightEnumerator (bdg : CodeBudget.t) (c : t) : IntPoly.t =
    let
      val dist = leeWeightDistribution bdg c
      val arr = Array.array (2 * length c + 1, z0)
      val () = List.app (fn (w, cnt) => Array.update (arr, w, cnt)) dist
    in
      IntPoly.fromCoeffs (Array.vector arr)
    end

  fun euclideanWeightDistribution (bdg : CodeBudget.t) (c : t) : weight_dist =
    let
      val mp =
        foldCodewords (bdg, "Z4Code.euclideanWeightDistribution", c, fn (cw, m) =>
          let
            val w = euclideanWeight cw
            val prev = Option.getOpt (IntMap.find (m, w), z0)
          in
            IntMap.insert (m, w, IntInf.+ (prev, z1))
          end, IntMap.empty)
    in
      IntMap.toList mp
    end

  structure SweMap = OrdMapFn (struct
    type ord_key = int * int * int
    fun compare ((a1, b1, c1), (a2, b2, c2)) =
      case Int.compare (a1, a2) of
        EQUAL => (case Int.compare (b1, b2) of EQUAL => Int.compare (c1, c2) | o2 => o2)
      | o1 => o1
  end)

  fun symmetrizedWeightEnumerator (bdg : CodeBudget.t) (c : t) : swe_term list =
    let
      val mp =
        foldCodewords (bdg, "Z4Code.symmetrizedWeightEnumerator", c, fn (cw, m) =>
          let
            val (c0, c13, c2) =
              Vector.foldl (fn (x, (a, b, d)) =>
                case x mod 4 of
                  0 => (a + 1, b, d)
                | 2 => (a, b, d + 1)
                | _ => (a, b + 1, d)) (0, 0, 0) cw
            val key = (c0, c13, c2)
            val prev = Option.getOpt (SweMap.find (m, key), z0)
          in
            SweMap.insert (m, key, IntInf.+ (prev, z1))
          end, SweMap.empty)
    in
      List.map (fn ((n0, n13, n2), cnt) => {n0 = n0, n13 = n13, n2 = n2, count = cnt}) (SweMap.toList mp)
    end

  fun minNonzeroFromDist (dist : weight_dist) : int =
    case List.find (fn (w, _) => w > 0) dist of
      NONE => 0
    | SOME (w, _) => w

  fun minimumLeeWeight (bdg : CodeBudget.t) (c : t) : int =
    minNonzeroFromDist (leeWeightDistribution bdg c)

  fun minimumEuclideanWeight (bdg : CodeBudget.t) (c : t) : int =
    minNonzeroFromDist (euclideanWeightDistribution bdg c)

  (* ---- Classical Z_4 code families ---- *)

  (* Length 8, type (4, 0), self-dual Octacode: extended cyclic lift g(x) = 3 + 2x + 3x^2 + x^3 *)
  fun octacode () : t =
    let
      val rows = Vector.fromList [
        Vector.fromList [IntInf.fromInt 3, IntInf.fromInt 2, IntInf.fromInt 3, IntInf.fromInt 1, z0, z0, z0, IntInf.fromInt 3],
        Vector.fromList [z0, IntInf.fromInt 3, IntInf.fromInt 2, IntInf.fromInt 3, IntInf.fromInt 1, z0, z0, IntInf.fromInt 3],
        Vector.fromList [z0, z0, IntInf.fromInt 3, IntInf.fromInt 2, IntInf.fromInt 3, IntInf.fromInt 1, z0, IntInf.fromInt 3],
        Vector.fromList [z0, z0, z0, IntInf.fromInt 3, IntInf.fromInt 2, IntInf.fromInt 3, IntInf.fromInt 1, IntInf.fromInt 3]
      ]
    in
      fromGeneratorMatrix (IntMat.fromRows rows)
    end

  (* Hammons-Kumar-Calderbank-Sloane-Sole Z_4 Kerdock code K(m) via GaloisRing GR(4, m) *)
  fun kerdockCode (m : int) : t =
    if m < 3 orelse m mod 2 = 0 then
      MathError.raiseError (MathError.Domain, "Z4Code.kerdockCode", "m must be an odd integer >= 3")
    else
      let
        val nInf = powInf (z2, m)
        val () =
          if IntInf.> (nInf, IntInf.fromInt (#maxMatrixDim MathBudget.default)) then
            MathError.raiseError (MathError.Budget, "Z4Code.kerdockCode", "Kerdock length 2^m exceeds matrix budget")
          else ()
        val n = IntInf.toInt nInf
        val gr = GaloisRing.init (z2, 2, m)
        val resF = GaloisRing.residueField gr
        val {gen = primRes, ...} = FiniteField.primRoot resF
        val xi = GaloisRing.teichmullerLift (gr, primRes)
        (* Teichmuller set T = [0, 1, xi, xi^2, ..., xi^(2^m - 2)] *)
        val teich =
          let
            val arr = Array.array (n, GaloisRing.zero gr)
            fun fill (idx, cur) =
              if idx >= n then ()
              else (Array.update (arr, idx, cur); fill (idx + 1, GaloisRing.mul (gr, cur, xi)))
          in
            fill (1, GaloisRing.one gr);
            Array.vector arr
          end
        val grGen = GaloisRing.gen gr
        val basisRows = List.tabulate (m, fn i =>
          let val bi = GaloisRing.pow (gr, grGen, IntInf.fromInt i)
          in Vector.tabulate (n, fn j => GaloisRing.trace (gr, GaloisRing.mul (gr, bi, Vector.sub (teich, j)))) end)
        val onesRow = Vector.tabulate (n, fn _ => z1)
      in
        fromGeneratorMatrix (IntMat.fromRows (Vector.fromList (onesRow :: basisRows)))
      end

  fun preparataCode (m : int) : t = dual (kerdockCode m)

  fun reedMullerZ4 (r : int, m : int) : t =
    if m < 1 orelse r < 0 orelse r > m then
      MathError.raiseError (MathError.Domain, "Z4Code.reedMullerZ4", "require m >= 1 and 0 <= r <= m")
    else
      let
        val nInf = powInf (z2, m)
        val () =
          if IntInf.> (nInf, IntInf.fromInt (#maxMatrixDim MathBudget.default)) then
            MathError.raiseError (MathError.Budget, "Z4Code.reedMullerZ4", "Z_4 Reed-Muller length exceeds matrix budget")
          else ()
        val n = IntInf.toInt nInf
        fun popcnt (x, c) = if x = 0 then c else popcnt (x div 2, c + (x mod 2))
        fun evalMon (mask, pt, scale) =
          let val wm = Word.fromInt mask val wp = Word.fromInt pt
          in if Word.andb (wm, wp) = wm then scale else z0 end
        fun collect (mask, acc) =
          if mask >= n then List.rev acc
          else
            let val deg = popcnt (mask, 0)
            in
              if deg <= r then
                collect (mask + 1, Vector.tabulate (n, fn pt => evalMon (mask, pt, z1)) :: acc)
              else if deg = r + 1 then
                collect (mask + 1, Vector.tabulate (n, fn pt => evalMon (mask, pt, z2)) :: acc)
              else
                collect (mask + 1, acc)
            end
      in
        fromGeneratorMatrix (IntMat.fromRows (Vector.fromList (collect (0, []))))
      end

  fun hadamardZ4 (delta : int, m : int) : t =
    if m < 1 orelse delta < 1 orelse delta > (m + 1) div 2 then
      MathError.raiseError (MathError.Domain, "Z4Code.hadamardZ4", "require m >= 1 and 1 <= delta <= (m + 1) div 2")
    else
      let
        val nInf = powInf (z2, m - 1)
        val () =
          if IntInf.> (nInf, IntInf.fromInt (#maxMatrixDim MathBudget.default)) then
            MathError.raiseError (MathError.Budget, "Z4Code.hadamardZ4", "Z_4 Hadamard length exceeds matrix budget")
          else ()
        val n = IntInf.toInt nInf
        val gamma = m + 1 - 2 * delta
        val row0 = Vector.tabulate (n, fn _ => z1)
        (* Columns indexed by (u_1..u_{delta-1} in Z_4, v_1..v_gamma in Z_2) *)
        val order4Rows = List.tabulate (delta - 1, fn i =>
          let val shift = IntInf.toInt (powInf (z4, i))
          in Vector.tabulate (n, fn col => IntInf.fromInt ((col div shift) mod 4)) end)
        val base4Shift = IntInf.toInt (powInf (z4, delta - 1))
        val order2Rows = List.tabulate (gamma, fn j =>
          let val shift = base4Shift * IntInf.toInt (powInf (z2, j))
          in Vector.tabulate (n, fn col => IntInf.fromInt (2 * ((col div shift) mod 2))) end)
      in
        fromGeneratorMatrix (IntMat.fromRows (Vector.fromList (row0 :: (order4Rows @ order2Rows))))
      end

  (* ---- Automorphism groups via GraphIso.canonicalNauty ---- *)

  fun orbitsFromPerms (deg : int, gens : Perm.t list) : int list list =
    if deg = 0 then []
    else
      let
        val visited = Array.array (deg, false)
        fun bfs start =
          let
            fun loop ([], acc) = ListSort.sort Int.compare acc
              | loop (x :: q, acc) =
                  let
                    fun step ([], qA, aA) = loop (qA, aA)
                      | step (g :: gs, qA, aA) =
                          let
                            val y1 = Perm.apply (g, x)
                            val y2 = Perm.apply (Perm.inv g, x)
                            val (q1, a1) =
                              if not (Array.sub (visited, y1 - 1)) then
                                (Array.update (visited, y1 - 1, true); (y1 :: qA, y1 :: aA))
                              else (qA, aA)
                            val (q2, a2) =
                              if not (Array.sub (visited, y2 - 1)) then
                                (Array.update (visited, y2 - 1, true); (y2 :: q1, y2 :: a1))
                              else (q1, a1)
                          in step (gs, q2, a2) end
                  in step (gens, q, acc) end
            val () = Array.update (visited, start - 1, true)
          in loop ([start], [start]) end
        fun allOrbs (i, acc) =
          if i > deg then List.rev acc
          else if Array.sub (visited, i - 1) then allOrbs (i + 1, acc)
          else allOrbs (i + 1, bfs i :: acc)
      in allOrbs (1, []) end

  fun dedupPerms (ps : Perm.t list) : Perm.t list =
    let
      fun go ([], acc) = List.rev acc
        | go (p :: rest, acc) =
            if Perm.isIdentity p orelse List.exists (fn q => q = p) acc then go (rest, acc)
            else go (rest, p :: acc)
    in go (ps, []) end

  fun symGroupGens (n : int) : Perm.t list =
    if n <= 1 then []
    else if n = 2 then [Perm.fromCycles (2, [[1, 2]])]
    else [Perm.fromCycles (n, [[1, 2]]), Perm.fromCycles (n, [List.tabulate (n, fn i => i + 1)])]

  fun canonicalSpanningZ4 (bdg : CodeBudget.t, target as Z4 {n, howell, ...}) : codeword list =
    let
      val buckets = Array.array (2 * n + 1, [] : codeword list)
      val () = foldCodewords (bdg, "Z4Code.automorphismGroup", target, fn (cw, ()) =>
        let val w = leeWeight cw
        in if w > 0 then Array.update (buckets, w, cw :: Array.sub (buckets, w)) else () end, ())
      fun mergeChunked (curH : IntMat.t, ws : codeword list) : IntMat.t =
        let
          fun takeChunk (xs, 0, acc) = (List.rev acc, xs)
            | takeChunk ([], _, acc) = (List.rev acc, [])
            | takeChunk (x :: rest, k, acc) = takeChunk (rest, k - 1, x :: acc)
          fun loop (hMat, rem) =
            if null rem orelse hMat = howell then hMat
            else
              let
                val (chunk, rest) = takeChunk (rem, 128, [])
                val existing = List.tabulate (IntMat.rows hMat, fn i =>
                  Vector.tabulate (n, fn j => IntMat.sub (hMat, i, j)))
                val intRows = List.map (fn cw => Vector.map IntInf.fromInt cw) chunk @ existing
                val (hNext, _, _, _, _, _) = howellZ4 (n, IntMat.fromRows (Vector.fromList intRows))
              in
                loop (hNext, rest)
              end
        in
          loop (curH, ws)
        end
      fun addBuckets (w, acc, curH) =
        if w > 2 * n then acc
        else
          let val ws = Array.sub (buckets, w)
          in
            if null ws then addBuckets (w + 1, acc, curH)
            else
              let
                val acc' = ws @ acc
                val hNow = mergeChunked (curH, ws)
              in
                if hNow = howell then acc'
                else addBuckets (w + 1, acc', hNow)
              end
          end
    in
      addBuckets (1, [], IntMat.zero (0, n))
    end

  fun runZ4Aut (bdg : CodeBudget.t, c as Z4 {n, card, ...}, monomial : bool) : aut_group =
    if n = 0 then {generators = [], order = z1, orbits = []}
    else if card = z1 orelse card = powInf (z4, n) then
      if not monomial then
        let val gens = symGroupGens n
        in {generators = gens, order = Comb.factorial n, orbits = orbitsFromPerms (n, gens)} end
      else
        let
          val deg = 2 * n
          val flip0 = Perm.fromCycles (deg, [[1, 2]])
          fun liftP p = Perm.fromImages (Vector.tabulate (deg, fn idx =>
            let val j = idx div 2 val s = idx mod 2
            in (Perm.apply (p, j + 1) - 1) * 2 + s + 1 end))
          val gens = dedupPerms (flip0 :: List.map liftP (symGroupGens n))
          val ord = IntInf.* (powInf (z2, n), Comb.factorial n)
        in
          {generators = gens, order = ord, orbits = orbitsFromPerms (deg, gens)}
        end
    else
      let
        val d = dual c
        val target = if IntInf.<= (card, cardinality d) then c else d
        val words = canonicalSpanningZ4 (bdg, target)
        val numW = List.length words
        (* Node layout:
           - 0 .. 2n - 1 : v(j, 1) at 2j, v(j, 3) at 2j + 1
           - 2n .. 3n - 1 : v(j, 2) at 2n + j
           - 3n .. 4n - 1 : hub u(j) at 3n + j
           - 4n .. 4n + numW - 1 : codeword w(c) *)
        val nodeCount = 4 * n + numW
        val colors = Vector.tabulate (nodeCount, fn u =>
          if u < 2 * n then
            if monomial then 1 else (if u mod 2 = 0 then 1 else 3)
          else if u < 3 * n then 2
          else if u < 4 * n then 0
          else 4)
        val edges =
          let
            fun addHubs (j, acc) =
              if j >= n then acc
              else
                let val h = 3 * n + j
                in addHubs (j + 1, (h, 2 * j) :: (h, 2 * j + 1) :: (h, 2 * n + j) :: acc) end
            fun addWords (_, [], acc) = acc
              | addWords (wi, cw :: rest, acc) =
                  let
                    val wn = 4 * n + wi
                    fun cols (j, eAcc) =
                      if j >= n then eAcc
                      else
                        case Vector.sub (cw, j) mod 4 of
                          0 => cols (j + 1, eAcc)
                        | 1 => cols (j + 1, (wn, 2 * j) :: eAcc)
                        | 2 => cols (j + 1, (wn, 2 * n + j) :: eAcc)
                        | _ => cols (j + 1, (wn, 2 * j + 1) :: eAcc)
                  in
                    addWords (wi + 1, rest, cols (0, acc))
                  end
          in
            addWords (0, words, addHubs (0, []))
          end
        val g = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = nodeCount, edges = edges}
        val lim : GraphLimits.limits = {
          maxNodes = #maxNodes GraphLimits.defaultLimits,
          maxEdges = #maxEdges GraphLimits.defaultLimits,
          maxCrossings = #maxCrossings GraphLimits.defaultLimits,
          maxIsoStates = Int.max (200000, #maxMinWeightNodes bdg * 4),
          exactBudget = #exactBudget GraphLimits.defaultLimits
        }
        val res =
          (GraphIso.canonicalNauty {limits = lim, nodeColors = SOME colors} (GraphCsr.fullView g))
          handle GraphError.GraphError {code = GraphError.LimitExceeded, message} =>
            MathError.raiseError (MathError.Budget, "Z4Code.automorphismGroup", message)
        val (deg, gens) =
          if monomial then
            (2 * n, dedupPerms (List.map (fn gVec =>
              Perm.fromImages (Vector.tabulate (2 * n, fn u => Vector.sub (gVec, u) + 1))) (#generators res)))
          else
            (n, dedupPerms (List.map (fn gVec =>
              Perm.fromImages (Vector.tabulate (n, fn j => Vector.sub (gVec, 3 * n + j) - 3 * n + 1))) (#generators res)))
      in
        {generators = gens, order = #groupSize res, orbits = orbitsFromPerms (deg, gens)}
      end

  fun permutationAutomorphismGroup (bdg : CodeBudget.t) (c : t) : aut_group =
    runZ4Aut (bdg, c, false)

  fun monomialAutomorphismGroup (bdg : CodeBudget.t) (c : t) : aut_group =
    runZ4Aut (bdg, c, true)
end
