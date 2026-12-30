(* Linear `[n, k]` error-correcting codes over arbitrary finite fields
   `FiniteField.field` following Magma V2.30 Chapter `H165`.

   Implements: LIN_CODE *)
structure LinCode :> LIN_CODE =
struct
  structure FF = FiniteField
  structure MC = MatCtx
  structure PC = PolyCtx

  val z0 : IntInf.int = IntInf.fromInt 0
  val z1 : IntInf.int = IntInf.fromInt 1
  val z2 : IntInf.int = IntInf.fromInt 2

  type codeword = FF.elt vector
  type poly = FF.elt PC.poly
  type weight_dist = (int * IntInf.int) list

  type min_weight_result = {
    distance : int,
    witness : codeword option
  }

  type min_weight_partial = {
    lowerBound : int,
    upperBound : int,
    bestWitness : codeword option,
    nodesVisited : int
  }

  type aut_group = {
    generators : Perm.t list,
    order : IntInf.int,
    orbits : int list list
  }

  datatype t = C of {
    f : FF.field,
    n : int,
    k : int,
    gen : FF.elt MC.mat,
    pivots : int vector,
    parity : FF.elt MC.mat
  }

  type standard_form = {
    code : t,
    perm : Perm.t,
    generator : FF.elt MC.mat,
    parityCheck : FF.elt MC.mat
  }

  type bklc_entry = {
    q : IntInf.int,
    n : int,
    k : int,
    dMin : int,
    dMax : int
  }

  type bklc_hook = IntInf.int * int * int -> bklc_entry option

  (* ---- Small integer and finite-field utilities ---- *)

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
      in
        go (b, e, z1)
      end

  fun powInfChecked (b : IntInf.int, e : int, cap : IntInf.int) : IntInf.int option =
    if e < 0 then NONE
    else if e = 0 then if IntInf.<= (z1, cap) then SOME z1 else NONE
    else if b = z0 then SOME z0
    else if b = z1 then if IntInf.<= (z1, cap) then SOME z1 else NONE
    else
      let
        fun go (base, k, acc) =
          if IntInf.> (acc, cap) then NONE
          else if k = 0 then SOME acc
          else
            let
              val acc' = if k mod 2 = 1 then IntInf.* (acc, base) else acc
            in
              if IntInf.> (acc', cap) then NONE
              else
                let val k' = k div 2
                in
                  if k' = 0 then SOME acc'
                  else
                    let val base2 = IntInf.* (base, base)
                    in go (base2, k', acc') end
                end
            end
      in
        go (b, e, z1)
      end

  fun sameField (f1 : FF.field, f2 : FF.field) : bool =
    FF.prime f1 = FF.prime f2 andalso
    FF.degree f1 = FF.degree f2 andalso
    FF.modulusPoly f1 = FF.modulusPoly f2

  fun requireSameField (oper : string, f1 : FF.field, f2 : FF.field) : unit =
    if sameField (f1, f2) then ()
    else MathError.raiseError (MathError.RingMismatch, oper, "codes are defined over different finite fields")

  fun emptyMat () : FF.elt MC.mat = Vector.fromList []

  fun identityMat (f : FF.field, n : int) : FF.elt MC.mat =
    let
      val zeroE = FF.zero f
      val oneE = FF.one f
    in
      Vector.tabulate (n, fn i =>
        Vector.tabulate (n, fn j => if i = j then oneE else zeroE))
    end

  fun validateRect (oper : string, m : FF.elt MC.mat) : int * int =
    let
      val r = Vector.length m
    in
      if r = 0 then (0, 0)
      else
        let
          val c = Vector.length (Vector.sub (m, 0))
          fun chk i =
            if i >= r then ()
            else if Vector.length (Vector.sub (m, i)) <> c then
              MathError.raiseError (MathError.DimensionMismatch, oper, "ragged generator or parity-check matrix")
            else chk (i + 1)
        in
          chk 1;
          MathBudget.checkMatrixDim (MathBudget.default, oper, r, c);
          (r, c)
        end
    end

  fun rrefRows (f : FF.field, n : int, rows : FF.elt MC.mat) : FF.elt MC.mat * int vector =
    let
      val r = Vector.length rows
    in
      if r = 0 orelse n = 0 then (emptyMat (), Vector.fromList [])
      else
        let
          val ctx = FF.fieldCtx f
          val {echelon, pivots, rank, ...} = MC.echelonForm ctx rows
          val trimmed = Vector.tabulate (rank, fn i => Vector.sub (echelon, i))
        in
          (trimmed, pivots)
        end
    end

  fun parityFromRref (f : FF.field, n : int, gen : FF.elt MC.mat, pivots : int vector) : FF.elt MC.mat =
    let
      val k = Vector.length gen
    in
      if k = n then emptyMat ()
      else if k = 0 then identityMat (f, n)
      else
        let
          val zeroE = FF.zero f
          val oneE = FF.one f
          val isPiv = Array.array (n, false)
          val () = Vector.app (fn p => Array.update (isPiv, p, true)) pivots
          val nonPivs =
            let
              fun go (j, acc) =
                if j >= n then Vector.fromList (List.rev acc)
                else if Array.sub (isPiv, j) then go (j + 1, acc)
                else go (j + 1, j :: acc)
            in go (0, []) end
          val rawH = Vector.tabulate (Vector.length nonPivs, fn idx =>
            let
              val q = Vector.sub (nonPivs, idx)
              val arr = Array.array (n, zeroE)
              val () = Array.update (arr, q, oneE)
              fun fill i =
                if i >= k then ()
                else
                  let
                    val p = Vector.sub (pivots, i)
                    val gij = Vector.sub (Vector.sub (gen, i), q)
                  in
                    Array.update (arr, p, FF.neg (f, gij));
                    fill (i + 1)
                  end
              val () = fill 0
            in
              Array.vector arr
            end)
          val (hRref, _) = rrefRows (f, n, rawH)
        in
          hRref
        end
    end

  fun pivotsOfRref (rows : FF.elt MC.mat) : int vector =
    Vector.tabulate (Vector.length rows, fn i =>
      let
        val row = Vector.sub (rows, i)
        val n = Vector.length row
        fun find j =
          if j >= n then ~1
          else if not (FF.isZero (Vector.sub (row, j))) then j
          else find (j + 1)
      in
        find 0
      end)

  fun buildFromRows (f : FF.field, n : int, rows : FF.elt MC.mat) : t =
    let
      val (gen, pivots) = rrefRows (f, n, rows)
      val k = Vector.length gen
      val parity = parityFromRref (f, n, gen, pivots)
    in
      C {f = f, n = n, k = k, gen = gen, pivots = pivots, parity = parity}
    end

  fun dotProd (f : FF.field, u : codeword, v : codeword) : FF.elt =
    let
      val n = Vector.length u
      fun go (i, acc) =
        if i >= n then acc
        else
          let
            val a = Vector.sub (u, i)
            val b = Vector.sub (v, i)
          in
            if FF.isZero a orelse FF.isZero b then go (i + 1, acc)
            else go (i + 1, FF.add (f, acc, FF.mul (f, a, b)))
          end
    in
      go (0, FF.zero f)
    end

  fun allFieldElems (f : FF.field, cap : int) : FF.elt vector =
    let
      val q = FF.order f
      val () =
        if IntInf.> (q, IntInf.fromInt cap) then
          MathError.raiseError (MathError.Budget, "LinCode", "field size exceeds enumeration cap")
        else ()
      val p = FF.prime f
      val d = FF.degree f
      val pInt = IntInf.toInt p
      val qInt = IntInf.toInt q
      fun elemAt idx =
        let
          fun coeffs (j, rem, acc) =
            if j >= d then Vector.fromList (List.rev acc)
            else coeffs (j + 1, rem div pInt, IntInf.fromInt (rem mod pInt) :: acc)
        in
          FF.fromCoeffs (f, coeffs (0, idx, []))
        end
    in
      Vector.tabulate (qInt, elemAt)
    end

  fun nonZeroFieldElems (f : FF.field, cap : int) : FF.elt vector =
    let
      val all = allFieldElems (f, cap)
    in
      Vector.tabulate (Vector.length all - 1, fn i => Vector.sub (all, i + 1))
    end

  (* ---- Core construction and inspection ---- *)

  fun fromGeneratorMatrix (f : FF.field, g : FF.elt MC.mat) : t =
    let
      val (_, n) = validateRect ("LinCode.fromGeneratorMatrix", g)
    in
      buildFromRows (f, n, g)
    end

  fun zeroCode (f : FF.field, n : int) : t =
    if n < 0 then
      MathError.raiseError (MathError.Domain, "LinCode.zeroCode", "code length must be >= 0")
    else
      (MathBudget.checkMatrixDim (MathBudget.default, "LinCode.zeroCode", n, n);
       C {f = f, n = n, k = 0, gen = emptyMat (), pivots = Vector.fromList [], parity = identityMat (f, n)})

  fun universeCode (f : FF.field, n : int) : t =
    if n < 0 then
      MathError.raiseError (MathError.Domain, "LinCode.universeCode", "code length must be >= 0")
    else
      (MathBudget.checkMatrixDim (MathBudget.default, "LinCode.universeCode", n, n);
       C {f = f, n = n, k = n, gen = identityMat (f, n),
          pivots = Vector.tabulate (n, fn i => i), parity = emptyMat ()})

  fun dual (C {f, n, k, gen, parity, ...}) : t =
    C {
      f = f,
      n = n,
      k = n - k,
      gen = parity,
      pivots = pivotsOfRref parity,
      parity = gen
    }

  fun fromParityCheckMatrix (f : FF.field, h : FF.elt MC.mat) : t =
    let
      val (r, n) = validateRect ("LinCode.fromParityCheckMatrix", h)
    in
      if r = 0 then zeroCode (f, 0)
      else dual (buildFromRows (f, n, h))
    end

  fun repetitionCode (f : FF.field, n : int) : t =
    if n < 1 then
      MathError.raiseError (MathError.Domain, "LinCode.repetitionCode", "length must be >= 1")
    else
      (MathBudget.checkMatrixDim (MathBudget.default, "LinCode.repetitionCode", 1, n);
       let val row = Vector.tabulate (n, fn _ => FF.one f)
       in buildFromRows (f, n, Vector.fromList [row]) end)

  fun evenWeightCode (f : FF.field, n : int) : t =
    if n < 1 then
      MathError.raiseError (MathError.Domain, "LinCode.evenWeightCode", "length must be >= 1")
    else
      dual (repetitionCode (f, n))

  fun field (C {f, ...}) = f
  fun length (C {n, ...}) = n
  fun dimension (C {k, ...}) = k
  fun redundancy (C {n, k, ...}) = n - k
  fun cardinality (C {f, k, ...}) = powInf (FF.order f, k)

  fun rate (C {n, k, ...}) =
    if n = 0 then Rational.zero
    else Rational.make (IntInf.fromInt k, IntInf.fromInt n)

  fun generatorMatrix (C {gen, ...}) = gen
  fun parityCheckMatrix (C {parity, ...}) = parity
  fun pivots (C {pivots, ...}) = pivots

  fun equal (C c1, C c2) : bool =
    sameField (#f c1, #f c2) andalso
    #n c1 = #n c2 andalso
    #k c1 = #k c2 andalso
    #gen c1 = #gen c2

  fun member (C {f, n, parity, ...}, v : codeword) : bool =
    if Vector.length v <> n then false
    else
      let
        val m = Vector.length parity
        fun chk i =
          if i >= m then true
          else if FF.isZero (dotProd (f, v, Vector.sub (parity, i))) then chk (i + 1)
          else false
      in
        chk 0
      end

  fun isSubcode (subC as C s, supC as C sup) : bool =
    sameField (#f s, #f sup) andalso
    #n s = #n sup andalso
    #k s <= #k sup andalso
    let
      fun chk i =
        if i >= #k s then true
        else if member (supC, Vector.sub (#gen s, i)) then chk (i + 1)
        else false
    in
      chk 0
    end

  fun encode (C {f, n, k, gen, ...}, msg : codeword) : codeword =
    if Vector.length msg <> k then
      MathError.raiseError (MathError.DimensionMismatch, "LinCode.encode", "message length <> code dimension")
    else
      let
        val arr = Array.array (n, FF.zero f)
        fun addRow i =
          if i >= k then ()
          else
            let val ci = Vector.sub (msg, i)
            in
              if FF.isZero ci then addRow (i + 1)
              else
                let
                  val row = Vector.sub (gen, i)
                  fun col j =
                    if j >= n then ()
                    else
                      let val gij = Vector.sub (row, j)
                      in
                        if not (FF.isZero gij) then
                          Array.update (arr, j, FF.add (f, Array.sub (arr, j), FF.mul (f, ci, gij)))
                        else ();
                        col (j + 1)
                      end
                in
                  col 0;
                  addRow (i + 1)
                end
            end
      in
        addRow 0;
        Array.vector arr
      end

  fun syndrome (C {f, n, parity, ...}, v : codeword) : codeword =
    if Vector.length v <> n then
      MathError.raiseError (MathError.DimensionMismatch, "LinCode.syndrome", "vector length <> code length")
    else
      Vector.tabulate (Vector.length parity, fn i => dotProd (f, v, Vector.sub (parity, i)))

  fun hammingWeight (v : codeword) : int =
    Vector.foldl (fn (x, acc) => if FF.isZero x then acc else acc + 1) 0 v

  fun hammingDistance (u : codeword, v : codeword) : int =
    let
      val n = Vector.length u
    in
      if Vector.length v <> n then
        MathError.raiseError (MathError.DimensionMismatch, "LinCode.hammingDistance", "vector lengths differ")
      else
        let
          fun go (i, acc) =
            if i >= n then acc
            else if Vector.sub (u, i) = Vector.sub (v, i) then go (i + 1, acc)
            else go (i + 1, acc + 1)
        in
          go (0, 0)
        end
    end

  fun applyPerm (p : Perm.t, v : codeword) : codeword =
    let
      val n = Vector.length v
    in
      if Perm.degree p <> n then
        MathError.raiseError (MathError.DimensionMismatch, "LinCode.applyPerm", "permutation degree <> vector length")
      else
        let
          val pInv = Perm.inv p
        in
          Vector.tabulate (n, fn j => Vector.sub (v, Perm.apply (pInv, j + 1) - 1))
        end
    end

  fun permuteCode (p : Perm.t, C {f, n, gen, ...}) : t =
    if Perm.degree p <> n then
      MathError.raiseError (MathError.DimensionMismatch, "LinCode.permuteCode", "permutation degree <> code length")
    else
      let
        val pRows = Vector.map (fn row => applyPerm (p, row)) gen
      in
        buildFromRows (f, n, pRows)
      end

  fun standardForm (c as C {f, n, k, pivots, ...}) : standard_form =
    let
      val isPiv = Array.array (n, false)
      val () = Vector.app (fn p => Array.update (isPiv, p, true)) pivots
      val imgArr = Array.array (n, 0)
      val () = Vector.appi (fn (newIdx, oldCol) => Array.update (imgArr, oldCol, newIdx + 1)) pivots
      fun fillRest (oldCol, nextNew) =
        if oldCol >= n then ()
        else if Array.sub (isPiv, oldCol) then fillRest (oldCol + 1, nextNew)
        else (Array.update (imgArr, oldCol, nextNew + 1); fillRest (oldCol + 1, nextNew + 1))
      val () = fillRest (0, k)
      val perm = Perm.fromImages (Array.vector imgArr)
      val stdCode = permuteCode (perm, c)
      val C {gen = stdG, ...} = stdCode
      (* Build exact systematic [-A^T | I_{n-k}] parity check *)
      val zeroE = FF.zero f
      val oneE = FF.one f
      val stdH = Vector.tabulate (n - k, fn r =>
        Vector.tabulate (n, fn col =>
          if col < k then FF.neg (f, Vector.sub (Vector.sub (stdG, col), k + r))
          else if col - k = r then oneE
          else zeroE))
    in
      {code = stdCode, perm = perm, generator = stdG, parityCheck = stdH}
    end

  (* ---- Duals and structural constructions ---- *)

  fun isSelfOrthogonal (c : t) : bool = isSubcode (c, dual c)

  fun isSelfDual (c as C {n, k, ...}) : bool =
    2 * k = n andalso isSelfOrthogonal c

  fun makeCoordMask (oper : string, n : int, coords : int list) : bool vector =
    let
      val mask = Array.array (n, false)
      val () = List.app (fn j =>
        if j < 0 orelse j >= n then
          MathError.raiseError (MathError.Domain, oper, "coordinate index out of range")
        else Array.update (mask, j, true)) coords
    in
      Array.vector mask
    end

  fun puncture (C {f, n, gen, ...}, coords : int list) : t =
    let
      val mask = makeCoordMask ("LinCode.puncture", n, coords)
      val keepCols =
        let
          fun go (j, acc) =
            if j >= n then Vector.fromList (List.rev acc)
            else if Vector.sub (mask, j) then go (j + 1, acc)
            else go (j + 1, j :: acc)
        in go (0, []) end
      val n' = Vector.length keepCols
      val rows' = Vector.map (fn row =>
        Vector.tabulate (n', fn i => Vector.sub (row, Vector.sub (keepCols, i)))) gen
    in
      buildFromRows (f, n', rows')
    end

  fun shorten (c as C {f, n, ...}, coords : int list) : t =
    let
      (* Duality identity: shorten(C, S) = dual(puncture(dual C, S)) *)
      val _ = makeCoordMask ("LinCode.shorten", n, coords)
    in
      dual (puncture (dual c, coords))
    end

  fun extend (C {f, n, gen, ...}) : t =
    let
      val rows' = Vector.map (fn row =>
        let
          val s = Vector.foldl (fn (x, acc) => FF.add (f, acc, x)) (FF.zero f) row
          val last = FF.neg (f, s)
        in
          Vector.tabulate (n + 1, fn j => if j < n then Vector.sub (row, j) else last)
        end) gen
    in
      buildFromRows (f, n + 1, rows')
    end

  fun plotkin (C c1, C c2) : t =
    let
      val () = requireSameField ("LinCode.plotkin", #f c1, #f c2)
      val f = #f c1
      val n = #n c1
      val () =
        if #n c2 <> n then
          MathError.raiseError (MathError.DimensionMismatch, "LinCode.plotkin", "codes must have equal length")
        else ()
      val zeroE = FF.zero f
      val rows1 = List.tabulate (#k c1, fn i =>
        let val u = Vector.sub (#gen c1, i)
        in Vector.tabulate (2 * n, fn j => Vector.sub (u, j mod n)) end)
      val rows2 = List.tabulate (#k c2, fn i =>
        let val v = Vector.sub (#gen c2, i)
        in Vector.tabulate (2 * n, fn j => if j < n then zeroE else Vector.sub (v, j - n)) end)
    in
      buildFromRows (f, 2 * n, Vector.fromList (rows1 @ rows2))
    end

  fun directSum (C c1, C c2) : t =
    let
      val () = requireSameField ("LinCode.directSum", #f c1, #f c2)
      val f = #f c1
      val n1 = #n c1
      val n2 = #n c2
      val n = n1 + n2
      val zeroE = FF.zero f
      val rows1 = List.tabulate (#k c1, fn i =>
        let val r = Vector.sub (#gen c1, i)
        in Vector.tabulate (n, fn j => if j < n1 then Vector.sub (r, j) else zeroE) end)
      val rows2 = List.tabulate (#k c2, fn i =>
        let val r = Vector.sub (#gen c2, i)
        in Vector.tabulate (n, fn j => if j < n1 then zeroE else Vector.sub (r, j - n1)) end)
    in
      buildFromRows (f, n, Vector.fromList (rows1 @ rows2))
    end

  fun sum (C c1, C c2) : t =
    let
      val () = requireSameField ("LinCode.sum", #f c1, #f c2)
      val () =
        if #n c1 <> #n c2 then
          MathError.raiseError (MathError.DimensionMismatch, "LinCode.sum", "codes must have equal length")
        else ()
      val allRows =
        List.tabulate (#k c1, fn i => Vector.sub (#gen c1, i)) @
        List.tabulate (#k c2, fn i => Vector.sub (#gen c2, i))
    in
      buildFromRows (#f c1, #n c1, Vector.fromList allRows)
    end

  fun intersect (c1 as C r1, c2 as C r2) : t =
    let
      val () = requireSameField ("LinCode.intersect", #f r1, #f r2)
      val () =
        if #n r1 <> #n r2 then
          MathError.raiseError (MathError.DimensionMismatch, "LinCode.intersect", "codes must have equal length")
        else ()
    in
      dual (sum (dual c1, dual c2))
    end

  fun hull (c : t) : t = intersect (c, dual c)

  fun subcode (c as C {f, n, ...}, gens : codeword list) : t =
    let
      val () = List.app (fn v =>
        if not (member (c, v)) then
          MathError.raiseError (MathError.Domain, "LinCode.subcode", "generator is not a codeword of ambient code")
        else ()) gens
    in
      buildFromRows (f, n, Vector.fromList gens)
    end

  (* ---- Algebraic code families ---- *)

  fun hammingCode (f : FF.field, r : int) : t =
    if r < 2 then
      MathError.raiseError (MathError.Domain, "LinCode.hammingCode", "redundancy r must be >= 2")
    else
      let
        val q = FF.order f
        val q1 = IntInf.- (q, z1)
        val cap = IntInf.fromInt (#maxMatrixDim MathBudget.default)
        val nInfOpt =
          case powInfChecked (q, r, IntInf.+ (IntInf.* (cap, q1), z1)) of
            NONE => NONE
          | SOME qr => SOME (IntInf.quot (IntInf.- (qr, z1), q1))
        val n =
          case nInfOpt of
            NONE => MathError.raiseError (MathError.Budget, "LinCode.hammingCode", "Hamming code length exceeds matrix budget")
          | SOME nInf =>
              if IntInf.> (nInf, cap) then
                MathError.raiseError (MathError.Budget, "LinCode.hammingCode", "Hamming code length exceeds matrix budget")
              else IntInf.toInt nInf
        val elems = allFieldElems (f, #maxMatrixDim MathBudget.default + 1)
        val qInt = Vector.length elems
        val zeroE = FF.zero f
        val oneE = FF.one f
        (* Generate all projective points of PG(r-1, q): first nonzero entry = 1 *)
        val cols = DynArray.new (n, Vector.fromList [])
        fun genCols leadPos =
          if leadPos >= r then ()
          else
            let
              val cur = Array.array (r, zeroE)
              val () = Array.update (cur, leadPos, oneE)
              fun fillTail pos =
                if pos >= r then DynArray.push (cols, Array.vector cur)
                else
                  let
                    fun loop i =
                      if i >= qInt then ()
                      else (Array.update (cur, pos, Vector.sub (elems, i)); fillTail (pos + 1); loop (i + 1))
                  in loop 0 end
            in
              fillTail (leadPos + 1);
              genCols (leadPos + 1)
            end
        val () = genCols 0
        val colVec = DynArray.toVector cols
        val nActual = Vector.length colVec
        val hMat = Vector.tabulate (r, fn i =>
          Vector.tabulate (nActual, fn j => Vector.sub (Vector.sub (colVec, j), i)))
      in
        fromParityCheckMatrix (f, hMat)
      end

  fun simplexCode (f : FF.field, r : int) : t =
    dual (hammingCode (f, r))

  fun polyXMinusLambda (f : FF.field, n : int, lambda : FF.elt) : poly =
    let
      val zeroE = FF.zero f
      val oneE = FF.one f
      val negL = FF.neg (f, lambda)
    in
      Vector.tabulate (n + 1, fn i =>
        if i = 0 then negL
        else if i = n then oneE
        else zeroE)
    end

  fun constacyclicCode (f : FF.field, n : int, lambda : FF.elt, genPoly : poly) : t =
    if n < 1 then
      MathError.raiseError (MathError.Domain, "LinCode.constacyclicCode", "length must be >= 1")
    else if FF.isZero lambda then
      MathError.raiseError (MathError.Domain, "LinCode.constacyclicCode", "constacyclic scalar lambda must be nonzero")
    else
      let
        val () = MathBudget.checkMatrixDim (MathBudget.default, "LinCode.constacyclicCode", n, n)
        val fctx = FF.fieldCtx f
        val rctx = #ring fctx
        val gNorm = PC.normalize rctx genPoly
        val xnMinusL = polyXMinusLambda (f, n, lambda)
        val g = PC.gcd fctx (gNorm, xnMinusL)
        val degG = PC.degree g
      in
        if degG < 0 orelse degG >= n then zeroCode (f, n)
        else
          let
            val k = n - degG
            val zeroE = FF.zero f
            fun coeffAt (p, i) = if i < Vector.length p then Vector.sub (p, i) else zeroE
            (* Shift polynomial x^s * g(x) mod (x^n - lambda) has degree < n already for 0 <= s < k *)
            val rows = Vector.tabulate (k, fn s =>
              Vector.tabulate (n, fn j =>
                if j >= s andalso j - s <= degG then coeffAt (g, j - s) else zeroE))
          in
            buildFromRows (f, n, rows)
          end
      end

  fun cyclicCode (f : FF.field, n : int, genPoly : poly) : t =
    constacyclicCode (f, n, FF.one f, genPoly)

  fun gf2 () : FF.field = FF.init (z2, 1)
  fun gf3 () : FF.field = FF.init (IntInf.fromInt 3, 1)

  fun binaryGolay23 () : t =
    let
      val f2 = gf2 ()
      val o0 = FF.zero f2
      val o1 = FF.one f2
      (* g(x) = 1 + x + x^5 + x^6 + x^7 + x^9 + x^11 divides x^23 - 1 *)
      val g = Vector.fromList [o1, o1, o0, o0, o0, o1, o1, o1, o0, o1, o0, o1]
    in
      cyclicCode (f2, 23, g)
    end

  fun binaryGolay24 () : t = extend (binaryGolay23 ())

  fun ternaryGolay11 () : t =
    let
      val f3 = gf3 ()
      val e0 = FF.ofInt (f3, z0)
      val e1 = FF.ofInt (f3, z1)
      val e2 = FF.ofInt (f3, z2)
      (* g(x) = 2 + x^2 + 2 x^3 + x^4 + x^5 divides x^11 - 1 over F_3 *)
      val g = Vector.fromList [e2, e0, e1, e2, e1, e1]
    in
      cyclicCode (f3, 11, g)
    end

  fun ternaryGolay12 () : t = extend (ternaryGolay11 ())

  fun multOrderMod (q : IntInf.int, n : int) : int =
    let
      val nInf = IntInf.fromInt n
      fun go (m, cur) =
        if m > n then
          MathError.raiseError (MathError.Domain, "LinCode", "length must be coprime to field order")
        else if cur = z1 then m
        else go (m + 1, IntInf.mod (IntInf.* (cur, q), nInf))
    in
      if n = 1 then 1
      else go (1, IntInf.mod (q, nInf))
    end

  (* Minimal polynomial of beta in extF over baseF (with emb : baseF -> extF and invEmb) *)
  fun minPolyOverSubfield (baseF : FF.field, extF : FF.field, invEmb : FF.morphism, beta : FF.elt) : poly =
    let
      val q = FF.order baseF
      val extRctx = #ring (FF.fieldCtx extF)
      fun collectConjs (cur, acc) =
        let
          val next = FF.pow (extF, cur, q)
        in
          if next = beta then List.rev (cur :: acc)
          else collectConjs (next, cur :: acc)
        end
      val conjs = collectConjs (beta, [])
      val polyExt = PC.fromRoots extRctx conjs
    in
      Vector.map (fn c => FF.applyMap (invEmb, c)) polyExt
    end

  fun bchCode {field = f : FF.field, length = n : int, delta : int, b : int} : t =
    if n < 1 orelse delta < 1 orelse delta > n orelse b < 0 then
      MathError.raiseError (MathError.Domain, "LinCode.bchCode", "invalid BCH parameters")
    else
      let
        val q = FF.order f
        val () =
          if FactorInt.gcd (q, IntInf.fromInt n) <> z1 then
            MathError.raiseError (MathError.Domain, "LinCode.bchCode", "length must be coprime to field order")
          else ()
        val () = MathBudget.checkMatrixDim (MathBudget.default, "LinCode.bchCode", n, n)
        val m = multOrderMod (q, n)
        val p = FF.prime f
        val baseDeg = FF.degree f
        val extDeg = baseDeg * m
        val () = MathBudget.checkDegree (MathBudget.default, "LinCode.bchCode", extDeg)
        val extF = if m = 1 then f else FF.init (p, extDeg)
        val emb = FF.embed (f, extF)
        val invEmb = FF.invMap emb
        val {gen = prim, ...} = FF.primRoot extF
        val exp = IntInf.quot (IntInf.- (FF.order extF, z1), IntInf.fromInt n)
        val alpha = FF.pow (extF, prim, exp)
        val fctx = FF.fieldCtx f
        fun buildGen (j, accG) =
          if j > b + delta - 2 then accG
          else
            let
              val root = FF.pow (extF, alpha, IntInf.fromInt j)
              val mj = minPolyOverSubfield (f, extF, invEmb, root)
            in
              buildGen (j + 1, PC.lcm fctx (accG, mj))
            end
        val g = buildGen (b, Vector.fromList [FF.one f])
      in
        cyclicCode (f, n, g)
      end

  fun reedSolomonCode (f : FF.field, d : int) : t =
    let
      val q = FF.order f
    in
      if IntInf.< (q, IntInf.fromInt 3) then
        MathError.raiseError (MathError.Domain, "LinCode.reedSolomonCode", "field order must be >= 3")
      else
        let
          val nInf = IntInf.- (q, z1)
          val () =
            if IntInf.> (nInf, IntInf.fromInt (#maxMatrixDim MathBudget.default)) then
              MathError.raiseError (MathError.Budget, "LinCode.reedSolomonCode", "Reed-Solomon length exceeds matrix budget")
            else ()
          val n = IntInf.toInt nInf
        in
          if d < 1 orelse d > n then
            MathError.raiseError (MathError.Domain, "LinCode.reedSolomonCode", "designed distance must lie in 1 .. q - 1")
          else
            let
              val {gen = alpha, ...} = FF.primRoot f
              val rctx = #ring (FF.fieldCtx f)
              val roots = List.tabulate (d - 1, fn i => FF.pow (f, alpha, IntInf.fromInt (i + 1)))
              val g = PC.fromRoots rctx roots
            in
              cyclicCode (f, n, g)
            end
        end
    end

  fun generalizedReedSolomon (f : FF.field, {evalPoints, multipliers, dimension = k}) : t =
    let
      val n = Vector.length evalPoints
      val () =
        if Vector.length multipliers <> n then
          MathError.raiseError (MathError.DimensionMismatch, "LinCode.generalizedReedSolomon", "evalPoints and multipliers lengths differ")
        else if k < 0 orelse k > n then
          MathError.raiseError (MathError.Domain, "LinCode.generalizedReedSolomon", "dimension must lie in 0 .. n")
        else ()
      val () = MathBudget.checkMatrixDim (MathBudget.default, "LinCode.generalizedReedSolomon", k, n)
      (* Verify all evalPoints are distinct and all multipliers are nonzero *)
      fun chk i =
        if i >= n then ()
        else
          let
            val ai = Vector.sub (evalPoints, i)
            val vi = Vector.sub (multipliers, i)
            fun dup j =
              if j >= n then ()
              else if Vector.sub (evalPoints, j) = ai then
                MathError.raiseError (MathError.Domain, "LinCode.generalizedReedSolomon", "evaluation points must be distinct")
              else dup (j + 1)
          in
            if FF.isZero vi then
              MathError.raiseError (MathError.Domain, "LinCode.generalizedReedSolomon", "multipliers must be nonzero")
            else (dup (i + 1); chk (i + 1))
          end
      val () = chk 0
    in
      if k = 0 then zeroCode (f, n)
      else
        let
          val rows = Vector.tabulate (k, fn deg =>
            Vector.tabulate (n, fn j =>
              FF.mul (f, Vector.sub (multipliers, j),
                      FF.pow (f, Vector.sub (evalPoints, j), IntInf.fromInt deg))))
        in
          buildFromRows (f, n, rows)
        end
    end

  fun reedMullerCode (r : int, m : int) : t =
    if m < 0 orelse r < 0 orelse r > m then
      MathError.raiseError (MathError.Domain, "LinCode.reedMullerCode", "require 0 <= r <= m")
    else
      let
        val nInf = powInf (z2, m)
        val () =
          if IntInf.> (nInf, IntInf.fromInt (#maxMatrixDim MathBudget.default)) then
            MathError.raiseError (MathError.Budget, "LinCode.reedMullerCode", "Reed-Muller length 2^m exceeds matrix budget")
          else ()
        val n = IntInf.toInt nInf
        val f2 = gf2 ()
        val o0 = FF.zero f2
        val o1 = FF.one f2
        val masks =
          let
            fun collect (mask, acc) =
              if mask >= n then List.rev acc
              else
                let
                  fun popcnt (x, c) = if x = 0 then c else popcnt (x div 2, c + (x mod 2))
                in
                  if popcnt (mask, 0) <= r then collect (mask + 1, mask :: acc)
                  else collect (mask + 1, acc)
                end
          in
            collect (0, [])
          end
        fun evalMonomial (mask, pt) : FF.elt =
          let
            val wm = Word.fromInt mask
            val wp = Word.fromInt pt
          in
            if Word.andb (wm, wp) = wm then o1 else o0
          end
        val rows = Vector.fromList (List.map (fn mask =>
          Vector.tabulate (n, fn pt => evalMonomial (mask, pt))) masks)
      in
        buildFromRows (f2, n, rows)
      end

  fun quadraticResidueCode (f : FF.field, p : int) : t =
    let
      val pInf = IntInf.fromInt p
    in
      if p < 3 orelse not (Prime.isPrime pInf) then
        MathError.raiseError (MathError.NotPrime, "LinCode.quadraticResidueCode", "length p must be an odd prime")
      else
        let
          val q = FF.order f
          val qModP = IntInf.mod (q, pInf)
          val () =
            if qModP = z0 then
              MathError.raiseError (MathError.Domain, "LinCode.quadraticResidueCode", "p must not divide field order")
            else ()
          (* Check Legendre symbol (q / p) = 1 via Euler criterion q^((p-1)/2) = 1 mod p *)
          fun powModInf (base, e, m) =
            let
              fun go (b, k, acc) =
                if k = 0 then acc
                else
                  let val acc' = if k mod 2 = 1 then IntInf.mod (IntInf.* (acc, b), m) else acc
                  in go (IntInf.mod (IntInf.* (b, b), m), k div 2, acc') end
            in go (IntInf.mod (base, m), e, z1) end
          val leg = powModInf (qModP, (p - 1) div 2, pInf)
          val () =
            if leg <> z1 then
              MathError.raiseError (MathError.Domain, "LinCode.quadraticResidueCode", "field order must be a quadratic residue mod p")
            else ()
          val () = MathBudget.checkMatrixDim (MathBudget.default, "LinCode.quadraticResidueCode", p, p)
          val m = multOrderMod (q, p)
          val extDeg = FF.degree f * m
          val () = MathBudget.checkDegree (MathBudget.default, "LinCode.quadraticResidueCode", extDeg)
          val extF = if m = 1 then f else FF.init (FF.prime f, extDeg)
          val emb = FF.embed (f, extF)
          val invEmb = FF.invMap emb
          val {gen = prim, ...} = FF.primRoot extF
          val exp = IntInf.quot (IntInf.- (FF.order extF, z1), pInf)
          val zeta = FF.pow (extF, prim, exp)
          (* Quadratic residues modulo p *)
          val isQr = Array.array (p, false)
          fun markQr a =
            if a > (p - 1) div 2 then ()
            else (Array.update (isQr, (a * a) mod p, true); markQr (a + 1))
          val () = markQr 1
          val qrRoots =
            let
              fun go (r, acc) =
                if r >= p then List.rev acc
                else if Array.sub (isQr, r) then go (r + 1, FF.pow (extF, zeta, IntInf.fromInt r) :: acc)
                else go (r + 1, acc)
            in go (1, []) end
          val gExt = PC.fromRoots (#ring (FF.fieldCtx extF)) qrRoots
          val gBase = Vector.map (fn c => FF.applyMap (invEmb, c)) gExt
        in
          cyclicCode (f, p, gBase)
        end
    end

  fun classicalGoppaCode {baseField, extField, goppaPoly, support} : t =
    let
      val p = FF.prime baseField
      val baseDeg = FF.degree baseField
      val extDeg = FF.degree extField
      val () =
        if p <> FF.prime extField orelse extDeg mod baseDeg <> 0 then
          MathError.raiseError (MathError.Domain, "LinCode.classicalGoppaCode", "baseField does not embed into extField")
        else ()
      val r = extDeg div baseDeg
      val emb = FF.embed (baseField, extField)
      val extFctx = FF.fieldCtx extField
      val extRctx = #ring extFctx
      val gNorm = PC.normalize extRctx goppaPoly
      val tDeg = PC.degree gNorm
      val n = Vector.length support
      val () =
        if tDeg < 1 then
          MathError.raiseError (MathError.Domain, "LinCode.classicalGoppaCode", "Goppa polynomial must have degree >= 1")
        else if n < 1 then
          MathError.raiseError (MathError.Domain, "LinCode.classicalGoppaCode", "support must be non-empty")
        else ()
      val () = MathBudget.checkMatrixDim (MathBudget.default, "LinCode.classicalGoppaCode", tDeg * r, n)
      (* Check support points are distinct and non-roots of gNorm *)
      val gVals = Vector.tabulate (n, fn i =>
        let
          val ai = Vector.sub (support, i)
          val v = PC.eval extRctx (gNorm, ai)
          fun dup j =
            if j >= i then ()
            else if Vector.sub (support, j) = ai then
              MathError.raiseError (MathError.Domain, "LinCode.classicalGoppaCode", "support points must be distinct")
            else dup (j + 1)
        in
          dup 0;
          if FF.isZero v then
            MathError.raiseError (MathError.Domain, "LinCode.classicalGoppaCode", "support point is a root of Goppa polynomial")
          else v
        end)
      (* Build coordinate converter extField -> baseField^r using F_p basis {emb(b_i) * gen(extField)^j} *)
      val pField = FF.init (p, 1)
      val pFctx = FF.fieldCtx pField
      val baseGen = FF.gen baseField
      val extGen = FF.gen extField
      fun toFpVec (x : FF.elt) : FF.elt vector =
        let val cs = FF.toCoeffs (extField, x)
        in Vector.tabulate (extDeg, fn i =>
          if i < Vector.length cs then FF.ofInt (pField, Vector.sub (cs, i)) else FF.zero pField) end
      (* Basis elements e_{j, i} = emb(baseGen^i) * extGen^j for 0 <= j < r, 0 <= i < baseDeg *)
      val basisMat = Vector.tabulate (extDeg, fn idx =>
        let
          val j = idx div baseDeg
          val i = idx mod baseDeg
          val bi = FF.pow (baseField, baseGen, IntInf.fromInt i)
          val ej = FF.pow (extField, extGen, IntInf.fromInt j)
        in
          toFpVec (FF.mul (extField, FF.applyMap (emb, bi), ej))
        end)
      val invBasisMat =
        case MC.invOpt pFctx basisMat of
          SOME invM => invM
        | NONE => MathError.raiseError (MathError.Singular, "LinCode.classicalGoppaCode", "failed to construct relative field basis")
      fun extToBaseVec (x : FF.elt) : FF.elt vector =
        let
          val v = toFpVec x
          val prod = Vector.sub (MC.mul (#ring pFctx) (Vector.fromList [v], invBasisMat), 0)
        in
          Vector.tabulate (r, fn j =>
            let
              val cs = Vector.tabulate (baseDeg, fn i =>
                let val c = FF.toCoeffs (pField, Vector.sub (prod, j * baseDeg + i))
                in if Vector.length c = 0 then z0 else Vector.sub (c, 0) end)
            in
              FF.fromCoeffs (baseField, cs)
            end)
        end
      (* Parity-check matrix H over baseField: for 0 <= deg < tDeg, 0 <= j < r, col i gets coord j of alpha_i^deg / g(alpha_i) *)
      val invGVals = Vector.map (fn v => FF.inv (extField, v)) gVals
      val hRows = DynArray.new (tDeg * r, Vector.fromList [])
      fun fillDeg deg =
        if deg >= tDeg then ()
        else
          let
            val colCoords = Vector.tabulate (n, fn i =>
              let
                val num = FF.pow (extField, Vector.sub (support, i), IntInf.fromInt deg)
                val entry = FF.mul (extField, num, Vector.sub (invGVals, i))
              in
                extToBaseVec entry
              end)
            fun fillSub j =
              if j >= r then ()
              else
                (DynArray.push (hRows, Vector.tabulate (n, fn i => Vector.sub (Vector.sub (colCoords, i), j)));
                 fillSub (j + 1))
          in
            fillSub 0;
            fillDeg (deg + 1)
          end
      val () = fillDeg 0
    in
      fromParityCheckMatrix (baseField, DynArray.toVector hRows)
    end

  (* ---- Brouwer-Zimmermann minimum weight algorithm ---- *)

  fun popcount64 (w0 : Word64.word) : int =
    let
      val w1 = Word64.- (w0, Word64.andb (Word64.>> (w0, 0w1), 0wx5555555555555555))
      val w2 = Word64.+ (Word64.andb (w1, 0wx3333333333333333),
                         Word64.andb (Word64.>> (w1, 0w2), 0wx3333333333333333))
      val w3 = Word64.andb (Word64.+ (w2, Word64.>> (w2, 0w4)), 0wx0f0f0f0f0f0f0f0f)
    in
      Word64.toInt (Word64.>> (Word64.* (w3, 0wx0101010101010101), 0w56))
    end

  fun packBinaryRow (row : codeword) : Word64.word vector =
    let
      val n = Vector.length row
      val nWords = (n + 63) div 64
    in
      Vector.tabulate (nWords, fn wi =>
        let
          val base = wi * 64
          val hi = Int.min (n, base + 64)
          fun go (j, acc) =
            if j >= hi then acc
            else if FF.isZero (Vector.sub (row, j)) then go (j + 1, acc)
            else go (j + 1, Word64.orb (acc, Word64.<< (0w1, Word.fromInt (j - base))))
        in
          go (base, 0w0)
        end)
    end

  fun unpackBinaryRow (f2 : FF.field, n : int, packed : Word64.word vector) : codeword =
    let
      val o0 = FF.zero f2
      val o1 = FF.one f2
    in
      Vector.tabulate (n, fn j =>
        let
          val w = Vector.sub (packed, j div 64)
          val bit = Word64.andb (Word64.>> (w, Word.fromInt (j mod 64)), 0w1)
        in
          if bit = 0w0 then o0 else o1
        end)
    end

  fun xorPacked (a : Word64.word vector, b : Word64.word vector) : Word64.word vector =
    Vector.tabulate (Vector.length a, fn i => Word64.xorb (Vector.sub (a, i), Vector.sub (b, i)))

  fun weightPacked (a : Word64.word vector) : int =
    Vector.foldl (fn (w, acc) => acc + popcount64 w) 0 a

  (* Build maximally disjoint systematic generator matrices for Brouwer-Zimmermann *)
  fun buildInfoSets (f : FF.field, n : int, k : int, gen : FF.elt MC.mat) : {rows : FF.elt MC.mat, newRank : int} vector =
    let
      val used = Array.array (n, false)
      fun loop (remCount, acc) =
        if remCount <= 0 then Vector.fromList (List.rev acc)
        else
          let
            val colOrder =
              let
                fun collect (j, freeL, usedL) =
                  if j >= n then Vector.fromList (List.revAppend (freeL, List.rev usedL))
                  else if Array.sub (used, j) then collect (j + 1, freeL, j :: usedL)
                  else collect (j + 1, j :: freeL, usedL)
              in
                collect (0, [], [])
              end
            val permG = Vector.tabulate (k, fn i =>
              let val row = Vector.sub (gen, i)
              in Vector.tabulate (n, fn t => Vector.sub (row, Vector.sub (colOrder, t))) end)
            val (rrefG, pivs) = rrefRows (f, n, permG)
            val newRank =
              Vector.foldl (fn (p, c) => if p < remCount then c + 1 else c) 0 pivs
          in
            if newRank = 0 then Vector.fromList (List.rev acc)
            else
              let
                val () = Vector.app (fn p =>
                  if p < remCount then Array.update (used, Vector.sub (colOrder, p), true)
                  else ()) pivs
                (* Unpermute columns of rrefG back to original coordinate order *)
                val invCol = Array.array (n, 0)
                val () = Vector.appi (fn (t, origJ) => Array.update (invCol, origJ, t)) colOrder
                val origG = Vector.tabulate (k, fn i =>
                  let val row = Vector.sub (rrefG, i)
                  in Vector.tabulate (n, fn j => Vector.sub (row, Array.sub (invCol, j))) end)
              in
                loop (remCount - newRank, {rows = origG, newRank = newRank} :: acc)
              end
          end
    in
      loop (n, [])
    end

  fun computeLowerBound (k : int, newRanks : int vector, completedW : int array) : int =
    let
      val m = Vector.length newRanks
      fun go (s, acc) =
        if s >= m then acc
        else
          let
            val rs = Vector.sub (newRanks, s)
            val ws = Array.sub (completedW, s)
            val contrib = ws + 1 - (k - rs)
          in
            go (s + 1, acc + (if contrib > 0 then contrib else 0))
          end
    in
      Int.max (1, go (0, 0))
    end

  fun minimumWeight (bdg : CodeBudget.t) (C {f, n, k, gen, ...})
      : (min_weight_result, min_weight_partial) MathError.decision =
    if k = 0 then
      MathError.Decided {distance = 0, witness = NONE}
    else if k = 1 then
      let val r0 = Vector.sub (gen, 0)
      in MathError.Decided {distance = hammingWeight r0, witness = SOME r0} end
    else if k = n then
      let val e0 = Vector.tabulate (n, fn j => if j = 0 then FF.one f else FF.zero f)
      in MathError.Decided {distance = 1, witness = SOME e0} end
    else
      let
        val maxNodes = #maxMinWeightNodes bdg
        val infoSets = buildInfoSets (f, n, k, gen)
        val m = Vector.length infoSets
        val newRanks = Vector.map #newRank infoSets
        val completedW = Array.array (m, 0)
        val isBinary = FF.order f = z2
      in
        if isBinary then
          let
            val packedSets = Vector.map (fn {rows, ...} => Vector.map packBinaryRow rows) infoSets
            val nWords = (n + 63) div 64
            val zeroPacked = Vector.tabulate (nWords, fn _ => 0w0)

            (* Search all w-row combinations of matrix s; state = (ub, bestOpt, visited, budgetHit) *)
            fun searchMat (s : int, w : int, ub0 : int, best0 : Word64.word vector option, vis0 : int)
                : int * Word64.word vector option * int * bool =
              let
                val rows = Vector.sub (packedSets, s)
                fun recComb (startIdx, left, curVec, ub, best, vis) =
                  if vis >= maxNodes then (ub, best, vis, true)
                  else if left = 0 then
                    let
                      val wt = weightPacked curVec
                      val vis' = vis + 1
                    in
                      if wt > 0 andalso wt < ub then (wt, SOME curVec, vis', false)
                      else (ub, best, vis', false)
                    end
                  else
                    let
                      val maxStart = k - left
                      fun loopIdx (i, ubA, bestA, visA) =
                        if i > maxStart then (ubA, bestA, visA, false)
                        else if visA >= maxNodes then (ubA, bestA, visA, true)
                        else
                          let
                            val nextVec = xorPacked (curVec, Vector.sub (rows, i))
                            val (ub1, best1, vis1, hit) =
                              recComb (i + 1, left - 1, nextVec, ubA, bestA, visA)
                          in
                            if hit then (ub1, best1, vis1, true)
                            else loopIdx (i + 1, ub1, best1, vis1)
                          end
                    in
                      loopIdx (startIdx, ub, best, vis)
                    end
              in
                recComb (0, w, zeroPacked, ub0, best0, vis0)
              end

            fun outerW (w : int, ub : int, best : Word64.word vector option, vis : int) =
              let
                val lb = computeLowerBound (k, newRanks, completedW)
              in
                if lb >= ub orelse w > k then
                  MathError.Decided {
                    distance = ub,
                    witness = Option.map (fn pv => unpackBinaryRow (f, n, pv)) best
                  }
                else
                  let
                    fun eachMat (s, ubA, bestA, visA) =
                      if s >= m then outerW (w + 1, ubA, bestA, visA)
                      else
                        let
                          val lbNow = computeLowerBound (k, newRanks, completedW)
                        in
                          if lbNow >= ubA then
                            MathError.Decided {
                              distance = ubA,
                              witness = Option.map (fn pv => unpackBinaryRow (f, n, pv)) bestA
                            }
                          else
                            let
                              val (ub1, best1, vis1, hit) = searchMat (s, w, ubA, bestA, visA)
                            in
                              if hit then
                                MathError.Undetermined {
                                  reason = "minimum weight node budget exceeded",
                                  partial = {
                                    lowerBound = computeLowerBound (k, newRanks, completedW),
                                    upperBound = ub1,
                                    bestWitness = Option.map (fn pv => unpackBinaryRow (f, n, pv)) best1,
                                    nodesVisited = vis1
                                  }
                                }
                              else
                                (Array.update (completedW, s, w);
                                 eachMat (s + 1, ub1, best1, vis1))
                            end
                        end
                  in
                    eachMat (0, ub, best, vis)
                  end
              end
          in
            outerW (1, n + 1, NONE, 0)
          end
        else
          let
            val zeroE = FF.zero f
            val zeroVec = Vector.tabulate (n, fn _ => zeroE)
            val qInf = FF.order f
            val capScalar = Int.max (1, maxNodes)
            val scalarsOpt =
              if IntInf.<= (qInf, IntInf.fromInt capScalar) then
                SOME (nonZeroFieldElems (f, capScalar))
              else NONE

            fun addScaled (cur : codeword, scalar : FF.elt, row : codeword) : codeword =
              Vector.tabulate (n, fn j =>
                let val rj = Vector.sub (row, j)
                in
                  if FF.isZero rj then Vector.sub (cur, j)
                  else FF.add (f, Vector.sub (cur, j), FF.mul (f, scalar, rj))
                end)

            fun addPlain (cur : codeword, row : codeword) : codeword =
              Vector.tabulate (n, fn j => FF.add (f, Vector.sub (cur, j), Vector.sub (row, j)))

            fun searchMat (s : int, w : int, ub0 : int, best0 : codeword option, vis0 : int)
                : int * codeword option * int * bool =
              let
                val rows = #rows (Vector.sub (infoSets, s))
                (* First selected row always gets coefficient 1 (projective normalization saves factor q - 1) *)
                fun recComb (startIdx, left, isFirst, curVec, ub, best, vis) =
                  if vis >= maxNodes then (ub, best, vis, true)
                  else if left = 0 then
                    let
                      val wt = hammingWeight curVec
                      val vis' = vis + 1
                    in
                      if wt > 0 andalso wt < ub then (wt, SOME curVec, vis', false)
                      else (ub, best, vis', false)
                    end
                  else
                    let
                      val maxStart = k - left
                      fun loopIdx (i, ubA, bestA, visA) =
                        if i > maxStart then (ubA, bestA, visA, false)
                        else if visA >= maxNodes then (ubA, bestA, visA, true)
                        else if isFirst then
                          let
                            val nextVec = addPlain (curVec, Vector.sub (rows, i))
                            val (ub1, best1, vis1, hit) =
                              recComb (i + 1, left - 1, false, nextVec, ubA, bestA, visA)
                          in
                            if hit then (ub1, best1, vis1, true)
                            else loopIdx (i + 1, ub1, best1, vis1)
                          end
                        else
                          (case scalarsOpt of
                             NONE => (ubA, bestA, visA, true)
                           | SOME scalars =>
                               let
                                 val nSc = Vector.length scalars
                                 val rowI = Vector.sub (rows, i)
                                 fun loopSc (si, ubB, bestB, visB) =
                                   if si >= nSc then (ubB, bestB, visB, false)
                                   else if visB >= maxNodes then (ubB, bestB, visB, true)
                                   else
                                     let
                                       val nextVec = addScaled (curVec, Vector.sub (scalars, si), rowI)
                                       val (ub1, best1, vis1, hit) =
                                         recComb (i + 1, left - 1, false, nextVec, ubB, bestB, visB)
                                     in
                                       if hit then (ub1, best1, vis1, true)
                                       else loopSc (si + 1, ub1, best1, vis1)
                                     end
                                 val (ub1, best1, vis1, hit) = loopSc (0, ubA, bestA, visA)
                               in
                                 if hit then (ub1, best1, vis1, true)
                                 else loopIdx (i + 1, ub1, best1, vis1)
                               end)
                    in
                      loopIdx (startIdx, ub, best, vis)
                    end
              in
                recComb (0, w, true, zeroVec, ub0, best0, vis0)
              end

            fun outerW (w : int, ub : int, best : codeword option, vis : int) =
              let
                val lb = computeLowerBound (k, newRanks, completedW)
              in
                if lb >= ub orelse w > k then
                  MathError.Decided {distance = ub, witness = best}
                else
                  let
                    fun eachMat (s, ubA, bestA, visA) =
                      if s >= m then outerW (w + 1, ubA, bestA, visA)
                      else
                        let
                          val lbNow = computeLowerBound (k, newRanks, completedW)
                        in
                          if lbNow >= ubA then
                            MathError.Decided {distance = ubA, witness = bestA}
                          else
                            let
                              val (ub1, best1, vis1, hit) = searchMat (s, w, ubA, bestA, visA)
                            in
                              if hit then
                                MathError.Undetermined {
                                  reason = "minimum weight node budget exceeded",
                                  partial = {
                                    lowerBound = computeLowerBound (k, newRanks, completedW),
                                    upperBound = ub1,
                                    bestWitness = best1,
                                    nodesVisited = vis1
                                  }
                                }
                              else
                                (Array.update (completedW, s, w);
                                 eachMat (s + 1, ub1, best1, vis1))
                            end
                        end
                  in
                    eachMat (0, ub, best, vis)
                  end
              end
          in
            outerW (1, n + 1, NONE, 0)
          end
      end

  (* ---- Exact weight distribution, MacWilliams transform, and coset leaders ---- *)

  fun krawtchouk (q : IntInf.int, n : int, i : int, j : int) : IntInf.int =
    let
      val q1 = IntInf.- (q, z1)
      val lo = Int.max (0, j - (n - i))
      val hi = Int.min (j, i)
      fun go (r, acc) =
        if r > hi then acc
        else
          let
            val c1 = Comb.binomial (IntInf.fromInt i, r)
            val c2 = Comb.binomial (IntInf.fromInt (n - i), j - r)
            val term = IntInf.* (IntInf.* (c1, c2), powInf (q1, j - r))
            val signed = if r mod 2 = 1 then IntInf.~ term else term
          in
            go (r + 1, IntInf.+ (acc, signed))
          end
    in
      go (lo, z0)
    end

  fun macWilliams {q : IntInf.int, length = n : int, card : IntInf.int, weightDist : weight_dist} : weight_dist =
    if IntInf.< (q, z2) orelse n < 0 orelse IntInf.<= (card, z0) then
      MathError.raiseError (MathError.Domain, "LinCode.macWilliams", "invalid MacWilliams parameters")
    else
      let
        fun computeJ (j, acc) =
          if j > n then List.rev acc
          else
            let
              val total =
                List.foldl (fn ((i, ai), s) =>
                  if i < 0 orelse i > n then
                    MathError.raiseError (MathError.Domain, "LinCode.macWilliams", "weight index out of range")
                  else IntInf.+ (s, IntInf.* (ai, krawtchouk (q, n, i, j)))) z0 weightDist
              val (quotVal, remVal) = IntInf.quotRem (total, card)
            in
              if remVal <> z0 orelse IntInf.< (quotVal, z0) then
                MathError.raiseError (MathError.Domain, "LinCode.macWilliams", "MacWilliams transform produced non-integral or negative count")
              else if quotVal = z0 then computeJ (j + 1, acc)
              else computeJ (j + 1, (j, quotVal) :: acc)
            end
      in
        computeJ (0, [])
      end

  fun directWeightDistribution (bdg : CodeBudget.t, C {f, n, k, gen, ...}) : weight_dist =
    let
      val q = FF.order f
      val cap = IntInf.fromInt (#maxCodewords bdg)
      val cardOpt = powInfChecked (q, k, cap)
      val () =
        case cardOpt of
          NONE => MathError.raiseError (MathError.Budget, "LinCode.weightDistribution", "codeword count exceeds budget")
        | SOME _ => ()
      val counts = Array.array (n + 1, z0)
    in
      if k = 0 then [(0, z1)]
      else if q = z2 then
        let
          val packed = Vector.map packBinaryRow gen
          val nWords = (n + 63) div 64
          val cur = Array.array (nWords, 0w0)
          fun enum (idx : int) : unit =
            if idx >= k then
              let
                fun wt (wi, acc) =
                  if wi >= nWords then acc
                  else wt (wi + 1, acc + popcount64 (Array.sub (cur, wi)))
                val w = wt (0, 0)
              in
                Array.update (counts, w, IntInf.+ (Array.sub (counts, w), z1))
              end
            else
              let
                val row = Vector.sub (packed, idx)
                fun toggle wi =
                  if wi >= nWords then ()
                  else (Array.update (cur, wi, Word64.xorb (Array.sub (cur, wi), Vector.sub (row, wi)));
                        toggle (wi + 1))
              in
                enum (idx + 1);
                toggle 0;
                enum (idx + 1);
                toggle 0
              end
          val () = enum 0
          fun collect (w, acc) =
            if w > n then List.rev acc
            else
              let val c = Array.sub (counts, w)
              in if c = z0 then collect (w + 1, acc) else collect (w + 1, (w, c) :: acc) end
        in
          collect (0, [])
        end
      else
        let
          val elems = allFieldElems (f, #maxCodewords bdg)
          val qInt = Vector.length elems
          val zeroE = FF.zero f
          fun enum (idx : int, cur : codeword) : unit =
            if idx >= k then
              let val w = hammingWeight cur
              in Array.update (counts, w, IntInf.+ (Array.sub (counts, w), z1)) end
            else
              let
                val row = Vector.sub (gen, idx)
                fun loopSc si =
                  if si >= qInt then ()
                  else
                    let
                      val sc = Vector.sub (elems, si)
                      val next =
                        if FF.isZero sc then cur
                        else Vector.tabulate (n, fn j =>
                          let val rj = Vector.sub (row, j)
                          in if FF.isZero rj then Vector.sub (cur, j)
                             else FF.add (f, Vector.sub (cur, j), FF.mul (f, sc, rj)) end)
                    in
                      enum (idx + 1, next);
                      loopSc (si + 1)
                    end
              in
                loopSc 0
              end
          val () = enum (0, Vector.tabulate (n, fn _ => zeroE))
          fun collect (w, acc) =
            if w > n then List.rev acc
            else
              let val c = Array.sub (counts, w)
              in if c = z0 then collect (w + 1, acc) else collect (w + 1, (w, c) :: acc) end
        in
          collect (0, [])
        end
    end

  fun weightDistribution (bdg : CodeBudget.t) (c as C {f, n, k, ...}) : weight_dist =
    if k <= n - k then directWeightDistribution (bdg, c)
    else
      let
        val d = dual c
        val dDist = directWeightDistribution (bdg, d)
      in
        macWilliams {q = FF.order f, length = n, card = cardinality d, weightDist = dDist}
      end

  fun weightEnumerator (bdg : CodeBudget.t) (c as C {n, ...}) : IntPoly.t =
    let
      val dist = weightDistribution bdg c
      val arr = Array.array (n + 1, z0)
      val () = List.app (fn (w, cnt) => Array.update (arr, w, cnt)) dist
    in
      IntPoly.fromCoeffs (Array.vector arr)
    end

  fun compareCodeword (f : FF.field) (u : codeword, v : codeword) : order =
    let
      val cmpE = #compare (#ring (FF.fieldCtx f))
      val lu = Vector.length u
      val lv = Vector.length v
      fun go i =
        if i >= lu then EQUAL
        else
          case cmpE (Vector.sub (u, i), Vector.sub (v, i)) of
            EQUAL => go (i + 1)
          | ord => ord
    in
      case Int.compare (lu, lv) of
        EQUAL => go 0
      | ord => ord
    end

  fun cosetLeaders (bdg : CodeBudget.t) (c as C {f, n, k, parity, ...}) : (codeword * codeword) list =
    let
      val r = n - k
      val q = FF.order f
      val cap = IntInf.fromInt (#maxCodewords bdg)
      val totalSyndromes =
        case powInfChecked (q, r, cap) of
          NONE => MathError.raiseError (MathError.Budget, "LinCode.cosetLeaders", "syndrome table size exceeds budget")
        | SOME cnt => IntInf.toInt cnt
      val zeroE = FF.zero f
      val zeroWord = Vector.tabulate (n, fn _ => zeroE)
      val zeroSyn = Vector.tabulate (r, fn _ => zeroE)
    in
      if totalSyndromes = 1 then [(zeroSyn, zeroWord)]
      else
        let
          val cmpCW = compareCodeword f
          val nz = nonZeroFieldElems (f, #maxCodewords bdg)
          val nNz = Vector.length nz
          val hCols = Vector.tabulate (n, fn j =>
            Vector.tabulate (r, fn i => Vector.sub (Vector.sub (parity, i), j)))
          fun addSyn (s : codeword, sc : FF.elt, col : codeword) : codeword =
            Vector.tabulate (r, fn i =>
              let val ci = Vector.sub (col, i)
              in if FF.isZero ci then Vector.sub (s, i)
                 else FF.add (f, Vector.sub (s, i), FF.mul (f, sc, ci)) end)
          (* Pure functional balanced tree map keyed by codeword using cmpCW *)
          datatype 'v tree = Empty | Node of {k : codeword, v : 'v, l : 'v tree, r : 'v tree, h : int}
          fun ht Empty = 0 | ht (Node {h, ...}) = h
          fun mk (k, v, l, r) = Node {k = k, v = v, l = l, r = r, h = 1 + Int.max (ht l, ht r)}
          fun bal (k, v, l, r) =
            let val hl = ht l val hr = ht r in
              if hl > hr + 1 then
                case l of
                  Node {k = lk, v = lv, l = ll, r = lr, ...} =>
                    if ht ll >= ht lr then mk (lk, lv, ll, mk (k, v, lr, r))
                    else
                      (case lr of
                         Node {k = lrk, v = lrv, l = lrl, r = lrr, ...} =>
                           mk (lrk, lrv, mk (lk, lv, ll, lrl), mk (k, v, lrr, r))
                       | Empty => mk (k, v, l, r))
                | Empty => mk (k, v, l, r)
              else if hr > hl + 1 then
                case r of
                  Node {k = rk, v = rv, l = rl, r = rr, ...} =>
                    if ht rr >= ht rl then mk (rk, rv, mk (k, v, l, rl), rr)
                    else
                      (case rl of
                         Node {k = rlk, v = rlv, l = rll, r = rlr, ...} =>
                           mk (rlk, rlv, mk (k, v, l, rll), mk (rk, rv, rlr, rr))
                       | Empty => mk (k, v, l, r))
                | Empty => mk (k, v, l, r)
              else mk (k, v, l, r)
            end
          fun tFind (Empty, _) = NONE
            | tFind (Node {k, v, l, r, ...}, key) =
                (case cmpCW (key, k) of
                   EQUAL => SOME v
                 | LESS => tFind (l, key)
                 | GREATER => tFind (r, key))
          fun tInsert (Empty, key, value) = mk (key, value, Empty, Empty)
            | tInsert (Node {k, v, l, r, ...}, key, value) =
                (case cmpCW (key, k) of
                   EQUAL => mk (key, value, l, r)
                 | LESS => bal (k, v, tInsert (l, key, value), r)
                 | GREATER => bal (k, v, l, tInsert (r, key, value)))
          fun tToList (Empty, acc) = acc
            | tToList (Node {k, v, l, r, ...}, acc) = tToList (l, (k, v) :: tToList (r, acc))
          val initMap = tInsert (Empty, zeroSyn, zeroWord)
          fun searchWeight (w : int, mp : codeword tree, found : int) : codeword tree =
            if found >= totalSyndromes orelse w > n then mp
            else
              let
                fun recPick (startJ, left, curSyn, chosen, mpA, foundA) =
                  if foundA >= totalSyndromes then (mpA, foundA)
                  else if left = 0 then
                    (case tFind (mpA, curSyn) of
                       SOME _ => (mpA, foundA)
                     | NONE =>
                         let
                           val arr = Array.array (n, zeroE)
                           val () = List.app (fn (j, sc) => Array.update (arr, j, sc)) chosen
                         in
                           (tInsert (mpA, curSyn, Array.vector arr), foundA + 1)
                         end)
                  else
                    let
                      val maxJ = n - left
                      fun loopJ (j, mpB, foundB) =
                        if j > maxJ orelse foundB >= totalSyndromes then (mpB, foundB)
                        else
                          let
                            val hColJ = Vector.sub (hCols, j)
                            fun loopSc (si, mpC, foundC) =
                              if si >= nNz orelse foundC >= totalSyndromes then (mpC, foundC)
                              else
                                let
                                  val sc = Vector.sub (nz, si)
                                  val syn' = addSyn (curSyn, sc, hColJ)
                                  val (mpD, foundD) =
                                    recPick (j + 1, left - 1, syn', (j, sc) :: chosen, mpC, foundC)
                                in
                                  loopSc (si + 1, mpD, foundD)
                                end
                            val (mp1, found1) = loopSc (0, mpB, foundB)
                          in
                            loopJ (j + 1, mp1, found1)
                          end
                    in
                      loopJ (startJ, mpA, foundA)
                    end
                val (mp', found') = recPick (0, w, zeroSyn, [], mp, found)
              in
                searchWeight (w + 1, mp', found')
              end
          val finalMap = searchWeight (1, initMap, 1)
        in
          tToList (finalMap, [])
        end
    end

  fun coveringRadius (bdg : CodeBudget.t) (c : t) : int =
    let
      val leaders = cosetLeaders bdg c
    in
      List.foldl (fn ((_, e), mx) => Int.max (mx, hammingWeight e)) 0 leaders
    end

  (* ---- Decoding: Syndrome and Berlekamp-Massey / Forney algebraic BCH/RS decoder ---- *)

  fun syndromeDecode (bdg : CodeBudget.t) (c as C {f, n, ...}, r : codeword) : codeword option =
    if Vector.length r <> n then
      MathError.raiseError (MathError.DimensionMismatch, "LinCode.syndromeDecode", "received word length <> code length")
    else
      let
        val syn = syndrome (c, r)
      in
        if Vector.all FF.isZero syn then SOME r
        else
          let
            val leaders = cosetLeaders bdg c
          in
            case List.find (fn (s, _) => s = syn) leaders of
              NONE => NONE
            | SOME (_, err) =>
                SOME (Vector.tabulate (n, fn j => FF.sub (f, Vector.sub (r, j), Vector.sub (err, j))))
          end
      end

  fun decodeBchRs {code = c as C {f, n, ...}, extField, alpha, b, t} (r : codeword) : codeword option =
    if Vector.length r <> n then
      MathError.raiseError (MathError.DimensionMismatch, "LinCode.decodeBchRs", "received word length <> code length")
    else if t < 0 orelse b < 0 then
      MathError.raiseError (MathError.Domain, "LinCode.decodeBchRs", "b and t must be >= 0")
    else if FF.prime f <> FF.prime extField orelse FF.degree extField mod FF.degree f <> 0 then
      MathError.raiseError (MathError.Domain, "LinCode.decodeBchRs", "code field does not embed into extField")
    else if member (c, r) then SOME r
    else if t = 0 then NONE
    else
      let
        val emb = FF.embed (f, extField)
        val invEmb = FF.invMap emb
        val extFctx = FF.fieldCtx extField
        val extRctx = #ring extFctx
        val zeroE = FF.zero extField
        val oneE = FF.one extField
        val rExt = Vector.map (fn x => FF.applyMap (emb, x)) r
        val numSyn = 2 * t
        (* Compute syndromes S_j = sum_{i=0}^{n-1} r_i * alpha^((b + j) * i) *)
        val syn = Vector.tabulate (numSyn, fn j =>
          let
            val root = FF.pow (extField, alpha, IntInf.fromInt (b + j))
            fun horner (i, acc) =
              if i < 0 then acc
              else horner (i - 1, FF.add (extField, FF.mul (extField, acc, root), Vector.sub (rExt, i)))
          in
            horner (n - 1, zeroE)
          end)
      in
        if Vector.all FF.isZero syn then
          if member (c, r) then SOME r else NONE
        else
          let
            (* Berlekamp-Massey over extField *)
            fun polyCoeff (p : poly, idx : int) : FF.elt =
              if idx >= 0 andalso idx < Vector.length p then Vector.sub (p, idx) else zeroE
            fun shiftScaleSub (cPoly : poly, coef : FF.elt, shift : int, bPoly : poly) : poly =
              let
                val len = Int.max (Vector.length cPoly, Vector.length bPoly + shift)
              in
                PC.normalize extRctx (Vector.tabulate (len, fn i =>
                  let
                    val ci = polyCoeff (cPoly, i)
                    val bi = if i >= shift then polyCoeff (bPoly, i - shift) else zeroE
                  in
                    if FF.isZero bi then ci
                    else FF.sub (extField, ci, FF.mul (extField, coef, bi))
                  end))
              end
            fun bmLoop (step : int, cPoly : poly, bPoly : poly, l : int, m : int, prevD : FF.elt) =
              if step >= numSyn then (l, cPoly)
              else
                let
                  fun calcD (i, acc) =
                    if i > l then acc
                    else
                      let
                        val ci = polyCoeff (cPoly, i)
                        val si = Vector.sub (syn, step - i)
                      in
                        calcD (i + 1, FF.add (extField, acc, FF.mul (extField, ci, si)))
                      end
                  val d = calcD (0, zeroE)
                in
                  if FF.isZero d then
                    bmLoop (step + 1, cPoly, bPoly, l, m + 1, prevD)
                  else
                    let
                      val coef = FF.divF (extField, d, prevD)
                      val cNew = shiftScaleSub (cPoly, coef, m, bPoly)
                    in
                      if 2 * l <= step then
                        bmLoop (step + 1, cNew, cPoly, step + 1 - l, 1, d)
                      else
                        bmLoop (step + 1, cNew, bPoly, l, m + 1, prevD)
                    end
                end
            val (errCount, lambdaPoly) =
              bmLoop (0, Vector.fromList [oneE], Vector.fromList [oneE], 0, 1, oneE)
          in
            if errCount > t orelse PC.degree lambdaPoly <> errCount then NONE
            else
              let
                (* Omega(x) = (Lambda(x) * S(x)) mod x^(2t) *)
                val synPoly = PC.normalize extRctx syn
                val prodLS = PC.mul extRctx (lambdaPoly, synPoly)
                val omegaPoly = PC.normalize extRctx (Vector.tabulate (Int.min (numSyn, Vector.length prodLS), fn i => Vector.sub (prodLS, i)))
                val lambdaDeriv = PC.deriv extRctx lambdaPoly
                (* Chien search: find all i in 0..n-1 with Lambda(alpha^(-i)) = 0 *)
                val alphaInv = FF.inv (extField, alpha)
                fun chien (i, xInv, acc) =
                  if i >= n then List.rev acc
                  else
                    let
                      val v = PC.eval extRctx (lambdaPoly, xInv)
                      val acc' = if FF.isZero v then (i, xInv) :: acc else acc
                    in
                      chien (i + 1, FF.mul (extField, xInv, alphaInv), acc')
                    end
                val locs = chien (0, oneE, [])
              in
                if List.length locs <> errCount then NONE
                else
                  let
                    val corrected = Array.tabulate (n, fn i => Vector.sub (r, i))
                    fun applyErrors [] = true
                      | applyErrors ((pos, xInv) :: rest) =
                          let
                            val den = PC.eval extRctx (lambdaDeriv, xInv)
                          in
                            if FF.isZero den then false
                            else
                              let
                                val num = PC.eval extRctx (omegaPoly, xInv)
                                val xk = FF.pow (extField, alpha, IntInf.fromInt pos)
                                val scale = FF.pow (extField, xk, IntInf.fromInt (1 - b))
                                val eExt = FF.neg (extField, FF.mul (extField, scale, FF.divF (extField, num, den)))
                                (* Project back to baseField and verify round-trip *)
                                val eBaseOpt =
                                  (let
                                     val eb = FF.applyMap (invEmb, eExt)
                                   in
                                     if FF.applyMap (emb, eb) = eExt then SOME eb else NONE
                                   end)
                                  handle MathError.Error _ => NONE
                              in
                                case eBaseOpt of
                                  NONE => false
                                | SOME eb =>
                                    (Array.update (corrected, pos, FF.sub (f, Array.sub (corrected, pos), eb));
                                     applyErrors rest)
                              end
                          end
                  in
                    if applyErrors locs then
                      let val cand = Array.vector corrected
                      in if member (c, cand) andalso hammingDistance (r, cand) <= t then SOME cand else NONE end
                    else NONE
                  end
              end
          end
      end

  (* ---- Automorphism groups and monomial equivalence via GraphIso.canonicalNauty ---- *)

  fun orbitsFromPerms (deg : int, gens : Perm.t list) : int list list =
    if deg = 0 then []
    else
      let
        val visited = Array.array (deg, false)
        fun bfs (start : int) : int list =
          let
            fun bfsLoop ([], acc) = ListSort.sort Int.compare acc
              | bfsLoop (x :: q, acc) =
                  let
                    fun addImgs ([], qAcc, aAcc) = bfsLoop (qAcc, aAcc)
                      | addImgs (g :: gs, qAcc, aAcc) =
                          let
                            val y1 = Perm.apply (g, x)
                            val y2 = Perm.apply (Perm.inv g, x)
                            val (q1, a1) =
                              if not (Array.sub (visited, y1 - 1)) then
                                (Array.update (visited, y1 - 1, true); (y1 :: qAcc, y1 :: aAcc))
                              else (qAcc, aAcc)
                            val (q2, a2) =
                              if not (Array.sub (visited, y2 - 1)) then
                                (Array.update (visited, y2 - 1, true); (y2 :: q1, y2 :: a1))
                              else (q1, a1)
                          in
                            addImgs (gs, q2, a2)
                          end
                  in
                    addImgs (gens, q, acc)
                  end
            val () = Array.update (visited, start - 1, true)
          in
            bfsLoop ([start], [start])
          end
        fun allOrbs (i, acc) =
          if i > deg then List.rev acc
          else if Array.sub (visited, i - 1) then allOrbs (i + 1, acc)
          else allOrbs (i + 1, bfs i :: acc)
      in
        allOrbs (1, [])
      end

  fun dedupNonIdPerms (ps : Perm.t list) : Perm.t list =
    let
      fun go ([], acc) = List.rev acc
        | go (p :: rest, acc) =
            if Perm.isIdentity p orelse List.exists (fn q => q = p) acc then go (rest, acc)
            else go (rest, p :: acc)
    in
      go (ps, [])
    end

  fun symGroupGens (n : int) : Perm.t list =
    if n <= 1 then []
    else if n = 2 then [Perm.fromCycles (2, [[1, 2]])]
    else [Perm.fromCycles (n, [[1, 2]]), Perm.fromCycles (n, [List.tabulate (n, fn i => i + 1)])]

  (* Find canonical smallest-weight spanning codeword set S subset C \ {0} *)
  fun canonicalSpanningWords (bdg : CodeBudget.t, C {f, n, k, gen, ...}) : codeword list =
    let
      val q = FF.order f
      val cap = IntInf.fromInt (#maxCodewords bdg)
      val () =
        case powInfChecked (q, k, cap) of
          NONE => MathError.raiseError (MathError.Budget, "LinCode.automorphismGroup", "code size exceeds codeword budget")
        | SOME _ => ()
      val buckets = Array.array (n + 1, [] : codeword list)
      val elems = allFieldElems (f, #maxCodewords bdg)
      val qInt = Vector.length elems
      val zeroE = FF.zero f
      fun enum (idx : int, cur : codeword) : unit =
        if idx >= k then
          let val w = hammingWeight cur
          in if w > 0 then Array.update (buckets, w, cur :: Array.sub (buckets, w)) else () end
        else
          let
            val row = Vector.sub (gen, idx)
            fun loopSc si =
              if si >= qInt then ()
              else
                let
                  val sc = Vector.sub (elems, si)
                  val next =
                    if FF.isZero sc then cur
                    else Vector.tabulate (n, fn j =>
                      let val rj = Vector.sub (row, j)
                      in if FF.isZero rj then Vector.sub (cur, j)
                         else FF.add (f, Vector.sub (cur, j), FF.mul (f, sc, rj)) end)
                in
                  enum (idx + 1, next);
                  loopSc (si + 1)
                end
          in
            loopSc 0
          end
      val () = enum (0, Vector.tabulate (n, fn _ => zeroE))
      (* Incrementally collect buckets w = 1..n until span has rank k (no matrix row-count limit) *)
      fun insertIntoBasis (v : codeword, basis : (int * codeword) list) : (int * codeword) list * bool =
        let
          val arr = Array.tabulate (n, fn j => Vector.sub (v, j))
          fun red [] = ()
            | red ((p, bRow) :: rest) =
                let val fac = Array.sub (arr, p)
                in
                  if not (FF.isZero fac) then
                    let
                      fun subJ j =
                        if j >= n then ()
                        else
                          let val bj = Vector.sub (bRow, j)
                          in
                            if not (FF.isZero bj) then
                              Array.update (arr, j, FF.sub (f, Array.sub (arr, j), FF.mul (f, fac, bj)))
                            else ();
                            subJ (j + 1)
                          end
                    in subJ p end
                  else ();
                  red rest
                end
          val () = red basis
          fun findPiv j =
            if j >= n then ~1
            else if not (FF.isZero (Array.sub (arr, j))) then j
            else findPiv (j + 1)
          val p = findPiv 0
        in
          if p < 0 then (basis, false)
          else
            let
              val invP = FF.inv (f, Array.sub (arr, p))
              val normRow = Vector.tabulate (n, fn j =>
                if j < p then zeroE
                else FF.mul (f, invP, Array.sub (arr, j)))
            in
              ((p, normRow) :: basis, true)
            end
        end
      fun addBuckets (w : int, acc : codeword list, basis : (int * codeword) list, curRank : int) : codeword list =
        if curRank >= k orelse w > n then acc
        else
          let
            val ws = Array.sub (buckets, w)
          in
            if null ws then addBuckets (w + 1, acc, basis, curRank)
            else
              let
                fun scan ([], b, rk) = (b, rk)
                  | scan (cw :: rest, b, rk) =
                      if rk >= k then (b, rk)
                      else
                        let val (b', added) = insertIntoBasis (cw, b)
                        in scan (rest, b', if added then rk + 1 else rk) end
                val (newBasis, newRank) = scan (ws, basis, curRank)
              in
                addBuckets (w + 1, ws @ acc, newBasis, newRank)
              end
          end
    in
      addBuckets (1, [], [], 0)
    end

  (* Build colored graph Gamma(C, S) for monomial or permutation automorphism group *)
  fun buildCodeGraph (bdg : CodeBudget.t, c as C {f, n, ...}, words : codeword list, monomial : bool)
      : {graph : GraphCsr.t, colors : int vector, scalars : FF.elt vector, numActNodes : int} =
    let
      val q = FF.order f
      val numWords = List.length words
    in
      if q = z2 then
        let
          val nodeCount = n + numWords
          val colors = Vector.tabulate (nodeCount, fn u => if u < n then 0 else 1)
          val edges =
            let
              fun collect (_, [], acc) = acc
                | collect (wi, cw :: rest, acc) =
                    let
                      val wNode = n + wi
                      fun addCols (j, eAcc) =
                        if j >= n then eAcc
                        else if FF.isZero (Vector.sub (cw, j)) then addCols (j + 1, eAcc)
                        else addCols (j + 1, (j, wNode) :: eAcc)
                    in
                      collect (wi + 1, rest, addCols (0, acc))
                    end
            in
              collect (0, words, [])
            end
          val g = GraphCsr.fromEdgesUnweighted {
            direction = GraphCsr.Undirected,
            nodeCount = nodeCount,
            edges = edges
          }
        in
          {graph = g, colors = colors, scalars = Vector.fromList [FF.one f], numActNodes = n}
        end
      else
        let
          val scalars = nonZeroFieldElems (f, #maxCodewords bdg)
          val q1 = Vector.length scalars (* q - 1 >= 2 *)
          (* Map each nonzero field element to its index 0 .. q1 - 1 *)
          fun scalarIdx (a : FF.elt) : int =
            let
              fun find i =
                if i >= q1 then
                  MathError.raiseError (MathError.Domain, "LinCode", "missing nonzero field element")
                else if Vector.sub (scalars, i) = a then i
                else find (i + 1)
            in find 0 end
          (* Node layout:
             - 0 .. n*q1 - 1 : v(j, a) = j * q1 + idx(a)
             - n*q1 .. n*q1 + n - 1 : coordinate hub u(j) = n*q1 + j
             - n*q1 + n .. n*q1 + n + numWords - 1 : codeword w(c) *)
          val hubBase = n * q1
          val wordBase = hubBase + n
          val nodeCount = wordBase + numWords
          val colors = Vector.tabulate (nodeCount, fn u =>
            if u < hubBase then
              if monomial then 1 else (u mod q1) + 1
            else if u < wordBase then 0
            else q1 + 2)
          val useDirectedCycles = monomial andalso q1 >= 3
          val {gen = prim, ...} = FF.primRoot f
          val multByPrim = Vector.tabulate (q1, fn i => scalarIdx (FF.mul (f, prim, Vector.sub (scalars, i))))
          val edges =
            let
              (* Hub <-> coordinate-scalar edges (undirected) *)
              fun addHubs (j, acc) =
                if j >= n then acc
                else
                  let
                    val hNode = hubBase + j
                    fun addFiber (si, eAcc) =
                      if si >= q1 then eAcc
                      else
                        let
                          val vNode = j * q1 + si
                          val e1 = {src = hNode, dst = vNode, weight = 1.0, directed = false}
                          val eAcc1 = e1 :: eAcc
                          val eAcc2 =
                            if useDirectedCycles then
                              let val nextV = j * q1 + Vector.sub (multByPrim, si)
                              in {src = vNode, dst = nextV, weight = 1.0, directed = true} :: eAcc1 end
                            else eAcc1
                        in
                          addFiber (si + 1, eAcc2)
                        end
                  in
                    addHubs (j + 1, addFiber (0, acc))
                  end
              fun addWords (_, [], acc) = acc
                | addWords (wi, cw :: rest, acc) =
                    let
                      val wNode = wordBase + wi
                      fun addCols (j, eAcc) =
                        if j >= n then eAcc
                        else
                          let val cj = Vector.sub (cw, j)
                          in
                            if FF.isZero cj then addCols (j + 1, eAcc)
                            else
                              let val vNode = j * q1 + scalarIdx cj
                              in addCols (j + 1, {src = wNode, dst = vNode, weight = 1.0, directed = false} :: eAcc) end
                          end
                    in
                      addWords (wi + 1, rest, addCols (0, acc))
                    end
            in
              addWords (0, words, addHubs (0, []))
            end
          val dir = if useDirectedCycles then GraphCsr.Mixed else GraphCsr.Undirected
          val g = GraphCsr.fromEdges {
            direction = dir,
            nodeCount = nodeCount,
            edges = edges
          }
        in
          {graph = g, colors = colors, scalars = scalars, numActNodes = if monomial then n * q1 else n}
        end
    end

  fun nautyLimits (bdg : CodeBudget.t) : GraphLimits.limits = {
    maxNodes = #maxNodes GraphLimits.defaultLimits,
    maxEdges = #maxEdges GraphLimits.defaultLimits,
    maxCrossings = #maxCrossings GraphLimits.defaultLimits,
    maxIsoStates = Int.max (200000, #maxMinWeightNodes bdg * 4),
    exactBudget = #exactBudget GraphLimits.defaultLimits
  }

  fun automorphismGroup (bdg : CodeBudget.t) (c as C {f, n, k, ...}) : aut_group =
    let
      val q = FF.order f
      val q1 = IntInf.toInt (IntInf.- (q, z1))
    in
      if n = 0 then {generators = [], order = z1, orbits = []}
      else if k = 0 orelse k = n then
        if q = z2 then
          let
            val gens = symGroupGens n
          in
            {generators = gens, order = Comb.factorial n, orbits = orbitsFromPerms (n, gens)}
          end
        else
          (* Full monomial group F_q^* wr S_n acting faithfully on 1 .. n*(q-1) *)
          let
            val deg = n * q1
            val {gen = prim, ...} = FF.primRoot f
            val scalars = nonZeroFieldElems (f, Int.max (q1 + 2, 16))
            fun sIdx a =
              let fun lp i = if Vector.sub (scalars, i) = a then i else lp (i + 1)
              in lp 0 end
            (* Scale coord 0 by prim *)
            val scaleGen = Perm.fromImages (Vector.tabulate (deg, fn idx =>
              let val j = idx div q1 val si = idx mod q1
              in if j = 0 then sIdx (FF.mul (f, prim, Vector.sub (scalars, si))) + 1 else idx + 1 end))
            fun liftCoordPerm (p : Perm.t) : Perm.t =
              Perm.fromImages (Vector.tabulate (deg, fn idx =>
                let val j = idx div q1 val si = idx mod q1
                in (Perm.apply (p, j + 1) - 1) * q1 + si + 1 end))
            val gens = dedupNonIdPerms (scaleGen :: List.map liftCoordPerm (symGroupGens n))
            val ord = IntInf.* (powInf (IntInf.- (q, z1), n), Comb.factorial n)
          in
            {generators = gens, order = ord, orbits = orbitsFromPerms (deg, gens)}
          end
      else
        let
          val useDual = k > n - k
          val target = if useDual then dual c else c
          val words = canonicalSpanningWords (bdg, target)
          val {graph, colors, scalars, numActNodes} = buildCodeGraph (bdg, target, words, true)
          val res =
            (GraphIso.canonicalNauty
               {limits = nautyLimits bdg, nodeColors = SOME colors}
               (GraphCsr.fullView graph))
            handle GraphError.GraphError {code = GraphError.LimitExceeded, message} =>
              MathError.raiseError (MathError.Budget, "LinCode.automorphismGroup", message)
                 | GraphError.GraphError {message, ...} =>
              MathError.raiseError (MathError.Domain, "LinCode.automorphismGroup", message)
          val gens =
            if q = z2 then
              dedupNonIdPerms (List.map (fn gVec =>
                Perm.fromImages (Vector.tabulate (n, fn j => Vector.sub (gVec, j) + 1))) (#generators res))
            else if not useDual then
              dedupNonIdPerms (List.map (fn gVec =>
                Perm.fromImages (Vector.tabulate (numActNodes, fn u => Vector.sub (gVec, u) + 1))) (#generators res))
            else
              (* Invert coordinate scalars lambda_j |-> lambda_j^(-1) to map Aut_mon(C^perp) -> Aut_mon(C) *)
              let
                fun sIdx a =
                  let fun lp i = if Vector.sub (scalars, i) = a then i else lp (i + 1)
                  in lp 0 end
                val oneIdx = sIdx (FF.one f)
              in
                dedupNonIdPerms (List.map (fn gVec =>
                  Perm.fromImages (Vector.tabulate (numActNodes, fn idx =>
                    let
                      val j = idx div q1
                      val si = idx mod q1
                      val img1 = Vector.sub (gVec, j * q1 + oneIdx)
                      val piJ = img1 div q1
                      val mu = Vector.sub (scalars, img1 mod q1)
                      val lam = FF.inv (f, mu)
                      val newSc = FF.mul (f, lam, Vector.sub (scalars, si))
                    in
                      piJ * q1 + sIdx newSc + 1
                    end))) (#generators res))
              end
        in
          {generators = gens, order = #groupSize res, orbits = orbitsFromPerms (numActNodes, gens)}
        end
    end

  fun permutationGroup (bdg : CodeBudget.t) (c as C {f, n, k, ...}) : aut_group =
    if n = 0 then {generators = [], order = z1, orbits = []}
    else if k = 0 orelse k = n then
      let val gens = symGroupGens n
      in {generators = gens, order = Comb.factorial n, orbits = orbitsFromPerms (n, gens)} end
    else if FF.order f = z2 then automorphismGroup bdg c
    else
      let
        val target = if k > n - k then dual c else c
        val words = canonicalSpanningWords (bdg, target)
        val {graph, colors, scalars, ...} = buildCodeGraph (bdg, target, words, false)
        val hubBase = n * Vector.length scalars
        val res =
          (GraphIso.canonicalNauty
             {limits = nautyLimits bdg, nodeColors = SOME colors}
             (GraphCsr.fullView graph))
          handle GraphError.GraphError {code = GraphError.LimitExceeded, message} =>
            MathError.raiseError (MathError.Budget, "LinCode.permutationGroup", message)
               | GraphError.GraphError {message, ...} =>
            MathError.raiseError (MathError.Domain, "LinCode.permutationGroup", message)
        val gens = dedupNonIdPerms (List.map (fn gVec =>
          Perm.fromImages (Vector.tabulate (n, fn j => Vector.sub (gVec, hubBase + j) - hubBase + 1))) (#generators res))
      in
        {generators = gens, order = #groupSize res, orbits = orbitsFromPerms (n, gens)}
      end

  fun isMonomiallyEquivalent (bdg : CodeBudget.t) (c1 as C r1, c2 as C r2) : bool =
    if not (sameField (#f r1, #f r2)) orelse #n r1 <> #n r2 orelse #k r1 <> #k r2 then false
    else if #k r1 = 0 orelse #k r1 = #n r1 then true
    else
      let
        val useDual = #k r1 > #n r1 - #k r1
        val t1 = if useDual then dual c1 else c1
        val t2 = if useDual then dual c2 else c2
        val w1 = canonicalSpanningWords (bdg, t1)
        val w2 = canonicalSpanningWords (bdg, t2)
      in
        if List.length w1 <> List.length w2 then false
        else
          let
            val g1 = buildCodeGraph (bdg, t1, w1, true)
            val g2 = buildCodeGraph (bdg, t2, w2, true)
            val lim = nautyLimits bdg
            val vw1 = GraphCsr.fullView (#graph g1)
            val vw2 = GraphCsr.fullView (#graph g2)
            val res1 =
              (GraphIso.canonicalNauty {limits = lim, nodeColors = SOME (#colors g1)} vw1)
              handle GraphError.GraphError {code = GraphError.LimitExceeded, message} =>
                MathError.raiseError (MathError.Budget, "LinCode.isMonomiallyEquivalent", message)
            val res2 =
              (GraphIso.canonicalNauty {limits = lim, nodeColors = SOME (#colors g2)} vw2)
              handle GraphError.GraphError {code = GraphError.LimitExceeded, message} =>
                MathError.raiseError (MathError.Budget, "LinCode.isMonomiallyEquivalent", message)
          in
            if #groupSize res1 <> #groupSize res2 then false
            else
              let
                val ord1 = #canonicalOrder res1
                val ord2 = #canonicalOrder res2
                val cCols1 = Vector.map (fn u => Vector.sub (#colors g1, u)) ord1
                val cCols2 = Vector.map (fn u => Vector.sub (#colors g2, u)) ord2
              in
                if cCols1 <> cCols2 then false
                else
                  let
                    val cf1 = GraphIso.canonicalForm (vw1, ord1)
                    val cf2 = GraphIso.canonicalForm (vw2, ord2)
                    val m1 = GraphCsr.edgeCount cf1
                    val m2 = GraphCsr.edgeCount cf2
                    fun edgesEq e =
                      if e >= m1 then true
                      else if GraphCsr.edgeEndpoints (cf1, e) = GraphCsr.edgeEndpoints (cf2, e)
                              andalso GraphCsr.edgeDirected (cf1, e) = GraphCsr.edgeDirected (cf2, e)
                      then edgesEq (e + 1)
                      else false
                  in
                    m1 = m2 andalso edgesEq 0
                  end
              end
          end
      end

  (* ---- Classical bounds and built-in BKLC table ---- *)

  fun singletonBound (n : int, k : int) : int =
    if n < 0 orelse k < 0 orelse k > n then
      MathError.raiseError (MathError.Domain, "LinCode.singletonBound", "require 0 <= k <= n")
    else if k = 0 then 0
    else n - k + 1

  fun sphereVolume (q : IntInf.int, n : int, radius : int) : IntInf.int =
    let
      val q1 = IntInf.- (q, z1)
      fun go (i, acc) =
        if i > radius then acc
        else go (i + 1, IntInf.+ (acc, IntInf.* (Comb.binomial (IntInf.fromInt n, i), powInf (q1, i))))
    in
      go (0, z0)
    end

  fun hammingBound (q : IntInf.int, n : int, k : int) : int =
    if IntInf.< (q, z2) orelse n < 0 orelse k < 0 orelse k > n then
      MathError.raiseError (MathError.Domain, "LinCode.hammingBound", "invalid parameters")
    else if k = 0 then 0
    else
      let
        val limit = powInf (q, n - k)
        val sing = n - k + 1
        fun findT (t, vol) =
          if 2 * t + 1 >= sing then t
          else
            let
              val nextTerm = IntInf.* (Comb.binomial (IntInf.fromInt n, t + 1), powInf (IntInf.- (q, z1), t + 1))
              val vol' = IntInf.+ (vol, nextTerm)
            in
              if IntInf.<= (vol', limit) then findT (t + 1, vol') else t
            end
        val tMax = findT (0, z1)
      in
        Int.min (sing, 2 * tMax + 2)
      end

  fun plotkinBound (q : IntInf.int, n : int, k : int) : int =
    if IntInf.< (q, z2) orelse n < 0 orelse k < 0 orelse k > n then
      MathError.raiseError (MathError.Domain, "LinCode.plotkinBound", "invalid parameters")
    else if k = 0 then 0
    else
      let
        val qk1 = powInf (q, k - 1)
        val num = IntInf.* (IntInf.* (IntInf.fromInt n, IntInf.- (q, z1)), qk1)
        val den = IntInf.- (IntInf.* (q, qk1), z1)
        val linPlotkin = IntInf.toInt (IntInf.quot (num, den))
      in
        Int.min (n - k + 1, linPlotkin)
      end

  fun griesmerBound (q : IntInf.int, k : int, d : int) : int =
    if IntInf.< (q, z2) orelse k < 0 orelse d < 0 then
      MathError.raiseError (MathError.Domain, "LinCode.griesmerBound", "invalid parameters")
    else if k = 0 orelse d = 0 then 0
    else
      let
        val dInf = IntInf.fromInt d
        fun go (i, qi, acc) =
          if i >= k then IntInf.toInt acc
          else
            let
              val ceilTerm = IntInf.quot (IntInf.- (IntInf.+ (dInf, qi), z1), qi)
            in
              go (i + 1, IntInf.* (qi, q), IntInf.+ (acc, ceilTerm))
            end
      in
        go (0, z1, z0)
      end

  fun griesmerMaxDistance (q : IntInf.int, n : int, k : int) : int =
    if k = 0 then 0
    else
      let
        val sing = n - k + 1
        fun search (lo, hi) =
          if lo >= hi then lo
          else
            let val mid = (lo + hi + 1) div 2
            in
              if griesmerBound (q, k, mid) <= n then search (mid, hi)
              else search (lo, mid - 1)
            end
      in
        search (1, sing)
      end

  fun gilbertVarshamovBound (q : IntInf.int, n : int, k : int) : int =
    if IntInf.< (q, z2) orelse n < 0 orelse k < 0 orelse k > n then
      MathError.raiseError (MathError.Domain, "LinCode.gilbertVarshamovBound", "invalid parameters")
    else if k = 0 then 0
    else if k = n then 1
    else
      let
        val target = powInf (q, n - k)
        val q1 = IntInf.- (q, z1)
        fun go (d, accVol) =
          if d > n - k + 1 then d - 1
          else if IntInf.< (accVol, target) then
            let
              val nextTerm = IntInf.* (Comb.binomial (IntInf.fromInt (n - 1), d - 1), powInf (q1, d - 1))
            in
              go (d + 1, IntInf.+ (accVol, nextTerm))
            end
          else d - 1
      in
        Int.max (1, go (2, z1))
      end

  (* Compact built-in exact BKLC table for classic optimal binary/ternary/quaternary codes *)
  val builtinBklc : bklc_entry list = [
    {q = z2, n = 7, k = 4, dMin = 3, dMax = 3},
    {q = z2, n = 7, k = 3, dMin = 4, dMax = 4},
    {q = z2, n = 8, k = 4, dMin = 4, dMax = 4},
    {q = z2, n = 15, k = 11, dMin = 3, dMax = 3},
    {q = z2, n = 15, k = 7, dMin = 5, dMax = 5},
    {q = z2, n = 15, k = 5, dMin = 7, dMax = 7},
    {q = z2, n = 15, k = 4, dMin = 8, dMax = 8},
    {q = z2, n = 16, k = 11, dMin = 4, dMax = 4},
    {q = z2, n = 16, k = 7, dMin = 6, dMax = 6},
    {q = z2, n = 16, k = 5, dMin = 8, dMax = 8},
    {q = z2, n = 23, k = 12, dMin = 7, dMax = 7},
    {q = z2, n = 24, k = 12, dMin = 8, dMax = 8},
    {q = IntInf.fromInt 3, n = 4, k = 2, dMin = 3, dMax = 3},
    {q = IntInf.fromInt 3, n = 11, k = 6, dMin = 5, dMax = 5},
    {q = IntInf.fromInt 3, n = 12, k = 6, dMin = 6, dMax = 6},
    {q = IntInf.fromInt 4, n = 5, k = 2, dMin = 4, dMax = 4},
    {q = IntInf.fromInt 4, n = 6, k = 3, dMin = 4, dMax = 4}
  ]

  fun bklcBounds (hookOpt : bklc_hook option) (q : IntInf.int, n : int, k : int) : bklc_entry =
    if IntInf.< (q, z2) orelse n < 0 orelse k < 0 orelse k > n then
      MathError.raiseError (MathError.Domain, "LinCode.bklcBounds", "invalid parameters")
    else if k = 0 then {q = q, n = n, k = 0, dMin = 0, dMax = 0}
    else if k = 1 then {q = q, n = n, k = 1, dMin = n, dMax = n}
    else if k = n then {q = q, n = n, k = n, dMin = 1, dMax = 1}
    else if k = n - 1 then {q = q, n = n, k = n - 1, dMin = 2, dMax = 2}
    else
      case Option.mapPartial (fn h => h (q, n, k)) hookOpt of
        SOME entry => entry
      | NONE =>
          (case List.find (fn e => #q e = q andalso #n e = n andalso #k e = k) builtinBklc of
             SOME entry => entry
           | NONE =>
               let
                 val lo = gilbertVarshamovBound (q, n, k)
                 val hi =
                   Int.min (singletonBound (n, k),
                     Int.min (hammingBound (q, n, k),
                       Int.min (plotkinBound (q, n, k), griesmerMaxDistance (q, n, k))))
               in
                 {q = q, n = n, k = k, dMin = Int.min (lo, hi), dMax = hi}
               end)
end
