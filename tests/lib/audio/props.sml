(* libraries: test/unit test/property rational audio *)
(* QuickCheck property tests for lib/audio (docs/plans/lib/audio.md, M9). *)
structure AudioPropsTests =
struct
  val cfg = {
    tests = 30, maxSize = 20, maxDiscards = 100, maxShrinks = 10,
    seed = SOME (0w20261217 : Word64.word), exhaustiveBelow = 0, smallScope = 10
  }

  val arbFrames = Arb.intRange (2, 128)
  val arbCh = Arb.intRange (1, 6)

  fun propRepackAndReverseInvolution () =
    Expect.that ("repack Planar/Interleaved and reverse are exact byte involutions",
      Check.passed (Check.check cfg "audio-involution" (Prop.forAll (Arb.pair (arbFrames, arbCh)) (fn (fr, ch) =>
        let
          val lay = if ch = 1 then Audio.Mono else if ch = 2 then Audio.Stereo else Audio.Discrete ch
          val a = Audio.tabulate {frames = fr, sampleRate = 48000, format = Audio.S16, layout = lay, packing = Audio.Interleaved}
            (fn (i, c) => Real.fromInt ((i * 37 + c * 113) mod 100 - 50) / 100.0)
          val rtPack = Audio.repack Audio.Interleaved (Audio.repack Audio.Planar a)
          val rtRev = Audio.reverse (Audio.reverse a)
          val split = fr div 2
          val rtSplit = Audio.concat [Audio.sliceFrames (a, {start = 0, length = split}),
                                      Audio.sliceFrames (a, {start = split, length = fr - split})]
        in
          Prop.holds (
            Audio.toCompactBytes rtPack = Audio.toCompactBytes a
            andalso Audio.toCompactBytes rtRev = Audio.toCompactBytes a
            andalso Audio.toCompactBytes rtSplit = Audio.toCompactBytes a
          )
        end))))

  fun propS24RoundtripExact () =
    Expect.that ("S24 -> F64 -> S24 roundtrips bit-for-bit across arbitrary frames",
      Check.passed (Check.check cfg "audio-s24-rt" (Prop.forAll arbFrames (fn fr =>
        let
          val a = Audio.tabulate {frames = fr, sampleRate = 44100, format = Audio.S24, layout = Audio.Stereo, packing = Audio.Interleaved}
            (fn (i, c) => Math.sin (Real.fromInt (i + c * 7) * 0.13) * 0.9)
          val f64 = AudioConvert.convertFormat Audio.F64 a
          val back = AudioConvert.convertFormat Audio.S24 f64
        in Prop.holds (Audio.toCompactBytes a = Audio.toCompactBytes back) end))))

  val tests =
    Test.describe "audio/props"
      [Test.it "repack-and-reverse-involution" propRepackAndReverseInvolution,
       Test.it "s24-roundtrip-exact" propS24RoundtripExact]
end

structure AudioPropsMain = Main (struct val name = "audio/props" val tests = AudioPropsTests.tests end)
val () = AudioPropsMain.main ()
