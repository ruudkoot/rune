(* Linear codes over finite integer residue rings `Zn` (`Z/mZ`) and finite
   Galois rings `GaloisRing` (`GR(p^k, r)`), with canonical row-Howell normal
   forms, exact cardinalities, dual codes, Hamming/Lee/Euclidean weight
   distributions, complete weight enumerators, and MacWilliams identities
   (Magma V2.30 Chapter `H168`).

   Implements: RING_CODE *)
structure RingCode :> RING_CODE =
struct
  structure GR = GaloisRing
  structure MC = MatCtx

  val z0 : IntInf.int = IntInf.fromInt 0
  val z1 : IntInf.int = IntInf.fromInt 1
  val z2 : IntInf.int = IntInf.fromInt 2

  datatype ring_kind =
      OverZn of Zn.ring
    | OverGR of GR.ring

  datatype elem =
      ZnElem of Zn.elem
    | GRElem of GR.elt

  type codeword = elem vector
  type weight_dist = (int * IntInf.int) list

  type complete_weight_enum = {
    elements : elem vector,
    terms : (int vector * IntInf.int) list
  }

  datatype code_rep =
      ZnRep of {
        zn : Zn.ring,
        m : IntInf.int,
        n : int,
        howell : IntMat.t,            (* s x n row-Howell mod m *)
        pivCols : int vector,         (* pivot columns 0 <= p_0 < ... < p_{s-1} < n *)
        pivVals : IntInf.int vector,  (* h_{i, p_i} | m, < m *)
        dualHowell : IntMat.t,        (* canonical row-Howell of dual *)
        card : IntInf.int
      }
    | GRRep of {
        gr : GR.ring,
        n : int,
        howell : GR.elt MC.mat,       (* s x n row-Howell over GR(p^k, r) *)
        pivCols : int vector,
        pivVals : int vector,         (* p-adic valuation 0 <= v_i < k of pivot *)
        dualHowell : GR.elt MC.mat,
        card : IntInf.int
      }

  datatype t = RC of code_rep

  fun powInf (b : IntInf.int, e : int) : IntInf.int =
    if e <= 0 then z1
    else if b = z0 then z0
    else if b = z1 then z1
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

  (* ---- Zn row-Howell helpers ---- *)

  fun znHowellFromIntMat (m : IntInf.int, n : int, mat : IntMat.t)
      : IntMat.t * int vector * IntInf.int vector * IntInf.int =
    if n = 0 then (IntMat.zero (0, 0), Vector.fromList [], Vector.fromList [], z1)
    else if IntMat.rows mat = 0 then (IntMat.zero (0, n), Vector.fromList [], Vector.fromList [], z1)
    else
      let
        val hFull = IntMat.hnfModId (mat, m)
        fun collect (i, rowsAcc, colsAcc, valsAcc, cardAcc) =
          if i >= n then
            let
              val rList = List.rev rowsAcc
              val hMat = if null rList then IntMat.zero (0, n) else IntMat.fromRows (Vector.fromList rList)
            in
              (hMat, Vector.fromList (List.rev colsAcc), Vector.fromList (List.rev valsAcc), cardAcc)
            end
          else
            let
              val diag = IntMat.sub (hFull, i, i)
            in
              if IntInf.< (diag, m) then
                let
                  val row = Vector.tabulate (n, fn j => IntInf.mod (IntMat.sub (hFull, i, j), m))
                  val factor = IntInf.quot (m, diag)
                in
                  collect (i + 1, row :: rowsAcc, i :: colsAcc, diag :: valsAcc, IntInf.* (cardAcc, factor))
                end
              else
                collect (i + 1, rowsAcc, colsAcc, valsAcc, cardAcc)
            end
      in
        collect (0, [], [], [], z1)
      end

  fun znDualHowell (m : IntInf.int, n : int, howell : IntMat.t) : IntMat.t =
    if n = 0 then IntMat.zero (0, 0)
    else if IntMat.rows howell = 0 then IntMat.identity n
    else MC.kerMod (IntMat.transpose howell, m)

  fun fromZnMatrix (zn : Zn.ring, mat : IntMat.t) : t =
    let
      val m = Zn.modulus zn
      val () =
        if IntInf.< (m, z2) then
          MathError.raiseError (MathError.Domain, "RingCode.fromZnMatrix", "modulus must be >= 2")
        else ()
      val r = IntMat.rows mat
      val n = IntMat.cols mat
      val () = MathBudget.checkMatrixDim (MathBudget.default, "RingCode.fromZnMatrix", r, n)
      val (h, pCols, pVals, card) = znHowellFromIntMat (m, n, mat)
      val dH = znDualHowell (m, n, h)
    in
      RC (ZnRep {zn = zn, m = m, n = n, howell = h, pivCols = pCols, pivVals = pVals, dualHowell = dH, card = card})
    end

  fun fromParityCheckZn (zn : Zn.ring, hMat : IntMat.t) : t =
    let
      val m = Zn.modulus zn
      val () =
        if IntInf.< (m, z2) then
          MathError.raiseError (MathError.Domain, "RingCode.fromParityCheckZn", "modulus must be >= 2")
        else ()
      val n = IntMat.cols hMat
      val genMat = if IntMat.rows hMat = 0 then IntMat.identity n else MC.kerMod (IntMat.transpose hMat, m)
    in
      fromZnMatrix (zn, genMat)
    end

  (* ---- GaloisRing chain-ring row-Howell helpers ---- *)

  fun grDivByPv (gr : GR.ring, x : GR.elt, pv : IntInf.int) : GR.elt =
    if pv = z1 then x
    else GR.fromCoeffs (gr, Vector.map (fn c => IntInf.quot (c, pv)) (GR.toCoeffs (gr, x)))

  fun grHowell (gr : GR.ring, n : int, rows : GR.elt MC.mat)
      : GR.elt MC.mat * int vector * int vector * IntInf.int =
    let
      val rCount = Vector.length rows
    in
      if n = 0 orelse rCount = 0 then
        (Vector.fromList [], Vector.fromList [], Vector.fromList [], z1)
      else
        let
          val p = GR.prime gr
          val k = GR.precision gr
          val deg = GR.degree gr
          val zeroE = GR.zero gr
          val work = DynArray.new (Int.max (8, rCount + n), Array.array (0, zeroE))
          val () = Vector.app (fn row =>
            DynArray.push (work, Array.tabulate (n, fn j => Vector.sub (row, j)))) rows

          fun swapWork (i, j) =
            if i = j then ()
            else
              let val tmp = DynArray.sub (work, i)
              in DynArray.update (work, i, DynArray.sub (work, j)); DynArray.update (work, j, tmp) end

          fun scaleRow (row : GR.elt array, sc : GR.elt) : unit =
            let
              fun go j =
                if j >= n then ()
                else (Array.update (row, j, GR.mul (gr, sc, Array.sub (row, j))); go (j + 1))
            in go 0 end

          fun subScaledRow (dst : GR.elt array, q : GR.elt, src : GR.elt array, startJ : int) : unit =
            if GR.isZero q then ()
            else
              let
                fun go j =
                  if j >= n then ()
                  else
                    let val s = Array.sub (src, j)
                    in
                      if not (GR.isZero s) then
                        Array.update (dst, j, GR.sub (gr, Array.sub (dst, j), GR.mul (gr, q, s)))
                      else ();
                      go (j + 1)
                    end
              in go startJ end

          fun colStep (j : int, pivRow : int, pColsAcc : int list, pValsAcc : int list) =
            if j >= n then (pivRow, Vector.fromList (List.rev pColsAcc), Vector.fromList (List.rev pValsAcc))
            else
              let
                val numW = DynArray.length work
                fun findMin (i, bestI, bestV) =
                  if i >= numW then (bestI, bestV)
                  else
                    let val x = Array.sub (DynArray.sub (work, i), j)
                    in
                      case GR.valuation (gr, x) of
                        NONE => findMin (i + 1, bestI, bestV)
                      | SOME v => if v < bestV then findMin (i + 1, i, v) else findMin (i + 1, bestI, bestV)
                    end
                val (bestI, bestV) = findMin (pivRow, ~1, k + 1)
              in
                if bestI < 0 then colStep (j + 1, pivRow, pColsAcc, pValsAcc)
                else
                  let
                    val () = swapWork (pivRow, bestI)
                    val pRow = DynArray.sub (work, pivRow)
                    val pv = powInf (p, bestV)
                    val pivEntry = Array.sub (pRow, j)
                    val unitPart = grDivByPv (gr, pivEntry, pv)
                    val unitInv =
                      case GR.invOpt (gr, unitPart) of
                        SOME u => u
                      | NONE => MathError.raiseError (MathError.Singular, "RingCode.grHowell", "internal non-unit after valuation division")
                    val () = scaleRow (pRow, unitInv)
                    (* Eliminate below *)
                    fun elimBelow i =
                      if i >= DynArray.length work then ()
                      else
                        let
                          val ri = DynArray.sub (work, i)
                          val x = Array.sub (ri, j)
                        in
                          if not (GR.isZero x) then
                            subScaledRow (ri, grDivByPv (gr, x, pv), pRow, j)
                          else ();
                          elimBelow (i + 1)
                        end
                    val () = elimBelow (pivRow + 1)
                    (* Howell closure: if v > 0, append p^(k - v) * pRow if nonzero *)
                    val () =
                      if bestV > 0 then
                        let
                          val mult = GR.ofInt (gr, powInf (p, k - bestV))
                          val closed = Array.tabulate (n, fn c => GR.mul (gr, mult, Array.sub (pRow, c)))
                          fun anyNz c =
                            if c >= n then false
                            else if not (GR.isZero (Array.sub (closed, c))) then true
                            else anyNz (c + 1)
                        in
                          if anyNz (j + 1) then DynArray.push (work, closed) else ()
                        end
                      else ()
                    (* Upward canonical reduction modulo pv *)
                    fun elimAbove i =
                      if i >= pivRow then ()
                      else
                        let
                          val ri = DynArray.sub (work, i)
                          val x = Array.sub (ri, j)
                        in
                          if not (GR.isZero x) then
                            let
                              val q = GR.fromCoeffs (gr, Vector.map (fn c => IntInf.quot (c, pv)) (GR.toCoeffs (gr, x)))
                            in
                              subScaledRow (ri, q, pRow, j)
                            end
                          else ();
                          elimAbove (i + 1)
                        end
                    val () = elimAbove 0
                  in
                    colStep (j + 1, pivRow + 1, j :: pColsAcc, bestV :: pValsAcc)
                  end
              end

          val (s, pCols, pVals) = colStep (0, 0, [], [])
          val howell = Vector.tabulate (s, fn i => Array.vector (DynArray.sub (work, i)))
          val card = Vector.foldl (fn (v, acc) => IntInf.* (acc, powInf (p, deg * (k - v)))) z1 pVals
        in
          (howell, pCols, pVals, card)
        end
    end

  (* Dual over GR(p^k, r) via Z/p^k Z left kernel of multiplication matrix *)
  fun grDualHowell (gr : GR.ring, n : int, howell : GR.elt MC.mat) : GR.elt MC.mat =
    let
      val s = Vector.length howell
      val zeroE = GR.zero gr
      val oneE = GR.one gr
    in
      if n = 0 then Vector.fromList []
      else if s = 0 then
        Vector.tabulate (n, fn i => Vector.tabulate (n, fn j => if i = j then oneE else zeroE))
      else
        let
          val p = GR.prime gr
          val k = GR.precision gr
          val deg = GR.degree gr
          val pk = powInf (p, k)
          val gen = GR.gen gr
          val genPows = Vector.tabulate (deg, fn a => GR.pow (gr, gen, IntInf.fromInt a))
          (* Build (n * deg) x (s * deg) integer matrix M where row (j*deg + a) has coeffs of (gen^a * howell[i, j]) *)
          val mRows = Vector.tabulate (n * deg, fn rowIdx =>
            let
              val j = rowIdx div deg
              val a = rowIdx mod deg
              val ta = Vector.sub (genPows, a)
              val arr = Array.array (s * deg, z0)
              fun fillI i =
                if i >= s then ()
                else
                  let
                    val prod = GR.mul (gr, ta, Vector.sub (Vector.sub (howell, i), j))
                    val cs = GR.toCoeffs (gr, prod)
                    fun fillB b =
                      if b >= Vector.length cs then ()
                      else (Array.update (arr, i * deg + b, Vector.sub (cs, b)); fillB (b + 1))
                  in
                    fillB 0;
                    fillI (i + 1)
                  end
              val () = fillI 0
            in
              Array.vector arr
            end)
          val kerMat = MC.kerMod (IntMat.fromRows mRows, pk)
          val numKer = IntMat.rows kerMat
          val grGens = Vector.tabulate (numKer, fn rIdx =>
            Vector.tabulate (n, fn j =>
              GR.fromCoeffs (gr, Vector.tabulate (deg, fn a => IntMat.sub (kerMat, rIdx, j * deg + a)))))
          val (dH, _, _, _) = grHowell (gr, n, grGens)
        in
          dH
        end
    end

  fun fromGRMatrix (gr : GR.ring, rows : GR.elt MC.mat) : t =
    let
      val rCount = Vector.length rows
      val n =
        if rCount = 0 then 0
        else
          let
            val c = Vector.length (Vector.sub (rows, 0))
            val () = Vector.app (fn row =>
              if Vector.length row <> c then
                MathError.raiseError (MathError.DimensionMismatch, "RingCode.fromGRMatrix", "ragged generator matrix")
              else ()) rows
          in c end
      val () = MathBudget.checkMatrixDim (MathBudget.default, "RingCode.fromGRMatrix", rCount, n)
      val (h, pCols, pVals, card) = grHowell (gr, n, rows)
      val dH = grDualHowell (gr, n, h)
    in
      RC (GRRep {gr = gr, n = n, howell = h, pivCols = pCols, pivVals = pVals, dualHowell = dH, card = card})
    end

  fun fromParityCheckGR (gr : GR.ring, hMat : GR.elt MC.mat) : t =
    let
      val rCount = Vector.length hMat
      val n =
        if rCount = 0 then 0
        else
          let
            val c = Vector.length (Vector.sub (hMat, 0))
            val () = Vector.app (fn row =>
              if Vector.length row <> c then
                MathError.raiseError (MathError.DimensionMismatch, "RingCode.fromParityCheckGR", "ragged parity-check matrix")
              else ()) hMat
          in c end
      val gen = grDualHowell (gr, n, hMat)
    in
      fromGRMatrix (gr, gen)
    end

  (* ---- Inspection, duality, membership, and enumeration ---- *)

  fun ring (RC (ZnRep {zn, ...})) = OverZn zn
    | ring (RC (GRRep {gr, ...})) = OverGR gr

  fun ringOrder (RC (ZnRep {m, ...})) = m
    | ringOrder (RC (GRRep {gr, ...})) = GR.order gr

  fun length (RC (ZnRep {n, ...})) = n
    | length (RC (GRRep {n, ...})) = n

  fun numGenerators (RC (ZnRep {howell, ...})) = IntMat.rows howell
    | numGenerators (RC (GRRep {howell, ...})) = Vector.length howell

  fun cardinality (RC (ZnRep {card, ...})) = card
    | cardinality (RC (GRRep {card, ...})) = card

  fun intMatToElemMat (zn : Zn.ring, m : IntMat.t) : elem MC.mat =
    Vector.tabulate (IntMat.rows m, fn i =>
      Vector.tabulate (IntMat.cols m, fn j => ZnElem (Zn.ofInt (zn, IntMat.sub (m, i, j)))))

  fun grMatToElemMat (m : GR.elt MC.mat) : elem MC.mat =
    Vector.map (Vector.map GRElem) m

  fun howellMatrix (RC (ZnRep {zn, howell, ...})) = intMatToElemMat (zn, howell)
    | howellMatrix (RC (GRRep {howell, ...})) = grMatToElemMat howell

  fun parityCheckMatrix (RC (ZnRep {zn, dualHowell, ...})) = intMatToElemMat (zn, dualHowell)
    | parityCheckMatrix (RC (GRRep {dualHowell, ...})) = grMatToElemMat dualHowell

  fun sameGR (r1 : GR.ring, r2 : GR.ring) : bool =
    GR.prime r1 = GR.prime r2 andalso
    GR.precision r1 = GR.precision r2 andalso
    GR.degree r1 = GR.degree r2 andalso
    GR.modulusPoly r1 = GR.modulusPoly r2

  fun equal (RC r1, RC r2) : bool =
    case (r1, r2) of
      (ZnRep a, ZnRep b) => #m a = #m b andalso #n a = #n b andalso #howell a = #howell b
    | (GRRep a, GRRep b) => sameGR (#gr a, #gr b) andalso #n a = #n b andalso #howell a = #howell b
    | _ => false

  fun dual (RC (ZnRep {zn, m, n, howell, dualHowell, ...})) : t =
    let
      val (dh, pCols, pVals, card) = znHowellFromIntMat (m, n, dualHowell)
    in
      RC (ZnRep {zn = zn, m = m, n = n, howell = dh, pivCols = pCols, pivVals = pVals, dualHowell = howell, card = card})
    end
    | dual (RC (GRRep {gr, n, howell, dualHowell, ...})) : t =
        let
          val (dh, pCols, pVals, card) = grHowell (gr, n, dualHowell)
        in
          RC (GRRep {gr = gr, n = n, howell = dh, pivCols = pCols, pivVals = pVals, dualHowell = howell, card = card})
        end

  fun member (RC (ZnRep {m, n, dualHowell, ...}), v : codeword) : bool =
    if Vector.length v <> n then false
    else
      let
        fun unpack i =
          case Vector.sub (v, i) of
            ZnElem x => Zn.lift x
          | GRElem _ => ~1
        val okTag =
          let fun chk i = if i >= n then true else if IntInf.< (unpack i, z0) then false else chk (i + 1)
          in chk 0 end
      in
        if not okTag then false
        else
          let
            val rD = IntMat.rows dualHowell
            fun chkRow i =
              if i >= rD then true
              else
                let
                  fun dot (j, acc) =
                    if j >= n then IntInf.mod (acc, m) = z0
                    else dot (j + 1, IntInf.+ (acc, IntInf.* (unpack j, IntMat.sub (dualHowell, i, j))))
                in
                  if dot (0, z0) then chkRow (i + 1) else false
                end
          in
            chkRow 0
          end
      end
    | member (RC (GRRep {gr, n, dualHowell, ...}), v : codeword) : bool =
        if Vector.length v <> n then false
        else
          let
            val okTag = Vector.all (fn GRElem _ => true | ZnElem _ => false) v
          in
            if not okTag then false
            else
              let
                val rD = Vector.length dualHowell
                fun chkRow i =
                  if i >= rD then true
                  else
                    let
                      val row = Vector.sub (dualHowell, i)
                      fun dot (j, acc) =
                        if j >= n then GR.isZero acc
                        else
                          case Vector.sub (v, j) of
                            GRElem vj => dot (j + 1, GR.add (gr, acc, GR.mul (gr, vj, Vector.sub (row, j))))
                          | ZnElem _ => false
                    in
                      if dot (0, GR.zero gr) then chkRow (i + 1) else false
                    end
              in
                chkRow 0
              end
          end

  fun isSubcode (subC as RC sRep, supC as RC supRep) : bool =
    let
      val sameR =
        case (sRep, supRep) of
          (ZnRep a, ZnRep b) => #m a = #m b andalso #n a = #n b
        | (GRRep a, GRRep b) => sameGR (#gr a, #gr b) andalso #n a = #n b
        | _ => false
    in
      sameR andalso Vector.all (fn row => member (supC, row)) (howellMatrix subC)
    end

  fun isSelfOrthogonal (c : t) : bool = isSubcode (c, dual c)
  fun isSelfDual (c : t) : bool = equal (c, dual c)

  (* Enumerate all |C| codewords with zero duplicates directly from row-Howell pivots *)
  fun foldCodewords (bdg : CodeBudget.t, oper : string, c : t, fFold : codeword * 'a -> 'a, init : 'a) : 'a =
    let
      val () = CodeBudget.checkCodeSize (bdg, oper, cardinality c)
    in
      case c of
        RC (ZnRep {zn, m, n, howell, pivVals, ...}) =>
          let
            val s = IntMat.rows howell
            val zeroArr = Vector.tabulate (n, fn _ => z0)
            fun enum (idx : int, cur : IntInf.int vector, acc : 'a) : 'a =
              if idx >= s then
                let val cw = Vector.map (fn x => ZnElem (Zn.ofInt (zn, x))) cur
                in fFold (cw, acc) end
              else
                let
                  val lim = IntInf.toInt (IntInf.quot (m, Vector.sub (pivVals, idx)))
                  fun loop (coef, a) =
                    if coef >= lim then a
                    else
                      let
                        val cInf = IntInf.fromInt coef
                        val next =
                          if coef = 0 then cur
                          else Vector.tabulate (n, fn j =>
                            IntInf.mod (IntInf.+ (Vector.sub (cur, j), IntInf.* (cInf, IntMat.sub (howell, idx, j))), m))
                      in
                        loop (coef + 1, enum (idx + 1, next, a))
                      end
                in
                  loop (0, acc)
                end
          in
            enum (0, zeroArr, init)
          end
      | RC (GRRep {gr, n, howell, pivVals, ...}) =>
          let
            val s = Vector.length howell
            val p = GR.prime gr
            val k = GR.precision gr
            val deg = GR.degree gr
            val zeroE = GR.zero gr
            val zeroVec = Vector.tabulate (n, fn _ => zeroE)
            (* Enumerate all polynomials of degree < deg with coefficients in [0, p^(k - v)) *)
            fun enumScalars (modBound : IntInf.int) : GR.elt list =
              let
                val bInt = IntInf.toInt modBound
                fun go (d, acc) =
                  if d >= deg then List.map (fn cs => GR.fromCoeffs (gr, Vector.fromList (List.rev cs))) acc
                  else
                    let
                      val next =
                        List.concat (List.map (fn cs =>
                          List.tabulate (bInt, fn c => IntInf.fromInt c :: cs)) acc)
                    in go (d + 1, next) end
              in
                go (0, [[]])
              end
            fun enum (idx : int, cur : GR.elt vector, acc : 'a) : 'a =
              if idx >= s then
                fFold (Vector.map GRElem cur, acc)
              else
                let
                  val v = Vector.sub (pivVals, idx)
                  val scalars = enumScalars (powInf (p, k - v))
                  val row = Vector.sub (howell, idx)
                  fun loop ([], a) = a
                    | loop (sc :: rest, a) =
                        let
                          val next =
                            if GR.isZero sc then cur
                            else Vector.tabulate (n, fn j =>
                              GR.add (gr, Vector.sub (cur, j), GR.mul (gr, sc, Vector.sub (row, j))))
                        in
                          loop (rest, enum (idx + 1, next, a))
                        end
                in
                  loop (scalars, acc)
                end
          in
            enum (0, zeroVec, init)
          end
    end

  fun codewords (bdg : CodeBudget.t) (c : t) : codeword list =
    List.rev (foldCodewords (bdg, "RingCode.codewords", c, op ::, []))

  (* ---- Weights, distributions, CWE, and MacWilliams ---- *)

  fun elemIsZero (ZnElem x) = Zn.isZero x
    | elemIsZero (GRElem x) = GR.isZero x

  fun hammingWeight (v : codeword) : int =
    Vector.foldl (fn (e, acc) => if elemIsZero e then acc else acc + 1) 0 v

  fun leeScalar (m : IntInf.int, a : IntInf.int) : int =
    let
      val r = IntInf.mod (a, m)
      val d = IntInf.- (m, r)
    in
      IntInf.toInt (if IntInf.<= (r, d) then r else d)
    end

  fun leeWeight (rk : ring_kind, v : codeword) : int =
    case rk of
      OverZn zn =>
        let val m = Zn.modulus zn
        in
          Vector.foldl (fn (e, acc) =>
            case e of
              ZnElem x => acc + leeScalar (m, Zn.lift x)
            | GRElem _ => MathError.raiseError (MathError.RingMismatch, "RingCode.leeWeight", "element does not match Zn ring"))
            0 v
        end
    | OverGR gr =>
        let val pk = powInf (GR.prime gr, GR.precision gr)
        in
          Vector.foldl (fn (e, acc) =>
            case e of
              GRElem x =>
                Vector.foldl (fn (c, a) => a + leeScalar (pk, c)) acc (GR.toCoeffs (gr, x))
            | ZnElem _ => MathError.raiseError (MathError.RingMismatch, "RingCode.leeWeight", "element does not match GaloisRing"))
            0 v
        end

  fun euclideanWeight (rk : ring_kind, v : codeword) : int =
    case rk of
      OverZn zn =>
        let val m = Zn.modulus zn
        in
          Vector.foldl (fn (e, acc) =>
            case e of
              ZnElem x => let val w = leeScalar (m, Zn.lift x) in acc + w * w end
            | GRElem _ => MathError.raiseError (MathError.RingMismatch, "RingCode.euclideanWeight", "element does not match Zn ring"))
            0 v
        end
    | OverGR gr =>
        let val pk = powInf (GR.prime gr, GR.precision gr)
        in
          Vector.foldl (fn (e, acc) =>
            case e of
              GRElem x =>
                Vector.foldl (fn (c, a) => let val w = leeScalar (pk, c) in a + w * w end) acc (GR.toCoeffs (gr, x))
            | ZnElem _ => MathError.raiseError (MathError.RingMismatch, "RingCode.euclideanWeight", "element does not match GaloisRing"))
            0 v
        end

  fun macWilliamsHamming {ringOrder = m, length = n, card, weightDist} : weight_dist =
    LinCode.macWilliams {q = m, length = n, card = card, weightDist = weightDist}

  fun mapToWeightDist (mp : IntInf.int IntMap.map) : weight_dist =
    IntMap.toList mp

  fun directDist (bdg : CodeBudget.t, oper : string, c : t, wtFn : codeword -> int) : weight_dist =
    let
      val mp =
        foldCodewords (bdg, oper, c, fn (cw, m) =>
          let
            val w = wtFn cw
            val prev = Option.getOpt (IntMap.find (m, w), z0)
          in
            IntMap.insert (m, w, IntInf.+ (prev, z1))
          end, IntMap.empty)
    in
      mapToWeightDist mp
    end

  fun hammingWeightDistribution (bdg : CodeBudget.t) (c : t) : weight_dist =
    let
      val d = dual c
    in
      if IntInf.<= (cardinality c, cardinality d) then
        directDist (bdg, "RingCode.hammingWeightDistribution", c, hammingWeight)
      else
        let
          val dDist = directDist (bdg, "RingCode.hammingWeightDistribution", d, hammingWeight)
        in
          macWilliamsHamming {ringOrder = ringOrder c, length = length c, card = cardinality d, weightDist = dDist}
        end
    end

  fun leeWeightDistribution (bdg : CodeBudget.t) (c : t) : weight_dist =
    let val rk = ring c
    in directDist (bdg, "RingCode.leeWeightDistribution", c, fn cw => leeWeight (rk, cw)) end

  fun euclideanWeightDistribution (bdg : CodeBudget.t) (c : t) : weight_dist =
    let val rk = ring c
    in directDist (bdg, "RingCode.euclideanWeightDistribution", c, fn cw => euclideanWeight (rk, cw)) end

  fun minNonzeroFromDist (dist : weight_dist) : int =
    case List.find (fn (w, _) => w > 0) dist of
      NONE => 0
    | SOME (w, _) => w

  fun minimumHammingWeight (bdg : CodeBudget.t) (c : t) : int =
    minNonzeroFromDist (hammingWeightDistribution bdg c)

  fun minimumLeeWeight (bdg : CodeBudget.t) (c : t) : int =
    minNonzeroFromDist (leeWeightDistribution bdg c)

  fun minimumEuclideanWeight (bdg : CodeBudget.t) (c : t) : int =
    minNonzeroFromDist (euclideanWeightDistribution bdg c)

  (* ---- Complete weight enumerator and exact cyclotomic MacWilliams verification ---- *)

  fun compareIntVec (u : int vector, v : int vector) : order =
    let
      val lu = Vector.length u
      val lv = Vector.length v
      fun go i =
        if i >= lu then EQUAL
        else
          case Int.compare (Vector.sub (u, i), Vector.sub (v, i)) of
            EQUAL => go (i + 1)
          | ord => ord
    in
      case Int.compare (lu, lv) of
        EQUAL => go 0
      | ord => ord
    end

  structure CompMap = OrdMapFn (struct
    type ord_key = int vector
    val compare = compareIntVec
  end)

  fun allRingElems (bdg : CodeBudget.t, oper : string, rk : ring_kind) : elem vector =
    case rk of
      OverZn zn =>
        let
          val m = Zn.modulus zn
          val () = CodeBudget.checkCodeSize (bdg, oper, m)
          val mInt = IntInf.toInt m
        in
          Vector.tabulate (mInt, fn i => ZnElem (Zn.ofInt (zn, IntInf.fromInt i)))
        end
    | OverGR gr =>
        let
          val ord = GR.order gr
          val () = CodeBudget.checkCodeSize (bdg, oper, ord)
          val pk = IntInf.toInt (powInf (GR.prime gr, GR.precision gr))
          val deg = GR.degree gr
          val ordInt = IntInf.toInt ord
          fun elemAt idx =
            let
              fun build (d, rem, acc) =
                if d >= deg then GR.fromCoeffs (gr, Vector.fromList (List.rev acc))
                else build (d + 1, rem div pk, IntInf.fromInt (rem mod pk) :: acc)
            in
              GRElem (build (0, idx, []))
            end
        in
          Vector.tabulate (ordInt, elemAt)
        end

  fun elemEqual (ZnElem a, ZnElem b) = a = b
    | elemEqual (GRElem a, GRElem b) = a = b
    | elemEqual _ = false

  fun completeWeightEnumerator (bdg : CodeBudget.t) (c : t) : complete_weight_enum =
    let
      val elems = allRingElems (bdg, "RingCode.completeWeightEnumerator", ring c)
      val mInt = Vector.length elems
      fun idxOf (e : elem) : int =
        case e of
          ZnElem x => IntInf.toInt (Zn.lift x)
        | GRElem _ =>
            let
              fun lp i =
                if i >= mInt then 0
                else if elemEqual (Vector.sub (elems, i), e) then i
                else lp (i + 1)
            in lp 0 end
      val mp =
        foldCodewords (bdg, "RingCode.completeWeightEnumerator", c, fn (cw, acc) =>
          let
            val cnt = Array.array (mInt, 0)
            val () = Vector.app (fn e =>
              let val idx = idxOf e
              in Array.update (cnt, idx, Array.sub (cnt, idx) + 1) end) cw
            val key = Array.vector cnt
            val prev = Option.getOpt (CompMap.find (acc, key), z0)
          in
            CompMap.insert (acc, key, IntInf.+ (prev, z1))
          end, CompMap.empty)
    in
      {elements = elems, terms = CompMap.toList mp}
    end

  (* Compute exact m-th cyclotomic polynomial Phi_m(t) in Z[t] *)
  fun cyclotomicPoly (m : int) : IntPoly.t =
    let
      fun polyXMinus1 d =
        IntPoly.fromCoeffs (Vector.tabulate (d + 1, fn i =>
          if i = 0 then IntInf.~ z1 else if i = d then z1 else z0))
      val divs = FactorInt.divisors (IntInf.fromInt m)
      val numDivs = Vector.length divs
      val phis = Array.array (numDivs, IntPoly.one)
      fun fill i =
        if i >= numDivs then ()
        else
          let
            val d = IntInf.toInt (Vector.sub (divs, i))
            fun divLoop (j, cur) =
              if j >= i then cur
              else
                let val dj = IntInf.toInt (Vector.sub (divs, j))
                in
                  if d mod dj = 0 then
                    case IntPoly.exactDiv (cur, Array.sub (phis, j)) of
                      SOME q => divLoop (j + 1, q)
                    | NONE => divLoop (j + 1, cur)
                  else divLoop (j + 1, cur)
                end
          in
            Array.update (phis, i, divLoop (0, polyXMinus1 d));
            fill (i + 1)
          end
      val () = fill 0
    in
      Array.sub (phis, numDivs - 1)
    end

  (* Exact remainder of p(t) mod monic phi(t) in Z[t] *)
  fun polyModMonic (p : IntPoly.t, phi : IntPoly.t) : IntPoly.t =
    let
      val dPhi = IntPoly.degree phi
      val dP = IntPoly.degree p
    in
      if dP < dPhi then p
      else
        let
          val arr = Array.tabulate (dP + 1, fn i => IntPoly.coeff (p, i))
          fun step i =
            if i < dPhi then ()
            else
              let
                val lead = Array.sub (arr, i)
                val shift = i - dPhi
                fun subLoop j =
                  if j > dPhi then ()
                  else
                    (Array.update (arr, shift + j,
                       IntInf.- (Array.sub (arr, shift + j), IntInf.* (lead, IntPoly.coeff (phi, j))));
                     subLoop (j + 1))
              in
                if lead <> z0 then subLoop 0 else ();
                step (i - 1)
              end
          val () = step dP
        in
          IntPoly.fromCoeffs (Vector.tabulate (dPhi, fn i => Array.sub (arr, i)))
        end
    end

  (* Verify exact CWE MacWilliams over Z/mZ in Z[zeta_m] = Z[t]/(Phi_m(t)) *)
  fun verifyMacWilliamsComplete (bdg : CodeBudget.t) (c : t, cDual : t) : bool =
    case (c, cDual) of
      (RC (ZnRep r1), RC (ZnRep r2)) =>
        if #m r1 <> #m r2 orelse #n r1 <> #n r2 then false
        else
          let
            val m = IntInf.toInt (#m r1)
            val n = #n r1
            val numComps = Comb.binomial (IntInf.fromInt (n + m - 1), m - 1)
            val () = CodeBudget.checkCodeSize (bdg, "RingCode.verifyMacWilliamsComplete", numComps)
            val cweC = completeWeightEnumerator bdg c
            val cweD = completeWeightEnumerator bdg cDual
            val phi = cyclotomicPoly m
            val cardC = #card r1
            (* Precompute t^e mod Phi_m(t) for 0 <= e < m *)
            val tPows = Vector.tabulate (m, fn e =>
              let val mon = IntPoly.fromCoeffs (Vector.tabulate (e + 1, fn i => if i = e then z1 else z0))
              in polyModMonic (mon, phi) end)
            fun mulCy (a, b) = polyModMonic (IntPoly.mul (a, b), phi)
            (* Multiply polynomial-valued map by linear factor L_a(X) = sum_{u=0}^{m-1} zeta^{a*u} X_u *)
            fun mulLinear (mp : IntPoly.t CompMap.map, a : int) : IntPoly.t CompMap.map =
              CompMap.foldli (fn (comp, coef, accMp) =>
                let
                  fun addU (u, mp0) =
                    if u >= m then mp0
                    else
                      let
                        val comp' = Vector.tabulate (m, fn idx =>
                          if idx = u then Vector.sub (comp, idx) + 1 else Vector.sub (comp, idx))
                        val term = mulCy (coef, Vector.sub (tPows, (a * u) mod m))
                        val prev = Option.getOpt (CompMap.find (mp0, comp'), IntPoly.zero)
                        val sumP = IntPoly.add (prev, term)
                      in
                        addU (u + 1,
                          if IntPoly.isZero sumP then CompMap.remove (mp0, comp')
                          else CompMap.insert (mp0, comp', sumP))
                      end
                in
                  addU (0, accMp)
                end) CompMap.empty mp
            val zeroComp = Vector.tabulate (m, fn _ => 0)
            (* Accumulate sum_{comp in CWE(C)} count(comp) * prod_{a=0}^{m-1} L_a(X)^{comp_a} *)
            fun evalTerm ((comp, cnt), accMp) =
              let
                val init = CompMap.insert (CompMap.empty, zeroComp, IntPoly.const cnt)
                fun bySym (a, curMp) =
                  if a >= m then curMp
                  else
                    let
                      val mult = Vector.sub (comp, a)
                      fun rep (0, mp0) = mp0
                        | rep (r, mp0) = rep (r - 1, mulLinear (mp0, a))
                    in
                      bySym (a + 1, rep (mult, curMp))
                    end
                val termMp = bySym (0, init)
              in
                CompMap.foldli (fn (k, p, outMp) =>
                  let
                    val prev = Option.getOpt (CompMap.find (outMp, k), IntPoly.zero)
                    val s = IntPoly.add (prev, p)
                  in
                    if IntPoly.isZero s then CompMap.remove (outMp, k)
                    else CompMap.insert (outMp, k, s)
                  end) accMp termMp
              end
            val lhsMp = List.foldl evalTerm CompMap.empty (#terms cweC)
            val rhsMp = List.foldl (fn ((comp, cnt), mp) =>
              CompMap.insert (mp, comp, IntPoly.const (IntInf.* (cardC, cnt)))) CompMap.empty (#terms cweD)
            val lhsOk = CompMap.foldli (fn (k, p, ok) =>
              if not ok then false
              else
                let val expected = Option.getOpt (CompMap.find (rhsMp, k), IntPoly.zero)
                in p = expected end) true lhsMp
            val rhsOk = CompMap.foldli (fn (k, p, ok) =>
              if not ok then false
              else
                let val got = Option.getOpt (CompMap.find (lhsMp, k), IntPoly.zero)
                in got = p end) true rhsMp
          in
            lhsOk andalso rhsOk
          end
    | _ =>
        MathError.raiseError (MathError.Domain, "RingCode.verifyMacWilliamsComplete", "both codes must be defined over Zn")
end
