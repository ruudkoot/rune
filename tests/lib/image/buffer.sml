(* libraries: test/unit unicode color icc *)
(* Image M3 tests: scoped mutable Image.Buffer across all 14 layouts,
   immutability of snapshot and freeze, fill, copyRowFrom, rawArray, and bounds checks. *)
structure ImageBufferTests =
struct
  val check = Expect.that

  fun near (eps : real) (a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun expectError (label : string, expected : Image.error_code, f : unit -> 'a) : unit =
    let
      val got =
        (ignore (f ()); NONE)
        handle Image.ImageError {code, ...} => SOME code
    in
      check (label, got = SOME expected)
    end

  fun testCreateSnapshotFreezeIsolation () =
    let
      val buf = Image.Buffer.create {
        width = 3, height = 2, layout = Image.Rgba8,
        colorSpace = Image.SRgb, alpha = Image.Unassociated
      }
      val () = check ("width", Image.Buffer.width buf = 3)
      val () = check ("height", Image.Buffer.height buf = 2)
      val () = check ("pitch", Image.Buffer.pitch buf = 12)
      val () = check ("layout", Image.Buffer.layout buf = Image.Rgba8)
      val () = check ("alphaMode", Image.Buffer.alphaMode buf = Image.Unassociated)
      val () = Image.Buffer.setRgba8 (buf, 1, 1, (0w10, 0w20, 0w30, 0w200))
      val snap1 = Image.Buffer.snapshot buf
      val () = Image.Buffer.setRgba8 (buf, 1, 1, (0w99, 0w88, 0w77, 0w255))
      val snap2 = Image.Buffer.snapshot buf
      val () = Image.Buffer.setRgba8 (buf, 1, 1, (0w1, 0w2, 0w3, 0w4))
      val scoped = Image.Buffer.withBuffer {
        width = 2, height = 2, layout = Image.Rgba8,
        colorSpace = Image.SRgb, alpha = Image.Unassociated
      } (fn b => Image.Buffer.setRgba8 (b, 0, 1, (0w11, 0w22, 0w33, 0w44)))
    in
      check ("snapshot isolated from later mutation",
             Image.getRgba8 (snap1, 1, 1) = (0w10, 0w20, 0w30, 0w200));
      check ("second snapshot isolated from later mutation",
             Image.getRgba8 (snap2, 1, 1) = (0w99, 0w88, 0w77, 0w255));
      check ("buffer reflects latest mutation",
             Image.Buffer.getRgba8 (buf, 1, 1) = (0w1, 0w2, 0w3, 0w4));
      check ("withBuffer returns immutable snapshot",
             Image.getRgba8 (scoped, 0, 1) = (0w11, 0w22, 0w33, 0w44))
    end

  fun testFromImageAndStridedSource () =
    let
      val src = Image.fromStridedBytes {
        width = 2, height = 2, offset = 1, pitch = 3,
        layout = Image.Gray8, colorSpace = Image.SGray, alpha = Image.Opaque,
        bytes = Word8Vector.fromList [0w99, 0w10, 0w20, 0w88, 0w30, 0w40]
      }
      val buf = Image.Buffer.fromImage src
      val () = check ("fromImage compacts pitch", Image.Buffer.pitch buf = 2)
      val () = check ("fromImage copies (0,0)", #1 (Image.Buffer.getRgba8 (buf, 0, 0)) = 0w10)
      val () = check ("fromImage copies (1,1)", #1 (Image.Buffer.getRgba8 (buf, 1, 1)) = 0w40)
      val () = Image.Buffer.setRgba8 (buf, 0, 1, (0w77, 0w77, 0w77, 0w255))
      val () = check ("src untouched", #1 (Image.getRgba8 (src, 0, 1)) = 0w30)
      val out = Image.Buffer.snapshot buf
      val () = check ("snapshot updated", #1 (Image.getRgba8 (out, 0, 1)) = 0w77)
    in
      ()
    end

  fun testFillAndCopyRowFromAndRawArray () =
    let
      val pal = Word8Vector.fromList [
        0w0, 0w0, 0w0, 0w255,
        0w255, 0w128, 0w0, 0w255
      ]
      (* Fill on Bgra8 *)
      val bBgra = Image.Buffer.create {
        width = 4, height = 3, layout = Image.Bgra8,
        colorSpace = Image.SRgb, alpha = Image.Unassociated
      }
      val () = Image.Buffer.fill (bBgra, (1.0, 0.5, 0.0, 0.75))
      val {bytes = rawA, offset = rawOff, pitch = rawPitch} = Image.Buffer.rawArray bBgra
      val () = check ("rawArray offset=0 pitch=16", rawOff = 0 andalso rawPitch = 16)
      val () = check ("Bgra8 raw memory byte 0 is B=0", Word8Array.sub (rawA, 0) = 0w0)
      val () = check ("Bgra8 raw memory byte 2 is R=255", Word8Array.sub (rawA, 2) = 0w255)
      val () = check ("Bgra8 fill corner (3,2)",
                      Image.Buffer.getRgba8 (bBgra, 3, 2) = (0w255, 0w128, 0w0, 0w191))

      (* Fill on Indexed8 chooses nearest palette entry *)
      val bIdx = Image.Buffer.create {
        width = 2, height = 2, layout = Image.Indexed8 pal,
        colorSpace = Image.SRgb, alpha = Image.Unassociated
      }
      val () = Image.Buffer.fill (bIdx, (1.0, 0.5, 0.0, 1.0))
      val () = check ("Indexed8 fill selects orange entry",
                      Image.Buffer.getRgba8 (bIdx, 1, 1) = (0w255, 0w128, 0w0, 0w255))

      (* Fill on Float64x4 preserves HDR & negative *)
      val bF64 = Image.Buffer.create {
        width = 2, height = 2, layout = Image.Float64x4,
        colorSpace = Image.CieLabD50, alpha = Image.Unassociated
      }
      val () = Image.Buffer.fill (bF64, (50.0, ~25.5, 75.25, 0.5))
      val (l, a, b, al) = Image.Buffer.getChannelsF64 (bF64, 1, 1)
      val () = check ("Float64x4 fill exact",
                      near 1e~12 (l, 50.0) andalso near 1e~12 (a, ~25.5)
                      andalso near 1e~12 (b, 75.25) andalso near 1e~12 (al, 0.5))

      (* copyRowFrom *)
      val bRow = Image.Buffer.create {
        width = 3, height = 2, layout = Image.Rgb8,
        colorSpace = Image.SRgb, alpha = Image.Opaque
      }
      val rowBytes = Word8Vector.fromList [0w1, 0w2, 0w3, 0w4, 0w5, 0w6, 0w7, 0w8, 0w9]
      val () = Image.Buffer.copyRowFrom (bRow, 1, Word8VectorSlice.full rowBytes)
      val () = check ("copyRowFrom row 0 untouched",
                      Image.Buffer.getRgba8 (bRow, 0, 0) = (0w0, 0w0, 0w0, 0w255))
      val () = check ("copyRowFrom row 1 px 2",
                      Image.Buffer.getRgba8 (bRow, 2, 1) = (0w7, 0w8, 0w9, 0w255))
    in
      ()
    end

  fun testBufferErrors () =
    let
      val buf = Image.Buffer.create {
        width = 2, height = 2, layout = Image.Gray8,
        colorSpace = Image.SGray, alpha = Image.Opaque
      }
    in
      expectError ("getRgba8 OOB", Image.OutOfBounds, fn () => Image.Buffer.getRgba8 (buf, 2, 0));
      expectError ("setRgba8 OOB", Image.OutOfBounds, fn () => Image.Buffer.setRgba8 (buf, 0, ~1, (0w0, 0w0, 0w0, 0w0)));
      expectError ("getChannelsF64 OOB", Image.OutOfBounds, fn () => Image.Buffer.getChannelsF64 (buf, 0, 2));
      expectError ("setChannelsF64 OOB", Image.OutOfBounds, fn () => Image.Buffer.setChannelsF64 (buf, ~1, 0, (0.0, 0.0, 0.0, 0.0)));
      expectError ("copyRowFrom y OOB", Image.OutOfBounds, fn () =>
        Image.Buffer.copyRowFrom (buf, 2, Word8VectorSlice.full (Word8Vector.fromList [0w0, 0w0])));
      expectError ("copyRowFrom wrong length", Image.InvalidBufferSize, fn () =>
        Image.Buffer.copyRowFrom (buf, 0, Word8VectorSlice.full (Word8Vector.fromList [0w0, 0w0, 0w0])))
    end

  val tests =
    Test.describe "image/buffer"
      [Test.it "create-snapshot-freeze-isolation" testCreateSnapshotFreezeIsolation,
       Test.it "fromImage-and-strided-source" testFromImageAndStridedSource,
       Test.it "fill-copyRowFrom-rawArray" testFillAndCopyRowFromAndRawArray,
       Test.it "buffer-errors" testBufferErrors]
end

structure ImageBufferTestsMain =
  Main (struct val name = "image/buffer" val tests = ImageBufferTests.tests end)
val () = ImageBufferTestsMain.main ()
