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

  fun testUntrustedAndBounds () =
    let
      fun raisesBinfmt (what, f) = Expect.raises (what, fn BinfmtError.Error _ => true | _ => false, f)
      (* 1. shoff = 0xFFFFFFFFFFFFFFFF with shnum = 5 must fail BinfmtError, not Overflow *)
      val hugeShoff =
        let val b = ByteBuf.new 64
        in
          ByteBuf.pushByte (b, 0wx7F); ByteBuf.pushString (b, "ELF");
          ByteBuf.pushByte (b, 0w2); ByteBuf.pushByte (b, 0w1); ByteBuf.pushByte (b, 0w1);
          ByteBuf.pushZeros (b, 9);
          ByteBuf.pushU16LE (b, 1); ByteBuf.pushU16LE (b, 62); ByteBuf.pushU32LE (b, 0w1);
          ByteBuf.pushU64LE (b, I 0); ByteBuf.pushU64LE (b, I 0);
          ByteBuf.pushU64LE (b, big "18446744073709551615");
          ByteBuf.pushU32LE (b, 0w0); ByteBuf.pushU16LE (b, 64);
          ByteBuf.pushU16LE (b, 0); ByteBuf.pushU16LE (b, 0);
          ByteBuf.pushU16LE (b, 64); ByteBuf.pushU16LE (b, 5); ByteBuf.pushU16LE (b, 0);
          ByteBuf.toVector b
        end
      (* 2. shnum = 0 with shoff near EOF (truncated shdr 0) must not crash with Subscript *)
      val truncSh0 =
        let val b = ByteBuf.new 80
        in
          ByteBuf.pushByte (b, 0wx7F); ByteBuf.pushString (b, "ELF");
          ByteBuf.pushByte (b, 0w2); ByteBuf.pushByte (b, 0w1); ByteBuf.pushByte (b, 0w1);
          ByteBuf.pushZeros (b, 9);
          ByteBuf.pushU16LE (b, 1); ByteBuf.pushU16LE (b, 62); ByteBuf.pushU32LE (b, 0w1);
          ByteBuf.pushU64LE (b, I 0); ByteBuf.pushU64LE (b, I 0); ByteBuf.pushU64LE (b, I 70);
          ByteBuf.pushU32LE (b, 0w0); ByteBuf.pushU16LE (b, 64);
          ByteBuf.pushU16LE (b, 0); ByteBuf.pushU16LE (b, 0);
          ByteBuf.pushU16LE (b, 64); ByteBuf.pushU16LE (b, 0); ByteBuf.pushU16LE (b, 0xFFFF);
          ByteBuf.pushZeros (b, 16);
          ByteBuf.toVector b
        end
      (* 3. phnum * phentsize 31-bit overflow *)
      val phOverflow =
        let val b = ByteBuf.new 64
        in
          ByteBuf.pushByte (b, 0wx7F); ByteBuf.pushString (b, "ELF");
          ByteBuf.pushByte (b, 0w2); ByteBuf.pushByte (b, 0w1); ByteBuf.pushByte (b, 0w1);
          ByteBuf.pushZeros (b, 9);
          ByteBuf.pushU16LE (b, 2); ByteBuf.pushU16LE (b, 62); ByteBuf.pushU32LE (b, 0w1);
          ByteBuf.pushU64LE (b, I 0); ByteBuf.pushU64LE (b, I 64); ByteBuf.pushU64LE (b, I 0);
          ByteBuf.pushU32LE (b, 0w0); ByteBuf.pushU16LE (b, 64);
          ByteBuf.pushU16LE (b, 65535); ByteBuf.pushU16LE (b, 4096);
          ByteBuf.pushU16LE (b, 0); ByteBuf.pushU16LE (b, 0); ByteBuf.pushU16LE (b, 0);
          ByteBuf.toVector b
        end
      (* 4. Section-aliasing bomb: 20 sections all pointing at [0, 8192) of an 8192-byte file *)
      val aliasBomb =
        let
          val nSecs = 20
          val totalSz = 8192
          val shoff = totalSz - nSecs * 64
          val b = ByteBuf.new totalSz
        in
          ByteBuf.pushBytes (b, E.encodeHeader {width = width, endian = order, osAbi = 0, abiVersion = 0, elfType = E.EtRel,
                                                arch = BinfmtArch.X86_64, machine = 62, entry = I 0, phoff = I 0,
                                                shoff = I shoff, flags = 0w0, phnum = 0, shnum = nSecs, shstrndx = 0});
          ByteBuf.pushZeros (b, shoff - 64);
          ByteBuf.pushBytes (b, E.encodeSectionHeader (width, order)
            {nameOff = 0, shType = E.shtNull, flags = I 0, addr = I 0, offset = I 0, size = I 0, link = 0, info = 0, addrAlign = I 0, entSize = I 0});
          let
            fun addSecs 0 = ()
              | addSecs k = (
                  ByteBuf.pushBytes (b, E.encodeSectionHeader (width, order)
                    {nameOff = 0, shType = E.shtProgbits, flags = I 0, addr = I 0, offset = I 0, size = I totalSz, link = 0, info = 0, addrAlign = I 1, entSize = I 0});
                  addSecs (k - 1))
          in addSecs (nSecs - 1) end;
          ByteBuf.toVector b
        end
      (* 5. Malformed note with namesz = 0xFFFFFFFD must not overflow align4 *)
      val badNote =
        let val nb = ByteBuf.new 16
        in
          ByteBuf.pushU32LE (nb, 0wxFFFFFFFD); ByteBuf.pushU32LE (nb, 0wxFFFFFFFD);
          ByteBuf.pushU32LE (nb, 0w3); ByteBuf.pushU32LE (nb, 0w0);
          E.encodeRelocatable
            {target = BinfmtArch.linuxX86_64,
             sections = [{name = ".note.bad", shType = E.shtNote, flags = I 0, addrAlign = I 4, entSize = I 0,
                          contents = E.Bytes (ByteBuf.toVector nb)}],
             symbols = [], relocations = []}
        end
      val badNoteParsed = E.parse BinfmtLimits.strict badNote
      (* 6. PT_INTERP without NUL terminator within filesz must stop at filesz *)
      val interpElf =
        let
          val b = ByteBuf.new 256
          val phdr = E.encodeProgramHeader (width, order)
            {pType = E.ptInterp, flags = E.pfR, offset = I 120, vaddr = I 120, paddr = I 120,
             filesz = I 4, memsz = I 4, align = I 1}
        in
          ByteBuf.pushBytes (b, E.encodeHeader {width = width, endian = order, osAbi = 0, abiVersion = 0, elfType = E.EtExec,
                                                arch = BinfmtArch.X86_64, machine = 62, entry = I 0, phoff = I 64,
                                                shoff = I 0, flags = 0w0, phnum = 1, shnum = 0, shstrndx = 0});
          ByteBuf.pushBytes (b, phdr);
          ByteBuf.pushString (b, "ABCDEXTRA");
          ByteBuf.toVector b
        end
      val interpParsed = E.parse BinfmtLimits.strict interpElf
      (* 7. Malformed verdef/verneed with huge vd_aux/vd_next/vn_next must not overflow *)
      val verElf =
        let
          val vd = ByteBuf.new 20
          val () = (ByteBuf.pushU16LE (vd, 1); ByteBuf.pushU16LE (vd, 0); ByteBuf.pushU16LE (vd, 2); ByteBuf.pushU16LE (vd, 1);
                    ByteBuf.pushU32LE (vd, 0w0); ByteBuf.pushU32LE (vd, 0wx3FFFFFFF); ByteBuf.pushU32LE (vd, 0wx3FFFFFFF))
          val vn = ByteBuf.new 16
          val () = (ByteBuf.pushU16LE (vn, 1); ByteBuf.pushU16LE (vn, 1); ByteBuf.pushU32LE (vn, 0w0);
                    ByteBuf.pushU32LE (vn, 0wx3FFFFFFF); ByteBuf.pushU32LE (vn, 0wx3FFFFFFF))
          val b = ByteBuf.new 512
          val shoff = 128
          val () = ByteBuf.pushBytes (b, E.encodeHeader {width = width, endian = order, osAbi = 0, abiVersion = 0, elfType = E.EtDyn,
                                                         arch = BinfmtArch.X86_64, machine = 62, entry = I 0, phoff = I 0,
                                                         shoff = I shoff, flags = 0w0, phnum = 0, shnum = 3, shstrndx = 0})
          val () = ByteBuf.pushBytes (b, ByteBuf.toVector vd)
          val () = ByteBuf.pushBytes (b, ByteBuf.toVector vn)
          val () = ByteBuf.pushZeros (b, shoff - ByteBuf.length b)
          val () = ByteBuf.pushBytes (b, E.encodeSectionHeader (width, order)
            {nameOff = 0, shType = E.shtNull, flags = I 0, addr = I 0, offset = I 0, size = I 0, link = 0, info = 0, addrAlign = I 0, entSize = I 0})
          val () = ByteBuf.pushBytes (b, E.encodeSectionHeader (width, order)
            {nameOff = 0, shType = E.shtGnuVerdef, flags = I 0, addr = I 0, offset = I 64, size = I 20, link = 0, info = 1000000, addrAlign = I 4, entSize = I 0})
          val () = ByteBuf.pushBytes (b, E.encodeSectionHeader (width, order)
            {nameOff = 0, shType = E.shtGnuVerneed, flags = I 0, addr = I 0, offset = I 84, size = I 16, link = 0, info = 1000000, addrAlign = I 4, entSize = I 0})
        in ByteBuf.toVector b end
      val verParsed = E.parse BinfmtLimits.strict verElf
    in
      raisesBinfmt ("huge shoff fails cleanly", fn () => E.parse BinfmtLimits.strict hugeShoff);
      raisesBinfmt ("truncated shdr0 fails in strict mode", fn () => E.parse BinfmtLimits.strict truncSh0);
      Expect.that ("truncated shdr0 yields empty sections in lenient mode", null (#sections (E.parse BinfmtLimits.defaults truncSh0)));
      raisesBinfmt ("phnum * phentsize overflow fails cleanly", fn () => E.parse BinfmtLimits.strict phOverflow);
      raisesBinfmt ("section aliasing bomb fails LimitExceeded", fn () => E.parse BinfmtLimits.strict aliasBomb);
      Expect.that ("malformed note namesz does not overflow", null (#notes badNoteParsed));
      Expect.that ("PT_INTERP bounded to filesz", #interp interpParsed = SOME "ABCD");
      Expect.that ("malformed verdef/verneed does not overflow",
                   length (E.versionDefinitions verParsed) = 1 andalso length (E.versionNeeds verParsed) = 1)
    end

  fun testExtendedAndFixes () =
    let
      fun raisesBinfmt (what, f) = Expect.raises (what, fn BinfmtError.Error _ => true | _ => false, f)
      (* 1. Big-endian setBuildId preserves endianness in note record *)
      val beObj = E.encodeObject {
        target = BinfmtArch.linuxPpc64BE,
        sections = [{name = ".text", shType = E.shtProgbits, flags = IntInf.+ (E.shfAlloc, E.shfExecInstr),
                     addrAlign = I 4, entSize = I 0, data = bytes [0x4E, 0x80, 0x00, 0x20]}],
        symbols = [{name = "f", bind = E.StbGlobal, symType = E.SttFunc, visibility = E.StvDefault,
                    sectionName = SOME ".text", value = I 0, size = I 4}],
        relocations = []
      }
      val bid = bytes [1, 2, 3, 4, 5, 6, 7, 8]
      val beWithBid = E.setBuildId (bid, beObj)
      val beParsed = E.parse BinfmtLimits.strict beWithBid
      (* 2. encodeVersionNeeds with empty versions writes vn_aux = 0 *)
      val vnEmpty = E.encodeVersionNeeds order [{fileOff = 4, versions = []}]
      (* 3. encodeExecutable resolves symbols in extraSections and rejects ELF32 *)
      val exe = E.encodeExecutable {
        target = BinfmtArch.linuxX86_64, baseAddr = I 0x400000, entryOffset = I 0,
        code = bytes [0xC3], rodata = bytes [], data = bytes [],
        symbols = [{name = "dbg_sym", bind = E.StbGlobal, symType = E.SttObject, visibility = E.StvDefault,
                    sectionName = SOME ".custom", value = I 0, size = I 4}],
        extraSections = [{name = ".custom", shType = E.shtProgbits, flags = I 0, addrAlign = I 1, entSize = I 0, data = bytes [1, 2, 3, 4]}]
      }
      val exeParsed = E.parse BinfmtLimits.strict exe
      val dbgSym = valOf (List.find (fn s : E.symbol => #name s = "dbg_sym") (#symbols exeParsed))
      val customSec = valOf (E.findSection (".custom", exeParsed))
      (* 4. Extended numbering: e_shnum = 0 (sh0.sh_size = 5), e_shstrndx = 0xFFFF (sh0.sh_link = 4),
            e_phnum = 0xFFFF (sh0.sh_info = 1), plus SHT_SYMTAB_SHNDX (type 18) resolving SHN_XINDEX *)
      val xElf =
        let
          val b = ByteBuf.new 1024
          val phdr = E.encodeProgramHeader (width, order)
            {pType = E.ptLoad, flags = E.pfR, offset = I 0, vaddr = I 0x400000, paddr = I 0x400000, filesz = I 64, memsz = I 64, align = I 4096}
          val strtab = Byte.stringToBytes "\000xsym\000.symtab\000.symtab_shndx\000.shstrtab\000"
          val sym0 = E.encodeSymbol (width, order) {nameOff = 0, bind = E.StbLocal, symType = E.SttNotype, visibility = E.StvDefault, shndx = 0, value = I 0, size = I 0}
          val sym1 = E.encodeSymbol (width, order) {nameOff = 1, bind = E.StbGlobal, symType = E.SttObject, visibility = E.StvDefault, shndx = 0xFFFF, value = I 0, size = I 4}
          val symtab = Word8Vector.concat [sym0, sym1]
          val shndxB = ByteBuf.new 8
          val () = (ByteBuf.pushU32LE (shndxB, 0w0); ByteBuf.pushU32LE (shndxB, 0w2))
          val shndxV = ByteBuf.toVector shndxB
          val () = ByteBuf.pushZeros (b, 64)
          val phOff = ByteBuf.length b
          val () = ByteBuf.pushBytes (b, phdr)
          val symOff = ByteBuf.length b
          val () = ByteBuf.pushBytes (b, symtab)
          val xOff = ByteBuf.length b
          val () = ByteBuf.pushBytes (b, shndxV)
          val strOff = ByteBuf.length b
          val () = ByteBuf.pushBytes (b, strtab)
          val () = ByteBuf.padAlign (b, 8)
          val shOff = ByteBuf.length b
          (* 0: NULL (extended shnum=5, shstrndx=4, phnum=1), 1: .symtab, 2: .data, 3: .symtab_shndx, 4: .shstrtab *)
          val () = ByteBuf.pushBytes (b, E.encodeSectionHeader (width, order)
            {nameOff = 0, shType = E.shtNull, flags = I 0, addr = I 0, offset = I 0, size = I 5, link = 4, info = 1, addrAlign = I 0, entSize = I 0})
          val () = ByteBuf.pushBytes (b, E.encodeSectionHeader (width, order)
            {nameOff = 6, shType = E.shtSymtab, flags = I 0, addr = I 0, offset = I symOff, size = I (Word8Vector.length symtab), link = 4, info = 1, addrAlign = I 8, entSize = I 24})
          val () = ByteBuf.pushBytes (b, E.encodeSectionHeader (width, order)
            {nameOff = 0, shType = E.shtProgbits, flags = E.shfAlloc, addr = I 0, offset = I 0, size = I 4, link = 0, info = 0, addrAlign = I 1, entSize = I 0})
          val () = ByteBuf.pushBytes (b, E.encodeSectionHeader (width, order)
            {nameOff = 14, shType = 0w18, flags = I 0, addr = I 0, offset = I xOff, size = I (Word8Vector.length shndxV), link = 1, info = 0, addrAlign = I 4, entSize = I 4})
          val () = ByteBuf.pushBytes (b, E.encodeSectionHeader (width, order)
            {nameOff = 28, shType = E.shtStrtab, flags = I 0, addr = I 0, offset = I strOff, size = I (Word8Vector.length strtab), link = 0, info = 0, addrAlign = I 1, entSize = I 0})
          val hdr = E.encodeHeader {width = width, endian = order, osAbi = 0, abiVersion = 0, elfType = E.EtRel,
                                    arch = BinfmtArch.X86_64, machine = 62, entry = I 0, phoff = I phOff,
                                    shoff = I shOff, flags = 0w0, phnum = 0xFFFF, shnum = 0, shstrndx = 0xFFFF}
          val () = Word8Vector.appi (fn (i, w) => ByteBuf.update (b, i, w)) hdr
        in ByteBuf.toVector b end
      val xParsed = E.parse BinfmtLimits.strict xElf
      val xSym = valOf (List.find (fn s : E.symbol => #name s = "xsym") (#symbols xParsed))
    in
      Expect.that ("big-endian setBuildId roundtrips", E.buildId beParsed = SOME bid);
      Expect.that ("encodeVersionNeeds empty versions sets vn_aux = 0", Binary.getU32LE (vnEmpty, 8) = 0w0);
      Expect.that ("encodeExecutable maps symbol in extraSections", #shndx dbgSym = #index customSec);
      raisesBinfmt ("encodeExecutable rejects ELF32", fn () =>
        E.encodeExecutable {target = BinfmtArch.linuxI386, baseAddr = I 0x400000, entryOffset = I 0,
                            code = bytes [0xC3], rodata = bytes [], data = bytes [], symbols = [], extraSections = []});
      raisesBinfmt ("encodeRelocatable rejects out-of-range InSection", fn () =>
        E.encodeRelocatable {target = BinfmtArch.linuxX86_64, sections = [], relocations = [],
                             symbols = [{name = "bad", bind = E.StbGlobal, symType = E.SttNotype, visibility = E.StvDefault,
                                         place = E.InSection 0, value = I 0, size = I 0}]});
      raisesBinfmt ("encodeRelocatable rejects negative NoBits", fn () =>
        E.encodeRelocatable {target = BinfmtArch.linuxX86_64, symbols = [], relocations = [],
                             sections = [{name = ".bss", shType = E.shtNobits, flags = E.shfAlloc, addrAlign = I 1, entSize = I 0, contents = E.NoBits (I ~1)}]});
      Expect.that ("extended ELF numbering (PN_XNUM, SHN_XINDEX, SHT_SYMTAB_SHNDX)",
                   length (#phdrs xParsed) = 1 andalso length (#sections xParsed) = 5
                   andalso #shstrndx (#header xParsed) = 4
                   andalso Option.isSome (E.findSection (".symtab_shndx", xParsed))
                   andalso #shndx xSym = 2)
    end

  fun testRelocPatcher () =
    let
      fun raisesBinfmt (what, f) = Expect.raises (what, fn BinfmtError.Error _ => true | _ => false, f)
      fun patch (ord, origW : Word32.word, kind, placeAddr, symAddr, addend) =
        let val a = Word8Array.array (4, 0w0)
        in
          Binary.setU32 ord (a, 0, origW);
          BinfmtArch.applyRelocation {buf = a, offset = 0, kind = kind, placeAddr = placeAddr, symAddr = symAddr, addend = addend, order = ord};
          Binary.getU32Arr ord (a, 0)
        end
      val tiny = Word8Array.array (4, 0w0)
    in
      raisesBinfmt ("negative offset raises BinfmtError", fn () =>
        BinfmtArch.applyRelocation {buf = tiny, offset = ~1, kind = BinfmtArch.Abs32, placeAddr = I 0, symAddr = I 0, addend = I 0, order = order});
      raisesBinfmt ("OOB 8-byte patch raises BinfmtError", fn () =>
        BinfmtArch.applyRelocation {buf = tiny, offset = 0, kind = BinfmtArch.Abs64, placeAddr = I 0, symAddr = I 0, addend = I 0, order = order});
      Expect.that ("AArch64 CALL26 +16", patch (order, 0wx94000000, BinfmtArch.AArch64Call26, I 0x1000, I 0x1010, I 0) = 0wx94000004);
      raisesBinfmt ("AArch64 CALL26 unaligned fails", fn () =>
        patch (order, 0wx94000000, BinfmtArch.AArch64Call26, I 0x1000, I 0x1002, I 0));
      Expect.that ("AArch64 ADRP +2 pages", patch (order, 0wx90000000, BinfmtArch.AArch64AdrpPage21, I 0x1000, I 0x3000, I 0) = 0wxD0000000);
      Expect.that ("AArch64 ADRP -1 page", patch (order, 0wx90000000, BinfmtArch.AArch64AdrpPage21, I 0x2000, I 0x1000, I 0) = 0wxF0FFFFE0);
      raisesBinfmt ("AArch64 ADRP overflow (> 4 GiB) fails", fn () =>
        patch (order, 0wx90000000, BinfmtArch.AArch64AdrpPage21, I 0, IntInf.pow (I 2, 34), I 0));
      Expect.that ("AArch64 ADD lo12", patch (order, 0wx91000000, BinfmtArch.AArch64AddLo12, I 0, I 0x1234, I 0) = 0wx9108D000);
      Expect.that ("PowerPC64 REL24 +16", patch (Binary.BigEndian, 0wx48000001, BinfmtArch.Ppc64Rel24, I 0x1000, I 0x1010, I 0) = 0wx48000011);
      Expect.that ("PowerPC64 REL24 -16", patch (Binary.BigEndian, 0wx48000001, BinfmtArch.Ppc64Rel24, I 0x1010, I 0x1000, I 0) = 0wx4BFFFFF1);
      raisesBinfmt ("PowerPC64 REL24 overflow fails", fn () =>
        patch (Binary.BigEndian, 0wx48000001, BinfmtArch.Ppc64Rel24, I 0, IntInf.pow (I 2, 26), I 0))
    end

  val tests =
    Test.describe "binfmt/elf_core"
      [Test.it "sections" testSections, Test.it "symbols" testSymbols, Test.it "relocations" testRelocations,
       Test.it "hash" testHash, Test.it "records" testRecords, Test.it "program-header" testProgramHeader,
       Test.it "header" testHeader, Test.it "untrusted-and-bounds" testUntrustedAndBounds,
       Test.it "extended-and-fixes" testExtendedAndFixes, Test.it "reloc-patcher" testRelocPatcher]
end

structure BinfmtElfCoreMain = Main (struct val name = "binfmt/elf_core" val tests = BinfmtElfCoreTests.tests end)
val () = BinfmtElfCoreMain.main ()
