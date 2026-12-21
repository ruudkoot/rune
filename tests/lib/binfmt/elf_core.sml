(* libraries: test/unit binary unicode digest binfmt *)
(* The part of BinfmtElf the native back end links, on every host
   (docs/plans/performance/ir-and-optimization.md, M12, R40-R42): relocatable
   objects by index, read back; the record encoders of a linker; the System V
   hash; values past a 31-bit int. *)
structure BinfmtElfCoreTests =
struct
  structure E = BinfmtElf
  fun I n = IntInf.fromInt n
  fun big s = valOf (IntInf.fromString s)
  fun bytes l = Word8Vector.fromList (List.map Word8.fromInt l)
  fun hex v = String.concatWith " " (List.map (fn w => StringCvt.padLeft #"0" 2 (Word8.toString w))
                                               (Word8Vector.foldr op:: [] v))
  val eqBytes = Expect.equal (op =, hex)
  val width = BinfmtArch.Bits64
  val order = Binary.LittleEndian

  (* an object: .text, .bss; a local, a global past 2^31, an undefined symbol; two relocations *)
  val high = big "18446744071562067968"   (* 0xFFFFFFFF80000000 *)
  val obj =
    E.encodeRelocatable
      {target = BinfmtArch.linuxX86_64,
       sections = [{name = ".text", shType = E.shtProgbits, flags = IntInf.+ (E.shfAlloc, E.shfExecInstr),
                    addrAlign = I 16, entSize = I 0, contents = E.Bytes (bytes [0xE8, 0, 0, 0, 0, 0xC3, 0x90, 0x90])},
                   {name = ".bss", shType = E.shtNobits, flags = IntInf.+ (E.shfAlloc, E.shfWrite),
                    addrAlign = I 8, entSize = I 0, contents = E.NoBits (I 16)}],
       symbols = [{name = "glob", bind = E.StbGlobal, symType = E.SttFunc, visibility = E.StvDefault,
                   place = E.InSection 0, value = I 0, size = I 6},
                  {name = "loc", bind = E.StbLocal, symType = E.SttObject, visibility = E.StvDefault,
                   place = E.InSection 1, value = I 8, size = I 8},
                  {name = "ext", bind = E.StbGlobal, symType = E.SttNotype, visibility = E.StvDefault,
                   place = E.Undefined, value = I 0, size = I 0},
                  {name = "far", bind = E.StbGlobal, symType = E.SttNotype, visibility = E.StvDefault,
                   place = E.Absolute, value = high, size = I 0}],
       relocations = [(0, [{offset = I 1, rawType = 4, target = E.ToSymbol 2, addend = I ~4},
                           {offset = I 6, rawType = 1, target = E.ToSection 1, addend = high}]),
                      (1, [])]}
  val parsed = E.parse BinfmtLimits.strict obj

  fun testSections () =
    Expect.eq (String.concatWith ",") ("the sections in order",
      ["", ".text", ".bss", ".rela.text", ".symtab", ".strtab", ".shstrtab"],
      fn () => List.map #name (#sections parsed))

  fun testSymbols () =
    (Expect.eq (String.concatWith ",") ("null, the section symbols, the local, then the others",
       ["", "", "", "loc", "glob", "ext", "far"], fn () => List.map #name (#symbols parsed));
     Expect.that ("the absolute symbol's value past 2^63 reads back",
       List.exists (fn s => #name s = "far" andalso #value s = high andalso #shndx s = E.shnAbs) (#symbols parsed));
     Expect.that ("the local's place", List.exists (fn s => #name s = "loc" andalso #shndx s = 2) (#symbols parsed)))

  fun testRelocations () =
    case #relocations parsed of
      [r1, r2] =>
        (Expect.that ("PLT32 to ext at 1, addend -4",
           #symName r1 = "ext" andalso #rawType r1 = 4 andalso #offset r1 = I 1 andalso #addend r1 = I ~4
           andalso #targetSectionIndex r1 = 1);
         Expect.that ("64 to .bss's section symbol, a 64-bit addend",
           #symIndex r2 = 2 andalso #rawType r2 = 1 andalso #addend r2 = IntInf.- (high, IntInf.pow (I 2, 64))
           orelse #symIndex r2 = 2 andalso #rawType r2 = 1 andalso #addend r2 = high))
    | rs => Expect.that ("two relocations, not " ^ Int.toString (length rs), false)

  fun testHash () =
    (Expect.that ("elfHash GLIBC_2.2.5", E.elfHash "GLIBC_2.2.5" = 0wx09691A75);
     Expect.that ("elfHash printf", E.elfHash "printf" = 0wx077905A6);
     Expect.that ("elfHash of nothing", E.elfHash "" = 0w0))

  fun testRecords () =
    (eqBytes ("a symbol", bytes [1, 0, 0, 0, 0x12, 0, 1, 0, 0, 0x10, 0x40, 0, 0, 0, 0, 0, 16, 0, 0, 0, 0, 0, 0, 0],
              fn () => E.encodeSymbol (width, order)
                         {nameOff = 1, bind = E.StbGlobal, symType = E.SttFunc, visibility = E.StvDefault, shndx = 1,
                          value = I 0x401000, size = I 16});
     eqBytes ("a rela", bytes [0, 0x10, 0, 0, 0, 0, 0, 0, 6, 0, 0, 0, 3, 0, 0, 0,
                               0xFC, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF],
              fn () => E.encodeRela (width, order) {offset = I 0x1000, symIndex = 3, rawType = 6, addend = I ~4});
     eqBytes ("a dynamic entry", bytes [1, 0, 0, 0, 0, 0, 0, 0, 0x2A, 0, 0, 0, 0, 0, 0, 0],
              fn () => E.encodeDynamicEntry (width, order) {tag = E.dtNeeded, value = I 42});
     eqBytes ("a hash table", bytes [1, 0, 0, 0, 2, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
              fn () => E.encodeHashTable order {nbucket = 1, names = Vector.fromList ["", "a"]});
     eqBytes ("version indices", bytes [0, 0, 1, 0, 2, 0], fn () => E.encodeVersionSymbols order (Vector.fromList [0, 1, 2]));
     eqBytes ("a version needed",
              bytes [1, 0, 1, 0, 1, 0, 0, 0, 16, 0, 0, 0, 0, 0, 0, 0,
                     0x75, 0x1A, 0x69, 0x09, 0, 0, 2, 0, 10, 0, 0, 0, 0, 0, 0, 0],
              fn () => E.encodeVersionNeeds order
                         [{fileOff = 1, versions = [{index = 2, flags = 0, nameOff = 10, hash = E.elfHash "GLIBC_2.2.5"}]}]))

  fun testProgramHeader () =
    eqBytes ("a PT_LOAD past 2^32",
             bytes [1, 0, 0, 0, 5, 0, 0, 0, 0, 0x10, 0, 0, 0, 0, 0, 0,
                    0, 0x10, 0, 0, 1, 0, 0, 0, 0, 0x10, 0, 0, 1, 0, 0, 0,
                    0, 2, 0, 0, 0, 0, 0, 0, 0, 2, 0, 0, 0, 0, 0, 0, 0, 0x10, 0, 0, 0, 0, 0, 0],
             fn () => E.encodeProgramHeader (width, order)
                        {pType = E.ptLoad, flags = Word32.orb (E.pfR, E.pfX), offset = I 0x1000,
                         vaddr = big "4294971392", paddr = big "4294971392", filesz = I 512, memsz = I 512,
                         align = I 0x1000})

  fun testHeader () =
    let
      val h = E.encodeHeader {width = width, endian = order, osAbi = 0, abiVersion = 0, elfType = E.EtExec,
                              arch = BinfmtArch.X86_64, machine = 62, entry = I 0x401000, phoff = I 64, shoff = I 0,
                              flags = 0w0, phnum = 0, shnum = 0, shstrndx = 0}
    in
      Expect.that ("a 64-byte ELF header", Word8Vector.length h = 64 andalso E.isElf h);
      Expect.that ("ET_EXEC for x86-64", Word8Vector.sub (h, 16) = 0w2 andalso Word8Vector.sub (h, 18) = 0w62)
    end

  val tests =
    Test.describe "binfmt/elf_core"
      [Test.it "sections" testSections, Test.it "symbols" testSymbols, Test.it "relocations" testRelocations,
       Test.it "hash" testHash, Test.it "records" testRecords, Test.it "program-header" testProgramHeader,
       Test.it "header" testHeader]
end

structure BinfmtElfCoreMain = Main (struct val name = "binfmt/elf_core" val tests = BinfmtElfCoreTests.tests end)
val () = BinfmtElfCoreMain.main ()
