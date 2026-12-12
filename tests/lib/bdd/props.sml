(* libraries: test/unit test/property *)
(* QuickCheck property tests for lib/bdd: differential verification against
   exact brute-force truth tables over up to 8 variables for all connectives,
   card, restrict, exists, forall, support, impliedUnits, satOne, satCount,
   weightedMax, foldModels, and reorderSift semantics preservation. *)
structure BddProps =
struct
  (* ---- Random boolean formula AST ---- *)

  datatype formula =
      FZero
    | FOne
    | FVar of int
    | FNeg of formula
    | FConj of formula * formula
    | FDisj of formula * formula
    | FXor of formula * formula
    | FIff of formula * formula
    | FImp of formula * formula
    | FIte of formula * formula * formula
    | FCard of (int * int) list * formula list

  fun showFormula f =
    case f of
      FZero => "0"
    | FOne => "1"
    | FVar v => "x" ^ Int.toString v
    | FNeg a => "(~" ^ showFormula a ^ ")"
    | FConj (a, b) => "(" ^ showFormula a ^ " /\\ " ^ showFormula b ^ ")"
    | FDisj (a, b) => "(" ^ showFormula a ^ " \\/ " ^ showFormula b ^ ")"
    | FXor (a, b) => "(" ^ showFormula a ^ " # " ^ showFormula b ^ ")"
    | FIff (a, b) => "(" ^ showFormula a ^ " <=> " ^ showFormula b ^ ")"
    | FImp (a, b) => "(" ^ showFormula a ^ " => " ^ showFormula b ^ ")"
    | FIte (a, b, c) => "ite(" ^ showFormula a ^ ", " ^ showFormula b ^ ", " ^ showFormula c ^ ")"
    | FCard (rs, fs) =>
        "card(" ^ Show.list (Show.pair (Show.int, Show.int)) rs ^ ", "
        ^ Show.list showFormula fs ^ ")"

  (* ---- Brute-force truth-table oracle (bits 0..n-1 in mask) ---- *)

  fun bitSet (mask : int, v : int) : bool =
    Word.andb (Word.>> (Word.fromInt mask, Word.fromInt v), 0w1) <> 0w0

  fun setBit (mask : int, v : int, b : bool) : int =
    let
      val bit = Word.<< (0w1, Word.fromInt v)
      val w = Word.fromInt mask
    in
      Word.toInt (if b then Word.orb (w, bit) else Word.andb (w, Word.notb bit))
    end

  fun pow2Int n =
    Word.toInt (Word.<< (0w1, Word.fromInt n))

  fun truthTable (n : int, f : formula) : bool vector =
    let
      val total = pow2Int n
      fun eval f =
        case f of
          FZero => Vector.tabulate (total, fn _ => false)
        | FOne => Vector.tabulate (total, fn _ => true)
        | FVar v => Vector.tabulate (total, fn m => bitSet (m, v))
        | FNeg a => Vector.map not (eval a)
        | FConj (a, b) =>
            let val ta = eval a val tb = eval b
            in Vector.tabulate (total, fn m => Vector.sub (ta, m) andalso Vector.sub (tb, m)) end
        | FDisj (a, b) =>
            let val ta = eval a val tb = eval b
            in Vector.tabulate (total, fn m => Vector.sub (ta, m) orelse Vector.sub (tb, m)) end
        | FXor (a, b) =>
            let val ta = eval a val tb = eval b
            in Vector.tabulate (total, fn m => Vector.sub (ta, m) <> Vector.sub (tb, m)) end
        | FIff (a, b) =>
            let val ta = eval a val tb = eval b
            in Vector.tabulate (total, fn m => Vector.sub (ta, m) = Vector.sub (tb, m)) end
        | FImp (a, b) =>
            let val ta = eval a val tb = eval b
            in Vector.tabulate (total, fn m => (not (Vector.sub (ta, m))) orelse Vector.sub (tb, m)) end
        | FIte (a, b, c) =>
            let val ta = eval a val tb = eval b val tc = eval c
            in Vector.tabulate (total, fn m => if Vector.sub (ta, m) then Vector.sub (tb, m) else Vector.sub (tc, m)) end
        | FCard (rs, fs) =>
            let
              val ts = List.map eval fs
              val counts = Array.array (total, 0)
              val () =
                List.app
                  (fn t =>
                     let
                       fun add m =
                         if m = total then ()
                         else (if Vector.sub (t, m) then Array.update (counts, m, Array.sub (counts, m) + 1) else ();
                               add (m + 1))
                     in add 0 end)
                  ts
            in
              Vector.tabulate (total, fn m =>
                let val c = Array.sub (counts, m)
                in List.exists (fn (lo, hi) => lo <= c andalso c <= hi) rs end)
            end
    in
      eval f
    end

  fun buildBdd (m : Bdd.manager, f : formula) : Bdd.node =
    case f of
      FZero => Bdd.zero m
    | FOne => Bdd.one m
    | FVar v => Bdd.var (m, v)
    | FNeg a => Bdd.neg (m, buildBdd (m, a))
    | FConj (a, b) => Bdd.conj (m, buildBdd (m, a), buildBdd (m, b))
    | FDisj (a, b) => Bdd.disj (m, buildBdd (m, a), buildBdd (m, b))
    | FXor (a, b) => Bdd.xor (m, buildBdd (m, a), buildBdd (m, b))
    | FIff (a, b) => Bdd.iff (m, buildBdd (m, a), buildBdd (m, b))
    | FImp (a, b) => Bdd.imp (m, buildBdd (m, a), buildBdd (m, b))
    | FIte (a, b, c) => Bdd.ite (m, buildBdd (m, a), buildBdd (m, b), buildBdd (m, c))
    | FCard (rs, fs) => Bdd.card (m, rs, List.map (fn e => buildBdd (m, e)) fs)

  (* Build truth table from BDD via foldModels (also verifies no duplicate models) *)
  fun bddTruthTable (m : Bdd.manager, n : int, b : Bdd.node) : bool vector option =
    let
      val total = pow2Int n
      val arr = Array.array (total, false)
      val dup = ref false
      val vars = List.tabulate (n, fn i => i)
      val () =
        Bdd.foldModels (m, vars, b)
          (fn (mdl, ()) =>
             let
               val mask =
                 List.foldl (fn ((v, bit), acc) => if bit then setBit (acc, v, true) else acc) 0 mdl
             in
               if Array.sub (arr, mask) then dup := true
               else Array.update (arr, mask, true)
             end)
          ()
    in
      if !dup then NONE else SOME (Array.vector arr)
    end

  fun bddMatchesTable (m, n, b, tbl) =
    case bddTruthTable (m, n, b) of
      NONE => false
    | SOME bTbl => bTbl = tbl

  fun evalBddAtMask (m, n, b, mask) =
    let
      fun go (v, cur) =
        if v = n then cur
        else go (v + 1, Bdd.restrict (m, cur, v, bitSet (mask, v)))
      val r = go (0, b)
    in
      if Bdd.isOne (m, r) then SOME true
      else if Bdd.isZero (m, r) then SOME false
      else NONE
    end

  (* ---- Generators ---- *)

  fun genFormula (n : int, depth : int) : formula Gen.gen =
    let
      val leaf =
        if n <= 0 then Gen.oneOf [Gen.return FZero, Gen.return FOne]
        else
          Gen.frequency
            [(1, Gen.return FZero),
             (1, Gen.return FOne),
             (6, Gen.map FVar (Gen.intRange (0, n - 1)))]
    in
      if depth <= 0 then leaf
      else
        let
          val sub = genFormula (n, depth - 1)
          val sub2 = if depth <= 1 then leaf else genFormula (n, depth - 2)
          val genCard =
            Gen.bind (Gen.listOf (Gen.intRange (0, 5)) sub2)
              (fn fs =>
                 let val k = List.length fs
                 in
                   Gen.map (fn rs => FCard (rs, fs))
                     (Gen.listOf (Gen.intRange (0, 3))
                        (Gen.pair (Gen.intRange (~1, k + 1), Gen.intRange (~1, k + 1))))
                 end)
        in
          Gen.frequency
            [(3, leaf),
             (2, Gen.map FNeg sub),
             (3, Gen.map2 FConj (sub, sub)),
             (3, Gen.map2 FDisj (sub, sub)),
             (2, Gen.map2 FXor (sub, sub)),
             (2, Gen.map2 FIff (sub, sub)),
             (2, Gen.map2 FImp (sub, sub)),
             (2, Gen.map FIte (Gen.triple (sub, sub, sub))),
             (2, genCard)]
        end
    end

  fun genNoCardFormula (n : int, depth : int) : formula Gen.gen =
    let
      val leaf =
        if n <= 0 then Gen.oneOf [Gen.return FZero, Gen.return FOne]
        else
          Gen.frequency
            [(1, Gen.return FZero),
             (1, Gen.return FOne),
             (6, Gen.map FVar (Gen.intRange (0, n - 1)))]
    in
      if depth <= 0 then leaf
      else
        let val sub = genNoCardFormula (n, depth - 1)
        in
          Gen.frequency
            [(3, leaf),
             (2, Gen.map FNeg sub),
             (3, Gen.map2 FConj (sub, sub)),
             (3, Gen.map2 FDisj (sub, sub)),
             (2, Gen.map2 FXor (sub, sub)),
             (2, Gen.map2 FIff (sub, sub)),
             (2, Gen.map2 FImp (sub, sub)),
             (2, Gen.map FIte (Gen.triple (sub, sub, sub)))]
        end
    end

  fun genNF maxN depth =
    Gen.bind (Gen.intRange (1, maxN)) (fn n => Gen.map (fn f => (n, f)) (genFormula (n, depth)))

  fun sortUniqueInts xs =
    let
      fun insert (x, []) = [x]
        | insert (x, y :: ys) =
            if x < y then x :: y :: ys
            else if x = y then y :: ys
            else y :: insert (x, ys)
    in
      List.foldl insert [] xs
    end

  (* ---- Property 1: All connectives, ITE, terminals, and restrict ---- *)

  fun propConnectives () =
    let
      val g =
        Gen.bind (Gen.intRange (1, 8))
          (fn n =>
             Gen.triple (Gen.return n, genNoCardFormula (n, 4), Gen.intRange (0, pow2Int n - 1)))
      val show = Show.triple (Show.int, showFormula, Show.int)
    in
      Prop.forAllGen (g, show) (fn (n, f, sampleMask) =>
        let
          val m = Bdd.create ()
          val b = buildBdd (m, f)
          val tbl = truthTable (n, f)
          val allFalse = Vector.foldl (fn (x, a) => a andalso not x) true tbl
          val allTrue = Vector.foldl (fn (x, a) => a andalso x) true tbl
        in
          Prop.holds
            (bddMatchesTable (m, n, b, tbl)
             andalso Bdd.isZero (m, b) = allFalse
             andalso Bdd.isOne (m, b) = allTrue
             andalso evalBddAtMask (m, n, b, sampleMask) = SOME (Vector.sub (tbl, sampleMask)))
        end)
    end

  (* ---- Property 2: Canonical identity (`same` iff identical truth tables) ---- *)

  fun propCanonicalSame () =
    let
      val g =
        Gen.bind (Gen.intRange (1, 6))
          (fn n =>
             Gen.triple (Gen.return n, genFormula (n, 3), genFormula (n, 3)))
      val show = Show.triple (Show.int, showFormula, showFormula)
    in
      Prop.forAllGen (g, show) (fn (n, f1, f2) =>
        let
          val m = Bdd.create ()
          val b1 = buildBdd (m, f1)
          val b2 = buildBdd (m, f2)
          val t1 = truthTable (n, f1)
          val t2 = truthTable (n, f2)
        in
          Prop.holds (Bdd.same (b1, b2) = (t1 = t2))
        end)
    end

  (* ---- Property 3: Cardinality constraints vs brute force ---- *)

  fun propCard () =
    let
      val g =
        Gen.bind (Gen.intRange (1, 7))
          (fn n =>
             Gen.bind (Gen.listOf (Gen.intRange (0, 6)) (genNoCardFormula (n, 2)))
               (fn fs =>
                  let val k = List.length fs
                  in
                    Gen.map
                      (fn rs => (n, rs, fs))
                      (Gen.listOf (Gen.intRange (0, 4))
                         (Gen.pair (Gen.intRange (~2, k + 2), Gen.intRange (~2, k + 2))))
                  end))
      val show =
        Show.triple (Show.int, Show.list (Show.pair (Show.int, Show.int)), Show.list showFormula)
    in
      Prop.forAllGen (g, show) (fn (n, rs, fs) =>
        let
          val m = Bdd.create ()
          val b = Bdd.card (m, rs, List.map (fn e => buildBdd (m, e)) fs)
          val tbl = truthTable (n, FCard (rs, fs))
        in
          Prop.holds (bddMatchesTable (m, n, b, tbl))
        end)
    end

  (* ---- Property 4: restrict, exists, forall, and support vs brute force ---- *)

  fun propRestrictQuantSupport () =
    let
      val g =
        Gen.bind (Gen.intRange (1, 7))
          (fn n =>
             Gen.pair
               (Gen.pair (Gen.return n, genFormula (n, 3)),
                Gen.triple (Gen.intRange (0, n + 1), Gen.bool, Gen.listOf (Gen.intRange (0, 5)) (Gen.intRange (0, n + 1)))))
      val show =
        Show.pair
          (Show.pair (Show.int, showFormula),
           Show.triple (Show.int, Show.bool, Show.list Show.int))
    in
      Prop.forAllGen (g, show) (fn ((n, f), (rv, rb, qvs)) =>
        let
          val m = Bdd.create ()
          val b = buildBdd (m, f)
          val tbl = truthTable (n, f)
          val total = pow2Int n

          (* Brute-force restrict *)
          val restrictTbl =
            Vector.tabulate (total, fn mask =>
              if rv < n then Vector.sub (tbl, setBit (mask, rv, rb))
              else Vector.sub (tbl, mask))
          val bRestrict = Bdd.restrict (m, b, rv, rb)

          (* Brute-force exists & forall over unique vars < n (one pass per var) *)
          val inQ = List.filter (fn v => v < n) (sortUniqueInts qvs)
          fun applyQuant isEx =
            List.foldl
              (fn (v, curTbl) =>
                 Vector.tabulate (total, fn mask =>
                   let
                     val r0 = Vector.sub (curTbl, setBit (mask, v, false))
                     val r1 = Vector.sub (curTbl, setBit (mask, v, true))
                   in
                     if isEx then r0 orelse r1 else r0 andalso r1
                   end))
              tbl inQ
          val existsTbl = applyQuant true
          val forallTbl = applyQuant false
          val bExists = Bdd.exists (m, qvs, b)
          val bForall = Bdd.forall (m, qvs, b)

          (* Brute-force support: v where some mask flips truth value *)
          val bruteSupport =
            List.filter
              (fn v =>
                 let
                   fun differs mask =
                     if mask = total then false
                     else if Vector.sub (tbl, setBit (mask, v, false))
                             <> Vector.sub (tbl, setBit (mask, v, true))
                     then true
                     else differs (mask + 1)
                 in
                   differs 0
                 end)
              (List.tabulate (n, fn i => i))
        in
          Prop.holds
            (bddMatchesTable (m, n, bRestrict, restrictTbl)
             andalso bddMatchesTable (m, n, bExists, existsTbl)
             andalso bddMatchesTable (m, n, bForall, forallTbl)
             andalso Bdd.support (m, b) = bruteSupport)
        end)
    end

  (* ---- Property 5: impliedUnits vs brute force over up to 8 vars ---- *)

  fun propImpliedUnits () =
    let
      val g = genNF 8 4
      val show = Show.pair (Show.int, showFormula)
    in
      Prop.forAllGen (g, show) (fn (n, f) =>
        let
          val m = Bdd.create ()
          val b = buildBdd (m, f)
          val tbl = truthTable (n, f)
          val total = pow2Int n
          val satMasks =
            List.filter (fn mask => Vector.sub (tbl, mask)) (List.tabulate (total, fn i => i))
          val expected =
            if List.null satMasks then []
            else
              List.mapPartial
                (fn v =>
                   let
                     val allF = List.all (fn mask => not (bitSet (mask, v))) satMasks
                     val allT = List.all (fn mask => bitSet (mask, v)) satMasks
                   in
                     if allF then SOME (v, false)
                     else if allT then SOME (v, true)
                     else NONE
                   end)
                (List.tabulate (n, fn i => i))
        in
          Prop.holds (Bdd.impliedUnits (m, b) = expected)
        end)
    end

  (* ---- Property 6: satOne, satCount, foldModels (including projection & don't-cares) ---- *)

  fun propSatOneCountFold () =
    let
      val g =
        Gen.bind (Gen.intRange (1, 7))
          (fn n =>
             Gen.triple
               (Gen.return n,
                genFormula (n, 3),
                Gen.listOf (Gen.intRange (0, 8)) (Gen.intRange (0, n + 2))))
      val show = Show.triple (Show.int, showFormula, Show.list Show.int)
    in
      Prop.forAllGen (g, show) (fn (n, f, rawVars) =>
        let
          val m = Bdd.create ()
          val b = buildBdd (m, f)
          val tbl = truthTable (n, f)
          val total = pow2Int n
          val anySat = Vector.foldl (fn (x, a) => a orelse x) false tbl

          (* Verify satOne *)
          val satOneOk =
            case Bdd.satOne (m, b) of
              NONE => not anySat
            | SOME a =>
                anySat
                andalso Bdd.isOne (m, List.foldl (fn ((v, bit), acc) => Bdd.restrict (m, acc, v, bit)) b a)
                andalso List.all (fn (v, _) => v >= 0 andalso v < n) a

          (* Brute-force projected models over uniqVars in a single pass over 0..2^n-1 *)
          val uniqVars = sortUniqueInts rawVars
          val k = List.length uniqVars
          val totalProj = pow2Int k
          val indexedUniq = ListPair.zip (uniqVars, List.tabulate (k, fn i => i))
          val inRangeVars = List.filter (fn (v, _) => v < n) indexedUniq
          val outRangePos = List.map #2 (List.filter (fn (v, _) => v >= n) indexedUniq)
          val projExpected = Array.array (totalProj, false)
          fun setAllOut (baseMask, []) = Array.update (projExpected, baseMask, true)
            | setAllOut (baseMask, pos :: rest) =
                (setAllOut (baseMask, rest);
                 setAllOut (setBit (baseMask, pos, true), rest))
          fun scanMasks mask =
            if mask = total then ()
            else
              (if Vector.sub (tbl, mask) then
                 let
                   val baseMask =
                     List.foldl
                       (fn ((v, pos), acc) => if bitSet (mask, v) then setBit (acc, pos, true) else acc)
                       0 inRangeVars
                 in
                   setAllOut (baseMask, outRangePos)
                 end
               else ();
               scanMasks (mask + 1))
          val () = scanMasks 0
          val expectedCount =
            Array.foldl (fn (ok, c) => if ok then IntInf.+ (c, IntInf.fromInt 1) else c)
                        (IntInf.fromInt 0) projExpected

          val gotCount = Bdd.satCount (m, rawVars, b)

          val gotArr = Array.array (totalProj, false)
          val foldOk = ref true
          val () =
            Bdd.foldModels (m, rawVars, b)
              (fn (mdl, ()) =>
                 if List.map #1 mdl <> uniqVars then foldOk := false
                 else
                   let
                     fun toProjMask ([], _, acc) = acc
                       | toProjMask ((_, bit) :: rest, i, acc) =
                           toProjMask (rest, i + 1, if bit then setBit (acc, i, true) else acc)
                     val pm = toProjMask (mdl, 0, 0)
                   in
                     if Array.sub (gotArr, pm) then foldOk := false
                     else Array.update (gotArr, pm, true)
                   end)
              ()
          val modelsMatch =
            !foldOk andalso Array.vector gotArr = Array.vector projExpected
        in
          Prop.holds (satOneOk andalso gotCount = expectedCount andalso modelsMatch)
        end)
    end

  (* ---- Property 7: weightedMax vs brute force (negative/zero/positive/duplicate/missing/unreg) ---- *)

  fun propWeightedMax () =
    let
      val genWeight =
        Gen.oneOf
          [Gen.intInfRange (IntInf.fromInt ~20, IntInf.fromInt 20),
           Gen.return (IntInf.fromInt 0),
           Gen.intInfRange (IntInf.~ (IntInf.<< (IntInf.fromInt 1, 0w70)),
                            IntInf.<< (IntInf.fromInt 1, 0w70))]
      val g =
        Gen.bind (Gen.intRange (1, 7))
          (fn n =>
             Gen.triple
               (Gen.return n,
                genFormula (n, 3),
                Gen.listOf (Gen.intRange (0, 10)) (Gen.pair (Gen.intRange (0, n + 2), genWeight))))
      val show =
        Show.triple (Show.int, showFormula, Show.list (Show.pair (Show.int, IntInf.toString)))
    in
      Prop.forAllGen (g, show) (fn (n, f, rawWeights) =>
        let
          val m = Bdd.create ()
          val b = buildBdd (m, f)
          val tbl = truthTable (n, f)
          val total = pow2Int n
          val zeroInf = IntInf.fromInt 0

          (* Consolidate weights per unique variable *)
          val uniqVars = sortUniqueInts (List.map #1 rawWeights)
          fun sumFor v =
            List.foldl (fn ((x, w), s) => if x = v then IntInf.+ (s, w) else s) zeroInf rawWeights
          val consolidated = List.map (fn v => (v, sumFor v)) uniqVars
          val extraGain =
            List.foldl
              (fn ((v, w), s) =>
                 if v >= n andalso IntInf.> (w, zeroInf) then IntInf.+ (s, w) else s)
              zeroInf consolidated

          (* Brute-force max over all satisfying masks of 0..n-1 *)
          fun maskWeight mask =
            List.foldl
              (fn ((v, w), s) =>
                 if v < n andalso bitSet (mask, v) then IntInf.+ (s, w) else s)
              extraGain consolidated

          fun bruteMax (mask, bestOpt) =
            if mask = total then bestOpt
            else if Vector.sub (tbl, mask) then
              let val w = maskWeight mask
              in
                case bestOpt of
                  NONE => bruteMax (mask + 1, SOME w)
                | SOME cur => bruteMax (mask + 1, SOME (if IntInf.> (w, cur) then w else cur))
              end
            else bruteMax (mask + 1, bestOpt)

          val expectedOpt = bruteMax (0, NONE)
          val gotOpt = Bdd.weightedMax (m, rawWeights, b)
        in
          Prop.holds
            (case (expectedOpt, gotOpt) of
               (NONE, NONE) => true
             | (SOME expW, SOME (gotW, assign)) =>
                 let
                   val achievedW =
                     List.foldl
                       (fn ((v, bit), s) => if bit then IntInf.+ (s, sumFor v) else s)
                       zeroInf assign
                   val restricted =
                     List.foldl (fn ((v, bit), acc) => Bdd.restrict (m, acc, v, bit)) b assign
                 in
                   gotW = expW
                   andalso List.map #1 assign = uniqVars
                   andalso achievedW = expW
                   andalso not (Bdd.isZero (m, restricted))
                 end
             | _ => false)
        end)
    end

  (* ---- Property 8: reorderSift preserves exact semantics of roots & live handles ---- *)

  fun propReorderSift () =
    let
      val g =
        Gen.bind (Gen.intRange (2, 7))
          (fn n =>
             Gen.triple
               (Gen.return n,
                Gen.listOf (Gen.intRange (1, 4)) (genFormula (n, 3)),
                Gen.listOf (Gen.intRange (0, 3)) (genFormula (n, 3))))
      val show = Show.triple (Show.int, Show.list showFormula, Show.list showFormula)
    in
      Prop.forAllGen (g, show) (fn (n, rootFormulas, extraFormulas) =>
        let
          val m = Bdd.create ()
          val rootBdds = List.map (fn f => buildBdd (m, f)) rootFormulas
          val extraBdds = List.map (fn f => buildBdd (m, f)) extraFormulas
          val rootTbls = List.map (fn f => truthTable (n, f)) rootFormulas
          val extraTbls = List.map (fn f => truthTable (n, f)) extraFormulas
          val allVars = List.tabulate (n, fn i => i)
          val weights = List.tabulate (n, fn i => (i, IntInf.fromInt (if i mod 2 = 0 then i + 1 else ~(i + 2))))

          val unitsBefore = List.map (fn b => Bdd.impliedUnits (m, b)) (rootBdds @ extraBdds)
          val countsBefore = List.map (fn b => Bdd.satCount (m, allVars, b)) (rootBdds @ extraBdds)
          val wmaxBefore = List.map (fn b => Option.map #1 (Bdd.weightedMax (m, weights, b))) (rootBdds @ extraBdds)

          (* First sift on rootBdds ONLY *)
          val () = Bdd.reorderSift (m, rootBdds)

          val allBdds = rootBdds @ extraBdds
          val allFormulas = rootFormulas @ extraFormulas
          val allTbls = rootTbls @ extraTbls

          val tablesMatch1 =
            ListPair.all (fn (b, tbl) => bddMatchesTable (m, n, b, tbl)) (allBdds, allTbls)
          val rebuiltCanonical1 =
            ListPair.all (fn (b, f) => Bdd.same (b, buildBdd (m, f))) (allBdds, allFormulas)
          val unitsAfter1 = List.map (fn b => Bdd.impliedUnits (m, b)) allBdds
          val countsAfter1 = List.map (fn b => Bdd.satCount (m, allVars, b)) allBdds
          val wmaxAfter1 = List.map (fn b => Option.map #1 (Bdd.weightedMax (m, weights, b))) allBdds

          (* Build a new combined formula after first sift and sift a second time *)
          val combinedF =
            case allFormulas of
              [] => FOne
            | f0 :: rest => List.foldl (fn (f, acc) => FXor (acc, f)) f0 rest
          val combinedB = buildBdd (m, combinedF)
          val combinedTbl = truthTable (n, combinedF)
          val () = Bdd.reorderSift (m, combinedB :: extraBdds)

          val tablesMatch2 =
            bddMatchesTable (m, n, combinedB, combinedTbl)
            andalso ListPair.all (fn (b, tbl) => bddMatchesTable (m, n, b, tbl)) (allBdds, allTbls)
          val rebuiltCanonical2 =
            Bdd.same (combinedB, buildBdd (m, combinedF))
            andalso ListPair.all (fn (b, f) => Bdd.same (b, buildBdd (m, f))) (allBdds, allFormulas)
        in
          Prop.holds
            (tablesMatch1
             andalso rebuiltCanonical1
             andalso unitsAfter1 = unitsBefore
             andalso countsAfter1 = countsBefore
             andalso wmaxAfter1 = wmaxBefore
             andalso tablesMatch2
             andalso rebuiltCanonical2)
        end)
    end

  val tests =
    Test.describe "bdd/props"
      [Test.property "connectives-and-ite" propConnectives,
       Test.property "canonical-same" propCanonicalSame,
       Test.property "card" propCard,
       Test.property "restrict-quantifiers-support" propRestrictQuantSupport,
       Test.property "implied-units" propImpliedUnits,
       Test.property "satOne-satCount-foldModels" propSatOneCountFold,
       Test.property "weighted-max" propWeightedMax,
       Test.property "reorder-sift" propReorderSift]
end

structure BddPropsMain = Main (struct val name = "bdd/props" val tests = BddProps.tests end)
val () = BddPropsMain.main ()
