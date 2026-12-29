(* libraries: test/unit collections random math/float tensor *)
(* Black-box acceptance and mathematical identity tests for `Nufft`. *)
structure FftNufftNttTests =
struct
  structure E = FftError
  structure Nu = Nufft
  structure T = Tensor
  structure D = TensorDtype
  structure C = Complex

  val check = Expect.that

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun expectFftErr (label : string, expectedCode : E.error_code, f : unit -> 'a) : unit =
    Expect.raises (label,
      fn E.FftError {code, ...} => code = expectedCode | _ => false,
      f)

  fun deterministicReals (seed : Word64.word, lo : real, hi : real, n : int) : real list =
    let
      fun lp (i, rng, acc) =
        if i >= n then List.rev acc
        else
          let val (u, rng') = Random.real rng
          in lp (i + 1, rng', (lo + (hi - lo) * u) :: acc) end
    in
      lp (0, Random.fromSeed seed, [])
    end

  fun deterministicC128 (seed : Word64.word, n : int) : C.t list =
    let
      fun lp (i, rng, acc) =
        if i >= n then List.rev acc
        else
          let
            val (u1, rng1) = Random.real rng
            val (u2, rng2) = Random.real rng1
          in
            lp (i + 1, rng2, C.rect (2.0 * u1 - 1.0, 2.0 * u2 - 1.0) :: acc)
          end
    in
      lp (0, Random.fromSeed seed, [])
    end

  fun relL2ErrC128 (got : T.c128, refList : C.t list) : real =
    let
      val gotList = T.toList (T.contiguous got)
      fun lp ([], [], numSq, denSq) =
            if denSq <= 0.0 then Math.sqrt numSq
            else Math.sqrt (numSq / denSq)
        | lp (g :: gs, r :: rs, numSq, denSq) =
            let
              val d = C.absSq (C.sub (g, r))
              val m = C.absSq r
            in
              lp (gs, rs, numSq + d, denSq + m)
            end
        | lp _ = 1.0 / 0.0
    in
      lp (gotList, refList, 0.0, 0.0)
    end

  fun modeRange (n : int) : int list =
    let val kMin = ~(n div 2)
    in List.tabulate (n, fn idx => kMin + idx) end

  fun signVal (Nu.PosI) = 1.0
    | signVal (Nu.NegI) = ~1.0

  (* ---- 1. Direct NUDFT Reference Sums for 1D/2D/3D Types 1-3 ---- *)

  fun directNudft1d1 (sgn : real, x : real list, c : C.t list, n : int) : C.t list =
    let
      val xv = Vector.fromList x
      val cv = Vector.fromList c
      val m = Vector.length xv
    in
      List.map (fn k =>
        let
          val rk = Real.fromInt k
          fun lp (j, acc) =
            if j >= m then acc
            else
              let
                val ang = sgn * rk * Vector.sub (xv, j)
                val e = C.rect (Math.cos ang, Math.sin ang)
              in
                lp (j + 1, C.add (acc, C.mul (Vector.sub (cv, j), e)))
              end
        in
          lp (0, C.zero)
        end) (modeRange n)
    end

  fun directNudft1d2 (sgn : real, x : real list, f : C.t list, n : int) : C.t list =
    let
      val fv = Vector.fromList f
      val ks = Vector.fromList (modeRange n)
    in
      List.map (fn xj =>
        let
          fun lp (idx, acc) =
            if idx >= n then acc
            else
              let
                val rk = Real.fromInt (Vector.sub (ks, idx))
                val ang = sgn * rk * xj
                val e = C.rect (Math.cos ang, Math.sin ang)
              in
                lp (idx + 1, C.add (acc, C.mul (Vector.sub (fv, idx), e)))
              end
        in
          lp (0, C.zero)
        end) x
    end

  fun directNudft1d3 (sgn : real, x : real list, c : C.t list, s : real list) : C.t list =
    let
      val xv = Vector.fromList x
      val cv = Vector.fromList c
      val m = Vector.length xv
    in
      List.map (fn sm =>
        let
          fun lp (j, acc) =
            if j >= m then acc
            else
              let
                val ang = sgn * sm * Vector.sub (xv, j)
                val e = C.rect (Math.cos ang, Math.sin ang)
              in
                lp (j + 1, C.add (acc, C.mul (Vector.sub (cv, j), e)))
              end
        in
          lp (0, C.zero)
        end) s
    end

  fun directNudft2d1 (sgn : real, x : real list, y : real list, c : C.t list, nx : int, ny : int) : C.t list =
    let
      val xv = Vector.fromList x
      val yv = Vector.fromList y
      val cv = Vector.fromList c
      val m = Vector.length xv
      val kxs = modeRange nx
      val kys = modeRange ny
    in
      List.concat (List.map (fn kx =>
        List.map (fn ky =>
          let
            val rkx = Real.fromInt kx
            val rky = Real.fromInt ky
            fun lp (j, acc) =
              if j >= m then acc
              else
                let
                  val ang = sgn * (rkx * Vector.sub (xv, j) + rky * Vector.sub (yv, j))
                  val e = C.rect (Math.cos ang, Math.sin ang)
                in
                  lp (j + 1, C.add (acc, C.mul (Vector.sub (cv, j), e)))
                end
          in
            lp (0, C.zero)
          end) kys) kxs)
    end

  fun directNudft2d2 (sgn : real, x : real list, y : real list, f : C.t list, nx : int, ny : int) : C.t list =
    let
      val fv = Vector.fromList f
      val kxs = Vector.fromList (modeRange nx)
      val kys = Vector.fromList (modeRange ny)
    in
      ListPair.map (fn (xj, yj) =>
        let
          fun lpX (ix, acc) =
            if ix >= nx then acc
            else
              let
                val rkx = Real.fromInt (Vector.sub (kxs, ix))
                fun lpY (iy, accY) =
                  if iy >= ny then accY
                  else
                    let
                      val rky = Real.fromInt (Vector.sub (kys, iy))
                      val ang = sgn * (rkx * xj + rky * yj)
                      val e = C.rect (Math.cos ang, Math.sin ang)
                      val fk = Vector.sub (fv, ix * ny + iy)
                    in
                      lpY (iy + 1, C.add (accY, C.mul (fk, e)))
                    end
              in
                lpX (ix + 1, lpY (0, acc))
              end
        in
          lpX (0, C.zero)
        end) (x, y)
    end

  fun directNudft2d3 (sgn : real, x : real list, y : real list, c : C.t list, s : real list, t : real list) : C.t list =
    let
      val xv = Vector.fromList x
      val yv = Vector.fromList y
      val cv = Vector.fromList c
      val m = Vector.length xv
    in
      ListPair.map (fn (sm, tm) =>
        let
          fun lp (j, acc) =
            if j >= m then acc
            else
              let
                val ang = sgn * (sm * Vector.sub (xv, j) + tm * Vector.sub (yv, j))
                val e = C.rect (Math.cos ang, Math.sin ang)
              in
                lp (j + 1, C.add (acc, C.mul (Vector.sub (cv, j), e)))
              end
        in
          lp (0, C.zero)
        end) (s, t)
    end

  fun directNudft3d1 (sgn : real, x : real list, y : real list, z : real list, c : C.t list,
                      nx : int, ny : int, nz : int) : C.t list =
    let
      val xv = Vector.fromList x
      val yv = Vector.fromList y
      val zv = Vector.fromList z
      val cv = Vector.fromList c
      val m = Vector.length xv
      val kxs = modeRange nx
      val kys = modeRange ny
      val kzs = modeRange nz
    in
      List.concat (List.map (fn kx =>
        List.concat (List.map (fn ky =>
          List.map (fn kz =>
            let
              val rkx = Real.fromInt kx
              val rky = Real.fromInt ky
              val rkz = Real.fromInt kz
              fun lp (j, acc) =
                if j >= m then acc
                else
                  let
                    val ang = sgn * (rkx * Vector.sub (xv, j) + rky * Vector.sub (yv, j) + rkz * Vector.sub (zv, j))
                    val e = C.rect (Math.cos ang, Math.sin ang)
                  in
                    lp (j + 1, C.add (acc, C.mul (Vector.sub (cv, j), e)))
                  end
            in
              lp (0, C.zero)
            end) kzs) kys)) kxs)
    end

  fun directNudft3d2 (sgn : real, x : real list, y : real list, z : real list, f : C.t list,
                      nx : int, ny : int, nz : int) : C.t list =
    let
      val fv = Vector.fromList f
      val kxs = Vector.fromList (modeRange nx)
      val kys = Vector.fromList (modeRange ny)
      val kzs = Vector.fromList (modeRange nz)
      val m = List.length x
      val xv = Vector.fromList x
      val yv = Vector.fromList y
      val zv = Vector.fromList z
    in
      List.tabulate (m, fn j =>
        let
          val xj = Vector.sub (xv, j)
          val yj = Vector.sub (yv, j)
          val zj = Vector.sub (zv, j)
          fun lpX (ix, accX) =
            if ix >= nx then accX
            else
              let
                val rkx = Real.fromInt (Vector.sub (kxs, ix))
                fun lpY (iy, accY) =
                  if iy >= ny then accY
                  else
                    let
                      val rky = Real.fromInt (Vector.sub (kys, iy))
                      fun lpZ (iz, accZ) =
                        if iz >= nz then accZ
                        else
                          let
                            val rkz = Real.fromInt (Vector.sub (kzs, iz))
                            val ang = sgn * (rkx * xj + rky * yj + rkz * zj)
                            val e = C.rect (Math.cos ang, Math.sin ang)
                            val fk = Vector.sub (fv, (ix * ny + iy) * nz + iz)
                          in
                            lpZ (iz + 1, C.add (accZ, C.mul (fk, e)))
                          end
                    in
                      lpY (iy + 1, lpZ (0, accY))
                    end
              in
                lpX (ix + 1, lpY (0, accX))
              end
        in
          lpX (0, C.zero)
        end)
    end

  fun directNudft3d3 (sgn : real, x : real list, y : real list, z : real list, c : C.t list,
                      s : real list, t : real list, u : real list) : C.t list =
    let
      val xv = Vector.fromList x
      val yv = Vector.fromList y
      val zv = Vector.fromList z
      val cv = Vector.fromList c
      val sv = Vector.fromList s
      val tv = Vector.fromList t
      val uv = Vector.fromList u
      val mSrc = Vector.length xv
      val mTgt = Vector.length sv
    in
      List.tabulate (mTgt, fn k =>
        let
          val sk = Vector.sub (sv, k)
          val tk = Vector.sub (tv, k)
          val uk = Vector.sub (uv, k)
          fun lp (j, acc) =
            if j >= mSrc then acc
            else
              let
                val ang = sgn * (sk * Vector.sub (xv, j) + tk * Vector.sub (yv, j) + uk * Vector.sub (zv, j))
                val e = C.rect (Math.cos ang, Math.sin ang)
              in
                lp (j + 1, C.add (acc, C.mul (Vector.sub (cv, j), e)))
              end
        in
          lp (0, C.zero)
        end)
    end

  fun testNufft1d2d3d () =
    let
      val tols = [1.0e~3, 1.0e~6, 1.0e~10]
      val m1 = 23
      val n1 = 19
      val x1 = deterministicReals (0w101, ~Math.pi, Math.pi, m1)
      val c1 = deterministicC128 (0w102, m1)
      val f1 = deterministicC128 (0w103, n1)
      val s1 = deterministicReals (0w104, ~8.0, 8.0, 15)
      val tx1 = T.fromList D.f64 ([m1], x1)
      val tc1 = T.fromList D.c128 ([m1], c1)
      val tf1 = T.fromList D.c128 ([n1], f1)
      val ts1 = T.fromList D.f64 ([15], s1)

      val ok1d =
        List.all (fn tol =>
          List.all (fn sgn =>
            let
              val cfg : Nu.config = {tol = tol, sign = sgn, upsampFac = 2.0, limits = E.defaultLimits}
              val sv = signVal sgn
              val g1 = Nu.nufft1d1 cfg {x = tx1, c = tc1, n = n1}
              val r1 = directNudft1d1 (sv, x1, c1, n1)
              val g2 = Nu.nufft1d2 cfg {x = tx1, f = tf1}
              val r2 = directNudft1d2 (sv, x1, f1, n1)
              val g3 = Nu.nufft1d3 cfg {x = tx1, c = tc1, s = ts1}
              val r3 = directNudft1d3 (sv, x1, c1, s1)
              val slack = 10.0 * tol
            in
              relL2ErrC128 (g1, r1) < slack
              andalso relL2ErrC128 (g2, r2) < slack
              andalso relL2ErrC128 (g3, r3) < slack
            end) [Nu.PosI, Nu.NegI]) tols

      (* 2D Types 1-3 across tolerances *)
      val m2 = 17
      val nx2 = 9 and ny2 = 8
      val x2 = deterministicReals (0w201, ~Math.pi, Math.pi, m2)
      val y2 = deterministicReals (0w202, ~Math.pi, Math.pi, m2)
      val c2 = deterministicC128 (0w203, m2)
      val f2 = deterministicC128 (0w204, nx2 * ny2)
      val s2 = deterministicReals (0w205, ~5.0, 5.0, 11)
      val t2 = deterministicReals (0w206, ~4.0, 4.0, 11)
      val tx2 = T.fromList D.f64 ([m2], x2)
      val ty2 = T.fromList D.f64 ([m2], y2)
      val tc2 = T.fromList D.c128 ([m2], c2)
      val tf2 = T.fromList D.c128 ([nx2, ny2], f2)
      val ts2 = T.fromList D.f64 ([11], s2)
      val tt2 = T.fromList D.f64 ([11], t2)

      val ok2d =
        List.all (fn tol =>
          let
            val cfg : Nu.config = {tol = tol, sign = Nu.NegI, upsampFac = 2.0, limits = E.defaultLimits}
            val g1 = Nu.nufft2d1 cfg {x = tx2, y = ty2, c = tc2, nx = nx2, ny = ny2}
            val r1 = directNudft2d1 (~1.0, x2, y2, c2, nx2, ny2)
            val g2 = Nu.nufft2d2 cfg {x = tx2, y = ty2, f = tf2}
            val r2 = directNudft2d2 (~1.0, x2, y2, f2, nx2, ny2)
            val g3 = Nu.nufft2d3 cfg {x = tx2, y = ty2, c = tc2, s = ts2, t = tt2}
            val r3 = directNudft2d3 (~1.0, x2, y2, c2, s2, t2)
            val slack = 10.0 * tol
          in
            relL2ErrC128 (g1, r1) < slack
            andalso relL2ErrC128 (g2, r2) < slack
            andalso relL2ErrC128 (g3, r3) < slack
          end) tols

      (* 3D Types 1-3 at tol = 1e-6 & 1e-10 *)
      val m3 = 12
      val nx3 = 5 and ny3 = 6 and nz3 = 4
      val x3 = deterministicReals (0w301, ~Math.pi, Math.pi, m3)
      val y3 = deterministicReals (0w302, ~Math.pi, Math.pi, m3)
      val z3 = deterministicReals (0w303, ~Math.pi, Math.pi, m3)
      val c3 = deterministicC128 (0w304, m3)
      val f3 = deterministicC128 (0w305, nx3 * ny3 * nz3)
      val s3 = deterministicReals (0w306, ~3.0, 3.0, 7)
      val t3 = deterministicReals (0w307, ~3.0, 3.0, 7)
      val u3 = deterministicReals (0w308, ~3.0, 3.0, 7)
      val tx3 = T.fromList D.f64 ([m3], x3)
      val ty3 = T.fromList D.f64 ([m3], y3)
      val tz3 = T.fromList D.f64 ([m3], z3)
      val tc3 = T.fromList D.c128 ([m3], c3)
      val tf3 = T.fromList D.c128 ([nx3, ny3, nz3], f3)
      val ts3 = T.fromList D.f64 ([7], s3)
      val tt3 = T.fromList D.f64 ([7], t3)
      val tu3 = T.fromList D.f64 ([7], u3)

      val ok3d =
        List.all (fn tol =>
          let
            val cfg = Nu.configWithTol tol
            val g1 = Nu.nufft3d1 cfg {x = tx3, y = ty3, z = tz3, c = tc3, nx = nx3, ny = ny3, nz = nz3}
            val r1 = directNudft3d1 (1.0, x3, y3, z3, c3, nx3, ny3, nz3)
            val g2 = Nu.nufft3d2 cfg {x = tx3, y = ty3, z = tz3, f = tf3}
            val r2 = directNudft3d2 (1.0, x3, y3, z3, f3, nx3, ny3, nz3)
            val g3 = Nu.nufft3d3 cfg {x = tx3, y = ty3, z = tz3, c = tc3, s = ts3, t = tt3, u = tu3}
            val r3 = directNudft3d3 (1.0, x3, y3, z3, c3, s3, t3, u3)
            val slack = 10.0 * tol
          in
            relL2ErrC128 (g1, r1) < slack
            andalso relL2ErrC128 (g2, r2) < slack
            andalso relL2ErrC128 (g3, r3) < slack
          end) [1.0e~6, 1.0e~10]

      (* Reusable batched plans & Type 1 / Type 2 adjoint identity *)
      val pl1 = Nu.makePlan1d Nu.defaultConfig {x = tx1, n = n1}
      val c1Batch = T.stack {axis = 0} [tc1, T.conj tc1]
      val f1Batch = T.stack {axis = 0} [tf1, T.conj tf1]
      val p1Out = Nu.execPlan1d1 pl1 c1Batch
      val p2Out = Nu.execPlan1d2 pl1 f1Batch
      val pl2 = Nu.makePlan2d Nu.defaultConfig {x = tx2, y = ty2, nx = nx2, ny = ny2}
      val p2d1 = Nu.execPlan2d1 pl2 (T.stack {axis = 0} [tc2, tc2])
      val p2d2 = Nu.execPlan2d2 pl2 (T.stack {axis = 0} [tf2, tf2])
      val pl3 = Nu.makePlan3d Nu.defaultConfig {x = tx3, y = ty3, z = tz3, nx = nx3, ny = ny3, nz = nz3}
      val p3d1 = Nu.execPlan3d1 pl3 (T.stack {axis = 0} [tc3, tc3])
      val p3d2 = Nu.execPlan3d2 pl3 (T.stack {axis = 0} [tf3, tf3])

      val t1Pos = Nu.nufft1d1 {tol = 1.0e~10, sign = Nu.PosI, upsampFac = 2.0, limits = E.defaultLimits}
                    {x = tx1, c = tc1, n = n1}
      val t2Neg = Nu.nufft1d2 {tol = 1.0e~10, sign = Nu.NegI, upsampFac = 2.0, limits = E.defaultLimits}
                    {x = tx1, f = tf1}
      fun innerProd (a : T.c128, b : T.c128) : C.t =
        ListPair.foldl (fn (za, zb, acc) => C.add (acc, C.mul (za, C.conj zb)))
          C.zero (T.toList a, T.toList b)
      val lhsAdj = innerProd (t1Pos, tf1)
      val rhsAdj = innerProd (tc1, t2Neg)
    in
      check ("NUFFT 1D Types 1-3 vs NUDFT across tol=1e-3,1e-6,1e-10 & PosI/NegI", ok1d);
      check ("NUFFT 2D Types 1-3 vs NUDFT across tol=1e-3,1e-6,1e-10", ok2d);
      check ("NUFFT 3D Types 1-3 vs NUDFT across tol=1e-6,1e-10", ok3d);
      check ("NUFFT batched reusable plans 1D/2D/3D",
        T.shape p1Out = [2, n1] andalso T.shape p2Out = [2, m1]
        andalso T.shape p2d1 = [2, nx2, ny2] andalso T.shape p2d2 = [2, m2]
        andalso T.shape p3d1 = [2, nx3, ny3, nz3] andalso T.shape p3d2 = [2, m3]
        andalso T.allClose {rtol = 1.0e~11, atol = 1.0e~11, equalNan = false}
          (T.slice (p1Out, [T.Idx 0, T.All]), Nu.nufft1d1 Nu.defaultConfig {x = tx1, c = tc1, n = n1}));
      check ("NUFFT Type 1 / Type 2 adjoint identity", C.abs (C.sub (lhsAdj, rhsAdj)) < 1.0e~9);
      expectFftErr ("NUFFT NaN rejected", E.NonFiniteInput,
        fn () => Nu.makePlan1d Nu.defaultConfig {x = T.fromList D.f64 ([2], [0.0, 0.0 / 0.0]), n = 4});
      expectFftErr ("NUFFT tol < 1e-15 rejected with LimitExceeded", E.LimitExceeded,
        fn () => Nu.configWithTol 1.0e~20);
      expectFftErr ("NUFFT tol > 1e-1 rejected with InvalidArgument", E.InvalidArgument,
        fn () => Nu.configWithTol 0.5)
    end

  fun testAuditRegressions () =
    let
      (* 1. Low upsampFac (1.25 and 1.5) at tight tol = 1e-12 and 1e-13 *)
      val m = 21
      val n = 17
      val x = deterministicReals (0w9301, ~Math.pi, Math.pi, m)
      val c = deterministicC128 (0w9302, m)
      val tx = T.fromList D.f64 ([m], x)
      val tc = T.fromList D.c128 ([m], c)
      val ref1 = directNudft1d1 (1.0, x, c, n)
      val lowSigmaOk =
        List.all (fn sigma =>
          List.all (fn tol =>
            let
              val cfg : Nu.config = {tol = tol, sign = Nu.PosI, upsampFac = sigma, limits = E.defaultLimits}
              val got = Nu.nufft1d1 cfg {x = tx, c = tc, n = n}
            in
              relL2ErrC128 (got, ref1) < 10.0 * tol
            end) [1.0e~12, 1.0e~13]) [1.25, 1.5]

      (* 2. Large-magnitude coordinate wrapping via Real.rem *)
      val twoPi = 2.0 * Math.pi
      val bigShift = 1000000.0 * twoPi
      val xBig = List.map (fn v => v + bigShift) x
      val txBig = T.fromList D.f64 ([m], xBig)
      val gotBig = Nu.nufft1d1 (Nu.configWithTol 1.0e~11) {x = txBig, c = tc, n = n}
      val wrapBigOk = relL2ErrC128 (gotBig, ref1) < 1.0e~8

      (* 3. Type 3 extreme range: constant x with huge s, subnormal s, and huge x * s LimitExceeded *)
      val c2 = [C.rect (1.25, ~0.5), C.rect (~0.75, 2.0)]
      val tc2 = T.fromList D.c128 ([2], c2)
      val xConst = T.fromList D.f64 ([2], [0.0, 0.0])
      val sHuge = T.fromList D.f64 ([2], [~1.0e308, 1.0e308])
      val outConstHuge = Nu.nufft1d3 Nu.defaultConfig {x = xConst, c = tc2, s = sHuge}
      val cSum = C.add (List.nth (c2, 0), List.nth (c2, 1))
      val constHugeOk = relL2ErrC128 (outConstHuge, [cSum, cSum]) < 1.0e~8

      val xUnit = T.fromList D.f64 ([2], [~1.0, 1.0])
      val sSub = T.fromList D.f64 ([2], [0.0, 1.0e~320])
      val outSub = Nu.nufft1d3 Nu.defaultConfig {x = xUnit, c = tc2, s = sSub}
      val subOk = relL2ErrC128 (outSub, [cSum, cSum]) < 1.0e~8
    in
      check ("NUFFT upsampFac=1.25,1.5 meets tol=1e-12,1e-13", lowSigmaOk);
      check ("NUFFT large-angle Real.rem coordinate wrapping", wrapBigOk);
      check ("NUFFT Type 3 constant x with huge s=+/-1e308 avoids NaN/Domain", constHugeOk);
      check ("NUFFT Type 3 subnormal s avoids inf*0=NaN", subOk);
      expectFftErr ("NUFFT Type 3 huge x and huge s raises LimitExceeded", E.LimitExceeded,
        fn () => Nu.nufft1d3 Nu.defaultConfig {x = sHuge, c = tc2, s = sHuge})
    end

  val tests =
    Test.describe "fft/nufft-ntt"
      [Test.it "nufft-1d-2d-3d-types-1-2-3-and-plans" testNufft1d2d3d,
       Test.it "audit-regressions" testAuditRegressions]
end

structure FftNufftNttTestsMain =
  Main (struct val name = "fft/nufft-ntt" val tests = FftNufftNttTests.tests end)
val () = FftNufftNttTestsMain.main ()
