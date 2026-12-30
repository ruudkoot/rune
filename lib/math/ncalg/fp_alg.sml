(* Finitely presented associative algebras (`H91`): free associative algebras
   `K<x_0, ..., x_{n-1}>`, Bergman's non-commutative Buchberger / Groebner
   basis algorithm under explicit `budget`, Ufnarovskii / Aho-Corasick prefix
   automaton for finiteness and exact rational Hilbert series, finite-
   dimensional quotient extraction, Levandovskyy-Schoenemann PBW / G-algebras
   with left Groebner bases, and exterior algebras `Lambda(V)`.

   Implements: FP_ALG *)
structure FpAlg :> FP_ALG =
struct
  structure E = MathError
  structure RC = RingCtx

  (* ---- Public types ---- *)

  type budget = {
    math : MathBudget.t,
    maxAlgDim : int,
    maxGbDegree : int,
    maxGbPolys : int,
    maxGbOverlaps : int,
    maxResolutionDeg : int,
    maxCliffordDim : int,
    maxGroupOrder : int
  }

  type word = int vector

  datatype nc_order =
      DegLex
    | DegRevLex
    | Lex
    | WeightedDegLex of int vector

  type 'k free_alg = {
    ctx : 'k RC.field_ctx,
    vars : string vector,
    order : nc_order
  }

  (* Strictly descending list of `(word, nonzero coeff)` pairs. *)
  type 'k nc_poly = (word * 'k) list

  type 'k fp_alg = {
    fa : 'k free_alg,
    basis : 'k nc_poly list
  }

  type 'k gb_result = {
    basis : 'k nc_poly list,
    maxDegreeReached : int,
    overlapsProcessed : int,
    isReduced : bool
  }

  type 'k gb_partial = {
    partialBasis : 'k nc_poly list,
    degreeReached : int,
    overlapsProcessed : int
  }

  type 'k pbw_spec = {
    vars : string vector,
    order : nc_order,
    qScalars : 'k MatCtx.mat,
    tails : 'k nc_poly vector vector
  }

  type 'k pbw_alg = {
    fa : 'k free_alg,
    rules : 'k nc_poly list
  }

  type 'k exterior_alg = {
    ctx : 'k RC.field_ctx,
    rank : int,
    dim : int
  }

  type hilbert_series = {
    dims : int vector,
    rationalOpt : (IntPoly.t * IntPoly.t) option,
    isFiniteDim : bool
  }

  type 'k finite_quotient = {
    dim : int,
    monomialBasis : word vector,
    mulTables : 'k MatCtx.mat vector,
    oneCoords : 'k vector,
    toCoords : 'k nc_poly -> 'k vector,
    fromCoords : 'k vector -> 'k nc_poly
  }

  (* ---- Word utilities and admissible monomial orders ---- *)

  val emptyWord : word = Vector.fromList []

  fun wordConcat (u : word, v : word) : word =
    let
      val lu = Vector.length u
      val lv = Vector.length v
    in
      if lu = 0 then v
      else if lv = 0 then u
      else Vector.tabulate (lu + lv, fn i =>
        if i < lu then Vector.sub (u, i) else Vector.sub (v, i - lu))
    end

  fun wordConcat3 (a : word, b : word, c : word) : word =
    let
      val la = Vector.length a
      val lb = Vector.length b
      val lc = Vector.length c
      val lab = la + lb
    in
      Vector.tabulate (lab + lc, fn i =>
        if i < la then Vector.sub (a, i)
        else if i < lab then Vector.sub (b, i - la)
        else Vector.sub (c, i - lab))
    end

  fun wordSlice (w : word, start : int, len : int) : word =
    if len <= 0 then emptyWord
    else Vector.tabulate (len, fn i => Vector.sub (w, start + i))

  fun wordEqual (u : word, v : word) : bool =
    let
      val lu = Vector.length u
    in
      lu = Vector.length v andalso
      let
        fun loop i =
          if i >= lu then true
          else Vector.sub (u, i) = Vector.sub (v, i) andalso loop (i + 1)
      in
        loop 0
      end
    end

  fun cmpLexAsc (u : word, v : word) : order =
    let
      val lu = Vector.length u
      val lv = Vector.length v
      val m = Int.min (lu, lv)
      fun loop i =
        if i >= m then Int.compare (lu, lv)
        else
          case Int.compare (Vector.sub (u, i), Vector.sub (v, i)) of
            EQUAL => loop (i + 1)
          | ord => ord
    in
      loop 0
    end

  fun cmpRevLexDesc (u : word, v : word) : order =
    (* Equal-length right-to-left inverted comparison matching Singular Letterplace dp:
       larger rightmost differing generator index is SMALLER, so x_j * x_i > x_i * x_j for j > i. *)
    let
      val lu = Vector.length u
      fun loop i =
        if i < 0 then EQUAL
        else
          case Int.compare (Vector.sub (v, i), Vector.sub (u, i)) of
            EQUAL => loop (i - 1)
          | ord => ord
    in
      loop (lu - 1)
    end

  fun wordWeight (ws : int vector, u : word) : int =
    Vector.foldl (fn (idx, acc) => acc + Vector.sub (ws, idx)) 0 u

  fun cmpWord (ord : nc_order) (u : word, v : word) : order =
    case ord of
      DegLex =>
        (case Int.compare (Vector.length u, Vector.length v) of
           EQUAL => cmpLexAsc (u, v)
         | c => c)
    | DegRevLex =>
        (case Int.compare (Vector.length u, Vector.length v) of
           EQUAL => cmpRevLexDesc (u, v)
         | c => c)
    | Lex => cmpLexAsc (u, v)
    | WeightedDegLex ws =>
        (case Int.compare (wordWeight (ws, u), wordWeight (ws, v)) of
           EQUAL =>
             (case Int.compare (Vector.length u, Vector.length v) of
                EQUAL => cmpLexAsc (u, v)
              | _ => cmpLexAsc (u, v))
         | c => c)

  fun cmpWordDesc (ord : nc_order) (u : word, v : word) : order =
    case cmpWord ord (u, v) of
      LESS => GREATER
    | GREATER => LESS
    | EQUAL => EQUAL

  fun matchAt (w : word, pat : word, pos : int) : bool =
    let
      val lp = Vector.length pat
      fun loop i =
        if i >= lp then true
        else Vector.sub (w, pos + i) = Vector.sub (pat, i) andalso loop (i + 1)
    in
      pos >= 0 andalso pos + lp <= Vector.length w andalso loop 0
    end

  (* Leftmost position `pos` where `pat` occurs as a contiguous factor of `w`. *)
  fun findSubword (w : word, pat : word) : int option =
    let
      val lw = Vector.length w
      val lp = Vector.length pat
      val limit = lw - lp
      fun loop pos =
        if pos > limit then NONE
        else if matchAt (w, pat, pos) then SOME pos
        else loop (pos + 1)
    in
      if lp = 0 then SOME 0
      else if lp > lw then NONE
      else loop 0
    end

  fun allSubwordPositions (w : word, pat : word) : int list =
    let
      val lw = Vector.length w
      val lp = Vector.length pat
      val limit = lw - lp
      fun loop (pos, acc) =
        if pos > limit then List.rev acc
        else if matchAt (w, pat, pos) then loop (pos + 1, pos :: acc)
        else loop (pos + 1, acc)
    in
      if lp > lw then []
      else loop (0, [])
    end

  fun hasSuffix (w : word, pat : word) : bool =
    let
      val lw = Vector.length w
      val lp = Vector.length pat
    in
      lp <= lw andalso matchAt (w, pat, lw - lp)
    end

  fun validateWord (n : int, oper : string, w : word) : unit =
    let
      val len = Vector.length w
      fun loop i =
        if i >= len then ()
        else
          let val idx = Vector.sub (w, i)
          in
            if idx < 0 orelse idx >= n then
              E.raiseError (E.Domain, oper,
                "generator index " ^ Int.toString idx ^ " out of range 0.." ^ Int.toString (n - 1))
            else loop (i + 1)
          end
    in
      loop 0
    end

  (* ---- Free associative algebra and polynomial arithmetic ---- *)

  fun freeAlgebra (ctx : 'k RC.field_ctx, vars : string vector, order : nc_order) : 'k free_alg =
    let
      val n = Vector.length vars
      val () =
        case order of
          WeightedDegLex ws =>
            if Vector.length ws <> n then
              E.raiseError (E.Domain, "FpAlg.freeAlgebra", "weight vector length mismatch")
            else
              Vector.app (fn w =>
                if w <= 0 then
                  E.raiseError (E.Domain, "FpAlg.freeAlgebra", "weights must be strictly positive")
                else ()) ws
        | _ => ()
    in
      {ctx = ctx, vars = vars, order = order}
    end

  fun freeField (fa : 'k free_alg) : 'k RC.field_ctx = #ctx fa
  fun freeNumVars (fa : 'k free_alg) : int = Vector.length (#vars fa)
  fun freeVarNames (fa : 'k free_alg) : string vector = #vars fa
  fun freeOrder (fa : 'k free_alg) : nc_order = #order fa

  fun zero (_ : 'k free_alg) : 'k nc_poly = []

  fun const (fa : 'k free_alg, c : 'k) : 'k nc_poly =
    if #isZero (#ring (#ctx fa)) c then [] else [(emptyWord, c)]

  fun one (fa : 'k free_alg) : 'k nc_poly =
    const (fa, #one (#ring (#ctx fa)))

  fun var (fa : 'k free_alg, i : int) : 'k nc_poly =
    let
      val n = Vector.length (#vars fa)
    in
      if i < 0 orelse i >= n then
        E.raiseError (E.Domain, "FpAlg.var",
          "generator index " ^ Int.toString i ^ " out of range")
      else
        [(Vector.fromList [i], #one (#ring (#ctx fa)))]
    end

  fun canonicalizeTerms (fa : 'k free_alg, terms : (word * 'k) list) : 'k nc_poly =
    let
      val r = #ring (#ctx fa)
      val addK = #add r
      val isZeroK = #isZero r
      val ord = #order fa
      val nonzero = List.filter (fn (_, c) => not (isZeroK c)) terms
      val sorted = ListSort.sort (fn ((w1, _), (w2, _)) => cmpWordDesc ord (w1, w2)) nonzero
      fun combine ([], acc) = List.rev acc
        | combine ((w, c) :: rest, []) = combine (rest, [(w, c)])
        | combine ((w, c) :: rest, (pw, pc) :: acc) =
            if wordEqual (w, pw) then
              let val s = addK (pc, c)
              in
                if isZeroK s then combine (rest, acc)
                else combine (rest, (pw, s) :: acc)
              end
            else combine (rest, (w, c) :: (pw, pc) :: acc)
    in
      combine (sorted, [])
    end

  fun fromTerms (fa : 'k free_alg, terms : (word * 'k) list) : 'k nc_poly =
    let
      val n = Vector.length (#vars fa)
      val () = List.app (fn (w, _) => validateWord (n, "FpAlg.fromTerms", w)) terms
    in
      canonicalizeTerms (fa, terms)
    end

  fun toTerms (p : 'k nc_poly) : (word * 'k) list = p

  fun isZero (p : 'k nc_poly) : bool = List.null p

  fun degree (p : 'k nc_poly) : int =
    List.foldl (fn ((w, _), acc) => Int.max (Vector.length w, acc)) ~1 p

  fun leadingTermOpt (p : 'k nc_poly) : (word * 'k) option =
    case p of
      [] => NONE
    | t :: _ => SOME t

  fun scale (fa : 'k free_alg, c : 'k, p : 'k nc_poly) : 'k nc_poly =
    let
      val r = #ring (#ctx fa)
      val isZeroK = #isZero r
      val mulK = #mul r
    in
      if isZeroK c orelse List.null p then []
      else
        List.mapPartial (fn (w, a) =>
          let val v = mulK (c, a)
          in if isZeroK v then NONE else SOME (w, v) end) p
    end

  fun monic (fa : 'k free_alg, p : 'k nc_poly) : 'k nc_poly =
    case p of
      [] => []
    | (_, lc) :: _ =>
        let
          val ctx = #ctx fa
          val invLc = #inv ctx lc
        in
          scale (fa, invLc, p)
        end

  fun neg (fa : 'k free_alg, p : 'k nc_poly) : 'k nc_poly =
    let val negK = #neg (#ring (#ctx fa))
    in List.map (fn (w, c) => (w, negK c)) p end

  fun add (fa : 'k free_alg, p : 'k nc_poly, q : 'k nc_poly) : 'k nc_poly =
    let
      val r = #ring (#ctx fa)
      val addK = #add r
      val isZeroK = #isZero r
      val ord = #order fa
      fun merge ([], ys, acc) = List.revAppend (acc, ys)
        | merge (xs, [], acc) = List.revAppend (acc, xs)
        | merge (xs as (w1, c1) :: t1, ys as (w2, c2) :: t2, acc) =
            case cmpWordDesc ord (w1, w2) of
              LESS => merge (t1, ys, (w1, c1) :: acc)
            | GREATER => merge (xs, t2, (w2, c2) :: acc)
            | EQUAL =>
                let val s = addK (c1, c2)
                in
                  if isZeroK s then merge (t1, t2, acc)
                  else merge (t1, t2, (w1, s) :: acc)
                end
    in
      merge (p, q, [])
    end

  fun sub (fa : 'k free_alg, p : 'k nc_poly, q : 'k nc_poly) : 'k nc_poly =
    add (fa, p, neg (fa, q))

  fun mulTermWrap (fa : 'k free_alg, leftW : word, coeff : 'k, rightW : word, p : 'k nc_poly) : 'k nc_poly =
    let
      val r = #ring (#ctx fa)
      val mulK = #mul r
      val isZeroK = #isZero r
      val raw =
        List.mapPartial (fn (w, c) =>
          let val v = mulK (coeff, c)
          in if isZeroK v then NONE else SOME (wordConcat3 (leftW, w, rightW), v) end) p
    in
      case #order fa of
        Lex => canonicalizeTerms (fa, raw)
      | _ => raw
    end

  fun mul (fa : 'k free_alg, p : 'k nc_poly, q : 'k nc_poly) : 'k nc_poly =
    if List.null p orelse List.null q then []
    else
      let
        val r = #ring (#ctx fa)
        val mulK = #mul r
        val isZeroK = #isZero r
        fun outer ([], acc) = acc
          | outer ((w1, c1) :: t1, acc) =
              let
                fun inner ([], a2) = a2
                  | inner ((w2, c2) :: t2, a2) =
                      let val v = mulK (c1, c2)
                      in
                        if isZeroK v then inner (t2, a2)
                        else inner (t2, (wordConcat (w1, w2), v) :: a2)
                      end
              in
                outer (t1, inner (q, acc))
              end
      in
        canonicalizeTerms (fa, outer (p, []))
      end

  fun pow (fa : 'k free_alg, p : 'k nc_poly, k : int) : 'k nc_poly =
    if k < 0 then
      E.raiseError (E.Domain, "FpAlg.pow", "negative exponent")
    else
      let
        fun loop (base, e, acc) =
          if e = 0 then acc
          else
            let
              val acc' = if e mod 2 = 1 then mul (fa, acc, base) else acc
              val e' = e div 2
            in
              if e' = 0 then acc'
              else loop (mul (fa, base, base), e', acc')
            end
      in
        loop (p, k, one fa)
      end

  fun commutator (fa : 'k free_alg, p : 'k nc_poly, q : 'k nc_poly) : 'k nc_poly =
    sub (fa, mul (fa, p, q), mul (fa, q, p))

  fun zeroMat (r : 'k RC.ring_ctx, rows : int, cols : int) : 'k MatCtx.mat =
    Vector.tabulate (rows, fn _ => Vector.tabulate (cols, fn _ => #zero r))

  fun idMat (r : 'k RC.ring_ctx, n : int) : 'k MatCtx.mat =
    Vector.tabulate (n, fn i => Vector.tabulate (n, fn j => if i = j then #one r else #zero r))

  fun scaleMat (r : 'k RC.ring_ctx, c : 'k, m : 'k MatCtx.mat) : 'k MatCtx.mat =
    Vector.map (fn row => Vector.map (fn x => #mul r (c, x)) row) m

  fun evalMatrix (fa : 'k free_alg, mats : 'k MatCtx.mat vector, p : 'k nc_poly) : 'k MatCtx.mat =
    let
      val n = Vector.length (#vars fa)
      val r = #ring (#ctx fa)
      val () =
        if Vector.length mats <> n orelse n = 0 then
          E.raiseError (E.DimensionMismatch, "FpAlg.evalMatrix",
            "matrix vector length must match positive generator count")
        else ()
      val m0 = Vector.sub (mats, 0)
      val d = Vector.length m0
      val () =
        Vector.app (fn mat =>
          if Vector.length mat <> d then
            E.raiseError (E.DimensionMismatch, "FpAlg.evalMatrix", "non-square or mismatched matrix")
          else
            Vector.app (fn row =>
              if Vector.length row <> d then
                E.raiseError (E.DimensionMismatch, "FpAlg.evalMatrix", "non-square matrix")
              else ()) mat) mats
      val idM = idMat (r, d)
      fun evalWord (w : word) : 'k MatCtx.mat =
        Vector.foldl (fn (idx, acc) => MatCtx.mul r (acc, Vector.sub (mats, idx))) idM w
    in
      List.foldl (fn ((w, c), acc) =>
        MatCtx.add r (acc, scaleMat (r, c, evalWord w))) (zeroMat (r, d, d)) p
    end

  fun wordToString (vars : string vector, w : word) : string =
    let
      val len = Vector.length w
    in
      if len = 0 then "1"
      else
        let
          fun go i =
            let val s = Vector.sub (vars, Vector.sub (w, i))
            in if i + 1 >= len then s else s ^ "*" ^ go (i + 1) end
        in
          go 0
        end
    end

  fun toString (fa : 'k free_alg, p : 'k nc_poly) : string =
    case p of
      [] => "0"
    | _ =>
        let
          val r = #ring (#ctx fa)
          val eqK = #equal r
          val oneK = #one r
          val negOneK = #neg r oneK
          val toStrK = #toString r
          val vars = #vars fa
          fun fmtTerm (w, c) =
            if Vector.length w = 0 then toStrK c
            else if eqK (c, oneK) then wordToString (vars, w)
            else if eqK (c, negOneK) then "-" ^ wordToString (vars, w)
            else toStrK c ^ "*" ^ wordToString (vars, w)
        in
          String.concatWith " + " (List.map fmtTerm p)
        end

  (* ---- Normal form and interreduction ---- *)

  fun prepReducers (fa : 'k free_alg, basis : 'k nc_poly list) : (word * 'k nc_poly) list =
    List.mapPartial (fn g =>
      case g of
        [] => NONE
      | _ =>
          let val mg = monic (fa, g)
          in
            case mg of
              [] => NONE
            | (lm, _) :: _ => SOME (lm, mg)
          end) basis

  fun findReducer (w : word, reducers : (word * 'k nc_poly) list) : (int * word * 'k nc_poly) option =
    case reducers of
      [] => NONE
    | (lm, g) :: rest =>
        (case findSubword (w, lm) of
           SOME pos => SOME (pos, lm, g)
         | NONE => findReducer (w, rest))

  fun normalFormPrepped (fa : 'k free_alg, reducers : (word * 'k nc_poly) list, p : 'k nc_poly) : 'k nc_poly =
    let
      val negK = #neg (#ring (#ctx fa))
      val ord = #order fa
      fun reduce (cur, remRev) =
        case cur of
          [] => List.rev remRev
        | (w, c) :: tail =>
            (case findReducer (w, reducers) of
               NONE => reduce (tail, (w, c) :: remRev)
             | SOME (pos, lm, g) =>
                 let
                   val l = wordSlice (w, 0, pos)
                   val rStart = pos + Vector.length lm
                   val r = wordSlice (w, rStart, Vector.length w - rStart)
                   val gTail = case g of [] => [] | _ :: gt => gt
                   val subPoly = mulTermWrap (fa, l, negK c, r, gTail)
                   val ok =
                     case (ord, subPoly) of
                       (Lex, (sw, _) :: _) => cmpWord ord (sw, w) = LESS
                     | _ => true
                 in
                   if ok then reduce (add (fa, tail, subPoly), remRev)
                   else reduce (tail, (w, c) :: remRev)
                 end)
    in
      reduce (p, [])
    end

  fun normalForm (fa : 'k free_alg, basis : 'k nc_poly list, p : 'k nc_poly) : 'k nc_poly =
    normalFormPrepped (fa, prepReducers (fa, basis), p)

  fun interreduce (fa : 'k free_alg, gens : 'k nc_poly list) : 'k nc_poly list =
    let
      val ord = #order fa
      val init = List.mapPartial (fn g => if isZero g then NONE else SOME (monic (fa, g))) gens
      fun pass (beforeRev, [], changed) =
            let val next = List.rev beforeRev
            in if changed then pass ([], next, false) else next end
        | pass (beforeRev, g :: after, changed) =
            let
              val others = List.revAppend (beforeRev, after)
              val r = normalForm (fa, others, g)
            in
              if isZero r then pass (beforeRev, after, true)
              else
                let
                  val mr = monic (fa, r)
                  val same =
                    List.length mr = List.length g andalso
                    ListPair.all (fn ((w1, c1), (w2, c2)) =>
                      wordEqual (w1, w2) andalso #equal (#ring (#ctx fa)) (c1, c2)) (mr, g)
                in
                  pass (mr :: beforeRev, after, changed orelse not same)
                end
            end
      val reduced = pass ([], init, false)
    in
      ListSort.sort (fn (p1, p2) =>
        case (leadingTermOpt p1, leadingTermOpt p2) of
          (SOME (w1, _), SOME (w2, _)) => cmpWord ord (w1, w2)
        | _ => EQUAL) reduced
    end

  (* ---- Bergman overlap & inclusion ambiguities ---- *)

  (* Pair representation:
     - kind = 0: overlap of length `k` (`1 <= k < min(|u1|, |u2|)`):
       `u1 = a * b`, `u2 = b * c`, `|b| = k`, S-poly = `f1 * c - a * f2`.
     - kind = 1: inclusion of `u2` inside `u1` starting at offset `k`:
       `u1 = a * u2 * c`, `|a| = k`, S-poly = `f1 - a * f2 * c`. *)
  type amb_pair = {
    deg : int,
    id1 : int,
    id2 : int,
    kind : int,
    k : int
  }

  fun cmpPair (p1 : amb_pair, p2 : amb_pair) : order =
    case Int.compare (#deg p1, #deg p2) of
      EQUAL =>
        (case Int.compare (#kind p1, #kind p2) of
           EQUAL =>
             (case Int.compare (#id1 p1, #id1 p2) of
                EQUAL =>
                  (case Int.compare (#id2 p1, #id2 p2) of
                     EQUAL => Int.compare (#k p1, #k p2)
                   | c => c)
              | c => c)
         | c => c)
    | c => c

  (* Pure leftist min-heap for Bergman critical pairs (purely functional). *)
  datatype pair_heap =
      HEmpty
    | HNode of int * amb_pair * pair_heap * pair_heap

  fun hRank HEmpty = 0
    | hRank (HNode (rk, _, _, _)) = rk

  fun hMake (x, a, b) =
    if hRank a >= hRank b then HNode (hRank b + 1, x, a, b)
    else HNode (hRank a + 1, x, b, a)

  fun hMerge (h, HEmpty) = h
    | hMerge (HEmpty, h) = h
    | hMerge (h1 as HNode (_, x, a1, b1), h2 as HNode (_, y, a2, b2)) =
        case cmpPair (x, y) of
          GREATER => hMake (y, a2, hMerge (h1, b2))
        | _ => hMake (x, a1, hMerge (b1, h2))

  fun hPush (x, h) = hMerge (HNode (1, x, HEmpty, HEmpty), h)

  fun hPop HEmpty = NONE
    | hPop (HNode (_, x, a, b)) = SOME (x, hMerge (a, b))

  fun hPushList (xs, h) = List.foldl hPush h xs

  fun pairsBetween (id1 : int, u1 : word, id2 : int, u2 : word) : amb_pair list =
    let
      val l1 = Vector.length u1
      val l2 = Vector.length u2
      val maxOv = Int.min (l1, l2) - 1
      fun overlaps (k, acc) =
        if k > maxOv then acc
        else
          let
            val sufStart = l1 - k
            fun eqLoop i =
              if i >= k then true
              else Vector.sub (u1, sufStart + i) = Vector.sub (u2, i) andalso eqLoop (i + 1)
          in
            if eqLoop 0 then
              overlaps (k + 1,
                {deg = l1 + l2 - k, id1 = id1, id2 = id2, kind = 0, k = k} :: acc)
            else overlaps (k + 1, acc)
          end
      val ovs = if l1 > 0 andalso l2 > 0 then overlaps (1, []) else []
      val incs =
        if l2 > 0 andalso l2 <= l1 then
          List.mapPartial (fn pos =>
            if id1 = id2 andalso pos = 0 andalso l1 = l2 then NONE
            else SOME {deg = l1, id1 = id1, id2 = id2, kind = 1, k = pos})
            (allSubwordPositions (u1, u2))
        else []
    in
      ovs @ incs
    end

  fun buildSPoly (fa : 'k free_alg, f1 : 'k nc_poly, f2 : 'k nc_poly, pair : amb_pair) : 'k nc_poly =
    case (f1, f2) of
      ((u1, _) :: _, (u2, _) :: _) =>
        let
          val oneK = #one (#ring (#ctx fa))
          val k = #k pair
        in
          if #kind pair = 0 then
            let
              val a = wordSlice (u1, 0, Vector.length u1 - k)
              val c = wordSlice (u2, k, Vector.length u2 - k)
              val t1 = mulTermWrap (fa, emptyWord, oneK, c, f1)
              val t2 = mulTermWrap (fa, a, oneK, emptyWord, f2)
            in
              sub (fa, t1, t2)
            end
          else
            let
              val a = wordSlice (u1, 0, k)
              val rStart = k + Vector.length u2
              val c = wordSlice (u1, rStart, Vector.length u1 - rStart)
              val t2 = mulTermWrap (fa, a, oneK, c, f2)
            in
              sub (fa, f1, t2)
            end
        end
    | _ => []

  fun isGroebnerBasis (fa : 'k free_alg, basis : 'k nc_poly list) : bool =
    let
      val monics = List.mapPartial (fn g => if isZero g then NONE else SOME (monic (fa, g))) basis
      val vec = Vector.fromList monics
      val m = Vector.length vec
      val reducers = prepReducers (fa, monics)
      fun lmOf i =
        case Vector.sub (vec, i) of
          (w, _) :: _ => w
        | [] => emptyWord
      fun checkPair (i, j) =
        let
          val f1 = Vector.sub (vec, i)
          val f2 = Vector.sub (vec, j)
          val ps = pairsBetween (i, lmOf i, j, lmOf j)
        in
          List.all (fn pair =>
            isZero (normalFormPrepped (fa, reducers, buildSPoly (fa, f1, f2, pair)))) ps
        end
      fun loopI i =
        if i >= m then true
        else
          let
            fun loopJ j =
              if j >= m then true
              else checkPair (i, j) andalso loopJ (j + 1)
          in
            loopJ 0 andalso loopI (i + 1)
          end
    in
      loopI 0
    end

  structure IMap = IntMap

  fun runBergman (bdg : budget, fa : 'k free_alg, gens : 'k nc_poly list,
                  degLimit : int, truncateAtDeg : bool)
      : ('k gb_result, 'k gb_partial) E.decision =
    let
      val maxPolys = #maxGbPolys bdg
      val maxOverlaps = #maxGbOverlaps bdg
      val initList = List.mapPartial (fn g => if isZero g then NONE else SOME (monic (fa, g))) gens

      fun activeReducers (activeMap : (word * 'k nc_poly) IMap.map) : (word * 'k nc_poly) list =
        IMap.values activeMap

      fun partialOf (activeMap : (word * 'k nc_poly) IMap.map, maxDegSeen : int, ovCount : int) : 'k gb_partial =
        {
          partialBasis = List.map (fn (_, p) => p) (IMap.values activeMap),
          degreeReached = maxDegSeen,
          overlapsProcessed = ovCount
        }

      fun addPoly (h : 'k nc_poly, nextId : int, activeMap : (word * 'k nc_poly) IMap.map,
                   heap : pair_heap, pending : 'k nc_poly list, maxDegSeen : int) =
        let
          val mh = monic (fa, h)
          val uNew = case mh of (w, _) :: _ => w | [] => emptyWord
          val degH = degree mh
          val maxDeg' = Int.max (maxDegSeen, degH)
          (* Deactivate any existing element whose LM is divisible by uNew, re-queuing it to pending *)
          val (keptMap, droppedPolys) =
            IMap.foldli (fn (id, (uOld, gOld), (mAcc, dAcc)) =>
              case findSubword (uOld, uNew) of
                SOME _ => (mAcc, gOld :: dAcc)
              | NONE => (IMap.insert (mAcc, id, (uOld, gOld)), dAcc))
              (IMap.empty, []) activeMap
          val newMap = IMap.insert (keptMap, nextId, (uNew, mh))
          val newPairs =
            IMap.foldli (fn (idOld, (uOld, _), acc) =>
              if idOld = nextId then
                pairsBetween (nextId, uNew, nextId, uNew) @ acc
              else
                pairsBetween (nextId, uNew, idOld, uOld)
                @ pairsBetween (idOld, uOld, nextId, uNew) @ acc)
              [] newMap
          val filteredPairs =
            if truncateAtDeg then
              List.filter (fn pr => #deg pr <= degLimit) newPairs
            else newPairs
          val heap' = hPushList (filteredPairs, heap)
        in
          (nextId + 1, newMap, heap', droppedPolys @ pending, maxDeg')
        end

      fun loop (nextId, activeMap, heap, pending, maxDegSeen, ovCount) =
        case pending of
          p :: restPending =>
            let
              val reducers = activeReducers activeMap
              val r = normalFormPrepped (fa, reducers, p)
            in
              if isZero r then
                loop (nextId, activeMap, heap, restPending, maxDegSeen, ovCount)
              else
                let
                  val degR = degree r
                in
                  if degR > degLimit then
                    if truncateAtDeg then
                      loop (nextId, activeMap, heap, restPending, maxDegSeen, ovCount)
                    else
                      E.Undetermined {
                        reason = "non-commutative Groebner basis exceeded maxGbDegree (" ^ Int.toString degLimit ^ ")",
                        partial = partialOf (activeMap, maxDegSeen, ovCount)
                      }
                  else if IMap.size activeMap >= maxPolys then
                    E.Undetermined {
                      reason = "non-commutative Groebner basis exceeded maxGbPolys (" ^ Int.toString maxPolys ^ ")",
                      partial = partialOf (activeMap, maxDegSeen, ovCount)
                    }
                  else
                    let
                      val (nid, amap, hp, pend, mdeg) =
                        addPoly (r, nextId, activeMap, heap, restPending, maxDegSeen)
                    in
                      loop (nid, amap, hp, pend, mdeg, ovCount)
                    end
                end
            end
        | [] =>
            (case hPop heap of
               NONE =>
                 let
                   val finalBasis = interreduce (fa, List.map #2 (IMap.values activeMap))
                 in
                   E.Decided {
                     basis = finalBasis,
                     maxDegreeReached = maxDegSeen,
                     overlapsProcessed = ovCount,
                     isReduced = true
                   }
                 end
             | SOME (pair, heapRest) =>
                 (case (IMap.find (activeMap, #id1 pair), IMap.find (activeMap, #id2 pair)) of
                    (SOME (_, f1), SOME (_, f2)) =>
                      if #deg pair > degLimit then
                        if truncateAtDeg then
                          (* Queue is min-ordered by degree, so all remaining pairs exceed degLimit *)
                          let
                            val finalBasis = interreduce (fa, List.map #2 (IMap.values activeMap))
                          in
                            E.Decided {
                              basis = finalBasis,
                              maxDegreeReached = maxDegSeen,
                              overlapsProcessed = ovCount,
                              isReduced = true
                            }
                          end
                        else
                          E.Undetermined {
                            reason = "Bergman overlap degree " ^ Int.toString (#deg pair)
                              ^ " exceeded maxGbDegree (" ^ Int.toString degLimit ^ ")",
                            partial = partialOf (activeMap, maxDegSeen, ovCount)
                          }
                      else if ovCount >= maxOverlaps then
                        E.Undetermined {
                          reason = "Bergman overlaps exceeded maxGbOverlaps (" ^ Int.toString maxOverlaps ^ ")",
                          partial = partialOf (activeMap, maxDegSeen, ovCount)
                        }
                      else
                        let
                          val ovCount' = ovCount + 1
                          val maxDeg' = Int.max (maxDegSeen, #deg pair)
                          val s = buildSPoly (fa, f1, f2, pair)
                          val r = normalFormPrepped (fa, activeReducers activeMap, s)
                        in
                          if isZero r then
                            loop (nextId, activeMap, heapRest, [], maxDeg', ovCount')
                          else
                            let val degR = degree r
                            in
                              if degR > degLimit then
                                if truncateAtDeg then
                                  loop (nextId, activeMap, heapRest, [], maxDeg', ovCount')
                                else
                                  E.Undetermined {
                                    reason = "reduced S-polynomial degree " ^ Int.toString degR
                                      ^ " exceeded maxGbDegree (" ^ Int.toString degLimit ^ ")",
                                    partial = partialOf (activeMap, maxDeg', ovCount')
                                  }
                              else if IMap.size activeMap >= maxPolys then
                                E.Undetermined {
                                  reason = "non-commutative Groebner basis exceeded maxGbPolys (" ^ Int.toString maxPolys ^ ")",
                                  partial = partialOf (activeMap, maxDeg', ovCount')
                                }
                              else
                                let
                                  val (nid, amap, hp, pend, mdeg) =
                                    addPoly (r, nextId, activeMap, heapRest, [], maxDeg')
                                in
                                  loop (nid, amap, hp, pend, mdeg, ovCount')
                                end
                            end
                        end
                  | _ => loop (nextId, activeMap, heapRest, [], maxDegSeen, ovCount)))
    in
      loop (0, IMap.empty, HEmpty, initList, 0, 0)
    end

  fun groebnerBasis (bdg : budget) (fa : 'k free_alg, gens : 'k nc_poly list)
      : ('k gb_result, 'k gb_partial) E.decision =
    runBergman (bdg, fa, gens, #maxGbDegree bdg, false)

  fun groebnerBasisToDegree (bdg : budget) (fa : 'k free_alg, gens : 'k nc_poly list, degBound : int)
      : 'k gb_result =
    if degBound < 0 then
      E.raiseError (E.Domain, "FpAlg.groebnerBasisToDegree", "negative degree bound")
    else if degBound > #maxGbDegree bdg then
      E.raiseError (E.Budget, "FpAlg.groebnerBasisToDegree",
        "degBound " ^ Int.toString degBound ^ " exceeds maxGbDegree " ^ Int.toString (#maxGbDegree bdg))
    else
      case runBergman (bdg, fa, gens, degBound, true) of
        E.Decided res => res
      | E.Undetermined {reason, ...} =>
          E.raiseError (E.Budget, "FpAlg.groebnerBasisToDegree", reason)

  fun fpAlgebra (bdg : budget) (fa : 'k free_alg, rels : 'k nc_poly list)
      : ('k fp_alg, 'k gb_partial) E.decision =
    case groebnerBasis bdg (fa, rels) of
      E.Decided res => E.Decided {fa = fa, basis = #basis res}
    | E.Undetermined u => E.Undetermined u

  fun fpAlgebraFromBasis (fa : 'k free_alg, gb : 'k nc_poly list) : 'k fp_alg =
    {fa = fa, basis = interreduce (fa, gb)}

  fun fpFreeAlg (alg : 'k fp_alg) : 'k free_alg = #fa alg
  fun fpBasis (alg : 'k fp_alg) : 'k nc_poly list = #basis alg

  fun fpReduce (alg : 'k fp_alg, p : 'k nc_poly) : 'k nc_poly =
    normalForm (#fa alg, #basis alg, p)

  fun fpEqual (alg : 'k fp_alg, p : 'k nc_poly, q : 'k nc_poly) : bool =
    isZero (fpReduce (alg, sub (#fa alg, p, q)))

  fun fpMul (alg : 'k fp_alg, p : 'k nc_poly, q : 'k nc_poly) : 'k nc_poly =
    fpReduce (alg, mul (#fa alg, p, q))

  (* ---- Aho-Corasick / Ufnarovskii prefix automaton for normal words ---- *)

  structure WordKey =
  struct
    type ord_key = word
    val compare = cmpLexAsc
  end
  structure WMap = OrdMapFn (WordKey)

  (* Automaton over reachable proper-prefix states of minimal forbidden leading words.
     `trans[s]` is a length-`n` vector with `SOME nextState` or `NONE` (forbidden). *)
  type prefix_dfa = {
    isZeroAlg : bool,
    numStates : int,
    numVars : int,
    trans : int option vector vector
  }

  fun buildPrefixDfa (alg : 'k fp_alg) : prefix_dfa =
    let
      val n = freeNumVars (#fa alg)
      val rawForbid =
        List.mapPartial (fn g =>
          case leadingTermOpt g of
            SOME (w, _) => SOME w
          | NONE => NONE) (#basis alg)
      val hasEmpty = List.exists (fn w => Vector.length w = 0) rawForbid
    in
      if hasEmpty then
        {isZeroAlg = true, numStates = 0, numVars = n, trans = Vector.fromList []}
      else
        let
          (* Keep minimal forbidden words (none contains another) *)
          val sortedForb = ListSort.sort (fn (u, v) =>
            case Int.compare (Vector.length u, Vector.length v) of
              EQUAL => cmpLexAsc (u, v)
            | c => c) rawForbid
          val forbid =
            List.foldl (fn (w, acc) =>
              if List.exists (fn u => Option.isSome (findSubword (w, u))) acc then acc
              else acc @ [w]) [] sortedForb
          (* Collect all proper prefixes of forbidden words, always including emptyWord *)
          val prefixMap0 = WMap.singleton (emptyWord, ())
          val prefixMap =
            List.foldl (fn (w, mp) =>
              let
                val lw = Vector.length w
                fun addPrefs (len, m) =
                  if len >= lw then m
                  else addPrefs (len + 1, WMap.insert (m, wordSlice (w, 0, len), ()))
              in
                addPrefs (1, mp)
              end) prefixMap0 forbid
          fun endsWithForbid (w : word) : bool =
            List.exists (fn f => hasSuffix (w, f)) forbid
          fun longestPrefixSuffix (w : word) : word =
            let
              val lw = Vector.length w
              fun go start =
                if start >= lw then emptyWord
                else
                  let val suf = wordSlice (w, start, lw - start)
                  in
                    if WMap.member (prefixMap, suf) then suf
                    else go (start + 1)
                  end
            in
              go 0
            end
          (* BFS from emptyWord to retain only reachable states *)
          fun bfs ([], stateMap, revStates, revTrans) =
                let
                  val states = List.rev revStates
                  val numS = List.length states
                  val transVec = Vector.fromList (List.rev revTrans)
                in
                  {isZeroAlg = false, numStates = numS, numVars = n, trans = transVec}
                end
            | bfs (w :: queue, stateMap, revStates, revTrans) =
                let
                  fun stepLetter (a, (qAcc, sMap, nextId, rowRev)) =
                    let
                      val wa = wordConcat (w, Vector.fromList [a])
                    in
                      if endsWithForbid wa then
                        (qAcc, sMap, nextId, NONE :: rowRev)
                      else
                        let val target = longestPrefixSuffix wa
                        in
                          case WMap.find (sMap, target) of
                            SOME tid => (qAcc, sMap, nextId, SOME tid :: rowRev)
                          | NONE =>
                              (qAcc @ [target], WMap.insert (sMap, target, nextId),
                               nextId + 1, SOME nextId :: rowRev)
                        end
                    end
                  fun loopA (a, st) =
                    if a >= n then st
                    else loopA (a + 1, stepLetter (a, st))
                  val (q', sMap', _, rowRev) =
                    loopA (0, (queue, stateMap, WMap.size stateMap, []))
                  val row = Vector.fromList (List.rev rowRev)
                in
                  bfs (q', sMap', w :: revStates, row :: revTrans)
                end
        in
          bfs ([emptyWord], WMap.singleton (emptyWord, 0), [], [])
        end
    end

  fun dfaIsAcyclic (dfa : prefix_dfa) : bool =
    if #isZeroAlg dfa then true
    else
      let
        val m = #numStates dfa
        val trans = #trans dfa
        (* Kahn's topological sort using in-degrees *)
        val indeg0 =
          let
            fun addEdges (s, mp) =
              if s >= m then mp
              else
                let
                  val row = Vector.sub (trans, s)
                  val mp' =
                    Vector.foldl (fn (NONE, acc) => acc
                                   | (SOME t, acc) =>
                                       let val prev = Option.getOpt (IMap.find (acc, t), 0)
                                       in IMap.insert (acc, t, prev + 1) end) mp row
                in
                  addEdges (s + 1, mp')
                end
          in
            addEdges (0, IMap.empty)
          end
        fun getIndeg (mp, s) = Option.getOpt (IMap.find (mp, s), 0)
        val initZero =
          let
            fun collect (s, acc) =
              if s >= m then acc
              else if getIndeg (indeg0, s) = 0 then collect (s + 1, s :: acc)
              else collect (s + 1, acc)
          in
            collect (0, [])
          end
        fun kahn ([], _, visited) = visited = m
          | kahn (s :: rest, indeg, visited) =
              let
                val row = Vector.sub (trans, s)
                val (indeg', rest') =
                  Vector.foldl (fn (NONE, st) => st
                                 | (SOME t, (im, q)) =>
                                     let val d = getIndeg (im, t) - 1
                                     in
                                       (IMap.insert (im, t, d),
                                        if d = 0 then t :: q else q)
                                     end) (indeg, rest) row
              in
                kahn (rest', indeg', visited + 1)
              end
      in
        kahn (initZero, indeg0, 0)
      end

  fun isFiniteDimensional (alg : 'k fp_alg) : bool =
    dfaIsAcyclic (buildPrefixDfa alg)

  fun hilbertSeries (bdg : budget) (alg : 'k fp_alg, maxDeg : int) : hilbert_series =
    if maxDeg < 0 then
      E.raiseError (E.Domain, "FpAlg.hilbertSeries", "negative maxDeg")
    else if maxDeg > #maxSeriesTerms (#math bdg) then
      E.raiseError (E.Budget, "FpAlg.hilbertSeries", "maxDeg exceeds maxSeriesTerms budget")
    else
      let
        val dfa = buildPrefixDfa alg
        val isFin = dfaIsAcyclic dfa
      in
        if #isZeroAlg dfa then
          {
            dims = Vector.tabulate (maxDeg + 1, fn _ => 0),
            rationalOpt = SOME (IntPoly.zero, IntPoly.one),
            isFiniteDim = true
          }
        else
          let
            val m = #numStates dfa
            val trans = #trans dfa
            val zeroI = IntInf.fromInt 0
            val oneI = IntInf.fromInt 1
            (* Step row vector v (length m) by adjacency matrix M of DFA *)
            fun stepVec (v : IntInf.int vector) : IntInf.int vector =
              let
                val acc0 = IMap.empty
                fun addS (s, mp) =
                  if s >= m then mp
                  else
                    let val vs = Vector.sub (v, s)
                    in
                      if vs = zeroI then addS (s + 1, mp)
                      else
                        let
                          val row = Vector.sub (trans, s)
                          val mp' =
                            Vector.foldl (fn (NONE, acc) => acc
                                           | (SOME t, acc) =>
                                               let val prev = Option.getOpt (IMap.find (acc, t), zeroI)
                                               in IMap.insert (acc, t, IntInf.+ (prev, vs)) end) mp row
                        in
                          addS (s + 1, mp')
                        end
                    end
                val resMap = addS (0, acc0)
              in
                Vector.tabulate (m, fn t => Option.getOpt (IMap.find (resMap, t), zeroI))
              end
            fun sumVec (v : IntInf.int vector) : IntInf.int =
              Vector.foldl IntInf.+ zeroI v
            val v0 = Vector.tabulate (m, fn i => if i = 0 then oneI else zeroI)
            val needDeg = Int.max (maxDeg, m - 1)
            fun genCounts (k, v, revAcc) =
              let val tot = sumVec v
              in
                if k >= needDeg then Vector.fromList (List.rev (tot :: revAcc))
                else genCounts (k + 1, stepVec v, tot :: revAcc)
              end
            val countsInf = genCounts (0, v0, [])
            val dims = Vector.tabulate (maxDeg + 1, fn k =>
              IntInf.toInt (Vector.sub (countsInf, k)))
            val ratOpt =
              if m > #maxMatrixDim (#math bdg) then NONE
              else
                let
                  (* Build m x m integer adjacency matrix M *)
                  val adjRows =
                    Vector.tabulate (m, fn s =>
                      let
                        val row = Vector.sub (trans, s)
                        val mp =
                          Vector.foldl (fn (NONE, acc) => acc
                                         | (SOME t, acc) =>
                                             let val prev = Option.getOpt (IMap.find (acc, t), zeroI)
                                             in IMap.insert (acc, t, IntInf.+ (prev, oneI)) end)
                            IMap.empty row
                      in
                        Vector.tabulate (m, fn t => Option.getOpt (IMap.find (mp, t), zeroI))
                      end)
                  val adjMat = IntMat.fromRows adjRows
                  val charP = IntMat.charPoly adjMat
                  (* qRaw(t) = det(I - t*M) = t^m * charP(1/t) *)
                  val qRaw = IntPoly.fromCoeffs
                    (Vector.tabulate (m + 1, fn i => IntPoly.coeff (charP, m - i)))
                  (* hTrunc(t) = sum_{k=0}^{m-1} countsInf[k] t^k *)
                  val hTrunc = IntPoly.fromCoeffs
                    (Vector.tabulate (m, fn k => Vector.sub (countsInf, k)))
                  val prodPQ = IntPoly.mul (hTrunc, qRaw)
                  val pRaw = IntPoly.fromCoeffs
                    (Vector.tabulate (m, fn k => IntPoly.coeff (prodPQ, k)))
                in
                  if IntPoly.isZero pRaw then
                    SOME (IntPoly.zero, IntPoly.one)
                  else
                    let
                      val g = IntPoly.gcd (pRaw, qRaw)
                      val pRed = Option.getOpt (IntPoly.exactDiv (pRaw, g), pRaw)
                      val qRed = Option.getOpt (IntPoly.exactDiv (qRaw, g), qRaw)
                      val (pFin, qFin) =
                        if IntInf.< (IntPoly.coeff (qRed, 0), zeroI) then
                          (IntPoly.neg pRed, IntPoly.neg qRed)
                        else (pRed, qRed)
                    in
                      SOME (pFin, qFin)
                    end
                end
          in
            {dims = dims, rationalOpt = ratOpt, isFiniteDim = isFin}
          end
      end

  fun monomialBasis (bdg : budget) (alg : 'k fp_alg) : word vector option =
    let
      val dfa = buildPrefixDfa alg
    in
      if not (dfaIsAcyclic dfa) then NONE
      else if #isZeroAlg dfa then SOME (Vector.fromList [])
      else
        let
          val maxDim = #maxAlgDim bdg
          val trans = #trans dfa
          val n = #numVars dfa
          val ord = freeOrder (#fa alg)
          (* BFS generating all normal words by length *)
          fun bfs ([], acc, _) =
                let val sorted = ListSort.sort (cmpWord ord) acc
                in SOME (Vector.fromList sorted) end
            | bfs ((w, s) :: queue, acc, count) =
                let
                  val row = Vector.sub (trans, s)
                  fun stepA (a, qAcc, aAcc, cnt) =
                    if a >= n then (qAcc, aAcc, cnt)
                    else
                      case Vector.sub (row, a) of
                        NONE => stepA (a + 1, qAcc, aAcc, cnt)
                      | SOME t =>
                          if cnt >= maxDim then
                            E.raiseError (E.Budget, "FpAlg.monomialBasis",
                              "quotient dimension exceeds maxAlgDim (" ^ Int.toString maxDim ^ ")")
                          else
                            let val wa = wordConcat (w, Vector.fromList [a])
                            in stepA (a + 1, (wa, t) :: qAcc, wa :: aAcc, cnt + 1) end
                  val (nextLayer, acc', count') = stepA (0, [], acc, count)
                in
                  bfs (queue @ List.rev nextLayer, acc', count')
                end
        in
          if maxDim < 1 then
            E.raiseError (E.Budget, "FpAlg.monomialBasis",
              "quotient dimension exceeds maxAlgDim (" ^ Int.toString maxDim ^ ")")
          else
            bfs ([(emptyWord, 0)], [emptyWord], 1)
        end
    end

  fun toFiniteQuotient (bdg : budget) (alg : 'k fp_alg) : 'k finite_quotient option =
    case monomialBasis bdg alg of
      NONE => NONE
    | SOME basisVec =>
        let
          val fa = #fa alg
          val r = #ring (#ctx fa)
          val zeroK = #zero r
          val oneK = #one r
          val isZeroK = #isZero r
          val d = Vector.length basisVec
          val idxMap =
            Vector.foldli (fn (i, w, mp) => WMap.insert (mp, w, i)) WMap.empty basisVec
          fun toCoords (p : 'k nc_poly) : 'k vector =
            let
              val nf = fpReduce (alg, p)
              val coeffMap =
                List.foldl (fn ((w, c), mp) =>
                  case WMap.find (idxMap, w) of
                    SOME i => IMap.insert (mp, i, c)
                  | NONE => mp) IMap.empty nf
            in
              Vector.tabulate (d, fn i => Option.getOpt (IMap.find (coeffMap, i), zeroK))
            end
          fun fromCoords (cs : 'k vector) : 'k nc_poly =
            if Vector.length cs <> d then
              E.raiseError (E.DimensionMismatch, "FpAlg.toFiniteQuotient.fromCoords",
                "coordinate vector length mismatch")
            else
              let
                val terms =
                  Vector.foldli (fn (i, c, acc) =>
                    if isZeroK c then acc else (Vector.sub (basisVec, i), c) :: acc) [] cs
              in
                canonicalizeTerms (fa, terms)
              end
          val oneCoords = toCoords (one fa)
          (* Right-multiplication table `mulTables[j]` has row `i` = coords(w_i * w_j) *)
          val mulTables =
            Vector.tabulate (d, fn j =>
              let val pj = [(Vector.sub (basisVec, j), oneK)]
              in
                Vector.tabulate (d, fn i =>
                  let val pi = [(Vector.sub (basisVec, i), oneK)]
                  in toCoords (fpMul (alg, pi, pj)) end)
              end)
        in
          SOME {
            dim = d,
            monomialBasis = basisVec,
            mulTables = mulTables,
            oneCoords = oneCoords,
            toCoords = toCoords,
            fromCoords = fromCoords
          }
        end

  (* ---- PBW / G-algebras ---- *)

  fun pbwAlgebra (ctx : 'k RC.field_ctx, spec : 'k pbw_spec) : 'k pbw_alg =
    let
      val vars = #vars spec
      val n = Vector.length vars
      val ord = #order spec
      val qMat = #qScalars spec
      val tails = #tails spec
      val r = #ring ctx
      val isZeroK = #isZero r
      val oneK = #one r
      val negK = #neg r
      val fa = freeAlgebra (ctx, vars, ord)
      val () =
        if Vector.length qMat <> n orelse Vector.length tails <> n then
          E.raiseError (E.DimensionMismatch, "FpAlg.pbwAlgebra", "qScalars or tails row count mismatch")
        else
          let
            fun chk i =
              if i >= n then ()
              else if Vector.length (Vector.sub (qMat, i)) <> n orelse
                      Vector.length (Vector.sub (tails, i)) <> n then
                E.raiseError (E.DimensionMismatch, "FpAlg.pbwAlgebra", "qScalars or tails column count mismatch")
              else chk (i + 1)
          in chk 0 end

      (* Build rules g_{ji} = x_j * x_i - q_{ji} * x_i * x_j - d_{ji} for j > i *)
      fun buildRules (j, acc) =
        if j >= n then List.rev acc
        else
          let
            fun inner (i, a2) =
              if i >= j then a2
              else
                let
                  val wji = Vector.fromList [j, i]
                  val wij = Vector.fromList [i, j]
                  val qji = Vector.sub (Vector.sub (qMat, j), i)
                  val dji = Vector.sub (Vector.sub (tails, j), i)
                  val () =
                    if isZeroK qji then
                      E.raiseError (E.Domain, "FpAlg.pbwAlgebra", "commutation scalar q_{ji} must be nonzero")
                    else ()
                  val () =
                    if cmpWord ord (wji, wij) <> GREATER then
                      E.raiseError (E.Domain, "FpAlg.pbwAlgebra",
                        "monomial order must satisfy x_j * x_i > x_i * x_j for j > i")
                    else ()
                  val () =
                    case leadingTermOpt dji of
                      NONE => ()
                    | SOME (wTail, _) =>
                        if cmpWord ord (wTail, wij) <> LESS then
                          E.raiseError (E.Domain, "FpAlg.pbwAlgebra",
                            "PBW tail d_{ji} must be strictly below x_i * x_j")
                        else ()
                  val leadTerms = canonicalizeTerms (fa, [(wji, oneK), (wij, negK qji)])
                  val rule = sub (fa, leadTerms, dji)
                in
                  inner (i + 1, ((j, i), rule) :: a2)
                end
          in
            buildRules (j + 1, inner (0, acc))
          end
      val indexedRules = buildRules (0, [])
      val rules = List.map #2 indexedRules
      val reducers = prepReducers (fa, rules)
      fun findRule (j, i) =
        case List.find (fn ((a, b), _) => a = j andalso b = i) indexedRules of
          SOME (_, g) => g
        | NONE => []
      (* Verify Levandovskyy-Schoenemann non-degeneracy (Jacobi overlap) for all k > j > i *)
      fun verifyTriples k =
        if k >= n then ()
        else
          let
            fun loopJ j =
              if j >= k then ()
              else
                let
                  fun loopI i =
                    if i >= j then ()
                    else
                      let
                        val gkj = findRule (k, j)
                        val gji = findRule (j, i)
                        val s = sub (fa, mul (fa, gkj, var (fa, i)), mul (fa, var (fa, k), gji))
                        val nf = normalFormPrepped (fa, reducers, s)
                      in
                        if isZero nf then loopI (i + 1)
                        else
                          E.raiseError (E.Domain, "FpAlg.pbwAlgebra",
                            "PBW non-degeneracy (Jacobi overlap) failed on triple ("
                            ^ Int.toString i ^ "," ^ Int.toString j ^ "," ^ Int.toString k ^ ")")
                      end
                in
                  loopI 0; loopJ (j + 1)
                end
          in
            loopJ 0; verifyTriples (k + 1)
          end
      val () = verifyTriples 0
    in
      {fa = fa, rules = rules}
    end

  fun weylAlgebra (ctx : 'k RC.field_ctx, n : int) : 'k pbw_alg =
    if n < 1 then
      E.raiseError (E.Domain, "FpAlg.weylAlgebra", "rank n must be >= 1")
    else
      let
        val m = 2 * n
        val r = #ring ctx
        val oneK = #one r
        val vars = Vector.tabulate (m, fn i =>
          if i < n then "x" ^ Int.toString (i + 1)
          else "d" ^ Int.toString (i - n + 1))
        val fa = freeAlgebra (ctx, vars, DegLex)
        val qScalars = Vector.tabulate (m, fn _ => Vector.tabulate (m, fn _ => oneK))
        val tails = Vector.tabulate (m, fn j =>
          Vector.tabulate (m, fn i =>
            if j = n + i then one fa else zero fa))
      in
        pbwAlgebra (ctx, {vars = vars, order = DegLex, qScalars = qScalars, tails = tails})
      end

  fun pbwFreeAlg (alg : 'k pbw_alg) : 'k free_alg = #fa alg

  fun pbwNormalize (alg : 'k pbw_alg, p : 'k nc_poly) : 'k nc_poly =
    normalForm (#fa alg, #rules alg, p)

  fun pbwMul (alg : 'k pbw_alg, p : 'k nc_poly, q : 'k nc_poly) : 'k nc_poly =
    pbwNormalize (alg, mul (#fa alg, p, q))

  fun wordToExp (n : int, w : word) : int vector =
    let
      val mp =
        Vector.foldl (fn (idx, acc) =>
          let val prev = Option.getOpt (IMap.find (acc, idx), 0)
          in IMap.insert (acc, idx, prev + 1) end) IMap.empty w
    in
      Vector.tabulate (n, fn i => Option.getOpt (IMap.find (mp, i), 0))
    end

  fun expToWord (e : int vector) : word =
    let
      val n = Vector.length e
      fun build (i, revAcc) =
        if i >= n then Vector.fromList (List.rev revAcc)
        else
          let
            fun rep (c, acc) = if c <= 0 then acc else rep (c - 1, i :: acc)
          in
            build (i + 1, rep (Vector.sub (e, i), revAcc))
          end
    in
      build (0, [])
    end

  fun expDivides (a : int vector, b : int vector) : bool =
    let
      val n = Vector.length a
      fun loop i =
        if i >= n then true
        else Vector.sub (a, i) <= Vector.sub (b, i) andalso loop (i + 1)
    in
      loop 0
    end

  fun expSub (b : int vector, a : int vector) : int vector =
    Vector.tabulate (Vector.length a, fn i => Vector.sub (b, i) - Vector.sub (a, i))

  fun expLcm (a : int vector, b : int vector) : int vector =
    Vector.tabulate (Vector.length a, fn i => Int.max (Vector.sub (a, i), Vector.sub (b, i)))

  fun expDeg (e : int vector) : int = Vector.foldl op+ 0 e

  fun pbwLeftNormalForm (alg : 'k pbw_alg, basis : (int vector * 'k nc_poly) list, p : 'k nc_poly) : 'k nc_poly =
    let
      val fa = #fa alg
      val n = freeNumVars fa
      val ctx = #ctx fa
      val oneK = #one (#ring ctx)
      val divF = #divF ctx
      fun findDiv (e : int vector, bs : (int vector * 'k nc_poly) list) =
        case bs of
          [] => NONE
        | (eb, g) :: rest =>
            if expDivides (eb, e) then SOME (eb, g)
            else findDiv (e, rest)
      fun reduce (cur, remRev) =
        case cur of
          [] => List.rev remRev
        | (w, c) :: tail =>
            let val ew = wordToExp (n, w)
            in
              case findDiv (ew, basis) of
                NONE => reduce (tail, (w, c) :: remRev)
              | SOME (eb, g) =>
                  let
                    val diffW = expToWord (expSub (ew, eb))
                    val prod = pbwMul (alg, [(diffW, oneK)], g)
                  in
                    case prod of
                      [] => reduce (tail, (w, c) :: remRev)
                    | (_, lcProd) :: _ =>
                        let
                          val factor = divF (c, lcProd)
                          val next = sub (fa, cur, scale (fa, factor, prod))
                        in
                          reduce (next, remRev)
                        end
                  end
            end
    in
      reduce (pbwNormalize (alg, p), [])
    end

  fun pbwLeftGroebnerBasis (bdg : budget) (alg : 'k pbw_alg, gens : 'k nc_poly list)
      : ('k gb_result, 'k gb_partial) E.decision =
    let
      val fa = #fa alg
      val n = freeNumVars fa
      val oneK = #one (#ring (#ctx fa))
      val maxDeg = #maxGbDegree bdg
      val maxPolys = #maxGbPolys bdg
      val maxOverlaps = #maxGbOverlaps bdg

      fun expOfPoly p =
        case leadingTermOpt p of
          SOME (w, _) => wordToExp (n, w)
        | NONE => Vector.tabulate (n, fn _ => 0)

      val normGens =
        List.mapPartial (fn g =>
          let val ng = pbwNormalize (alg, g)
          in if isZero ng then NONE else SOME (monic (fa, ng)) end) gens

      fun makePairs (newId, newExp, activeMap) =
        IMap.foldli (fn (oldId, (oldExp, _), acc) =>
          if oldId = newId then acc
          else
            let val lcmE = expLcm (newExp, oldExp)
            in
              {deg = expDeg lcmE, id1 = oldId, id2 = newId, kind = 0, k = 0} :: acc
            end) [] activeMap

      fun partialOf (activeMap : (int vector * 'k nc_poly) IMap.map, maxDegSeen : int, ovCount : int) : 'k gb_partial =
        {
          partialBasis = List.map (fn (_, p) => p) (IMap.values activeMap),
          degreeReached = maxDegSeen,
          overlapsProcessed = ovCount
        }

      fun interreduceLeft (polys : 'k nc_poly list) : 'k nc_poly list =
        let
          val ord = #order fa
          fun pass (beforeRev, [], changed) =
                let val next = List.rev beforeRev
                in if changed then pass ([], next, false) else next end
            | pass (beforeRev, g :: after, changed) =
                let
                  val others = List.map (fn p => (expOfPoly p, p)) (List.revAppend (beforeRev, after))
                  val r = pbwLeftNormalForm (alg, others, g)
                in
                  if isZero r then pass (beforeRev, after, true)
                  else
                    let
                      val mr = monic (fa, r)
                      val same =
                        List.length mr = List.length g andalso
                        ListPair.all (fn ((w1, c1), (w2, c2)) =>
                          wordEqual (w1, w2) andalso #equal (#ring (#ctx fa)) (c1, c2)) (mr, g)
                    in
                      pass (mr :: beforeRev, after, changed orelse not same)
                    end
                end
          val red = pass ([], polys, false)
        in
          ListSort.sort (fn (p1, p2) =>
            case (leadingTermOpt p1, leadingTermOpt p2) of
              (SOME (w1, _), SOME (w2, _)) => cmpWord ord (w1, w2)
            | _ => EQUAL) red
        end

      fun loop (nextId, activeMap, heap, pending, maxDegSeen, ovCount) =
        case pending of
          p :: restP =>
            let
              val r = pbwLeftNormalForm (alg, IMap.values activeMap, p)
            in
              if isZero r then
                loop (nextId, activeMap, heap, restP, maxDegSeen, ovCount)
              else
                let val degR = degree r
                in
                  if degR > maxDeg then
                    E.Undetermined {
                      reason = "PBW left Groebner basis exceeded maxGbDegree",
                      partial = partialOf (activeMap, maxDegSeen, ovCount)
                    }
                  else if IMap.size activeMap >= maxPolys then
                    E.Undetermined {
                      reason = "PBW left Groebner basis exceeded maxGbPolys",
                      partial = partialOf (activeMap, maxDegSeen, ovCount)
                    }
                  else
                    let
                      val mr = monic (fa, r)
                      val er = expOfPoly mr
                      val active' = IMap.insert (activeMap, nextId, (er, mr))
                      val heap' = hPushList (makePairs (nextId, er, active'), heap)
                    in
                      loop (nextId + 1, active', heap', restP, Int.max (maxDegSeen, degR), ovCount)
                    end
                end
            end
        | [] =>
            (case hPop heap of
               NONE =>
                 E.Decided {
                   basis = interreduceLeft (List.map #2 (IMap.values activeMap)),
                   maxDegreeReached = maxDegSeen,
                   overlapsProcessed = ovCount,
                   isReduced = true
                 }
             | SOME (pair, heapRest) =>
                 if #deg pair > maxDeg then
                   E.Undetermined {
                     reason = "PBW left S-polynomial degree exceeded maxGbDegree",
                     partial = partialOf (activeMap, maxDegSeen, ovCount)
                   }
                 else if ovCount >= maxOverlaps then
                   E.Undetermined {
                     reason = "PBW left S-polynomial count exceeded maxGbOverlaps",
                     partial = partialOf (activeMap, maxDegSeen, ovCount)
                   }
                 else
                   (case (IMap.find (activeMap, #id1 pair), IMap.find (activeMap, #id2 pair)) of
                      (SOME (e1, f1), SOME (e2, f2)) =>
                        let
                          val lcmE = expLcm (e1, e2)
                          val m1 = [(expToWord (expSub (lcmE, e1)), oneK)]
                          val m2 = [(expToWord (expSub (lcmE, e2)), oneK)]
                          val pf1 = pbwMul (alg, m1, f1)
                          val pf2 = pbwMul (alg, m2, f2)
                          val s =
                            case (pf1, pf2) of
                              ((_, c1) :: _, (_, c2) :: _) =>
                                sub (fa, scale (fa, c2, pf1), scale (fa, c1, pf2))
                            | _ => []
                          val r = pbwLeftNormalForm (alg, IMap.values activeMap, s)
                          val ov' = ovCount + 1
                          val mdeg' = Int.max (maxDegSeen, #deg pair)
                        in
                          if isZero r then
                            loop (nextId, activeMap, heapRest, [], mdeg', ov')
                          else
                            let val degR = degree r
                            in
                              if degR > maxDeg then
                                E.Undetermined {
                                  reason = "PBW reduced left S-poly degree exceeded maxGbDegree",
                                  partial = partialOf (activeMap, mdeg', ov')
                                }
                              else if IMap.size activeMap >= maxPolys then
                                E.Undetermined {
                                  reason = "PBW left Groebner basis exceeded maxGbPolys",
                                  partial = partialOf (activeMap, mdeg', ov')
                                }
                              else
                                let
                                  val mr = monic (fa, r)
                                  val er = expOfPoly mr
                                  val active' = IMap.insert (activeMap, nextId, (er, mr))
                                  val heap' = hPushList (makePairs (nextId, er, active'), heapRest)
                                in
                                  loop (nextId + 1, active', heap', [], Int.max (mdeg', degR), ov')
                                end
                            end
                        end
                    | _ => loop (nextId, activeMap, heapRest, [], maxDegSeen, ovCount)))
    in
      loop (0, IMap.empty, HEmpty, normGens, 0, 0)
    end

  (* ---- Exterior (Grassmann) algebra Lambda(K^n) ---- *)

  fun pow2 (n : int) : int =
    let
      fun go (k, acc) = if k <= 0 then acc else go (k - 1, acc * 2)
    in
      go (n, 1)
    end

  fun popcount (mask : int) : int =
    let
      fun go (w, acc) =
        if w = 0w0 then acc
        else go (Word.andb (w, Word.- (w, 0w1)), acc + 1)
    in
      go (Word.fromInt mask, 0)
    end

  (* Number of inversions `(i in A, j in B, i > j)` for disjoint bitmasks `A, B`. *)
  fun wedgeSignOdd (a : int, b : int) : bool =
    let
      val wa = Word.fromInt a
      val wb = Word.fromInt b
      fun go (remA, swaps) =
        if remA = 0w0 then swaps mod 2 = 1
        else
          let
            val lowBit = Word.andb (remA, Word.- (0w0, remA))
            (* Bits strictly below lowBit are `lowBit - 1` *)
            val belowMask = Word.- (lowBit, 0w1)
            val hits = popcount (Word.toInt (Word.andb (wb, belowMask)))
          in
            go (Word.xorb (remA, lowBit), swaps + hits)
          end
    in
      go (wa, 0)
    end

  fun exteriorAlgebra (bdg : budget) (ctx : 'k RC.field_ctx, n : int) : 'k exterior_alg =
    if n < 0 then
      E.raiseError (E.Domain, "FpAlg.exteriorAlgebra", "rank must be non-negative")
    else if n > #maxCliffordDim bdg then
      E.raiseError (E.Budget, "FpAlg.exteriorAlgebra",
        "exterior rank " ^ Int.toString n ^ " exceeds maxCliffordDim (" ^ Int.toString (#maxCliffordDim bdg) ^ ")")
    else
      {ctx = ctx, rank = n, dim = pow2 n}

  fun exteriorRank (ea : 'k exterior_alg) : int = #rank ea
  fun exteriorDim (ea : 'k exterior_alg) : int = #dim ea

  fun exteriorWedge (ea : 'k exterior_alg, x : 'k vector, y : 'k vector) : 'k vector =
    let
      val d = #dim ea
      val r = #ring (#ctx ea)
      val zeroK = #zero r
      val isZeroK = #isZero r
      val addK = #add r
      val mulK = #mul r
      val negK = #neg r
      val () =
        if Vector.length x <> d orelse Vector.length y <> d then
          E.raiseError (E.DimensionMismatch, "FpAlg.exteriorWedge", "coordinate length mismatch")
        else ()
      val nzX =
        Vector.foldli (fn (i, c, acc) => if isZeroK c then acc else (i, c) :: acc) [] x
      val nzY =
        Vector.foldli (fn (j, c, acc) => if isZeroK c then acc else (j, c) :: acc) [] y
      val accMap =
        List.foldl (fn ((a, ca), mp) =>
          List.foldl (fn ((b, cb), m2) =>
            if Word.andb (Word.fromInt a, Word.fromInt b) <> 0w0 then m2
            else
              let
                val mask = Word.toInt (Word.orb (Word.fromInt a, Word.fromInt b))
                val prod = mulK (ca, cb)
                val signed = if wedgeSignOdd (a, b) then negK prod else prod
                val prev = Option.getOpt (IMap.find (m2, mask), zeroK)
              in
                IMap.insert (m2, mask, addK (prev, signed))
              end) mp nzY) IMap.empty nzX
    in
      Vector.tabulate (d, fn m => Option.getOpt (IMap.find (accMap, m), zeroK))
    end

  fun exteriorGradePart (ea : 'k exterior_alg, x : 'k vector, k : int) : 'k vector =
    let
      val d = #dim ea
      val zeroK = #zero (#ring (#ctx ea))
      val () =
        if Vector.length x <> d then
          E.raiseError (E.DimensionMismatch, "FpAlg.exteriorGradePart", "coordinate length mismatch")
        else ()
    in
      Vector.tabulate (d, fn m =>
        if popcount m = k then Vector.sub (x, m) else zeroK)
    end

  fun exteriorToMulTables (ea : 'k exterior_alg) : 'k MatCtx.mat vector =
    let
      val d = #dim ea
      val r = #ring (#ctx ea)
      val zeroK = #zero r
      val oneK = #one r
      val negOneK = #neg r oneK
    in
      Vector.tabulate (d, fn b =>
        Vector.tabulate (d, fn a =>
          if Word.andb (Word.fromInt a, Word.fromInt b) <> 0w0 then
            Vector.tabulate (d, fn _ => zeroK)
          else
            let
              val c = Word.toInt (Word.orb (Word.fromInt a, Word.fromInt b))
              val v = if wedgeSignOdd (a, b) then negOneK else oneK
            in
              Vector.tabulate (d, fn k => if k = c then v else zeroK)
            end))
    end
end
