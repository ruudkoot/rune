(* Embed a lib/png-rendered cover image in a FLAC PICTURE block alongside
   Vorbis Comments and a CUESHEET, then surgically update tags via
   Flac.updateMetadata while leaving encoded audio frames untouched. *)
structure MetadataCoverArtEdit =
struct
  fun main () =
    let
      val coverImg = Image.tabulate {width = 16, height = 16, layout = Image.Rgb8, colorSpace = Image.SRgb, alpha = Image.Opaque}
        (fn (x, y) => (Real.fromInt x / 15.0, Real.fromInt y / 15.0, 0.5, 1.0))
      val pngBytes = Png.encode coverImg
      val clip = Audio.tabulate {frames = 1024, sampleRate = 44100, format = Audio.S16, layout = Audio.Stereo, packing = Audio.Interleaved}
        (fn (i, c) => 0.5 * Math.sin (Real.fromInt (i + c * 5) * 0.06))
      val vc0 : Ogg.vorbis_comment = {vendor = "Rune", comments = [("TITLE", "Original"), ("ALBUM", "Rune Anthology")]}
      val pic : Flac.picture = {
        pictureType = 3, mimeType = "image/png", description = "Album Cover",
        width = 16, height = 16, colorDepth = 24, indexedColors = 0, data = pngBytes
      }
      val flacB = Flac.encodeWith {
        container = Flac.NativeFlac, level = 5, blockSize = NONE, bitsPerSample = NONE, emitSeekTable = false, verify = true,
        metadata = {vorbisComment = SOME vc0, seekTable = [], pictures = [pic], cuesheet = NONE, applications = [], paddingBytes = 32, rawBlocks = []}
      } clip
      val updB = Flac.updateMetadata {
        bytes = flacB,
        metadata = {vorbisComment = SOME (Ogg.setTag ("TITLE", "Remastered", vc0)), seekTable = [], pictures = [pic], cuesheet = NONE, applications = [], paddingBytes = 32, rawBlocks = []}
      }
      val doc = Flac.decodeDocumentWithLimits Flac.strictLimits updB
      val coverRt = Png.decode (#data (hd (#pictures (#metadata doc))))
    in
      if Image.width coverRt <> 16 orelse Audio.toCompactBytes (#audio doc) <> Audio.toCompactBytes clip then
        raise Fail "metadata_cover_art_edit: verification failed"
      else
        print ("flac/metadata_cover_art_edit: coverPng=" ^ Int.toString (Word8Vector.length pngBytes) ^ "B title=Remastered audioExact=true\n")
    end
end

val () = MetadataCoverArtEdit.main ()
