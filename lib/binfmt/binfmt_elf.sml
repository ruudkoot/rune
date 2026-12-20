(* Complete ELF32 & ELF64 (little- and big-endian) reader, SHF_COMPRESSED
   decompressor, linkable ET_REL and standalone ET_EXEC writer
   (docs/plans/lib/binfmt.md, M3).

   Implements: BINFMT_ELF *)
structure BinfmtElf :> BINFMT_ELF =
struct
  structure E = BinfmtError
  structure A = BinfmtArch

  datatype elf_type = EtNone | EtRel | EtExec | EtDyn | EtCore | EtOther of int
  datatype sym_bind = StbLocal | StbGlobal | StbWeak | StbOther of int
  datatype sym_type = SttNotype | SttObject | SttFunc | SttSection | SttFile | SttCommon | SttTls | SttOther of int
  datatype sym_vis  = StvDefault | StvInternal | StvHidden | StvProtected

  type header = {
    width : A.bit_width,
    endian : Binary.order,
    osAbi : int,
    abiVersion : int,
    elfType : elf_type,
    arch : A.arch,
    machine : int,
    entry : IntInf.int,
    phoff : IntInf.int,
    shoff : IntInf.int,
    flags : Word32.word,
    phnum : int,
    shnum : int,
    shstrndx : int
  }

  type phdr = {
    pType : Word32.word,
    flags : Word32.word,
    offset : IntInf.int,
    vaddr : IntInf.int,
    paddr : IntInf.int,
    filesz : IntInf.int,
    memsz : IntInf.int,
    align : IntInf.int
  }

  type section = {
    index : int,
    name : string,
    shType : Word32.word,
    flags : IntInf.int,
    addr : IntInf.int,
    offset : IntInf.int,
    size : IntInf.int,
    link : int,
    info : int,
    addrAlign : IntInf.int,
    entSize : IntInf.int,
    data : Word8Vector.vector
  }

  type symbol = {
    index : int,
    name : string,
    bind : sym_bind,
    symType : sym_type,
    visibility : sym_vis,
    shndx : int,
    value : IntInf.int,
    size : IntInf.int
  }

  type relocation = {
    sectionIndex : int,
    targetSectionIndex : int,
    offset : IntInf.int,
    symIndex : int,
    symName : string,
    rawType : int,
    kind : A.reloc_kind,
    addend : IntInf.int
  }

  type dynamic_entry = {
    tag : IntInf.int,
    value : IntInf.int,
    strValue : string option
  }

  type note = {
    name : string,
    noteType : Word32.word,
    desc : Word8Vector.vector
  }

  type elf = {
    header : header,
    phdrs : phdr list,
    sections : section list,
    symbols : symbol list,
    dynSymbols : symbol list,
    relocations : relocation list,
    dynamic : dynamic_entry list,
    notes : note list,
    interp : string option
  }

  type obj_section = {
    name : string,
    shType : Word32.word,
    flags : IntInf.int,
    addrAlign : IntInf.int,
    entSize : IntInf.int,
    data : Word8Vector.vector
  }

  type obj_symbol = {
    name : string,
    bind : sym_bind,
    symType : sym_type,
    visibility : sym_vis,
    sectionName : string option,
    value : IntInf.int,
    size : IntInf.int
  }

  type obj_reloc = {
    sectionName : string,
    offset : IntInf.int,
    symName : string,
    kind : A.reloc_kind,
    addend : IntInf.int
  }

  val shtNull : Word32.word = 0w0
  val shtProgbits : Word32.word = 0w1
  val shtSymtab : Word32.word = 0w2
  val shtStrtab : Word32.word = 0w3
  val shtRela : Word32.word = 0w4
  val shtDynamic : Word32.word = 0w6
  val shtNote : Word32.word = 0w7
  val shtNobits : Word32.word = 0w8
  val shtRel : Word32.word = 0w9
  val shtDynsym : Word32.word = 0w11

  val shfWrite = IntInf.fromInt 1
  val shfAlloc = IntInf.fromInt 2
  val shfExecInstr = IntInf.fromInt 4
  val shfMerge = IntInf.fromInt 16
  val shfStrings = IntInf.fromInt 32
  val shfInfoLink = IntInf.fromInt 64
  val shfCompressed = IntInf.fromInt 2048

  val ptLoad : Word32.word = 0w1
  val ptDynamic : Word32.word = 0w2
  val ptInterp : Word32.word = 0w3
  val ptNote : Word32.word = 0w4
  val ptGnuEhFrame : Word32.word = 0wx6474E550
  val ptGnuStack : Word32.word = 0wx6474E551
  val ptGnuRelro : Word32.word = 0wx6474E552

  val pfX : Word32.word = 0w1
  val pfW : Word32.word = 0w2
  val pfR : Word32.word = 0w4

  fun isElf (v : Word8Vector.vector) : bool =
    Word8Vector.length v >= 4
    andalso Word8Vector.sub (v, 0) = 0wx7F
    andalso Word8Vector.sub (v, 1) = 0wx45
    andalso Word8Vector.sub (v, 2) = 0wx4C
    andalso Word8Vector.sub (v, 3) = 0wx46

  fun subVec (v, s, len) =
    if len <= 0 orelse s < 0 orelse s >= Word8Vector.length v then Word8Vector.fromList []
    else Word8VectorSlice.vector (Word8VectorSlice.slice (v, s, SOME (Int.min (len, Word8Vector.length v - s))))

  fun readCString (v : Word8Vector.vector, off : int) : string =
    let
      val n = Word8Vector.length v
      fun find i = if i >= n orelse Word8Vector.sub (v, i) = 0w0 then i else find (i + 1)
    in
      if off < 0 orelse off >= n then ""
      else Byte.bytesToString (subVec (v, off, find off - off))
    end

  fun machineToArch (m : int, w : A.bit_width) : A.arch =
    case (m, w) of
      (62, _) => A.X86_64
    | (3, _)  => A.X86
    | (183, _) => A.AArch64
    | (40, _) => A.Arm
    | (243, A.Bits64) => A.RiscV64
    | (243, A.Bits32) => A.RiscV32
    | (21, _) => A.PowerPC64
    | (20, _) => A.PowerPC32
    | _ => A.UnknownArch m

  fun archToMachine A.X86_64 = 62
    | archToMachine A.X86 = 3
    | archToMachine A.AArch64 = 183
    | archToMachine A.Arm = 40
    | archToMachine A.RiscV64 = 243
    | archToMachine A.RiscV32 = 243
    | archToMachine A.PowerPC64 = 21
    | archToMachine A.PowerPC32 = 20
    | archToMachine (A.UnknownArch m) = m
    | archToMachine _ = E.fail (E.UnsupportedArch, "ELF-ARCH", "architecture not supported by ELF")

  fun relocKindFromElf (arch : A.arch, raw : int) : A.reloc_kind =
    case (arch, raw) of
      (_, 0) => A.RelNone
    | (A.X86_64, 1) => A.Abs64
    | (A.X86_64, 2) => A.PcRel32
    | (A.X86_64, 4) => A.Plt32
    | (A.X86_64, 9) => A.GotPcRel
    | (A.X86_64, 10) => A.Abs32
    | (A.X86_64, 11) => A.Abs32S
    | (A.X86, 1) => A.Abs32
    | (A.X86, 2) => A.PcRel32
    | (A.X86, 4) => A.Plt32
    | (A.AArch64, 257) => A.Abs64
    | (A.AArch64, 258) => A.Abs32
    | (A.AArch64, 261) => A.PcRel32
    | (A.AArch64, 275) => A.AArch64AdrpPage21
    | (A.AArch64, 277) => A.AArch64AddLo12
    | (A.AArch64, 283) => A.AArch64Call26
    | (A.RiscV64, 1) => A.Abs32
    | (A.RiscV64, 2) => A.Abs64
    | (A.RiscV64, 18) => A.RiscVCall
    | (A.RiscV64, 19) => A.RiscVCall
    | (A.PowerPC64, 1) => A.Abs32
    | (A.PowerPC64, 10) => A.Ppc64Rel24
    | (A.PowerPC64, 38) => A.Abs64
    | _ => A.RawReloc raw

  fun relocKindToElf (arch : A.arch, k : A.reloc_kind) : int =
    case (arch, k) of
      (_, A.RelNone) => 0
    | (_, A.RawReloc r) => r
    | (A.X86_64, A.Abs64) => 1
    | (A.X86_64, A.PcRel32) => 2
    | (A.X86_64, A.Plt32) => 4
    | (A.X86_64, A.GotPcRel) => 9
    | (A.X86_64, A.Abs32) => 10
    | (A.X86_64, A.Abs32S) => 11
    | (A.X86, A.Abs32) => 1
    | (A.X86, A.PcRel32) => 2
    | (A.X86, A.Plt32) => 4
    | (A.AArch64, A.Abs64) => 257
    | (A.AArch64, A.Abs32) => 258
    | (A.AArch64, A.PcRel32) => 261
    | (A.AArch64, A.AArch64AdrpPage21) => 275
    | (A.AArch64, A.AArch64AddLo12) => 277
    | (A.AArch64, A.AArch64Call26) => 283
    | (A.RiscV64, A.Abs32) => 1
    | (A.RiscV64, A.Abs64) => 2
    | (A.RiscV64, A.RiscVCall) => 19
    | (A.PowerPC64, A.Abs32) => 1
    | (A.PowerPC64, A.Ppc64Rel24) => 10
    | (A.PowerPC64, A.Abs64) => 38
    | _ => E.fail (E.InvalidRelocation, "ELF-RELOC", "cannot map relocation kind for target arch")

  fun parseNotes (ord : Binary.order, v : Word8Vector.vector) : note list =
    let
      val n = Word8Vector.length v
      fun align4 x = ((x + 3) div 4) * 4
      fun lp (off, acc) =
        if off + 12 > n then List.rev acc
        else
          let
            val namesz = Option.getOpt (Binary.u32ToInt (Binary.getU32 ord (v, off)), 0)
            val descsz = Option.getOpt (Binary.u32ToInt (Binary.getU32 ord (v, off + 4)), 0)
            val ntype = Binary.getU32 ord (v, off + 8)
            val nameOff = off + 12
            val descOff = nameOff + align4 namesz
            val nextOff = descOff + align4 descsz
          in
            if descOff > n orelse descOff + descsz > n then List.rev acc
            else
              let
                val nm =
                  if namesz = 0 then ""
                  else
                    let val raw = subVec (v, nameOff, namesz)
                        val l = Word8Vector.length raw
                        val trimmed = if l > 0 andalso Word8Vector.sub (raw, l - 1) = 0w0 then l - 1 else l
                    in Byte.bytesToString (subVec (raw, 0, trimmed)) end
                val desc = subVec (v, descOff, descsz)
              in lp (nextOff, {name = nm, noteType = ntype, desc = desc} :: acc) end
          end
    in lp (0, []) end

  fun encodeNote ({name, noteType, desc} : note) : Word8Vector.vector =
    let
      val nameB = Byte.stringToBytes (name ^ "\000")
      val b = ByteBuf.new (12 + Word8Vector.length nameB + Word8Vector.length desc + 8)
      val () = (
        ByteBuf.pushU32LE (b, Word32.fromInt (Word8Vector.length nameB));
        ByteBuf.pushU32LE (b, Word32.fromInt (Word8Vector.length desc));
        ByteBuf.pushU32LE (b, noteType);
        ByteBuf.pushBytes (b, nameB);
        ByteBuf.padAlign (b, 4);
        ByteBuf.pushBytes (b, desc);
        ByteBuf.padAlign (b, 4)
      )
    in ByteBuf.toVector b end

  fun parse (lim : BinfmtLimits.limits) (v : Word8Vector.vector) : elf =
    let
      val n = Word8Vector.length v
      val () =
        if n > #maxFileBytes lim then E.fail (E.LimitExceeded, "ELF-SIZE", "ELF exceeds maxFileBytes")
        else if not (isElf v) orelse n < 52 then E.failAt (E.InvalidMagic, "ELF-MAG", SOME 0, "invalid ELF magic or truncated header")
        else ()
      val width =
        case Word8.toInt (Word8Vector.sub (v, 4)) of
          1 => A.Bits32 | 2 => A.Bits64
        | c => E.failAt (E.InvalidHeader, "ELF-CLASS", SOME 4, "invalid EI_CLASS " ^ Int.toString c)
      val ord =
        case Word8.toInt (Word8Vector.sub (v, 5)) of
          1 => Binary.LittleEndian | 2 => Binary.BigEndian
        | d => E.failAt (E.InvalidHeader, "ELF-DATA", SOME 5, "invalid EI_DATA " ^ Int.toString d)
      val is64 = (width = A.Bits64)
      val () = if is64 andalso n < 64 then E.failAt (E.TruncatedData, "ELF-HDR64", SOME 0, "truncated ELF64 header") else ()
      val osAbi = Word8.toInt (Word8Vector.sub (v, 7))
      val abiVer = Word8.toInt (Word8Vector.sub (v, 8))
      val eType =
        case Binary.getU16 ord (v, 16) of
          0 => EtNone | 1 => EtRel | 2 => EtExec | 3 => EtDyn | 4 => EtCore | k => EtOther k
      val mach = Binary.getU16 ord (v, 18)
      val arch = machineToArch (mach, width)
      fun rdWord off = if is64 then Binary.getU64 ord (v, off) else Word32.toLargeInt (Binary.getU32 ord (v, off))
      val (entry, phoff, shoff, flags, phentsize, phnum0, shentsize, shnum0, shstrndx0) =
        if is64 then
          (Binary.getU64 ord (v, 24), Binary.getU64 ord (v, 32), Binary.getU64 ord (v, 40),
           Binary.getU32 ord (v, 48), Binary.getU16 ord (v, 54), Binary.getU16 ord (v, 56),
           Binary.getU16 ord (v, 58), Binary.getU16 ord (v, 60), Binary.getU16 ord (v, 62))
        else
          (Word32.toLargeInt (Binary.getU32 ord (v, 24)),
           Word32.toLargeInt (Binary.getU32 ord (v, 28)),
           Word32.toLargeInt (Binary.getU32 ord (v, 32)),
           Binary.getU32 ord (v, 36), Binary.getU16 ord (v, 42), Binary.getU16 ord (v, 44),
           Binary.getU16 ord (v, 46), Binary.getU16 ord (v, 48), Binary.getU16 ord (v, 50))

      val () =
        if phnum0 > #maxSegments lim then E.fail (E.LimitExceeded, "ELF-PHNUM", "phnum exceeds maxSegments")
        else ()
      val phdrs =
        if phnum0 = 0 orelse phoff = IntInf.fromInt 0 then []
        else
          let
            val pStart = if IntInf.> (phoff, IntInf.fromInt n) then E.fail (E.TruncatedData, "ELF-PHOFF", "phoff beyond EOF") else IntInf.toInt phoff
            val need = pStart + phnum0 * phentsize
            val () = if need > n orelse (is64 andalso phentsize < 56) orelse (not is64 andalso phentsize < 32) then E.fail (E.TruncatedData, "ELF-PHTBL", "truncated program headers") else ()
          in
            List.tabulate (phnum0, fn i =>
              let val o1 = pStart + i * phentsize
              in
                if is64 then {
                  pType = Binary.getU32 ord (v, o1), flags = Binary.getU32 ord (v, o1 + 4),
                  offset = Binary.getU64 ord (v, o1 + 8), vaddr = Binary.getU64 ord (v, o1 + 16),
                  paddr = Binary.getU64 ord (v, o1 + 24), filesz = Binary.getU64 ord (v, o1 + 32),
                  memsz = Binary.getU64 ord (v, o1 + 40), align = Binary.getU64 ord (v, o1 + 48)
                } else {
                  pType = Binary.getU32 ord (v, o1), offset = Word32.toLargeInt (Binary.getU32 ord (v, o1 + 4)),
                  vaddr = Word32.toLargeInt (Binary.getU32 ord (v, o1 + 8)), paddr = Word32.toLargeInt (Binary.getU32 ord (v, o1 + 12)),
                  filesz = Word32.toLargeInt (Binary.getU32 ord (v, o1 + 16)), memsz = Word32.toLargeInt (Binary.getU32 ord (v, o1 + 20)),
                  flags = Binary.getU32 ord (v, o1 + 24), align = Word32.toLargeInt (Binary.getU32 ord (v, o1 + 28))
                }
              end)
          end

      (* Resolve extended shnum / shstrndx via section 0 if needed *)
      val (shnum, shstrndx) =
        if shoff = IntInf.fromInt 0 orelse (shnum0 = 0 andalso (IntInf.>= (shoff, IntInf.fromInt n) orelse shentsize < 40)) then
          (0, 0)
        else
          let
            val s0 = IntInf.toInt shoff
            val realNum =
              if shnum0 = 0 then IntInf.toInt (if is64 then Binary.getU64 ord (v, s0 + 32) else Word32.toLargeInt (Binary.getU32 ord (v, s0 + 20)))
              else shnum0
            val realStr =
              if shstrndx0 = 0xFFFF then Option.getOpt (Binary.u32ToInt (Binary.getU32 ord (v, s0 + (if is64 then 40 else 24))), 0)
              else shstrndx0
          in (realNum, realStr) end

      val () = if shnum > #maxSections lim then E.fail (E.LimitExceeded, "ELF-SHNUM", "shnum exceeds maxSections") else ()

      val rawSections =
        if shnum = 0 orelse shoff = IntInf.fromInt 0 then []
        else
          let
            val sStart = if IntInf.> (shoff, IntInf.fromInt n) then E.fail (E.TruncatedData, "ELF-SHOFF", "shoff beyond EOF") else IntInf.toInt shoff
            val minEnt = if is64 then 64 else 40
            val () = if shentsize < minEnt orelse sStart + shnum * shentsize > n then E.fail (E.TruncatedData, "ELF-SHTBL", "truncated section headers") else ()
          in
            List.tabulate (shnum, fn i =>
              let
                val o1 = sStart + i * shentsize
                val nameOff = Option.getOpt (Binary.u32ToInt (Binary.getU32 ord (v, o1)), 0)
                val shType = Binary.getU32 ord (v, o1 + 4)
                val (shFlags, shAddr, shOff, shSize, shLink, shInfo, shAlign, shEnt) =
                  if is64 then
                    (Binary.getU64 ord (v, o1 + 8), Binary.getU64 ord (v, o1 + 16),
                     Binary.getU64 ord (v, o1 + 24), Binary.getU64 ord (v, o1 + 32),
                     Option.getOpt (Binary.u32ToInt (Binary.getU32 ord (v, o1 + 40)), 0),
                     Option.getOpt (Binary.u32ToInt (Binary.getU32 ord (v, o1 + 44)), 0),
                     Binary.getU64 ord (v, o1 + 48), Binary.getU64 ord (v, o1 + 56))
                  else
                    (Word32.toLargeInt (Binary.getU32 ord (v, o1 + 8)), Word32.toLargeInt (Binary.getU32 ord (v, o1 + 12)),
                     Word32.toLargeInt (Binary.getU32 ord (v, o1 + 16)), Word32.toLargeInt (Binary.getU32 ord (v, o1 + 20)),
                     Option.getOpt (Binary.u32ToInt (Binary.getU32 ord (v, o1 + 24)), 0),
                     Option.getOpt (Binary.u32ToInt (Binary.getU32 ord (v, o1 + 28)), 0),
                     Word32.toLargeInt (Binary.getU32 ord (v, o1 + 32)), Word32.toLargeInt (Binary.getU32 ord (v, o1 + 36)))
                val secData =
                  if shType = shtNobits orelse shType = shtNull orelse shSize = IntInf.fromInt 0 then Word8Vector.fromList []
                  else if IntInf.> (IntInf.+ (shOff, shSize), IntInf.fromInt n) then
                    if #mode lim = BinfmtLimits.Strict then E.fail (E.TruncatedData, "ELF-SECDATA", "section extends past EOF")
                    else subVec (v, IntInf.toInt shOff, Int.max (0, n - IntInf.toInt shOff))
                  else subVec (v, IntInf.toInt shOff, IntInf.toInt shSize)
              in (nameOff, {index = i, name = "", shType = shType, flags = shFlags, addr = shAddr, offset = shOff, size = shSize, link = shLink, info = shInfo, addrAlign = shAlign, entSize = shEnt, data = secData}) end)
          end

      val shstrData =
        if shstrndx >= 0 andalso shstrndx < length rawSections then #data (#2 (List.nth (rawSections, shstrndx)))
        else Word8Vector.fromList []

      val sections : section list =
        List.map (fn (no, s) =>
          {index = #index s, name = readCString (shstrData, no), shType = #shType s, flags = #flags s,
           addr = #addr s, offset = #offset s, size = #size s, link = #link s, info = #info s,
           addrAlign = #addrAlign s, entSize = #entSize s, data = #data s}) rawSections
      val secVec = Vector.fromList sections

      fun parseSymSection (s : section) : symbol list =
        let
          val entSz = if is64 then 24 else 16
          val data = #data s
          val cnt = Int.min (#maxSymbols lim, Word8Vector.length data div entSz)
          val strData = if #link s >= 0 andalso #link s < Vector.length secVec then #data (Vector.sub (secVec, #link s)) else Word8Vector.fromList []
        in
          List.tabulate (cnt, fn i =>
            let
              val o1 = i * entSz
              val (nmOff, infoB, otherB, shndx, symVal, symSz) =
                if is64 then
                  (Option.getOpt (Binary.u32ToInt (Binary.getU32 ord (data, o1)), 0),
                   Word8.toInt (Word8Vector.sub (data, o1 + 4)),
                   Word8.toInt (Word8Vector.sub (data, o1 + 5)),
                   Binary.getU16 ord (data, o1 + 6),
                   Binary.getU64 ord (data, o1 + 8),
                   Binary.getU64 ord (data, o1 + 16))
                else
                  (Option.getOpt (Binary.u32ToInt (Binary.getU32 ord (data, o1)), 0),
                   Word8.toInt (Word8Vector.sub (data, o1 + 12)),
                   Word8.toInt (Word8Vector.sub (data, o1 + 13)),
                   Binary.getU16 ord (data, o1 + 14),
                   Word32.toLargeInt (Binary.getU32 ord (data, o1 + 4)),
                   Word32.toLargeInt (Binary.getU32 ord (data, o1 + 8)))
              val bind = case infoB div 16 of 0 => StbLocal | 1 => StbGlobal | 2 => StbWeak | k => StbOther k
              val stype = case infoB mod 16 of 0 => SttNotype | 1 => SttObject | 2 => SttFunc | 3 => SttSection | 4 => SttFile | 5 => SttCommon | 6 => SttTls | k => SttOther k
              val vis = case otherB mod 4 of 0 => StvDefault | 1 => StvInternal | 2 => StvHidden | _ => StvProtected
            in {index = i, name = readCString (strData, nmOff), bind = bind, symType = stype, visibility = vis, shndx = shndx, value = symVal, size = symSz} end)
        end

      val symbols =
        case List.find (fn s => #shType s = shtSymtab) sections of SOME s => parseSymSection s | NONE => []
      val dynSymbols =
        case List.find (fn s => #shType s = shtDynsym) sections of SOME s => parseSymSection s | NONE => []

      fun symNameFrom (symSecIdx : int, symIdx : int) : string =
        let
          val syms =
            if symSecIdx >= 0 andalso symSecIdx < Vector.length secVec andalso #shType (Vector.sub (secVec, symSecIdx)) = shtDynsym then dynSymbols
            else symbols
        in
          if symIdx >= 0 andalso symIdx < length syms then #name (List.nth (syms, symIdx)) else ""
        end

      val relocations =
        List.concat (List.mapPartial (fn s =>
          if #shType s = shtRela orelse #shType s = shtRel then
            let
              val isRela = (#shType s = shtRela)
              val entSz = if is64 then (if isRela then 24 else 16) else (if isRela then 12 else 8)
              val data = #data s
              val cnt = Int.min (#maxRelocations lim, Word8Vector.length data div entSz)
            in
              SOME (List.tabulate (cnt, fn i =>
                let
                  val o1 = i * entSz
                  val (rOff, rSym, rType, rAdd) =
                    if is64 then
                      let
                        val off = Binary.getU64 ord (data, o1)
                        val info64 = Binary.getU64 ord (data, o1 + 8)
                        val symI = IntInf.toInt (IntInf.div (info64, IntInf.pow (IntInf.fromInt 2, 32)))
                        val tp = IntInf.toInt (IntInf.mod (info64, IntInf.pow (IntInf.fromInt 2, 32)))
                        val add = if isRela then Binary.getI64LE (data, o1 + 16) else IntInf.fromInt 0
                        val addOrd = if isRela then (case ord of Binary.LittleEndian => Binary.getI64LE (data, o1 + 16) | Binary.BigEndian => Binary.getI64BE (data, o1 + 16)) else IntInf.fromInt 0
                      in (off, symI, tp, addOrd) end
                    else
                      let
                        val off = Word32.toLargeInt (Binary.getU32 ord (data, o1))
                        val infoW = Binary.getU32 ord (data, o1 + 4)
                        val symI = Word32.toInt (Word32.>> (infoW, 0w8))
                        val tp = Word32.toInt (Word32.andb (infoW, 0wxFF))
                        val add = if isRela then Int32.toLarge (Binary.getI32 ord (data, o1 + 8)) else IntInf.fromInt 0
                      in (off, symI, tp, add) end
                in {
                  sectionIndex = #index s, targetSectionIndex = #info s, offset = rOff,
                  symIndex = rSym, symName = symNameFrom (#link s, rSym),
                  rawType = rType, kind = relocKindFromElf (arch, rType), addend = rAdd
                } end))
            end
          else NONE) sections)

      val dynamic =
        case List.find (fn s => #shType s = shtDynamic) sections of
          NONE => []
        | SOME ds =>
            let
              val entSz = if is64 then 16 else 8
              val data = #data ds
              val strData = if #link ds >= 0 andalso #link ds < Vector.length secVec then #data (Vector.sub (secVec, #link ds)) else Word8Vector.fromList []
              val cnt = Word8Vector.length data div entSz
              fun lp (i, acc) =
                if i >= cnt then List.rev acc
                else
                  let
                    val o1 = i * entSz
                    val tag = if is64 then (case ord of Binary.LittleEndian => Binary.getI64LE (data, o1) | Binary.BigEndian => Binary.getI64BE (data, o1)) else Int32.toLarge (Binary.getI32 ord (data, o1))
                    val vl = if is64 then Binary.getU64 ord (data, o1 + 8) else Word32.toLargeInt (Binary.getU32 ord (data, o1 + 4))
                    val strOpt =
                      if tag = IntInf.fromInt 1 orelse tag = IntInf.fromInt 14 orelse tag = IntInf.fromInt 15 orelse tag = IntInf.fromInt 29 then
                        SOME (readCString (strData, IntInf.toInt vl))
                      else NONE
                  in if tag = IntInf.fromInt 0 then List.rev acc else lp (i + 1, {tag = tag, value = vl, strValue = strOpt} :: acc) end
            in lp (0, []) end

      val notes =
        List.concat (List.mapPartial (fn s => if #shType s = shtNote then SOME (parseNotes (ord, #data s)) else NONE) sections)

      val interp =
        case List.find (fn p => #pType p = ptInterp) phdrs of
          SOME p => SOME (readCString (v, IntInf.toInt (#offset p)))
        | NONE => NONE

      val hdr : header = {
        width = width, endian = ord, osAbi = osAbi, abiVersion = abiVer,
        elfType = eType, arch = arch, machine = mach, entry = entry,
        phoff = phoff, shoff = shoff, flags = flags, phnum = length phdrs,
        shnum = length sections, shstrndx = shstrndx
      }
    in {
      header = hdr, phdrs = phdrs, sections = sections, symbols = symbols,
      dynSymbols = dynSymbols, relocations = relocations, dynamic = dynamic,
      notes = notes, interp = interp
    } end

  fun findSection (name, e : elf) = List.find (fn s => #name s = name) (#sections e)

  fun sectionDataDecompressed (lim : BinfmtLimits.limits) (e : elf, s : section) : Word8Vector.vector =
    let
      val fl = #flags s
      val isComp = IntInf.mod (IntInf.div (fl, shfCompressed), IntInf.fromInt 2) = IntInf.fromInt 1
    in
      if not isComp then #data s
      else
        let
          val ord = #endian (#header e)
          val is64 = (#width (#header e) = A.Bits64)
          val raw = #data s
          val hdrLen = if is64 then 24 else 12
          val () = if Word8Vector.length raw < hdrLen then E.fail (E.TruncatedData, "ELF-CHDR", "truncated SHF_COMPRESSED header") else ()
          val chType = Binary.getU32 ord (raw, 0)
          val payload = subVec (raw, hdrLen, Word8Vector.length raw - hdrLen)
        in
          if chType = 0w1 then
            Zlib.decompressWithLimit (SOME (#maxDecompressedBytes lim)) payload
            handle _ => E.fail (E.InvalidSection, "ELF-ZLIB", "failed to decompress ZLIB SHF_COMPRESSED section")
          else if chType = 0w2 then
            Zstd.decompressWith {maxOutput = SOME (IntInf.fromInt (#maxDecompressedBytes lim)), maxWindowBytes = SOME (IntInf.fromInt 8388608), multiFrame = false} payload
            handle _ => E.fail (E.InvalidSection, "ELF-ZSTD", "failed to decompress ZSTD SHF_COMPRESSED section")
          else E.fail (E.UnsupportedFormat, "ELF-COMP", "unsupported ELF compression algorithm")
        end
    end

  fun buildId (e : elf) : Word8Vector.vector option =
    case List.find (fn n => #name n = "GNU" andalso #noteType n = 0w3) (#notes e) of
      SOME n => SOME (#desc n)
    | NONE => NONE

  fun vaddrToOffset (e : elf, vaddr : IntInf.int) : IntInf.int option =
    case List.find (fn p =>
      #pType p = ptLoad
      andalso IntInf.>= (vaddr, #vaddr p)
      andalso IntInf.< (vaddr, IntInf.+ (#vaddr p, #filesz p))) (#phdrs e) of
      SOME p => SOME (IntInf.+ (#offset p, IntInf.- (vaddr, #vaddr p)))
    | NONE => NONE

  fun neededLibs (e : elf) : string list =
    List.mapPartial (fn d => if #tag d = IntInf.fromInt 1 then #strValue d else NONE) (#dynamic e)

  (* ---- Shared Writer Helpers ---- *)

  fun symBindCode StbLocal = 0 | symBindCode StbGlobal = 1 | symBindCode StbWeak = 2 | symBindCode (StbOther k) = k
  fun symTypeCode SttNotype = 0 | symTypeCode SttObject = 1 | symTypeCode SttFunc = 2 | symTypeCode SttSection = 3
    | symTypeCode SttFile = 4 | symTypeCode SttCommon = 5 | symTypeCode SttTls = 6 | symTypeCode (SttOther k) = k
  fun symVisCode StvDefault = 0 | symVisCode StvInternal = 1 | symVisCode StvHidden = 2 | symVisCode StvProtected = 3

  fun buildStrtab (names : string list) : Word8Vector.vector * (string -> int) =
    let
      val buf = ByteBuf.new 128
      val () = ByteBuf.pushByte (buf, 0w0)
      val tbl = ref ([] : (string * int) list)
      fun add s =
        if s = "" then ()
        else
          case List.find (fn (k, _) => k = s) (!tbl) of
            SOME _ => ()
          | NONE =>
              let val off = ByteBuf.length buf
              in tbl := (s, off) :: !tbl; ByteBuf.pushString (buf, s); ByteBuf.pushByte (buf, 0w0) end
      val () = List.app add names
      val mapList = !tbl
      fun lookup s =
        if s = "" then 0
        else Option.getOpt (Option.map #2 (List.find (fn (k, _) => k = s) mapList), 0)
    in (ByteBuf.toVector buf, lookup) end

  fun pushShdr (is64, ord, buf, {nameOff, shType, flags, addr, offset, size, link, info, addrAlign, entSize}) =
    if is64 then (
      ByteBuf.pushU32 ord (buf, Word32.fromInt nameOff);
      ByteBuf.pushU32 ord (buf, shType);
      ByteBuf.pushU64 ord (buf, flags);
      ByteBuf.pushU64 ord (buf, addr);
      ByteBuf.pushU64 ord (buf, offset);
      ByteBuf.pushU64 ord (buf, size);
      ByteBuf.pushU32 ord (buf, Word32.fromInt link);
      ByteBuf.pushU32 ord (buf, Word32.fromInt info);
      ByteBuf.pushU64 ord (buf, addrAlign);
      ByteBuf.pushU64 ord (buf, entSize)
    ) else (
      ByteBuf.pushU32 ord (buf, Word32.fromInt nameOff);
      ByteBuf.pushU32 ord (buf, shType);
      ByteBuf.pushU32 ord (buf, Word32.fromLargeInt flags);
      ByteBuf.pushU32 ord (buf, Word32.fromLargeInt addr);
      ByteBuf.pushU32 ord (buf, Word32.fromLargeInt offset);
      ByteBuf.pushU32 ord (buf, Word32.fromLargeInt size);
      ByteBuf.pushU32 ord (buf, Word32.fromInt link);
      ByteBuf.pushU32 ord (buf, Word32.fromInt info);
      ByteBuf.pushU32 ord (buf, Word32.fromLargeInt addrAlign);
      ByteBuf.pushU32 ord (buf, Word32.fromLargeInt entSize)
    )

  fun encodeSymtab (is64, ord, secIndexOf : string -> int, syms : obj_symbol list) : Word8Vector.vector * Word8Vector.vector * int * (string -> int) =
    let
      (* ELF mandates ALL STB_LOCAL symbols come first; symbol 0 is always STN_UNDEF *)
      val locals = List.filter (fn s => #bind s = StbLocal) syms
      val nonLocals = List.filter (fn s => #bind s <> StbLocal) syms
      val ordered = locals @ nonLocals
      val firstNonLocal = 1 + length locals
      val (strtabV, strOff) = buildStrtab (List.map #name ordered)
      val symBuf = ByteBuf.new ((1 + length ordered) * (if is64 then 24 else 16))
      val () = ByteBuf.pushZeros (symBuf, if is64 then 24 else 16) (* STN_UNDEF *)
      val idxMap = ref ([] : (string * int) list)
      fun pushOne (idx, s : obj_symbol) =
        let
          val nm = strOff (#name s)
          val infoB = symBindCode (#bind s) * 16 + symTypeCode (#symType s)
          val visB = symVisCode (#visibility s)
          val shndx = case #sectionName s of NONE => 0 | SOME sn => secIndexOf sn
        in
          idxMap := (#name s, idx) :: !idxMap;
          if is64 then (
            ByteBuf.pushU32 ord (symBuf, Word32.fromInt nm);
            ByteBuf.pushIntByte (symBuf, infoB);
            ByteBuf.pushIntByte (symBuf, visB);
            ByteBuf.pushU16 ord (symBuf, shndx);
            ByteBuf.pushU64 ord (symBuf, #value s);
            ByteBuf.pushU64 ord (symBuf, #size s)
          ) else (
            ByteBuf.pushU32 ord (symBuf, Word32.fromInt nm);
            ByteBuf.pushU32 ord (symBuf, Word32.fromLargeInt (#value s));
            ByteBuf.pushU32 ord (symBuf, Word32.fromLargeInt (#size s));
            ByteBuf.pushIntByte (symBuf, infoB);
            ByteBuf.pushIntByte (symBuf, visB);
            ByteBuf.pushU16 ord (symBuf, shndx)
          )
        end
      fun lp (_, []) = () | lp (i, s :: ss) = (pushOne (i, s); lp (i + 1, ss))
      val () = lp (1, ordered)
      val imap = !idxMap
      fun symIdx nm = Option.getOpt (Option.map #2 (List.find (fn (k, _) => k = nm) imap), 0)
    in (ByteBuf.toVector symBuf, strtabV, firstNonLocal, symIdx) end

  (* ---- Linkable ET_REL Object Writer ---- *)

  fun encodeObject {target : A.target, sections : obj_section list, symbols : obj_symbol list, relocations : obj_reloc list} : Word8Vector.vector =
    let
      val is64 = (#width target = A.Bits64)
      val ord = #endian target
      val arch = #arch target
      val hasGnuStack = List.exists (fn s => #name s = ".note.GNU-stack") sections
      val userSecs =
        if hasGnuStack then sections
        else sections @ [{name = ".note.GNU-stack", shType = shtProgbits, flags = IntInf.fromInt 0, addrAlign = IntInf.fromInt 1, entSize = IntInf.fromInt 0, data = Word8Vector.fromList []}]

      (* Ensure every relocation target symbol exists in symbols (adding UNDEF globals if needed) *)
      val allSyms =
        let
          fun addMissing (r : obj_reloc, acc) =
            if List.exists (fn s => #name s = #symName r) acc then acc
            else acc @ [{name = #symName r, bind = StbGlobal, symType = SttNotype, visibility = StvDefault, sectionName = NONE, value = IntInf.fromInt 0, size = IntInf.fromInt 0}]
        in List.foldl addMissing symbols relocations end

      (* Section index mapping: 0=NULL, 1..N=userSecs, N+1=.strtab, N+2=.symtab, N+3..=.rela.*, last=.shstrtab *)
      fun userSecIdx nm =
        let fun lp (_, []) = 0 | lp (i, s :: ss) = if #name s = nm then i else lp (i + 1, ss)
        in lp (1, userSecs) end

      val nUser = length userSecs
      val strtabIdx = nUser + 1
      val symtabIdx = nUser + 2
      val (symtabV, strtabV, firstNonLocal, symIdx) = encodeSymtab (is64, ord, userSecIdx, allSyms)

      (* Group relocations by target section name *)
      val relaSecs =
        List.mapPartial (fn s =>
          let val rs = List.filter (fn r => #sectionName r = #name s) relocations
          in
            if null rs then NONE
            else
              let
                val useRela = is64 orelse arch <> A.X86
                val b = ByteBuf.new (length rs * (if is64 then 24 else 12))
                val () = List.app (fn r =>
                  let
                    val si = symIdx (#symName r)
                    val rt = relocKindToElf (arch, #kind r)
                  in
                    if is64 then (
                      ByteBuf.pushU64 ord (b, #offset r);
                      ByteBuf.pushU64 ord (b, IntInf.+ (IntInf.* (IntInf.fromInt si, IntInf.pow (IntInf.fromInt 2, 32)), IntInf.fromInt rt));
                      ByteBuf.pushU64 ord (b, #addend r)
                    ) else (
                      ByteBuf.pushU32 ord (b, Word32.fromLargeInt (#offset r));
                      ByteBuf.pushU32 ord (b, Word32.orb (Word32.<< (Word32.fromInt si, 0w8), Word32.fromInt (rt mod 256)));
                      if useRela then ByteBuf.pushU32 ord (b, Word32.fromLargeInt (#addend r)) else ()
                    )
                  end) rs
              in
                SOME {
                  name = (if useRela then ".rela" else ".rel") ^ #name s,
                  shType = if useRela then shtRela else shtRel,
                  flags = shfInfoLink,
                  addrAlign = IntInf.fromInt (if is64 then 8 else 4),
                  entSize = IntInf.fromInt (if is64 then 24 else if useRela then 12 else 8),
                  link = symtabIdx,
                  info = userSecIdx (#name s),
                  data = ByteBuf.toVector b
                }
              end
          end) userSecs

      val shstrtabIdx = symtabIdx + 1 + length relaSecs
      val allNames =
        List.map #name userSecs @ [".strtab", ".symtab"] @ List.map #name relaSecs @ [".shstrtab"]
      val (shstrtabV, shNameOff) = buildStrtab allNames

      val buf = ByteBuf.new 1024
      val ehdrSize = if is64 then 64 else 52
      val shentSize = if is64 then 64 else 40
      val () = ByteBuf.pushZeros (buf, ehdrSize)

      val shdrEntriesRev = ref ([] : {nameOff : int, shType : Word32.word, flags : IntInf.int, addr : IntInf.int, offset : IntInf.int, size : IntInf.int, link : int, info : int, addrAlign : IntInf.int, entSize : IntInf.int} list)
      val () = shdrEntriesRev := {nameOff = 0, shType = shtNull, flags = IntInf.fromInt 0, addr = IntInf.fromInt 0, offset = IntInf.fromInt 0, size = IntInf.fromInt 0, link = 0, info = 0, addrAlign = IntInf.fromInt 0, entSize = IntInf.fromInt 0} :: !shdrEntriesRev

      fun emitSec (nm, shType, flags, align, entSz, link, info, data) =
        let
          val al = Int.max (1, IntInf.toInt align)
          val () = if shType <> shtNobits then ByteBuf.padAlign (buf, al) else ()
          val off = ByteBuf.length buf
          val () = if shType <> shtNobits then ByteBuf.pushBytes (buf, data) else ()
        in
          shdrEntriesRev := {
            nameOff = shNameOff nm, shType = shType, flags = flags, addr = IntInf.fromInt 0,
            offset = IntInf.fromInt off, size = IntInf.fromInt (Word8Vector.length data),
            link = link, info = info, addrAlign = align, entSize = entSz
          } :: !shdrEntriesRev
        end

      val () = List.app (fn s => emitSec (#name s, #shType s, #flags s, #addrAlign s, #entSize s, 0, 0, #data s)) userSecs
      val () = emitSec (".strtab", shtStrtab, IntInf.fromInt 0, IntInf.fromInt 1, IntInf.fromInt 0, 0, 0, strtabV)
      val () = emitSec (".symtab", shtSymtab, IntInf.fromInt 0, IntInf.fromInt (if is64 then 8 else 4), IntInf.fromInt (if is64 then 24 else 16), strtabIdx, firstNonLocal, symtabV)
      val () = List.app (fn r => emitSec (#name r, #shType r, #flags r, #addrAlign r, #entSize r, #link r, #info r, #data r)) relaSecs
      val () = emitSec (".shstrtab", shtStrtab, IntInf.fromInt 0, IntInf.fromInt 1, IntInf.fromInt 0, 0, 0, shstrtabV)

      val () = ByteBuf.padAlign (buf, if is64 then 8 else 4)
      val shoff = ByteBuf.length buf
      val shdrs = List.rev (!shdrEntriesRev)
      val () = List.app (fn sh => pushShdr (is64, ord, buf, sh)) shdrs

      (* Patch ELF header at offset 0 *)
      val hBuf = ByteBuf.new ehdrSize
      val () = (
        ByteBuf.pushByte (hBuf, 0wx7F); ByteBuf.pushString (hBuf, "ELF");
        ByteBuf.pushIntByte (hBuf, if is64 then 2 else 1);
        ByteBuf.pushIntByte (hBuf, case ord of Binary.LittleEndian => 1 | Binary.BigEndian => 2);
        ByteBuf.pushIntByte (hBuf, 1); ByteBuf.pushZeros (hBuf, 9);
        ByteBuf.pushU16 ord (hBuf, 1); (* ET_REL *)
        ByteBuf.pushU16 ord (hBuf, archToMachine arch);
        ByteBuf.pushU32 ord (hBuf, 0w1);
        if is64 then (
          ByteBuf.pushU64 ord (hBuf, IntInf.fromInt 0); (* entry *)
          ByteBuf.pushU64 ord (hBuf, IntInf.fromInt 0); (* phoff *)
          ByteBuf.pushU64 ord (hBuf, IntInf.fromInt shoff);
          ByteBuf.pushU32 ord (hBuf, 0w0); (* flags *)
          ByteBuf.pushU16 ord (hBuf, ehdrSize);
          ByteBuf.pushU16 ord (hBuf, 0); ByteBuf.pushU16 ord (hBuf, 0);
          ByteBuf.pushU16 ord (hBuf, shentSize);
          ByteBuf.pushU16 ord (hBuf, length shdrs);
          ByteBuf.pushU16 ord (hBuf, shstrtabIdx)
        ) else (
          ByteBuf.pushU32 ord (hBuf, 0w0);
          ByteBuf.pushU32 ord (hBuf, 0w0);
          ByteBuf.pushU32 ord (hBuf, Word32.fromInt shoff);
          ByteBuf.pushU32 ord (hBuf, 0w0);
          ByteBuf.pushU16 ord (hBuf, ehdrSize);
          ByteBuf.pushU16 ord (hBuf, 0); ByteBuf.pushU16 ord (hBuf, 0);
          ByteBuf.pushU16 ord (hBuf, shentSize);
          ByteBuf.pushU16 ord (hBuf, length shdrs);
          ByteBuf.pushU16 ord (hBuf, shstrtabIdx)
        )
      )
      val hdrVec = ByteBuf.toVector hBuf
      val () =
        let fun cp i = if i >= ehdrSize then () else (ByteBuf.update (buf, i, Word8Vector.sub (hdrVec, i)); cp (i + 1))
        in cp 0 end
    in ByteBuf.toVector buf end

  (* ---- Standalone Runnable Static ELF64 Executable Writer ---- *)

  fun encodeExecutable {target : A.target, baseAddr : IntInf.int, entryOffset : IntInf.int, code : Word8Vector.vector, rodata : Word8Vector.vector, data : Word8Vector.vector, symbols : obj_symbol list, extraSections : obj_section list} : Word8Vector.vector =
    let
      val ord = #endian target
      val page = 4096
      val hasData = Word8Vector.length data > 0
      val hasRodata = Word8Vector.length rodata > 0
      val phnum = if hasData then 2 else 1
      val textOff = page
      val textVaddr = IntInf.+ (baseAddr, IntInf.fromInt textOff)
      val entryAddr = IntInf.+ (textVaddr, entryOffset)

      val buf = ByteBuf.new 8192
      val () = ByteBuf.pushZeros (buf, textOff)
      val () = ByteBuf.pushBytes (buf, code)
      val rodataOff =
        if hasRodata then (ByteBuf.padAlign (buf, 16); let val o1 = ByteBuf.length buf in ByteBuf.pushBytes (buf, rodata); o1 end)
        else ByteBuf.length buf
      val rxEnd = ByteBuf.length buf

      val (dataOff, dataVaddr) =
        if hasData then
          (ByteBuf.padAlign (buf, page);
           let val o1 = ByteBuf.length buf
           in ByteBuf.pushBytes (buf, data); (o1, IntInf.+ (baseAddr, IntInf.fromInt o1)) end)
        else (rxEnd, IntInf.+ (baseAddr, IntInf.fromInt rxEnd))

      (* Optional extra debug sections + symtab/strtab/shstrtab after loadable segments *)
      val extraWithOffs =
        List.map (fn s =>
          let val al = Int.max (1, IntInf.toInt (#addrAlign s))
              val () = ByteBuf.padAlign (buf, al)
              val off = ByteBuf.length buf
              val () = ByteBuf.pushBytes (buf, #data s)
          in (s, off) end) extraSections

      val textIdx = 1
      val roIdx = if hasRodata then 2 else 0
      val dataIdx = if hasData then (if hasRodata then 3 else 2) else 0
      val extraStartIdx = 1 + (if hasRodata then 1 else 0) + (if hasData then 1 else 0) + 1
      fun secIdxOf nm =
        if nm = ".text" then textIdx
        else if nm = ".rodata" andalso hasRodata then roIdx
        else if nm = ".data" andalso hasData then dataIdx
        else 0
      val (symtabV, strtabV, firstNonLocal, _) = encodeSymtab (true, ord, secIdxOf, symbols)
      val strOff = (ByteBuf.padAlign (buf, 1); let val o1 = ByteBuf.length buf in ByteBuf.pushBytes (buf, strtabV); o1 end)
      val symOff = (ByteBuf.padAlign (buf, 8); let val o1 = ByteBuf.length buf in ByteBuf.pushBytes (buf, symtabV); o1 end)

      val allNames =
        [".text"] @ (if hasRodata then [".rodata"] else []) @ (if hasData then [".data"] else [])
        @ List.map #name extraSections @ [".strtab", ".symtab", ".shstrtab"]
      val (shstrV, shNameOff) = buildStrtab allNames
      val shstrOff = (ByteBuf.padAlign (buf, 1); let val o1 = ByteBuf.length buf in ByteBuf.pushBytes (buf, shstrV); o1 end)

      val () = ByteBuf.padAlign (buf, 8)
      val shoff = ByteBuf.length buf
      val strIdx = extraStartIdx + length extraSections
      val symIdx = strIdx + 1
      val shstrIdx = symIdx + 1

      val shdrs =
        [{nameOff = 0, shType = shtNull, flags = IntInf.fromInt 0, addr = IntInf.fromInt 0, offset = IntInf.fromInt 0, size = IntInf.fromInt 0, link = 0, info = 0, addrAlign = IntInf.fromInt 0, entSize = IntInf.fromInt 0},
         {nameOff = shNameOff ".text", shType = shtProgbits, flags = IntInf.+ (shfAlloc, shfExecInstr), addr = textVaddr, offset = IntInf.fromInt textOff, size = IntInf.fromInt (Word8Vector.length code), link = 0, info = 0, addrAlign = IntInf.fromInt 16, entSize = IntInf.fromInt 0}]
        @ (if hasRodata then [{nameOff = shNameOff ".rodata", shType = shtProgbits, flags = shfAlloc, addr = IntInf.+ (baseAddr, IntInf.fromInt rodataOff), offset = IntInf.fromInt rodataOff, size = IntInf.fromInt (Word8Vector.length rodata), link = 0, info = 0, addrAlign = IntInf.fromInt 16, entSize = IntInf.fromInt 0}] else [])
        @ (if hasData then [{nameOff = shNameOff ".data", shType = shtProgbits, flags = IntInf.+ (shfAlloc, shfWrite), addr = dataVaddr, offset = IntInf.fromInt dataOff, size = IntInf.fromInt (Word8Vector.length data), link = 0, info = 0, addrAlign = IntInf.fromInt 16, entSize = IntInf.fromInt 0}] else [])
        @ List.map (fn (s, o1) => {nameOff = shNameOff (#name s), shType = #shType s, flags = #flags s, addr = IntInf.fromInt 0, offset = IntInf.fromInt o1, size = IntInf.fromInt (Word8Vector.length (#data s)), link = 0, info = 0, addrAlign = #addrAlign s, entSize = #entSize s}) extraWithOffs
        @ [{nameOff = shNameOff ".strtab", shType = shtStrtab, flags = IntInf.fromInt 0, addr = IntInf.fromInt 0, offset = IntInf.fromInt strOff, size = IntInf.fromInt (Word8Vector.length strtabV), link = 0, info = 0, addrAlign = IntInf.fromInt 1, entSize = IntInf.fromInt 0},
           {nameOff = shNameOff ".symtab", shType = shtSymtab, flags = IntInf.fromInt 0, addr = IntInf.fromInt 0, offset = IntInf.fromInt symOff, size = IntInf.fromInt (Word8Vector.length symtabV), link = strIdx, info = firstNonLocal, addrAlign = IntInf.fromInt 8, entSize = IntInf.fromInt 24},
           {nameOff = shNameOff ".shstrtab", shType = shtStrtab, flags = IntInf.fromInt 0, addr = IntInf.fromInt 0, offset = IntInf.fromInt shstrOff, size = IntInf.fromInt (Word8Vector.length shstrV), link = 0, info = 0, addrAlign = IntInf.fromInt 1, entSize = IntInf.fromInt 0}]
      val () = List.app (fn sh => pushShdr (true, ord, buf, sh)) shdrs

      (* Patch ELF64 header (offset 0) + PT_LOAD program headers (offset 64) *)
      val hBuf = ByteBuf.new (64 + phnum * 56)
      val () = (
        ByteBuf.pushByte (hBuf, 0wx7F); ByteBuf.pushString (hBuf, "ELF");
        ByteBuf.pushIntByte (hBuf, 2);
        ByteBuf.pushIntByte (hBuf, case ord of Binary.LittleEndian => 1 | Binary.BigEndian => 2);
        ByteBuf.pushIntByte (hBuf, 1); ByteBuf.pushZeros (hBuf, 9);
        ByteBuf.pushU16 ord (hBuf, 2); (* ET_EXEC *)
        ByteBuf.pushU16 ord (hBuf, archToMachine (#arch target));
        ByteBuf.pushU32 ord (hBuf, 0w1);
        ByteBuf.pushU64 ord (hBuf, entryAddr);
        ByteBuf.pushU64 ord (hBuf, IntInf.fromInt 64); (* phoff *)
        ByteBuf.pushU64 ord (hBuf, IntInf.fromInt shoff);
        ByteBuf.pushU32 ord (hBuf, 0w0);
        ByteBuf.pushU16 ord (hBuf, 64);
        ByteBuf.pushU16 ord (hBuf, 56); ByteBuf.pushU16 ord (hBuf, phnum);
        ByteBuf.pushU16 ord (hBuf, 64); ByteBuf.pushU16 ord (hBuf, length shdrs);
        ByteBuf.pushU16 ord (hBuf, shstrIdx);
        (* PT_LOAD 0: RX covering headers + code + rodata *)
        ByteBuf.pushU32 ord (hBuf, ptLoad); ByteBuf.pushU32 ord (hBuf, Word32.orb (pfR, pfX));
        ByteBuf.pushU64 ord (hBuf, IntInf.fromInt 0); ByteBuf.pushU64 ord (hBuf, baseAddr); ByteBuf.pushU64 ord (hBuf, baseAddr);
        ByteBuf.pushU64 ord (hBuf, IntInf.fromInt rxEnd); ByteBuf.pushU64 ord (hBuf, IntInf.fromInt rxEnd);
        ByteBuf.pushU64 ord (hBuf, IntInf.fromInt page);
        if hasData then (
          ByteBuf.pushU32 ord (hBuf, ptLoad); ByteBuf.pushU32 ord (hBuf, Word32.orb (pfR, pfW));
          ByteBuf.pushU64 ord (hBuf, IntInf.fromInt dataOff); ByteBuf.pushU64 ord (hBuf, dataVaddr); ByteBuf.pushU64 ord (hBuf, dataVaddr);
          ByteBuf.pushU64 ord (hBuf, IntInf.fromInt (Word8Vector.length data)); ByteBuf.pushU64 ord (hBuf, IntInf.fromInt (Word8Vector.length data));
          ByteBuf.pushU64 ord (hBuf, IntInf.fromInt page)
        ) else ()
      )
      val hdrVec = ByteBuf.toVector hBuf
      val () =
        let fun cp i = if i >= Word8Vector.length hdrVec then () else (ByteBuf.update (buf, i, Word8Vector.sub (hdrVec, i)); cp (i + 1))
        in cp 0 end
    in ByteBuf.toVector buf end

  fun setBuildId (bid : Word8Vector.vector, bytes : Word8Vector.vector) : Word8Vector.vector =
    let
      val e = parse BinfmtLimits.defaults bytes
      val hdr = #header e
      val target : A.target = {format = A.Elf, arch = #arch hdr, width = #width hdr, endian = #endian hdr, os = A.Linux}
      val keepSecs =
        List.mapPartial (fn s =>
          if #shType s = shtNull orelse #shType s = shtSymtab orelse #shType s = shtStrtab
             orelse #shType s = shtRela orelse #shType s = shtRel orelse #name s = ".note.gnu.build-id" then NONE
          else SOME {name = #name s, shType = #shType s, flags = #flags s, addrAlign = #addrAlign s, entSize = #entSize s, data = #data s}) (#sections e)
      val noteSec : obj_section = {
        name = ".note.gnu.build-id", shType = shtNote, flags = shfAlloc,
        addrAlign = IntInf.fromInt 4, entSize = IntInf.fromInt 0,
        data = encodeNote {name = "GNU", noteType = 0w3, desc = bid}
      }
      val secVec = Vector.fromList (#sections e)
      val syms =
        List.mapPartial (fn s =>
          if #index s = 0 then NONE
          else
            let val snOpt = if #shndx s > 0 andalso #shndx s < Vector.length secVec then SOME (#name (Vector.sub (secVec, #shndx s))) else NONE
            in SOME {name = #name s, bind = #bind s, symType = #symType s, visibility = #visibility s, sectionName = snOpt, value = #value s, size = #size s} end) (#symbols e)
      val rels =
        List.mapPartial (fn r =>
          if #targetSectionIndex r > 0 andalso #targetSectionIndex r < Vector.length secVec then
            SOME {sectionName = #name (Vector.sub (secVec, #targetSectionIndex r)), offset = #offset r, symName = #symName r, kind = #kind r, addend = #addend r}
          else NONE) (#relocations e)
    in encodeObject {target = target, sections = keepSecs @ [noteSec], symbols = syms, relocations = rels} end
end
