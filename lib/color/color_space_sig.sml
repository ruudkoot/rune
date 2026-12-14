(* Low-level scalar and 3x3 color-science transforms shared by `color`, `icc`, `image`, `font`, and `draw`.

   Explicitly separates CSS Color 4 D50 (`d50Css`) from ICC.1:2022-05
   s15Fixed16 D50 (`d50Icc`) so both W3C and Little CMS bit-exact tests hold.

   Area: Graphics *)
signature COLOR_SPACE =
sig
  (* A 3D tristimulus vector or white point `(x, y, z)`. *)
  type xyz = real * real * real

  (* A row-major 3x3 linear color matrix `((r0), (r1), (r2))`. *)
  type mat3 = (real * real * real) * (real * real * real) * (real * real * real)

  (* CSS Color 4 D50 white point (`0.3457 / 0.3585, 1.0, (1.0 - 0.3457 - 0.3585) / 0.3585`). *)
  val d50Css : xyz

  (* ICC.1:2022-05 D50 PCS white point (`0.96420288, 1.0, 0.82490540`). *)
  val d50Icc : xyz

  (* CIE standard illuminant D65 white point (`0.95047, 1.0, 1.08883`). *)
  val d65 : xyz

  (* `mat3MulVec (m, v)` multiplies 3x3 matrix `m` by 3-vector `v`. *)
  val mat3MulVec : mat3 * xyz -> xyz

  (* `mat3MulMat (a, b)` multiplies 3x3 matrices `a` and `b`. *)
  val mat3MulMat : mat3 * mat3 -> mat3

  (* `mat3Invert m` inverts 3x3 matrix `m`, or returns `NONE` if singular. *)
  val mat3Invert : mat3 -> mat3 option

  (* `bradfordMatrix (srcWhite, dstWhite)` computes the Bradford chromatic adaptation matrix from `srcWhite` to `dstWhite`. *)
  val bradfordMatrix : xyz * xyz -> mat3

  (* `xyToXyz (x, y)` converts CIE xy chromaticity to XYZ with `Y = 1`. *)
  val xyToXyz : real * real -> xyz

  (* `rgbPrimariesToD50 spec` computes the 3x3 linear-RGB-to-XYZ-D50 matrix adapted via Bradford from `white` to `d50`. *)
  val rgbPrimariesToD50 : {
    red : real * real,
    green : real * real,
    blue : real * real,
    white : real * real,
    d50 : xyz
  } -> mat3

  (* `xyzToLab white (x, y, z)` converts CIE XYZ to CIE L*a*b* relative to `white`. *)
  val xyzToLab : xyz -> xyz -> real * real * real

  (* `labToXyz white (l, a, b)` converts CIE L*a*b* relative to `white` back to CIE XYZ. *)
  val labToXyz : xyz -> real * real * real -> xyz

  (* `srgbToLinear c` applies the IEC 61966-2-1 extended sRGB EOTF (sign-preserving).

     Example: `Real.abs (ColorSpace.srgbToLinear 1.0 - 1.0) < 1.0e~12` *)
  val srgbToLinear : real -> real

  (* `linearToSrgb c` applies the IEC 61966-2-1 extended sRGB OETF (sign-preserving). *)
  val linearToSrgb : real -> real

  (* `srgb8ToLinear b` converts an 8-bit sRGB channel `0..255` to linear light via a 256-entry LUT. *)
  val srgb8ToLinear : int -> real

  (* `linearToSrgb8Fast c` converts linear light `c` in `[0, 1]` to 8-bit sRGB `0..255` via a fast LUT without `Math.pow`. *)
  val linearToSrgb8Fast : real -> int

  (* `linSrgbToOklab (r, g, b)` converts linear sRGB to Bjorn Ottosson's Oklab `(L, a, b)`. *)
  val linSrgbToOklab : real * real * real -> real * real * real

  (* `oklabToLinSrgb (l, a, b)` converts Oklab `(L, a, b)` to linear sRGB `(r, g, b)`. *)
  val oklabToLinSrgb : real * real * real -> real * real * real

  (* `deviceCmykToSrgb (c, m, y, k)` converts naive device CMYK channels to sRGB `(r, g, b)`. *)
  val deviceCmykToSrgb : real * real * real * real -> real * real * real

  (* `srgbToDeviceCmyk (r, g, b)` converts sRGB channels to naive device CMYK `(c, m, y, k)`. *)
  val srgbToDeviceCmyk : real * real * real -> real * real * real * real
end
