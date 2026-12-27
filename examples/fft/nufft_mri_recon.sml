(* Standalone Rune-only example:
   Simulate radial k-space MRI acquisition via `Nufft.nufft2d2` (Type 2) on a
   32x32 synthetic brain-like phantom and perform adjoint density-compensated
   reconstruction via `Nufft.nufft2d1` (Type 1), verifying accuracy against
   direct 2-D NUDFT and rendering the k-space / reconstructed spectrum via
   `FftPlot.spectrum2dPlot`.
   Supports optional --out DIR (or --out=DIR) and -h/--help. *)
structure NufftMriReconExample =
struct
  structure T = Tensor
  structure D = TensorDtype
  structure C = Complex

  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("nufft_mri_recon failed: " ^ msg)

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

  (* Direct 2-D NUDFT verification on selected points/modes *)
  fun directType2At (sgn : real, kx : real, ky : real, img : T.c128, nx : int, ny : int) : C.t =
    let
      val hx = ~(nx div 2)
      val hy = ~(ny div 2)
      fun loopX (ix, acc) =
        if ix >= nx then acc
        else
          let
            val mx = Real.fromInt (hx + ix)
            fun loopY (iy, a) =
              if iy >= ny then a
              else
                let
                  val my = Real.fromInt (hy + iy)
                  val ph = sgn * (mx * kx + my * ky)
                  val e = C.rect (Math.cos ph, Math.sin ph)
                in
                  loopY (iy + 1, C.add (a, C.mul (T.get (img, [ix, iy]), e)))
                end
          in
            loopX (ix + 1, loopY (0, acc))
          end
    in
      loopX (0, C.zero)
    end

  fun directType1At (sgn : real, mx : int, my : int,
                     kxs : RealVector.vector, kys : RealVector.vector,
                     cs : C.t vector) : C.t =
    let
      val m = RealVector.length kxs
      val rmx = Real.fromInt mx
      val rmy = Real.fromInt my
      fun lp (j, acc) =
        if j >= m then acc
        else
          let
            val ph = sgn * (rmx * RealVector.sub (kxs, j) + rmy * RealVector.sub (kys, j))
            val e = C.rect (Math.cos ph, Math.sin ph)
          in
            lp (j + 1, C.add (acc, C.mul (Vector.sub (cs, j), e)))
          end
    in
      lp (0, C.zero)
    end

  fun runInDir (dir : string) : unit =
    let
      val nx = 32
      val ny = 32

      (* 1. Synthetic 32x32 phantom image *)
      val phantom = T.tabulate D.c128 ([nx, ny], fn [ix, iy] =>
        let
          val x = (Real.fromInt ix - 15.5) / 14.0
          val y = (Real.fromInt iy - 15.5) / 14.0
          val skull = if (x / 0.85) * (x / 0.85) + (y / 0.95) * (y / 0.95) <= 1.0 then 0.8 else 0.0
          val hole = if ((x - 0.25) / 0.22) * ((x - 0.25) / 0.22) + (y / 0.35) * (y / 0.35) <= 1.0 then ~0.45 else 0.0
          val lesion = if (x + 0.30) * (x + 0.30) + (y + 0.25) * (y + 0.25) <= 0.04 then 0.65 else 0.0
          val v = Real.max (0.0, skull + hole + lesion)
        in
          C.rect (v, 0.0)
        end
        | _ => C.zero)

      (* 2. Radial k-space spoke trajectory in [-pi, pi)^2 *)
      val nSpokes = 48
      val nPerSpoke = 40
      val totalPts = nSpokes * nPerSpoke
      val kxArr = RealArray.array (totalPts, 0.0)
      val kyArr = RealArray.array (totalPts, 0.0)
      val dcfArr = RealArray.array (totalPts, 0.0)

      val dTheta = Math.pi / Real.fromInt nSpokes
      val dr = (2.0 * Math.pi * 0.92) / Real.fromInt (nPerSpoke - 1)
      val totalDcfR = ref 0.0
      val () =
        let
          fun loopS s =
            if s >= nSpokes then ()
            else
              let
                val th = Real.fromInt s * dTheta
                val ct = Math.cos th
                val st = Math.sin th
                fun loopR p =
                  if p >= nPerSpoke then ()
                  else
                    let
                      val idx = s * nPerSpoke + p
                      val r = ~Math.pi * 0.92 + Real.fromInt p * dr
                      (* Ramp density compensation weight ~ |r| + small DC floor *)
                      val w = Real.abs r + 0.15 * dr
                    in
                      RealArray.update (kxArr, idx, r * ct);
                      RealArray.update (kyArr, idx, r * st);
                      RealArray.update (dcfArr, idx, w);
                      totalDcfR := !totalDcfR + w;
                      loopR (p + 1)
                    end
              in
                loopR 0;
                loopS (s + 1)
              end
        in
          loopS 0
        end

      val kxVec = RealArray.vector kxArr
      val kyVec = RealArray.vector kyArr
      val kxT = T.fromRealVector ([totalPts], kxVec)
      val kyT = T.fromRealVector ([totalPts], kyVec)
      val invTotalDcf = 1.0 / !totalDcfR
      val dcfT = T.fromRealVector ([totalPts],
        RealVector.tabulate (totalPts, fn j => RealArray.sub (dcfArr, j) * invTotalDcf))

      (* 3. Forward radial k-space sampling via Nufft.nufft2d2 (Type 2, NegI) *)
      val cfgFwd = {tol = 1.0e~9, sign = Nufft.NegI, upsampFac = 2.0, limits = FftError.defaultLimits}
      val kspace = Nufft.nufft2d2 cfgFwd {x = kxT, y = kyT, f = phantom}
      val () = need (T.shape kspace = [totalPts], "nufft2d2 shape mismatch")

      (* Check accuracy against direct Type-2 NUDFT on 16 strided samples *)
      val maxT2Err =
        List.foldl (fn (idx, acc) =>
          let
            val got = T.get (kspace, [idx])
            val refV = directType2At (~1.0, RealVector.sub (kxVec, idx), RealVector.sub (kyVec, idx),
                                      phantom, nx, ny)
            val err = C.abs (C.sub (got, refV))
          in
            Real.max (acc, err)
          end) 0.0 (List.tabulate (16, fn i => i * (totalPts div 16)))
      val () = need (maxT2Err < 1.0e~6, "nufft2d2 mismatch vs direct NUDFT: " ^ fmtSci maxT2Err)

      (* 4. Density-compensated adjoint reconstruction via Nufft.nufft2d1 (Type 1, PosI) *)
      val weightedK = T.mul (kspace, T.cast D.c128 dcfT)
      val cfgAdj = {tol = 1.0e~9, sign = Nufft.PosI, upsampFac = 2.0, limits = FftError.defaultLimits}
      val recon = Nufft.nufft2d1 cfgAdj {x = kxT, y = kyT, c = weightedK, nx = nx, ny = ny}
      val () = need (T.shape recon = [nx, ny], "nufft2d1 shape mismatch")

      (* Check Type-1 accuracy against direct Type-1 NUDFT at 4 modes *)
      val weightedVec = T.toVector weightedK
      val checkModes = [(0, 0), (1, ~2), (~3, 2), (4, 4)]
      val maxT1Err =
        List.foldl (fn ((mx, my), acc) =>
          let
            val ix = mx + (nx div 2)
            val iy = my + (ny div 2)
            val got = T.get (recon, [ix, iy])
            val refV = directType1At (1.0, mx, my, kxVec, kyVec, weightedVec)
            val err = C.abs (C.sub (got, refV))
          in
            Real.max (acc, err)
          end) 0.0 checkModes
      val () = need (maxT1Err < 1.0e~8, "nufft2d1 mismatch vs direct NUDFT: " ^ fmtSci maxT1Err)

      (* Verify correlation between phantom and real part of adjoint reconstruction *)
      val pRe = T.realPartC128 phantom
      val rRe = T.realPartC128 recon
      val pZero = T.sub (pRe, T.mean {axes = NONE, keepdims = false} pRe)
      val rZero = T.sub (rRe, T.mean {axes = NONE, keepdims = false} rRe)
      val corr =
        T.item (T.sum {axes = NONE, keepdims = false} (T.mul (pZero, rZero)))
        / (Math.sqrt (T.item (T.sum {axes = NONE, keepdims = false} (T.mul (pZero, pZero))))
           * Math.sqrt (T.item (T.sum {axes = NONE, keepdims = false} (T.mul (rZero, rZero)))))
      val () = need (Real.isFinite corr andalso corr > 0.85,
                     "low MRI reconstruction correlation: " ^ fmtFix (4, corr))

      (* 5. Plot reconstructed 2-D spectrum via FftPlot.spectrum2dPlot -> SVG & PNG *)
      val reconSpec = Fft.fft2 recon
      val plotOpts : FftPlot.plot_opts = {
        title = SOME "NUFFT Radial MRI Adjoint Reconstruction Spectrum",
        xLabel = SOME "k_x (bins)",
        yLabel = SOME "k_y (bins)",
        widthPt = 420.0,
        heightPt = 340.0,
        theme = FftPlotTheme.dark
      }
      val fig = FftPlot.spectrum2dPlot plotOpts {
        spectrum = reconSpec,
        shifted = false,
        logMagnitude = true,
        unitLabel = SOME "log10(1+|F|)"
      }
      val book = FontBook.default ()
      val svgStr = Svg.toString (SvgDraw.fromDraw (Plot.toDraw book fig))
      val pngBytes = Png.encode (Plot.toImage (book, {dpi = 72.0, supersample = 1}) fig)
      val () = need (String.isSubstring "<svg" svgStr andalso String.size svgStr > 500, "invalid SVG")
      val () = need (Word8Vector.length pngBytes > 100, "invalid PNG")

      val () = writeText (OS.Path.concat (dir, "nufft_mri.svg"), svgStr)
      val () = writeBytes (OS.Path.concat (dir, "nufft_mri.png"), pngBytes)
    in
      print ("nufft_mri_recon PASS: grid=" ^ Int.toString nx ^ "x" ^ Int.toString ny
             ^ " radialPts=" ^ Int.toString totalPts
             ^ " type2Err=" ^ fmtSci maxT2Err
             ^ " type1Err=" ^ fmtSci maxT1Err
             ^ " corr=" ^ fmtFix (4, corr)
             ^ " svg=" ^ Int.toString (String.size svgStr) ^ "B"
             ^ " png=" ^ Int.toString (Word8Vector.length pngBytes) ^ "B\n")
    end

  fun main () : unit =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: nufft_mri_recon [--out DIR] [-h|--help]\n"
    | Run NONE => withTempDir runInDir
    | Run (SOME d) => (ensureDir d; runInDir d)
end

val () = NufftMriReconExample.main ()
