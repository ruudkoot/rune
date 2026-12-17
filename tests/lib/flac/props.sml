(* libraries: test/unit test/property audio flac *)
(* QuickCheck property tests for lib/flac (docs/plans/lib/flac.md, M7). *)
structure FlacPropsTests =
struct
  val cfg = {
    tests = 24, maxSize = 20, maxDiscards = 100, maxShrinks = 10,
    seed = SOME (0w20261219 : Word64.word), exhaustiveBelow = 0, smallScope = 10
  }

  val arbFrames = Arb.intRange (16, 600)
  val arbMode = Arb.intRange (0, 3)

  fun propBitExactLossless () =
    Expect.that ("FLAC encode -> strict decode + MD5 is bit-exact lossless across random sizes, formats, and containers",
      Check.passed (Check.check cfg "flac-lossless" (Prop.forAll (Arb.pair (arbFrames, arbMode)) (fn (fr, m) =>
        let
          val fmt = case m of 0 => Audio.S8 | 1 => Audio.S16 | 2 => Audio.S24 | _ => Audio.S32
          val cont = if m = 2 then Flac.OggFlac else Flac.NativeFlac
          val lay = if m mod 2 = 0 then Audio.Mono else Audio.Stereo
          val a = Audio.tabulate {frames = fr, sampleRate = 48000, format = fmt, layout = lay, packing = Audio.Interleaved}
            (fn (i, c) => 0.7 * Math.sin (Real.fromInt (i * 5 + c * 19) * 0.07))
          val flacB = Flac.encodeWith {container = cont, level = 5, blockSize = SOME 128, bitsPerSample = NONE, emitSeekTable = false, verify = false, metadata = Flac.defaultMetadata} a
          val rt = Flac.decodeWithLimits Flac.strictLimits flacB
        in Prop.holds (Audio.toCompactBytes rt = Audio.toCompactBytes a) end))))

  val tests = Test.describe "flac/props" [Test.it "bit-exact-lossless" propBitExactLossless]
end

structure FlacPropsMain = Main (struct val name = "flac/props" val tests = FlacPropsTests.tests end)
val () = FlacPropsMain.main ()
