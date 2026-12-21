(* Standalone Rune-only example: Image SVD/PCA low-rank compression.
   Generates a synthetic RGB image, bridges it to `Tensor.f64` via
   `TensorBridge.fromImageF64`, compresses each channel via thin `Lapack.svd`,
   measures Frobenius error and PSNR across ranks, and exports PNG + SVG
   outputs. Supports --out DIR (or --out=DIR) and -h/--help. *)
structure SvdPcaCompressionExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("svd_pca_compression failed: " ^ msg)

  fun fmt2 (x : real) : string =
    if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME 2)) (~x)
    else Real.fmt (StringCvt.FIX (SOME 2)) x

  fun clamp01 (x : real) : real =
    if x < 0.0 then 0.0 else if x > 1.0 then 1.0 else x

  fun writeBytes (path : string, bytes : Word8Vector.vector) : unit =
    let
      val outs = BinIO.openOut path
      val () = (BinIO.output (outs, bytes); BinIO.closeOut outs)
               handle ex => (BinIO.closeOut outs; raise ex)
    in () end

  fun writeText (path : string, text : string) : unit =
    let
      val outs = TextIO.openOut path
      val () = (TextIO.output (outs, text); TextIO.closeOut outs)
               handle ex => (TextIO.closeOut outs; raise ex)
    in () end

  fun ensureDir (dir : string) : unit =
    let
      val exists = (OS.FileSys.isDir dir handle OS.SysErr _ => false)
    in
      if exists then ()
      else
        let
          val parent = OS.Path.dir dir
          val () =
            if String.size parent > 0 andalso parent <> dir andalso parent <> "." andalso parent <> "/" then
              ensureDir parent
            else ()
        in
          OS.FileSys.mkDir dir
        end
    end

  fun withTempDir (f : string -> 'a) : 'a =
    let
      val base = OS.FileSys.tmpName ()
      val () = (OS.FileSys.remove base handle OS.SysErr _ => ())
      val () = OS.FileSys.mkDir base
      fun cleanup () =
        (let
           val ds = OS.FileSys.openDir base
           fun lp () =
             case OS.FileSys.readDir ds of
               NONE => ()
             | SOME nm =>
                 (if nm <> "." andalso nm <> ".." then
                    (OS.FileSys.remove (OS.Path.concat (base, nm)) handle OS.SysErr _ => ())
                  else ();
                  lp ())
           val () = (lp () handle ex => (OS.FileSys.closeDir ds; raise ex))
           val () = OS.FileSys.closeDir ds
         in
           OS.FileSys.rmDir base
         end)
        handle OS.SysErr _ => ()
    in
      (let val r = f base val () = cleanup () in r end)
      handle ex => (cleanup (); raise ex)
    end

  datatype cli_mode = Help | Run of string option

  fun parseArgs (args : string list) : cli_mode =
    let
      fun loop ([], outOpt) = Run outOpt
        | loop ("-h" :: _, _) = Help
        | loop ("--help" :: _, _) = Help
        | loop ("--out" :: dir :: rest, _) =
            if String.size dir = 0 then raise Fail "empty --out directory"
            else loop (rest, SOME dir)
        | loop (["--out"], _) = raise Fail "missing directory after --out"
        | loop (arg :: rest, outOpt) =
            if String.isPrefix "--out=" arg then
              let val dir = String.extract (arg, 6, NONE)
              in
                if String.size dir = 0 then raise Fail "empty --out directory"
                else loop (rest, SOME dir)
              end
            else raise Fail ("unknown argument: " ^ arg)
    in
      loop (args, NONE)
    end

  fun rankKApprox (mat : Tensor.f64, k : int) : Tensor.f64 * Tensor.f64 =
    let
      val {u, s, vh} = Lapack.svd {mode = Lapack.SvdReduced, algo = Lapack.SvdBidiagQr} mat
      val rK = Tensor.Range {start = SOME 0, stop = SOME k, step = SOME 1}
      val uK = Tensor.slice (u, [Tensor.All, rK])
      val sK = Tensor.slice (s, [rK])
      val vhK = Tensor.slice (vh, [rK, Tensor.All])
      val scaledU = Tensor.mul (uK, Tensor.unsqueeze (sK, 0))
    in
      (Blas.matmul (scaledU, vhK), s)
    end

  fun toU8Image (tF64 : Tensor.f64) : Image.t =
    let
      val tU8 = Tensor.map TensorDtype.u8 (fn x =>
        Word8.fromInt (Int.max (0, Int.min (255, Real.round (clamp01 x * 255.0))))) tF64
    in
      TensorBridge.toImageU8 {
        order = TensorBridge.Hwc,
        colorSpace = Image.SRgb,
        alpha = Image.Opaque
      } tU8
    end

  fun runExample (outOpt : string option) : unit =
    let
      val w = 64
      val h = 48
      val img = Image.tabulate {
        width = w, height = h, layout = Image.Rgb8,
        colorSpace = Image.SRgb, alpha = Image.Opaque
      } (fn (x, y) =>
        let
          val nx = Real.fromInt x / Real.fromInt (w - 1)
          val ny = Real.fromInt y / Real.fromInt (h - 1)
          val wave = 0.5 + 0.35 * Math.sin (6.283185 * (nx * 2.0 + ny))
          val ring = 0.5 + 0.4 * Math.cos (12.0 * Math.sqrt ((nx - 0.5) * (nx - 0.5) + (ny - 0.5) * (ny - 0.5)))
          val grad = 0.7 * nx + 0.3 * (1.0 - ny)
        in
          (clamp01 wave, clamp01 ring, clamp01 grad, 1.0)
        end)

      val tOrig = TensorBridge.fromImageF64 TensorBridge.Hwc img
      val () = need (Tensor.shape tOrig = [h, w, 3], "expected [48, 64, 3]")

      val ranks = [4, 12, 24]
      val normOrig = Tensor.item (Tensor.norm {kind = Tensor.NormFrobenius, axes = NONE, keepdims = false} tOrig)

      val singularRef : Tensor.f64 option ref = ref NONE
      fun compressAtRank k =
        let
          val chRecs = List.tabulate (3, fn c =>
            let
              val chMat = Tensor.slice (tOrig, [Tensor.All, Tensor.All, Tensor.Idx c])
              val (approx, sVals) = rankKApprox (chMat, k)
              val () = if c = 0 andalso not (Option.isSome (!singularRef)) then singularRef := SOME sVals else ()
            in
              approx
            end)
          val tRec = Tensor.stack {axis = 2} chRecs
          val diff = Tensor.sub (tOrig, tRec)
          val froErr = Tensor.item (Tensor.norm {kind = Tensor.NormFrobenius, axes = NONE, keepdims = false} diff)
          val relErr = froErr / normOrig
          val mse = (froErr * froErr) / Real.fromInt (Tensor.size tOrig)
          val psnr = if mse <= 1.0e~15 then 99.0 else 10.0 * Math.log10 (1.0 / mse)
        in
          print ("  rank k=" ^ Int.toString k ^ ": relErr=" ^ fmt2 (relErr * 100.0)
                 ^ "%, PSNR=" ^ fmt2 psnr ^ " dB\n");
          (k, tRec, relErr, psnr)
        end

      val () = print "=== Image SVD Low-Rank Compression ===\n"
      val results = List.map compressAtRank ranks
      val (_, _, e4, p4) = List.nth (results, 0)
      val (_, _, e12, p12) = List.nth (results, 1)
      val (_, _, e24, p24) = List.nth (results, 2)
      val () = need (e24 < e12 andalso e12 < e4, "relative error must decrease with rank")
      val () = need (p24 > p12 andalso p12 > p4, "PSNR must increase with rank")

      val sVals = valOf (!singularRef)
      val pts = Vector.tabulate (Tensor.size sVals, fn i =>
        (Real.fromInt (i + 1), Real.max (1.0e~8, Tensor.get (sVals, [i]))))
      val fig = Plot.single (Plot.withSizePt (420.0, 260.0)
        (Plot.withTitle "Red-channel singular value spectrum"
          (Plot.withXLabel "Component index k"
            (Plot.withYLabel "Singular value"
              (Plot.plot2d [Plot.withLineWidth 2.0 (Plot.line pts)])))))
      val book = FontBook.default ()
      val scene = Plot.toDraw book fig
      val svgDoc = SvgDraw.fromDraw scene
      val svgStr = Svg.toString svgDoc
      val () = need (String.isSubstring "<svg" svgStr, "SVG spectrum generated")

      fun writeArtifacts dir =
        let
          val () = writeBytes (OS.Path.concat (dir, "original.png"), Png.encode img)
          val () = List.app (fn (k, tRec, _, _) =>
            let val recImg = toU8Image tRec
            in writeBytes (OS.Path.concat (dir, "rank_" ^ Int.toString k ^ ".png"), Png.encode recImg) end) results
          val () = writeText (OS.Path.concat (dir, "singular_spectrum.svg"), svgStr)
        in
          print ("  wrote PNGs and singular_spectrum.svg to " ^ dir ^ "\n")
        end

      val () =
        case outOpt of
          NONE => withTempDir writeArtifacts
        | SOME d => (ensureDir d; writeArtifacts d)
    in
      print "svd_pca_compression OK!\n"
    end

  val () =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: svd_pca_compression [--out DIR] [-h|--help]\n"
    | Run outOpt => runExample outOpt
end
