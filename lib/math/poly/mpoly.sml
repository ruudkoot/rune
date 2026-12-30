(* Sparse multivariate polynomials over any `RingCtx`, simultaneous
   substitution, differential operators (`diffop`), exact division, Zippel
   sparse modular and EEZ multivariate GCD, subresultant PRS GCD and
   resultants/discriminants, and complete multivariate factorization over
   `Z`, `Q`, finite fields `F_q`, arbitrary `FieldCtx` domains, and algebraic
   extensions `Q(alpha)`.

   Implements: MPOLY_CTX *)

structure MPoly :> MPOLY_CTX =
struct
  type mono = int vector
  type ring_spec = {vars : string vector}
  type 'a mpoly = {spec : ring_spec, terms : ('a * mono) list}

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val twoI : IntInf.int = IntInf.fromInt 2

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

  fun equalMono (a : mono, b : mono) : bool =
    let
      val n = Vector.length a
      fun go i =
        if i >= n then true
        else Vector.sub (a, i) = Vector.sub (b, i) andalso go (i + 1)
    in
      n = Vector.length b andalso go 0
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

  fun scaleTerms (ctx : 'a RingCtx.ring_ctx) (c : 'a, ts : ('a * mono) list) : ('a * mono) list =
    if #isZero ctx c then []
    else if #equal ctx (c, #one ctx) then ts
    else
      let
        fun go ([], acc) = List.rev acc
          | go ((ci, mi) :: rest, acc) =
              let val p = #mul ctx (c, ci) in
                if #isZero ctx p then go (rest, acc)
                else go (rest, (p, mi) :: acc)
              end
      in
        go (ts, [])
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

  (* ---- Public constructors, inspection, and arithmetic ---- *)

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

  fun spec (p : 'a mpoly) : ring_spec = #spec p

  fun isZero (p : 'a mpoly) : bool = List.null (#terms p)

  fun totalDegree (p : 'a mpoly) : int =
    case #terms p of
      [] => ~1
    | (_, m) :: _ => monoDeg m

  fun degreeIn (p : 'a mpoly, varIdx : int) : int =
    let
      val n = Vector.length (#vars (#spec p))
    in
      if varIdx < 0 orelse varIdx >= n then
        MathError.raiseError (MathError.Domain, "MPoly.degreeIn", "variable index out of bounds")
      else
        List.foldl (fn ((_, m), mx) => Int.max (mx, Vector.sub (m, varIdx))) ~1 (#terms p)
    end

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

  fun equal (ctx : 'a RingCtx.ring_ctx) (a : 'a mpoly, b : 'a mpoly) : bool =
    let
      fun eqT ([], []) = true
        | eqT ((ca, ma) :: ta, (cb, mb) :: tb) =
            #equal ctx (ca, cb) andalso equalMono (ma, mb) andalso eqT (ta, tb)
        | eqT _ = false
    in
      equalSpec (#spec a, #spec b) andalso eqT (#terms a, #terms b)
    end

  fun compare (ctx : 'a RingCtx.ring_ctx) (a : 'a mpoly, b : 'a mpoly) : order =
    let
      fun cmpT ([], []) = EQUAL
        | cmpT ([], _) = LESS
        | cmpT (_, []) = GREATER
        | cmpT ((ca, ma) :: ta, (cb, mb) :: tb) =
            case compareGrevLex (ma, mb) of
              EQUAL =>
                (case #compare ctx (ca, cb) of
                   EQUAL => cmpT (ta, tb)
                 | ord => ord)
            | ord => ord
    in
      cmpT (#terms a, #terms b)
    end

  fun toString (ctx : 'a RingCtx.ring_ctx) (p : 'a mpoly) : string =
    let
      val vars = #vars (#spec p)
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
        let
          val cs = #toString ctx c
        in
          case fmtMono m of
            NONE => cs
          | SOME ms =>
              if #equal ctx (c, #one ctx) then ms
              else cs ^ "*" ^ ms
        end
    in
      case #terms p of
        [] => #toString ctx (#zero ctx)
      | ts => String.concatWith " + " (List.map fmtTerm ts)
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

  fun neg (ctx : 'a RingCtx.ring_ctx) (a : 'a mpoly) : 'a mpoly =
    {spec = #spec a, terms = negTerms ctx (#terms a)}

  fun scale (ctx : 'a RingCtx.ring_ctx) (c : 'a, a : 'a mpoly) : 'a mpoly =
    {spec = #spec a, terms = scaleTerms ctx (c, #terms a)}

  fun mul (ctx : 'a RingCtx.ring_ctx) (a : 'a mpoly, b : 'a mpoly) : 'a mpoly =
    let
      val () = requireSameSpec ("MPoly.mul", #spec a, #spec b)
    in
      {spec = #spec a, terms = mulTerms ctx (#terms a, #terms b)}
    end

  fun pow (ctx : 'a RingCtx.ring_ctx) (p : 'a mpoly, e : int) : 'a mpoly =
    if e < 0 then
      MathError.raiseError (MathError.Domain, "MPoly.pow", "negative exponent")
    else if e = 0 then const ctx (#spec p, #one ctx)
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

  fun deriv (ctx : 'a RingCtx.ring_ctx) (p : 'a mpoly, varIdx : int) : 'a mpoly =
    let
      val sp = #spec p
      val n = Vector.length (#vars sp)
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
          {spec = sp, terms = normalizeRawTerms ctx raw}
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

  fun substVec (ctx : 'a RingCtx.ring_ctx)
        (p : 'a mpoly, varIndices : int vector, replacements : 'a mpoly vector) : 'a mpoly =
    let
      val sp = #spec p
      val n = Vector.length (#vars sp)
      val k = Vector.length varIndices
    in
      if k <> Vector.length replacements then
        MathError.raiseError (MathError.DimensionMismatch, "MPoly.substVec",
          "varIndices and replacements must have the same length")
      else
        let
          val repArr = Array.tabulate (n, fn i => var ctx (sp, i))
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
                  (requireSameSpec ("MPoly.substVec", sp, #spec rep);
                   Array.update (seen, idx, true);
                   Array.update (repArr, idx, rep);
                   init (i + 1))
              end
          val () = init 0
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
                val oneP = const ctx (sp, #one ctx)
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
              go (0, const ctx (sp, c))
            end
        in
          List.foldl (fn (t, acc) => add ctx (acc, evalTerm t)) (zero sp) (#terms p)
        end
    end

  fun diffOp (ctx : 'a RingCtx.ring_ctx)
        {expr : 'a mpoly, derivs : 'a mpoly vector, order : int} : 'a mpoly =
    let
      val sp = #spec expr
      val n = Vector.length (#vars sp)
    in
      if order < 0 then
        MathError.raiseError (MathError.Domain, "MPoly.diffOp", "order must be >= 0")
      else if Vector.length derivs <> n then
        MathError.raiseError (MathError.DimensionMismatch, "MPoly.diffOp",
          "derivs length must match number of variables")
      else
        let
          val () = Vector.app (fn d => requireSameSpec ("MPoly.diffOp", sp, #spec d)) derivs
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
              loop (0, zero sp)
            end
          fun iter (k, cur) =
            if k <= 0 orelse null (#terms cur) then cur
            else iter (k - 1, applyOnce cur)
        in
          iter (order, expr)
        end
    end

  (* ---- Exact division over Z, FieldCtx, and IntegralDomainCtx ---- *)

  val intCtx : IntInf.int RingCtx.ring_ctx = RingCtx.intRingCtx
  val ratField : Rational.t RingCtx.field_ctx = RingCtx.ratFieldCtx
  val ratCtx : Rational.t RingCtx.ring_ctx = #ring ratField

  fun exactDivInt (a : IntInf.int mpoly, b : IntInf.int mpoly) : IntInf.int mpoly option =
    let
      val () = requireSameSpec ("MPoly.exactDivInt", #spec a, #spec b)
    in
      if null (#terms b) then NONE
      else if null (#terms a) then SOME (zero (#spec a))
      else
        let
          val sp = #spec a
          val (lcb, lmb) = hd (#terms b)
          val bTail = tl (#terms b)
          fun go (curTerms, revQ) =
            case curTerms of
              [] => SOME {spec = sp, terms = List.rev revQ}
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
    end

  fun exactDivField (fctx : 'a RingCtx.field_ctx) (a : 'a mpoly, b : 'a mpoly) : 'a mpoly option =
    let
      val () = requireSameSpec ("MPoly.exactDivField", #spec a, #spec b)
      val r = #ring fctx
    in
      if null (#terms b) then NONE
      else if null (#terms a) then SOME (zero (#spec a))
      else
        let
          val sp = #spec a
          val (lcb, lmb) = hd (#terms b)
          val invLcb = #inv fctx lcb
          val bTail = tl (#terms b)
          fun go (curTerms, revQ) =
            case curTerms of
              [] => SOME {spec = sp, terms = List.rev revQ}
            | (lca, lma) :: restA =>
                case monoDivOpt (lma, lmb) of
                  NONE => NONE
                | SOME qM =>
                    let
                      val qC = #mul r (lca, invLcb)
                      val subT = mulTermTerms r (qC, qM, bTail)
                      val nextA = subTerms r (restA, subT)
                    in
                      go (nextA, (qC, qM) :: revQ)
                    end
        in
          go (#terms a, [])
        end
    end

  fun exactDivDomain (dctx : 'a RingCtx.integral_domain_ctx) (a : 'a mpoly, b : 'a mpoly)
        : 'a mpoly option =
    let
      val () = requireSameSpec ("MPoly.exactDivDomain", #spec a, #spec b)
      val r = #ring dctx
    in
      if null (#terms b) then NONE
      else if null (#terms a) then SOME (zero (#spec a))
      else
        let
          val sp = #spec a
          val (lcb, lmb) = hd (#terms b)
          val bTail = tl (#terms b)
          fun go (curTerms, revQ) =
            case curTerms of
              [] => SOME {spec = sp, terms = List.rev revQ}
            | (lca, lma) :: restA =>
                case #exactDiv dctx (lca, lcb) of
                  NONE => NONE
                | SOME qC =>
                    case monoDivOpt (lma, lmb) of
                      NONE => NONE
                    | SOME qM =>
                        let
                          val subT = mulTermTerms r (qC, qM, bTail)
                          val nextA = subTerms r (restA, subT)
                        in
                          go (nextA, (qC, qM) :: revQ)
                        end
        in
          go (#terms a, [])
        end
    end

  (* ---- Univariate view and shared helpers ---- *)

  fun splitUnivar (p : 'a mpoly, varIdx : int) : ('a mpoly) vector =
    let
      val sp = #spec p
      val n = Vector.length (#vars sp)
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
            {spec = sp, terms = List.rev (Array.sub (buckets, i))})
        end
    end

  fun unsplitUnivar (ctx : 'a RingCtx.ring_ctx) (sp : ring_spec, varIdx : int, coeffs : 'a mpoly vector)
        : 'a mpoly =
    let
      val n = Vector.length (#vars sp)
      val terms =
        Vector.foldli (fn (deg, poly, acc) =>
          List.foldl (fn ((c, m), a2) =>
            let
              val m' = Vector.tabulate (n, fn i => if i = varIdx then deg else Vector.sub (m, i))
            in
              (c, m') :: a2
            end) acc (#terms poly)) [] coeffs
    in
      {spec = sp, terms = normalizeRawTerms ctx terms}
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

  fun toSingleVarPoly (ctx : 'a RingCtx.ring_ctx) (p : 'a mpoly, varIdx : int) : 'a PolyCtx.poly =
    let
      val maxD = List.foldl (fn ((_, m), mx) => Int.max (mx, Vector.sub (m, varIdx))) ~1 (#terms p)
    in
      if maxD < 0 then Vector.fromList []
      else
        let
          val arr = Array.array (maxD + 1, #zero ctx)
          val () = List.app (fn (c, m) =>
            Array.update (arr, Vector.sub (m, varIdx), c)) (#terms p)
        in
          PolyCtx.normalize ctx (Array.vector arr)
        end
    end

  fun fromSingleVarPoly (ctx : 'a RingCtx.ring_ctx) (sp : ring_spec, varIdx : int, up : 'a PolyCtx.poly)
        : 'a mpoly =
    let
      val n = Vector.length (#vars sp)
      val d = Vector.length up - 1
      fun collect (i, acc) =
        if i > d then acc
        else
          let val ci = Vector.sub (up, i) in
            if #isZero ctx ci then collect (i + 1, acc)
            else
              let val m = Vector.tabulate (n, fn j => if j = varIdx then i else 0) in
                collect (i + 1, (ci, m) :: acc)
              end
          end
    in
      {spec = sp, terms = collect (0, [])}
    end

  fun makeMonicField (fctx : 'a RingCtx.field_ctx) (p : 'a mpoly) : 'a mpoly =
    case #terms p of
      [] => p
    | (lc, _) :: _ =>
        let val r = #ring fctx in
          if #equal r (lc, #one r) then p
          else scale r (#inv fctx lc, p)
        end

  fun gcdInf (a : IntInf.int, b : IntInf.int) : IntInf.int =
    let
      fun go (x0, y0) = if y0 = zeroI then x0 else go (y0, IntInf.rem (x0, y0))
    in
      go (IntInf.abs a, IntInf.abs b)
    end

  fun extGcdInf (a : IntInf.int, b : IntInf.int) : IntInf.int * IntInf.int * IntInf.int =
    let
      fun go (r0, r1, s0, s1, t0, t1) =
        if r1 = zeroI then (r0, s0, t0)
        else
          let val (q, r2) = IntInf.quotRem (r0, r1) in
            go (r1, r2, s1, IntInf.- (s0, IntInf.* (q, s1)),
                t1, IntInf.- (t0, IntInf.* (q, t1)))
          end
      val (g, u0, v0) = go (IntInf.abs a, IntInf.abs b, oneI, zeroI, zeroI, oneI)
      val u = if IntInf.< (a, zeroI) then IntInf.~ u0 else u0
      val v = if IntInf.< (b, zeroI) then IntInf.~ v0 else v0
    in
      (g, u, v)
    end

  fun lcmInf (a : IntInf.int, b : IntInf.int) : IntInf.int =
    if a = zeroI orelse b = zeroI then zeroI
    else IntInf.abs (IntInf.* (IntInf.quot (a, gcdInf (a, b)), b))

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

  fun fromSingleVarIntPoly (sp : ring_spec, varIdx : int, ip : IntPoly.t) : IntInf.int mpoly =
    let
      val n = Vector.length (#vars sp)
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
      {spec = sp, terms = collect (0, [])}
    end

  (* ---- Subresultant PRS multivariate GCD over FieldCtx and Z ---- *)

  fun trimU (v : 'a mpoly vector) : 'a mpoly vector =
    let
      fun top i =
        if i < 0 then ~1
        else if null (#terms (Vector.sub (v, i))) then top (i - 1)
        else i
      val t = top (Vector.length v - 1)
    in
      if t < 0 then Vector.fromList []
      else if t = Vector.length v - 1 then v
      else Vector.tabulate (t + 1, fn i => Vector.sub (v, i))
    end

  fun degU (v : 'a mpoly vector) : int = Vector.length v - 1

  fun leadU (v : 'a mpoly vector) : 'a mpoly = Vector.sub (v, degU v)

  fun subU (r : 'a RingCtx.ring_ctx) (sp : ring_spec, x : 'a mpoly vector, y : 'a mpoly vector)
        : 'a mpoly vector =
    let
      val len = Int.max (Vector.length x, Vector.length y)
    in
      trimU (Vector.tabulate (len, fn i =>
        sub r (if i < Vector.length x then Vector.sub (x, i) else zero sp,
               if i < Vector.length y then Vector.sub (y, i) else zero sp)))
    end

  fun scaleU (r : 'a RingCtx.ring_ctx) (s : 'a mpoly, x : 'a mpoly vector) : 'a mpoly vector =
    trimU (Vector.map (fn p => mul r (s, p)) x)

  fun pseudoRemU (r : 'a RingCtx.ring_ctx) (sp : ring_spec, a : 'a mpoly vector, b : 'a mpoly vector)
        : 'a mpoly vector =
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
                    val curScaled = scaleU r (lcb, cur)
                  in
                    if dc < k then step (k - 1, curScaled)
                    else
                      let
                        val lcc = Vector.sub (cur, k)
                        val sh = k - db
                        val bShifted = Vector.tabulate (k + 1, fn i =>
                          if i < sh then zero sp else Vector.sub (b, i - sh))
                      in
                        step (k - 1, subU r (sp, curScaled, scaleU r (lcc, bShifted)))
                      end
                  end
              end
        in
          step (da, a)
        end
    end

  fun gcdField (fctx : 'a RingCtx.field_ctx) (a0 : 'a mpoly, b0 : 'a mpoly) : 'a mpoly =
    let
      val () = requireSameSpec ("MPoly.gcdField", #spec a0, #spec b0)
      val r = #ring fctx
      val sp = #spec a0
    in
      if null (#terms a0) then makeMonicField fctx b0
      else if null (#terms b0) then makeMonicField fctx a0
      else
        let
          val va = activeVarIndices a0
          val vb = activeVarIndices b0
        in
          if null va orelse null vb then const r (sp, #one r)
          else if List.length va = 1 andalso va = vb then
            let
              val v = hd va
              val ug = PolyCtx.gcd fctx (toSingleVarPoly r (a0, v), toSingleVarPoly r (b0, v))
            in
              makeMonicField fctx (fromSingleVarPoly r (sp, v, ug))
            end
          else
            let
              val commonVars = List.filter (fn v => List.exists (fn u => u = v) vb) va
            in
              case commonVars of
                [] => const r (sp, #one r)
              | mainV :: _ =>
                  let
                    val ua = splitUnivar (a0, mainV)
                    val ub = splitUnivar (b0, mainV)
                    fun vecGcd v = Vector.foldl (fn (p, g) => gcdField fctx (p, g)) (zero sp) v
                    val contA = vecGcd ua
                    val contB = vecGcd ub
                    val contG = gcdField fctx (contA, contB)
                    fun divVec (v, d) =
                      Vector.map (fn p => Option.valOf (exactDivField fctx (p, d))) v
                    val ppa = divVec (ua, contA)
                    val ppb = divVec (ub, contB)
                    fun primPartU v =
                      let val c = vecGcd v in divVec (v, c) end
                    val (uInit, vInit) =
                      if degU ppa >= degU ppb then (ppa, ppb) else (ppb, ppa)
                    fun prs (u, v, g, h) =
                      if degU v < 0 then primPartU u
                      else if degU v = 0 then Vector.fromList [const r (sp, #one r)]
                      else
                        let
                          val delta = degU u - degU v
                          val rem = pseudoRemU r (sp, u, v)
                        in
                          if degU rem < 0 then primPartU v
                          else
                            let
                              val denom = mul r (g, pow r (h, delta))
                              val rNext = divVec (rem, denom)
                              val gNext = leadU v
                              val hNext =
                                if delta = 0 then h
                                else if delta = 1 then gNext
                                else Option.valOf (exactDivField fctx (pow r (gNext, delta), pow r (h, delta - 1)))
                            in
                              prs (v, rNext, gNext, hNext)
                            end
                        end
                    val primGcdU = prs (uInit, vInit, const r (sp, #one r), const r (sp, #one r))
                    val resU = scaleU r (contG, primGcdU)
                  in
                    makeMonicField fctx (unsplitUnivar r (sp, mainV, resU))
                  end
            end
        end
    end

  fun subresultantGcdIntMPoly (a0 : IntInf.int mpoly, b0 : IntInf.int mpoly) : IntInf.int mpoly =
    let
      val sp = #spec a0
    in
      if null (#terms a0) then normalizeSignInt b0
      else if null (#terms b0) then normalizeSignInt a0
      else
        let
          val ca = contentIntMPoly a0
          val cb = contentIntMPoly b0
          val cg = gcdInf (ca, cb)
          val pa = {spec = sp, terms = List.map (fn (c, m) => (IntInf.quot (c, ca), m)) (#terms a0)}
          val pb = {spec = sp, terms = List.map (fn (c, m) => (IntInf.quot (c, cb), m)) (#terms b0)}
          val va = activeVarIndices pa
          val vb = activeVarIndices pb
        in
          if null va orelse null vb then const intCtx (sp, cg)
          else if List.length va = 1 andalso va = vb then
            let
              val v = hd va
              val ig = IntPoly.gcd (toSingleVarIntPoly (pa, v), toSingleVarIntPoly (pb, v))
            in
              scaleIntMPoly (cg, fromSingleVarIntPoly (sp, v, ig))
            end
          else
            let
              val commonVars = List.filter (fn v => List.exists (fn u => u = v) vb) va
            in
              case commonVars of
                [] => const intCtx (sp, cg)
              | mainV :: _ =>
                  let
                    val ua = splitUnivar (pa, mainV)
                    val ub = splitUnivar (pb, mainV)
                    fun vecGcd v =
                      Vector.foldl (fn (p, g) => subresultantGcdIntMPoly (p, g)) (zero sp) v
                    val contA = vecGcd ua
                    val contB = vecGcd ub
                    val contG = subresultantGcdIntMPoly (contA, contB)
                    fun divVec (v, d) =
                      Vector.map (fn p => Option.valOf (exactDivInt (p, d))) v
                    val ppa = divVec (ua, contA)
                    val ppb = divVec (ub, contB)
                    fun primPartU v =
                      let val c = vecGcd v in divVec (v, c) end
                    val (uInit, vInit) =
                      if degU ppa >= degU ppb then (ppa, ppb) else (ppb, ppa)
                    fun prs (u, v, g, h) =
                      if degU v < 0 then primPartU u
                      else if degU v = 0 then Vector.fromList [const intCtx (sp, oneI)]
                      else
                        let
                          val delta = degU u - degU v
                          val rem = pseudoRemU intCtx (sp, u, v)
                        in
                          if degU rem < 0 then primPartU v
                          else
                            let
                              val denom = mul intCtx (g, pow intCtx (h, delta))
                              val rNext = divVec (rem, denom)
                              val gNext = leadU v
                              val hNext =
                                if delta = 0 then h
                                else if delta = 1 then gNext
                                else Option.valOf (exactDivInt (pow intCtx (gNext, delta), pow intCtx (h, delta - 1)))
                            in
                              prs (v, rNext, gNext, hNext)
                            end
                        end
                    val primGcdU = prs (uInit, vInit, const intCtx (sp, oneI), const intCtx (sp, oneI))
                    val resU = scaleU intCtx (contG, primGcdU)
                  in
                    normalizeSignInt (scaleIntMPoly (cg, unsplitUnivar intCtx (sp, mainV, resU)))
                  end
            end
        end
    end

  (* ---- Zippel sparse modular GCD over Z[x_1, ..., x_n] ---- *)

  fun makeFpFieldCtx (p : IntInf.int) : IntInf.int RingCtx.field_ctx =
    let
      fun invP a =
        let val a0 = IntInf.mod (a, p) in
          if a0 = zeroI then
            MathError.raiseError (MathError.DivByZero, "MPoly.Fp.inv", "division by zero mod p")
          else
            let val (_, u, _) = extGcdInf (a0, p) in IntInf.mod (u, p) end
        end
      val rCtx : IntInf.int RingCtx.ring_ctx = {
        name = "F_" ^ IntInf.toString p,
        isCommutative = true,
        characteristic = p,
        zero = zeroI,
        one = oneI,
        isZero = fn x => x = zeroI,
        equal = fn (a, b) => a = b,
        compare = IntInf.compare,
        toString = IntInf.toString,
        add = fn (a, b) =>
          let val s = IntInf.+ (a, b) in if IntInf.>= (s, p) then IntInf.- (s, p) else s end,
        sub = fn (a, b) =>
          let val d = IntInf.- (a, b) in if IntInf.< (d, zeroI) then IntInf.+ (d, p) else d end,
        neg = fn a => if a = zeroI then zeroI else IntInf.- (p, a),
        mul = fn (a, b) => IntInf.mod (IntInf.* (a, b), p),
        fromInt = fn n => IntInf.mod (n, p),
        invOpt = fn a => if a = zeroI then NONE else SOME (invP a)
      }
    in
      {
        ring = rCtx,
        inv = invP,
        divF = fn (a, b) => IntInf.mod (IntInf.* (a, invP b), p),
        fromRational = fn q =>
          let val d = IntInf.mod (Rational.den q, p) in
            if d = zeroI then
              MathError.raiseError (MathError.DivByZero, "MPoly.Fp.fromRational", "zero denom mod p")
            else IntInf.mod (IntInf.* (Rational.num q, invP d), p)
          end
      }
    end

  (* Exact O(t^2) Zippel transposed Vandermonde solver:
     solves sum_{i=0}^{t-1} c_i * alpha_i^s = b_s for s = 1..t (alpha_i pairwise distinct nonzero). *)
  fun solveTransposedVandermonde (fctx : 'a RingCtx.field_ctx)
        (alphas : 'a vector, rhs : 'a vector) : 'a vector option =
    let
      val r = #ring fctx
      val t = Vector.length alphas
    in
      if t = 0 then SOME (Vector.fromList [])
      else if t = 1 then
        let val a0 = Vector.sub (alphas, 0) in
          if #isZero r a0 then NONE
          else SOME (Vector.fromList [#divF fctx (Vector.sub (rhs, 0), a0)])
        end
      else
        let
          (* Master polynomial M(z) = prod (z - alpha_i) of degree t *)
          val master = PolyCtx.fromRoots r (List.tabulate (t, fn i => Vector.sub (alphas, i)))
          val dMaster = PolyCtx.deriv r master
          (* Synthetic division of M(z) by (z - a) -> coefficients q_0..q_{t-1} *)
          fun synDiv (a : 'a) : 'a vector =
            let
              val arr = Array.array (t, #zero r)
              fun loop (k, carry) =
                if k < 0 then ()
                else
                  let
                    val qk = #add r (Vector.sub (master, k + 1), #mul r (carry, a))
                  in
                    Array.update (arr, k, qk);
                    loop (k - 1, qk)
                  end
            in
              loop (t - 1, #zero r);
              Array.vector arr
            end
          fun solveOne i =
            let
              val ai = Vector.sub (alphas, i)
              val dm = PolyCtx.eval r (dMaster, ai)
              val denom = #mul r (ai, dm)
            in
              if #isZero r denom then NONE
              else
                let
                  val qi = synDiv ai
                  fun dot (k, acc) =
                    if k >= t then acc
                    else dot (k + 1, #add r (acc, #mul r (Vector.sub (qi, k), Vector.sub (rhs, k))))
                in
                  SOME (#divF fctx (dot (0, #zero r), denom))
                end
            end
          fun collect (i, acc) =
            if i >= t then SOME (Vector.fromList (List.rev acc))
            else
              case solveOne i of
                NONE => NONE
              | SOME ci => collect (i + 1, ci :: acc)
        in
          collect (0, [])
        end
    end

  fun zippelGcdOverField (fctx : 'a RingCtx.field_ctx)
        (drawElem : IntInf.int -> 'a * IntInf.int)
        (sp : ring_spec, mainV : int, otherVars : int vector,
         a : 'a mpoly, b : 'a mpoly, gamma : 'a mpoly) : 'a mpoly option =
    let
      val r = #ring fctx
      val n = Vector.length (#vars sp)
      val m = Vector.length otherVars
      val uA = splitUnivar (a, mainV)
      val uB = splitUnivar (b, mainV)
      val lcA = Vector.sub (uA, Vector.length uA - 1)
      val lcB = Vector.sub (uB, Vector.length uB - 1)
      val degBounds =
        Vector.tabulate (m, fn k =>
          let val vk = Vector.sub (otherVars, k) in
            Int.min (degreeIn (a, vk), degreeIn (b, vk)) + Int.max (0, degreeIn (gamma, vk))
          end)

      fun evalUnivarAt (uVec : 'a mpoly vector, pt : 'a vector) : 'a PolyCtx.poly =
        PolyCtx.normalize r (Vector.map (fn c => eval r (c, pt)) uVec)

      fun evalGcdScaled (pt : 'a vector) : 'a PolyCtx.poly option =
        let
          val gVal = eval r (gamma, pt)
          val laVal = eval r (lcA, pt)
          val lbVal = eval r (lcB, pt)
        in
          if #isZero r gVal orelse #isZero r laVal orelse #isZero r lbVal then NONE
          else
            let
              val pa = evalUnivarAt (uA, pt)
              val pb = evalUnivarAt (uB, pt)
              val g = PolyCtx.gcd fctx (pa, pb)
            in
              SOME (PolyCtx.normalize r (Vector.map (fn c => #mul r (c, gVal)) g))
            end
        end

      fun buildPoint (vals : 'a vector) : 'a vector =
        let
          val arr = Array.array (n, #zero r)
          val () = Vector.appi (fn (i, v) => Array.update (arr, Vector.sub (otherVars, i), v)) vals
        in
          Array.vector arr
        end

      fun findBasePoint (tries, seed) =
        if tries <= 0 then NONE
        else
          let
            fun drawVec (i, s, acc) =
              if i >= m then (Vector.fromList (List.rev acc), s)
              else
                let val (v, s1) = drawElem s in
                  if #isZero r v then drawVec (i, s1, acc)
                  else drawVec (i + 1, s1, v :: acc)
                end
            val (rVec, sNext) = drawVec (0, seed, [])
            val pt = buildPoint rVec
          in
            case evalGcdScaled pt of
              NONE => findBasePoint (tries - 1, sNext)
            | SOME h0 => SOME (rVec, h0, sNext)
          end

      (* Evaluate monomial restricted to otherVars[0..k-1] at uVec[0..k-1] *)
      fun evalSubMono (k : int, mn : mono, uVec : 'a vector) : 'a =
        let
          fun go (i, acc) =
            if i >= k then acc
            else
              let val e = Vector.sub (mn, Vector.sub (otherVars, i)) in
                if e = 0 then go (i + 1, acc)
                else go (i + 1, #mul r (acc, RingCtx.pow r (Vector.sub (uVec, i), IntInf.fromInt e)))
              end
        in
          go (0, #one r)
        end

      fun allDistinctNonzero (vals : 'a vector) : bool =
        let
          val len = Vector.length vals
          fun ok i =
            if i >= len then true
            else
              let val vi = Vector.sub (vals, i) in
                if #isZero r vi then false
                else
                  let
                    fun cmp j =
                      if j >= len then true
                      else not (#equal r (vi, Vector.sub (vals, j))) andalso cmp (j + 1)
                  in
                    cmp (i + 1) andalso ok (i + 1)
                  end
              end
        in
          ok 0
        end

      fun liftFromBase (rVec : 'a vector, h0 : 'a PolyCtx.poly, seed0 : IntInf.int)
            : 'a mpoly option =
        let
          val d0 = PolyCtx.degree h0
        in
          if d0 = 0 then SOME (const r (sp, #one r))
          else
            let
              (* Represent G_k as vector of length d0 + 1 of mpolys in otherVars[0..k-1] *)
              val g0 : 'a mpoly vector =
                Vector.tabulate (d0 + 1, fn e =>
                  if e < Vector.length h0 then const r (sp, Vector.sub (h0, e)) else zero sp)

              fun liftVar (k : int, curG : 'a mpoly vector, seed : IntInf.int) : 'a mpoly option =
                if k >= m then
                  let
                    val cand = unsplitUnivar r (sp, mainV, curG)
                  in
                    case exactDivField fctx (mul r (gamma, a), cand) of
                      NONE => NONE
                    | SOME _ =>
                        (case exactDivField fctx (mul r (gamma, b), cand) of
                           NONE => NONE
                         | SOME _ => SOME cand)
                  end
                else
                  let
                    val dk = Vector.sub (degBounds, k)
                    val vk = Vector.sub (otherVars, k)
                    val skeletons : mono vector vector =
                      Vector.map (fn p => Vector.fromList (List.map #2 (#terms p))) curG
                    val maxT =
                      Vector.foldl (fn (sk, mx) => Int.max (mx, Vector.length sk)) 0 skeletons
                    val v0 = Vector.sub (rVec, k)

                    fun drawDistinctVs (need, curVs, tries, s) =
                      if need <= 0 then SOME (Vector.fromList (List.rev curVs), s)
                      else if tries <= 0 then NONE
                      else
                        let val (v, s1) = drawElem s in
                          if #isZero r v orelse List.exists (fn u => #equal r (u, v)) curVs then
                            drawDistinctVs (need, curVs, tries - 1, s1)
                          else
                            drawDistinctVs (need - 1, v :: curVs, tries, s1)
                        end

                    (* Sample slice coefficients at y_k = vj for all (e, skIdx) *)
                    fun sampleSlice (vj : 'a, s0 : IntInf.int)
                          : ('a vector vector * IntInf.int) option =
                      if k = 0 then
                        let
                          val ptVals = Vector.tabulate (m, fn i =>
                            if i = 0 then vj else Vector.sub (rVec, i))
                        in
                          case evalGcdScaled (buildPoint ptVals) of
                            NONE => NONE
                          | SOME h =>
                              if PolyCtx.degree h <> d0 then NONE
                              else
                                SOME (Vector.tabulate (d0 + 1, fn e =>
                                  let val sk = Vector.sub (skeletons, e) in
                                    if Vector.length sk = 0 then Vector.fromList []
                                    else Vector.fromList [if e < Vector.length h then Vector.sub (h, e) else #zero r]
                                  end), s0)
                        end
                      else
                        (* Pick anchor u in (K \ {0})^k so all skeleton monomials evaluate distinctly *)
                        let
                          fun findAnchor (tries, s) =
                            if tries <= 0 then NONE
                            else
                              let
                                fun drawU (i, sC, acc) =
                                  if i >= k then (Vector.fromList (List.rev acc), sC)
                                  else
                                    let val (x, sN) = drawElem sC in
                                      if #isZero r x then drawU (i, sN, acc)
                                      else drawU (i + 1, sN, x :: acc)
                                    end
                                val (uVec, s1) = drawU (0, s, [])
                                val alphaTable = Vector.map (fn sk =>
                                  Vector.map (fn mn => evalSubMono (k, mn, uVec)) sk) skeletons
                                val allOk = Vector.foldl (fn (av, ok) =>
                                  ok andalso allDistinctNonzero av) true alphaTable
                              in
                                if allOk then SOME (uVec, alphaTable, s1)
                                else findAnchor (tries - 1, s1)
                              end
                        in
                          case findAnchor (16, s0) of
                            NONE => NONE
                          | SOME (uVec, alphaTable, s1) =>
                              let
                                (* Evaluate at (u^1, ..., u^maxT, vj, r_{>k}) *)
                                fun evalPowers (sIdx, curPow, acc) =
                                  if sIdx > maxT then SOME (Vector.fromList (List.rev acc))
                                  else
                                    let
                                      val nextPow =
                                        if sIdx = 1 then uVec
                                        else Vector.tabulate (k, fn i =>
                                          #mul r (Vector.sub (curPow, i), Vector.sub (uVec, i)))
                                      val ptVals = Vector.tabulate (m, fn i =>
                                        if i < k then Vector.sub (nextPow, i)
                                        else if i = k then vj
                                        else Vector.sub (rVec, i))
                                    in
                                      case evalGcdScaled (buildPoint ptVals) of
                                        NONE => NONE
                                      | SOME h =>
                                          if PolyCtx.degree h <> d0 then NONE
                                          else evalPowers (sIdx + 1, nextPow, h :: acc)
                                    end
                              in
                                case evalPowers (1, uVec, []) of
                                  NONE => NONE
                                | SOME hPowVec =>
                                    let
                                      fun solveAllE (e, acc) =
                                        if e > d0 then SOME (Vector.fromList (List.rev acc), s1)
                                        else
                                          let
                                            val av = Vector.sub (alphaTable, e)
                                            val len = Vector.length av
                                          in
                                            if len = 0 then solveAllE (e + 1, Vector.fromList [] :: acc)
                                            else
                                              let
                                                val rhs = Vector.tabulate (len, fn sIdx =>
                                                  let val h = Vector.sub (hPowVec, sIdx) in
                                                    if e < Vector.length h then Vector.sub (h, e) else #zero r
                                                  end)
                                              in
                                                case solveTransposedVandermonde fctx (av, rhs) of
                                                  NONE => NONE
                                                | SOME sol => solveAllE (e + 1, sol :: acc)
                                              end
                                          end
                                    in
                                      solveAllE (0, [])
                                    end
                              end
                        end

                    (* Slice 0 at y_k = v0 comes directly from curG *)
                    val slice0 : 'a vector vector =
                      Vector.map (fn p => Vector.fromList (List.map #1 (#terms p))) curG

                    fun collectSlices (need, usedVs, slicesAcc, tries, s) =
                      if need <= 0 then
                        SOME (Vector.fromList (List.rev usedVs), Vector.fromList (List.rev slicesAcc), s)
                      else if tries <= 0 then NONE
                      else
                        let val (v, s1) = drawElem s in
                          if #isZero r v orelse List.exists (fn u => #equal r (u, v)) usedVs then
                            collectSlices (need, usedVs, slicesAcc, tries - 1, s1)
                          else
                            case sampleSlice (v, s1) of
                              NONE => collectSlices (need, usedVs, slicesAcc, tries - 1, s1)
                            | SOME (sl, s2) =>
                                collectSlices (need - 1, v :: usedVs, sl :: slicesAcc, tries, s2)
                        end
                  in
                    case collectSlices (dk, [v0], [slice0], 4 * dk + 16, seed) of
                      NONE => NONE
                    | SOME (vNodes, slices, sNext) =>
                        let
                          val numSlices = Vector.length vNodes
                          val nextG =
                            Vector.tabulate (d0 + 1, fn e =>
                              let
                                val sk = Vector.sub (skeletons, e)
                                val skLen = Vector.length sk
                                fun buildTerms (idx, acc) =
                                  if idx >= skLen then acc
                                  else
                                    let
                                      val baseMono = Vector.sub (sk, idx)
                                      val ys = Vector.tabulate (numSlices, fn j =>
                                        Vector.sub (Vector.sub (Vector.sub (slices, j), e), idx))
                                      val polyYk = PolyCtx.interpolate fctx (vNodes, ys)
                                      val dYk = Vector.length polyYk - 1
                                      fun addDegs (deg, a2) =
                                        if deg > dYk then a2
                                        else
                                          let val c = Vector.sub (polyYk, deg) in
                                            if #isZero r c then addDegs (deg + 1, a2)
                                            else
                                              let
                                                val mn' = Vector.tabulate (n, fn i =>
                                                  if i = vk then deg else Vector.sub (baseMono, i))
                                              in
                                                addDegs (deg + 1, (c, mn') :: a2)
                                              end
                                          end
                                    in
                                      buildTerms (idx + 1, addDegs (0, acc))
                                    end
                              in
                                {spec = sp, terms = normalizeRawTerms r (buildTerms (0, []))}
                              end)
                        in
                          liftVar (k + 1, nextG, sNext)
                        end
                  end
            in
              liftVar (0, g0, seed0)
            end
        end
    in
      case findBasePoint (24, IntInf.fromInt 987654321) of
        NONE => NONE
      | SOME (rVec, h0, s1) => liftFromBase (rVec, h0, s1)
    end

  fun gcdInt (a0 : IntInf.int mpoly, b0 : IntInf.int mpoly) : IntInf.int mpoly =
    let
      val () = requireSameSpec ("MPoly.gcdInt", #spec a0, #spec b0)
      val sp = #spec a0
    in
      if null (#terms a0) then normalizeSignInt b0
      else if null (#terms b0) then normalizeSignInt a0
      else
        let
          val ca = contentIntMPoly a0
          val cb = contentIntMPoly b0
          val cg = gcdInf (ca, cb)
          val pa0 = {spec = sp, terms = List.map (fn (c, m) => (IntInf.quot (c, ca), m)) (#terms a0)}
          val pb0 = {spec = sp, terms = List.map (fn (c, m) => (IntInf.quot (c, cb), m)) (#terms b0)}
          val n = Vector.length (#vars sp)
          fun minMonoOf (p : IntInf.int mpoly) : int vector =
            case #terms p of
              [] => zeroMono n
            | (_, m0) :: rest =>
                Vector.tabulate (n, fn i =>
                  List.foldl (fn ((_, m), mn) => Int.min (mn, Vector.sub (m, i)))
                    (Vector.sub (m0, i)) rest)
          val ma = minMonoOf pa0
          val mb = minMonoOf pb0
          val mg = Vector.tabulate (n, fn i => Int.min (Vector.sub (ma, i), Vector.sub (mb, i)))
          fun stripMono (p : IntInf.int mpoly, mn : mono) : IntInf.int mpoly =
            {spec = sp,
             terms = List.map (fn (c, m) =>
               (c, Vector.tabulate (n, fn i => Vector.sub (m, i) - Vector.sub (mn, i)))) (#terms p)}
          val pa = stripMono (pa0, mg)
          val pb = stripMono (pb0, mg)
          fun restoreScale (g : IntInf.int mpoly) : IntInf.int mpoly =
            let
              val g1 = {spec = sp, terms = List.map (fn (c, m) => (IntInf.* (cg, c), monoMul (m, mg))) (#terms g)}
            in
              normalizeSignInt g1
            end
          val va = activeVarIndices pa
          val vb = activeVarIndices pb
          val commonVars = List.filter (fn v => List.exists (fn u => u = v) vb) va
        in
          if null commonVars then restoreScale (const intCtx (sp, oneI))
          else if List.length va = 1 andalso va = vb then
            let
              val v = hd va
              val ig = IntPoly.gcd (toSingleVarIntPoly (pa, v), toSingleVarIntPoly (pb, v))
            in
              restoreScale (fromSingleVarIntPoly (sp, v, ig))
            end
          else
            let
              (* Pick main variable from commonVars with smallest max degree *)
              val mainV =
                List.foldl (fn (v, best) =>
                  let
                    val dv = Int.min (degreeIn (pa, v), degreeIn (pb, v))
                    val db = Int.min (degreeIn (pa, best), degreeIn (pb, best))
                  in
                    if dv < db then v else best
                  end) (hd commonVars) (tl commonVars)
              val uA = splitUnivar (pa, mainV)
              val uB = splitUnivar (pb, mainV)
              fun vecGcd v = Vector.foldl (fn (p, g) => gcdInt (p, g)) (zero sp) v
              val contA = vecGcd uA
              val contB = vecGcd uB
              val contG = gcdInt (contA, contB)
              val ppa = Option.valOf (exactDivInt (pa, contA))
              val ppb = Option.valOf (exactDivInt (pb, contB))
              val remVars = List.filter (fn v => v <> mainV) (activeVarIndices (add intCtx (ppa, ppb)))
            in
              if null remVars then
                let
                  val ig = IntPoly.gcd (toSingleVarIntPoly (ppa, mainV), toSingleVarIntPoly (ppb, mainV))
                in
                  restoreScale (mul intCtx (contG, fromSingleVarIntPoly (sp, mainV, ig)))
                end
              else
                let
                  val uPA = splitUnivar (ppa, mainV)
                  val uPB = splitUnivar (ppb, mainV)
                  val lcA = Vector.sub (uPA, Vector.length uPA - 1)
                  val lcB = Vector.sub (uPB, Vector.length uPB - 1)
                  val gamma = gcdInt (lcA, lcB)
                  val otherVec = Vector.fromList remVars
                  val lcAGrev = #1 (hd (#terms ppa))
                  val lcBGrev = #1 (hd (#terms ppb))
                  val lcGGrev = #1 (hd (#terms gamma))

                  fun modMPoly (p : IntInf.int, f : IntInf.int mpoly) : IntInf.int mpoly =
                    let
                      val fpR = #ring (makeFpFieldCtx p)
                      val raw = List.map (fn (c, m) => (IntInf.mod (c, p), m)) (#terms f)
                    in
                      {spec = sp, terms = normalizeRawTerms fpR raw}
                    end

                  val prngMod = IntInf.<< (oneI, 0w62)
                  val prngMul = IntInf.fromLarge 6364136223846793005
                  val prngInc = IntInf.fromLarge 1442695040888963407

                  fun crtCombine (m1 : IntInf.int, p1 : IntInf.int mpoly,
                                  p2 : IntInf.int, g2 : IntInf.int mpoly)
                        : IntInf.int * IntInf.int mpoly =
                    let
                      val mNew = IntInf.* (m1, p2)
                      val (_, invM1, _) = extGcdInf (IntInf.mod (m1, p2), p2)
                      val invM1Pos = IntInf.mod (invM1, p2)
                      fun merge ([], [], acc) = List.rev acc
                        | merge ((c1, mn1) :: r1, [], acc) =
                            let
                              val k = IntInf.mod (IntInf.* (IntInf.~ c1, invM1Pos), p2)
                              val c = IntInf.mod (IntInf.+ (c1, IntInf.* (m1, k)), mNew)
                            in
                              if c = zeroI then merge (r1, [], acc)
                              else merge (r1, [], (c, mn1) :: acc)
                            end
                        | merge ([], (c2, mn2) :: r2, acc) =
                            let
                              val k = IntInf.mod (IntInf.* (c2, invM1Pos), p2)
                              val c = IntInf.mod (IntInf.* (m1, k), mNew)
                            in
                              if c = zeroI then merge ([], r2, acc)
                              else merge ([], r2, (c, mn2) :: acc)
                            end
                        | merge ((a as (c1, mn1)) :: r1, (b as (c2, mn2)) :: r2, acc) =
                            case compareGrevLex (mn1, mn2) of
                              GREATER =>
                                let
                                  val k = IntInf.mod (IntInf.* (IntInf.~ c1, invM1Pos), p2)
                                  val c = IntInf.mod (IntInf.+ (c1, IntInf.* (m1, k)), mNew)
                                in
                                  if c = zeroI then merge (r1, b :: r2, acc)
                                  else merge (r1, b :: r2, (c, mn1) :: acc)
                                end
                            | LESS =>
                                let
                                  val k = IntInf.mod (IntInf.* (c2, invM1Pos), p2)
                                  val c = IntInf.mod (IntInf.* (m1, k), mNew)
                                in
                                  if c = zeroI then merge (a :: r1, r2, acc)
                                  else merge (a :: r1, r2, (c, mn2) :: acc)
                                end
                            | EQUAL =>
                                let
                                  val k = IntInf.mod (IntInf.* (IntInf.- (c2, c1), invM1Pos), p2)
                                  val c = IntInf.mod (IntInf.+ (c1, IntInf.* (m1, k)), mNew)
                                in
                                  if c = zeroI then merge (r1, r2, acc)
                                  else merge (r1, r2, (c, mn1) :: acc)
                                end
                    in
                      (mNew, {spec = sp, terms = merge (#terms p1, #terms g2, [])})
                    end

                  fun centerLiftMPoly (mMod : IntInf.int, f : IntInf.int mpoly) : IntInf.int mpoly =
                    let
                      val half = IntInf.~>> (mMod, 0w1)
                      val ts =
                        List.map (fn (c, mn) =>
                          let val c0 = IntInf.mod (c, mMod) in
                            (if IntInf.> (c0, half) then IntInf.- (c0, mMod) else c0, mn)
                          end) (#terms f)
                    in
                      {spec = sp, terms = normalizeRawTerms intCtx ts}
                    end

                  fun tryVerifyCandidate (candScaled : IntInf.int mpoly) : IntInf.int mpoly option =
                    if null (#terms candScaled) then NONE
                    else
                      let
                        val cInt = contentIntMPoly candScaled
                        val primInt =
                          normalizeSignInt {spec = sp, terms = List.map (fn (c, m) => (IntInf.quot (c, cInt), m)) (#terms candScaled)}
                      in
                        case exactDivInt (mul intCtx (gamma, ppa), primInt) of
                          NONE => NONE
                        | SOME _ =>
                            (case exactDivInt (mul intCtx (gamma, ppb), primInt) of
                               NONE => NONE
                             | SOME _ =>
                                 let
                                   val uCand = splitUnivar (primInt, mainV)
                                   val yCont = vecGcd uCand
                                   val primG = normalizeSignInt (Option.valOf (exactDivInt (primInt, yCont)))
                                 in
                                   case exactDivInt (ppa, primG) of
                                     NONE => NONE
                                   | SOME _ =>
                                       (case exactDivInt (ppb, primG) of
                                          NONE => NONE
                                        | SOME _ => SOME primG)
                                 end)
                      end

                  val startPrime = IntInf.fromInt 1073741827
                  val maxPrimes = 32
                  fun crtLoop (pSeed, primesUsed, crtModOpt, curDegOpt, prevLiftOpt) =
                    if primesUsed >= maxPrimes then
                      subresultantGcdIntMPoly (ppa, ppb)
                    else
                      let
                        val p = Prime.nextPrime pSeed
                        val nextSeed = IntInf.+ (p, twoI)
                      in
                        if IntInf.rem (lcAGrev, p) = zeroI
                           orelse IntInf.rem (lcBGrev, p) = zeroI
                           orelse IntInf.rem (lcGGrev, p) = zeroI
                        then crtLoop (nextSeed, primesUsed, crtModOpt, curDegOpt, prevLiftOpt)
                        else
                          let
                            val fpCtx = makeFpFieldCtx p
                            fun drawFp s =
                              let val s1 = IntInf.mod (IntInf.+ (IntInf.* (s, prngMul), prngInc), prngMod) in
                                (IntInf.mod (s1, p), s1)
                              end
                            val ap = modMPoly (p, ppa)
                            val bp = modMPoly (p, ppb)
                            val gp = modMPoly (p, gamma)
                          in
                            case zippelGcdOverField fpCtx drawFp (sp, mainV, otherVec, ap, bp, gp) of
                              NONE => crtLoop (nextSeed, primesUsed + 1, crtModOpt, curDegOpt, prevLiftOpt)
                            | SOME gMod =>
                                let
                                  val degP = degreeIn (gMod, mainV)
                                in
                                  if degP <= 0 then const intCtx (sp, oneI)
                                  else
                                    case curDegOpt of
                                      SOME dCur =>
                                        if degP > dCur then
                                          (* Unlucky prime *)
                                          crtLoop (nextSeed, primesUsed + 1, crtModOpt, curDegOpt, prevLiftOpt)
                                        else if degP < dCur then
                                          (* Previous primes were unlucky; restart *)
                                          let val cand = centerLiftMPoly (p, gMod) in
                                            case tryVerifyCandidate cand of
                                              SOME exactG => exactG
                                            | NONE => crtLoop (nextSeed, primesUsed + 1, SOME (p, gMod), SOME degP, SOME cand)
                                          end
                                        else
                                          let
                                            val (m1, p1) = Option.valOf crtModOpt
                                            val (mNew, pNew) = crtCombine (m1, p1, p, gMod)
                                            val cand = centerLiftMPoly (mNew, pNew)
                                            val stabilized =
                                              case prevLiftOpt of
                                                SOME prev => equal intCtx (prev, cand)
                                              | NONE => false
                                          in
                                            if stabilized then
                                              case tryVerifyCandidate cand of
                                                SOME exactG => exactG
                                              | NONE => crtLoop (nextSeed, primesUsed + 1, SOME (mNew, pNew), SOME degP, SOME cand)
                                            else
                                              crtLoop (nextSeed, primesUsed + 1, SOME (mNew, pNew), SOME degP, SOME cand)
                                          end
                                    | NONE =>
                                        let val cand = centerLiftMPoly (p, gMod) in
                                          case tryVerifyCandidate cand of
                                            SOME exactG => exactG
                                          | NONE => crtLoop (nextSeed, primesUsed + 1, SOME (p, gMod), SOME degP, SOME cand)
                                        end
                                end
                          end
                      end
                  val primG = crtLoop (startPrime, 0, NONE, NONE, NONE)
                in
                  restoreScale (mul intCtx (contG, primG))
                end
            end
        end
    end

  fun clearDenomRatMPoly (p : Rational.t mpoly) : IntInf.int mpoly * IntInf.int =
    let
      val sp = #spec p
      val denLcm = List.foldl (fn ((q, _), acc) => lcmInf (Rational.den q, acc)) oneI (#terms p)
      val intTerms =
        List.map (fn (q, m) =>
          (IntInf.* (Rational.num q, IntInf.quot (denLcm, Rational.den q)), m)) (#terms p)
    in
      ({spec = sp, terms = intTerms}, denLcm)
    end

  fun intToRatMPoly (p : IntInf.int mpoly) : Rational.t mpoly =
    {spec = #spec p, terms = List.map (fn (c, m) => (Rational.fromIntInf c, m)) (#terms p)}

  fun gcdRat (a : Rational.t mpoly, b : Rational.t mpoly) : Rational.t mpoly =
    let
      val () = requireSameSpec ("MPoly.gcdRat", #spec a, #spec b)
    in
      if null (#terms a) then makeMonicField ratField b
      else if null (#terms b) then makeMonicField ratField a
      else
        let
          val (ia, _) = clearDenomRatMPoly a
          val (ib, _) = clearDenomRatMPoly b
          val ig = gcdInt (ia, ib)
        in
          makeMonicField ratField (intToRatMPoly ig)
        end
    end

  (* ---- Generalized Monic Ideal-Adic Multivariate Hensel Lifting over FieldCtx ---- *)

  fun liftIdealPairField (fctx : 'a RingCtx.field_ctx)
        (sp : ring_spec, dTrunc : int,
         fTarget : 'a mpoly vector, g0Uni : 'a PolyCtx.poly, h0Uni : 'a PolyCtx.poly)
        : 'a mpoly vector * 'a mpoly vector =
    let
      val r = #ring fctx
      fun truncDeg (maxD : int) (p : 'a mpoly) : 'a mpoly =
        {spec = sp, terms = List.filter (fn (_, mn) => monoDeg mn < maxD) (#terms p)}
      fun wTrim (v : 'a mpoly vector) : 'a mpoly vector = trimU v
      fun wTrunc (maxD : int) (v : 'a mpoly vector) : 'a mpoly vector =
        wTrim (Vector.map (truncDeg maxD) v)
      fun wAdd (maxD : int) (a, b) =
        let val len = Int.max (Vector.length a, Vector.length b) in
          wTrim (Vector.tabulate (len, fn i =>
            truncDeg maxD (add r (
              if i < Vector.length a then Vector.sub (a, i) else zero sp,
              if i < Vector.length b then Vector.sub (b, i) else zero sp))))
        end
      fun wSub (maxD : int) (a, b) =
        let val len = Int.max (Vector.length a, Vector.length b) in
          wTrim (Vector.tabulate (len, fn i =>
            truncDeg maxD (sub r (
              if i < Vector.length a then Vector.sub (a, i) else zero sp,
              if i < Vector.length b then Vector.sub (b, i) else zero sp))))
        end
      fun wMul (maxD : int) (a, b) =
        let
          val na = Vector.length a
          val nb = Vector.length b
        in
          if na = 0 orelse nb = 0 then Vector.fromList []
          else
            let
              val arr = Array.array (na + nb - 1, zero sp)
              fun outer i =
                if i >= na then ()
                else
                  let
                    val ai = Vector.sub (a, i)
                    fun inner j =
                      if j >= nb then ()
                      else
                        let val prod = truncDeg maxD (mul r (ai, Vector.sub (b, j))) in
                          Array.update (arr, i + j,
                            truncDeg maxD (add r (Array.sub (arr, i + j), prod)));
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
      fun wDivRemMonic (maxD : int) (a, b) =
        let
          val da = Vector.length a - 1
          val db = Vector.length b - 1
        in
          if da < db then (Vector.fromList [], wAdd maxD (a, Vector.fromList []))
          else
            let
              val rArr = Array.tabulate (da + 1, fn i => truncDeg maxD (Vector.sub (a, i)))
              val qArr = Array.array (da - db + 1, zero sp)
              fun step k =
                if k < db then ()
                else
                  let val ck = Array.sub (rArr, k) in
                    if null (#terms ck) then step (k - 1)
                    else
                      let
                        val sh = k - db
                        val () = Array.update (qArr, sh, ck)
                        fun subL j =
                          if j > db then ()
                          else
                            let val prod = truncDeg maxD (mul r (ck, Vector.sub (b, j))) in
                              Array.update (rArr, sh + j,
                                truncDeg maxD (sub r (Array.sub (rArr, sh + j), prod)));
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
      fun uniToW (up : 'a PolyCtx.poly) : 'a mpoly vector =
        Vector.map (fn c => const r (sp, c)) up
      val {u = s0, v = t0, ...} = PolyCtx.gcdExt fctx (g0Uni, h0Uni)
      val oneW = Vector.fromList [const r (sp, #one r)]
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
      step (uniToW g0Uni, uniToW h0Uni, uniToW s0, uniToW t0, 1)
    end

  (* ---- EEZ-GCD + subresultant PRS over finite fields F_q ---- *)

  fun makeFiniteFieldDrawer (ffctx : 'a RingCtx.finite_field_ctx)
        : IntInf.int -> 'a * IntInf.int =
    let
      val r = #ring (#field ffctx)
      val pChar = #prime ffctx
      val nExt = #degree ffctx
      val gGen = #primRoot ffctx
      val gBasis = Vector.tabulate (nExt, fn i => RingCtx.pow r (gGen, IntInf.fromInt i))
      val prngMod = IntInf.<< (oneI, 0w62)
      val prngMul = IntInf.fromLarge 6364136223846793005
      val prngInc = IntInf.fromLarge 1442695040888963407
      fun draw s0 =
        if nExt = 1 then
          let val s1 = IntInf.mod (IntInf.+ (IntInf.* (s0, prngMul), prngInc), prngMod) in
            (#fromInt r (IntInf.mod (s1, pChar)), s1)
          end
        else
          let
            fun loop (i, s, acc) =
              if i >= nExt then (acc, s)
              else
                let
                  val s1 = IntInf.mod (IntInf.+ (IntInf.* (s, prngMul), prngInc), prngMod)
                  val ci = #fromInt r (IntInf.mod (s1, pChar))
                  val term = #mul r (ci, Vector.sub (gBasis, i))
                in
                  loop (i + 1, s1, #add r (acc, term))
                end
          in
            loop (0, s0, #zero r)
          end
    in
      draw
    end

  fun gcdFiniteField (ffctx : 'a RingCtx.finite_field_ctx) (a0 : 'a mpoly, b0 : 'a mpoly) : 'a mpoly =
    let
      val () = requireSameSpec ("MPoly.gcdFiniteField", #spec a0, #spec b0)
      val fctx = #field ffctx
      val r = #ring fctx
      val sp = #spec a0
    in
      if null (#terms a0) then makeMonicField fctx b0
      else if null (#terms b0) then makeMonicField fctx a0
      else
        let
          val va = activeVarIndices a0
          val vb = activeVarIndices b0
          val commonVars = List.filter (fn v => List.exists (fn u => u = v) vb) va
        in
          if null commonVars then const r (sp, #one r)
          else if List.length va = 1 andalso va = vb then
            let
              val v = hd va
              val ug = PolyCtx.gcd fctx (toSingleVarPoly r (a0, v), toSingleVarPoly r (b0, v))
            in
              makeMonicField fctx (fromSingleVarPoly r (sp, v, ug))
            end
          else if IntInf.< (#order ffctx, IntInf.fromInt 11) then
            (* Very small fields F_2..F_9: subresultant PRS is exact and avoids sparse point exhaustion *)
            gcdField fctx (a0, b0)
          else
            let
              val mainV = hd commonVars
              val uA = splitUnivar (a0, mainV)
              val uB = splitUnivar (b0, mainV)
              fun vecGcd v = Vector.foldl (fn (p, g) => gcdFiniteField ffctx (p, g)) (zero sp) v
              val contA = vecGcd uA
              val contB = vecGcd uB
              val contG = gcdFiniteField ffctx (contA, contB)
              val ppa = Option.valOf (exactDivField fctx (a0, contA))
              val ppb = Option.valOf (exactDivField fctx (b0, contB))
              val remVars = List.filter (fn v => v <> mainV) (activeVarIndices (add r (ppa, ppb)))
            in
              if null remVars then
                let
                  val ug = PolyCtx.gcd fctx (toSingleVarPoly r (ppa, mainV), toSingleVarPoly r (ppb, mainV))
                in
                  makeMonicField fctx (mul r (contG, fromSingleVarPoly r (sp, mainV, ug)))
                end
              else
                let
                  (* Try EEZ-GCD via lucky evaluation + monic ideal-adic Hensel lifting *)
                  val uPA = splitUnivar (ppa, mainV)
                  val uPB = splitUnivar (ppb, mainV)
                  val lcA = Vector.sub (uPA, Vector.length uPA - 1)
                  val lcB = Vector.sub (uPB, Vector.length uPB - 1)
                  val otherVec = Vector.fromList remVars
                  val m = Vector.length otherVec
                  val n = Vector.length (#vars sp)
                  val drawer = makeFiniteFieldDrawer ffctx

                  fun tryEez (tries, seed) =
                    if tries <= 0 then NONE
                    else
                      let
                        fun drawVec (i, s, acc) =
                          if i >= m then (Vector.fromList (List.rev acc), s)
                          else
                            let val (v, s1) = drawer s in drawVec (i + 1, s1, v :: acc) end
                        val (alpha, s1) = drawVec (0, seed, [])
                        val ptArr = Array.array (n, #zero r)
                        val () = Vector.appi (fn (i, v) =>
                          Array.update (ptArr, Vector.sub (otherVec, i), v)) alpha
                        val pt = Array.vector ptArr
                        val laVal = eval r (lcA, pt)
                        val lbVal = eval r (lcB, pt)
                      in
                        if #isZero r laVal orelse #isZero r lbVal then tryEez (tries - 1, s1)
                        else
                          let
                            val ea = PolyCtx.normalize r (Vector.map (fn c => eval r (c, pt)) uPA)
                            val eb = PolyCtx.normalize r (Vector.map (fn c => eval r (c, pt)) uPB)
                            val g0 = PolyCtx.gcd fctx (ea, eb)
                          in
                            if PolyCtx.degree g0 = 0 then SOME (const r (sp, #one r))
                            else
                              let
                                val aBar0 = Option.valOf (PolyCtx.exactDiv fctx (ea, g0))
                                val bBar0 = Option.valOf (PolyCtx.exactDiv fctx (eb, g0))
                                val targetOpt =
                                  if PolyCtx.degree (PolyCtx.gcd fctx (g0, aBar0)) = 0 then
                                    SOME (ppa, uPA, lcA, aBar0, laVal)
                                  else if PolyCtx.degree (PolyCtx.gcd fctx (g0, bBar0)) = 0 then
                                    SOME (ppb, uPB, lcB, bBar0, lbVal)
                                  else NONE
                              in
                                case targetOpt of
                                  NONE => tryEez (tries - 1, s1)
                                | SOME (tPoly, uT, lPoly, coFac0, l0) =>
                                    let
                                      val degT = Vector.length uT - 1
                                      val shiftReps = Vector.tabulate (m, fn i =>
                                        add r (var r (sp, Vector.sub (otherVec, i)),
                                               const r (sp, Vector.sub (alpha, i))))
                                      val unshiftReps = Vector.tabulate (m, fn i =>
                                        sub r (var r (sp, Vector.sub (otherVec, i)),
                                               const r (sp, Vector.sub (alpha, i))))
                                      val tShifted = substVec r (tPoly, otherVec, shiftReps)
                                      val uShifted = splitUnivar (tShifted, mainV)
                                      val lShifted = Vector.sub (uShifted, degT)
                                      val fMonic =
                                        Vector.tabulate (degT + 1, fn k =>
                                          if k = degT then const r (sp, #one r)
                                          else mul r (pow r (lShifted, degT - 1 - k), Vector.sub (uShifted, k)))
                                      fun makeMonicScaled (up : 'a PolyCtx.poly) : 'a PolyCtx.poly =
                                        let
                                          val du = PolyCtx.degree up
                                          val invLc = #inv fctx (Vector.sub (up, du))
                                        in
                                          PolyCtx.normalize r (Vector.tabulate (du + 1, fn k =>
                                            #mul r (invLc,
                                              #mul r (Vector.sub (up, k),
                                                RingCtx.pow r (l0, IntInf.fromInt (du - k))))))
                                        end
                                      val g0M = makeMonicScaled g0
                                      val coM = makeMonicScaled coFac0
                                      val maxDY =
                                        Vector.foldl (fn (p, mx) =>
                                          List.foldl (fn ((_, mn), m2) => Int.max (m2, monoDeg mn)) mx (#terms p)) 0 fMonic
                                      val (gLifted, _) = liftIdealPairField fctx (sp, maxDY + 1, fMonic, g0M, coM)
                                      val dg = Vector.length gLifted - 1
                                      val unscaledVec =
                                        Vector.tabulate (dg + 1, fn k =>
                                          mul r (Vector.sub (gLifted, k), pow r (lShifted, k)))
                                      val gCont = vecGcd unscaledVec
                                      val gPrimVec = Vector.map (fn p => Option.valOf (exactDivField fctx (p, gCont))) unscaledVec
                                      val gShifted = unsplitUnivar r (sp, mainV, gPrimVec)
                                      val gCand = makeMonicField fctx (substVec r (gShifted, otherVec, unshiftReps))
                                    in
                                      case exactDivField fctx (ppa, gCand) of
                                        NONE => tryEez (tries - 1, s1)
                                      | SOME _ =>
                                          (case exactDivField fctx (ppb, gCand) of
                                             NONE => tryEez (tries - 1, s1)
                                           | SOME _ => SOME gCand)
                                    end
                              end
                          end
                      end
                  val primG =
                    case tryEez (12, IntInf.fromInt 246813579) of
                      SOME g => g
                    | NONE => gcdField fctx (ppa, ppb)
                in
                  makeMonicField fctx (mul r (contG, primG))
                end
            end
        end
    end

  (* ---- Multivariate Resultant and Discriminant (Collins Subresultant PRS) ---- *)

  fun resultantCore (r : 'a RingCtx.ring_ctx)
        (exactDivFn : 'a mpoly * 'a mpoly -> 'a mpoly option)
        (sp : ring_spec, a0 : 'a mpoly, b0 : 'a mpoly, varIdx : int) : 'a mpoly =
    let
      val uA0 = splitUnivar (a0, varIdx)
      val uB0 = splitUnivar (b0, varIdx)
      val da0 = degU uA0
      val db0 = degU uB0
    in
      if da0 < 0 orelse db0 < 0 then zero sp
      else if da0 = 0 andalso db0 = 0 then const r (sp, #one r)
      else if da0 = 0 then pow r (Vector.sub (uA0, 0), db0)
      else if db0 = 0 then pow r (Vector.sub (uB0, 0), da0)
      else
        let
          fun divVec (v, d) = Vector.map (fn p => Option.valOf (exactDivFn (p, d))) v
          val (uInit, vInit, initSign) =
            if da0 >= db0 then (uA0, uB0, 1)
            else (uB0, uA0, if (da0 * db0) mod 2 = 1 then ~1 else 1)
          fun loop (u, v, g, h, s) =
            let
              val du = degU u
              val dv = degU v
            in
              if dv < 0 then zero sp
              else if dv = 0 then
                let
                  val b0Const = Vector.sub (v, 0)
                  val resMag =
                    if du = 1 then b0Const
                    else Option.valOf (exactDivFn (pow r (b0Const, du), pow r (h, du - 1)))
                in
                  if s < 0 then neg r resMag else resMag
                end
              else
                let
                  val delta = du - dv
                  val sNext = if (du * dv) mod 2 = 1 then ~s else s
                  val rem = pseudoRemU r (sp, u, v)
                in
                  if degU rem < 0 then zero sp
                  else
                    let
                      val denom = mul r (g, pow r (h, delta))
                      val vNext = divVec (rem, denom)
                      val gNext = leadU v
                      val hNext =
                        if delta = 0 then h
                        else if delta = 1 then gNext
                        else Option.valOf (exactDivFn (pow r (gNext, delta), pow r (h, delta - 1)))
                    in
                      loop (v, vNext, gNext, hNext, sNext)
                    end
                end
            end
        in
          loop (uInit, vInit, const r (sp, #one r), const r (sp, #one r), initSign)
        end
    end

  fun resultantInt (a : IntInf.int mpoly, b : IntInf.int mpoly, varIdx : int) : IntInf.int mpoly =
    let
      val () = requireSameSpec ("MPoly.resultantInt", #spec a, #spec b)
      val sp = #spec a
      val n = Vector.length (#vars sp)
    in
      if varIdx < 0 orelse varIdx >= n then
        MathError.raiseError (MathError.Domain, "MPoly.resultantInt", "variable index out of bounds")
      else
        resultantCore intCtx exactDivInt (sp, a, b, varIdx)
    end

  fun resultantField (fctx : 'a RingCtx.field_ctx) (a : 'a mpoly, b : 'a mpoly, varIdx : int) : 'a mpoly =
    let
      val () = requireSameSpec ("MPoly.resultantField", #spec a, #spec b)
      val sp = #spec a
      val n = Vector.length (#vars sp)
    in
      if varIdx < 0 orelse varIdx >= n then
        MathError.raiseError (MathError.Domain, "MPoly.resultantField", "variable index out of bounds")
      else
        resultantCore (#ring fctx) (exactDivField fctx) (sp, a, b, varIdx)
    end

  fun discriminantCore (r : 'a RingCtx.ring_ctx)
        (exactDivFn : 'a mpoly * 'a mpoly -> 'a mpoly option)
        (p : 'a mpoly, varIdx : int) : 'a mpoly =
    let
      val sp = #spec p
      val uP = splitUnivar (p, varIdx)
      val d = degU uP
    in
      if d <= 0 then zero sp
      else if d = 1 then const r (sp, #one r)
      else
        let
          val dp = deriv r (p, varIdx)
        in
          if null (#terms dp) then zero sp
          else
            let
              val lcP = Vector.sub (uP, d)
              val res = resultantCore r exactDivFn (sp, p, dp, varIdx)
              val resS = if ((d * (d - 1)) div 2) mod 2 = 1 then neg r res else res
              val k = degreeIn (dp, varIdx)
              val expDiff = d - 2 - k
            in
              if expDiff = ~1 then Option.valOf (exactDivFn (resS, lcP))
              else if expDiff = 0 then resS
              else mul r (resS, pow r (lcP, expDiff))
            end
        end
    end

  fun discriminantInt (p : IntInf.int mpoly, varIdx : int) : IntInf.int mpoly =
    let
      val n = Vector.length (#vars (#spec p))
    in
      if varIdx < 0 orelse varIdx >= n then
        MathError.raiseError (MathError.Domain, "MPoly.discriminantInt", "variable index out of bounds")
      else
        discriminantCore intCtx exactDivInt (p, varIdx)
    end

  fun discriminantField (fctx : 'a RingCtx.field_ctx) (p : 'a mpoly, varIdx : int) : 'a mpoly =
    let
      val n = Vector.length (#vars (#spec p))
    in
      if varIdx < 0 orelse varIdx >= n then
        MathError.raiseError (MathError.Domain, "MPoly.discriminantField", "variable index out of bounds")
      else
        discriminantCore (#ring fctx) (exactDivField fctx) (p, varIdx)
    end

  (* ---- Multivariate integer polynomial factorization over Z[x_1, ..., x_n] ---- *)

  fun factorIntMPoly (p0 : IntInf.int mpoly) : IntInf.int * (IntInf.int mpoly * int) list =
    if null (#terms p0) then
      MathError.raiseError (MathError.Domain, "MPoly.factorIntMPoly", "cannot factor zero polynomial")
    else
      let
        val sp = #spec p0
        val n = Vector.length (#vars sp)
        val c0 = contentIntMPoly p0
        val signedC =
          case #terms p0 of
            (lc, _) :: _ => if IntInf.< (lc, zeroI) then IntInf.~ c0 else c0
          | [] => c0
        val pp0 =
          {spec = sp,
           terms = List.map (fn (c, m) => (IntInf.quot (c, signedC), m)) (#terms p0)}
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
                  if e > 0 then collect (i - 1, (var intCtx (sp, i), e) :: acc)
                  else collect (i - 1, acc)
                end
          in
            collect (n - 1, [])
          end
        val pp =
          {spec = sp,
           terms = List.map (fn (c, m) =>
             (c, Vector.tabulate (n, fn i => Vector.sub (m, i) - Vector.sub (minExps, i)))) (#terms pp0)}
        val actVars = activeVarIndices pp

        fun cmpMPoly (a : IntInf.int mpoly, b : IntInf.int mpoly) : order =
          compare intCtx (a, b)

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
                val (_, facs) = PolyUniFactorInternal.factorIntPoly ip
              in
                List.map (fn (g, mult) => (fromSingleVarIntPoly (sp, v, g), mult)) facs
              end
            else
              let
                val m = List.length vs
                val subSpec : ring_spec = {vars = Vector.tabulate (m, fn i => "v" ^ Int.toString i)}
                val vArr = Vector.fromList vs
                fun toSub (p : IntInf.int mpoly) : IntInf.int mpoly =
                  {spec = subSpec,
                   terms = normalizeRawTerms intCtx (List.map (fn (c, mn) =>
                     (c, Vector.tabulate (m, fn i => Vector.sub (mn, Vector.sub (vArr, i))))) (#terms p))}
                fun fromSub (p : IntInf.int mpoly) : IntInf.int mpoly =
                  {spec = sp,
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
                val (_, facs) = PolyUniFactorInternal.factorIntPoly (toSingleVarIntPoly (f0, v))
              in
                List.map (fn (g, mult) => (fromSingleVarIntPoly (subSpec, v, g), mult)) facs
              end
            else
              let
                val x0 = hd vs
                val uF = splitUnivar (f0, x0)
                val cont0 = Vector.foldl (fn (p, g) => gcdInt (p, g)) (zero subSpec) uF
                val contFacs =
                  if null (activeVarIndices cont0) then []
                  else factorSub (subSpec, normalizeSignInt cont0)
                val ppF = Option.valOf (exactDivInt (f0, cont0))
                val dPp = deriv intCtx (ppF, x0)
                val g0 = gcdInt (ppF, dPp)
                val w0 = Option.valOf (exactDivInt (ppF, g0))
                fun sqfLoop (curW, curC, mult, acc) =
                  if null (activeVarIndices curW) then List.rev acc
                  else
                    let
                      val y = gcdInt (curW, curC)
                      val z = normalizeSignInt (Option.valOf (exactDivInt (curW, y)))
                      val nextC = Option.valOf (exactDivInt (curC, y))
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
                val (_, facs) = PolyUniFactorInternal.factorIntPoly (toSingleVarIntPoly (f, x0))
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
                                      val (_, facs) = PolyUniFactorInternal.factorIntPoly ip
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

                    val fMonicInt =
                      Vector.tabulate (degX0 + 1, fn k =>
                        if k = degX0 then const intCtx (subSpec, oneI)
                        else mul intCtx (pow intCtx (lPoly, degX0 - 1 - k), Vector.sub (uShifted, k)))

                    val monicU0 : Rational.t PolyCtx.poly list =
                      List.map (fn (ui, _) =>
                        let
                          val dui = IntPoly.degree ui
                          val lcUi = IntPoly.lead ui
                          val scaleRat = Rational.make (oneI, lcUi)
                          val coeffs = Vector.tabulate (dui + 1, fn k =>
                            let
                              val c = IntPoly.coeff (ui, k)
                              val lPow =
                                let fun p (b, e, acc) = if e <= 0 then acc else p (b, e - 1, IntInf.* (acc, b))
                                in p (l0, dui - k, oneI) end
                            in
                              Rational.* (scaleRat, Rational.fromIntInf (IntInf.* (c, lPow)))
                            end)
                        in
                          PolyCtx.normalize ratCtx coeffs
                        end) uFacs

                    val dTrunc =
                      Vector.foldl (fn (p, mx) =>
                        List.foldl (fn ((_, mn), m2) => Int.max (m2, monoDeg mn)) mx (#terms p)) 0 fMonicInt + 1

                    fun truncDegRat (maxD : int) (p : Rational.t mpoly) : Rational.t mpoly =
                      {spec = subSpec, terms = List.filter (fn (_, mn) => monoDeg mn < maxD) (#terms p)}

                    fun wMulRat (a, b) =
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
                                      let val prod = truncDegRat dTrunc (mul ratCtx (ai, Vector.sub (b, j))) in
                                        Array.update (arr, i + j,
                                          truncDegRat dTrunc (add ratCtx (Array.sub (arr, i + j), prod)));
                                        inner (j + 1)
                                      end
                                in
                                  if null (#terms ai) then () else inner 0;
                                  outer (i + 1)
                                end
                          in
                            outer 0;
                            trimU (Array.vector arr)
                          end
                      end

                    fun liftTree (fTarget, uList) =
                      case uList of
                        [] => []
                      | [_] => [trimU (Vector.map (truncDegRat dTrunc) fTarget)]
                      | _ =>
                          let
                            val k = List.length uList div 2
                            val left = List.take (uList, k)
                            val right = List.drop (uList, k)
                            val oneP = Vector.fromList [Rational.one]
                            val g0 = List.foldl (fn (u, acc) => PolyCtx.mul ratCtx (acc, u)) oneP left
                            val h0 = List.foldl (fn (u, acc) => PolyCtx.mul ratCtx (acc, u)) oneP right
                            val (gL, hL) = liftIdealPairField ratField (subSpec, dTrunc, fTarget, g0, h0)
                          in
                            liftTree (gL, left) @ liftTree (hL, right)
                          end

                    val fMonicRat = Vector.map intToRatMPoly fMonicInt
                    val liftedMonic = liftTree (fMonicRat, monicU0)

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
                            mul intCtx (Vector.sub (gMonic, k), pow intCtx (lPoly, k)))
                        val contG = Vector.foldl (fn (p, g) => gcdInt (p, g)) (zero subSpec) unshiftedVec
                        val primVec = Vector.map (fn p => Option.valOf (exactDivInt (p, contG))) unshiftedVec
                        val gShifted = unsplitUnivar intCtx (subSpec, x0, primVec)
                      in
                        normalizeSignInt (substVec intCtx (gShifted, shiftVars, unshiftReps))
                      end

                    val maxTrials = #maxIters MathBudget.default
                    fun recombine (curF : IntInf.int mpoly, remLifted : Rational.t mpoly vector list,
                                   trialsLeft : int, acc : IntInf.int mpoly list) : IntInf.int mpoly list =
                      let
                        val rLen = List.length remLifted
                      in
                        if rLen <= 1 then normalizeSignInt curF :: acc
                        else
                          let
                            val lVec = Vector.fromList remLifted
                            val maxCard = rLen div 2
                            fun tryCard (card, tLeft) =
                              if card > maxCard then (NONE, tLeft)
                              else
                                let
                                  fun choose (startIdx, left, idxs, tL) =
                                    if left = 0 then
                                      if tL <= 0 then
                                        MathError.raiseError (MathError.Budget, "MPoly.factorIntMPoly",
                                          "subset recombination budget exceeded")
                                      else
                                        let
                                          val oneW = Vector.fromList [const ratCtx (subSpec, Rational.one)]
                                          val prodW =
                                            List.foldl (fn (idx, pAcc) =>
                                              wMulRat (pAcc, Vector.sub (lVec, idx))) oneW idxs
                                        in
                                          case toIntMPolyOpt prodW of
                                            NONE => (NONE, tL - 1)
                                          | SOME gMonic =>
                                              let val cand = unmonicCandidate gMonic in
                                                case exactDivInt (curF, cand) of
                                                  SOME q => (SOME (cand, q, idxs), tL - 1)
                                                | NONE => (NONE, tL - 1)
                                              end
                                        end
                                    else
                                      let
                                        fun iter (i, tC) =
                                          if i > rLen - left then (NONE, tC)
                                          else
                                            case choose (i + 1, left - 1, i :: idxs, tC) of
                                              (SOME res, tN) => (SOME res, tN)
                                            | (NONE, tN) => iter (i + 1, tN)
                                      in
                                        iter (startIdx, tL)
                                      end
                                in
                                  case choose (0, card, [], tLeft) of
                                    (SOME res, tN) => (SOME res, tN)
                                  | (NONE, tN) => tryCard (card + 1, tN)
                                end
                          in
                            case tryCard (1, trialsLeft) of
                              (NONE, _) => normalizeSignInt curF :: acc
                            | (SOME (fac, quot, usedIdxs), tNext) =>
                                let
                                  fun isUsed i = List.exists (fn j => j = i) usedIdxs
                                  val nextRem =
                                    List.rev (#2 (List.foldl (fn (h, (i, l)) =>
                                      (i + 1, if isUsed i then l else h :: l)) (0, []) remLifted))
                                in
                                  recombine (normalizeSignInt quot, nextRem, tNext, fac :: acc)
                                end
                          end
                      end
                  in
                    recombine (f, liftedMonic, maxTrials, [])
                  end
              end
          end

        val bodyFacs = if null actVars then [] else factorActive pp
      in
        (signedC, mergeMultPairs (monoFacs @ bodyFacs))
      end

  fun factorRat (p0 : Rational.t mpoly) : Rational.t * (Rational.t mpoly * int) list =
    if null (#terms p0) then
      MathError.raiseError (MathError.Domain, "MPoly.factorRat", "cannot factor zero polynomial")
    else
      let
        val lc = #1 (hd (#terms p0))
        val (ip, _) = clearDenomRatMPoly p0
        val (_, intFacs) = factorIntMPoly ip
        val ratFacs =
          List.map (fn (f, e) => (makeMonicField ratField (intToRatMPoly f), e)) intFacs
      in
        (lc, ratFacs)
      end

  (* ---- Multivariate factorization over arbitrary FieldCtx & FiniteFieldCtx ---- *)

  fun factorFieldWithPointGen (fctx : 'a RingCtx.field_ctx)
        (gcdFn : 'a mpoly * 'a mpoly -> 'a mpoly)
        (factorUni : 'a PolyCtx.poly -> 'a * ('a PolyCtx.poly * int) list)
        (pRootOpt : ('a -> 'a) option)
        (pointGenOpt : (int -> 'a vector list) option)
        (p0 : 'a mpoly) : 'a * ('a mpoly * int) list =
    let
      val r = #ring fctx
      val sp = #spec p0
      val n = Vector.length (#vars sp)
    in
      if null (#terms p0) then
        MathError.raiseError (MathError.Domain, "MPoly.factorField", "cannot factor zero polynomial")
      else
        let
          val lc = #1 (hd (#terms p0))
          val pp0 = makeMonicField fctx p0
          val minExps =
            case #terms pp0 of
              [] => zeroMono n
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
                    if e > 0 then collect (i - 1, (var r (sp, i), e) :: acc)
                    else collect (i - 1, acc)
                  end
            in
              collect (n - 1, [])
            end
          val pp =
            {spec = sp,
             terms = List.map (fn (c, m) =>
               (c, Vector.tabulate (n, fn i => Vector.sub (m, i) - Vector.sub (minExps, i)))) (#terms pp0)}

          fun mergeMultPairs (pairs : ('a mpoly * int) list) : ('a mpoly * int) list =
            let
              fun ins ((f0, e0), []) = [(makeMonicField fctx f0, e0)]
                | ins ((f0, e0), (g, eg) :: rest) =
                    let val f = makeMonicField fctx f0 in
                      case compare r (f, g) of
                        LESS => (f, e0) :: (g, eg) :: rest
                      | EQUAL => (g, e0 + eg) :: rest
                      | GREATER => (g, eg) :: ins ((f, e0), rest)
                    end
            in
              List.foldl ins [] pairs
            end

          fun defaultPointList (numOther : int, bound : int) : 'a vector list =
            let
              val coords =
                let
                  fun build (k, acc) =
                    if k > bound then List.rev acc
                    else if k = 0 then build (1, #zero r :: acc)
                    else build (k + 1, #fromInt r (IntInf.fromInt (~k)) :: #fromInt r (IntInf.fromInt k) :: acc)
                in
                  build (0, [])
                end
              fun prod (idx, cur, acc) =
                if idx >= numOther then Vector.fromList (List.rev cur) :: acc
                else List.foldl (fn (c, a) => prod (idx + 1, c :: cur, a)) acc coords
            in
              prod (0, [], [])
            end

          fun factorSub (subSpec : ring_spec, f0 : 'a mpoly) : ('a mpoly * int) list =
            let
              val vs = activeVarIndices f0
            in
              if null vs then []
              else if List.length vs = 1 then
                let
                  val v = hd vs
                  val (_, facs) = factorUni (toSingleVarPoly r (f0, v))
                in
                  List.map (fn (g, mult) => (fromSingleVarPoly r (subSpec, v, g), mult)) facs
                end
              else
                let
                  (* Find a variable with nonzero partial derivative (critical in char p!) *)
                  val derivVarOpt =
                    List.find (fn v => not (null (#terms (deriv r (f0, v))))) vs
                in
                  case derivVarOpt of
                    NONE =>
                      (* All partial derivatives vanish -> exact p-th power in char p! *)
                      (case (pRootOpt, IntInf.> (#characteristic r, zeroI)) of
                         (SOME invFrob, true) =>
                           let
                             val pInt = IntInf.toInt (#characteristic r)
                             val rootP =
                               {spec = subSpec,
                                terms = normalizeRawTerms r (List.map (fn (c, mn) =>
                                  (invFrob c, Vector.map (fn e => e div pInt) mn)) (#terms f0))}
                           in
                             List.map (fn (g, e) => (g, e * pInt)) (factorSub (subSpec, rootP))
                           end
                       | _ => [(makeMonicField fctx f0, 1)])
                  | SOME x0 =>
                      let
                        val uF = splitUnivar (f0, x0)
                        val cont0 = Vector.foldl (fn (p, g) => gcdFn (p, g)) (zero subSpec) uF
                        val contFacs =
                          if null (activeVarIndices cont0) then []
                          else factorSub (subSpec, makeMonicField fctx cont0)
                        val ppF = Option.valOf (exactDivField fctx (f0, cont0))
                        val dPp = deriv r (ppF, x0)
                        val g0 = gcdFn (ppF, dPp)
                        val w0 = Option.valOf (exactDivField fctx (ppF, g0))
                        fun sqfLoop (curW, curC, mult, acc) =
                          if null (activeVarIndices curW) then (curC, List.rev acc)
                          else
                            let
                              val y = gcdFn (curW, curC)
                              val z = makeMonicField fctx (Option.valOf (exactDivField fctx (curW, y)))
                              val nextC = Option.valOf (exactDivField fctx (curC, y))
                              val hasX0 = List.exists (fn v => v = x0) (activeVarIndices z)
                              val acc' = if hasX0 then (z, mult) :: acc else acc
                            in
                              sqfLoop (y, nextC, mult + 1, acc')
                            end
                        val (remC, sqfParts) = sqfLoop (w0, g0, 1, [])
                        val sqfFacs =
                          List.concat (List.map (fn (g, mult) =>
                            List.map (fn irred => (irred, mult)) (factorSqfSub (subSpec, x0, g))) sqfParts)
                        val remFacs =
                          if null (activeVarIndices remC) then []
                          else factorSub (subSpec, makeMonicField fctx remC)
                      in
                        contFacs @ sqfFacs @ remFacs
                      end
                end
            end

          and factorSqfSub (subSpec : ring_spec, x0 : int, f : 'a mpoly) : 'a mpoly list =
            let
              val m = Vector.length (#vars subSpec)
              val otherVars = List.filter (fn v => v <> x0) (activeVarIndices f)
            in
              if null otherVars then
                let
                  val (_, facs) = factorUni (toSingleVarPoly r (f, x0))
                in
                  List.map (fn (g, _) => fromSingleVarPoly r (subSpec, x0, g)) facs
                end
              else
                let
                  val uF = splitUnivar (f, x0)
                  val degX0 = Vector.length uF - 1
                  val lcPoly = Vector.sub (uF, degX0)
                  val numOther = List.length otherVars
                  val otherArr = Vector.fromList otherVars

                  fun evalAtTuple (vals : 'a vector) : 'a PolyCtx.poly option =
                    let
                      val pt = Array.array (m, #zero r)
                      val () = Vector.appi (fn (i, v) =>
                        Array.update (pt, Vector.sub (otherArr, i), v)) vals
                      val ptVec = Array.vector pt
                      val lcVal = eval r (lcPoly, ptVec)
                    in
                      if #isZero r lcVal then NONE
                      else
                        let
                          val up = PolyCtx.normalize r (Vector.map (fn c => eval r (c, ptVec)) uF)
                          val g = PolyCtx.gcd fctx (up, PolyCtx.deriv r up)
                        in
                          if PolyCtx.degree g = 0 then SOME up else NONE
                        end
                    end

                  fun findLuckyPoint () : ('a vector * ('a PolyCtx.poly * int) list) option =
                    let
                      fun scanList [] = NONE
                        | scanList (pt :: rest) =
                            (case evalAtTuple pt of
                               NONE => scanList rest
                             | SOME up =>
                                 let val (_, facs) = factorUni up in SOME (pt, facs) end)
                    in
                      case pointGenOpt of
                        SOME genFn => scanList (genFn numOther)
                      | NONE =>
                          let
                            fun grow b =
                              if b > 12 then NONE
                              else
                                case scanList (defaultPointList (numOther, b)) of
                                  SOME res => SOME res
                                | NONE => grow (b + 1)
                          in
                            grow 1
                          end
                    end
                in
                  case findLuckyPoint () of
                    NONE =>
                      MathError.raiseError (MathError.Unsupported, "MPoly.factorField",
                        "could not find square-free evaluation point in base field")
                  | SOME (aTuple, uFacs) =>
                      if List.length uFacs <= 1 then [makeMonicField fctx f]
                      else
                        let
                          val shiftVars = Vector.fromList otherVars
                          val shiftReps = Vector.tabulate (numOther, fn i =>
                            add r (var r (subSpec, Vector.sub (otherArr, i)),
                                   const r (subSpec, Vector.sub (aTuple, i))))
                          val unshiftReps = Vector.tabulate (numOther, fn i =>
                            sub r (var r (subSpec, Vector.sub (otherArr, i)),
                                   const r (subSpec, Vector.sub (aTuple, i))))
                          val fShifted = substVec r (f, shiftVars, shiftReps)
                          val uShifted = splitUnivar (fShifted, x0)
                          val lPoly = Vector.sub (uShifted, degX0)
                          val zeroPoint = Vector.tabulate (m, fn _ => #zero r)
                          val l0 = eval r (lPoly, zeroPoint)

                          val fMonic =
                            Vector.tabulate (degX0 + 1, fn k =>
                              if k = degX0 then const r (subSpec, #one r)
                              else mul r (pow r (lPoly, degX0 - 1 - k), Vector.sub (uShifted, k)))

                          val monicU0 : 'a PolyCtx.poly list =
                            List.map (fn (ui, _) =>
                              let
                                val dui = PolyCtx.degree ui
                                val invLc = #inv fctx (Vector.sub (ui, dui))
                              in
                                PolyCtx.normalize r (Vector.tabulate (dui + 1, fn k =>
                                  #mul r (invLc,
                                    #mul r (Vector.sub (ui, k),
                                      RingCtx.pow r (l0, IntInf.fromInt (dui - k))))))
                              end) uFacs

                          val dTrunc =
                            Vector.foldl (fn (p, mx) =>
                              List.foldl (fn ((_, mn), m2) => Int.max (m2, monoDeg mn)) mx (#terms p)) 0 fMonic + 1

                          fun truncDegK (p : 'a mpoly) : 'a mpoly =
                            {spec = subSpec, terms = List.filter (fn (_, mn) => monoDeg mn < dTrunc) (#terms p)}

                          fun wMulK (a, b) =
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
                                            let val prod = truncDegK (mul r (ai, Vector.sub (b, j))) in
                                              Array.update (arr, i + j,
                                                truncDegK (add r (Array.sub (arr, i + j), prod)));
                                              inner (j + 1)
                                            end
                                      in
                                        if null (#terms ai) then () else inner 0;
                                        outer (i + 1)
                                      end
                                in
                                  outer 0;
                                  trimU (Array.vector arr)
                                end
                            end

                          fun liftTree (fTarget, uList) =
                            case uList of
                              [] => []
                            | [_] => [trimU (Vector.map truncDegK fTarget)]
                            | _ =>
                                let
                                  val k = List.length uList div 2
                                  val left = List.take (uList, k)
                                  val right = List.drop (uList, k)
                                  val oneP = Vector.fromList [#one r]
                                  val g0 = List.foldl (fn (u, acc) => PolyCtx.mul r (acc, u)) oneP left
                                  val h0 = List.foldl (fn (u, acc) => PolyCtx.mul r (acc, u)) oneP right
                                  val (gL, hL) = liftIdealPairField fctx (subSpec, dTrunc, fTarget, g0, h0)
                                in
                                  liftTree (gL, left) @ liftTree (hL, right)
                                end

                          val liftedMonic = liftTree (fMonic, monicU0)

                          fun unmonicCandidate (gMonic : 'a mpoly vector) : 'a mpoly =
                            let
                              val dg = Vector.length gMonic - 1
                              val unshiftedVec =
                                Vector.tabulate (dg + 1, fn k =>
                                  mul r (Vector.sub (gMonic, k), pow r (lPoly, k)))
                              val contG = Vector.foldl (fn (p, g) => gcdFn (p, g)) (zero subSpec) unshiftedVec
                              val primVec = Vector.map (fn p => Option.valOf (exactDivField fctx (p, contG))) unshiftedVec
                              val gShifted = unsplitUnivar r (subSpec, x0, primVec)
                            in
                              makeMonicField fctx (substVec r (gShifted, shiftVars, unshiftReps))
                            end

                          val maxTrials = #maxIters MathBudget.default
                          fun recombine (curF, remLifted, trialsLeft, acc) =
                            let
                              val rLen = List.length remLifted
                            in
                              if rLen <= 1 then makeMonicField fctx curF :: acc
                              else
                                let
                                  val lVec = Vector.fromList remLifted
                                  val maxCard = rLen div 2
                                  fun tryCard (card, tLeft) =
                                    if card > maxCard then (NONE, tLeft)
                                    else
                                      let
                                        fun choose (startIdx, left, idxs, tL) =
                                          if left = 0 then
                                            if tL <= 0 then
                                              MathError.raiseError (MathError.Budget, "MPoly.factorField",
                                                "subset recombination budget exceeded")
                                            else
                                              let
                                                val oneW = Vector.fromList [const r (subSpec, #one r)]
                                                val prodW =
                                                  List.foldl (fn (idx, pAcc) =>
                                                    wMulK (pAcc, Vector.sub (lVec, idx))) oneW idxs
                                                val cand = unmonicCandidate prodW
                                              in
                                                case exactDivField fctx (curF, cand) of
                                                  SOME q => (SOME (cand, q, idxs), tL - 1)
                                                | NONE => (NONE, tL - 1)
                                              end
                                          else
                                            let
                                              fun iter (i, tC) =
                                                if i > rLen - left then (NONE, tC)
                                                else
                                                  case choose (i + 1, left - 1, i :: idxs, tC) of
                                                    (SOME res, tN) => (SOME res, tN)
                                                  | (NONE, tN) => iter (i + 1, tN)
                                            in
                                              iter (startIdx, tL)
                                            end
                                      in
                                        case choose (0, card, [], tLeft) of
                                          (SOME res, tN) => (SOME res, tN)
                                        | (NONE, tN) => tryCard (card + 1, tN)
                                      end
                                in
                                  case tryCard (1, trialsLeft) of
                                    (NONE, _) => makeMonicField fctx curF :: acc
                                  | (SOME (fac, quot, usedIdxs), tNext) =>
                                      let
                                        fun isUsed i = List.exists (fn j => j = i) usedIdxs
                                        val nextRem =
                                          List.rev (#2 (List.foldl (fn (h, (i, l)) =>
                                            (i + 1, if isUsed i then l else h :: l)) (0, []) remLifted))
                                      in
                                        recombine (makeMonicField fctx quot, nextRem, tNext, fac :: acc)
                                      end
                                end
                            end
                        in
                          recombine (f, liftedMonic, maxTrials, [])
                        end
                end
            end

          fun factorActive (f : 'a mpoly) : ('a mpoly * int) list =
            let
              val vs = activeVarIndices f
            in
              if null vs then []
              else if List.length vs = 1 then
                let
                  val v = hd vs
                  val (_, facs) = factorUni (toSingleVarPoly r (f, v))
                in
                  List.map (fn (g, mult) => (fromSingleVarPoly r (sp, v, g), mult)) facs
                end
              else
                let
                  val m = List.length vs
                  val subSpec : ring_spec = {vars = Vector.tabulate (m, fn i => "v" ^ Int.toString i)}
                  val vArr = Vector.fromList vs
                  fun toSub (p : 'a mpoly) : 'a mpoly =
                    {spec = subSpec,
                     terms = normalizeRawTerms r (List.map (fn (c, mn) =>
                       (c, Vector.tabulate (m, fn i => Vector.sub (mn, Vector.sub (vArr, i))))) (#terms p))}
                  fun fromSub (p : 'a mpoly) : 'a mpoly =
                    {spec = sp,
                     terms = normalizeRawTerms r (List.map (fn (c, mn) =>
                       let
                         val full = Array.array (n, 0)
                         val () = Vector.appi (fn (i, e) => Array.update (full, Vector.sub (vArr, i), e)) mn
                       in
                         (c, Array.vector full)
                       end) (#terms p))}
                  val subFacs = factorSub (subSpec, toSub f)
                in
                  List.map (fn (g, mult) => (fromSub g, mult)) subFacs
                end
            end

          val actVars = activeVarIndices pp
          val bodyFacs = if null actVars then [] else factorActive pp
        in
          (lc, mergeMultPairs (monoFacs @ bodyFacs))
        end
    end

  fun factorField (fctx : 'a RingCtx.field_ctx)
        (factorUni : 'a PolyCtx.poly -> 'a * ('a PolyCtx.poly * int) list)
        (p0 : 'a mpoly) : 'a * ('a mpoly * int) list =
    factorFieldWithPointGen fctx (gcdField fctx) factorUni NONE NONE p0

  (* Build degree-s extension finite_field_ctx of ffctx for small-field Hensel point fallback *)
  fun extendFiniteFieldCtx (ffctx : 'a RingCtx.finite_field_ctx, extDeg : int)
        : 'a PolyCtx.poly RingCtx.finite_field_ctx =
    let
      val baseF = #field ffctx
      val baseR = #ring baseF
      val drawer = makeFiniteFieldDrawer ffctx
      fun findIrred (tries, seed) =
        if tries <= 0 then
          MathError.raiseError (MathError.Budget, "MPoly.factorFiniteField",
            "could not find irreducible extension polynomial")
        else
          let
            fun build (i, s, acc) =
              if i >= extDeg then (PolyCtx.normalize baseR (Vector.fromList (List.rev (#one baseR :: acc))), s)
              else
                let val (c, s1) = drawer s in build (i + 1, s1, c :: acc) end
            val (cand, sNext) = build (0, seed, [])
          in
            if PolyCtx.isIrreducibleFiniteField ffctx cand then cand
            else findIrred (tries - 1, sNext)
          end
      val modPoly = findIrred (2000, IntInf.fromInt (314159 * extDeg + 17))
      val extF = PolyCtx.algExtFieldCtx baseF (modPoly, "w")
      val extR = #ring extF
      val pChar = #prime ffctx
      val totalDeg = #degree ffctx * extDeg
      fun powInf (b, e) =
        let
          fun go (base, k, acc) =
            if k = 0 then acc
            else
              let val acc' = if k mod 2 = 1 then IntInf.* (acc, base) else acc in
                if k = 1 then acc' else go (IntInf.* (base, base), k div 2, acc')
              end
        in
          go (b, e, oneI)
        end
      val qExt = powInf (pChar, totalDeg)
      fun frobOnce (x : 'a PolyCtx.poly) : 'a PolyCtx.poly =
        PolyCtx.powMod baseF (x, pChar, modPoly)
      fun frobK (x : 'a PolyCtx.poly, k : int) : 'a PolyCtx.poly =
        let
          val m = k mod totalDeg
          val mPos = if m < 0 then m + totalDeg else m
          fun go (i, cur) = if i >= mPos then cur else go (i + 1, frobOnce cur)
        in
          go (0, x)
        end
      (* Find a primitive element of F_{q^s} *)
      val qm1 = IntInf.- (qExt, oneI)
      val {factors = qm1Facs, ...} = FactorInt.factorInt qm1
      fun isPrim (cand : 'a PolyCtx.poly) : bool =
        if #isZero extR cand then false
        else
          List.all (fn (pr, _) =>
            not (#equal extR (RingCtx.pow extR (cand, IntInf.quot (qm1, pr)), #one extR))) qm1Facs
      fun findPrim (tries, seed) =
        if tries <= 0 then Vector.fromList [#zero baseR, #one baseR]
        else
          let
            fun build (i, s, acc) =
              if i >= extDeg then (PolyCtx.normalize baseR (Vector.fromList (List.rev acc)), s)
              else
                let val (c, s1) = drawer s in build (i + 1, s1, c :: acc) end
            val (cand, sNext) = build (0, seed, [])
          in
            if isPrim cand then cand else findPrim (tries - 1, sNext)
          end
      val primElem = findPrim (500, IntInf.fromInt 27182818)
    in
      {
        field = extF,
        prime = pChar,
        degree = totalDeg,
        order = qExt,
        primRoot = primElem,
        frobenius = frobK
      }
    end

  fun factorFiniteFieldDirect (ffctx : 'a RingCtx.finite_field_ctx) (p0 : 'a mpoly)
        : 'a * ('a mpoly * int) list =
    let
      val fctx = #field ffctx
      val r = #ring fctx
      val invFrob = fn c => #frobenius ffctx (c, #degree ffctx - 1)
      val drawer = makeFiniteFieldDrawer ffctx

      fun genPoints (numOther : int) : 'a vector list =
        let
          val qOrder = #order ffctx
          val limit = if IntInf.< (qOrder, IntInf.fromInt 20) then IntInf.toInt qOrder else 20
          fun enumSmall () =
            let
              val g = #primRoot ffctx
              fun elems (i, cur, acc) =
                if i >= limit - 1 then #zero r :: List.rev acc
                else elems (i + 1, #mul r (cur, g), cur :: acc)
              val allE = elems (0, #one r, [])
              fun cart (idx, cur, acc) =
                if List.length acc >= 256 then acc
                else if idx >= numOther then Vector.fromList (List.rev cur) :: acc
                else List.foldl (fn (e, a) => cart (idx + 1, e :: cur, a)) acc allE
            in
              cart (0, [], [])
            end
          fun sampleRandom (count, s, acc) =
            if count <= 0 then List.rev acc
            else
              let
                fun drawVec (i, sC, cur) =
                  if i >= numOther then (Vector.fromList (List.rev cur), sC)
                  else
                    let val (c, sN) = drawer sC in drawVec (i + 1, sN, c :: cur) end
                val (v, s1) = drawVec (0, s, [])
              in
                sampleRandom (count - 1, s1, v :: acc)
              end
        in
          if IntInf.<= (qOrder, IntInf.fromInt 13) andalso numOther <= 3 then enumSmall ()
          else sampleRandom (96, IntInf.fromInt 135792468, [])
        end
    in
      factorFieldWithPointGen fctx (gcdFiniteField ffctx) (PolyCtx.factorFiniteField ffctx)
        (SOME invFrob) (SOME genPoints) p0
    end

  fun factorFiniteField (ffctx : 'a RingCtx.finite_field_ctx) (p0 : 'a mpoly)
        : 'a * ('a mpoly * int) list =
    let
      val fctx = #field ffctx
      val r = #ring fctx
    in
      (factorFiniteFieldDirect ffctx p0)
      handle MathError.Error {kind = MathError.Unsupported, ...} =>
        (* Small finite field lacked a square-free evaluation point: lift to extension F_{q^s} and recombine *)
        let
          val sp = #spec p0
          val lc = #1 (hd (#terms p0))
          val extDeg = if IntInf.<= (#order ffctx, twoI) then 5 else if IntInf.<= (#order ffctx, IntInf.fromInt 5) then 3 else 2
          val extFf = extendFiniteFieldCtx (ffctx, extDeg)
          val extF = #field extFf
          val extR = #ring extF
          fun embedC c = if #isZero r c then Vector.fromList [] else Vector.fromList [c]
          fun projectCOpt (v : 'a PolyCtx.poly) : 'a option =
            let val v0 = PolyCtx.normalize r v in
              if Vector.length v0 = 0 then SOME (#zero r)
              else if Vector.length v0 = 1 then SOME (Vector.sub (v0, 0))
              else NONE
            end
          fun embedP (p : 'a mpoly) : 'a PolyCtx.poly mpoly =
            {spec = sp, terms = List.map (fn (c, mn) => (embedC c, mn)) (#terms p)}
          fun projectPOpt (p : 'a PolyCtx.poly mpoly) : 'a mpoly option =
            let
              fun go ([], acc) = SOME {spec = sp, terms = List.rev acc}
                | go ((c, mn) :: rest, acc) =
                    case projectCOpt c of
                      NONE => NONE
                    | SOME cBase => go (rest, (cBase, mn) :: acc)
            in
              go (#terms p, [])
            end
          val (_, extFacs) = factorFiniteFieldDirect extFf (embedP (makeMonicField fctx p0))
          (* Group factors by multiplicity and recombine Galois orbits back over base F_q *)
          fun recombineInBase (curF : 'a mpoly, remExt : 'a PolyCtx.poly mpoly list, acc : 'a mpoly list) =
            let val rLen = List.length remExt in
              if rLen <= 1 then
                if null (activeVarIndices curF) then acc else makeMonicField fctx curF :: acc
              else
                let
                  val eVec = Vector.fromList remExt
                  val maxCard = rLen
                  fun tryCard card =
                    if card > maxCard then NONE
                    else
                      let
                        fun choose (startIdx, left, idxs) =
                          if left = 0 then
                            let
                              val oneP = const extR (sp, #one extR)
                              val prodE = List.foldl (fn (i, a) => mul extR (a, Vector.sub (eVec, i))) oneP idxs
                              val prodMonic = makeMonicField extF prodE
                            in
                              case projectPOpt prodMonic of
                                NONE => NONE
                              | SOME baseCand =>
                                  case exactDivField fctx (curF, baseCand) of
                                    SOME q => SOME (makeMonicField fctx baseCand, makeMonicField fctx q, idxs)
                                  | NONE => NONE
                            end
                          else
                            let
                              fun iter i =
                                if i > rLen - left then NONE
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
                    NONE => makeMonicField fctx curF :: acc
                  | SOME (fac, quot, used) =>
                      let
                        fun isUsed i = List.exists (fn j => j = i) used
                        val nextRem =
                          List.rev (#2 (List.foldl (fn (h, (i, l)) =>
                            (i + 1, if isUsed i then l else h :: l)) (0, []) remExt))
                      in
                        recombineInBase (quot, nextRem, fac :: acc)
                      end
                end
            end
          (* Flatten with multiplicities or group by multiplicity *)
          val expanded =
            List.concat (List.map (fn (g, e) => List.tabulate (e, fn _ => g)) extFacs)
          val baseIrreds = recombineInBase (makeMonicField fctx p0, expanded, [])
          fun collectMults (fs : 'a mpoly list) : ('a mpoly * int) list =
            let
              fun ins (f0, []) = [(f0, 1)]
                | ins (f0, (g, e) :: rest) =
                    case compare r (f0, g) of
                      LESS => (f0, 1) :: (g, e) :: rest
                    | EQUAL => (g, e + 1) :: rest
                    | GREATER => (g, e) :: ins (f0, rest)
            in
              List.foldl ins [] fs
            end
        in
          (lc, collectMults baseIrreds)
        end
    end

  (* ---- Trager factorization over algebraic extensions Q(alpha) ---- *)

  fun factorUniAlgExtQ (minPoly : RatPoly.t) (f0 : Rational.t PolyCtx.poly PolyCtx.poly)
        : Rational.t PolyCtx.poly * (Rational.t PolyCtx.poly PolyCtx.poly * int) list =
    if not (PolyUniFactorInternal.isIrreducibleRat minPoly) then
      MathError.raiseError (MathError.NotIrreducible, "MPoly.factorAlgExtQ",
        "minimal polynomial must be irreducible over Q")
    else
      let
        val mCoeffs = RatPoly.toCoeffs (RatPoly.makeMonic minPoly)
        val extF = PolyCtx.algExtFieldCtx ratField (mCoeffs, "alpha")
        val extR = #ring extF
        val f = PolyCtx.normalize extR f0
      in
        if Vector.length f = 0 then
          MathError.raiseError (MathError.Domain, "MPoly.factorAlgExtQ", "cannot factor zero polynomial")
        else
          let
            val lc = Vector.sub (f, Vector.length f - 1)
          in
            if PolyCtx.degree f = 0 then (lc, [])
            else
              let
                val sqfParts = PolyCtx.factorSqfField extF f
                val spXT : ring_spec = {vars = Vector.fromList ["x", "t"]}
                val xVar = var ratCtx (spXT, 0)
                val tVar = var ratCtx (spXT, 1)
                val mMPoly = fromSingleVarPoly ratCtx (spXT, 1, mCoeffs)

                fun extPolyToBivar (p : Rational.t PolyCtx.poly PolyCtx.poly) : Rational.t mpoly =
                  let
                    val terms =
                      Vector.foldli (fn (dx, cPoly, acc) =>
                        Vector.foldli (fn (dt, q, a2) =>
                          if Rational.isZero q then a2
                          else (q, Vector.fromList [dx, dt]) :: a2) acc cPoly) [] p
                  in
                    fromTerms ratCtx (spXT, terms)
                  end

                fun shiftExtPoly (p : Rational.t PolyCtx.poly PolyCtx.poly, s : int)
                      : Rational.t PolyCtx.poly PolyCtx.poly =
                  (* Replace x with x - s*alpha *)
                  let
                    val negSAlpha =
                      PolyCtx.normalize ratCtx
                        (Vector.fromList [Rational.zero, Rational.fromIntInf (IntInf.fromInt (~s))])
                    val lin = Vector.fromList [negSAlpha, #one extR]
                  in
                    PolyCtx.compose extR (p, lin)
                  end

                fun liftRatPolyToExt (rp : RatPoly.t) : Rational.t PolyCtx.poly PolyCtx.poly =
                  PolyCtx.normalize extR
                    (Vector.map (fn q => if Rational.isZero q then Vector.fromList [] else Vector.fromList [q])
                       (RatPoly.toCoeffs rp))

                fun factorSqfTrager (g : Rational.t PolyCtx.poly PolyCtx.poly)
                      : Rational.t PolyCtx.poly PolyCtx.poly list =
                  if PolyCtx.degree g <= 1 then [PolyCtx.makeMonic extF g]
                  else
                    let
                      val gBiv = extPolyToBivar g
                      fun searchShift (k : int) =
                        let
                          val s = if k = 0 then 0 else if k mod 2 = 1 then (k + 1) div 2 else ~(k div 2)
                          val subX = sub ratCtx (xVar, scale ratCtx (Rational.fromIntInf (IntInf.fromInt s), tVar))
                          val gShiftedBiv = substVec ratCtx (gBiv, Vector.fromList [0], Vector.fromList [subX])
                          val normMP = resultantField ratField (mMPoly, gShiftedBiv, 1)
                          val normUni = RatPoly.fromCoeffs (toSingleVarPoly ratCtx (normMP, 0))
                          val gNorm = RatPoly.gcd (normUni, RatPoly.deriv normUni)
                        in
                          if RatPoly.degree gNorm = 0 then (s, normUni)
                          else searchShift (k + 1)
                        end
                      val (s, normUni) = searchShift 0
                      val (_, normFacs) = PolyUniFactorInternal.factorRatPoly normUni
                      val gShifted = shiftExtPoly (g, s)
                    in
                      List.map (fn (ni, _) =>
                        let
                          val hi = PolyCtx.gcd extF (gShifted, liftRatPolyToExt ni)
                        in
                          PolyCtx.makeMonic extF (shiftExtPoly (hi, ~s))
                        end) normFacs
                    end

                val allFacs =
                  List.concat (List.map (fn (g, mult) =>
                    List.map (fn irred => (irred, mult)) (factorSqfTrager g)) sqfParts)
              in
                (lc, allFacs)
              end
          end
      end

  fun factorAlgExtQ (minPoly : RatPoly.t) (p : Rational.t PolyCtx.poly mpoly)
        : Rational.t PolyCtx.poly * (Rational.t PolyCtx.poly mpoly * int) list =
    if not (PolyUniFactorInternal.isIrreducibleRat minPoly) then
      MathError.raiseError (MathError.NotIrreducible, "MPoly.factorAlgExtQ",
        "minimal polynomial must be irreducible over Q")
    else
      let
        val mCoeffs = RatPoly.toCoeffs (RatPoly.makeMonic minPoly)
        val extF = PolyCtx.algExtFieldCtx ratField (mCoeffs, "alpha")
      in
        factorField extF (factorUniAlgExtQ minPoly) p
      end

  (* ---- Runtime algebraic contexts ---- *)

  fun ringCtx (ctx : 'a RingCtx.ring_ctx, sp : ring_spec) : 'a mpoly RingCtx.ring_ctx =
    let
      val () = validateSpec sp
      val varNames = String.concatWith "," (List.tabulate (Vector.length (#vars sp), fn i => Vector.sub (#vars sp, i)))
    in
      {
        name = #name ctx ^ "[" ^ varNames ^ "]",
        isCommutative = #isCommutative ctx,
        characteristic = #characteristic ctx,
        zero = zero sp,
        one = const ctx (sp, #one ctx),
        isZero = isZero,
        equal = equal ctx,
        compare = compare ctx,
        toString = toString ctx,
        add = add ctx,
        sub = sub ctx,
        neg = neg ctx,
        mul = mul ctx,
        fromInt = fn k => const ctx (sp, #fromInt ctx k),
        invOpt = fn p =>
          case #terms p of
            [(c, mn)] =>
              if monoDeg mn = 0 then
                (case #invOpt ctx c of
                   SOME u => SOME (const ctx (sp, u))
                 | NONE => NONE)
              else NONE
          | _ => NONE
      }
    end

  fun integralDomainCtx (fctx : 'a RingCtx.field_ctx, sp : ring_spec)
        : 'a mpoly RingCtx.integral_domain_ctx =
    let
      val r = #ring fctx
      val rCtx = ringCtx (r, sp)
    in
      {
        ring = rCtx,
        exactDiv = exactDivField fctx,
        unitNormal = fn p =>
          case #terms p of
            [] => {unitPart = #one rCtx, canonical = zero sp}
          | (lc, _) :: _ => {unitPart = const r (sp, lc), canonical = makeMonicField fctx p}
      }
    end
end
