(* libraries: test/unit unicode color *)
(* ICC: deterministic canonical v4.4 profile emitters (srgbProfile,
   linearSrgbProfile, displayP3Profile, adobeRgb1998Profile, sgrayProfile)
   -- round-trip stability, 4-byte alignment, MD5 Profile IDs, shared TRCs,
   and cicp metadata. *)
structure IccEmitTests =
struct
  val check = Expect.that

  fun u32 (v : Word8Vector.vector, off : int) : int =
    Word8.toInt (Word8Vector.sub (v, off)) * 16777216
    + Word8.toInt (Word8Vector.sub (v, off + 1)) * 65536
    + Word8.toInt (Word8Vector.sub (v, off + 2)) * 256
    + Word8.toInt (Word8Vector.sub (v, off + 3))

  fun checkCanonical (name : string, mk : unit -> Icc.profile,
                      expDesc : string, expSpace : Icc.color_space,
                      expCicp : Icc.cicp_info option) : unit =
    let
      val p1 = mk ()
      val p2 = mk ()
      val b1 = Icc.toBytes p1
      val b2 = Icc.toBytes p2
      val pRt = Icc.parse b1
      val ver = Icc.version pRt
      val validOk =
        case Icc.validate b1 of
          Icc.Valid _ => true
        | Icc.Invalid _ => false
      val id1 = Icc.profileId pRt
      val id2 = Icc.computedProfileId pRt
      val nonZeroId =
        Word8Vector.exists (fn b => b <> 0w0) id1
    in
      check (name ^ " deterministic across calls", b1 = b2);
      check (name ^ " round-trips byte-for-byte via parse/toBytes", Icc.toBytes pRt = b1);
      check (name ^ " passes validate", validOk);
      check (name ^ " length is 4-byte aligned and matches header",
             Word8Vector.length b1 mod 4 = 0
             andalso u32 (b1, 0) = Word8Vector.length b1);
      check (name ^ " version is 4.4.0",
             #major ver = 4 andalso #minor ver = 4 andalso #bugfix ver = 0);
      check (name ^ " deviceClass is Display", Icc.deviceClass pRt = Icc.Display);
      check (name ^ " dataSpace matches expected", Icc.dataSpace pRt = expSpace);
      check (name ^ " pcs is Xyz", Icc.pcs pRt = Icc.Xyz);
      check (name ^ " description matches expected", Icc.description pRt = SOME expDesc);
      check (name ^ " cicp matches expected", Icc.cicp pRt = expCicp);
      check (name ^ " MD5 Profile ID is non-zero and matches computedProfileId",
             nonZeroId andalso id1 = id2);
      check (name ^ " carries chad chromatic adaptation matrix",
             Option.isSome (Icc.chromaticAdaptation pRt))
    end

  fun allCanonicalProfiles () =
    (
      checkCanonical ("srgb", Icc.srgbProfile, "sRGB IEC61966-2-1", Icc.Rgb,
                      SOME {primaries = 1, transfer = 13, matrix = 0, fullRange = true});
      checkCanonical ("linearSrgb", Icc.linearSrgbProfile, "Linear sRGB", Icc.Rgb,
                      SOME {primaries = 1, transfer = 8, matrix = 0, fullRange = true});
      checkCanonical ("displayP3", Icc.displayP3Profile, "Display P3", Icc.Rgb,
                      SOME {primaries = 12, transfer = 13, matrix = 0, fullRange = true});
      checkCanonical ("adobeRgb1998", Icc.adobeRgb1998Profile, "Adobe RGB (1998)", Icc.Rgb,
                      NONE);
      checkCanonical ("sgray", Icc.sgrayProfile, "sGray", Icc.Gray, NONE)
    )

  fun sharedTrcDeduplication () =
    let
      val bytes = Icc.toBytes (Icc.srgbProfile ())
      val nTags = u32 (bytes, 128)
      fun findEntry target =
        let
          fun go i =
            if i >= nTags then NONE
            else
              let
                val pos = 132 + 12 * i
                val s = CharVector.tabulate (4, fn k =>
                  Char.chr (Word8.toInt (Word8Vector.sub (bytes, pos + k))))
              in
                if s = target then SOME (u32 (bytes, pos + 4), u32 (bytes, pos + 8))
                else go (i + 1)
              end
        in
          go 0
        end
      val rE = findEntry "rTRC"
      val gE = findEntry "gTRC"
      val bE = findEntry "bTRC"
    in
      check ("rTRC/gTRC/bTRC share identical (offset, size) pair",
             Option.isSome rE andalso rE = gE andalso gE = bE);
      check ("sRGB v4.4 profile is compact (< 700 bytes)",
             Word8Vector.length bytes < 700)
    end

  val tests =
    Test.describe "icc/emit"
      [Test.it "all-canonical-profiles" allCanonicalProfiles,
       Test.it "shared-trc-deduplication" sharedTrcDeduplication]
end

structure IccEmitTestsMain =
  Main (struct val name = "icc/emit" val tests = IccEmitTests.tests end)
val () = IccEmitTestsMain.main ()
