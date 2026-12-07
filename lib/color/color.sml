(* CSS Color Level 3 and Level 4 spaces, conversions, lexical parser,
   profile-aware formatters, and WCAG 2.1 contrast (docs/plans/lib/svg.md, M2). *)

(* Implements: COLOR *)
structure Color :> COLOR =
struct
  type srgb = {r : real, g : real, b : real, a : real}
  type srgb8 = {r : Word8.word, g : Word8.word, b : Word8.word, a : Word8.word}
  type linear_rgb = {r : real, g : real, b : real, a : real}
  type hsl = {h : real, s : real, l : real, a : real}
  type hwb = {h : real, w : real, b : real, a : real}
  type xyz_d65 = {x : real, y : real, z : real, a : real}
  type lab = {l : real, a : real, b : real, alpha : real}
  type lch = {l : real, c : real, h : real, a : real}
  type oklab = {l : real, a : real, b : real, alpha : real}
  type oklch = {l : real, c : real, h : real, a : real}
  type cmyk = {c : real, m : real, y : real, k : real, a : real}

  type t = srgb

  (* ---- Numeric helpers ---- *)

  fun finiteOr0 x =
    if Real.isFinite x then x else 0.0

  fun clamp01 x =
    if not (Real.isFinite x) then 0.0
    else if x <= 0.0 then 0.0
    else if x >= 1.0 then 1.0
    else x

  fun clampMin0 x =
    if not (Real.isFinite x) orelse x <= 0.0 then 0.0 else x

  fun clampRange (lo, hi, x) =
    if not (Real.isFinite x) then lo
    else if x <= lo then lo
    else if x >= hi then hi
    else x

  fun clampInt (lo, hi, n) =
    if n < lo then lo else if n > hi then hi else n

  fun modPos (x, m) =
    let
      val r = Real.rem (x, m)
      val r1 = if r < 0.0 then r + m else r
    in
      if r1 >= m orelse r1 <= 0.0 then 0.0 else r1
    end

  fun normHue h =
    if not (Real.isFinite h) then 0.0
    else modPos (h, 360.0)

  (* Signed cube root: cbrt (~x) = ~(cbrt x), cbrt 0.0 = 0.0. *)
  fun cbrt x =
    if not (Real.isFinite x) then 0.0
    else if x < 0.0 then ~(Math.pow (~x, 1.0 / 3.0))
    else if x > 0.0 then Math.pow (x, 1.0 / 3.0)
    else 0.0

  (* IEC 61966-2-1 extended sRGB transfer function (CSS Color 4 section 10.2). *)
  fun srgbCompToLinear c =
    let
      val v = finiteOr0 c
      val sign = if v < 0.0 then ~1.0 else 1.0
      val av = Real.abs v
    in
      if av <= 0.04045 then v / 12.92
      else sign * Math.pow ((av + 0.055) / 1.055, 2.4)
    end

  fun linearCompToSrgb c =
    let
      val v = finiteOr0 c
      val sign = if v < 0.0 then ~1.0 else 1.0
      val av = Real.abs v
    in
      if av <= 0.0031308 then 12.92 * v
      else sign * (1.055 * Math.pow (av, 1.0 / 2.4) - 0.055)
    end

  fun makeColor (r, g, b, a) : t =
    {r = finiteOr0 r, g = finiteOr0 g, b = finiteOr0 b, a = clamp01 a}

  (* ---- Constants ---- *)

  val black : t = {r = 0.0, g = 0.0, b = 0.0, a = 1.0}
  val white : t = {r = 1.0, g = 1.0, b = 1.0, a = 1.0}
  val transparent : t = {r = 0.0, g = 0.0, b = 0.0, a = 0.0}

  (* ---- Comparison and alpha ---- *)

  fun approxEqual eps (c1 : t, c2 : t) =
    Real.abs (#r c1 - #r c2) <= eps
    andalso Real.abs (#g c1 - #g c2) <= eps
    andalso Real.abs (#b c1 - #b c2) <= eps
    andalso Real.abs (#a c1 - #a c2) <= eps

  fun alpha (c : t) = #a c

  fun withAlpha a ({r, g, b, ...} : t) : t =
    {r = r, g = g, b = b, a = clamp01 a}

  (* ---- sRGB and LinearRGB ---- *)

  fun fromSrgb ({r, g, b, a} : srgb) : t = makeColor (r, g, b, a)

  fun fromRgb8 (r, g, b) : t =
    {r = Real.fromInt (clampInt (0, 255, r)) / 255.0,
     g = Real.fromInt (clampInt (0, 255, g)) / 255.0,
     b = Real.fromInt (clampInt (0, 255, b)) / 255.0,
     a = 1.0}

  fun fromRgba8 (r, g, b, a) : t =
    {r = Real.fromInt (clampInt (0, 255, r)) / 255.0,
     g = Real.fromInt (clampInt (0, 255, g)) / 255.0,
     b = Real.fromInt (clampInt (0, 255, b)) / 255.0,
     a = clamp01 a}

  fun toSrgb (c : t) : srgb = c

  fun roundByte x =
    let
      val n = Real.floor (clamp01 x * 255.0 + 0.5)
    in
      clampInt (0, 255, n)
    end

  fun toSrgb8 ({r, g, b, a} : t) : srgb8 =
    {r = Word8.fromInt (roundByte r),
     g = Word8.fromInt (roundByte g),
     b = Word8.fromInt (roundByte b),
     a = Word8.fromInt (roundByte a)}

  fun toLinearRgb ({r, g, b, a} : t) : linear_rgb =
    {r = srgbCompToLinear r,
     g = srgbCompToLinear g,
     b = srgbCompToLinear b,
     a = a}

  fun fromLinearRgb ({r, g, b, a} : linear_rgb) : t =
    makeColor (linearCompToSrgb r, linearCompToSrgb g, linearCompToSrgb b, a)

  (* ---- HSL and HWB ---- *)

  fun hslChannel (h, s, l, n) =
    let
      val k = modPos (n + h / 30.0, 12.0)
      val amp = s * Real.min (l, 1.0 - l)
      val m = Real.max (~1.0, Real.min (Real.min (k - 3.0, 9.0 - k), 1.0))
    in
      l - amp * m
    end

  fun fromHsl ({h, s, l, a} : hsl) : t =
    let
      val h' = normHue h
      val s' = clamp01 s
      val l' = clamp01 l
    in
      makeColor (hslChannel (h', s', l', 0.0),
                 hslChannel (h', s', l', 8.0),
                 hslChannel (h', s', l', 4.0),
                 a)
    end

  fun rgbHue (r, g, b, mx, d) =
    if d <= 0.0 then 0.0
    else if Real.== (mx, r) then normHue (60.0 * ((g - b) / d))
    else if Real.== (mx, g) then normHue (60.0 * ((b - r) / d + 2.0))
    else normHue (60.0 * ((r - g) / d + 4.0))

  fun toHsl ({r, g, b, a} : t) : hsl =
    let
      val r' = clamp01 r
      val g' = clamp01 g
      val b' = clamp01 b
      val mx = Real.max (r', Real.max (g', b'))
      val mn = Real.min (r', Real.min (g', b'))
      val d = mx - mn
      val l = 0.5 * (mx + mn)
      val s =
        if d <= 0.0 orelse l <= 0.0 orelse l >= 1.0 then 0.0
        else clamp01 (d / (1.0 - Real.abs (2.0 * l - 1.0)))
      val h = rgbHue (r', g', b', mx, d)
    in
      {h = h, s = s, l = l, a = a}
    end

  fun fromHwb ({h, w, b, a} : hwb) : t =
    let
      val w' = clampMin0 w
      val b' = clampMin0 b
    in
      if w' + b' >= 1.0 then
        let val gray = clamp01 (w' / (w' + b'))
        in makeColor (gray, gray, gray, a) end
      else
        let
          val h' = normHue h
          val r0 = hslChannel (h', 1.0, 0.5, 0.0)
          val g0 = hslChannel (h', 1.0, 0.5, 8.0)
          val b0 = hslChannel (h', 1.0, 0.5, 4.0)
          val f = 1.0 - w' - b'
        in
          makeColor (r0 * f + w', g0 * f + w', b0 * f + w', a)
        end
    end

  fun toHwb ({r, g, b, a} : t) : hwb =
    let
      val r' = clamp01 r
      val g' = clamp01 g
      val b' = clamp01 b
      val mx = Real.max (r', Real.max (g', b'))
      val mn = Real.min (r', Real.min (g', b'))
      val d = mx - mn
      val h = rgbHue (r', g', b', mx, d)
    in
      {h = h, w = mn, b = 1.0 - mx, a = a}
    end

  (* ---- CIE XYZ D65, Bradford D65 <-> D50, CIE Lab, CIE LCH ---- *)

  (* Exact CSS Color 4 section 18 matrices (sRGB primaries + D65 white point). *)
  fun linRgbToXyzD65 (r, g, b) =
    (0.41239079926595923 * r + 0.357584339383878   * g + 0.1804807884018343  * b,
     0.21263900587151022 * r + 0.715168678767756   * g + 0.07219231536073371 * b,
     0.019330818715591818 * r + 0.11919477979462598 * g + 0.9505321522496607  * b)

  fun xyzD65ToLinRgb (x, y, z) =
    ( 3.2409699419045235  * x - 1.5373831775700944  * y - 0.4986107602930036   * z,
     ~0.9692436362808797  * x + 1.8759675015077204  * y + 0.041555057407175626 * z,
      0.05563007969699364 * x - 0.20397695888897652 * y + 1.0569715142428786   * z)

  (* CSS Color 4 section 18 Bradford chromatic adaptation D65 <-> D50. *)
  fun xyzD65ToD50 (x, y, z) =
    ( 1.0479297925449969   * x + 0.022946870601609624 * y - 0.050192266289205215 * z,
      0.029627808770055823 * x + 0.99043442675388     * y - 0.017073799063418806 * z,
     ~0.009243040646204504 * x + 0.015055191490298131 * y + 0.7518742814281372   * z)

  fun xyzD50ToD65 (x, y, z) =
    ( 0.955473421488075    * x - 0.02309845494876461  * y + 0.06325924320057065  * z,
     ~0.028369709333863725 * x + 1.0099953980813041   * y + 0.021041441191917313 * z,
      0.012314014864481974 * x - 0.020507649298898936 * y + 1.3303659262421237   * z)

  (* CSS Color 4 Display P3 linear -> XYZ D65. *)
  fun p3LinToXyzD65 (r, g, b) =
    (0.4865709486482161  * r + 0.26566769316909306 * g + 0.19821728523436247 * b,
     0.22897456406974875 * r + 0.6917385218365063  * g + 0.07928691409374498 * b,
     0.04511338185890263 * g + 1.0439443689009757  * b)

  val d50X = 0.3457 / 0.3585
  val d50Y = 1.0
  val d50Z = (1.0 - 0.3457 - 0.3585) / 0.3585
  val labEps = 216.0 / 24389.0
  val labKappa = 24389.0 / 27.0
  val labDelta = 6.0 / 29.0

  fun toXyzD65 (c : t) : xyz_d65 =
    let
      val {r, g, b, a} = toLinearRgb c
      val (x, y, z) = linRgbToXyzD65 (r, g, b)
    in
      {x = x, y = y, z = z, a = a}
    end

  fun fromXyzD65 ({x, y, z, a} : xyz_d65) : t =
    let
      val (r, g, b) = xyzD65ToLinRgb (finiteOr0 x, finiteOr0 y, finiteOr0 z)
    in
      fromLinearRgb {r = r, g = g, b = b, a = a}
    end

  fun toLab (c : t) : lab =
    let
      val {x, y, z, a} = toXyzD65 c
      val (x50, y50, z50) = xyzD65ToD50 (x, y, z)
      fun f t =
        if t > labEps then cbrt t
        else (labKappa * t + 16.0) / 116.0
      val fx = f (x50 / d50X)
      val fy = f (y50 / d50Y)
      val fz = f (z50 / d50Z)
    in
      {l = 116.0 * fy - 16.0,
       a = 500.0 * (fx - fy),
       b = 200.0 * (fy - fz),
       alpha = a}
    end

  fun fromLab ({l, a, b, alpha} : lab) : t =
    let
      val l' = finiteOr0 l
      val a' = finiteOr0 a
      val b' = finiteOr0 b
      val fy = (l' + 16.0) / 116.0
      val fx = a' / 500.0 + fy
      val fz = fy - b' / 200.0
      val xr = if fx > labDelta then fx * fx * fx else (116.0 * fx - 16.0) / labKappa
      val yr = if l' > 8.0 then fy * fy * fy else l' / labKappa
      val zr = if fz > labDelta then fz * fz * fz else (116.0 * fz - 16.0) / labKappa
      val (x, y, z) = xyzD50ToD65 (xr * d50X, yr * d50Y, zr * d50Z)
    in
      fromXyzD65 {x = x, y = y, z = z, a = alpha}
    end

  fun toLch (c : t) : lch =
    let
      val {l, a, b, alpha} = toLab c
      val ch = Math.sqrt (a * a + b * b)
      val h =
        if ch < 1e~7 then 0.0
        else normHue (Math.atan2 (b, a) * (180.0 / Math.pi))
    in
      {l = l, c = ch, h = h, a = alpha}
    end

  fun fromLch ({l, c, h, a} : lch) : t =
    let
      val ch = clampMin0 c
      val rad = normHue h * (Math.pi / 180.0)
    in
      fromLab {l = l, a = ch * Math.cos rad, b = ch * Math.sin rad, alpha = a}
    end

  (* ---- Oklab and Oklch (Bjorn Ottosson 2020) ---- *)

  fun toOklab (c : t) : oklab =
    let
      val {r, g, b, a} = toLinearRgb c
      val l = 0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b
      val m = 0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b
      val s = 0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b
      val l' = cbrt l
      val m' = cbrt m
      val s' = cbrt s
    in
      {l = 0.2104542553 * l' + 0.7936177850 * m' - 0.0040720468 * s',
       a = 1.9779984951 * l' - 2.4285922050 * m' + 0.4505937099 * s',
       b = 0.0259040371 * l' + 0.7827717662 * m' - 0.8086757660 * s',
       alpha = a}
    end

  fun fromOklab ({l, a, b, alpha} : oklab) : t =
    let
      val ll = finiteOr0 l
      val aa = finiteOr0 a
      val bb = finiteOr0 b
      (* Exact inverses of Ottosson's M2 and M1 for full double round-trip accuracy. *)
      val l' = 0.9999999984505197 * ll + 0.3963377921737678  * aa + 0.21580375806075883 * bb
      val m' = 1.0000000088817607 * ll - 0.10556134232365633 * aa - 0.0638541747717059  * bb
      val s' = 1.0000000546724106 * ll - 0.08948418209496574 * aa - 1.2914855378640917  * bb
      val lc = l' * l' * l'
      val mc = m' * m' * m'
      val sc = s' * s' * s'
      val r =  4.076741661347994    * lc - 3.3077115904081933 * mc + 0.23096992872942795 * sc
      val g = ~1.2684380040921763   * lc + 2.6097574006633715 * mc - 0.3413193963102196  * sc
      val bl = ~0.004196086541837074 * lc - 0.7034186144594495 * mc + 1.7076147009309446  * sc
    in
      fromLinearRgb {r = r, g = g, b = bl, a = alpha}
    end

  fun toOklch (c : t) : oklch =
    let
      val {l, a, b, alpha} = toOklab c
      val ch = Math.sqrt (a * a + b * b)
      val h =
        if ch < 1e~7 then 0.0
        else normHue (Math.atan2 (b, a) * (180.0 / Math.pi))
    in
      {l = l, c = ch, h = h, a = alpha}
    end

  fun fromOklch ({l, c, h, a} : oklch) : t =
    let
      val ch = clampMin0 c
      val rad = normHue h * (Math.pi / 180.0)
    in
      fromOklab {l = l, a = ch * Math.cos rad, b = ch * Math.sin rad, alpha = a}
    end

  (* ---- Device CMYK ---- *)

  fun fromCmyk ({c, m, y, k, a} : cmyk) : t =
    let
      val c' = clamp01 c
      val m' = clamp01 m
      val y' = clamp01 y
      val k' = clamp01 k
      val nk = 1.0 - k'
    in
      makeColor ((1.0 - c') * nk, (1.0 - m') * nk, (1.0 - y') * nk, a)
    end

  fun toCmyk ({r, g, b, a} : t) : cmyk =
    let
      val r' = clamp01 r
      val g' = clamp01 g
      val b' = clamp01 b
      val mx = Real.max (r', Real.max (g', b'))
      val k = 1.0 - mx
    in
      if mx <= 1e~12 then
        {c = 0.0, m = 0.0, y = 0.0, k = 1.0, a = a}
      else
        let
          val inv = 1.0 / mx
        in
          {c = clamp01 ((mx - r') * inv),
           m = clamp01 ((mx - g') * inv),
           y = clamp01 ((mx - b') * inv),
           k = clamp01 k,
           a = a}
        end
    end

  (* ---- Named colors ---- *)

  fun named (name : string) : t option =
    case ColorNames.lookup name of
      NONE => NONE
    | SOME (r, g, b, a) => SOME (fromRgba8 (r, g, b, a))

  val namedList : (string * t) list =
    Vector.foldr
      (fn ((name, r, g, b), acc) => (name, fromRgb8 (r, g, b)) :: acc)
      []
      ColorNames.entries

  (* ---- Lexical helpers ---- *)

  fun isWs c =
    c = #" " orelse c = #"\t" orelse c = #"\n" orelse c = #"\r" orelse c = #"\f"

  fun isDigit c = c >= #"0" andalso c <= #"9"

  fun isAlpha c =
    (c >= #"a" andalso c <= #"z") orelse (c >= #"A" andalso c <= #"Z")

  fun lowerAscii c =
    if c >= #"A" andalso c <= #"Z" then Char.chr (Char.ord c + 32) else c

  fun lowerString s =
    CharVector.tabulate (String.size s, fn i => lowerAscii (String.sub (s, i)))

  fun trimWs s =
    let
      val n = String.size s
      fun left i =
        if i < n andalso isWs (String.sub (s, i)) then left (i + 1) else i
      fun right i =
        if i > 0 andalso isWs (String.sub (s, i - 1)) then right (i - 1) else i
      val a = left 0
      val b = right n
    in
      if b <= a then "" else String.substring (s, a, b - a)
    end

  fun hexDigit c =
    let val k = Char.ord c
    in
      if k >= 48 andalso k <= 57 then SOME (k - 48)
      else if k >= 65 andalso k <= 70 then SOME (k - 55)
      else if k >= 97 andalso k <= 102 then SOME (k - 87)
      else NONE
    end

  fun fromHex (raw : string) : t option =
    let
      val s = trimWs raw
      val n = String.size s
      fun d i = hexDigit (String.sub (s, i))
      fun byte2 (i, j) =
        case (d i, d j) of
          (SOME hi, SOME lo) => SOME (hi * 16 + lo)
        | _ => NONE
      fun dup1 i =
        case d i of
          SOME v => SOME (v * 17)
        | NONE => NONE
    in
      if n < 4 orelse String.sub (s, 0) <> #"#" then NONE
      else
        case n of
          4 =>
            (case (dup1 1, dup1 2, dup1 3) of
               (SOME r, SOME g, SOME b) => SOME (fromRgb8 (r, g, b))
             | _ => NONE)
        | 5 =>
            (case (dup1 1, dup1 2, dup1 3, dup1 4) of
               (SOME r, SOME g, SOME b, SOME a) =>
                 SOME (fromRgba8 (r, g, b, Real.fromInt a / 255.0))
             | _ => NONE)
        | 7 =>
            (case (byte2 (1, 2), byte2 (3, 4), byte2 (5, 6)) of
               (SOME r, SOME g, SOME b) => SOME (fromRgb8 (r, g, b))
             | _ => NONE)
        | 9 =>
            (case (byte2 (1, 2), byte2 (3, 4), byte2 (5, 6), byte2 (7, 8)) of
               (SOME r, SOME g, SOME b, SOME a) =>
                 SOME (fromRgba8 (r, g, b, Real.fromInt a / 255.0))
             | _ => NONE)
        | _ => NONE
    end

  (* ---- CSS Color 3 and 4 functional parser ---- *)

  datatype tok =
      TComma
    | TSlash
    | TNum of real
    | TPct of real
    | TDim of real * string
    | TIdent of string

  fun isDelimOrEnd (s, n, i) =
    i >= n
    orelse let val c = String.sub (s, i)
           in isWs c orelse c = #"," orelse c = #"/" end

  fun isNumberStart (s, n, i) =
    if i >= n then false
    else
      let val c = String.sub (s, i)
      in
        if isDigit c then true
        else if c = #"." then i + 1 < n andalso isDigit (String.sub (s, i + 1))
        else if c = #"+" orelse c = #"-" then
          (i + 1 < n andalso isDigit (String.sub (s, i + 1)))
          orelse (i + 2 < n andalso String.sub (s, i + 1) = #"."
                  andalso isDigit (String.sub (s, i + 2)))
        else false
      end

  fun scanDigits (s, n, i) =
    if i < n andalso isDigit (String.sub (s, i)) then scanDigits (s, n, i + 1)
    else i

  (* Scans a CSS <number> starting at i; returns SOME (value, nextIndex). *)
  fun scanNumber (s, n, i) =
    let
      val j0 =
        if i < n andalso (String.sub (s, i) = #"+" orelse String.sub (s, i) = #"-")
        then i + 1 else i
      val j1 = scanDigits (s, n, j0)
      val j2 =
        if j1 < n andalso String.sub (s, j1) = #"."
           andalso j1 + 1 < n andalso isDigit (String.sub (s, j1 + 1))
        then scanDigits (s, n, j1 + 1)
        else j1
      val j3 =
        if j2 < n andalso (String.sub (s, j2) = #"e" orelse String.sub (s, j2) = #"E") then
          let
            val k0 =
              if j2 + 1 < n
                 andalso (String.sub (s, j2 + 1) = #"+" orelse String.sub (s, j2 + 1) = #"-")
              then j2 + 2 else j2 + 1
            val k1 = scanDigits (s, n, k0)
          in
            if k1 > k0 then k1 else j2
          end
        else j2
      val slice = String.substring (s, i, j3 - i)
    in
      case Real.fromString slice of
        SOME v => if Real.isFinite v then SOME (v, j3) else NONE
      | NONE => NONE
    end

  fun scanIdentChars (s, n, i) =
    if i < n then
      let val c = String.sub (s, i)
      in
        if isAlpha c orelse isDigit c orelse c = #"-" then
          scanIdentChars (s, n, i + 1)
        else i
      end
    else i

  fun scanAlphaChars (s, n, i) =
    if i < n andalso isAlpha (String.sub (s, i)) then scanAlphaChars (s, n, i + 1)
    else i

  fun tokenizeArgs (s : string) : tok list option =
    let
      val n = String.size s
      fun skipWs i =
        if i < n andalso isWs (String.sub (s, i)) then skipWs (i + 1) else i
      fun go (i, acc) =
        let val i = skipWs i
        in
          if i >= n then SOME (List.rev acc)
          else
            let val c = String.sub (s, i)
            in
              if c = #"," then go (i + 1, TComma :: acc)
              else if c = #"/" then go (i + 1, TSlash :: acc)
              else if isNumberStart (s, n, i) then
                (case scanNumber (s, n, i) of
                   NONE => NONE
                 | SOME (v, j) =>
                     if j < n andalso String.sub (s, j) = #"%" then
                       if isDelimOrEnd (s, n, j + 1) then
                         go (j + 1, TPct v :: acc)
                       else NONE
                     else if j < n andalso isAlpha (String.sub (s, j)) then
                       let val k = scanAlphaChars (s, n, j)
                       in
                         if isDelimOrEnd (s, n, k) then
                           let val u = lowerString (String.substring (s, j, k - j))
                           in go (k, TDim (v, u) :: acc) end
                         else NONE
                       end
                     else if isDelimOrEnd (s, n, j) then
                       go (j, TNum v :: acc)
                     else NONE)
              else if isAlpha c then
                let val k = scanIdentChars (s, n, i)
                in
                  if isDelimOrEnd (s, n, k) then
                    let val id = lowerString (String.substring (s, i, k - i))
                    in go (k, TIdent id :: acc) end
                  else NONE
                end
              else NONE
            end
        end
    in
      go (0, [])
    end

  fun parseAngle tok =
    case tok of
      TNum v => SOME v
    | TDim (v, "deg") => SOME v
    | TDim (v, "grad") => SOME (v * 0.9)
    | TDim (v, "rad") => SOME (v * (180.0 / Math.pi))
    | TDim (v, "turn") => SOME (v * 360.0)
    | _ => NONE

  fun parseHueModern tok =
    case tok of
      TIdent "none" => SOME 0.0
    | _ => parseAngle tok

  fun parseAlphaLegacy tok =
    case tok of
      TNum v => SOME (clamp01 v)
    | TPct v => SOME (clamp01 (v / 100.0))
    | _ => NONE

  fun parseAlphaModern tok =
    case tok of
      TIdent "none" => SOME 0.0
    | _ => parseAlphaLegacy tok

  (* Split modern 3-component (+ optional / alpha) token list. *)
  fun splitModern3 toks =
    case toks of
      [t1, t2, t3] => SOME (t1, t2, t3, NONE)
    | [t1, t2, t3, TSlash, ta] => SOME (t1, t2, t3, SOME ta)
    | _ => NONE

  (* Split legacy comma-separated 3-or-4 component token list. *)
  fun splitLegacy34 toks =
    case toks of
      [t1, TComma, t2, TComma, t3] => SOME (t1, t2, t3, NONE)
    | [t1, TComma, t2, TComma, t3, TComma, ta] => SOME (t1, t2, t3, SOME ta)
    | _ => NONE

  fun parseRgbArgs toks =
    let
      fun legacy () =
        case splitLegacy34 toks of
          NONE => NONE
        | SOME (t1, t2, t3, optA) =>
            let
              val rgbOpt =
                case (t1, t2, t3) of
                  (TNum r, TNum g, TNum b) =>
                    SOME (clamp01 (r / 255.0), clamp01 (g / 255.0), clamp01 (b / 255.0))
                | (TPct r, TPct g, TPct b) =>
                    SOME (clamp01 (r / 100.0), clamp01 (g / 100.0), clamp01 (b / 100.0))
                | _ => NONE
              val aOpt =
                case optA of
                  NONE => SOME 1.0
                | SOME ta => parseAlphaLegacy ta
            in
              case (rgbOpt, aOpt) of
                (SOME (r, g, b), SOME a) => SOME (makeColor (r, g, b, a))
              | _ => NONE
            end
      fun modern () =
        case splitModern3 toks of
          NONE => NONE
        | SOME (t1, t2, t3, optA) =>
            let
              fun comp tok =
                case tok of
                  TNum v => SOME (clamp01 (v / 255.0))
                | TPct v => SOME (clamp01 (v / 100.0))
                | TIdent "none" => SOME 0.0
                | _ => NONE
              val aOpt =
                case optA of
                  NONE => SOME 1.0
                | SOME ta => parseAlphaModern ta
            in
              case (comp t1, comp t2, comp t3, aOpt) of
                (SOME r, SOME g, SOME b, SOME a) => SOME (makeColor (r, g, b, a))
              | _ => NONE
            end
    in
      case legacy () of
        SOME c => SOME c
      | NONE => modern ()
    end

  fun parseHslArgs toks =
    let
      fun legacy () =
        case splitLegacy34 toks of
          NONE => NONE
        | SOME (th, ts, tl, optA) =>
            let
              val aOpt =
                case optA of
                  NONE => SOME 1.0
                | SOME ta => parseAlphaLegacy ta
            in
              case (parseAngle th, ts, tl, aOpt) of
                (SOME h, TPct s, TPct l, SOME a) =>
                  SOME (fromHsl {h = h, s = clamp01 (s / 100.0), l = clamp01 (l / 100.0), a = a})
              | _ => NONE
            end
      fun modern () =
        case splitModern3 toks of
          NONE => NONE
        | SOME (th, ts, tl, optA) =>
            let
              fun pctOrNum tok =
                case tok of
                  TPct v => SOME (clamp01 (v / 100.0))
                | TNum v => SOME (clamp01 (v / 100.0))
                | TIdent "none" => SOME 0.0
                | _ => NONE
              val aOpt =
                case optA of
                  NONE => SOME 1.0
                | SOME ta => parseAlphaModern ta
            in
              case (parseHueModern th, pctOrNum ts, pctOrNum tl, aOpt) of
                (SOME h, SOME s, SOME l, SOME a) =>
                  SOME (fromHsl {h = h, s = s, l = l, a = a})
              | _ => NONE
            end
    in
      case legacy () of
        SOME c => SOME c
      | NONE => modern ()
    end

  fun parseHwbArgs toks =
    case splitModern3 toks of
      NONE => NONE
    | SOME (th, tw, tb, optA) =>
        let
          fun wb tok =
            case tok of
              TPct v => SOME (clampMin0 (v / 100.0))
            | TNum v => SOME (clampMin0 (v / 100.0))
            | TIdent "none" => SOME 0.0
            | _ => NONE
          val aOpt =
            case optA of
              NONE => SOME 1.0
            | SOME ta => parseAlphaModern ta
        in
          case (parseHueModern th, wb tw, wb tb, aOpt) of
            (SOME h, SOME w, SOME b, SOME a) =>
              SOME (fromHwb {h = h, w = w, b = b, a = a})
          | _ => NONE
        end

  fun parseLabArgs toks =
    case splitModern3 toks of
      NONE => NONE
    | SOME (tl, ta, tb, optAlpha) =>
        let
          fun compL tok =
            case tok of
              TNum v => SOME (clampRange (0.0, 100.0, v))
            | TPct v => SOME (clampRange (0.0, 100.0, v))
            | TIdent "none" => SOME 0.0
            | _ => NONE
          fun compAB tok =
            case tok of
              TNum v => SOME v
            | TPct v => SOME (v * 1.25)
            | TIdent "none" => SOME 0.0
            | _ => NONE
          val alphaOpt =
            case optAlpha of
              NONE => SOME 1.0
            | SOME tok => parseAlphaModern tok
        in
          case (compL tl, compAB ta, compAB tb, alphaOpt) of
            (SOME l, SOME a, SOME b, SOME al) =>
              SOME (fromLab {l = l, a = a, b = b, alpha = al})
          | _ => NONE
        end

  fun parseLchArgs toks =
    case splitModern3 toks of
      NONE => NONE
    | SOME (tl, tc, th, optAlpha) =>
        let
          fun compL tok =
            case tok of
              TNum v => SOME (clampRange (0.0, 100.0, v))
            | TPct v => SOME (clampRange (0.0, 100.0, v))
            | TIdent "none" => SOME 0.0
            | _ => NONE
          fun compC tok =
            case tok of
              TNum v => SOME (clampMin0 v)
            | TPct v => SOME (clampMin0 (v * 1.5))
            | TIdent "none" => SOME 0.0
            | _ => NONE
          val alphaOpt =
            case optAlpha of
              NONE => SOME 1.0
            | SOME tok => parseAlphaModern tok
        in
          case (compL tl, compC tc, parseHueModern th, alphaOpt) of
            (SOME l, SOME ch, SOME h, SOME al) =>
              SOME (fromLch {l = l, c = ch, h = h, a = al})
          | _ => NONE
        end

  fun parseOklabArgs toks =
    case splitModern3 toks of
      NONE => NONE
    | SOME (tl, ta, tb, optAlpha) =>
        let
          fun compL tok =
            case tok of
              TNum v => SOME (clamp01 v)
            | TPct v => SOME (clamp01 (v / 100.0))
            | TIdent "none" => SOME 0.0
            | _ => NONE
          fun compAB tok =
            case tok of
              TNum v => SOME v
            | TPct v => SOME (v * 0.004)
            | TIdent "none" => SOME 0.0
            | _ => NONE
          val alphaOpt =
            case optAlpha of
              NONE => SOME 1.0
            | SOME tok => parseAlphaModern tok
        in
          case (compL tl, compAB ta, compAB tb, alphaOpt) of
            (SOME l, SOME a, SOME b, SOME al) =>
              SOME (fromOklab {l = l, a = a, b = b, alpha = al})
          | _ => NONE
        end

  fun parseOklchArgs toks =
    case splitModern3 toks of
      NONE => NONE
    | SOME (tl, tc, th, optAlpha) =>
        let
          fun compL tok =
            case tok of
              TNum v => SOME (clamp01 v)
            | TPct v => SOME (clamp01 (v / 100.0))
            | TIdent "none" => SOME 0.0
            | _ => NONE
          fun compC tok =
            case tok of
              TNum v => SOME (clampMin0 v)
            | TPct v => SOME (clampMin0 (v * 0.004))
            | TIdent "none" => SOME 0.0
            | _ => NONE
          val alphaOpt =
            case optAlpha of
              NONE => SOME 1.0
            | SOME tok => parseAlphaModern tok
        in
          case (compL tl, compC tc, parseHueModern th, alphaOpt) of
            (SOME l, SOME ch, SOME h, SOME al) =>
              SOME (fromOklch {l = l, c = ch, h = h, a = al})
          | _ => NONE
        end

  fun parseColorFnArgs toks =
    let
      fun comp tok =
        case tok of
          TNum v => SOME v
        | TPct v => SOME (v / 100.0)
        | TIdent "none" => SOME 0.0
        | _ => NONE
      val parsed =
        case toks of
          [TIdent space, t1, t2, t3] => SOME (space, t1, t2, t3, NONE)
        | [TIdent space, t1, t2, t3, TSlash, ta] => SOME (space, t1, t2, t3, SOME ta)
        | _ => NONE
    in
      case parsed of
        NONE => NONE
      | SOME (space, t1, t2, t3, optA) =>
          let
            val aOpt =
              case optA of
                NONE => SOME 1.0
              | SOME ta => parseAlphaModern ta
          in
            case (comp t1, comp t2, comp t3, aOpt) of
              (SOME c1, SOME c2, SOME c3, SOME a) =>
                (case space of
                   "srgb" => SOME (fromSrgb {r = c1, g = c2, b = c3, a = a})
                 | "srgb-linear" => SOME (fromLinearRgb {r = c1, g = c2, b = c3, a = a})
                 | "xyz" => SOME (fromXyzD65 {x = c1, y = c2, z = c3, a = a})
                 | "xyz-d65" => SOME (fromXyzD65 {x = c1, y = c2, z = c3, a = a})
                 | "xyz-d50" =>
                     let val (x, y, z) = xyzD50ToD65 (c1, c2, c3)
                     in SOME (fromXyzD65 {x = x, y = y, z = z, a = a}) end
                 | "display-p3" =>
                     let
                       val (x, y, z) =
                         p3LinToXyzD65 (srgbCompToLinear c1,
                                        srgbCompToLinear c2,
                                        srgbCompToLinear c3)
                     in SOME (fromXyzD65 {x = x, y = y, z = z, a = a}) end
                 | _ => NONE)
            | _ => NONE
          end
    end

  fun findLParen (s, n) =
    let
      fun go i =
        if i >= n then NONE
        else if String.sub (s, i) = #"(" then SOME i
        else go (i + 1)
    in
      go 0
    end

  fun allAlpha (s, a, b) =
    let
      fun go i =
        if i >= b then true
        else if isAlpha (String.sub (s, i)) then go (i + 1)
        else false
    in
      b > a andalso go a
    end

  fun parse (raw : string) : t option =
    let
      val s = trimWs raw
      val n = String.size s
    in
      if n = 0 then NONE
      else if String.sub (s, 0) = #"#" then fromHex s
      else
        case findLParen (s, n) of
          NONE => named s
        | SOME lp =>
            if String.sub (s, n - 1) <> #")" orelse not (allAlpha (s, 0, lp)) then
              NONE
            else
              let
                val fnName = lowerString (String.substring (s, 0, lp))
                val body = String.substring (s, lp + 1, n - lp - 2)
              in
                case tokenizeArgs body of
                  NONE => NONE
                | SOME toks =>
                    (case fnName of
                       "rgb" => parseRgbArgs toks
                     | "rgba" => parseRgbArgs toks
                     | "hsl" => parseHslArgs toks
                     | "hsla" => parseHslArgs toks
                     | "hwb" => parseHwbArgs toks
                     | "lab" => parseLabArgs toks
                     | "lch" => parseLchArgs toks
                     | "oklab" => parseOklabArgs toks
                     | "oklch" => parseOklchArgs toks
                     | "color" => parseColorFnArgs toks
                     | _ => NONE)
              end
    end

  (* ---- Formatters (strict ASCII '-', never SML '~') ---- *)

  val hexChars = "0123456789abcdef"

  fun hexNibble n = String.sub (hexChars, clampInt (0, 15, n))

  fun byteToHex b =
    let val v = Word8.toInt b
    in String.implode [hexNibble (v div 16), hexNibble (v mod 16)] end

  fun fmtReal (decimals : int) (x : real) : string =
    if not (Real.isFinite x) then "0"
    else
      let
        val halfStep = 0.5 * Math.pow (10.0, Real.fromInt (~decimals))
      in
        if Real.abs x < halfStep then "0"
        else
          let
            val neg = x < 0.0
            val ax = Real.abs x
            val raw = Real.fmt (StringCvt.FIX (SOME decimals)) ax
            val len = String.size raw
            fun hasDot i =
              if i >= len then false
              else if String.sub (raw, i) = #"." then true
              else hasDot (i + 1)
            val trimmed =
              if hasDot 0 then
                let
                  fun stripZeros i =
                    if i > 0 andalso String.sub (raw, i - 1) = #"0" then
                      stripZeros (i - 1)
                    else i
                  val j = stripZeros len
                  val k =
                    if j > 0 andalso String.sub (raw, j - 1) = #"." then j - 1
                    else j
                in
                  String.substring (raw, 0, k)
                end
              else raw
          in
            if trimmed = "0" then "0"
            else if neg then "-" ^ trimmed
            else trimmed
          end
      end

  fun toHex6 (c : t) : string =
    let val {r, g, b, ...} = toSrgb8 c
    in "#" ^ byteToHex r ^ byteToHex g ^ byteToHex b end

  fun toHex (c : t) : string =
    let val {r, g, b, a} = toSrgb8 c
    in
      if Word8.toInt a = 255 then
        "#" ^ byteToHex r ^ byteToHex g ^ byteToHex b
      else
        "#" ^ byteToHex r ^ byteToHex g ^ byteToHex b ^ byteToHex a
    end

  fun toCss3 (c : t) : string =
    let
      val a = clamp01 (#a c)
    in
      if a >= 1.0 - 1e~9 then toHex6 c
      else
        let val {r, g, b, ...} = toSrgb8 c
        in
          "rgba(" ^ Int.toString (Word8.toInt r) ^ ", "
          ^ Int.toString (Word8.toInt g) ^ ", "
          ^ Int.toString (Word8.toInt b) ^ ", "
          ^ fmtReal 4 a ^ ")"
        end
    end

  fun toCss4 (c : t) : string =
    let
      val {r, g, b, a} = c
      val inGamut =
        r >= ~1e~9 andalso r <= 1.0 + 1e~9
        andalso g >= ~1e~9 andalso g <= 1.0 + 1e~9
        andalso b >= ~1e~9 andalso b <= 1.0 + 1e~9
      val r8 = roundByte r
      val g8 = roundByte g
      val b8 = roundByte b
      val a8 = roundByte a
      val closeByte =
        inGamut
        andalso Real.abs (r - Real.fromInt r8 / 255.0) <= 1e~4
        andalso Real.abs (g - Real.fromInt g8 / 255.0) <= 1e~4
        andalso Real.abs (b - Real.fromInt b8 / 255.0) <= 1e~4
      val opaque = a >= 1.0 - 1e~9
      val closeAlphaByte = Real.abs (a - Real.fromInt a8 / 255.0) <= 1e~4
    in
      if closeByte andalso opaque then
        if r8 mod 17 = 0 andalso g8 mod 17 = 0 andalso b8 mod 17 = 0 then
          String.implode [#"#", hexNibble (r8 div 17), hexNibble (g8 div 17), hexNibble (b8 div 17)]
        else
          "#" ^ byteToHex (Word8.fromInt r8) ^ byteToHex (Word8.fromInt g8) ^ byteToHex (Word8.fromInt b8)
      else if closeByte andalso closeAlphaByte then
        if r8 mod 17 = 0 andalso g8 mod 17 = 0 andalso b8 mod 17 = 0 andalso a8 mod 17 = 0 then
          String.implode [#"#", hexNibble (r8 div 17), hexNibble (g8 div 17),
                          hexNibble (b8 div 17), hexNibble (a8 div 17)]
        else
          "#" ^ byteToHex (Word8.fromInt r8) ^ byteToHex (Word8.fromInt g8)
          ^ byteToHex (Word8.fromInt b8) ^ byteToHex (Word8.fromInt a8)
      else if closeByte then
        "rgb(" ^ Int.toString r8 ^ " " ^ Int.toString g8 ^ " " ^ Int.toString b8
        ^ " / " ^ fmtReal 4 a ^ ")"
      else if opaque then
        "color(srgb " ^ fmtReal 5 r ^ " " ^ fmtReal 5 g ^ " " ^ fmtReal 5 b ^ ")"
      else
        "color(srgb " ^ fmtReal 5 r ^ " " ^ fmtReal 5 g ^ " " ^ fmtReal 5 b
        ^ " / " ^ fmtReal 4 a ^ ")"
    end

  fun toOklchCss (c : t) : string =
    let
      val {l, c = ch, h, a} = toOklch c
      val body = fmtReal 5 l ^ " " ^ fmtReal 5 ch ^ " " ^ fmtReal 4 h
    in
      if a >= 1.0 - 1e~9 then "oklch(" ^ body ^ ")"
      else "oklch(" ^ body ^ " / " ^ fmtReal 4 a ^ ")"
    end

  fun toSvg1_1 (c : t) : {color : string, opacity : real option} =
    let val a = clamp01 (#a c)
    in
      {color = toHex6 c,
       opacity = if a >= 1.0 - 1e~9 then NONE else SOME a}
    end

  (* ---- WCAG 2.1 relative luminance and contrast ---- *)

  fun luminance ({r, g, b, ...} : t) : real =
    let
      val rl = srgbCompToLinear (clamp01 r)
      val gl = srgbCompToLinear (clamp01 g)
      val bl = srgbCompToLinear (clamp01 b)
    in
      clamp01 (0.2126 * rl + 0.7152 * gl + 0.0722 * bl)
    end

  fun contrastRatio (c1 : t, c2 : t) : real =
    let
      val l1 = luminance c1
      val l2 = luminance c2
      val hi = Real.max (l1, l2)
      val lo = Real.min (l1, l2)
    in
      (hi + 0.05) / (lo + 0.05)
    end

  fun bestTextColor (bg : t) : t =
    if contrastRatio (bg, black) >= contrastRatio (bg, white) then black
    else white
end
