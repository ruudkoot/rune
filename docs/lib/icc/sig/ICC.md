# signature ICC

[ICC Color Management](../README.md) &rsaquo; Graphics &rsaquo; **ICC**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 40 of 40 entries documented |
| Tests | not listed |
| Source | [lib/icc/icc\_sig.sml](../../../../lib/icc/icc_sig.sml) |

## Synopsis

```sml
signature ICC
structure Icc :> ICC
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Icc`](../str/Icc.md) |  | [lib/icc/icc.sml](../../../../lib/icc/icc.sml) |

ICC.1:2022-05 (v4.4) and ICC v2.4 color profile parsing, validation,
Profile Connection Space (PCS) transforms, RFC 1321 MD5 Profile ID
computation, and canonical v4.4 profile emitters.

Supports Matrix-TRC (`XYZ`, `curv`, `para` function types 0 through 4,
`chad`), Gray-TRC (both `XYZ` and [`Lab`](#con-lab) PCS), multidimensional LUT
pipelines (`mft1`, `mft2` with v2 16-bit PCSLAB scaling, `mAB`, and `mBA`
with v4 16-bit PCSLAB scaling, 6-simplex Sakamoto tetrahedral 3D
interpolation, and 16-corner 4D multilinear CMYK interpolation), [`DeviceLink`](#con-devicelink)
and [`Abstract`](#con-abstract) profiles, and `mluc`/`desc`/`text`/[`cicp`](#val-cicp) metadata tags.

## Contents

[Types](#types) &middot;
[Parsing, validation, and serialization](#parsing-validation-and-serialization) &middot;
[Header and tag metadata inspection](#header-and-tag-metadata-inspection) &middot;
[Canonical deterministic ICC v4.4 profile builders](#canonical-deterministic-icc-v44-profile-builders) &middot;
[PCS and profile-to-profile transforms](#pcs-and-profile-to-profile-transforms)

## Interface

<pre>
signature ICC =
sig
  type <a href="#type-profile">profile</a>
  type <a href="#type-transform">transform</a>
  datatype <a href="#type-color_space">color_space</a> =
      <a href="#con-gray">Gray</a>
    | <a href="#con-rgb">Rgb</a>
    | <a href="#con-cmyk">Cmyk</a>
    | <a href="#con-xyz">Xyz</a>
    | <a href="#con-lab">Lab</a>
    | <a href="#con-otherspace">OtherSpace</a> of string
  datatype <a href="#type-device_class">device_class</a> =
      <a href="#con-input">Input</a>
    | <a href="#con-display">Display</a>
    | <a href="#con-output">Output</a>
    | <a href="#con-devicelink">DeviceLink</a>
    | <a href="#con-colorspace">ColorSpace</a>
    | <a href="#con-abstract">Abstract</a>
    | <a href="#con-namedcolor">NamedColor</a>
  datatype <a href="#type-rendering_intent">rendering_intent</a> =
      <a href="#con-perceptual">Perceptual</a>
    | <a href="#con-relativecolorimetric">RelativeColorimetric</a>
    | <a href="#con-saturation">Saturation</a>
    | <a href="#con-absolutecolorimetric">AbsoluteColorimetric</a>
  type <a href="#type-version_info">version_info</a> = {
    <a href="#fld-version_info.major">major</a> : int,
    <a href="#fld-version_info.minor">minor</a> : int,
    <a href="#fld-version_info.bugfix">bugfix</a> : int
  }
  type <a href="#type-xyz">xyz</a> = {
    <a href="#fld-xyz.x">x</a> : real,
    <a href="#fld-xyz.y">y</a> : real,
    <a href="#fld-xyz.z">z</a> : real
  }
  type <a href="#type-cicp_info">cicp_info</a> = {
    <a href="#fld-cicp_info.primaries">primaries</a> : int,
    <a href="#fld-cicp_info.transfer">transfer</a> : int,
    <a href="#fld-cicp_info.matrix">matrix</a> : int,
    <a href="#fld-cicp_info.fullrange">fullRange</a> : bool
  }
  datatype <a href="#type-error_code">error_code</a> =
      <a href="#con-invalidheader">InvalidHeader</a>
    | <a href="#con-invalidsignature">InvalidSignature</a>
    | <a href="#con-unsupportedversion">UnsupportedVersion</a>
    | <a href="#con-invalidtagtable">InvalidTagTable</a>
    | <a href="#con-overlappingtags">OverlappingTags</a>
    | <a href="#con-unsupportedtag">UnsupportedTag</a>
    | <a href="#con-missingrequiredtag">MissingRequiredTag</a>
    | <a href="#con-incompatiblespaces">IncompatibleSpaces</a>
    | <a href="#con-truncateddata">TruncatedData</a>
  type <a href="#type-error">error</a> = {
    <a href="#fld-error.code">code</a> : error_code,
    <a href="#fld-error.offset">offset</a> : int option,
    <a href="#fld-error.message">message</a> : string
  }
  datatype <a href="#type-validation">validation</a> =
      <a href="#con-valid">Valid</a> of profile
    | <a href="#con-invalid">Invalid</a> of error
  exception <a href="#exn-iccerror">IccError</a> of error
  val <a href="#val-parse">parse</a> : Word8Vector.vector -&gt; profile
  val <a href="#val-validate">validate</a> : Word8Vector.vector -&gt; validation
  val <a href="#val-tobytes">toBytes</a> : profile -&gt; Word8Vector.vector
  val <a href="#val-version">version</a> : profile -&gt; version_info
  val <a href="#val-deviceclass">deviceClass</a> : profile -&gt; device_class
  val <a href="#val-dataspace">dataSpace</a> : profile -&gt; color_space
  val <a href="#val-pcs">pcs</a> : profile -&gt; color_space
  val <a href="#val-renderingintent">renderingIntent</a> : profile -&gt; rendering_intent
  val <a href="#val-description">description</a> : profile -&gt; string option
  val <a href="#val-copyright">copyright</a> : profile -&gt; string option
  val <a href="#val-profileid">profileId</a> : profile -&gt; Word8Vector.vector
  val <a href="#val-computedprofileid">computedProfileId</a> : profile -&gt; Word8Vector.vector
  val <a href="#val-mediawhitepoint">mediaWhitePoint</a> : profile -&gt; xyz option
  val <a href="#val-chromaticadaptation">chromaticAdaptation</a> : profile -&gt; real vector option
  val <a href="#val-cicp">cicp</a> : profile -&gt; cicp_info option
  val <a href="#val-tagsignatures">tagSignatures</a> : profile -&gt; string list
  val <a href="#val-rawtag">rawTag</a> : profile * string -&gt; Word8Vector.vector option
  val <a href="#val-srgbprofile">srgbProfile</a> : unit -&gt; profile
  val <a href="#val-linearsrgbprofile">linearSrgbProfile</a> : unit -&gt; profile
  val <a href="#val-displayp3profile">displayP3Profile</a> : unit -&gt; profile
  val <a href="#val-adobergb1998profile">adobeRgb1998Profile</a> : unit -&gt; profile
  val <a href="#val-sgrayprofile">sgrayProfile</a> : unit -&gt; profile
  val <a href="#val-topcsxyz">toPcsXyz</a> : profile * rendering_intent -&gt; real vector -&gt; xyz
  val <a href="#val-frompcsxyz">fromPcsXyz</a> : profile * rendering_intent -&gt; xyz -&gt; real vector
  val <a href="#val-createtransform">createTransform</a> : {<a href="#fld-createtransform.src">src</a> : profile, <a href="#fld-createtransform.dst">dst</a> : profile, <a href="#fld-createtransform.intent">intent</a> : rendering_intent} -&gt; transform
  val <a href="#val-createdevicelinktransform">createDeviceLinkTransform</a> : profile -&gt; transform
  val <a href="#val-applytransform">applyTransform</a> : transform -&gt; real vector -&gt; real vector
  val <a href="#val-applyrgb">applyRgb</a> : transform -&gt; real * real * real -&gt; real * real * real
end
</pre>

## Types

### <a name="type-profile"></a>`profile`

```sml
type profile
```

A validated, immutable ICC color profile retaining its canonical binary
representation and parsed header and tag directory.

### <a name="type-transform"></a>`transform`

```sml
type transform
```

A pre-compiled color transformation between two profiles (via the D50 PCS)
or directly through a [`DeviceLink`](#con-devicelink) or [`Abstract`](#con-abstract) profile.

### <a name="type-color_space"></a>`color_space`

```sml
datatype color_space =
    Gray
  | Rgb
  | Cmyk
  | Xyz
  | Lab
  | OtherSpace of string
```

ICC color space signatures appearing in header bytes 16..19 (data space)
and 20..23 (PCS).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-gray"></a>`Gray` |  | Single-channel grayscale (`"GRAY"`). |
| <a name="con-rgb"></a>`Rgb` |  | Three-channel RGB (`"RGB "`). |
| <a name="con-cmyk"></a>`Cmyk` |  | Four-channel subtractive CMYK (`"CMYK"`). |
| <a name="con-xyz"></a>`Xyz` |  | CIE 1931 XYZ tristimulus space (`"XYZ "`). |
| <a name="con-lab"></a>`Lab` |  | CIE L\*a\*b\* opponent color space (`"Lab "`). |
| <a name="con-otherspace"></a>`OtherSpace` | `string` | Any other 4-byte ICC color space signature. |

### <a name="type-device_class"></a>`device_class`

```sml
datatype device_class =
    Input
  | Display
  | Output
  | DeviceLink
  | ColorSpace
  | Abstract
  | NamedColor
```

ICC profile device class signatures appearing in header bytes 12..15.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-input"></a>`Input` |  | Input device profile (`"scnr"`). |
| <a name="con-display"></a>`Display` |  | Display device profile (`"mntr"`). |
| <a name="con-output"></a>`Output` |  | Output device profile (`"prtr"`). |
| <a name="con-devicelink"></a>`DeviceLink` |  | Direct device-to-device link profile (`"link"`). |
| <a name="con-colorspace"></a>`ColorSpace` |  | Color space conversion profile (`"spac"`). |
| <a name="con-abstract"></a>`Abstract` |  | PCS-to-PCS abstract color transform profile (`"abst"`). |
| <a name="con-namedcolor"></a>`NamedColor` |  | Named color lookup profile (`"nmcl"`). |

### <a name="type-rendering_intent"></a>`rendering_intent`

```sml
datatype rendering_intent =
    Perceptual
  | RelativeColorimetric
  | Saturation
  | AbsoluteColorimetric
```

ICC rendering intents specifying how out-of-gamut colors and media white
points are mapped across the PCS.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-perceptual"></a>`Perceptual` |  | Intent 0: perceptual gamut compression. |
| <a name="con-relativecolorimetric"></a>`RelativeColorimetric` |  | Intent 1: media-relative colorimetric matching. |
| <a name="con-saturation"></a>`Saturation` |  | Intent 2: saturation-preserving mapping. |
| <a name="con-absolutecolorimetric"></a>`AbsoluteColorimetric` |  | Intent 3: ICC-absolute colorimetric matching. |

### <a name="type-version_info"></a>`version_info`

```sml
type version_info = {
  major : int,
  minor : int,
  bugfix : int
}
```

Decoded ICC profile version numbers from header bytes 8..9.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-version_info.major"></a>`major` | `int` | Major profile version (`2` or `4`). |
| <a name="fld-version_info.minor"></a>`minor` | `int` | Minor version nibble (`0..15`). |
| <a name="fld-version_info.bugfix"></a>`bugfix` | `int` | Bugfix version nibble (`0..15`). |

### <a name="type-xyz"></a>`xyz`

```sml
type xyz = {
  x : real,
  y : real,
  z : real
}
```

CIE 1931 XYZ tristimulus coordinates relative to the ICC D50 PCS
illuminant (`X = 0.96420288`, `Y = 1.0`, `Z = 0.82490540`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-xyz.x"></a>`x` | `real` | CIE X tristimulus coordinate. |
| <a name="fld-xyz.y"></a>`y` | `real` | CIE Y luminance coordinate. |
| <a name="fld-xyz.z"></a>`z` | `real` | CIE Z tristimulus coordinate. |

### <a name="type-cicp_info"></a>`cicp_info`

```sml
type cicp_info = {
  primaries : int,
  transfer : int,
  matrix : int,
  fullRange : bool
}
```

ITU-T H.273 coding-independent code points carried in an ICC [`cicp`](#val-cicp) tag
(ICC.1:2022-05 section 10.2).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cicp_info.primaries"></a>`primaries` | `int` | Color primaries code point (e.g. `1` sRGB, `12` P3). |
| <a name="fld-cicp_info.transfer"></a>`transfer` | `int` | Transfer characteristics code point (e.g. `13` sRGB). |
| <a name="fld-cicp_info.matrix"></a>`matrix` | `int` | Matrix coefficients code point (`0` \= identity RGB). |
| <a name="fld-cicp_info.fullrange"></a>`fullRange` | `bool` | True for full-range encoding, false for narrow range. |

### <a name="type-error_code"></a>`error_code`

```sml
datatype error_code =
    InvalidHeader
  | InvalidSignature
  | UnsupportedVersion
  | InvalidTagTable
  | OverlappingTags
  | UnsupportedTag
  | MissingRequiredTag
  | IncompatibleSpaces
  | TruncatedData
```

Structured diagnostic categories reported by [`IccError`](#exn-iccerror) and [`validate`](#val-validate).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-invalidheader"></a>`InvalidHeader` |  | Header field mismatch or unsupported class/PCS. |
| <a name="con-invalidsignature"></a>`InvalidSignature` |  | Bytes 36..39 do not equal `"acsp"`. |
| <a name="con-unsupportedversion"></a>`UnsupportedVersion` |  | Profile major version is neither 2 nor 4. |
| <a name="con-invalidtagtable"></a>`InvalidTagTable` |  | Malformed, out-of-bounds, duplicate, or unaligned tag entry. |
| <a name="con-overlappingtags"></a>`OverlappingTags` |  | Distinct tags partially overlap in the profile buffer. |
| <a name="con-unsupportedtag"></a>`UnsupportedTag` |  | Tag payload uses an unsupported type or curve function. |
| <a name="con-missingrequiredtag"></a>`MissingRequiredTag` |  | A transform requires a tag absent from the profile. |
| <a name="con-incompatiblespaces"></a>`IncompatibleSpaces` |  | Channel count or device class is incompatible with the operation. |
| <a name="con-truncateddata"></a>`TruncatedData` |  | Input profile or tag payload ends prematurely. |

### <a name="type-error"></a>`error`

```sml
type error = {
  code : error_code,
  offset : int option,
  message : string
}
```

Structured error record carried by [`IccError`](#exn-iccerror) and [`Invalid`](#con-invalid).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-error.code"></a>`code` | `error_code` | Machine-readable error category. |
| <a name="fld-error.offset"></a>`offset` | `int option` | Byte offset in the profile where the fault occurred, if known. |
| <a name="fld-error.message"></a>`message` | `string` | Human-readable diagnostic summary. |

### <a name="type-validation"></a>`validation`

```sml
datatype validation =
    Valid of profile
  | Invalid of error
```

Result of non-throwing profile validation returned by [`validate`](#val-validate).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-valid"></a>`Valid` | `profile` | Profile passed header and tag-table validation. |
| <a name="con-invalid"></a>`Invalid` | `error` | Profile failed validation with structured diagnostic details. |

### <a name="exn-iccerror"></a>`IccError`

```sml
exception IccError of error
```

Raised when parsing, validation, or transform construction encounters a
malformed or incompatible ICC profile.

## Parsing, validation, and serialization

### <a name="val-parse"></a>`parse`

```sml
val parse : Word8Vector.vector -> profile
```

`parse bytes` parses and validates an ICC v2.4 or v4.4 binary profile.

**Raises** [`IccError`](#exn-iccerror) if the header, `'acsp'` signature, version, or tag table
(including bounds, v4 4-byte offset alignment, and partial-overlap checks)
is invalid.

**Example** `#major (version (parse (toBytes (srgbProfile ())))) = 4`

### <a name="val-validate"></a>`validate`

```sml
val validate : Word8Vector.vector -> validation
```

`validate bytes` validates an ICC binary profile without raising [`IccError`](#exn-iccerror),
returning `Valid p` on success or `Invalid err` on failure.

**Example** `case validate (Word8Vector.fromList []) of Invalid {code = TruncatedData, ...} => true | _ => false`

### <a name="val-tobytes"></a>`toBytes`

```sml
val toBytes : profile -> Word8Vector.vector
```

`toBytes p` returns the complete binary ICC profile bytes of `p`.

**Example** `Word8Vector.length (toBytes (srgbProfile ())) >= 132`

## Header and tag metadata inspection

### <a name="val-version"></a>`version`

```sml
val version : profile -> version_info
```

`version p` returns the decoded `{major, minor, bugfix}` version of `p`.

**Example** `let val v = version (srgbProfile ()) in #major v = 4 andalso #minor v = 4 end`

### <a name="val-deviceclass"></a>`deviceClass`

```sml
val deviceClass : profile -> device_class
```

`deviceClass p` returns the ICC device class from header bytes 12..15.

**Example** `deviceClass (srgbProfile ()) = Display`

### <a name="val-dataspace"></a>`dataSpace`

```sml
val dataSpace : profile -> color_space
```

`dataSpace p` returns the device color space from header bytes 16..19.

**Example** `dataSpace (srgbProfile ()) = Rgb andalso dataSpace (sgrayProfile ()) = Gray`

### <a name="val-pcs"></a>`pcs`

```sml
val pcs : profile -> color_space
```

`pcs p` returns the Profile Connection Space (or target space for
[`DeviceLink`](#con-devicelink) profiles) from header bytes 20..23.

**Example** `pcs (srgbProfile ()) = Xyz`

### <a name="val-renderingintent"></a>`renderingIntent`

```sml
val renderingIntent : profile -> rendering_intent
```

`renderingIntent p` returns the default header rendering intent from bytes
64\..67.

**Example** `renderingIntent (srgbProfile ()) = Perceptual`

### <a name="val-description"></a>`description`

```sml
val description : profile -> string option
```

`description p` decodes the profile description (`desc` tag) from `mluc`,
v2 `desc`, or `text` format, if present.

**Example** `description (srgbProfile ()) = SOME "sRGB IEC61966-2-1"`

### <a name="val-copyright"></a>`copyright`

```sml
val copyright : profile -> string option
```

`copyright p` decodes the profile copyright (`cprt` tag) from `mluc`,
`text`, or `desc` format, if present.

**Example** `Option.isSome (copyright (srgbProfile ()))`

### <a name="val-profileid"></a>`profileId`

```sml
val profileId : profile -> Word8Vector.vector
```

`profileId p` returns the 16-byte Profile ID stored in header bytes 84..99.

**Example** `Word8Vector.length (profileId (srgbProfile ())) = 16`

### <a name="val-computedprofileid"></a>`computedProfileId`

```sml
val computedProfileId : profile -> Word8Vector.vector
```

`computedProfileId p` computes the 16-byte RFC 1321 MD5 Profile ID of `p`
per ICC.1:2022-05 section 7.2.18 (zeroing bytes 44..47, 64..67, and
84\..99).

**Example** `let val p = srgbProfile () in profileId p = computedProfileId p end`

### <a name="val-mediawhitepoint"></a>`mediaWhitePoint`

```sml
val mediaWhitePoint : profile -> xyz option
```

`mediaWhitePoint p` decodes the `wtpt` (`XYZ`) tag of `p`, if present.

**Example** `case mediaWhitePoint (srgbProfile ()) of SOME {y, ...} => Real.abs (y - 1.0) < 1e~4 | NONE => false`

### <a name="val-chromaticadaptation"></a>`chromaticAdaptation`

```sml
val chromaticAdaptation : profile -> real vector option
```

`chromaticAdaptation p` decodes the 9-element row-major 3x3 chromatic
adaptation matrix from the `chad` (`sf32`) tag of `p`, if present.

**Example** `case chromaticAdaptation (srgbProfile ()) of SOME m => Vector.length m = 9 | NONE => false`

### <a name="val-cicp"></a>`cicp`

```sml
val cicp : profile -> cicp_info option
```

`cicp p` decodes the ITU-T H.273 [`cicp`](#val-cicp) tag of `p`, if present.

**Example** `cicp (displayP3Profile ()) = SOME {primaries = 12, transfer = 13, matrix = 0, fullRange = true}`

### <a name="val-tagsignatures"></a>`tagSignatures`

```sml
val tagSignatures : profile -> string list
```

`tagSignatures p` lists the 4-byte signatures of all tags declared in `p`
in tag-table order.

**Example** `List.exists (fn s => s = "rXYZ") (tagSignatures (srgbProfile ()))`

### <a name="val-rawtag"></a>`rawTag`

```sml
val rawTag : profile * string -> Word8Vector.vector option
```

`rawTag (p, sig4)` returns the raw byte slice of the tag named `sig4`, or
`NONE` if `p` has no such tag.

**Example** `Option.isSome (rawTag (srgbProfile (), "wtpt"))`

## Canonical deterministic ICC v4.4 profile builders

### <a name="val-srgbprofile"></a>`srgbProfile`

```sml
val srgbProfile : unit -> profile
```

`srgbProfile ()` returns a canonical ICC v4.4.0.0 IEC 61966-2-1 sRGB
display profile with `para` type-3 curves, Bradford `chad`, [`cicp`](#val-cicp), and
computed MD5 Profile ID.

**Example** `dataSpace (srgbProfile ()) = Rgb`

### <a name="val-linearsrgbprofile"></a>`linearSrgbProfile`

```sml
val linearSrgbProfile : unit -> profile
```

`linearSrgbProfile ()` returns a canonical ICC v4.4.0.0 linear-light sRGB
display profile (gamma 1.0, [`cicp`](#val-cicp) transfer 8).

**Example** `cicp (linearSrgbProfile ()) = SOME {primaries = 1, transfer = 8, matrix = 0, fullRange = true}`

### <a name="val-displayp3profile"></a>`displayP3Profile`

```sml
val displayP3Profile : unit -> profile
```

`displayP3Profile ()` returns a canonical ICC v4.4.0.0 Display P3 display
profile with sRGB transfer curve and [`cicp`](#val-cicp) primaries 12.

**Example** `description (displayP3Profile ()) = SOME "Display P3"`

### <a name="val-adobergb1998profile"></a>`adobeRgb1998Profile`

```sml
val adobeRgb1998Profile : unit -> profile
```

`adobeRgb1998Profile ()` returns a canonical ICC v4.4.0.0 Adobe RGB (1998)
display profile with gamma `563/256`.

**Example** `description (adobeRgb1998Profile ()) = SOME "Adobe RGB (1998)"`

### <a name="val-sgrayprofile"></a>`sgrayProfile`

```sml
val sgrayProfile : unit -> profile
```

`sgrayProfile ()` returns a canonical ICC v4.4.0.0 sGray display profile
with IEC 61966-2-1 sRGB tone curve.

**Example** `dataSpace (sgrayProfile ()) = Gray`

## PCS and profile-to-profile transforms

### <a name="val-topcsxyz"></a>`toPcsXyz`

```sml
val toPcsXyz : profile * rendering_intent -> real vector -> xyz
```

`toPcsXyz (p, intent) chans` evaluates the device-to-PCS transform of `p`
under `intent`, returning D50 CIE XYZ coordinates.

Staged evaluation: partial application `toPcsXyz (p, intent)` compiles the
profile's tag pipeline once so repeated channel evaluations reuse it.

**Raises** [`IccError`](#exn-iccerror) if `p` is a [`DeviceLink`](#con-devicelink) or [`NamedColor`](#con-namedcolor) profile, lacks
required transform tags, or `chans` has the wrong channel count.

**Example** `Real.abs (#y (toPcsXyz (srgbProfile (), RelativeColorimetric) (Vector.fromList [1.0, 1.0, 1.0])) - 1.0) < 1e~4`

### <a name="val-frompcsxyz"></a>`fromPcsXyz`

```sml
val fromPcsXyz : profile * rendering_intent -> xyz -> real vector
```

`fromPcsXyz (p, intent) c` evaluates the PCS-to-device transform of `p`
under `intent` from D50 CIE XYZ `c` to device channel coordinates.

Staged evaluation: partial application `fromPcsXyz (p, intent)` compiles
the profile's inverse pipeline once for reuse.

**Raises** [`IccError`](#exn-iccerror) if `p` is a [`DeviceLink`](#con-devicelink), [`Abstract`](#con-abstract), or [`NamedColor`](#con-namedcolor)
profile or lacks required transform tags.

**Example** `Vector.length (fromPcsXyz (srgbProfile (), RelativeColorimetric) {x = 0.0, y = 0.0, z = 0.0}) = 3`

### <a name="val-createtransform"></a>`createTransform`

```sml
val createTransform : {src : profile, dst : profile, intent : rendering_intent} -> transform
```

`createTransform {src, dst, intent}` pre-compiles a color transform from
`src` through the D50 PCS into `dst` under `intent`.

**Raises** [`IccError`](#exn-iccerror) if either profile cannot participate in a PCS transform
or is missing required tags.

**Example** `let val t = createTransform {src = srgbProfile (), dst = linearSrgbProfile (), intent = RelativeColorimetric} val (r, _, _) = applyRgb t (0.5, 0.5, 0.5) in Real.abs (r - 0.214041) < 1e~3 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-createtransform.src"></a>`src` | `profile` |  |
| <a name="fld-createtransform.dst"></a>`dst` | `profile` |  |
| <a name="fld-createtransform.intent"></a>`intent` | `rendering_intent` |  |

### <a name="val-createdevicelinktransform"></a>`createDeviceLinkTransform`

```sml
val createDeviceLinkTransform : profile -> transform
```

`createDeviceLinkTransform p` pre-compiles a direct `A2B0` transform for a
[`DeviceLink`](#con-devicelink) (`"link"`) or [`Abstract`](#con-abstract) (`"abst"`) profile.

**Raises** [`IccError`](#exn-iccerror) if `p` is neither a [`DeviceLink`](#con-devicelink) nor an [`Abstract`](#con-abstract)
profile or lacks a valid `A2B0` LUT tag.

### <a name="val-applytransform"></a>`applyTransform`

```sml
val applyTransform : transform -> real vector -> real vector
```

`applyTransform xform chans` applies a compiled transform to a channel
vector matching the transform's source color space.

**Raises** [`IccError`](#exn-iccerror) ([`IncompatibleSpaces`](#con-incompatiblespaces)) if `Vector.length chans` does not
match the source profile's channel count.

**Example** `let val t = createTransform {src = srgbProfile (), dst = sgrayProfile (), intent = RelativeColorimetric} val g = applyTransform t (Vector.fromList [1.0, 1.0, 1.0]) in Vector.length g = 1 andalso Real.abs (Vector.sub (g, 0) - 1.0) < 1e~3 end`

### <a name="val-applyrgb"></a>`applyRgb`

```sml
val applyRgb : transform -> real * real * real -> real * real * real
```

`applyRgb xform (r, g, b)` applies a compiled 3-channel-to-3-channel
transform to an RGB triple.

**Raises** [`IccError`](#exn-iccerror) ([`IncompatibleSpaces`](#con-incompatiblespaces)) if either endpoint of `xform`
does not have 3 channels.

**Example** `let val t = createTransform {src = srgbProfile (), dst = srgbProfile (), intent = RelativeColorimetric} val (r, g, b) = applyRgb t (0.25, 0.5, 0.75) in Real.abs (r - 0.25) < 1e~4 andalso Real.abs (g - 0.5) < 1e~4 andalso Real.abs (b - 0.75) < 1e~4 end`

---

<sub>Generated by runedoc from lib/icc/icc\_sig.sml; do not edit.</sub>
