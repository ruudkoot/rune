(* Complete ELF32 & ELF64 (little- and big-endian) reader, SHF_COMPRESSED
   header reader, linkable ET_REL and standalone ET_EXEC writer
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
  val shtHash : Word32.word = 0w5
  val shtInitArray : Word32.word = 0w14
  val shtFiniArray : Word32.word = 0w15
  val shtPreinitArray : Word32.word = 0w16
  val shtGroup : Word32.word = 0w17
  val shtGnuHash : Word32.word = 0wx6FFFFFF6
  val shtGnuVerdef : Word32.word = 0wx6FFFFFFD
  val shtGnuVerneed : Word32.word = 0wx6FFFFFFE
  val shtGnuVersym : Word32.word = 0wx6FFFFFFF
  val shtX86_64Unwind : Word32.word = 0wx70000001

  val shfWrite = IntInf.fromInt 1
  val shfAlloc = IntInf.fromInt 2
  val shfExecInstr = IntInf.fromInt 4
  val shfMerge = IntInf.fromInt 16
  val shfStrings = IntInf.fromInt 32
  val shfInfoLink = IntInf.fromInt 64
  val shfCompressed = IntInf.fromInt 2048
  val shfGroup = IntInf.fromInt 512
  val shfTls = IntInf.fromInt 1024

  val shnUndef = 0
  val shnAbs = 0xFFF1
  val shnCommon = 0xFFF2

  val ptLoad : Word32.word = 0w1
  val ptDynamic : Word32.word = 0w2
  val ptInterp : Word32.word = 0w3
  val ptNote : Word32.word = 0w4
  val ptPhdr : Word32.word = 0w6
  val ptTls : Word32.word = 0w7
  val ptGnuEhFrame : Word32.word = 0wx6474E550
  val ptGnuStack : Word32.word = 0wx6474E551
  val ptGnuRelro : Word32.word = 0wx6474E552
  val ptGnuProperty : Word32.word = 0wx6474E553

  val pfX : Word32.word = 0w1
  val pfW : Word32.word = 0w2
  val pfR : Word32.word = 0w4

  val dtNull = IntInf.fromInt 0
  val dtNeeded = IntInf.fromInt 1
  val dtHash = IntInf.fromInt 4
  val dtStrtab = IntInf.fromInt 5
  val dtSymtab = IntInf.fromInt 6
  val dtRela = IntInf.fromInt 7
  val dtRelasz = IntInf.fromInt 8
  val dtRelaent = IntInf.fromInt 9
  val dtStrsz = IntInf.fromInt 10
  val dtSyment = IntInf.fromInt 11
  val dtInit = IntInf.fromInt 12
  val dtFini = IntInf.fromInt 13
  val dtSoname = IntInf.fromInt 14
  val dtDebug = IntInf.fromInt 21
  val dtInitArray = IntInf.fromInt 25
  val dtFiniArray = IntInf.fromInt 26
  val dtInitArraysz = IntInf.fromInt 27
  val dtFiniArraysz = IntInf.fromInt 28
  val dtFlags = IntInf.fromInt 30
  val dtPreinitArray = IntInf.fromInt 32
  val dtPreinitArraysz = IntInf.fromInt 33
  val dtGnuHash = Word32.toLargeInt 0wx6FFFFEF5
  val dtVersym = Word32.toLargeInt 0wx6FFFFFF0
  val dtRelacount = Word32.toLargeInt 0wx6FFFFFF9
  val dtFlags1 = Word32.toLargeInt 0wx6FFFFFFB
  val dtVerneed = Word32.toLargeInt 0wx6FFFFFFE
  val dtVerneednum = Word32.toLargeInt 0wx6FFFFFFF

  val zeroInf = IntInf.fromInt 0
  val pow32 = IntInf.pow (IntInf.fromInt 2, 32)
  val shnXindex = 0xFFFF
  val shnLoreserve = 0xFF00
  val shtSymtabShndx : Word32.word = 0w18

  fun isElf (v : Word8Vector.vector) : bool =
    Word8Vector.length v >= 4
    andalso Word8Vector.sub (v, 0) = 0wx7F
    andalso Word8Vector.sub (v, 1) = 0wx45
    andalso Word8Vector.sub (v, 2) = 0wx4C
    andalso Word8Vector.sub (v, 3) = 0wx46

  fun addFits (a : int, b : int, limit : int) : bool =
    a >= 0 andalso b >= 0 andalso a <= limit andalso b <= limit - a

  fun mulAddFits (base : int, count : int, stride : int, limit : int) : bool =
    base >= 0 andalso base <= limit andalso count >= 0 andalso stride >= 0
    andalso (stride = 0 orelse count <= (limit - base) div stride)

  fun subVec (v, s, len) =
    if len <= 0 orelse s < 0 orelse s >= Word8Vector.length v then Word8Vector.fromList []
    else Word8VectorSlice.vector (Word8VectorSlice.slice (v, s, SOME (Int.min (len, Word8Vector.length v - s))))

  fun readCStringBounded (v : Word8Vector.vector, off : int, limit : int) : string =
    let
      val hi = Int.min (limit, Word8Vector.length v)
      fun find i = if i >= hi orelse Word8Vector.sub (v, i) = 0w0 then i else find (i + 1)
    in
      if off < 0 orelse off >= hi then ""
      else Byte.bytesToString (subVec (v, off, find off - off))
    end

  fun readCString (v : Word8Vector.vector, off : int) : string =
    readCStringBounded (v, off, Word8Vector.length v)

  (* `smallInt (x, limit)`: `SOME` of `x` as an int when 0 <= x <= limit, so
     that no offset read from a file overflows a host's int (31 bits on some) *)
  fun smallInt (x : IntInf.int, limit : int) : int option =
    if IntInf.< (x, zeroInf) orelse IntInf.> (x, IntInf.fromInt limit) then NONE
    else SOME (IntInf.toInt x)

  fun hashStr (s : string) : Word32.word =
    let
      val n = String.size s
      fun lp (i, h) =
        if i >= n then h
        else lp (i + 1, Word32.* (Word32.xorb (h, Word32.fromInt (Char.ord (String.sub (s, i)))), 0wx01000193))
    in lp (0, 0wx811C9DC5) end

  fun nextPow2 n =
    let fun lp p = if p >= n orelse p >= 65536 then p else lp (p * 2)
    in lp 16 end

  fun makeStrMap (hint : int) =
    let
      val nb = nextPow2 (if hint >= 32768 then 65536 else Int.max (16, hint * 2))
      val mask = Word32.fromInt (nb - 1)
      val buckets = Array.array (nb, [] : (string * int) list)
      fun bucketIdx s = Word32.toInt (Word32.andb (hashStr s, mask))
      fun find s =
        let
          fun lp [] = NONE
            | lp ((k, v) :: rest) = if k = s then SOME v else lp rest
        in lp (Array.sub (buckets, bucketIdx s)) end
      fun insert (s, v) =
        let val i = bucketIdx s
        in Array.update (buckets, i, (s, v) :: Array.sub (buckets, i)) end
    in {find = find, insert = insert} end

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
      val nInf = IntInf.fromInt n
      val three = IntInf.fromInt 3
      val four = IntInf.fromInt 4
      fun align4Inf x = IntInf.* (IntInf.div (IntInf.+ (x, three), four), four)
      fun lp (off, acc) =
        if not (addFits (off, 12, n)) then List.rev acc
        else
          let
            val nameszInf = Word32.toLargeInt (Binary.getU32 ord (v, off))
            val descszInf = Word32.toLargeInt (Binary.getU32 ord (v, off + 4))
            val ntype = Binary.getU32 ord (v, off + 8)
            val nameOff = off + 12
            val nameEndInf = IntInf.+ (IntInf.fromInt nameOff, nameszInf)
            val descOffInf = IntInf.+ (IntInf.fromInt nameOff, align4Inf nameszInf)
            val descEndInf = IntInf.+ (descOffInf, descszInf)
            val nextOffInf = IntInf.+ (descOffInf, align4Inf descszInf)
          in
            if IntInf.> (nameEndInf, nInf) orelse IntInf.> (descEndInf, nInf) then List.rev acc
            else
              let
                val namesz = IntInf.toInt nameszInf
                val descsz = IntInf.toInt descszInf
                val descOff = IntInf.toInt descOffInf
                val nm =
                  if namesz = 0 then ""
                  else
                    let val raw = subVec (v, nameOff, namesz)
                        val l = Word8Vector.length raw
                        val trimmed = if l > 0 andalso Word8Vector.sub (raw, l - 1) = 0w0 then l - 1 else l
                    in Byte.bytesToString (subVec (raw, 0, trimmed)) end
                val desc = subVec (v, descOff, descsz)
                val acc' = {name = nm, noteType = ntype, desc = desc} :: acc
              in
                case smallInt (nextOffInf, n) of
                  SOME nextOff => lp (nextOff, acc')
                | NONE => List.rev acc'
              end
          end
    in lp (0, []) end

  fun encodeNoteOrd (ord : Binary.order, {name, noteType, desc} : note) : Word8Vector.vector =
    let
      val nameB = Byte.stringToBytes (name ^ "\000")
      val b = ByteBuf.new (12 + Word8Vector.length nameB + Word8Vector.length desc + 8)
      val () = (
        ByteBuf.pushU32 ord (b, Word32.fromInt (Word8Vector.length nameB));
        ByteBuf.pushU32 ord (b, Word32.fromInt (Word8Vector.length desc));
        ByteBuf.pushU32 ord (b, noteType);
        ByteBuf.pushBytes (b, nameB);
        ByteBuf.padAlign (b, 4);
        ByteBuf.pushBytes (b, desc);
        ByteBuf.padAlign (b, 4)
      )
    in ByteBuf.toVector b end

  fun encodeNote (n : note) : Word8Vector.vector = encodeNoteOrd (Binary.LittleEndian, n)

  fun parse (lim : BinfmtLimits.limits) (v : Word8Vector.vector) : elf =
    let
      val n = Word8Vector.length v
      val nInf = IntInf.fromInt n
      val isStrict = (#mode lim = BinfmtLimits.Strict)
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

      val minPhEnt = if is64 then 56 else 32
      val minShEnt = if is64 then 64 else 40

      (* Section header 0 offset, only if shoff != 0 and header 0 fits completely *)
      val sh0Opt : int option =
        if shoff = zeroInf orelse shentsize < minShEnt then NONE
        else
          case smallInt (shoff, n) of
            SOME s0 => if addFits (s0, minShEnt, n) then SOME s0 else NONE
          | NONE => NONE

      (* Resolve extended phnum (PN_XNUM = 0xFFFF) via section 0 sh_info *)
      val phnum =
        if phnum0 = shnXindex then
          case sh0Opt of
            SOME s0 =>
              let val xInf = Word32.toLargeInt (Binary.getU32 ord (v, s0 + (if is64 then 44 else 28)))
              in
                if IntInf.> (xInf, IntInf.fromInt (#maxSegments lim)) then
                  E.fail (E.LimitExceeded, "ELF-PHNUM", "extended phnum exceeds maxSegments")
                else IntInf.toInt xInf
              end
          | NONE =>
              if phnum0 > #maxSegments lim then E.fail (E.LimitExceeded, "ELF-PHNUM", "phnum exceeds maxSegments")
              else E.fail (E.TruncatedData, "ELF-PHTBL", "PN_XNUM without valid section header 0")
        else
          if phnum0 > #maxSegments lim then E.fail (E.LimitExceeded, "ELF-PHNUM", "phnum exceeds maxSegments")
          else phnum0

      val phdrs =
        if phnum = 0 orelse phoff = zeroInf then []
        else
          let
            val pStart =
              case smallInt (phoff, n) of
                SOME p => p
              | NONE => E.fail (E.TruncatedData, "ELF-PHOFF", "phoff beyond EOF")
            val () =
              if phentsize < minPhEnt orelse not (mulAddFits (pStart, phnum, phentsize, n)) then
                E.fail (E.TruncatedData, "ELF-PHTBL", "truncated program headers")
              else ()
          in
            List.tabulate (phnum, fn i =>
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
        if shoff = zeroInf then
          if shnum0 > #maxSections lim then E.fail (E.LimitExceeded, "ELF-SHNUM", "shnum exceeds maxSections")
          else (0, 0)
        else
          let
            val realNum =
              if shnum0 = 0 then
                case sh0Opt of
                  NONE =>
                    if isStrict then E.fail (E.TruncatedData, "ELF-SHTBL", "truncated section header 0")
                    else 0
                | SOME s0 =>
                    let val sz0 = if is64 then Binary.getU64 ord (v, s0 + 32) else Word32.toLargeInt (Binary.getU32 ord (v, s0 + 20))
                    in
                      if IntInf.> (sz0, IntInf.fromInt (#maxSections lim)) then
                        E.fail (E.LimitExceeded, "ELF-SHNUM", "extended shnum exceeds maxSections")
                      else IntInf.toInt sz0
                    end
              else
                if shnum0 > #maxSections lim then E.fail (E.LimitExceeded, "ELF-SHNUM", "shnum exceeds maxSections")
                else shnum0
            val realStr =
              if shstrndx0 = shnXindex then
                case sh0Opt of
                  SOME s0 => Option.getOpt (Binary.u32ToInt (Binary.getU32 ord (v, s0 + (if is64 then 40 else 24))), ~1)
                | NONE => ~1
              else shstrndx0
          in (realNum, realStr) end

      val secDataBudget =
        IntInf.min (IntInf.fromInt (#maxFileBytes lim),
                    IntInf.max (IntInf.fromInt 65536, IntInf.* (nInf, IntInf.fromInt 2)))
      val totalSecBytes = ref zeroInf

      val rawSections =
        if shnum = 0 orelse shoff = zeroInf then []
        else
          let
            val sStart =
              case smallInt (shoff, n) of
                SOME s => s
              | NONE => E.fail (E.TruncatedData, "ELF-SHOFF", "shoff beyond EOF")
            val () =
              if shentsize < minShEnt orelse not (mulAddFits (sStart, shnum, shentsize, n)) then
                E.fail (E.TruncatedData, "ELF-SHTBL", "truncated section headers")
              else ()
          in
            List.tabulate (shnum, fn i =>
              let
                val o1 = sStart + i * shentsize
                val nameOff = Option.getOpt (Binary.u32ToInt (Binary.getU32 ord (v, o1)), ~1)
                val shType = Binary.getU32 ord (v, o1 + 4)
                val (shFlags, shAddr, shOff, shSize, shLink, shInfo, shAlign, shEnt) =
                  if is64 then
                    (Binary.getU64 ord (v, o1 + 8), Binary.getU64 ord (v, o1 + 16),
                     Binary.getU64 ord (v, o1 + 24), Binary.getU64 ord (v, o1 + 32),
                     Option.getOpt (Binary.u32ToInt (Binary.getU32 ord (v, o1 + 40)), ~1),
                     Option.getOpt (Binary.u32ToInt (Binary.getU32 ord (v, o1 + 44)), ~1),
                     Binary.getU64 ord (v, o1 + 48), Binary.getU64 ord (v, o1 + 56))
                  else
                    (Word32.toLargeInt (Binary.getU32 ord (v, o1 + 8)), Word32.toLargeInt (Binary.getU32 ord (v, o1 + 12)),
                     Word32.toLargeInt (Binary.getU32 ord (v, o1 + 16)), Word32.toLargeInt (Binary.getU32 ord (v, o1 + 20)),
                     Option.getOpt (Binary.u32ToInt (Binary.getU32 ord (v, o1 + 24)), ~1),
                     Option.getOpt (Binary.u32ToInt (Binary.getU32 ord (v, o1 + 28)), ~1),
                     Word32.toLargeInt (Binary.getU32 ord (v, o1 + 32)), Word32.toLargeInt (Binary.getU32 ord (v, o1 + 36)))
                val secData =
                  if shType = shtNobits orelse shType = shtNull orelse shSize = zeroInf then Word8Vector.fromList []
                  else
                    let
                      val (copyOff, copyLen) =
                        if IntInf.> (IntInf.+ (shOff, shSize), nInf) then
                          if isStrict then E.fail (E.TruncatedData, "ELF-SECDATA", "section extends past EOF")
                          else (case smallInt (shOff, n) of
                                  SOME o2 => (o2, n - o2)
                                | NONE => (0, 0))
                        else (IntInf.toInt shOff, IntInf.toInt shSize)
                      val () =
                        if copyLen > 0 then
                          let val nextTotal = IntInf.+ (!totalSecBytes, IntInf.fromInt copyLen)
                          in
                            if IntInf.> (nextTotal, secDataBudget) then
                              E.fail (E.LimitExceeded, "ELF-SECBOMB", "cumulative section bytes exceed limit")
                            else totalSecBytes := nextTotal
                          end
                        else ()
                    in subVec (v, copyOff, copyLen) end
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

      fun parseSymSection (s : section) : symbol vector =
        let
          val entSz = if is64 then 24 else 16
          val data = #data s
          val rawCnt = Word8Vector.length data div entSz
          val cnt =
            if rawCnt > #maxSymbols lim then
              if isStrict then E.fail (E.LimitExceeded, "ELF-SYMS", "symbol count exceeds maxSymbols")
              else #maxSymbols lim
            else rawCnt
          val strData = if #link s >= 0 andalso #link s < Vector.length secVec then #data (Vector.sub (secVec, #link s)) else Word8Vector.fromList []
          val shndxDataOpt =
            Option.map #data (List.find (fn x => #shType x = shtSymtabShndx andalso #link x = #index s) sections)
        in
          Vector.tabulate (cnt, fn i =>
            let
              val o1 = i * entSz
              val (nmOff, infoB, otherB, rawShndx, symVal, symSz) =
                if is64 then
                  (Option.getOpt (Binary.u32ToInt (Binary.getU32 ord (data, o1)), ~1),
                   Word8.toInt (Word8Vector.sub (data, o1 + 4)),
                   Word8.toInt (Word8Vector.sub (data, o1 + 5)),
                   Binary.getU16 ord (data, o1 + 6),
                   Binary.getU64 ord (data, o1 + 8),
                   Binary.getU64 ord (data, o1 + 16))
                else
                  (Option.getOpt (Binary.u32ToInt (Binary.getU32 ord (data, o1)), ~1),
                   Word8.toInt (Word8Vector.sub (data, o1 + 12)),
                   Word8.toInt (Word8Vector.sub (data, o1 + 13)),
                   Binary.getU16 ord (data, o1 + 14),
                   Word32.toLargeInt (Binary.getU32 ord (data, o1 + 4)),
                   Word32.toLargeInt (Binary.getU32 ord (data, o1 + 8)))
              val shndx =
                if rawShndx = shnXindex then
                  case shndxDataOpt of
                    SOME xd =>
                      if mulAddFits (0, i + 1, 4, Word8Vector.length xd) then
                        Option.getOpt (Binary.u32ToInt (Binary.getU32 ord (xd, i * 4)), shnXindex)
                      else shnXindex
                  | NONE => shnXindex
                else rawShndx
              val bind = case infoB div 16 of 0 => StbLocal | 1 => StbGlobal | 2 => StbWeak | k => StbOther k
              val stype = case infoB mod 16 of 0 => SttNotype | 1 => SttObject | 2 => SttFunc | 3 => SttSection | 4 => SttFile | 5 => SttCommon | 6 => SttTls | k => SttOther k
              val vis = case otherB mod 4 of 0 => StvDefault | 1 => StvInternal | 2 => StvHidden | _ => StvProtected
            in {index = i, name = readCString (strData, nmOff), bind = bind, symType = stype, visibility = vis, shndx = shndx, value = symVal, size = symSz} end)
        end

      val noSyms : symbol vector = Vector.fromList []
      val symVec =
        case List.find (fn s => #shType s = shtSymtab) sections of SOME s => parseSymSection s | NONE => noSyms
      val dynVec =
        case List.find (fn s => #shType s = shtDynsym) sections of SOME s => parseSymSection s | NONE => noSyms
      val symbols = Vector.foldr (op ::) [] symVec
      val dynSymbols = Vector.foldr (op ::) [] dynVec

      fun symNameFrom (symSecIdx : int, symIdx : int) : string =
        let
          val syms =
            if symSecIdx >= 0 andalso symSecIdx < Vector.length secVec andalso #shType (Vector.sub (secVec, symSecIdx)) = shtDynsym then dynVec
            else symVec
        in
          if symIdx >= 0 andalso symIdx < Vector.length syms then #name (Vector.sub (syms, symIdx)) else ""
        end

      val remRels = ref (#maxRelocations lim)
      val relocations =
        List.concat (List.mapPartial (fn s =>
          if #shType s = shtRela orelse #shType s = shtRel then
            let
              val isRela = (#shType s = shtRela)
              val entSz = if is64 then (if isRela then 24 else 16) else (if isRela then 12 else 8)
              val data = #data s
              val rawCnt = Word8Vector.length data div entSz
              val cnt =
                if rawCnt > !remRels then
                  if isStrict then E.fail (E.LimitExceeded, "ELF-RELS", "relocation count exceeds maxRelocations")
                  else !remRels
                else rawCnt
              val () = remRels := !remRels - cnt
            in
              SOME (List.tabulate (cnt, fn i =>
                let
                  val o1 = i * entSz
                  val (rOff, rSym, rType, rAdd) =
                    if is64 then
                      let
                        val off = Binary.getU64 ord (data, o1)
                        val info64 = Binary.getU64 ord (data, o1 + 8)
                        val symI = Option.getOpt (Binary.u32ToInt (Word32.fromLargeInt (IntInf.div (info64, pow32))), ~1)
                        val tp = Option.getOpt (Binary.u32ToInt (Word32.fromLargeInt (IntInf.mod (info64, pow32))), ~1)
                        val addOrd = if isRela then Binary.getI64 ord (data, o1 + 16) else zeroInf
                      in (off, symI, tp, addOrd) end
                    else
                      let
                        val off = Word32.toLargeInt (Binary.getU32 ord (data, o1))
                        val infoW = Binary.getU32 ord (data, o1 + 4)
                        val symI = Word32.toInt (Word32.>> (infoW, 0w8))
                        val tp = Word32.toInt (Word32.andb (infoW, 0wxFF))
                        val add = if isRela then Int32.toLarge (Binary.getI32 ord (data, o1 + 8)) else zeroInf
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
                    val tag = if is64 then Binary.getI64 ord (data, o1) else Int32.toLarge (Binary.getI32 ord (data, o1))
                    val vl = if is64 then Binary.getU64 ord (data, o1 + 8) else Word32.toLargeInt (Binary.getU32 ord (data, o1 + 4))
                    val strOpt =
                      if tag = IntInf.fromInt 1 orelse tag = IntInf.fromInt 14 orelse tag = IntInf.fromInt 15 orelse tag = IntInf.fromInt 29 then
                        SOME (case smallInt (vl, Word8Vector.length strData) of
                                SOME so => readCString (strData, so)
                              | NONE => "")
                      else NONE
                  in if tag = zeroInf then List.rev acc else lp (i + 1, {tag = tag, value = vl, strValue = strOpt} :: acc) end
            in lp (0, []) end

      val notes =
        List.concat (List.mapPartial (fn s => if #shType s = shtNote then SOME (parseNotes (ord, #data s)) else NONE) sections)

      val interp =
        case List.find (fn p => #pType p = ptInterp) phdrs of
          SOME p =>
            (case smallInt (#offset p, n) of
               SOME po =>
                 let
                   val endOff =
                     case smallInt (#filesz p, n - po) of
                       SOME fs => po + fs
                     | NONE => n
                 in SOME (readCStringBounded (v, po, endOff)) end
             | NONE => NONE)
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

  fun compressionHeader (e : elf, s : section) =
    let
      val isComp = IntInf.mod (IntInf.div (#flags s, shfCompressed), IntInf.fromInt 2) = IntInf.fromInt 1
    in
      if not isComp then NONE
      else
        let
          val ord = #endian (#header e)
          val is64 = (#width (#header e) = A.Bits64)
          val raw = #data s
          val hdrLen = if is64 then 24 else 12
          val () = if Word8Vector.length raw < hdrLen then E.fail (E.TruncatedData, "ELF-CHDR", "truncated SHF_COMPRESSED header") else ()
          val chType = Binary.getU32 ord (raw, 0)
          val (size, align) =
            if is64 then (Binary.getU64 ord (raw, 8), Binary.getU64 ord (raw, 16))
            else (Word32.toLargeInt (Binary.getU32 ord (raw, 4)), Word32.toLargeInt (Binary.getU32 ord (raw, 8)))
        in
          SOME {chType = chType, size = size, addrAlign = align, payload = subVec (raw, hdrLen, Word8Vector.length raw - hdrLen)}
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

  fun soname (e : elf) : string option =
    case List.find (fn d => #tag d = dtSoname) (#dynamic e) of
      SOME d => #strValue d
    | NONE => NONE

  fun sectionOfType (e : elf, t : Word32.word) = List.find (fn s => #shType s = t) (#sections e)
  fun sectionAt (e : elf, i : int) = List.find (fn (s : section) => #index s = i) (#sections e)
  fun u32OptAt ord (v, off) = Binary.u32ToInt (Binary.getU32 ord (v, off))

  fun symbolVersions (e : elf) : int vector =
    let
      val ord = #endian (#header e)
      val n = length (#dynSymbols e)
    in
      case sectionOfType (e, shtGnuVersym) of
        SOME s =>
          let val d = #data s
              val dLen = Word8Vector.length d
          in Vector.tabulate (n, fn i => if mulAddFits (0, i + 1, 2, dLen) then Binary.getU16 ord (d, 2 * i) else 1) end
      | NONE => Vector.tabulate (n, fn _ => 1)
    end

  type version_def = {index : int, flags : int, name : string}
  type version_need = {index : int, flags : int, name : string, hash : Word32.word}

  (* the string table a version section links to *)
  fun linkedStrings (e : elf, s : section) =
    case sectionAt (e, #link s) of SOME t => #data t | NONE => Word8Vector.fromList []

  fun versionDefinitions (e : elf) : version_def list =
    case sectionOfType (e, shtGnuVerdef) of
      NONE => []
    | SOME s =>
        let
          val ord = #endian (#header e)
          val d = #data s
          val strs = linkedStrings (e, s)
          val len = Word8Vector.length d
          val maxK = Int.min (#info s, len div 20 + 1)
          (* vd_version, vd_flags, vd_ndx, vd_cnt, vd_hash, vd_aux, vd_next; vda_name, vda_next *)
          fun go (off, k, acc) =
            if k <= 0 orelse not (addFits (off, 20, len)) then List.rev acc
            else
              let
                val flags = Binary.getU16 ord (d, off + 2)
                val ndx = Binary.getU16 ord (d, off + 4)
                val auxOpt = u32OptAt ord (d, off + 12)
                val nextOpt = u32OptAt ord (d, off + 16)
                val name =
                  case auxOpt of
                    SOME aux =>
                      if addFits (off, aux, len) andalso addFits (off + aux, 4, len) then
                        (case u32OptAt ord (d, off + aux) of
                           SOME nmOff => readCString (strs, nmOff)
                         | NONE => "")
                      else ""
                  | NONE => ""
                val acc' = {index = ndx, flags = flags, name = name} :: acc
              in
                case nextOpt of
                  SOME next =>
                    if next <= 0 orelse not (addFits (off, next, len)) then List.rev acc'
                    else go (off + next, k - 1, acc')
                | NONE => List.rev acc'
              end
        in go (0, maxK, []) end

  fun versionNeeds (e : elf) : (string * version_need list) list =
    case sectionOfType (e, shtGnuVerneed) of
      NONE => []
    | SOME s =>
        let
          val ord = #endian (#header e)
          val d = #data s
          val strs = linkedStrings (e, s)
          val len = Word8Vector.length d
          val maxK = Int.min (#info s, len div 16 + 1)
          (* vn_version, vn_cnt, vn_file, vn_aux, vn_next; vna_hash, vna_flags, vna_other, vna_name, vna_next *)
          fun auxes (off, k, acc) =
            if k <= 0 orelse not (addFits (off, 16, len)) then List.rev acc
            else
              let
                val nm =
                  case u32OptAt ord (d, off + 8) of
                    SOME nmOff => readCString (strs, nmOff)
                  | NONE => ""
                val v = {hash = Binary.getU32 ord (d, off), flags = Binary.getU16 ord (d, off + 4),
                         index = Binary.getU16 ord (d, off + 6), name = nm}
                val acc' = v :: acc
              in
                case u32OptAt ord (d, off + 12) of
                  SOME next =>
                    if next <= 0 orelse not (addFits (off, next, len)) then List.rev acc'
                    else auxes (off + next, k - 1, acc')
                | NONE => List.rev acc'
              end
          fun go (off, k, acc) =
            if k <= 0 orelse not (addFits (off, 16, len)) then List.rev acc
            else
              let
                val cnt = Int.min (Binary.getU16 ord (d, off + 2), len div 16 + 1)
                val file =
                  case u32OptAt ord (d, off + 4) of
                    SOME fOff => readCString (strs, fOff)
                  | NONE => ""
                val auxList =
                  case u32OptAt ord (d, off + 8) of
                    SOME aux => if aux > 0 andalso addFits (off, aux, len) then auxes (off + aux, cnt, []) else []
                  | NONE => []
                val acc' = (file, auxList) :: acc
              in
                case u32OptAt ord (d, off + 12) of
                  SOME next =>
                    if next <= 0 orelse not (addFits (off, next, len)) then List.rev acc'
                    else go (off + next, k - 1, acc')
                | NONE => List.rev acc'
              end
        in go (0, maxK, []) end

  fun elfHash (name : string) : Word32.word =
    CharVector.foldl
      (fn (c, h) =>
         let
           val h = Word32.+ (Word32.<< (h, 0w4), Word32.fromInt (Char.ord c))
           val g = Word32.andb (h, 0wxF0000000)
           val h = if g <> 0w0 then Word32.xorb (h, Word32.>> (g, 0w24)) else h
         in Word32.andb (h, Word32.notb g) end)
      0w0 name

  val x86_64RelocNames =
    Vector.fromList
      ["R_X86_64_NONE", "R_X86_64_64", "R_X86_64_PC32", "R_X86_64_GOT32", "R_X86_64_PLT32", "R_X86_64_COPY",
       "R_X86_64_GLOB_DAT", "R_X86_64_JUMP_SLOT", "R_X86_64_RELATIVE", "R_X86_64_GOTPCREL", "R_X86_64_32",
       "R_X86_64_32S", "R_X86_64_16", "R_X86_64_PC16", "R_X86_64_8", "R_X86_64_PC8", "R_X86_64_DTPMOD64",
       "R_X86_64_DTPOFF64", "R_X86_64_TPOFF64", "R_X86_64_TLSGD", "R_X86_64_TLSLD", "R_X86_64_DTPOFF32",
       "R_X86_64_GOTTPOFF", "R_X86_64_TPOFF32", "R_X86_64_PC64", "R_X86_64_GOTOFF64", "R_X86_64_GOTPC32",
       "R_X86_64_GOT64", "R_X86_64_GOTPCREL64", "R_X86_64_GOTPC64", "R_X86_64_GOTPLT64", "R_X86_64_PLTOFF64",
       "R_X86_64_SIZE32", "R_X86_64_SIZE64", "R_X86_64_GOTPC32_TLSDESC", "R_X86_64_TLSDESC_CALL",
       "R_X86_64_TLSDESC", "R_X86_64_IRELATIVE", "R_X86_64_RELATIVE64", "R_X86_64_39", "R_X86_64_40",
       "R_X86_64_GOTPCRELX", "R_X86_64_REX_GOTPCRELX"]

  fun relocTypeName (arch : A.arch, raw : int) : string =
    case arch of
      A.X86_64 =>
        if raw >= 0 andalso raw < Vector.length x86_64RelocNames then Vector.sub (x86_64RelocNames, raw)
        else "R_X86_64_" ^ Int.toString raw
    | _ => "R_" ^ A.archName arch ^ "_" ^ Int.toString raw

  (* ---- Shared Writer Helpers ---- *)

  fun symBindCode StbLocal = 0 | symBindCode StbGlobal = 1 | symBindCode StbWeak = 2 | symBindCode (StbOther k) = k
  fun symTypeCode SttNotype = 0 | symTypeCode SttObject = 1 | symTypeCode SttFunc = 2 | symTypeCode SttSection = 3
    | symTypeCode SttFile = 4 | symTypeCode SttCommon = 5 | symTypeCode SttTls = 6 | symTypeCode (SttOther k) = k
  fun symVisCode StvDefault = 0 | symVisCode StvInternal = 1 | symVisCode StvHidden = 2 | symVisCode StvProtected = 3

  fun buildStrtab (names : string list) : Word8Vector.vector * (string -> int) =
    let
      val buf = ByteBuf.new 128
      val () = ByteBuf.pushByte (buf, 0w0)
      val {find, insert} = makeStrMap (length names)
      fun add s =
        if s = "" then ()
        else
          case find s of
            SOME _ => ()
          | NONE =>
              let val off = ByteBuf.length buf
              in insert (s, off); ByteBuf.pushString (buf, s); ByteBuf.pushByte (buf, 0w0) end
      val () = List.app add names
      fun lookup s =
        if s = "" then 0
        else Option.getOpt (find s, 0)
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
      val {find = findSym, insert = insertSym} = makeStrMap (length ordered)
      fun pushOne (idx, s : obj_symbol) =
        let
          val nm = strOff (#name s)
          val infoB = symBindCode (#bind s) * 16 + symTypeCode (#symType s)
          val visB = symVisCode (#visibility s)
          val shndx = case #sectionName s of NONE => 0 | SOME sn => secIndexOf sn
        in
          insertSym (#name s, idx);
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
      fun symIdx nm = Option.getOpt (findSym nm, 0)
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
        else sections @ [{name = ".note.GNU-stack", shType = shtProgbits, flags = zeroInf, addrAlign = IntInf.fromInt 1, entSize = zeroInf, data = Word8Vector.fromList []}]

      (* Ensure every relocation target symbol exists in symbols (adding UNDEF globals if needed) *)
      val allSyms =
        let
          val {find = hasSym, insert = addSym} = makeStrMap (length symbols + length relocations)
          val () = List.app (fn s : obj_symbol => addSym (#name s, 1)) symbols
          val extraRev =
            List.foldl (fn (r : obj_reloc, acc) =>
              case hasSym (#symName r) of
                SOME _ => acc
              | NONE =>
                  (addSym (#symName r, 1);
                   {name = #symName r, bind = StbGlobal, symType = SttNotype, visibility = StvDefault,
                    sectionName = NONE, value = zeroInf, size = zeroInf} :: acc)) [] relocations
        in symbols @ List.rev extraRev end

      (* Section index mapping: 0=NULL, 1..N=userSecs, N+1=.strtab, N+2=.symtab, N+3..=.rela.*, last=.shstrtab *)
      val nUser = length userSecs
      val {find = findUserSec, insert = insertUserSec} = makeStrMap nUser
      val _ = List.foldl (fn (s : obj_section, i) =>
        (case findUserSec (#name s) of NONE => insertUserSec (#name s, i) | SOME _ => (); i + 1)) 1 userSecs
      fun userSecIdx nm = Option.getOpt (findUserSec nm, 0)

      val strtabIdx = nUser + 1
      val symtabIdx = nUser + 2
      val (symtabV, strtabV, firstNonLocal, symIdx) = encodeSymtab (is64, ord, userSecIdx, allSyms)

      (* Group relocations by target section index in O(R + S) *)
      val relsBySec = Array.array (nUser + 1, [] : obj_reloc list)
      val () = List.app (fn r : obj_reloc =>
        let val si = userSecIdx (#sectionName r)
        in if si > 0 then Array.update (relsBySec, si, r :: Array.sub (relsBySec, si)) else () end) relocations
      val userSecVec = Vector.fromList userSecs
      val relaSecs =
        let
          fun build (i, acc) =
            if i > nUser then List.rev acc
            else
              let val rs = List.rev (Array.sub (relsBySec, i))
              in
                if null rs then build (i + 1, acc)
                else
                  let
                    val s = Vector.sub (userSecVec, i - 1)
                    val useRela = is64 orelse arch <> A.X86
                    val b = ByteBuf.new (length rs * (if is64 then 24 else 12))
                    val () = List.app (fn r =>
                      let
                        val si = symIdx (#symName r)
                        val rt = relocKindToElf (arch, #kind r)
                      in
                        if is64 then (
                          ByteBuf.pushU64 ord (b, #offset r);
                          ByteBuf.pushU64 ord (b, IntInf.+ (IntInf.* (IntInf.fromInt si, pow32), Word32.toLargeInt (Word32.fromInt rt)));
                          ByteBuf.pushU64 ord (b, #addend r)
                        ) else (
                          ByteBuf.pushU32 ord (b, Word32.fromLargeInt (#offset r));
                          ByteBuf.pushU32 ord (b, Word32.orb (Word32.<< (Word32.fromInt si, 0w8), Word32.fromInt (rt mod 256)));
                          if useRela then ByteBuf.pushU32 ord (b, Word32.fromLargeInt (#addend r)) else ()
                        )
                      end) rs
                    val secRec = {
                      name = (if useRela then ".rela" else ".rel") ^ #name s,
                      shType = if useRela then shtRela else shtRel,
                      flags = shfInfoLink,
                      addrAlign = IntInf.fromInt (if is64 then 8 else 4),
                      entSize = IntInf.fromInt (if is64 then 24 else if useRela then 12 else 8),
                      link = symtabIdx,
                      info = i,
                      data = ByteBuf.toVector b
                    }
                  in build (i + 1, secRec :: acc) end
              end
        in build (1, []) end

      val shstrtabIdx = symtabIdx + 1 + length relaSecs
      val allNames =
        List.map #name userSecs @ [".strtab", ".symtab"] @ List.map #name relaSecs @ [".shstrtab"]
      val (shstrtabV, shNameOff) = buildStrtab allNames

      val buf = ByteBuf.new 1024
      val ehdrSize = if is64 then 64 else 52
      val shentSize = if is64 then 64 else 40
      val () = ByteBuf.pushZeros (buf, ehdrSize)

      val nShdrs = shstrtabIdx + 1
      val extShnum = nShdrs >= shnLoreserve
      val extShstr = shstrtabIdx >= shnLoreserve
      val shdrEntriesRev = ref ([] : {nameOff : int, shType : Word32.word, flags : IntInf.int, addr : IntInf.int, offset : IntInf.int, size : IntInf.int, link : int, info : int, addrAlign : IntInf.int, entSize : IntInf.int} list)
      val () = shdrEntriesRev := {
        nameOff = 0, shType = shtNull, flags = zeroInf, addr = zeroInf, offset = zeroInf,
        size = if extShnum then IntInf.fromInt nShdrs else zeroInf,
        link = if extShstr then shstrtabIdx else 0,
        info = 0, addrAlign = zeroInf, entSize = zeroInf
      } :: !shdrEntriesRev

      fun emitSec (nm, shType, flags, align, entSz, link, info, data) =
        let
          val al = Int.max (1, Option.getOpt (smallInt (align, 65536), 1))
          val () = if shType <> shtNobits then ByteBuf.padAlign (buf, al) else ()
          val off = ByteBuf.length buf
          val () = if shType <> shtNobits then ByteBuf.pushBytes (buf, data) else ()
        in
          shdrEntriesRev := {
            nameOff = shNameOff nm, shType = shType, flags = flags, addr = zeroInf,
            offset = IntInf.fromInt off, size = IntInf.fromInt (Word8Vector.length data),
            link = link, info = info, addrAlign = align, entSize = entSz
          } :: !shdrEntriesRev
        end

      val () = List.app (fn s => emitSec (#name s, #shType s, #flags s, #addrAlign s, #entSize s, 0, 0, #data s)) userSecs
      val () = emitSec (".strtab", shtStrtab, zeroInf, IntInf.fromInt 1, zeroInf, 0, 0, strtabV)
      val () = emitSec (".symtab", shtSymtab, zeroInf, IntInf.fromInt (if is64 then 8 else 4), IntInf.fromInt (if is64 then 24 else 16), strtabIdx, firstNonLocal, symtabV)
      val () = List.app (fn r => emitSec (#name r, #shType r, #flags r, #addrAlign r, #entSize r, #link r, #info r, #data r)) relaSecs
      val () = emitSec (".shstrtab", shtStrtab, zeroInf, IntInf.fromInt 1, zeroInf, 0, 0, shstrtabV)

      val () = ByteBuf.padAlign (buf, if is64 then 8 else 4)
      val shoff = ByteBuf.length buf
      val shdrs = List.rev (!shdrEntriesRev)
      val () = List.app (fn sh => pushShdr (is64, ord, buf, sh)) shdrs

      (* Patch ELF header at offset 0 *)
      val hBuf = ByteBuf.new ehdrSize
      val hdrShnum = if extShnum then 0 else nShdrs
      val hdrShstr = if extShstr then shnXindex else shstrtabIdx
      val () = (
        ByteBuf.pushByte (hBuf, 0wx7F); ByteBuf.pushString (hBuf, "ELF");
        ByteBuf.pushIntByte (hBuf, if is64 then 2 else 1);
        ByteBuf.pushIntByte (hBuf, case ord of Binary.LittleEndian => 1 | Binary.BigEndian => 2);
        ByteBuf.pushIntByte (hBuf, 1); ByteBuf.pushZeros (hBuf, 9);
        ByteBuf.pushU16 ord (hBuf, 1); (* ET_REL *)
        ByteBuf.pushU16 ord (hBuf, archToMachine arch);
        ByteBuf.pushU32 ord (hBuf, 0w1);
        if is64 then (
          ByteBuf.pushU64 ord (hBuf, zeroInf); (* entry *)
          ByteBuf.pushU64 ord (hBuf, zeroInf); (* phoff *)
          ByteBuf.pushU64 ord (hBuf, IntInf.fromInt shoff);
          ByteBuf.pushU32 ord (hBuf, 0w0); (* flags *)
          ByteBuf.pushU16 ord (hBuf, ehdrSize);
          ByteBuf.pushU16 ord (hBuf, 0); ByteBuf.pushU16 ord (hBuf, 0);
          ByteBuf.pushU16 ord (hBuf, shentSize);
          ByteBuf.pushU16 ord (hBuf, hdrShnum);
          ByteBuf.pushU16 ord (hBuf, hdrShstr)
        ) else (
          ByteBuf.pushU32 ord (hBuf, 0w0);
          ByteBuf.pushU32 ord (hBuf, 0w0);
          ByteBuf.pushU32 ord (hBuf, Word32.fromInt shoff);
          ByteBuf.pushU32 ord (hBuf, 0w0);
          ByteBuf.pushU16 ord (hBuf, ehdrSize);
          ByteBuf.pushU16 ord (hBuf, 0); ByteBuf.pushU16 ord (hBuf, 0);
          ByteBuf.pushU16 ord (hBuf, shentSize);
          ByteBuf.pushU16 ord (hBuf, hdrShnum);
          ByteBuf.pushU16 ord (hBuf, hdrShstr)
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
      val () =
        if #width target <> A.Bits64 then
          E.fail (E.UnsupportedFormat, "ELF-EXEC32", "encodeExecutable supports ELF64 targets only")
        else ()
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
          let val al = Int.max (1, Option.getOpt (smallInt (#addrAlign s, 65536), 1))
              val () = if #shType s <> shtNobits then ByteBuf.padAlign (buf, al) else ()
              val off = ByteBuf.length buf
              val () = if #shType s <> shtNobits then ByteBuf.pushBytes (buf, #data s) else ()
          in (s, off) end) extraSections

      val textIdx = 1
      val roIdx = if hasRodata then 2 else 0
      val dataIdx = if hasData then (if hasRodata then 3 else 2) else 0
      val extraStartIdx = 1 + (if hasRodata then 1 else 0) + (if hasData then 1 else 0) + 1
      val {find = findSec, insert = insertSec} = makeStrMap (3 + length extraSections)
      val () = insertSec (".text", textIdx)
      val () = if hasRodata then insertSec (".rodata", roIdx) else ()
      val () = if hasData then insertSec (".data", dataIdx) else ()
      val _ = List.foldl (fn (s : obj_section, i) =>
        (case findSec (#name s) of NONE => insertSec (#name s, i) | SOME _ => (); i + 1)) extraStartIdx extraSections
      fun secIdxOf nm = Option.getOpt (findSec nm, 0)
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

  (* ---- Encoding ELF Records ---- *)

  type shdr = {nameOff : int, shType : Word32.word, flags : IntInf.int, addr : IntInf.int, offset : IntInf.int,
               size : IntInf.int, link : int, info : int, addrAlign : IntInf.int, entSize : IntInf.int}
  type sym_entry = {nameOff : int, bind : sym_bind, symType : sym_type, visibility : sym_vis, shndx : int,
                    value : IntInf.int, size : IntInf.int}
  type rela_entry = {offset : IntInf.int, symIndex : int, rawType : int, addend : IntInf.int}

  fun pushWord (is64, ord, b, x : IntInf.int) =
    if is64 then ByteBuf.pushU64 ord (b, x) else ByteBuf.pushU32 ord (b, Word32.fromLargeInt x)

  fun pushSymEntry (is64, ord, b, {nameOff, bind, symType, visibility, shndx, value, size} : sym_entry) =
    let val info = symBindCode bind * 16 + symTypeCode symType
    in
      if is64 then (
        ByteBuf.pushU32 ord (b, Word32.fromInt nameOff);
        ByteBuf.pushIntByte (b, info);
        ByteBuf.pushIntByte (b, symVisCode visibility);
        ByteBuf.pushU16 ord (b, shndx);
        ByteBuf.pushU64 ord (b, value);
        ByteBuf.pushU64 ord (b, size)
      ) else (
        ByteBuf.pushU32 ord (b, Word32.fromInt nameOff);
        ByteBuf.pushU32 ord (b, Word32.fromLargeInt value);
        ByteBuf.pushU32 ord (b, Word32.fromLargeInt size);
        ByteBuf.pushIntByte (b, info);
        ByteBuf.pushIntByte (b, symVisCode visibility);
        ByteBuf.pushU16 ord (b, shndx)
      )
    end

  (* r_info of ELF64: the symbol in the high half; of ELF32: in the bits above the type's byte *)
  fun pushRelaEntry (is64, ord, b, useAddend, {offset, symIndex, rawType, addend} : rela_entry) =
    if is64 then (
      ByteBuf.pushU64 ord (b, offset);
      ByteBuf.pushU64 ord (b, IntInf.+ (IntInf.* (IntInf.fromInt symIndex, pow32), Word32.toLargeInt (Word32.fromInt rawType)));
      if useAddend then ByteBuf.pushU64 ord (b, addend) else ()
    ) else (
      ByteBuf.pushU32 ord (b, Word32.fromLargeInt offset);
      ByteBuf.pushU32 ord (b, Word32.orb (Word32.<< (Word32.fromInt symIndex, 0w8), Word32.fromInt (rawType mod 256)));
      if useAddend then ByteBuf.pushU32 ord (b, Word32.fromLargeInt addend) else ()
    )

  fun elfTypeCode EtNone = 0 | elfTypeCode EtRel = 1 | elfTypeCode EtExec = 2 | elfTypeCode EtDyn = 3
    | elfTypeCode EtCore = 4 | elfTypeCode (EtOther k) = k

  fun encodeHeader ({width, endian = ord, osAbi, abiVersion, elfType, machine, entry, phoff, shoff, flags, phnum, shnum,
                     shstrndx, ...} : header) : Word8Vector.vector =
    let
      val is64 = width = A.Bits64
      val b = ByteBuf.new 64
    in
      ByteBuf.pushByte (b, 0wx7F); ByteBuf.pushString (b, "ELF");
      ByteBuf.pushIntByte (b, if is64 then 2 else 1);
      ByteBuf.pushIntByte (b, case ord of Binary.LittleEndian => 1 | Binary.BigEndian => 2);
      ByteBuf.pushIntByte (b, 1);
      ByteBuf.pushIntByte (b, osAbi);
      ByteBuf.pushIntByte (b, abiVersion);
      ByteBuf.pushZeros (b, 7);
      ByteBuf.pushU16 ord (b, elfTypeCode elfType);
      ByteBuf.pushU16 ord (b, machine);
      ByteBuf.pushU32 ord (b, 0w1);
      pushWord (is64, ord, b, entry);
      pushWord (is64, ord, b, phoff);
      pushWord (is64, ord, b, shoff);
      ByteBuf.pushU32 ord (b, flags);
      ByteBuf.pushU16 ord (b, if is64 then 64 else 52);
      ByteBuf.pushU16 ord (b, if is64 then 56 else 32);
      ByteBuf.pushU16 ord (b, phnum);
      ByteBuf.pushU16 ord (b, if is64 then 64 else 40);
      ByteBuf.pushU16 ord (b, shnum);
      ByteBuf.pushU16 ord (b, shstrndx);
      ByteBuf.toVector b
    end

  fun encodeProgramHeader (width, ord) ({pType, flags, offset, vaddr, paddr, filesz, memsz, align} : phdr) =
    let
      val b = ByteBuf.new 56
    in
      if width = A.Bits64 then (
        ByteBuf.pushU32 ord (b, pType); ByteBuf.pushU32 ord (b, flags);
        ByteBuf.pushU64 ord (b, offset); ByteBuf.pushU64 ord (b, vaddr); ByteBuf.pushU64 ord (b, paddr);
        ByteBuf.pushU64 ord (b, filesz); ByteBuf.pushU64 ord (b, memsz); ByteBuf.pushU64 ord (b, align)
      ) else (
        ByteBuf.pushU32 ord (b, pType);
        List.app (fn x => ByteBuf.pushU32 ord (b, Word32.fromLargeInt x)) [offset, vaddr, paddr, filesz, memsz];
        ByteBuf.pushU32 ord (b, flags);
        ByteBuf.pushU32 ord (b, Word32.fromLargeInt align)
      );
      ByteBuf.toVector b
    end

  fun encodeSectionHeader (width, ord) (sh : shdr) =
    let val b = ByteBuf.new 64
    in pushShdr (width = A.Bits64, ord, b, sh); ByteBuf.toVector b end

  fun encodeSymbol (width, ord) (sym : sym_entry) =
    let val b = ByteBuf.new 24
    in pushSymEntry (width = A.Bits64, ord, b, sym); ByteBuf.toVector b end

  fun encodeRela (width, ord) (r : rela_entry) =
    let val b = ByteBuf.new 24
    in pushRelaEntry (width = A.Bits64, ord, b, true, r); ByteBuf.toVector b end

  fun encodeDynamicEntry (width, ord) {tag : IntInf.int, value : IntInf.int} =
    let
      val is64 = width = A.Bits64
      val b = ByteBuf.new 16
    in pushWord (is64, ord, b, tag); pushWord (is64, ord, b, value); ByteBuf.toVector b end

  fun encodeHashTable ord {nbucket : int, names : string vector} =
    let
      val nsym = Vector.length names
      val nb = Int.max (1, nbucket)
      val buckets = Array.array (nb, 0)
      val chains = Array.array (nsym, 0)
      (* each bucket's chain runs from its highest index down, as BFD writes it *)
      val () = Vector.appi (fn (i, nm) =>
                 if i = 0 then ()
                 else
                   let val k = Word32.toInt (Word32.mod (elfHash nm, Word32.fromInt nb))
                   in Array.update (chains, i, Array.sub (buckets, k)); Array.update (buckets, k, i) end) names
      val b = ByteBuf.new (4 * (2 + nb + nsym))
    in
      ByteBuf.pushU32 ord (b, Word32.fromInt nb);
      ByteBuf.pushU32 ord (b, Word32.fromInt nsym);
      Array.app (fn x => ByteBuf.pushU32 ord (b, Word32.fromInt x)) buckets;
      Array.app (fn x => ByteBuf.pushU32 ord (b, Word32.fromInt x)) chains;
      ByteBuf.toVector b
    end

  fun encodeVersionSymbols ord (ixs : int vector) =
    let val b = ByteBuf.new (2 * Vector.length ixs)
    in Vector.app (fn x => ByteBuf.pushU16 ord (b, x)) ixs; ByteBuf.toVector b end

  fun encodeVersionNeeds ord (files : {fileOff : int, versions : {index : int, flags : int, nameOff : int, hash : Word32.word} list} list) =
    let
      val b = ByteBuf.new 256
      val nfiles = length files
      fun file (k, {fileOff, versions}) =
        let val n = length versions
        in
          ByteBuf.pushU16 ord (b, 1);                       (* vn_version *)
          ByteBuf.pushU16 ord (b, n);                       (* vn_cnt *)
          ByteBuf.pushU32 ord (b, Word32.fromInt fileOff);  (* vn_file *)
          ByteBuf.pushU32 ord (b, if n = 0 then 0w0 else 0w16); (* vn_aux *)
          ByteBuf.pushU32 ord (b, if k = nfiles - 1 then 0w0 else Word32.fromInt (16 + 16 * n));  (* vn_next *)
          List.foldl (fn ({index, flags, nameOff, hash}, j) =>
                        (ByteBuf.pushU32 ord (b, hash);
                         ByteBuf.pushU16 ord (b, flags);
                         ByteBuf.pushU16 ord (b, index);
                         ByteBuf.pushU32 ord (b, Word32.fromInt nameOff);
                         ByteBuf.pushU32 ord (b, if j = n - 1 then 0w0 else 0w16);
                         j + 1)) 0 versions;
          k + 1
        end
    in ignore (List.foldl (fn (f, k) => file (k, f)) 0 files); ByteBuf.toVector b end

  (* ---- Relocatable Objects by Index ---- *)

  datatype contents = Bytes of Word8Vector.vector | NoBits of IntInf.int
  type rel_section = {name : string, shType : Word32.word, flags : IntInf.int, addrAlign : IntInf.int,
                      entSize : IntInf.int, contents : contents}
  datatype sym_place = Undefined | Absolute | Common | InSection of int
  type rel_symbol = {name : string, bind : sym_bind, symType : sym_type, visibility : sym_vis, place : sym_place,
                     value : IntInf.int, size : IntInf.int}
  datatype reloc_target = ToSymbol of int | ToSection of int
  type rel_reloc = {offset : IntInf.int, rawType : int, target : reloc_target, addend : IntInf.int}

  fun encodeRelocatable {target : A.target, sections : rel_section list, symbols : rel_symbol list,
                         relocations : (int * rel_reloc list) list} : Word8Vector.vector =
    let
      val is64 = #width target = A.Bits64
      val ord = #endian target
      val arch = #arch target
      val useRela = is64 orelse arch <> A.X86
      val secs = Vector.fromList sections
      val nsec = Vector.length secs
      val relocs = List.filter (fn (_, rs) => not (null rs)) relocations
      val () = List.app (fn (i, _) =>
                 if i < 0 orelse i >= nsec then E.fail (E.InvalidRelocation, "ELF-REL-SEC", "relocations of no section")
                 else ()) relocs
      val nrel = length relocs
      val needSymShndx = nsec >= shnLoreserve
      (* section headers: null, the sections, the relocation sections, .symtab, [optional .symtab_shndx], .strtab, .shstrtab *)
      val symtabIx = 1 + nsec + nrel
      val symShndxIx = symtabIx + 1
      val strtabIx = if needSymShndx then symShndxIx + 1 else symtabIx + 1
      val shstrIx = strtabIx + 1
      val nshdr = shstrIx + 1
      (* symbols: null, a section symbol per section, the locals, the others *)
      val syms = Vector.fromList symbols
      val nsym = Vector.length syms
      val final = Array.array (nsym, 0)
      val nlocal = Vector.foldl (fn (s, k) => if #bind s = StbLocal then k + 1 else k) 0 syms
      val firstGlobal = 1 + nsec + nlocal
      val _ = Vector.foldli (fn (i, s, (l, g)) =>
                if #bind s = StbLocal then (Array.update (final, i, l); (l + 1, g))
                else (Array.update (final, i, g); (l, g + 1))) (1 + nsec, firstGlobal) syms
      val strB = ByteBuf.new 4096
      val shstrB = ByteBuf.new 256
      val () = (ByteBuf.pushByte (strB, 0w0); ByteBuf.pushByte (shstrB, 0w0))
      fun addTo b "" = 0
        | addTo b s = let val off = ByteBuf.length b in ByteBuf.pushString (b, s); ByteBuf.pushByte (b, 0w0); off end
      val entSym = if is64 then 24 else 16
      val entRel = if is64 then (if useRela then 24 else 16) else (if useRela then 12 else 8)
      val wordAlign = IntInf.fromInt (if is64 then 8 else 4)
      val out = ByteBuf.new 4096
      val () = ByteBuf.pushZeros (out, if is64 then 64 else 52)
      val zero = zeroInf
      val extShnum = nshdr >= shnLoreserve
      val extShstr = shstrIx >= shnLoreserve
      val shdrs : shdr array =
        Array.array (nshdr, {nameOff = 0, shType = shtNull, flags = zero, addr = zero, offset = zero,
                             size = if extShnum then IntInf.fromInt nshdr else zero,
                             link = if extShstr then shstrIx else 0,
                             info = 0, addrAlign = zero, entSize = zero})
      fun alignOut al = ByteBuf.padAlign (out, Int.max (1, Option.getOpt (smallInt (al, 65536), 1)))
      val () =
        Vector.appi
          (fn (i, {name, shType, flags, addrAlign, entSize, contents} : rel_section) =>
             let
               val () = case contents of Bytes _ => alignOut addrAlign | NoBits _ => ()
               val off = ByteBuf.length out
               val size = case contents of
                            Bytes v => (ByteBuf.pushBytes (out, v); IntInf.fromInt (Word8Vector.length v))
                          | NoBits n =>
                              if IntInf.< (n, zero) then E.fail (E.InvalidSection, "ELF-NOBITS", "negative SHT_NOBITS size")
                              else n
             in
               Array.update (shdrs, i + 1, {nameOff = addTo shstrB name, shType = shType, flags = flags,
                                            addr = zero, offset = IntInf.fromInt off, size = size, link = 0, info = 0,
                                            addrAlign = addrAlign, entSize = entSize})
             end)
          secs
      fun symIndex (ToSymbol i) =
            if i < 0 orelse i >= nsym then E.fail (E.InvalidRelocation, "ELF-REL-SYM", "relocation of no symbol")
            else Array.sub (final, i)
        | symIndex (ToSection s) =
            if s < 0 orelse s >= nsec then E.fail (E.InvalidRelocation, "ELF-REL-SEC", "relocation of no section")
            else 1 + s
      val _ =
        List.foldl
          (fn ((si, rs), k) =>
             let
               val () = alignOut wordAlign
               val off = ByteBuf.length out
               val () = List.app (fn {offset, rawType, target, addend} =>
                                    pushRelaEntry (is64, ord, out, useRela,
                                                   {offset = offset, symIndex = symIndex target, rawType = rawType,
                                                    addend = addend})) rs
               val name = (if useRela then ".rela" else ".rel") ^ #name (Vector.sub (secs, si))
             in
               Array.update (shdrs, k, {nameOff = addTo shstrB name, shType = if useRela then shtRela else shtRel,
                                        flags = shfInfoLink, addr = zero, offset = IntInf.fromInt off,
                                        size = IntInf.fromInt (ByteBuf.length out - off), link = symtabIx,
                                        info = si + 1, addrAlign = wordAlign, entSize = IntInf.fromInt entRel});
               k + 1
             end)
          (1 + nsec) relocs
      (* .symtab: the locals, then the others, in their final order *)
      val () = alignOut wordAlign
      val symOff = ByteBuf.length out
      val xndxB = ByteBuf.new (if needSymShndx then 4 * (1 + nsec + nsym) else 4)
      val () = ByteBuf.pushZeros (out, entSym)
      val () = if needSymShndx then ByteBuf.pushU32 ord (xndxB, 0w0) else ()
      val () = Vector.appi (fn (i, _) =>
                 let
                   val secIdx = i + 1
                   val stShndx = if secIdx >= shnLoreserve then shnXindex else secIdx
                 in
                   if needSymShndx then ByteBuf.pushU32 ord (xndxB, Word32.fromInt secIdx) else ();
                   pushSymEntry (is64, ord, out, {nameOff = 0, bind = StbLocal, symType = SttSection,
                                                 visibility = StvDefault, shndx = stShndx, value = zero, size = zero})
                 end) secs
      fun shndxPair p =
        case p of
          Undefined => (shnUndef, 0)
        | Absolute => (shnAbs, 0)
        | Common => (shnCommon, 0)
        | InSection s =>
            if s < 0 orelse s >= nsec then E.fail (E.InvalidSymbol, "ELF-SYM-SEC", "symbol section index out of range")
            else
              let val idx = s + 1
              in if idx >= shnLoreserve then (shnXindex, idx) else (idx, idx) end
      fun pushSyms pick =
        Vector.app (fn (s as {name, bind, symType, visibility, place, value, size} : rel_symbol) =>
                      if pick s then
                        let val (stShndx, extIdx) = shndxPair place
                        in
                          if needSymShndx then ByteBuf.pushU32 ord (xndxB, Word32.fromInt extIdx) else ();
                          pushSymEntry (is64, ord, out, {nameOff = addTo strB name, bind = bind, symType = symType,
                                                        visibility = visibility, shndx = stShndx, value = value,
                                                        size = size})
                        end
                      else ()) syms
      val () = pushSyms (fn s => #bind s = StbLocal)
      val () = pushSyms (fn s => #bind s <> StbLocal)
      val () = Array.update (shdrs, symtabIx, {nameOff = addTo shstrB ".symtab", shType = shtSymtab, flags = zero,
                                               addr = zero, offset = IntInf.fromInt symOff,
                                               size = IntInf.fromInt (ByteBuf.length out - symOff), link = strtabIx,
                                               info = firstGlobal, addrAlign = wordAlign,
                                               entSize = IntInf.fromInt entSym})
      val () =
        if needSymShndx then
          let
            val () = ByteBuf.padAlign (out, 4)
            val xOff = ByteBuf.length out
            val xVec = ByteBuf.toVector xndxB
            val () = ByteBuf.pushBytes (out, xVec)
          in
            Array.update (shdrs, symShndxIx, {nameOff = addTo shstrB ".symtab_shndx", shType = shtSymtabShndx, flags = zero,
                                              addr = zero, offset = IntInf.fromInt xOff,
                                              size = IntInf.fromInt (Word8Vector.length xVec), link = symtabIx,
                                              info = 0, addrAlign = IntInf.fromInt 4, entSize = IntInf.fromInt 4})
          end
        else ()
      val strOff = ByteBuf.length out
      val () = ByteBuf.pushBytes (out, ByteBuf.toVector strB)
      val () = Array.update (shdrs, strtabIx, {nameOff = addTo shstrB ".strtab", shType = shtStrtab, flags = zero,
                                               addr = zero, offset = IntInf.fromInt strOff,
                                               size = IntInf.fromInt (ByteBuf.length strB), link = 0, info = 0,
                                               addrAlign = IntInf.fromInt 1, entSize = zero})
      val shstrName = addTo shstrB ".shstrtab"
      val shstrOff = ByteBuf.length out
      val () = ByteBuf.pushBytes (out, ByteBuf.toVector shstrB)
      val () = Array.update (shdrs, shstrIx, {nameOff = shstrName, shType = shtStrtab, flags = zero, addr = zero,
                                              offset = IntInf.fromInt shstrOff,
                                              size = IntInf.fromInt (ByteBuf.length shstrB), link = 0, info = 0,
                                              addrAlign = IntInf.fromInt 1, entSize = zero})
      val () = alignOut wordAlign
      val shoff = ByteBuf.length out
      val () = Array.app (fn sh => pushShdr (is64, ord, out, sh)) shdrs
      val hv = encodeHeader {width = #width target, endian = ord, osAbi = 0, abiVersion = 0, elfType = EtRel,
                             arch = arch, machine = archToMachine arch, entry = zero, phoff = zero,
                             shoff = IntInf.fromInt shoff, flags = 0w0, phnum = 0,
                             shnum = if extShnum then 0 else nshdr,
                             shstrndx = if extShstr then shnXindex else shstrIx}
      val () = Word8Vector.appi (fn (i, w) => ByteBuf.update (out, i, w)) hv
    in
      ByteBuf.toVector out
    end

  fun setBuildId (bid : Word8Vector.vector, bytes : Word8Vector.vector) : Word8Vector.vector =
    let
      val e = parse BinfmtLimits.defaults bytes
      val hdr = #header e
      val target : A.target = {format = A.Elf, arch = #arch hdr, width = #width hdr, endian = #endian hdr, os = A.Linux}
      val symStrIdx =
        case List.find (fn s => #shType s = shtSymtab) (#sections e) of
          SOME s => #link s
        | NONE => ~1
      val keepSecs =
        List.mapPartial (fn s =>
          if #shType s = shtNull orelse #shType s = shtSymtab orelse #shType s = shtSymtabShndx
             orelse #shType s = shtRela orelse #shType s = shtRel
             orelse #index s = #shstrndx hdr orelse #index s = symStrIdx
             orelse #name s = ".note.gnu.build-id" then NONE
          else SOME {name = #name s, shType = #shType s, flags = #flags s, addrAlign = #addrAlign s, entSize = #entSize s, data = #data s}) (#sections e)
      val noteSec : obj_section = {
        name = ".note.gnu.build-id", shType = shtNote, flags = shfAlloc,
        addrAlign = IntInf.fromInt 4, entSize = zeroInf,
        data = encodeNoteOrd (#endian hdr, {name = "GNU", noteType = 0w3, desc = bid})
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
