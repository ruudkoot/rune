(* Multivariate polynomial Groebner bases (Buchberger's algorithm with
   Gebauer-Moeller criteria, Sugar selection, reduced bases, cofactor
   certificates, and elimination ideals) over `FIELD`, `MPoly`,
   `RingCtx`, `MathError`, and `MathBudget`.

   Implements: GROEBNER *)
functor GroebnerFn (structure F : FIELD) :> GROEBNER where type coeff = F.t =
struct
  type coeff = F.t
  type mono = MPoly.mono

  datatype mono_order =
      Lex
    | GrLex
    | GrevLex
    | Block of int * mono_order * mono_order
    | Weighted of int vector * mono_order

  type ring = {spec : MPoly.ring_spec, order : mono_order}

  type term = coeff * mono
  type poly = {ring : ring, terms : term list}

  type budget = {
    maxSPolys : int,
    maxBasisSize : int,
    maxDegree : int,
    maxTerms : int
  }

  type cofactor_cert = {
    dividend : poly,
    divisors : poly list,
    quotients : poly list,
    remainder : poly
  }

  datatype basis_result =
      ReducedBasis of {
        basis : poly list,
        sPolysReduced : int,
        pairsSkipped : int
      }
    | BudgetExhausted of {
        partialBasis : poly list,
        sPolysReduced : int,
        reason : string
      }

  val defaultBudget : budget = {
    maxSPolys = 5000,
    maxBasisSize = 256,
    maxDegree = 64,
    maxTerms = 20000
  }

  val zeroI : IntInf.int = IntInf.fromInt 0

  (* ---- Small Local Sort & Growable Store Helpers ---- *)

  fun mergeSortBy (cmp : 'a * 'a -> order) (xs : 'a list) : 'a list =
    let
      fun split [] = ([], [])
        | split [a] = ([a], [])
        | split (a :: b :: rest) =
            let val (l, r) = split rest
            in (a :: l, b :: r)
            end
      fun merge ([], bs) = bs
        | merge (as0, []) = as0
        | merge (a :: as0, b :: bs0) =
            case cmp (a, b) of
              GREATER => b :: merge (a :: as0, bs0)
            | _ => a :: merge (as0, b :: bs0)
      fun sort [] = []
        | sort [a] = [a]
        | sort l =
            let val (l1, l2) = split l
            in merge (sort l1, sort l2)
            end
    in
      sort xs
    end

  type 'a store = {arr : 'a option array ref, len : int ref}

  fun storeNew (cap : int) : 'a store =
    {arr = ref (Array.array (Int.max (8, cap), NONE)), len = ref 0}

  fun storeLen (st : 'a store) : int = !(#len st)

  fun storePush (st : 'a store, v : 'a) : int =
    let
      val idx = !(#len st)
      val a = !(#arr st)
      val cap = Array.length a
      val a' =
        if idx < cap then a
        else
          let
            val newA = Array.tabulate (cap * 2, fn i =>
              if i < cap then Array.sub (a, i) else NONE)
          in
            #arr st := newA;
            newA
          end
    in
      Array.update (a', idx, SOME v);
      #len st := idx + 1;
      idx
    end

  fun storeSub (st : 'a store, idx : int) : 'a =
    case Array.sub (!(#arr st), idx) of
      SOME v => v
    | NONE =>
        MathError.raiseError (MathError.Domain, "Groebner", "internal basis entry lookup error")

  (* ---- Ring, Order & Budget Validation ---- *)

  fun validateOrder (n : int, ord : mono_order) : unit =
    case ord of
      Lex => ()
    | GrLex => ()
    | GrevLex => ()
    | Block (k, o1, o2) =>
        if k < 0 orelse k > n then
          MathError.raiseError
            (MathError.Domain, "Groebner",
             "Block split " ^ Int.toString k
             ^ " out of range 0.." ^ Int.toString n)
        else
          (validateOrder (k, o1); validateOrder (n - k, o2))
    | Weighted (w, tie) =>
        if Vector.length w <> n then
          MathError.raiseError
            (MathError.DimensionMismatch, "Groebner",
             "Weighted vector length " ^ Int.toString (Vector.length w)
             ^ " does not match numVars " ^ Int.toString n)
        else
          let
            fun checkWeights i =
              if i >= n then ()
              else if Vector.sub (w, i) <= 0 then
                MathError.raiseError
                  (MathError.Domain, "Groebner",
                   "weight at index " ^ Int.toString i ^ " must be > 0")
              else checkWeights (i + 1)
          in
            checkWeights 0;
            validateOrder (n, tie)
          end

  fun validateRing (r : ring) : unit =
    let
      (* Touch F so invalid PrimeFieldFn moduli are caught on every ring entry point. *)
      val _ = F.isZero F.zero
      val vars = #vars (#spec r)
      val n = Vector.length vars
      fun checkDistinct i =
        if i >= n then ()
        else
          let
            val vi = Vector.sub (vars, i)
            val () =
              if String.size vi = 0 then
                MathError.raiseError
                  (MathError.Domain, "Groebner", "ring variable name must be non-empty")
              else ()
            fun checkAgainst j =
              if j >= n then ()
              else if Vector.sub (vars, j) = vi then
                MathError.raiseError
                  (MathError.Domain, "Groebner",
                   "duplicate ring variable name \"" ^ vi ^ "\"")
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
      MathError.raiseError
        (MathError.Domain, "Groebner", "budget limits must be non-negative")
    else
      let
        val () = MathBudget.checkDegree (MathBudget.default, "Groebner", #maxDegree bdg)
      in
        if #maxSPolys bdg > #maxIters MathBudget.default then
          MathError.raiseError
            (MathError.Budget, "Groebner",
             "maxSPolys exceeds MathBudget.default.maxIters")
        else ()
      end

  fun equalIntVec (a : int vector, b : int vector) : bool =
    let
      val n = Vector.length a
      fun go i =
        if i >= n then true
        else Vector.sub (a, i) = Vector.sub (b, i) andalso go (i + 1)
    in
      n = Vector.length b andalso go 0
    end

  fun equalStringVec (a : string vector, b : string vector) : bool =
    let
      val n = Vector.length a
      fun go i =
        if i >= n then true
        else Vector.sub (a, i) = Vector.sub (b, i) andalso go (i + 1)
    in
      n = Vector.length b andalso go 0
    end

  fun equalOrder (Lex, Lex) = true
    | equalOrder (GrLex, GrLex) = true
    | equalOrder (GrevLex, GrevLex) = true
    | equalOrder (Block (k1, a1, b1), Block (k2, a2, b2)) =
        k1 = k2 andalso equalOrder (a1, a2) andalso equalOrder (b1, b2)
    | equalOrder (Weighted (w1, t1), Weighted (w2, t2)) =
        equalIntVec (w1, w2) andalso equalOrder (t1, t2)
    | equalOrder _ = false

  fun equalRing (r1 : ring, r2 : ring) : bool =
    equalStringVec (#vars (#spec r1), #vars (#spec r2))
    andalso equalOrder (#order r1, #order r2)

  fun requireSameRing (oper : string, r1 : ring, r2 : ring) : unit =
    if equalRing (r1, r2) then ()
    else
      MathError.raiseError
        (MathError.RingMismatch, "Groebner." ^ oper,
         "polynomials belong to different rings")

  (* ---- Monomial Operations & Monomial Orders ---- *)

  fun validateMono (n : int, m : mono) : unit =
    if Vector.length m <> n then
      MathError.raiseError
        (MathError.DimensionMismatch, "Groebner",
         "monomial length " ^ Int.toString (Vector.length m)
         ^ " does not match ring numVars " ^ Int.toString n)
    else
      let
        fun go i =
          if i >= n then ()
          else if Vector.sub (m, i) < 0 then
            MathError.raiseError
              (MathError.Domain, "Groebner", "monomial exponent must be >= 0")
          else go (i + 1)
      in
        go 0
      end

  fun zeroMono (n : int) : mono =
    Vector.tabulate (n, fn _ => 0)

  fun monoDegSlice (m : mono, start : int, len : int) : int =
    let
      val stop = start + len
      fun go (i, acc) =
        if i >= stop then acc
        else go (i + 1, acc + Vector.sub (m, i))
    in
      go (start, 0)
    end

  fun monoDeg (m : mono) : int =
    monoDegSlice (m, 0, Vector.length m)

  fun equalMono (a : mono, b : mono) : bool =
    equalIntVec (a, b)

  fun monoDivides (a : mono, b : mono) : bool =
    let
      val n = Vector.length a
      fun go i =
        if i >= n then true
        else Vector.sub (a, i) <= Vector.sub (b, i) andalso go (i + 1)
    in
      go 0
    end

  fun monoCoprime (a : mono, b : mono) : bool =
    let
      val n = Vector.length a
      fun go i =
        if i >= n then true
        else
          (Vector.sub (a, i) = 0 orelse Vector.sub (b, i) = 0)
          andalso go (i + 1)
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
          let
            val ai = Vector.sub (a, i)
            val bi = Vector.sub (b, i)
          in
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
              let
                val ai = Vector.sub (a, i)
                val bi = Vector.sub (b, i)
              in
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
    | Block (k, o1, o2) =>
        (case compareOrderSlice (o1, a, b, start, k) of
           EQUAL => compareOrderSlice (o2, a, b, start + k, len - k)
         | res => res)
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

  fun compareMono (ord : mono_order) (a : mono, b : mono) : order =
    compareOrderSlice (ord, a, b, 0, Vector.length a)

  (* ---- Sparse Canonical Term-List Arithmetic ---- *)

  fun addTerms (cmp : mono * mono -> order) (xs : term list, ys : term list) : term list =
    let
      fun go ([], bs, acc) = List.revAppend (acc, bs)
        | go (as0, [], acc) = List.revAppend (acc, as0)
        | go ((a as (ca, ma)) :: arest, (b as (cb, mb)) :: brest, acc) =
            (case cmp (ma, mb) of
               GREATER => go (arest, b :: brest, a :: acc)
             | LESS => go (a :: arest, brest, b :: acc)
             | EQUAL =>
                 let
                   val c = F.add (ca, cb)
                 in
                   if F.isZero c then go (arest, brest, acc)
                   else go (arest, brest, (c, ma) :: acc)
                 end)
    in
      go (xs, ys, [])
    end

  fun negTerms (xs : term list) : term list =
    List.map (fn (c, m) => (F.neg c, m)) xs

  fun subTerms (cmp : mono * mono -> order) (xs : term list, ys : term list) : term list =
    let
      fun go ([], bs, acc) = List.revAppend (acc, negTerms bs)
        | go (as0, [], acc) = List.revAppend (acc, as0)
        | go ((a as (ca, ma)) :: arest, (b as (cb, mb)) :: brest, acc) =
            (case cmp (ma, mb) of
               GREATER => go (arest, b :: brest, a :: acc)
             | LESS => go (a :: arest, brest, (F.neg cb, mb) :: acc)
             | EQUAL =>
                 let
                   val c = F.sub (ca, cb)
                 in
                   if F.isZero c then go (arest, brest, acc)
                   else go (arest, brest, (c, ma) :: acc)
                 end)
    in
      go (xs, ys, [])
    end

  fun scaleTerms (c : coeff, xs : term list) : term list =
    if F.isZero c then []
    else if F.equal (c, F.one) then xs
    else List.map (fn (ci, mi) => (F.mul (c, ci), mi)) xs

  (* Multiplication by a single nonzero term preserves strict descending order. *)
  fun mulTermTerms (c : coeff, m : mono, ts : term list) : term list =
    if F.isZero c then []
    else
      let
        val isOneC = F.equal (c, F.one)
        fun go ([], acc) = List.rev acc
          | go ((ci, mi) :: rest, acc) =
              let
                val c' = if isOneC then ci else F.mul (c, ci)
              in
                go (rest, (c', monoMul (m, mi)) :: acc)
              end
      in
        go (ts, [])
      end

  fun mergeTermLists (cmp : mono * mono -> order) (lists : term list list) : term list =
    let
      fun pairMerge ([], acc) = acc
        | pairMerge ([x], acc) = x :: acc
        | pairMerge (x :: y :: rest, acc) =
            pairMerge (rest, addTerms cmp (x, y) :: acc)
      fun loop [] = []
        | loop [x] = x
        | loop ls = loop (pairMerge (ls, []))
    in
      loop lists
    end

  fun mulTerms (cmp : mono * mono -> order) (xs : term list, ys : term list) : term list =
    case (xs, ys) of
      ([], _) => []
    | (_, []) => []
    | ([(cx, mx)], _) => mulTermTerms (cx, mx, ys)
    | (_, [(cy, my)]) => mulTermTerms (cy, my, xs)
    | _ =>
        let
          val (outer, inner) =
            if List.length xs <= List.length ys then (xs, ys) else (ys, xs)
          val products =
            List.map (fn (c, m) => mulTermTerms (c, m, inner)) outer
        in
          mergeTermLists cmp products
        end

  fun makeMonicTerms (ts : term list) : term list =
    case ts of
      [] => []
    | (lc, _) :: _ =>
        if F.equal (lc, F.one) then ts else scaleTerms (F.inv lc, ts)

  fun normalizeRawTerms (cmp : mono * mono -> order) (raw : term list) : term list =
    let
      val sorted =
        mergeSortBy
          (fn ((_, m1), (_, m2)) => cmp (m2, m1))
          (List.filter (fn (c, _) => not (F.isZero c)) raw)
      fun combine ([], acc) = List.rev acc
        | combine ([t], acc) = List.rev (t :: acc)
        | combine ((c1, m1) :: (c2, m2) :: rest, acc) =
            if cmp (m1, m2) = EQUAL then
              let
                val c = F.add (c1, c2)
              in
                if F.isZero c then combine (rest, acc)
                else combine ((c, m1) :: rest, acc)
              end
            else
              combine ((c2, m2) :: rest, (c1, m1) :: acc)
    in
      combine (sorted, [])
    end

  fun termsStats (ts : term list) : int * int =
    let
      fun go ([], cnt, maxD) = (cnt, maxD)
        | go ((_, m) :: rest, cnt, maxD) =
            let
              val d = monoDeg m
            in
              go (rest, cnt + 1, if d > maxD then d else maxD)
            end
    in
      go (ts, 0, ~1)
    end

  (* ---- Public Polynomial Constructors, Conversions & Arithmetic ---- *)

  fun fromTerms (r : ring, rawTerms : (coeff * mono) list) : poly =
    let
      val () = validateRing r
      val n = Vector.length (#vars (#spec r))
      val () = List.app (fn (_, m) => validateMono (n, m)) rawTerms
      val cmp = compareMono (#order r)
    in
      {ring = r, terms = normalizeRawTerms cmp rawTerms}
    end

  fun toTerms (p : poly) : (coeff * mono) list = #terms p

  fun fromMPoly (r : ring, p : coeff MPoly.mpoly) : poly =
    let
      val () = validateRing r
      val vars = #vars (#spec r)
      val n = Vector.length vars
      val rawTerms = MPoly.toTerms p
      val seen = Array.array (n, false)
      val () =
        List.app (fn (_, m) =>
          if Vector.length m <> n then
            MathError.raiseError
              (MathError.RingMismatch, "Groebner.fromMPoly",
               "MPoly variable count does not match Groebner ring")
          else
            let
              fun mark i =
                if i >= n then ()
                else
                  (if Vector.sub (m, i) > 0 then Array.update (seen, i, true) else ();
                   mark (i + 1))
            in
              mark 0
            end) rawTerms
      val activeVars =
        let
          fun collect (i, acc) =
            if i < 0 then acc
            else if Array.sub (seen, i) then collect (i - 1, Vector.sub (vars, i) :: acc)
            else collect (i - 1, acc)
        in
          collect (n - 1, [])
        end
      val pVars = MPoly.variables p
      val () =
        if activeVars = pVars then ()
        else
          MathError.raiseError
            (MathError.RingMismatch, "Groebner.fromMPoly",
             "MPoly variable spec disagrees with Groebner ring")
    in
      fromTerms (r, rawTerms)
    end

  fun toMPoly (ctx : coeff RingCtx.ring_ctx, p : poly) : coeff MPoly.mpoly =
    MPoly.fromTerms ctx (#spec (#ring p), #terms p)

  fun zero (r : ring) : poly =
    (validateRing r; {ring = r, terms = []})

  fun one (r : ring) : poly =
    let
      val () = validateRing r
      val n = Vector.length (#vars (#spec r))
    in
      if F.isZero F.one then {ring = r, terms = []}
      else {ring = r, terms = [(F.one, zeroMono n)]}
    end

  fun isZero (p : poly) : bool = List.null (#terms p)

  fun equalTerms ([], []) = true
    | equalTerms ((c1, m1) :: xs, (c2, m2) :: ys) =
        F.equal (c1, c2) andalso equalMono (m1, m2) andalso equalTerms (xs, ys)
    | equalTerms _ = false

  fun equalPoly (p : poly, q : poly) : bool =
    equalRing (#ring p, #ring q) andalso equalTerms (#terms p, #terms q)

  fun add (p : poly, q : poly) : poly =
    let
      val r = #ring p
      val () = requireSameRing ("add", r, #ring q)
    in
      {ring = r, terms = addTerms (compareMono (#order r)) (#terms p, #terms q)}
    end

  fun sub (p : poly, q : poly) : poly =
    let
      val r = #ring p
      val () = requireSameRing ("sub", r, #ring q)
    in
      {ring = r, terms = subTerms (compareMono (#order r)) (#terms p, #terms q)}
    end

  fun mul (p : poly, q : poly) : poly =
    let
      val r = #ring p
      val () = requireSameRing ("mul", r, #ring q)
    in
      {ring = r, terms = mulTerms (compareMono (#order r)) (#terms p, #terms q)}
    end

  (* ---- Certified Multivariate Division ---- *)

  fun divmodTerms (cmp : mono * mono -> order, fTerms : term list, gsTerms : term list list)
      : term list list * term list =
    let
      val s = List.length gsTerms
      val divs : (coeff * mono * int * term list) option vector =
        Vector.fromList
          (List.map
             (fn ts =>
                case ts of
                  [] => NONE
                | (lc, lm) :: tail => SOME (lc, lm, monoDeg lm, tail))
             gsTerms)
      val revQs : term list Array.array = Array.array (s, [])

      fun findDiv (lmP : mono, lmDegP : int, i : int)
          : (int * coeff * mono * term list) option =
        if i >= s then NONE
        else
          case Vector.sub (divs, i) of
            NONE => findDiv (lmP, lmDegP, i + 1)
          | SOME (lcG, lmG, lmDegG, tailG) =>
              if lmDegG <= lmDegP andalso monoDivides (lmG, lmP) then
                SOME (i, lcG, lmG, tailG)
              else
                findDiv (lmP, lmDegP, i + 1)

      fun loop ([], revRem) =
            (List.tabulate (s, fn i => List.rev (Array.sub (revQs, i))),
             List.rev revRem)
        | loop ((lt as (lcP, lmP)) :: restP, revRem) =
            (case findDiv (lmP, monoDeg lmP, 0) of
               NONE => loop (restP, lt :: revRem)
             | SOME (i, lcG, lmG, tailG) =>
                 let
                   val qCoeff = if F.equal (lcG, F.one) then lcP else F.divF (lcP, lcG)
                   val qMono = monoDiv (lmP, lmG)
                   val () = Array.update (revQs, i, (qCoeff, qMono) :: Array.sub (revQs, i))
                   val subtrahend = mulTermTerms (qCoeff, qMono, tailG)
                 in
                   loop (subTerms cmp (restP, subtrahend), revRem)
                 end)
    in
      loop (fTerms, [])
    end

  fun divMod (f : poly, gs : poly list) : cofactor_cert =
    let
      val r = #ring f
      val () = List.app (fn g => requireSameRing ("divMod", r, #ring g)) gs
      val cmp = compareMono (#order r)
      val (qTermsList, remTerms) =
        divmodTerms (cmp, #terms f, List.map (fn g => #terms g) gs)
    in
      {
        dividend = f,
        divisors = gs,
        quotients = List.map (fn ts => {ring = r, terms = ts}) qTermsList,
        remainder = {ring = r, terms = remTerms}
      }
    end

  fun verifyCofactor (cert : cofactor_cert) : bool =
    let
      val dividend = #dividend cert
      val r = #ring dividend
      val divisors = #divisors cert
      val quotients = #quotients cert
      val remainder = #remainder cert
      fun allSameRing [] = true
        | allSameRing (p :: ps) = equalRing (#ring p, r) andalso allSameRing ps
    in
      List.length divisors = List.length quotients
      andalso equalRing (#ring remainder, r)
      andalso allSameRing divisors
      andalso allSameRing quotients
      andalso
        let
          fun accum ([], [], acc) = acc
            | accum (q :: qs, g :: gs, acc) =
                if isZero q orelse isZero g then accum (qs, gs, acc)
                else accum (qs, gs, add (acc, mul (q, g)))
            | accum (_, _, acc) = acc
          val reconstructed = accum (quotients, divisors, remainder)
        in
          equalPoly (dividend, reconstructed)
        end
    end

  (* ---- Buchberger Engine: Gebauer-Moeller Criteria + Sugar Strategy ---- *)

  type basis_entry = {
    id : int,
    terms : term list,
    lm : mono,
    lmDeg : int,
    numTerms : int,
    sugar : int
  }

  type crit_pair = {
    i : int,
    j : int,
    lcm : mono,
    lcmDeg : int,
    sugar : int,
    pairId : int
  }

  datatype 'a bounded_step =
      StepOk of 'a
    | StepExhausted of string

  datatype buchberger_out =
      BComplete of {
        active : basis_entry list,
        sPolysReduced : int,
        pairsSkipped : int
      }
    | BExhausted of {
        partial : basis_entry list,
        sPolysReduced : int,
        reason : string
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
                (case comparePair (p, best) of
                   LESS => findMin (p, ps, best :: acc)
                 | _ => findMin (best, ps, p :: acc))
        in
          SOME (findMin (p0, rest0, []))
        end

  (* Insert basis id into activeG sorted by ascending (lmDeg, numTerms, id)
     so low-degree sparse reducers are tried first. *)
  fun insertActiveSorted (getEntry : int -> basis_entry, gid : int, active : int list) : int list =
    let
      val eNew = getEntry gid
      val degNew = #lmDeg eNew
      val lenNew = #numTerms eNew
      fun go [] = [gid]
        | go (x :: xs) =
            let
              val ex = getEntry x
            in
              if degNew < #lmDeg ex
                 orelse (degNew = #lmDeg ex andalso lenNew <= #numTerms ex)
              then gid :: x :: xs
              else x :: go xs
            end
    in
      go active
    end

  fun runBuchberger (bdg : budget, r : ring, gens : poly list) : buchberger_out =
    let
      val cmp = compareMono (#order r)
      val maxSPolys = #maxSPolys bdg
      val maxBasisSize = #maxBasisSize bdg
      val maxDegree = #maxDegree bdg
      val maxTerms = #maxTerms bdg

      val store : basis_entry store = storeNew 32
      val nextPairId : int ref = ref 0
      val sPolysReduced : int ref = ref 0
      val pairsSkipped : int ref = ref 0

      fun getEntry (id : int) : basis_entry = storeSub (store, id)

      fun addEntry (terms : term list, sugar : int) : basis_entry =
        let
          val id = storeLen store
          val lm =
            case terms of
              (_, m) :: _ => m
            | [] => MathError.raiseError (MathError.Domain, "Groebner", "internal zero basis entry")
          val e : basis_entry = {
            id = id,
            terms = terms,
            lm = lm,
            lmDeg = monoDeg lm,
            numTerms = List.length terms,
            sugar = sugar
          }
          val _ = storePush (store, e)
        in
          e
        end

      fun activeEntries (active : int list) : basis_entry list =
        List.map getEntry active

      fun activeTotalTerms (active : int list) : int =
        List.foldl (fn (gid, acc) => acc + #numTerms (getEntry gid)) 0 active

      (* Normal form reduction modulo activeG with budget guards. *)
      fun reduceNormal (pTerms : term list, initSugar : int, active : int list)
          : (term list * int) bounded_step =
        let
          val (initCnt, initMaxDeg) = termsStats pTerms
        in
          if initMaxDeg > maxDegree then
            StepExhausted "maxDegree limit exceeded"
          else if initCnt > maxTerms then
            StepExhausted "maxTerms limit exceeded"
          else
            let
              val activeVec : basis_entry vector = Vector.fromList (List.map getEntry active)
              val aLen = Vector.length activeVec

              fun findReducer (lmP : mono, lmDegP : int, k : int) : basis_entry option =
                if k >= aLen then NONE
                else
                  let
                    val e = Vector.sub (activeVec, k)
                  in
                    if #lmDeg e <= lmDegP andalso monoDivides (#lm e, lmP) then
                      SOME e
                    else
                      findReducer (lmP, lmDegP, k + 1)
                  end

              fun loop ([], revRem, _, sugar) =
                    StepOk (List.rev revRem, sugar)
                | loop ((lt as (lcP, lmP)) :: restP, revRem, remCount, sugar) =
                    let
                      val lmDegP = monoDeg lmP
                    in
                      if lmDegP > maxDegree then
                        StepExhausted "maxDegree limit exceeded"
                      else
                        case findReducer (lmP, lmDegP, 0) of
                          NONE =>
                            let
                              val remCount' = remCount + 1
                            in
                              if remCount' > maxTerms then
                                StepExhausted "maxTerms limit exceeded"
                              else
                                loop (restP, lt :: revRem, remCount', sugar)
                            end
                        | SOME e =>
                            let
                              val mQuot = monoDiv (lmP, #lm e)
                              val qDeg = lmDegP - #lmDeg e
                              val sugar' = Int.max (sugar, #sugar e + qDeg)
                              val tailE =
                                case #terms e of
                                  _ :: tlE => tlE
                                | [] => []
                              val subtrahend = mulTermTerms (lcP, mQuot, tailE)
                              val p' = subTerms cmp (restP, subtrahend)
                              val (cnt', maxDeg') = termsStats p'
                            in
                              if maxDeg' > maxDegree then
                                StepExhausted "maxDegree limit exceeded"
                              else if remCount + cnt' > maxTerms then
                                StepExhausted "maxTerms limit exceeded"
                              else
                                loop (p', revRem, remCount, sugar')
                            end
                    end
            in
              loop (pTerms, [], 0, initSugar)
            end
        end

      (* Gebauer-Moeller (1988) UPDATE(activeG, pairs, newEntry). *)
      fun gmUpdate (newEntry : basis_entry, active : int list, pairs : crit_pair list)
          : int list * crit_pair list =
        let
          val t = #id newEntry
          val lmT = #lm newEntry
          val lmDegT = #lmDeg newEntry
          val sugT = #sugar newEntry

          val candidates : (int * mono * bool) list =
            List.map
              (fn g =>
                 let val lmG = #lm (getEntry g)
                 in (g, monoLcm (lmG, lmT), monoCoprime (lmG, lmT)) end)
              active

          (* Step 1: Criterion M & Criterion F on candidate pairs with t. *)
          fun filterMF ([], dAcc, sk) = (dAcc, sk)
            | filterMF ((c as (_, lcmG, coprimeG)) :: restC, dAcc, sk) =
                if coprimeG then
                  filterMF (restC, c :: dAcc, sk)
                else
                  let
                    fun dominates (_, lcmOther, _) = monoDivides (lcmOther, lcmG)
                  in
                    if List.exists dominates restC orelse List.exists dominates dAcc then
                      filterMF (restC, dAcc, sk + 1)
                    else
                      filterMF (restC, c :: dAcc, sk)
                  end

          val (dList, sk1) = filterMF (candidates, [], 0)

          (* Step 2: Product criterion on surviving D. *)
          fun filterProduct ([], eAcc, sk) = (eAcc, sk)
            | filterProduct ((g, lcmG, coprimeG) :: restD, eAcc, sk) =
                if coprimeG then
                  filterProduct (restD, eAcc, sk + 1)
                else
                  let
                    val eG = getEntry g
                    val lcmDeg = monoDeg lcmG
                    val sug = Int.max (#sugar eG + lcmDeg - #lmDeg eG,
                                       sugT + lcmDeg - lmDegT)
                    val pid = !nextPairId
                    val () = nextPairId := pid + 1
                    val pair : crit_pair = {
                      i = g,
                      j = t,
                      lcm = lcmG,
                      lcmDeg = lcmDeg,
                      sugar = sug,
                      pairId = pid
                    }
                  in
                    filterProduct (restD, pair :: eAcc, sk)
                  end

          val (newPairsE, sk2) = filterProduct (dList, [], 0)

          (* Step 3: Criterion B on existing pending pairs. *)
          fun filterB ([], bAcc, sk) = (bAcc, sk)
            | filterB ((p as {i, j, lcm = lcmIJ, ...}) :: restB, bAcc, sk) =
                if monoDivides (lmT, lcmIJ) then
                  let
                    val lcmIT = monoLcm (#lm (getEntry i), lmT)
                    val lcmJT = monoLcm (#lm (getEntry j), lmT)
                  in
                    if equalMono (lcmIT, lcmIJ) orelse equalMono (lcmJT, lcmIJ) then
                      filterB (restB, p :: bAcc, sk)
                    else
                      filterB (restB, bAcc, sk + 1)
                  end
                else
                  filterB (restB, p :: bAcc, sk)

          val (survivingB, sk3) = filterB (pairs, [], 0)
          val () = pairsSkipped := !pairsSkipped + sk1 + sk2 + sk3

          (* Step 4 & 5: Merge pairs and prune redundant leading monomials from activeG. *)
          val pairsNew = List.revAppend (newPairsE, survivingB)
          val prunedActive =
            List.filter (fn g => not (monoDivides (lmT, #lm (getEntry g)))) active
          val activeNew = insertActiveSorted (getEntry, t, prunedActive)
        in
          (activeNew, pairsNew)
        end

      (* Prepare initial non-zero generators sorted by ascending (degree, numTerms, origIdx). *)
      val indexedNonZero : (int * term list * int * int) list =
        let
          fun collect ([], _, acc) = List.rev acc
            | collect (g :: gs, idx, acc) =
                (case #terms g of
                   [] => collect (gs, idx + 1, acc)
                 | ts =>
                     let val (cnt, deg) = termsStats ts
                     in collect (gs, idx + 1, (idx, ts, deg, cnt) :: acc) end)
        in
          mergeSortBy
            (fn ((i1, _, d1, c1), (i2, _, d2, c2)) =>
               case Int.compare (d1, d2) of
                 EQUAL =>
                   (case Int.compare (c1, c2) of
                      EQUAL => Int.compare (i1, i2)
                    | ord => ord)
               | ord => ord)
            (collect (gens, 0, []))
        end

      (* Phase 1: Insert initial generators with reduction and Gebauer-Moeller UPDATE. *)
      fun initLoop ([], active, pairs) = StepOk (active, pairs, NONE)
        | initLoop ((_, ts, deg, cnt) :: rest, active, pairs) =
            if deg > maxDegree then
              StepExhausted "maxDegree limit exceeded"
            else if cnt > maxTerms then
              StepExhausted "maxTerms limit exceeded"
            else
              (case reduceNormal (ts, deg, active) of
                 StepExhausted msg => StepExhausted msg
               | StepOk ([], _) => initLoop (rest, active, pairs)
               | StepOk (remTerms as ((lcR, lmR) :: _), sugR) =>
                   let
                     val monicRem = scaleTerms (F.inv lcR, remTerms)
                     val e = addEntry (monicRem, sugR)
                   in
                     if monoDeg lmR = 0 then
                       if maxBasisSize < 1 then
                         StepExhausted "maxBasisSize limit exceeded"
                       else
                         (* Unit ideal <1> discovered immediately. *)
                         StepOk ([#id e], [], SOME e)
                     else
                       let
                         val (active', pairs') = gmUpdate (e, active, pairs)
                       in
                         if List.length active' > maxBasisSize then
                           StepExhausted "maxBasisSize limit exceeded"
                         else if activeTotalTerms active' > maxTerms then
                           StepExhausted "maxTerms limit exceeded"
                         else
                           initLoop (rest, active', pairs')
                       end
                   end)

      (* Phase 2: Main Buchberger critical-pair saturation loop. *)
      fun mainLoop (active : int list, pairs : crit_pair list) : buchberger_out =
        case popMinPair pairs of
          NONE =>
            BComplete {
              active = activeEntries active,
              sPolysReduced = !sPolysReduced,
              pairsSkipped = !pairsSkipped
            }
        | SOME (pair, restPairs) =>
            if !sPolysReduced >= maxSPolys then
              BExhausted {
                partial = activeEntries active,
                sPolysReduced = !sPolysReduced,
                reason = "maxSPolys limit exceeded"
              }
            else if #lcmDeg pair > maxDegree then
              BExhausted {
                partial = activeEntries active,
                sPolysReduced = !sPolysReduced,
                reason = "maxDegree limit exceeded"
              }
            else
              let
                val () = sPolysReduced := !sPolysReduced + 1
                val eI = getEntry (#i pair)
                val eJ = getEntry (#j pair)
                val mI = monoDiv (#lcm pair, #lm eI)
                val mJ = monoDiv (#lcm pair, #lm eJ)
                val tailI = case #terms eI of _ :: tlI => tlI | [] => []
                val tailJ = case #terms eJ of _ :: tlJ => tlJ | [] => []
                val sTerms =
                  subTerms cmp (mulTermTerms (F.one, mI, tailI),
                                mulTermTerms (F.one, mJ, tailJ))
              in
                case reduceNormal (sTerms, #sugar pair, active) of
                  StepExhausted msg =>
                    BExhausted {
                      partial = activeEntries active,
                      sPolysReduced = !sPolysReduced,
                      reason = msg
                    }
                | StepOk ([], _) =>
                    mainLoop (active, restPairs)
                | StepOk (remTerms as ((lcR, lmR) :: _), sugR) =>
                    let
                      val monicRem = scaleTerms (F.inv lcR, remTerms)
                      val e = addEntry (monicRem, sugR)
                    in
                      if monoDeg lmR = 0 then
                        BComplete {
                          active = [e],
                          sPolysReduced = !sPolysReduced,
                          pairsSkipped = !pairsSkipped
                        }
                      else
                        let
                          val (active', pairs') = gmUpdate (e, active, restPairs)
                        in
                          if List.length active' > maxBasisSize then
                            BExhausted {
                              partial = activeEntries active',
                              sPolysReduced = !sPolysReduced,
                              reason = "maxBasisSize limit exceeded"
                            }
                          else if activeTotalTerms active' > maxTerms then
                            BExhausted {
                              partial = activeEntries active',
                              sPolysReduced = !sPolysReduced,
                              reason = "maxTerms limit exceeded"
                            }
                          else
                            mainLoop (active', pairs')
                        end
                    end
              end
    in
      case initLoop (indexedNonZero, [], []) of
        StepExhausted msg =>
          BExhausted {
            partial = [],
            sPolysReduced = !sPolysReduced,
            reason = msg
          }
      | StepOk (_, _, SOME unitEntry) =>
          BComplete {
            active = [unitEntry],
            sPolysReduced = !sPolysReduced,
            pairsSkipped = !pairsSkipped
          }
      | StepOk (active0, pairs0, NONE) =>
          mainLoop (active0, pairs0)
    end

  (* Inter-reduce a minimal Groebner basis into the unique canonical monic
     reduced Groebner basis sorted descending by leading monomial. *)
  fun interReduceAndSort (bdg : budget, r : ring, entries : basis_entry list)
      : poly list bounded_step =
    let
      val cmp = compareMono (#order r)
      val maxDegree = #maxDegree bdg
      val maxTerms = #maxTerms bdg

      fun isMinimal (e : basis_entry, others : basis_entry list) : bool =
        not
          (List.exists
             (fn oE =>
                #id oE <> #id e
                andalso monoDivides (#lm oE, #lm e)
                andalso (not (equalMono (#lm oE, #lm e)) orelse #id oE < #id e))
             others)
      val minimal = List.filter (fn e => isMinimal (e, entries)) entries
      val k = List.length minimal
      val arr : (term list * mono * int) Array.array =
        Array.fromList (List.map (fn e => (#terms e, #lm e, #lmDeg e)) minimal)

      fun reduceExcluding (selfIdx : int, pTerms : term list) : term list bounded_step =
        let
          fun findDiv (lmP : mono, lmDegP : int, j : int) : (mono * term list) option =
            if j >= k then NONE
            else if j = selfIdx then findDiv (lmP, lmDegP, j + 1)
            else
              let
                val (gTerms, lmG, lmDegG) = Array.sub (arr, j)
              in
                if lmDegG <= lmDegP andalso monoDivides (lmG, lmP) then
                  SOME (lmG, case gTerms of _ :: tlG => tlG | [] => [])
                else
                  findDiv (lmP, lmDegP, j + 1)
              end

          fun loop ([], revRem, _) = StepOk (List.rev revRem)
            | loop ((lt as (lcP, lmP)) :: restP, revRem, remCount) =
                let
                  val lmDegP = monoDeg lmP
                in
                  if lmDegP > maxDegree then
                    StepExhausted "maxDegree limit exceeded during inter-reduction"
                  else
                    case findDiv (lmP, lmDegP, 0) of
                      NONE =>
                        let val remCount' = remCount + 1
                        in
                          if remCount' > maxTerms then
                            StepExhausted "maxTerms limit exceeded during inter-reduction"
                          else
                            loop (restP, lt :: revRem, remCount')
                        end
                    | SOME (lmG, tailG) =>
                        let
                          val mQuot = monoDiv (lmP, lmG)
                          val p' = subTerms cmp (restP, mulTermTerms (lcP, mQuot, tailG))
                          val (cnt', maxDeg') = termsStats p'
                        in
                          if maxDeg' > maxDegree then
                            StepExhausted "maxDegree limit exceeded during inter-reduction"
                          else if remCount + cnt' > maxTerms then
                            StepExhausted "maxTerms limit exceeded during inter-reduction"
                          else
                            loop (p', revRem, remCount)
                        end
                end
        in
          loop (pTerms, [], 0)
        end

      fun reduceAll i =
        if i >= k then StepOk ()
        else
          let
            val (ts, lm, lmDeg) = Array.sub (arr, i)
          in
            case reduceExcluding (i, ts) of
              StepExhausted msg => StepExhausted msg
            | StepOk redTs =>
                let
                  val monicTs = makeMonicTerms redTs
                in
                  Array.update (arr, i, (monicTs, lm, lmDeg));
                  reduceAll (i + 1)
                end
          end
    in
      case reduceAll 0 of
        StepExhausted msg => StepExhausted msg
      | StepOk () =>
          let
            val polys =
              List.tabulate (k, fn i => {ring = r, terms = #1 (Array.sub (arr, i))})
            val sorted =
              mergeSortBy
                (fn (p1, p2) =>
                   case (#terms p1, #terms p2) of
                     ((_, m1) :: _, (_, m2) :: _) =>
                       (case cmp (m1, m2) of
                          GREATER => LESS
                        | LESS => GREATER
                        | EQUAL => EQUAL)
                   | _ => EQUAL)
                polys
          in
            StepOk sorted
          end
    end

  fun groebnerWith (bdg : budget) (r : ring, gens : poly list) : basis_result =
    let
      val () = validateBudget bdg
      val () = validateRing r
      val () = List.app (fn g => requireSameRing ("groebnerWith", r, #ring g)) gens
    in
      case runBuchberger (bdg, r, gens) of
        BExhausted {partial, sPolysReduced, reason} =>
          BudgetExhausted {
            partialBasis = List.map (fn e => {ring = r, terms = #terms e}) partial,
            sPolysReduced = sPolysReduced,
            reason = reason
          }
      | BComplete {active, sPolysReduced, pairsSkipped} =>
          (case interReduceAndSort (bdg, r, active) of
             StepOk basis =>
               ReducedBasis {
                 basis = basis,
                 sPolysReduced = sPolysReduced,
                 pairsSkipped = pairsSkipped
               }
           | StepExhausted reason =>
               BudgetExhausted {
                 partialBasis = List.map (fn e => {ring = r, terms = #terms e}) active,
                 sPolysReduced = sPolysReduced,
                 reason = reason
               })
    end

  fun groebner (r : ring, gens : poly list) : basis_result =
    groebnerWith defaultBudget (r, gens)

  fun isMember (gb : poly list, f : poly) : bool =
    let
      val r = #ring f
      val () = validateRing r
      val () = List.app (fn g => requireSameRing ("isMember", r, #ring g)) gb
    in
      if isZero f then true
      else if List.null gb then false
      else
        let
          val cmp = compareMono (#order r)
          val (_, remTerms) = divmodTerms (cmp, #terms f, List.map (fn g => #terms g) gb)
        in
          List.null remTerms
        end
    end

  fun convertRingPoly (dstRing : ring, p : poly) : poly =
    fromTerms (dstRing, #terms p)

  fun hasZeroPrefix (k : int, m : mono) : bool =
    let
      fun go i =
        if i >= k then true
        else Vector.sub (m, i) = 0 andalso go (i + 1)
    in
      go 0
    end

  fun leadingTerm (p : poly) : (coeff * mono) option =
    case #terms p of
      [] => NONE
    | lt :: _ => SOME lt

  fun finishInTargetRing
      (bdg : budget, targetRing : ring, polysInTarget : poly list,
       prevSPolys : int, prevSkipped : int, alreadyGrevLexReduced : bool) : basis_result =
    if alreadyGrevLexReduced orelse List.null polysInTarget then
      ReducedBasis {
        basis = polysInTarget,
        sPolysReduced = prevSPolys,
        pairsSkipped = prevSkipped
      }
    else
      let
        val remSPolys = Int.max (0, #maxSPolys bdg - prevSPolys)
        val bdg2 : budget = {
          maxSPolys = remSPolys,
          maxBasisSize = #maxBasisSize bdg,
          maxDegree = #maxDegree bdg,
          maxTerms = #maxTerms bdg
        }
      in
        case groebnerWith bdg2 (targetRing, polysInTarget) of
          ReducedBasis {basis, sPolysReduced, pairsSkipped} =>
            ReducedBasis {
              basis = basis,
              sPolysReduced = prevSPolys + sPolysReduced,
              pairsSkipped = prevSkipped + pairsSkipped
            }
        | BudgetExhausted {partialBasis, sPolysReduced, reason} =>
            BudgetExhausted {
              partialBasis = partialBasis,
              sPolysReduced = prevSPolys + sPolysReduced,
              reason = reason
            }
      end

  fun eliminateWith (bdg : budget) (r : ring, gens : poly list, elimCount : int) : basis_result =
    let
      val () = validateBudget bdg
      val () = validateRing r
      val n = Vector.length (#vars (#spec r))
      val () =
        if elimCount < 0 orelse elimCount > n then
          MathError.raiseError
            (MathError.Domain, "Groebner.eliminateWith",
             "elimCount=" ^ Int.toString elimCount
             ^ " out of range 0.." ^ Int.toString n)
        else ()
      val () = List.app (fn g => requireSameRing ("eliminateWith", r, #ring g)) gens
    in
      if elimCount = 0 then
        groebnerWith bdg (r, gens)
      else
        let
          val rElim : ring = {spec = #spec r, order = Block (elimCount, GrevLex, GrevLex)}
          val gensElim = List.map (fn g => convertRingPoly (rElim, g)) gens
        in
          case groebnerWith bdg (rElim, gensElim) of
            BudgetExhausted {partialBasis, sPolysReduced, reason} =>
              let
                val kept =
                  List.map (fn p => convertRingPoly (r, p))
                    (List.filter
                       (fn p =>
                          case leadingTerm p of
                            SOME (_, lm) => hasZeroPrefix (elimCount, lm)
                          | NONE => false)
                       partialBasis)
              in
                BudgetExhausted {
                  partialBasis = kept,
                  sPolysReduced = sPolysReduced,
                  reason = reason
                }
              end
          | ReducedBasis {basis, sPolysReduced, pairsSkipped} =>
              let
                val elimOnly =
                  List.filter
                    (fn p =>
                       case leadingTerm p of
                         SOME (_, lm) => hasZeroPrefix (elimCount, lm)
                       | NONE => false)
                    basis
                val converted = List.map (fn p => convertRingPoly (r, p)) elimOnly
                val isGrevLex = equalOrder (#order r, GrevLex)
              in
                finishInTargetRing (bdg, r, converted, sPolysReduced, pairsSkipped, isGrevLex)
              end
        end
    end

  fun toString (p : poly) : string =
    let
      val vars = #vars (#spec (#ring p))
      val n = Vector.length vars

      fun formatMono (m : mono) : string option =
        let
          fun go (i, acc) =
            if i < 0 then acc
            else
              let
                val e = Vector.sub (m, i)
              in
                if e = 0 then go (i - 1, acc)
                else
                  let
                    val vName = Vector.sub (vars, i)
                    val factor =
                      if e = 1 then vName
                      else vName ^ "^" ^ Int.toString e
                  in
                    go (i - 1, factor :: acc)
                  end
              end
        in
          case go (n - 1, []) of
            [] => NONE
          | fs => SOME (String.concatWith "*" fs)
        end

      fun formatTermParts (c : coeff, m : mono) : bool * string =
        let
          val s = F.toString c
          val (isNeg, absStr) =
            if String.size s > 0 andalso (String.sub (s, 0) = #"-" orelse String.sub (s, 0) = #"~") then
              (true, String.extract (s, 1, NONE))
            else
              (false, s)
          val body =
            case formatMono m of
              NONE => absStr
            | SOME mStr =>
                if absStr = "1" then mStr
                else absStr ^ "*" ^ mStr
        in
          (isNeg, body)
        end
    in
      case #terms p of
        [] => "0"
      | t0 :: rest =>
          let
            val (neg0, body0) = formatTermParts t0
            val firstPart = if neg0 then "-" ^ body0 else body0
            fun build ([], acc) = String.concat (List.rev acc)
              | build (ti :: ts, acc) =
                  let
                    val (negi, bodyi) = formatTermParts ti
                    val seg = if negi then " - " ^ bodyi else " + " ^ bodyi
                  in
                    build (ts, seg :: acc)
                  end
          in
            build (rest, [firstPart])
          end
    end
end

(* RatGroebner: Buchberger Groebner basis engine over exact rationals Q.

   Implements: GROEBNER where type coeff = Rational.t *)
structure RatGroebner :> GROEBNER where type coeff = Rational.t =
  GroebnerFn (structure F = MathAlg.RatField)

(* Gf2Groebner: Buchberger Groebner basis engine over GF(2).

   Implements: GROEBNER where type coeff = bool *)
structure Gf2Groebner :> GROEBNER where type coeff = bool =
  GroebnerFn (structure F = MathAlg.Gf2Field)
