(* CSS Color Level 3 and Level 4 color spaces, conversions, lexical parsing,
   profile-aware formatting, and WCAG 2.1 contrast metrics.

   Values of type `t` are immutable colors stored in extended sRGB with an
   alpha channel clamped to `[0, 1]`, preserving wide-gamut conversions across
   `LinearRGB`, `CIE XYZ D65`, `CIE Lab` and `LCH` (D50), `Oklab`, and `Oklch`.
   All formatters emit ASCII `-` rather than SML `~` for negative numbers.

   Area: Graphics *)
signature COLOR =
sig
  (* ---- Types ---- *)

  (* An immutable color stored canonically in extended sRGB with alpha. *)
  type t

  (* Gamma-encoded sRGB channels (`r`, `g`, `b` nominally in `[0, 1]`, extended
     for wide-gamut round-trips) and alpha `a` in `[0, 1]`. *)
  type srgb = {r : real, g : real, b : real, a : real}

  (* Clamped 8-bit unsigned sRGB channels and alpha (`0w0`..`0w255`). *)
  type srgb8 = {r : Word8.word, g : Word8.word, b : Word8.word, a : Word8.word}

  (* Linear-light sRGB channels under the IEC 61966-2-1 transfer function and
     alpha `a` in `[0, 1]`. *)
  type linear_rgb = {r : real, g : real, b : real, a : real}

  (* Cylindrical HSL coordinates: hue `h` in `[0, 360)` degrees, saturation `s`
     and lightness `l` in `[0, 1]`, and alpha `a` in `[0, 1]`. *)
  type hsl = {h : real, s : real, l : real, a : real}

  (* Cylindrical HWB coordinates: hue `h` in `[0, 360)` degrees, whiteness `w`
     and blackness `b` in `[0, 1]`, and alpha `a` in `[0, 1]`. *)
  type hwb = {h : real, w : real, b : real, a : real}

  (* CIE 1931 XYZ tristimulus coordinates relative to the D65 white point
     (`Y = 1` for white) and alpha `a` in `[0, 1]`. *)
  type xyz_d65 = {x : real, y : real, z : real, a : real}

  (* CIE L*a*b* coordinates (D50 adapted per CSS Color 4): `l` in `[0, 100]`,
     opponent axes `a` and `b`, and `alpha` in `[0, 1]`. *)
  type lab = {l : real, a : real, b : real, alpha : real}

  (* Polar CIE LCH coordinates (D50): lightness `l` in `[0, 100]`, chroma
     `c >= 0`, hue `h` in `[0, 360)` degrees, and alpha `a` in `[0, 1]`. *)
  type lch = {l : real, c : real, h : real, a : real}

  (* Bjorn Ottosson's perceptual Oklab coordinates: lightness `l` in `[0, 1]`,
     opponent axes `a` and `b`, and `alpha` in `[0, 1]`. *)
  type oklab = {l : real, a : real, b : real, alpha : real}

  (* Polar Oklch coordinates: lightness `l` in `[0, 1]`, chroma `c >= 0`, hue
     `h` in `[0, 360)` degrees, and alpha `a` in `[0, 1]`. *)
  type oklch = {l : real, c : real, h : real, a : real}

  (* Device CMYK channels `c`, `m`, `y`, `k` in `[0, 1]` and alpha `a` in
     `[0, 1]`. *)
  type cmyk = {c : real, m : real, y : real, k : real, a : real}

  (* ---- Comparison ---- *)

  (* `approxEqual eps (c1, c2)` is whether every sRGB and alpha channel of `c1`
     and `c2` differs by at most `eps`.

     Example: `approxEqual 1e~6 (black, fromRgb8 (0, 0, 0))` *)
  val approxEqual : real -> t * t -> bool

  (* ---- Constructors ---- *)

  (* `fromSrgb c` builds a color from extended sRGB coordinates and alpha.

     Example: `toHex (fromSrgb {r = 1.0, g = 0.0, b = 0.5, a = 1.0}) = "#ff0080"` *)
  val fromSrgb : srgb -> t

  (* `fromRgb8 (r, g, b)` builds an opaque color from integer sRGB bytes
     clamped to `0..255`.

     Example: `toHex (fromRgb8 (102, 51, 153)) = "#663399"` *)
  val fromRgb8 : int * int * int -> t

  (* `fromRgba8 (r, g, b, a)` builds a color from integer sRGB bytes clamped to
     `0..255` and alpha clamped to `[0, 1]`.

     Example: `toHex (fromRgba8 (255, 0, 0, 0.0)) = "#ff000000"` *)
  val fromRgba8 : int * int * int * real -> t

  (* `fromLinearRgb c` converts linear-light sRGB coordinates to a color via
     the IEC 61966-2-1 transfer function.

     Example: `approxEqual 1e~6 (fromLinearRgb {r = 1.0, g = 1.0, b = 1.0, a = 1.0}, white)` *)
  val fromLinearRgb : linear_rgb -> t

  (* `fromHsl c` converts cylindrical HSL coordinates to a color.

     Example: `toHex (fromHsl {h = 120.0, s = 1.0, l = 0.5, a = 1.0}) = "#00ff00"` *)
  val fromHsl : hsl -> t

  (* `fromHwb c` converts cylindrical HWB coordinates to a color.

     Example: `toHex (fromHwb {h = 240.0, w = 0.0, b = 0.0, a = 1.0}) = "#0000ff"` *)
  val fromHwb : hwb -> t

  (* `fromXyzD65 c` converts CIE 1931 XYZ (D65) tristimulus coordinates to a
     color using the CSS Color 4 matrix. *)
  val fromXyzD65 : xyz_d65 -> t

  (* `fromLab c` converts CIE Lab (D50) coordinates to a color via Bradford
     chromatic adaptation to D65.

     Example: `approxEqual 1e~4 (fromLab {l = 100.0, a = 0.0, b = 0.0, alpha = 1.0}, white)` *)
  val fromLab : lab -> t

  (* `fromLch c` converts polar CIE LCH (D50) coordinates to a color. *)
  val fromLch : lch -> t

  (* `fromOklab c` converts Oklab coordinates to a color.

     Example: `approxEqual 1e~5 (fromOklab {l = 0.0, a = 0.0, b = 0.0, alpha = 1.0}, black)` *)
  val fromOklab : oklab -> t

  (* `fromOklch c` converts polar Oklch coordinates to a color.

     Example: `approxEqual 1e~4 (fromOklch {l = 1.0, c = 0.0, h = 0.0, a = 1.0}, white)` *)
  val fromOklch : oklch -> t

  (* `fromCmyk c` converts device CMYK coordinates to a color.

     Example: `toHex (fromCmyk {c = 1.0, m = 0.0, y = 0.0, k = 0.0, a = 1.0}) = "#00ffff"` *)
  val fromCmyk : cmyk -> t

  (* ---- Conversions ---- *)

  (* `toSrgb c` returns the extended sRGB coordinates and alpha of `c`. *)
  val toSrgb : t -> srgb

  (* `toSrgb8 c` clamps `c` to `[0, 1]` and rounds each channel to an 8-bit
     unsigned byte.

     Example: `#r (toSrgb8 white) = 0w255` *)
  val toSrgb8 : t -> srgb8

  (* `toLinearRgb c` converts `c` to linear-light sRGB using the IEC 61966-2-1
     threshold `0.04045`. *)
  val toLinearRgb : t -> linear_rgb

  (* `toHsl c` converts `c` (clamped to the sRGB gamut) to HSL. *)
  val toHsl : t -> hsl

  (* `toHwb c` converts `c` (clamped to the sRGB gamut) to HWB. *)
  val toHwb : t -> hwb

  (* `toXyzD65 c` converts `c` to CIE 1931 XYZ under the D65 white point. *)
  val toXyzD65 : t -> xyz_d65

  (* `toLab c` converts `c` to CIE Lab (D50) using CSS Color 4 matrices. *)
  val toLab : t -> lab

  (* `toLch c` converts `c` to polar CIE LCH (D50) with hue in `[0, 360)`. *)
  val toLch : t -> lch

  (* `toOklab c` converts `c` to Bjorn Ottosson's Oklab space. *)
  val toOklab : t -> oklab

  (* `toOklch c` converts `c` to polar Oklch with hue in `[0, 360)`. *)
  val toOklch : t -> oklch

  (* `toCmyk c` converts `c` (clamped to the sRGB gamut) to device CMYK. *)
  val toCmyk : t -> cmyk

  (* ---- Alpha ---- *)

  (* `alpha c` returns the alpha channel of `c` in `[0, 1]`.

     Example: `Real.== (alpha transparent, 0.0)` *)
  val alpha : t -> real

  (* `withAlpha a c` returns `c` with its alpha replaced by `a` clamped to
     `[0, 1]`.

     Example: `Real.== (alpha (withAlpha 0.25 black), 0.25)` *)
  val withAlpha : real -> t -> t

  (* ---- Named colors ---- *)

  (* `named name` looks up a CSS Color 4 / SVG 1.1 named color (all 148 named
     colors plus `"transparent"`), case-insensitively in ASCII.

     Example: `Option.map toHex (named "RebeccaPurple") = SOME "#663399"` *)
  val named : string -> t option

  (* All 148 CSS Color 4 / SVG 1.1 named colors (`"aliceblue"` through
     `"yellowgreen"`, including `"rebeccapurple"`), sorted alphabetically.

     Example: `List.length namedList = 148` *)
  val namedList : (string * t) list

  (* ---- Parsing and formatting ---- *)

  (* `fromHex s` parses a CSS hexadecimal color `#rgb`, `#rgba`, `#rrggbb`, or
     `#rrggbbaa` (case-insensitive, surrounding ASCII whitespace ignored).

     Example: `Option.map toHex (fromHex "#f08") = SOME "#ff0088"` *)
  val fromHex : string -> t option

  (* `parse s` parses a CSS Color Level 3 or Level 4 color string.

     Accepts hexadecimal colors, named colors and `"transparent"`, legacy
     comma-separated `rgb`/`rgba`/`hsl`/`hsla`, and modern CSS Color 4
     space-separated `rgb`/`rgba`/`hsl`/`hsla`/`hwb`/`lab`/`lch`/`oklab`/
     `oklch`/`color(...)` forms with optional `/ alpha` and angle units.

     Example: `Option.map toHex (parse "rgb(255 0 128 / 50%)") = SOME "#ff008080"` *)
  val parse : string -> t option

  (* `toHex c` formats `c` as lowercase `#rrggbb` when opaque or `#rrggbbaa`
     when translucent.

     Example: `toHex black = "#000000" andalso toHex transparent = "#00000000"` *)
  val toHex : t -> string

  (* `toHex6 c` formats the clamped sRGB channels of `c` as lowercase `#rrggbb`,
     ignoring alpha.

     Example: `toHex6 (withAlpha 0.2 white) = "#ffffff"` *)
  val toHex6 : t -> string

  (* `toCss3 c` formats `c` as CSS Color Level 3 (`#rrggbb` when opaque,
     otherwise `rgba(r, g, b, a)`).

     Example: `toCss3 (withAlpha 0.5 (fromRgb8 (255, 0, 0))) = "rgba(255, 0, 0, 0.5)"` *)
  val toCss3 : t -> string

  (* `toCss4 c` formats `c` in a compact modern CSS Color Level 4 syntax that
     round-trips accurately through `parse`.

     Uses `#rgb`, `#rrggbb`, `#rgba`, `#rrggbbaa`, or `rgb(r g b / a)` for
     exact 8-bit sRGB colors, and `color(srgb r g b)` (with optional `/ a`) for
     high-precision or wide-gamut values.

     Example: `toCss4 white = "#fff" andalso toCss4 transparent = "#0000"` *)
  val toCss4 : t -> string

  (* `toOklchCss c` formats `c` as a CSS Color 4 `oklch(L C H)` or
     `oklch(L C H / a)` expression using ASCII `-` for negative signs.

     Example: `toOklchCss black = "oklch(0 0 0)"` *)
  val toOklchCss : t -> string

  (* `toSvg1_1 c` splits `c` into a strict SVG 1.1 `#rrggbb` paint string and an
     optional opacity (`NONE` when `alpha c >= 1.0 - 1e~9`).

     Example: `#color (toSvg1_1 (withAlpha 0.5 white)) = "#ffffff"` *)
  val toSvg1_1 : t -> {color : string, opacity : real option}

  (* ---- WCAG 2.1 accessibility ---- *)

  (* `luminance c` returns the WCAG 2.1 relative luminance of `c` in `[0, 1]`.

     Example: `Real.== (luminance black, 0.0) andalso Real.== (luminance white, 1.0)` *)
  val luminance : t -> real

  (* `contrastRatio (c1, c2)` returns the symmetric WCAG 2.1 contrast ratio of
     `c1` and `c2` in `[1, 21]`.

     Example: `Real.== (contrastRatio (black, white), 21.0)` *)
  val contrastRatio : t * t -> real

  (* `bestTextColor bg` returns `black` or `white`, whichever yields the higher
     WCAG 2.1 contrast ratio against `bg`.

     Example: `toHex (bestTextColor black) = "#ffffff" andalso toHex (bestTextColor white) = "#000000"` *)
  val bestTextColor : t -> t

  (* ---- Common constants ---- *)

  (* Opaque black (`#000000`). *)
  val black : t

  (* Opaque white (`#ffffff`). *)
  val white : t

  (* Fully transparent black (`rgba(0, 0, 0, 0)`). *)
  val transparent : t
end
