(* Overflow-safe complex arithmetic, principal elementary functions, Lanczos
   complex Gamma, and Borwein complex Riemann Zeta. *)

(* Implements: COMPLEX *)
structure Complex :> COMPLEX =
struct
  type t = {re : real, im : real}

  val zero : t = {re = 0.0, im = 0.0}
  val one : t = {re = 1.0, im = 0.0}
  val i : t = {re = 0.0, im = 1.0}

  val nan = 0.0 / 0.0
  val sqrtTwoPi = Math.sqrt (2.0 * Math.pi)

  fun rect (re, im) : t = {re = re, im = im}
  fun polar (r, theta) : t = {re = r * Math.cos theta, im = r * Math.sin theta}
  fun fromReal x : t = {re = x, im = 0.0}

  fun isFinite ({re, im} : t) = Real.isFinite re andalso Real.isFinite im
  fun isNan ({re, im} : t) = Real.isNan re orelse Real.isNan im

  fun isInf x = (not (Real.isFinite x)) andalso (not (Real.isNan x))

  fun add ({re = a, im = b} : t, {re = c, im = d} : t) : t =
    {re = a + c, im = b + d}

  fun sub ({re = a, im = b} : t, {re = c, im = d} : t) : t =
    {re = a - c, im = b - d}

  fun mul ({re = a, im = b} : t, {re = c, im = d} : t) : t =
    {re = a * c - b * d, im = a * d + b * c}

  fun neg ({re, im} : t) : t = {re = ~re, im = ~im}

  fun scale (s, {re, im} : t) : t = {re = s * re, im = s * im}

  fun conj ({re, im} : t) : t = {re = re, im = ~im}

  fun absSq ({re, im} : t) = re * re + im * im

  fun hypotReal (x, y) =
    if isInf x orelse isInf y then Real.posInf
    else if Real.isNan x orelse Real.isNan y then nan
    else
      let
        val a = Real.abs x
        val b = Real.abs y
        val m = Real.max (a, b)
        val n = Real.min (a, b)
      in
        if Real.== (m, 0.0) then 0.0
        else
          let val r = n / m
          in m * Math.sqrt (1.0 + r * r) end
      end

  fun abs ({re, im} : t) = hypotReal (re, im)

  fun hypot ({re = a, im = b} : t, {re = c, im = d} : t) : real =
    if isInf a orelse isInf b orelse isInf c orelse isInf d then Real.posInf
    else if Real.isNan a orelse Real.isNan b orelse Real.isNan c orelse Real.isNan d then nan
    else
      let
        val m = Real.max (Real.max (Real.abs a, Real.abs b),
                          Real.max (Real.abs c, Real.abs d))
      in
        if Real.== (m, 0.0) then 0.0
        else
          let
            val a' = a / m
            val b' = b / m
            val c' = c / m
            val d' = d / m
          in
            m * Math.sqrt (a' * a' + b' * b' + c' * c' + d' * d')
          end
      end

  fun logAbs ({re, im} : t) =
    if isInf re orelse isInf im then Real.posInf
    else if Real.isNan re orelse Real.isNan im then nan
    else
      let
        val a = Real.abs re
        val b = Real.abs im
        val m = Real.max (a, b)
        val n = Real.min (a, b)
      in
        if Real.== (m, 0.0) then Real.negInf
        else
          let val r = n / m
          in Math.ln m + 0.5 * Math.ln (1.0 + r * r) end
      end

  fun arg ({re, im} : t) = Math.atan2 (im, re)

  (* Power-of-two scaled Smith division: avoids spurious overflow/underflow
     across the entire IEEE 754 binary64 exponent range. *)
  fun cdiv ({re = a, im = b} : t, {re = c, im = d} : t) : t =
    if Real.isNan a orelse Real.isNan b orelse Real.isNan c orelse Real.isNan d then
      {re = nan, im = nan}
    else
      let
        val ab = Real.max (Real.abs a, Real.abs b)
        val cd = Real.max (Real.abs c, Real.abs d)
      in
        if Real.== (cd, 0.0) then
          {re = a / 0.0, im = b / 0.0}
        else if isInf cd andalso Real.isFinite ab then
          zero
        else if isInf ab andalso Real.isFinite cd then
          let
            val ec = #exp (Real.toManExp cd)
            val cs = Real.fromManExp {man = c, exp = ~ec}
            val ds = Real.fromManExp {man = d, exp = ~ec}
            val den = cs * cs + ds * ds
          in
            {re = (a * cs + b * ds) / den, im = (b * cs - a * ds) / den}
          end
        else if Real.== (ab, 0.0) then
          zero
        else
          let
            val eab = #exp (Real.toManExp ab)
            val ecd = #exp (Real.toManExp cd)
            val a' = Real.fromManExp {man = a, exp = ~eab}
            val b' = Real.fromManExp {man = b, exp = ~eab}
            val c' = Real.fromManExp {man = c, exp = ~ecd}
            val d' = Real.fromManExp {man = d, exp = ~ecd}
            val (re', im') =
              if Real.abs d' <= Real.abs c' then
                let
                  val r = d' / c'
                  val den = c' + d' * r
                in
                  ((a' + b' * r) / den, (b' - a' * r) / den)
                end
              else
                let
                  val r = c' / d'
                  val den = d' + c' * r
                in
                  ((a' * r + b') / den, (b' * r - a') / den)
                end
            val de = eab - ecd
          in
            {re = Real.fromManExp {man = re', exp = de},
             im = Real.fromManExp {man = im', exp = de}}
          end
      end

  fun exp ({re, im} : t) : t =
    if Real.isNan re then
      if Real.== (im, 0.0) then {re = nan, im = Real.copySign (0.0, im)}
      else {re = nan, im = nan}
    else if isInf re then
      if re > 0.0 then
        if Real.== (im, 0.0) then {re = Real.posInf, im = Real.copySign (0.0, im)}
        else if not (Real.isFinite im) then {re = Real.posInf, im = nan}
        else
          let
            val c = Math.cos im
            val s = Math.sin im
          in
            {re = if Real.== (c, 0.0) then 0.0 else Real.posInf * c,
             im = if Real.== (s, 0.0) then 0.0 else Real.posInf * s}
          end
      else if not (Real.isFinite im) then zero
      else {re = Real.copySign (0.0, Math.cos im), im = Real.copySign (0.0, Math.sin im)}
    else if not (Real.isFinite im) then {re = nan, im = nan}
    else if Real.== (im, 0.0) then {re = Math.exp re, im = Real.copySign (0.0, im)}
    else
      let val r = Math.exp re
      in {re = r * Math.cos im, im = r * Math.sin im} end

  (* Cancellation-free real exp(x) - 1 and ln(1 + x) helpers. *)
  fun expm1Real (x : real) : real =
    if Real.isNan x then nan
    else if isInf x then (if x > 0.0 then Real.posInf else ~1.0)
    else if Real.== (x, 0.0) then x
    else if Real.abs x < 0.5 then
      let
        val s =
          1.0 + x * (0.5 + x * (1.0 / 6.0 + x * (1.0 / 24.0 + x * (1.0 / 120.0
          + x * (1.0 / 720.0 + x * (1.0 / 5040.0 + x * (1.0 / 40320.0
          + x * (1.0 / 362880.0 + x * (1.0 / 3628800.0
          + x * (1.0 / 39916800.0 + x * (1.0 / 479001600.0
          + x * (1.0 / 6227020800.0 + x * (1.0 / 87178291200.0
          + x * (1.0 / 1307674368000.0 + x / 20922789888000.0))))))))))))))
      in
        x * s
      end
    else
      Math.exp x - 1.0

  fun log1pReal (x : real) : real =
    if Real.isNan x orelse x < ~1.0 then nan
    else if Real.== (x, ~1.0) then Real.negInf
    else if isInf x then Real.posInf
    else if Real.== (x, 0.0) then x
    else if Real.abs x < 0.25 then
      let
        val u = x / (2.0 + x)
        val u2 = u * u
        val s =
          1.0 + u2 * (1.0 / 3.0 + u2 * (1.0 / 5.0 + u2 * (1.0 / 7.0
          + u2 * (1.0 / 9.0 + u2 * (1.0 / 11.0 + u2 * (1.0 / 13.0
          + u2 * (1.0 / 15.0 + u2 / 17.0)))))))
      in
        2.0 * u * s
      end
    else if x > 1.0e20 then Math.ln x
    else Math.ln (1.0 + x)

  (* Error-free TwoSum and Dekker TwoSq for cancellation-free 2x + x^2 + y^2. *)
  fun twoSumLocal (a : real, b : real) : real * real =
    let
      val s = a + b
      val bv = s - a
      val av = s - bv
    in
      (s, (a - av) + (b - bv))
    end

  fun twoSqLocal (a : real) : real * real =
    let
      val p = a * a
      val c = 134217729.0 * a
      val hi = c - (c - a)
      val lo = a - hi
      val e = ((hi * hi - p) + 2.0 * hi * lo) + lo * lo
    in
      (p, e)
    end

  fun expm1 (z as {re = x, im = y} : t) : t =
    if Real.isNan x then
      if Real.== (y, 0.0) then {re = nan, im = Real.copySign (0.0, y)}
      else {re = nan, im = nan}
    else if isInf x then
      if x > 0.0 then sub (exp z, one)
      else if not (Real.isFinite y) then {re = ~1.0, im = 0.0}
      else {re = ~1.0, im = Real.copySign (0.0, Math.sin y)}
    else if not (Real.isFinite y) then
      {re = nan, im = nan}
    else if Real.== (y, 0.0) then
      {re = expm1Real x, im = Real.copySign (0.0, y)}
    else if Real.abs x <= 1.0 then
      let
        val em1 = expm1Real x
        val sh = Math.sin (0.5 * y)
        val c = Math.cos y
        val s = Math.sin y
      in
        {re = em1 * c - 2.0 * sh * sh,
         im = (1.0 + em1) * s}
      end
    else
      let
        val r = Math.exp x
      in
        {re = r * Math.cos y - 1.0, im = r * Math.sin y}
      end

  fun ln (z : t) : t =
    {re = logAbs z, im = arg z}

  fun log1p ({re = x, im = y} : t) : t =
    if Real.isNan x orelse Real.isNan y then
      {re = nan, im = nan}
    else if isInf x orelse isInf y then
      {re = Real.posInf, im = Math.atan2 (y, x)}
    else if Real.== (y, 0.0) andalso x >= ~1.0 then
      {re = log1pReal x, im = Real.copySign (0.0, y)}
    else
      let
        val xp1 = 1.0 + x
        val imPart = Math.atan2 (y, xp1)
        val m = Real.max (Real.abs x, Real.abs y)
        val rePart =
          if m <= 0.5 orelse (m <= 1.0 andalso Real.abs xp1 >= 0.5) then
            let
              val (x2, ex) = twoSqLocal x
              val (y2, ey) = twoSqLocal y
              val (s1, e1) = twoSumLocal (2.0 * x, x2)
              val (s2, e2) = twoSumLocal (s1, y2)
              val u = s2 + ((e1 + e2) + (ex + ey))
            in
              0.5 * log1pReal u
            end
          else
            logAbs {re = xp1, im = y}
      in
        {re = rePart, im = imPart}
      end

  fun sqrt ({re, im} : t) : t =
    if isInf im then
      {re = Real.posInf, im = Real.copySign (Real.posInf, im)}
    else if Real.isNan im then
      if isInf re andalso re < 0.0 then {re = nan, im = Real.posInf}
      else if isInf re then {re = Real.posInf, im = nan}
      else {re = nan, im = nan}
    else if Real.isNan re then
      {re = nan, im = nan}
    else if isInf re then
      if re < 0.0 then {re = 0.0, im = Real.copySign (Real.posInf, im)}
      else {re = Real.posInf, im = Real.copySign (0.0, im)}
    else if Real.== (re, 0.0) andalso Real.== (im, 0.0) then
      {re = 0.0, im = Real.copySign (0.0, im)}
    else
      let val r = hypotReal (re, im)
      in
        if re >= 0.0 then
          let
            val u = Math.sqrt (0.5 * r + 0.5 * re)
            val v = if Real.== (u, 0.0) then Real.copySign (0.0, im) else im / (2.0 * u)
          in
            {re = u, im = v}
          end
        else
          let
            val vMag = Math.sqrt (0.5 * r - 0.5 * re)
            val v = if Real.signBit im then ~vMag else vMag
            val u = if Real.== (vMag, 0.0) then 0.0 else Real.abs im / (2.0 * vMag)
          in
            {re = u, im = v}
          end
      end

  fun pow (z : t, w : t) : t =
    if Real.== (#re w, 0.0) andalso Real.== (#im w, 0.0) then one
    else if Real.== (#re z, 0.0) andalso Real.== (#im z, 0.0) then
      if #re w > 0.0 then zero
      else if #re w < 0.0 andalso Real.== (#im w, 0.0) then {re = Real.posInf, im = 0.0}
      else exp (mul (w, ln z))
    else exp (mul (w, ln z))

  fun powReal (z : t, p : real) : t =
    if Real.== (p, 0.0) then one
    else if Real.== (p, 1.0) then z
    else if Real.== (#re z, 0.0) andalso Real.== (#im z, 0.0) then
      if p > 0.0 then zero
      else if p < 0.0 then {re = Real.posInf, im = 0.0}
      else {re = nan, im = nan}
    else
      let
        val mag = Math.exp (p * logAbs z)
        val th = arg z
      in
        if Real.== (th, 0.0) andalso not (Real.isNan mag) then {re = mag, im = 0.0}
        else if Real.== (mag, 0.0) andalso Real.isFinite p then zero
        else
          let val ang = p * th
          in {re = mag * Math.cos ang, im = mag * Math.sin ang} end
      end

  fun sin ({re = x, im = y} : t) : t =
    if Real.== (y, 0.0) andalso Real.isFinite x then
      {re = Math.sin x, im = Real.copySign (0.0, Math.cos x * y)}
    else if Real.== (x, 0.0) andalso not (Real.isNan y) then
      {re = x, im = Math.sinh y}
    else {re = Math.sin x * Math.cosh y, im = Math.cos x * Math.sinh y}

  fun cos ({re = x, im = y} : t) : t =
    if Real.== (y, 0.0) andalso Real.isFinite x then
      {re = Math.cos x, im = ~(Math.sin x * y)}
    else if Real.== (x, 0.0) andalso not (Real.isNan y) then
      {re = Math.cosh y, im = Real.copySign (0.0, if Real.signBit x = Real.signBit y then ~1.0 else 1.0)}
    else {re = Math.cos x * Math.cosh y, im = ~(Math.sin x * Math.sinh y)}

  fun tan ({re = x, im = y} : t) : t =
    if Real.== (y, 0.0) andalso Real.isFinite x then
      {re = Math.tan x, im = Real.copySign (0.0, y)}
    else if Real.abs y >= 1.0 then
      let
        val e = Math.exp (~2.0 * Real.abs y)
        val s = if y >= 0.0 then 1.0 else ~1.0
      in
        if Real.== (e, 0.0) then {re = 0.0, im = s}
        else
          let
            val e2 = e * e
            val x2 = 2.0 * x
            val den = 1.0 + 2.0 * e * Math.cos x2 + e2
          in
            {re = (2.0 * e * Math.sin x2) / den,
             im = (s * (1.0 - e2)) / den}
          end
      end
    else
      cdiv (sin {re = x, im = y}, cos {re = x, im = y})

  fun sinh ({re = x, im = y} : t) : t =
    if Real.== (y, 0.0) andalso not (Real.isNan x) then
      {re = Math.sinh x, im = Real.copySign (0.0, y)}
    else {re = Math.sinh x * Math.cos y, im = Math.cosh x * Math.sin y}

  fun cosh ({re = x, im = y} : t) : t =
    if Real.== (y, 0.0) andalso not (Real.isNan x) then
      {re = Math.cosh x, im = Real.copySign (0.0, if Real.signBit x then ~y else y)}
    else {re = Math.cosh x * Math.cos y, im = Math.sinh x * Math.sin y}

  fun tanh ({re = x, im = y} : t) : t =
    if Real.== (y, 0.0) andalso Real.isFinite x then
      {re = Math.tanh x, im = Real.copySign (0.0, y)}
    else if Real.abs x >= 1.0 then
      let
        val e = Math.exp (~2.0 * Real.abs x)
        val s = if x >= 0.0 then 1.0 else ~1.0
      in
        if Real.== (e, 0.0) then {re = s, im = 0.0}
        else
          let
            val e2 = e * e
            val y2 = 2.0 * y
            val den = 1.0 + 2.0 * e * Math.cos y2 + e2
          in
            {re = (s * (1.0 - e2)) / den,
             im = (2.0 * e * Math.sin y2) / den}
          end
      end
    else
      cdiv (sinh {re = x, im = y}, cosh {re = x, im = y})

  (* Accurate ln(1 + u) for small |u|. *)
  fun ln1p u =
    if Real.abs u < 1.0e~4 then
      u * (1.0 - u * (0.5 - u * (1.0 / 3.0 - u * (0.25 - u * 0.2))))
    else
      Math.ln (1.0 + u)

  fun asinhReal u =
    let val a = Real.abs u
    in
      if a > 1.0e8 then Math.ln 2.0 + Math.ln a
      else if a < 1.0e~4 then
        a * (1.0 - a * a * (1.0 / 6.0 - 3.0 * a * a / 40.0))
      else
        ln1p (a + a * a / (1.0 + Math.sqrt (1.0 + a * a)))
    end

  (* Hull-Fairgrieve-Tang (1997, ACM TOMS 771) cancellation-free real/imag parts
     for finite (x, y), returning (reAsinPos, reAcosPos, imMag) all >= 0. *)
  fun hftAsinAcos ({re = x, im = y} : t) : real * real * real =
    let
      val ax = Real.abs x
      val ay = Real.abs y
    in
      if ax > 1.0e150 orelse ay > 1.0e150 then
        (Math.atan2 (ax, ay), Math.atan2 (ay, ax), Math.ln 2.0 + logAbs {re = ax, im = ay})
      else if ax <= 1.0 andalso Real.== (ay, 0.0) then
        (Math.asin ax, Math.acos ax, 0.0)
      else if Real.== (ax, 0.0) then
        (0.0, 0.5 * Math.pi, asinhReal ay)
      else
        let
          val xp1 = ax + 1.0
          val xm1 = ax - 1.0
          val r = hypotReal (xp1, ay)
          val s = hypotReal (xm1, ay)
          val a = 0.5 * (r + s)
          val b = ax / a
          val (reAsinPos, reAcosPos) =
            if b <= 0.6417 then
              (Math.asin b, Math.acos b)
            else
              let
                val sq =
                  if ax <= 1.0 then
                    let val amx = 0.5 * (ay * (ay / (r + xp1)) + (s + (1.0 - ax)))
                    in Math.sqrt (amx * (a + ax)) end
                  else
                    ay * Math.sqrt (0.5 * (a + ax) * (1.0 / (r + xp1) + 1.0 / (s + xm1)))
              in
                if Real.== (sq, 0.0) then (0.5 * Math.pi, 0.0)
                else (Math.atan (ax / sq), Math.atan (sq / ax))
              end
          val imMag =
            if a <= 1.5 then
              if ax < 1.0 then
                let
                  val t = 0.5 * (1.0 / (r + xp1) + 1.0 / (s + (1.0 - ax)))
                  val sq = ay * Math.sqrt (t * (a + 1.0))
                in
                  ln1p (ay * (ay * t) + sq)
                end
              else
                let val am1 = 0.5 * (ay * (ay / (r + xp1)) + (s + xm1))
                in ln1p (am1 + Math.sqrt (am1 * (a + 1.0))) end
            else
              Math.ln (a + Math.sqrt (a * a - 1.0))
        in
          (reAsinPos, reAcosPos, imMag)
        end
    end

  fun asin (z as {re = x, im = y} : t) : t =
    if Real.isNan x andalso isInf y then
      {re = nan, im = Real.copySign (Real.posInf, y)}
    else if isInf x andalso Real.isNan y then
      {re = nan, im = Real.posInf}
    else if Real.isNan x orelse Real.isNan y then
      {re = nan, im = nan}
    else if isInf x andalso isInf y then
      {re = Real.copySign (0.25 * Math.pi, x), im = Real.copySign (Real.posInf, y)}
    else if isInf x then
      {re = Real.copySign (0.5 * Math.pi, x), im = Real.copySign (Real.posInf, y)}
    else if isInf y then
      {re = Real.copySign (0.0, x), im = Real.copySign (Real.posInf, y)}
    else
      let
        val (reAsinPos, _, imMag) = hftAsinAcos z
      in
        {re = Real.copySign (reAsinPos, x), im = Real.copySign (imMag, y)}
      end

  fun acos (z as {re = x, im = y} : t) : t =
    let
      val negSignY = if Real.signBit y then 1.0 else ~1.0
    in
      if Real.isNan x andalso isInf y then
        {re = nan, im = Real.copySign (Real.posInf, negSignY)}
      else if isInf x andalso Real.isNan y then
        {re = nan, im = Real.posInf}
      else if Real.isNan x orelse Real.isNan y then
        {re = nan, im = nan}
      else if isInf x andalso isInf y then
        {re = if x < 0.0 then 0.75 * Math.pi else 0.25 * Math.pi,
         im = Real.copySign (Real.posInf, negSignY)}
      else if isInf x then
        {re = if x < 0.0 then Math.pi else 0.0,
         im = Real.copySign (Real.posInf, negSignY)}
      else if isInf y then
        {re = 0.5 * Math.pi,
         im = Real.copySign (Real.posInf, negSignY)}
      else
        let
          val (_, reAcosPos, imMag) = hftAsinAcos z
          val rePart = if x < 0.0 then Math.pi - reAcosPos else reAcosPos
        in
          {re = rePart, im = Real.copySign (imMag, negSignY)}
        end
    end

  fun asinh ({re = x, im = y} : t) : t =
    let val {re = u, im = v} = asin {re = ~y, im = x}
    in {re = v, im = ~u} end

  fun acosh (z as {re = x, im = y} : t) : t =
    if isInf x andalso isInf y then
      {re = Real.posInf, im = Real.copySign (if x < 0.0 then 0.75 * Math.pi else 0.25 * Math.pi, y)}
    else if isInf x then
      if Real.isNan y then {re = Real.posInf, im = nan}
      else {re = Real.posInf, im = Real.copySign (if x < 0.0 then Math.pi else 0.0, y)}
    else if isInf y then
      {re = Real.posInf, im = Real.copySign (0.5 * Math.pi, y)}
    else if Real.isNan x orelse Real.isNan y then
      {re = nan, im = nan}
    else
      let
        val (_, reAcosPos, imMag) = hftAsinAcos z
        val ang = if x < 0.0 then Math.pi - reAcosPos else reAcosPos
      in
        {re = imMag, im = Real.copySign (ang, y)}
      end

  fun atanh ({re = x, im = y} : t) : t =
    if isInf x then
      if Real.isNan y then {re = Real.copySign (0.0, x), im = nan}
      else {re = Real.copySign (0.0, x), im = Real.copySign (0.5 * Math.pi, y)}
    else if isInf y then
      {re = if Real.isNan x then 0.0 else Real.copySign (0.0, x),
       im = Real.copySign (0.5 * Math.pi, y)}
    else if Real.isNan x orelse Real.isNan y then
      if Real.== (x, 0.0) andalso Real.isNan y then
        {re = Real.copySign (0.0, x), im = nan}
      else
        {re = nan, im = nan}
    else
      let
        val m = Real.max (Real.abs x, Real.abs y)
        val rePart =
          if Real.== (x, 0.0) then
            Real.copySign (0.0, x)
          else if m > 1.0e8 then
            let
              val xs = x / m
              val ys = y / m
              val inv = 1.0 / m
              val dx = inv - xs
            in
              0.25 * ln1p ((4.0 * xs * inv) / (dx * dx + ys * ys))
            end
          else if Real.== (y, 0.0) andalso Real.== (Real.abs x, 1.0) then
            if x > 0.0 then Real.posInf else Real.negInf
          else
            let
              val y2 = y * y
              val dxMinus = 1.0 - x
              val den = dxMinus * dxMinus + y2
            in
              if Real.abs (4.0 * x) < 0.5 * den then
                0.25 * ln1p ((4.0 * x) / den)
              else
                0.5 * (logAbs {re = 1.0 + x, im = y} - logAbs {re = 1.0 - x, im = y})
            end
        val imPart =
          if Real.== (y, 0.0) then
            if Real.abs x > 1.0 then Real.copySign (0.5 * Math.pi, y)
            else Real.copySign (0.0, y)
          else if m > 1.0e8 then
            let
              val xs = x / m
              val ys = y / m
              val inv = 1.0 / m
            in
              0.5 * Math.atan2 (2.0 * ys * inv, inv * inv - xs * xs - ys * ys)
            end
          else
            0.5 * Math.atan2 (2.0 * y, (1.0 - x) * (1.0 + x) - y * y)
      in
        {re = rePart, im = imPart}
      end

  fun atan ({re = x, im = y} : t) : t =
    let val {re = u, im = v} = atanh {re = ~y, im = x}
    in {re = v, im = ~u} end

  (* ---- Lanczos complex Gamma (g = 7, N = 9) ---- *)

  fun lgammaRight (z : t) : t =
    let
      val w = sub (z, one)
      fun sumLoop (k, acc : t) =
        if k >= 9 then acc
        else
          let
            val pk = Vector.sub (MathInternal.lanczosP, k)
            val denom = add (w, fromReal (Real.fromInt k))
            val term = cdiv (fromReal pk, denom)
          in
            sumLoop (k + 1, add (acc, term))
          end
      val x = sumLoop (1, fromReal (Vector.sub (MathInternal.lanczosP, 0)))
      val tVal = add (w, fromReal 7.5)
      val wHalf = add (w, fromReal 0.5)
    in
      add (sub (mul (wHalf, ln tVal), tVal),
           add (fromReal (Math.ln sqrtTwoPi), ln x))
    end

  fun isNonPosInt ({re, im} : t) =
    Real.== (im, 0.0) andalso re <= 0.0 andalso Real.== (re, Real.realFloor re)

  fun evenIntSign (k : real) : real =
    if Real.== (Real.rem (k, 2.0), 0.0) then 1.0 else ~1.0

  (* Range-reduced sin(pi * z) preserving exact zeros at integers. *)
  fun sinPi ({re = x, im = y} : t) : t =
    let
      val k = Real.realRound x
      val r = x - k
      val sgn = evenIntSign k
      val pr = Math.pi * r
      val py = Math.pi * y
    in
      if Real.== (y, 0.0) then
        {re = sgn * Math.sin pr, im = 0.0}
      else
        {re = sgn * Math.sin pr * Math.cosh py,
         im = sgn * Math.cos pr * Math.sinh py}
    end

  (* Overflow-safe log(sin(pi * z)) for z with Im(z) <> 0 or non-integer Re(z). *)
  fun logSinPi (z as {re = x, im = y} : t) : t =
    if Real.abs y > 20.0 then
      let
        val k = Real.realFloor x
        val r = x - k
        val par = evenIntSign k
        val sgnY = if y >= 0.0 then 1.0 else ~1.0
        val pr = Math.pi * r
        val phase = {re = par * Math.sin pr, im = par * sgnY * Math.cos pr}
      in
        add (fromReal (Math.pi * Real.abs y - Math.ln 2.0), ln phase)
      end
    else
      ln (sinPi z)

  fun gamma (z : t) : t =
    if isNan z then {re = nan, im = nan}
    else if not (isFinite z) then
      if Real.== (#im z, 0.0) andalso #re z > 0.0 then {re = Real.posInf, im = 0.0}
      else if Real.isFinite (#re z) then zero
      else {re = nan, im = nan}
    else if isNonPosInt z then {re = Real.posInf, im = 0.0}
    else if #re z < 0.5 then
      let
        val oneMinusZ = sub (one, z)
        val lg = lgammaRight oneMinusZ
      in
        if Real.== (#im z, 0.0) then
          let
            val sp = #re (sinPi z)
            val sgn = if sp >= 0.0 then 1.0 else ~1.0
            val logMag = Math.ln Math.pi - Math.ln (Real.abs sp) - #re lg
          in
            {re = sgn * Math.exp logMag, im = 0.0}
          end
        else
          exp (sub (fromReal (Math.ln Math.pi), add (logSinPi z, lg)))
      end
    else
      exp (lgammaRight z)

  (* ---- Borwein complex Riemann Zeta (n >= 24) ---- *)

  fun borweinWeights (n : int) : real vector =
    let
      val four = IntInf.fromInt 4
      val tArr = Array.array (n + 1, IntInf.fromInt 0)
      val () = Array.update (tArr, 0, IntInf.fromInt 1)
      fun fillT (k, prev) =
        if k > n then ()
        else
          let
            val num = IntInf.* (prev, IntInf.* (four,
              IntInf.* (IntInf.fromInt (n + k - 1), IntInf.fromInt (n - k + 1))))
            val den = IntInf.fromInt ((2 * k) * (2 * k - 1))
            val cur = IntInf.div (num, den)
            val () = Array.update (tArr, k, cur)
          in
            fillT (k + 1, cur)
          end
      val () = fillT (1, IntInf.fromInt 1)
      val eArr = Array.array (n, IntInf.fromInt 0)
      fun fillE (k, acc) =
        if k < 0 then acc
        else
          let
            val acc' = IntInf.+ (acc, Array.sub (tArr, k + 1))
            val () = Array.update (eArr, k, acc')
          in
            fillE (k - 1, acc')
          end
      val dn = IntInf.+ (fillE (n - 1, IntInf.fromInt 0), Array.sub (tArr, 0))
      val dnReal = Real.fromLargeInt dn
    in
      Vector.tabulate (n, fn k =>
        let
          val mag = Real.fromLargeInt (Array.sub (eArr, k)) / dnReal
        in
          if (k mod 2) = 0 then mag else ~mag
        end)
    end

  val borwein24 : real vector = borweinWeights 24

  fun zetaRight (s : t) : t =
    let
      val absIm = Real.abs (#im s)
      val weights =
        if absIm <= 4.0 then borwein24
        else
          let
            val n =
              if absIm >= 91.5 then 120
              else Int.min (120, 24 + Real.ceil (1.05 * absIm))
          in
            borweinWeights n
          end
      val n = Vector.length weights
      val negS = neg s
      fun loop (k, accRe, accIm) =
        if k >= n then {re = accRe, im = accIm}
        else
          let
            val wk = Vector.sub (weights, k)
            val lnK = Math.ln (Real.fromInt (k + 1))
            val mag = wk * Math.exp (#re negS * lnK)
            val ang = #im negS * lnK
          in
            loop (k + 1, accRe + mag * Math.cos ang, accIm + mag * Math.sin ang)
          end
      val eta = loop (0, 0.0, 0.0)
      val oneMinusS = sub (one, s)
      val ln2 = Math.ln 2.0
      val pow2 = exp (scale (ln2, oneMinusS))
      val denom = sub (one, pow2)
    in
      cdiv (eta, denom)
    end

  fun isNegEvenInt ({re, im} : t) =
    Real.== (im, 0.0) andalso re < 0.0
    andalso Real.== (re, Real.realFloor re)
    andalso Real.== (Real.rem (re, 2.0), 0.0)

  (* Log-domain functional equation:
     zeta(s) = 2^s * pi^(s-1) * sin(pi*s/2) * Gamma(1-s) * zeta(1-s). *)
  fun zetaFuncEq (s : t) : t =
    let
      val oneMinusS = sub (one, s)
      val z1 = zetaRight oneMinusS
      val lg =
        if #re oneMinusS < 0.5 then sub (lgammaRight (add (oneMinusS, one)), ln oneMinusS)
        else lgammaRight oneMinusS
    in
      if Real.== (#im s, 0.0) then
        let
          val x = #re s
          val sp = #re (sinPi (fromReal (0.5 * x)))
          val sgn = if sp >= 0.0 then 1.0 else ~1.0
          val logPref =
            x * Math.ln 2.0 + (x - 1.0) * Math.ln Math.pi
            + Math.ln (Real.abs sp) + #re lg
        in
          {re = sgn * Math.exp logPref * #re z1, im = 0.0}
        end
      else
        let
          val logPref =
            add (add (scale (Math.ln 2.0, s), scale (Math.ln Math.pi, sub (s, one))),
                 add (logSinPi (scale (0.5, s)), lg))
        in
          mul (exp logPref, z1)
        end
    end

  fun zeta (s : t) : t =
    if isNan s then {re = nan, im = nan}
    else if not (isFinite s) then
      if Real.== (#im s, 0.0) andalso #re s > 0.0 then one
      else {re = nan, im = nan}
    else if Real.== (#re s, 1.0) andalso Real.== (#im s, 0.0) then
      {re = Real.posInf, im = 0.0}
    else if isNegEvenInt s then
      zero
    else if #re s < 0.0 then
      zetaFuncEq s
    else
      let
        val pow2 = exp (scale (Math.ln 2.0, sub (one, s)))
        val denom = sub (one, pow2)
      in
        if #re s <= 1.5 andalso abs denom < 0.05 then
          zetaFuncEq s
        else
          zetaRight s
      end

  val divide = cdiv
end
