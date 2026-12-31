(* libraries: test/unit binary unicode digest binfmt *)
(* Unit tests of what lib/link and lib/native write PE/COFF by
   (docs/plans/performance/ir-and-optimization.md, M20): objects by index,
   the records of an image, and what a linker reads of an object. *)
structure BinfmtPeCoreTests =
struct
  structure P = BinfmtPe
  fun bytes l = Word8Vector.fromList (List.map Word8.fromInt l)
  val I = IntInf.fromInt
  val code = Word32.orb (P.scnCntCode, Word32.orb (P.scnMemExecute, P.scnMemRead))
  val zeros = Word32.orb (P.scnCntUninitializedData, Word32.orb (P.scnMemRead, P.scnMemWrite))
  val parse = P.parse BinfmtLimits.strict

  fun testObject () =
    let
      val v = P.encodeObject
                {arch = BinfmtArch.X86_64, file = "a_name_of_more_than_18_bytes.sml",
                 sections = [{name = ".text", characteristics = code, align = 32, contents = P.Bytes (bytes (List.tabulate (16, fn k => k)))},
                             {name = ".a_long_section_name", characteristics = zeros, align = 8192, contents = P.NoBits 100000}],
                 symbols = [{name = "f", place = P.InSection 0, value = 4, function = true, external = true},
                            {name = "a_long_symbol_name", place = P.Undefined, value = 0, function = false, external = true},
                            {name = "k", place = P.Absolute, value = 7, function = false, external = false}],
                 relocations = [(0, [{offset = 0, rawType = 4, target = P.ToSymbol 1, addend = I ~2},
                                     {offset = 8, rawType = 1, target = P.ToSection 1, addend = I 4096}])]}
      val p = parse v
      val (text, zero) = case #sections p of [a, b] => (a, b) | _ => raise Fail "not two sections"
      fun sym name = valOf (List.find (fn s : P.symbol => #name s = name) (#symbols p))
      val (r, q) = case #relocations p of [a, b] => (a, b) | _ => raise Fail "not two relocations"
    in
      Expect.that ("its sections", P.isCoff v andalso #name zero = ".a_long_section_name" andalso #sizeOfRawData zero = 100000
                                   andalso Word8Vector.length (#data zero) = 0 andalso Word8Vector.length (#data text) = 16);
      Expect.that ("their alignments", P.sectionAlign (#characteristics text) = 32 andalso P.sectionAlign (#characteristics zero) = 8192);
      Expect.that ("the addends where the fields are",
                   Binary.getI32LE (#data text, 0) = ~2 andalso Binary.getU64LE (#data text, 8) = I 4096 andalso Word8Vector.sub (#data text, 4) = 0w4);
      Expect.that ("the relocations name the symbols",
                   #symbolName r = "a_long_symbol_name" andalso #rawType r = 4 andalso #symbolName q = ".a_long_section_name" andalso #virtualAddress q = 0w8);
      Expect.that ("the symbols", #sectionNumber (sym "f") = 1 andalso #value (sym "f") = 0w4 andalso #storageClass (sym "f") = 2
                                  andalso #symType (sym "f") = 0x20 andalso #sectionNumber (sym "a_long_symbol_name") = 0
                                  andalso #sectionNumber (sym "k") = ~1 andalso #storageClass (sym "k") = 3);
      Expect.that ("the file's name in its auxiliary records",
                   String.isPrefix "a_name_of_more_than_18_bytes.sml\000" (Byte.bytesToString (#aux (sym ".file"))))
    end

  (* an object whose symbol table has no symbol: the string table is there, right
     where the symbols would be, for a section's long name *)
  fun testNoSymbols () =
    let
      val v = P.encodeObject {arch = BinfmtArch.X86_64, file = "", symbols = [], relocations = [],
                              sections = [{name = ".a_long_section_name", characteristics = code, align = 16, contents = P.Bytes (bytes [0xC3])}]}
      (* its section's symbol and that one's auxiliary record passed over *)
      val at = IntInf.toInt (Word32.toLargeInt (Binary.getU32LE (v, 8)))
      fun part (from, n) = Word8VectorSlice.vector (Word8VectorSlice.slice (v, from, n))
      val p = parse (Word8Vector.concat [part (0, SOME 8), bytes [(at + 36) mod 256, (at + 36) div 256, 0, 0], bytes [0, 0, 0, 0], part (16, NONE)])
    in
      Expect.that ("two records", Binary.getU32LE (v, 12) = 0w2);
      Expect.that ("the section's name", List.map #name (#sections p) = [".a_long_section_name"] andalso List.null (#symbols p))
    end

  (* what a relocation's field holds, and what it does not *)
  fun testAddends () =
    let
      fun refused (rawType, width, addend) =
        (ignore (P.encodeObject {arch = BinfmtArch.X86_64, file = "", symbols = [],
                                 sections = [{name = ".text", characteristics = code, align = 16, contents = P.Bytes (Word8Vector.tabulate (width, fn _ => 0w0))}],
                                 relocations = [(0, [{offset = 0, rawType = rawType, target = P.ToSection 0, addend = addend}])]}); false)
        handle BinfmtError.Error {kind = BinfmtError.RelocationOverflow, ...} => true
      fun two n = IntInf.pow (I 2, n)
      fun plus (a, b) = IntInf.+ (a, I b)
      fun edges (rawType, width, low, high) =
        not (refused (rawType, width, low)) andalso not (refused (rawType, width, high))
        andalso refused (rawType, width, plus (low, ~1)) andalso refused (rawType, width, plus (high, 1))
    in
      Expect.that ("a distance of four bytes, REL32 and REL32_5", edges (4, 4, IntInf.~ (two 31), plus (two 31, ~1)) andalso edges (9, 4, IntInf.~ (two 31), plus (two 31, ~1)));
      Expect.that ("an address of four, ADDR32NB", edges (3, 4, IntInf.~ (two 31), plus (two 32, ~1)));
      Expect.that ("one of eight, ADDR64", edges (1, 8, IntInf.~ (two 63), plus (two 64, ~1)));
      Expect.that ("a section's number, SECTION", edges (10, 2, I ~32768, I 65535))
    end

  (* A library of COFF objects: read as one by its second linker member, whose
     names are in order and whose symbols name the members from 1. *)
  fun testLibrary () =
    let
      fun object names =
        P.encodeObject {arch = BinfmtArch.X86_64, file = "", relocations = [],
                        sections = [{name = ".text", characteristics = code, align = 16, contents = P.Bytes (bytes [0xC3])}],
                        symbols = List.map (fn n => {name = n, place = P.InSection 0, value = 0, function = true, external = true}) names}
      val long = "objects/of/a_directory/second.obj"
      val v = BinfmtAr.encode {variant = BinfmtAr.CoffLib, members = [("first.obj", object ["m", "b"]), (long, object ["a", "z"])]}
      val ar = BinfmtAr.parse BinfmtLimits.strict v
      fun u32 at = IntInf.toInt (Word32.toLargeInt (Binary.getU32LE (v, at)))
      (* the first linker member: its header, a count, four symbols' members and their names of eight bytes *)
      val second = 8 + 60 + 4 + 4 * 4 + 8 + 60
      fun memberAt k = Byte.bytesToString (Word8VectorSlice.vector (Word8VectorSlice.slice (v, u32 (second + 4 + 4 * k), SOME 10)))
      fun definer s = Option.map #name (BinfmtAr.findDefiningMember (s, ar))
      fun empty members = #variant (BinfmtAr.parse BinfmtLimits.strict (BinfmtAr.encode {variant = BinfmtAr.CoffLib, members = members})) = BinfmtAr.CoffLib
    in
      Expect.that ("read as what it is", #variant ar = BinfmtAr.CoffLib andalso List.map #name (#members ar) = ["first.obj", long]);
      Expect.that ("its symbols", List.map definer ["m", "b", "a", "z", "c"] = [SOME "first.obj", SOME "first.obj", SOME long, SOME long, NONE]);
      Expect.that ("the second member's members", u32 second = 2 andalso memberAt 0 = "first.obj/" andalso String.isPrefix "/0 " (memberAt 1));
      Expect.that ("and its symbols, in order, by those from 1",
                   u32 (second + 12) = 4 andalso List.tabulate (4, fn k => Binary.getU16LE (v, second + 16 + 2 * k)) = [2, 1, 1, 2]
                   andalso Byte.bytesToString (Word8VectorSlice.vector (Word8VectorSlice.slice (v, second + 24, SOME 8))) = "a\000b\000m\000z\000");
      Expect.that ("without a symbol, and empty", empty [("data.obj", object [])] andalso empty [])
    end

  (* a count of relocations past 16 bits *)
  fun testManyRelocations () =
    let
      fun back n =
        let val p = parse (P.encodeObject {arch = BinfmtArch.X86_64, file = "", symbols = [],
                                           sections = [{name = ".text", characteristics = code, align = 16, contents = P.Bytes (Word8Vector.tabulate (4 * n, fn _ => 0w0))}],
                                           relocations = [(0, List.tabulate (n, fn k => {offset = 4 * k, rawType = 4, target = P.ToSection 0, addend = I 0}))]})
            val rs = #relocations p
        in List.length rs = n andalso #virtualAddress (hd rs) = 0w0 andalso #virtualAddress (List.last rs) = Word32.fromInt (4 * (n - 1))
           andalso List.all (fn r : P.relocation => #rawType r = 4) rs end
    in
      Expect.that ("65,534, which fits", back 65534);
      Expect.that ("65,535, which does not", back 65535);
      Expect.that ("70,000", back 70000)
    end

  fun testImage () =
    let
      val sections = [{name = ".text", virtualSize = 5000, rva = 4096, rawSize = 5120, rawOffset = 512, characteristics = code},
                      {name = ".bss", virtualSize = 9000, rva = 12288, rawSize = 0, rawOffset = 0, characteristics = zeros}]
      val v = P.encodeImageHeaders
                {arch = BinfmtArch.X86_64, characteristics = 0x22, dllCharacteristics = 0x8160,
                 imageBase = IntInf.* (I 5, IntInf.pow (I 2, 30)), entryRva = 4100, subsystem = 3, stack = (2097152, 4096), heap = (1048576, 4096),
                 directories = [(5, 12288, 12)], symbols = (0, 0), sections = sections}
      val p = parse v
      val opt = valOf (#optional p)
    in
      Expect.that ("their size", Word8Vector.length v = 512 andalso P.imageHeadersSize 2 = 512 andalso P.imageHeadersSize 5 = 1024);
      Expect.that ("read back", P.isPe v andalso #kind (#coff p) = P.Pe32Plus andalso #entryPointRva opt = 0w4100
                                andalso #imageBase opt = IntInf.* (I 5, IntInf.pow (I 2, 30)) andalso #sizeOfHeaders opt = 512
                                andalso #dllCharacteristics opt = 0x8160 andalso Vector.sub (#dataDirectories opt, 5) = (0w12288, 0w12));
      Expect.that ("the image's end, a unit of memory past its last section", #sizeOfImage opt = 24576);
      Expect.that ("the program for DOS", String.isSubstring "This program cannot be run in DOS mode." (Byte.bytesToString v))
    end

  fun testBaseRelocations () =
    (Expect.that ("a block a page, each a multiple of four bytes",
                  P.encodeBaseRelocations [0x1008, 0x1010, 0x1FF8, 0x3000]
                  = bytes [0, 0x10, 0, 0, 16, 0, 0, 0, 8, 0xA0, 0x10, 0xA0, 0xF8, 0xAF, 0, 0,
                           0, 0x30, 0, 0, 12, 0, 0, 0, 0, 0xA0, 0, 0]);
     Expect.that ("none", P.encodeBaseRelocations [] = bytes []))

  (* what GNU as makes of the same prologue's .seh_ directives, but the
     places in it: push rbp; push r12; sub rsp, 232; movups [rsp+64], xmm6 *)
  fun testUnwind () =
    let
      fun raisesBinfmt (what, f) = Expect.raises (what, fn BinfmtError.Error _ => true | _ => false, f)
    in
      Expect.that ("the last step first, padded to a multiple of four",
                   P.encodeUnwindInfo [P.Push 5, P.Push 12, P.Allocate 232, P.SaveXmm (6, 64)]
                   = bytes [1, 0, 6, 0,  0, 0x68, 4, 0,  0, 0x01, 29, 0,  0, 0xC0,  0, 0x50]);
      Expect.that ("Allocate 0 emits empty unwind codes",
                   P.encodeUnwindInfo [P.Allocate 0] = bytes [1, 0, 0, 0]);
      Expect.that ("Allocate 600000 uses UWOP_ALLOC_LARGE OpInfo=1 (32-bit unscaled)",
                   P.encodeUnwindInfo [P.Allocate 600000]
                   = bytes [1, 0, 3, 0,  0, 0x11, 0xC0, 0x27, 0x09, 0x00,  0, 0]);
      Expect.that ("SaveXmm (6, 2000000) uses UWOP_SAVE_XMM128_FAR",
                   P.encodeUnwindInfo [P.SaveXmm (6, 2000000)]
                   = bytes [1, 0, 3, 0,  0, 0x69, 0x80, 0x84, 0x1E, 0x00,  0, 0]);
      raisesBinfmt ("Push 16 rejected", fn () => P.encodeUnwindInfo [P.Push 16]);
      raisesBinfmt ("Allocate 4 (not multiple of 8) rejected", fn () => P.encodeUnwindInfo [P.Allocate 4]);
      raisesBinfmt ("Allocate ~8 rejected", fn () => P.encodeUnwindInfo [P.Allocate ~8]);
      raisesBinfmt ("SaveXmm (0, 8) (not multiple of 16) rejected", fn () => P.encodeUnwindInfo [P.SaveXmm (0, 8)])
    end

  fun testCoffFixesAndValidation () =
    let
      fun raisesBinfmt (what, f) = Expect.raises (what, fn BinfmtError.Error _ => true | _ => false, f)
      (* 1. encodeCoff with section name > 8 bytes roundtrips through COFF string table *)
      val coffLong = P.encodeCoff {
        arch = BinfmtArch.X86_64,
        sections = [
          {name = ".text", characteristics = code, data = bytes [0xC3, 0x90, 0x90, 0x90]},
          {name = ".debug_line_long", characteristics = P.scnMemRead, data = bytes [1, 2, 3, 4]}
        ],
        symbols = [{name = "long_coff_symbol_name", value = 0w0, sectionName = SOME ".debug_line_long", isFunction = false, isExternal = true}],
        relocations = []
      }
      val parsedLong = parse coffLong
      (* 2. encodeObject replaces pre-existing alignment bits instead of ORing them *)
      val preAligned = Word32.orb (code, 0wx00800000) (* 128-byte align bit set *)
      val objRealigned = P.encodeObject {
        arch = BinfmtArch.X86_64, file = "",
        sections = [{name = ".text", characteristics = preAligned, align = 16, contents = P.Bytes (bytes [0xC3])}],
        symbols = [], relocations = []
      }
      val parsedRealigned = parse objRealigned
    in
      Expect.that ("encodeCoff preserves section names longer than 8 bytes",
                   List.exists (fn s : P.section => #name s = ".debug_line_long") (#sections parsedLong)
                   andalso List.exists (fn s : P.symbol => #name s = "long_coff_symbol_name" andalso #sectionNumber s = 2) (#symbols parsedLong));
      Expect.that ("encodeObject clears prior alignment bits before setting align",
                   P.sectionAlign (#characteristics (hd (#sections parsedRealigned))) = 16);
      raisesBinfmt ("encodeObject rejects OOB reloc section index", fn () =>
        P.encodeObject {arch = BinfmtArch.X86_64, file = "", sections = [], symbols = [],
                        relocations = [(0, [{offset = 0, rawType = 4, target = P.ToSection 0, addend = I 0}])]});
      raisesBinfmt ("encodeObject rejects OOB reloc byte offset", fn () =>
        P.encodeObject {arch = BinfmtArch.X86_64, file = "",
                        sections = [{name = ".text", characteristics = code, align = 16, contents = P.Bytes (bytes [0x90, 0x90])}],
                        symbols = [],
                        relocations = [(0, [{offset = 0, rawType = 4, target = P.ToSection 0, addend = I 0}])]});
      raisesBinfmt ("encodeObject rejects OOB symbol section index", fn () =>
        P.encodeObject {arch = BinfmtArch.X86_64, file = "", sections = [], relocations = [],
                        symbols = [{name = "bad", place = P.InSection 0, value = 0, function = false, external = true}]})
    end

  fun testUntrustedPeAndRva () =
    let
      fun raisesBinfmt (what, f) = Expect.raises (what, fn BinfmtError.Error _ => true | _ => false, f)
      (* 1. isPe with e_lfanew = 0x3FFFFFFF must not overflow 31-bit int *)
      val lfaMax =
        let val b = ByteBuf.new 64
        in ByteBuf.pushString (b, "MZ"); ByteBuf.pushZeros (b, 58); ByteBuf.pushU32LE (b, 0wx3FFFFFFF); ByteBuf.toVector b end
      (* 2. Truncated PE optional header (optSz = 24) must raise BinfmtError, not Subscript *)
      val truncOptPe =
        let val b = ByteBuf.new 128
        in
          ByteBuf.pushString (b, "MZ"); ByteBuf.pushZeros (b, 58); ByteBuf.pushU32LE (b, 0w64);
          ByteBuf.pushString (b, "PE\000\000");
          ByteBuf.pushU16LE (b, 0x8664); ByteBuf.pushU16LE (b, 0);
          ByteBuf.pushU32LE (b, 0w0); ByteBuf.pushU32LE (b, 0w0); ByteBuf.pushU32LE (b, 0w0);
          ByteBuf.pushU16LE (b, 24); ByteBuf.pushU16LE (b, 0);
          ByteBuf.pushU16LE (b, 0x20B); ByteBuf.pushZeros (b, 22);
          ByteBuf.toVector b
        end
      (* 3. Forged COFF NumberOfSymbols = 0xFFFFFFFF must raise LimitExceeded *)
      val forgedSyms =
        let val b = ByteBuf.new 20
        in
          ByteBuf.pushU16LE (b, 0x8664); ByteBuf.pushU16LE (b, 0); ByteBuf.pushU32LE (b, 0w0);
          ByteBuf.pushU32LE (b, 0w20); ByteBuf.pushU32LE (b, 0wxFFFFFFFF);
          ByteBuf.pushU16LE (b, 0); ByteBuf.pushU16LE (b, 0);
          ByteBuf.toVector b
        end
      (* 4. COFF section name "/~10" must not index before string table *)
      val negSecName =
        let val b = ByteBuf.new 128
        in
          ByteBuf.pushU16LE (b, 0x8664); ByteBuf.pushU16LE (b, 1); ByteBuf.pushU32LE (b, 0w0);
          ByteBuf.pushU32LE (b, 0w60); ByteBuf.pushU32LE (b, 0w1);
          ByteBuf.pushU16LE (b, 0); ByteBuf.pushU16LE (b, 0);
          (* Section header with name "/~10" *)
          ByteBuf.pushString (b, "/~10\000\000\000\000");
          ByteBuf.pushZeros (b, 32);
          (* 1 dummy symbol (18 bytes) + string table (4-byte size) *)
          ByteBuf.pushZeros (b, 18);
          ByteBuf.pushU32LE (b, 0w4);
          ByteBuf.toVector b
        end
      val parsedNeg = parse negSecName
      (* 5. RVA near 0xFFFFF000 must not wrap around in rvaToOffset *)
      val wrapPe =
        let val b = ByteBuf.new 512
        in
          ByteBuf.pushString (b, "MZ"); ByteBuf.pushZeros (b, 58); ByteBuf.pushU32LE (b, 0w64);
          ByteBuf.pushString (b, "PE\000\000");
          ByteBuf.pushU16LE (b, 0x8664); ByteBuf.pushU16LE (b, 1);
          ByteBuf.pushU32LE (b, 0w0); ByteBuf.pushU32LE (b, 0w0); ByteBuf.pushU32LE (b, 0w0);
          ByteBuf.pushU16LE (b, 112); ByteBuf.pushU16LE (b, 0x22);
          (* Minimal 112-byte PE32+ optional header *)
          ByteBuf.pushU16LE (b, 0x20B); ByteBuf.pushZeros (b, 106); ByteBuf.pushU32LE (b, 0w0);
          (* Section header: VA = 0xFFFFF000, VSize = 0x2000, RawSize = 0x200, RawPtr = 0x100 *)
          ByteBuf.pushString (b, ".wrap\000\000\000");
          ByteBuf.pushU32LE (b, 0wx2000); ByteBuf.pushU32LE (b, 0wxFFFFF000);
          ByteBuf.pushU32LE (b, 0wx200); ByteBuf.pushU32LE (b, 0wx100);
          ByteBuf.pushZeros (b, 12);
          ByteBuf.pushU32LE (b, code);
          ByteBuf.pushZeros (b, 512 - ByteBuf.length b);
          ByteBuf.toVector b
        end
      val parsedWrap = parse wrapPe
      (* 6. computePeChecksum on PE with optSz = 0 does not skip unrelated bytes *)
      val noOptPe =
        let val b = ByteBuf.new 128
        in
          ByteBuf.pushString (b, "MZ"); ByteBuf.pushZeros (b, 58); ByteBuf.pushU32LE (b, 0w64);
          ByteBuf.pushString (b, "PE\000\000");
          ByteBuf.pushU16LE (b, 0x8664); ByteBuf.pushU16LE (b, 0);
          ByteBuf.pushZeros (b, 16);
          ByteBuf.pushZeros (b, 40);
          ByteBuf.toVector b
        end
    in
      Expect.that ("isPe with e_lfanew = 0x3FFFFFFF returns false safely", not (P.isPe lfaMax));
      raisesBinfmt ("truncated PE optional header fails BinfmtError", fn () => parse truncOptPe);
      raisesBinfmt ("forged COFF NumberOfSymbols = 0xFFFFFFFF fails LimitExceeded", fn () => parse forgedSyms);
      Expect.that ("COFF section name '/~10' stays literal and does not underflow",
                   #name (hd (#sections parsedNeg)) = "/~10");
      Expect.that ("rvaToOffset handles VA near 0xFFFFF000 without 32-bit wraparound",
                   P.rvaToOffset (parsedWrap, 0wx00000100) = NONE
                   andalso P.rvaToOffset (parsedWrap, 0wxFFFFF100) = SOME 0x200);
      Expect.that ("computePeChecksum safe on optSz = 0 PE",
                   P.computePeChecksum noOptPe <> 0w0)
    end

  val tests =
    Test.describe "binfmt/pe_core"
      [Test.it "object" testObject, Test.it "no-symbols" testNoSymbols, Test.it "addends" testAddends, Test.it "library" testLibrary,
       Test.it "many-relocations" testManyRelocations, Test.it "image" testImage,
       Test.it "base-relocations" testBaseRelocations, Test.it "unwind" testUnwind,
       Test.it "coff-fixes-and-validation" testCoffFixesAndValidation,
       Test.it "untrusted-pe-and-rva" testUntrustedPeAndRva]
end

structure BinfmtPeCoreMain = Main (struct val name = "binfmt/pe_core" val tests = BinfmtPeCoreTests.tests end)
val () = BinfmtPeCoreMain.main ()
