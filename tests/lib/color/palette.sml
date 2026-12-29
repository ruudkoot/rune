(* libraries: test/unit unicode *)
(* ColorPalette: perceptual mixing (Oklab, Oklch shortest-arc & achromatic,
   LinearRGB, sRGB), multi-stop ramps, sampling, and curated scientific palettes. *)
structure ColorPaletteTests =
struct
  val check = Expect.that

  fun near (eps : real) (a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun nearHue (eps : real) (a : real, b : real) : bool =
    let
      val d = Real.abs (a - b)
      val dWrap = Real.min (d, 360.0 - d)
    in
      Real.isFinite a andalso Real.isFinite b andalso dWrap <= eps
    end

  fun mixSpaces () =
    let
      val spaces = [
        ColorPalette.InterpOklab,
        ColorPalette.InterpOklch,
        ColorPalette.InterpLinearRgb,
        ColorPalette.InterpSrgb
      ]
      val red = Color.fromRgb8 (255, 0, 0)
      val blue = Color.fromRgb8 (0, 0, 255)
      val midSrgb = ColorPalette.mix ColorPalette.InterpSrgb 0.5 (Color.black, Color.white)
      val midLin = ColorPalette.mix ColorPalette.InterpLinearRgb 0.5 (Color.black, Color.white)
      val midOk = ColorPalette.mix ColorPalette.InterpOklab 0.5 (Color.black, Color.white)

      (* Shortest-arc hue across 0/360 in InterpOklch *)
      val h350 = Color.fromOklch {l = 0.65, c = 0.12, h = 350.0, a = 1.0}
      val h010 = Color.fromOklch {l = 0.65, c = 0.12, h = 10.0, a = 1.0}
      val arcFwd = Color.toOklch (ColorPalette.mix ColorPalette.InterpOklch 0.5 (h350, h010))
      val arcRev = Color.toOklch (ColorPalette.mix ColorPalette.InterpOklch 0.5 (h010, h350))

      (* Achromatic endpoint preserves chromatic hue in InterpOklch *)
      val redOklch = Color.toOklch red
      val whiteToRed = Color.toOklch (ColorPalette.mix ColorPalette.InterpOklch 0.5 (Color.white, red))
      val redToBlack = Color.toOklch (ColorPalette.mix ColorPalette.InterpOklch 0.5 (red, Color.black))
      val blackToWhite = Color.toOklch (ColorPalette.mix ColorPalette.InterpOklch 0.5 (Color.black, Color.white))

      (* Alpha interpolation *)
      val halfAlpha = ColorPalette.mix ColorPalette.InterpOklab 0.25 (Color.transparent, Color.white)
    in
      List.app (fn sp =>
        (check ("mix t=0 endpoint", Color.approxEqual 1e~6 (ColorPalette.mix sp 0.0 (red, blue), red));
         check ("mix t=1 endpoint", Color.approxEqual 1e~6 (ColorPalette.mix sp 1.0 (red, blue), blue));
         check ("mix t<0 clamps to c1", Color.approxEqual 1e~6 (ColorPalette.mix sp ~0.5 (red, blue), red));
         check ("mix t>1 clamps to c2", Color.approxEqual 1e~6 (ColorPalette.mix sp 2.0 (red, blue), blue))))
        spaces;
      check ("sRGB midpoint r=0.5", near 1e~6 (#r (Color.toSrgb midSrgb), 0.5));
      check ("LinearRGB midpoint has linear r=0.5 (sRGB ~0.7354)",
             near 1e~6 (#r (Color.toLinearRgb midLin), 0.5)
             andalso near 1e~3 (#r (Color.toSrgb midLin), 0.735357));
      check ("Oklab midpoint has L=0.5", near 1e~5 (#l (Color.toOklab midOk), 0.5));
      check ("Oklch shortest-arc 350->10 mid hue is 0 deg (not 180)",
             nearHue 1e~2 (#h arcFwd, 0.0) andalso near 1e~3 (#c arcFwd, 0.12));
      check ("Oklch shortest-arc 10->350 mid hue is 0 deg",
             nearHue 1e~2 (#h arcRev, 0.0) andalso near 1e~3 (#c arcRev, 0.12));
      check ("Oklch white->red inherits red hue",
             nearHue 1e~2 (#h whiteToRed, #h redOklch));
      check ("Oklch red->black inherits red hue",
             nearHue 1e~2 (#h redToBlack, #h redOklch));
      check ("Oklch black->white remains achromatic", #c blackToWhite < 1e~5);
      check ("alpha interpolates linearly", near 1e~6 (Color.alpha halfAlpha, 0.25))
    end

  fun rampAndSample () =
    let
      val red = Color.fromRgb8 (255, 0, 0)
      val stopsSorted = [(0.0, Color.black), (0.5, red), (1.0, Color.white)]
      val stopsUnsorted = [(1.0, Color.white), (0.0, Color.black), (0.5, red)]
      val hardStep = [(0.0, Color.black), (0.5, Color.black), (0.5, Color.white), (1.0, Color.white)]
      val s0 = ColorPalette.sample ColorPalette.InterpOklab stopsSorted 0
      val sNeg = ColorPalette.sample ColorPalette.InterpOklab stopsSorted ~2
      val s1 = ColorPalette.sample ColorPalette.InterpOklab stopsSorted 1
      val s2 = ColorPalette.sample ColorPalette.InterpOklab stopsSorted 2
      val s5 = ColorPalette.sample ColorPalette.InterpOklab stopsSorted 5
    in
      check ("empty stops returns black",
             Color.approxEqual 1e~9 (ColorPalette.ramp ColorPalette.InterpSrgb [] 0.5, Color.black));
      check ("singleton stop returns its color",
             Color.approxEqual 1e~9 (ColorPalette.ramp ColorPalette.InterpSrgb [(0.3, red)] 0.9, red));
      check ("unsorted stops match sorted stops",
             Color.approxEqual 1e~6
               (ColorPalette.ramp ColorPalette.InterpOklab stopsUnsorted 0.25,
                ColorPalette.ramp ColorPalette.InterpOklab stopsSorted 0.25)
             andalso Color.approxEqual 1e~6
               (ColorPalette.ramp ColorPalette.InterpOklab stopsUnsorted 0.75,
                ColorPalette.ramp ColorPalette.InterpOklab stopsSorted 0.75));
      check ("ramp clamps below and above domain",
             Color.approxEqual 1e~6 (ColorPalette.ramp ColorPalette.InterpSrgb stopsSorted ~1.0, Color.black)
             andalso Color.approxEqual 1e~6 (ColorPalette.ramp ColorPalette.InterpSrgb stopsSorted 5.0, Color.white));
      check ("ramp handles duplicate stop positions cleanly",
             Color.approxEqual 1e~6 (ColorPalette.ramp ColorPalette.InterpSrgb hardStep 0.25, Color.black)
             andalso Color.approxEqual 1e~6 (ColorPalette.ramp ColorPalette.InterpSrgb hardStep 0.75, Color.white));
      check ("sample n <= 0 is empty", null s0 andalso null sNeg);
      check ("sample n = 1 evaluates midpoint 0.5",
             List.length s1 = 1 andalso Color.approxEqual 1e~6 (hd s1, red));
      check ("sample n = 2 evaluates 0.0 and 1.0",
             List.length s2 = 2
             andalso Color.approxEqual 1e~6 (List.nth (s2, 0), Color.black)
             andalso Color.approxEqual 1e~6 (List.nth (s2, 1), Color.white));
      check ("sample n = 5 hits 0.0, 0.5, 1.0",
             List.length s5 = 5
             andalso Color.approxEqual 1e~6 (List.nth (s5, 0), Color.black)
             andalso Color.approxEqual 1e~6 (List.nth (s5, 2), red)
             andalso Color.approxEqual 1e~6 (List.nth (s5, 4), Color.white))
    end

  fun curatedPalettes () =
    let
      fun allDistinctHex xs =
        let
          fun go [] = true
            | go (h :: t) = not (List.exists (fn x => x = h) t) andalso go t
        in
          go (List.map Color.toHex xs)
        end
      val okabeHexes = List.tabulate (Vector.length ColorPalette.okabeIto,
                                      fn i => Color.toHex (Vector.sub (ColorPalette.okabeIto, i)))
      val tabHexes = List.tabulate (Vector.length ColorPalette.tableau10,
                                    fn i => Color.toHex (Vector.sub (ColorPalette.tableau10, i)))
      fun checkMonoStops stops =
        let
          fun go [] = true
            | go [_] = true
            | go ((t1, _) :: (rest as ((t2, _) :: _))) = t1 < t2 andalso go rest
        in
          List.length stops = 11
          andalso near 1e~9 (#1 (hd stops), 0.0)
          andalso near 1e~9 (#1 (List.last stops), 1.0)
          andalso go stops
        end
      fun checkSequentialLightness stops =
        let
          val ls = List.map (fn (_, c) => #l (Color.toOklab c)) stops
          fun nonDec [] = true
            | nonDec [_] = true
            | nonDec (a :: (rest as (b :: _))) = a < b andalso nonDec rest
        in
          nonDec ls
        end
      val cwMid = Color.toOklch (ColorPalette.ramp ColorPalette.InterpOklab ColorPalette.coolwarm 0.5)
      val virSample = ColorPalette.sample ColorPalette.InterpOklab ColorPalette.viridis 20
    in
      check ("okabeIto has 8 distinct canonical colors",
             okabeHexes = ["#e69f00", "#56b4e9", "#009e73", "#f0e442",
                           "#0072b2", "#d55e00", "#cc79a7", "#000000"]);
      check ("tableau10 has 10 distinct canonical colors",
             tabHexes = ["#4e79a7", "#f28e2b", "#e15759", "#76b7b2", "#59a14f",
                         "#edc948", "#b07aa1", "#ff9da7", "#9c755f", "#bab0ac"]);
      check ("okabeIto all distinct", allDistinctHex (Vector.foldr op:: [] ColorPalette.okabeIto));
      check ("tableau10 all distinct", allDistinctHex (Vector.foldr op:: [] ColorPalette.tableau10));
      check ("viridis 11 monotonic stops and increasing Oklab lightness",
             checkMonoStops ColorPalette.viridis andalso checkSequentialLightness ColorPalette.viridis);
      check ("cividis 11 monotonic stops and increasing Oklab lightness",
             checkMonoStops ColorPalette.cividis andalso checkSequentialLightness ColorPalette.cividis);
      check ("magma 11 monotonic stops and increasing Oklab lightness",
             checkMonoStops ColorPalette.magma andalso checkSequentialLightness ColorPalette.magma);
      check ("plasma 11 monotonic stops and increasing Oklab lightness",
             checkMonoStops ColorPalette.plasma andalso checkSequentialLightness ColorPalette.plasma);
      check ("coolwarm 11 monotonic stops with near-neutral midpoint",
             checkMonoStops ColorPalette.coolwarm andalso #c cwMid < 0.02);
      check ("sampling viridis 20 colors succeeds", List.length virSample = 20)
    end

  fun numericAndSampleEquiv () =
    let
      val nanVal = 0.0 / 0.0
      val posInf = 1.0 / 0.0
      val negInf = ~1.0 / 0.0
      val red = Color.fromRgb8 (255, 0, 0)
      val blue = Color.fromRgb8 (0, 0, 255)
      val stops = [(0.0, Color.black), (0.5, red), (1.0, Color.white)]
      val stopsWithNan = [(1.0, Color.white), (nanVal, red), (0.0, Color.black)]
      val hugeSpan = [(~1e308, Color.black), (1e308, Color.white)]
      val subDomain = [(0.2, red), (0.8, blue)]
      val hardStep = [(0.0, Color.black), (0.5, Color.black), (0.5, Color.white), (1.0, Color.white)]
      fun checkSampleMatchesRamp (sp, st, n) =
        let
          val sampled = ColorPalette.sample sp st n
          val denom = Real.fromInt (n - 1)
          fun go (_, []) = true
            | go (i, c :: rest) =
                Color.approxEqual 1e~9 (c, ColorPalette.ramp sp st (Real.fromInt i / denom))
                andalso go (i + 1, rest)
        in
          List.length sampled = n andalso go (0, sampled)
        end
    in
      check ("mix +inf returns c2, -inf and NaN return c1",
             Color.approxEqual 1e~9 (ColorPalette.mix ColorPalette.InterpSrgb posInf (Color.black, Color.white), Color.white)
             andalso Color.approxEqual 1e~9 (ColorPalette.mix ColorPalette.InterpSrgb negInf (Color.black, Color.white), Color.black)
             andalso Color.approxEqual 1e~9 (ColorPalette.mix ColorPalette.InterpSrgb nanVal (Color.black, Color.white), Color.black));
      check ("ramp +inf returns last stop, -inf and NaN return first stop",
             Color.approxEqual 1e~9 (ColorPalette.ramp ColorPalette.InterpSrgb stops posInf, Color.white)
             andalso Color.approxEqual 1e~9 (ColorPalette.ramp ColorPalette.InterpSrgb stops negInf, Color.black)
             andalso Color.approxEqual 1e~9 (ColorPalette.ramp ColorPalette.InterpSrgb stops nanVal, Color.black));
      check ("ramp ignores NaN-positioned stops without corrupting sort order",
             Color.approxEqual 1e~6
               (ColorPalette.ramp ColorPalette.InterpSrgb stopsWithNan 0.5,
                Color.fromSrgb {r = 0.5, g = 0.5, b = 0.5, a = 1.0}));
      check ("ramp handles huge finite stop span without overflow",
             Color.approxEqual 1e~6
               (ColorPalette.ramp ColorPalette.InterpSrgb hugeSpan 0.0,
                Color.fromSrgb {r = 0.5, g = 0.5, b = 0.5, a = 1.0}));
      check ("monotonic sample matches ramp on unsorted, subdomain, and hard-step stops",
             checkSampleMatchesRamp (ColorPalette.InterpOklab, [(1.0, Color.white), (0.0, Color.black), (0.5, red)], 11)
             andalso checkSampleMatchesRamp (ColorPalette.InterpSrgb, subDomain, 7)
             andalso checkSampleMatchesRamp (ColorPalette.InterpSrgb, hardStep, 9)
             andalso checkSampleMatchesRamp (ColorPalette.InterpOklch, ColorPalette.viridis, 25))
    end

  val tests =
    Test.describe "color/palette"
      [Test.it "mix-spaces" mixSpaces,
       Test.it "ramp-and-sample" rampAndSample,
       Test.it "curated-palettes" curatedPalettes,
       Test.it "numeric-and-sample-equiv" numericAndSampleEquiv]
end

structure ColorPaletteTestsMain =
  Main (struct val name = "color/palette" val tests = ColorPaletteTests.tests end)
val () = ColorPaletteTestsMain.main ()
