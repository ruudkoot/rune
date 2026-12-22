(* libraries: test/unit random rational tensor *)
(* Black-box acceptance & certificate tests for ExactLinAlg:
   Rational.t and custom GF(7) field LA (rref, rrefWithTransform, lu, det, inv,
   solve, solveAll, rank, nullspace, colspace, charPoly + Cayley-Hamilton),
   Bareiss exact integer det & solve, RowHnf & ColHnf with unimodular |det U|=1
   and canonical bounds, SNF with |det U|=|det V|=1 & divisibility chain,
   adversarial blowup matrices, intKernel, and saturate. *)
structure TensorExactLinalgTests =
struct
  structure E = TensorError
  structure D = TensorDtype
  structure T = Tensor
  structure B = Blas
  structure X = ExactLinAlg
  structure Q = Rational

  val check = Expect.that

  fun z (n : int) : IntInf.int = IntInf.fromInt n
  fun q (n : int, d : int) : Q.t = Q.make (z n, z d)

  fun expectErr (label, codeExpected, f) =
    Expect.raises (label, fn E.TensorError {code, ...} => code = codeExpected | _ => false, f)

  fun mkGf7 () : int D.dtype =
    let
      fun norm x = let val r = x mod 7 in if r < 0 then r + 7 else r end
      fun inv x =
        let
          val a = norm x
          fun find k = if k >= 7 then raise Div else if (a * k) mod 7 = 1 then k else find (k + 1)
        in
          find 1
        end
      val rops : int D.ring_ops = {
        zero = 0, one = 1,
        add = fn (a, b) => norm (a + b),
        sub = fn (a, b) => norm (a - b),
        mul = fn (a, b) => norm (a * b),
        neg = fn a => norm (~a),
        eq = fn (a, b) => norm a = norm b,
        toString = Int.toString
      }
    in
      D.field ("GF(7)", {
        ring = rops,
        div = fn (a, b) => norm (a * inv b),
        inv = inv,
        isZero = fn a => norm a = 0,
        abs = NONE
      })
    end

  fun matEq (eqFn : 'a * 'a -> bool) (a : 'a T.t, b : 'a T.t) : bool =
    T.shape a = T.shape b andalso ListPair.all eqFn (T.toList a, T.toList b)

  fun evalCharPolyMatrix (dt : 'a D.dtype, coeffs : 'a vector, a : 'a T.t) : 'a T.t =
    let
      val rops = valOf (D.ringOps dt)
      val n = T.dim (a, 0)
      val deg = Vector.length coeffs - 1
      val idN = T.identity dt n
      fun scaleMat (c, m) = T.map dt (fn x => #mul rops (c, x)) m
      fun addMat (x, y) = T.map2 dt (#add rops) (x, y)
      (* Horner's method: p(A) = c_0 I + A (c_1 I + A (...)) *)
      fun horner (k, acc) =
        if k < 0 then acc
        else
          let
            val ckI = scaleMat (Vector.sub (coeffs, k), idN)
          in
            if k = deg then horner (k - 1, ckI)
            else horner (k - 1, addMat (ckI, B.matmul (a, acc)))
          end
    in
      horner (deg, T.zeros dt [n, n])
    end

  fun testRationalAndGf7FieldOps () =
    let
      (* 3x4 rank-2 Rational matrix *)
      val aQ = T.fromList D.rational ([3, 4], [
        q (1, 1), q (2, 1), q (~1, 1), q (3, 1),
        q (2, 1), q (4, 1), q (1, 1), q (0, 1),
        q (3, 1), q (6, 1), q (0, 1), q (3, 1)
      ])
      val {rref = rrQ, transform = trQ, pivots = pivQ, rank = rkQ} = X.rrefWithTransform aQ
      val rrOnlyQ = X.rref aQ
      val nsQ = X.nullspace aQ
      val csQ = X.colspace aQ

      (* Underdetermined consistent and inconsistent solveAll *)
      val bConsQ = T.fromList D.rational ([3], [q (1, 1), q (2, 1), q (3, 1)])
      val bIncQ = T.fromList D.rational ([3], [q (1, 1), q (2, 1), q (4, 1)])
      val saCons = X.solveAll (aQ, bConsQ)
      val saInc = X.solveAll (aQ, bIncQ)

      (* Invertible 3x3 Rational matrix *)
      val mQ = T.fromList D.rational ([3, 3], [
        q (0, 1), q (1, 2), q (1, 3),
        q (2, 1), q (~1, 1), q (1, 1),
        q (1, 1), q (3, 1), q (~2, 1)
      ])
      val {perm = pQ, l = lQ, u = uQ, sign = sgnQ} = X.lu mQ
      val pmQ = T.take {axis = SOME 0} (mQ, T.fromVector D.i64 ([3], Vector.map Int64.fromInt pQ))
      val invQ = X.inv mQ
      val detQ = X.det mQ
      val b3Q = T.fromList D.rational ([3], [q (5, 6), q (1, 1), q (~1, 2)])
      val x3Q = X.solve (mQ, b3Q)
      val cpQ = X.charPoly mQ
      val pOfMQ = evalCharPolyMatrix (D.rational, cpQ, mQ)

      (* GF(7) custom field *)
      val gf7 = mkGf7 ()
      val mG = T.fromList gf7 ([3, 3], [
        1, 2, 3,
        0, 1, 4,
        5, 6, 0
      ])
      val {rref = rrG, transform = trG, pivots = pivG, rank = rkG} = X.rrefWithTransform mG
      val invG = X.inv mG
      val detG = X.det mG
      val bG = T.fromList gf7 ([3], [3, 2, 1])
      val xG = X.solve (mG, bG)
      val cpG = X.charPoly mG
      val pOfMG = evalCharPolyMatrix (gf7, cpG, mG)
      val singG = T.fromList gf7 ([2, 2], [1, 2, 3, 6])

      (* Cayley-Hamilton over IntInf *)
      val mZ = T.fromList D.intInf ([3, 3], List.map z [2, ~1, 3, 0, 4, 1, ~2, 5, 1])
      val cpZ = X.charPoly mZ
      val pOfMZ = evalCharPolyMatrix (D.intInf, cpZ, mZ)
    in
      check ("Rational rrefWithTransform E*A = R & pivots/rank",
        pivQ = [0, 2] andalso rkQ = 2 andalso X.rank aQ = 2
        andalso matEq op= (rrQ, #rref rrOnlyQ)
        andalso matEq op= (B.matmul (trQ, aQ), rrQ));
      check ("Rational nullspace & colspace dimensions and A*v = 0",
        List.length nsQ = 2 andalso List.length csQ = 2
        andalso List.all (fn v => matEq op= (B.mv (aQ, v), T.zeros D.rational [3])) nsQ);
      check ("Rational solveAll consistent & inconsistent",
        (case saCons of
           SOME {particular, nullBasis} =>
             matEq op= (B.mv (aQ, particular), bConsQ)
             andalso List.length nullBasis = 2
             andalso List.all (fn v => matEq op= (B.mv (aQ, v), T.zeros D.rational [3])) nullBasis
         | NONE => false)
        andalso not (Option.isSome saInc));
      check ("Rational lu / inv / det / solve",
        matEq op= (B.matmul (lQ, uQ), pmQ)
        andalso (sgnQ = 1 orelse sgnQ = ~1)
        andalso matEq op= (B.matmul (mQ, invQ), T.identity D.rational 3)
        andalso matEq op= (B.mv (mQ, x3Q), b3Q)
        andalso detQ <> Q.zero);
      check ("Cayley-Hamilton p(A) = 0 over Rational, GF(7), and IntInf",
        matEq op= (pOfMQ, T.zeros D.rational [3, 3])
        andalso matEq op= (pOfMG, T.zeros gf7 [3, 3])
        andalso matEq op= (pOfMZ, T.zeros D.intInf [3, 3]));
      check ("GF(7) rref / inv / det / solve",
        rkG = 3 andalso pivG = [0, 1, 2]
        andalso matEq op= (B.matmul (trG, mG), rrG)
        andalso matEq op= (B.matmul (mG, invG), T.identity gf7 3)
        andalso matEq op= (B.mv (mG, xG), bG)
        andalso detG <> 0);
      expectErr ("Rational inv singular raises SingularMatrix", E.SingularMatrix,
        fn () => X.inv (T.fromList D.rational ([2, 2], [Q.one, q (2, 1), q (2, 1), q (4, 1)])));
      expectErr ("GF(7) inv singular raises SingularMatrix", E.SingularMatrix,
        fn () => X.inv singG)
    end

  fun testBareissAndNormalForms () =
    let
      (* Bareiss exact integer det & solve *)
      val mZ = T.fromList D.intInf ([3, 3], List.map z [
        3, ~2, 5,
        1, 4, ~1,
        2, 1, 7
      ])
      val dZ = X.bareissDet mZ
      val bZ = T.fromList D.intInf ([3, 2], List.map z [1, 0, 2, ~1, 3, 4])
      val {numer, denom} = X.bareissSolve (mZ, bZ)
      val lhs = B.matmul (mZ, numer)
      val rhs = T.map D.intInf (fn x => IntInf.* (denom, x)) bZ
      val singZ = T.fromList D.intInf ([2, 2], List.map z [2, 4, 3, 6])

      (* Verify canonical RowHnf certificate *)
      fun verifyRowHnf (label, a : T.z_t) =
        let
          val m = T.dim (a, 0)
          val n = T.dim (a, 1)
          val hOnly = X.hnf X.RowHnf a
          val {h, u, rank = rk} = X.hnfWithTransform X.RowHnf a
          val detU = X.bareissDet u
          val ua = B.matmul (u, a)
          fun findPivot col j =
            if j >= n then NONE
            else if T.get (h, [col, j]) <> z 0 then SOME j
            else findPivot col (j + 1)
          val pivs = List.tabulate (rk, fn i => findPivot i 0)
          val zeroBottom =
            List.all (fn i => List.all (fn j => T.get (h, [i, j]) = z 0) (List.tabulate (n, fn x => x)))
              (List.tabulate (m - rk, fn k => rk + k))
          fun pivInc (_, []) = true
            | pivInc (prev, SOME j :: rest) =
                j > prev andalso pivInc (j, rest)
            | pivInc (_, NONE :: _) = false
          val boundsOk =
            ListPair.all (fn (i, pOpt) =>
              case pOpt of
                NONE => false
              | SOME j =>
                  let val piv = T.get (h, [i, j])
                  in
                    IntInf.> (piv, z 0)
                    andalso List.all (fn k =>
                      let val v = T.get (h, [k, j])
                      in IntInf.>= (v, z 0) andalso IntInf.< (v, piv) end)
                      (List.tabulate (i, fn x => x))
                  end) (List.tabulate (rk, fn x => x), pivs)
        in
          check (label ^ " RowHnf certificate (U*A=H, |det U|=1, canonical bounds)",
            matEq op= (h, hOnly)
            andalso matEq op= (ua, h)
            andalso (detU = z 1 orelse detU = z ~1)
            andalso zeroBottom andalso pivInc (~1, pivs) andalso boundsOk)
        end

      (* Verify canonical ColHnf (PARI/GP mathnf convention):
         First n - rk cols zero, trailing rk cols have strictly increasing bottommost pivot rows
         i_j with H[i_j, j] > 0 and 0 <= H[i_j, k] < H[i_j, j] for k > j. *)
      fun verifyColHnf (label, a : T.z_t) =
        let
          val m = T.dim (a, 0)
          val n = T.dim (a, 1)
          val hOnly = X.hnf X.ColHnf a
          val {h, u, rank = rk} = X.hnfWithTransform X.ColHnf a
          val detU = X.bareissDet u
          val au = B.matmul (a, u)
          val startCol = n - rk
          val zeroLeft =
            List.all (fn j => List.all (fn i => T.get (h, [i, j]) = z 0) (List.tabulate (m, fn x => x)))
              (List.tabulate (startCol, fn x => x))
          fun bottomPivot (j, i) =
            if i < 0 then NONE
            else if T.get (h, [i, j]) <> z 0 then SOME i
            else bottomPivot (j, i - 1)
          val pivs = List.tabulate (rk, fn off => bottomPivot (startCol + off, m - 1))
          fun pivInc (_, []) = true
            | pivInc (prev, SOME i :: rest) = i > prev andalso pivInc (i, rest)
            | pivInc (_, NONE :: _) = false
          val boundsOk =
            ListPair.all (fn (off, pOpt) =>
              let val j = startCol + off
              in
                case pOpt of
                  NONE => false
                | SOME i =>
                    let val piv = T.get (h, [i, j])
                    in
                      IntInf.> (piv, z 0)
                      andalso List.all (fn k =>
                        let val v = T.get (h, [i, k])
                        in IntInf.>= (v, z 0) andalso IntInf.< (v, piv) end)
                        (List.tabulate (n - j - 1, fn x => j + 1 + x))
                    end
              end) (List.tabulate (rk, fn x => x), pivs)
        in
          check (label ^ " ColHnf certificate (A*U=H, |det U|=1, PARI/GP mathnf canonical)",
            matEq op= (h, hOnly)
            andalso matEq op= (au, h)
            andalso (detU = z 1 orelse detU = z ~1)
            andalso zeroLeft andalso pivInc (~1, pivs) andalso boundsOk)
        end

      (* Verify SNF certificate: U*A*V = S, |det U|=|det V|=1, diagonal positive & divides next *)
      fun verifySnf (label, a : T.z_t) =
        let
          val m = T.dim (a, 0)
          val n = T.dim (a, 1)
          val {s = sOnly, invariantFactors = invOnly} = X.snf a
          val {s, u, v, invariantFactors = invs} = X.snfWithTransforms a
          val detU = X.bareissDet u
          val detV = X.bareissDet v
          val uav = B.matmul (B.matmul (u, a), v)
          val rk = List.length invs
          val offDiagZero =
            List.all (fn i =>
              List.all (fn j => i = j orelse T.get (s, [i, j]) = z 0) (List.tabulate (n, fn x => x)))
              (List.tabulate (m, fn x => x))
          val diagOk =
            List.all (fn idx =>
              let val expected = if idx < rk then List.nth (invs, idx) else z 0
              in T.get (s, [idx, idx]) = expected end) (List.tabulate (Int.min (m, n), fn x => x))
          fun chain [] = true
            | chain [d] = IntInf.> (d, z 0)
            | chain (d1 :: d2 :: rest) =
                IntInf.> (d1, z 0) andalso IntInf.mod (d2, d1) = z 0 andalso chain (d2 :: rest)
        in
          check (label ^ " SNF certificate (U*A*V=S, |det U|=|det V|=1, d_i | d_{i+1})",
            matEq op= (s, sOnly) andalso invs = invOnly
            andalso matEq op= (uav, s)
            andalso (detU = z 1 orelse detU = z ~1)
            andalso (detV = z 1 orelse detV = z ~1)
            andalso offDiagZero andalso diagOk andalso chain invs)
        end

      (* Test matrices:
         1. Classic textbook matrix *)
      val aClassic = T.fromList D.intInf ([3, 4], List.map z [
        2, 4, 4, 2,
        ~4, ~8, 4, ~4,
        6, 12, 0, 18
      ])
      (* 2. Rank-deficient rectangular 4x6 matrix *)
      val aRect = T.fromList D.intInf ([4, 6], List.map z [
        1, 2, 3, 4, 5, 6,
        2, 4, 6, 8, 10, 12,
        0, 3, ~6, 9, ~12, 15,
        1, 5, ~3, 13, ~7, 21
      ])
      (* 3. Adversarial matrix that blows up naive HNF/SNF intermediate coefficients *)
      val aAdv = T.fromList D.intInf ([4, 4], List.map z [
        101, 203, 307, 409,
        503, 607, 709, 811,
        907, 1009, 1103, 1201,
        1301, 1409, 1511, 1601
      ])
      (* 4. Zero matrix *)
      val aZero = T.zeros D.intInf [3, 4]

      (* intKernel and saturate *)
      val kerRect = X.intKernel aRect
      val satSrc = T.fromList D.intInf ([2, 3], List.map z [
        6, 12, 18,
        0, 10, 20
      ])
      val sat1 = X.saturate satSrc
      val sat2 = X.saturate sat1
      val {invariantFactors = satSnf, ...} = X.snf sat1
    in
      check ("bareissDet and bareissSolve A*numer = denom*b",
        dZ = z 70
        andalso IntInf.> (denom, z 0)
        andalso matEq op= (lhs, rhs));
      expectErr ("bareissSolve singular raises SingularMatrix", E.SingularMatrix,
        fn () => X.bareissSolve (singZ, T.ones D.intInf [2]));
      verifyRowHnf ("classic 3x4", aClassic);
      verifyRowHnf ("rect 4x6", aRect);
      verifyRowHnf ("adversarial 4x4", aAdv);
      verifyRowHnf ("zero 3x4", aZero);
      verifyColHnf ("classic 3x4", aClassic);
      verifyColHnf ("rect 4x6", aRect);
      verifyColHnf ("adversarial 4x4", aAdv);
      verifyColHnf ("zero 3x4", aZero);
      verifySnf ("classic 3x4", aClassic);
      verifySnf ("rect 4x6", aRect);
      verifySnf ("adversarial 4x4", aAdv);
      verifySnf ("zero 3x4", aZero);
      check ("intKernel dimension and A*v = 0",
        List.length kerRect = 4
        andalso List.all (fn v => matEq op= (B.mv (aRect, v), T.zeros D.intInf [4])) kerRect);
      check ("saturate idempotence and primitive Z-lattice (SNF all 1s)",
        T.shape sat1 = [2, 3]
        andalso matEq op= (sat1, sat2)
        andalso satSnf = [z 1, z 1])
    end

  val tests =
    Test.describe "tensor/exact_linalg"
      [Test.it "rational-and-gf7-field-ops" testRationalAndGf7FieldOps,
       Test.it "bareiss-hnf-snf-kernel-saturate" testBareissAndNormalForms]
end

structure TensorExactLinalgTestsMain =
  Main (struct val name = "tensor/exact_linalg" val tests = TensorExactLinalgTests.tests end)
val () = TensorExactLinalgTestsMain.main ()
