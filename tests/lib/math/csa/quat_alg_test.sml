(* libraries: test/unit rational random math/algebra math/nt math/poly math/linalg math/ncalg math/nf math/funfield math/csa *)
(* P7.M1a acceptance tests for lib/math/csa QuatAlg (Magma V2.30 H95):
   Quaternion algebras over Q, number fields K, and function fields F_q(t)
   (odd char and char 2 Artin-Schreier), maximal and Eichler orders,
   Kirschmer-Voight p-neighbor ideal class sets, exact Eichler mass formula,
   definite unit groups, theta series, and norm conics. *)

structure QuatAlgTest =
struct
  structure R = Rational
  structure Q = QuatAlg

  fun z (n : int) : IntInf.int = IntInf.fromInt n
  fun q (n : int, d : int) : R.t = R.make (z n, z d)

  fun nfInit (coeffsDesc : int list) : Nf.t =
    Nf.init {poly = IntPoly.fromDescCoeffs (List.map z coeffsDesc), prec = 64, partialMaxOrder = false}

  fun bnfInit (coeffsDesc : int list) : Bnf.t =
    Bnf.init {poly = IntPoly.fromDescCoeffs (List.map z coeffsDesc), prec = 64, tech = NONE}

  fun nfInt (k : Nf.t, n : int) : Nf.elt =
    Nf.algToBasis (k, RatPoly.const (R.fromInt n))

  fun firstPrimeAbove (k : Nf.t, p : int) : Nf.prime_ideal =
    case Ideal.primeDec (k, z p, NONE) of
      pr :: _ => pr
    | [] => raise Fail ("no prime above " ^ Int.toString p)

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
    (ignore (f ()); Expect.that (label ^ ": expected MathError, succeeded", false))
    handle MathError.Error {kind, msg, ...} =>
      if kind = expected then Expect.that (label, true)
      else Expect.that (label ^ ": expected " ^ mathErrorKindStr expected ^
                        ", got " ^ mathErrorKindStr kind ^ " (" ^ msg ^ ")", false)

  (* ---- 1. Rational quaternion algebras, arithmetic, splitting, normSpace/normConic ---- *)

  fun verifyMatrixIsoQ (label : string, alg : Q.quat_q) : unit =
    case Q.isMatrixRingQ alg of
      NONE => Expect.fail (label ^ ": expected SOME matrix_iso_q, got NONE")
    | SOME {toMatrix, fromMatrix} =>
        let
          val x = Q.fromCoordsQ (q (3, 2), q (~1, 3), q (2, 1), q (5, 4))
          val y = Q.fromCoordsQ (q (~2, 1), q (1, 2), q (~3, 5), q (1, 1))
          val mx = toMatrix x
          val my = toMatrix y
          val mxy = toMatrix (Q.mulQ (alg, x, y))
          val mxpy = toMatrix (Q.addQ (alg, x, y))
          val trM = R.+ (RatMat.sub (mx, 0, 0), RatMat.sub (mx, 1, 1))
          val detM = RatMat.det mx
        in
          Expect.that (label ^ " phi(1) = I_2", toMatrix (Q.oneQ alg) = RatMat.identity 2);
          Expect.that (label ^ " phi(x+y) = phi(x)+phi(y)", mxpy = RatMat.add (mx, my));
          Expect.that (label ^ " phi(x*y) = phi(x)*phi(y)", mxy = RatMat.mul (mx, my));
          Expect.eq R.toString (label ^ " tr(phi(x)) = trd(x)", Q.traceQ (alg, x), fn () => trM);
          Expect.eq R.toString (label ^ " det(phi(x)) = nrd(x)", Q.normQ (alg, x), fn () => detM);
          Expect.that (label ^ " fromMatrix(toMatrix(x)) = x", fromMatrix mx = x);
          Expect.that (label ^ " fromMatrix(toMatrix(y)) = y", fromMatrix my = y);
          let
            val sampleM = RatMat.fromRows (Vector.fromList [
              Vector.fromList [q (7, 3), q (~2, 5)],
              Vector.fromList [q (4, 1), q (1, 2)]
            ])
          in
            Expect.that (label ^ " toMatrix(fromMatrix(M)) = M", toMatrix (fromMatrix sampleM) = sampleM)
          end
        end

  fun testRationalAlgebrasAndSplitting () : unit =
    let
      (* Basic arithmetic in (-1, -1)_Q *)
      val b2 = Q.fromHilbertQ (R.fromInt ~1, R.fromInt ~1)
      val i = Q.iGenQ b2
      val j = Q.jGenQ b2
      val k = Q.kGenQ b2
      val one = Q.oneQ b2
      val zero = Q.zeroQ b2
      val x = Q.fromCoordsQ (q (2, 1), q (~3, 2), q (5, 3), q (1, 4))
      val y = Q.fromCoordsQ (q (~1, 2), q (4, 1), q (~2, 3), q (3, 2))
      val w = Q.fromCoordsQ (q (1, 3), q (2, 5), q (1, 1), q (~1, 2))
      val () = (
        Expect.eq IntInf.toString ("(-1,-1)_Q disc = 2", z 2, fn () => Q.discriminantQ b2);
        Expect.that ("(-1,-1)_Q isDefinite", Q.isDefiniteQ b2);
        Expect.that ("(-1,-1)_Q not isSplit", not (Q.isSplitQ b2));
        Expect.that ("(-1,-1)_Q isMatrixRing = NONE", not (Option.isSome (Q.isMatrixRingQ b2)));
        Expect.eq Int.toString ("(-1,-1)_Q ramified count = 2", 2, fn () => List.length (Q.ramifiedPlacesQ b2));
        Expect.eq Int.toString ("hilbertSymbolQ(-1,-1,2) = -1", ~1,
          fn () => Q.hilbertSymbolQ (R.fromInt ~1, R.fromInt ~1, Q.FiniteQ (z 2)));
        Expect.eq Int.toString ("hilbertSymbolQ(-1,-1,oo) = -1", ~1,
          fn () => Q.hilbertSymbolQ (R.fromInt ~1, R.fromInt ~1, Q.InfQ));
        Expect.eq Int.toString ("hilbertSymbolQ(-1,-1,3) = 1", 1,
          fn () => Q.hilbertSymbolQ (R.fromInt ~1, R.fromInt ~1, Q.FiniteQ (z 3)));
        Expect.that ("i^2 = -1", Q.sqrQ (b2, i) = Q.negQ (b2, one));
        Expect.that ("j^2 = -1", Q.sqrQ (b2, j) = Q.negQ (b2, one));
        Expect.that ("i*j = k", Q.mulQ (b2, i, j) = k);
        Expect.that ("j*i = -k", Q.mulQ (b2, j, i) = Q.negQ (b2, k));
        Expect.that ("assoc (x*y)*w = x*(y*w)",
          Q.mulQ (b2, Q.mulQ (b2, x, y), w) = Q.mulQ (b2, x, Q.mulQ (b2, y, w)));
        Expect.eq R.toString ("trd(x*y) = trd(y*x)",
          Q.traceQ (b2, Q.mulQ (b2, x, y)), fn () => Q.traceQ (b2, Q.mulQ (b2, y, x)));
        Expect.eq R.toString ("nrd(x*y) = nrd(x)*nrd(y)",
          R.* (Q.normQ (b2, x), Q.normQ (b2, y)), fn () => Q.normQ (b2, Q.mulQ (b2, x, y)));
        Expect.that ("conj(x*y) = conj(y)*conj(x)",
          Q.conjugateQ (b2, Q.mulQ (b2, x, y)) = Q.mulQ (b2, Q.conjugateQ (b2, y), Q.conjugateQ (b2, x)));
        Expect.that ("x * conj(x) = nrd(x)",
          Q.mulQ (b2, x, Q.conjugateQ (b2, x)) = Q.fromBaseQ (b2, Q.normQ (b2, x)));
        let
          val xInv = valOf (Q.invOptQ (b2, x))
        in
          Expect.that ("x * x^-1 = 1", Q.mulQ (b2, x, xInv) = one);
          Expect.that ("pow(x, -2) = (x^-1)^2", Q.powQ (b2, x, z ~2) = Q.sqrQ (b2, xInv));
          Expect.that ("pow(x, 3) = x*x*x", Q.powQ (b2, x, z 3) = Q.mulQ (b2, Q.sqrQ (b2, x), x))
        end;
        (* Cayley-Hamilton *)
        let
          val cp = Q.charPolyQ (b2, x)
          val c0 = RatPoly.coeff (cp, 0)
          val c1 = RatPoly.coeff (cp, 1)
          val ev = Q.addQ (b2, Q.addQ (b2, Q.sqrQ (b2, x), Q.scaleQ (b2, c1, x)), Q.fromBaseQ (b2, c0))
        in
          Expect.that ("Cayley-Hamilton x^2 - trd(x)*x + nrd(x) = 0", ev = zero)
        end;
        (* normSpaceQ and normConicQ *)
        let
          val (x0, x1, x2, x3) = Q.toCoordsQ x
          val v4 = Vector.fromList [x0, x1, x2, x3]
          val v3 = Vector.fromList [x1, x2, x3]
          val pureX = Q.fromCoordsQ (R.zero, x1, x2, x3)
        in
          Expect.eq R.toString ("normSpaceQ evaluates to nrd(x)", Q.normQ (b2, x),
            fn () => QuadForm.eval (Q.normSpaceQ b2, v4));
          Expect.eq R.toString ("normConicQ evaluates to -nrd(pure)", R.~ (Q.normQ (b2, pureX)),
            fn () => QuadForm.eval (Q.normConicQ b2, v3))
        end;
        (* Bridge to CsAlg *)
        let val cs = Q.toCsAlgQ b2 in
          Expect.eq IntInf.toString ("toCsAlgQ (-1,-1)_Q PARI disc = -64", z ~64, fn () => CsAlg.disc cs)
        end
      )

      (* Indefinite non-split rational quaternion algebras D = 6, 10, 14, 15 *)
      val () = List.app (fn (ps, dExpect) =>
        let
          val b = Q.fromDiscQ (List.map z ps, false)
          val ram = Q.ramifiedPlacesQ b
        in
          Expect.eq IntInf.toString ("indef disc " ^ Int.toString dExpect, z dExpect, fn () => Q.discriminantQ b);
          Expect.that ("indef not definite D=" ^ Int.toString dExpect, not (Q.isDefiniteQ b));
          Expect.that ("indef not split D=" ^ Int.toString dExpect, not (Q.isSplitQ b));
          Expect.that ("indef isMatrixRing = NONE D=" ^ Int.toString dExpect, not (Option.isSome (Q.isMatrixRingQ b)));
          Expect.eq Int.toString ("indef ram count = 2 D=" ^ Int.toString dExpect, 2, fn () => List.length ram);
          Expect.that ("indef Hilbert reciprocity even D=" ^ Int.toString dExpect, List.length ram mod 2 = 0)
        end) [([2, 3], 6), ([2, 5], 10), ([2, 7], 14), ([3, 5], 15)]

      (* Split rational quaternion algebras: explicit isomorphism to M_2(Q) *)
      val () = (
        verifyMatrixIsoQ ("split (1, 1)_Q", Q.fromHilbertQ (R.one, R.one));
        verifyMatrixIsoQ ("split (4, 3)_Q (a square)", Q.fromHilbertQ (R.fromInt 4, R.fromInt 3));
        verifyMatrixIsoQ ("split (3, 9)_Q (b square)", Q.fromHilbertQ (R.fromInt 3, R.fromInt 9));
        verifyMatrixIsoQ ("split (2, 7)_Q (conic point)", Q.fromHilbertQ (R.fromInt 2, R.fromInt 7));
        verifyMatrixIsoQ ("split (5, -1)_Q (conic point)", Q.fromHilbertQ (R.fromInt 5, R.fromInt ~1));
        verifyMatrixIsoQ ("split fromDiscQ ([], false)", Q.fromDiscQ ([], false))
      )
    in
      ()
    end

  (* ---- 2. Rational orders, p-maximal enlargement, Eichler orders, and ideal arithmetic ---- *)

  fun testRationalOrdersAndIdeals () : unit =
    let
      (* Lipschitz -> pMaximalOrderQ(2) -> Hurwitz *)
      val b2 = Q.fromHilbertQ (R.fromInt ~1, R.fromInt ~1)
      val lip = Q.orderFromBasisQ (b2, Vector.fromList [Q.oneQ b2, Q.iGenQ b2, Q.jGenQ b2, Q.kGenQ b2])
      val () = (
        Expect.eq IntInf.toString ("Lipschitz disc = 4", z 4, fn () => Q.orderDiscriminantQ lip);
        Expect.that ("Lipschitz not maximal", not (Q.isMaximalOrderQ lip));
        Expect.that ("Lipschitz not Eichler", not (Q.isEichlerOrderQ lip))
      )
      val hur = Q.pMaximalOrderQ (lip, z 2)
      val () = (
        Expect.eq IntInf.toString ("Hurwitz disc = 2", z 2, fn () => Q.orderDiscriminantQ hur);
        Expect.eq IntInf.toString ("Hurwitz level = 1", z 1, fn () => Q.orderLevelQ hur);
        Expect.that ("Hurwitz isMaximal", Q.isMaximalOrderQ hur);
        Expect.that ("Hurwitz isEichler", Q.isEichlerOrderQ hur);
        Expect.eq Int.toString ("Hurwitz |O^*| = 24", 24, fn () => Q.unitGroupOrderQ hur)
      )

      (* Non-Eichler orders: Z[1, 3i, 3j, 3k] (disc 108) and Z + 3*O_max (disc 54) in B_2 *)
      val oMax2 = Q.maximalOrderQ b2
      val bs2 = Q.orderBasisQ oMax2
      val nonEich108 = Q.orderFromBasisQ (b2, Vector.fromList [
        Q.oneQ b2,
        Q.scaleQ (b2, R.fromInt 3, Q.iGenQ b2),
        Q.scaleQ (b2, R.fromInt 3, Q.jGenQ b2),
        Q.scaleQ (b2, R.fromInt 3, Q.kGenQ b2)
      ])
      val p3Max108 = Q.pMaximalOrderQ (nonEich108, z 3)
      val p23Max108 = Q.pMaximalOrderQ (p3Max108, z 2)
      (* Z + 3 * O_max = Z-span of [1, 3*omega, 3*i, 3*j] where omega = (1+i+j+k)/2 has disc 54 *)
      val zPlus3O = Q.orderFromBasisQ (b2, Vector.fromList [
        Q.oneQ b2,
        Q.scaleQ (b2, R.fromInt 3, Vector.sub (bs2, 0)),
        Q.scaleQ (b2, R.fromInt 3, Vector.sub (bs2, 1)),
        Q.scaleQ (b2, R.fromInt 3, Vector.sub (bs2, 2))
      ])
      val () = (
        Expect.eq IntInf.toString ("Z[1,3i,3j,3k] disc = 108", z 108, fn () => Q.orderDiscriminantQ nonEich108);
        Expect.that ("Z[1,3i,3j,3k] not Eichler", not (Q.isEichlerOrderQ nonEich108));
        Expect.eq IntInf.toString ("pMaximalOrderQ(108, 3) disc = 4", z 4, fn () => Q.orderDiscriminantQ p3Max108);
        Expect.eq IntInf.toString ("pMaximalOrderQ(p3, 2) disc = 2", z 2, fn () => Q.orderDiscriminantQ p23Max108);
        Expect.that ("pMaximalOrderQ(p3, 2) is maximal", Q.isMaximalOrderQ p23Max108);
        Expect.eq IntInf.toString ("Z + 3*O disc = 54", z 54, fn () => Q.orderDiscriminantQ zPlus3O);
        Expect.that ("Z + 3*O not Eichler", not (Q.isEichlerOrderQ zPlus3O));
        Expect.that ("pMaximalOrderQ(Z + 3*O, 3) is maximal",
          Q.isMaximalOrderQ (Q.pMaximalOrderQ (zPlus3O, z 3)))
      )

      (* Eichler orders of prime, composite, and prime-power levels *)
      val eich3 = Q.eichlerOrderQ (oMax2, z 3)
      val eich5 = Q.eichlerOrderQ (oMax2, z 5)
      val eich9 = Q.eichlerOrderQ (oMax2, z 9)
      val eich15 = Q.eichlerOrderQ (oMax2, z 15)
      val inter35 = Q.orderIntersectionQ (eich3, eich5)
      val () = (
        Expect.eq IntInf.toString ("Eichler(2,3) disc = 6", z 6, fn () => Q.orderDiscriminantQ eich3);
        Expect.eq IntInf.toString ("Eichler(2,3) level = 3", z 3, fn () => Q.orderLevelQ eich3);
        Expect.that ("Eichler(2,3) isEichler", Q.isEichlerOrderQ eich3);
        Expect.that ("Eichler(2,3) not maximal", not (Q.isMaximalOrderQ eich3));
        Expect.eq IntInf.toString ("Eichler(2,9) disc = 18", z 18, fn () => Q.orderDiscriminantQ eich9);
        Expect.that ("Eichler(2,9) isEichler", Q.isEichlerOrderQ eich9);
        Expect.eq IntInf.toString ("Eichler(2,15) disc = 30", z 30, fn () => Q.orderDiscriminantQ eich15);
        Expect.that ("Eichler(2,15) isEichler", Q.isEichlerOrderQ eich15);
        Expect.eq IntInf.toString ("Eichler(2,3) cap Eichler(2,5) disc = 30", z 30,
          fn () => Q.orderDiscriminantQ inter35);
        Expect.that ("Eichler(2,3) cap Eichler(2,5) isEichler", Q.isEichlerOrderQ inter35);
        Expect.that ("pMaximalOrderQ(eich9, 3) is maximal",
          Q.isMaximalOrderQ (Q.pMaximalOrderQ (eich9, z 3)));
        Expect.eq IntInf.toString ("pMaximalOrderQ(eich15, 3) has disc 10", z 10,
          fn () => Q.orderDiscriminantQ (Q.pMaximalOrderQ (eich15, z 3)))
      )

      (* Indefinite maximal & Eichler orders D = 6, 10, 14, 15 and split D = 1 *)
      val () = List.app (fn (ps, dExpect) =>
        let
          val b = Q.fromDiscQ (List.map z ps, false)
          val om = Q.maximalOrderQ b
        in
          Expect.eq IntInf.toString ("indef maxOrder disc D=" ^ Int.toString dExpect, z dExpect,
            fn () => Q.orderDiscriminantQ om);
          Expect.that ("indef isMaximal D=" ^ Int.toString dExpect, Q.isMaximalOrderQ om);
          Expect.that ("indef isEichler D=" ^ Int.toString dExpect, Q.isEichlerOrderQ om)
        end) [([], 1), ([2, 3], 6), ([2, 5], 10), ([2, 7], 14), ([3, 5], 15)]

      val b6 = Q.fromDiscQ ([z 2, z 3], false)
      val om6 = Q.maximalOrderQ b6
      val eich6_5 = Q.eichlerOrderQ (om6, z 5)
      val () = (
        Expect.eq IntInf.toString ("indef Eichler(6,5) disc = 30", z 30, fn () => Q.orderDiscriminantQ eich6_5);
        Expect.that ("indef Eichler(6,5) isEichler", Q.isEichlerOrderQ eich6_5)
      )

      (* Ideal arithmetic: norm, conjugate, left/right orders, colons, connectingIdeal *)
      val g1 = Q.addQ (b2, Q.oneQ b2, Q.iGenQ b2)
      val g2 = Q.addQ (b2, Q.fromBaseQ (b2, R.fromInt 2), Q.jGenQ b2)
      val id1 = Q.idealFromGensQ (oMax2, [g1])
      val id2 = Q.idealFromGensQ (oMax2, [g2])
      val idProd = Q.idealMulQ (id1, id2)
      val id1Conj = Q.conjugateIdealQ id1
      val n1 = Q.idealNormQ id1
      val n2 = Q.idealNormQ id2
      val () = (
        Expect.eq R.toString ("nrd(O*(1+i)) = 2", R.fromInt 2, fn () => n1);
        Expect.eq R.toString ("nrd(O*(2+j)) = 5", R.fromInt 5, fn () => n2);
        Expect.eq R.toString ("nrd(I1 * I2) = nrd(I1) * nrd(I2)", R.* (n1, n2),
          fn () => Q.idealNormQ idProd);
        Expect.that ("O_L(I1) = O_max", Q.orderEqualQ (Q.leftOrderQ id1, oMax2));
        Expect.that ("O_R(I1) is maximal", Q.isMaximalOrderQ (Q.rightOrderQ id1));
        Expect.eq R.toString ("nrd(conj(I1)) = nrd(I1)", n1, fn () => Q.idealNormQ id1Conj);
        Expect.that ("I1 * conj(I1) = nrd(I1) * O_L(I1)",
          let
            val prod = Q.idealMulQ (id1, id1Conj)
            val scaledO = Q.idealFromGensQ (oMax2, [Q.fromBaseQ (b2, n1)])
          in
            Q.idealEqualQ (prod, scaledO)
          end);
        let
          val colL = Q.idealColonLeftQ (id1, id2)
          val colR = Q.idealColonRightQ (id1, id2)
        in
          Expect.that ("(I1 :_L I2) * I2 <= I1", Q.idealSubsetQ (Q.idealMulQ (colL, id2), id1));
          Expect.that ("I2 * (I1 :_R I2) <= I1", Q.idealSubsetQ (Q.idealMulQ (id2, colR), id1))
        end;
        let
          val oR = Q.rightOrderQ id2
          val conn = Q.connectingIdealQ (oMax2, oR)
        in
          Expect.that ("connectingIdealQ O_L = oMax2", Q.orderEqualQ (Q.leftOrderQ conn, oMax2));
          Expect.that ("connectingIdealQ O_R = oR", Q.orderEqualQ (Q.rightOrderQ conn, oR))
        end
      )
    in
      ()
    end

  (* ---- 3. Definite rational ideal classes, Eichler mass formula, unit groups, theta series ---- *)

  fun verifyDefiniteOrderQ (label : string, ord : Q.order_q, expectH : int, expectMass : R.t) : unit =
    let
      val alg = Q.orderAlgQ ord
      val massFormula = Q.eichlerMassQ ord
      val () = Expect.eq R.toString (label ^ " eichlerMassQ", expectMass, fn () => massFormula)
      val classes = Q.leftIdealClassesQ ord
      val h = List.length classes
      val () = Expect.eq Int.toString (label ^ " classNumber", expectH, fn () => h)
      val () = Expect.eq Int.toString (label ^ " classNumberQ matches", expectH, fn () => Q.classNumberQ ord)

      (* Verify every class has leftOrder = ord, rightOrder has same disc, and sum 2/|O_R^*| = mass *)
      val dOrd = Q.orderDiscriminantQ ord
      val sumMass = List.foldl (fn (idl, acc) =>
        let
          val lOrd = Q.leftOrderQ idl
          val rOrd = Q.rightOrderQ idl
          val uOrd = Q.unitGroupOrderQ rOrd
          val () = Expect.that (label ^ " O_L(I) = ord", Q.orderEqualQ (lOrd, ord))
          val () = Expect.eq IntInf.toString (label ^ " disc(O_R(I)) = disc(ord)", dOrd,
            fn () => Q.orderDiscriminantQ rOrd)
          val () = Expect.that (label ^ " |O_R^*| is even >= 2", uOrd >= 2 andalso uOrd mod 2 = 0)
        in
          R.+ (acc, R.make (z 2, z uOrd))
        end) R.zero classes
      val () = Expect.eq R.toString (label ^ " Eichler mass formula sum 2/|O_R^*| = mass",
        massFormula, fn () => sumMass)

      (* Also verify half-mass sum 1/|O_R^*| = (1/2) * mass *)
      val halfMass = List.foldl (fn (idl, acc) =>
        R.+ (acc, R.make (z 1, z (Q.unitGroupOrderQ (Q.rightOrderQ idl))))) R.zero classes
      val () = Expect.eq R.toString (label ^ " sum 1/|O_R^*| = mass/2",
        R./ (massFormula, R.fromInt 2), fn () => halfMass)

      (* Verify pairwise non-isomorphism and shifted-ideal isomorphism witness *)
      fun checkPairs [] = ()
        | checkPairs (x :: xs) =
            let
              val () = List.app (fn y =>
                Expect.that (label ^ " distinct classes not isomorphic",
                  not (Option.isSome (Q.isIsomorphicIdealQ (x, y))))) xs
            in
              checkPairs xs
            end
      val () = checkPairs classes

      (* Verify explicit isomorphism witness on I * alpha *)
      val i0 = List.hd classes
      val alpha = Q.addQ (alg, Q.fromBaseQ (alg, R.fromInt 2), Q.iGenQ alg)
      val shifted = Q.idealFromBasisQ (alg, Vector.map (fn e => Q.mulQ (alg, e, alpha)) (Q.idealBasisQ i0))
      val () =
        case Q.isIsomorphicIdealQ (i0, shifted) of
          NONE => Expect.fail (label ^ " shifted ideal should be isomorphic")
        | SOME beta =>
            let
              val recon = Q.idealFromBasisQ (alg, Vector.map (fn e => Q.mulQ (alg, e, beta)) (Q.idealBasisQ i0))
            in
              Expect.that (label ^ " witness I * beta = J", Q.idealEqualQ (recon, shifted))
            end
    in
      ()
    end

  fun testDefiniteRationalClassesAndMass () : unit =
    let
      (* All 13 maximal definite rational orders D in {2,3,5,7,11,13,17,19,23,29,31,37,30} *)
      val maxCases : (int list * int * int * R.t) list = [
        ([2],        2,  1, q (1, 12)),
        ([3],        3,  1, q (1, 6)),
        ([5],        5,  1, q (1, 3)),
        ([7],        7,  1, q (1, 2)),
        ([11],      11,  2, q (5, 6)),
        ([13],      13,  1, q (1, 1)),
        ([17],      17,  2, q (4, 3)),
        ([19],      19,  2, q (3, 2)),
        ([23],      23,  3, q (11, 6)),
        ([29],      29,  3, q (7, 3)),
        ([31],      31,  3, q (5, 2)),
        ([37],      37,  3, q (3, 1)),
        ([2, 3, 5], 30,  2, q (2, 3))
      ]
      val () = List.app (fn (ps, d, hExp, mExp) =>
        let
          val b = Q.fromDiscQ (List.map z ps, true)
          val om = Q.maximalOrderQ b
        in
          verifyDefiniteOrderQ ("MaxQ D=" ^ Int.toString d, om, hExp, mExp)
        end) maxCases

      (* Exact unit group enumeration check on D = 2, 3, 5, 7, 13 *)
      val () = List.app (fn (d, uExp) =>
        let
          val b = Q.fromDiscQ ([z d], true)
          val om = Q.maximalOrderQ b
          val units = Q.unitGroupQ om
        in
          Expect.eq Int.toString ("unitGroupQ count D=" ^ Int.toString d, uExp, fn () => List.length units);
          Expect.that ("all units in O with norm 1 D=" ^ Int.toString d,
            List.all (fn u => Q.orderContainsQ (om, u) andalso Q.normQ (b, u) = R.one) units)
        end) [(2, 24), (3, 12), (5, 6), (7, 4), (13, 2)]

      (* Eichler orders (D, N) including prime and prime-power levels *)
      val eichCases : (int * int * int * R.t) list = [
        (2,  5, 1, q (1, 2)),
        (2,  7, 2, q (2, 3)),
        (2, 11, 1, q (1, 1)),
        (2, 13, 3, q (7, 6)),
        (2, 17, 2, q (3, 2)),
        (2, 37, 5, q (19, 6)),
        (3,  5, 2, q (1, 1)),
        (3,  7, 2, q (4, 3)),
        (5,  3, 2, q (4, 3)),
        (2,  9, 1, q (1, 1))
      ]
      val () = List.app (fn (d, n, hExp, mExp) =>
        let
          val b = Q.fromDiscQ ([z d], true)
          val om = Q.maximalOrderQ b
          val oe = Q.eichlerOrderQ (om, z n)
        in
          verifyDefiniteOrderQ ("EichlerQ (" ^ Int.toString d ^ "," ^ Int.toString n ^ ")",
            oe, hExp, mExp)
        end) eichCases

      (* pNeighborsQ check on D = 11 at p = 2 (3 neighbors) and connectingIdealQ between distinct right orders *)
      val b11 = Q.fromDiscQ ([z 11], true)
      val om11 = Q.maximalOrderQ b11
      val cls11 = Q.leftIdealClassesQ om11
      val nbrs2 = Q.pNeighborsQ (Q.idealFromOrderQ om11, z 2)
      val () = (
        Expect.eq Int.toString ("pNeighborsQ(O_11, 2) count = 3", 3, fn () => List.length nbrs2);
        List.app (fn nb => (
          Expect.eq R.toString ("2-neighbor norm = 2", R.fromInt 2, fn () => Q.idealNormQ nb);
          Expect.that ("2-neighbor O_L = om11", Q.orderEqualQ (Q.leftOrderQ nb, om11));
          Expect.that ("2-neighbor isomorphic to a class of om11",
            List.exists (fn c => Option.isSome (Q.isIsomorphicIdealQ (c, nb))) cls11)
        )) nbrs2;
        let
          val o0 = Q.rightOrderQ (List.nth (cls11, 0))
          val o1 = Q.rightOrderQ (List.nth (cls11, 1))
          val conn = Q.connectingIdealQ (o0, o1)
        in
          Expect.that ("connectingIdealQ(O_0, O_1) O_L = O_0", Q.orderEqualQ (Q.leftOrderQ conn, o0));
          Expect.that ("connectingIdealQ(O_0, O_1) O_R = O_1", Q.orderEqualQ (Q.rightOrderQ conn, o1))
        end
      )

      (* Brandt-ready thetaSeriesQ: Hurwitz order = 1 + 24 * sum sigma_1^odd(n) q^n *)
      val b2 = Q.fromDiscQ ([z 2], true)
      val om2 = Q.maximalOrderQ b2
      val th2 = Q.thetaSeriesQ (Q.idealFromOrderQ om2, 10)
      val expectedHurwitz = Vector.fromList (List.map z [1, 24, 24, 96, 24, 144, 96, 192, 24, 312, 144])
      val () = Expect.that ("Hurwitz thetaSeriesQ up to q^10 matches E_2^(2)", th2 = expectedHurwitz)
    in
      ()
    end

  (* ---- 4. Number field quaternion algebras, ModDed orders, Q(sqrt(5)) icosians & mass ---- *)

  fun testNumberFieldQuaternions () : unit =
    let
      (* 4a. Totally real K = Q(sqrt(5)): (-1, -1)_K (icosian ring!) *)
      val bnf5 = bnfInit [1, ~1, ~1]
      val k5 = Bnf.nf bnf5
      val m1_5 = nfInt (k5, ~1)
      val b5 = Q.fromHilbertNf (k5, m1_5, m1_5)
      val () = (
        Expect.that ("(-1,-1)_Q(sqrt5) isDefinite", Q.isDefiniteNf b5);
        Expect.that ("(-1,-1)_Q(sqrt5) not isSplit", not (Q.isSplitNf b5));
        Expect.that ("(-1,-1)_Q(sqrt5) isMatrixRing = NONE", not (Option.isSome (Q.isMatrixRingNf b5)));
        Expect.eq Int.toString ("(-1,-1)_Q(sqrt5) ramified count = 2 (both real places)", 2,
          fn () => List.length (Q.ramifiedPlacesNf b5));
        Expect.that ("(-1,-1)_Q(sqrt5) finite disc = (1)", Q.discriminantNf b5 = Ideal.fromInt (k5, z 1));
        Expect.eq Int.toString ("hilbertSymbolNf(-1,-1, RealNf 0) = -1", ~1,
          fn () => Q.hilbertSymbolNf (k5, m1_5, m1_5, Q.RealNf 0));
        Expect.eq Int.toString ("hilbertSymbolNf(-1,-1, RealNf 1) = -1", ~1,
          fn () => Q.hilbertSymbolNf (k5, m1_5, m1_5, Q.RealNf 1));
        Expect.eq Int.toString ("hilbertSymbolNf(-1,-1, pr2) = 1", 1,
          fn () => Q.hilbertSymbolNf (k5, m1_5, m1_5, Q.FiniteNf (firstPrimeAbove (k5, 2))))
      )

      val om5 = Q.maximalOrderNf b5
      val u1_5 = Q.unitGroupNormOneNf om5
      val wIdx5 = Q.unitIndexNf (bnf5, om5)
      val mass5 = Q.eichlerMassNf (bnf5, om5)
      val cls5 = Q.leftIdealClassesNf (bnf5, om5)
      val () = (
        Expect.that ("icosian maximalOrderNf disc = (1)", Q.orderDiscriminantNf om5 = Ideal.fromInt (k5, z 1));
        Expect.that ("icosian isMaximalOrderNf", Q.isMaximalOrderNf om5);
        Expect.that ("icosian isEichlerOrderNf", Q.isEichlerOrderNf om5);
        Expect.eq Int.toString ("icosian |O^1| = 120 (binary icosahedral 2I)", 120, fn () => List.length u1_5);
        Expect.that ("all 120 icosians in O with norm 1",
          List.all (fn u => Q.orderContainsNf (om5, u) andalso Q.normNf (b5, u) = Nf.one k5) u1_5);
        Expect.eq Int.toString ("icosian [O^* : O_K^*] = 60", 60, fn () => wIdx5);
        Expect.eq R.toString ("icosian eichlerMassNf = 1/60", q (1, 60), fn () => mass5);
        Expect.eq Int.toString ("icosian classNumber = 1", 1, fn () => List.length cls5);
        Expect.eq R.toString ("icosian mass sum = 1/60", q (1, 60),
          fn () => R.make (z 1, z (Q.unitIndexNf (bnf5, Q.rightOrderNf (List.hd cls5)))))
      )

      (* Eichler order over Q(sqrt(5)) at pr_5 = (sqrt(5)) of norm 5: mass = (1/60)*(5+1) = 1/10 *)
      val pr5 = firstPrimeAbove (k5, 5)
      val pr5Idl = Ideal.fromPrime (k5, pr5)
      val eich5 = Q.eichlerOrderNf (om5, pr5Idl)
      val massE5 = Q.eichlerMassNf (bnf5, eich5)
      val clsE5 = Q.leftIdealClassesNf (bnf5, eich5)
      val sumE5 = List.foldl (fn (idl, acc) =>
        R.+ (acc, R.make (z 1, z (Q.unitIndexNf (bnf5, Q.rightOrderNf idl))))) R.zero clsE5
      val () = (
        Expect.that ("Q(sqrt5) Eichler(pr5) disc = pr5", Q.orderDiscriminantNf eich5 = pr5Idl);
        Expect.that ("Q(sqrt5) Eichler(pr5) level = pr5", Q.orderLevelNf eich5 = pr5Idl);
        Expect.that ("Q(sqrt5) Eichler(pr5) isEichler", Q.isEichlerOrderNf eich5);
        Expect.that ("Q(sqrt5) Eichler(pr5) not maximal", not (Q.isMaximalOrderNf eich5));
        Expect.eq R.toString ("Q(sqrt5) Eichler(pr5) mass = 1/10", q (1, 10), fn () => massE5);
        Expect.eq R.toString ("Q(sqrt5) Eichler(pr5) class mass sum = 1/10", massE5, fn () => sumE5);
        Expect.that ("pMaximalOrderNf(eich5, pr5) is maximal",
          Q.isMaximalOrderNf (Q.pMaximalOrderNf (eich5, pr5)))
      )

      (* Eichler order over Q(sqrt(5)) at inert pr_3 = (3) (f=2, norm 9) and prime-power pr_5^2 = (5) *)
      val pr3_5 = firstPrimeAbove (k5, 3)
      val pr3Idl = Ideal.fromPrime (k5, pr3_5)
      val eich3_5 = Q.eichlerOrderNf (om5, pr3Idl)
      val massE3 = Q.eichlerMassNf (bnf5, eich3_5)
      val clsE3 = Q.leftIdealClassesNf (bnf5, eich3_5)
      val sumE3 = List.foldl (fn (idl, acc) =>
        R.+ (acc, R.make (z 1, z (Q.unitIndexNf (bnf5, Q.rightOrderNf idl))))) R.zero clsE3
      val pr5Sq = Ideal.mul (k5, pr5Idl, pr5Idl)
      val eich25_5 = Q.eichlerOrderNf (om5, pr5Sq)
      val () = (
        Expect.that ("Q(sqrt5) Eichler(pr3 inert) disc = (3)", Q.orderDiscriminantNf eich3_5 = pr3Idl);
        Expect.that ("Q(sqrt5) Eichler(pr3 inert) isEichler", Q.isEichlerOrderNf eich3_5);
        Expect.eq R.toString ("Q(sqrt5) Eichler(pr3 inert) mass = 1/6", q (1, 6), fn () => massE3);
        Expect.eq R.toString ("Q(sqrt5) Eichler(pr3 inert) class mass sum = 1/6", massE3, fn () => sumE3);
        Expect.that ("Q(sqrt5) Eichler(pr5^2) disc = (5)", Q.orderDiscriminantNf eich25_5 = pr5Sq);
        Expect.that ("Q(sqrt5) Eichler(pr5^2) isEichler", Q.isEichlerOrderNf eich25_5);
        Expect.that ("pMaximalOrderNf(eich25, pr5) is maximal",
          Q.isMaximalOrderNf (Q.pMaximalOrderNf (eich25_5, pr5)));
        let
          val inter35Nf = Q.orderIntersectionNf (eich5, eich3_5)
        in
          Expect.that ("orderIntersectionNf(pr5, pr3) disc = pr5 * pr3",
            Q.orderDiscriminantNf inter35Nf = Ideal.mul (k5, pr5Idl, pr3Idl));
          Expect.that ("orderIntersectionNf(pr5, pr3) isEichler", Q.isEichlerOrderNf inter35Nf)
        end
      )

      (* pNeighborsNf, connectingIdealNf, ideal colons, and isIsomorphicIdealNf witness check over Q(sqrt(5)) *)
      val nbrs5 = Q.pNeighborsNf (Q.idealFromOrderNf om5, pr5)
      val () = (
        Expect.eq Int.toString ("pNeighborsNf(O_icosian, pr5) count = 6", 6, fn () => List.length nbrs5);
        List.app (fn nb => (
          Expect.that ("pr5-neighbor norm = pr5", Q.idealNormNf nb = pr5Idl);
          Expect.that ("pr5-neighbor O_L = om5", Q.orderEqualNf (Q.leftOrderNf nb, om5));
          case Q.isIsomorphicIdealNf (bnf5, Q.idealFromOrderNf om5, nb) of
            NONE => Expect.fail ("every pr5-neighbor of icosian order must be principal")
          | SOME alpha =>
              Expect.that ("witness O*alpha = nb",
                Q.idealEqualNf (Q.idealFromGensNf (om5, [alpha]), nb))
        )) nbrs5;
        let
          val nb0 = List.hd nbrs5
          val nb1 = List.nth (nbrs5, 1)
          val colL = Q.idealColonLeftNf (nb0, nb1)
          val colR = Q.idealColonRightNf (nb0, nb1)
          val connNf = Q.connectingIdealNf (om5, Q.rightOrderNf nb0)
        in
          Expect.that ("NF (I0 :_L I1) * I1 <= I0", Q.idealSubsetNf (Q.idealMulNf (colL, nb1), nb0));
          Expect.that ("NF I1 * (I0 :_R I1) <= I0", Q.idealSubsetNf (Q.idealMulNf (nb1, colR), nb0));
          Expect.that ("connectingIdealNf O_L = om5", Q.orderEqualNf (Q.leftOrderNf connNf, om5));
          Expect.that ("connectingIdealNf O_R = O_R(nb0)", Q.orderEqualNf (Q.rightOrderNf connNf, Q.rightOrderNf nb0))
        end
      )

      (* 4b. Totally real K = Q(sqrt(2)): (-1,-1)_K has binary octahedral |O^1| = 48, mass = 1/24, h = 1 *)
      val bnf2 = bnfInit [1, 0, ~2]
      val k2 = Bnf.nf bnf2
      val b2Nf = Q.fromHilbertNf (k2, nfInt (k2, ~1), nfInt (k2, ~1))
      val om2Nf = Q.maximalOrderNf b2Nf
      val () = (
        Expect.that ("(-1,-1)_Q(sqrt2) isDefinite", Q.isDefiniteNf b2Nf);
        Expect.that ("(-1,-1)_Q(sqrt2) finite disc = (1)", Q.discriminantNf b2Nf = Ideal.fromInt (k2, z 1));
        Expect.eq Int.toString ("(-1,-1)_Q(sqrt2) |O^1| = 48 (2O)", 48,
          fn () => List.length (Q.unitGroupNormOneNf om2Nf));
        Expect.eq Int.toString ("(-1,-1)_Q(sqrt2) [O^* : O_K^*] = 24", 24,
          fn () => Q.unitIndexNf (bnf2, om2Nf));
        Expect.eq R.toString ("(-1,-1)_Q(sqrt2) mass = 1/24", q (1, 24),
          fn () => Q.eichlerMassNf (bnf2, om2Nf));
        Expect.eq Int.toString ("(-1,-1)_Q(sqrt2) classNumber = 1", 1,
          fn () => Q.classNumberNf (bnf2, om2Nf))
      )

      (* 4c. Totally real K = Q(sqrt(3)) where fundamental unit has norm +1: mass = 1/12 *)
      val bnf3 = bnfInit [1, 0, ~3]
      val k3 = Bnf.nf bnf3
      val b3Nf = Q.fromHilbertNf (k3, nfInt (k3, ~1), nfInt (k3, ~1))
      val om3Nf = Q.maximalOrderNf b3Nf
      val cls3Nf = Q.leftIdealClassesNf (bnf3, om3Nf)
      val sum3Nf = List.foldl (fn (idl, acc) =>
        R.+ (acc, R.make (z 1, z (Q.unitIndexNf (bnf3, Q.rightOrderNf idl))))) R.zero cls3Nf
      val () = (
        Expect.eq R.toString ("(-1,-1)_Q(sqrt3) mass = 1/12", q (1, 12),
          fn () => Q.eichlerMassNf (bnf3, om3Nf));
        Expect.eq R.toString ("(-1,-1)_Q(sqrt3) class mass sum = 1/12", q (1, 12), fn () => sum3Nf)
      )

      (* 4d. Split quaternion algebras over Q(i): explicit isMatrixRingNf *)
      val kI = nfInit [1, 0, 1]
      val q23I = Q.fromHilbertNf (kI, nfInt (kI, 2), nfInt (kI, 3))
      val () = (
        Expect.that ("(2,3)_Q(i) isSplit", Q.isSplitNf q23I);
        Expect.that ("(2,3)_Q(i) not isDefinite", not (Q.isDefiniteNf q23I));
        case Q.isMatrixRingNf q23I of
          NONE => Expect.fail ("(2,3)_Q(i) should return matrix isomorphism")
        | SOME {toMatrix, fromMatrix} =>
            let
              val fctxI = Nf.fieldCtx kI
              val rctxI = #ring fctxI
              val x = Q.fromCoordsNf (nfInt (kI, 2), nfInt (kI, ~1), nfInt (kI, 3), nfInt (kI, 1))
              val y = Q.fromCoordsNf (nfInt (kI, 1), nfInt (kI, 2), nfInt (kI, ~1), nfInt (kI, 4))
              val mx = toMatrix x
              val my = toMatrix y
            in
              Expect.that ("(2,3)_Q(i) phi(x*y) = phi(x)*phi(y)",
                toMatrix (Q.mulNf (q23I, x, y)) = MatCtx.mul rctxI (mx, my));
              Expect.that ("(2,3)_Q(i) det(phi(x)) = nrd(x)",
                MatCtx.det fctxI mx = Q.normNf (q23I, x));
              Expect.that ("(2,3)_Q(i) fromMatrix(toMatrix(x)) = x", fromMatrix mx = x)
            end
      )

      (* 4e. fromDiscNf indefinite with 2 finite ramified primes over Q(sqrt(5)) *)
      val pr2_5 = firstPrimeAbove (k5, 2)
      val bIndef5 = Q.fromDiscNf (k5, [pr2_5, pr5], [])
      val () = (
        Expect.that ("fromDiscNf(Q(sqrt5), [pr2, pr5], []) not definite", not (Q.isDefiniteNf bIndef5));
        Expect.eq Int.toString ("fromDiscNf ramified count = 2", 2,
          fn () => List.length (Q.ramifiedPlacesNf bIndef5));
        Expect.that ("fromDiscNf disc = pr2 * pr5",
          Q.discriminantNf bIndef5 = Ideal.mul (k5, Ideal.fromPrime (k5, pr2_5), pr5Idl))
      )
    in
      ()
    end

  (* ---- 5. Function field quaternion algebras over F_3(t), F_5(t), and char-2 F_4(t) ---- *)

  fun verifyMatrixIsoFun (label : string, alg : 'a Q.quat_fun) : unit =
    case Q.isMatrixRingFun alg of
      NONE => Expect.fail (label ^ ": expected SOME matrix_iso_fun, got NONE")
    | SOME {toMatrix, fromMatrix} =>
        let
          val f = Q.baseFieldFun alg
          val fctxU = RatFunField.uniFieldCtx f
          val rctxU = #ring fctxU
          val t = RatFunField.uniGen f
          val o1 = RatFunField.uniOne f
          val x = Q.fromCoordsFun (o1, t, RatFunField.uniAdd (f, t, o1), o1)
          val y = Q.fromCoordsFun (t, o1, o1, RatFunField.uniAdd (f, RatFunField.uniMul (f, t, t), o1))
          val mx = toMatrix x
          val my = toMatrix y
          val mxy = toMatrix (Q.mulFun (alg, x, y))
          val prodM = MatCtx.mul rctxU (mx, my)
          fun matEq (m1, m2) =
            RatFunField.uniEqual (f, Vector.sub (Vector.sub (m1, 0), 0), Vector.sub (Vector.sub (m2, 0), 0)) andalso
            RatFunField.uniEqual (f, Vector.sub (Vector.sub (m1, 0), 1), Vector.sub (Vector.sub (m2, 0), 1)) andalso
            RatFunField.uniEqual (f, Vector.sub (Vector.sub (m1, 1), 0), Vector.sub (Vector.sub (m2, 1), 0)) andalso
            RatFunField.uniEqual (f, Vector.sub (Vector.sub (m1, 1), 1), Vector.sub (Vector.sub (m2, 1), 1))
          val trM = RatFunField.uniAdd (f, Vector.sub (Vector.sub (mx, 0), 0), Vector.sub (Vector.sub (mx, 1), 1))
          val detM = MatCtx.det fctxU mx
        in
          Expect.that (label ^ " phi(x*y) = phi(x)*phi(y)", matEq (mxy, prodM));
          Expect.that (label ^ " tr(phi(x)) = trd(x)", RatFunField.uniEqual (f, trM, Q.traceFun (alg, x)));
          Expect.that (label ^ " det(phi(x)) = nrd(x)", RatFunField.uniEqual (f, detM, Q.normFun (alg, x)));
          Expect.that (label ^ " fromMatrix(toMatrix(x)) = x", Q.equalEltFun (alg, fromMatrix mx, x));
          Expect.that (label ^ " fromMatrix(toMatrix(y)) = y", Q.equalEltFun (alg, fromMatrix my, y))
        end

  fun testFunctionFieldQuaternions () : unit =
    let
      (* 5a. Odd char: F_3(t) *)
      val ff3 = FiniteField.init (z 3, 1)
      val ff3Ctx = FiniteField.finiteFieldCtx ff3
      val f3 = RatFunField.createUniFiniteField (ff3Ctx, "t")
      val t3 = RatFunField.uniGen f3
      val o3 = RatFunField.uniOne f3
      val tp1_3 = RatFunField.uniAdd (f3, t3, o3)
      val bF3 = Q.fromHilbertFunFF (f3, ff3Ctx, t3, tp1_3)
      val ram3 = Q.ramifiedPlacesFun bF3
      val pTp1_3 = RatFunField.uniNumerator tp1_3
      val pT_3 = RatFunField.uniNumerator t3
      val () = (
        Expect.eq Int.toString ("(t, t+1)/F_3(t) ramified count = 2 (Hilbert reciprocity)", 2,
          fn () => List.length ram3);
        Expect.eq Int.toString ("(t, t+1)/F_3(t) at (t) = +1", 1,
          fn () => Q.hilbertSymbolFun (bF3, Q.FiniteFunPlace pT_3));
        Expect.eq Int.toString ("(t, t+1)/F_3(t) at (t+1) = -1", ~1,
          fn () => Q.hilbertSymbolFun (bF3, Q.FiniteFunPlace pTp1_3));
        Expect.eq Int.toString ("(t, t+1)/F_3(t) at oo = -1", ~1,
          fn () => Q.hilbertSymbolFun (bF3, Q.InfFunPlace));
        Expect.that ("(t, t+1)/F_3(t) disc = t+1",
          PolyCtx.degree (PolyCtx.sub (#ring (#field ff3Ctx)) (Q.discriminantFun bF3, pTp1_3)) < 0);
        Expect.that ("(t, t+1)/F_3(t) not split", not (Q.isSplitFun bF3));
        Expect.that ("(t, t+1)/F_3(t) isMatrixRing = NONE", not (Option.isSome (Q.isMatrixRingFun bF3)))
      )
      val omF3 = Q.maximalOrderFun bF3
      val eichF3 = Q.eichlerOrderFun (omF3, pT_3)
      val () = (
        Expect.that ("F_3[t] maximalOrderFun isMaximal", Q.isMaximalOrderFun omF3);
        Expect.that ("F_3[t] maximalOrderFun isEichler", Q.isEichlerOrderFun omF3);
        Expect.that ("F_3[t] eichlerOrderFun(t) isEichler", Q.isEichlerOrderFun eichF3);
        Expect.that ("F_3[t] eichlerOrderFun(t) not maximal", not (Q.isMaximalOrderFun eichF3));
        Expect.that ("F_3[t] eichlerOrderFun(t) level = t",
          PolyCtx.degree (PolyCtx.sub (#ring (#field ff3Ctx)) (Q.orderLevelFun eichF3, pT_3)) < 0);
        Expect.that ("F_3[t] pMaximalOrderFun(eich, t) isMaximal",
          Q.isMaximalOrderFun (Q.pMaximalOrderFun (eichF3, pT_3)))
      )

      (* 5b. Odd char: F_5(t) *)
      val ff5 = FiniteField.init (z 5, 1)
      val ff5Ctx = FiniteField.finiteFieldCtx ff5
      val f5 = RatFunField.createUniFiniteField (ff5Ctx, "t")
      val t5 = RatFunField.uniGen f5
      val o5 = RatFunField.uniOne f5
      val two5 = RatFunField.uniFromBase (f5, FiniteField.ofInt (ff5, z 2))
      val tp1_5 = RatFunField.uniAdd (f5, t5, o5)

      (* (2, t) over F_5(t): ramified at (t) and oo *)
      val b5Ram = Q.fromHilbertFunFF (f5, ff5Ctx, two5, t5)
      val omF5 = Q.maximalOrderFun b5Ram
      val () = (
        Expect.eq Int.toString ("(2, t)/F_5(t) ramified count = 2", 2,
          fn () => List.length (Q.ramifiedPlacesFun b5Ram));
        Expect.eq Int.toString ("(2, t)/F_5(t) at (t) = -1", ~1,
          fn () => Q.hilbertSymbolFun (b5Ram, Q.FiniteFunPlace (RatFunField.uniNumerator t5)));
        Expect.eq Int.toString ("(2, t)/F_5(t) at oo = -1", ~1,
          fn () => Q.hilbertSymbolFun (b5Ram, Q.InfFunPlace));
        Expect.that ("(2, t)/F_5[t] maximalOrderFun isMaximal", Q.isMaximalOrderFun omF5);
        (* Ideal arithmetic in F_5[t] *)
        let
          val g = Q.addFun (b5Ram, Q.oneFun b5Ram, Q.jGenFun b5Ram)
          val idl = Q.idealFromGensFun (omF5, [g])
          val cIdl = Q.conjugateIdealFun idl
          val prod = Q.idealMulFun (idl, cIdl)
        in
          Expect.that ("F_5[t] O_L(I) = omF5", Q.orderEqualFun (Q.leftOrderFun idl, omF5));
          Expect.that ("F_5[t] O_R(I) isMaximal", Q.isMaximalOrderFun (Q.rightOrderFun idl));
          Expect.that ("F_5[t] nrd(I * conj(I)) = nrd(I)^2",
            RatFunField.uniEqual (f5, Q.idealNormFun prod,
              RatFunField.uniMul (f5, Q.idealNormFun idl, Q.idealNormFun idl)))
        end
      )

      (* (t, t + 1) over F_5(t): globally split with non-square a, b! *)
      val b5Split = Q.fromHilbertFunFF (f5, ff5Ctx, t5, tp1_5)
      val () = (
        Expect.that ("(t, t+1)/F_5(t) isSplit", Q.isSplitFun b5Split);
        verifyMatrixIsoFun ("split (t, t+1)/F_5(t)", b5Split)
      )

      (* Higher degree: (t^2 + 2, t^3 + t + 1) over F_5(t): Hilbert reciprocity + maximal order *)
      val t5_2 = RatFunField.uniMul (f5, t5, t5)
      val t5_3 = RatFunField.uniMul (f5, t5_2, t5)
      val pA5 = RatFunField.uniAdd (f5, t5_2, two5)
      val pB5 = RatFunField.uniAdd (f5, RatFunField.uniAdd (f5, t5_3, t5), o5)
      val b5Hi = Q.fromHilbertFunFF (f5, ff5Ctx, pA5, pB5)
      val ram5Hi = Q.ramifiedPlacesFun b5Hi
      val om5Hi = Q.maximalOrderFun b5Hi
      val () = (
        Expect.that ("(t^2+2, t^3+t+1)/F_5(t) Hilbert reciprocity even", List.length ram5Hi mod 2 = 0);
        Expect.that ("(t^2+2, t^3+t+1)/F_5[t] maximalOrderFun isMaximal", Q.isMaximalOrderFun om5Hi)
      )

      (* 5c. Characteristic 2 Artin-Schreier over F_4(t)! *)
      val ff4 = FiniteField.init (z 2, 2)
      val ff4Ctx = FiniteField.finiteFieldCtx ff4
      val f4 = RatFunField.createUniFiniteField (ff4Ctx, "t")
      val alpha4 = FiniteField.gen ff4
      val alpha4Sq = FiniteField.mul (ff4, alpha4, alpha4)
      val alphaU = RatFunField.uniFromBase (f4, alpha4)
      val alphaSqU = RatFunField.uniFromBase (f4, alpha4Sq)
      val t4 = RatFunField.uniGen f4
      val o4 = RatFunField.uniOne f4
      val tp1_4 = RatFunField.uniAdd (f4, t4, o4)

      (* [alpha, t) over F_4(t): ramified at (t) and oo *)
      val b4 = Q.fromArtinSchreierFunFF (f4, ff4Ctx, alphaU, t4)
      val i4 = Q.iGenFun b4
      val j4 = Q.jGenFun b4
      val k4 = Q.kGenFun b4
      val x4 = Q.fromCoordsFun (o4, t4, alphaU, tp1_4)
      val y4 = Q.fromCoordsFun (alphaU, o4, t4, o4)
      val w4 = Q.fromCoordsFun (t4, alphaU, o4, t4)
      val () = (
        Expect.that ("char-2 isArtinSchreierFun", Q.isArtinSchreierFun b4);
        Expect.that ("char-2 i^2 + i = alpha",
          Q.equalEltFun (b4, Q.addFun (b4, Q.sqrFun (b4, i4), i4), Q.fromBaseFun (b4, alphaU)));
        Expect.that ("char-2 j^2 = t",
          Q.equalEltFun (b4, Q.sqrFun (b4, j4), Q.fromBaseFun (b4, t4)));
        Expect.that ("char-2 j*i = (i + 1)*j",
          Q.equalEltFun (b4, Q.mulFun (b4, j4, i4), Q.mulFun (b4, Q.addFun (b4, i4, Q.oneFun b4), j4)));
        Expect.that ("char-2 assoc (x*y)*w = x*(y*w)",
          Q.equalEltFun (b4, Q.mulFun (b4, Q.mulFun (b4, x4, y4), w4),
                             Q.mulFun (b4, x4, Q.mulFun (b4, y4, w4))));
        Expect.that ("char-2 nrd(x*y) = nrd(x)*nrd(y)",
          RatFunField.uniEqual (f4, Q.normFun (b4, Q.mulFun (b4, x4, y4)),
            RatFunField.uniMul (f4, Q.normFun (b4, x4), Q.normFun (b4, y4))));
        Expect.that ("char-2 x * conj(x) = nrd(x)",
          Q.equalEltFun (b4, Q.mulFun (b4, x4, Q.conjugateFun (b4, x4)),
                             Q.fromBaseFun (b4, Q.normFun (b4, x4))));
        Expect.that ("char-2 trd(i) = 1", RatFunField.uniEqual (f4, Q.traceFun (b4, i4), o4));
        Expect.that ("char-2 trd(j) = 0", RatFunField.uniIsZero (f4, Q.traceFun (b4, j4)));
        Expect.eq Int.toString ("[alpha, t)/F_4(t) ramified count = 2", 2,
          fn () => List.length (Q.ramifiedPlacesFun b4));
        Expect.eq Int.toString ("[alpha, t)/F_4(t) at (t) = -1", ~1,
          fn () => Q.hilbertSymbolFun (b4, Q.FiniteFunPlace (RatFunField.uniNumerator t4)));
        Expect.eq Int.toString ("[alpha, t)/F_4(t) at oo = -1", ~1,
          fn () => Q.hilbertSymbolFun (b4, Q.InfFunPlace));
        Expect.that ("[alpha, t)/F_4(t) not split", not (Q.isSplitFun b4));
        Expect.that ("[alpha, t)/F_4(t) isMatrixRing = NONE", not (Option.isSome (Q.isMatrixRingFun b4)))
      )
      val omF4 = Q.maximalOrderFun b4
      val eichF4 = Q.eichlerOrderFun (omF4, RatFunField.uniNumerator tp1_4)
      val () = (
        Expect.that ("char-2 F_4[t] maximalOrderFun isMaximal", Q.isMaximalOrderFun omF4);
        Expect.that ("char-2 F_4[t] maximalOrderFun isEichler", Q.isEichlerOrderFun omF4);
        Expect.that ("char-2 F_4[t] eichlerOrderFun(t+1) isEichler", Q.isEichlerOrderFun eichF4);
        Expect.that ("char-2 F_4[t] eichlerOrderFun(t+1) not maximal", not (Q.isMaximalOrderFun eichF4));
        Expect.that ("char-2 F_4[t] pMaximalOrderFun restores maximality",
          Q.isMaximalOrderFun (Q.pMaximalOrderFun (eichF4, RatFunField.uniNumerator tp1_4)))
      )

      (* Wildly ramified char-2: [alpha^2 / (t^2 + t + alpha), t) over F_4(t): ramified at (t) and (t^2+t+alpha), split at oo *)
      val irred4 = RatFunField.uniAdd (f4, RatFunField.uniAdd (f4, RatFunField.uniMul (f4, t4, t4), t4), alphaU)
      val wildA = RatFunField.uniDivF (f4, alphaSqU, irred4)
      val b4Wild = Q.fromArtinSchreierFunFF (f4, ff4Ctx, wildA, t4)
      val om4Wild = Q.maximalOrderFun b4Wild
      val () = (
        Expect.eq Int.toString ("wild char-2 ramified count = 2", 2,
          fn () => List.length (Q.ramifiedPlacesFun b4Wild));
        Expect.eq Int.toString ("wild char-2 split at oo = +1", 1,
          fn () => Q.hilbertSymbolFun (b4Wild, Q.InfFunPlace));
        Expect.eq Int.toString ("wild char-2 ramified at (t) = -1", ~1,
          fn () => Q.hilbertSymbolFun (b4Wild, Q.FiniteFunPlace (RatFunField.uniNumerator t4)));
        Expect.eq Int.toString ("wild char-2 ramified at (t^2+t+alpha) = -1", ~1,
          fn () => Q.hilbertSymbolFun (b4Wild, Q.FiniteFunPlace (RatFunField.uniNumerator irred4)));
        Expect.that ("wild char-2 maximalOrderFun isMaximal", Q.isMaximalOrderFun om4Wild)
      )

      (* Split char-2 algebras: [1, t) and nontrivial [alpha, t^2 + t + alpha) over F_4(t) *)
      val b4Split1 = Q.fromArtinSchreierFunFF (f4, ff4Ctx, o4, t4)
      val b4Split2 = Q.fromArtinSchreierFunFF (f4, ff4Ctx, alphaU, irred4)
      val () = (
        Expect.that ("[1, t)/F_4(t) isSplit", Q.isSplitFun b4Split1);
        verifyMatrixIsoFun ("split [1, t)/F_4(t)", b4Split1);
        Expect.that ("[alpha, t^2+t+alpha)/F_4(t) isSplit", Q.isSplitFun b4Split2);
        verifyMatrixIsoFun ("split [alpha, t^2+t+alpha)/F_4(t)", b4Split2)
      )
    in
      ()
    end

  (* ---- 6. Error and domain guards ---- *)

  fun testErrorGuards () : unit =
    let
      val b2 = Q.fromDiscQ ([z 2], true)
      val om2 = Q.maximalOrderQ b2
      val b6 = Q.fromDiscQ ([z 2, z 3], false)
      val om6 = Q.maximalOrderQ b6
      val ff4 = FiniteField.init (z 2, 2)
      val ff4Ctx = FiniteField.finiteFieldCtx ff4
      val f4 = RatFunField.createUniFiniteField (ff4Ctx, "t")
      val ff3 = FiniteField.init (z 3, 1)
      val ff3Ctx = FiniteField.finiteFieldCtx ff3
      val f3 = RatFunField.createUniFiniteField (ff3Ctx, "t")
    in
      expectMathError ("fromHilbertQ a=0", MathError.Domain, fn () => Q.fromHilbertQ (R.zero, R.one));
      expectMathError ("fromHilbertQ b=0", MathError.Domain, fn () => Q.fromHilbertQ (R.one, R.zero));
      expectMathError ("fromDiscQ odd count", MathError.Domain, fn () => Q.fromDiscQ ([z 2], false));
      expectMathError ("fromDiscQ non-prime", MathError.NotPrime, fn () => Q.fromDiscQ ([z 4], true));
      expectMathError ("eichlerOrderQ level not coprime to D", MathError.Domain, fn () => Q.eichlerOrderQ (om2, z 2));
      expectMathError ("pMaximalOrderQ non-prime", MathError.NotPrime, fn () => Q.pMaximalOrderQ (om2, z 9));
      expectMathError ("pNeighborsQ p | disc", MathError.Domain, fn () => Q.pNeighborsQ (Q.idealFromOrderQ om2, z 2));
      expectMathError ("unitGroupQ on indefinite", MathError.Domain, fn () => Q.unitGroupQ om6);
      expectMathError ("eichlerMassQ on indefinite", MathError.Domain, fn () => Q.eichlerMassQ om6);
      expectMathError ("leftIdealClassesQ on indefinite", MathError.Domain, fn () => Q.leftIdealClassesQ om6);
      expectMathError ("fromHilbertFunFF in char 2", MathError.Domain,
        fn () => Q.fromHilbertFunFF (f4, ff4Ctx, RatFunField.uniOne f4, RatFunField.uniOne f4));
      expectMathError ("fromArtinSchreierFunFF in char 3", MathError.Domain,
        fn () => Q.fromArtinSchreierFunFF (f3, ff3Ctx, RatFunField.uniOne f3, RatFunField.uniOne f3));
      expectMathError ("fromArtinSchreierFunFF b=0", MathError.Domain,
        fn () => Q.fromArtinSchreierFunFF (f4, ff4Ctx, RatFunField.uniOne f4, RatFunField.uniZero f4))
    end

  val tests =
    Test.describe "math/csa/quat_alg"
      [Test.it "rational-algebras-and-splitting" testRationalAlgebrasAndSplitting,
       Test.it "rational-orders-and-ideals" testRationalOrdersAndIdeals,
       Test.it "definite-rational-classes-and-eichler-mass" testDefiniteRationalClassesAndMass,
       Test.it "number-field-quaternions-and-icosians" testNumberFieldQuaternions,
       Test.it "function-field-quaternions-odd-and-char2" testFunctionFieldQuaternions,
       Test.it "error-guards" testErrorGuards]
end

structure QuatAlgTestMain =
  Main (struct val name = "math/csa/quat_alg" val tests = QuatAlgTest.tests end)
val () = QuatAlgTestMain.main ()
