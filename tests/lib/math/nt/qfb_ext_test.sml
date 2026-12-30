(* libraries: test/unit rational random math/algebra math/realinf math/nt *)
(* Acceptance tests for Magma V2.30 Chapter H35 Qfb extensions in lib/math/nt:
   isFundamentalDiscriminant, conductor, fundamentalDiscriminant, principalForm,
   equivalentTransform, isEquivalent, classGroup, ambiguousForms,
   genusCharacters, representPrime, hilbertClassPoly, and weberClassPoly,
   cross-checked against PARI/GP qfbclassno / quadclassunit / bnfnarrow / polclass. *)

structure QfbExtTest =
struct
  fun z (n : int) : IntInf.int = IntInf.fromInt n

  fun zs (s : string) : IntInf.int =
    case IntInf.fromString s of
      SOME v => v
    | NONE => Expect.fail ("bad IntInf literal: " ^ s)

  fun expectMathError (label : string, expected : MathError.kind, f : unit -> 'a) : unit =
    (ignore (f ()); Expect.fail (label ^ ": did not raise"))
    handle MathError.Error {kind, msg, ...} =>
      if kind = expected then Expect.that (label, true)
      else Expect.fail (label ^ ": wrong error kind (" ^ msg ^ ")")

  fun infListShow (xs : IntInf.int list) : string =
    "[" ^ String.concatWith ", " (List.map IntInf.toString xs) ^ "]"

  fun vecToList (v : 'a vector) : 'a list =
    List.tabulate (Vector.length v, fn i => Vector.sub (v, i))

  fun intListShow (xs : int list) : string =
    "[" ^ String.concatWith ", " (List.map Int.toString xs) ^ "]"

  fun applySl2 (q : Qfb.t, m : Qfb.sl2) : Qfb.t =
    let
      val (a, b, c) = Qfb.coeffs q
      val {u00, u01, u10, u11} = m
      val a' = Qfb.eval (q, u00, u10)
      val c' = Qfb.eval (q, u01, u11)
      val two = z 2
      val b' =
        IntInf.+ (IntInf.* (two, IntInf.* (a, IntInf.* (u00, u01))),
          IntInf.+ (IntInf.* (b, IntInf.+ (IntInf.* (u00, u11), IntInf.* (u01, u10))),
                    IntInf.* (two, IntInf.* (c, IntInf.* (u10, u11)))))
    in
      Qfb.make (a', b', c')
    end

  fun detSl2 ({u00, u01, u10, u11} : Qfb.sl2) : IntInf.int =
    IntInf.- (IntInf.* (u00, u11), IntInf.* (u01, u10))

  (* ================================================================ *)
  (* 1. Discriminants, conductors, and principal forms                *)
  (* ================================================================ *)

  fun testDiscriminantsAndPrincipal () =
    let
      val () = List.app (fn d =>
        Expect.that ("isFund-true-" ^ IntInf.toString d, Qfb.isFundamentalDiscriminant d))
        [z ~3, z ~4, z ~7, z ~8, z ~15, z ~23, z ~84, z 5, z 8, z 12, z 40, z 229]

      val () = List.app (fn d =>
        Expect.that ("isFund-false-" ^ IntInf.toString d, not (Qfb.isFundamentalDiscriminant d)))
        [z 0, z 1, z 4, z 9, z ~12, z ~16, z ~28, z ~975, z 45, z 2, z 3, z ~1, z ~2]

      val () = Expect.eq IntInf.toString ("cond--23", z 1, fn () => Qfb.conductor (z ~23))
      val () = Expect.eq IntInf.toString ("cond--84", z 1, fn () => Qfb.conductor (z ~84))
      val () = Expect.eq IntInf.toString ("cond--12", z 2, fn () => Qfb.conductor (z ~12))
      val () = Expect.eq IntInf.toString ("cond--975", z 5, fn () => Qfb.conductor (z ~975))
      val () = Expect.eq IntInf.toString ("cond--64", z 4, fn () => Qfb.conductor (z ~64))
      val () = Expect.eq IntInf.toString ("cond-40", z 1, fn () => Qfb.conductor (z 40))
      val () = Expect.eq IntInf.toString ("cond-45", z 3, fn () => Qfb.conductor (z 45))
      val () = expectMathError ("cond-invalid-0", MathError.Domain, fn () => Qfb.conductor (z 0))
      val () = expectMathError ("cond-invalid-sq", MathError.Domain, fn () => Qfb.conductor (z 9))
      val () = expectMathError ("cond-invalid-mod4", MathError.Domain, fn () => Qfb.conductor (z 2))

      val () = Expect.eq IntInf.toString ("fund--23", z ~23, fn () => Qfb.fundamentalDiscriminant (z ~23))
      val () = Expect.eq IntInf.toString ("fund--12", z ~3, fn () => Qfb.fundamentalDiscriminant (z ~12))
      val () = Expect.eq IntInf.toString ("fund--975", z ~39, fn () => Qfb.fundamentalDiscriminant (z ~975))
      val () = Expect.eq IntInf.toString ("fund-45", z 5, fn () => Qfb.fundamentalDiscriminant (z 45))
      val () = Expect.eq IntInf.toString ("fund-2", z 8, fn () => Qfb.fundamentalDiscriminant (z 2))
      val () = Expect.eq IntInf.toString ("fund--1", z ~4, fn () => Qfb.fundamentalDiscriminant (z ~1))
      val () = expectMathError ("fund-invalid-sq", MathError.Domain, fn () => Qfb.fundamentalDiscriminant (z 4))

      (* Principal forms for negative and positive discriminants *)
      val () = List.app (fn d =>
        let
          val p = Qfb.principalForm d
        in
          Expect.eq IntInf.toString ("princ-disc-" ^ IntInf.toString d, d, fn () => Qfb.disc p);
          Expect.that ("princ-id-" ^ IntInf.toString d, Qfb.isEquivalent (Qfb.comp (p, p), p))
        end) [z ~23, z ~84, z ~975, z 12, z 40, z 229]
    in
      ()
    end

  (* ================================================================ *)
  (* 2. SL_2(Z) Equivalence and equivalentTransform                   *)
  (* ================================================================ *)

  fun testEquivalence () =
    let
      val mats : Qfb.sl2 list = [
        {u00 = z 3, u01 = z 2, u10 = z 1, u11 = z 1},
        {u00 = z 5, u01 = z 3, u10 = z 3, u11 = z 2},
        {u00 = z 7, u01 = z 5, u10 = z 4, u11 = z 3},
        {u00 = z ~4, u01 = z ~7, u10 = z 3, u11 = z 5}
      ]
      val baseForms = [
        ("neg23-1", Qfb.make (z 1, z 1, z 6)),
        ("neg23-2", Qfb.make (z 2, z 1, z 3)),
        ("neg84-2", Qfb.make (z 2, z 2, z 11)),
        ("neg975-g", Qfb.make (z 2, z 1, z 122)),
        ("pos40-1", Qfb.make (z 1, z 0, z ~10)),
        ("pos40-2", Qfb.make (z 2, z 0, z ~5)),
        ("pos229-g", Qfb.make (z 3, z 11, z ~9)),
        ("pos12-1", Qfb.make (z 1, z 0, z ~3))
      ]
      val () = List.app (fn (lbl, q1) =>
        List.app (fn m =>
          let
            val q2 = applySl2 (q1, m)
          in
            Expect.that (lbl ^ "-isEquiv", Qfb.isEquivalent (q1, q2));
            case Qfb.equivalentTransform (q1, q2) of
              NONE => Expect.fail (lbl ^ ": expected SOME transform")
            | SOME mFound =>
                (Expect.eq IntInf.toString (lbl ^ "-det1", z 1, fn () => detSl2 mFound);
                 Expect.that (lbl ^ "-exact-transform", applySl2 (q1, mFound) = q2))
          end) mats) baseForms

      (* Non-equivalent checks *)
      val () = Expect.that ("neg23-1-neq-2", not (Qfb.isEquivalent (Qfb.make (z 1, z 1, z 6), Qfb.make (z 2, z 1, z 3))))
      val () = Expect.that ("neg23-2-neq-inv2", not (Qfb.isEquivalent (Qfb.make (z 2, z 1, z 3), Qfb.make (z 2, z ~1, z 3))))
      val () = Expect.that ("pos40-1-eq-neg1",
        Qfb.isEquivalent (Qfb.make (z 1, z 0, z ~10), Qfb.make (z ~1, z 0, z 10)))
      val () =
        case Qfb.equivalentTransform (Qfb.make (z 1, z 0, z ~10), Qfb.make (z ~1, z 0, z 10)) of
          SOME m =>
            (Expect.eq IntInf.toString ("pos40-neg1-det1", z 1, fn () => detSl2 m);
             Expect.that ("pos40-neg1-exact",
               applySl2 (Qfb.make (z 1, z 0, z ~10), m) = Qfb.make (z ~1, z 0, z 10)))
        | NONE => Expect.fail "pos40: (1,0,-10) and (-1,0,10) must be SL2-equivalent"
      val () = Expect.that ("pos40-1-neq-2",
        not (Qfb.isEquivalent (Qfb.make (z 1, z 0, z ~10), Qfb.make (z 2, z 0, z ~5))))
      (* D = 12: N(2 + sqrt 3) = +1 so (1,0,-3) and (-1,0,3) are NOT properly SL_2(Z)-equivalent! *)
      val () = Expect.that ("pos12-1-neq-neg1",
        not (Qfb.isEquivalent (Qfb.make (z 1, z 0, z ~3), Qfb.make (z ~1, z 0, z 3))))
    in
      ()
    end

  (* ================================================================ *)
  (* 3. Class groups, ambiguous forms, and genus characters (PARI/GP) *)
  (* ================================================================ *)

  fun testClassGroupAmbiguousGenus () =
    let
      fun verifyClassGroup (d : IntInf.int, expInvs : IntInf.int list, expAmbigCount : int) =
        let
          val lbl = "D=" ^ IntInf.toString d
          val {group, generators} = Qfb.classGroup d
          val invs = AbelianGroup.invariants group
          val () = Expect.equal (fn (a, b) => a = b, infListShow) (lbl ^ "-invs", expInvs, fn () => invs)
          val () = Expect.eq Int.toString (lbl ^ "-gen-len", List.length expInvs, fn () => List.length generators)
          val idF = Qfb.principalForm d
          (* Check each generator has exact order di *)
          val () = ListPair.app (fn (di, gi) =>
            let
              val () = Expect.that (lbl ^ "-gen-pow-id", Qfb.isEquivalent (Qfb.pow (gi, di), idF))
              val {factors, ...} = FactorInt.factorInt di
              val exactOrd =
                List.all (fn (p, _) =>
                  not (Qfb.isEquivalent (Qfb.pow (gi, IntInf.quot (di, p)), idF))) factors
            in
              Expect.that (lbl ^ "-gen-exact-order", exactOrd)
            end) (invs, generators)
          (* Generate ALL elements from the canonical generators and verify pairwise distinctness *)
          fun genAll ([], []) = [idF]
            | genAll (di :: ds, gi :: gs) =
                let
                  val rest = genAll (ds, gs)
                  val dInt = IntInf.toInt di
                  fun powers (e, cur, acc) =
                    if e >= dInt then acc
                    else powers (e + 1, Qfb.comp (cur, gi), cur :: acc)
                  val powList = powers (0, idF, [])
                in
                  List.concat (List.map (fn p => List.map (fn f => Qfb.comp (p, f)) rest) powList)
                end
            | genAll _ = Expect.fail (lbl ^ ": mismatched invariants/generators")
          val allElems = genAll (invs, generators)
          val ord = IntInf.toInt (AbelianGroup.order group)
          val () = Expect.eq Int.toString (lbl ^ "-elem-count", ord, fn () => List.length allElems)
          fun allDistinct [] = true
            | allDistinct (x :: xs) =
                not (List.exists (fn y => Qfb.isEquivalent (x, y)) xs) andalso allDistinct xs
          val () = Expect.that (lbl ^ "-elems-distinct", allDistinct allElems)

          (* Ambiguous forms = exact 2-torsion subgroup Cl^+(D)[2] *)
          val ambigs = Qfb.ambiguousForms d
          val () = Expect.eq Int.toString (lbl ^ "-ambig-count", expAmbigCount, fn () => List.length ambigs)
          val () = Expect.that (lbl ^ "-ambig-2torsion",
            List.all (fn f => Qfb.isEquivalent (Qfb.comp (f, f), idF)) ambigs)
          val () = Expect.that (lbl ^ "-ambig-distinct", allDistinct ambigs)

          (* Genus characters: count distinct genus tuples across allElems equals #ambigs *)
          val allChars = List.map Qfb.genusCharacters allElems
          fun countDistinct [] acc = List.length acc
            | countDistinct (x :: xs) acc =
                if List.exists (fn y => y = x) acc then countDistinct xs acc
                else countDistinct xs (x :: acc)
          val nGenera = countDistinct allChars []
          val () = Expect.eq Int.toString (lbl ^ "-genus-count-eq-ambig", expAmbigCount, fn () => nGenera)
        in
          ()
        end

      (* Cross-checked against live PARI/GP qfbclassno / quadclassunit / bnfnarrow:
         D = -23: [3], h = 3, 1 ambig
         D = -84: [2, 2], h = 4, 4 ambigs
         D = -975: [2, 8], h = 16, 4 ambigs
         D = 40: [2], h^+ = h = 2, 2 ambigs
         D = 229: [3], h^+ = h = 3, 1 ambig
         D = 12: [2], h^+ = 2, 2 ambigs
         D = -7, -12, 5, 8: trivial [] *)
      val () = verifyClassGroup (z ~23, [z 3], 1)
      val () = verifyClassGroup (z ~84, [z 2, z 2], 4)
      val () = verifyClassGroup (z ~975, [z 2, z 8], 4)
      val () = verifyClassGroup (z 40, [z 2], 2)
      val () = verifyClassGroup (z 229, [z 3], 1)
      val () = verifyClassGroup (z 12, [z 2], 2)
      val () = verifyClassGroup (z ~7, [], 1)
      val () = verifyClassGroup (z ~12, [], 1)
      val () = verifyClassGroup (z ~32, [z 2], 2)
      val () = verifyClassGroup (z ~64, [z 2], 2)
      val () = verifyClassGroup (z ~36, [z 2], 2)
      val () = verifyClassGroup (z 5, [], 1)
      val () = verifyClassGroup (z 8, [], 1)

      (* Verify exact reduced ambiguous forms of D = -975 match PARI/GP:
         [(1,1,244), (3,3,82), (13,13,22), (16,7,16)] *)
      val amb975 = List.map Qfb.coeffs (Qfb.ambiguousForms (z ~975))
      val () = Expect.that ("ambig--975-exact",
        amb975 = [(z 1, z 1, z 244), (z 3, z 3, z 82), (z 13, z 13, z 22), (z 16, z 7, z 16)])

      (* Verify genus characters of D = 12 distinguish (1,0,-3) vs (-1,0,3) *)
      val gc12a = Qfb.genusCharacters (Qfb.make (z 1, z 0, z ~3))
      val gc12b = Qfb.genusCharacters (Qfb.make (z ~1, z 0, z 3))
      val () = Expect.equal (fn (a, b) => a = b, intListShow) ("gc12-princ", [1, 1], fn () => gc12a)
      val () = Expect.equal (fn (a, b) => a = b, intListShow) ("gc12-neg", [~1, ~1], fn () => gc12b)
    in
      ()
    end

  (* ================================================================ *)
  (* 4. Prime representation (representPrime)                         *)
  (* ================================================================ *)

  fun testRepresentPrime () =
    let
      val fSumSq = Qfb.make (z 1, z 0, z 1)
      val () = List.app (fn p =>
        case Qfb.representPrime (fSumSq, p) of
          SOME (x, y) => Expect.eq IntInf.toString ("rep-sumsq-" ^ IntInf.toString p, p, fn () => Qfb.eval (fSumSq, x, y))
        | NONE => Expect.fail ("expected representation of " ^ IntInf.toString p)) [z 2, z 5, z 13, z 29, z 97]
      val () = List.app (fn p =>
        Expect.that ("norep-sumsq-" ^ IntInf.toString p, not (Option.isSome (Qfb.representPrime (fSumSq, p)))))
        [z 3, z 7, z 11, z 19]

      (* D = -23: principal (1,1,6) vs non-principal (2,1,3) *)
      val f23a = Qfb.make (z 1, z 1, z 6)
      val f23b = Qfb.make (z 2, z 1, z 3)
      val () =
        case Qfb.representPrime (f23a, z 59) of
          SOME (x, y) => Expect.eq IntInf.toString ("rep-23a-59", z 59, fn () => Qfb.eval (f23a, x, y))
        | NONE => Expect.fail "expected (1,1,6) to represent 59"
      val () = Expect.that ("norep-23b-59", not (Option.isSome (Qfb.representPrime (f23b, z 59))))
      val () = List.app (fn p =>
        case Qfb.representPrime (f23b, p) of
          SOME (x, y) => Expect.eq IntInf.toString ("rep-23b-" ^ IntInf.toString p, p, fn () => Qfb.eval (f23b, x, y))
        | NONE => Expect.fail ("expected (2,1,3) to represent " ^ IntInf.toString p)) [z 2, z 3, z 13]
      val () = List.app (fn p =>
        Expect.that ("norep-23a-" ^ IntInf.toString p, not (Option.isSome (Qfb.representPrime (f23a, p)))))
        [z 2, z 3, z 13]

      (* Indefinite form x^2 - 2*y^2 (D = 8) *)
      val fIndef = Qfb.make (z 1, z 0, z ~2)
      val () = List.app (fn p =>
        case Qfb.representPrime (fIndef, p) of
          SOME (x, y) => Expect.eq IntInf.toString ("rep-indef8-" ^ IntInf.toString p, p, fn () => Qfb.eval (fIndef, x, y))
        | NONE => Expect.fail ("expected x^2-2y^2 to represent " ^ IntInf.toString p)) [z 2, z 7, z 17, z 23]
      val () = List.app (fn p =>
        Expect.that ("norep-indef8-" ^ IntInf.toString p, not (Option.isSome (Qfb.representPrime (fIndef, p)))))
        [z 3, z 5, z 11]

      val () = expectMathError ("rep-nonprime", MathError.NotPrime, fn () => Qfb.representPrime (fSumSq, z 15))
    in
      ()
    end

  (* ================================================================ *)
  (* 5. Hilbert and Weber class polynomials (PARI/GP polclass)        *)
  (* ================================================================ *)

  fun testClassPolynomials () =
    let
      val () = Expect.equal (fn (a, b) => a = b, infListShow) ("hilbert--7",
        [z 3375, z 1], fn () => vecToList (Qfb.hilbertClassPoly (z ~7)))
      val () = Expect.equal (fn (a, b) => a = b, infListShow) ("hilbert--15",
        [z ~121287375, z 191025, z 1], fn () => vecToList (Qfb.hilbertClassPoly (z ~15)))
      val () = Expect.equal (fn (a, b) => a = b, infListShow) ("hilbert--23",
        [zs "12771880859375", zs "~5151296875", z 3491750, z 1],
        fn () => vecToList (Qfb.hilbertClassPoly (z ~23)))
      val () = Expect.equal (fn (a, b) => a = b, infListShow) ("hilbert--84",
        [zs "~5133201653210986057826304", zs "88821246589810089394176",
         zs "~5663679223085309952", zs "~3196800946944", z 1],
        fn () => vecToList (Qfb.hilbertClassPoly (z ~84)))

      (* Weber class polynomials: f-invariant (3 nmid D) and f^3-invariant (3 | D) *)
      val () = Expect.equal (fn (a, b) => a = b, infListShow) ("weber--7",
        [z 1, z 1], fn () => vecToList (Qfb.weberClassPoly (z ~7)))
      val () = Expect.equal (fn (a, b) => a = b, infListShow) ("weber--23",
        [z 1, z 0, z ~1, z 1], fn () => vecToList (Qfb.weberClassPoly (z ~23)))
      val () = Expect.equal (fn (a, b) => a = b, infListShow) ("weber--31",
        [z 1, z 1, z 0, z 1], fn () => vecToList (Qfb.weberClassPoly (z ~31)))
      val () = Expect.equal (fn (a, b) => a = b, infListShow) ("weber--47",
        [z 1, z 0, z ~1, z 2, z ~2, z 1], fn () => vecToList (Qfb.weberClassPoly (z ~47)))
      val () = Expect.equal (fn (a, b) => a = b, infListShow) ("weber--71",
        [z 1, z 2, z ~1, z ~1, z 1, z ~1, z ~1, z 1], fn () => vecToList (Qfb.weberClassPoly (z ~71)))
      val () = Expect.equal (fn (a, b) => a = b, infListShow) ("weber--15-f3",
        [z ~1, z ~1, z 1], fn () => vecToList (Qfb.weberClassPoly (z ~15)))
      val () = Expect.equal (fn (a, b) => a = b, infListShow) ("weber--39-f3",
        [z ~1, z ~3, z 4, z ~2, z 1], fn () => vecToList (Qfb.weberClassPoly (z ~39)))

      val () = expectMathError ("hilbert-pos", MathError.Domain, fn () => Qfb.hilbertClassPoly (z 40))
      val () = expectMathError ("weber-mod8", MathError.Domain, fn () => Qfb.weberClassPoly (z ~84))
    in
      ()
    end

  val tests =
    Test.describe "math/nt/qfb_ext"
      [Test.it "discriminants-and-principal" testDiscriminantsAndPrincipal,
       Test.it "sl2-equivalence" testEquivalence,
       Test.it "classgroup-ambiguous-genus" testClassGroupAmbiguousGenus,
       Test.it "represent-prime" testRepresentPrime,
       Test.it "hilbert-and-weber-class-polys" testClassPolynomials]
end

structure QfbExtTestMain =
  Main (struct val name = "math/nt/qfb_ext" val tests = QfbExtTest.tests end)
val () = QfbExtTestMain.main ()
