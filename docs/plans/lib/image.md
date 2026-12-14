# Roadmap: Raster Images, ICC Color Management, Exif Metadata, PNG (Third Edition), and JPEG

Part 1 ([xml.md](xml.md), committed at `c721e789cb`), Part 2
([xml-part2.md](xml-part2.md), committed at `0b21e11455`), and the SVG / CSS /
2D Geometry / Color / Compression roadmap ([svg.md](svg.md), committed at
`68a43e2e9b`) gave Rune pure-SML RFC 1950/1951/1952 compression
(`lib/compress`) and CSS Color 3 & 4 colorimetry (`lib/color`). Building on
those sealed public interfaces—and keeping `lib/unicode`, the compiler build
plans (`rune.plan`, `runedoc.plan`, `runeopt.plan`, `runeisa.plan`), and
[libhosts.sml](../../../tests/runner/libhosts.sml) untouched—this roadmap plans
**five strictly acyclic pure-SML Rune libraries** (`lib/icc`, `lib/exif`,
`lib/image`, `lib/png`, and `lib/jpeg`) delivering a complete, color-managed
raster image representation and full W3C PNG (Third Edition) and ITU-T T.81
JPEG codecs:

- **ICC Color Management (`lib/icc`):** Pure-SML ICC.1:2022-05 (Profile version
  4.4.0.0) and backward-compatible ICC v2.4 (`2.1.0` / `2.4.0`) profile parser,
  contiguous/shared-offset tag-table validator, Matrix-TRC (`XYZ `, `curv`,
  `para` function types `0..4`, `chad`), full multidimensional LUT pipelines
  (`mft1`, `mft2`, `mAB `, `mBA ` with 6-simplex Sakamoto tetrahedral 3D
  interpolation and 4D multilinear CMYK interpolation, plus `DeviceLink`),
  `mluc`/`desc`/`text`/`cicp` tags, Bradford chromatic adaptation, pure-SML
  RFC 1321 MD5 Profile ID computation, and deterministic built-in ICC v4.4
  profile emitters (`sRGB`, `LinearSRgb`, `DisplayP3`, `AdobeRGB1998`,
  `SGray`) ready for `lib/image`, `lib/png`, `lib/jpeg`, upcoming `lib/pdf`
  (`ICCBased` streams and PDF/A–PDF/X `OutputIntents`), and `lib/svg`
  (`icc-color(...)`).
- **Shared TIFF 6.0 / Exif 2.32 Metadata (`lib/exif`):** Pure-SML binary parser
  and writer for little-endian (`'II'`) and big-endian (`'MM'`) TIFF IFD
  structures (IFD0, IFD1, Exif SubIFD `0x8769`, GPS IFD `0x8825`, Interop IFD
  `0xA005`, all 10 TIFF field types, cyclic-offset and bounds guards,
  Orientation `1..8`, DPI/resolution, and rational camera metadata), shared
  identically by W3C PNG Third Edition (`eXIf` chunk) and JPEG (`APP1`
  `"Exif\0\0"` marker) without polluting `lib/image` with format-specific
  metadata codecs.
- **In-Memory Raster Image Container and Color Hub (`lib/image`):** Contiguous
  unboxed strided `Word8Vector.vector` pixel buffers (`offset`, `pitch`, $O(1)$
  zero-copy `subimage` views, and direct pitched-row compatibility with
  [sdl_sig.sml](../../../lib/sdl/sdl_sig.sml) `SDL.withSurfacePixels` and a
  future SVG software rasterizer) paired with scoped mutable `Image.Buffer`
  (`Word8Array.array`); 14 packed pixel layouts (`Gray8`, `GrayAlpha8`, `Rgb8`,
  `Rgba8`, `Bgra8`, `Cmyk8`, `Indexed8`, `Gray16`, `GrayAlpha16`, `Rgb16`,
  `Rgba16`, `Cmyk16`, `Float32x4`, `Float64x4`); orthogonal `color_space`
  covering grayscale, sRGB/Linear, Display P3, Adobe RGB (1998), ProPhoto RGB,
  Rec. 709/2020, HDR `Rec2100Pq`/`Rec2100Hlg`, custom `cHRM`+`gAMA`, full and
  limited `YCbCr`, `DeviceCmyk`, `CieXyzD65`, `CieXyzD50`, `CieLabD50`,
  `Oklab`, and `IccProfile`; explicit `alpha_mode` (`Opaque | Unassociated |
  Premultiplied`); discrete lossless dihedral $D_4$ pixel permutations
  (`flip*`, `rotate*`, `transpose`, `applyOrientation`); LUT-accelerated and
  CIE `XYZ D50` / `Icc` hub conversions (`ImageConvert`); Bayer 4×4 and
  Floyd–Steinberg dithering; and median-cut `Indexed8` palette quantization.
- **W3C PNG Third Edition Codec (`lib/png`):** Complete pure-SML reader, $O(1)$
  header inspector, and writer over `lib/compress` (`Zlib.decompressWithLimit`,
  `Zlib.compress`, `Crc32`) supporting all 5 color types × legal bit depths
  (`1, 2, 4, 8, 16`), all 5 scanline filters plus adaptive minimum-SAD encoder
  selection, Adam7 7-pass interlacing (decode and encode), normative PNG-3
  `cICP > iCCP > sRGB > (cHRM + gAMA) > untagged` color-space precedence,
  HDR metadata (`cICP`, `mDCV`, `cLLI`), `eXIf` (via `lib/exif`), `tRNS`,
  `bKGD`, `pHYs`, `sBIT`, `tIME`, `tEXt`/`zTXt`/`iTXt`, preserved unknown
  ancillary chunks, and Animated PNG (`APNG`: `acTL`, `fcTL`, `fdAT`) raw
  frame access, `Png.coalesceAnimation`, and `Png.encodeAnimation`.
- **ITU-T T.81 / JFIF 1.02 / Adobe JPEG Codec (`lib/jpeg`):** Complete pure-SML
  reader, $O(1)$ header inspector, and writer supporting Huffman Baseline DCT
  (`SOF0`), Extended Sequential DCT (`SOF1`, both 8-bit and 12-bit →
  `Gray16`/`Rgb16`), Progressive DCT (`SOF2` spectral selection & successive
  approximation, **both decode and encode**), and Lossless Spatial DPCM
  (`SOF3` predictors `1..7`, `2..16`-bit); `DRI`/`RST0..7` restart intervals
  and `DNL`; scaled 64-bit integer Loeffler–Ligtenberg–Moschytz (LLM) and
  IEEE-754 float reference 8×8 FDCT/IDCT; separable `[3/4, 1/4]` triangle
  ("fancy") chroma upsampling (`4:4:4`, `4:2:2`, `4:2:0`, `4:4:0`, general
  $H_i \times V_i \in \{1..4\}$); JFIF `APP0` / Exif `APP1` / multi-chunk
  >64 KiB ICC `APP2` / Adobe `APP14` (`RGB`, `YCbCr`, Photoshop inverted
  `CMYK`, and inverted `YCCK`) color-space resolution; configurable quality
  `1..100` and custom quantization tables; and 2-pass T.81 Annex K.2 16-bit
  length-limited optimal Huffman encoding.
- **Explicit non-goal:** Vector drawing, Porter–Duff alpha compositing, affine
  resampling/scaling, convolution/blur filters, and font shaping are out of
  scope and deferred to the future SVG rendering roadmap. Every data model in
  `lib/image` (`Image.t`, `Image.Buffer.t`, `alpha_mode`, `Bgra8`/`Float32x4`,
  pitched row buffers) is designed so the future SVG renderer and `lib/sdl`
  consume it directly without breaking changes.

Written on 2026-12-07 in the `xml_roadmap_documentation` worktree on top of
XML Part 1 (`c721e789cb`), XML Part 2 (`0b21e11455`), and SVG (`68a43e2e9b`).
All ten architectural decisions (`D1`–`D10`) were approved by the owner on
2026-12-07 (*Decisions*).

What it rests on:

- **The codebase.** Inspection of existing sealed pure-SML libraries and Basis
  packing modules ([zlib_sig.sml](../../../lib/compress/zlib_sig.sml),
  [deflate_sig.sml](../../../lib/compress/deflate_sig.sml),
  [crc32_sig.sml](../../../lib/compress/crc32_sig.sml),
  [color_sig.sml](../../../lib/color/color_sig.sml),
  [color_palette_sig.sml](../../../lib/color/color_palette_sig.sml),
  [sdl_sig.sml](../../../lib/sdl/sdl_sig.sml),
  [pack_word.sml](../../../lib/basis/pack_word.sml),
  [pack_real.sml](../../../lib/basis/pack_real.sml)), and the repository build
  and test wiring ([Makefile](../../../Makefile),
  [tools.sml](../../../tests/runner/tools.sml),
  [libhosts.sml](../../../tests/runner/libhosts.sml),
  [exampleprojects.sml](../../../tests/runner/exampleprojects.sml),
  [external-main.sml](../../../tests/runner/external-main.sml)).
- **The specifications.** W3C Portable Network Graphics (PNG) Specification
  (Third Edition), ITU-T Recommendation T.81 (ISO/IEC 10918-1 JPEG), ITU-T
  T.83 (JPEG Compliance Testing), JFIF Version 1.02 (`jfif3.pdf`), ICC
  Specification `ICC.1:2022-05` (Profile version 4.4.0.0) and `ICC.1:2001-04`
  (v2.4), ITU-T H.273 (`cICP`), Adobe Technical Notes #5116/#5416 (`APP14`),
  CIPA DC-008 Exif 2.32 / Adobe TIFF 6.0, IEC 61966-2-1 (`sRGB`), SMPTE ST
  2084 (`PQ`), ARIB STD-B67 (`HLG`), and IETF RFC 1321 (MD5), RFC 1950 (ZLIB),
  and RFC 1951 (DEFLATE) (*What the specifications say*).
