(* libraries: test/unit rational random math/algebra math/data math/nt math/poly math/linalg math/realinf math/nf *)
(* M20 black-box acceptance tests for lib/math/nf Part 6: Galois, GChar, NfTables. *)

structure GaloisGCharTablesTest =
struct
  structure R = Rational
  structure RB = RealBall
  structure CB = ComplexBall

  fun z (n : int) : IntInf.int = IntInf.fromInt n

  fun vecToList (v : 'a vector) : 'a list =
    List.tabulate (Vector.length v, fn i => Vector.sub (v, i))

  fun intPoly (cs : int list) : IntPoly.t =
    IntPoly.fromCoeffs (Vector.fromList (List.map z cs))

  fun intPolyDesc (cs : int list) : IntPoly.t =
    IntPoly.fromDescCoeffs (List.map z cs)

  fun ratPoly (cs : R.t list) : RatPoly.t =
    RatPoly.fromCoeffs (Vector.fromList cs)

  fun intPolyToRat (p : IntPoly.t) : RatPoly.t =
    RatPoly.fromCoeffs (Vector.map (fn c => R.make (c, z 1)) (IntPoly.toCoeffs p))

  fun zVec (xs : int list) : IntInf.int vector =
    Vector.fromList (List.map z xs)

  fun zList (xs : int list) : IntInf.int list =
    List.map z xs

  fun boolVec (bs : bool list) : bool vector =
    Vector.fromList bs

  fun mathErrorKindStr (k : MathError.kind) : string =
    case k of
      MathError.Domain => "Domain"
    | MathError.DivByZero => "DivByZero"
    | MathError.Singular => "Singular"
    | MathError.NotPrime => "NotPrime"
    | MathError.NotIrreducible => "NotIrreducible"
    | MathError.DimensionMismatch => "DimensionMismatch"
    | MathError.RingMismatch => "RingMismatch"
    | MathError.Precision => "Precision"
    | MathError.Budget => "Budget"
    | MathError.DataMissing => "DataMissing"
    | MathError.Unsupported => "Unsupported"

  fun expectMathError (label : string, expected : MathError.kind, f : unit -> 'a) : unit =
    (ignore (f ()); Expect.that (label ^ ": did not raise", false))
    handle MathError.Error {kind, msg, ...} =>
      if kind = expected then Expect.that (label, true)
      else Expect.that (label ^ ": expected " ^ mathErrorKindStr expected ^
        ", got " ^ mathErrorKindStr kind ^ " (" ^ msg ^ ")", false)

  fun expectAnyMathError (label : string, kinds : MathError.kind list, f : unit -> 'a) : unit =
    (ignore (f ()); Expect.that (label ^ ": did not raise", false))
    handle MathError.Error {kind, msg, ...} =>
      if List.exists (fn k => k = kind) kinds then Expect.that (label, true)
      else Expect.that (label ^ ": unexpected " ^ mathErrorKindStr kind ^ " (" ^ msg ^ ")", false)

  fun rbClose (prec : int, tolExp : int) (expected : RB.t, actual : RB.t) : bool =
    let
      val diff = RB.abs (RB.sub prec (expected, actual))
      val tol = RB.fromRational prec (R.make (z 1, IntInf.<< (z 1, Word.fromInt tolExp)))
    in
      RB.isFinite actual andalso RB.provablyLt (diff, tol)
    end

  fun cbClose (prec : int, tolExp : int) (expected : CB.t, actual : CB.t) : bool =
    let
      val diff = CB.abs prec (CB.sub prec (expected, actual))
      val tol = RB.fromRational prec (R.make (z 1, IntInf.<< (z 1, Word.fromInt tolExp)))
    in
      CB.isFinite actual andalso RB.provablyLt (diff, tol)
    end

  fun evalRatPolyMod (p : RatPoly.t, a : RatPoly.t, modulus : RatPoly.t) : RatPoly.t =
    let
      val cs = RatPoly.toCoeffs p
      val n = Vector.length cs
      fun go (i, acc) =
        if i < 0 then acc
        else
          let
            val prod = RatPoly.mul (acc, a)
            val added = RatPoly.add (prod, ratPoly [Vector.sub (cs, i)])
            val (_, rem) = RatPoly.divRem (added, modulus)
          in
            go (i - 1, rem)
          end
    in
      go (n - 1, RatPoly.zero)
    end

  fun evalIntPolyAtRatPolyMod (p : IntPoly.t, a : RatPoly.t, modulus : RatPoly.t) : RatPoly.t =
    evalRatPolyMod (intPolyToRat p, a, modulus)

  fun subOrder (sub : Galois.subgroup) : int =
    List.foldl (fn (x, acc) => x * acc) 1 (#orders sub)

  fun allDistinctPerms (ps : Perm.t list) : bool =
    let
      fun go [] = true
        | go (x :: xs) = not (List.exists (fn y => x = y) xs) andalso go xs
    in
      go ps
    end

  fun allDistinctRatPolys (ps : RatPoly.t list) : bool =
    let
      fun go [] = true
        | go (x :: xs) = not (List.exists (fn y => x = y) xs) andalso go xs
    in
      go ps
    end

  val fallbackHook : Galois.gal_hook option = NONE

  val usrShareCfg : MathData.config =
    {dataDir = SOME "/usr/share/pari", budget = MathBudget.default}

  (* ======================================================================== *)
  (* 1. Galois: init, splittingInit, subgroups, fixedField, subfields, export *)
  (* ======================================================================== *)

  fun checkGaloisLattice (label : string, splPol : IntPoly.t, g : Galois.t) : unit =
    let
      val ord = Galois.order g
      val grp = Galois.group g
      val subs = Galois.subgroups g
      val sfs = Galois.subfields g
      val splRat = intPolyToRat splPol
      val autos = List.map (fn p => Galois.permToPol (g, p)) grp
      val idPerm = Perm.identity (IntPoly.degree splPol)
      val idAuto = Galois.permToPol (g, idPerm)
      fun checkAuto (auto : RatPoly.t) : bool =
        RatPoly.isZero (evalIntPolyAtRatPolyMod (splPol, auto, splRat))
      fun checkSubgroup (sub : Galois.subgroup) : bool =
        let
          val hOrd = subOrder sub
          val (fPol, emb) = Galois.fixedField (g, sub)
          val fDeg = IntPoly.degree fPol
          val embInSpl = RatPoly.isZero (evalIntPolyAtRatPolyMod (fPol, emb, splRat))
          val fixedByGens =
            List.all (fn gen =>
              let
                val auto = Galois.permToPol (g, gen)
                val (_, image) = RatPoly.divRem (evalRatPolyMod (emb, auto, splRat), splRat)
                val (_, embRed) = RatPoly.divRem (emb, splRat)
              in
                image = embRed
              end) (#gens sub)
        in
          hOrd > 0 andalso (ord mod hOrd = 0) andalso
          fDeg = (ord div hOrd) andalso
          PolyFactor.isIrreducibleInt fPol andalso
          embInSpl andalso fixedByGens
        end
      fun checkSubfield (fPol : IntPoly.t, emb : RatPoly.t) : bool =
        IntPoly.degree fPol >= 1 andalso
        (ord mod (IntPoly.degree fPol) = 0) andalso
        PolyFactor.isIrreducibleInt fPol andalso
        RatPoly.isZero (evalIntPolyAtRatPolyMod (fPol, emb, splRat))
    in
      Expect.eq Int.toString (label ^ " #group = order", ord, fn () => List.length grp);
      Expect.that (label ^ " group elements distinct", allDistinctPerms grp);
      Expect.that (label ^ " permToPol(id) = x", idAuto = RatPoly.x);
      Expect.that (label ^ " all permToPol are automorphisms", List.all checkAuto autos);
      Expect.that (label ^ " all permToPol distinct", allDistinctRatPolys autos);
      Expect.that (label ^ " every subgroup fixedField valid and H-invariant",
        List.all checkSubgroup subs);
      Expect.that (label ^ " every subfield valid and embeds in splitting field",
        not (List.null sfs) andalso List.all checkSubfield sfs)
    end

  fun testGaloisStructureAndSubfields () =
    let
      (* C5: x^5 + x^4 - 4*x^3 - 3*x^2 + 3*x + 1 *)
      val pC5 = intPolyDesc [1, 1, ~4, ~3, 3, 1]
      val gC5 =
        case Galois.init (pC5, NONE) of
          SOME g => g
        | NONE => Expect.fail "Galois.init C5 returned NONE"
      val gC5Prime =
        case Galois.init (pC5, SOME (z 23)) of
          SOME g => g
        | NONE => Expect.fail "Galois.init C5 with prime=23 returned NONE"

      (* S3 Galois sextic: x^6 + 108 *)
      val pS3 = intPolyDesc [1, 0, 0, 0, 0, 0, 108]
      val gS3 =
        case Galois.init (pS3, NONE) of
          SOME g => g
        | NONE => Expect.fail "Galois.init S3 (x^6+108) returned NONE"
      val subsS3 = Galois.subgroups gS3
      val normCountS3 = List.length (List.filter (fn s => Galois.isNormal (gS3, s)) subsS3)

      (* V4: x^4 + 1 *)
      val pV4 = intPolyDesc [1, 0, 0, 0, 1]
      val gV4 =
        case Galois.init (pV4, NONE) of
          SOME g => g
        | NONE => Expect.fail "Galois.init V4 (x^4+1) returned NONE"
      val subsV4 = Galois.subgroups gV4

      (* Non-Galois polynomials -> NONE *)
      val pX3m2 = intPolyDesc [1, 0, 0, ~2]
      val pX4m2 = intPolyDesc [1, 0, 0, 0, ~2]
      val pX5m2 = intPolyDesc [1, 0, 0, 0, 0, ~2]
      val pX4x1 = intPolyDesc [1, 0, 0, 1, 1]

      (* splittingInit for D4, A4, S4 *)
      val gD4 = Galois.splittingInit (pX4m2, NONE)
      val pA4 = intPolyDesc [1, 0, 0, 8, 12]
      val gA4 = Galois.splittingInit (pA4, NONE)
      val gS4 = Galois.splittingInit (pX4x1, SOME 24)
      val gS3Spl = Galois.splittingInit (pX3m2, NONE)

      val gapS3 = Galois.export (gS3, "gap")
      val magmaS3 = Galois.export (gS3, "magma")
    in
      Expect.eq Int.toString ("C5 order", 5, fn () => Galois.order gC5);
      Expect.eq (fn (a, b) => "(" ^ Int.toString a ^ "," ^ Int.toString b ^ ")")
        ("C5 identify", (5, 1), fn () => Galois.identify gC5);
      Expect.that ("C5 isAbelian", Galois.isAbelian gC5);
      Expect.eq Int.toString ("C5 #conjClasses", 5, fn () => List.length (Galois.conjClasses gC5));
      Expect.eq Int.toString ("C5 #subgroups", 2, fn () => List.length (Galois.subgroups gC5));
      Expect.eq Int.toString ("C5 prime=23 order", 5, fn () => Galois.order gC5Prime);
      checkGaloisLattice ("C5", pC5, gC5);

      Expect.eq Int.toString ("S3 order", 6, fn () => Galois.order gS3);
      Expect.eq (fn (a, b) => "(" ^ Int.toString a ^ "," ^ Int.toString b ^ ")")
        ("S3 identify", (6, 1), fn () => Galois.identify gS3);
      Expect.that ("S3 not isAbelian", not (Galois.isAbelian gS3));
      Expect.eq Int.toString ("S3 #conjClasses", 3, fn () => List.length (Galois.conjClasses gS3));
      Expect.eq Int.toString ("S3 #subgroups", 6, fn () => List.length subsS3);
      Expect.eq Int.toString ("S3 #normal subgroups", 3, fn () => normCountS3);
      checkGaloisLattice ("S3", pS3, gS3);

      Expect.eq Int.toString ("V4 order", 4, fn () => Galois.order gV4);
      Expect.eq (fn (a, b) => "(" ^ Int.toString a ^ "," ^ Int.toString b ^ ")")
        ("V4 identify", (4, 2), fn () => Galois.identify gV4);
      Expect.that ("V4 isAbelian", Galois.isAbelian gV4);
      Expect.eq Int.toString ("V4 #subgroups", 5, fn () => List.length subsV4);
      Expect.that ("V4 all subgroups normal",
        List.all (fn s => Galois.isNormal (gV4, s)) subsV4);
      checkGaloisLattice ("V4", pV4, gV4);

      Expect.that ("init non-Galois x^3-2 is NONE", not (Option.isSome (Galois.init (pX3m2, NONE))));
      Expect.that ("init non-Galois x^4-2 is NONE", not (Option.isSome (Galois.init (pX4m2, NONE))));
      Expect.that ("init non-Galois x^5-2 is NONE", not (Option.isSome (Galois.init (pX5m2, NONE))));
      Expect.that ("init non-Galois x^4+x+1 is NONE", not (Option.isSome (Galois.init (pX4x1, NONE))));

      Expect.eq Int.toString ("splittingInit(x^3-2) order", 6, fn () => Galois.order gS3Spl);
      Expect.eq (fn (a, b) => "(" ^ Int.toString a ^ "," ^ Int.toString b ^ ")")
        ("splittingInit(x^3-2) identify", (6, 1), fn () => Galois.identify gS3Spl);

      Expect.eq Int.toString ("splittingInit(x^4-2) D4 order", 8, fn () => Galois.order gD4);
      Expect.eq (fn (a, b) => "(" ^ Int.toString a ^ "," ^ Int.toString b ^ ")")
        ("splittingInit(x^4-2) D4 identify", (8, 3), fn () => Galois.identify gD4);
      Expect.that ("D4 not isAbelian", not (Galois.isAbelian gD4));
      Expect.eq Int.toString ("D4 #conjClasses", 5, fn () => List.length (Galois.conjClasses gD4));

      Expect.eq Int.toString ("splittingInit A4 order", 12, fn () => Galois.order gA4);
      Expect.eq (fn (a, b) => "(" ^ Int.toString a ^ "," ^ Int.toString b ^ ")")
        ("splittingInit A4 identify", (12, 3), fn () => Galois.identify gA4);
      Expect.that ("A4 not isAbelian", not (Galois.isAbelian gA4));
      Expect.eq Int.toString ("A4 #conjClasses", 4, fn () => List.length (Galois.conjClasses gA4));

      Expect.eq Int.toString ("splittingInit S4 order", 24, fn () => Galois.order gS4);
      Expect.eq (fn (a, b) => "(" ^ Int.toString a ^ "," ^ Int.toString b ^ ")")
        ("splittingInit S4 identify", (24, 12), fn () => Galois.identify gS4);
      Expect.eq Int.toString ("S4 #conjClasses", 5, fn () => List.length (Galois.conjClasses gS4));
      Expect.eq Int.toString ("S4 #subgroups", 30, fn () => List.length (Galois.subgroups gS4));

      Expect.that ("export gap non-empty Group(", String.isPrefix "Group(" gapS3);
      Expect.that ("export magma non-empty PermutationGroup<", String.isPrefix "PermutationGroup<" magmaS3)
    end

  (* ======================================================================== *)
  (* 2. Galois: charTable, charDet, charPoly, polGalois, galpol, resolvent    *)
  (* ======================================================================== *)

  fun checkCharTable (label : string, g : Galois.t) : unit =
    let
      val prec = 128
      val ord = Galois.order g
      val ct = Galois.charTable prec g
      val classes = #conjClasses ct
      val tbl = #table ct
      val k = List.length classes
      val classSizes = Vector.fromList (List.map List.length classes)
      val ordCB = CB.fromInt ord

      fun innerProd (r1 : CB.t vector, r2 : CB.t vector) : CB.t =
        let
          fun go (c, acc) =
            if c >= k then acc
            else
              let
                val sz = CB.fromInt (Vector.sub (classSizes, c))
                val term = CB.mul prec (sz, CB.mul prec (Vector.sub (r1, c), CB.conj (Vector.sub (r2, c))))
              in
                go (c + 1, CB.add prec (acc, term))
              end
        in
          CB.divide prec (go (0, CB.zero), ordCB)
        end

      fun colInnerProd (c1 : int, c2 : int) : CB.t =
        let
          fun go (r, acc) =
            if r >= k then acc
            else
              let
                val row = Vector.sub (tbl, r)
                val term = CB.mul prec (Vector.sub (row, c1), CB.conj (Vector.sub (row, c2)))
              in
                go (r + 1, CB.add prec (acc, term))
              end
        in
          go (0, CB.zero)
        end

      val totalClassElts = List.foldl (fn (c, acc) => List.length c + acc) 0 classes
      val idIdx =
        let
          fun findIdx (i, []) = 0
            | findIdx (i, c :: cs) =
                if List.exists (fn p => Perm.order p = z 1) c then i
                else findIdx (i + 1, cs)
        in
          findIdx (0, classes)
        end

      val sumDegSq =
        let
          fun go (r, acc) =
            if r >= k then acc
            else
              let val d = Vector.sub (Vector.sub (tbl, r), idIdx) in
                go (r + 1, CB.add prec (acc, CB.fromRealBall (CB.absSq prec d)))
              end
        in
          go (0, CB.zero)
        end

      val rowOrthoOk =
        let
          fun loopI i =
            if i >= k then true
            else
              let
                fun loopJ j =
                  if j >= k then true
                  else
                    let
                      val ip = innerProd (Vector.sub (tbl, i), Vector.sub (tbl, j))
                      val exp = if i = j then CB.one else CB.zero
                    in
                      cbClose (prec, 60) (exp, ip) andalso loopJ (j + 1)
                    end
              in
                loopJ 0 andalso loopI (i + 1)
              end
        in
          loopI 0
        end

      val colOrthoOk =
        let
          fun loopA a =
            if a >= k then true
            else
              let
                fun loopB b =
                  if b >= k then true
                  else
                    let
                      val ip = colInnerProd (a, b)
                      val exp =
                        if a = b then
                          CB.fromRational prec (R.make (z ord, z (Vector.sub (classSizes, a))))
                        else CB.zero
                    in
                      cbClose (prec, 60) (exp, ip) andalso loopB (b + 1)
                    end
              in
                loopB 0 andalso loopA (a + 1)
              end
        in
          loopA 0
        end

      val detAndPolyOk =
        let
          fun loopR r =
            if r >= k then true
            else
              let
                val chi = Vector.sub (tbl, r)
                val detChi = Galois.charDet prec (g, chi)
                val detNorm = innerProd (detChi, detChi)
                val detMatchesTable =
                  let
                    fun findRow j =
                      if j >= k then false
                      else cbClose (prec, 60) (CB.one, innerProd (detChi, Vector.sub (tbl, j)))
                           orelse findRow (j + 1)
                  in
                    findRow 0
                  end
                val dimReal = CB.re (Vector.sub (chi, idIdx))
                val dim =
                  case RB.roundInt dimReal of
                    SOME d => IntInf.toInt d
                  | NONE => ~1
                val elemCheck =
                  let
                    fun loopC (c, []) = true
                      | loopC (c, cls :: rest) =
                          let
                            val rep = List.hd cls
                            (* PARI convention: charPoly = prod(1 - lambda * x), so coeff_0 = 1,
                               coeff_1 = -chi(elem), coeff_d = (-1)^d * det(chi)(elem) *)
                            val cp = Galois.charPoly prec (g, chi, rep)
                            val cpDeg = Vector.length cp - 1
                            val c0Ok = cbClose (prec, 60) (CB.one, Vector.sub (cp, 0))
                            val trOk =
                              if dim >= 1 then
                                cbClose (prec, 60) (CB.neg (Vector.sub (chi, c)), Vector.sub (cp, 1))
                              else false
                            val sgn = if cpDeg mod 2 = 0 then CB.one else CB.neg CB.one
                            val detVal = CB.mul prec (sgn, Vector.sub (cp, cpDeg))
                            val detOk = cbClose (prec, 60) (Vector.sub (detChi, c), detVal)
                          in
                            cpDeg = dim andalso c0Ok andalso trOk andalso detOk
                            andalso loopC (c + 1, rest)
                          end
                  in
                    dim >= 1 andalso loopC (0, classes)
                  end
              in
                cbClose (prec, 60) (CB.one, detNorm) andalso
                detMatchesTable andalso elemCheck andalso loopR (r + 1)
              end
        in
          loopR 0
        end
    in
      Expect.eq Int.toString (label ^ " #rows = #classes", k, fn () => Vector.length tbl);
      Expect.eq Int.toString (label ^ " sum class sizes = |G|", ord, fn () => totalClassElts);
      Expect.that (label ^ " sum dim^2 = |G|", cbClose (prec, 60) (ordCB, sumDegSq));
      Expect.that (label ^ " row orthogonality", rowOrthoOk);
      Expect.that (label ^ " column orthogonality", colOrthoOk);
      Expect.that (label ^ " charDet and charPoly invariants", detAndPolyOk)
    end

  fun testCharsPolGaloisGalpolResolvent () =
    let
      val gC5 = Option.valOf (Galois.init (intPolyDesc [1, 1, ~4, ~3, 3, 1], NONE))
      val gV4 = Option.valOf (Galois.init (intPolyDesc [1, 0, 0, 0, 1], NONE))
      val gS3 = Option.valOf (Galois.init (intPolyDesc [1, 0, 0, 0, 0, 0, 108], NONE))
      val gD4 = Galois.splittingInit (intPolyDesc [1, 0, 0, 0, ~2], NONE)
      val gA4 = Galois.splittingInit (intPolyDesc [1, 0, 0, 8, 12], NONE)

      (* polGalois built-in deg 1..7 *)
      val deg1to7Cases = [
        ("deg1-S1", intPolyDesc [1, ~3], 1, 1),
        ("deg2-S2", intPolyDesc [1, 0, 1], 2, ~1),
        ("deg3-C3", intPolyDesc [1, 0, ~3, 1], 3, 1),
        ("deg3-S3", intPolyDesc [1, 0, 0, ~2], 6, ~1),
        ("deg4-V4", intPolyDesc [1, 0, 0, 0, 1], 4, 1),
        ("deg4-C4", intPolyDesc [1, 1, 1, 1, 1], 4, ~1),
        ("deg4-D4", intPolyDesc [1, 0, 0, 0, ~2], 8, ~1),
        ("deg4-A4", intPolyDesc [1, 0, 0, 8, 12], 12, 1),
        ("deg4-S4", intPolyDesc [1, 0, 0, 1, 1], 24, ~1),
        ("deg5-C5", intPolyDesc [1, 1, ~4, ~3, 3, 1], 5, 1),
        ("deg5-D5", intPolyDesc [1, 0, 0, 0, ~5, 12], 10, 1),
        ("deg5-F20", intPolyDesc [1, 0, 0, 0, 0, ~2], 20, ~1),
        ("deg5-A5", intPolyDesc [1, 0, 0, 0, 20, 16], 60, 1),
        ("deg5-S5", intPolyDesc [1, 0, 0, 0, ~1, 1], 120, ~1),
        ("deg6-S3", intPolyDesc [1, 0, 0, 0, 0, 0, 108], 6, ~1),
        ("deg6-C6", intPolyDesc [1, 1, 1, 1, 1, 1, 1], 6, ~1),
        ("deg7-C7", intPolyDesc [1, 1, ~12, ~7, 28, 14, ~9, 1], 7, 1),
        ("deg7-F21", intPolyDesc [1, 0, ~14, 0, 56, 0, ~56, 8], 21, 1),
        ("deg7-L32", intPolyDesc [1, 0, 0, 0, 0, 0, ~7, 3], 168, 1),
        ("deg7-S7", intPolyDesc [1, 0, 0, 0, 0, 0, 1, 1], 5040, ~1)
      ]

      (* Built-in galpol tests + regression check across all builtinGalpols *)
      val nameS3 = Galois.getName (fallbackHook, 6, 1)
      val grpQ8 = Galois.getGroup (fallbackHook, 8, 4)
      val polA4 = Galois.getPol (fallbackHook, 12, 3, NONE)
      val gA4Deg12Init = Galois.init (polA4, NONE)
      val builtinPairs = [
        (1, 1), (2, 1), (3, 1), (4, 1), (4, 2), (5, 1),
        (6, 1), (6, 2), (7, 1), (8, 1), (8, 2), (8, 3),
        (8, 4), (8, 5), (12, 3)
      ]
      val builtinOk =
        List.all (fn (ord, idx) =>
          let
            val nm = Galois.getName (fallbackHook, ord, idx)
            val gs = Galois.getGroup (fallbackHook, ord, idx)
            val pReal = Galois.getPol (fallbackHook, ord, idx, NONE)
            val pCpx = Galois.getPol (fallbackHook, ord, idx, SOME 2)
            val irrOk =
              if ord = 1 then IntPoly.degree pReal = 1 andalso IntPoly.degree pCpx = 1
              else PolyFactor.isIrreducibleInt pReal andalso PolyFactor.isIrreducibleInt pCpx
          in
            String.size nm > 0 andalso
            List.all (fn p => Perm.degree p = ord) gs andalso
            IntPoly.degree pReal = ord andalso IntPoly.degree pCpx = ord andalso
            irrOk
          end) builtinPairs

      (* Temp galpol fixture test *)
      fun testTempGalpol () =
        let
          val root = OS.FileSys.tmpName ()
          val () = (OS.FileSys.remove root handle OS.SysErr _ => ())
          val gpDir = OS.Path.concat (root, "galpol")
          val ordDir = OS.Path.concat (gpDir, "5")
          val idxDir = OS.Path.concat (ordDir, "1")
          val () = OS.FileSys.mkDir root
          val () = OS.FileSys.mkDir gpDir
          val () = OS.FileSys.mkDir ordDir
          val () = OS.FileSys.mkDir idxDir
          val nameF = OS.Path.concat (idxDir, "name")
          val grpF = OS.Path.concat (idxDir, "group")
          val realF = OS.Path.concat (idxDir, "real")
          fun writeTxt (p, s) =
            let val os = TextIO.openOut p in
              TextIO.output (os, s); TextIO.closeOut os
            end
          val () = writeTxt (nameF, "\"C5_fixture\"\n")
          val () = writeTxt (grpF, "[[Vecsmall([2, 3, 4, 5, 1])], Vecsmall([5])]\n")
          val () = writeTxt (realF, "Pol([1, 1, -4, -3, 3, 1])\n")
          val tmpCfg : MathData.config = {dataDir = SOME root, budget = MathBudget.default}
          val tmpHook = SOME (MathTables.galHook tmpCfg)
          fun cleanup () =
            (OS.FileSys.remove nameF handle OS.SysErr _ => ();
             OS.FileSys.remove grpF handle OS.SysErr _ => ();
             OS.FileSys.remove realF handle OS.SysErr _ => ();
             OS.FileSys.rmDir idxDir handle OS.SysErr _ => ();
             OS.FileSys.rmDir ordDir handle OS.SysErr _ => ();
             OS.FileSys.rmDir gpDir handle OS.SysErr _ => ();
             OS.FileSys.rmDir root handle OS.SysErr _ => ())
        in
          (Expect.eq (fn s => s) ("tmp galpol getName", "C5_fixture",
             fn () => Galois.getName (tmpHook, 5, 1));
           Expect.eq Int.toString ("tmp galpol getGroup len", 1,
             fn () => List.length (Galois.getGroup (tmpHook, 5, 1)));
           Expect.eq Int.toString ("tmp galpol getPol deg", 5,
             fn () => IntPoly.degree (Galois.getPol (tmpHook, 5, 1, NONE)));
           cleanup ())
          handle ex => (cleanup (); raise ex)
        end

      (* nfResolvent (0 = canonical resolvent per Galois group, 3 = Ferrari cubic) *)
      val resX3p2 = Galois.nfResolvent (intPolyDesc [1, 0, 0, 2], 0)
      val resS4 = Galois.nfResolvent (intPolyDesc [1, 0, 0, 1, 1], 0)
      val resS4Ferrari = Galois.nfResolvent (intPolyDesc [1, 0, 0, 1, 1], 3)

      (* subcyclo *)
      val g15 = ZnStar.init (z 15)
      val subs15 = AbelianGroup.subgroupList {bound = SOME (z 2), exactIndex = true} (ZnStar.abelianGroup g15)
      val sub15_2 = List.hd subs15
      val polSub15 = Galois.subcyclo (g15, sub15_2)

      val g13 = ZnStar.init (z 13)
      val subs13 = AbelianGroup.subgroupList {bound = SOME (z 4), exactIndex = true} (ZnStar.abelianGroup g13)
      val sub13_4 = List.hd subs13
      val polSub13 = Galois.subcyclo (g13, sub13_4)
    in
      checkCharTable ("charTable-C5", gC5);
      checkCharTable ("charTable-V4", gV4);
      checkCharTable ("charTable-S3", gS3);
      checkCharTable ("charTable-D4", gD4);
      checkCharTable ("charTable-A4", gA4);

      List.app (fn (lbl, poly, expOrd, expSign) =>
        let val gid = Galois.polGalois (fallbackHook, poly) in
          Expect.eq Int.toString ("polGalois " ^ lbl ^ " order", expOrd, fn () => #order gid);
          Expect.eq Int.toString ("polGalois " ^ lbl ^ " sign", expSign, fn () => #sign gid)
        end) deg1to7Cases;

      (* Degrees 8..11 via external galdata when available *)
      if MathData.hasPackage (usrShareCfg, MathData.GalData) then
        let
          val usrGalHook = SOME (MathTables.galHook usrShareCfg)
          val deg8to11Cases = [
            ("deg8-x8m2", intPolyDesc [1, 0, 0, 0, 0, 0, 0, 0, ~2], 16, ~1, 8),
            ("deg9-x9m2", intPolyDesc [1, 0, 0, 0, 0, 0, 0, 0, 0, ~2], 54, 1, 10),
            ("deg10-Phi11", intPolyDesc [1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1], 10, ~1, 1),
            ("deg11-F110", intPolyDesc [1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, ~2], 110, ~1, 4),
            ("deg11-S11", intPolyDesc [1, 0, 0, 0, 0, 0, 0, 0, 0, 0, ~1, 1], 39916800, ~1, 8)
          ]
        in
          List.app (fn (lbl, poly, expOrd, expSign, expIdx) =>
            let val gid = Galois.polGalois (usrGalHook, poly) in
              Expect.eq Int.toString ("polGalois(galdata) " ^ lbl ^ " order", expOrd, fn () => #order gid);
              Expect.eq Int.toString ("polGalois(galdata) " ^ lbl ^ " sign", expSign, fn () => #sign gid);
              Expect.eq Int.toString ("polGalois(galdata) " ^ lbl ^ " index", expIdx, fn () => #index gid)
            end) deg8to11Cases
        end
      else ();

      Expect.eq (fn s => s) ("builtin galpol getName(6,1)", "S3", fn () => nameS3);
      Expect.that ("builtin galpol getGroup(8,4) non-empty deg 8",
        not (List.null grpQ8) andalso List.all (fn p => Perm.degree p = 8) grpQ8);
      Expect.eq Int.toString ("builtin galpol getPol(12,3) deg 12", 12,
        fn () => IntPoly.degree polA4);
      Expect.that ("deg-12 A4 Galois.init returns SOME (12, 3)",
        case gA4Deg12Init of
          SOME g => Galois.order g = 12 andalso Galois.identify g = (12, 3)
        | NONE => false);
      Expect.that ("all builtinGalpols valid and irreducible", builtinOk);
      testTempGalpol ();

      Expect.eq Int.toString ("nfResolvent(x^3+2) deg", 2, fn () => IntPoly.degree resX3p2);
      Expect.eq IntInf.toString ("nfResolvent(x^3+2) disc", z ~3,
        fn () => Nf.disc {poly = resX3p2, maxPrimeOpt = NONE});
      Expect.eq Int.toString ("nfResolvent(S4) cubic deg", 3, fn () => IntPoly.degree resS4);
      Expect.that ("nfResolvent(S4) cubic irreducible", PolyFactor.isIrreducibleInt resS4);
      Expect.eq Int.toString ("nfResolvent(S4) cubic Galois order = 6", 6,
        fn () => #order (Galois.polGalois (fallbackHook, resS4)));
      Expect.eq Int.toString ("nfResolvent(S4, spec=3) Ferrari cubic deg", 3,
        fn () => IntPoly.degree resS4Ferrari);
      Expect.eq Int.toString ("nfResolvent(S4, spec=3) Ferrari cubic Galois order = 6", 6,
        fn () => #order (Galois.polGalois (fallbackHook, resS4Ferrari)));

      Expect.eq Int.toString ("subcyclo(15, idx 2) deg", 2, fn () => IntPoly.degree polSub15);
      Expect.that ("subcyclo(15, idx 2) irreducible", PolyFactor.isIrreducibleInt polSub15);
      Expect.eq Int.toString ("subcyclo(13, idx 4) deg", 4, fn () => IntPoly.degree polSub13);
      Expect.that ("subcyclo(13, idx 4) irreducible", PolyFactor.isIrreducibleInt polSub13);
      Expect.eq Int.toString ("subcyclo(13, idx 4) Galois order = 4", 4,
        fn () => #order (Galois.polGalois (fallbackHook, polSub13)))
    end

  (* ======================================================================== *)
  (* 3. GChar: Q(i), Q(sqrt(-3)), Q(sqrt(5)), L-series functional equation    *)
  (* ======================================================================== *)

  fun checkWeightNorm (label : string, prec : int, nf : Nf.t, gc : GChar.t, c : GChar.chi,
                       idl : Ideal.t, twoExp : int) : CB.t =
    let
      val v = GChar.eval prec (gc, c, idl)
      val normRat = Ideal.norm (nf, idl)
      (* |eval| = norm^(twoExp / 2) *)
      val normBall = RB.fromRational prec normRat
      val expectedAbs =
        if twoExp mod 2 = 0 then
          RB.powInt prec (normBall, z (twoExp div 2))
        else
          RB.sqrt prec (RB.powInt prec (normBall, z twoExp))
    in
      Expect.that (label ^ " |eval| = N^(w)",
        rbClose (prec, 40) (expectedAbs, CB.abs prec v));
      v
    end

  fun testGChar () =
    let
      val prec = 128

      (* ---- A. Q(i): trivial modulus (1), weight (4, 0) ---- *)
      val bnfQi = Bnf.certify (Bnf.init {poly = intPoly [1, 0, 1], prec = prec, tech = NONE})
      val nfQi = Bnf.nf bnfQi
      val modQi1 = (Ideal.fromInt (nfQi, z 1), boolVec [])
      val gcQi1 = GChar.init prec (bnfQi, modQi1)
      val chiQiW4 = GChar.algebraic (gcQi1, Vector.fromList [4, 0], [])
      val condQiW4 = GChar.conductor (gcQi1, chiQiW4)
      val prsQi5 = Ideal.primeDec (nfQi, z 5, NONE)
      val eltQi1p2i = Nf.algToBasis (nfQi, ratPoly [R.fromInt 1, R.fromInt 2])
      val prQi5 =
        case List.find (fn pr => Nf.eltVal (nfQi, eltQi1p2i, pr) = SOME 1) prsQi5 of
          SOME pr => pr
        | NONE => Expect.fail "missing prime dividing 1+2i in Z[i]"
      val prQi13 = List.hd (Ideal.primeDec (nfQi, z 13, NONE))
      val idlQi5 = Ideal.fromPrime (nfQi, prQi5)
      val idlQi13 = Ideal.fromPrime (nfQi, prQi13)
      val idlQi65 = Ideal.mul (nfQi, idlQi5, idlQi13)
      val vQi5 = checkWeightNorm ("Qi-w4-N5", prec, nfQi, gcQi1, chiQiW4, idlQi5, 4)
      val vQi13 = checkWeightNorm ("Qi-w4-N13", prec, nfQi, gcQi1, chiQiW4, idlQi13, 4)
      val vQi65 = checkWeightNorm ("Qi-w4-N65", prec, nfQi, gcQi1, chiQiW4, idlQi65, 4)

      val idlFromElt = Ideal.hnf (nfQi, [eltQi1p2i])
      val vQiElt = GChar.eval prec (gcQi1, chiQiW4, idlFromElt)
      val locQi5 = GChar.localComponent prec (gcQi1, chiQiW4, prQi5, eltQi1p2i)

      (* newPrec, log, dualLog, identify *)
      val gcQi1Hi = GChar.newPrec (gcQi1, 192)
      val vQi5Hi = GChar.eval 192 (gcQi1Hi, chiQiW4, idlQi5)
      val logQi5 = GChar.log prec (gcQi1, idlQi5)
      val dlogQiW4 = GChar.dualLog prec (gcQi1, chiQiW4)
      val identQiW4 = GChar.identify prec (gcQi1, chiQiW4)

      (* L-series L(s, chiQiW4) normalized to motivic weight k = 0 (|a_p| = 1) or weight 4 *)
      (* With weight = 4, a_n = sum_{N(I)=n} chi(I), Lambda(s) = (4/(2pi))^s Gamma(s) L(s) *)
      val lSpecQi : LSeries.spec =
        let
          fun anFn (p : int) (maxN : int) : CB.t vector =
            let
              val idealsByNorm = Ideal.list (nfQi, maxN)
            in
              Vector.tabulate (maxN, fn idx =>
                let
                  val idls = if idx < Vector.length idealsByNorm then Vector.sub (idealsByNorm, idx) else []
                in
                  List.foldl (fn (idl, acc) =>
                    CB.add p (acc, GChar.eval p (gcQi1, chiQiW4, idl))) CB.zero idls
                end)
            end
        in
          {
            an = anFn,
            dualAn = NONE,
            gammaShifts = [CB.zero, CB.one],
            weight = 5,
            conductor = RB.fromInt 4,
            rootNumber = SOME CB.one,
            poles = []
          }
        end
      val lBoxQi : LSeries.domain_box =
        {
          center = RB.fromRational prec (R.make (z 5, z 2)),
          halfWidth = RB.fromInt 1,
          tMax = RB.fromInt 2,
          derivOrder = 0
        }
      val lDataQi = LSeries.init prec (lSpecQi, lBoxQi)
      val feqBitsQi = LSeries.checkFeq prec (lDataQi, NONE)
      val lValQiAt3 = LSeries.eval prec (lDataQi, CB.fromInt 3, 0)

      (* ---- B. Q(i): nontrivial modulus (4) with weight (1, 0) ---- *)
      val modQi4 = (Ideal.fromInt (nfQi, z 4), boolVec [])
      val gcQi4 = GChar.init prec (bnfQi, modQi4)
      (* Try finitePart coordinates to find the (1,0) character matching Q(i) *)
      val chiQi4_10 =
        let
          fun tryF [] = GChar.algebraic (gcQi4, Vector.fromList [1, 0], [z 1])
            | tryF (k :: ks) =
                (GChar.algebraic (gcQi4, Vector.fromList [1, 0], [z k])
                 handle MathError.Error _ => tryF ks)
        in
          tryF [0, 1, 2, 3, 4, 5, 6, 7]
        end
      val condQi4 = GChar.conductor (gcQi4, chiQi4_10)
      val _ = checkWeightNorm ("Qi-mod4-w1-N5", prec, nfQi, gcQi4, chiQi4_10, idlQi5, 1)
      val _ = checkWeightNorm ("Qi-mod4-w1-N13", prec, nfQi, gcQi4, chiQi4_10, idlQi13, 1)

      (* ---- B2. Q(i): conductor of modulus (27) character = 729 ---- *)
      val modQi27 = (Ideal.fromInt (nfQi, z 27), boolVec [])
      val gcQi27 = GChar.init prec (bnfQi, modQi27)
      val chiQi27 = GChar.algebraic (gcQi27, Vector.fromList [4, 0], [z 1, z 1])
      val condQi27 = GChar.conductor (gcQi27, chiQi27)

      (* ---- C. Q(sqrt(-3)): trivial modulus (1), weight (6, 0) ---- *)
      val bnfQ3m = Bnf.certify (Bnf.init {poly = intPoly [1, 1, 1], prec = prec, tech = NONE})
      val nfQ3m = Bnf.nf bnfQ3m
      val modQ3m1 = (Ideal.fromInt (nfQ3m, z 1), boolVec [])
      val gcQ3m1 = GChar.init prec (bnfQ3m, modQ3m1)
      val chiQ3mW6 = GChar.algebraic (gcQ3m1, Vector.fromList [6, 0], [])
      val condQ3mW6 = GChar.conductor (gcQ3m1, chiQ3mW6)
      val prQ3m7 = List.hd (Ideal.primeDec (nfQ3m, z 7, NONE))
      val prQ3m13 = List.hd (Ideal.primeDec (nfQ3m, z 13, NONE))
      val idlQ3m7 = Ideal.fromPrime (nfQ3m, prQ3m7)
      val idlQ3m13 = Ideal.fromPrime (nfQ3m, prQ3m13)
      val vQ3m7 = checkWeightNorm ("Q3m-w6-N7", prec, nfQ3m, gcQ3m1, chiQ3mW6, idlQ3m7, 6)
      val vQ3m13 = checkWeightNorm ("Q3m-w6-N13", prec, nfQ3m, gcQ3m1, chiQ3mW6, idlQ3m13, 6)
      val vQ3m91 = checkWeightNorm ("Q3m-w6-N91", prec, nfQ3m, gcQ3m1, chiQ3mW6,
        Ideal.mul (nfQ3m, idlQ3m7, idlQ3m13), 6)

      (* ---- D. Q(sqrt(5)): real quadratic nontrivial Grossencharacter ---- *)
      val bnfQ5 = Bnf.certify (Bnf.init {poly = intPoly [~1, ~1, 1], prec = prec, tech = NONE})
      val nfQ5 = Bnf.nf bnfQ5
      val modQ5_11 = (Ideal.fromInt (nfQ5, z 11), boolVec [false, false])
      val gcQ5_11 = GChar.init prec (bnfQ5, modQ5_11)
      val chiQ5 = GChar.algebraic (gcQ5_11, Vector.fromList [0, 0], [z 1])
      val condQ5 = GChar.conductor (gcQ5_11, chiQ5)
      val prsQ5_19 = Ideal.primeDec (nfQ5, z 19, NONE)
      val prQ5_19a = List.nth (prsQ5_19, 0)
      val prQ5_19b = List.nth (prsQ5_19, 1)
      val idlQ5_19a = Ideal.fromPrime (nfQ5, prQ5_19a)
      val idlQ5_19b = Ideal.fromPrime (nfQ5, prQ5_19b)
      val idlQ5_361 = Ideal.mul (nfQ5, idlQ5_19a, idlQ5_19b)
      val vQ5_19a = checkWeightNorm ("Q5-w0-N19a", prec, nfQ5, gcQ5_11, chiQ5, idlQ5_19a, 0)
      val vQ5_19b = checkWeightNorm ("Q5-w0-N19b", prec, nfQ5, gcQ5_11, chiQ5, idlQ5_19b, 0)
      val vQ5_361 = checkWeightNorm ("Q5-w0-N361", prec, nfQ5, gcQ5_11, chiQ5, idlQ5_361, 0)
      val prsQ5_29 = Ideal.primeDec (nfQ5, z 29, NONE)
      val idlQ5_29a = Ideal.fromPrime (nfQ5, List.hd prsQ5_29)
      val vQ5_29a = checkWeightNorm ("Q5-w0-N29a", prec, nfQ5, gcQ5_11, chiQ5, idlQ5_29a, 0)
      val vQ5_19_29 = checkWeightNorm ("Q5-w0-N19*29", prec, nfQ5, gcQ5_11, chiQ5,
        Ideal.mul (nfQ5, idlQ5_19a, idlQ5_29a), 0)
      val eltQ5_2 = Nf.algToBasis (nfQ5, ratPoly [R.fromInt 2])
      val locQ5_19a = GChar.localComponent prec (gcQ5_11, chiQ5, prQ5_19a, eltQ5_2)

      (* Weight 1 Grossencharacter over Q(sqrt(5)) with modulus (11) *)
      val chiQ5W1 = GChar.algebraic (gcQ5_11, Vector.fromList [1, 1], [z 1])
      val vQ5W1_19a = checkWeightNorm ("Q5-w1-N19a", prec, nfQ5, gcQ5_11, chiQ5W1, idlQ5_19a, 2)
    in
      Expect.eq R.toString ("Qi w=4 conductor norm = 1", R.one,
        fn () => Ideal.norm (nfQi, condQiW4));
      Expect.that ("Qi w=4 isAlgebraic = SOME #[4, 0]",
        case GChar.isAlgebraic (gcQi1, chiQiW4) of
          SOME v => vecToList v = [4, 0]
        | NONE => false);
      Expect.that ("Qi w=4 multiplicative eval(I5*I13) = eval(I5)*eval(I13)",
        cbClose (prec, 50) (CB.mul prec (vQi5, vQi13), vQi65));
      Expect.that ("Qi w=4 localComponent(1+2i) agrees with eval((1+2i))",
        cbClose (prec, 50) (vQiElt, locQi5));
      Expect.that ("Qi w=4 newPrec(192) agrees with prec=128",
        cbClose (prec, 60) (vQi5, vQi5Hi));
      Expect.that ("Qi w=4 log/dualLog/identify non-empty finite",
        Vector.length logQi5 >= 1 andalso
        Vector.length dlogQiW4 >= 1 andalso
        Vector.length identQiW4 >= 1 andalso
        List.all RB.isFinite (vecToList logQi5) andalso
        List.all RB.isFinite (vecToList dlogQiW4) andalso
        List.all RB.isFinite (vecToList identQiW4));

      Expect.that ("Qi w=4 L-series checkFeq < ~30 (actual=" ^ Int.toString feqBitsQi ^ ")",
        feqBitsQi < ~30);
      Expect.that ("Qi w=4 L(3, chi) finite and nonzero",
        CB.isFinite (#value lValQiAt3) andalso CB.provablyNe (#value lValQiAt3, CB.zero));

      Expect.that ("Qi mod 4 w=1 isAlgebraic",
        Option.isSome (GChar.isAlgebraic (gcQi4, chiQi4_10)));
      Expect.that ("Qi mod 4 w=1 conductor divides (4)",
        R.den (Ideal.norm (nfQi, condQi4)) = z 1 andalso
        IntInf.mod (z 16, R.num (Ideal.norm (nfQi, condQi4))) = z 0);
      Expect.that ("Qi mod 4 w=1 eval at prime above 2 is 0",
        CB.containsZero (GChar.eval prec (gcQi4, chiQi4_10,
          Ideal.fromPrime (nfQi, List.hd (Ideal.primeDec (nfQi, z 2, NONE))))));
      Expect.eq R.toString ("Qi mod (27) conductor norm = 729", R.fromInt 729,
        fn () => Ideal.norm (nfQi, condQi27));

      Expect.eq R.toString ("Q3m w=6 conductor norm = 1", R.one,
        fn () => Ideal.norm (nfQ3m, condQ3mW6));
      Expect.that ("Q3m w=6 isAlgebraic = SOME #[6, 0]",
        case GChar.isAlgebraic (gcQ3m1, chiQ3mW6) of
          SOME v => vecToList v = [6, 0]
        | NONE => false);
      Expect.that ("Q3m w=6 multiplicative eval(I7*I13) = eval(I7)*eval(I13)",
        cbClose (prec, 50) (CB.mul prec (vQ3m7, vQ3m13), vQ3m91));

      Expect.that ("Q5 w=0 nontrivial character: eval(19a) or eval(29a) <> 1",
        CB.provablyNe (vQ5_19a, CB.one) orelse CB.provablyNe (vQ5_29a, CB.one));
      Expect.that ("Q5 w=0 nontrivial conductor > 1",
        R.compare (Ideal.norm (nfQ5, condQ5), R.one) = GREATER);
      Expect.that ("Q5 w=0 multiplicative (19a)*(19b)",
        cbClose (prec, 50) (CB.mul prec (vQ5_19a, vQ5_19b), vQ5_361));
      Expect.that ("Q5 w=0 multiplicative (19a)*(29a)",
        cbClose (prec, 50) (CB.mul prec (vQ5_19a, vQ5_29a), vQ5_19_29));
      Expect.that ("Q5 w=0 localComponent at 19a finite unit circle",
        rbClose (prec, 40) (RB.one, CB.abs prec locQ5_19a));
      Expect.that ("Q5 w=1 isAlgebraic",
        Option.isSome (GChar.isAlgebraic (gcQ5_11, chiQ5W1)));
      Expect.that ("Q5 w=1 |eval| = N",
        cbClose (prec, 40) (CB.fromRealBall (RB.fromInt 19),
          CB.fromRealBall (CB.abs prec vQ5W1_19a)))
    end

  (* ======================================================================== *)
  (* 4. NfTables: nfList (C3, S3, D4, A4, S4, A5 + fixtures) & subcyclo*      *)
  (* ======================================================================== *)

  fun idxSubgroup (n : IntInf.int, idx : IntInf.int) : AbelianGroup.subgroup =
    let
      val g = ZnStar.abelianGroup (ZnStar.init n)
      val subs = AbelianGroup.subgroupList {bound = SOME idx, exactIndex = true} g
    in
      case subs of
        s :: _ => s
      | [] => Expect.fail ("missing index-" ^ IntInf.toString idx ^ " subgroup of (Z/" ^ IntInf.toString n ^ "Z)*")
    end

  fun testNfTables () =
    let
      fun qList (hookOpt, grp, dMin, dMax, onlyReal) =
        NfTables.nfList {
          groupName = grp,
          discMin = z dMin,
          discMax = z dMax,
          onlyReal = onlyReal,
          dataHook = hookOpt
        }

      val c3List = qList (NONE, "C3", 1, 1000, NONE)
      val s3All = qList (NONE, "S3", 1, 60, NONE)
      val s3Real = qList (NONE, "S3", 140, 155, SOME true)
      val s3Imag = qList (NONE, "S3", 1, 60, SOME false)
      val d4Small = qList (NONE, "D4", 115, 120, NONE)
      val d4Sign =
        case d4Small of
          p :: _ => Nf.sign (Nf.init {poly = p, prec = 64, partialMaxOrder = true})
        | [] => (0, 0)
      val a4All = qList (NONE, "A4", 1, 5000, NONE)
      val a4Real = qList (NONE, "A4", 3136, 3136, SOME true)
      val a4Imag = qList (NONE, "A4", 3136, 3136, SOME false)
      val s4All = qList (NONE, "S4", 1, 500, NONE)
      val s4Real = qList (NONE, "S4", 229, 229, SOME true)
      val s4Imag = qList (NONE, "S4", 229, 229, SOME false)

      (* Temp nflistdata + nftables fixture test for A5 (5/4/0/0) and M11 *)
      fun testTempNfData () =
        let
          val root = OS.FileSys.tmpName ()
          val () = (OS.FileSys.remove root handle OS.SysErr _ => ())
          val nflDir = OS.Path.concat (root, "nflistdata")
          val d5Dir = OS.Path.concat (nflDir, "5")
          val d5_4Dir = OS.Path.concat (d5Dir, "4")
          val d5_4_0Dir = OS.Path.concat (d5_4Dir, "0")
          val a5File = OS.Path.concat (d5_4_0Dir, "0")
          val nftDir = OS.Path.concat (root, "nftables")
          val a5Table = OS.Path.concat (nftDir, "A5")
          val m11Table = OS.Path.concat (nftDir, "M11")
          val () = OS.FileSys.mkDir root
          val () = OS.FileSys.mkDir nflDir
          val () = OS.FileSys.mkDir d5Dir
          val () = OS.FileSys.mkDir d5_4Dir
          val () = OS.FileSys.mkDir d5_4_0Dir
          val () = OS.FileSys.mkDir nftDir
          fun writeTxt (p, s) =
            let val os = TextIO.openOut p in
              TextIO.output (os, s); TextIO.closeOut os
            end
          (* Non-totally-real A5: x^5 + 20*x + 16 (disc = 207360000 = 14400^2) *)
          (* Totally real A5: x^5 - 5*x^3 + 5*x - 1? No, x^5 - 2*x^4 - 4*x^3 + 6*x^2 + 3*x - 2? Use x^5 + 2*x^4 - 6*x^3 - 4*x^2 + 8*x - 4 or verified totally real A5 x^5 - 2*x^4 - 11*x^3 + 10*x^2 + 25*x - 19 *)
          val () = writeTxt (a5File, "[[16, 20, 0, 0, 0, 1], 14400]\n")
          val () = writeTxt (a5Table, "[[16, 20, 0, 0, 0, 1], 207360000]\n")
          val () = writeTxt (m11Table, "[[-1, 0, 1, 0, -2, 0, 1, 0, 0, 0, 0, 1], 1000000]\n")
          val tmpCfg : MathData.config = {dataDir = SOME root, budget = MathBudget.default}
          val tmpNfHook = SOME (MathTables.nfHook tmpCfg)
          val a5ResAll = qList (tmpNfHook, "A5", 1, 300000000, NONE)
          val a5ResReal = qList (tmpNfHook, "A5", 1, 300000000, SOME true)
          val a5ResImag = qList (tmpNfHook, "A5", 1, 300000000, SOME false)
          val m11Res = qList (tmpNfHook, "M11", 1, 2000000, NONE)
          fun cleanup () =
            (OS.FileSys.remove a5File handle OS.SysErr _ => ();
             OS.FileSys.remove a5Table handle OS.SysErr _ => ();
             OS.FileSys.remove m11Table handle OS.SysErr _ => ();
             OS.FileSys.rmDir d5_4_0Dir handle OS.SysErr _ => ();
             OS.FileSys.rmDir d5_4Dir handle OS.SysErr _ => ();
             OS.FileSys.rmDir d5Dir handle OS.SysErr _ => ();
             OS.FileSys.rmDir nflDir handle OS.SysErr _ => ();
             OS.FileSys.rmDir nftDir handle OS.SysErr _ => ();
             OS.FileSys.rmDir root handle OS.SysErr _ => ())
        in
          (Expect.that ("tmp nflistdata/nftables A5 NONE non-empty", not (List.null a5ResAll));
           Expect.that ("tmp A5 result has polGalois A5 (order 60)",
             List.all (fn p => #order (Galois.polGalois (fallbackHook, p)) = 60) a5ResAll);
           Expect.that ("tmp A5 SOME false non-empty and disjoint from SOME true",
             not (List.null a5ResImag) andalso
             List.length a5ResReal + List.length a5ResImag = List.length a5ResAll);
           Expect.eq Int.toString ("tmp nftables M11 count", 1, fn () => List.length m11Res);
           cleanup ())
          handle ex => (cleanup (); raise ex)
        end

      (* Real nflistdata / nftables if installed *)
      val () =
        if MathData.hasPackage (usrShareCfg, MathData.NfListData) then
          let val a5Ext = qList (SOME (MathTables.nfHook usrShareCfg), "A5", 1, 3000000, NONE) in
            Expect.that ("usrShare nflistdata A5 all deg 5",
              List.all (fn p => IntPoly.degree p = 5) a5Ext)
          end
        else ()

      (* subcycloHMinus, subcycloIwasawa, subcycloPClGp *)
      (* Trivial subgroup {1} has index phi(n) -> full Q(zeta_n); index 2 -> quadratic subfield *)
      val sub23Full = idxSubgroup (z 23, z 22)
      val sub23Quad = idxSubgroup (z 23, z 2)
      val sub31Full = idxSubgroup (z 31, z 30)
      val sub31Quad = idxSubgroup (z 31, z 2)
      val sub47Full = idxSubgroup (z 47, z 46)
      val sub47Quad = idxSubgroup (z 47, z 2)
      val sub7Full = idxSubgroup (z 7, z 6)

      val iw7 = NfTables.subcycloIwasawa (z 7, z 7, sub7Full)
      val iw23 = NfTables.subcycloIwasawa (z 3, z 23, sub23Quad)
      val iw23_2 = NfTables.subcycloIwasawa (z 2, z 23, sub23Quad)
      val iw31 = NfTables.subcycloIwasawa (z 3, z 31, sub31Quad)
      val iw47 = NfTables.subcycloIwasawa (z 5, z 47, sub47Quad)
      val m11Small = qList (NONE, "M11", 1, 1000, NONE)

      val pcl23_3 = NfTables.subcycloPClGp (z 3, z 23, sub23Quad)
      val pcl31_3 = NfTables.subcycloPClGp (z 3, z 31, sub31Quad)
      val pcl47_5 = NfTables.subcycloPClGp (z 5, z 47, sub47Quad)
      val pcl23_5 = NfTables.subcycloPClGp (z 5, z 23, sub23Quad)
    in
      Expect.eq Int.toString ("nfList C3 [1..1000] count", 5, fn () => List.length c3List);
      Expect.that ("nfList C3 all deg 3, C3, disc in [1..1000]",
        List.all (fn p =>
          let
            val d = IntInf.abs (Nf.disc {poly = p, maxPrimeOpt = NONE})
            val gid = Galois.polGalois (fallbackHook, p)
          in
            IntPoly.degree p = 3 andalso #order gid = 3 andalso
            IntInf.>= (d, z 1) andalso IntInf.<= (d, z 1000)
          end) c3List);

      Expect.eq Int.toString ("nfList S3 [1..60] all count", 4, fn () => List.length s3All);
      Expect.eq Int.toString ("nfList S3 [140..155] real count", 1, fn () => List.length s3Real);
      Expect.eq Int.toString ("nfList S3 [1..60] non-real count", 4, fn () => List.length s3Imag);

      Expect.eq Int.toString ("nfList D4 [115..120] count", 1, fn () => List.length d4Small);
      Expect.that ("nfList D4 [115..120] is totally complex (r1=0, r2=2)", d4Sign = (0, 2));

      Expect.eq Int.toString ("nfList A4 [1..5000] all count", 2, fn () => List.length a4All);
      Expect.eq Int.toString ("nfList A4 [3136..3136] real count", 0, fn () => List.length a4Real);
      Expect.eq Int.toString ("nfList A4 [3136..3136] non-real count", 1, fn () => List.length a4Imag);
      Expect.eq Int.toString ("nfList S4 [1..500] all count", 5, fn () => List.length s4All);
      Expect.eq Int.toString ("nfList S4 [229..229] real count", 0, fn () => List.length s4Real);
      Expect.eq Int.toString ("nfList S4 [229..229] non-real count", 1, fn () => List.length s4Imag);

      testTempNfData ();

      Expect.eq IntInf.toString ("subcycloHMinus(23, full)", z 3,
        fn () => NfTables.subcycloHMinus (z 23, sub23Full));
      Expect.eq IntInf.toString ("subcycloHMinus(23, quad)", z 3,
        fn () => NfTables.subcycloHMinus (z 23, sub23Quad));
      Expect.eq IntInf.toString ("subcycloHMinus(31, full)", z 9,
        fn () => NfTables.subcycloHMinus (z 31, sub31Full));
      Expect.eq IntInf.toString ("subcycloHMinus(31, quad)", z 3,
        fn () => NfTables.subcycloHMinus (z 31, sub31Quad));
      Expect.eq IntInf.toString ("subcycloHMinus(47, quad)", z 5,
        fn () => NfTables.subcycloHMinus (z 47, sub47Quad));
      Expect.eq IntInf.toString ("subcycloHMinus(47, full)", z 695,
        fn () => NfTables.subcycloHMinus (z 47, sub47Full));

      Expect.eq Int.toString ("subcycloIwasawa(7, 7) lambda", 0, fn () => #lambda iw7);
      Expect.eq Int.toString ("subcycloIwasawa(7, 7) mu", 0, fn () => #mu iw7);
      Expect.eq Int.toString ("subcycloIwasawa(7, 7) nu", 0, fn () => #nu iw7);

      Expect.eq Int.toString ("subcycloIwasawa(3, 23 quad) lambda", 1, fn () => #lambda iw23);
      Expect.eq Int.toString ("subcycloIwasawa(3, 23 quad) mu", 0, fn () => #mu iw23);

      Expect.eq Int.toString ("subcycloIwasawa(2, 23 quad) Kida lambda", 1, fn () => #lambda iw23_2);
      Expect.eq Int.toString ("subcycloIwasawa(2, 23 quad) Kida mu", 0, fn () => #mu iw23_2);
      Expect.eq Int.toString ("subcycloIwasawa(2, 23 quad) Kida nu", 0, fn () => #nu iw23_2);

      Expect.eq Int.toString ("nfList M11 [1..1000] fallback empty", 0, fn () => List.length m11Small);

      Expect.eq Int.toString ("subcycloIwasawa(3, 31 quad) lambda", 1, fn () => #lambda iw31);
      Expect.eq Int.toString ("subcycloIwasawa(3, 31 quad) mu", 0, fn () => #mu iw31);

      Expect.eq Int.toString ("subcycloIwasawa(5, 47 quad) lambda", 1, fn () => #lambda iw47);
      Expect.eq Int.toString ("subcycloIwasawa(5, 47 quad) mu", 0, fn () => #mu iw47);

      Expect.eq IntInf.toString ("subcycloPClGp(3, 23 quad) order", z 3,
        fn () => AbelianGroup.order pcl23_3);
      Expect.eq IntInf.toString ("subcycloPClGp(3, 31 quad) order", z 3,
        fn () => AbelianGroup.order pcl31_3);
      Expect.eq IntInf.toString ("subcycloPClGp(5, 47 quad) order", z 5,
        fn () => AbelianGroup.order pcl47_5);
      Expect.eq IntInf.toString ("subcycloPClGp(5, 23 quad) order", z 1,
        fn () => AbelianGroup.order pcl23_5)
    end

  (* ======================================================================== *)
  (* 5. Domain and boundary error tests across all three modules              *)
  (* ======================================================================== *)

  fun testErrors () =
    let
      val redPol = intPolyDesc [1, 0, ~1]
      val pS3 = intPolyDesc [1, 0, 0, 0, 0, 0, 108]
      val gS3 = Option.valOf (Galois.init (pS3, NONE))

      val bnfQi = Bnf.certify (Bnf.init {poly = intPoly [1, 0, 1], prec = 128, tech = NONE})
      val nfQi = Bnf.nf bnfQi
      val nfDeg3 = Nf.init {poly = intPolyDesc [1, 0, 0, ~2], prec = 64, partialMaxOrder = true}
      val modQi1 = (Ideal.fromInt (nfQi, z 1), boolVec [])
      val fracQi = Ideal.inv (nfQi, Ideal.fromInt (nfQi, z 2))
      val gcQi1 = GChar.init 128 (bnfQi, modQi1)
      val chiQiW4 = GChar.algebraic (gcQi1, Vector.fromList [4, 0], [])
      val prQi5 = List.hd (Ideal.primeDec (nfQi, z 5, NONE))
      val bnfQ5 = Bnf.certify (Bnf.init {poly = intPoly [~1, ~1, 1], prec = 128, tech = NONE})
      val nfQ5 = Bnf.nf bnfQ5
      val gcQ5 = GChar.init 128 (bnfQ5, (Ideal.fromInt (nfQ5, z 1), boolVec [false, false]))
      val sub23Full = idxSubgroup (z 23, z 22)
      val sub23Quad = idxSubgroup (z 23, z 2)
    in
      (* Galois errors *)
      expectAnyMathError ("err-galois-init-reducible", [MathError.NotIrreducible, MathError.Domain],
        fn () => Galois.init (redPol, NONE));
      expectAnyMathError ("err-galois-splittingInit-zero", [MathError.NotIrreducible, MathError.Domain],
        fn () => Galois.splittingInit (IntPoly.zero, NONE));
      expectAnyMathError ("err-galois-splittingInit-degbound", [MathError.Domain, MathError.Budget],
        fn () => Galois.splittingInit (intPolyDesc [1, 0, 0, 1, 1], SOME 12));
      expectAnyMathError ("err-galois-polGalois-reducible", [MathError.NotIrreducible, MathError.Domain],
        fn () => Galois.polGalois (fallbackHook, redPol));
      expectMathError ("err-galois-polGalois-deg8-missing", MathError.DataMissing,
        fn () => Galois.polGalois (fallbackHook, intPolyDesc [1, 0, 0, 0, 0, 0, 0, 0, ~2]));
      expectMathError ("err-galois-getGroup-domain", MathError.Domain,
        fn () => Galois.getGroup (fallbackHook, 0, 1));
      expectMathError ("err-galois-getName-missing", MathError.DataMissing,
        fn () => Galois.getName (fallbackHook, 99, 1));
      expectMathError ("err-galois-getPol-missing", MathError.DataMissing,
        fn () => Galois.getPol (fallbackHook, 99, 1, NONE));
      expectMathError ("err-galois-export-fmt", MathError.Domain,
        fn () => Galois.export (gS3, "unknown_fmt"));
      expectAnyMathError ("err-galois-nfResolvent-deg1", [MathError.Domain],
        fn () => Galois.nfResolvent (intPolyDesc [1, ~2], 0));
      expectAnyMathError ("err-galois-nfResolvent-reducible", [MathError.NotIrreducible, MathError.Domain],
        fn () => Galois.nfResolvent (redPol, 0));

      (* GChar errors *)
      expectMathError ("err-gchar-init-zero-ideal", MathError.Domain,
        fn () => GChar.init 128 (bnfQi, (Ideal.fromInt (nfQi, z 0), boolVec [])));
      expectMathError ("err-gchar-init-frac-ideal", MathError.Domain,
        fn () => GChar.init 128 (bnfQi, (fracQi, boolVec [])));
      expectMathError ("err-gchar-init-wrong-field-ideal", MathError.DimensionMismatch,
        fn () => GChar.init 128 (bnfQi, (Ideal.fromInt (nfDeg3, z 3), boolVec [])));
      expectMathError ("err-gchar-init-bad-arch", MathError.DimensionMismatch,
        fn () => GChar.init 128 (bnfQi, (Ideal.fromInt (nfQi, z 1), boolVec [false])));
      expectMathError ("err-gchar-alg-bad-len", MathError.DimensionMismatch,
        fn () => GChar.algebraic (gcQi1, Vector.fromList [1, 2, 3], []));
      expectMathError ("err-gchar-alg-inconsistent-pq", MathError.Domain,
        fn () => GChar.algebraic (gcQ5, Vector.fromList [1, 0, 2, 0], []));
      expectMathError ("err-gchar-alg-impossible-Qi-w1", MathError.Domain,
        fn () => GChar.algebraic (gcQi1, Vector.fromList [1, 0], []));
      expectMathError ("err-gchar-local-zero", MathError.DivByZero,
        fn () => GChar.localComponent 128 (gcQi1, chiQiW4, prQi5, Nf.zero nfQi));

      (* NfTables errors & empty ranges *)
      expectAnyMathError ("err-nftables-nfList-unknown-group", [MathError.Domain, MathError.DataMissing, MathError.Unsupported],
        fn () => NfTables.nfList {groupName = "NO_SUCH_GROUP_Z99", discMin = z 1, discMax = z 100,
                                  onlyReal = NONE, dataHook = NONE});
      expectAnyMathError ("err-nftables-nfList-empty-group", [MathError.Domain, MathError.Unsupported],
        fn () => NfTables.nfList {groupName = "", discMin = z 1, discMax = z 100,
                                  onlyReal = NONE, dataHook = NONE});
      Expect.eq Int.toString ("nfList 9T30 without data returns empty", 0,
        fn () => List.length (NfTables.nfList {groupName = "9T30", discMin = z 1, discMax = z 1000,
                                              onlyReal = NONE, dataHook = NONE}));
      Expect.eq Int.toString ("nfList inverted disc range empty", 0,
        fn () => List.length (NfTables.nfList {groupName = "C3", discMin = z 500, discMax = z 100,
                                              onlyReal = NONE, dataHook = NONE}));
      expectAnyMathError ("err-nftables-hminus-domain", [MathError.Domain],
        fn () => NfTables.subcycloHMinus (z 0, sub23Full));
      expectAnyMathError ("err-nftables-iwasawa-nonprime", [MathError.NotPrime, MathError.Domain],
        fn () => NfTables.subcycloIwasawa (z 4, z 23, sub23Full));
      expectAnyMathError ("err-nftables-iwasawa-bad-cond", [MathError.Domain],
        fn () => NfTables.subcycloIwasawa (z 3, z 0, sub23Quad));
      expectAnyMathError ("err-nftables-pclgp-nonprime", [MathError.NotPrime, MathError.Domain],
        fn () => NfTables.subcycloPClGp (z 6, z 23, sub23Full))
    end

  (* ======================================================================== *)
  (* 6. Audit regression tests (GChar + Galois correctness/precision/DoS)     *)
  (* ======================================================================== *)

  fun testAuditRegressions () =
    let
      val prec = 128

      (* GChar 1: Q(sqrt(-23)) (h = 3) mod 1, weight (2, 0) - regression for M0 class-relation sign bug *)
      val bnf23 = Bnf.certify (Bnf.init {poly = intPoly [6, ~1, 1], prec = prec, tech = NONE})
      val nf23 = Bnf.nf bnf23
      val gc23 = GChar.init prec (bnf23, (Ideal.fromInt (nf23, z 1), boolVec []))
      val chi23 = GChar.algebraic (gc23, Vector.fromList [2, 0], [z 0])
      val pr23_2 = List.hd (Ideal.primeDec (nf23, z 2, NONE))
      val idl23_2 = Ideal.fromPrime (nf23, pr23_2)
      val idl23_8 = Ideal.pow (nf23, idl23_2, z 3)
      val v23_1 = GChar.eval prec (gc23, chi23, idl23_2)
      val v23_3 = GChar.eval prec (gc23, chi23, idl23_8)
      val v23_1Cubed = CB.mul prec (CB.mul prec (v23_1, v23_1), v23_1)
      (* pr2^3 = ((3 +- sqrt(-23))/2), so alpha^2 = -7/2 +- (3/2)*sqrt(-23) *)
      val expRe23 = RB.fromRational prec (R.make (z ~7, z 2))
      val expImAbs23 = RB.mul prec (RB.fromRational prec (R.make (z 3, z 2)),
                                    RB.sqrt prec (RB.fromInt 23))

      (* GChar 2: Mixed-signature cubic Q(2^(1/3)) (r1=1, r2=1) algebraic weight w=1 *)
      val bnfCub = Bnf.certify (Bnf.init {poly = intPoly [~2, 0, 0, 1], prec = prec, tech = NONE})
      val nfCub = Bnf.nf bnfCub
      val gcCub = GChar.init prec (bnfCub, (Ideal.fromInt (nfCub, z 1), boolVec [false]))
      val chiCubShort = GChar.algebraic (gcCub, Vector.fromList [1, 1], [])
      val chiCubFull = GChar.algebraic (gcCub, Vector.fromList [1, 0, 1, 1], [])

      (* GChar 3: Ramified localComponent at pr2 of Q(i) mod 4, and higher-prec eval on 128-bit gc *)
      val bnfQi = Bnf.certify (Bnf.init {poly = intPoly [1, 0, 1], prec = prec, tech = NONE})
      val nfQi = Bnf.nf bnfQi
      val gcQi4 = GChar.init prec (bnfQi, (Ideal.fromInt (nfQi, z 4), boolVec []))
      val chiQi4 = GChar.algebraic (gcQi4, Vector.fromList [1, 0], [z 1])
      val prQi2 = List.hd (Ideal.primeDec (nfQi, z 2, NONE))
      val elt1pI = Nf.algToBasis (nfQi, ratPoly [R.fromInt 1, R.fromInt 1])
      val elt3 = Nf.algToBasis (nfQi, ratPoly [R.fromInt 3])
      val locRamUnif = GChar.localComponent prec (gcQi4, chiQi4, prQi2, elt1pI)
      val locRamUnit = GChar.localComponent prec (gcQi4, chiQi4, prQi2, elt3)
      val prQi5 = List.hd (Ideal.primeDec (nfQi, z 5, NONE))
      val idlQi5 = Ideal.fromPrime (nfQi, prQi5)
      val vQi5_128 = GChar.eval prec (gcQi4, chiQi4, idlQi5)
      val vQi5_256 = GChar.eval 256 (gcQi4, chiQi4, idlQi5)

      (* Galois 1: Q8 relative orders in subgroups + fixedField degree consistency *)
      val polQ8 = Galois.getPol (fallbackHook, 8, 4, NONE)
      val gQ8 = Option.valOf (Galois.init (polQ8, NONE))
      val subsQ8 = Galois.subgroups gQ8
      val q8SubsOk = List.all (fn s =>
        let
          val ordS = subOrder s
          val (ffPol, _) = Galois.fixedField (gQ8, s)
        in
          8 mod ordS = 0 andalso IntPoly.degree ffPol = 8 div ordS
        end) subsQ8

      (* Galois 2: identifyPerms fixes (Q8, D4, D6, F20, C2^3) & charTable on C2^3 *)
      val gD4 = Galois.splittingInit (intPolyDesc [1, 0, 0, 0, ~2], NONE)
      val gD6 = Galois.splittingInit (intPolyDesc [1, 0, 0, 0, 0, 0, 2], NONE)
      val gF20 = Galois.splittingInit (intPolyDesc [1, 0, 0, 0, 0, ~2], NONE)
      val polC2x3 = Galois.getPol (fallbackHook, 8, 5, NONE)
      val gC2x3 = Option.valOf (Galois.init (polC2x3, NONE))
      val ctC2x3 = Galois.charTable prec gC2x3

      (* Galois 3: polGalois large-coefficient logarithmic precision (no O(R) OOM) *)
      val gidLarge = Galois.polGalois (fallbackHook, intPolyDesc [1, 0, 0, ~1000000, 1])

      (* Galois 4: nfResolvent on D5 (square disc -> deg 2 subfield) and A3 (spec 2 -> IntPoly.x) *)
      val resD5 = Galois.nfResolvent (intPolyDesc [1, 0, 0, 0, ~5, 12], 0)
      val resA3Quad = Galois.nfResolvent (intPolyDesc [1, 0, ~3, 1], 2)
      val pC5 = intPolyDesc [1, 1, ~4, ~3, 3, 1]
    in
      Expect.that ("gchar-Q-23-isAlg",
        case GChar.isAlgebraic (gc23, chi23) of
          SOME v => vecToList v = [2, 0]
        | NONE => false);
      Expect.that ("gchar-Q-23-mult-pr2^3",
        cbClose (prec, 48) (v23_1Cubed, v23_3));
      Expect.that ("gchar-Q-23-re-exact",
        rbClose (prec, 48) (expRe23, CB.re v23_3));
      Expect.that ("gchar-Q-23-im-exact",
        rbClose (prec, 48) (expImAbs23, RB.abs (CB.im v23_3)));

      Expect.that ("gchar-cubic-mixed-short-isAlg",
        case GChar.isAlgebraic (gcCub, chiCubShort) of
          SOME v => vecToList v = [1, 0, 1, 1]
        | NONE => false);
      Expect.that ("gchar-cubic-mixed-full-isAlg",
        case GChar.isAlgebraic (gcCub, chiCubFull) of
          SOME v => vecToList v = [1, 0, 1, 1]
        | NONE => false);

      Expect.that ("gchar-Qi4-ramified-unif-finite-nonzero",
        CB.isFinite locRamUnif andalso CB.provablyNe (locRamUnif, CB.zero));
      Expect.that ("gchar-Qi4-ramified-unit-abs1",
        rbClose (prec, 40) (RB.one, CB.abs prec locRamUnit));
      Expect.that ("gchar-eval-higher-prec-refresh",
        cbClose (prec, 60) (vQi5_128, vQi5_256));

      Expect.that ("galois-Q8-identify-(8,4)", Galois.identify gQ8 = (8, 4));
      Expect.eq Int.toString ("galois-Q8-subgroup-count", 6, fn () => List.length subsQ8);
      Expect.that ("galois-Q8-subgroups-rel-orders-and-fixedFields", q8SubsOk);
      Expect.that ("galois-D4-identify-(8,3)", Galois.identify gD4 = (8, 3));
      Expect.that ("galois-D6-identify-(12,4)", Galois.identify gD6 = (12, 4));
      Expect.that ("galois-F20-identify-(20,3)", Galois.identify gF20 = (20, 3));
      Expect.that ("galois-C2x3-identify-(8,5)", Galois.identify gC2x3 = (8, 5));
      Expect.eq Int.toString ("galois-C2x3-charTable-8-classes", 8,
        fn () => List.length (#conjClasses ctC2x3));

      Expect.eq Int.toString ("galois-polGalois-large-coeff-S4", 24, fn () => #order gidLarge);
      Expect.eq Int.toString ("galois-nfResolvent-D5-deg2", 2, fn () => IntPoly.degree resD5);
      Expect.that ("galois-nfResolvent-D5-irred", PolyFactor.isIrreducibleInt resD5);
      Expect.that ("galois-nfResolvent-A3-spec2-trivial", resA3Quad = IntPoly.x);

      expectMathError ("err-gchar-init-prec0", MathError.Precision,
        fn () => GChar.init 0 (bnfQi, (Ideal.fromInt (nfQi, z 1), boolVec [])));
      expectMathError ("err-gchar-eval-prec0", MathError.Precision,
        fn () => GChar.eval 0 (gcQi4, chiQi4, idlQi5));
      expectMathError ("err-gchar-eval-zero-idl", MathError.Domain,
        fn () => GChar.eval 128 (gcQi4, chiQi4, Ideal.fromInt (nfQi, z 0)));
      expectMathError ("err-galois-init-nonprime-hint", MathError.NotPrime,
        fn () => Galois.init (pC5, SOME (z 4)));
      expectMathError ("err-galois-init-bad-hint", MathError.Domain,
        fn () => Galois.init (pC5, SOME (z 1)));
      expectMathError ("err-galois-charTable-prec0", MathError.Precision,
        fn () => Galois.charTable 0 gC2x3)
    end

  val tests =
    Test.describe "math/nf/galois_gchar_tables"
      [Test.it "galois-structure-subgroups-fixedfields" testGaloisStructureAndSubfields,
       Test.it "galois-chars-polgalois-galpol-resolvent" testCharsPolGaloisGalpolResolvent,
       Test.it "gchar-hecke-grossencharacters" testGChar,
       Test.it "nftables-nflist-subcyclo-iwasawa" testNfTables,
       Test.it "errors-and-boundaries" testErrors,
       Test.it "audit-regressions" testAuditRegressions]
end

structure GaloisGCharTablesTestMain =
  Main (struct val name = "math/nf/galois_gchar_tables" val tests = GaloisGCharTablesTest.tests end)
val () = GaloisGCharTablesTestMain.main ()
