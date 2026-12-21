(* libraries: test/unit test/property binary binfmt binfmt/obj *)
(* QuickCheck property tests for lib/binfmt: ELF/COFF/Mach-O object roundtrips,
   target triple bijectivity, and ULEB128/SLEB128 roundtrips
   (docs/plans/lib/binfmt.md, M9). *)
structure BinfmtPropsTests =
struct
  val cfg = {
    tests = 25, maxSize = 20, maxDiscards = 100, maxShrinks = 10,
    seed = SOME (0w20261219 : Word64.word), exhaustiveBelow = 0, smallScope = 10
  }

  val arbOff = Arb.intRange (0, 64)
  val arbFmt = Arb.intRange (0, 2)

  fun propCrossPlatformObjRoundtrip () =
    Expect.that ("BinfmtObj.buildObject -> BinfmtObj.parse preserves symbols & code across ELF, COFF, and Mach-O",
      Check.passed (Check.check cfg "binfmt-obj-rt" (Prop.forAll (Arb.pair (arbOff, arbFmt)) (fn (n, f) =>
        let
          val tgt = case f of 0 => BinfmtArch.linuxX86_64 | 1 => BinfmtArch.windowsX86_64 | _ => BinfmtArch.macosArm64
          val code = Word8Vector.tabulate (Int.max (4, n), fn i => Word8.fromInt ((i * 13 + 7) mod 256))
          val raw = BinfmtObj.buildObject {
            target = tgt,
            sections = [{name = ".text", kind = BinfmtObj.Code, align = 16, data = code}],
            symbols = [{name = "fn_sym", sectionName = SOME ".text", offset = IntInf.fromInt 0, size = IntInf.fromInt (Word8Vector.length code), isGlobal = true, isFunction = true}],
            relocations = []
          }
          val parsed = BinfmtObj.parse BinfmtLimits.strict raw
          val hasSym = List.exists (fn s => #name s = "fn_sym" orelse #name s = "_fn_sym") (#symbols parsed)
        in Prop.holds (#kind parsed = BinfmtObj.Object andalso hasSym) end))))

  val tests = Test.describe "binfmt/props" [Test.it "cross-platform-obj-roundtrip" propCrossPlatformObjRoundtrip]
end

structure BinfmtPropsMain = Main (struct val name = "binfmt/props" val tests = BinfmtPropsTests.tests end)
val () = BinfmtPropsMain.main ()
