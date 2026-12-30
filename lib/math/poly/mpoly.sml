(* Sparse multivariate polynomials over any `RingCtx`, simultaneous
   substitution, differential operators (`diffop`), and complete multivariate
   factorization over `Z[x_1, ..., x_n]` via subresultant GCD, Yun SQF, and
   monic ideal-adic Hensel lifting.

   Implements: MPOLY_CTX *)

structure MPoly :> MPOLY_CTX =
struct
  type mono = int vector
  type ring_spec = {vars : string vector}
  type 'a mpoly = {spec : ring_spec, terms : ('a * mono) list}

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1

  (* ---- Spec and monomial helpers ---- *)

  fun validateSpec (spec : ring_spec) : unit =
    let
      val vars = #vars spec
      val n = Vector.length vars
      fun check i =
        if i >= n then ()
        else
          let
            val vi = Vector.sub (vars, i)
            val () =
              if String.size vi = 0 then
                MathError.raiseError (MathError.Domain, "MPoly", "variable name must be non-empty")
              else ()
            fun checkDup j =
              if j >= n then ()
              else if Vector.sub (vars, j) = vi then
                MathError.raiseError (MathError.Domain, "MPoly",
                  "duplicate variable name \"" ^ vi ^ "\"")
              else checkDup (j + 1)
          in
            checkDup (i + 1);
            check (i + 1)
          end
    in
      check 0
    end

  fun equalSpec (s1 : ring_spec, s2 : ring_spec) : bool =
    let
      val v1 = #vars s1
      val v2 = #vars s2
      val n = Vector.length v1
      fun go i =
        if i >= n then true
        else Vector.sub (v1, i) = Vector.sub (v2, i) andalso go (i + 1)
    in
      n = Vector.length v2 andalso go 0
    end

  fun requireSameSpec (oper : string, s1 : ring_spec, s2 : ring_spec) : unit =
    if equalSpec (s1, s2) then ()
    else MathError.raiseError (MathError.RingMismatch, oper, "polynomials have different variable specs")

  fun validateMono (n : int, m : mono) : unit =
    if Vector.length m <> n then
      MathError.raiseError (MathError.DimensionMismatch, "MPoly",
        "monomial length does not match number of variables")
    else
      let
        fun go i =
          if i >= n then ()
          else if Vector.sub (m, i) < 0 then
            MathError.raiseError (MathError.Domain, "MPoly", "monomial exponent must be >= 0")
          else go (i + 1)
      in
        go 0
      end

  fun zeroMono (n : int) : mono = Vector.tabulate (n, fn _ => 0)

  fun unitMono (n : int, idx : int) : mono =
    Vector.tabulate (n, fn i => if i = idx then 1 else 0)

  fun monoDeg (m : mono) : int =
    Vector.foldl (fn (e, s) => e + s) 0 m

  fun monoMul (a : mono, b : mono) : mono =
    Vector.tabulate (Vector.length a, fn i => Vector.sub (a, i) + Vector.sub (b, i))

  fun monoDivOpt (a : mono, b : mono) : mono option =
    let
      val n = Vector.length a
      fun ok i =
        if i >= n then true
        else Vector.sub (a, i) >= Vector.sub (b, i) andalso ok (i + 1)
    in
      if ok 0 then SOME (Vector.tabulate (n, fn i => Vector.sub (a, i) - Vector.sub (b, i)))
      else NONE
    end

  (* GrevLex monomial comparison *)
  fun compareGrevLex (a : mono, b : mono) : order =
    let
      val da = monoDeg a
      val db = monoDeg b
    in
      if da < db then LESS
      else if da > db then GREATER
      else
        let
          fun go i =
            if i < 0 then EQUAL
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
          go (Vector.length a - 1)
        end
    end

  (* ---- Sparse term arithmetic ---- *)

  fun addTerms (ctx : 'a RingCtx.ring_ctx)
        (xs : ('a * mono) list, ys : ('a * mono) list) : ('a * mono) list =
    let
      fun go ([], bs, acc) = List.revAppend (acc, bs)
        | go (as0, [], acc) = List.revAppend (acc, as0)
        | go ((a as (ca, ma)) :: arest, (b as (cb, mb)) :: brest, acc) =
            case compareGrevLex (ma, mb) of
              GREATER => go (arest, b :: brest, a :: acc)
            | LESS => go (a :: arest, brest, b :: acc)
            | EQUAL =>
                let
                  val c = #add ctx (ca, cb)
                in
                  if #isZero ctx c then go (arest, brest, acc)
                  else go (arest, brest, (c, ma) :: acc)
                end
    in
      go (xs, ys, [])
    end

  fun negTerms (ctx : 'a RingCtx.ring_ctx) (xs : ('a * mono) list) : ('a * mono) list =
    List.map (fn (c, m) => (#neg ctx c, m)) xs

  fun subTerms (ctx : 'a RingCtx.ring_ctx)
        (xs : ('a * mono) list, ys : ('a * mono) list) : ('a * mono) list =
    let
      fun go ([], bs, acc) = List.revAppend (acc, negTerms ctx bs)
        | go (as0, [], acc) = List.revAppend (acc, as0)
        | go ((a as (ca, ma)) :: arest, (b as (cb, mb)) :: brest, acc) =
            case compareGrevLex (ma, mb) of
              GREATER => go (arest, b :: brest, a :: acc)
            | LESS => go (a :: arest, brest, (#neg ctx cb, mb) :: acc)
            | EQUAL =>
                let
                  val c = #sub ctx (ca, cb)
                in
                  if #isZero ctx c then go (arest, brest, acc)
                  else go (arest, brest, (c, ma) :: acc)
                end
    in
      go (xs, ys, [])
    end

  fun mulTermTerms (ctx : 'a RingCtx.ring_ctx)
        (c : 'a, m : mono, ts : ('a * mono) list) : ('a * mono) list =
    if #isZero ctx c then []
    else
      let
        fun go ([], acc) = List.rev acc
          | go ((ci, mi) :: rest, acc) =
              let
                val prodC = #mul ctx (c, ci)
              in
                if #isZero ctx prodC then go (rest, acc)
                else go (rest, (prodC, monoMul (m, mi)) :: acc)
              end
      in
        go (ts, [])
      end

  fun mergeTermLists (ctx : 'a RingCtx.ring_ctx) (lists : ('a * mono) list list)
        : ('a * mono) list =
    let
      fun pairMerge ([], acc) = acc
        | pairMerge ([x], acc) = x :: acc
        | pairMerge (x :: y :: rest, acc) =
            pairMerge (rest, addTerms ctx (x, y) :: acc)
      fun loop [] = []
        | loop [x] = x
        | loop ls = loop (pairMerge (ls, []))
    in
      loop lists
    end

  fun mulTerms (ctx : 'a RingCtx.ring_ctx)
        (xs : ('a * mono) list, ys : ('a * mono) list) : ('a * mono) list =
    case (xs, ys) of
      ([], _) => []
    | (_, []) => []
    | ([(cx, mx)], _) => mulTermTerms ctx (cx, mx, ys)
    | (_, [(cy, my)]) =>
        if #isCommutative ctx then mulTermTerms ctx (cy, my, xs)
        else
          let
            fun go ([], acc) = List.rev acc
              | go ((cx, mx) :: rest, acc) =
                  let val p = #mul ctx (cx, cy) in
                    if #isZero ctx p then go (rest, acc)
                    else go (rest, (p, monoMul (mx, my)) :: acc)
                  end
          in
            go (xs, [])
          end
    | _ =>
        if #isCommutative ctx then
          let
            val (outer, inner) =
              if List.length xs <= List.length ys then (xs, ys) else (ys, xs)
          in
            mergeTermLists ctx (List.map (fn (c, m) => mulTermTerms ctx (c, m, inner)) outer)
          end
        else
          mergeTermLists ctx (List.map (fn (cx, mx) =>
            let
              fun go ([], acc) = List.rev acc
                | go ((cy, my) :: rest, acc) =
                    let val p = #mul ctx (cx, cy) in
                      if #isZero ctx p then go (rest, acc)
                      else go (rest, (p, monoMul (mx, my)) :: acc)
                    end
            in
              go (ys, [])
            end) xs)

  fun normalizeRawTerms (ctx : 'a RingCtx.ring_ctx) (raw : ('a * mono) list)
        : ('a * mono) list =
    let
      val filtered = List.filter (fn (c, _) => not (#isZero ctx c)) raw
      fun split [] = ([], [])
        | split [x] = ([x], [])
        | split (x :: y :: rest) =
            let val (l, r) = split rest in (x :: l, y :: r) end
      fun mergeSort ([], bs) = bs
        | mergeSort (as0, []) = as0
        | mergeSort ((a as (_, ma)) :: as0, (b as (_, mb)) :: bs0) =
            case compareGrevLex (ma, mb) of
              LESS => b :: mergeSort (a :: as0, bs0)
            | _ => a :: mergeSort (as0, b :: bs0)
      fun msort [] = []
        | msort [x] = [x]
        | msort xs =
            let val (l, r) = split xs in mergeSort (msort l, msort r) end
      val sorted = msort filtered
      fun combine ([], acc) = List.rev acc
        | combine ([t], acc) = List.rev (t :: acc)
        | combine ((c1, m1) :: (c2, m2) :: rest, acc) =
            if compareGrevLex (m1, m2) = EQUAL then
              let
                val c = #add ctx (c1, c2)
              in
                if #isZero ctx c then combine (rest, acc)
                else combine ((c, m1) :: rest, acc)
              end
            else
              combine ((c2, m2) :: rest, (c1, m1) :: acc)
    in
      combine (sorted, [])
    end

  (* ---- Public constructors and operations ---- *)

  fun zero (spec : ring_spec) : 'a mpoly =
    (validateSpec spec; {spec = spec, terms = []})

  fun const (ctx : 'a RingCtx.ring_ctx) (spec : ring_spec, c : 'a) : 'a mpoly =
    let
      val () = validateSpec spec
    in
      if #isZero ctx c then {spec = spec, terms = []}
      else {spec = spec, terms = [(c, zeroMono (Vector.length (#vars spec)))]}
    end

  fun var (ctx : 'a RingCtx.ring_ctx) (spec : ring_spec, idx : int) : 'a mpoly =
    let
      val () = validateSpec spec
      val n = Vector.length (#vars spec)
    in
      if idx < 0 orelse idx >= n then
        MathError.raiseError (MathError.Domain, "MPoly.var", "variable index out of bounds")
      else if #isZero ctx (#one ctx) then
        {spec = spec, terms = []}
      else
        {spec = spec, terms = [(#one ctx, unitMono (n, idx))]}
    end

  fun fromTerms (ctx : 'a RingCtx.ring_ctx) (spec : ring_spec, terms : ('a * mono) list)
        : 'a mpoly =
    let
      val () = validateSpec spec
      val n = Vector.length (#vars spec)
      val () = List.app (fn (_, m) => validateMono (n, m)) terms
    in
      {spec = spec, terms = normalizeRawTerms ctx terms}
    end

  fun toTerms (p : 'a mpoly) : ('a * mono) list = #terms p

  fun variables (p : 'a mpoly) : string list =
    let
      val vars = #vars (#spec p)
      val n = Vector.length vars
      val seen = Array.array (n, false)
      val () =
        List.app (fn (_, m) =>
          let
            fun mark i =
              if i >= n then ()
              else (if Vector.sub (m, i) > 0 then Array.update (seen, i, true) else (); mark (i + 1))
          in
            mark 0
          end) (#terms p)
      fun collect (i, acc) =
        if i < 0 then acc
        else if Array.sub (seen, i) then collect (i - 1, Vector.sub (vars, i) :: acc)
        else collect (i - 1, acc)
    in
      collect (n - 1, [])
    end

  fun add (ctx : 'a RingCtx.ring_ctx) (a : 'a mpoly, b : 'a mpoly) : 'a mpoly =
    let
      val () = requireSameSpec ("MPoly.add", #spec a, #spec b)
    in
      {spec = #spec a, terms = addTerms ctx (#terms a, #terms b)}
    end

  fun sub (ctx : 'a RingCtx.ring_ctx) (a : 'a mpoly, b : 'a mpoly) : 'a mpoly =
    let
      val () = requireSameSpec ("MPoly.sub", #spec a, #spec b)
    in
      {spec = #spec a, terms = subTerms ctx (#terms a, #terms b)}
    end

  fun mul (ctx : 'a RingCtx.ring_ctx) (a : 'a mpoly, b : 'a mpoly) : 'a mpoly =
    let
      val () = requireSameSpec ("MPoly.mul", #spec a, #spec b)
    in
      {spec = #spec a, terms = mulTerms ctx (#terms a, #terms b)}
    end

  fun deriv (ctx : 'a RingCtx.ring_ctx) (p : 'a mpoly, varIdx : int) : 'a mpoly =
    let
      val spec = #spec p
      val n = Vector.length (#vars spec)
    in
      if varIdx < 0 orelse varIdx >= n then
        MathError.raiseError (MathError.Domain, "MPoly.deriv", "variable index out of bounds")
      else
        let
          val raw =
            List.foldr (fn ((c, m), acc) =>
              let
                val e = Vector.sub (m, varIdx)
              in
                if e = 0 then acc
                else
                  let
                    val c' = #mul ctx (c, #fromInt ctx (IntInf.fromInt e))
                  in
                    if #isZero ctx c' then acc
                    else
                      let
                        val m' = Vector.tabulate (n, fn i =>
                          if i = varIdx then e - 1 else Vector.sub (m, i))
                      in
                        (c', m') :: acc
                      end
                  end
              end) [] (#terms p)
        in
          {spec = spec, terms = normalizeRawTerms ctx raw}
        end
    end

  fun eval (ctx : 'a RingCtx.ring_ctx) (p : 'a mpoly, vals : 'a vector) : 'a =
    let
      val n = Vector.length (#vars (#spec p))
    in
      if Vector.length vals <> n then
        MathError.raiseError (MathError.DimensionMismatch, "MPoly.eval",
          "evaluation point length does not match variable count")
      else
        let
          fun powVal (x, e) = RingCtx.pow ctx (x, IntInf.fromInt e)
          fun evalMono (m : mono) : 'a =
            let
              fun go (i, acc) =
                if i >= n then acc
                else
                  let val e = Vector.sub (m, i) in
                    if e = 0 then go (i + 1, acc)
                    else go (i + 1, #mul ctx (acc, powVal (Vector.sub (vals, i), e)))
                  end
            in
              go (0, #one ctx)
            end
        in
          List.foldl (fn ((c, m), acc) =>
            #add ctx (acc, #mul ctx (c, evalMono m))) (#zero ctx) (#terms p)
        end
    end

  fun powMPoly (ctx : 'a RingCtx.ring_ctx) (p : 'a mpoly, e : int) : 'a mpoly =
    if e = 0 then const ctx (#spec p, #one ctx)
    else if e = 1 then p
    else if null (#terms p) then zero (#spec p)
    else
      let
        fun go (base, k, acc) =
          if k = 0 then acc
          else
            let val acc' = if k mod 2 = 1 then mul ctx (acc, base) else acc in
              if k = 1 then acc' else go (mul ctx (base, base), k div 2, acc')
            end
      in
        go (p, e, const ctx (#spec p, #one ctx))
      end

  fun substVec (ctx : 'a RingCtx.ring_ctx)
        (p : 'a mpoly, varIndices : int vector, replacements : 'a mpoly vector) : 'a mpoly =
    let
      val spec = #spec p
      val n = Vector.length (#vars spec)
      val k = Vector.length varIndices
    in
      if k <> Vector.length replacements then
        MathError.raiseError (MathError.DimensionMismatch, "MPoly.substVec",
          "varIndices and replacements must have the same length")
      else
        let
          val repArr = Array.tabulate (n, fn i => var ctx (spec, i))
          val seen = Array.array (n, false)
          fun init i =
            if i >= k then ()
            else
              let
                val idx = Vector.sub (varIndices, i)
                val rep = Vector.sub (replacements, i)
              in
                if idx < 0 orelse idx >= n then
                  MathError.raiseError (MathError.Domain, "MPoly.substVec", "variable index out of bounds")
                else if Array.sub (seen, idx) then
                  MathError.raiseError (MathError.Domain, "MPoly.substVec", "duplicate variable index")
                else
                  (requireSameSpec ("MPoly.substVec", spec, #spec rep);
                   Array.update (seen, idx, true);
                   Array.update (repArr, idx, rep);
                   init (i + 1))
              end
          val () = init 0
          (* Compute max exponent per variable for power caching *)
          val maxExps = Array.array (n, 0)
          val () =
            List.app (fn (_, m) =>
              let
                fun upd i =
                  if i >= n then ()
                  else
                    (if Vector.sub (m, i) > Array.sub (maxExps, i) then
                       Array.update (maxExps, i, Vector.sub (m, i))
                     else ();
                     upd (i + 1))
              in
                upd 0
              end) (#terms p)
          val powTable =
            Array.tabulate (n, fn i =>
              let
                val mx = Array.sub (maxExps, i)
                val rep = Array.sub (repArr, i)
                val oneP = const ctx (spec, #one ctx)
                val arr = Array.array (mx + 1, oneP)
                fun fill e =
                  if e > mx then ()
                  else (Array.update (arr, e, mul ctx (Array.sub (arr, e - 1), rep)); fill (e + 1))
              in
                if mx >= 1 then (Array.update (arr, 1, rep); fill 2) else ();
                arr
              end)
          fun evalTerm (c, m) =
            let
              fun go (i, acc) =
                if i >= n then acc
                else
                  let val e = Vector.sub (m, i) in
                    if e = 0 then go (i + 1, acc)
                    else go (i + 1, mul ctx (acc, Array.sub (Array.sub (powTable, i), e)))
                  end
            in
              go (0, const ctx (spec, c))
            end
        in
          List.foldl (fn (t, acc) => add ctx (acc, evalTerm t)) (zero spec) (#terms p)
        end
    end

  fun diffOp (ctx : 'a RingCtx.ring_ctx)
        {expr : 'a mpoly, derivs : 'a mpoly vector, order : int} : 'a mpoly =
    let
      val spec = #spec expr
      val n = Vector.length (#vars spec)
    in
      if order < 0 then
        MathError.raiseError (MathError.Domain, "MPoly.diffOp", "order must be >= 0")
      else if Vector.length derivs <> n then
        MathError.raiseError (MathError.DimensionMismatch, "MPoly.diffOp",
          "derivs length must match number of variables")
      else
        let
          val () = Vector.app (fn d => requireSameSpec ("MPoly.diffOp", spec, #spec d)) derivs
          fun applyOnce cur =
            let
              fun loop (i, acc) =
                if i >= n then acc
                else
                  let
                    val dPoly = Vector.sub (derivs, i)
                  in
                    if null (#terms dPoly) then loop (i + 1, acc)
                    else loop (i + 1, add ctx (acc, mul ctx (dPoly, deriv ctx (cur, i))))
                  end
            in
              loop (0, zero spec)
            end
          fun iter (k, cur) =
            if k <= 0 orelse null (#terms cur) then cur
            else iter (k - 1, applyOnce cur)
        in
          iter (order, expr)
        end
    end

  (* ---- Multivariate integer polynomial factorization over Z[x_1, ..., x_n] ---- *)

  val intCtx : IntInf.int RingCtx.ring_ctx = RingCtx.intRingCtx
  val ratCtx : Rational.t RingCtx.ring_ctx = #ring RingCtx.ratFieldCtx

  fun gcdInf (a : IntInf.int, b : IntInf.int) : IntInf.int =
    let
      fun go (x0, y0) = if y0 = zeroI then x0 else go (y0, IntInf.rem (x0, y0))
    in
      go (IntInf.abs a, IntInf.abs b)
    end

  fun contentIntMPoly (p : IntInf.int mpoly) : IntInf.int =
    List.foldl (fn ((c, _), g) => gcdInf (c, g)) zeroI (#terms p)

  fun normalizeSignInt (p : IntInf.int mpoly) : IntInf.int mpoly =
    case #terms p of
      [] => p
    | (c, _) :: _ =>
        if IntInf.< (c, zeroI) then {spec = #spec p, terms = negTerms intCtx (#terms p)}
        else p

  fun scaleIntMPoly (c : IntInf.int, p : IntInf.int mpoly) : IntInf.int mpoly =
    if c = zeroI then zero (#spec p)
    else if c = oneI then p
    else {spec = #spec p, terms = List.map (fn (ci, m) => (IntInf.* (c, ci), m)) (#terms p)}

  fun exactDivIntMPoly (a : IntInf.int mpoly, b : IntInf.int mpoly) : IntInf.int mpoly option =
    if null (#terms b) then NONE
    else if null (#terms a) then SOME (zero (#spec a))
    else
      let
        val spec = #spec a
        val (lcb, lmb) = hd (#terms b)
        val bTail = tl (#terms b)
        fun go (curTerms, revQ) =
          case curTerms of
            [] => SOME {spec = spec, terms = List.rev revQ}
          | (lca, lma) :: restA =>
              let
                val (qC, rC) = IntInf.quotRem (lca, lcb)
              in
                if rC <> zeroI then NONE
                else
                  case monoDivOpt (lma, lmb) of
                    NONE => NONE
                  | SOME qM =>
                      let
                        val subT = mulTermTerms intCtx (qC, qM, bTail)
                        val nextA = subTerms intCtx (restA, subT)
                      in
                        go (nextA, (qC, qM) :: revQ)
                      end
              end
      in
        go (#terms a, [])
      end

  fun splitUnivar (p : 'a mpoly, varIdx : int) : ('a mpoly) vector =
    let
      val spec = #spec p
      val n = Vector.length (#vars spec)
      val maxD =
        List.foldl (fn ((_, m), mx) => Int.max (mx, Vector.sub (m, varIdx))) ~1 (#terms p)
    in
      if maxD < 0 then Vector.fromList []
      else
        let
          val buckets = Array.array (maxD + 1, [])
          val () =
            List.app (fn (c, m) =>
              let
                val deg = Vector.sub (m, varIdx)
                val m' = Vector.tabulate (n, fn i => if i = varIdx then 0 else Vector.sub (m, i))
              in
                Array.update (buckets, deg, (c, m') :: Array.sub (buckets, deg))
              end) (#terms p)
        in
          Vector.tabulate (maxD + 1, fn i =>
            {spec = spec, terms = List.rev (Array.sub (buckets, i))})
        end
    end

  fun unsplitUnivar (ctx : 'a RingCtx.ring_ctx) (spec : ring_spec, varIdx : int, coeffs : 'a mpoly vector)
        : 'a mpoly =
    let
      val n = Vector.length (#vars spec)
      val terms =
        Vector.foldli (fn (deg, poly, acc) =>
          List.foldl (fn ((c, m), a2) =>
            let
              val m' = Vector.tabulate (n, fn i => if i = varIdx then deg else Vector.sub (m, i))
            in
              (c, m') :: a2
            end) acc (#terms poly)) [] coeffs
    in
      {spec = spec, terms = normalizeRawTerms ctx terms}
    end

  fun activeVarIndices (p : 'a mpoly) : int list =
    let
      val n = Vector.length (#vars (#spec p))
      val seen = Array.array (n, false)
      val () =
        List.app (fn (_, m) =>
          let
            fun mark i =
              if i >= n then ()
              else (if Vector.sub (m, i) > 0 then Array.update (seen, i, true) else (); mark (i + 1))
          in
            mark 0
          end) (#terms p)
      fun collect (i, acc) =
        if i < 0 then acc
        else if Array.sub (seen, i) then collect (i - 1, i :: acc)
        else collect (i - 1, acc)
    in
      collect (n - 1, [])
    end

  fun toSingleVarIntPoly (p : IntInf.int mpoly, varIdx : int) : IntPoly.t =
    let
      val maxD = List.foldl (fn ((_, m), mx) => Int.max (mx, Vector.sub (m, varIdx))) ~1 (#terms p)
    in
      if maxD < 0 then IntPoly.zero
      else
        let
          val arr = Array.array (maxD + 1, zeroI)
          val () = List.app (fn (c, m) =>
            Array.update (arr, Vector.sub (m, varIdx), c)) (#terms p)
        in
          IntPoly.fromCoeffs (Array.vector arr)
        end
    end

  fun fromSingleVarIntPoly (spec : ring_spec, varIdx : int, ip : IntPoly.t) : IntInf.int mpoly =
    let
      val n = Vector.length (#vars spec)
      val d = IntPoly.degree ip
      fun collect (i, acc) =
        if i > d then acc
        else
          let val ci = IntPoly.coeff (ip, i) in
            if ci = zeroI then collect (i + 1, acc)
            else
              let val m = Vector.tabulate (n, fn j => if j = varIdx then i else 0) in
                collect (i + 1, (ci, m) :: acc)
              end
          end
    in
      {spec = spec, terms = collect (0, [])}
    end

  (* Recursive exact GCD in Z[x_1, ..., x_n] via subresultant PRS *)
  fun gcdIntMPoly (a0 : IntInf.int mpoly, b0 : IntInf.int mpoly) : IntInf.int mpoly =
    let
      val spec = #spec a0
    in
      if null (#terms a0) then normalizeSignInt b0
      else if null (#terms b0) then normalizeSignInt a0
      else
        let
          val ca = contentIntMPoly a0
          val cb = contentIntMPoly b0
          val cg = gcdInf (ca, cb)
          val pa = scaleIntMPoly (oneI, {spec = spec, terms = List.map (fn (c, m) => (IntInf.quot (c, ca), m)) (#terms a0)})
          val pb = scaleIntMPoly (oneI, {spec = spec, terms = List.map (fn (c, m) => (IntInf.quot (c, cb), m)) (#terms b0)})
          val va = activeVarIndices pa
          val vb = activeVarIndices pb
        in
          if null va orelse null vb then const intCtx (spec, cg)
          else if List.length va = 1 andalso va = vb then
            let
              val v = hd va
              val ig = IntPoly.gcd (toSingleVarIntPoly (pa, v), toSingleVarIntPoly (pb, v))
            in
              scaleIntMPoly (cg, fromSingleVarIntPoly (spec, v, ig))
            end
          else
            let
              (* Pick a variable appearing in at least one polynomial; if in only one, take content *)
              val commonVars = List.filter (fn v => List.exists (fn u => u = v) vb) va
            in
              case commonVars of
                [] => const intCtx (spec, cg)
              | mainV :: _ =>
                  let
                    val ua = splitUnivar (pa, mainV)
                    val ub = splitUnivar (pb, mainV)
                    fun vecGcd v =
                      Vector.foldl (fn (p, g) => gcdIntMPoly (p, g)) (zero spec) v
                    val contA = vecGcd ua
                    val contB = vecGcd ub
                    val contG = gcdIntMPoly (contA, contB)
                    fun divVec (v, d) =
                      Vector.map (fn p => Option.valOf (exactDivIntMPoly (p, d))) v
                    val ppa = divVec (ua, contA)
                    val ppb = divVec (ub, contB)
                    fun trimU (v : IntInf.int mpoly vector) =
                      let
                        fun top i = if i < 0 then ~1
                          else if null (#terms (Vector.sub (v, i))) then top (i - 1)
                          else i
                        val t = top (Vector.length v - 1)
                      in
                        if t < 0 then Vector.fromList []
                        else if t = Vector.length v - 1 then v
                        else Vector.tabulate (t + 1, fn i => Vector.sub (v, i))
                      end
                    fun degU v = Vector.length v - 1
                    fun leadU v = Vector.sub (v, degU v)
                    fun addU (x, y) =
                      let val n = Int.max (Vector.length x, Vector.length y) in
                        trimU (Vector.tabulate (n, fn i =>
                          add intCtx (if i < Vector.length x then Vector.sub (x, i) else zero spec,
                                      if i < Vector.length y then Vector.sub (y, i) else zero spec)))
                      end
                    fun subU (x, y) =
                      let val n = Int.max (Vector.length x, Vector.length y) in
                        trimU (Vector.tabulate (n, fn i =>
                          sub intCtx (if i < Vector.length x then Vector.sub (x, i) else zero spec,
                                      if i < Vector.length y then Vector.sub (y, i) else zero spec)))
                      end
                    fun scaleU (s, x) = trimU (Vector.map (fn p => mul intCtx (s, p)) x)
                    fun powMP (p, e) =
                      if e = 0 then const intCtx (spec, oneI)
                      else if e = 1 then p
                      else
                        let
                          fun go (b, k, acc) =
                            if k = 0 then acc
                            else
                              let val acc' = if k mod 2 = 1 then mul intCtx (acc, b) else acc in
                                if k = 1 then acc' else go (mul intCtx (b, b), k div 2, acc')
                              end
                        in go (p, e, const intCtx (spec, oneI)) end
                    fun pseudoRemU (a, b) =
                      let
                        val da = degU a
                        val db = degU b
                      in
                        if da < db then a
                        else
                          let
                            val lcb = leadU b
                            fun step (k, cur) =
                              if k < db then cur
                              else
                                let
                                  val dc = degU cur
                                in
                                  if dc < 0 then cur
                                  else
                                    let
                                      val curScaled = scaleU (lcb, cur)
                                    in
                                      if dc < k then step (k - 1, curScaled)
                                      else
                                        let
                                          val lcc = Vector.sub (cur, k)
                                          val sh = k - db
                                          val bShifted = Vector.tabulate (k + 1, fn i =>
                                            if i < sh then zero spec else Vector.sub (b, i - sh))
                                        in
                                          step (k - 1, subU (curScaled, scaleU (lcc, bShifted)))
                                        end
                                    end
                                end
                          in
                            step (da, a)
                          end
                      end
                    fun exactDivU (v, d) =
                      Vector.map (fn p => Option.valOf (exactDivIntMPoly (p, d))) v
                    fun primPartU v =
                      let val c = vecGcd v in exactDivU (v, c) end
                    val (uInit, vInit) =
                      if degU ppa >= degU ppb then (ppa, ppb) else (ppb, ppa)
                    fun prs (u, v, g, h) =
                      if degU v < 0 then primPartU u
                      else if degU v = 0 then Vector.fromList [const intCtx (spec, oneI)]
                      else
                        let
                          val delta = degU u - degU v
                          val r = pseudoRemU (u, v)
                        in
                          if degU r < 0 then primPartU v
                          else
                            let
                              val denom = mul intCtx (g, powMP (h, delta))
                              val rNext = exactDivU (r, denom)
                              val gNext = leadU v
                              val hNext =
                                if delta = 0 then h
                                else if delta = 1 then gNext
                                else Option.valOf (exactDivIntMPoly (powMP (gNext, delta), powMP (h, delta - 1)))
                            in
                              prs (v, rNext, gNext, hNext)
                            end
                        end
                    val primGcdU = prs (uInit, vInit, const intCtx (spec, oneI), const intCtx (spec, oneI))
                    val resU = scaleU (contG, primGcdU)
                  in
                    normalizeSignInt (scaleIntMPoly (cg, unsplitUnivar intCtx (spec, mainV, resU)))
                  end
            end
        end
    end

  fun factorIntMPoly (p0 : IntInf.int mpoly) : IntInf.int * (IntInf.int mpoly * int) list =
    if null (#terms p0) then
      MathError.raiseError (MathError.Domain, "MPoly.factorIntMPoly", "cannot factor zero polynomial")
    else
      let
        val spec = #spec p0
        val n = Vector.length (#vars spec)
        val c0 = contentIntMPoly p0
        val signedC =
          case #terms p0 of
            (lc, _) :: _ => if IntInf.< (lc, zeroI) then IntInf.~ c0 else c0
          | [] => c0
        val pp0 =
          {spec = spec,
           terms = List.map (fn (c, m) => (IntInf.quot (c, signedC), m)) (#terms p0)}
        (* Strip monomial content x_i^e_i *)
        val minExps =
          case #terms pp0 of
            [] => Vector.tabulate (n, fn _ => 0)
          | (_, m0) :: rest =>
              Vector.tabulate (n, fn i =>
                List.foldl (fn ((_, m), mn) => Int.min (mn, Vector.sub (m, i)))
                  (Vector.sub (m0, i)) rest)
        val monoFacs =
          let
            fun collect (i, acc) =
              if i < 0 then acc
              else
                let val e = Vector.sub (minExps, i) in
                  if e > 0 then collect (i - 1, (var intCtx (spec, i), e) :: acc)
                  else collect (i - 1, acc)
                end
          in
            collect (n - 1, [])
          end
        val pp =
          {spec = spec,
           terms = List.map (fn (c, m) =>
             (c, Vector.tabulate (n, fn i => Vector.sub (m, i) - Vector.sub (minExps, i)))) (#terms pp0)}
        val actVars = activeVarIndices pp

        fun cmpMPoly (a : IntInf.int mpoly, b : IntInf.int mpoly) : order =
          let
            fun go ([], []) = EQUAL
              | go ([], _) = LESS
              | go (_, []) = GREATER
              | go ((ca, ma) :: ta, (cb, mb) :: tb) =
                  case compareGrevLex (ma, mb) of
                    EQUAL =>
                      (case IntInf.compare (ca, cb) of
                         EQUAL => go (ta, tb)
                       | ord => ord)
                  | ord => ord
          in
            go (#terms a, #terms b)
          end

        fun mergeMultPairs (pairs : (IntInf.int mpoly * int) list) : (IntInf.int mpoly * int) list =
          let
            fun ins ((f0, e0), []) = [(normalizeSignInt f0, e0)]
              | ins ((f0, e0), (g, eg) :: rest) =
                  let val f = normalizeSignInt f0 in
                    case cmpMPoly (f, g) of
                      LESS => (f, e0) :: (g, eg) :: rest
                    | EQUAL => (g, e0 + eg) :: rest
                    | GREATER => (g, eg) :: ins ((f, e0), rest)
                  end
          in
            List.foldl ins [] pairs
          end

        fun factorActive (f : IntInf.int mpoly) : (IntInf.int mpoly * int) list =
          let
            val vs = activeVarIndices f
          in
            if null vs then []
            else if List.length vs = 1 then
              let
                val v = hd vs
                val ip = toSingleVarIntPoly (f, v)
                val (_, facs) = PolyFactor.factorIntPoly ip
              in
                List.map (fn (g, mult) => (fromSingleVarIntPoly (spec, v, g), mult)) facs
              end
            else
              (* Project onto active variables vs *)
              let
                val m = List.length vs
                val subSpec : ring_spec = {vars = Vector.tabulate (m, fn i => "v" ^ Int.toString i)}
                val vArr = Vector.fromList vs
                fun toSub (p : IntInf.int mpoly) : IntInf.int mpoly =
                  {spec = subSpec,
                   terms = normalizeRawTerms intCtx (List.map (fn (c, mn) =>
                     (c, Vector.tabulate (m, fn i => Vector.sub (mn, Vector.sub (vArr, i))))) (#terms p))}
                fun fromSub (p : IntInf.int mpoly) : IntInf.int mpoly =
                  {spec = spec,
                   terms = normalizeRawTerms intCtx (List.map (fn (c, mn) =>
                     let
                       val full = Array.array (n, 0)
                       val () = Vector.appi (fn (i, e) => Array.update (full, Vector.sub (vArr, i), e)) mn
                     in
                       (c, Array.vector full)
                     end) (#terms p))}
                val fSub = toSub f
                val subFacs = factorSub (subSpec, fSub)
              in
                List.map (fn (g, mult) => (fromSub g, mult)) subFacs
              end
          end

        and factorSub (subSpec : ring_spec, f0 : IntInf.int mpoly) : (IntInf.int mpoly * int) list =
          let
            val vs = activeVarIndices f0
          in
            if null vs then []
            else if List.length vs = 1 then
              let
                val v = hd vs
                val (_, facs) = PolyFactor.factorIntPoly (toSingleVarIntPoly (f0, v))
              in
                List.map (fn (g, mult) => (fromSingleVarIntPoly (subSpec, v, g), mult)) facs
              end
            else
              (* Choose main variable x_0 = hd vs; separate content in other variables *)
              let
                val x0 = hd vs
                val uF = splitUnivar (f0, x0)
                val cont0 = Vector.foldl (fn (p, g) => gcdIntMPoly (p, g)) (zero subSpec) uF
                val contFacs =
                  if null (activeVarIndices cont0) then []
                  else factorSub (subSpec, normalizeSignInt cont0)
                val ppF = Option.valOf (exactDivIntMPoly (f0, cont0))
                (* Yun square-free decomposition in x_0 *)
                val dPp = deriv intCtx (ppF, x0)
                val g0 = gcdIntMPoly (ppF, dPp)
                val w0 = Option.valOf (exactDivIntMPoly (ppF, g0))
                fun sqfLoop (curW, curC, mult, acc) =
                  if null (activeVarIndices curW) then List.rev acc
                  else
                    let
                      val y = gcdIntMPoly (curW, curC)
                      val z = normalizeSignInt (Option.valOf (exactDivIntMPoly (curW, y)))
                      val nextC = Option.valOf (exactDivIntMPoly (curC, y))
                      val hasX0 = List.exists (fn v => v = x0) (activeVarIndices z)
                      val acc' = if hasX0 then (z, mult) :: acc else acc
                    in
                      sqfLoop (y, nextC, mult + 1, acc')
                    end
                val sqfParts = sqfLoop (w0, g0, 1, [])
                val sqfFacs =
                  List.concat (List.map (fn (g, mult) =>
                    List.map (fn irred => (irred, mult)) (factorSqfSub (subSpec, x0, g))) sqfParts)
              in
                contFacs @ sqfFacs
              end
          end

        and factorSqfSub (subSpec : ring_spec, x0 : int, f : IntInf.int mpoly)
              : IntInf.int mpoly list =
          let
            val m = Vector.length (#vars subSpec)
            val otherVars = List.filter (fn v => v <> x0) (activeVarIndices f)
          in
            if null otherVars then
              let
                val (_, facs) = PolyFactor.factorIntPoly (toSingleVarIntPoly (f, x0))
              in
                List.map (fn (g, _) => fromSingleVarIntPoly (subSpec, x0, g)) facs
              end
            else
              let
                val uF = splitUnivar (f, x0)
                val degX0 = Vector.length uF - 1
                val lcPoly = Vector.sub (uF, degX0)
                val numOther = List.length otherVars
                val otherArr = Vector.fromList otherVars

                fun evalAtTuple (vals : IntInf.int vector) : IntPoly.t option =
                  let
                    val pt = Array.array (m, zeroI)
                    val () = Vector.appi (fn (i, v) =>
                      Array.update (pt, Vector.sub (otherArr, i), v)) vals
                    val ptVec = Array.vector pt
                    val lcVal = eval intCtx (lcPoly, ptVec)
                  in
                    if lcVal = zeroI then NONE
                    else
                      let
                        val ip = IntPoly.fromCoeffs (Vector.map (fn c => eval intCtx (c, ptVec)) uF)
                        val g = IntPoly.gcd (ip, IntPoly.deriv ip)
                      in
                        if IntPoly.degree g = 0 then SOME ip else NONE
                      end
                  end

                fun findBestPoint () =
                  let
                    val maxGood = 3
                    fun better (cand as (_, _, nC), bestOpt) =
                      case bestOpt of
                        NONE => SOME cand
                      | SOME (best as (_, _, nB)) =>
                          if nC < nB then SOME cand else SOME best
                    fun searchAtBound (bound : IntInf.int, bestOpt, goodCount) =
                      let
                        fun visit (idx, cur, hitB, best, cnt) =
                          if cnt >= maxGood then (best, cnt)
                          else if (case best of SOME (_, _, nB) => nB <= 1 | NONE => false) then (best, cnt)
                          else if idx >= numOther then
                            if not hitB then (best, cnt)
                            else
                              let val v = Vector.fromList (List.rev cur) in
                                case evalAtTuple v of
                                  NONE => (best, cnt)
                                | SOME ip =>
                                    let
                                      val (_, facs) = PolyFactor.factorIntPoly ip
                                      val nf = List.length facs
                                    in
                                      (better ((v, facs, nf), best), cnt + 1)
                                    end
                              end
                          else
                            let
                              fun tryVal (k : IntInf.int, b, c) =
                                if c >= maxGood then (b, c)
                                else if (case b of SOME (_, _, nB) => nB <= 1 | NONE => false) then (b, c)
                                else if IntInf.> (k, bound) then (b, c)
                                else
                                  let
                                    val hit1 = hitB orelse k = bound
                                    val (b1, c1) = visit (idx + 1, k :: cur, hit1, b, c)
                                  in
                                    if k = zeroI then tryVal (oneI, b1, c1)
                                    else
                                      let
                                        val (b2, c2) = visit (idx + 1, (IntInf.~ k) :: cur, hit1, b1, c1)
                                      in
                                        tryVal (IntInf.+ (k, oneI), b2, c2)
                                      end
                                  end
                            in
                              tryVal (zeroI, best, cnt)
                            end
                        val (best', cnt') = visit (0, [], bound = zeroI, bestOpt, goodCount)
                      in
                        case best' of
                          SOME (v, facs, nf) =>
                            if nf <= 1 orelse cnt' >= maxGood then (v, facs)
                            else searchAtBound (IntInf.+ (bound, oneI), best', cnt')
                        | NONE =>
                            searchAtBound (IntInf.+ (bound, oneI), NONE, 0)
                      end
                  in
                    searchAtBound (zeroI, NONE, 0)
                  end

                val (aTuple, uFacs) = findBestPoint ()
              in
                if List.length uFacs <= 1 then [normalizeSignInt f]
                else
                  let
                    (* Shift y_j = x_j - a_j so x_j = y_j + a_j *)
                    val shiftVars = Vector.fromList otherVars
                    val shiftReps = Vector.tabulate (numOther, fn i =>
                      add intCtx (var intCtx (subSpec, Vector.sub (otherArr, i)),
                                  const intCtx (subSpec, Vector.sub (aTuple, i))))
                    val unshiftReps = Vector.tabulate (numOther, fn i =>
                      sub intCtx (var intCtx (subSpec, Vector.sub (otherArr, i)),
                                  const intCtx (subSpec, Vector.sub (aTuple, i))))
                    val fShifted = substVec intCtx (f, shiftVars, shiftReps)
                    val uShifted = splitUnivar (fShifted, x0)
                    val lPoly = Vector.sub (uShifted, degX0)
                    val zeroPoint = Vector.tabulate (m, fn _ => zeroI)
                    val l0 = eval intCtx (lPoly, zeroPoint)

                    (* Monic reduction F(w, y) = L(y)^(d-1) * f(w / L(y), y) *)
                    val fMonicInt =
                      Vector.tabulate (degX0 + 1, fn k =>
                        if k = degX0 then const intCtx (subSpec, oneI)
                        else
                          let
                            val lPow = powMPoly intCtx (lPoly, degX0 - 1 - k)
                          in
                            mul intCtx (lPow, Vector.sub (uShifted, k))
                          end)

                    (* Make monic univariate factors U_i(w) = L(0)^(deg u_i) * u_i(w / L(0)) / lc(u_i) *)
                    val monicU0 =
                      List.map (fn (ui, _) =>
                        let
                          val dui = IntPoly.degree ui
                          val lcUi = IntPoly.lead ui
                          val scaleRat = Rational.make (oneI, lcUi)
                          val coeffs = Vector.tabulate (dui + 1, fn k =>
                            let
                              val c = IntPoly.coeff (ui, k)
                              val lPow =
                                let
                                  fun p (b, e, acc) = if e <= 0 then acc else p (b, e - 1, IntInf.* (acc, b))
                                in p (l0, dui - k, oneI) end
                            in
                              Rational.* (scaleRat, Rational.fromIntInf (IntInf.* (c, lPow)))
                            end)
                        in
                          RatPoly.fromCoeffs coeffs
                        end) uFacs

                    fun maxTotDegY (v : IntInf.int mpoly vector) : int =
                      Vector.foldl (fn (p, mx) =>
                        List.foldl (fn ((_, mn), m2) => Int.max (m2, monoDeg mn)) mx (#terms p)) 0 v

                    val dTrunc = maxTotDegY fMonicInt + 1

                    (* Convert IntInf.int mpoly to Rational.t mpoly *)
                    fun toRatMPoly (p : IntInf.int mpoly) : Rational.t mpoly =
                      {spec = subSpec,
                       terms = List.map (fn (c, mn) => (Rational.fromIntInf c, mn)) (#terms p)}

                    fun truncDeg (maxD : int) (p : Rational.t mpoly) : Rational.t mpoly =
                      {spec = subSpec,
                       terms = List.filter (fn (_, mn) => monoDeg mn < maxD) (#terms p)}

                    (* Polynomials in w over Q[y] / <y>^maxD as Rational.t mpoly vectors *)
                    fun wTrim (v : Rational.t mpoly vector) : Rational.t mpoly vector =
                      let
                        fun top i = if i < 0 then ~1
                          else if null (#terms (Vector.sub (v, i))) then top (i - 1)
                          else i
                        val t = top (Vector.length v - 1)
                      in
                        if t < 0 then Vector.fromList []
                        else if t = Vector.length v - 1 then v
                        else Vector.tabulate (t + 1, fn i => Vector.sub (v, i))
                      end

                    fun wAdd (maxD : int) (a, b) =
                      let val len = Int.max (Vector.length a, Vector.length b) in
                        wTrim (Vector.tabulate (len, fn i =>
                          truncDeg maxD (add ratCtx (
                            if i < Vector.length a then Vector.sub (a, i) else zero subSpec,
                            if i < Vector.length b then Vector.sub (b, i) else zero subSpec))))
                      end

                    fun wSub (maxD : int) (a, b) =
                      let val len = Int.max (Vector.length a, Vector.length b) in
                        wTrim (Vector.tabulate (len, fn i =>
                          truncDeg maxD (sub ratCtx (
                            if i < Vector.length a then Vector.sub (a, i) else zero subSpec,
                            if i < Vector.length b then Vector.sub (b, i) else zero subSpec))))
                      end

                    fun wMul (maxD : int) (a, b) =
                      let
                        val na = Vector.length a
                        val nb = Vector.length b
                      in
                        if na = 0 orelse nb = 0 then Vector.fromList []
                        else
                          let
                            val arr = Array.array (na + nb - 1, zero subSpec)
                            fun outer i =
                              if i >= na then ()
                              else
                                let
                                  val ai = Vector.sub (a, i)
                                  fun inner j =
                                    if j >= nb then ()
                                    else
                                      let
                                        val p = truncDeg maxD (mul ratCtx (ai, Vector.sub (b, j)))
                                      in
                                        Array.update (arr, i + j,
                                          truncDeg maxD (add ratCtx (Array.sub (arr, i + j), p)));
                                        inner (j + 1)
                                      end
                                in
                                  if null (#terms ai) then () else inner 0;
                                  outer (i + 1)
                                end
                          in
                            outer 0;
                            wTrim (Array.vector arr)
                          end
                      end

                    (* Division in w by MONIC polynomial b over Q[y] / <y>^maxD *)
                    fun wDivRemMonic (maxD : int) (a, b) =
                      let
                        val da = Vector.length a - 1
                        val db = Vector.length b - 1
                      in
                        if da < db then (Vector.fromList [], wAdd maxD (a, Vector.fromList []))
                        else
                          let
                            val rArr = Array.tabulate (da + 1, fn i => truncDeg maxD (Vector.sub (a, i)))
                            val qArr = Array.array (da - db + 1, zero subSpec)
                            fun step k =
                              if k < db then ()
                              else
                                let
                                  val ck = Array.sub (rArr, k)
                                in
                                  if null (#terms ck) then step (k - 1)
                                  else
                                    let
                                      val sh = k - db
                                      val () = Array.update (qArr, sh, ck)
                                      fun subL j =
                                        if j > db then ()
                                        else
                                          let
                                            val prod = truncDeg maxD (mul ratCtx (ck, Vector.sub (b, j)))
                                          in
                                            Array.update (rArr, sh + j,
                                              truncDeg maxD (sub ratCtx (Array.sub (rArr, sh + j), prod)));
                                            subL (j + 1)
                                          end
                                    in
                                      subL 0;
                                      step (k - 1)
                                    end
                                end
                          in
                            step da;
                            (wTrim (Array.vector qArr),
                             wTrim (Vector.tabulate (db, fn i => Array.sub (rArr, i))))
                          end
                      end

                    fun ratPolyToW (rp : RatPoly.t) =
                      Vector.map (fn q => const ratCtx (subSpec, q)) (RatPoly.toCoeffs rp)

                    fun wTrunc (maxD : int) (v) =
                      wTrim (Vector.map (truncDeg maxD) v)

                    (* Quadratic Hensel lift of monic G0 * H0 == F mod <y>^dTrunc *)
                    fun liftTwoIdeal (fTarget, g0Rat, h0Rat) =
                      let
                        val {u = s0Rat, v = t0Rat, ...} = RatPoly.gcdExt (g0Rat, h0Rat)
                        val oneW = Vector.fromList [const ratCtx (subSpec, Rational.one)]
                        fun step (g, h, s, t, curD) =
                          if curD >= dTrunc then (wTrunc dTrunc g, wTrunc dTrunc h)
                          else
                            let
                              val nextD = Int.min (dTrunc, curD * 2)
                              val fCur = wTrunc nextD fTarget
                              val e = wSub nextD (fCur, wMul nextD (g, h))
                              val (q, b) = wDivRemMonic nextD (wMul nextD (t, e), g)
                              val (_, a) = wDivRemMonic nextD (wAdd nextD (wMul nextD (s, e), wMul nextD (q, h)), h)
                              val g' = wAdd nextD (g, b)
                              val h' = wAdd nextD (h, a)
                            in
                              if nextD >= dTrunc then (g', h')
                              else
                                let
                                  val e2 = wSub nextD (wAdd nextD (wMul nextD (s, g'), wMul nextD (t, h')), oneW)
                                  val (q2, c) = wDivRemMonic nextD (wMul nextD (t, e2), g')
                                  val (_, ds) = wDivRemMonic nextD (wAdd nextD (wMul nextD (s, e2), wMul nextD (q2, h')), h')
                                in
                                  step (g', h', wSub nextD (s, ds), wSub nextD (t, c), nextD)
                                end
                            end
                      in
                        step (ratPolyToW g0Rat, ratPolyToW h0Rat, ratPolyToW s0Rat, ratPolyToW t0Rat, 1)
                      end

                    fun liftTreeIdeal (fTarget, uList) =
                      case uList of
                        [] => []
                      | [_] => [wTrunc dTrunc fTarget]
                      | _ =>
                          let
                            val k = List.length uList div 2
                            val left = List.take (uList, k)
                            val right = List.drop (uList, k)
                            val g0 = List.foldl RatPoly.mul RatPoly.one left
                            val h0 = List.foldl RatPoly.mul RatPoly.one right
                            val (gLifted, hLifted) = liftTwoIdeal (fTarget, g0, h0)
                          in
                            liftTreeIdeal (gLifted, left) @ liftTreeIdeal (hLifted, right)
                          end

                    val fMonicRat = Vector.map toRatMPoly fMonicInt
                    val liftedMonic = liftTreeIdeal (fMonicRat, monicU0)

                    (* Recombine subsets S of lifted monic factors *)
                    fun toIntMPolyOpt (v : Rational.t mpoly vector) : IntInf.int mpoly vector option =
                      let
                        fun chkPoly (rp : Rational.t mpoly) =
                          let
                            fun go ([], acc) = SOME {spec = subSpec, terms = List.rev acc}
                              | go ((q, mn) :: rest, acc) =
                                  if Rational.isInt q then go (rest, (Rational.num q, mn) :: acc)
                                  else NONE
                          in
                            go (#terms rp, [])
                          end
                        val nVec = Vector.length v
                        fun loop (i, acc) =
                          if i >= nVec then SOME (Vector.fromList (List.rev acc))
                          else
                            case chkPoly (Vector.sub (v, i)) of
                              NONE => NONE
                            | SOME ip => loop (i + 1, ip :: acc)
                      in
                        loop (0, [])
                      end

                    fun unmonicCandidate (gMonic : IntInf.int mpoly vector) : IntInf.int mpoly =
                      let
                        val dg = Vector.length gMonic - 1
                        val unshiftedVec =
                          Vector.tabulate (dg + 1, fn k =>
                            let
                              val c = Vector.sub (gMonic, k)
                              val lPow = powMPoly intCtx (lPoly, k)
                            in
                              mul intCtx (c, lPow)
                            end)
                        val contG = Vector.foldl (fn (p, g) => gcdIntMPoly (p, g)) (zero subSpec) unshiftedVec
                        val primVec = Vector.map (fn p => Option.valOf (exactDivIntMPoly (p, contG))) unshiftedVec
                        val gShifted = unsplitUnivar intCtx (subSpec, x0, primVec)
                      in
                        normalizeSignInt (substVec intCtx (gShifted, shiftVars, unshiftReps))
                      end

                    val maxTrials = #maxIters MathBudget.default
                    val trials = ref 0
                    fun recombine (curF : IntInf.int mpoly, remLifted : Rational.t mpoly vector list,
                                   acc : IntInf.int mpoly list) : IntInf.int mpoly list =
                      let
                        val r = List.length remLifted
                      in
                        if r <= 1 then normalizeSignInt curF :: acc
                        else
                          let
                            val lVec = Vector.fromList remLifted
                            val maxCard = r div 2
                            fun tryCard card =
                              if card > maxCard then NONE
                              else
                                let
                                  fun choose (startIdx, left, idxs) =
                                    if left = 0 then
                                      let
                                        val t = !trials + 1
                                        val () =
                                          if t > maxTrials then
                                            MathError.raiseError (MathError.Budget, "MPoly.factorIntMPoly",
                                              "subset recombination budget exceeded")
                                          else trials := t
                                        val oneW = Vector.fromList [const ratCtx (subSpec, Rational.one)]
                                        val prodW =
                                          List.foldl (fn (idx, pAcc) =>
                                            wMul dTrunc (pAcc, Vector.sub (lVec, idx))) oneW idxs
                                      in
                                        case toIntMPolyOpt prodW of
                                          NONE => NONE
                                        | SOME gMonic =>
                                            let
                                              val cand = unmonicCandidate gMonic
                                            in
                                              case exactDivIntMPoly (curF, cand) of
                                                SOME q => SOME (cand, q, idxs)
                                              | NONE => NONE
                                            end
                                      end
                                    else
                                      let
                                        fun iter i =
                                          if i > r - left then NONE
                                          else
                                            case choose (i + 1, left - 1, i :: idxs) of
                                              SOME res => SOME res
                                            | NONE => iter (i + 1)
                                      in
                                        iter startIdx
                                      end
                                in
                                  case choose (0, card, []) of
                                    SOME res => SOME res
                                  | NONE => tryCard (card + 1)
                                end
                          in
                            case tryCard 1 of
                              NONE => normalizeSignInt curF :: acc
                            | SOME (fac, quot, usedIdxs) =>
                                let
                                  fun isUsed i = List.exists (fn j => j = i) usedIdxs
                                  val nextRem =
                                    List.rev (#2 (List.foldl (fn (h, (i, l)) =>
                                      (i + 1, if isUsed i then l else h :: l)) (0, []) remLifted))
                                in
                                  recombine (normalizeSignInt quot, nextRem, fac :: acc)
                                end
                          end
                      end
                  in
                    recombine (f, liftedMonic, [])
                  end
              end
          end

        val bodyFacs = if null actVars then [] else factorActive pp
      in
        (signedC, mergeMultPairs (monoFacs @ bodyFacs))
      end
end
