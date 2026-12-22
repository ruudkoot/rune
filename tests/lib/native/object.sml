(* libraries: test/unit binary unicode digest x64 binfmt native *)
(* Unit tests of lib/native's NativeObject (docs/plans/performance/
   ir-and-optimization.md, M15): the object an image and its program make,
   read back by BinfmtElf -- its sections, the symbol the runtime reads and
   the description it points at, and the relocations of the code's slots
   and of the description's places -- and its refusals. Linked and run, it
   is the oracle exe's (tests/runner/oracles.sml). *)
structure NativeObjectTests =
struct
  structure E = BinfmtElf

  fun bytes l = Word8Vector.fromList (List.map Word8.fromInt l)
  val eqInt = Expect.equal (op =, Int.toString)
  val eqStr = Expect.equal (op =, fn s => s)
  fun int k = IntInf.toInt k

  (* code of 16 bytes, then two slots: a reference to the first at 3
     (its addend -4 added), to the second at 9 *)
  val image : NativeImage.image =
    {layoutKey = 7, programHash = 0, programSize = 0, nprog = 1,
     funcs = [{id = 0, start = 0, size = 16, regEntry = 0, frame = 1, need = 33, landings = []}],
     code = Word8Vector.tabulate (32, fn i => if i < 16 then 0wx90 else 0w0),
     helpers = [(16, "grow")], reals = [(24, 0)], flags = 0}
  val program = bytes [1, 2, 3, 4, 5]
  fun make () = NativeObject.object {image = image, slotBase = 16, slotRefs = [(3, 12), (9, 24)], program = program}
  fun elf () = E.parse BinfmtLimits.defaults (make ())
  fun section name = case E.findSection (name, elf ()) of SOME s => s | NONE => raise Fail ("no section " ^ name)
  fun u64 (v, at) = int (Binary.getU64LE (v, at))

  fun testSections () =
    (Expect.that ("a relocatable object", #elfType (#header (elf ())) = E.EtRel);
     eqInt (".text holds the code up to its slots", 16, fn () => int (#size (section ".text")));
     eqInt (".bss holds the slots", 16, fn () => int (#size (section ".bss")));
     Expect.that (".bss is no bits", #shType (section ".bss") = E.shtNobits);
     eqInt ("the JIT's region, 64 MB", 64 * 1024 * 1024, fn () => int (#size (section ".bss.rune.jit")));
     eqInt ("on its own pages", 4096, fn () => int (#addrAlign (section ".bss.rune.jit"))))

  fun testDescription () =
    let
      val ro = #data (section ".rodata")
      val sym = List.find (fn (s : E.symbol) => #name s = NativeObject.symbol) (#symbols (elf ()))
    in
      eqStr ("the symbol", "rune_program", fn () => NativeObject.symbol);
      Expect.that ("a global object at the start of .rodata, nine words",
                   case sym of SOME s => #bind s = E.StbGlobal andalso #symType s = E.SttObject andalso int (#value s) = 0
                                         andalso int (#size s) = 72
                             | NONE => false);
      eqInt ("the bytecode, 80 bytes on from its word", 80, fn () => u64 (ro, 0));
      Expect.that ("the bytecode there", Word8VectorSlice.vector (Word8VectorSlice.slice (ro, 80, SOME 5)) = program);
      eqInt ("its size", 5, fn () => u64 (ro, 40));
      eqInt ("the table, at 96, from its word at 8", 88, fn () => u64 (ro, 8));
      Expect.that ("the table: the image's file but its code",
                   let val file = NativeImage.encode image
                   in Word8VectorSlice.vector (Word8VectorSlice.slice (ro, 96, SOME (u64 (ro, 48))))
                      = Word8VectorSlice.vector (Word8VectorSlice.slice (file, 0, SOME (Word8Vector.length file - 32)))
                   end);
      eqInt ("the first slot's offset", 16, fn () => u64 (ro, 56));
      eqInt ("the region's size", 64 * 1024 * 1024, fn () => u64 (ro, 64))
    end

  fun testRelocations () =
    let
      val rs = #relocations (elf ())
      fun of' name = List.filter (fn (r : E.relocation) => #targetSectionIndex r = #index (section name)) rs
      fun symOf (r : E.relocation) = List.find (fn (s : E.symbol) => #index s = #symIndex r) (#symbols (elf ()))
      fun sectionOf r = case symOf r of
                          SOME s => (case List.find (fn (x : E.section) => #index x = #shndx s) (#sections (elf ())) of
                                       SOME x => #name x | NONE => "?")
                        | NONE => "?"
    in
      eqStr ("the code's references to its slots: PC32 to .bss, less the slots' base",
             "3 2 ~4 9 2 8", fn () => String.concatWith " " (List.map (fn r => Int.toString (int (#offset r)) ^ " "
                                                                              ^ Int.toString (#rawType r) ^ " "
                                                                              ^ Int.toString (int (#addend r))) (of' ".text")));
      Expect.that ("both to .bss", List.all (fn r => sectionOf r = ".bss") (of' ".text"));
      eqStr ("the description's places: PC64 to the code, the slots and the region",
             "16 24 .text 24 24 .bss 32 24 .bss.rune.jit",
             fn () => String.concatWith " " (List.map (fn r => Int.toString (int (#offset r)) ^ " " ^ Int.toString (#rawType r)
                                                              ^ " " ^ sectionOf r) (of' ".rodata")));
      Expect.that ("no addend in them", List.all (fn (r : E.relocation) => int (#addend r) = 0) (of' ".rodata"))
    end

  fun testRefusals () =
    let fun refused (what, f) = Expect.raises (what, fn Fail _ => true | _ => false, f)
    in
      refused ("slots past the code", fn () => NativeObject.object {image = image, slotBase = 33, slotRefs = [], program = program});
      refused ("a reference in the slots", fn () => NativeObject.object {image = image, slotBase = 16, slotRefs = [(14, 16)], program = program});
      refused ("a reference past the code", fn () => NativeObject.object {image = image, slotBase = 16, slotRefs = [(3, 40)], program = program})
    end

  val tests =
    Test.describe "native/object"
      [Test.it "sections" testSections, Test.it "description" testDescription, Test.it "relocations" testRelocations,
       Test.it "refusals" testRefusals]
end

structure NativeObjectMain = Main (struct val name = "native/object" val tests = NativeObjectTests.tests end)
val () = NativeObjectMain.main ()
