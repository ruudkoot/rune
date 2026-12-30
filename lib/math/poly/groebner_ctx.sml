(* Runtime-context multivariate Groebner and standard bases over arbitrary
   `RingCtx.field_ctx` and `RingCtx.euclidean_ctx` (Kandri-Rody-Kapur strong
   Groebner bases over `Z` via D-polynomials and S-polynomials), supporting
   global, local (`NegLex`, `NegGrevLex`), product, weighted, and full-rank
   `MatrixOrder` orderings with pure immutable state (zero `ref`).

   Implements: GROEBNER_CTX *)

structure GroebnerCtx :> GROEBNER_CTX =
struct
  type mono = MPoly.mono

  datatype mono_order =
      Lex
    | GrLex
    | GrevLex
    | NegLex
    | NegGrevLex
    | Block of int * mono_order * mono_order
    | ProductOrder of (int * mono_order) list
    | Weighted of int vector * mono_order
    | MatrixOrder of IntInf.int vector vector

  type ring = {spec : MPoly.ring_spec, order : mono_order}
  type 'a term = 'a * mono
  type 'a poly = {ring : ring, terms : 'a term list}

  type budget = {
    math : MathBudget.t,
    maxSPolys : int,
    maxBasisSize : int,
    maxDegree : int,
    maxTerms : int
  }

  type 'a cofactor_cert = {
    dividend : 'a poly,
    divisors : 'a poly list,
    quotients : 'a poly list,
    remainder : 'a poly
  }

  type 'a basis_info = {
    basis : 'a poly list,
    sPolysReduced : int,
    dPolysReduced : int,
    pairsSkipped : int
  }

  type 'a partial_info = {
    partialBasis : 'a poly list,
    sPolysReduced : int,
    dPolysReduced : int
  }

  val zeroI : IntInf.int = IntInf.fromInt 0

  val defaultBudget : budget = {
    math = MathBudget.default,
    maxSPolys = 5000,
    maxBasisSize = 256,
    maxDegree = 64,
    maxTerms = 20000
  }

  val strict16MiBBudget : budget = {
    math = MathBudget.strict16MiB,
    maxSPolys = 250,
    maxBasisSize = 48,
    maxDegree = 16,
    maxTerms = 2000
  }

  fun fromMathBudget (mb : MathBudget.t) : budget = {
    math = mb,
    maxSPolys = Int.min (#maxIters mb, 5000),
    maxBasisSize = Int.min (#maxMatrixDim mb, 256),
    maxDegree = Int.min (#maxDegree mb, 64),
    maxTerms = Int.min (#maxIters mb * 4, 20000)
  }

  (* ---- Local merge sort ---- *)

  fun mergeSortBy (cmp : 'a * 'a -> order) (xs : 'a list) : 'a list =
    let
      fun split [] = ([], [])
        | split [a] = ([a], [])
        | split (a :: b :: rest) =
            let val (l, r) = split rest in (a :: l, b :: r) end
      fun merge ([], bs) = bs
        | merge (as0, []) = as0
        | merge (a :: as0, b :: bs0) =
            case cmp (a, b) of
              GREATER => b :: merge (a :: as0, bs0)
            | _ => a :: merge (as0, b :: bs0)
      fun sort [] = []
        | sort [a] = [a]
        | sort l =
            let val (l1, l2) = split l in merge (sort l1, sort l2) end
    in
      sort xs
    end

  (* ---- Order, ring, and budget validation ---- *)

  fun hasFullColumnRank (n : int, rows : IntInf.int vector vector) : bool =
    let
      val m = Vector.length rows
    in
      if n = 0 then true
      else if m < n then false
      else
        let
          val mat =
            Array.tabulate (m, fn i =>
              Array.tabulate (n, fn j => Rational.fromIntInf (Vector.sub (Vector.sub (rows, i), j))))
          fun elim (col, pivotRow) =
            if col >= n then true
            else if pivotRow >= m then false
            else
              let
                fun findPiv r =
                  if r >= m then NONE
                  else if not (Rational.isZero (Array.sub (Array.sub (mat, r), col))) then SOME r
                  else findPiv (r + 1)
              in
                case findPiv pivotRow of
                  NONE => false
                | SOME pRow =>
                    let
                      val () =
                        if pRow <> pivotRow then
                          let
                            val tmp = Array.sub (mat, pivotRow)
                          in
                            Array.update (mat, pivotRow, Array.sub (mat, pRow));
                            Array.update (mat, pRow, tmp)
                          end
                        else ()
                      val pivArr = Array.sub (mat, pivotRow)
                      val pivVal = Array.sub (pivArr, col)
                      fun elimRows r =
                        if r >= m then ()
                        else
                          let
                            val rowArr = Array.sub (mat, r)
                            val entry = Array.sub (rowArr, col)
                          in
                            if Rational.isZero entry then elimRows (r + 1)
                            else
                              let
                                val fac = Rational./ (entry, pivVal)
                                fun subCols c =
                                  if c >= n then ()
                                  else
                                    (Array.update (rowArr, c,
                                       Rational.- (Array.sub (rowArr, c),
                                         Rational.* (fac, Array.sub (pivArr, c))));
                                     subCols (c + 1))
                              in
                                subCols col;
                                elimRows (r + 1)
                              end
                          end
                    in
                      elimRows (pivotRow + 1);
                      elim (col + 1, pivotRow + 1)
                    end
              end
        in
          elim (0, 0)
        end
    end

  fun validateOrder (n : int, ord : mono_order) : unit =
    if n < 0 then
      MathError.raiseError (MathError.Domain, "GroebnerCtx", "numVars must be >= 0")
    else
      case ord of
        Lex => ()
      | GrLex => ()
      | GrevLex => ()
      | NegLex => ()
      | NegGrevLex => ()
      | Block (k, o1, o2) =>
          if k < 0 orelse k > n then
            MathError.raiseError (MathError.Domain, "GroebnerCtx",
              "Block split out of range")
          else
            (validateOrder (k, o1); validateOrder (n - k, o2))
      | ProductOrder blocks =>
          let
            fun chk ([], total) =
                  if total = n then ()
                  else MathError.raiseError (MathError.DimensionMismatch, "GroebnerCtx",
                    "ProductOrder block sizes do not sum to numVars")
              | chk ((k, subOrd) :: rest, total) =
                  if k < 0 then
                    MathError.raiseError (MathError.Domain, "GroebnerCtx",
                      "ProductOrder block size must be >= 0")
                  else
                    (validateOrder (k, subOrd); chk (rest, total + k))
          in
            chk (blocks, 0)
          end
      | Weighted (w, tie) =>
          if Vector.length w <> n then
            MathError.raiseError (MathError.DimensionMismatch, "GroebnerCtx",
              "Weighted vector length does not match numVars")
          else
            validateOrder (n, tie)
      | MatrixOrder rows =>
          let
            val m = Vector.length rows
            fun chkRow i =
              if i >= m then ()
              else if Vector.length (Vector.sub (rows, i)) <> n then
                MathError.raiseError (MathError.DimensionMismatch, "GroebnerCtx",
                  "MatrixOrder row length does not match numVars")
              else chkRow (i + 1)
          in
            chkRow 0;
            if hasFullColumnRank (n, rows) then ()
            else MathError.raiseError (MathError.Domain, "GroebnerCtx",
              "MatrixOrder must have full column rank n")
          end

  fun validateRing (r : ring) : unit =
    let
      val vars = #vars (#spec r)
      val n = Vector.length vars
      fun checkDistinct i =
        if i >= n then ()
        else
          let
            val vi = Vector.sub (vars, i)
            val () =
              if String.size vi = 0 then
                MathError.raiseError (MathError.Domain, "GroebnerCtx", "variable name must be non-empty")
              else ()
            fun checkAgainst j =
              if j >= n then ()
              else if Vector.sub (vars, j) = vi then
                MathError.raiseError (MathError.Domain, "GroebnerCtx",
                  "duplicate variable name \"" ^ vi ^ "\"")
              else checkAgainst (j + 1)
          in
            checkAgainst (i + 1);
            checkDistinct (i + 1)
          end
    in
      checkDistinct 0;
      validateOrder (n, #order r)
    end

  fun validateBudget (bdg : budget) : unit =
    if #maxSPolys bdg < 0 orelse #maxBasisSize bdg < 0
       orelse #maxDegree bdg < 0 orelse #maxTerms bdg < 0
    then
      MathError.raiseError (MathError.Domain, "GroebnerCtx", "budget limits must be non-negative")
    else
      MathBudget.checkDegree (#math bdg, "GroebnerCtx", #maxDegree bdg)

  fun equalIntVec (a : int vector, b : int vector) : bool =
    let
      val n = Vector.length a
      fun go i = i >= n orelse (Vector.sub (a, i) = Vector.sub (b, i) andalso go (i + 1))
    in
      n = Vector.length b andalso go 0
    end

  fun equalInfVec (a : IntInf.int vector, b : IntInf.int vector) : bool =
    let
      val n = Vector.length a
      fun go i = i >= n orelse (Vector.sub (a, i) = Vector.sub (b, i) andalso go (i + 1))
    in
      n = Vector.length b andalso go 0
    end

  fun equalInfMat (a : IntInf.int vector vector, b : IntInf.int vector vector) : bool =
    let
      val m = Vector.length a
      fun go i = i >= m orelse (equalInfVec (Vector.sub (a, i), Vector.sub (b, i)) andalso go (i + 1))
    in
      m = Vector.length b andalso go 0
    end

  fun equalStringVec (a : string vector, b : string vector) : bool =
    let
      val n = Vector.length a
      fun go i = i >= n orelse (Vector.sub (a, i) = Vector.sub (b, i) andalso go (i + 1))
    in
      n = Vector.length b andalso go 0
    end

  fun equalOrder (Lex, Lex) = true
    | equalOrder (GrLex, GrLex) = true
    | equalOrder (GrevLex, GrevLex) = true
    | equalOrder (NegLex, NegLex) = true
    | equalOrder (NegGrevLex, NegGrevLex) = true
    | equalOrder (Block (k1, a1, b1), Block (k2, a2, b2)) =
        k1 = k2 andalso equalOrder (a1, a2) andalso equalOrder (b1, b2)
    | equalOrder (ProductOrder bs1, ProductOrder bs2) =
        let
          fun go ([], []) = true
            | go ((k1, o1) :: r1, (k2, o2) :: r2) =
                k1 = k2 andalso equalOrder (o1, o2) andalso go (r1, r2)
            | go _ = false
        in
          go (bs1, bs2)
        end
    | equalOrder (Weighted (w1, t1), Weighted (w2, t2)) =
        equalIntVec (w1, w2) andalso equalOrder (t1, t2)
    | equalOrder (MatrixOrder m1, MatrixOrder m2) = equalInfMat (m1, m2)
    | equalOrder _ = false

  fun equalRing (r1 : ring, r2 : ring) : bool =
    equalStringVec (#vars (#spec r1), #vars (#spec r2))
    andalso equalOrder (#order r1, #order r2)

  fun requireSameRing (oper : string, r1 : ring, r2 : ring) : unit =
    if equalRing (r1, r2) then ()
    else MathError.raiseError (MathError.RingMismatch, "GroebnerCtx." ^ oper,
      "polynomials belong to different rings")

  (* ---- Monomial operations & comparisons ---- *)

  fun validateMono (n : int, m : mono) : unit =
    if Vector.length m <> n then
      MathError.raiseError (MathError.DimensionMismatch, "GroebnerCtx",
        "monomial length does not match numVars")
    else
      let
        fun go i =
          if i >= n then ()
          else if Vector.sub (m, i) < 0 then
            MathError.raiseError (MathError.Domain, "GroebnerCtx", "monomial exponent must be >= 0")
          else go (i + 1)
      in
        go 0
      end

  fun zeroMono (n : int) : mono = Vector.tabulate (n, fn _ => 0)
  fun unitMono (n : int, idx : int) : mono = Vector.tabulate (n, fn i => if i = idx then 1 else 0)

  fun monoDegSlice (m : mono, start : int, len : int) : int =
    let
      val stop = start + len
      fun go (i, acc) = if i >= stop then acc else go (i + 1, acc + Vector.sub (m, i))
    in
      go (start, 0)
    end

  fun monoDeg (m : mono) : int = monoDegSlice (m, 0, Vector.length m)
  fun equalMono (a : mono, b : mono) : bool = equalIntVec (a, b)

  fun monoDivides (a : mono, b : mono) : bool =
    let
      val n = Vector.length a
      fun go i = i >= n orelse (Vector.sub (a, i) <= Vector.sub (b, i) andalso go (i + 1))
    in
      go 0
    end

  fun monoCoprime (a : mono, b : mono) : bool =
    let
      val n = Vector.length a
      fun go i =
        i >= n orelse ((Vector.sub (a, i) = 0 orelse Vector.sub (b, i) = 0) andalso go (i + 1))
    in
      go 0
    end

  fun monoMul (a : mono, b : mono) : mono =
    Vector.tabulate (Vector.length a, fn i => Vector.sub (a, i) + Vector.sub (b, i))

  fun monoDiv (a : mono, b : mono) : mono =
    Vector.tabulate (Vector.length a, fn i => Vector.sub (a, i) - Vector.sub (b, i))

  fun monoLcm (a : mono, b : mono) : mono =
    Vector.tabulate (Vector.length a, fn i => Int.max (Vector.sub (a, i), Vector.sub (b, i)))

  fun compareLexSlice (a : mono, b : mono, start : int, len : int) : order =
    let
      val stop = start + len
      fun go i =
        if i >= stop then EQUAL
        else
          let val ai = Vector.sub (a, i) val bi = Vector.sub (b, i) in
            if ai < bi then LESS
            else if ai > bi then GREATER
            else go (i + 1)
          end
    in
      go start
    end

  fun compareGrevLexSlice (a : mono, b : mono, start : int, len : int) : order =
    let
      val degA = monoDegSlice (a, start, len)
      val degB = monoDegSlice (b, start, len)
    in
      if degA < degB then LESS
      else if degA > degB then GREATER
      else
        let
          fun go i =
            if i < start then EQUAL
            else
              let val ai = Vector.sub (a, i) val bi = Vector.sub (b, i) in
                if ai < bi then GREATER
                else if ai > bi then LESS
                else go (i - 1)
              end
        in
          go (start + len - 1)
        end
    end

  fun compareNegLexSlice (a : mono, b : mono, start : int, len : int) : order =
    case compareLexSlice (a, b, start, len) of
      LESS => GREATER
    | GREATER => LESS
    | EQUAL => EQUAL

  fun compareNegGrevLexSlice (a : mono, b : mono, start : int, len : int) : order =
    let
      val degA = monoDegSlice (a, start, len)
      val degB = monoDegSlice (b, start, len)
    in
      if degA < degB then GREATER
      else if degA > degB then LESS
      else
        let
          fun go i =
            if i < start then EQUAL
            else
              let val ai = Vector.sub (a, i) val bi = Vector.sub (b, i) in
                if ai < bi then GREATER
                else if ai > bi then LESS
                else go (i - 1)
              end
        in
          go (start + len - 1)
        end
    end

  fun compareOrderSlice (ord : mono_order, a : mono, b : mono, start : int, len : int) : order =
    case ord of
      Lex => compareLexSlice (a, b, start, len)
    | GrLex =>
        let
          val degA = monoDegSlice (a, start, len)
          val degB = monoDegSlice (b, start, len)
        in
          if degA < degB then LESS
          else if degA > degB then GREATER
          else compareLexSlice (a, b, start, len)
        end
    | GrevLex => compareGrevLexSlice (a, b, start, len)
    | NegLex => compareNegLexSlice (a, b, start, len)
    | NegGrevLex => compareNegGrevLexSlice (a, b, start, len)
    | Block (k, o1, o2) =>
        (case compareOrderSlice (o1, a, b, start, k) of
           EQUAL => compareOrderSlice (o2, a, b, start + k, len - k)
         | res => res)
    | ProductOrder blocks =>
        let
          fun go ([], _) = EQUAL
            | go ((k, subOrd) :: rest, off) =
                (case compareOrderSlice (subOrd, a, b, off, k) of
                   EQUAL => go (rest, off + k)
                 | res => res)
        in
          go (blocks, start)
        end
    | Weighted (w, tie) =>
        let
          fun wDeg (m : mono) : IntInf.int =
            let
              fun go (j, acc) =
                if j >= len then acc
                else
                  let
                    val prod = IntInf.* (IntInf.fromInt (Vector.sub (w, j)),
                                         IntInf.fromInt (Vector.sub (m, start + j)))
                  in
                    go (j + 1, IntInf.+ (acc, prod))
                  end
            in
              go (0, zeroI)
            end
        in
          case IntInf.compare (wDeg a, wDeg b) of
            EQUAL => compareOrderSlice (tie, a, b, start, len)
          | res => res
        end
    | MatrixOrder rows =>
        let
          val m = Vector.length rows
          fun rowDot (row : IntInf.int vector, v : mono) : IntInf.int =
            let
              fun go (j, acc) =
                if j >= len then acc
                else go (j + 1, IntInf.+ (acc, IntInf.* (Vector.sub (row, j),
                                                         IntInf.fromInt (Vector.sub (v, start + j)))))
            in
              go (0, zeroI)
            end
          fun checkRow i =
            if i >= m then EQUAL
            else
              let val row = Vector.sub (rows, i) in
                case IntInf.compare (rowDot (row, a), rowDot (row, b)) of
                  EQUAL => checkRow (i + 1)
                | res => res
              end
        in
          checkRow 0
        end

  fun compareMonoRaw (ord : mono_order) (a : mono, b : mono) : order =
    compareOrderSlice (ord, a, b, 0, Vector.length a)

  fun compareMono (n : int, ord : mono_order) (a : mono, b : mono) : order =
    (validateOrder (n, ord);
     validateMono (n, a);
     validateMono (n, b);
     compareOrderSlice (ord, a, b, 0, n))

  fun isGlobalOrder (n : int, ord : mono_order) : bool =
    let
      val () = validateOrder (n, ord)
      val z = zeroMono n
      fun chk i =
        if i >= n then true
        else compareOrderSlice (ord, unitMono (n, i), z, 0, n) = GREATER andalso chk (i + 1)
    in
      chk 0
    end

  fun isLocalOrder (n : int, ord : mono_order) : bool =
    let
      val () = validateOrder (n, ord)
      val z = zeroMono n
      fun chk i =
        if i >= n then true
        else compareOrderSlice (ord, unitMono (n, i), z, 0, n) = LESS andalso chk (i + 1)
    in
      chk 0
    end

  (* ---- Sparse canonical term-list arithmetic ---- *)

  fun addTerms (r : 'a RingCtx.ring_ctx) (cmp : mono * mono -> order)
        (xs : 'a term list, ys : 'a term list) : 'a term list =
    let
      fun go ([], bs, acc) = List.revAppend (acc, bs)
        | go (as0, [], acc) = List.revAppend (acc, as0)
        | go ((a as (ca, ma)) :: arest, (b as (cb, mb)) :: brest, acc) =
            case cmp (ma, mb) of
              GREATER => go (arest, b :: brest, a :: acc)
            | LESS => go (a :: arest, brest, b :: acc)
            | EQUAL =>
                let val c = #add r (ca, cb) in
                  if #isZero r c then go (arest, brest, acc)
                  else go (arest, brest, (c, ma) :: acc)
                end
    in
      go (xs, ys, [])
    end

  fun negTerms (r : 'a RingCtx.ring_ctx) (xs : 'a term list) : 'a term list =
    List.map (fn (c, m) => (#neg r c, m)) xs

  fun subTerms (r : 'a RingCtx.ring_ctx) (cmp : mono * mono -> order)
        (xs : 'a term list, ys : 'a term list) : 'a term list =
    let
      fun go ([], bs, acc) = List.revAppend (acc, negTerms r bs)
        | go (as0, [], acc) = List.revAppend (acc, as0)
        | go ((a as (ca, ma)) :: arest, (b as (cb, mb)) :: brest, acc) =
            case cmp (ma, mb) of
              GREATER => go (arest, b :: brest, a :: acc)
            | LESS => go (a :: arest, brest, (#neg r cb, mb) :: acc)
            | EQUAL =>
                let val c = #sub r (ca, cb) in
                  if #isZero r c then go (arest, brest, acc)
                  else go (arest, brest, (c, ma) :: acc)
                end
    in
      go (xs, ys, [])
    end

  fun scaleTerms (r : 'a RingCtx.ring_ctx) (c : 'a, xs : 'a term list) : 'a term list =
    if #isZero r c then []
    else if #equal r (c, #one r) then xs
    else
      let
        fun go ([], acc) = List.rev acc
          | go ((ci, mi) :: rest, acc) =
              let val p = #mul r (c, ci) in
                if #isZero r p then go (rest, acc)
                else go (rest, (p, mi) :: acc)
              end
      in
        go (xs, [])
      end

  fun mulTermTerms (r : 'a RingCtx.ring_ctx) (c : 'a, m : mono, ts : 'a term list) : 'a term list =
    if #isZero r c then []
    else
      let
        val isOneC = #equal r (c, #one r)
        fun go ([], acc) = List.rev acc
          | go ((ci, mi) :: rest, acc) =
              let val c' = if isOneC then ci else #mul r (c, ci) in
                if #isZero r c' then go (rest, acc)
                else go (rest, (c', monoMul (m, mi)) :: acc)
              end
      in
        go (ts, [])
      end

  fun mergeTermLists (r : 'a RingCtx.ring_ctx) (cmp : mono * mono -> order)
        (lists : 'a term list list) : 'a term list =
    let
      fun pairMerge ([], acc) = acc
        | pairMerge ([x], acc) = x :: acc
        | pairMerge (x :: y :: rest, acc) = pairMerge (rest, addTerms r cmp (x, y) :: acc)
      fun loop [] = []
        | loop [x] = x
        | loop ls = loop (pairMerge (ls, []))
    in
      loop lists
    end

  fun mulTerms (r : 'a RingCtx.ring_ctx) (cmp : mono * mono -> order)
        (xs : 'a term list, ys : 'a term list) : 'a term list =
    case (xs, ys) of
      ([], _) => []
    | (_, []) => []
    | ([(cx, mx)], _) => mulTermTerms r (cx, mx, ys)
    | (_, [(cy, my)]) => mulTermTerms r (cy, my, xs)
    | _ =>
        let
          val (outer, inner) = if List.length xs <= List.length ys then (xs, ys) else (ys, xs)
        in
          mergeTermLists r cmp (List.map (fn (c, m) => mulTermTerms r (c, m, inner)) outer)
        end

  fun makeMonicTerms (fctx : 'a RingCtx.field_ctx) (ts : 'a term list) : 'a term list =
    let val r = #ring fctx in
      case ts of
        [] => []
      | (lc, _) :: _ =>
          if #equal r (lc, #one r) then ts
          else scaleTerms r (#inv fctx lc, ts)
    end

  fun normalizeUnitTerms (ectx : 'a RingCtx.euclidean_ctx) (ts : 'a term list) : 'a term list =
    let val r = #ring ectx in
      case ts of
        [] => []
      | (lc, _) :: _ =>
          let val {unitPart, ...} = #unitNormal ectx lc in
            if #equal r (unitPart, #one r) then ts
            else
              case #invOpt r unitPart of
                SOME invU => scaleTerms r (invU, ts)
              | NONE => ts
          end
    end

  fun normalizeRawTerms (r : 'a RingCtx.ring_ctx) (cmp : mono * mono -> order)
        (raw : 'a term list) : 'a term list =
    let
      val sorted =
        mergeSortBy
          (fn ((_, m1), (_, m2)) => cmp (m2, m1))
          (List.filter (fn (c, _) => not (#isZero r c)) raw)
      fun combine ([], acc) = List.rev acc
        | combine ([t], acc) = List.rev (t :: acc)
        | combine ((c1, m1) :: (c2, m2) :: rest, acc) =
            if cmp (m1, m2) = EQUAL then
              let val c = #add r (c1, c2) in
                if #isZero r c then combine (rest, acc)
                else combine ((c, m1) :: rest, acc)
              end
            else combine ((c2, m2) :: rest, (c1, m1) :: acc)
    in
      combine (sorted, [])
    end

  fun termsStats (ts : 'a term list) : int * int =
    let
      fun go ([], cnt, maxD) = (cnt, maxD)
        | go ((_, m) :: rest, cnt, maxD) =
            let val d = monoDeg m in
              go (rest, cnt + 1, if d > maxD then d else maxD)
            end
    in
      go (ts, 0, ~1)
    end

  fun ecartTerms (ts : 'a term list) : int =
    case ts of
      [] => 0
    | (_, lm) :: _ =>
        let val (_, maxD) = termsStats ts in maxD - monoDeg lm end

  (* ---- Public polynomial constructors and arithmetic ---- *)

  fun ringOf (p : 'a poly) : ring = #ring p

  fun fromTerms (ctx : 'a RingCtx.ring_ctx) (r : ring, rawTerms : ('a * mono) list) : 'a poly =
    let
      val () = validateRing r
      val n = Vector.length (#vars (#spec r))
      val () = List.app (fn (_, m) => validateMono (n, m)) rawTerms
    in
      {ring = r, terms = normalizeRawTerms ctx (compareMonoRaw (#order r)) rawTerms}
    end

  fun toTerms (p : 'a poly) : ('a * mono) list = #terms p

  fun fromMPoly (ctx : 'a RingCtx.ring_ctx) (r : ring, p : 'a MPoly.mpoly) : 'a poly =
    let
      val () = validateRing r
      val pSpec = MPoly.spec p
    in
      if not (equalStringVec (#vars (#spec r), #vars pSpec)) then
        MathError.raiseError (MathError.RingMismatch, "GroebnerCtx.fromMPoly",
          "MPoly variable spec disagrees with GroebnerCtx ring")
      else
        fromTerms ctx (r, MPoly.toTerms p)
    end

  fun toMPoly (ctx : 'a RingCtx.ring_ctx) (p : 'a poly) : 'a MPoly.mpoly =
    MPoly.fromTerms ctx (#spec (#ring p), #terms p)

  fun zero (r : ring) : 'a poly = (validateRing r; {ring = r, terms = []})

  fun one (ctx : 'a RingCtx.ring_ctx) (r : ring) : 'a poly =
    let
      val () = validateRing r
      val n = Vector.length (#vars (#spec r))
    in
      if #isZero ctx (#one ctx) then {ring = r, terms = []}
      else {ring = r, terms = [(#one ctx, zeroMono n)]}
    end

  fun isZero (p : 'a poly) : bool = List.null (#terms p)

  fun leadTerm (p : 'a poly) : ('a * mono) option =
    case #terms p of [] => NONE | lt :: _ => SOME lt

  fun leadCoeff (ctx : 'a RingCtx.ring_ctx) (p : 'a poly) : 'a =
    case #terms p of [] => #zero ctx | (c, _) :: _ => c

  fun leadMono (p : 'a poly) : mono option =
    case #terms p of [] => NONE | (_, m) :: _ => SOME m

  fun equal (ctx : 'a RingCtx.ring_ctx) (a : 'a poly, b : 'a poly) : bool =
    let
      fun eqT ([], []) = true
        | eqT ((c1, m1) :: xs, (c2, m2) :: ys) =
            #equal ctx (c1, c2) andalso equalMono (m1, m2) andalso eqT (xs, ys)
        | eqT _ = false
    in
      equalRing (#ring a, #ring b) andalso eqT (#terms a, #terms b)
    end

  fun add (ctx : 'a RingCtx.ring_ctx) (a : 'a poly, b : 'a poly) : 'a poly =
    let
      val r = #ring a
      val () = requireSameRing ("add", r, #ring b)
    in
      {ring = r, terms = addTerms ctx (compareMonoRaw (#order r)) (#terms a, #terms b)}
    end

  fun sub (ctx : 'a RingCtx.ring_ctx) (a : 'a poly, b : 'a poly) : 'a poly =
    let
      val r = #ring a
      val () = requireSameRing ("sub", r, #ring b)
    in
      {ring = r, terms = subTerms ctx (compareMonoRaw (#order r)) (#terms a, #terms b)}
    end

  fun neg (ctx : 'a RingCtx.ring_ctx) (a : 'a poly) : 'a poly =
    {ring = #ring a, terms = negTerms ctx (#terms a)}

  fun scale (ctx : 'a RingCtx.ring_ctx) (c : 'a, a : 'a poly) : 'a poly =
    {ring = #ring a, terms = scaleTerms ctx (c, #terms a)}

  fun mul (ctx : 'a RingCtx.ring_ctx) (a : 'a poly, b : 'a poly) : 'a poly =
    let
      val r = #ring a
      val () = requireSameRing ("mul", r, #ring b)
    in
      {ring = r, terms = mulTerms ctx (compareMonoRaw (#order r)) (#terms a, #terms b)}
    end

  fun toString (ctx : 'a RingCtx.ring_ctx) (p : 'a poly) : string =
    let
      val vars = #vars (#spec (#ring p))
      val n = Vector.length vars
      fun fmtMono (m : mono) : string option =
        let
          fun go (i, acc) =
            if i < 0 then acc
            else
              let val e = Vector.sub (m, i) in
                if e = 0 then go (i - 1, acc)
                else
                  let
                    val vName = Vector.sub (vars, i)
                    val fac = if e = 1 then vName else vName ^ "^" ^ Int.toString e
                  in
                    go (i - 1, fac :: acc)
                  end
              end
        in
          case go (n - 1, []) of
            [] => NONE
          | fs => SOME (String.concatWith "*" fs)
        end
      fun fmtTerm (c, m) =
        let val cs = #toString ctx c in
          case fmtMono m of
            NONE => cs
          | SOME ms => if #equal ctx (c, #one ctx) then ms else cs ^ "*" ^ ms
        end
    in
      case #terms p of
        [] => #toString ctx (#zero ctx)
      | ts => String.concatWith " + " (List.map fmtTerm ts)
    end

  fun verifyCofactor (ctx : 'a RingCtx.ring_ctx) (cert : 'a cofactor_cert) : bool =
    let
      val dividend = #dividend cert
      val r = #ring dividend
      val divisors = #divisors cert
      val quotients = #quotients cert
      val remainder = #remainder cert
      fun allSame [] = true
        | allSame (p :: ps) = equalRing (#ring p, r) andalso allSame ps
    in
      List.length divisors = List.length quotients
      andalso equalRing (#ring remainder, r)
      andalso allSame divisors
      andalso allSame quotients
      andalso
        let
          fun accum ([], [], acc) = acc
            | accum (q :: qs, g :: gs, acc) =
                if isZero q orelse isZero g then accum (qs, gs, acc)
                else accum (qs, gs, add ctx (acc, mul ctx (q, g)))
            | accum (_, _, acc) = acc
        in
          equal ctx (dividend, accum (quotients, divisors, remainder))
        end
    end

  (* ---- Field Division, Mora Normal Form, and Buchberger / Mora Standard Bases ---- *)

  fun divmodTermsField (fctx : 'a RingCtx.field_ctx)
        (cmp : mono * mono -> order, fTerms : 'a term list, gsTerms : 'a term list list)
        : 'a term list list * 'a term list =
    let
      val r = #ring fctx
      val s = List.length gsTerms
      val divs =
        Vector.fromList (List.map (fn ts =>
          case ts of [] => NONE | (lc, lm) :: tail => SOME (lc, lm, monoDeg lm, tail)) gsTerms)
      val revQs = Array.array (s, [])
      fun findDiv (lmP, lmDegP, i) =
        if i >= s then NONE
        else
          case Vector.sub (divs, i) of
            NONE => findDiv (lmP, lmDegP, i + 1)
          | SOME (lcG, lmG, lmDegG, tailG) =>
              if lmDegG <= lmDegP andalso monoDivides (lmG, lmP) then SOME (i, lcG, lmG, tailG)
              else findDiv (lmP, lmDegP, i + 1)
      fun loop ([], revRem) =
            (List.tabulate (s, fn i => List.rev (Array.sub (revQs, i))), List.rev revRem)
        | loop ((lt as (lcP, lmP)) :: restP, revRem) =
            case findDiv (lmP, monoDeg lmP, 0) of
              NONE => loop (restP, lt :: revRem)
            | SOME (i, lcG, lmG, tailG) =>
                let
                  val qC = if #equal r (lcG, #one r) then lcP else #divF fctx (lcP, lcG)
                  val qM = monoDiv (lmP, lmG)
                  val () = Array.update (revQs, i, (qC, qM) :: Array.sub (revQs, i))
                  val subT = mulTermTerms r (qC, qM, tailG)
                in
                  loop (subTerms r cmp (restP, subT), revRem)
                end
    in
      loop (fTerms, [])
    end

  fun divModField (fctx : 'a RingCtx.field_ctx) (f : 'a poly, gs : 'a poly list) : 'a cofactor_cert =
    let
      val r = #ring f
      val n = Vector.length (#vars (#spec r))
      val () = List.app (fn g => requireSameRing ("divModField", r, #ring g)) gs
      val () =
        if isGlobalOrder (n, #order r) then ()
        else MathError.raiseError (MathError.Domain, "GroebnerCtx.divModField",
          "divModField requires a global monomial order; use normalFormField for local orders")
      val cmp = compareMonoRaw (#order r)
      val (qs, rem) = divmodTermsField fctx (cmp, #terms f, List.map #terms gs)
    in
      {
        dividend = f,
        divisors = gs,
        quotients = List.map (fn ts => {ring = r, terms = ts}) qs,
        remainder = {ring = r, terms = rem}
      }
    end

  datatype 'b bounded_step =
      StepOk of 'b
    | StepExhausted of string

  (* Mora's ecart-ordered weak normal form (Greuel-Pfister Alg. 1.7.6) for local/mixed orders *)
  fun nfMoraTerms (fctx : 'a RingCtx.field_ctx)
        (cmp : mono * mono -> order, maxDegree : int, maxTerms : int, maxSteps : int,
         h0 : 'a term list, reducers0 : ('a term list * mono * int) list)
        : 'a term list bounded_step =
    let
      val r = #ring fctx
      fun findBestReducer (lmH : mono, tList : ('a term list * mono * int) list) =
        let
          fun scan ([], bestOpt) = bestOpt
            | scan ((g as (_, lmG, ecG)) :: rest, bestOpt) =
                if monoDivides (lmG, lmH) then
                  case bestOpt of
                    NONE => scan (rest, SOME g)
                  | SOME (_, _, bestEc) =>
                      if ecG < bestEc then scan (rest, SOME g) else scan (rest, bestOpt)
                else scan (rest, bestOpt)
        in
          scan (tList, NONE)
        end
      fun loop (cur, tList, steps) =
        case cur of
          [] => StepOk []
        | (lcH, lmH) :: restH =>
            if steps > maxSteps then StepExhausted "Mora normal form step limit exceeded"
            else
              let
                val (cnt, maxD) = termsStats cur
              in
                if maxD > maxDegree then StepExhausted "maxDegree limit exceeded"
                else if cnt > maxTerms then StepExhausted "maxTerms limit exceeded"
                else
                  case findBestReducer (lmH, tList) of
                    NONE => StepOk cur
                  | SOME (gTerms, lmG, ecG) =>
                      let
                        val ecH = maxD - monoDeg lmH
                        val tNext = if ecG > ecH then (cur, lmH, ecH) :: tList else tList
                        val (lcG, tailG) =
                          case gTerms of
                            (c, _) :: tlG => (c, tlG)
                          | [] => (#one r, [])
                        val qC = if #equal r (lcG, #one r) then lcH else #divF fctx (lcH, lcG)
                        val qM = monoDiv (lmH, lmG)
                        val cur' = subTerms r cmp (restH, mulTermTerms r (qC, qM, tailG))
                      in
                        loop (cur', tNext, steps + 1)
                      end
              end
    in
      loop (h0, reducers0, 0)
    end

  fun normalFormField (fctx : 'a RingCtx.field_ctx) (f : 'a poly, gs : 'a poly list) : 'a poly =
    let
      val r = #ring f
      val n = Vector.length (#vars (#spec r))
      val () = List.app (fn g => requireSameRing ("normalFormField", r, #ring g)) gs
      val cmp = compareMonoRaw (#order r)
    in
      if isGlobalOrder (n, #order r) then
        let val (_, rem) = divmodTermsField fctx (cmp, #terms f, List.map #terms gs) in
          {ring = r, terms = rem}
        end
      else
        let
          val reducers =
            List.mapPartial (fn g =>
              case #terms g of
                [] => NONE
              | ts as (_, lm) :: _ => SOME (ts, lm, ecartTerms ts)) gs
        in
          case nfMoraTerms fctx (cmp, #maxDegree defaultBudget * 2, #maxTerms defaultBudget * 2,
                                 #maxIters MathBudget.default, #terms f, reducers) of
            StepOk rem => {ring = r, terms = rem}
          | StepExhausted msg => MathError.raiseError (MathError.Budget, "GroebnerCtx.normalFormField", msg)
        end
    end

  type 'a f_entry = {
    id : int,
    terms : 'a term list,
    lm : mono,
    lmDeg : int,
    numTerms : int,
    sugar : int,
    ecart : int
  }

  type crit_pair = {
    i : int,
    j : int,
    lcm : mono,
    lcmDeg : int,
    sugar : int,
    pairId : int
  }

  fun comparePair (a : crit_pair, b : crit_pair) : order =
    case Int.compare (#sugar a, #sugar b) of
      EQUAL =>
        (case Int.compare (#lcmDeg a, #lcmDeg b) of
           EQUAL => Int.compare (#pairId a, #pairId b)
         | ord => ord)
    | ord => ord

  fun popMinPair (pairs : crit_pair list) : (crit_pair * crit_pair list) option =
    case pairs of
      [] => NONE
    | p0 :: rest0 =>
        let
          fun findMin (best, [], acc) = (best, acc)
            | findMin (best, p :: ps, acc) =
                case comparePair (p, best) of
                  LESS => findMin (p, ps, best :: acc)
                | _ => findMin (best, ps, p :: acc)
        in
          SOME (findMin (p0, rest0, []))
        end

  fun groebnerField (bdg : budget) (fctx : 'a RingCtx.field_ctx) (r : ring, gens : 'a poly list)
        : ('a basis_info, 'a partial_info) MathError.decision =
    let
      val () = validateBudget bdg
      val () = validateRing r
      val () = List.app (fn g => requireSameRing ("groebnerField", r, #ring g)) gens
      val rCtx = #ring fctx
      val n = Vector.length (#vars (#spec r))
      val globalOrd = isGlobalOrder (n, #order r)
      val cmp = compareMonoRaw (#order r)
      val maxSPolys = #maxSPolys bdg
      val maxBasisSize = #maxBasisSize bdg
      val maxDegree = #maxDegree bdg
      val maxTerms = #maxTerms bdg

      fun getE (st : 'a f_entry IntMap.map, id : int) : 'a f_entry = IntMap.lookup (st, id)

      fun insertActive (st : 'a f_entry IntMap.map, gid : int, active : int list) : int list =
        let
          val eNew = getE (st, gid)
          val dNew = #lmDeg eNew
          val lenNew = #numTerms eNew
          fun go [] = [gid]
            | go (x :: xs) =
                let val ex = getE (st, x) in
                  if dNew < #lmDeg ex orelse (dNew = #lmDeg ex andalso lenNew <= #numTerms ex) then
                    gid :: x :: xs
                  else x :: go xs
                end
        in
          go active
        end

      fun activeTotalTerms (st : 'a f_entry IntMap.map, active : int list) : int =
        List.foldl (fn (gid, acc) => acc + #numTerms (getE (st, gid))) 0 active

      fun reduceNormalGlobal (st : 'a f_entry IntMap.map, pTerms : 'a term list,
                              initSugar : int, active : int list)
            : ('a term list * int) bounded_step =
        let
          val (initCnt, initMaxDeg) = termsStats pTerms
        in
          if initMaxDeg > maxDegree then StepExhausted "maxDegree limit exceeded"
          else if initCnt > maxTerms then StepExhausted "maxTerms limit exceeded"
          else
            let
              val activeVec = Vector.fromList (List.map (fn id => getE (st, id)) active)
              val aLen = Vector.length activeVec
              fun findRed (lmP, lmDegP, k) =
                if k >= aLen then NONE
                else
                  let val e = Vector.sub (activeVec, k) in
                    if #lmDeg e <= lmDegP andalso monoDivides (#lm e, lmP) then SOME e
                    else findRed (lmP, lmDegP, k + 1)
                  end
              fun loop ([], revRem, _, sug) = StepOk (List.rev revRem, sug)
                | loop ((lt as (lcP, lmP)) :: restP, revRem, remCount, sug) =
                    let val lmDegP = monoDeg lmP in
                      if lmDegP > maxDegree then StepExhausted "maxDegree limit exceeded"
                      else
                        case findRed (lmP, lmDegP, 0) of
                          NONE =>
                            let val remCount' = remCount + 1 in
                              if remCount' > maxTerms then StepExhausted "maxTerms limit exceeded"
                              else loop (restP, lt :: revRem, remCount', sug)
                            end
                        | SOME e =>
                            let
                              val mQ = monoDiv (lmP, #lm e)
                              val qDeg = lmDegP - #lmDeg e
                              val sug' = Int.max (sug, #sugar e + qDeg)
                              val tailE = case #terms e of _ :: tlE => tlE | [] => []
                              val p' = subTerms rCtx cmp (restP, mulTermTerms rCtx (lcP, mQ, tailE))
                              val (cnt', maxDeg') = termsStats p'
                            in
                              if maxDeg' > maxDegree then StepExhausted "maxDegree limit exceeded"
                              else if remCount + cnt' > maxTerms then StepExhausted "maxTerms limit exceeded"
                              else loop (p', revRem, remCount, sug')
                            end
                    end
            in
              loop (pTerms, [], 0, initSugar)
            end
        end

      fun reduceNormal (st : 'a f_entry IntMap.map, pTerms : 'a term list,
                        initSugar : int, active : int list) : ('a term list * int) bounded_step =
        if globalOrd then
          reduceNormalGlobal (st, pTerms, initSugar, active)
        else
          let
            val reds = List.map (fn id =>
              let val e = getE (st, id) in (#terms e, #lm e, #ecart e) end) active
          in
            case nfMoraTerms fctx (cmp, maxDegree, maxTerms, maxSPolys * 4 + 200, pTerms, reds) of
              StepExhausted msg => StepExhausted msg
            | StepOk rem => StepOk (rem, initSugar)
          end

      fun gmUpdate (st : 'a f_entry IntMap.map, newEntry : 'a f_entry,
                    active : int list, pairs : crit_pair list, nextPid : int, skipped : int)
            : int list * crit_pair list * int * int =
        let
          val t = #id newEntry
          val lmT = #lm newEntry
          val lmDegT = #lmDeg newEntry
          val sugT = #sugar newEntry
          val cands = List.map (fn g =>
            let val lmG = #lm (getE (st, g)) in
              (g, monoLcm (lmG, lmT), monoCoprime (lmG, lmT))
            end) active
          fun filterMF ([], dAcc, sk) = (dAcc, sk)
            | filterMF ((c as (_, lcmG, coprimeG)) :: restC, dAcc, sk) =
                if coprimeG then filterMF (restC, c :: dAcc, sk)
                else
                  let fun dom (_, lcmO, _) = monoDivides (lcmO, lcmG) in
                    if List.exists dom restC orelse List.exists dom dAcc then
                      filterMF (restC, dAcc, sk + 1)
                    else filterMF (restC, c :: dAcc, sk)
                  end
          val (dList, sk1) = filterMF (cands, [], 0)
          fun filterProd ([], eAcc, pid, sk) = (eAcc, pid, sk)
            | filterProd ((g, lcmG, coprimeG) :: restD, eAcc, pid, sk) =
                if coprimeG then filterProd (restD, eAcc, pid, sk + 1)
                else
                  let
                    val eG = getE (st, g)
                    val lcmDeg = monoDeg lcmG
                    val sug = Int.max (#sugar eG + lcmDeg - #lmDeg eG, sugT + lcmDeg - lmDegT)
                    val pr : crit_pair = {i = g, j = t, lcm = lcmG, lcmDeg = lcmDeg, sugar = sug, pairId = pid}
                  in
                    filterProd (restD, pr :: eAcc, pid + 1, sk)
                  end
          val (newPairs, nextPid', sk2) = filterProd (dList, [], nextPid, 0)
          fun filterB ([], bAcc, sk) = (bAcc, sk)
            | filterB ((p as {i, j, lcm = lcmIJ, ...}) :: restB, bAcc, sk) =
                if monoDivides (lmT, lcmIJ) then
                  let
                    val lcmIT = monoLcm (#lm (getE (st, i)), lmT)
                    val lcmJT = monoLcm (#lm (getE (st, j)), lmT)
                  in
                    if equalMono (lcmIT, lcmIJ) orelse equalMono (lcmJT, lcmIJ) then
                      filterB (restB, p :: bAcc, sk)
                    else filterB (restB, bAcc, sk + 1)
                  end
                else filterB (restB, p :: bAcc, sk)
          val (survB, sk3) = filterB (pairs, [], 0)
          val prunedActive =
            if globalOrd then
              List.filter (fn g => not (monoDivides (lmT, #lm (getE (st, g))))) active
            else
              (* Keep low-ecart reducers for Mora normal form, only prune if dominated with <= ecart *)
              List.filter (fn g =>
                let val eg = getE (st, g) in
                  not (monoDivides (lmT, #lm eg) andalso #ecart newEntry <= #ecart eg)
                end) active
          val activeNew = insertActive (st, t, prunedActive)
        in
          (activeNew, List.revAppend (newPairs, survB), nextPid', skipped + sk1 + sk2 + sk3)
        end

      val indexedGens =
        let
          fun collect ([], _, acc) = List.rev acc
            | collect (g :: gs, idx, acc) =
                case #terms g of
                  [] => collect (gs, idx + 1, acc)
                | ts =>
                    let val (cnt, deg) = termsStats ts in
                      collect (gs, idx + 1, (idx, ts, deg, cnt) :: acc)
                    end
        in
          mergeSortBy
            (fn ((i1, _, d1, c1), (i2, _, d2, c2)) =>
               case Int.compare (d1, d2) of
                 EQUAL => (case Int.compare (c1, c2) of EQUAL => Int.compare (i1, i2) | o2 => o2)
               | o1 => o1)
            (collect (gens, 0, []))
        end

      fun addEntry (st : 'a f_entry IntMap.map, nextId : int, terms : 'a term list, sugar : int)
            : 'a f_entry IntMap.map * int * 'a f_entry =
        let
          val lm = case terms of (_, m) :: _ => m | [] => zeroMono n
          val e : 'a f_entry = {
            id = nextId,
            terms = terms,
            lm = lm,
            lmDeg = monoDeg lm,
            numTerms = List.length terms,
            sugar = sugar,
            ecart = ecartTerms terms
          }
        in
          (IntMap.insert (st, nextId, e), nextId + 1, e)
        end

      fun initLoop ([], st, nextId, active, pairs, nextPid, skipped) =
            StepOk (st, nextId, active, pairs, nextPid, skipped, NONE)
        | initLoop ((_, ts, deg, cnt) :: rest, st, nextId, active, pairs, nextPid, skipped) =
            if deg > maxDegree then StepExhausted "maxDegree limit exceeded"
            else if cnt > maxTerms then StepExhausted "maxTerms limit exceeded"
            else
              case reduceNormal (st, ts, deg, active) of
                StepExhausted msg => StepExhausted msg
              | StepOk ([], _) => initLoop (rest, st, nextId, active, pairs, nextPid, skipped)
              | StepOk (remTerms as ((_, lmR) :: _), sugR) =>
                  let
                    val monicRem = makeMonicTerms fctx remTerms
                    val (st1, nextId1, e) = addEntry (st, nextId, monicRem, sugR)
                  in
                    if monoDeg lmR = 0 then
                      if maxBasisSize < 1 then StepExhausted "maxBasisSize limit exceeded"
                      else StepOk (st1, nextId1, [#id e], [], nextPid, skipped, SOME e)
                    else
                      let
                        val (active', pairs', nextPid', skipped') =
                          gmUpdate (st1, e, active, pairs, nextPid, skipped)
                      in
                        if List.length active' > maxBasisSize then
                          StepExhausted "maxBasisSize limit exceeded"
                        else if activeTotalTerms (st1, active') > maxTerms then
                          StepExhausted "maxTerms limit exceeded"
                        else
                          initLoop (rest, st1, nextId1, active', pairs', nextPid', skipped')
                      end
                  end

      fun interReduceAndSort (st : 'a f_entry IntMap.map, activeIds : int list)
            : 'a poly list bounded_step =
        let
          val entries = List.map (fn id => getE (st, id)) activeIds
          fun isMin (e : 'a f_entry) =
            not (List.exists (fn oE =>
              #id oE <> #id e andalso monoDivides (#lm oE, #lm e)
              andalso (not (equalMono (#lm oE, #lm e)) orelse #id oE < #id e)) entries)
          val minimal = List.filter isMin entries
          val k = List.length minimal
          fun sortPolys ps =
            mergeSortBy (fn (p1, p2) =>
              case (#terms p1, #terms p2) of
                ((_, m1) :: _, (_, m2) :: _) =>
                  (case cmp (m1, m2) of GREATER => LESS | LESS => GREATER | EQUAL => EQUAL)
              | _ => EQUAL) ps
        in
          if not globalOrd then
            StepOk (sortPolys (List.map (fn e => {ring = r, terms = #terms e}) minimal))
          else
            let
              val arr = Array.fromList (List.map (fn e => (#terms e, #lm e, #lmDeg e)) minimal)
              fun redExcl (selfIdx, pTerms) =
                let
                  fun findDiv (lmP, lmDegP, j) =
                    if j >= k then NONE
                    else if j = selfIdx then findDiv (lmP, lmDegP, j + 1)
                    else
                      let val (gTs, lmG, lmDegG) = Array.sub (arr, j) in
                        if lmDegG <= lmDegP andalso monoDivides (lmG, lmP) then
                          SOME (lmG, case gTs of _ :: tlG => tlG | [] => [])
                        else findDiv (lmP, lmDegP, j + 1)
                      end
                  fun loop ([], revRem, _) = StepOk (List.rev revRem)
                    | loop ((lt as (lcP, lmP)) :: restP, revRem, remCnt) =
                        let val lmDegP = monoDeg lmP in
                          if lmDegP > maxDegree then StepExhausted "maxDegree limit exceeded"
                          else
                            case findDiv (lmP, lmDegP, 0) of
                              NONE =>
                                let val rc' = remCnt + 1 in
                                  if rc' > maxTerms then StepExhausted "maxTerms limit exceeded"
                                  else loop (restP, lt :: revRem, rc')
                                end
                            | SOME (lmG, tailG) =>
                                let
                                  val mQ = monoDiv (lmP, lmG)
                                  val p' = subTerms rCtx cmp (restP, mulTermTerms rCtx (lcP, mQ, tailG))
                                  val (cnt', maxD') = termsStats p'
                                in
                                  if maxD' > maxDegree then StepExhausted "maxDegree limit exceeded"
                                  else if remCnt + cnt' > maxTerms then StepExhausted "maxTerms limit exceeded"
                                  else loop (p', revRem, remCnt)
                                end
                        end
                in
                  loop (pTerms, [], 0)
                end
              fun redAll i =
                if i >= k then StepOk ()
                else
                  let val (ts, lm, lmDeg) = Array.sub (arr, i) in
                    case redExcl (i, ts) of
                      StepExhausted msg => StepExhausted msg
                    | StepOk redTs =>
                        (Array.update (arr, i, (makeMonicTerms fctx redTs, lm, lmDeg));
                         redAll (i + 1))
                  end
            in
              case redAll 0 of
                StepExhausted msg => StepExhausted msg
              | StepOk () =>
                  StepOk (sortPolys (List.tabulate (k, fn i => {ring = r, terms = #1 (Array.sub (arr, i))})))
            end
        end

      fun mainLoop (st, nextId, active, pairs, nextPid, sCount, skipped) =
        case popMinPair pairs of
          NONE =>
            (case interReduceAndSort (st, active) of
               StepOk basis =>
                 MathError.Decided {
                   basis = basis,
                   sPolysReduced = sCount,
                   dPolysReduced = 0,
                   pairsSkipped = skipped
                 }
             | StepExhausted reason =>
                 MathError.Undetermined {
                   reason = reason,
                   partial = {
                     partialBasis = List.map (fn id => {ring = r, terms = #terms (getE (st, id))}) active,
                     sPolysReduced = sCount,
                     dPolysReduced = 0
                   }
                 })
        | SOME (pair, restPairs) =>
            if sCount >= maxSPolys then
              MathError.Undetermined {
                reason = "maxSPolys limit exceeded",
                partial = {
                  partialBasis = List.map (fn id => {ring = r, terms = #terms (getE (st, id))}) active,
                  sPolysReduced = sCount,
                  dPolysReduced = 0
                }
              }
            else if #lcmDeg pair > maxDegree then
              MathError.Undetermined {
                reason = "maxDegree limit exceeded",
                partial = {
                  partialBasis = List.map (fn id => {ring = r, terms = #terms (getE (st, id))}) active,
                  sPolysReduced = sCount,
                  dPolysReduced = 0
                }
              }
            else
              let
                val sCount' = sCount + 1
                val eI = getE (st, #i pair)
                val eJ = getE (st, #j pair)
                val mI = monoDiv (#lcm pair, #lm eI)
                val mJ = monoDiv (#lcm pair, #lm eJ)
                val tailI = case #terms eI of _ :: tlI => tlI | [] => []
                val tailJ = case #terms eJ of _ :: tlJ => tlJ | [] => []
                val sTerms =
                  subTerms rCtx cmp (mulTermTerms rCtx (#one rCtx, mI, tailI),
                                     mulTermTerms rCtx (#one rCtx, mJ, tailJ))
              in
                case reduceNormal (st, sTerms, #sugar pair, active) of
                  StepExhausted reason =>
                    MathError.Undetermined {
                      reason = reason,
                      partial = {
                        partialBasis = List.map (fn id => {ring = r, terms = #terms (getE (st, id))}) active,
                        sPolysReduced = sCount',
                        dPolysReduced = 0
                      }
                    }
                | StepOk ([], _) => mainLoop (st, nextId, active, restPairs, nextPid, sCount', skipped)
                | StepOk (remTerms as ((_, lmR) :: _), sugR) =>
                    let
                      val monicRem = makeMonicTerms fctx remTerms
                      val (st1, nextId1, e) = addEntry (st, nextId, monicRem, sugR)
                    in
                      if monoDeg lmR = 0 then
                        MathError.Decided {
                          basis = [{ring = r, terms = #terms e}],
                          sPolysReduced = sCount',
                          dPolysReduced = 0,
                          pairsSkipped = skipped
                        }
                      else
                        let
                          val (active', pairs', nextPid', skipped') =
                            gmUpdate (st1, e, active, restPairs, nextPid, skipped)
                        in
                          if List.length active' > maxBasisSize then
                            MathError.Undetermined {
                              reason = "maxBasisSize limit exceeded",
                              partial = {
                                partialBasis = List.map (fn id => {ring = r, terms = #terms (getE (st1, id))}) active',
                                sPolysReduced = sCount',
                                dPolysReduced = 0
                              }
                            }
                          else if activeTotalTerms (st1, active') > maxTerms then
                            MathError.Undetermined {
                              reason = "maxTerms limit exceeded",
                              partial = {
                                partialBasis = List.map (fn id => {ring = r, terms = #terms (getE (st1, id))}) active',
                                sPolysReduced = sCount',
                                dPolysReduced = 0
                              }
                            }
                          else
                            mainLoop (st1, nextId1, active', pairs', nextPid', sCount', skipped')
                        end
                    end
              end
    in
      case initLoop (indexedGens, IntMap.empty, 0, [], [], 0, 0) of
        StepExhausted reason =>
          MathError.Undetermined {
            reason = reason,
            partial = {partialBasis = [], sPolysReduced = 0, dPolysReduced = 0}
          }
      | StepOk (_, _, _, _, _, skipped, SOME unitE) =>
          MathError.Decided {
            basis = [{ring = r, terms = #terms unitE}],
            sPolysReduced = 0,
            dPolysReduced = 0,
            pairsSkipped = skipped
          }
      | StepOk (st0, nextId0, active0, pairs0, nextPid0, skipped0, NONE) =>
          mainLoop (st0, nextId0, active0, pairs0, nextPid0, 0, skipped0)
    end

  fun isMemberField (fctx : 'a RingCtx.field_ctx) (gb : 'a poly list, f : 'a poly) : bool =
    let
      val r = #ring f
      val () = validateRing r
      val () = List.app (fn g => requireSameRing ("isMemberField", r, #ring g)) gb
    in
      if isZero f then true
      else if List.null gb then false
      else isZero (normalFormField fctx (f, gb))
    end

  fun hasZeroPrefix (k : int, m : mono) : bool =
    let
      fun go i = i >= k orelse (Vector.sub (m, i) = 0 andalso go (i + 1))
    in
      go 0
    end

  fun eliminateField (bdg : budget) (fctx : 'a RingCtx.field_ctx)
        (r : ring, gens : 'a poly list, elimCount : int)
        : ('a basis_info, 'a partial_info) MathError.decision =
    let
      val () = validateBudget bdg
      val () = validateRing r
      val n = Vector.length (#vars (#spec r))
      val () =
        if elimCount < 0 orelse elimCount > n then
          MathError.raiseError (MathError.Domain, "GroebnerCtx.eliminateField",
            "elimCount out of range")
        else ()
      val () = List.app (fn g => requireSameRing ("eliminateField", r, #ring g)) gens
      val rCtx = #ring fctx
    in
      if elimCount = 0 then groebnerField bdg fctx (r, gens)
      else
        let
          val rElim : ring = {spec = #spec r, order = Block (elimCount, GrevLex, GrevLex)}
          val gensElim = List.map (fn g => fromTerms rCtx (rElim, #terms g)) gens
        in
          case groebnerField bdg fctx (rElim, gensElim) of
            MathError.Undetermined {reason, partial = {partialBasis, sPolysReduced, dPolysReduced}} =>
              let
                val kept =
                  List.map (fn p => fromTerms rCtx (r, #terms p))
                    (List.filter (fn p =>
                      case leadMono p of SOME lm => hasZeroPrefix (elimCount, lm) | NONE => false)
                      partialBasis)
              in
                MathError.Undetermined {
                  reason = reason,
                  partial = {partialBasis = kept, sPolysReduced = sPolysReduced, dPolysReduced = dPolysReduced}
                }
              end
          | MathError.Decided {basis, sPolysReduced, dPolysReduced, pairsSkipped} =>
              let
                val elimOnly =
                  List.filter (fn p =>
                    case leadMono p of SOME lm => hasZeroPrefix (elimCount, lm) | NONE => false) basis
                val converted = List.map (fn p => fromTerms rCtx (r, #terms p)) elimOnly
              in
                if equalOrder (#order r, GrevLex) orelse List.null converted then
                  MathError.Decided {
                    basis = converted,
                    sPolysReduced = sPolysReduced,
                    dPolysReduced = dPolysReduced,
                    pairsSkipped = pairsSkipped
                  }
                else
                  let
                    val bdg2 : budget = {
                      math = #math bdg,
                      maxSPolys = Int.max (0, #maxSPolys bdg - sPolysReduced),
                      maxBasisSize = #maxBasisSize bdg,
                      maxDegree = #maxDegree bdg,
                      maxTerms = #maxTerms bdg
                    }
                  in
                    case groebnerField bdg2 fctx (r, converted) of
                      MathError.Decided res2 =>
                        MathError.Decided {
                          basis = #basis res2,
                          sPolysReduced = sPolysReduced + #sPolysReduced res2,
                          dPolysReduced = dPolysReduced + #dPolysReduced res2,
                          pairsSkipped = pairsSkipped + #pairsSkipped res2
                        }
                    | MathError.Undetermined {reason, partial} =>
                        MathError.Undetermined {
                          reason = reason,
                          partial = {
                            partialBasis = #partialBasis partial,
                            sPolysReduced = sPolysReduced + #sPolysReduced partial,
                            dPolysReduced = dPolysReduced + #dPolysReduced partial
                          }
                        }
                  end
              end
        end
    end

  (* ---- Euclidean-domain strong Groebner bases (Kandri-Rody-Kapur / Adams-Loustaunau Ch. 4.5) ---- *)

  fun divmodTermsEuclidean (ectx : 'a RingCtx.euclidean_ctx)
        (cmp : mono * mono -> order, fTerms : 'a term list, gsTerms : 'a term list list)
        : 'a term list list * 'a term list =
    let
      val r = #ring ectx
      val s = List.length gsTerms
      val divs =
        Vector.fromList (List.map (fn ts =>
          case ts of [] => NONE | (lc, lm) :: tail => SOME (lc, lm, monoDeg lm, tail)) gsTerms)
      val revQs = Array.array (s, [])

      (* Prefer an exact coefficient divisor first; otherwise any Euclidean divisor with q <> 0 *)
      fun findExactDiv (lcP, lmP, lmDegP, i) =
        if i >= s then NONE
        else
          case Vector.sub (divs, i) of
            NONE => findExactDiv (lcP, lmP, lmDegP, i + 1)
          | SOME (lcG, lmG, lmDegG, tailG) =>
              if lmDegG <= lmDegP andalso monoDivides (lmG, lmP) then
                case #exactDiv ectx (lcP, lcG) of
                  SOME qC => if #isZero r qC then findExactDiv (lcP, lmP, lmDegP, i + 1)
                             else SOME (i, qC, #zero r, lmG, tailG)
                | NONE => findExactDiv (lcP, lmP, lmDegP, i + 1)
              else findExactDiv (lcP, lmP, lmDegP, i + 1)

      fun findEuclidDiv (lcP, lmP, lmDegP, i) =
        if i >= s then NONE
        else
          case Vector.sub (divs, i) of
            NONE => findEuclidDiv (lcP, lmP, lmDegP, i + 1)
          | SOME (lcG, lmG, lmDegG, tailG) =>
              if lmDegG <= lmDegP andalso monoDivides (lmG, lmP) then
                let val (qC, remC) = #divRem ectx (lcP, lcG) in
                  if #isZero r qC orelse #equal r (remC, lcP) then
                    findEuclidDiv (lcP, lmP, lmDegP, i + 1)
                  else SOME (i, qC, remC, lmG, tailG)
                end
              else findEuclidDiv (lcP, lmP, lmDegP, i + 1)

      fun loop ([], revRem) =
            (List.tabulate (s, fn i => List.rev (Array.sub (revQs, i))), List.rev revRem)
        | loop ((lt as (lcP, lmP)) :: restP, revRem) =
            let
              val lmDegP = monoDeg lmP
              val stepOpt =
                case findExactDiv (lcP, lmP, lmDegP, 0) of
                  SOME x => SOME x
                | NONE => findEuclidDiv (lcP, lmP, lmDegP, 0)
            in
              case stepOpt of
                NONE => loop (restP, lt :: revRem)
              | SOME (i, qC, remC, lmG, tailG) =>
                  let
                    val qM = monoDiv (lmP, lmG)
                    val () = Array.update (revQs, i, (qC, qM) :: Array.sub (revQs, i))
                    val nextTail = subTerms r cmp (restP, mulTermTerms r (qC, qM, tailG))
                    val nextCur = if #isZero r remC then nextTail else (remC, lmP) :: nextTail
                  in
                    loop (nextCur, revRem)
                  end
            end
    in
      loop (fTerms, [])
    end

  fun divModEuclidean (ectx : 'a RingCtx.euclidean_ctx) (f : 'a poly, gs : 'a poly list)
        : 'a cofactor_cert =
    let
      val r = #ring f
      val n = Vector.length (#vars (#spec r))
      val () = List.app (fn g => requireSameRing ("divModEuclidean", r, #ring g)) gs
      val () =
        if isGlobalOrder (n, #order r) then ()
        else MathError.raiseError (MathError.Domain, "GroebnerCtx.divModEuclidean",
          "divModEuclidean requires a global monomial order")
      val cmp = compareMonoRaw (#order r)
      val (qs, rem) = divmodTermsEuclidean ectx (cmp, #terms f, List.map #terms gs)
    in
      {
        dividend = f,
        divisors = gs,
        quotients = List.map (fn ts => {ring = r, terms = ts}) qs,
        remainder = {ring = r, terms = rem}
      }
    end

  fun normalFormEuclidean (ectx : 'a RingCtx.euclidean_ctx) (f : 'a poly, gs : 'a poly list) : 'a poly =
    #remainder (divModEuclidean ectx (f, gs))

  type 'a e_entry = {
    id : int,
    terms : 'a term list,
    lc : 'a,
    lm : mono,
    lmDeg : int,
    numTerms : int
  }

  datatype euc_pair_kind = SPair | DPair

  type euc_pair = {
    kind : euc_pair_kind,
    i : int,
    j : int,
    lcm : mono,
    lcmDeg : int,
    pairId : int
  }

  fun compareEucPair (a : euc_pair, b : euc_pair) : order =
    case Int.compare (#lcmDeg a, #lcmDeg b) of
      EQUAL =>
        (case (#kind a, #kind b) of
           (DPair, SPair) => LESS
         | (SPair, DPair) => GREATER
         | _ => Int.compare (#pairId a, #pairId b))
    | ord => ord

  fun popMinEucPair (pairs : euc_pair list) : (euc_pair * euc_pair list) option =
    case pairs of
      [] => NONE
    | p0 :: rest0 =>
        let
          fun findMin (best, [], acc) = (best, acc)
            | findMin (best, p :: ps, acc) =
                case compareEucPair (p, best) of
                  LESS => findMin (p, ps, best :: acc)
                | _ => findMin (best, ps, p :: acc)
        in
          SOME (findMin (p0, rest0, []))
        end

  fun coeffDivides (ectx : 'a RingCtx.euclidean_ctx) (a : 'a, b : 'a) : bool =
    case #exactDiv ectx (b, a) of SOME _ => true | NONE => false

  fun isUnitCoeff (ectx : 'a RingCtx.euclidean_ctx) (c : 'a) : bool =
    case #invOpt (#ring ectx) c of SOME _ => true | NONE => false

  fun groebnerEuclidean (bdg : budget) (ectx : 'a RingCtx.euclidean_ctx)
        (r : ring, gens : 'a poly list)
        : ('a basis_info, 'a partial_info) MathError.decision =
    let
      val () = validateBudget bdg
      val () = validateRing r
      val n = Vector.length (#vars (#spec r))
      val () =
        if isGlobalOrder (n, #order r) then ()
        else MathError.raiseError (MathError.Domain, "GroebnerCtx.groebnerEuclidean",
          "groebnerEuclidean requires a global monomial order")
      val () = List.app (fn g => requireSameRing ("groebnerEuclidean", r, #ring g)) gens
      val rCtx = #ring ectx
      val cmp = compareMonoRaw (#order r)
      val maxSPolys = #maxSPolys bdg
      val maxBasisSize = #maxBasisSize bdg
      val maxDegree = #maxDegree bdg
      val maxTerms = #maxTerms bdg

      fun getE (st : 'a e_entry IntMap.map, id : int) : 'a e_entry = IntMap.lookup (st, id)

      fun addEntry (st : 'a e_entry IntMap.map, nextId : int, terms0 : 'a term list)
            : 'a e_entry IntMap.map * int * 'a e_entry =
        let
          val terms = normalizeUnitTerms ectx terms0
          val (lc, lm) = case terms of (c, m) :: _ => (c, m) | [] => (#one rCtx, zeroMono n)
          val e : 'a e_entry = {
            id = nextId,
            terms = terms,
            lc = lc,
            lm = lm,
            lmDeg = monoDeg lm,
            numTerms = List.length terms
          }
        in
          (IntMap.insert (st, nextId, e), nextId + 1, e)
        end

      fun reduceBounded (st : 'a e_entry IntMap.map, pTerms : 'a term list, active : int list)
            : 'a term list bounded_step =
        let
          val (initCnt, initMaxDeg) = termsStats pTerms
        in
          if initMaxDeg > maxDegree then StepExhausted "maxDegree limit exceeded"
          else if initCnt > maxTerms then StepExhausted "maxTerms limit exceeded"
          else
            let
              val activeVec = Vector.fromList (List.map (fn id => getE (st, id)) active)
              val aLen = Vector.length activeVec
              fun findExact (lcP, lmP, lmDegP, k) =
                if k >= aLen then NONE
                else
                  let val e = Vector.sub (activeVec, k) in
                    if #lmDeg e <= lmDegP andalso monoDivides (#lm e, lmP) then
                      case #exactDiv ectx (lcP, #lc e) of
                        SOME qC => if #isZero rCtx qC then findExact (lcP, lmP, lmDegP, k + 1)
                                   else SOME (e, qC, #zero rCtx)
                      | NONE => findExact (lcP, lmP, lmDegP, k + 1)
                    else findExact (lcP, lmP, lmDegP, k + 1)
                  end
              fun findEuc (lcP, lmP, lmDegP, k) =
                if k >= aLen then NONE
                else
                  let val e = Vector.sub (activeVec, k) in
                    if #lmDeg e <= lmDegP andalso monoDivides (#lm e, lmP) then
                      let val (qC, remC) = #divRem ectx (lcP, #lc e) in
                        if #isZero rCtx qC orelse #equal rCtx (remC, lcP) then
                          findEuc (lcP, lmP, lmDegP, k + 1)
                        else SOME (e, qC, remC)
                      end
                    else findEuc (lcP, lmP, lmDegP, k + 1)
                  end
              fun loop ([], revRem, _) = StepOk (List.rev revRem)
                | loop ((lt as (lcP, lmP)) :: restP, revRem, remCnt) =
                    let val lmDegP = monoDeg lmP in
                      if lmDegP > maxDegree then StepExhausted "maxDegree limit exceeded"
                      else
                        let
                          val stepOpt =
                            case findExact (lcP, lmP, lmDegP, 0) of
                              SOME x => SOME x
                            | NONE => findEuc (lcP, lmP, lmDegP, 0)
                        in
                          case stepOpt of
                            NONE =>
                              let val rc' = remCnt + 1 in
                                if rc' > maxTerms then StepExhausted "maxTerms limit exceeded"
                                else loop (restP, lt :: revRem, rc')
                              end
                          | SOME (e, qC, remC) =>
                              let
                                val mQ = monoDiv (lmP, #lm e)
                                val tailE = case #terms e of _ :: tlE => tlE | [] => []
                                val tailNext = subTerms rCtx cmp (restP, mulTermTerms rCtx (qC, mQ, tailE))
                                val p' = if #isZero rCtx remC then tailNext else (remC, lmP) :: tailNext
                                val (cnt', maxD') = termsStats p'
                              in
                                if maxD' > maxDegree then StepExhausted "maxDegree limit exceeded"
                                else if remCnt + cnt' > maxTerms then StepExhausted "maxTerms limit exceeded"
                                else loop (p', revRem, remCnt)
                              end
                        end
                    end
            in
              loop (pTerms, [], 0)
            end
        end

      fun enqueuePairs (st : 'a e_entry IntMap.map, newE : 'a e_entry,
                        active : int list, pairs : euc_pair list, nextPid : int, skipped : int)
            : int list * euc_pair list * int * int =
        let
          val t = #id newE
          val lcT = #lc newE
          val lmT = #lm newE
          fun addForActive ([], pAcc, pid, sk) = (pAcc, pid, sk)
            | addForActive (g :: gs, pAcc, pid, sk) =
                let
                  val eG = getE (st, g)
                  val lcG = #lc eG
                  val lmG = #lm eG
                  val lcmM = monoLcm (lmG, lmT)
                  val lcmD = monoDeg lcmM
                  val dCoeff = #gcd ectx (lcG, lcT)
                  val coprimeLM = monoCoprime (lmG, lmT)
                  val coprimeLC = isUnitCoeff ectx dCoeff
                  val needD = not (coeffDivides ectx (lcG, lcT)) andalso not (coeffDivides ectx (lcT, lcG))
                  val (p1, pid1) =
                    if needD then
                      ({kind = DPair, i = g, j = t, lcm = lcmM, lcmDeg = lcmD, pairId = pid} :: pAcc, pid + 1)
                    else (pAcc, pid)
                  (* Product criterion over Euclidean domains requires BOTH coprime LM and coprime LC! *)
                  val (p2, pid2, sk2) =
                    if coprimeLM andalso coprimeLC then (p1, pid1, sk + 1)
                    else ({kind = SPair, i = g, j = t, lcm = lcmM, lcmDeg = lcmD, pairId = pid1} :: p1, pid1 + 1, sk)
                in
                  addForActive (gs, p2, pid2, sk2)
                end
          val (newPs, nextPid', skipped') = addForActive (active, pairs, nextPid, skipped)
          (* Only prune an existing entry g if BOTH lmT | lmG AND lcT | lcG *)
          val prunedActive =
            List.filter (fn g =>
              let val eG = getE (st, g) in
                not (monoDivides (lmT, #lm eG) andalso coeffDivides ectx (lcT, #lc eG))
              end) active
          val active' = t :: prunedActive
        in
          (active', newPs, nextPid', skipped')
        end

      fun minimizeAndTailReduce (st : 'a e_entry IntMap.map, active : int list) : 'a poly list =
        let
          val entries = List.map (fn id => getE (st, id)) active
          fun isMinimal (e : 'a e_entry) =
            not (List.exists (fn oE =>
              #id oE <> #id e
              andalso monoDivides (#lm oE, #lm e)
              andalso coeffDivides ectx (#lc oE, #lc e)
              andalso (not (equalMono (#lm oE, #lm e) andalso coeffDivides ectx (#lc e, #lc oE))
                       orelse #id oE < #id e)) entries)
          val mins = List.filter isMinimal entries
          val k = List.length mins
          val arr = Array.fromList (List.map (fn e => #terms e) mins)
          fun reduceTails i =
            if i >= k then ()
            else
              let
                val ts = Array.sub (arr, i)
                val others =
                  let
                    fun collect (j, acc) =
                      if j >= k then acc
                      else if j = i then collect (j + 1, acc)
                      else collect (j + 1, Array.sub (arr, j) :: acc)
                  in
                    collect (0, [])
                  end
              in
                case ts of
                  [] => reduceTails (i + 1)
                | lt :: tail =>
                    let
                      val (_, tailRed) = divmodTermsEuclidean ectx (cmp, tail, others)
                    in
                      Array.update (arr, i, normalizeUnitTerms ectx (lt :: tailRed));
                      reduceTails (i + 1)
                    end
              end
          val () = reduceTails 0
          val polys = List.tabulate (k, fn i => {ring = r, terms = Array.sub (arr, i)})
        in
          mergeSortBy (fn (p1, p2) =>
            case (#terms p1, #terms p2) of
              ((c1, m1) :: _, (c2, m2) :: _) =>
                (case cmp (m1, m2) of
                   GREATER => LESS
                 | LESS => GREATER
                 | EQUAL => #compare rCtx (c1, c2))
            | _ => EQUAL) polys
        end

      fun initLoop ([], st, nextId, active, pairs, nextPid, skipped) =
            StepOk (st, nextId, active, pairs, nextPid, skipped, NONE)
        | initLoop ((g : 'a poly) :: gs, st, nextId, active, pairs, nextPid, skipped) =
            case #terms g of
              [] => initLoop (gs, st, nextId, active, pairs, nextPid, skipped)
            | ts =>
                case reduceBounded (st, ts, active) of
                  StepExhausted msg => StepExhausted msg
                | StepOk [] => initLoop (gs, st, nextId, active, pairs, nextPid, skipped)
                | StepOk remTs =>
                    let
                      val (st1, nextId1, e) = addEntry (st, nextId, remTs)
                    in
                      if #lmDeg e = 0 andalso isUnitCoeff ectx (#lc e) then
                        StepOk (st1, nextId1, [#id e], [], nextPid, skipped, SOME e)
                      else
                        let
                          val (active', pairs', nextPid', skipped') =
                            enqueuePairs (st1, e, active, pairs, nextPid, skipped)
                        in
                          if List.length active' > maxBasisSize then
                            StepExhausted "maxBasisSize limit exceeded"
                          else
                            initLoop (gs, st1, nextId1, active', pairs', nextPid', skipped')
                        end
                    end

      fun mainLoop (st, nextId, active, pairs, nextPid, sCnt, dCnt, skipped) =
        case popMinEucPair pairs of
          NONE =>
            MathError.Decided {
              basis = minimizeAndTailReduce (st, active),
              sPolysReduced = sCnt,
              dPolysReduced = dCnt,
              pairsSkipped = skipped
            }
        | SOME (pair, restPairs) =>
            if sCnt + dCnt >= maxSPolys then
              MathError.Undetermined {
                reason = "maxSPolys limit exceeded",
                partial = {
                  partialBasis = List.map (fn id => {ring = r, terms = #terms (getE (st, id))}) active,
                  sPolysReduced = sCnt,
                  dPolysReduced = dCnt
                }
              }
            else if #lcmDeg pair > maxDegree then
              MathError.Undetermined {
                reason = "maxDegree limit exceeded",
                partial = {
                  partialBasis = List.map (fn id => {ring = r, terms = #terms (getE (st, id))}) active,
                  sPolysReduced = sCnt,
                  dPolysReduced = dCnt
                }
              }
            else
              let
                val eI = getE (st, #i pair)
                val eJ = getE (st, #j pair)
                val mI = monoDiv (#lcm pair, #lm eI)
                val mJ = monoDiv (#lcm pair, #lm eJ)
                val {g = dG, u = sCoeff, v = tCoeff} = #gcdExt ectx (#lc eI, #lc eJ)
                val (critTerms, sCnt', dCnt') =
                  case #kind pair of
                    SPair =>
                      let
                        val a' = Option.valOf (#exactDiv ectx (#lc eI, dG))
                        val b' = Option.valOf (#exactDiv ectx (#lc eJ, dG))
                        val term1 = mulTermTerms rCtx (b', mI, #terms eI)
                        val term2 = mulTermTerms rCtx (a', mJ, #terms eJ)
                      in
                        (subTerms rCtx cmp (term1, term2), sCnt + 1, dCnt)
                      end
                  | DPair =>
                      let
                        val term1 = mulTermTerms rCtx (sCoeff, mI, #terms eI)
                        val term2 = mulTermTerms rCtx (tCoeff, mJ, #terms eJ)
                      in
                        (addTerms rCtx cmp (term1, term2), sCnt, dCnt + 1)
                      end
              in
                case reduceBounded (st, critTerms, active) of
                  StepExhausted reason =>
                    MathError.Undetermined {
                      reason = reason,
                      partial = {
                        partialBasis = List.map (fn id => {ring = r, terms = #terms (getE (st, id))}) active,
                        sPolysReduced = sCnt',
                        dPolysReduced = dCnt'
                      }
                    }
                | StepOk [] => mainLoop (st, nextId, active, restPairs, nextPid, sCnt', dCnt', skipped)
                | StepOk remTs =>
                    let
                      val (st1, nextId1, e) = addEntry (st, nextId, remTs)
                    in
                      if #lmDeg e = 0 andalso isUnitCoeff ectx (#lc e) then
                        MathError.Decided {
                          basis = [{ring = r, terms = #terms e}],
                          sPolysReduced = sCnt',
                          dPolysReduced = dCnt',
                          pairsSkipped = skipped
                        }
                      else
                        let
                          val (active', pairs', nextPid', skipped') =
                            enqueuePairs (st1, e, active, restPairs, nextPid, skipped)
                        in
                          if List.length active' > maxBasisSize then
                            MathError.Undetermined {
                              reason = "maxBasisSize limit exceeded",
                              partial = {
                                partialBasis = List.map (fn id => {ring = r, terms = #terms (getE (st1, id))}) active',
                                sPolysReduced = sCnt',
                                dPolysReduced = dCnt'
                              }
                            }
                          else
                            mainLoop (st1, nextId1, active', pairs', nextPid', sCnt', dCnt', skipped')
                        end
                    end
              end
    in
      case initLoop (gens, IntMap.empty, 0, [], [], 0, 0) of
        StepExhausted reason =>
          MathError.Undetermined {
            reason = reason,
            partial = {partialBasis = [], sPolysReduced = 0, dPolysReduced = 0}
          }
      | StepOk (_, _, _, _, _, skipped, SOME unitE) =>
          MathError.Decided {
            basis = [{ring = r, terms = #terms unitE}],
            sPolysReduced = 0,
            dPolysReduced = 0,
            pairsSkipped = skipped
          }
      | StepOk (st0, nextId0, active0, pairs0, nextPid0, skipped0, NONE) =>
          mainLoop (st0, nextId0, active0, pairs0, nextPid0, 0, 0, skipped0)
    end

  fun isMemberEuclidean (ectx : 'a RingCtx.euclidean_ctx) (gb : 'a poly list, f : 'a poly) : bool =
    let
      val r = #ring f
      val () = validateRing r
      val () = List.app (fn g => requireSameRing ("isMemberEuclidean", r, #ring g)) gb
    in
      if isZero f then true
      else if List.null gb then false
      else isZero (normalFormEuclidean ectx (f, gb))
    end

  fun verifyStrongBasisEuclidean (ectx : 'a RingCtx.euclidean_ctx) (gb : 'a poly list) : bool =
    case gb of
      [] => true
    | g0 :: _ =>
        let
          val r = #ring g0
          val rCtx = #ring ectx
          val cmp = compareMonoRaw (#order r)
          val gVec = Vector.fromList gb
          val k = Vector.length gVec
          val gTermsList = List.map #terms gb
          fun reducesToZero ts =
            let val (_, rem) = divmodTermsEuclidean ectx (cmp, ts, gTermsList) in
              List.null rem
            end
          fun checkPairs (i, j) =
            if i >= k then true
            else if j >= k then checkPairs (i + 1, i + 2)
            else
              let
                val pi = Vector.sub (gVec, i)
                val pj = Vector.sub (gVec, j)
              in
                case (#terms pi, #terms pj) of
                  ((lcI, lmI) :: _, (lcJ, lmJ) :: _) =>
                    let
                      val lcmM = monoLcm (lmI, lmJ)
                      val mI = monoDiv (lcmM, lmI)
                      val mJ = monoDiv (lcmM, lmJ)
                      val {g = dG, u = sC, v = tC} = #gcdExt ectx (lcI, lcJ)
                      val a' = Option.valOf (#exactDiv ectx (lcI, dG))
                      val b' = Option.valOf (#exactDiv ectx (lcJ, dG))
                      val sPoly = subTerms rCtx cmp (mulTermTerms rCtx (b', mI, #terms pi),
                                                     mulTermTerms rCtx (a', mJ, #terms pj))
                      val dPoly = addTerms rCtx cmp (mulTermTerms rCtx (sC, mI, #terms pi),
                                                     mulTermTerms rCtx (tC, mJ, #terms pj))
                    in
                      reducesToZero sPoly andalso reducesToZero dPoly andalso checkPairs (i, j + 1)
                    end
                | _ => checkPairs (i, j + 1)
              end
        in
          checkPairs (0, 1)
        end
end
