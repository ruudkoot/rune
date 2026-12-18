(* Codec-free O(1) raster header dimension prober (`lib/image`).

   Inspects PNG IHDR, JPEG SOF, and TIFF IFD headers directly over `lib/binary`
   so `lib/ooxml` and `lib/odf` can query embedded image dimensions without
   pulling in `lib/png`, `lib/jpeg`, or `lib/tiff`.

   Area: Graphics *)
signature IMAGE_PROBE =
sig
  (* Recognized raster container format. *)
  datatype format = FormatPng | FormatJpeg | FormatTiff

  (* Header metadata extracted without decompressing pixel data. *)
  type info = {
    format : format,
    width : int,
    height : int,
    dpiX : real option,
    dpiY : real option
  }

  (* `probe bytes` inspects the leading header bytes of `bytes`, returning `SOME info` if recognized, or `NONE`.

     Example: `not (Option.isSome (ImageProbe.probe (Byte.stringToBytes "not-an-image")))` *)
  val probe : Word8Vector.vector -> info option
end
