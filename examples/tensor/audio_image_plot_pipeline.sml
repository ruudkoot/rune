(* Standalone Rune-only example: End-to-end signal/image/plot pipeline.
   Synthesizes a stereo Audio.t signal, bridges it to Tensor.f64, extracts
   overlapping sliding frames via Tensor.unfold, computes frame RMS energies
   via Einsum, cross-checks covariance eigen-decomposition via Lapack.eigh/eigvalsh,
   and renders a multi-panel Plot figure to PNG and SVG.
   Supports --out DIR (or --out=DIR) and -h/--help. *)
structure AudioImagePlotPipelineExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("audio_image_plot_pipeline failed: " ^ msg)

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
        | loop ("--out" :: dir :: rest, _) = loop (rest, SOME dir)
        | loop (arg :: rest, outOpt) =
            if String.isPrefix "--out=" arg then loop (rest, SOME (String.extract (arg, 6, NONE)))
            else raise Fail ("unknown argument: " ^ arg)
    in
      loop (args, NONE)
    end

  fun runInDir (dir : string) : unit =
    let
      val sr = 8000
      val nSamples = 512
      val aud = Audio.tabulate {
        frames = nSamples, sampleRate = sr, format = Audio.F64,
        layout = Audio.Stereo, packing = Audio.Planar
      } (fn (f, c) =>
        let
          val t = Real.fromInt f / Real.fromInt sr
          val s0 = 0.6 * Math.sin (2.0 * 3.141592653589793 * 220.0 * t)
          val s1 = 0.3 * Math.cos (2.0 * 3.141592653589793 * 440.0 * t)
        in
          if c = 0 then s0 + 0.5 * s1 else 0.4 * s0 - s1
        end)

      (* 1. Bridge Audio.t -> Tensor.f64 ([2, 512] Planar) *)
      val sigT = TensorAudio.fromAudioF64 aud
      val () = need (Tensor.shape sigT = [2, nSamples], "planar audio tensor shape [2, 512]")

      (* 2. Overlapping sliding windows via O(1) Tensor.unfold + Einsum energy *)
      val ch0 = Tensor.slice (sigT, [Tensor.Idx 0, Tensor.All])
      val windows = Tensor.unfold {axis = 0, size = 64, step = 32} ch0
      val () = need (Tensor.rank windows = 2 andalso Tensor.dim (windows, 1) = 64, "unfolded window shape")
      val nWin = Tensor.dim (windows, 0)
      val energy = Einsum.einsum ("wk,wk->w", [windows, windows])
      val rms = Tensor.sqrt (Tensor.map TensorDtype.f64 (fn e => e / 64.0) energy)
      val () = need (Tensor.shape rms = [nWin], "RMS shape")

      (* 3. Covariance matrix + Lapack.eigh / eigvalsh / spectral reconstruction *)
      val cov = Tensor.map TensorDtype.f64 (fn x => x / Real.fromInt nSamples)
        (Einsum.einsum ("cf,df->cd", [sigT, sigT]))
      val {values = eigT, vectors = eigV} = Lapack.eigh {uplo = Lapack.Upper} cov
      val eigL = Lapack.eigvalsh {uplo = Lapack.Lower} cov
      val () = need (Tensor.allClose {rtol = 1e~11, atol = 1e~11, equalNan = false} (eigT, eigL),
                     "Lapack.eigh agrees with Lapack.eigvalsh")
      val () = need (Tensor.allClose {rtol = 1e~11, atol = 1e~11, equalNan = false}
                       (Blas.matmul (cov, eigV),
                        Tensor.mul (eigV, Tensor.reshape (eigT, [1, 2]))),
                     "covariance eigendecomposition cov @ V = V @ diag(lambda)")

      (* 4. Plot waveform & window RMS energy to PNG and SVG *)
      val wavePts = Vector.tabulate (128, fn i =>
        (Real.fromInt i / Real.fromInt sr * 1000.0, Tensor.get (ch0, [i])))
      val rmsPts = Vector.tabulate (nWin, fn i =>
        (Real.fromInt (i * 32) / Real.fromInt sr * 1000.0, Tensor.get (rms, [i])))
      val p1 = Plot.withSizePt (420.0, 180.0)
        (Plot.withTitle "Channel 0 waveform (first 16 ms)"
          (Plot.withXLabel "Time (ms)" (Plot.withYLabel "Amplitude"
            (Plot.plot2d [Plot.line wavePts]))))
      val p2 = Plot.withSizePt (420.0, 180.0)
        (Plot.withTitle "Sliding-window RMS energy"
          (Plot.withXLabel "Window start (ms)" (Plot.withYLabel "RMS"
            (Plot.plot2d [Plot.line rmsPts]))))
      val fig = Plot.col 10.0 [Plot.single p1, Plot.single p2]
      val book = FontBook.default ()
      val imgOut = Plot.toImage (book, {dpi = 96.0, supersample = 1}) fig
      val svgDoc = SvgDraw.fromDraw (Plot.toDraw book fig)
      val () = writeBytes (OS.Path.concat (dir, "audio_pipeline.png"), Png.encode imgOut)
      val () = writeText (OS.Path.concat (dir, "audio_pipeline.svg"), Svg.toString svgDoc)
    in
      print ("  wrote audio_pipeline.{png,svg} to " ^ dir ^ "\n")
    end

  val () =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: audio_image_plot_pipeline [--out DIR] [-h|--help]\n"
    | Run NONE => (withTempDir runInDir; print "audio_image_plot_pipeline OK!\n")
    | Run (SOME d) => (ensureDir d; runInDir d; print "audio_image_plot_pipeline OK!\n")
end
