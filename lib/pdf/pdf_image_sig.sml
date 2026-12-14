(* Color-managed PDF Image XObject embedding (/FlateDecode + /Predictor 15 +
   /SMask + /ICCBased, raw JPEG /DCTDecode, and bilevel CCITT G4) and extraction.

   Supports 8-bit and 16-bit grayscale, RGB, CMYK, Indexed, and wide-gamut
   ICC-tagged images with automatic alpha separation into `/SMask`, lossless
   zero-recompression JPEG passthrough (automatically adding `/Decode` for Adobe
   inverted CMYK/YCCK streams), zero-recompression bilevel TIFF CCITT Group 4
   passthrough, and full Image XObject extraction back into `Image.t`.

   Area: Graphics *)
signature PDF_IMAGE =
sig
  (* `embedImage (st, img)` embeds `img` as a PDF Image XObject in `st`, returning the updated store and XObject ref.

     Unpremultiplies premultiplied alpha, splits alpha channels into a `/DeviceGray`
     `/SMask` Image XObject, embeds `/ICCBased` profiles for `DisplayP3`,
     `AdobeRgb1998`, `LinearSRgb`, and `IccProfile` images, preserves opaque
     `Indexed8` palettes as `/Indexed`, and compresses pixel streams with
     `/FlateDecode` and PNG Optimum `/Predictor 15`.

     Raises: `PdfCos.PdfError` if encoding or color conversion fails.

     Example: `let val img = Image.fromBytes {width = 2, height = 2, layout = Image.Rgb8, colorSpace = Image.SRgb, alpha = Image.Opaque, bytes = Word8Vector.tabulate (12, fn i => Word8.fromInt (i * 20))} val (st, r) = embedImage (PdfCos.emptyStore, img) val out = extractImage (st, r) in Image.width out = 2 andalso Image.height out = 2 andalso Image.toCompactBytes out = Image.toCompactBytes img end` *)
  val embedImage : PdfCos.store * Image.t -> PdfCos.store * PdfCos.obj_ref

  (* `embedJpegBytes (st, jpegBytes)` embeds a JPEG image into `st` using zero-recompression `/DCTDecode` when possible.

     Passes 8-bit Baseline, Extended Sequential, and Progressive 1/3/4-component
     JPEGs straight through without recompression, attaches `/ICCBased` when a
     compatible APP2 ICC profile is present, and automatically adds
     `/Decode [1 0 1 0 1 0 1 0]` for Adobe APP14 inverted CMYK/YCCK streams.
     12-bit or lossless JPEGs are decoded and embedded via `embedImage`.

     Raises: `PdfCos.PdfError` with `PdfCos.InvalidStreamFilter` on malformed JPEG bytes.

     Example: `let val img = Image.fromBytes {width = 2, height = 2, layout = Image.Gray8, colorSpace = Image.SGray, alpha = Image.Opaque, bytes = Word8Vector.fromList [0w10, 0w20, 0w30, 0w40]} val (st, r) = embedJpegBytes (PdfCos.emptyStore, Jpeg.encode img) in case PdfCos.lookup (st, r) of SOME (PdfCos.Stream {dict, ...}) => (case PdfCos.dictGet (dict, "Filter") of SOME (PdfCos.Name "DCTDecode") => true | _ => false) | _ => false end` *)
  val embedJpegBytes : PdfCos.store * Word8Vector.vector -> PdfCos.store * PdfCos.obj_ref

  (* `embedTiffBilevelG4 (st, tiffBytes)` embeds a TIFF image using zero-recompression `/CCITTFaxDecode` when eligible.

     Uses `Tiff.extractRawBilevelG4` to pass single-strip 1-bit CCITT Group 4
     TIFFs straight through as `/Filter /CCITTFaxDecode` with `/K -1`; all other
     valid TIFF images are decoded via `Tiff.decode` and embedded via `embedImage`.

     Raises: `PdfCos.PdfError` with `PdfCos.InvalidStreamFilter` on malformed TIFF bytes. *)
  val embedTiffBilevelG4 : PdfCos.store * Word8Vector.vector -> PdfCos.store * PdfCos.obj_ref

  (* `extractImage (st, r)` decodes the PDF Image XObject referenced by `r` in `st` into an `Image.t`.

     Supports `/DCTDecode`, `/FlateDecode`, `/LZWDecode`, `/RunLengthDecode`,
     `/CCITTFaxDecode`, `/ASCIIHexDecode`, and `/ASCII85Decode`, 1/2/4/8/16-bit
     samples, `/DeviceGray`, `/DeviceRGB`, `/DeviceCMYK`, `/ICCBased`, and
     `/Indexed` color spaces, and recombines `/SMask` alpha channels.

     Raises: `PdfCos.PdfError` if `r` is missing, not an Image XObject, or has unsupported or corrupt data. *)
  val extractImage : PdfCos.store * PdfCos.obj_ref -> Image.t
end
