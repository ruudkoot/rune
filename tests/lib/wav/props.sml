(* libraries: test/unit test/property audio wav *)
(* QuickCheck property tests for lib/wav (docs/plans/lib/audio.md, M9). *)
structure WavPropsTests =
struct
  val cfg = {
    tests = 30, maxSize = 20, maxDiscards = 100, maxShrinks = 10,
    seed = SOME (0w20261218 : Word64.word), exhaustiveBelow = 0, smallScope = 10
  }

  val arbFrames = Arb.intRange (1, 128)
  val arbFmtIdx = Arb.intRange (0, 5)

  fun fmtOf 0 = Audio.U8
    | fmtOf 1 = Audio.S16
    | fmtOf 2 = Audio.S24
    | fmtOf 3 = Audio.S32
    | fmtOf 4 = Audio.F32
    | fmtOf _ = Audio.F64

  fun propWavExactRoundtrip () =
    Expect.that ("WAV encode -> inspectHeader & decode roundtrips bit-for-bit across PCM/Float formats",
      Check.passed (Check.check cfg "wav-rt" (Prop.forAll (Arb.pair (arbFrames, arbFmtIdx)) (fn (fr, fi) =>
        let
          val fmt = fmtOf fi
          val a = Audio.tabulate {frames = fr, sampleRate = 44100, format = fmt, layout = Audio.Stereo, packing = Audio.Interleaved}
            (fn (i, c) => Math.sin (Real.fromInt (i * 3 + c) * 0.17) * 0.7)
          val bytes = Wav.encode a
          val hdr = Wav.inspectHeader bytes
          val rt = Wav.decodeWithLimits Wav.strictLimits bytes
        in
          Prop.holds (
            #frameCount hdr = IntInf.fromInt fr
            andalso #channels hdr = 2
            andalso #sampleRate hdr = 44100
            andalso Audio.toCompactBytes rt = Audio.toCompactBytes a
          )
        end))))

  val tests = Test.describe "wav/props" [Test.it "wav-exact-roundtrip" propWavExactRoundtrip]
end

structure WavPropsMain = Main (struct val name = "wav/props" val tests = WavPropsTests.tests end)
val () = WavPropsMain.main ()
