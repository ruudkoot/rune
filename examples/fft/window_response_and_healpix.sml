(* Standalone Rune-only example:
   Compare `Hann`, `Kaiser`, `DolphChebyshev`, `FlatTop`, and `dpss` Slepian
   taper windows via `FftPlot.windowResponsePlot` + `FftPretty` metrics table,
   alongside a `lib/astro` `Healpix` spherical harmonic transform (`synfast`,
   `map2alm`, `alm2map`, `alm2cl`, `anafast`) powered by `lib/fft`.
   Supports optional --out DIR (or --out=DIR) and -h/--help. *)
structure WindowResponseAndHealpixExample =
struct
  structure T = Tensor

  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("window_response_and_healpix failed: " ^ msg)

  fun fmtFix (n : int, x : real) : string =
    String.map (fn #"~" => #"-" | c => c) (Real.fmt (StringCvt.FIX (SOME n)) x)

  fun fmtSci (x : real) : string =
    String.map (fn #"~" => #"-" | c => c) (Real.fmt (StringCvt.SCI (SOME 3)) x)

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
            if String.size parent > 0 andalso parent <> dir
               andalso parent <> "." andalso parent <> "/" then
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
                    (OS.FileSys.remove (OS.Path.concat (base, nm))
                     handle OS.SysErr _ => ())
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

  fun runInDir (dir : string) : unit =
    let
      val winLen = 64
      val sym = SpectralWindow.Symmetric

      (* 1. Generate 5 classic & Slepian windows *)
      val wHann = SpectralWindow.window (SpectralWindow.Hann, winLen, sym)
      val wKaiser = SpectralWindow.window (SpectralWindow.Kaiser 8.6, winLen, sym)
      val wCheb = SpectralWindow.window (SpectralWindow.DolphChebyshev 80.0, winLen, sym)
      val wFlat = SpectralWindow.window (SpectralWindow.FlatTop, winLen, sym)
      val dpssRes = SpectralWindow.dpss {n = winLen, nw = 3.5, kmax = 1, sym = sym}
      val wDpss0 = T.slice (#tapers dpssRes, [T.Idx 0])
      val dpssRatio = T.get (#ratios dpssRes, [0])
      val () = need (dpssRatio > 0.999, "DPSS concentration ratio unexpectedly low")

      (* Check ENBW ordering: FlatTop > Kaiser/Cheb > Hann *)
      val enbwHann = SpectralWindow.enbw wHann
      val enbwFlat = SpectralWindow.enbw wFlat
      val slFlat = SpectralWindow.scallopingLoss wFlat
      val () = need (enbwFlat > enbwHann andalso slFlat < 0.05,
                     "FlatTop ENBW/scalloping check failed")

      val namedWindows = [
        ("Hann", wHann),
        ("Kaiser(8.6)", wKaiser),
        ("Chebyshev(80dB)", wCheb),
        ("FlatTop", wFlat),
        ("DPSS(NW=3.5)", wDpss0)
      ]

      val metricsList =
        List.map (fn (nm, w) =>
          FftPretty.windowMetricsFromTensor {name = nm, window = w, noverlap = SOME (winLen div 2)}
        ) namedWindows
      val tableText = FftPretty.formatWindowComparison metricsList
      val () = need (String.isSubstring "FlatTop" tableText andalso String.isSubstring "DPSS" tableText,
                     "FftPretty window comparison table missing rows")

      (* 2. Plot time envelope & dB frequency response via FftPlot.windowResponsePlot *)
      val plotOpts : FftPlot.plot_opts = {
        title = SOME "Window Envelopes & Spectral Sidelobe Responses (N=64)",
        xLabel = SOME "Normalized frequency (cycles/sample)",
        yLabel = SOME "Magnitude (dB)",
        widthPt = 640.0,
        heightPt = 280.0,
        theme = FftPlotTheme.publication
      }
      val fig = FftPlot.windowResponsePlot plotOpts {
        windows = namedWindows,
        nfft = SOME 1024,
        floorDb = ~110.0
      }
      val book = FontBook.default ()
      val svgStr = Svg.toString (SvgDraw.fromDraw (Plot.toDraw book fig))
      val pngBytes = Png.encode (Plot.toImage (book, {dpi = 72.0, supersample = 1}) fig)
      val hdr = Png.inspectHeader pngBytes
      val () = need (String.isSubstring "<svg" svgStr andalso String.size svgStr > 500, "invalid SVG")
      val () = need (#width hdr > 100 andalso #height hdr > 100 andalso Word8Vector.length pngBytes > 100,
                     "invalid PNG")

      val () = writeText (OS.Path.concat (dir, "window_response.svg"), svgStr)
      val () = writeBytes (OS.Path.concat (dir, "window_response.png"), pngBytes)

      (* 3. HEALPix SHT round-trip powered by lib/fft (FftPlan) *)
      val nside : Int64.int = 16
      val lmax = 32
      val clIn = Vector.tabulate (lmax + 1, fn l =>
        if l < 2 then 0.0
        else
          let val fl = Real.fromInt l
          in 2000.0 / (fl * (fl + 1.0)) end)
      val (skyMap, _) = Healpix.synfast {
        nside = nside,
        cl = clIn,
        fwhmRadOpt = NONE
      } (Random.fromSeed 0w20261222)
      val alm0 = Healpix.map2alm {nside = nside, lmax = lmax, iter = 3} skyMap
      val cl0 = Healpix.alm2cl alm0
      val clAna = Healpix.anafast {nside = nside, lmax = lmax, iter = 3} skyMap
      val skySynth = Healpix.alm2map {nside = nside} alm0
      val alm1 = Healpix.map2alm {nside = nside, lmax = lmax, iter = 3} skySynth
      val cl1 = Healpix.alm2cl alm1

      val clDiff = Real.abs (Vector.sub (cl0, 12) - Vector.sub (clAna, 12))
      val shtRelDiff = Real.abs (Vector.sub (cl1, 12) - Vector.sub (cl0, 12))
                       / Real.max (1.0e~12, Vector.sub (cl0, 12))
      val () = need (clDiff < 1.0e~10, "alm2cl vs anafast mismatch: " ^ fmtSci clDiff)
      val () = need (shtRelDiff < 5.0e~2, "HEALPix SHT round-trip mismatch: " ^ fmtSci shtRelDiff)
    in
      print (tableText ^ "\n");
      print ("window_response_and_healpix PASS: hannENBW=" ^ fmtFix (3, enbwHann)
             ^ " flatENBW=" ^ fmtFix (3, enbwFlat)
             ^ " dpssRatio=" ^ fmtFix (6, dpssRatio)
             ^ " healpixCl12=" ^ fmtFix (4, Vector.sub (cl0, 12))
             ^ " shtRelErr=" ^ fmtSci shtRelDiff
             ^ " svg=" ^ Int.toString (String.size svgStr) ^ "B"
             ^ " png=" ^ Int.toString (Word8Vector.length pngBytes) ^ "B\n")
    end

  fun main () : unit =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: window_response_and_healpix [--out DIR] [-h|--help]\n"
    | Run NONE => withTempDir runInDir
    | Run (SOME d) => (ensureDir d; runInDir d)
end

val () = WindowResponseAndHealpixExample.main ()
