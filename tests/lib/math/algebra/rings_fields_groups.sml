(* libraries: test/unit rational io math/algebra *)
(* M4 black-box acceptance tests for lib/math/algebra modules:
   Zn, FiniteField, AbelianGroup, and Perm, with differential vectors
   checked against PARI/GP and FLINT. *)

structure RingsFieldsGroupsTest =
struct
  structure R = Rational

  fun z (n : int) : IntInf.int = IntInf.fromInt n

  fun zs (s : string) : IntInf.int =
    case IntInf.fromString s of
      SOME v => v
    | NONE => Expect.fail ("bad IntInf literal: " ^ s)

  fun zList (xs : int list) : IntInf.int list = List.map z xs

  fun zVec (xs : int list) : IntInf.int vector = Vector.fromList (zList xs)

  fun expectMathError (label : string, expected : MathError.kind, f : unit -> 'a) : unit =
    Expect.raises
      (label,
       fn MathError.Error {kind, ...} => kind = expected | _ => false,
       f)

  fun vecEq (eqElem : 'a * 'a -> bool) (a : 'a vector, b : 'a vector) : bool =
    let
      val na = Vector.length a
    in
      na = Vector.length b andalso
      let
        fun go i =
          if i >= na then true
          else eqElem (Vector.sub (a, i), Vector.sub (b, i)) andalso go (i + 1)
      in
        go 0
      end
    end

  fun listEq (eqElem : 'a * 'a -> bool) (xs : 'a list, ys : 'a list) : bool =
    case (xs, ys) of
      ([], []) => true
    | (x :: xt, y :: yt) => eqElem (x, y) andalso listEq eqElem (xt, yt)
    | _ => false

  fun zVecEq (a : IntInf.int vector, b : IntInf.int vector) : bool =
    vecEq (fn (x, y) => x = y) (a, b)

  fun zVecShow (v : IntInf.int vector) : string =
    "[" ^ String.concatWith ", "
      (List.tabulate (Vector.length v, fn i => IntInf.toString (Vector.sub (v, i)))) ^ "]"

  fun zListShow (xs : IntInf.int list) : string =
    "[" ^ String.concatWith ", " (List.map IntInf.toString xs) ^ "]"

  fun iListShow (xs : int list) : string =
    "[" ^ String.concatWith ", " (List.map Int.toString xs) ^ "]"

  fun iListListShow (xss : int list list) : string =
    "[" ^ String.concatWith ", " (List.map iListShow xss) ^ "]"

  fun hnfShow (cols : IntInf.int vector vector) : string =
    "[" ^ String.concatWith "; "
      (List.tabulate (Vector.length cols, fn i => zVecShow (Vector.sub (cols, i)))) ^ "]"

  fun hnfEq (a : IntInf.int vector vector, b : IntInf.int vector vector) : bool =
    vecEq zVecEq (a, b)

  (* ---- 1. Zn ---- *)
  fun testZn () =
    let
      val r1 = Zn.make (z 1)
      val r3 = Zn.make (z 3)
      val r5 = Zn.make (z 5)
      val r6 = Zn.make (z 6)
      val r10 = Zn.make (z 10)
      val r12 = Zn.make (z 12)
      val r15 = Zn.make (z 15)

      (* 129+ bit odd moduli for Montgomery REDC *)
      val m1 = zs "680564733841876926926749214863536422927" (* 2^129 + 15 *)
      val m2 = zs "680564733841876926926749214863536422933" (* 2^129 + 21 *)
      val rm1 = Zn.make m1
      val rm2 = Zn.make m2
      val aBig = zs "123456789012345678901234567890123456789"
      val bBig = zs "98765432109876543210987654321098765432"
      val ea = Zn.ofInt (rm1, aBig)
      val eb = Zn.ofInt (rm2, bBig)

      (* 131-bit composite odd modulus 3 * (2^129 + 15) *)
      val mComp = IntInf.* (z 3, m1)
      val rmComp = Zn.make mComp
      val nonUnit3 = Zn.ofInt (rmComp, z 6)
    in
      expectMathError ("Zn.make-0", MathError.Domain, fn () => Zn.make (z 0));
      expectMathError ("Zn.make-neg", MathError.Domain, fn () => Zn.make (z ~7));

      (* Z/1Z *)
      Expect.eq IntInf.toString ("Z/1Z.modulus", z 1, fn () => Zn.modulus r1);
      Expect.eq IntInf.toString ("Z/1Z.char", z 1, fn () => Zn.characteristic r1);
      Expect.that ("Z/1Z.zero=one",
        Zn.zero r1 = Zn.one r1
        andalso Zn.isZero (Zn.one r1)
        andalso Zn.lift (Zn.ofInt (r1, z 42)) = z 0
        andalso Zn.centerLift (r1, Zn.zero r1) = z 0);
      Expect.that ("Z/1Z.inv-pow",
        Zn.invOpt (r1, Zn.zero r1) = SOME (Zn.zero r1)
        andalso Zn.divOpt (r1, Zn.zero r1, Zn.zero r1) = SOME (Zn.zero r1)
        andalso Zn.pow (r1, Zn.zero r1, z ~3) = Zn.zero r1);

      (* Z/12Z *)
      Expect.eq IntInf.toString ("Z/12Z.modulus", z 12, fn () => Zn.modulus r12);
      Expect.eq IntInf.toString ("Z/12Z.ofInt-neg1", z 11, fn () => Zn.lift (Zn.ofInt (r12, z ~1)));
      Expect.eq IntInf.toString ("Z/12Z.centerLift-11", z ~1, fn () => Zn.centerLift (r12, Zn.ofInt (r12, z 11)));
      Expect.eq IntInf.toString ("Z/12Z.centerLift-6", z 6, fn () => Zn.centerLift (r12, Zn.ofInt (r12, z 6)));
      Expect.eq IntInf.toString ("Z/12Z.centerLift-7", z ~5, fn () => Zn.centerLift (r12, Zn.ofInt (r12, z 7)));
      Expect.eq IntInf.toString ("Z/12Z.add", z 3,
        fn () => Zn.lift (Zn.add (r12, Zn.ofInt (r12, z 7), Zn.ofInt (r12, z 8))));
      Expect.eq IntInf.toString ("Z/12Z.sub", z 11,
        fn () => Zn.lift (Zn.sub (r12, Zn.ofInt (r12, z 7), Zn.ofInt (r12, z 8))));
      Expect.eq IntInf.toString ("Z/12Z.neg", z 5,
        fn () => Zn.lift (Zn.neg (r12, Zn.ofInt (r12, z 7))));
      Expect.eq IntInf.toString ("Z/12Z.mul", z 8,
        fn () => Zn.lift (Zn.mul (r12, Zn.ofInt (r12, z 7), Zn.ofInt (r12, z 8))));

      (* invOpt / divOpt / pow on units and non-units *)
      List.app
        (fn k =>
          let
            val x = Zn.ofInt (r12, z k)
            val isUnit = (k = 1 orelse k = 5 orelse k = 7 orelse k = 11)
          in
            case Zn.invOpt (r12, x) of
              NONE => Expect.that ("Z/12Z.invOpt-none-" ^ Int.toString k, not isUnit)
            | SOME invx =>
                Expect.that ("Z/12Z.invOpt-some-" ^ Int.toString k,
                  isUnit andalso Zn.mul (r12, x, invx) = Zn.one r12)
          end)
        [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11];

      Expect.that ("Z/12Z.divOpt-unit",
        Zn.divOpt (r12, Zn.ofInt (r12, z 10), Zn.ofInt (r12, z 7)) = SOME (Zn.ofInt (r12, z 10)));
      Expect.that ("Z/12Z.divOpt-nonunit",
        Zn.divOpt (r12, Zn.ofInt (r12, z 6), Zn.ofInt (r12, z 2)) = NONE);

      Expect.eq IntInf.toString ("Z/12Z.pow-0-0", z 1,
        fn () => Zn.lift (Zn.pow (r12, Zn.zero r12, z 0)));
      Expect.eq IntInf.toString ("Z/12Z.pow-5-3", z 5,
        fn () => Zn.lift (Zn.pow (r12, Zn.ofInt (r12, z 5), z 3)));
      Expect.eq IntInf.toString ("Z/12Z.pow-5-neg3", z 5,
        fn () => Zn.lift (Zn.pow (r12, Zn.ofInt (r12, z 5), z ~3)));
      Expect.eq IntInf.toString ("Z/12Z.pow-6-2", z 0,
        fn () => Zn.lift (Zn.pow (r12, Zn.ofInt (r12, z 6), z 2)));
      expectMathError ("Z/12Z.pow-2-neg1", MathError.DivByZero,
        fn () => Zn.pow (r12, Zn.ofInt (r12, z 2), z ~1));
      expectMathError ("Z/12Z.pow-0-neg1", MathError.DivByZero,
        fn () => Zn.pow (r12, Zn.zero r12, z ~1));

      (* Large 129+ bit odd modulus (Montgomery REDC) vs PARI/GP *)
      Expect.eq IntInf.toString ("Zn-129bit.pow-17",
        zs "415716820649731629529340624518843158000",
        fn () => Zn.lift (Zn.pow (rm1, ea, z 17)));
      Expect.eq IntInf.toString ("Zn-129bit.inv",
        zs "264875227959924809074995913399112375173",
        fn () =>
          case Zn.invOpt (rm1, ea) of
            SOME invA => Zn.lift invA
          | NONE => Expect.fail "aBig should be invertible mod m1");
      Expect.eq IntInf.toString ("Zn-129bit.pow-neg5",
        zs "129491059895621389123017285073424784514",
        fn () => Zn.lift (Zn.pow (rm1, ea, z ~5)));
      Expect.eq IntInf.toString ("Zn-129bit.pow-1",
        aBig,
        fn () => Zn.lift (Zn.pow (rm1, ea, z 1)));
      Expect.eq IntInf.toString ("Zn-129bit.pow-2",
        zs "255843901089596895993676113552933463961",
        fn () => Zn.lift (Zn.pow (rm1, ea, z 2)));
      Expect.eq IntInf.toString ("Zn-129bit.pow-0-huge",
        z 0,
        fn () => Zn.lift (Zn.pow (rm1, Zn.zero rm1, IntInf.<< (z 1, 0w500))));
      Expect.eq IntInf.toString ("Zn-129bit.pow-1-huge",
        z 1,
        fn () => Zn.lift (Zn.pow (rm1, Zn.one rm1, IntInf.<< (z 1, 0w500))));
      Expect.that ("Zn-129bit.divOpt-self",
        Zn.divOpt (rm1, ea, ea) = SOME (Zn.one rm1));
      Expect.that ("Zn-131bit-comp.nonunit",
        Zn.invOpt (rmComp, nonUnit3) = NONE);
      expectMathError ("Zn-131bit-comp.pow-neg", MathError.DivByZero,
        fn () => Zn.pow (rmComp, nonUnit3, z ~1));

      (* chinese with Z/1Z *)
      (case Zn.chinese ((r1, Zn.zero r1), (r5, Zn.ofInt (r5, z 3))) of
         NONE => Expect.fail "chinese with Z/1Z failed"
       | SOME (rc, xc) =>
           Expect.that ("chinese-Z1-Z5", Zn.modulus rc = z 5 andalso Zn.lift xc = z 3));
      (case Zn.chinese ((r1, Zn.zero r1), (r1, Zn.zero r1)) of
         NONE => Expect.fail "chinese Z/1Z with Z/1Z failed"
       | SOME (rc, xc) =>
           Expect.that ("chinese-Z1-Z1", Zn.modulus rc = z 1 andalso Zn.lift xc = z 0));

      (* chinese and chineseList *)
      (case Zn.chinese ((r3, Zn.ofInt (r3, z 2)), (r5, Zn.ofInt (r5, z 3))) of
         NONE => Expect.fail "chinese coprime failed"
       | SOME (rc, xc) =>
           (Expect.eq IntInf.toString ("chinese-coprime-mod", z 15, fn () => Zn.modulus rc);
            Expect.eq IntInf.toString ("chinese-coprime-val", z 8, fn () => Zn.lift xc)));

      (case Zn.chinese ((r6, Zn.ofInt (r6, z 5)), (r10, Zn.ofInt (r10, z 7))) of
         NONE => Expect.fail "chinese non-coprime compatible failed"
       | SOME (rc, xc) =>
           (Expect.eq IntInf.toString ("chinese-compat-mod", z 30, fn () => Zn.modulus rc);
            Expect.eq IntInf.toString ("chinese-compat-val", z 17, fn () => Zn.lift xc)));

      Expect.that ("chinese-incompat",
        not (Option.isSome (Zn.chinese ((r6, Zn.ofInt (r6, z 1)), (r10, Zn.ofInt (r10, z 2))))));

      (case Zn.chinese ((rm1, ea), (rm2, eb)) of
         NONE => Expect.fail "chinese 129-bit failed"
       | SOME (rc, xc) =>
           (Expect.eq IntInf.toString ("chinese-129bit-mod",
              zs "463168356949264781694283940034751631437580269080869825527193307766739829784891",
              fn () => Zn.modulus rc);
            Expect.eq IntInf.toString ("chinese-129bit-val",
              zs "79995403947964746622793315809998264922591846889611767411515129909107427344594",
              fn () => Zn.lift xc)));

      (case Zn.chineseList [] of
         NONE => Expect.fail "chineseList empty failed"
       | SOME (rc, xc) =>
           Expect.that ("chineseList-empty", Zn.modulus rc = z 1 andalso Zn.lift xc = z 0));
      (case Zn.chineseList [(r6, Zn.ofInt (r6, z 5)), (r10, Zn.ofInt (r10, z 7)), (r15, Zn.ofInt (r15, z 2))] of
         NONE => Expect.fail "chineseList 3-way compatible failed"
       | SOME (rc, xc) =>
           Expect.that ("chineseList-3way-compat", Zn.modulus rc = z 30 andalso Zn.lift xc = z 17));
      Expect.that ("chineseList-3way-incompat",
        not (Option.isSome (Zn.chineseList [(r6, Zn.ofInt (r6, z 5)), (r10, Zn.ofInt (r10, z 7)), (r15, Zn.ofInt (r15, z 3))])));

      (* ringCtx and fieldCtxOpt *)
      let
        val ctx12 = Zn.ringCtx r12
        val r2 = Zn.make (z 2)
        val r17 = Zn.make (z 17)
        val r561 = Zn.make (z 561)
        val rPseudo = Zn.make (zs "341550071728321")
        val rBigP = Zn.make (zs "18446744073709551557")
      in
        Expect.eq IntInf.toString ("Zn.ringCtx-char", z 12, fn () => #characteristic ctx12);
        Expect.that ("Zn.ringCtx-pow-neg",
          RingCtx.pow ctx12 (Zn.ofInt (r12, z 5), z ~1) = Zn.ofInt (r12, z 5));
        Expect.that ("Zn.ringCtx-sum",
          RingCtx.sum ctx12 [Zn.ofInt (r12, z 7), Zn.ofInt (r12, z 8)] = Zn.ofInt (r12, z 3));
        Expect.that ("Zn.fieldCtxOpt-Z1", not (Option.isSome (Zn.fieldCtxOpt r1)));
        Expect.that ("Zn.fieldCtxOpt-Z12", not (Option.isSome (Zn.fieldCtxOpt r12)));
        Expect.that ("Zn.fieldCtxOpt-561", not (Option.isSome (Zn.fieldCtxOpt r561)));
        Expect.that ("Zn.fieldCtxOpt-pseudo", not (Option.isSome (Zn.fieldCtxOpt rPseudo)));
        Expect.that ("Zn.fieldCtxOpt-Z2", Option.isSome (Zn.fieldCtxOpt r2));
        Expect.that ("Zn.fieldCtxOpt-bigP", Option.isSome (Zn.fieldCtxOpt rBigP));
        case Zn.fieldCtxOpt r17 of
          NONE => Expect.fail "Z/17Z should yield SOME fieldCtx"
        | SOME fctx =>
            (Expect.eq IntInf.toString ("Z/17Z.fieldCtx-divF", z 6,
               fn () => Zn.lift (#divF fctx (Zn.ofInt (r17, z 1), Zn.ofInt (r17, z 3))));
             Expect.eq IntInf.toString ("Z/17Z.fieldCtx-fromRat", z 6,
               fn () => Zn.lift (#fromRational fctx (R.make (z 1, z 3))));
             expectMathError ("Z/17Z.fieldCtx-div0", MathError.DivByZero,
               fn () => #inv fctx (Zn.zero r17));
             expectMathError ("Z/17Z.fieldCtx-rat-div17", MathError.DivByZero,
               fn () => #fromRational fctx (R.make (z 2, z 17))))
      end
    end

  (* ---- 2. FiniteField ---- *)
  fun testFiniteField () =
    let
      fun evalPoly (f : FiniteField.field, coeffs : IntInf.int vector, x : FiniteField.elt) : FiniteField.elt =
        let
          fun go (i, acc) =
            if i < 0 then acc
            else
              let
                val c = FiniteField.ofInt (f, Vector.sub (coeffs, i))
              in
                go (i - 1, FiniteField.add (f, FiniteField.mul (f, acc, x), c))
              end
        in
          go (Vector.length coeffs - 1, FiniteField.zero f)
        end

      fun evalRelPoly (fDst : FiniteField.field, m : FiniteField.morphism, coeffs : FiniteField.elt vector, x : FiniteField.elt) : FiniteField.elt =
        let
          fun go (i, acc) =
            if i < 0 then acc
            else
              let
                val c = FiniteField.applyMap (m, Vector.sub (coeffs, i))
              in
                go (i - 1, FiniteField.add (fDst, FiniteField.mul (fDst, acc, x), c))
              end
        in
          go (Vector.length coeffs - 1, FiniteField.zero fDst)
        end

      val f3_3 = FiniteField.fromPoly (z 3, zVec [1, 2, 0, 1]) (* t^3 + 2t + 1 over F_3 *)
      val a3 = FiniteField.gen f3_3
      val x3 = FiniteField.fromCoeffs (f3_3, zVec [1, 2, 1]) (* a^2 + 2a + 1 *)

      val f2_4 = FiniteField.fromPoly (z 2, zVec [1, 1, 0, 0, 1]) (* t^4 + t + 1 over F_2 *)
      val u2 = FiniteField.gen f2_4
      val y2 = FiniteField.fromCoeffs (f2_4, zVec [1, 1, 0, 1]) (* u^3 + u + 1 *)
      val sub2 = FiniteField.fromCoeffs (f2_4, zVec [0, 1, 1]) (* u^2 + u in F_{2^2} *)
    in
      (* Invalid constructions *)
      expectMathError ("FF.init-n0", MathError.Domain, fn () => FiniteField.init (z 2, 0));
      expectMathError ("FF.init-nneg", MathError.Domain, fn () => FiniteField.init (z 3, ~2));
      expectMathError ("FF.init-p4", MathError.NotPrime, fn () => FiniteField.init (z 4, 2));
      expectMathError ("FF.init-p15", MathError.NotPrime, fn () => FiniteField.init (z 15, 2));
      expectMathError ("FF.fromPoly-reducible-F3", MathError.NotIrreducible,
        fn () => FiniteField.fromPoly (z 3, zVec [2, 0, 1])); (* t^2 - 1 *)
      expectMathError ("FF.fromPoly-reducible-F5", MathError.NotIrreducible,
        fn () => FiniteField.fromPoly (z 5, zVec [1, 0, 1])); (* t^2 + 1 = (t-2)(t-3) *)
      expectMathError ("FF.fromPoly-notprime", MathError.NotPrime,
        fn () => FiniteField.fromPoly (z 9, zVec [1, 1, 1]));

      (* nbIrred vs PARI ffnbirred *)
      List.app
        (fn ((p, n), expected) =>
          Expect.eq IntInf.toString
            ("nbIrred(" ^ Int.toString p ^ "," ^ Int.toString n ^ ")",
             zs expected,
             fn () => FiniteField.nbIrred (z p, n)))
        [((2, 1), "2"), ((2, 2), "1"), ((2, 3), "2"), ((2, 4), "3"),
         ((2, 5), "6"), ((2, 6), "9"), ((2, 7), "18"), ((2, 8), "30"),
         ((3, 1), "3"), ((3, 2), "3"), ((3, 3), "8"), ((3, 4), "18"),
         ((3, 5), "48"), ((3, 6), "116"),
         ((5, 1), "5"), ((5, 2), "10"), ((5, 3), "40"), ((5, 4), "150"),
         ((1009, 3), "342414240")];
      expectMathError ("nbIrred-n0", MathError.Domain, fn () => FiniteField.nbIrred (z 2, 0));
      expectMathError ("nbIrred-p4", MathError.NotPrime, fn () => FiniteField.nbIrred (z 4, 2));

      (* F_{3^3} inspection, arithmetic, Frobenius, trace, norm, minPoly, charPoly *)
      Expect.eq IntInf.toString ("F3^3.prime", z 3, fn () => FiniteField.prime f3_3);
      Expect.eq Int.toString ("F3^3.degree", 3, fn () => FiniteField.degree f3_3);
      Expect.eq IntInf.toString ("F3^3.order", z 27, fn () => FiniteField.order f3_3);
      Expect.that ("F3^3.gen-satisfies-modulusPoly",
        FiniteField.isZero (evalPoly (f3_3, FiniteField.modulusPoly f3_3, a3)));
      Expect.that ("F3^3.toCoeffs-roundtrip",
        FiniteField.fromCoeffs (f3_3, FiniteField.toCoeffs (f3_3, x3)) = x3);
      Expect.that ("F3^3.arith",
        FiniteField.isZero (FiniteField.sub (f3_3, x3, x3))
        andalso FiniteField.isZero (FiniteField.add (f3_3, x3, FiniteField.neg (f3_3, x3)))
        andalso FiniteField.mul (f3_3, x3, FiniteField.inv (f3_3, x3)) = FiniteField.one f3_3
        andalso FiniteField.divF (f3_3, x3, x3) = FiniteField.one f3_3
        andalso FiniteField.pow (f3_3, x3, z 0) = FiniteField.one f3_3
        andalso FiniteField.pow (f3_3, x3, z ~2) = FiniteField.inv (f3_3, FiniteField.mul (f3_3, x3, x3))
        andalso String.size (FiniteField.toString (f3_3, "a", x3)) > 0);
      expectMathError ("F3^3.inv-0", MathError.DivByZero, fn () => FiniteField.inv (f3_3, FiniteField.zero f3_3));
      expectMathError ("F3^3.div-0", MathError.DivByZero, fn () => FiniteField.divF (f3_3, x3, FiniteField.zero f3_3));

      Expect.eq IntInf.toString ("F3^3.trace(x3)", z 2, fn () => FiniteField.trace (f3_3, x3));
      Expect.eq IntInf.toString ("F3^3.norm(x3)", z 1, fn () => FiniteField.norm (f3_3, x3));
      Expect.equal (zVecEq, zVecShow) ("F3^3.minPoly(x3)", zVec [2, 1, 1, 1],
        fn () => FiniteField.minPoly (f3_3, x3));
      Expect.equal (zVecEq, zVecShow) ("F3^3.charPoly(x3)", zVec [2, 1, 1, 1],
        fn () => FiniteField.charPoly (f3_3, x3));
      Expect.that ("F3^3.frobenius",
        FiniteField.frobenius (f3_3, x3, 1) = FiniteField.pow (f3_3, x3, z 3)
        andalso FiniteField.frobenius (f3_3, x3, 2) = FiniteField.pow (f3_3, x3, z 9)
        andalso FiniteField.frobenius (f3_3, x3, ~1) = FiniteField.frobenius (f3_3, x3, 2)
        andalso FiniteField.frobenius (f3_3, x3, 3) = x3
        andalso FiniteField.frobenius (f3_3, x3, ~3) = x3
        andalso FiniteField.frobenius (f3_3, x3, 0) = x3);

      (* F_{2^4} char 2: subfield minPoly vs charPoly and sqrtOpt *)
      Expect.eq IntInf.toString ("F2^4.trace(y2)", z 1, fn () => FiniteField.trace (f2_4, y2));
      Expect.eq IntInf.toString ("F2^4.norm(y2)", z 1, fn () => FiniteField.norm (f2_4, y2));
      Expect.equal (zVecEq, zVecShow) ("F2^4.minPoly(u^2+u)", zVec [1, 1, 1],
        fn () => FiniteField.minPoly (f2_4, sub2));
      Expect.equal (zVecEq, zVecShow) ("F2^4.charPoly(u^2+u)", zVec [1, 0, 1, 0, 1],
        fn () => FiniteField.charPoly (f2_4, sub2));
      Expect.that ("F2^4.sqrtOpt-0", FiniteField.sqrtOpt (f2_4, FiniteField.zero f2_4) = SOME (FiniteField.zero f2_4));
      (case FiniteField.sqrtOpt (f2_4, y2) of
         NONE => Expect.fail "every element in F_{2^4} has a square root"
       | SOME r =>
           Expect.that ("F2^4.sqrtOpt-check", FiniteField.mul (f2_4, r, r) = y2));

      let
        val f2_5 = FiniteField.init (z 2, 5)
        val g5 = FiniteField.gen f2_5
        val z5 = FiniteField.add (f2_5, FiniteField.pow (f2_5, g5, z 3), FiniteField.one f2_5)
      in
        case FiniteField.sqrtOpt (f2_5, z5) of
          NONE => Expect.fail "every element in F_{2^5} has a square root"
        | SOME r => Expect.that ("F2^5.sqrtOpt-check", FiniteField.mul (f2_5, r, r) = z5)
      end;

      (* Odd-char sqrtOpt: square & non-square *)
      let
        val pr3 = FiniteField.primRoot f3_3
        val g3 = #gen pr3
        val x3sq = FiniteField.mul (f3_3, x3, x3)
        val f7_2 = FiniteField.init (z 7, 2)
        val pr7 = FiniteField.primRoot f7_2
        val g7 = #gen pr7
        val g7sq = FiniteField.mul (f7_2, g7, g7)
      in
        Expect.that ("F3^3.sqrtOpt-0", FiniteField.sqrtOpt (f3_3, FiniteField.zero f3_3) = SOME (FiniteField.zero f3_3));
        (case FiniteField.sqrtOpt (f3_3, x3sq) of
           NONE => Expect.fail "x3^2 should have a sqrt in F_{3^3}"
         | SOME r => Expect.that ("F3^3.sqrtOpt-sq", FiniteField.mul (f3_3, r, r) = x3sq));
        Expect.that ("F3^3.sqrtOpt-nonsq", FiniteField.sqrtOpt (f3_3, g3) = NONE);
        (case FiniteField.sqrtOpt (f7_2, g7sq) of
           NONE => Expect.fail "g7^2 should have a sqrt in F_{7^2}"
         | SOME r => Expect.that ("F7^2.sqrtOpt-sq", FiniteField.mul (f7_2, r, r) = g7sq));
        Expect.that ("F7^2.sqrtOpt-nonsq", FiniteField.sqrtOpt (f7_2, g7) = NONE)
      end;

      (* primRoot, elemOrder, dlog across small, medium, composite, and non-existent cases *)
      let
        val pr3 = FiniteField.primRoot f3_3
        val g3 = #gen pr3
        val fo3 = #groupOrderFactors pr3
      in
        Expect.eq IntInf.toString ("F3^3.elemOrder(g3)", z 26,
          fn () => FiniteField.elemOrder (f3_3, g3, SOME fo3));
        Expect.eq IntInf.toString ("F3^3.elemOrder(x3)", z 13,
          fn () => FiniteField.elemOrder (f3_3, x3, SOME fo3));
        Expect.eq IntInf.toString ("F3^3.elemOrder(x3)-no-hint", z 13,
          fn () => FiniteField.elemOrder (f3_3, x3, NONE));
        expectMathError ("F3^3.elemOrder(0)", MathError.Domain,
          fn () => FiniteField.elemOrder (f3_3, FiniteField.zero f3_3, NONE));

        (case FiniteField.dlog (f3_3, x3, g3, SOME fo3) of
           NONE => Expect.fail "dlog(x3, g3) should exist"
         | SOME e =>
             Expect.that ("F3^3.dlog-gen",
               e >= z 0 andalso e < z 26 andalso FiniteField.pow (f3_3, g3, e) = x3));

        (* Non-generator base: exists vs NONE *)
        let
          val baseSq = FiniteField.pow (f3_3, g3, z 2)
          val tgt6 = FiniteField.pow (f3_3, g3, z 6)
          val tgt3 = FiniteField.pow (f3_3, g3, z 3)
        in
          (case FiniteField.dlog (f3_3, tgt6, baseSq, NONE) of
             NONE => Expect.fail "dlog(g^6, g^2) should exist"
           | SOME e => Expect.that ("F3^3.dlog-nongen-ok", FiniteField.pow (f3_3, baseSq, e) = tgt6));
          Expect.that ("F3^3.dlog-nongen-none", FiniteField.dlog (f3_3, tgt3, baseSq, NONE) = NONE);
          Expect.that ("F3^3.dlog-zero-target", FiniteField.dlog (f3_3, FiniteField.zero f3_3, g3, SOME fo3) = NONE)
        end
      end;

      (* F_{5^4} Pohlig-Hellman *)
      let
        val f5_4 = FiniteField.init (z 5, 4)
        val pr = FiniteField.primRoot f5_4
        val g = #gen pr
        val fo = #groupOrderFactors pr
        val target = FiniteField.pow (f5_4, g, z 526)
      in
        Expect.eq IntInf.toString ("F5^4.elemOrder(g)", z 624,
          fn () => FiniteField.elemOrder (f5_4, g, SOME fo));
        (case FiniteField.dlog (f5_4, target, g, SOME fo) of
           NONE => Expect.fail "F5^4 dlog failed"
         | SOME e =>
             Expect.that ("F5^4.dlog", e = z 526 andalso FiniteField.pow (f5_4, g, e) = target))
      end;

      (* Larger prime-order and composite-order dlog exercising BSGS / Pollard-rho *)
      let
        val f2_17 = FiniteField.init (z 2, 17) (* |F*| = 131071 (prime) *)
        val pr17 = FiniteField.primRoot f2_17
        val g17 = #gen pr17
        val fo17 = #groupOrderFactors pr17
        val exp17 = z 98765
        val tgt17 = FiniteField.pow (f2_17, g17, exp17)

        val f2_19 = FiniteField.init (z 2, 19) (* |F*| = 524287 (prime) *)
        val pr19 = FiniteField.primRoot f2_19
        val g19 = #gen pr19
        val fo19 = #groupOrderFactors pr19
        val exp19 = z 314159
        val tgt19 = FiniteField.pow (f2_19, g19, exp19)

        val f3_11 = FiniteField.init (z 3, 11) (* |F*| = 177146 = 2 * 23 * 3851 *)
        val pr11 = FiniteField.primRoot f3_11
        val g11 = #gen pr11
        val fo11 = #groupOrderFactors pr11
        val exp11 = z 123456
        val tgt11 = FiniteField.pow (f3_11, g11, exp11)
      in
        Expect.that ("F2^17.dlog",
          FiniteField.dlog (f2_17, tgt17, g17, SOME fo17) = SOME exp17);
        Expect.that ("F2^19.dlog",
          FiniteField.dlog (f2_19, tgt19, g19, SOME fo19) = SOME exp19);
        Expect.that ("F3^11.dlog-PH",
          FiniteField.dlog (f3_11, tgt11, g11, SOME fo11) = SOME exp11)
      end;

      (* Canonical commuting embeddings F_p -> F_{p^2} -> F_{p^4} -> F_{p^12} and F_p -> F_{p^3} -> F_{p^6} -> F_{p^12} *)
      let
        fun checkDiamond (tag : string, p : IntInf.int) : unit =
          let
            val f1 = FiniteField.init (p, 1)
            val f2 = FiniteField.init (p, 2)
            val f3 = FiniteField.init (p, 3)
            val f4 = FiniteField.init (p, 4)
            val f6 = FiniteField.init (p, 6)
            val f12 = FiniteField.init (p, 12)

            val m1_2 = FiniteField.embed (f1, f2)
            val m2_4 = FiniteField.embed (f2, f4)
            val m4_12 = FiniteField.embed (f4, f12)
            val m1_3 = FiniteField.embed (f1, f3)
            val m3_6 = FiniteField.embed (f3, f6)
            val m6_12 = FiniteField.embed (f6, f12)

            val m2_6 = FiniteField.embed (f2, f6)
            val m2_12 = FiniteField.embed (f2, f12)
            val m3_12 = FiniteField.embed (f3, f12)
            val m1_12 = FiniteField.embed (f1, f12)

            val path1_2_4_12 = FiniteField.compoMap (m4_12, FiniteField.compoMap (m2_4, m1_2))
            val path1_3_6_12 = FiniteField.compoMap (m6_12, FiniteField.compoMap (m3_6, m1_3))
            val path2_4_12 = FiniteField.compoMap (m4_12, m2_4)
            val path2_6_12 = FiniteField.compoMap (m6_12, m2_6)
            val path3_6_12 = FiniteField.compoMap (m6_12, m3_6)

            val x1 = FiniteField.ofInt (f1, z 1)
            val x2 = FiniteField.add (f2, FiniteField.gen f2, FiniteField.one f2)
            val x3 = FiniteField.add (f3, FiniteField.gen f3, FiniteField.ofInt (f3, z 2))
            val y2 = FiniteField.mul (f2, FiniteField.gen f2, FiniteField.ofInt (f2, z 2))
          in
            Expect.that (tag ^ "-hom-add-mul",
              FiniteField.applyMap (m2_6, FiniteField.add (f2, x2, y2))
              = FiniteField.add (f6, FiniteField.applyMap (m2_6, x2), FiniteField.applyMap (m2_6, y2))
              andalso FiniteField.applyMap (m2_6, FiniteField.mul (f2, x2, y2))
              = FiniteField.mul (f6, FiniteField.applyMap (m2_6, x2), FiniteField.applyMap (m2_6, y2)));
            Expect.that (tag ^ "-commute-1-to-12",
              FiniteField.applyMap (m1_12, x1) = FiniteField.applyMap (path1_2_4_12, x1)
              andalso FiniteField.applyMap (m1_12, x1) = FiniteField.applyMap (path1_3_6_12, x1));
            Expect.that (tag ^ "-commute-2-to-12",
              FiniteField.applyMap (m2_12, x2) = FiniteField.applyMap (path2_4_12, x2)
              andalso FiniteField.applyMap (m2_12, x2) = FiniteField.applyMap (path2_6_12, x2));
            Expect.that (tag ^ "-commute-3-to-12",
              FiniteField.applyMap (m3_12, x3) = FiniteField.applyMap (path3_6_12, x3))
          end
      in
        checkDiamond ("diamond-p2", z 2);
        checkDiamond ("diamond-p3", z 3)
      end;

      (* Embedding / compoMap errors, extend, invMap, mapRel *)
      let
        val f2_2 = FiniteField.init (z 2, 2)
        val f2_3 = FiniteField.init (z 2, 3)
        val f2_6 = FiniteField.init (z 2, 6)
        val f3_2 = FiniteField.init (z 3, 2)
        val f3_3_init = FiniteField.init (z 3, 3)

        val m2_6 = FiniteField.embed (f2_2, f2_6)
        val inv2_6 = FiniteField.invMap m2_6
        val x2 = FiniteField.gen f2_2
        val img2 = FiniteField.applyMap (m2_6, x2)
        val relPoly = FiniteField.mapRel (m2_6, Vector.fromList [])
        val gen6 = FiniteField.gen f2_6
        val expr6 = FiniteField.mapRel (inv2_6, Vector.fromList [gen6])

        (* Isomorphism F_3[t]/(t^3 + 2t + 1) <-> FiniteField.init (3, 3) *)
        val iso = FiniteField.embed (f3_3, f3_3_init)
        val isoInv = FiniteField.invMap iso

        (* extend F_{3^2} by X^2 - g2 where g2 is non-square in F_{3^2} *)
        val g3_2 = #gen (FiniteField.primRoot f3_2)
        val (extF, extMor) =
          FiniteField.extend (f3_2, Vector.fromList [FiniteField.neg (f3_2, g3_2), FiniteField.zero f3_2, FiniteField.one f3_2])
      in
        expectMathError ("embed-nondiv", MathError.Domain, fn () => FiniteField.embed (f2_2, f2_3));
        expectMathError ("embed-diffp", MathError.Domain, fn () => FiniteField.embed (f2_2, f3_2));
        expectMathError ("compoMap-mismatch", MathError.RingMismatch,
          fn () => FiniteField.compoMap (FiniteField.embed (f2_3, f2_6), m2_6));

        Expect.that ("invMap-iso",
          FiniteField.applyMap (isoInv, FiniteField.applyMap (iso, x3)) = x3);
        Expect.that ("invMap-partial-ok",
          FiniteField.applyMap (inv2_6, img2) = x2);
        expectMathError ("invMap-partial-notinimg", MathError.Domain,
          fn () => FiniteField.applyMap (inv2_6, gen6));

        Expect.eq Int.toString ("mapRel-minpoly-deg", 4, fn () => Vector.length relPoly);
        Expect.that ("mapRel-minpoly-eval0",
          FiniteField.isZero (evalRelPoly (f2_6, m2_6, relPoly, gen6)));
        Expect.that ("mapRel-express-gen",
          Vector.length expr6 <= 3 andalso evalRelPoly (f2_6, m2_6, expr6, gen6) = gen6);

        Expect.eq IntInf.toString ("extend-prime", z 3, fn () => FiniteField.prime extF);
        Expect.eq Int.toString ("extend-degree", 4, fn () => FiniteField.degree extF);
        Expect.that ("extend-hom",
          FiniteField.applyMap (extMor, FiniteField.mul (f3_2, g3_2, g3_2))
          = FiniteField.mul (extF, FiniteField.applyMap (extMor, g3_2), FiniteField.applyMap (extMor, g3_2)));
        expectMathError ("extend-reducible", MathError.NotIrreducible,
          fn () => FiniteField.extend (f3_2, Vector.fromList [FiniteField.neg (f3_2, FiniteField.one f3_2), FiniteField.zero f3_2, FiniteField.one f3_2]))
      end;

      (* fieldCtx and finiteFieldCtx *)
      let
        val fctx = FiniteField.fieldCtx f3_3
        val ffctx = FiniteField.finiteFieldCtx f3_3
        val rctx = #ring fctx
      in
        Expect.eq IntInf.toString ("fieldCtx.char", z 3, fn () => #characteristic rctx);
        Expect.that ("fieldCtx.pow-neg",
          RingCtx.pow rctx (x3, z ~2) = FiniteField.pow (f3_3, x3, z ~2));
        Expect.that ("fieldCtx.fromRational",
          #fromRational fctx (R.make (z 1, z 2)) = FiniteField.ofInt (f3_3, z 2));
        Expect.eq IntInf.toString ("finiteFieldCtx.order", z 27, fn () => #order ffctx);
        Expect.that ("finiteFieldCtx.frobenius",
          #frobenius ffctx (x3, ~1) = FiniteField.frobenius (f3_3, x3, ~1))
      end;

      (* Regressions: large-p even-degree sqrtOpt (previously hung looping p-2 times!),
         F_2 deg-1 edge cases, non-monic & deg-1 fromPoly, huge-exponent pow, dlog edge cases,
         prime-square factorization in primRoot, and RingMismatch guards *)
      let
        (* Regression: sqrtOpt in F_{p^2} for p = 1000000007 and p = 1000000009 *)
        val pBig1 = zs "1000000007"
        val pBig2 = zs "1000000009"
        val fp1_2 = FiniteField.init (pBig1, 2)
        val fp2_2 = FiniteField.init (pBig2, 2)
        val elem1 = FiniteField.add (fp1_2, FiniteField.gen fp1_2, FiniteField.ofInt (fp1_2, z 42))
        val sq1 = FiniteField.mul (fp1_2, elem1, elem1)
        val elem2 = FiniteField.add (fp2_2, FiniteField.mul (fp2_2, FiniteField.ofInt (fp2_2, z 3), FiniteField.gen fp2_2), FiniteField.ofInt (fp2_2, z 7))
        val sq2 = FiniteField.mul (fp2_2, elem2, elem2)

        (* F_2 (degree 1) *)
        val f2_1 = FiniteField.init (z 2, 1)
        val pr2_1 = FiniteField.primRoot f2_1
        val m2_1_4 = FiniteField.embed (f2_1, f2_4)

        (* Degree-1 non-t defining poly and non-monic defining poly *)
        val f5_shift = FiniteField.fromPoly (z 5, zVec [2, 1]) (* t + 2 over F_5 -> gen = 3 *)
        val f5_2 = FiniteField.init (z 5, 2)
        val m5_shift = FiniteField.embed (f5_shift, f5_2)
        val f3_nonmonic = FiniteField.fromPoly (z 3, zVec [2, 0, 2]) (* 2t^2 + 2 -> t^2 + 1 *)

        (* Prime with 5003^2 | (p - 1): exercises square-splitting in factorInt *)
        val pSq = zs "100120037" (* 4 * 5003^2 + 1 *)
        val fPSq = FiniteField.init (pSq, 1)
        val prPSq = FiniteField.primRoot fPSq

        (* Large-p elemOrder & prime-power dlog with supplied baseOrderOpt (no re-factoring!) *)
        val fBig1 = FiniteField.init (pBig1, 1)
        val big1Facs = [(z 2, 1), (zs "500000003", 1)]
        val baseBig1 = FiniteField.ofInt (fBig1, z 5)
        val expPSq = z 12345678
        val tgtPSq = FiniteField.pow (fPSq, #gen prPSq, expPSq)

        (* Huge exponent pow in F_{3^3} *)
        val bigExp = IntInf.<< (z 1, 0w200)
        val qm1_3 = z 26
      in
        (case FiniteField.sqrtOpt (fp1_2, sq1) of
           NONE => Expect.fail "sqrtOpt failed on square in F_{1000000007^2}"
         | SOME r => Expect.that ("F_{1000000007^2}.sqrtOpt", FiniteField.mul (fp1_2, r, r) = sq1));
        (case FiniteField.sqrtOpt (fp2_2, sq2) of
           NONE => Expect.fail "sqrtOpt failed on square in F_{1000000009^2}"
         | SOME r => Expect.that ("F_{1000000009^2}.sqrtOpt", FiniteField.mul (fp2_2, r, r) = sq2));

        Expect.that ("F2_1.primRoot", #gen pr2_1 = FiniteField.one f2_1 andalso #groupOrderFactors pr2_1 = []);
        Expect.that ("F2_1.sqrtOpt", FiniteField.sqrtOpt (f2_1, FiniteField.one f2_1) = SOME (FiniteField.one f2_1));
        Expect.that ("F2_1.dlog-1-1", FiniteField.dlog (f2_1, FiniteField.one f2_1, FiniteField.one f2_1, NONE) = SOME (z 0));
        Expect.that ("F2_1.dlog-0-0", FiniteField.dlog (f2_1, FiniteField.zero f2_1, FiniteField.zero f2_1, NONE) = SOME (z 1));
        Expect.that ("F2_1.dlog-1-0", FiniteField.dlog (f2_1, FiniteField.one f2_1, FiniteField.zero f2_1, NONE) = SOME (z 0));
        Expect.that ("F2_1.dlog-0-1", FiniteField.dlog (f2_1, FiniteField.zero f2_1, FiniteField.one f2_1, NONE) = NONE);
        Expect.that ("F2_1.embed-F2_4",
          FiniteField.applyMap (m2_1_4, FiniteField.one f2_1) = FiniteField.one f2_4
          andalso FiniteField.applyMap (FiniteField.invMap m2_1_4, FiniteField.one f2_4) = FiniteField.one f2_1);

        Expect.that ("F5_shift.gen", FiniteField.gen f5_shift = FiniteField.ofInt (f5_shift, z 3));
        Expect.that ("F5_shift.embed",
          FiniteField.applyMap (m5_shift, FiniteField.gen f5_shift) = FiniteField.ofInt (f5_2, z 3));
        Expect.equal (zVecEq, zVecShow) ("F3_nonmonic.modPoly", zVec [1, 0, 1],
          fn () => FiniteField.modulusPoly f3_nonmonic);

        Expect.that ("F_{4*5003^2+1}.primRoot-factors",
          #groupOrderFactors prPSq = [(z 2, 2), (z 5003, 2)]
          andalso FiniteField.elemOrder (fPSq, #gen prPSq, SOME (#groupOrderFactors prPSq)) = IntInf.- (pSq, z 1));

        Expect.eq IntInf.toString ("F_{1000000007}.elemOrder-hint", IntInf.- (pBig1, z 1),
          fn () => FiniteField.elemOrder (fBig1, baseBig1, SOME big1Facs));
        Expect.that ("F_{4*5003^2+1}.dlog-prime-power-hint",
          FiniteField.dlog (fPSq, tgtPSq, #gen prPSq, SOME (#groupOrderFactors prPSq)) = SOME expPSq);
        Expect.that ("F3^3.dlog-base1-ok",
          FiniteField.dlog (f3_3, FiniteField.one f3_3, FiniteField.one f3_3, NONE) = SOME (z 0));
        Expect.that ("F3^3.dlog-base1-none",
          FiniteField.dlog (f3_3, x3, FiniteField.one f3_3, NONE) = NONE);

        Expect.that ("F3^3.pow-zero-huge",
          FiniteField.isZero (FiniteField.pow (f3_3, FiniteField.zero f3_3, bigExp)));
        Expect.that ("F3^3.pow-zero-0",
          FiniteField.pow (f3_3, FiniteField.zero f3_3, z 0) = FiniteField.one f3_3);
        expectMathError ("F3^3.pow-zero-neg", MathError.DivByZero,
          fn () => FiniteField.pow (f3_3, FiniteField.zero f3_3, z ~1));
        Expect.that ("F3^3.pow-huge-pos",
          FiniteField.pow (f3_3, x3, bigExp) = FiniteField.pow (f3_3, x3, IntInf.mod (bigExp, qm1_3)));
        Expect.that ("F3^3.pow-huge-neg",
          FiniteField.pow (f3_3, x3, IntInf.~ bigExp) = FiniteField.pow (f3_3, x3, IntInf.mod (IntInf.~ bigExp, qm1_3)));

        expectMathError ("frob-ring-mismatch-deg1", MathError.RingMismatch,
          fn () => FiniteField.frobenius (f2_1, y2, 1));
        expectMathError ("frob-ring-mismatch-deg2", MathError.RingMismatch,
          fn () => FiniteField.frobenius (FiniteField.init (z 2, 2), y2, 1))
      end
    end

  (* ---- 3. AbelianGroup ---- *)
  fun testAbelianGroup () =
    let
      val g0 = AbelianGroup.fromCyc []
      val g1 = AbelianGroup.fromCyc [z 1, z 1]
      val g6 = AbelianGroup.fromCyc [z 2, z 3]
      val g422 = AbelianGroup.fromCyc [z 2, z 4, z 2]
      val g3030 = AbelianGroup.fromCyc [z 6, z 10, z 15]

      val g42 = AbelianGroup.fromCyc [z 4, z 2]
      val g62 = AbelianGroup.fromCyc [z 6, z 2]
      val g222 = AbelianGroup.fromCyc [z 2, z 2, z 2]
      val g126 = AbelianGroup.fromCyc [z 12, z 6]

      val c0 = zList [0, 0]
      val c1 = zList [2, 3]
      val c2 = zList [5, 2]
      val ker1 = AbelianGroup.charKer (g126, c1)

      fun checkHnfInvariant (g : AbelianGroup.t, sg : AbelianGroup.subgroup) : bool =
        let
          val r = List.length (AbelianGroup.cyc g)
          val cols = #hnfCols sg
        in
          Vector.length cols = r andalso
          IntInf.rem (AbelianGroup.order g, #index sg) = z 0 andalso
          let
            fun prodDiag (i, acc) =
              if i >= r then acc = #index sg
              else
                let
                  val col = Vector.sub (cols, i)
                in
                  Vector.length col = r andalso
                  Vector.sub (col, i) > z 0 andalso
                  prodDiag (i + 1, IntInf.* (acc, Vector.sub (col, i)))
                end
          in
            prodDiag (0, z 1)
          end
        end
    in
      expectMathError ("fromCyc-0", MathError.Domain, fn () => AbelianGroup.fromCyc [z 0]);
      expectMathError ("fromCyc-neg", MathError.Domain, fn () => AbelianGroup.fromCyc [z ~2, z 3]);

      (* fromCyc normalization *)
      Expect.that ("fromCyc-empty", AbelianGroup.order g0 = z 1 andalso AbelianGroup.cyc g0 = []);
      Expect.that ("fromCyc-ones", AbelianGroup.order g1 = z 1 andalso AbelianGroup.cyc g1 = []);
      Expect.that ("fromCyc-[2,3]", AbelianGroup.order g6 = z 6 andalso AbelianGroup.cyc g6 = zList [6]);
      Expect.that ("fromCyc-[2,4,2]", AbelianGroup.order g422 = z 16 andalso AbelianGroup.cyc g422 = zList [4, 2, 2]);
      Expect.that ("fromCyc-[6,10,15]", AbelianGroup.order g3030 = z 900 andalso AbelianGroup.cyc g3030 = zList [30, 30]);

      (* subgroupList counts vs PARI subgrouplist *)
      Expect.eq Int.toString ("subgroups-[4,2]-all", 8,
        fn () => List.length (AbelianGroup.subgroupList {bound = NONE, exactIndex = false} g42));
      Expect.eq Int.toString ("subgroups-[4,2]-idx2", 3,
        fn () => List.length (AbelianGroup.subgroupList {bound = SOME (z 2), exactIndex = true} g42));
      Expect.eq Int.toString ("subgroups-[4,2]-le2", 4,
        fn () => List.length (AbelianGroup.subgroupList {bound = SOME (z 2), exactIndex = false} g42));
      Expect.eq Int.toString ("subgroups-[4,2]-idx4", 3,
        fn () => List.length (AbelianGroup.subgroupList {bound = SOME (z 4), exactIndex = true} g42));

      Expect.eq Int.toString ("subgroups-[6,2]-all", 10,
        fn () => List.length (AbelianGroup.subgroupList {bound = NONE, exactIndex = false} g62));
      Expect.eq Int.toString ("subgroups-[6,2]-idx2", 3,
        fn () => List.length (AbelianGroup.subgroupList {bound = SOME (z 2), exactIndex = true} g62));
      Expect.eq Int.toString ("subgroups-[6,2]-idx3", 1,
        fn () => List.length (AbelianGroup.subgroupList {bound = SOME (z 3), exactIndex = true} g62));
      Expect.eq Int.toString ("subgroups-[6,2]-le3", 5,
        fn () => List.length (AbelianGroup.subgroupList {bound = SOME (z 3), exactIndex = false} g62));

      Expect.eq Int.toString ("subgroups-[2,2,2]-all", 16,
        fn () => List.length (AbelianGroup.subgroupList {bound = NONE, exactIndex = false} g222));
      Expect.eq Int.toString ("subgroups-[2,2,2]-idx2", 7,
        fn () => List.length (AbelianGroup.subgroupList {bound = SOME (z 2), exactIndex = true} g222));
      Expect.eq Int.toString ("subgroups-[2,2,2]-idx4", 7,
        fn () => List.length (AbelianGroup.subgroupList {bound = SOME (z 4), exactIndex = true} g222));

      let
        val all126 = AbelianGroup.subgroupList {bound = NONE, exactIndex = false} g126
      in
        Expect.eq Int.toString ("subgroups-[12,6]-all", 48, fn () => List.length all126);
        Expect.that ("subgroups-[12,6]-hnf-invariants",
          List.all (fn sg => checkHnfInvariant (g126, sg)) all126);
        Expect.eq Int.toString ("subgroups-[12,6]-idx2", 3,
          fn () => List.length (AbelianGroup.subgroupList {bound = SOME (z 2), exactIndex = true} g126));
        Expect.eq Int.toString ("subgroups-[12,6]-idx3", 4,
          fn () => List.length (AbelianGroup.subgroupList {bound = SOME (z 3), exactIndex = true} g126));
        Expect.eq Int.toString ("subgroups-[12,6]-idx6", 12,
          fn () => List.length (AbelianGroup.subgroupList {bound = SOME (z 6), exactIndex = true} g126));
        Expect.eq Int.toString ("subgroups-[12,6]-le4", 11,
          fn () => List.length (AbelianGroup.subgroupList {bound = SOME (z 4), exactIndex = false} g126))
      end;

      (* Character operations vs PARI *)
      Expect.eq IntInf.toString ("charOrder(c0)", z 1, fn () => AbelianGroup.charOrder (g126, c0));
      Expect.eq IntInf.toString ("charOrder(c1)", z 6, fn () => AbelianGroup.charOrder (g126, c1));
      Expect.eq IntInf.toString ("charOrder(c2)", z 12, fn () => AbelianGroup.charOrder (g126, c2));

      Expect.equal (listEq (fn (a, b) => a = b), zListShow) ("charMul", zList [7, 5],
        fn () => AbelianGroup.charMul (g126, c1, c2));
      Expect.equal (listEq (fn (a, b) => a = b), zListShow) ("charDiv", zList [9, 1],
        fn () => AbelianGroup.charDiv (g126, c1, c2));
      Expect.equal (listEq (fn (a, b) => a = b), zListShow) ("charConj", zList [10, 3],
        fn () => AbelianGroup.charConj (g126, c1));
      Expect.equal (listEq (fn (a, b) => a = b), zListShow) ("charPow(c2,-3)", zList [9, 0],
        fn () => AbelianGroup.charPow (g126, c2, z ~3));
      Expect.equal (listEq (fn (a, b) => a = b), zListShow) ("charPow(c1,0)", c0,
        fn () => AbelianGroup.charPow (g126, c1, z 0));

      (* charKer *)
      Expect.eq IntInf.toString ("charKer-index", z 6, fn () => #index ker1);
      Expect.equal (hnfEq, hnfShow) ("charKer-hnfCols",
        Vector.fromList [zVec [6, 0], zVec [3, 1]],
        fn () => #hnfCols ker1);
      Expect.that ("charKer-vanishes-on-cols",
        List.tabulate (Vector.length (#hnfCols ker1), fn j =>
          let
            val col = Vector.sub (#hnfCols ker1, j)
            val x = List.tabulate (Vector.length col, fn i => Vector.sub (col, i))
          in
            R.compare (AbelianGroup.charEvalRational (g126, c1, x), R.zero) = EQUAL
          end) = [true, true]);

      (* charEvalRational *)
      Expect.equal (fn (a, b) => R.compare (a, b) = EQUAL, R.toString) ("charEval(c1,[3,1])",
        R.zero,
        fn () => AbelianGroup.charEvalRational (g126, c1, zList [3, 1]));
      Expect.equal (fn (a, b) => R.compare (a, b) = EQUAL, R.toString) ("charEval(c2,[1,1])",
        R.make (z 3, z 4),
        fn () => AbelianGroup.charEvalRational (g126, c2, zList [1, 1]));
      let
        val x = zList [5, 4]
        val r1 = AbelianGroup.charEvalRational (g126, c1, x)
        val r2 = AbelianGroup.charEvalRational (g126, c2, x)
        val rMul = AbelianGroup.charEvalRational (g126, AbelianGroup.charMul (g126, c1, c2), x)
        val rSum = R.+ (r1, r2)
        val rSumMod1 = if R.compare (rSum, R.one) <> LESS then R.- (rSum, R.one) else rSum
      in
        Expect.equal (fn (a, b) => R.compare (a, b) = EQUAL, R.toString) ("charEval-hom",
          rSumMod1, fn () => rMul)
      end;

      (* charGalois *)
      Expect.that ("charGalois(c0)", AbelianGroup.charGalois (g126, c0) = [c0]);
      Expect.that ("charGalois(c1)",
        AbelianGroup.charGalois (g126, c1) = [zList [2, 3], zList [10, 3]]);
      Expect.that ("charGalois(c2)",
        AbelianGroup.charGalois (g126, c2) = [zList [5, 2], zList [1, 4], zList [11, 2], zList [7, 4]]);

      expectMathError ("charMul-mismatch", MathError.DimensionMismatch,
        fn () => AbelianGroup.charMul (g126, zList [1], c2));
      expectMathError ("charEval-mismatch", MathError.DimensionMismatch,
        fn () => AbelianGroup.charEvalRational (g126, c1, zList [1, 2, 3]));

      (* Trivial group, invalid bounds, 3-prime group [30, 6], high-rank charKer,
         and unnormalized / invalid group record regressions *)
      let
        val g30_6 = AbelianGroup.fromCyc [z 30, z 6]
        val g4rank = AbelianGroup.fromCyc [z 24, z 12, z 6, z 2]
        val c4rank = zList [5, 7, 3, 1]
        val ker4 = AbelianGroup.charKer (g4rank, c4rank)
        val unnormG : AbelianGroup.t = {order = z 6, cyc = [z 2, z 3]}
        val badZeroG : AbelianGroup.t = {order = z 0, cyc = [z 0]}
        val kerUnnorm = AbelianGroup.charKer (unnormG, zList [1, 1])
      in
        (* Trivial group g0 *)
        Expect.eq Int.toString ("subgroups-triv-all", 1,
          fn () => List.length (AbelianGroup.subgroupList {bound = NONE, exactIndex = false} g0));
        Expect.eq Int.toString ("subgroups-triv-eq1", 1,
          fn () => List.length (AbelianGroup.subgroupList {bound = SOME (z 1), exactIndex = true} g0));
        Expect.eq Int.toString ("subgroups-triv-eq2", 0,
          fn () => List.length (AbelianGroup.subgroupList {bound = SOME (z 2), exactIndex = true} g0));
        Expect.eq Int.toString ("subgroups-triv-le1", 1,
          fn () => List.length (AbelianGroup.subgroupList {bound = SOME (z 1), exactIndex = false} g0));
        Expect.eq Int.toString ("subgroups-triv-le5", 1,
          fn () => List.length (AbelianGroup.subgroupList {bound = SOME (z 5), exactIndex = false} g0));
        Expect.that ("char-triv-ops",
          AbelianGroup.charOrder (g0, []) = z 1
          andalso #index (AbelianGroup.charKer (g0, [])) = z 1
          andalso R.compare (AbelianGroup.charEvalRational (g0, [], []), R.zero) = EQUAL
          andalso AbelianGroup.charGalois (g0, []) = [[]]);

        (* Invalid subgroupList bounds *)
        expectMathError ("subgroups-bound-0", MathError.Domain,
          fn () => AbelianGroup.subgroupList {bound = SOME (z 0), exactIndex = false} g42);
        expectMathError ("subgroups-bound-neg", MathError.Domain,
          fn () => AbelianGroup.subgroupList {bound = SOME (z ~3), exactIndex = true} g42);
        expectMathError ("subgroups-exact-none", MathError.Domain,
          fn () => AbelianGroup.subgroupList {bound = NONE, exactIndex = true} g42);

        (* 3-prime group [30, 6] counts vs exact formula *)
        Expect.eq Int.toString ("subgroups-[30,6]-all", 60,
          fn () => List.length (AbelianGroup.subgroupList {bound = NONE, exactIndex = false} g30_6));
        Expect.eq Int.toString ("subgroups-[30,6]-idx6", 12,
          fn () => List.length (AbelianGroup.subgroupList {bound = SOME (z 6), exactIndex = true} g30_6));
        Expect.eq Int.toString ("subgroups-[30,6]-idx15", 4,
          fn () => List.length (AbelianGroup.subgroupList {bound = SOME (z 15), exactIndex = true} g30_6));
        Expect.eq Int.toString ("subgroups-[30,6]-le6", 22,
          fn () => List.length (AbelianGroup.subgroupList {bound = SOME (z 6), exactIndex = false} g30_6));

        (* High-rank charKer modular reduction *)
        Expect.eq IntInf.toString ("charOrder-4rank", z 24,
          fn () => AbelianGroup.charOrder (g4rank, c4rank));
        Expect.that ("charKer-4rank-hnf", checkHnfInvariant (g4rank, ker4) andalso #index ker4 = z 24);
        Expect.that ("charKer-4rank-vanishes",
          List.all (fn ok => ok)
            (List.tabulate (4, fn j =>
              let
                val col = Vector.sub (#hnfCols ker4, j)
                val x = List.tabulate (4, fn i => Vector.sub (col, i))
              in
                R.compare (AbelianGroup.charEvalRational (g4rank, c4rank, x), R.zero) = EQUAL
              end)));

        (* Unnormalized / invalid group records *)
        expectMathError ("subgroups-unnorm-domain", MathError.Domain,
          fn () => AbelianGroup.subgroupList {bound = NONE, exactIndex = false} unnormG);
        Expect.eq IntInf.toString ("charOrder-unnorm", z 6,
          fn () => AbelianGroup.charOrder (unnormG, zList [1, 1]));
        Expect.eq IntInf.toString ("charKer-unnorm-index", z 6,
          fn () => #index kerUnnorm);
        Expect.equal (fn (a, b) => R.compare (a, b) = EQUAL, R.toString) ("charEval-unnorm",
          R.make (z 5, z 6),
          fn () => AbelianGroup.charEvalRational (unnormG, zList [1, 1], zList [1, 1]));
        expectMathError ("charOrder-zero-cyc", MathError.Domain,
          fn () => AbelianGroup.charOrder (badZeroG, zList [0]));
        expectMathError ("charKer-zero-cyc", MathError.Domain,
          fn () => AbelianGroup.charKer (badZeroG, zList [0]));
        expectMathError ("charMul-zero-cyc", MathError.Domain,
          fn () => AbelianGroup.charMul (badZeroG, zList [0], zList [0]))
      end
    end

  (* ---- 4. Perm ---- *)
  fun testPerm () =
    let
      val id0 = Perm.identity 0
      val id4 = Perm.identity 4
      val p = Perm.fromImages (Vector.fromList [3, 1, 4, 2])
      val q = Perm.fromImages (Vector.fromList [2, 4, 1, 3])
      val pq = Perm.compose (p, q)

      (* Exhaustive S_4 PARI/GP reference table *)
      val s4Table =
        [(0,  [1, 2, 3, 4], [[1], [2], [3], [4]], 1, 1),
         (1,  [1, 2, 4, 3], [[1], [2], [3, 4]], 2, ~1),
         (2,  [1, 3, 2, 4], [[1], [2, 3], [4]], 2, ~1),
         (3,  [1, 3, 4, 2], [[1], [2, 3, 4]], 3, 1),
         (4,  [1, 4, 2, 3], [[1], [2, 4, 3]], 3, 1),
         (5,  [1, 4, 3, 2], [[1], [2, 4], [3]], 2, ~1),
         (6,  [2, 1, 3, 4], [[1, 2], [3], [4]], 2, ~1),
         (7,  [2, 1, 4, 3], [[1, 2], [3, 4]], 2, 1),
         (8,  [2, 3, 1, 4], [[1, 2, 3], [4]], 3, 1),
         (9,  [2, 3, 4, 1], [[1, 2, 3, 4]], 4, ~1),
         (10, [2, 4, 1, 3], [[1, 2, 4, 3]], 4, ~1),
         (11, [2, 4, 3, 1], [[1, 2, 4], [3]], 3, 1),
         (12, [3, 1, 2, 4], [[1, 3, 2], [4]], 3, 1),
         (13, [3, 1, 4, 2], [[1, 3, 4, 2]], 4, ~1),
         (14, [3, 2, 1, 4], [[1, 3], [2], [4]], 2, ~1),
         (15, [3, 2, 4, 1], [[1, 3, 4], [2]], 3, 1),
         (16, [3, 4, 1, 2], [[1, 3], [2, 4]], 2, 1),
         (17, [3, 4, 2, 1], [[1, 3, 2, 4]], 4, ~1),
         (18, [4, 1, 2, 3], [[1, 4, 3, 2]], 4, ~1),
         (19, [4, 1, 3, 2], [[1, 4, 2], [3]], 3, 1),
         (20, [4, 2, 1, 3], [[1, 4, 3], [2]], 3, 1),
         (21, [4, 2, 3, 1], [[1, 4], [2], [3]], 2, ~1),
         (22, [4, 3, 1, 2], [[1, 4, 2, 3]], 4, ~1),
         (23, [4, 3, 2, 1], [[1, 4], [2, 3]], 2, 1)]
    in
      Expect.that ("Perm.identity-0",
        Perm.degree id0 = 0
        andalso Vector.length (Perm.toImages id0) = 0
        andalso Perm.cycles id0 = []
        andalso Perm.order id0 = z 1
        andalso Perm.sign id0 = 1);
      Expect.that ("Perm.identity-4",
        Perm.degree id4 = 4
        andalso Perm.apply (id4, 3) = 3
        andalso Perm.order id4 = z 1
        andalso Perm.sign id4 = 1);

      expectMathError ("Perm.fromImages-dup", MathError.Domain,
        fn () => Perm.fromImages (Vector.fromList [1, 2, 2]));
      expectMathError ("Perm.fromImages-0", MathError.Domain,
        fn () => Perm.fromImages (Vector.fromList [0, 1, 2]));
      expectMathError ("Perm.fromImages-oob", MathError.Domain,
        fn () => Perm.fromImages (Vector.fromList [1, 2, 4]));
      expectMathError ("Perm.apply-0", MathError.Domain, fn () => Perm.apply (p, 0));
      expectMathError ("Perm.apply-5", MathError.Domain, fn () => Perm.apply (p, 5));
      expectMathError ("Perm.compose-mismatch", MathError.DimensionMismatch,
        fn () => Perm.compose (p, Perm.identity 3));

      Expect.that ("Perm.compose-law",
        Perm.apply (pq, 1) = Perm.apply (p, Perm.apply (q, 1))
        andalso Perm.apply (pq, 2) = Perm.apply (p, Perm.apply (q, 2))
        andalso Perm.apply (pq, 3) = Perm.apply (p, Perm.apply (q, 3))
        andalso Perm.apply (pq, 4) = Perm.apply (p, Perm.apply (q, 4)));
      Expect.that ("Perm.inv-law",
        Perm.compose (p, Perm.inv p) = id4
        andalso Perm.compose (Perm.inv p, p) = id4);

      (* Exhaustive S_4 bijection & PARI Lehmer order *)
      List.app
        (fn (k, imgs, cycs, ord, sgn) =>
          let
            val tag = "S4(" ^ Int.toString k ^ ")"
            val pk = Perm.numToPerm (4, z k)
            val gotImgs = List.tabulate (4, fn i => Vector.sub (Perm.toImages pk, i))
          in
            Expect.equal (listEq (fn (a, b) => a = b), iListShow) (tag ^ ".toImages", imgs, fn () => gotImgs);
            Expect.eq IntInf.toString (tag ^ ".permToNum", z k, fn () => Perm.permToNum pk);
            Expect.equal (listEq (listEq (fn (a, b) => a = b)), iListListShow) (tag ^ ".cycles", cycs, fn () => Perm.cycles pk);
            Expect.eq IntInf.toString (tag ^ ".order", z ord, fn () => Perm.order pk);
            Expect.eq Int.toString (tag ^ ".sign", sgn, fn () => Perm.sign pk)
          end)
        s4Table;

      (* S_10 sample vs PARI *)
      let
        val p10 = Perm.numToPerm (10, z 1234567)
        val imgs10 = List.tabulate (10, fn i => Vector.sub (Perm.toImages p10, i))
      in
        Expect.equal (listEq (fn (a, b) => a = b), iListShow) ("S10(1234567).toImages",
          [4, 5, 7, 10, 8, 1, 3, 2, 9, 6], fn () => imgs10);
        Expect.eq IntInf.toString ("S10(1234567).permToNum", z 1234567, fn () => Perm.permToNum p10);
        Expect.eq IntInf.toString ("S10(1234567).order", z 12, fn () => Perm.order p10);
        Expect.eq Int.toString ("S10(1234567).sign", 1, fn () => Perm.sign p10)
      end;

      expectMathError ("Perm.numToPerm-neg-n", MathError.Domain, fn () => Perm.numToPerm (~1, z 0));
      expectMathError ("Perm.numToPerm-neg-k", MathError.Domain, fn () => Perm.numToPerm (4, z ~1));
      expectMathError ("Perm.numToPerm-neg-k-huge-n", MathError.Domain, fn () => Perm.numToPerm (100000, z ~1));
      expectMathError ("Perm.numToPerm-oob-k", MathError.Domain, fn () => Perm.numToPerm (4, z 24));
      Expect.that ("Perm.numToPerm-0-0", Perm.numToPerm (0, z 0) = id0);
      expectMathError ("Perm.numToPerm-0-1", MathError.Domain, fn () => Perm.numToPerm (0, z 1));
      Expect.that ("Perm.numToPerm-1-0", Perm.numToPerm (1, z 0) = Perm.identity 1);
      expectMathError ("Perm.numToPerm-1-1", MathError.Domain, fn () => Perm.numToPerm (1, z 1));
      Expect.that ("Perm.fromImages-empty", Perm.fromImages (Vector.fromList []) = id0)
    end

  val tests =
    Test.describe "math/algebra/rings_fields_groups"
      [Test.it "zn" testZn,
       Test.it "finite-field" testFiniteField,
       Test.it "abelian-group" testAbelianGroup,
       Test.it "perm" testPerm]
end

structure RingsFieldsGroupsTestMain =
  Main (struct val name = "math/algebra/rings_fields_groups" val tests = RingsFieldsGroupsTest.tests end)
val () = RingsFieldsGroupsTestMain.main ()
