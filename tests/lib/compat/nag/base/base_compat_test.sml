(* libraries: test/unit collections random math/algebra math/float calendar compat/nag/base *)
(* End-to-end acceptance suite exercising all six NAG Mark 31.1 base utility
   compatibility facades in `lib/compat/nag/base`:
     1. NagA02 (Chapter A02: complex arithmetic + expm1/log1p/hypot)
     2. NagM01 (Chapter M01: sort, rank, reorder, bsearch, permutations)
     3. NagX01 (Chapter X01: mathematical constants pi and Euler-Mascheroni)
     4. NagX02 (Chapter X02: IEEE-754 machine constants & ULP)
     5. NagX03 (Chapter X03: compensated & exact real/complex inner products)
     6. NagX05 (Chapter X05: UTC date/time, ISO formatting, CPU timer)

   Pure SML '97; zero mutable refs, strictly ASCII, 16 MiB fixed-heap safe. *)
structure NagBaseCompatTest =
struct
  val check = Expect.that

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun relApprox (tol : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b
    andalso Real.abs (a - b) <= tol * Real.max (1.0, Real.max (Real.abs a, Real.abs b))

  fun cApprox (eps : real, z : Complex.t, w : Complex.t) : bool =
    approx (eps, #re z, #re w) andalso approx (eps, #im z, #im w)

  fun realVecEq (a : real vector, b : real vector) : bool =
    Vector.length a = Vector.length b andalso
    let
      val n = Vector.length a
      fun go i =
        if i >= n then true
        else Real.== (Vector.sub (a, i), Vector.sub (b, i)) andalso go (i + 1)
    in
      go 0
    end

  fun raisesDomain (f : unit -> 'a) : bool =
    (ignore (f ()); false) handle Domain => true | _ => false

  fun raisesMathError (f : unit -> 'a) : bool =
    (ignore (f ()); false) handle MathError.Error _ => true | _ => false

  fun raisesCalError (f : unit -> 'a) : bool =
    (ignore (f ()); false) handle CivilDate.CalendarError _ => true | _ => false

  (* ---- 1. NagA02 (Chapter A02) ---- *)

  fun testNagA02 () : unit =
    let
      val z1 : NagA02.complex = {re = 3.0, im = 4.0}
      val s1 = NagA02.a02aa z1
      val s1Alias = NagA02.nag_complex_sqrt z1
      val () = check ("a02aa(3+4i) = 2+i", cApprox (1e~15, s1, {re = 2.0, im = 1.0}))
      val () = check ("nag_complex_sqrt matches a02aa", cApprox (0.0, s1, s1Alias))

      val sNeg = NagA02.a02aa {re = ~4.0, im = 0.0}
      val () = check ("a02aa(-4) = 2i", cApprox (1e~15, sNeg, {re = 0.0, im = 2.0}))

      val sHuge = NagA02.a02aa {re = 3.0e250, im = 4.0e250}
      val () = check ("a02aa(3e250+4e250i) overflow-safe",
        relApprox (1e~14, #re sHuge, 2.0e125) andalso relApprox (1e~14, #im sHuge, 1.0e125))

      val a1 = NagA02.a02ab z1
      val a1Alias = NagA02.nag_complex_abs z1
      val () = check ("a02ab(3+4i) = 5", approx (1e~15, a1, 5.0))
      val () = check ("nag_complex_abs matches a02ab", Real.== (a1, a1Alias))
      val () = check ("a02ab(3e200+4e200i) overflow-safe",
        relApprox (1e~14, NagA02.a02ab {re = 3.0e200, im = 4.0e200}, 5.0e200))
      val () = check ("a02ab(3e~200+4e~200i) underflow-safe",
        relApprox (1e~14, NagA02.a02ab {re = 3.0e~200, im = 4.0e~200}, 5.0e~200))

      val q1 = NagA02.a02ac ({re = 1.0, im = 2.0}, {re = 3.0, im = ~4.0})
      val q1Alias = NagA02.nag_complex_divide ({re = 1.0, im = 2.0}, {re = 3.0, im = ~4.0})
      val () = check ("a02ac((1+2i)/(3-4i)) = -0.2+0.4i",
        cApprox (1e~15, q1, {re = ~0.2, im = 0.4}))
      val () = check ("nag_complex_divide matches a02ac", cApprox (0.0, q1, q1Alias))
      val qScaled = NagA02.a02ac ({re = 1.0e250, im = 2.0e250}, {re = 3.0e250, im = ~4.0e250})
      val () = check ("a02ac scaled 1e250 overflow-safe",
        cApprox (1e~14, qScaled, {re = ~0.2, im = 0.4}))

      val tiny : NagA02.complex = {re = 1.0e~12, im = ~2.0e~12}
      val em1 = NagA02.nag_complex_expm1 tiny
      val () = check ("nag_complex_expm1 small arg avoids cancellation",
        relApprox (1e~11, #re em1, 1.0e~12) andalso relApprox (1e~11, #im em1, ~2.0e~12))
      val lp1 = NagA02.nag_complex_log1p em1
      val () = check ("nag_complex_log1p(expm1(z)) roundtrip",
        relApprox (1e~12, #re lp1, #re tiny) andalso relApprox (1e~12, #im lp1, #im tiny))

      val h1 = NagA02.nag_complex_hypot ({re = 3.0, im = 4.0}, {re = 0.0, im = 12.0})
      val hBig = NagA02.nag_complex_hypot ({re = 3.0e200, im = 4.0e200}, {re = 0.0, im = 12.0e200})
      val () = check ("nag_complex_hypot(3+4i, 12i) = 13", approx (1e~14, h1, 13.0))
      val () = check ("nag_complex_hypot overflow-safe", relApprox (1e~14, hBig, 13.0e200))
    in
      ()
    end

  (* ---- 2. NagM01 (Chapter M01) ---- *)

  fun testNagM01 () : unit =
    let
      val nan = 0.0 / 0.0
      val rv = Vector.fromList [3.5, ~1.0, 2.0, 2.0, 0.0]
      val rvAsc = NagM01.m01ca NagM01.Ascending rv
      val rvDesc = NagM01.nag_real_sort NagM01.Descending rv
      val () = check ("m01ca Ascending",
        realVecEq (rvAsc, Vector.fromList [~1.0, 0.0, 2.0, 2.0, 3.5]))
      val () = check ("nag_real_sort Descending",
        realVecEq (rvDesc, Vector.fromList [3.5, 2.0, 2.0, 0.0, ~1.0]))
      val () = check ("m01ca NaN raises Domain",
        raisesDomain (fn () => NagM01.m01ca NagM01.Ascending (Vector.fromList [1.0, nan])))

      val iv = Vector.fromList [7, ~3, 4, ~3, 0]
      val ivAsc = NagM01.m01cb NagM01.Ascending iv
      val ivDesc = NagM01.nag_int_sort NagM01.Descending iv
      val () = check ("m01cb Ascending", ivAsc = Vector.fromList [~3, ~3, 0, 4, 7])
      val () = check ("nag_int_sort Descending", ivDesc = Vector.fromList [7, 4, 0, ~3, ~3])

      val rPermAsc = NagM01.m01da NagM01.Ascending rv
      val rPermAscAlias = NagM01.nag_real_rank NagM01.Ascending rv
      val rPermDesc = NagM01.m01da NagM01.Descending rv
      val () = check ("m01da Ascending stable order", rPermAsc = Vector.fromList [1, 4, 2, 3, 0])
      val () = check ("nag_real_rank matches m01da", rPermAsc = rPermAscAlias)
      val () = check ("m01da Descending stable order", rPermDesc = Vector.fromList [0, 2, 3, 4, 1])
      val () = check ("m01ea(m01da v, v) = m01ca v",
        realVecEq (NagM01.m01ea (rPermAsc, rv), rvAsc))
      val () = check ("m01da NaN raises Domain",
        raisesDomain (fn () => NagM01.m01da NagM01.Descending (Vector.fromList [nan, 1.0])))

      val iPermAsc = NagM01.m01db NagM01.Ascending iv
      val iPermAscAlias = NagM01.nag_int_rank NagM01.Ascending iv
      val () = check ("m01db Ascending stable order", iPermAsc = Vector.fromList [1, 3, 4, 2, 0])
      val () = check ("nag_int_rank matches m01db", iPermAsc = iPermAscAlias)
      val () = check ("m01eb(m01db v, v) = m01cb v",
        NagM01.m01eb (iPermAsc, iv) = ivAsc)
      val () = check ("nag_reorder_int_vector matches m01eb",
        NagM01.nag_reorder_int_vector (iPermAsc, iv) = ivAsc)

      val sv = Vector.fromList ["pear", "apple", "fig", "apple"]
      val sPerm = NagM01.m01dc NagM01.Ascending sv
      val sPermAlias = NagM01.nag_string_rank NagM01.Ascending sv
      val () = check ("m01dc Ascending stable", sPerm = Vector.fromList [1, 3, 2, 0])
      val () = check ("nag_string_rank matches m01dc", sPerm = sPermAlias)
      val () = check ("nag_reorder_vector on strings",
        NagM01.nag_reorder_vector (sPerm, sv) = Vector.fromList ["apple", "apple", "fig", "pear"])

      (* Tie-aware real ranking *)
      val tiesV = Vector.fromList [10.0, 20.0, 20.0, 30.0, 10.0]
      val () = check ("nag_real_ranks Average",
        realVecEq (NagM01.nag_real_ranks Rank.Average tiesV,
                   Vector.fromList [1.5, 3.5, 3.5, 5.0, 1.5]))
      val () = check ("nag_real_ranks Min",
        realVecEq (NagM01.nag_real_ranks Rank.Min tiesV,
                   Vector.fromList [1.0, 3.0, 3.0, 5.0, 1.0]))
      val () = check ("nag_real_ranks Max",
        realVecEq (NagM01.nag_real_ranks Rank.Max tiesV,
                   Vector.fromList [2.0, 4.0, 4.0, 5.0, 2.0]))
      val () = check ("nag_real_ranks Dense",
        realVecEq (NagM01.nag_real_ranks Rank.Dense tiesV,
                   Vector.fromList [1.0, 2.0, 2.0, 3.0, 1.0]))
      val () = check ("nag_real_ranks Ordinal",
        realVecEq (NagM01.nag_real_ranks Rank.Ordinal tiesV,
                   Vector.fromList [1.0, 3.0, 4.0, 5.0, 2.0]))
      val () = check ("nag_rank_by on ints",
        realVecEq (NagM01.nag_rank_by Rank.Average Int.compare (Vector.fromList [5, 1, 5]),
                   Vector.fromList [2.5, 1.0, 2.5]))

      (* Binary search *)
      val sortedR = Vector.fromList [~2.5, 0.0, 1.25, 4.0, 9.0]
      val () = check ("m01nb hit", NagM01.m01nb (sortedR, 1.25) = SOME 2)
      val () = check ("nag_real_bsearch miss", NagM01.nag_real_bsearch (sortedR, 3.0) = NONE)
      val () = check ("nag_real_lower_bound", NagM01.nag_real_lower_bound (sortedR, 3.0) = 3)
      val () = check ("m01nb NaN key raises Domain",
        raisesDomain (fn () => NagM01.m01nb (sortedR, nan)))

      val sortedS = Vector.fromList ["alpha", "beta", "gamma", "zeta"]
      val () = check ("m01nc hit", NagM01.m01nc (sortedS, "gamma") = SOME 2)
      val () = check ("nag_string_bsearch miss", NagM01.nag_string_bsearch (sortedS, "delta") = NONE)

      (* Permutation validation and inversion *)
      val p = Vector.fromList [2, 0, 3, 1]
      val () = check ("m01zb valid", NagM01.m01zb p)
      val () = check ("nag_check_perm valid empty", NagM01.nag_check_perm (Vector.fromList []))
      val () = check ("m01zb invalid duplicate", not (NagM01.m01zb (Vector.fromList [0, 1, 1])))
      val () = check ("nag_check_perm invalid range", not (NagM01.nag_check_perm (Vector.fromList [0, 2])))
      val pInv = NagM01.m01za p
      val pInvAlias = NagM01.nag_invert_perm p
      val () = check ("m01za inverse values", pInv = Vector.fromList [1, 3, 0, 2])
      val () = check ("nag_invert_perm matches m01za", pInv = pInvAlias)
      val () = check ("m01ea(pInv, m01ea(p, v)) = v",
        NagM01.m01ea (pInv, NagM01.m01ea (p, Vector.fromList [10, 20, 30, 40]))
        = Vector.fromList [10, 20, 30, 40])
      val () = check ("m01za invalid perm raises Domain",
        raisesDomain (fn () => NagM01.m01za (Vector.fromList [0, 0])))
      val () = check ("m01ea length mismatch raises Domain",
        raisesDomain (fn () => NagM01.m01ea (p, Vector.fromList [1, 2])))
    in
      ()
    end

  (* ---- 3. NagX01 (Chapter X01) ---- *)

  fun testNagX01 () : unit =
    let
      val () = check ("x01aa = FloatConst.pi", Real.== (NagX01.x01aa, FloatConst.pi))
      val () = check ("nag_pi = x01aa", Real.== (NagX01.nag_pi, NagX01.x01aa))
      val () = check ("x01aa = Math.pi", Real.== (NagX01.x01aa, Math.pi))
      val () = check ("x01ab = FloatConst.eulerGamma", Real.== (NagX01.x01ab, FloatConst.eulerGamma))
      val () = check ("nag_euler = x01ab", Real.== (NagX01.nag_euler, NagX01.x01ab))
      val () = check ("x01ab ~ 0.5772156649015329", approx (1e~15, NagX01.x01ab, 0.5772156649015329))
    in
      ()
    end

  (* ---- 4. NagX02 (Chapter X02) ---- *)

  fun testNagX02 () : unit =
    let
      val () = check ("x02aj = FloatConst.unitRoundoff", Real.== (NagX02.x02aj, FloatConst.unitRoundoff))
      val () = check ("nag_machine_precision = x02aj", Real.== (NagX02.nag_machine_precision, NagX02.x02aj))
      val () = check ("x02aj = 0.5 * nag_machine_eps", Real.== (NagX02.x02aj, 0.5 * NagX02.nag_machine_eps))
      val () = check ("1 + x02aj = 1 and 1 + eps > 1",
        Real.== (1.0 + NagX02.x02aj, 1.0) andalso (1.0 + NagX02.nag_machine_eps > 1.0))

      val () = check ("x02ak = FloatConst.minNormalPos", Real.== (NagX02.x02ak, FloatConst.minNormalPos))
      val () = check ("nag_real_smallest_positive = x02ak", Real.== (NagX02.nag_real_smallest_positive, NagX02.x02ak))
      val () = check ("x02al = FloatConst.maxFinite", Real.== (NagX02.x02al, FloatConst.maxFinite))
      val () = check ("nag_real_largest_number = x02al", Real.== (NagX02.nag_real_largest_number, NagX02.x02al))
      val () = check ("x02am = FloatConst.safeMin", Real.== (NagX02.x02am, FloatConst.safeMin))
      val () = check ("nag_real_safe_small_number = x02am", Real.== (NagX02.nag_real_safe_small_number, NagX02.x02am))
      val () = check ("1 / x02am is finite", Real.isFinite (1.0 / NagX02.x02am))

      val () = check ("x02be = 15", NagX02.x02be = 15 andalso NagX02.nag_machine_decimal_digits = 15)
      val () = check ("x02bh = 2", NagX02.x02bh = 2 andalso NagX02.nag_machine_radix = 2)
      val () = check ("x02bj = 53", NagX02.x02bj = 53 andalso NagX02.nag_machine_digits = 53)
      val () = check ("x02bk = ~1021", NagX02.x02bk = ~1021 andalso NagX02.nag_real_min_exp = ~1021)
      val () = check ("x02bl = 1024", NagX02.x02bl = 1024 andalso NagX02.nag_real_max_exp = 1024)
      val () = check ("x02da = true", NagX02.x02da andalso NagX02.nag_underflow_gradual)
      val () = check ("x02dj = true", NagX02.x02dj andalso NagX02.nag_machine_rounds)

      val () = check ("nag_real_smallest_subnormal < x02ak",
        NagX02.nag_real_smallest_subnormal > 0.0 andalso NagX02.nag_real_smallest_subnormal < NagX02.x02ak)
      val () = check ("nag_real_ulp 1.0 = machineEps",
        Real.== (NagX02.nag_real_ulp 1.0, NagX02.nag_machine_eps))
      val () = check ("nag_real_ulp Inf raises MathError",
        raisesMathError (fn () => NagX02.nag_real_ulp Real.posInf))
    in
      ()
    end

  (* ---- 5. NagX03 (Chapter X03) ---- *)

  fun testNagX03 () : unit =
    let
      val xs = RealVector.fromList [1.0e16, 1.0, ~1.0e16]
      val ys = RealVector.fromList [1.0, 3.25, 1.0]
      val () = check ("x03aa cancellation dot = 3.25", Real.== (NagX03.x03aa (xs, ys), 3.25))
      val () = check ("nag_real_inner_prod matches x03aa",
        Real.== (NagX03.nag_real_inner_prod (xs, ys), 3.25))

      val () = check ("x03aaAdd with init",
        Real.== (NagX03.x03aaAdd (10.0, xs, ys), 13.25))
      val () = check ("nag_real_inner_prod_add matches x03aaAdd",
        Real.== (NagX03.nag_real_inner_prod_add (~3.25, xs, ys), 0.0))

      val hugeX = RealVector.fromList [1.0e100, 1.0, ~1.0e100, 1.0e~100]
      val hugeY = RealVector.fromList [1.0, 2.5, 1.0, 4.0]
      val () = check ("x03aaExact catastrophic cancellation = 2.5",
        Real.== (NagX03.x03aaExact (hugeX, hugeY), 2.5))
      val () = check ("nag_real_inner_prod_exact matches x03aaExact",
        Real.== (NagX03.nag_real_inner_prod_exact (hugeX, hugeY), 2.5))

      val () = check ("x03aaK k=3", Real.== (NagX03.x03aaK (3, xs, ys), 3.25))
      val () = check ("x03aaK k=0 raises MathError",
        raisesMathError (fn () => NagX03.x03aaK (0, xs, ys)))
      val () = check ("nag_real_sum_exact catastrophic cancellation",
        Real.== (NagX03.nag_real_sum_exact (RealVector.fromList [1.0, 1.0e100, 1.0, ~1.0e100]), 2.0))

      val zs = Vector.fromList [{re = 1.0e16, im = 1.0e16}, {re = 1.0, im = 2.0}, {re = ~1.0e16, im = ~1.0e16}]
      val ws = Vector.fromList [{re = 1.0, im = 0.0}, {re = 3.0, im = ~4.0}, {re = 1.0, im = 0.0}]
      (* (1+2i)*(3-4i) = 11 + 2i *)
      val cd = NagX03.x03ab (zs, ws)
      val cdAlias = NagX03.nag_complex_inner_prod (zs, ws)
      val () = check ("x03ab cancellation = 11+2i", cApprox (1e~14, cd, {re = 11.0, im = 2.0}))
      val () = check ("nag_complex_inner_prod matches x03ab", cApprox (0.0, cd, cdAlias))

      val u = Vector.fromList [{re = 3.0, im = 4.0}, {re = 1.0, im = ~2.0}]
      (* conj(u) . u = 25 + 5 = 30 + 0i *)
      val ch = NagX03.x03abConj (u, u)
      val chAlias = NagX03.nag_complex_inner_prod_conj (u, u)
      val () = check ("x03abConj Hermitian norm^2 = 30", cApprox (1e~14, ch, {re = 30.0, im = 0.0}))
      val () = check ("nag_complex_inner_prod_conj matches x03abConj", cApprox (0.0, ch, chAlias))

      val hugeZ = Vector.fromList [{re = 1.0e100, im = ~1.0e100}, {re = 2.0, im = 3.0}, {re = ~1.0e100, im = 1.0e100}]
      val hugeW = Vector.fromList [{re = 1.0, im = 0.0}, {re = 4.0, im = ~1.0}, {re = 1.0, im = 0.0}]
      (* (2+3i)*(4-i) = 11 + 10i *)
      val ce = NagX03.x03abExact (hugeZ, hugeW)
      val ceAlias = NagX03.nag_complex_inner_prod_exact (hugeZ, hugeW)
      val () = check ("x03abExact catastrophic cancellation = 11+10i",
        cApprox (0.0, ce, {re = 11.0, im = 10.0}))
      val () = check ("nag_complex_inner_prod_exact matches x03abExact",
        cApprox (0.0, ce, ceAlias))

      val short = RealVector.fromList [1.0]
      val () = check ("x03aa mismatch raises MathError",
        raisesMathError (fn () => NagX03.x03aa (xs, short)))
      val () = check ("x03aaExact mismatch raises MathError",
        raisesMathError (fn () => NagX03.x03aaExact (xs, short)))
      val () = check ("x03ab mismatch raises MathError",
        raisesMathError (fn () => NagX03.x03ab (zs, u)))
    in
      ()
    end

  (* ---- 6. NagX05 (Chapter X05) ---- *)

  fun testNagX05 () : unit =
    let
      val dt1 = NagX05.x05aa ()
      val dt2 = NagX05.nag_date_time ()
      val () = check ("x05aa fields in range",
        #year dt1 >= 2020
        andalso #month dt1 >= 1 andalso #month dt1 <= 12
        andalso #day dt1 >= 1 andalso #day dt1 <= 31
        andalso #hour dt1 >= 0 andalso #hour dt1 <= 23
        andalso #minute dt1 >= 0 andalso #minute dt1 <= 59
        andalso #second dt1 >= 0 andalso #second dt1 <= 59
        andalso #millisecond dt1 >= 0 andalso #millisecond dt1 <= 999)
      val () = check ("nag_date_time monotonic",
        NagX05.x05ac (dt1, dt2) <> GREATER)

      val fixedA : NagX05.date_time = {
        year = 2026, month = 12, day = 30,
        hour = 14, minute = 15, second = 16, millisecond = 250
      }
      val fixedB : NagX05.date_time = {
        year = 2026, month = 1, day = 2,
        hour = 3, minute = 4, second = 5, millisecond = 0
      }
      val sA = NagX05.x05ab fixedA
      val sAAlias = NagX05.nag_date_to_string fixedA
      val sB = NagX05.x05ab fixedB
      val () = check ("x05ab fixedA ISO format", sA = "2026-12-30T14:15:16.25")
      val () = check ("nag_date_to_string matches x05ab", sA = sAAlias)
      val () = check ("x05ab fixedB zero ms ISO format", sB = "2026-01-02T03:04:05")

      val () = check ("x05ac LESS", NagX05.x05ac (fixedB, fixedA) = LESS)
      val () = check ("x05ac EQUAL", NagX05.x05ac (fixedA, fixedA) = EQUAL)
      val () = check ("nag_compare_date_time GREATER",
        NagX05.nag_compare_date_time (fixedA, fixedB) = GREATER)

      val inst = NagX05.toInstant fixedA
      val () = check ("fromInstant(toInstant dt) roundtrip",
        NagX05.fromInstant inst = fixedA)

      val badDate : NagX05.date_time = {
        year = 2026, month = 2, day = 29,
        hour = 0, minute = 0, second = 0, millisecond = 0
      }
      val badMs : NagX05.date_time = {
        year = 2026, month = 1, day = 1,
        hour = 0, minute = 0, second = 0, millisecond = 1000
      }
      val () = check ("x05ab invalid date raises CalendarError",
        raisesCalError (fn () => NagX05.x05ab badDate))
      val () = check ("x05ab invalid ms raises CalendarError",
        raisesCalError (fn () => NagX05.x05ab badMs))

      val t0 = NagX05.x05ba ()
      fun spin (0, acc) = acc
        | spin (k, acc) = spin (k - 1, acc + Real.fromInt (k mod 7))
      val _ = spin (50000, 0.0)
      val t1 = NagX05.nag_cpu_time ()
      val () = check ("x05ba finite and non-negative",
        Real.isFinite t0 andalso t0 >= 0.0 andalso Real.isFinite t1 andalso t1 >= t0)
    in
      ()
    end

  val tests =
    Test.describe "compat/nag/base"
      [Test.it "nag-a02-complex" testNagA02,
       Test.it "nag-m01-sort-rank-search" testNagM01,
       Test.it "nag-x01-math-constants" testNagX01,
       Test.it "nag-x02-machine-constants" testNagX02,
       Test.it "nag-x03-inner-products" testNagX03,
       Test.it "nag-x05-date-cpu-time" testNagX05]
end

structure NagBaseCompatTestMain =
  Main (struct val name = "compat/nag/base" val tests = NagBaseCompatTest.tests end)
val () = NagBaseCompatTestMain.main ()
