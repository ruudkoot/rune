(* ICC.1:2022-05 (v4.4) and ICC v2.4 color profile parsing, validation,
   Profile Connection Space (PCS) transforms, RFC 1321 MD5 Profile ID
   computation, and canonical v4.4 profile emitters.

   Supports Matrix-TRC (`XYZ `, `curv`, `para` function types 0 through 4,
   `chad`), Gray-TRC (both `XYZ ` and `Lab ` PCS), multidimensional LUT
   pipelines (`mft1`, `mft2` with v2 16-bit PCSLAB scaling, `mAB `, and `mBA `
   with v4 16-bit PCSLAB scaling, 6-simplex Sakamoto tetrahedral 3D
   interpolation, and 16-corner 4D multilinear CMYK interpolation), `DeviceLink`
   and `Abstract` profiles, and `mluc`/`desc`/`text`/`cicp` metadata tags.

   Area: Graphics *)
signature ICC =
sig
  (* ---- Types ---- *)

  (* A validated, immutable ICC color profile retaining its canonical binary
     representation and parsed header and tag directory. *)
  type profile

  (* A pre-compiled color transformation between two profiles (via the D50 PCS)
     or directly through a `DeviceLink` or `Abstract` profile. *)
  type transform

  (* ICC color space signatures appearing in header bytes 16..19 (data space)
     and 20..23 (PCS). *)
  datatype color_space =
      Gray                  (* Single-channel grayscale (`"GRAY"`). *)
    | Rgb                   (* Three-channel RGB (`"RGB "`). *)
    | Cmyk                  (* Four-channel subtractive CMYK (`"CMYK"`). *)
    | Xyz                   (* CIE 1931 XYZ tristimulus space (`"XYZ "`). *)
    | Lab                   (* CIE L*a*b* opponent color space (`"Lab "`). *)
    | OtherSpace of string  (* Any other 4-byte ICC color space signature. *)

  (* ICC profile device class signatures appearing in header bytes 12..15. *)
  datatype device_class =
      Input       (* Input device profile (`"scnr"`). *)
    | Display     (* Display device profile (`"mntr"`). *)
    | Output      (* Output device profile (`"prtr"`). *)
    | DeviceLink  (* Direct device-to-device link profile (`"link"`). *)
    | ColorSpace  (* Color space conversion profile (`"spac"`). *)
    | Abstract    (* PCS-to-PCS abstract color transform profile (`"abst"`). *)
    | NamedColor  (* Named color lookup profile (`"nmcl"`). *)

  (* ICC rendering intents specifying how out-of-gamut colors and media white
     points are mapped across the PCS. *)
  datatype rendering_intent =
      Perceptual            (* Intent 0: perceptual gamut compression. *)
    | RelativeColorimetric  (* Intent 1: media-relative colorimetric matching. *)
    | Saturation            (* Intent 2: saturation-preserving mapping. *)
    | AbsoluteColorimetric  (* Intent 3: ICC-absolute colorimetric matching. *)

  (* Decoded ICC profile version numbers from header bytes 8..9. *)
  type version_info = {
    major : int,  (* Major profile version (`2` or `4`). *)
    minor : int,  (* Minor version nibble (`0..15`). *)
    bugfix : int  (* Bugfix version nibble (`0..15`). *)
  }

  (* CIE 1931 XYZ tristimulus coordinates relative to the ICC D50 PCS
     illuminant (`X = 0.96420288`, `Y = 1.0`, `Z = 0.82490540`). *)
  type xyz = {
    x : real,  (* CIE X tristimulus coordinate. *)
    y : real,  (* CIE Y luminance coordinate. *)
    z : real   (* CIE Z tristimulus coordinate. *)
  }

  (* ITU-T H.273 coding-independent code points carried in an ICC `cicp` tag
     (ICC.1:2022-05 section 10.2). *)
  type cicp_info = {
    primaries : int,   (* Color primaries code point (e.g. `1` sRGB, `12` P3). *)
    transfer : int,    (* Transfer characteristics code point (e.g. `13` sRGB). *)
    matrix : int,      (* Matrix coefficients code point (`0` = identity RGB). *)
    fullRange : bool   (* True for full-range encoding, false for narrow range. *)
  }

  (* Structured diagnostic categories reported by `IccError` and `validate`. *)
  datatype error_code =
      InvalidHeader       (* Header field mismatch or unsupported class/PCS. *)
    | InvalidSignature    (* Bytes 36..39 do not equal `"acsp"`. *)
    | UnsupportedVersion  (* Profile major version is neither 2 nor 4. *)
    | InvalidTagTable     (* Malformed, out-of-bounds, duplicate, or unaligned tag entry. *)
    | OverlappingTags     (* Distinct tags partially overlap in the profile buffer. *)
    | UnsupportedTag      (* Tag payload uses an unsupported type or curve function. *)
    | MissingRequiredTag  (* A transform requires a tag absent from the profile. *)
    | IncompatibleSpaces  (* Channel count or device class is incompatible with the operation. *)
    | TruncatedData       (* Input profile or tag payload ends prematurely. *)

  (* Structured error record carried by `IccError` and `Invalid`. *)
  type error = {
    code : error_code,   (* Machine-readable error category. *)
    offset : int option, (* Byte offset in the profile where the fault occurred, if known. *)
    message : string     (* Human-readable diagnostic summary. *)
  }

  (* Result of non-throwing profile validation returned by `validate`. *)
  datatype validation =
      Valid of profile  (* Profile passed header and tag-table validation. *)
    | Invalid of error  (* Profile failed validation with structured diagnostic details. *)

  (* Raised when parsing, validation, or transform construction encounters a
     malformed or incompatible ICC profile. *)
  exception IccError of error

  (* ---- Parsing, validation, and serialization ---- *)

  (* `parse bytes` parses and validates an ICC v2.4 or v4.4 binary profile.

     Raises: `IccError` if the header, `'acsp'` signature, version, or tag table
     (including bounds, v4 4-byte offset alignment, and partial-overlap checks)
     is invalid.

     Example: `#major (version (parse (toBytes (srgbProfile ())))) = 4` *)
  val parse : Word8Vector.vector -> profile

  (* `validate bytes` validates an ICC binary profile without raising `IccError`,
     returning `Valid p` on success or `Invalid err` on failure.

     Example: `case validate (Word8Vector.fromList []) of Invalid {code = TruncatedData, ...} => true | _ => false` *)
  val validate : Word8Vector.vector -> validation

  (* `toBytes p` returns the complete binary ICC profile bytes of `p`.

     Example: `Word8Vector.length (toBytes (srgbProfile ())) >= 132` *)
  val toBytes : profile -> Word8Vector.vector

  (* ---- Header and tag metadata inspection ---- *)

  (* `version p` returns the decoded `{major, minor, bugfix}` version of `p`.

     Example: `let val v = version (srgbProfile ()) in #major v = 4 andalso #minor v = 4 end` *)
  val version : profile -> version_info

  (* `deviceClass p` returns the ICC device class from header bytes 12..15.

     Example: `deviceClass (srgbProfile ()) = Display` *)
  val deviceClass : profile -> device_class

  (* `dataSpace p` returns the device color space from header bytes 16..19.

     Example: `dataSpace (srgbProfile ()) = Rgb andalso dataSpace (sgrayProfile ()) = Gray` *)
  val dataSpace : profile -> color_space

  (* `pcs p` returns the Profile Connection Space (or target space for
     `DeviceLink` profiles) from header bytes 20..23.

     Example: `pcs (srgbProfile ()) = Xyz` *)
  val pcs : profile -> color_space

  (* `renderingIntent p` returns the default header rendering intent from bytes
     64..67.

     Example: `renderingIntent (srgbProfile ()) = Perceptual` *)
  val renderingIntent : profile -> rendering_intent

  (* `description p` decodes the profile description (`desc` tag) from `mluc`,
     v2 `desc`, or `text` format, if present.

     Example: `description (srgbProfile ()) = SOME "sRGB IEC61966-2-1"` *)
  val description : profile -> string option

  (* `copyright p` decodes the profile copyright (`cprt` tag) from `mluc`,
     `text`, or `desc` format, if present.

     Example: `Option.isSome (copyright (srgbProfile ()))` *)
  val copyright : profile -> string option

  (* `profileId p` returns the 16-byte Profile ID stored in header bytes 84..99.

     Example: `Word8Vector.length (profileId (srgbProfile ())) = 16` *)
  val profileId : profile -> Word8Vector.vector

  (* `computedProfileId p` computes the 16-byte RFC 1321 MD5 Profile ID of `p`
     per ICC.1:2022-05 section 7.2.18 (zeroing bytes 44..47, 64..67, and
     84..99).

     Example: `let val p = srgbProfile () in profileId p = computedProfileId p end` *)
  val computedProfileId : profile -> Word8Vector.vector

  (* `mediaWhitePoint p` decodes the `wtpt` (`XYZ `) tag of `p`, if present.

     Example: `case mediaWhitePoint (srgbProfile ()) of SOME {y, ...} => Real.abs (y - 1.0) < 1e~4 | NONE => false` *)
  val mediaWhitePoint : profile -> xyz option

  (* `chromaticAdaptation p` decodes the 9-element row-major 3x3 chromatic
     adaptation matrix from the `chad` (`sf32`) tag of `p`, if present.

     Example: `case chromaticAdaptation (srgbProfile ()) of SOME m => Vector.length m = 9 | NONE => false` *)
  val chromaticAdaptation : profile -> real vector option

  (* `cicp p` decodes the ITU-T H.273 `cicp` tag of `p`, if present.

     Example: `cicp (displayP3Profile ()) = SOME {primaries = 12, transfer = 13, matrix = 0, fullRange = true}` *)
  val cicp : profile -> cicp_info option

  (* `tagSignatures p` lists the 4-byte signatures of all tags declared in `p`
     in tag-table order.

     Example: `List.exists (fn s => s = "rXYZ") (tagSignatures (srgbProfile ()))` *)
  val tagSignatures : profile -> string list

  (* `rawTag (p, sig4)` returns the raw byte slice of the tag named `sig4`, or
     `NONE` if `p` has no such tag.

     Example: `Option.isSome (rawTag (srgbProfile (), "wtpt"))` *)
  val rawTag : profile * string -> Word8Vector.vector option

  (* ---- Canonical deterministic ICC v4.4 profile builders ---- *)

  (* `srgbProfile ()` returns a canonical ICC v4.4.0.0 IEC 61966-2-1 sRGB
     display profile with `para` type-3 curves, Bradford `chad`, `cicp`, and
     computed MD5 Profile ID.

     Example: `dataSpace (srgbProfile ()) = Rgb` *)
  val srgbProfile : unit -> profile

  (* `linearSrgbProfile ()` returns a canonical ICC v4.4.0.0 linear-light sRGB
     display profile (gamma 1.0, `cicp` transfer 8).

     Example: `cicp (linearSrgbProfile ()) = SOME {primaries = 1, transfer = 8, matrix = 0, fullRange = true}` *)
  val linearSrgbProfile : unit -> profile

  (* `displayP3Profile ()` returns a canonical ICC v4.4.0.0 Display P3 display
     profile with sRGB transfer curve and `cicp` primaries 12.

     Example: `description (displayP3Profile ()) = SOME "Display P3"` *)
  val displayP3Profile : unit -> profile

  (* `adobeRgb1998Profile ()` returns a canonical ICC v4.4.0.0 Adobe RGB (1998)
     display profile with gamma `563/256`.

     Example: `description (adobeRgb1998Profile ()) = SOME "Adobe RGB (1998)"` *)
  val adobeRgb1998Profile : unit -> profile

  (* `sgrayProfile ()` returns a canonical ICC v4.4.0.0 sGray display profile
     with IEC 61966-2-1 sRGB tone curve.

     Example: `dataSpace (sgrayProfile ()) = Gray` *)
  val sgrayProfile : unit -> profile

  (* ---- PCS and profile-to-profile transforms ---- *)

  (* `toPcsXyz (p, intent) chans` evaluates the device-to-PCS transform of `p`
     under `intent`, returning D50 CIE XYZ coordinates.

     Staged evaluation: partial application `toPcsXyz (p, intent)` compiles the
     profile's tag pipeline once so repeated channel evaluations reuse it.

     Raises: `IccError` if `p` is a `DeviceLink` or `NamedColor` profile, lacks
     required transform tags, or `chans` has the wrong channel count.

     Example: `Real.abs (#y (toPcsXyz (srgbProfile (), RelativeColorimetric) (Vector.fromList [1.0, 1.0, 1.0])) - 1.0) < 1e~4` *)
  val toPcsXyz : profile * rendering_intent -> real vector -> xyz

  (* `fromPcsXyz (p, intent) c` evaluates the PCS-to-device transform of `p`
     under `intent` from D50 CIE XYZ `c` to device channel coordinates.

     Staged evaluation: partial application `fromPcsXyz (p, intent)` compiles
     the profile's inverse pipeline once for reuse.

     Raises: `IccError` if `p` is a `DeviceLink`, `Abstract`, or `NamedColor`
     profile or lacks required transform tags.

     Example: `Vector.length (fromPcsXyz (srgbProfile (), RelativeColorimetric) {x = 0.0, y = 0.0, z = 0.0}) = 3` *)
  val fromPcsXyz : profile * rendering_intent -> xyz -> real vector

  (* `createTransform {src, dst, intent}` pre-compiles a color transform from
     `src` through the D50 PCS into `dst` under `intent`.

     Raises: `IccError` if either profile cannot participate in a PCS transform
     or is missing required tags.

     Example: `let val t = createTransform {src = srgbProfile (), dst = linearSrgbProfile (), intent = RelativeColorimetric} val (r, _, _) = applyRgb t (0.5, 0.5, 0.5) in Real.abs (r - 0.214041) < 1e~3 end` *)
  val createTransform : {src : profile, dst : profile, intent : rendering_intent} -> transform

  (* `createDeviceLinkTransform p` pre-compiles a direct `A2B0` transform for a
     `DeviceLink` (`"link"`) or `Abstract` (`"abst"`) profile.

     Raises: `IccError` if `p` is neither a `DeviceLink` nor an `Abstract`
     profile or lacks a valid `A2B0` LUT tag. *)
  val createDeviceLinkTransform : profile -> transform

  (* `applyTransform xform chans` applies a compiled transform to a channel
     vector matching the transform's source color space.

     Raises: `IccError` (`IncompatibleSpaces`) if `Vector.length chans` does not
     match the source profile's channel count.

     Example: `let val t = createTransform {src = srgbProfile (), dst = sgrayProfile (), intent = RelativeColorimetric} val g = applyTransform t (Vector.fromList [1.0, 1.0, 1.0]) in Vector.length g = 1 andalso Real.abs (Vector.sub (g, 0) - 1.0) < 1e~3 end` *)
  val applyTransform : transform -> real vector -> real vector

  (* `applyRgb xform (r, g, b)` applies a compiled 3-channel-to-3-channel
     transform to an RGB triple.

     Raises: `IccError` (`IncompatibleSpaces`) if either endpoint of `xform`
     does not have 3 channels.

     Example: `let val t = createTransform {src = srgbProfile (), dst = srgbProfile (), intent = RelativeColorimetric} val (r, g, b) = applyRgb t (0.25, 0.5, 0.75) in Real.abs (r - 0.25) < 1e~4 andalso Real.abs (g - 0.5) < 1e~4 andalso Real.abs (b - 0.75) < 1e~4 end` *)
  val applyRgb : transform -> real * real * real -> real * real * real
end