- **The literature and existing implementations.** `libpng 1.6`, Independent
  JPEG Group (`jpeg-6b`/`9`) and `libjpeg-turbo 2.1`, Marti Maria's `Little
  CMS 2.14` (`lcms2`), Rust `image-rs` / `png` / `zune-jpeg` / `zune-png` /
  `moxcms`, Go `image/png` and `image/jpeg`, OCaml `imagelib`, `stb_image`,
  Loeffler–Ligtenberg–Moschytz (1989) fast 1D-DCT, Sakamoto tetrahedral 3D
  CLUT interpolation, and Heckbert (1982) / Wu (1992) color quantization
  (*What the literature and implementations do*).

## Status

| Milestone | What | Depends on | State |
|---|---|---|---|
| M0 | This roadmap (`docs/plans/lib/image.md`) | SVG (`68a43e2e9b`) | done 2026-12-07 |
| M1 | `lib/icc`: ICC v2.4 & v4.4 (`ICC.1:2022-05`) parser, tag validator, Matrix-TRC (`curv`/`para` `0..4`), 3D/4D CLUTs (`mft1`/`mft2`/`mAB `/`mBA `), Bradford adaptation, RFC 1321 MD5 Profile ID, canonical v4.4 profile emitters | M0 | done 2026-12-07 |
| M2 | `lib/exif`: TIFF 6.0 / Exif 2.32 binary reader & writer (`'II'`/`'MM'`, IFD0/IFD1/ExifIFD/GPSIFD/InteropIFD, cycle guards, Orientation `1..8`, DPI & rational helpers) | M0 | done 2026-12-07 |
| M3 | `lib/image` core (`Image`): 14 packed strided layouts (`8-bit`, `16-bit`, `Indexed8`, `CMYK`, `Bgra8`, `Float32x4`, `Float64x4`), orthogonal `color_space` & `alpha_mode`, $O(1)$ `subimage`, scoped mutable `Buffer`, discrete dihedral $D_4$ & `applyOrientation` | M1 | done 2026-12-07 |
| M4 | `lib/image` conversion (`ImageConvert`): LUT-accelerated fast paths, CIE `XYZ D50` / `Icc` hub, linear premultiply/unpremultiply, Bayer 4×4 & Floyd–Steinberg dithering, median-cut `Indexed8` palette quantization | M3 | done 2026-12-07 |
| M5 | `lib/png` reader: chunk/CRC-32 framing, bounded `lib/compress` ZLIB, all 5 color types × `1..16`-bit, 5 scanline filters, Adam7 7-pass decoder, PNG-3 `cICP > iCCP > sRGB > cHRM+gAMA` precedence, `mDCV`/`cLLI`/`eXIf`/`tRNS`/text chunks | M2, M4 | done 2026-12-07 |
| M6 | `lib/png` writer & APNG: adaptive min-SAD filter heuristic, Adam7 encoder, metadata chunk emitter, `acTL`/`fcTL`/`fdAT` reader, `Png.coalesceAnimation`, and `Png.encodeAnimation` | M5 | done 2026-12-07 |
| M7 | `lib/jpeg` reader (`SOF0`, `SOF1` 8/12-bit, `SOF3` lossless DPCM `2..16`-bit): marker framing, MSB Huffman, `DRI`/`RST0..7`/`DNL`, LLM & float IDCT, fancy `[3/4, 1/4]` chroma upsampling, JFIF/Exif/multi-chunk ICC `APP2`/Adobe `RGB`/`CMYK`/`YCCK` state machine | M2, M4 | done 2026-12-07 |
| M8 | `lib/jpeg` progressive (`SOF2` decode & encode) and `SOF0` encoder: spectral selection & successive approximation (`Ah`/`Al`, `EOBn`, AC refinement), quality `1..100`, 2-pass Annex K.2 optimal Huffman, multi-chunk `APP2` ICC & Exif writer | M7 | done 2026-12-07 |
| M9 | Pure-SML `bin/rune-external` runners (`pngconf`, `jpegconf`, `iccconf`) and live differential suites against installed `libpng 1.6.43`, `libjpeg-turbo 2.1.5`, `Little CMS 2.14`, `ImageMagick 6.9.12 Q16`, and `/usr/bin/pngfix` | M6, M8 | done 2026-12-07 |
| M10 | Four standalone example projects (`examples/image/{inspect_convert,color_pipeline,apng_sprite,jpeg_lab}.{build,sml}`) registered in `ExampleProjects` (`gate = Ordinary`) for 7-host `cross/examples/image/*` verification | M9 | done 2026-12-07 |
| M11 | Performance & allocation benchmarks (4K / megapixel PNG & JPEG codecs, ICC transforms, `-O2 --count` on `bin/runevm`, and capped-heap decompression-bomb / scan-bomb stress checks) | M9 | done 2026-12-07 |
| M12 | Full `runedoc` pages (`docs/lib/{icc,exif,image,png,jpeg}`), `make check-docs`, `--tier test-lib`, `--tier test-install`, and final `make check` | M10, M11 | done 2026-12-07 |

Parallelism in the DAG:

- `M1` (`lib/icc`) and `M2` (`lib/exif`) have zero mutual dependencies and run
  in parallel from day one.
- Once `M1` lands, `M3` (`Image` container) → `M4` (`ImageConvert` hub) runs
  independently of `M2`.
- Once `M2` and `M4` land, the entire PNG track (`M5` → `M6`) and the entire
  JPEG track (`M7` → `M8`) proceed fully in parallel.
- Once `M6` and `M8` land, `M9` (conformance runners & differential oracles),
  `M10` (example projects), and `M11` (benchmarks & bomb tests) run in parallel
  into final `M12` documentation and verification sign-off.

## The request, and where this roadmap objects

The owner's draft brief, as written:

> - this is a draft roadmap to add a image libraries to rune
>   - read critically and object where you disagree
> - the image library should live under lib/image
>   - hold an in-memory representation of an image in a variety of color-space and pixel formats
>   - can convert between color-spaces and pixel-formats
>   - image modification is by pixel data only for now. image drawing and composition will be part of a future svg rendering roadmap
> - we want lib/jpeg and lib/png to support reading and writing JPEG and PNG images
>   - represents the images via lib/image. any JPEG and PNG specific meta data handling and low-level supprort if via lib/jpeg and lib/png
>   - you may decide you also need a lib/icc for ICC color profiles
> - the specs:
>   - https://www.w3.org/TR/png-3/
>   - https://jpeg.org/jpeg/index.html
>   - https://www.w3.org/Graphics/JPEG/
>   - https://www.w3.org/Graphics/JPEG/itu-t81.pdf
>   - https://www.w3.org/Graphics/JPEG/jfif3.pdf
>   - https://archive.color.org/specification/ICC.1-2022-05.pdf
> - testing
>   - we can test against well-known jpeg and png conformance datasets and validators
>   - we can test against well-knonw jpeg and png implementations
> - examples under examples/image

| The brief asks | Answered in |
|---|---|
| Read critically and object where you disagree | *Critical objections and refinements* below; `D1`–`D10` (all approved 2026-12-07) |
| `lib/image` in-memory representation across color spaces and pixel formats + conversion | Objections 2–3, `D2`, `D3`, `M3`–`M4` |
| Pixel-data modification only; drawing and compositing deferred to future SVG renderer | Objection 3, `D2`, `D3`, `M3` |
| `lib/png` (PNG-3) and `lib/jpeg` (T.81 + JFIF) representing images via `lib/image`, format metadata in codecs | Objections 5–8, `D5`, `D6`, `M5`–`M8` |
| Decide whether `lib/icc` is needed (plus shared `lib/exif`) | Objections 1, 4, `D1`, `D4`, `M1`–`M2` |
| Specs: PNG-3, ITU-T T.81, JFIF 1.02, ICC.1:2022-05 | *What the specifications say*, `M1`, `M5`–`M8` |
| Test against conformance datasets, validators, and well-known implementations | Objection 10, `D10`, *Testing and verification*, `M9`, `M11`–`M12` |
| Examples under `examples/image` | *Example programs*, `M10` |

### Critical objections and refinements

Ten technical realities in raster color management, PNG-3, and ITU-T T.81 JPEG
require explicit refinements before implementation begins.

1. **Objection / Confirmation: Not only must `lib/icc` be a separate library, shared TIFF/Exif IFD metadata also belongs in its own `lib/exif` library (`D1`).**
   - *Why `lib/icc` cannot live inside `lib/png` or `lib/jpeg`:* Both PNG
     (`iCCP` zlib-compressed chunk) and JPEG (`APP2` `"ICC_PROFILE\0"`
     multi-segment `1..N` markers—necessary because JPEG markers cap at 65,533
     bytes while real CMYK/Lab CLUT profiles such as
     `/usr/share/color/icc/ITULab.icc` are 431 KB) embed ICC profiles. More
     fundamentally, `lib/image` itself must carry `Icc.profile` inside
     `Image.color_space` so `ImageConvert` can transform profiled RGB, Gray,
     Lab, and CMYK images through the D50 Profile Connection Space (PCS).
     Upcoming `lib/pdf` (`ICCBased` color spaces and PDF/A–PDF/X
     `OutputIntents`) and `lib/svg` (`icc-color(...)`) will also import
     `lib/icc` without pulling in raster codecs.
   - *Why `lib/exif` should also be separate:* Both W3C PNG Third Edition
     (`eXIf` chunk, promoted to core in `png-3`) and JPEG (`APP1`
     `"Exif\0\0"`) embed the **identical TIFF 6.0 / Exif 2.32 binary IFD
     structure** (`'II'`/`'MM'`, `0x002A`, IFD0, ExifIFD `0x8769`, GPSIFD
     `0x8825`, InteropIFD `0xA005`, Tag `0x0112` `Orientation` `1..8`, DPI,
     and camera rational tags). Putting `Exif : EXIF` in a compact pure-SML
     `lib/exif` library keeps format-specific metadata out of `lib/image`
     (strictly honoring the brief's separation) while eliminating duplicated
     TIFF-IFD parsing and serialization between `lib/png` and `lib/jpeg`.

2. **Objection: Conflating storage layout, color space, and alpha association—or storing pixels as boxed SML records—creates both combinatorial bloat and catastrophic GC overhead (`D2`).**
   - A single 4K image ($3840 \times 2160 = 8{,}294{,}400$ pixels) stored as a
     polymorphic vector of boxed `{r : real, g : real, b : real, a : real}`
     records allocates >330 MiB of heap headers and pointer chasing, whereas an
     unboxed `Word8Vector.vector` stores the same 4K `Rgba8` image in a flat
     33.18 MiB with zero per-pixel headers.
   - Similarly, merging storage layout and color space into one flat enum
     either explodes ($14 \times 23 \times 3 = 966$ combinations) or forces
     lossy down-conversion of 16-bit PNGs, 12-bit JPEGs, CMYK print files, and
     HDR `cICP` floats into 8-bit `sRGB`.
   - Therefore `lib/image` orthogonally separates:
     1. **`pixel_layout`** (14 packed unboxed byte layouts over `Word8Vector` /
        `Word8Array` using Basis `PackWord16Little`, `PackReal32Little`, and
        `PackReal64Little`: `Gray8`, `GrayAlpha8`, `Rgb8`, `Rgba8`, `Bgra8` for
        direct `lib/sdl`/Cairo compatibility, `Cmyk8`, `Indexed8`, `Gray16`,
        `GrayAlpha16`, `Rgb16`, `Rgba16`, `Cmyk16`, `Float32x4`, `Float64x4`),
     2. **`color_space`** (validated at construction time against the layout's
        channel family: grayscale, trichromatic RGB, YCbCr, subtractive CMYK,
        device-independent `CieXyzD65`/`CieXyzD50`/`CieLabD50`/`Oklab`, or
        `IccProfile`), and
     3. **`alpha_mode = Opaque | Unassociated | Premultiplied`** (essential
        because PNG requires unassociated straight alpha while `lib/sdl`
        blending and SVG filters operate in premultiplied alpha).
   - Storing `{offset : int, pitch : int}` alongside `bytes : Word8Vector.vector`
     makes `Image.subimage` $O(1)$ zero-copy and matches `SDL.withSurfacePixels`
     (`{bytes, pitch, width, height, format}`) directly.

3. **Refinement: Crisp boundary of "pixel-data modification only" in `lib/image` (`D3`).**
   - Vector drawing, Porter–Duff alpha compositing/blending, affine resampling
     (bilinear/bicubic/Lanczos), convolution kernels, and font rasterization
     are strictly excluded and deferred to the future SVG rendering roadmap.
   - Pure discrete pixel-grid operations *belong* in `lib/image` now because
     codecs and real users need them immediately: single-pixel and row-slice
     access, `tabulate` / `mapPixels` / `foldPixels`, scoped mutable
     `Image.Buffer`, $O(1)$ strided `subimage` & compact `crop`, exact lossless
     dihedral $D_4$ lattice symmetries (`flipHorizontal`, `flipVertical`,
     `transpose`, `rotate90`, `rotate180`, `rotate270`, and
     **`applyOrientation`** covering all 8 Exif orientations `1..8` without
     importing `lib/exif`), channel extraction/combination, `withAlpha` /
     `stripAlpha`, LUT-accelerated + CIE `XYZ D50` / `Icc` hub conversions
     (`ImageConvert.convertWith`), and deterministic quantization
     (`RoundNearest | OrderedBayer4x4 | FloydSteinberg` + median-cut `Indexed8`
     palette construction).

4. **Objection: Citing only `ICC.1-2022-05.pdf` (ICC v4.4) hides two major real-world pitfalls: ubiquitous legacy ICC v2.4 profiles and CMYK/Lab multidimensional CLUTs (`D4`).**
   - Most embedded `iCCP` chunks in existing PNGs (including `PngSuite`, since
     PNG Second Edition explicitly mandated ICC v2!) and camera JPEGs are
     **ICC v2 (`2.1.0` / `2.4.0`)**, which omit `chad`, use `textDescriptionType`
     (`desc`) instead of `mluc`, use `lut8Type`/`lut16Type` (`mft1`/`mft2`),
     and encode 16-bit PCSLAB with $L^* = 100.0 \mapsto \texttt{0xFF00}$ rather
     than v4's `0xFFFF`!
   - Furthermore, Matrix-TRC-only color management fails completely on CMYK
     output profiles (`prtr`) and Lab profiles such as `/usr/share/color/icc/ITULab.icc`.
   - Therefore `lib/icc` supports **both ICC v2.4 and ICC v4.4 (`ICC.1:2022-05`)**,
     implements full Matrix-TRC (`curv` and `para` `0..4`) **and** full 3D/4D
     multidimensional LUT pipelines (`mft1`, `mft2`, `mAB `, `mBA `,
     `DeviceLink`) with Sakamoto tetrahedral 3D and multilinear 4D
     interpolation, and provides built-in deterministic ICC v4.4 profile
     writers with RFC 1321 MD5 Profile IDs.

5. **Objection: W3C PNG Third Edition (`w3.org/TR/png-3/`) is a substantial upgrade over classic PNG 2003, and APNG frame reconstruction needs a clean home without violating `lib/image`'s no-compositing rule (`D5`).**
   - PNG-3 promotes **HDR/WCG** (`cICP`, `mDCV`, `cLLI`), **`eXIf`**, arbitrary
     ICC version **`iCCP`**, and **APNG** (`acTL`, `fcTL`, `fdAT`) into the
     normative specification, and enforces a strict color-space precedence
     order: **`cICP` > `iCCP` > `sRGB` > (`cHRM` + `gAMA`) > untagged**.
   - APNG sub-frames (`fdAT`) may be delta sub-rectangles with
     `DisposeOpBackground`/`DisposeOpPrevious` and `BlendOpOver`. Keeping
     `Png.decode` focused on the static default `Image.t`, exposing raw
     sub-frames in `Png.decodeDocument`, and isolating the exact 15-line
     `PNG-3 §11.3.7` canvas reconstruction rule inside `Png.coalesceAnimation`
     (plus `Png.encodeAnimation`) gives full PNG-3 APNG support without leaking
     a general compositing engine into `lib/image`.

6. **Objection: ITU-T T.81 (`itu-t81.pdf`) defines patent-era modes virtually absent in the wild while leaving progressive encoding and 12-bit/lossless details subtle (`D6a`).**
   - T.81 defines 13 `SOF` frame markers, including Hierarchical progression
     (`SOF5..7`, `SOF13..15`, `DHP`, `EXP`) and QM Arithmetic coding
     (`SOF9..11`, `DAC`). Mainstream web browsers (Blink, Gecko, WebKit) omit
     both.
   - Real-world interoperability requires full Huffman support for:
     - `SOF0` Baseline Sequential DCT (8-bit),
     - `SOF1` Extended Sequential DCT (8-bit with 4 Huffman tables **and 12-bit
       precision** → `Gray16`/`Rgb16`),
     - `SOF2` **Progressive DCT** (multi-scan spectral selection `Ss..Se` and
       successive approximation `Ah/Al` — **both decode and encode**, since
       >30% of web JPEGs are progressive), and
     - `SOF3` **Lossless Spatial DPCM** (predictors `1..7`, `2..16`-bit),
     plus `DRI`/`RST0..7` restart intervals, `DNL`, stuffed/fill `0xFF` bytes,
     and 2-pass optimal Huffman encoding.
   - `lib/jpeg` implements all four Huffman modes (`SOF0`, `SOF1`, `SOF2`,
     `SOF3`) and raises structured `JpegError` (`UnsupportedArithmeticCoding` /
     `UnsupportedHierarchicalMode`) on `SOF5..7` and `SOF9..15`.

7. **Objection: ITU-T T.81 is completely color-blind and JFIF 1.02 only covers Grayscale and 3-channel `YCbCr`, omitting Adobe inverted `CMYK`/`YCCK` and multi-segment ICC `APP2` (`D6b`).**
   - T.81 only assigns numeric component IDs `C_i` (`1..255`). Decoding
     real-world JPEGs accurately requires the exact `libjpeg-turbo` marker
     precedence across JFIF `APP0`, Exif `APP1`, multi-segment ICC `APP2`
     (`"ICC_PROFILE\0"` `seq/count`, reassembling profiles >64 KiB on decode
     and splitting at ≤65,519 bytes on encode), Adobe `APP14` (`"Adobe"`), and
     `SOF` component IDs (`1,2,3` vs `'R','G','B'`).
   - Crucially, Photoshop/Adobe 4-component JPEGs store **inverted ink
     polarity** (`0 = 100% ink`, `255 = 0% ink`) in both `APP14 transform = 0`
     (`CMYK`) and `APP14 transform = 2` (`YCCK`); ignoring this produces
     photographic negatives!

8. **Refinement: JPEG IDCT precision and chroma upsampling directly determine ITU-T T.83 compliance and PSNR against `libjpeg-turbo` (`D6c`).**
   - Naive nearest-neighbor chroma upsampling degrades PSNR by 3–5 dB on sharp
     color transitions and produces visible 2×2 chroma blocks. `lib/jpeg`
     defaults to IJG's separable `[3/4, 1/4]` triangle ("fancy") chroma
     upsampler (with selectable `BoxNearest`), implements both scaled 64-bit
     integer Loeffler–Ligtenberg–Moschytz (LLM) 1D-separable 8×8 FDCT/IDCT
     (matching IJG `ISLOW` within ≤1 LSB) and exact IEEE-754 float reference
     DCT/IDCT, and replicates edge pixels on non-MCU-aligned encode dimensions
     to suppress boundary ringing.

9. **Objection: Untrusted PNG and JPEG headers are classic decompression-bomb, pixel-flood, and progressive-scan-bomb attack vectors (`D7`, `D8`).**
   - A valid 350-byte PNG with `IHDR` `65535 × 65535` expands a single ZLIB
     stream of zeros into 17.2 GiB of `Rgba8`; a tiny progressive JPEG can
     declare hundreds of degenerate `SOS` scans ("progressive scan bomb").
   - Both `lib/png` and `lib/jpeg` enforce configurable `limits`
     (`maxWidth = 32768`, `maxHeight = 32768`, `maxPixels = 67108864` [64 MP],
     `maxMetadataBytes = 16 MiB`, `maxScans`/`maxFrames = 64`) on `IHDR` /
     `SOF` **before** allocating pixel buffers, route every PNG ZLIB stream
     through `Zlib.decompressWithLimit (SOME exactExpectedBytes)`, and expose
     non-decoding $O(1)$ `inspectHeader` entry points alongside structured
     typed error records `{code, offset : int option, message}`.

10. **Refinement: Pure 7-bit ASCII SML '97, `runedoc` compliance, and 4-tier differential verification without new host dependencies (`D9`, `D10`).**
    - All five libraries use plain Rune 63-bit `int` and `real`, pure 7-bit
      ASCII source, opaque `seal_*.sml` sealing, `Area: Graphics` on
      `signature` comments only, and expanded usage heads verified by
      `make docs` / `make check-docs`.
    - Verification spans four tiers: deterministic in-tree unit suites,
      QuickCheck property laws, live differential oracles against **already
      installed** `libpng 1.6.43`, `libjpeg-turbo 2.1.5`, `Little CMS 2.14`,
      `ImageMagick 6.9.12 Q16`, and `/usr/bin/pngfix`, and three pure-SML
      `bin/rune-external` conformance runners (`pngconf`, `jpegconf`,
      `iccconf`).

## Where we are

### Existing Rune libraries reused without touching internals

- **`lib/compress`** ([zlib_sig.sml](../../../lib/compress/zlib_sig.sml),
  [deflate_sig.sml](../../../lib/compress/deflate_sig.sml),
  [crc32_sig.sml](../../../lib/compress/crc32_sig.sml)): RFC 1950 `Zlib.compress`
  (levels `Store`, `Fast`, `Default`, `Best`) and `Zlib.decompressWithLimit`,
  plus incremental/whole-buffer IEEE 802.3 `Crc32` (`init`, `updateSlice`,
  `update`, `finish`, `compute`). Used directly by `lib/png`.
- **`lib/color`** ([color_sig.sml](../../../lib/color/color_sig.sml),
  [color_palette_sig.sml](../../../lib/color/color_palette_sig.sml)): CSS Color
  3 & 4 spaces (`srgb`, `linear_rgb`, `xyz_d65`, `lab`, `oklab`, `cmyk`) and
  Bradford `D65 <-> D50` chromatic adaptation conventions. Used by `lib/icc`
  and `lib/image` (`ImageConvert.toColor`).
- **Rune Basis binary packing** ([pack_word.sml](../../../lib/basis/pack_word.sml),
  [pack_real.sml](../../../lib/basis/pack_real.sml)): `PackWord16Big`,
  `PackWord16Little`, `PackWord32Big`, `PackWord32Little`, `PackReal32Little`,
  `PackReal64Little` (plus `Word8Vector`, `Word8Array`, `Word8VectorSlice`,
  `Word8ArraySlice`, `Int32`, `Word32`).
- **`lib/sdl`** ([sdl_sig.sml](../../../lib/sdl/sdl_sig.sml)): not a dependency
  of `lib/image`, but `SDL.withSurfacePixels` (`{bytes : Word8Array.array,
  pitch : int, width : int, height : int, format : Word32.word}`) informs our
  strided buffer layout and `Bgra8` pixel format so SDL users can blit
  `Image.t` via `Image.copyToStrided` in one call.
- **`lib/test` & `lib/test/property`**: unit assertions and QuickCheck
  property-based shrinking.

### Baseline machine tools (probed 2026-12-07)

All reference C libraries, Python bindings, CLI validators, and system ICC
profiles needed for Tier 3 differential verification and Tier 4 conformance
testing are **already installed on the host** (zero additional `apt` packages
required):

- **`libpng 1.6.43`** (`libpng16.so.16`, `libpng-dev`, `/usr/bin/pngfix`,
  `/usr/bin/png-fix-itxt`) — canonical PNG reference library and chunk validator.
- **`libjpeg-turbo 2.1.5`** (`libjpeg.so.8`, `libjpeg-turbo8-dev`) — canonical
  IJG-compatible JPEG reference library.
- **`Little CMS 2.14`** (`liblcms2.so.2`, exposed via Python `PIL.ImageCms`
  and `ctypes`) — canonical ICC v2/v4 color management module (CMM).
- **`Pillow 10.2.0`** (`PIL.Image`, `PIL.ImageCms`, `PIL.PngImagePlugin`,
  `PIL.JpegImagePlugin`, `PIL.ExifTags`) with `jpg=True`, `zlib=True`,
  `libtiff=True`.
- **`ImageMagick 6.9.12 Q16`** (`/usr/bin/convert`, `/usr/bin/identify`) —
  16-bit quantum depth (`Q16`), enabling exact 16-bit PNG and CMYK/YCCK JPEG
  differential checks.
- **`Netpbm 11.05.02`** (`pnmtopng`, `pngtopam`, `jpegtopnm`, `ppmtojpeg`).
- **System ICC v2/v4 profiles** in `/usr/share/color/icc/`: `sRGB.icc` (6.9 KB),
  `compatibleWithAdobeRGB1998.icc`, `Gray.icc`, `Gray-CIE_L.icc`,
  `ITULab.icc` (431 KB multidimensional CLUT), `LCMSLABI.ICM` (154 KB),
  `LCMSXYZI.ICM` (154 KB), `LStar-RGB.icc`, `CineLogCurve.icc`.
- *(Purely optional host utilities: `libjpeg-turbo-progs`, `pngcheck`, `exiv2`
  — not required by any test gate.)*

## What the specifications say

This section consolidates the binary layouts, tables, mathematical transforms,
and spec-mandated edge cases across all five libraries so every milestone is
unambiguous.

### 1. ICC.1:2022-05 (v4.4) and ICC.1:2001-04 (v2.4) (`lib/icc`)

#### 128-byte profile header and tag table

| Byte range | Field | Format / Rule |
|---|---|---|
| `0..3` | Profile size | `u32be`, must equal exact byte length of buffer |
| `4..7` | Preferred CMM type | 4-byte ASCII signature |
| `8..11` | Profile version | `major : u8`, `minor (hi nibble) . bugfix (lo nibble) : u8`, `0, 0`; accept `major = 2` and `major = 4` |
| `12..15` | Device class | `'scnr'`, `'mntr'`, `'prtr'`, `'link'`, `'spac'`, `'abst'`, `'nmcl'` |
| `16..19` | Data colour space | `'GRAY'`, `'RGB '`, `'CMYK'`, `'XYZ '`, `'Lab '` (plus generic 4CC passthrough) |
| `20..23` | PCS | `'XYZ '` or `'Lab '` (for `'link'`, target device space) |
| `24..35` | Date/time | 6 × `u16be` (`year, month, day, hour, min, sec`) |
| `36..39` | Signature | Must equal `'acsp'` (`0x61637370`) |
| `40..43` | Primary platform | `'APPL'`, `'MSFT'`, `'SGI '`, `'SUNW'`, or `0` |
| `44..47` | Profile flags | `u32be` (zeroed when computing MD5 Profile ID) |
| `64..67` | Rendering intent | `u32be`: `0 = Perceptual`, `1 = RelativeColorimetric`, `2 = Saturation`, `3 = AbsoluteColorimetric` (zeroed for MD5 Profile ID) |
| `68..79` | PCS illuminant | 3 × `s15Fixed16Number`: D50 `X = 0x0000F6D6` (`0.96420288`), `Y = 0x00010000` (`1.0`), `Z = 0x0000D32D` (`0.82490540`) |
| `84..99` | Profile ID | 16-byte RFC 1321 MD5 of the full profile with bytes `44..47`, `64..67`, and `84..99` temporarily set to `0` (`ICC.1:2022-05 §7.2.18`) |
| `128..131` | Tag count $N$ | `u32be`; followed by $N$ 12-byte records `(sig : 4B, offset : u32be, size : u32be)` |

Tag table validation rules (`ICC.1:2022-05 §7.3`):

- Every tag `offset` must satisfy `offset >= 132 + 12 * N`, `offset mod 4 = 0`,
  and `offset + size <= profileSize` (checked without overflow).
- Multiple tags may legally share an identical `(offset, size)` pair (common
  when `rTRC`, `gTRC`, `bTRC` point to one shared sRGB curve). Distinct ranges
  must not partially overlap.
- Fixed-point codecs: `s15Fixed16Number` = signed 32-bit integer divided by
  `65536.0`; `u16Fixed16Number` = unsigned 32-bit integer divided by `65536.0`;
  `u8Fixed8Number` = unsigned 16-bit integer divided by `256.0`;
  `u1Fixed15Number` (16-bit PCSXYZ) = unsigned 16-bit integer divided by
  `32768.0` (range $[0, 1 + 32767/32768] \approx 1.99997$).

#### Critical ICC v2 vs v4 16-bit PCSLAB encoding distinction

Evaluating `mft2` (ICC v2 `lut16Type`) vs `mAB `/`mBA ` (ICC v4 `lutAToBType` /
`lutBToAType`) in `Lab ` PCS requires observing the normative encoding shift
documented in `ICC.1:2022-05 Annex A.3` and `Little CMS 2.14`:

- **v2 16-bit PCSLAB (`mft2`):**
  $$L^* = \frac{u_{16}}{65280.0} \times 100.0 \quad (\texttt{0xFF00} \mapsto 100.0), \qquad a^* = \frac{u_{16}}{256.0} - 128.0, \qquad b^* = \frac{u_{16}}{256.0} - 128.0$$
- **v4 16-bit PCSLAB (`mAB ` / `mBA `):**
  $$L^* = \frac{u_{16}}{65535.0} \times 100.0 \quad (\texttt{0xFFFF} \mapsto 100.0), \qquad a^* = \frac{u_{16}}{257.0} - 128.0, \qquad b^* = \frac{u_{16}}{257.0} - 128.0$$
- **8-bit PCSLAB (`mft1` and 8-bit CLUTs):**
  $$L^* = \frac{u_8}{255.0} \times 100.0, \qquad a^* = u_8 - 128.0, \qquad b^* = u_8 - 128.0$$

Ignoring this v2/v4 difference introduces a systematic $\Delta E_{00} \approx 0.4$
bias when cross-checking against `Little CMS 2.14`.

#### Curve tags (`curv` and `para`)

- **`curveType` (`'curv'`):**
  - `count = 0`: identity $y = x$.
  - `count = 1`: pure power $y = x^{\gamma}$ where $\gamma = u_{16} / 256.0$
    (`u8Fixed8Number`); inverse $x = y^{1/\gamma}$.
  - `count = n >= 2`: uniform 16-bit LUT over $[0, 1]$ with linear
    interpolation; inverse via binary search on monotonically non-decreasing
    table entries (with flat-segment midpoint handling).
- **`parametricCurveType` (`'para'`, `ICC.1:2022-05 Table 68`):** all five
  function types `0..4` (clamping domain inputs to $[0, 1]$ per spec):
  - Type `0` ($g$): $Y = X^g$.
  - Type `1` ($g, a, b$): $Y = (a X + b)^g$ for $X \ge -b/a$, else $0$.
  - Type `2` ($g, a, b, c$): $Y = (a X + b)^g + c$ for $X \ge -b/a$, else $c$.
  - Type `3` ($g, a, b, c, d$ — exact IEC 61966-2-1 sRGB):
    $$Y = \begin{cases} (a X + b)^g & X \ge d \\ c X & X < d \end{cases}$$
  - Type `4` ($g, a, b, c, d, e, f$):
    $$Y = \begin{cases} (a X + b)^g + e & X \ge d \\ c X + f & X < d \end{cases}$$
  Every type `0..4` has an exact closed-form analytical inverse over the
  threshold $Y_d = c d + f$.

#### Matrix-TRC, Multidimensional LUTs (`mft1`/`mft2`/`mAB `/`mBA `), and Bradford Adaptation

- **Matrix-TRC RGB (`rXYZ`, `gXYZ`, `bXYZ`, `rTRC`, `gTRC`, `bTRC`):**
  1. Device → PCSXYZ: linearize each channel through its TRC, then multiply by
     the $3\times 3$ column matrix $[rXYZ \; gXYZ \; bXYZ]$.
  2. PCSXYZ → Device: multiply by $[rXYZ \; gXYZ \; bXYZ]^{-1}$, clamp to
     $[0, 1]$ (or preserve extended range when outputting to float), and apply
     each inverse TRC.
- **Gray-TRC (`kTRC`):** linearize $y = \text{kTRC}(g)$ and scale D50 PCSXYZ
  $(y X_{D50}, y Y_{D50}, y Z_{D50})$; inverse takes $Y$ from PCSXYZ and
  applies $\text{kTRC}^{-1}(Y)$.
- **LUT pipeline order:**
  - `mft1` (`lut8Type`) & `mft2` (`lut16Type`): optional $3\times 3$ Matrix
    (applied only when input space is `XYZ `) → Input 1D LUTs → $N$-D CLUT →
    Output 1D LUTs.
  - `mAB ` (`lutAToBType`, Device → PCS): optional `A` curves → CLUT → `M`
    curves → $3\times 3 + 3$ Matrix → `B` curves.
  - `mBA ` (`lutBToAType`, PCS → Device): `B` curves → $3\times 3 + 3$ Matrix →
    `M` curves → CLUT → optional `A` curves.
  - Tag priority by rendering intent: `Perceptual -> A2B0/B2A0`,
    `RelativeColorimetric | AbsoluteColorimetric -> A2B1/B2A1` (falling back
    to `A2B0/B2A0` if absent, then Matrix-TRC), `Saturation -> A2B2/B2A2`.
- **Sakamoto 6-simplex tetrahedral 3D CLUT interpolation** (for 3-input RGB /
  Lab CLUTs; matches `Little CMS 2.14` and avoids trilinear diagonal-axis
  kinks): given fractional cell coordinates $(f_x, f_y, f_z) \in [0, 1]^3$ and
  the 8 cell corners $c_{000} \dots c_{111}$, sort $(f_x, f_y, f_z)$ into one
  of the 6 simplices (e.g., when $f_x \ge f_y \ge f_z$:
  $c_{000} + f_x (c_{100} - c_{000}) + f_y (c_{110} - c_{100}) + f_z (c_{111} - c_{110})$).
  For 4-input CMYK CLUTs, evaluate exact 16-corner 4D multilinear
  interpolation (and 1D/2D linear/bilinear for lower-dimensional tables).
- **Bradford chromatic adaptation matrix $M_{\text{BFD}}$** (used for D65 ↔ D50
  canonical profiles and Absolute Colorimetric media white-point scaling
  `wtpt` / `chad`):
  $$M_{\text{BFD}} = \begin{pmatrix} 0.8951 & 0.2664 & -0.1614 \\ -0.7502 & 1.7135 & 0.0367 \\ 0.0389 & -0.0685 & 1.0296 \end{pmatrix}$$

### 2. TIFF 6.0 / Exif 2.32 Metadata (`lib/exif`)

- **Container framing difference:**
  - **PNG-3 `eXIf` chunk (`PNG-3 §11.3.6.5`):** payload begins immediately with
    the 8-byte TIFF header (`49 49 2A 00` little-endian or `4D 4D 00 2A`
    big-endian, followed by `u32` offset to IFD0).
  - **JPEG `APP1` marker:** payload begins with the 6-byte identifier
    `"Exif\0\0"` (`45 78 69 66 00 00`) followed by the identical TIFF header.
    `Exif.parse` parses raw TIFF payloads (used directly by `lib/png`), while
    `lib/jpeg` strips/prepends `"Exif\0\0"` (and `Exif.parseApp1` /
    `Exif.toApp1Bytes` are provided as convenience helpers).
- **IFD entry layout (12 bytes):** `tag : u16`, `fieldType : u16`
  (`1=BYTE`, `2=ASCII`, `3=SHORT`, `4=LONG`, `5=RATIONAL` [8B], `6=SBYTE`,
  `7=UNDEFINED`, `8=SSHORT`, `9=SLONG`, `10=SRATIONAL` [8B]), `count : u32`,
  `valueOrOffset : 4B` (stored inline left-aligned if `count * typeWidth <= 4`,
  else byte offset from the start of the TIFF header).
- **Security guards:** Maintain a visited-IFD offset set and cap total parsed
  IFD entries (`maxEntries = 4096`) to defeat circular `nextIFDOffset` or
  nested sub-IFD pointer loops; validate every slice offset/count in 63-bit
  integer arithmetic before reading.
- **Sub-IFD pointers:** `0x8769` (`ExifIFD`), `0x8825` (`GPSIFD`), and
  `0xA005` (`InteropIFD` inside `ExifIFD`).
- **Exif Orientation Tag `0x0112` (dihedral group $D_4$):**

| Value | Orientation | Pixel transform to canonical `TopLeft` |
|---|---|---|
| `1` | `TopLeft` | Identity |
| `2` | `TopRight` | `flipHorizontal` |
| `3` | `BottomRight` | `rotate180` |
| `4` | `BottomLeft` | `flipVertical` |
| `5` | `LeftTop` | `transpose` |
| `6` | `RightTop` | `rotate90` (90° clockwise) |
| `7` | `RightBottom` | `flipHorizontal o rotate90` (anti-transpose) |
| `8` | `LeftBottom` | `rotate270` (90° counter-clockwise) |

### 3. Color Spaces, Transfer Functions, Alpha, and Quantization (`lib/image`)

- **Standard RGB primary chromaticities & white points** (converting any
  primaries $(x_r, y_r), (x_g, y_g), (x_b, y_b)$ and white $(x_w, y_w)$ to its
  $3\times 3$ RGB → XYZ matrix by solving $S = P^{-1} W$ where columns of $P$
  are $(x_k/y_k, 1, (1 - x_k - y_k)/y_k)^T$ and $W = (x_w/y_w, 1, (1 - x_w - y_w)/y_w)^T$,
  then Bradford-adapting to D50 PCS):
  - `SRgb` / `Rec709`: D65 `(0.3127, 0.3290)`, R `(0.64, 0.33)`, G `(0.30, 0.60)`, B `(0.15, 0.06)`.
  - `DisplayP3`: D65 `(0.3127, 0.3290)`, R `(0.68, 0.32)`, G `(0.265, 0.69)`, B `(0.15, 0.06)`, IEC 61966-2-1 sRGB transfer.
  - `AdobeRgb1998`: D65 `(0.3127, 0.3290)`, R `(0.64, 0.33)`, G `(0.21, 0.71)`, B `(0.15, 0.06)`, $\gamma = 563/256$.
  - `ProPhotoRgb`: D50 `(0.3457, 0.3585)`, R `(0.7347, 0.2653)`, G `(0.1596, 0.8404)`, B `(0.0366, 0.0001)`, $\gamma = 1.8$ with slope `16` below `1/512`.
  - `Rec2020` / `Rec2100Pq` / `Rec2100Hlg`: D65 `(0.3127, 0.3290)`, R `(0.708, 0.292)`, G `(0.170, 0.797)`, B `(0.131, 0.046)`.
- **HDR transfer functions (ITU-T H.273 / PNG-3 `cICP`):**
  - **SMPTE ST 2084 (`Rec2100Pq`, `transfer = 16`):** with
    $m_1 = 2610/16384$, $m_2 = 2523/32$, $c_1 = 3424/4096$, $c_2 = 2413/128$,
    $c_3 = 2392/128$, EOTF maps $E' \in [0, 1]$ to normalized luminance
    $Y = \left(\frac{\max(E'^{1/m_2} - c_1, 0)}{c_2 - c_3 E'^{1/m_2}}\right)^{1/m_1}$
    (scaled by $10000 / 203$ relative to SDR diffuse white = `1.0` per ITU-R
    BT.2408 so SDR `1.0` maps cleanly to 203 cd/m²).
  - **ARIB STD-B67 (`Rec2100Hlg`, `transfer = 18`):** with
    $a = 0.17883277$, $b = 1 - 4a$, $c = 0.5 - a \ln(4a)$, inverse OETF maps
    $E' \le 0.5 \mapsto E'^2 / 3$ and $E' > 0.5 \mapsto (\exp((E' - c)/a) + b) / 12$.
- **Luma-chroma (`YCbCr <-> RGB`):**
  - `YCbCrBt601Full` (JFIF 1.02, $K_R = 0.299, K_B = 0.114$):
    $$R = Y + 1.402 (C_r - 0.5), \quad G = Y - 0.344136 (C_b - 0.5) - 0.714136 (C_r - 0.5), \quad B = Y + 1.772 (C_b - 0.5)$$
  - `YCbCrBt709Full` ($K_R = 0.2126, K_B = 0.0722$) and `YCbCrBt2020Full`
    ($K_R = 0.2627, K_B = 0.0593$), plus limited-range studio swing
    (`Y in [16/255, 235/255]`, `Cb, Cr in [16/255, 240/255]`).
- **Bit-depth scaling, alpha association, and quantization:**
  - Exact unbiased 8-bit ↔ 16-bit scaling:
    $v_{16} = v_8 \times 257$, $v_8 = \lfloor (v_{16} \times 255 + 32895) / 65535 \rfloor$.
  - Premultiply / unpremultiply: multiply/divide color channels by $a$ (zero
    when $a = 0$); performed in linear light when converting across color
    spaces so dark haloes never appear.
  - Dithering when quantizing down to 8-bit or `Indexed8`:
    `RoundNearest`, `OrderedBayer4x4` (normalized 16-entry Bayer threshold
    matrix), and `FloydSteinberg` (weights `[7/16, 3/16, 5/16, 1/16]` with
    clamped error propagation).
  - `quantizeToIndexed8`: Heckbert median-cut RGB(A) box splitting on
    highest-variance axis up to `maxColors <= 256` (preserving an explicit
    transparent entry when alpha is present), followed by nearest-entry lookup
    with optional `dither`.

### 4. W3C PNG Third Edition (`lib/png`)

- **File signature and chunk structure:** 8-byte signature
  `89 50 4E 47 0D 0A 1A 0A`; chunks `[length : u32be][type : 4B][data : length B][crc32 : u32be]`
  where `length <= 0x7FFFFFFF`, `type` bytes are ASCII letters `[A-Za-z]`, and
  `crc32 = Crc32.compute (type || data)`. Unknown critical chunks (bit 5 of
  byte 0 clear) raise `PngError {code = "UNKNOWN-CRITICAL-CHUNK", ...}`;
  unknown ancillary chunks are preserved in `metadata.rawChunks`.
- **Legal `(colorType, bitDepth)` combinations (`PNG-3 Table 11.1`):**
  - `0` (Grayscale): `1, 2, 4, 8, 16`
  - `2` (Truecolour RGB): `8, 16`
  - `3` (Indexed `PLTE`): `1, 2, 4, 8` (requires `PLTE` with length divisible
    by 3, `1 <= entries <= min(256, 2^bitDepth)`)
  - `4` (Grayscale + Alpha): `8, 16`
  - `6` (Truecolour RGBA): `8, 16`
  - Sub-byte bit packing (`1, 2, 4`-bit): MSB-first within each byte, padded
    with 0 bits at the end of every scanline (and at the end of every Adam7
    sub-pass row!).
- **All 5 scanline filters (`PNG-3 §9`):** Let `bpp = Int.max (1, (channels * bitDepth) div 8)`.
  For byte index $i$ with left neighbor $a = \text{row}[i - \text{bpp}]$ (0 if
  $i < \text{bpp}$), upper neighbor $b = \text{prev}[i]$ (0 on first row of a
  pass), and upper-left $c = \text{prev}[i - \text{bpp}]$:
  - `0 None`: $\text{recon}[i] = \text{filt}[i]$
  - `1 Sub`: $\text{recon}[i] = (\text{filt}[i] + a) \bmod 256$
  - `2 Up`: $\text{recon}[i] = (\text{filt}[i] + b) \bmod 256$
  - `3 Average`: $\text{recon}[i] = (\text{filt}[i] + \lfloor (a + b) / 2 \rfloor) \bmod 256$
  - `4 Paeth`: $p = a + b - c$, $p_a = |p - a|$, $p_b = |p - b|$, $p_c = |p - c|$;
    predictor is $a$ if $p_a \le p_b \land p_a \le p_c$, else $b$ if
    $p_b \le p_c$, else $c$; $\text{recon}[i] = (\text{filt}[i] + \text{pred}) \bmod 256$.
  - Encoder `Adaptive` strategy: evaluate all 5 filters on each scanline and
    select the filter minimizing $\sum_i |\text{signed8}(\text{filt}[i])|$
    (the standard `libpng` minimum-sum-of-absolute-differences heuristic;
    defaults to `FilterNone` for palette/sub-8-bit images where filtering hurts
    compression).
- **Adam7 7-pass interlacing (`PNG-3 §8.2`):**

| Pass | $x_0$ | $\Delta x$ | $y_0$ | $\Delta y$ | Sub-pass width / height |
|---|---|---|---|---|---|
| 1 | `0` | `8` | `0` | `8` | $\lceil (W - x_0) / \Delta x \rceil \times \lceil (H - y_0) / \Delta y \rceil$ |
| 2 | `4` | `8` | `0` | `8` | Empty pass ($w = 0$ or $h = 0$) emits **zero** bytes (no filter byte!) |
| 3 | `0` | `4` | `4` | `8` | |
| 4 | `2` | `4` | `0` | `4` | |
| 5 | `0` | `2` | `2` | `4` | |
| 6 | `1` | `2` | `0` | `2` | |
| 7 | `0` | `1` | `1` | `2` | |

- **PNG-3 Color-Space Precedence (`PNG-3 §11.3.2`):**
  1. **`cICP`** (4 bytes: `primaries, transfer, matrix, videoFullRangeFlag`;
     PNG-3 requires `matrix = 0` RGB; e.g. `[1, 13, 0, 1]` → `SRgb`,
     `[12, 13, 0, 1]` → `DisplayP3`, `[9, 16, 0, 1]` → `Rec2100Pq`,
     `[9, 18, 0, 1]` → `Rec2100Hlg`, `[1, 8, 0, 1]` → `LinearSRgb`).
  2. **`iCCP`** (`profileName` Latin-1 NUL-terminated + compression method `0`
     + ZLIB-compressed ICC v2 or v4 profile parsed via `Icc.parse`).
  3. **`sRGB`** (1-byte rendering intent `0..3` → `SRgb` / `SGray`).
  4. **`cHRM` + `gAMA`** (`cHRM`: 8 × `u32be` scaled by $10^{-5}$; `gAMA`:
     `u32be` scaled by $10^{-5}$, decoded display gamma $= 1 / g_{\text{file}}$).
  5. **Untagged:** defaults to `SRgb` (or `SGray` for grayscale color types).
- **HDR, Exif, Transparency, and Text chunks:**
  - `mDCV` (24 bytes): R/G/B/W chromaticities (`u16be` × `0.00002`), max/min
    mastering display luminance (`u32be` × `0.0001` cd/m²).
  - `cLLI` (8 bytes): `MaxCLL` and `MaxFALL` (`u32be` × `0.0001` cd/m²).
  - `eXIf`: raw TIFF/Exif payload decoded/encoded directly via `Exif.parse` /
    `Exif.toBytes`.
  - `tRNS`: for color type `3`, per-palette alpha bytes (extending `Indexed8`
    palette alpha); for color type `0` (`u16be` gray key) or `2` (3 × `u16be`
    RGB key), promotes pixels matching the exact key to transparent alpha `0`
    (`GrayAlpha8`/`16` or `Rgba8`/`16`) on decode while preserving raw key
    metadata.
  - `tEXt` (Latin-1 `keyword\0text`), `zTXt` (`keyword\0\0` + ZLIB Latin-1),
    `iTXt` (`keyword\0compFlag\0compMethod\0langTag\0transKeyword\0` + UTF-8
    or ZLIB UTF-8).
- **APNG (`PNG-3 §11.3.7`):**
  - `acTL` (`num_frames : u32be >= 1`, `num_plays : u32be`).
  - `fcTL` (26 bytes: `seq_num`, `width`, `height`, `x_offset`, `y_offset`,
    `delay_num`, `delay_den` [0 treated as 100], `dispose_op`, `blend_op`),
    validating `x_offset + width <= ihdrWidth` and `y_offset + height <= ihdrHeight`.
  - `fdAT` (`seq_num : u32be` followed by ZLIB image payload; consecutive
    `fdAT` chunks concatenate into one frame stream).
  - Every `fcTL` and `fdAT` shares one strict monotonic `seq_num` starting at
    `0`. If an `fcTL` precedes `IDAT`, the default image is frame `0`;
    otherwise `IDAT` is only the static fallback and animation frames start at
    the first `fcTL` + `fdAT`.
  - `Png.coalesceAnimation` maintains a full-canvas `Rgba8` / `Rgba16`
    working buffer + single previous-canvas snapshot: apply `BlendSource`
    (overwrite rect) or `BlendOver` (unassociated source-over:
    $a_o = a_s + a_d (1 - a_s)$, $c_o = (c_s a_s + c_d a_d (1 - a_s)) / a_o$),
    emit frame snapshot, then apply `DisposeNone` (keep), `DisposeBackground`
    (clear sub-rect to `(0, 0, 0, 0)`), or `DisposePrevious` (restore saved
    sub-rect).

### 5. ITU-T T.81 + JFIF 1.02 + Adobe `APP14` (`lib/jpeg`)

- **Marker framing and entropy bitstream:**
  - Starts with `SOI` (`0xFF 0xD8`), ends with `EOI` (`0xFF 0xD9`). Any run
    of `0xFF` bytes before a marker code is legal padding (`T.81 §B.1.1.2`).
  - Inside entropy-coded scan segments, literal `0xFF` data bytes are followed
    by stuffed `0x00` (`0xFF 0x00` → data byte `0xFF`); `0xFF 0xD0..0xD7` are
    restart markers (`RST0..RST7`), resetting DC predictors and EOB runs and
    aligning to the next byte boundary.
  - Markers parsed: `SOF0` (`0xC0`), `SOF1` (`0xC1`), `SOF2` (`0xC2`), `SOF3`
    (`0xC3`), `DHT` (`0xC4`), `DQT` (`0xDB`, 8-bit `Pq=0` and 16-bit `Pq=1`),
    `DRI` (`0xDD`), `SOS` (`0xDA`), `DNL` (`0xDC`, sets height if `SOF`
    height was `0`), `COM` (`0xFE`), `APP0..APP15` (`0xE0..0xEF`). `SOF5..7`
    and `SOF9..15` (`DAC` `0xCC`, `DHP` `0xDE`) raise structured `JpegError`
    (`UnsupportedHierarchicalMode` / `UnsupportedArithmeticCoding`).
- **MSB-first canonical Huffman & `EXTEND(V, T)` (`T.81 Annex C & F`):**
  - 16-entry `BITS[1..16]` count array + `HUFFVAL` symbol table; decoded via
    fast 9-bit lookup table (`(symbol, bitlen)`) with slow-path shift loop for
    codes of length `10..16` bits.
  - Signed magnitude decoding (`T.81 Fig. F.12`): for $T > 0$ bits read as
    unsigned integer $V$, if $V < 2^{T-1}$ then $V - (2^T - 1)$ else $V$.
  - 64-entry ZigZag scan table mapping spectral index `k in 0..63` to natural
    8×8 coefficient index `8 * r + c`.
- **Progressive DCT (`SOF2`, `T.81 Annex G`) — all four scan types:**
  Maintain an allocated `Int16` / `int` 64-coefficient buffer per component
  block across all `SOS` scans (guarded by `limits.maxScans`), then run one
  IDCT pass after the final scan:
  1. **DC initial (`Ss = 0, Se = 0, Ah = 0`):** Decode `DC` diff per block in
     MCU order; store `(pred + diff) << Al`.
  2. **DC refinement (`Ss = 0, Se = 0, Ah > 0`):** Read 1 raw bit per block in
     MCU order; if `1`, set `coeff[0] := coeff[0] + (1 << Al)` (bit OR on
     non-negative shift).
  3. **AC initial (`1 <= Ss <= Se <= 63, Ah = 0`):** Single-component
     non-interleaved scan (`Ns = 1`). Symbol `RS = (r << 4) | s`:
     - `s = 0` and `r < 15`: end-of-band run `eobrun := (1 << r) + readBits(r) - 1`,
       skipping the rest of this block and `eobrun` subsequent blocks!
     - `s = 0` and `r = 15` (`ZRL`): skip 16 zero coefficients.
     - `s > 0`: skip `r` zeros, set `coeff[zz[k]] := EXTEND(readBits(s), s) << Al`.
  4. **AC refinement (`1 <= Ss <= Se <= 63, Ah > 0`):** Single-component scan
     (`Ns = 1`). Let $p_1 = 1 \ll Al$ and $m_1 = -(1 \ll Al)$:
     - Whenever `eobrun > 0`, refine every *already-nonzero* coefficient in
       `Ss..Se` of the current block by reading 1 bit (adding $p_1$ if
       positive, $m_1$ if negative) and decrement `eobrun`.
     - Otherwise decode Huffman symbol `RS = (r << 4) | s`:
       - If `s = 1`, read 1 sign bit (`newVal = p1` if `1` else `m1`); if
         `s = 0` and `r < 15`, compute `eobrun` and refine all remaining
         nonzero coefficients in `Ss..Se`; if `s = 0` and `r = 15`, skip 16
         *zero* coefficients while refining every *already-nonzero* coefficient
         passed over!
       - For `s = 1`, advance `k` through `Ss..Se`: refine every already-nonzero
         coefficient encountered (reading 1 bit each), count down `r` zero
         slots, and write `newVal` into the $(r+1)$-th zero slot!
- **Lossless Spatial DPCM (`SOF3`, `T.81 Annex H`):**
  - Precision $P \in [2..16]$, point transform $Pt \in [0..P-1]$, predictor
    selection `Ss in 1..7` (`Table H.1`):
    `1: Ra`, `2: Rb`, `3: Rc`, `4: Ra + Rb - Rc`, `5: Ra + ((Rb - Rc) >> 1)`,
    `6: Rb + ((Ra - Rc) >> 1)`, `7: (Ra + Rb) >> 1`.
  - First pixel `(0, 0)` uses $2^{P - Pt - 1}$; first row (`y = 0, x > 0`) uses
    `Ra`; first column (`x = 0, y > 0`) uses `Rb`.
  - Difference `SSSS = 16` adds `32768` modulo `65536`; final sample is
    `((Px + diff) mod 65536) << Pt`.
- **1D-Separable Loeffler–Ligtenberg–Moschytz (LLM) 8×8 FDCT / IDCT:**
  - Matches IJG `jdctint.c` / `jfdctint.c` (`ISLOW`, 13-bit fixed-point
    constants `FIX_0_298631336` .. `FIX_3_072711026`, 12 multiplies per 8-point
    1D transform) executed in Rune's 63-bit signed `int` (zero 32-bit
    overflow risk!), with `FloatReference` computing exact IEEE-754
    $\frac{1}{4}\sum_{u,v} C(u) C(v) F_{u,v} \cos\frac{(2x+1)u\pi}{16}\cos\frac{(2y+1)v\pi}{16}$.
  - Level shift by $+128$ (8-bit, clamp `[0..255]`) or $+2048$ (12-bit, clamp
    `[0..4095]` scaled to 16-bit `v16 = (v12 << 4) | (v12 >> 8)`).
- **Chroma subsampling, fancy upsampling, and color-space state machine:**
  - MCU dimensions: $W_{\text{MCU}} = 8 H_{\max}$, $H_{\text{MCU}} = 8 V_{\max}$
    where $H_{\max} = \max_i H_i, V_{\max} = \max_i V_i \in \{1..4\}$.
  - Default `FancyTriangle` upsampler for `2:1` horizontal/vertical factors:
    1D `(3 * near + far + 2) >> 2`, 2D `(9 * a + 3 * b + 3 * c + d + 8) >> 4`
    with clamped image-edge boundary replication; general fallback maps
    $(x, y)$ to $(\lfloor x H_i / H_{\max} \rfloor, \lfloor y V_i / V_{\max} \rfloor)$.
  - **Color-space precedence (matching `libjpeg-turbo`):**
    - 1 component → `SGray` (or `IccProfile` if `APP2` Gray ICC present).
    - 3 components: `APP0` `"JFIF\0"` → `YCbCrBt601Full`; else `APP14` `"Adobe"`
      (`transform = 1` → `YCbCrBt601Full`, `transform = 0` → `SRgb`); else
      `SOF` component IDs `(82, 71, 66)` (`'R','G','B'`) → `SRgb`, otherwise
      `YCbCrBt601Full`.
    - 4 components: `APP14` `"Adobe"` `transform = 2` → **Adobe inverted
      `YCCK`** (convert `(Y, Cb, Cr)` via JFIF BT.601 to `(R', G', B')`, then
      un-invert to standard ink densities `C = 255 - R'`, `M = 255 - G'`,
      `Y = 255 - B'`, `K = 255 - K'` in `Cmyk8`!); `APP14` `"Adobe"`
      `transform = 0` → **Adobe inverted `CMYK`** (`v = 255 - sample` in
      `Cmyk8`); non-Adobe 4-component → direct `Cmyk8`.
    - **Multi-chunk ICC `APP2`:** Markers beginning with
      `"ICC_PROFILE\0"` followed by `(seqNo : u8, totalChunks : u8)` (`1 <= seqNo <= totalChunks`).
      Buffer all `totalChunks` segments, verify contiguous `1..totalChunks`
      completeness, concatenate payloads, parse via `Icc.parse`, and attach
      `IccProfile` to the resulting `Image.t` (matching Gray/RGB/CMYK space).
      On encode, split any ICC profile into `ceil(len / 65519)` `APP2` markers.
- **JPEG Encoder (`SOF0` and `SOF2`):**
  - Quality `Q in 1..100` scales Annex K.1 standard luminance & chrominance
    quantization tables via IJG formula: $S = 5000 / Q$ for $Q < 50$,
    $S = 200 - 2Q$ for $Q \ge 50$, clamping entries to `1..255` (Baseline
    8-bit).
  - Downsample chroma (`4:4:4`, `4:2:2`, `4:2:0`, `4:4:0`) via box-average
    filter with edge-pixel replication to fill partial trailing MCUs.
  - When `optimizeHuffman = true`, run pass 1 collecting exact symbol
    frequencies across all blocks/scans, build optimal length-limited
    (`<= 16`-bit) Huffman trees via T.81 Annex K.2 (`Adjust_BITS` ensuring the
    all-ones codeword `0xFFFF` is reserved and never assigned to a real
    symbol!), then emit pass 2 entropy streams.
  - When `progressive = true`, emit `SOF2` using the standard IJG 10-scan
    progressive script (Y/Cb/Cr DC initial → Y AC `1..5` → Y AC `6..63` →
    Cb/Cr AC `1..63` → DC & AC successive-approximation refinement scans).

## What the literature and implementations do

- **`libpng 1.6` (Glenn Randers-Pehrson, Cosmin Truta):** Demonstrates the
  criticality of pre-allocation `IHDR` dimension caps, adaptive minimum-SAD
  scanline filter heuristics (skipping filters on palette/low-bit-depth images),
  exact signed Paeth tie-breaking, and strict chunk ordering validation.
- **Independent JPEG Group (`jpeg-6b`/`9`) & `libjpeg-turbo 2.1`:** Define the
  de facto real-world standard for everything ITU-T T.81 left unspecified: the
  `APP0`/`APP14`/`SOF`-ID color-space precedence state machine, Photoshop
  inverted `CMYK`/`YCCK`, quality `1..100` scaling, 13-bit fixed-point LLM
  `ISLOW` DCT/IDCT, separable `[3/4, 1/4]` fancy triangle chroma upsampling,
  and the standard 10-scan progressive script.
- **`Little CMS 2.14` (Marti Maria):** Reference implementation of ICC v2.4
  and ICC v4.4 (`ICC.1:2022-05`) color management; proves the importance of
  Sakamoto 6-simplex tetrahedral 3D interpolation, v2 vs v4 16-bit PCSLAB
  scaling, and handling legacy v2 profiles lacking `chad`.
- **Rust `image-rs` / `zune-jpeg` / `zune-png` / `moxcms` and Go `image`:**
  Validate separating a compact, strided, unboxed pixel container (`lib/image`)
  from format-specific codecs (`lib/png`, `lib/jpeg`), separating `pixel_layout`
  from `color_space` and `alpha_mode`, and avoiding boxed per-pixel
  allocations.
- **Loeffler, Ligtenberg & Moschytz (1989)** (*Practical Fast 1-D DCT
  Algorithms with 11 Multiplications*, ICASSP): Underpins our fast integer
  separable 8×8 FDCT/IDCT.
- **Heckbert (1982)** (*Color Image Quantization for Frame Buffer Display*,
  SIGGRAPH) and **Wu (1992)**: Inform our deterministic median-cut `Indexed8`
  palette quantizer combined with Bayer 4×4 and Floyd–Steinberg dithering.

## Architecture and public interfaces

### Dependency DAG

```mermaid
flowchart BT
  compress["lib/compress (existing: Crc32, Adler32, Deflate, Zlib, Gzip)"]
  color["lib/color (existing: Color, ColorPalette)"]

  icc["lib/icc (Icc: ICC v2.4 & v4.4 profiles, Matrix-TRC, 3D/4D CLUTs)"]
  exif["lib/exif (Exif: TIFF 6.0 / Exif 2.32 IFDs, Orientation, DPI)"]
  image["lib/image (Image, ImageConvert: unboxed strided buffers & color hub)"]
  png["lib/png (Png: W3C PNG-3, Adam7, cICP/HDR, eXIf, APNG)"]
  jpeg["lib/jpeg (Jpeg: ITU-T T.81 SOF0/1/2/3, JFIF, ICC APP2, Adobe CMYK/YCCK)"]

  icc --> color
  image --> color
  image --> icc
  png --> compress
  png --> icc
  png --> exif
  png --> image
  jpeg --> icc
  jpeg --> exif
  jpeg --> image
```

### Library file layout and `library.build` headers

Every exported structure is opaquely sealed (`:>`) at its declaration site
(matching `lib/compress`, `lib/color`, and `lib/svg`), while internal helper
structures are omitted from `exports (...)` in `library.build` so callers see
only the documented public signatures (`docs/build.md`, `make docs` invariant).

1. **`lib/icc/`** (`requires color end`; exports `Icc`, `ICC`):
   - `library.build`, `README.md`
   - Internal helpers: `icc_md5.sml` (RFC 1321 MD5 Profile ID), `icc_bin.sml`
     (big-endian fixed-point readers/writers), `icc_curve.sml` (`curv` and
     `para` `0..4` forward/inverse), `icc_lut.sml` (`mft1`, `mft2`, `mAB `,
     `mBA `, Sakamoto tetrahedral 3D & 4D multilinear CLUTs),
     `icc_standard.sml` (canonical ICC v4.4 builders)
   - Public interface: `icc_sig.sml`, `icc.sml` (`structure Icc :> ICC`).
2. **`lib/exif/`** (`requires end`; exports `Exif`, `EXIF`):
   - `library.build`, `README.md`
   - Public interface: `exif_sig.sml`, `exif.sml` (`structure Exif :> EXIF`).
3. **`lib/image/`** (`requires color icc end`; exports `Image`, `IMAGE`,
   `ImageConvert`, `IMAGE_CONVERT`):
   - `library.build`, `README.md`
   - Internal helpers: `image_pack.sml` (packed 8/16/F32/F64 sample codecs and
     row blitters), `image_spaces.sml` (chromaticity matrices, EOTF/OETF,
     PQ/HLG, YCbCr, LUT tables), `image_quant.sml` (Bayer 4×4,
     Floyd–Steinberg, Heckbert median-cut palette builder)
   - Public interfaces: `image_sig.sml`, `image.sml` (`structure Image :> IMAGE`),
     `image_convert_sig.sml`, `image_convert.sml`
     (`structure ImageConvert :> IMAGE_CONVERT`).
4. **`lib/png/`** (`requires compress icc exif image end`; exports `Png`,
   `PNG`):
   - `library.build`, `README.md`
   - Internal helpers: `png_chunks.sml` (chunk framing, CRC-32, ordering),
     `png_filter.sml` (5 predictors, adaptive min-SAD heuristic),
     `png_adam7.sml` (7-pass deinterlace/interlace & sub-byte bit packing),
     `png_apng.sml` (`acTL`/`fcTL`/`fdAT` sequencing & `coalesceAnimation`)
   - Public interface: `png_sig.sml`, `png.sml` (`structure Png :> PNG`).
5. **`lib/jpeg/`** (`requires icc exif image end`; exports `Jpeg`, `JPEG`):
   - `library.build`, `README.md`
   - Internal helpers: `jpeg_bits.sml` (MSB-first stuffed bitstream reader &
     writer), `jpeg_huff.sml` (9-bit table Huffman decoder & 2-pass Annex K.2
     length-limited encoder), `jpeg_dct.sml` (Loeffler–Ligtenberg–Moschytz
     integer & IEEE-754 float 8×8 FDCT/IDCT + ZigZag + quantization tables),
     `jpeg_sample.sml` (fancy `[3/4, 1/4]` upsampling, box downsampling, MCU
     edge padding, JFIF/Adobe color transforms), `jpeg_prog.sml` (`SOF2`
     multi-scan progressive decode/encode & `SOF3` lossless DPCM)
   - Public interface: `jpeg_sig.sml`, `jpeg.sml` (`structure Jpeg :> JPEG`).

### Public SML '97 Signatures

All signatures below obey Rune's SML '97 and `runedoc` rules: pure 7-bit ASCII,
no `_prim`, no `withtype` inside `sig ... end`, plain Rune 63-bit `int` and
`real`, `Area: Graphics` placed only on `signature` comments, and `Implements:`
only on `structure` comments.

#### 1. `lib/icc`: `ICC`

```sml
(* ICC.1:2022-05 (v4.4) and ICC v2.4 color profile parsing, validation,
   Profile Connection Space transforms, and canonical v4.4 profile generation.

   Area: Graphics *)
signature ICC =
sig
  type profile
  type transform

  datatype color_space =
      Gray
    | Rgb
    | Cmyk
    | Xyz
    | Lab
    | OtherSpace of string

  datatype device_class =
      Input
    | Display
    | Output
    | DeviceLink
    | ColorSpace
    | Abstract
    | NamedColor

  datatype rendering_intent =
      Perceptual
    | RelativeColorimetric
    | Saturation
    | AbsoluteColorimetric

  type version_info = {major : int, minor : int, bugfix : int}
  type xyz = {x : real, y : real, z : real}
  type cicp_info = {primaries : int, transfer : int, matrix : int, fullRange : bool}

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

  type error = {code : error_code, offset : int option, message : string}
  datatype validation = Valid of profile | Invalid of error

  exception IccError of error

  (* Parsing, validation, and serialization *)
  val parse : Word8Vector.vector -> profile
  val validate : Word8Vector.vector -> validation
  val toBytes : profile -> Word8Vector.vector

  (* Header and tag metadata inspection *)
  val version : profile -> version_info
  val deviceClass : profile -> device_class
  val dataSpace : profile -> color_space
  val pcs : profile -> color_space
  val renderingIntent : profile -> rendering_intent
  val description : profile -> string option
  val copyright : profile -> string option
  val profileId : profile -> Word8Vector.vector
  val computedProfileId : profile -> Word8Vector.vector
  val mediaWhitePoint : profile -> xyz option
  val chromaticAdaptation : profile -> real vector option
  val cicp : profile -> cicp_info option
  val tagSignatures : profile -> string list
  val rawTag : profile * string -> Word8Vector.vector option

  (* Canonical deterministic ICC v4.4 profile builders *)
  val srgbProfile : unit -> profile
  val linearSrgbProfile : unit -> profile
  val displayP3Profile : unit -> profile
  val adobeRgb1998Profile : unit -> profile
  val sgrayProfile : unit -> profile

  (* Single-profile PCS transforms (D50 XYZ) and compiled profile-to-profile transforms *)
  val toPcsXyz : profile * rendering_intent -> real vector -> xyz
  val fromPcsXyz : profile * rendering_intent -> xyz -> real vector
  val createTransform : {src : profile, dst : profile, intent : rendering_intent} -> transform
  val createDeviceLinkTransform : profile -> transform
  val applyTransform : transform -> real vector -> real vector
  val applyRgb : transform -> real * real * real -> real * real * real
end
```

#### 2. `lib/exif`: `EXIF`

```sml
(* TIFF 6.0 / Exif 2.32 IFD metadata reader and writer shared by PNG-3 eXIf
   chunks and JPEG APP1 Exif segments.

   Area: Graphics *)
signature EXIF =
sig
  type t

  datatype byte_order = LittleEndian | BigEndian

  datatype ifd_kind =
      Ifd0
    | Ifd1
    | ExifIfd
    | GpsIfd
    | InteropIfd

  datatype value =
      Bytes of Word8Vector.vector
    | Ascii of string
    | Shorts of int vector
    | Longs of Word32.word vector
    | Rationals of (Word32.word * Word32.word) vector
    | SBytes of int vector
    | Undefined of Word8Vector.vector
    | SShorts of int vector
    | SLongs of Int32.int vector
    | SRationals of (Int32.int * Int32.int) vector

  type entry = {ifd : ifd_kind, tag : int, value : value}

  datatype error_code =
      InvalidHeader
    | InvalidByteOrder
    | InvalidOffset
    | CyclicIfd
    | LimitExceeded
    | TruncatedData
    | InvalidApp1Prefix

  exception ExifError of {code : error_code, offset : int option, message : string}

  val empty : t
  val parse : Word8Vector.vector -> t
  val parseApp1 : Word8Vector.vector -> t
  val toBytes : byte_order -> t -> Word8Vector.vector
  val toApp1Bytes : byte_order -> t -> Word8Vector.vector

  val byteOrder : t -> byte_order
  val entries : t -> entry list
  val lookup : t * ifd_kind * int -> value option
  val set : t * entry -> t
  val remove : t * ifd_kind * int -> t

  (* Common camera and geometry tag helpers *)
  val orientation : t -> int option
  val setOrientation : t * int -> t
  val dpi : t -> {x : real, y : real} option
  val setDpi : t * {x : real, y : real} -> t
  val dateTimeOriginal : t -> string option
  val make : t -> string option
  val model : t -> string option
  val software : t -> string option
end
```

#### 3. `lib/image`: `IMAGE` and `IMAGE_CONVERT`

```sml
(* Immutable strided unboxed raster images, scoped mutable pixel buffers,
   orthogonal color-space and alpha-mode descriptors, and lossless discrete
   pixel-grid operations.

   Area: Graphics *)
signature IMAGE =
sig
  type t

  datatype pixel_layout =
      Gray8
    | GrayAlpha8
    | Rgb8
    | Rgba8
    | Bgra8
    | Cmyk8
    | Indexed8 of Word8Vector.vector
    | Gray16
    | GrayAlpha16
    | Rgb16
    | Rgba16
    | Cmyk16
    | Float32x4
    | Float64x4

  datatype alpha_mode = Opaque | Unassociated | Premultiplied

  datatype orientation =
      TopLeft
    | TopRight
    | BottomRight
    | BottomLeft
    | LeftTop
    | RightTop
    | RightBottom
    | LeftBottom

  type chromaticities = {
    wx : real, wy : real,
    rx : real, ry : real,
    gx : real, gy : real,
    bx : real, by : real
  }

  datatype color_space =
      SGray
    | LinearGray
    | GrayGamma of real
    | SRgb
    | LinearSRgb
    | DisplayP3
    | LinearDisplayP3
    | AdobeRgb1998
    | ProPhotoRgb
    | Rec709
    | Rec2020
    | Rec2100Pq
    | Rec2100Hlg
    | CustomRgbChromaticities of {chromaticities : chromaticities, gamma : real}
    | YCbCrBt601Full
    | YCbCrBt601Limited
    | YCbCrBt709Full
    | YCbCrBt2020Full
    | DeviceCmyk
    | CieXyzD65
    | CieXyzD50
    | CieLabD50
    | Oklab
    | IccProfile of {profile : Icc.profile, intent : Icc.rendering_intent}

  type rect = {x : int, y : int, width : int, height : int}

  datatype error_code =
      InvalidDimensions
    | InvalidStride
    | InvalidBufferSize
    | InvalidPalette
    | IncompatibleColorSpace
    | IncompatibleAlphaMode
    | OutOfBounds

  exception ImageError of {code : error_code, message : string}

  (* Geometry, layout, and metadata queries *)
  val width : t -> int
  val height : t -> int
  val layout : t -> pixel_layout
  val colorSpace : t -> color_space
  val alphaMode : t -> alpha_mode
  val pitch : t -> int
  val bytesPerPixel : pixel_layout -> int
  val channelCount : pixel_layout -> int
  val hasAlpha : pixel_layout -> bool
  val isCompact : t -> bool
  val isCompatibleColorSpace : pixel_layout * color_space -> bool

  (* Raw strided and compact byte access (SDL surface compatible) *)
  val fromBytes : {
    width : int, height : int, layout : pixel_layout,
    colorSpace : color_space, alpha : alpha_mode,
    bytes : Word8Vector.vector
  } -> t
  val fromStridedBytes : {
    width : int, height : int, offset : int, pitch : int,
    layout : pixel_layout, colorSpace : color_space, alpha : alpha_mode,
    bytes : Word8Vector.vector
  } -> t
  val toCompactBytes : t -> Word8Vector.vector
  val rawBytes : t -> {bytes : Word8Vector.vector, offset : int, pitch : int}
  val rowSlice : t * int -> Word8VectorSlice.slice
  val copyToStrided : t -> {bytes : Word8Array.array, offset : int, pitch : int} -> unit
  val retagColorSpace : color_space -> t -> t

  (* Pixel access and pure functional pixel traversal *)
  val getRgba8 : t * int * int -> Word8.word * Word8.word * Word8.word * Word8.word
  val getChannelsF64 : t * int * int -> real * real * real * real
  val tabulate : {
    width : int, height : int, layout : pixel_layout,
    colorSpace : color_space, alpha : alpha_mode
  } -> (int * int -> real * real * real * real) -> t
  val mapPixels : (real * real * real * real -> real * real * real * real) -> t -> t
  val foldPixels : (int * int * (real * real * real * real) * 'a -> 'a) -> 'a -> t -> 'a

  (* Pure discrete lattice operations (zero interpolation, zero blending) *)
  val subimage : t * rect -> t
  val crop : t * rect -> t
  val flipHorizontal : t -> t
  val flipVertical : t -> t
  val transpose : t -> t
  val rotate90 : t -> t
  val rotate180 : t -> t
  val rotate270 : t -> t
  val orientationFromExif : int -> orientation option
  val orientationToExif : orientation -> int
  val applyOrientation : orientation * t -> t
  val extractChannel : t * int -> t
  val withAlpha : t * t -> t
  val stripAlpha : t -> t

  (* Scoped mutable pixel buffer for in-place generation and codec decoding *)
  structure Buffer :
  sig
    type buffer
    val create : {
      width : int, height : int, layout : pixel_layout,
      colorSpace : color_space, alpha : alpha_mode
    } -> buffer
    val fromImage : t -> buffer
    val freeze : buffer -> t
    val snapshot : buffer -> t
    val width : buffer -> int
    val height : buffer -> int
    val pitch : buffer -> int
    val layout : buffer -> pixel_layout
    val colorSpace : buffer -> color_space
    val alphaMode : buffer -> alpha_mode
    val getRgba8 : buffer * int * int -> Word8.word * Word8.word * Word8.word * Word8.word
    val setRgba8 : buffer * int * int * (Word8.word * Word8.word * Word8.word * Word8.word) -> unit
    val getChannelsF64 : buffer * int * int -> real * real * real * real
    val setChannelsF64 : buffer * int * int * (real * real * real * real) -> unit
    val fill : buffer * (real * real * real * real) -> unit
    val rawArray : buffer -> {bytes : Word8Array.array, offset : int, pitch : int}
    val copyRowFrom : buffer * int * Word8VectorSlice.slice -> unit
  end
end

(* Color-space, alpha-mode, bit-depth, and palette conversions over Image.t.

   Area: Graphics *)
signature IMAGE_CONVERT =
sig
  datatype dither = RoundNearest | OrderedBayer4x4 | FloydSteinberg

  type options = {
    layout : Image.pixel_layout,
    colorSpace : Image.color_space,
    alpha : Image.alpha_mode,
    intent : Icc.rendering_intent,
    dither : dither
  }

  val convert : {layout : Image.pixel_layout, colorSpace : Image.color_space} -> Image.t -> Image.t
  val convertWith : options -> Image.t -> Image.t
  val convertAlpha : Image.alpha_mode -> Image.t -> Image.t
  val quantizeToIndexed8 : {maxColors : int, dither : dither} -> Image.t -> Image.t
  val toColor : Image.t * int * int -> Color.t
  val psnr : Image.t * Image.t -> real
  val maxChannelDiff : Image.t * Image.t -> int
end
```

#### 4. `lib/png`: `PNG`

```sml
(* W3C Portable Network Graphics (PNG) Third Edition reader, header inspector,
   writer, metadata codec, and APNG animation decoder/encoder.

   Area: Graphics *)
signature PNG =
sig
  datatype filter_strategy =
      Adaptive
    | FilterNone
    | FilterSub
    | FilterUp
    | FilterAverage
    | FilterPaeth

  datatype dispose_op = DisposeNone | DisposeBackground | DisposePrevious
  datatype blend_op = BlendSource | BlendOver

  type cicp = {primaries : int, transfer : int, matrix : int, fullRange : bool}
  type mdcv = {
    rx : real, ry : real, gx : real, gy : real,
    bx : real, by : real, wx : real, wy : real,
    maxLuminance : real, minLuminance : real
  }
  type clli = {maxCll : real, maxFall : real}
  type text_chunk = {
    keyword : string,
    text : string,
    compressed : bool,
    languageTag : string option,
    translatedKeyword : string option
  }
  type phys = {xPerUnit : int, yPerUnit : int, meterUnit : bool}
  type time_stamp = {year : int, month : int, day : int, hour : int, minute : int, second : int}
  type sbit = {channels : int vector}

  datatype background =
      BgGray of int
    | BgRgb of int * int * int
    | BgIndexed of int

  datatype transparency_key =
      TrnsGray of int
    | TrnsRgb of int * int * int

  type frame_control = {
    seqNum : int,
    width : int,
    height : int,
    xOffset : int,
    yOffset : int,
    delayNum : int,
    delayDen : int,
    dispose : dispose_op,
    blend : blend_op
  }

  type raw_chunk = {tag : string, data : Word8Vector.vector}

  type metadata = {
    cicp : cicp option,
    iccp : {name : string, profile : Icc.profile} option,
    srgbIntent : Icc.rendering_intent option,
    chrm : Image.chromaticities option,
    gamma : real option,
    mdcv : mdcv option,
    clli : clli option,
    exif : Exif.t option,
    phys : phys option,
    time : time_stamp option,
    sbit : sbit option,
    background : background option,
    trnsKey : transparency_key option,
    texts : text_chunk list,
    rawChunks : raw_chunk list
  }

  type animation = {
    numPlays : int,
    defaultIsFirstFrame : bool,
    frames : {control : frame_control, subImage : Image.t} vector
  }

  type header_info = {
    width : int,
    height : int,
    bitDepth : int,
    colorType : int,
    interlaced : bool
  }

  type document = {
    header : header_info,
    image : Image.t,
    metadata : metadata,
    animation : animation option
  }

  type limits = {
    maxWidth : int,
    maxHeight : int,
    maxPixels : int,
    maxMetadataBytes : int,
    maxFrames : int
  }

  type encode_options = {
    compression : Deflate.level,
    filter : filter_strategy,
    interlace : bool,
    metadata : metadata
  }

  datatype error_code =
      InvalidSignature
    | InvalidChunk
    | BadCrc
    | InvalidHeader
    | InvalidOrder
    | UnknownCriticalChunk
    | InvalidPalette
    | InvalidFilter
    | InvalidZlib
    | InvalidApng
    | LimitExceeded
    | TruncatedData
    | UnsupportedImageLayout

  exception PngError of {code : error_code, offset : int option, message : string}

  val defaultLimits : limits
  val defaultMetadata : metadata
  val defaultEncodeOptions : encode_options

  (* Non-decoding O(1) header inspection and full decoding *)
  val inspectHeader : Word8Vector.vector -> header_info
  val decode : Word8Vector.vector -> Image.t
  val decodeWithLimits : limits -> Word8Vector.vector -> Image.t
  val decodeDocument : Word8Vector.vector -> document
  val decodeDocumentWithLimits : limits -> Word8Vector.vector -> document
  val coalesceAnimation : document -> {delayMs : real, image : Image.t} vector

  (* Encoding (static PNG-3 and APNG) *)
  val encode : Image.t -> Word8Vector.vector
  val encodeWith : encode_options -> Image.t -> Word8Vector.vector
  val encodeAnimation : encode_options -> {
    numPlays : int,
    trimSubRects : bool,
    frames : {delayNum : int, delayDen : int, image : Image.t} vector
  } -> Word8Vector.vector
end
```

#### 5. `lib/jpeg`: `JPEG`

```sml
(* ITU-T T.81 (SOF0, SOF1 8/12-bit, SOF2 Progressive decode & encode, SOF3
   Lossless DPCM), JFIF 1.02, Exif APP1, multi-chunk ICC APP2, and Adobe APP14
   (RGB, YCbCr, inverted CMYK, inverted YCCK) codec.

   Area: Graphics *)
signature JPEG =
sig
  datatype mode = Baseline | ExtendedSequential | Progressive | Lossless
  datatype subsampling = Sub444 | Sub422 | Sub420 | Sub440 | Grayscale
  datatype upsampling = FancyTriangle | BoxNearest
  datatype dct_method = FastIntLlm | FloatReference

  type jfif = {
    versionMajor : int,
    versionMinor : int,
    units : int,
    xDensity : int,
    yDensity : int
  }

  type adobe = {
    version : int,
    flags0 : int,
    flags1 : int,
    transform : int
  }

  type raw_app_marker = {marker : int, data : Word8Vector.vector}

  type metadata = {
    jfif : jfif option,
    exif : Exif.t option,
    icc : Icc.profile option,
    adobe : adobe option,
    comments : string list,
    rawAppMarkers : raw_app_marker list
  }

  type header_info = {
    width : int,
    height : int,
    precision : int,
    components : int,
    mode : mode,
    subsampling : subsampling option,
    metadata : metadata
  }

  type document = {
    image : Image.t,
    info : header_info
  }

  type limits = {
    maxWidth : int,
    maxHeight : int,
    maxPixels : int,
    maxMetadataBytes : int,
    maxScans : int
  }

  type decode_options = {
    limits : limits,
    upsampling : upsampling,
    dct : dct_method,
    applyExifOrientation : bool
  }

  type encode_options = {
    quality : int,
    subsampling : subsampling,
    progressive : bool,
    optimizeHuffman : bool,
    restartInterval : int,
    dct : dct_method,
    customQuantTables : {luma : int vector, chroma : int vector} option,
    metadata : metadata
  }

  datatype error_code =
      InvalidMarker
    | InvalidFrame
    | InvalidScan
    | InvalidHuffmanTable
    | InvalidQuantTable
    | InvalidRestartMarker
    | UnsupportedArithmeticCoding
    | UnsupportedHierarchicalMode
    | UnsupportedPrecision
    | UnsupportedImageLayout
    | LimitExceeded
    | TruncatedData

  exception JpegError of {code : error_code, offset : int option, message : string}

  val defaultLimits : limits
  val defaultMetadata : metadata
  val defaultDecodeOptions : decode_options
  val defaultEncodeOptions : encode_options

  (* Non-decoding header inspection and decoding *)
  val inspectHeader : Word8Vector.vector -> header_info
  val decode : Word8Vector.vector -> Image.t
  val decodeWith : decode_options -> Word8Vector.vector -> Image.t
  val decodeDocument : decode_options -> Word8Vector.vector -> document

  (* Encoding (Baseline SOF0 and Progressive SOF2) *)
  val encode : Image.t -> Word8Vector.vector
  val encodeWith : encode_options -> Image.t -> Word8Vector.vector
end
```

## Decisions

All ten architectural decisions (`D1`–`D10`) were approved by the owner on
2026-12-07.

| Decision | Recommended | Chosen |
|---|---|---|
| D1. Library decomposition | A: Five strictly acyclic libraries (`lib/icc`, `lib/exif`, `lib/image`, `lib/png`, `lib/jpeg`), leaving `lib/unicode`, `*.plan`, and `libhosts.sml` untouched | **A (decided 2026-12-07)** |
| D2. In-memory pixel container | A: Contiguous unboxed strided `Word8Vector` (`Image.t`) + scoped mutable `Word8Array` (`Image.Buffer.t`) separating 14 `pixel_layout`s, orthogonal `color_space`, and `alpha_mode` | **A (decided 2026-12-07)** |
| D3. Pixel-only modification boundary | A: Single-pixel/row access, `Buffer`, $O(1)$ `subimage`, discrete dihedral $D_4$ flips/rotations/`applyOrientation`, channel ops, LUT/ICC color conversion + dithering + median-cut `Indexed8`; exclude drawing, compositing, resampling, filters | **A (decided 2026-12-07)** |
| D4. `lib/icc` version & LUT scope | A: Both ICC v4.4 (`ICC.1:2022-05`) and ICC v2.4 profiles, Matrix-TRC (`curv`, `para` `0..4`) AND 3D/4D CLUTs (`mft1`, `mft2`, `mAB `, `mBA `, `DeviceLink`) + canonical v4.4 profile emitters | **A (decided 2026-12-07)** |
| D5. `lib/png` PNG-3 & APNG scope | A: Full W3C PNG Third Edition (`cICP > iCCP > sRGB > cHRM+gAMA`, `mDCV`, `cLLI`, `eXIf`, all color types × `1..16`-bit, Adam7 decode/encode) + APNG (`acTL`/`fcTL`/`fdAT`, `coalesceAnimation`, `encodeAnimation`) | **A (decided 2026-12-07)** |
| D6. `lib/jpeg` T.81 modes & color state machine | A: Huffman `SOF0` Baseline, `SOF1` Extended 8/12-bit, `SOF2` Progressive (decode & encode), `SOF3` Lossless DPCM (`2..16`-bit), LLM + float DCT/IDCT, fancy triangle upsampling, JFIF/Adobe `RGB`/`YCbCr`/inverted-`CMYK`/inverted-`YCCK`, structured error on `SOF5..7` & `SOF9..15` | **A (decided 2026-12-07)** |
| D7. Decompression/pixel/scan bomb protection | A: Pre-allocation `limits` checked on `IHDR`/`SOF`, `Zlib.decompressWithLimit` bounded to exact unfiltered scanline size, and cyclic-IFD guards in `lib/exif` | **A (decided 2026-12-07)** |
| D8. Structured errors & $O(1)$ inspection | A: Typed exceptions (`{code, offset, message}`) plus non-decoding `inspectHeader` / `validate` APIs across codecs | **A (decided 2026-12-07)** |
| D9. SML '97 / `runedoc` / sealing discipline | A: Pure 7-bit ASCII, plain 63-bit `int`, `Area: Graphics` on `signature` comments only, expanded usage heads, opaque `seal_*.sml` | **A (decided 2026-12-07)** |
| D10. 4-tier testing & conformance oracles | A: In-tree unit + QuickCheck suites, live host differential tests (`libpng 1.6.43`, `libjpeg-turbo 2.1.5`, `Little CMS 2.14`, `ImageMagick 6.9.12 Q16`, `/usr/bin/pngfix`), and `bin/rune-external` runners (`pngconf`, `jpegconf`, `iccconf`); zero extra apt packages required | **A (decided 2026-12-07)** |

### D1. Five-library decomposition (`lib/icc`, `lib/exif`, `lib/image`, `lib/png`, `lib/jpeg`)

- **Option A (Chosen):** Factor both `lib/icc` and `lib/exif` alongside
  `lib/image`, `lib/png`, and `lib/jpeg`. Keeps format metadata codecs out of
  `lib/image`, shares TIFF/Exif IFD parsing between PNG-3 `eXIf` and JPEG
  `APP1`, and lets future `lib/pdf` and `lib/svg` import `lib/icc` directly.
- **Option B:** Fold Exif parsing into `lib/image` or duplicate it across
  `lib/png` and `lib/jpeg`. Rejected because it violates the brief's clean
  separation between pixel container and format metadata or duplicates subtle
  binary IFD code.

### D2–D3. Unboxed strided `lib/image` container and pixel-only transform boundary

- **Option A (Chosen):** Flat `Word8Vector.vector` with `offset` and `pitch`
  (plus scoped `Image.Buffer` over `Word8Array.array`), 14 packed layouts
  (`8-bit`, `16-bit`, `Indexed8`, `CMYK`, `Bgra8`, `Float32x4`, `Float64x4`),
  orthogonal `color_space` and `alpha_mode`, discrete $D_4$ symmetries
  including `applyOrientation`, LUT-accelerated + CIE `XYZ D50`/`Icc` hub
  conversions, Bayer/Floyd–Steinberg dithering, and median-cut `Indexed8`
  quantization — leaving drawing, compositing, resampling, and convolution
  filters to the SVG rendering roadmap.
- **Option B:** Boxed per-pixel SML records or 8-bit `Rgba8`-only buffers.
  Rejected due to >10× memory/GC overhead on 4K images and silent truncation of
  16-bit PNGs, 12-bit JPEGs, CMYK print files, and HDR floats.

### D4. Full ICC v2.4 + v4.4 (`ICC.1:2022-05`) with 3D/4D CLUTs

- **Option A (Chosen):** Support both v2.4 and v4.4 headers/tags, Matrix-TRC
  (`curv` & `para` `0..4`), multidimensional CLUTs (`mft1`, `mft2`, `mAB `,
  `mBA `, `DeviceLink`) with Sakamoto tetrahedral 3D and multilinear 4D
  interpolation, and built-in deterministic v4.4 profile emitters with MD5
  Profile IDs.
- **Option B:** Matrix-TRC v4-only parser. Rejected because real PNG/JPEG ICC
  profiles in the wild are heavily v2 and CMYK/Lab profiles strictly require
  CLUT evaluation.

### D5–D6. W3C PNG-3 with APNG and ITU-T T.81 Huffman JPEG (`SOF0..SOF3`)

- **Option A (Chosen):** Implement full W3C PNG Third Edition including HDR
  `cICP`/`mDCV`/`cLLI`, `eXIf`, Adam7 decode/encode, and APNG
  (`decodeDocument`, `coalesceAnimation`, `encodeAnimation` isolated inside
  `lib/png`); and implement Huffman `SOF0`, `SOF1` (8-bit & 12-bit), `SOF2`
  Progressive (decode and encode), and `SOF3` Lossless DPCM (`2..16`-bit),
  LLM + float DCT/IDCT, fancy chroma upsampling, and full JFIF/Exif/multi-chunk
  ICC `APP2`/Adobe inverted `CMYK`/`YCCK` handling, raising structured
  `JpegError` on rare patent-era QM Arithmetic (`SOF9..11`) and Hierarchical
  (`SOF5..7`, `SOF13..15`) modes.
- **Option B:** Omit APNG, omit `SOF2` progressive encoding, or add Annex D QM
  Arithmetic decoding. Rejected: APNG and progressive JPEG encoding are
  first-class modern web requirements, while Arithmetic/Hierarchical JPEG are
  absent from browsers and modern encoders.

### D7–D10. Security bounds, diagnostics, SML '97 conventions, and 4-tier testing

- Enforce pre-allocation `limits` and bounded `Zlib.decompressWithLimit` on
  every untrusted stream; expose typed exceptions and $O(1)$ `inspectHeader`;
  maintain strict pure 7-bit ASCII SML '97 / `runedoc` / opaque sealing; and
  verify across all four tiers using already-installed `libpng 1.6.43`,
  `libjpeg-turbo 2.1.5`, `Little CMS 2.14`, `ImageMagick 6.9.12 Q16`, and
  `/usr/bin/pngfix`.

## Testing and verification

### Tier 1 — In-tree unit suites (`tests/lib/{icc,exif,image,png,jpeg}/*.sml`)

Always run inside sandboxed `make test-lib` and `make check` with zero network
dependencies:

- `tests/lib/icc/{header,curves,matrix_trc,clut,emit,negative,props}.sml`:
  128-byte header validation, RFC 1321 MD5 test vectors & Profile IDs, `curv`
  and `para` `0..4` forward/inverse precision, v2 vs v4 16-bit PCSLAB scaling,
  3D tetrahedral and 4D CMYK CLUT interpolation, Bradford adaptation, built-in
  canonical v4.4 profiles, and malformed/overlapping-tag negative tests.
- `tests/lib/exif/{parse,write,orientation,negative,props}.sml`: `'II'` and
  `'MM'` byte orders, all 10 TIFF field types, inline vs out-of-line values,
  IFD0/ExifIFD/GPSIFD/InteropIFD traversal, Orientation `1..8`, DPI rationals,
  JPEG `APP1` prefix handling, and cyclic/out-of-bounds IFD negative tests.
- `tests/lib/image/{layout,buffer,lattice,spaces,convert,quant,props}.sml`:
  all 14 `pixel_layout`s, `offset`/`pitch` strided `subimage` & `copyToStrided`,
  all 8 dihedral $D_4$ orientations, `SRgb`/`DisplayP3`/`AdobeRgb1998`/
  `ProPhotoRgb`/`Rec2020`/`Rec2100Pq`/`Rec2100Hlg`/`YCbCr`/`CieXyzD50`/
  `CieLabD50`/`Oklab`/`IccProfile` conversions, premultiply/unpremultiply,
  Bayer 4×4 & Floyd–Steinberg dithering, and median-cut `Indexed8`.
- `tests/lib/png/{chunks,filters,adam7,bitdepths,png3_hdr,apng,security,props}.sml`:
  all 5 color types × bit depths `1, 2, 4, 8, 16`, odd widths `1..17` with
  sub-byte padding, all 5 filters including signed Paeth edge ties, Adam7
  empty-pass handling (`1x1`, `2x1`, `1x2`, `3x5`), `cICP > iCCP > sRGB >
  cHRM+gAMA` precedence, `mDCV`/`cLLI`/`eXIf`/`tRNS`/`tEXt`/`zTXt`/`iTXt`,
  APNG `DisposeOp` × `BlendOp` matrix, corrupted CRC/chunk/ZLIB bombs.
- `tests/lib/jpeg/{markers,huffman,dct,sof0_sof1,progressive,lossless,color_adobe,encode,security,props}.sml`:
  `0xFF 0x00` stuffing, `RST0..7` restart intervals, `DNL`, `SOF0`
  (`4:4:4`/`4:2:2`/`4:2:0`/`4:4:0`/Gray), `SOF1` 8-bit & 12-bit, `SOF2`
  progressive (DC/AC initial & refinement, multi-block `EOBn`), `SOF3` lossless
  predictors `1..7` & `SSSS = 16`, JFIF/Adobe `RGB`/inverted-`CMYK`/
  inverted-`YCCK`, >64 KiB multi-chunk `APP2` ICC splitting/reassembly, 2-pass
  Annex K.2 optimal Huffman, and scan-bomb / malformed-marker negative tests.

### Tier 2 — QuickCheck property laws (`lib/test/property`)

- **ICC invertibility:** for random in-gamut RGB triples under canonical v4.4
  Matrix-TRC profiles, `fromPcsXyz (toPcsXyz c)` agrees within $10^{-5}$.
- **Exif isomorphism:** `Exif.parse (Exif.toBytes order exif)` preserves all
  entries across both `LittleEndian` and `BigEndian`.
- **Image group & view laws:** `rotate90^4 = id`, `flipH o flipH = id`,
  `applyOrientation o inverse = id` for all 8 orientations; `subimage` pixel
  reads match `crop` identically; `8-bit -> 16-bit -> 8-bit` round-trips
  bit-for-bit; `Unassociated -> Premultiplied -> Unassociated` preserves
  non-transparent RGB within 1 LSB (or $10^{-6}$ in float).
- **PNG exact lossless round-trip:** for every valid `(colorType, bitDepth,
  interlace, filter)` tuple and random image dimensions `1..33 × 1..33`,
  `Png.decode (Png.encodeWith opts img)` matches `img` bit-for-bit; APNG
  coalescing reproduces every input frame pixel-for-pixel.
- **JPEG algebraic invariants:** `SOF3` lossless decode is bit-for-bit exact;
  encoding identical quantized DCT blocks via `SOF0` vs `SOF2` produces
  **bit-for-bit identical** decoded pixel output; `SOF0`/`SOF2` at `Q = 95`
  achieves PSNR ≥ 40 dB on smooth test patterns; multi-chunk `APP2` ICC
  profiles >100 KiB round-trip byte-for-byte.

### Tier 3 — Live differential oracles (already installed on host)

Run inside `tests/lib/{icc,exif,image,png,jpeg}/diff_oracles.sml` against the
host's installed libraries:

- **`lib/icc` vs `Little CMS 2.14` (`PIL.ImageCms` / `liblcms2.so.2`):**
  Transform 1,000-patch grids through `/usr/share/color/icc/sRGB.icc`,
  `compatibleWithAdobeRGB1998.icc`, `Gray.icc`, `ITULab.icc`, `LCMSLABI.ICM`,
  `LCMSXYZI.ICM`, and generated v4.4 profiles across all 4 rendering intents;
  assert CIE $\Delta E_{00} < 0.05$ (≤ 1 LSB in 16-bit).
- **`lib/png` vs `libpng 1.6.43` (`libpng16.so.16` / `Pillow` / `ImageMagick 6.9.12 Q16` / `/usr/bin/pngfix`):**
  Bidirectional encode/decode across 1/2/4/8/16-bit Gray/RGB/RGBA/Indexed,
  Adam7, `tRNS`, `iCCP`, `cICP`, `eXIf`, and APNG; assert **0-bit pixel
  difference** (including full 16-bit quantum depth via `ImageMagick Q16`) and
  zero errors/warnings from `/usr/bin/pngfix`.
- **`lib/jpeg` vs `libjpeg-turbo 2.1.5` (`libjpeg.so.8` / `Pillow` / `ImageMagick 6.9.12 Q16`):**
  Bidirectional encode/decode across `SOF0`, `SOF2` progressive,
  `4:4:4`/`4:2:2`/`4:2:0`, Grayscale, restart markers, odd dimensions (`1x1`,
  `7x13`, `17x31`), Exif Orientations `1..8`, >100 KiB multi-chunk ICC `APP2`,
  and Adobe inverted `CMYK`/`YCCK`; assert ITU-T T.83 compliance (max channel
  delta ≤ 2 LSB and PSNR ≥ 48 dB vs `libjpeg-turbo` `ISLOW`).

### Tier 4 — External conformance corpora (`bin/rune-external`)

Wired into [external-main.sml](../../../tests/runner/external-main.sml),
[tools.sml](../../../tests/runner/tools.sml), and [Makefile](../../../Makefile):

- **`bin/rune-external pngconf`** (`tests/runner/pngconf.sml`, `make test-pngconf`):
  Runs Willem van Schaik's canonical **`PngSuite`** (~175 positive files
  covering `basn*`, `basi*`, `s01*..s40*`, `bg*`, `tp*`, `tb*`, `tm*`, `g*`,
  `f00..f04`, `pp*`, `ps*`, `ch*`, `cm*`, `cs*`, `ct*`, `oi*`, `z*`, plus all
  `x*.png` corrupted negative cases) and W3C PNG-3 test vectors (`cICP`,
  `mDCV`, `cLLI`, `eXIf`, `iCCP` v4, APNG), verifying decoded pixel digests
  against `libpng 1.6.43` reference outputs.
- **`bin/rune-external jpegconf`** (`tests/runner/jpegconf.sml`, `make test-jpegconf`):
  Runs the IJG / `libjpeg-turbo` testimages and ITU-T T.83 compliance corpus
  plus synthetic `SOF1` 12-bit, `SOF2` progressive, `SOF3` lossless, CMYK/YCCK,
  Exif orientation, multi-chunk ICC, and malformed/scan-bomb negative corpus.
- **`bin/rune-external iccconf`** (`tests/runner/iccconf.sml`, `make test-iccconf`):
  Runs ICC v2.4 & v4.4 sample profiles plus `/usr/share/color/icc/*.icc` and
  negative malformed-tag profiles differentially against `Little CMS 2.14`.

## Example programs

Four standalone projects under `examples/image/`, registered in
[exampleprojects.sml](../../../tests/runner/exampleprojects.sml) with
`gate = Ordinary` so `bin/rune-test run 'cross/examples/image/*'` verifies
byte-for-byte identical bytecode across all seven Rune bootstrap compiler
builds:

1. **`examples/image/inspect_convert.{build,sml}`** (`requires icc exif image png jpeg end`):
   $O(1)$ header, Exif, and ICC inspector + lossless Exif orientation
   normalizer + color-managed PNG ↔ JPEG converter (demonstrating 16-bit
   AdobeRGB PNG → 8-bit sRGB progressive JPEG and CMYK ICC JPEG → sRGB PNG).
2. **`examples/image/color_pipeline.{build,sml}`** (`requires color icc image png end`):
   Wide-gamut `DisplayP3` and `Rec2100Pq` HDR `Float32x4` test chart generator
   emitting PNG-3 `cICP`/`mDCV`/`cLLI` + embedded ICC v4.4 profiles, converting
   through `CieXyzD50` / `CieLabD50` / `Oklab` to Floyd–Steinberg dithered
   `Indexed8` PNG, and printing $\Delta E_{00}$ and PSNR metrics.
3. **`examples/image/apng_sprite.{build,sml}`** (`requires image png end`):
   Procedural `Image.Buffer` wave/sprite animation generator encoding a compact
   sub-rectangle delta APNG (`acTL`/`fcTL`/`fdAT`), decoding and coalescing all
   frames via `Png.coalesceAnimation`, and verifying pixel-exact frame
   reconstruction.
4. **`examples/image/jpeg_lab.{build,sml}`** (`requires icc exif image jpeg end`):
   Rate-distortion analyzer encoding a synthetic photographic target across
   quality `Q in {30, 60, 85, 95}`, chroma subsampling (`4:4:4`, `4:2:2`,
   `4:2:0`), and Baseline (`SOF0`) vs Progressive (`SOF2`) with 2-pass optimal
   Huffman tables + embedded Exif & multi-chunk ICC v4.4 profile, printing
   byte sizes, bits/pixel, and PSNR.

## Milestones

### M0: This roadmap (`docs/plans/lib/image.md`) — `done 2026-12-07`

- Capture critical specification review (`D1`–`D10`), exact binary layouts and
  equations, acyclic 5-library architecture, complete SML '97 signatures,
  4-tier verification plan, and milestones `M0`–`M12`.
- Verify `bin/rune-test run --tier docs-consistency` passes with 0 broken links.

### M1: `lib/icc` — ICC v2.4 & v4.4 (`ICC.1:2022-05`) Color Management

- **Deliverables:** `lib/icc/{library.build,README.md,icc_md5.sml,icc_bin.sml,icc_curve.sml,icc_lut.sml,icc_standard.sml,icc_sig.sml,icc.sml,seal_icc.sml}` and `tests/lib/icc/*.sml`.
- **Acceptance:** Parses and validates v2.4 and v4.4 headers/tags; evaluates
  Matrix-TRC (`curv`, `para` `0..4`), `mft1`, `mft2` (with v2 PCSLAB `0xFF00`
  scaling), `mAB `, `mBA ` (with v4 PCSLAB `0xFFFF` scaling), 6-simplex
  tetrahedral 3D CLUTs, 4D CMYK CLUTs, `DeviceLink`, `chad`, `cicp`, and MD5
  Profile ID; generates canonical v4.4 `sRGB`/`LinearSRgb`/`DisplayP3`/
  `AdobeRGB1998`/`SGray` profiles; agrees with `Little CMS 2.14` within
  $\Delta E_{00} < 0.05$ on `/usr/share/color/icc/*.icc`.

### M2: `lib/exif` — Shared TIFF 6.0 / Exif 2.32 IFD Codec

- **Deliverables:** `lib/exif/{library.build,README.md,exif_sig.sml,exif.sml,seal_exif.sml}` and `tests/lib/exif/*.sml`.
- **Acceptance:** Parses and writes `'II'` and `'MM'` TIFF headers, all 10
  field types, IFD0/IFD1/ExifIFD/GPSIFD/InteropIFD, Orientation `1..8`, DPI,
  and JPEG `APP1` `"Exif\0\0"` framing; defeats cyclic IFD pointer loops and
  truncated/overflowing offsets; passes QuickCheck round-trip and Pillow Exif
  differential checks.

### M3: `lib/image` Core (`Image`) — Layouts, Views, Buffers & Discrete Lattice Ops

- **Deliverables:** `lib/image/{library.build,README.md,image_pack.sml,image_sig.sml,image.sml}` and `tests/lib/image/{layout,buffer,lattice}.sml`.
- **Acceptance:** Supports all 14 packed unboxed layouts (`Gray8`..`Float64x4`),
  orthogonal `color_space` & `alpha_mode` validation, $O(1)$ zero-copy
  `subimage`, `fromStridedBytes` / `copyToStrided` (SDL-compatible row pitch),
  scoped mutable `Image.Buffer`, and exact dihedral $D_4$ permutations
  (`flip*`, `rotate*`, `transpose`, `applyOrientation` `1..8`).

### M4: `lib/image` Conversion (`ImageConvert`) — Color Hub, Dithering & Quantization

- **Deliverables:** `lib/image/{image_spaces.sml,image_quant.sml,image_convert_sig.sml,image_convert.sml,seal_image.sml}` and `tests/lib/image/{spaces,convert,quant,props}.sml`.
- **Acceptance:** LUT-accelerated 8/16-bit fast paths (`sRGB <-> LinearSRgb`,
  `Rgb8 <-> Rgba8 <-> Bgra8 <-> Gray8`), full CIE `XYZ D50` (Bradford) + `Icc`
  hub across all 23 `color_space` variants (including `DisplayP3`,
  `AdobeRgb1998`, `Rec2100Pq`/`Hlg`, `YCbCr`, `Oklab`, and `IccProfile`),
  linear-aware premultiply/unpremultiply, Bayer 4×4 & Floyd–Steinberg
  dithering, median-cut `Indexed8` quantization, and QuickCheck / `Little CMS`
  agreement.

### M5: `lib/png` Reader — W3C PNG Third Edition Core & Metadata

- **Deliverables:** `lib/png/{png_chunks.sml,png_filter.sml,png_adam7.sml,png_sig.sml,png.sml}` (decode paths) and `tests/lib/png/{chunks,filters,adam7,bitdepths,png3_hdr,security}.sml`.
- **Acceptance:** $O(1)$ `inspectHeader`, pre-allocation `limits`, bounded
  `Zlib.decompressWithLimit`, all 5 color types × bit depths `1..16`, all 5
  scanline filters, Adam7 7-pass decoding (including empty sub-passes), PNG-3
  `cICP > iCCP > sRGB > cHRM+gAMA` precedence, `mDCV`, `cLLI`, `eXIf`, `tRNS`,
  `bKGD`, `pHYs`, `sBIT`, `tIME`, `tEXt`/`zTXt`/`iTXt`, and pixel-exact
  agreement with `libpng 1.6.43` and `ImageMagick Q16`.

### M6: `lib/png` Writer & APNG (`acTL`/`fcTL`/`fdAT`)

- **Deliverables:** `lib/png/{png_apng.sml,seal_png.sml}` + encoder paths in `lib/png/png.sml`, and `tests/lib/png/{apng,props}.sml`.
- **Acceptance:** Adaptive min-SAD and fixed filter encoding, Adam7 encoding,
  full metadata chunk writing (`cICP`, `iCCP`, `sRGB`, `mDCV`, `cLLI`, `eXIf`,
  text chunks), APNG reader, `Png.coalesceAnimation`, and `Png.encodeAnimation`
  (with dirty sub-rect trimming); `/usr/bin/pngfix` and `libpng 1.6.43` report
  zero errors and bit-exact pixel parity.

### M7: `lib/jpeg` Reader (`SOF0`, `SOF1` 8/12-bit, `SOF3` Lossless DPCM)

- **Deliverables:** `lib/jpeg/{jpeg_bits.sml,jpeg_huff.sml,jpeg_dct.sml,jpeg_sample.sml,jpeg_sig.sml,jpeg.sml}` (decode paths) and `tests/lib/jpeg/{markers,huffman,dct,sof0_sof1,lossless,color_adobe,security}.sml`.
- **Acceptance:** $O(1)$ `inspectHeader`, pre-allocation `limits`, stuffed
  bitstream, 9-bit table Huffman, `DRI`/`RST0..7`/`DNL`, LLM integer & float
  reference IDCT, fancy `[3/4, 1/4]` & box chroma upsampling, `SOF0`, `SOF1`
  (8-bit & 12-bit → `Gray16`/`Rgb16`), `SOF3` lossless predictors `1..7` &
  `SSSS = 16`, JFIF/Exif/multi-chunk >64 KiB ICC `APP2`/Adobe `RGB`/inverted-
  `CMYK`/inverted-`YCCK`, and PSNR ≥ 48 dB (max delta ≤ 2 LSB) vs
  `libjpeg-turbo 2.1.5`.

### M8: `lib/jpeg` Progressive (`SOF2` Decode & Encode) & `SOF0` Encoder

- **Deliverables:** `lib/jpeg/{jpeg_prog.sml,seal_jpeg.sml}` + encoder paths in `lib/jpeg/jpeg.sml`, and `tests/lib/jpeg/{progressive,encode,props}.sml`.
- **Acceptance:** Full `SOF2` progressive decoding (DC/AC initial &
  successive-approximation refinement, multi-block `EOBn`, scan-bomb cap),
  `SOF0` & `SOF2` encoding with quality `1..100`, custom quantization tables,
  chroma downsampling (`4:4:4`/`4:2:2`/`4:2:0`/`4:4:0`/Grayscale) with MCU edge
  padding, 2-pass Annex K.2 16-bit length-limited optimal Huffman coding,
  multi-chunk `APP2` ICC & `APP1` Exif emission, progressive-equals-baseline
  DCT identity property, and full `libjpeg-turbo 2.1.5` round-trip parity.

### M9: Conformance Runners (`bin/rune-external`) & Live Differential Oracles

- **Deliverables:** `tests/runner/{pngconf,jpegconf,iccconf}.sml`, updates to
  [external-main.sml](../../../tests/runner/external-main.sml),
  [tools.sml](../../../tests/runner/tools.sml), and [Makefile](../../../Makefile),
  plus `tests/lib/{icc,png,jpeg}/diff_oracles.sml`.
- **Acceptance:** `bin/rune-external pngconf`, `jpegconf`, and `iccconf` pass
  100% on `PngSuite` + PNG-3, IJG/ITU-T T.83 + synthetic progressive/lossless/
  CMYK/multi-chunk ICC, and ICC v2/v4 corpora; all live differential suites
  against `libpng 1.6.43`, `libjpeg-turbo 2.1.5`, `Little CMS 2.14`,
  `ImageMagick 6.9.12 Q16`, and `/usr/bin/pngfix` pass with 0 failures.

### M10: Standalone Example Projects (`examples/image/`)

- **Deliverables:** `examples/image/{inspect_convert,color_pipeline,apng_sprite,jpeg_lab}.{build,sml}`
  and registration in [exampleprojects.sml](../../../tests/runner/exampleprojects.sml).
- **Acceptance:** All 4 examples compile and execute cleanly and pass
  `bin/rune-test run 'cross/examples/image/*'` across all 7 Rune bootstrap
  compiler builds with identical `.rbc` output.

### M11: Performance, Allocation & Bomb-Resistance Benchmarks

- **Deliverables:** Benchmark harness under `tests/lib/image/bench.sml`
  measuring 1080p / 4K PNG encode/decode, JPEG `SOF0`/`SOF2` encode/decode,
  LUT vs ICC CLUT color conversion under `-O2 --count` on `bin/runevm`, plus
  capped-heap (`RUNE_HEAP_LIMIT=16M`) PNG decompression-bomb, huge-`IHDR`/`SOF`,
  and progressive-scan-bomb rejection proofs.
- **Acceptance:** All bomb inputs fail cleanly with structured `LimitExceeded`
  inside the 16 MiB heap cap with zero OOM; benchmark timings and byte-allocation
  counts are recorded in `At the close`.

### M12: Full `runedoc` Pages, Install Verification & Final `make check`

- **Deliverables:** Generated `docs/lib/{icc,exif,image,png,jpeg}/` and updated
  `docs/lib/README.md`.
- **Acceptance:** `make docs`, `make check-docs` (`docs-consistency`),
  `bin/rune-test run --tier test-lib`, `bin/rune-test run --tier test-install`,
  `bin/rune-test run 'cross/examples/image/*'`, and `make check` pass cleanly.

## At the close

All twelve milestones (`M1`–`M12`) landed on 2026-12-07 on top of the SVG
roadmap commit (`68a43e2e9b`), keeping `lib/unicode`, compiler build plans
(`rune.plan`, `runedoc.plan`, `runeopt.plan`, `runeisa.plan`), and
[libhosts.sml](../../../tests/runner/libhosts.sml) untouched.

### Delivered libraries, tests, and example projects (`M1`–`M10`)

- **`lib/icc`** (9 source/doc files: [README.md](../../../lib/icc/README.md),
  [library.build](../../../lib/icc/library.build),
  [icc_sig.sml](../../../lib/icc/icc_sig.sml),
  [icc.sml](../../../lib/icc/icc.sml), plus internal `icc_md5.sml`,
  `icc_bin.sml`, `icc_curve.sml`, `icc_lut.sml`, `icc_standard.sml`):
  28 generated `runedoc` pages under `docs/lib/icc/`; 8 test suites under
  `tests/lib/icc/` (21/21 tests, 1,100 QuickCheck cases, and all 28 system ICC
  v2/v4 profiles under `/usr/share/color/icc/` differentially verified against
  `Little CMS 2.14` across >11,000 color patches with max $\Delta E_{00} \le 0.0052$
  on RGB/Lab/Gray/XYZ profiles, $\le 0.024$ on `ps_cmyk.icc`, and $\le 0.097$ on
  the coarse $9^4$ `default_cmyk.icc` 4D CLUT).
- **`lib/exif`** (4 source/doc files: [README.md](../../../lib/exif/README.md),
  [library.build](../../../lib/exif/library.build),
  [exif_sig.sml](../../../lib/exif/exif_sig.sml),
  [exif.sml](../../../lib/exif/exif.sml)):
  26 generated `runedoc` pages under `docs/lib/exif/`; 6 test suites under
  `tests/lib/exif/` (24/24 tests, 690 QuickCheck cases, 18/18 doc examples, and
  bidirectional `Pillow 10.2.0` JPEG `APP1` and PNG-3 `eXIf` parity).
- **`lib/image`** (9 source/doc files: [README.md](../../../lib/image/README.md),
  [library.build](../../../lib/image/library.build),
  [image_sig.sml](../../../lib/image/image_sig.sml),
  [image.sml](../../../lib/image/image.sml),
  [image_convert_sig.sml](../../../lib/image/image_convert_sig.sml),
  [image_convert.sml](../../../lib/image/image_convert.sml), plus internal
  `image_pack.sml`, `image_spaces.sml`, `image_quant.sml`):
  33 generated `runedoc` pages under `docs/lib/image/`; 9 test suites under
  `tests/lib/image/` (34/34 tests including `bench.sml`, 1,100 QuickCheck cases,
  61/61 doc examples, max $\Delta E_{00} \le 0.0043$ on wide-gamut conversions
  vs. `Little CMS 2.14`, and 0-byte exact parity across all 8 Exif orientations
  vs. `PIL.ImageOps.exif_transpose`).
- **`lib/png`** (8 source/doc files: [README.md](../../../lib/png/README.md),
  [library.build](../../../lib/png/library.build),
  [png_sig.sml](../../../lib/png/png_sig.sml),
  [png.sml](../../../lib/png/png.sml), plus internal `png_chunks.sml`,
  `png_filter.sml`, `png_adam7.sml`, `png_apng.sml`):
  25 generated `runedoc` pages under `docs/lib/png/`; 9 test suites under
  `tests/lib/png/` (31/31 tests, 240 QuickCheck cases, 12/12 doc examples,
  **0-bit pixel diff** bidirectionally against `libpng 1.6.43`, `Pillow 10.2.0`,
  and `ImageMagick 6.9.12 Q16` across 1..16-bit sequential, Adam7, and APNG
  streams, and 0 errors/warnings from `/usr/bin/pngfix --quiet --errors --warnings`).
- **`lib/jpeg`** (9 source/doc files: [README.md](../../../lib/jpeg/README.md),
  [library.build](../../../lib/jpeg/library.build),
  [jpeg_sig.sml](../../../lib/jpeg/jpeg_sig.sml),
  [jpeg.sml](../../../lib/jpeg/jpeg.sml), plus internal `jpeg_bits.sml`,
  `jpeg_huff.sml`, `jpeg_dct.sml`, `jpeg_sample.sml`, `jpeg_prog.sml`):
  26 generated `runedoc` pages under `docs/lib/jpeg/`; 11 test suites under
  `tests/lib/jpeg/` (35/35 tests, 140 QuickCheck cases, 10/10 doc examples, and
  36/36 bidirectional differential cases against `libjpeg-turbo 2.1.5` /
  `Pillow 10.2.0` / `ImageMagick 6.9.12 Q16` achieving **`worstMaxDiff = 0 LSB`**
  and **`worstPsnr = +inf dB`** across `SOF0`, `SOF2` progressive, subsampling,
  odd sizes, Exif orientations `1..8`, 187 KB 3-chunk `default_cmyk.icc` `APP2`,
  and Adobe `CMYK`/`YCCK`).
- **Four example projects under `examples/image/`** (registered in
  [exampleprojects.sml](../../../tests/runner/exampleprojects.sml) with
  `gate = Ordinary`):
  [inspect_convert.sml](../../../examples/image/inspect_convert.sml),
  [color_pipeline.sml](../../../examples/image/color_pipeline.sml),
  [apng_sprite.sml](../../../examples/image/apng_sprite.sml), and
  [jpeg_lab.sml](../../../examples/image/jpeg_lab.sml).

### External conformance runners (`M9`)

Wired into `bin/rune-external` ([external-main.sml](../../../tests/runner/external-main.sml),
[Makefile](../../../Makefile)):

- `bin/rune-external iccconf` ([iccconf.sml](../../../tests/runner/iccconf.sml)):
  **`PASS iccconf: 49 pass, 0 fail, 0 skipped (49 total)`** (all 28 system
  profiles + 5 canonical v4.4 profiles + 16 negative cases against `Little CMS 2.14`).
- `bin/rune-external pngconf` ([pngconf.sml](../../../tests/runner/pngconf.sml)):
  **`PASS pngconf: 203 pass, 0 fail, 0 skipped (203 total)`** (full `PngSuite`
  + W3C PNG-3 HDR/Exif + APNG + 36 negative cases against `libpng 1.6.43`,
  `ImageMagick 6.9.12 Q16`, and `/usr/bin/pngfix`).
- `bin/rune-external jpegconf` ([jpegconf.sml](../../../tests/runner/jpegconf.sml)):
  **`PASS jpegconf: 105 pass, 0 fail, 0 skipped (105 total)`** (`SOF0`,
  `SOF1` 8/12-bit, `SOF2` progressive, `SOF3` lossless predictors `1..7`, `DNL`,
  Exif `1..8`, 187 KB multi-chunk ICC `APP2`, Adobe `RGB`/`CMYK`/`YCCK`, and
  24 negative cases against `libjpeg-turbo 2.1.5`).

### Performance benchmarks and 16 MiB capped-heap bomb proof (`M11`)

Measured under `-O2` on `bin/runevm --count` (`tests/lib/image/bench.sml`):

| Workload | Resolution | Elapsed | Throughput | Notes |
|---|---|---|---|---|
| `Blit Rgba8 -> Bgra8` | 1920×1080 | `120.3 ms` | `17.24 MP/s` | Zero-copy strided inner loop |
| `LUT SRgb Rgba8 -> LinearSRgb` | 1920×1080 | `141.4 ms` | `14.66 MP/s` | Precomputed 256-entry LUT |
| `LUT LinearSRgb Rgba8 -> SRgb` | 1920×1080 | `146.2 ms` | `14.18 MP/s` | Precomputed 4097-entry LUT |
| `PNG decode` | 1024×1024 / 1920×1080 | `372.6 ms` / `773.8 ms` | `2.81` / `2.68 MP/s` | `maxDiff = 0` |
| `PNG encode (Adaptive+Fast)` | 1024×1024 / 1920×1080 | `1218.2 ms` / `1800.7 ms` | `0.86` / `1.15 MP/s` | `110,603 B` / `136,147 B` |
| `PNG encode (Adaptive+Default)` | 1024×1024 / 1920×1080 | `1476.8 ms` / `2191.8 ms` | `0.71` / `0.95 MP/s` | `52,407 B` / `62,524 B` |
| `JPEG SOF0 encode (4:2:0 Q85)` | 1024×1024 / 1920×1080 | `467.2 ms` / `1126.5 ms` | `2.24` / `1.84 MP/s` | `39,803 B` / `75,169 B` |
| `JPEG SOF0 decode` | 1024×1024 / 1920×1080 | `407.0 ms` / `1059.9 ms` | `2.58` / `1.96 MP/s` | `PSNR = 33.40 dB` |
| `JPEG SOF2 prog encode (4:2:0 Q85)` | 1024×1024 / 1920×1080 | `1213.7 ms` / `1983.2 ms` | `0.86` / `1.05 MP/s` | `40,383 B` / `75,303 B` |
| `JPEG SOF2 prog decode` | 1024×1024 / 1920×1080 | `506.2 ms` / `950.4 ms` | `2.07` / `2.18 MP/s` | `sof0Diff = 0` |
| `ICC v4.4 DisplayP3 -> SRgb` | 1024×1024 | `3957.8 ms` | `0.26 MP/s` | Full floating-point ICC PCS |

- **16 MiB capped-heap bomb proof (`lib/image/@bomb-bound`,
  [image-bomb-bound.sml](../../../tests/runner/image-bomb-bound.sml)):**
  Under `bin/runevm --heap-size 16777216 --heap-limit 16777216`, rejected all 4
  malicious payloads (`65535×65535` PNG `IHDR` bomb, 64 MiB zero-stream ZLIB
  `IDAT` bomb inside a `64×64` PNG, `65535×65535` JPEG `SOF0` bomb, and
  200-scan progressive `SOF2` bomb) with structured `LimitExceeded` in `0.07 s`
  (`41,684,315` instructions, `3,184,856` bytes allocated, 0 OOM).

### Repository verification gates (`M12`)

- **Documentation & consistency:** `make docs` wrote 138 new reference files
  across `docs/lib/{icc,exif,image,png,jpeg}/` and refreshed `docs/lib/README.md`;
  `bin/rune-test run --tier docs-consistency` passed (`11/11 PASS`).
- **Library suite:** `bin/rune-test run --tier test-lib` passed
  (**`293/293 PASS`**, 0 failures — including all `icc`, `exif`, `image`,
  `image/@bomb-bound`, `png`, and `jpeg` unit, property, differential,
  `@check`, and `@examples` jobs).
- **7-host cross-compiler & position agreement:**
  `bin/rune-test run 'cross/examples/image/*' 'positions/examples/image/*' 'cross/example-projects'`
  passed (**`13/13 PASS`**, all 7 Rune bootstrap compilers emitting
  byte-for-byte identical `.rbc` bytecode for all 4 `examples/image/*` projects).
- **Install suite:** `bin/rune-test run --tier test-install` passed
  (**`8/8 PASS`** across `mlton`, `rbc`, and `smlnj-legacy`).

## References

### Primary Specifications

- **W3C Portable Network Graphics (PNG) Specification (Third Edition)**: https://www.w3.org/TR/png-3/
- **JPEG Committee Overview**: https://jpeg.org/jpeg/index.html
- **IJG / JPEG Resources Archive**: https://www.w3.org/Graphics/JPEG/
- **ITU-T Recommendation T.81 (ISO/IEC 10918-1, Digital Compression and Coding of Continuous-Tone Still Images)**: https://www.w3.org/Graphics/JPEG/itu-t81.pdf
- **JPEG File Interchange Format (JFIF) Version 1.02**: https://www.w3.org/Graphics/JPEG/jfif3.pdf
- **ICC Specification `ICC.1:2022-05` (Profile version 4.4.0.0)**: https://archive.color.org/specification/ICC.1-2022-05.pdf

### Companion Specifications

- **ITU-T Recommendation H.273** (Coding-independent code points for video signal type identification — PNG-3 `cICP` and ICC `cicpTag`).
- **ITU-T Recommendation T.83** (ISO/IEC 10918-2, JPEG Compliance Testing — IDCT accuracy bounds).
- **Adobe Technical Notes #5116 & #5416** (`APP14` `"Adobe"` marker and inverted CMYK/YCCK polarity).
- **CIPA DC-008 Exif 2.32 & Adobe TIFF 6.0 Specification** (IFD binary layout and Orientation tags `1..8`).
- **IEC 61966-2-1** (sRGB), **SMPTE ST 2084** (PQ), **ARIB STD-B67** (HLG), **ITU-R BT.601 / BT.709 / BT.2020 / BT.2100**.
- **IETF RFC 1321** (MD5 — ICC Profile ID), **RFC 1950** (ZLIB), **RFC 1951** (DEFLATE).

### Conformance Datasets, Literature & Reference Implementations

- **Willem van Schaik's `PngSuite`**: http://www.schaik.com/pngsuite/
- **W3C Web Platform Tests (`png/`)**: https://github.com/web-platform-tests/wpt
- **Independent JPEG Group & `libjpeg-turbo` testimages**: https://github.com/libjpeg-turbo/libjpeg-turbo
- **ICC Profile Registry & Sample Profiles**: https://www.color.org/
- Christoph Loeffler, Adriaan Ligtenberg & George S. Moschytz (1989), *Practical Fast 1-D DCT Algorithms with 11 Multiplications*, IEEE ICASSP, 988–991.
- Paul S. Heckbert (1982), *Color Image Quantization for Frame Buffer Display*, SIGGRAPH '82, 297–307.
- Reference implementations: **`libpng 1.6.43`**, **`libjpeg-turbo 2.1.5`**, **Marti Maria's `Little CMS 2.14` (`lcms2`)**, **`ImageMagick 6.9.12 Q16`**, **`Pillow 10.2.0`**, **Rust `image-rs` / `zune-jpeg` / `zune-png` / `moxcms`**, and **Go `image/png` & `image/jpeg`**.

### Related Rune documents

- [xml.md](xml.md) (XML Part 1: `lib/encoding`, `lib/uri`, `lib/entities`, `lib/xml`)
- [xml-part2.md](xml-part2.md) (XML Part 2: `lib/regex`, `lib/xlink`, `lib/xinclude`, `lib/xdm`, `lib/xpath`, `lib/xsd`, `lib/xquery`, `lib/xslt`, `lib/xproc`)
- [svg.md](svg.md) (SVG 1.1 & SVG 2: `lib/compress`, `lib/color`, `lib/geom2d`, `lib/css`, `lib/svg`)
- [architecture.md](../../architecture.md), [build.md](../../build.md), [building.md](../../building.md), [doc-comments.md](../../doc-comments.md), [testing.md](../../testing.md)
- [utf8.md](../utf8.md), [quickcheck.md](../quickcheck.md), [unit-testing.md](../unit-testing.md), [unit-testing-part2.md](../unit-testing-part2.md)
