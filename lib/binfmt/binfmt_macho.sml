(* Complete Mach-O 32/64-bit (LE & BE) and Universal Fat binary reader,
   writer, and ad-hoc SHA-256 CodeDirectory builder
   (docs/plans/lib/binfmt.md, M5).

   Implements: BINFMT_MACHO *)
structure BinfmtMacho :> BINFMT_MACHO =
struct
  structure E = BinfmtError
  structure A = BinfmtArch

  datatype file_type = MhObject | MhExecute | MhDylib | MhBundle | MhDsym | MhOther of int

  type header = {
    width : A.bit_width,
    endian : Binary.order,
    cpuType : Word32.word,
    cpuSubType : Word32.word,
    arch : A.arch,
    fileType : file_type,
    ncmds : int,
    sizeofcmds : int,
    flags : Word32.word
  }

  type relocation = {
    address : int,
    symbolNum : int,
    symbolName : string,
    pcRel : bool,
    lengthLog2 : int,
    isExtern : bool,
    rawType : int,
    kind : A.reloc_kind
  }

  type section = {
    index : int,
    sectName : string,
    segName : string,
    addr : IntInf.int,
    size : IntInf.int,
    offset : int,
    alignLog2 : int,
    flags : Word32.word,
    data : Word8Vector.vector,
    relocations : relocation list
  }

  type segment = {
    segName : string,
    vmAddr : IntInf.int,
    vmSize : IntInf.int,
    fileOff : IntInf.int,
    fileSize : IntInf.int,
    maxProt : Word32.word,
    initProt : Word32.word,
    flags : Word32.word,
    sections : section list
  }

  type symbol = {
    index : int,
    name : string,
    nType : int,
    isExternal : bool,
    isDefined : bool,
    nSect : int,
    nDesc : int,
    value : IntInf.int
  }

  type fat_slice = {
    cpuType : Word32.word,
    cpuSubType : Word32.word,
    arch : A.arch,
    offset : IntInf.int,
    size : IntInf.int,
    alignLog2 : int,
    data : Word8Vector.vector
  }

  type macho = {
    header : header,
    segments : segment list,
    sections : section list,
    symbols : symbol list,
    dylibs : string list,
    rpaths : string list,
    uuid : Word8Vector.vector option,
    entryOff : IntInf.int option,
    functionStarts : IntInf.int list,
    hasCodeSignature : bool
  }

  type obj_section_spec = {sectName : string, segName : string, alignLog2 : int, flags : Word32.word, data : Word8Vector.vector}
  type obj_symbol_spec = {name : string, sectionIndex : int, isExternal : bool, value : IntInf.int}
  type obj_reloc_spec = {sectionIndex : int, address : int, symName : string, kind : A.reloc_kind}

  val zeroInf = IntInf.fromInt 0
  val noBytes = Word8Vector.fromList []

  fun addFits (a : int, b : int, limit : int) : bool =
    a >= 0 andalso b >= 0 andalso a <= limit andalso b <= limit - a

  fun mulAddFits (base : int, count : int, stride : int, limit : int) : bool =
    base >= 0 andalso base <= limit andalso count >= 0 andalso stride >= 0
    andalso (stride = 0 orelse count <= (limit - base) div stride)

  fun subVec (v, s, len) =
    if len <= 0 orelse s < 0 orelse s >= Word8Vector.length v then noBytes
    else Word8VectorSlice.vector (Word8VectorSlice.slice (v, s, SOME (Int.min (len, Word8Vector.length v - s))))

  (* A 64-bit offset or size from the file as an int, clamped to
     [-1, 2^30 - 1] so that no host's int overflows; subVec clamps it to the
     bytes there are. *)
  fun clampInt (n : IntInf.int) : int =
    if IntInf.> (n, IntInf.fromInt 0x3FFFFFFF) then 0x3FFFFFFF
    else if IntInf.< (n, IntInf.fromInt ~1) then ~1
    else IntInf.toInt n

  fun readCStringBounded (v : Word8Vector.vector, off : int, limit : int) : string =
    let val hi = Int.min (limit, Word8Vector.length v)
        fun find i = if i >= hi orelse Word8Vector.sub (v, i) = 0w0 then i else find (i + 1)
    in if off < 0 orelse off >= hi then "" else Byte.bytesToString (subVec (v, off, find off - off)) end

  fun readFixed16 (v, off) =
    if not (addFits (off, 16, Word8Vector.length v)) then ""
    else
      let fun stop i = if i >= 16 orelse Word8Vector.sub (v, off + i) = 0w0 then i else stop (i + 1)
      in Byte.bytesToString (subVec (v, off, stop 0)) end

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

  fun pushFixed16 (b, s) =
    let val raw = Byte.stringToBytes s val take = Int.min (16, Word8Vector.length raw)
    in ByteBuf.pushSlice (b, Word8VectorSlice.slice (raw, 0, SOME take)); ByteBuf.pushZeros (b, 16 - take) end

  fun cpuTypeToArch (ct : Word32.word) : A.arch =
    if ct = 0wx01000007 then A.X86_64
    else if ct = 0wx00000007 then A.X86
    else if ct = 0wx0100000C then A.AArch64
    else if ct = 0wx0000000C then A.Arm
    else if ct = 0wx01000012 then A.PowerPC64
    else if ct = 0wx00000012 then A.PowerPC32
    else A.UnknownArch (Word32.toInt (Word32.andb (ct, 0wxFFFFFF)))

  fun archToCpuType A.X86_64 = (0wx01000007 : Word32.word, 0wx00000003 : Word32.word)
    | archToCpuType A.AArch64 = (0wx0100000C, 0wx00000000)
    | archToCpuType A.X86 = (0wx00000007, 0wx00000003)
    | archToCpuType A.PowerPC64 = (0wx01000012, 0wx00000000)
    | archToCpuType _ = E.fail (E.UnsupportedArch, "MACHO-ARCH", "unsupported Mach-O architecture")

  fun relocKindFromMacho (arch : A.arch, pcRel : bool, raw : int) : A.reloc_kind =
    case (arch, raw, pcRel) of
      (A.X86_64, 0, false) => A.Abs64
    | (A.X86_64, 1, true)  => A.PcRel32
    | (A.X86_64, 2, true)  => A.Plt32
    | (A.X86_64, 4, true)  => A.GotPcRel
    | (A.AArch64, 0, false) => A.Abs64
    | (A.AArch64, 2, true)  => A.AArch64Call26
    | (A.AArch64, 3, true)  => A.AArch64AdrpPage21
    | (A.AArch64, 4, false) => A.AArch64AddLo12
    | _ => A.RawReloc raw

  fun relocKindToMacho (arch : A.arch, k : A.reloc_kind) : bool * int * int =
    (* Returns (pcRel, lengthLog2, rawType) *)
    case (arch, k) of
      (A.X86_64, A.Abs64) => (false, 3, 0)
    | (A.X86_64, A.PcRel32) => (true, 2, 1)
    | (A.X86_64, A.Plt32) => (true, 2, 2)
    | (A.X86_64, A.GotPcRel) => (true, 2, 4)
    | (A.AArch64, A.Abs64) => (false, 3, 0)
    | (A.AArch64, A.AArch64Call26) => (true, 2, 2)
    | (A.AArch64, A.AArch64AdrpPage21) => (true, 2, 3)
    | (A.AArch64, A.AArch64AddLo12) => (false, 2, 4)
    | (_, A.RawReloc r) => (false, 2, r)
    | _ => (true, 2, 1)

  fun isMachO (v : Word8Vector.vector) : bool =
    if Word8Vector.length v < 4 then false
    else
      let val w = Binary.getU32BE (v, 0)
      in w = 0wxFEEDFACE orelse w = 0wxCEFAEDFE orelse w = 0wxFEEDFACF orelse w = 0wxCFFAEDFE end

  fun isFat (v : Word8Vector.vector) : bool =
    if Word8Vector.length v < 4 then false
    else let val w = Binary.getU32BE (v, 0) in w = 0wxCAFEBABE orelse w = 0wxCAFEBABF end

  fun parse (lim : BinfmtLimits.limits) (v : Word8Vector.vector) : macho =
    let
      val n = Word8Vector.length v
      val nInf = IntInf.fromInt n
      val isStrict = (#mode lim = BinfmtLimits.Strict)
      val () =
        if n > #maxFileBytes lim then E.fail (E.LimitExceeded, "MACHO-SIZE", "Mach-O exceeds maxFileBytes")
        else if n < 28 then E.failAt (E.TruncatedData, "MACHO-HDR", SOME 0, "truncated Mach-O header")
        else ()
      val magicBE = Binary.getU32BE (v, 0)
      val (width, ord) =
        if magicBE = 0wxFEEDFACF then (A.Bits64, Binary.BigEndian)
        else if magicBE = 0wxCFFAEDFE then (A.Bits64, Binary.LittleEndian)
        else if magicBE = 0wxFEEDFACE then (A.Bits32, Binary.BigEndian)
        else if magicBE = 0wxCEFAEDFE then (A.Bits32, Binary.LittleEndian)
        else E.failAt (E.InvalidMagic, "MACHO-MAG", SOME 0, "invalid Mach-O magic")
      val is64 = (width = A.Bits64)
      val hdrSz = if is64 then 32 else 28
      val () = if n < hdrSz then E.fail (E.TruncatedData, "MACHO-HDR64", "truncated Mach-O header") else ()
      val cpuType = Binary.getU32 ord (v, 4)
      val cpuSubType = Binary.getU32 ord (v, 8)
      val arch = cpuTypeToArch cpuType
      val ft =
        case Option.getOpt (Binary.u32ToInt (Binary.getU32 ord (v, 12)), 0) of
          1 => MhObject | 2 => MhExecute | 6 => MhDylib | 8 => MhBundle | 10 => MhDsym | k => MhOther k
      val ncmdsW = Binary.getU32 ord (v, 16)
      val maxCmdsInf = IntInf.min (IntInf.fromInt 0x3FFFFFFF, IntInf.* (IntInf.fromInt (#maxSegments lim), IntInf.fromInt 4))
      val () =
        if IntInf.> (Word32.toLargeInt ncmdsW, maxCmdsInf) then
          E.fail (E.LimitExceeded, "MACHO-NCMDS", "too many Mach-O load commands")
        else ()
      val ncmds = IntInf.toInt (Word32.toLargeInt ncmdsW)
      val szCmds =
        case Binary.u32ToInt (Binary.getU32 ord (v, 20)) of
          SOME s => if addFits (hdrSz, s, n) then s else E.fail (E.TruncatedData, "MACHO-CMDS", "load commands exceed EOF")
        | NONE => E.fail (E.TruncatedData, "MACHO-CMDS", "load commands exceed EOF")
      val cmdsEnd = hdrSz + szCmds
      val flags = Binary.getU32 ord (v, 24)

      val symOffRef = ref ~1 val nSymsRef = ref 0 val strOffRef = ref ~1 val strSzRef = ref 0
      val rawSegsRev = ref ([] : (segment * (section * int * Word32.word) list) list)
      val dylibsRev = ref ([] : string list)
      val rpathsRev = ref ([] : string list)
      val uuidRef = ref (NONE : Word8Vector.vector option)
      val entryRef = ref (NONE : IntInf.int option)
      val fnStartsRef = ref ([] : IntInf.int list)
      val hasSigRef = ref false
      val secOrd = ref 0
      val secDataBudget =
        IntInf.min (IntInf.fromInt (#maxFileBytes lim),
                    IntInf.max (IntInf.fromInt 65536, IntInf.* (nInf, IntInf.fromInt 2)))
      val totalSecBytes = ref zeroInf

      fun walkCmds (i, off) =
        if i >= ncmds orelse not (addFits (off, 8, cmdsEnd)) then ()
        else
          let
            val cmd = Binary.getU32 ord (v, off)
            val cmdSz =
              case Binary.u32ToInt (Binary.getU32 ord (v, off + 4)) of
                SOME cs =>
                  if cs < 8 orelse not (addFits (off, cs, cmdsEnd)) then
                    E.fail (E.TruncatedData, "MACHO-LC", "truncated load command")
                  else cs
              | NONE => E.fail (E.TruncatedData, "MACHO-LC", "truncated load command")
            val () =
              if cmd = 0wx19 orelse cmd = 0wx01 then (* LC_SEGMENT_64 / LC_SEGMENT *)
                let
                  val isSeg64 = (cmd = 0wx19)
                  val segHdrSz = if isSeg64 then 72 else 56
                  val secEntSz = if isSeg64 then 80 else 68
                  val () =
                    if cmdSz < segHdrSz then E.fail (E.TruncatedData, "MACHO-SEG", "truncated segment load command")
                    else ()
                  val segName = readFixed16 (v, off + 8)
                  val (vmA, vmS, fOff, fSz, maxP, initP, nSectsW, sFl) =
                    if isSeg64 then
                      (Binary.getU64 ord (v, off + 24), Binary.getU64 ord (v, off + 32),
                       Binary.getU64 ord (v, off + 40), Binary.getU64 ord (v, off + 48),
                       Binary.getU32 ord (v, off + 56), Binary.getU32 ord (v, off + 60),
                       Binary.getU32 ord (v, off + 64), Binary.getU32 ord (v, off + 68))
                    else
                      (Word32.toLargeInt (Binary.getU32 ord (v, off + 24)), Word32.toLargeInt (Binary.getU32 ord (v, off + 28)),
                       Word32.toLargeInt (Binary.getU32 ord (v, off + 32)), Word32.toLargeInt (Binary.getU32 ord (v, off + 36)),
                       Binary.getU32 ord (v, off + 40), Binary.getU32 ord (v, off + 44),
                       Binary.getU32 ord (v, off + 48), Binary.getU32 ord (v, off + 52))
                  val remSecs = #maxSections lim - !secOrd
                  val () =
                    if IntInf.> (Word32.toLargeInt nSectsW, IntInf.fromInt remSecs) then
                      E.fail (E.LimitExceeded, "MACHO-SECS", "section count exceeds maxSections")
                    else ()
                  val nSects = IntInf.toInt (Word32.toLargeInt nSectsW)
                  val () =
                    if not (mulAddFits (segHdrSz, nSects, secEntSz, cmdSz)) then
                      E.fail (E.TruncatedData, "MACHO-SECTBL", "segment sections exceed load command")
                    else ()
                  val secsAndRel =
                    List.tabulate (nSects, fn k =>
                      let
                        val so = off + segHdrSz + k * secEntSz
                        val () = secOrd := !secOrd + 1
                        val idx = !secOrd
                        val sNm = readFixed16 (v, so)
                        val sgNm = readFixed16 (v, so + 16)
                        val (ad, sz, fOOpt, al, relOOpt, nRelW, fl) =
                          if isSeg64 then
                            (Binary.getU64 ord (v, so + 32), Binary.getU64 ord (v, so + 40),
                             Binary.u32ToInt (Binary.getU32 ord (v, so + 48)),
                             Option.getOpt (Binary.u32ToInt (Binary.getU32 ord (v, so + 52)), 0),
                             Binary.u32ToInt (Binary.getU32 ord (v, so + 56)),
                             Binary.getU32 ord (v, so + 60),
                             Binary.getU32 ord (v, so + 64))
                          else
                            (Word32.toLargeInt (Binary.getU32 ord (v, so + 32)), Word32.toLargeInt (Binary.getU32 ord (v, so + 36)),
                             Binary.u32ToInt (Binary.getU32 ord (v, so + 40)),
                             Option.getOpt (Binary.u32ToInt (Binary.getU32 ord (v, so + 44)), 0),
                             Binary.u32ToInt (Binary.getU32 ord (v, so + 48)),
                             Binary.getU32 ord (v, so + 52),
                             Binary.getU32 ord (v, so + 56))
                        val fO = Option.getOpt (fOOpt, 0)
                        val relO = Option.getOpt (relOOpt, ~1)
                        val sDat =
                          case fOOpt of
                            SOME fo =>
                              if fo > 0 andalso IntInf.> (sz, zeroInf) then
                                if IntInf.> (IntInf.+ (IntInf.fromInt fo, sz), nInf) then
                                  if isStrict then E.fail (E.TruncatedData, "MACHO-SECDATA", "section extends past EOF")
                                  else if fo < n then
                                    let
                                      val copyLen = n - fo
                                      val nextTotal = IntInf.+ (!totalSecBytes, IntInf.fromInt copyLen)
                                      val () =
                                        if IntInf.> (nextTotal, secDataBudget) then
                                          E.fail (E.LimitExceeded, "MACHO-SECBOMB", "cumulative section bytes exceed limit")
                                        else totalSecBytes := nextTotal
                                    in subVec (v, fo, copyLen) end
                                  else noBytes
                                else
                                  let
                                    val copyLen = IntInf.toInt sz
                                    val nextTotal = IntInf.+ (!totalSecBytes, IntInf.fromInt copyLen)
                                    val () =
                                      if IntInf.> (nextTotal, secDataBudget) then
                                        E.fail (E.LimitExceeded, "MACHO-SECBOMB", "cumulative section bytes exceed limit")
                                      else totalSecBytes := nextTotal
                                  in subVec (v, fo, copyLen) end
                              else noBytes
                          | NONE =>
                              if isStrict andalso IntInf.> (sz, zeroInf) then
                                E.fail (E.TruncatedData, "MACHO-SECDATA", "section offset out of range")
                              else noBytes
                        val sec : section = {index = idx, sectName = sNm, segName = sgNm, addr = ad, size = sz, offset = fO, alignLog2 = al, flags = fl, data = sDat, relocations = []}
                      in (sec, relO, nRelW) end)
                  val seg : segment = {segName = segName, vmAddr = vmA, vmSize = vmS, fileOff = fOff, fileSize = fSz, maxProt = maxP, initProt = initP, flags = sFl, sections = List.map #1 secsAndRel}
                in rawSegsRev := (seg, secsAndRel) :: !rawSegsRev end
              else if cmd = 0wx02 andalso cmdSz >= 24 then (* LC_SYMTAB *)
                let
                  val nSymsW = Binary.getU32 ord (v, off + 12)
                  val ns =
                    if IntInf.> (Word32.toLargeInt nSymsW, IntInf.fromInt (#maxSymbols lim)) then
                      if isStrict then E.fail (E.LimitExceeded, "MACHO-SYMS", "symbol count exceeds maxSymbols")
                      else #maxSymbols lim
                    else IntInf.toInt (Word32.toLargeInt nSymsW)
                in
                  symOffRef := Option.getOpt (Binary.u32ToInt (Binary.getU32 ord (v, off + 8)), ~1);
                  nSymsRef := ns;
                  strOffRef := Option.getOpt (Binary.u32ToInt (Binary.getU32 ord (v, off + 16)), ~1);
                  strSzRef := Option.getOpt (Binary.u32ToInt (Binary.getU32 ord (v, off + 20)), ~1)
                end
              else if (cmd = 0wx0C orelse cmd = 0wx0D orelse cmd = 0wx80000018 orelse cmd = 0wx8000001F) andalso cmdSz >= 24 then
                (case Binary.u32ToInt (Binary.getU32 ord (v, off + 8)) of
                   SOME nmOff =>
                     if nmOff >= 8 andalso nmOff < cmdSz then
                       dylibsRev := readCStringBounded (v, off + nmOff, off + cmdSz) :: !dylibsRev
                     else ()
                 | NONE => ())
              else if cmd = 0wx8000001C andalso cmdSz >= 12 then
                (case Binary.u32ToInt (Binary.getU32 ord (v, off + 8)) of
                   SOME nmOff =>
                     if nmOff >= 8 andalso nmOff < cmdSz then
                       rpathsRev := readCStringBounded (v, off + nmOff, off + cmdSz) :: !rpathsRev
                     else ()
                 | NONE => ())
              else if cmd = 0wx1B andalso cmdSz >= 24 then
                uuidRef := SOME (subVec (v, off + 8, 16))
              else if cmd = 0wx80000028 andalso cmdSz >= 24 then
                entryRef := SOME (Binary.getU64 ord (v, off + 8))
              else if cmd = 0wx26 andalso cmdSz >= 16 then (* LC_FUNCTION_STARTS *)
                (case (Binary.u32ToInt (Binary.getU32 ord (v, off + 8)), Binary.u32ToInt (Binary.getU32 ord (v, off + 12))) of
                   (SOME dOff, SOME dSz) =>
                     if dOff > 0 andalso dOff < n andalso dSz > 0 then
                       let
                         val stop = if addFits (dOff, dSz, n) then dOff + dSz else n
                         val maxFns = #maxSymbols lim
                         fun lp (p, cur, cnt, acc) =
                           if p >= stop orelse cnt >= maxFns then List.rev acc
                           else
                             case Leb128.decodeUnsignedBounded {maxBytes = 10, allowNonMinimal = true} (v, p) of
                               NONE => List.rev acc
                             | SOME (d, nxt) =>
                                 if nxt > stop orelse d = zeroInf then List.rev acc
                                 else let val cur' = IntInf.+ (cur, d) in lp (nxt, cur', cnt + 1, cur' :: acc) end
                       in fnStartsRef := lp (dOff, zeroInf, 0, []) end
                     else ()
                 | _ => ())
              else if cmd = 0wx1D then hasSigRef := true
              else ()
          in walkCmds (i + 1, off + cmdSz) end

      val () = walkCmds (0, hdrSz)

      (* Decode symbols *)
      val symOff = !symOffRef val nSyms = !nSymsRef
      val strOff = !strOffRef val strSz = !strSzRef
      val strEnd =
        if strOff > 0 andalso strOff < n then
          if strSz >= 0 andalso addFits (strOff, strSz, n) then strOff + strSz else n
        else 0
      val entSz = if is64 then 16 else 12
      val symbols : symbol list =
        if nSyms <= 0 then []
        else if symOff <= 0 orelse not (mulAddFits (symOff, nSyms, entSz, n)) then
          if isStrict then E.fail (E.TruncatedData, "MACHO-SYMTBL", "truncated Mach-O symbol table")
          else []
        else
          List.tabulate (nSyms, fn i =>
            let
              val o1 = symOff + i * entSz
              val strXOpt = Binary.u32ToInt (Binary.getU32 ord (v, o1))
              val nType = Word8.toInt (Word8Vector.sub (v, o1 + 4))
              val nSect = Word8.toInt (Word8Vector.sub (v, o1 + 5))
              val nDesc = Binary.getU16 ord (v, o1 + 6)
              val vl = if is64 then Binary.getU64 ord (v, o1 + 8) else Word32.toLargeInt (Binary.getU32 ord (v, o1 + 8))
              val nm =
                case strXOpt of
                  SOME sx =>
                    if strOff > 0 andalso sx < strEnd - strOff then readCStringBounded (v, strOff + sx, strEnd)
                    else ""
                | NONE => ""
              val isStab = nType >= 0x20
              val isExt = (not isStab) andalso (nType mod 2 = 1)
              val nTypeKind = (nType div 2) mod 8
              val isDef = (not isStab) andalso ((nTypeKind = 7 andalso nSect > 0) orelse nTypeKind = 1)
            in {index = i, name = nm, nType = nType, isExternal = isExt, isDefined = isDef, nSect = nSect, nDesc = nDesc, value = vl} end)

      val symVec = Vector.fromList symbols
      val remRels = ref (#maxRelocations lim)
      fun decodeRelocSlice (relOff : int, cnt : int) : relocation list =
        List.tabulate (cnt, fn i =>
          let
            val o1 = relOff + i * 8
            val addr = Option.getOpt (Binary.u32ToInt (Binary.getU32 ord (v, o1)), 0)
            val info = Binary.getU32 ord (v, o1 + 4)
            val (sNum, pcRel, lenL2, ext, rtp) =
              case ord of
                Binary.LittleEndian =>
                  (Word32.toInt (Word32.andb (info, 0wxFFFFFF)),
                   Word32.andb (Word32.>> (info, 0w24), 0w1) <> 0w0,
                   Word32.toInt (Word32.andb (Word32.>> (info, 0w25), 0w3)),
                   Word32.andb (Word32.>> (info, 0w27), 0w1) <> 0w0,
                   Word32.toInt (Word32.andb (Word32.>> (info, 0w28), 0wxF)))
              | Binary.BigEndian =>
                  (Word32.toInt (Word32.>> (info, 0w8)),
                   Word32.andb (Word32.>> (info, 0w7), 0w1) <> 0w0,
                   Word32.toInt (Word32.andb (Word32.>> (info, 0w5), 0w3)),
                   Word32.andb (Word32.>> (info, 0w4), 0w1) <> 0w0,
                   Word32.toInt (Word32.andb (info, 0wxF)))
            val sNm = if ext andalso sNum >= 0 andalso sNum < Vector.length symVec then #name (Vector.sub (symVec, sNum)) else ""
          in {
            address = addr, symbolNum = sNum, symbolName = sNm, pcRel = pcRel,
            lengthLog2 = lenL2, isExtern = ext, rawType = rtp,
            kind = relocKindFromMacho (arch, pcRel, rtp)
          } end)
      fun parseRels (relOff : int, nRelW : Word32.word) : relocation list =
        let val nRelInf = Word32.toLargeInt nRelW
        in
          if relOff <= 0 orelse nRelInf = zeroInf then []
          else if IntInf.> (nRelInf, IntInf.fromInt (!remRels)) then
            if isStrict then E.fail (E.LimitExceeded, "MACHO-RELS", "relocation count exceeds maxRelocations")
            else
              let val cnt = !remRels
              in
                if not (mulAddFits (relOff, cnt, 8, n)) then []
                else (remRels := 0; decodeRelocSlice (relOff, cnt))
              end
          else
            let val nRel = IntInf.toInt nRelInf
            in
              if not (mulAddFits (relOff, nRel, 8, n)) then
                if isStrict then E.fail (E.TruncatedData, "MACHO-RELTBL", "truncated Mach-O relocations")
                else []
              else (remRels := !remRels - nRel; decodeRelocSlice (relOff, nRel))
            end
        end

      val segments =
        List.map (fn (seg, secsAndRel) =>
          let
            val secs' = List.map (fn (s, ro, nr) =>
              {index = #index s, sectName = #sectName s, segName = #segName s, addr = #addr s, size = #size s,
               offset = #offset s, alignLog2 = #alignLog2 s, flags = #flags s, data = #data s,
               relocations = parseRels (ro, nr)}) secsAndRel
          in {segName = #segName seg, vmAddr = #vmAddr seg, vmSize = #vmSize seg, fileOff = #fileOff seg, fileSize = #fileSize seg, maxProt = #maxProt seg, initProt = #initProt seg, flags = #flags seg, sections = secs'} end) (List.rev (!rawSegsRev))

      val allSections = List.concat (List.map #sections segments)
      val hdr : header = {
        width = width, endian = ord, cpuType = cpuType, cpuSubType = cpuSubType,
        arch = arch, fileType = ft, ncmds = ncmds, sizeofcmds = szCmds, flags = flags
      }
    in {
      header = hdr, segments = segments, sections = allSections, symbols = symbols,
      dylibs = List.rev (!dylibsRev), rpaths = List.rev (!rpathsRev),
      uuid = !uuidRef, entryOff = !entryRef, functionStarts = !fnStartsRef,
      hasCodeSignature = !hasSigRef
    } end

  fun parseFat (lim : BinfmtLimits.limits) (v : Word8Vector.vector) : fat_slice list =
    let
      val n = Word8Vector.length v
      val nInf = IntInf.fromInt n
      val isStrict = (#mode lim = BinfmtLimits.Strict)
      val () =
        if n > #maxFileBytes lim then E.fail (E.LimitExceeded, "MACHO-SIZE", "Mach-O Fat exceeds maxFileBytes")
        else if n < 8 orelse not (isFat v) then E.failAt (E.InvalidMagic, "MACHO-FAT", SOME 0, "not a Mach-O Fat binary")
        else ()
      val is64 = (Binary.getU32BE (v, 0) = 0wxCAFEBABF)
      val cntW = Binary.getU32BE (v, 4)
      val () = if IntInf.> (Word32.toLargeInt cntW, IntInf.fromInt 64) then E.fail (E.LimitExceeded, "MACHO-FATCNT", "too many Fat slices") else ()
      val cnt = IntInf.toInt (Word32.toLargeInt cntW)
      val entSz = if is64 then 32 else 20
      val () = if not (mulAddFits (8, cnt, entSz, n)) then E.fail (E.TruncatedData, "MACHO-FATTBL", "truncated Fat header") else ()
      val sliceBudget =
        IntInf.min (IntInf.fromInt (#maxFileBytes lim),
                    IntInf.max (IntInf.fromInt 65536, IntInf.* (nInf, IntInf.fromInt 2)))
      val totalSliceBytes = ref zeroInf
    in
      List.tabulate (cnt, fn i =>
        let
          val o1 = 8 + i * entSz
          val ct = Binary.getU32BE (v, o1)
          val cst = Binary.getU32BE (v, o1 + 4)
          val (fOff, fSz, al) =
            if is64 then (Binary.getU64BE (v, o1 + 8), Binary.getU64BE (v, o1 + 16), Option.getOpt (Binary.u32ToInt (Binary.getU32BE (v, o1 + 24)), 12))
            else (Word32.toLargeInt (Binary.getU32BE (v, o1 + 8)), Word32.toLargeInt (Binary.getU32BE (v, o1 + 12)), Option.getOpt (Binary.u32ToInt (Binary.getU32BE (v, o1 + 16)), 12))
          val () =
            if isStrict andalso IntInf.> (IntInf.+ (fOff, fSz), nInf) then
              E.fail (E.TruncatedData, "MACHO-FATSLICE", "Fat slice extends past EOF")
            else ()
          val offI = clampInt fOff
          val szI = clampInt fSz
          val copyLen = if offI >= 0 andalso offI < n andalso szI > 0 then Int.min (szI, n - offI) else 0
          val () =
            if copyLen > 0 then
              let val nextTotal = IntInf.+ (!totalSliceBytes, IntInf.fromInt copyLen)
              in
                if IntInf.> (nextTotal, sliceBudget) then
                  E.fail (E.LimitExceeded, "MACHO-FATBOMB", "cumulative Fat slice bytes exceed limit")
                else totalSliceBytes := nextTotal
              end
            else ()
          val dat = subVec (v, offI, copyLen)
        in {cpuType = ct, cpuSubType = cst, arch = cpuTypeToArch ct, offset = fOff, size = fSz, alignLog2 = al, data = dat} end)
    end

  fun extractArch (lim : BinfmtLimits.limits) (arch : A.arch, v : Word8Vector.vector) : macho option =
    case List.find (fn sl => #arch sl = arch) (parseFat lim v) of
      SOME sl => SOME (parse lim (#data sl))
    | NONE => NONE

  (* ---- Mach-O 64-bit Relocatable Object Writer ---- *)

  fun encodeObject64 {arch, sections : obj_section_spec list, symbols : obj_symbol_spec list, relocations : obj_reloc_spec list}
      : Word8Vector.vector =
    let
      val (cpuType, cpuSubType) = archToCpuType arch
      val nSecs = length sections
      val segCmdSz = 72 + nSecs * 80
      val symCmdSz = 24
      val szCmds = segCmdSz + symCmdSz
      val dataStart = 32 + szCmds

      val () = List.app (fn s : obj_symbol_spec =>
        if #sectionIndex s < 0 orelse #sectionIndex s > nSecs then
          E.fail (E.InvalidSymbol, "MACHO-SYM-SEC", "Mach-O symbol sectionIndex out of range")
        else ()) symbols
      val () = List.app (fn r : obj_reloc_spec =>
        if #sectionIndex r < 1 orelse #sectionIndex r > nSecs then
          E.fail (E.InvalidRelocation, "MACHO-REL-SEC", "Mach-O relocation sectionIndex out of range")
        else ()) relocations

      val allSyms =
        let
          val {find = hasSym, insert = addSym} = makeStrMap (length symbols + length relocations)
          val () = List.app (fn s : obj_symbol_spec => addSym (#name s, 1)) symbols
          val extraRev =
            List.foldl (fn (r : obj_reloc_spec, acc) =>
              case hasSym (#symName r) of
                SOME _ => acc
              | NONE =>
                  (addSym (#symName r, 1);
                   {name = #symName r, sectionIndex = 0, isExternal = true, value = zeroInf} :: acc)) [] relocations
        in symbols @ List.rev extraRev end

      val {find = findSym, insert = insertSym} = makeStrMap (length allSyms)
      val _ = List.foldl (fn (s : obj_symbol_spec, i) =>
        (case findSym (#name s) of NONE => insertSym (#name s, i) | SOME _ => (); i + 1)) 0 allSyms
      fun symIdx nm = Option.getOpt (findSym nm, 0)

      val relsBySec = Array.array (nSecs + 1, [] : obj_reloc_spec list)
      val () = List.app (fn r : obj_reloc_spec =>
        Array.update (relsBySec, #sectionIndex r, r :: Array.sub (relsBySec, #sectionIndex r))) relocations

      val buf = ByteBuf.new 1024
      val () = ByteBuf.pushZeros (buf, dataStart)

      fun alignOf (s : obj_section_spec) =
        Word.toInt (Word.<< (0w1, Word.fromInt (Int.min (12, Int.max (0, #alignLog2 s)))))
      val maxAl = List.foldl (fn (s, m) => Int.max (m, alignOf s)) 1 sections
      val () = ByteBuf.padAlign (buf, maxAl)
      val segFileOff = ByteBuf.length buf
      val curVm = ref zeroInf
      fun alignUpInf (x : IntInf.int, a : int) : IntInf.int =
        let val aInf = IntInf.fromInt a
        in IntInf.* (IntInf.div (IntInf.+ (x, IntInf.fromInt (a - 1)), aInf), aInf) end
      val (_, secLaidRev) =
        List.foldl (fn (s : obj_section_spec, (idx, acc)) =>
          let
            val al = alignOf s
            val () = ByteBuf.padAlign (buf, al)
            val fOff = ByteBuf.length buf
            val vm = alignUpInf (!curVm, al)
            val sz = Word8Vector.length (#data s)
            val () = ByteBuf.pushBytes (buf, #data s)
            val () = curVm := IntInf.+ (vm, IntInf.fromInt sz)
          in (idx + 1, (idx, s, vm, fOff, sz) :: acc) end) (1, []) sections
      val secLaid = List.rev secLaidRev
      val totalVmSize = !curVm
      val totalFileSize = ByteBuf.length buf - segFileOff

      val secRelLaid =
        List.map (fn (idx, s, vm, fOff, sz) =>
          let
            val rs = List.rev (Array.sub (relsBySec, idx))
            val () = ByteBuf.padAlign (buf, 4)
            val relOff = if null rs then 0 else ByteBuf.length buf
            val () = List.app (fn r =>
              let
                val si = symIdx (#symName r)
                val (pcRel, lenL2, rtp) = relocKindToMacho (arch, #kind r)
                val info =
                  Word32.orb (Word32.fromInt (si mod 16777216),
                    Word32.orb (Word32.<< (if pcRel then 0w1 else 0w0, 0w24),
                      Word32.orb (Word32.<< (Word32.fromInt lenL2, 0w25),
                        Word32.orb (Word32.<< (0w1, 0w27), Word32.<< (Word32.fromInt rtp, 0w28)))))
              in
                ByteBuf.pushU32LE (buf, Word32.fromInt (#address r));
                ByteBuf.pushU32LE (buf, info)
              end) rs
          in (idx, s, vm, fOff, sz, relOff, length rs) end) secLaid

      val () = ByteBuf.padAlign (buf, 8)
      val symOff = ByteBuf.length buf
      val strBuf = ByteBuf.new 128
      val () = ByteBuf.pushByte (strBuf, 0w0)
      fun addStr "" = 0
        | addStr s = let val o1 = ByteBuf.length strBuf in ByteBuf.pushString (strBuf, s); ByteBuf.pushByte (strBuf, 0w0); o1 end

      val () = List.app (fn s =>
        let
          val nmO = addStr (#name s)
          val nType = (if #sectionIndex s > 0 then 0x0E else 0x00) + (if #isExternal s then 0x01 else 0x00)
        in
          ByteBuf.pushU32LE (buf, Word32.fromInt nmO);
          ByteBuf.pushIntByte (buf, nType);
          ByteBuf.pushIntByte (buf, #sectionIndex s);
          ByteBuf.pushU16LE (buf, 0);
          ByteBuf.pushU64LE (buf, #value s)
        end) allSyms

      val strOff = ByteBuf.length buf
      val strV = ByteBuf.toVector strBuf
      val () = ByteBuf.pushBytes (buf, strV)

      (* Backpatch Mach-O 64 header + LC_SEGMENT_64 + LC_SYMTAB *)
      val hBuf = ByteBuf.new dataStart
      val () = (
        ByteBuf.pushU32LE (hBuf, 0wxFEEDFACF);
        ByteBuf.pushU32LE (hBuf, cpuType);
        ByteBuf.pushU32LE (hBuf, cpuSubType);
        ByteBuf.pushU32LE (hBuf, 0w1); (* MH_OBJECT *)
        ByteBuf.pushU32LE (hBuf, 0w2); (* ncmds *)
        ByteBuf.pushU32LE (hBuf, Word32.fromInt szCmds);
        ByteBuf.pushU32LE (hBuf, 0w0);
        ByteBuf.pushU32LE (hBuf, 0w0);
        (* LC_SEGMENT_64 *)
        ByteBuf.pushU32LE (hBuf, 0wx19);
        ByteBuf.pushU32LE (hBuf, Word32.fromInt segCmdSz);
        pushFixed16 (hBuf, "");
        ByteBuf.pushU64LE (hBuf, zeroInf);
        ByteBuf.pushU64LE (hBuf, totalVmSize);
        ByteBuf.pushU64LE (hBuf, IntInf.fromInt segFileOff);
        ByteBuf.pushU64LE (hBuf, IntInf.fromInt totalFileSize);
        ByteBuf.pushU32LE (hBuf, 0w7); ByteBuf.pushU32LE (hBuf, 0w7);
        ByteBuf.pushU32LE (hBuf, Word32.fromInt nSecs);
        ByteBuf.pushU32LE (hBuf, 0w0);
        List.app (fn (_, s, vm, fOff, sz, relOff, nRel) => (
          pushFixed16 (hBuf, #sectName s);
          pushFixed16 (hBuf, #segName s);
          ByteBuf.pushU64LE (hBuf, vm);
          ByteBuf.pushU64LE (hBuf, IntInf.fromInt sz);
          ByteBuf.pushU32LE (hBuf, Word32.fromInt fOff);
          ByteBuf.pushU32LE (hBuf, Word32.fromInt (#alignLog2 s));
          ByteBuf.pushU32LE (hBuf, Word32.fromInt relOff);
          ByteBuf.pushU32LE (hBuf, Word32.fromInt nRel);
          ByteBuf.pushU32LE (hBuf, #flags s);
          ByteBuf.pushZeros (hBuf, 12)
        )) secRelLaid;
        (* LC_SYMTAB *)
        ByteBuf.pushU32LE (hBuf, 0wx02);
        ByteBuf.pushU32LE (hBuf, Word32.fromInt symCmdSz);
        ByteBuf.pushU32LE (hBuf, Word32.fromInt symOff);
        ByteBuf.pushU32LE (hBuf, Word32.fromInt (length allSyms));
        ByteBuf.pushU32LE (hBuf, Word32.fromInt strOff);
        ByteBuf.pushU32LE (hBuf, Word32.fromInt (Word8Vector.length strV))
      )
      val hVec = ByteBuf.toVector hBuf
      val () =
        let fun cp i = if i >= Word8Vector.length hVec then () else (ByteBuf.update (buf, i, Word8Vector.sub (hVec, i)); cp (i + 1))
        in cp 0 end
    in ByteBuf.toVector buf end

  fun encodeFat (slices : Word8Vector.vector list) : Word8Vector.vector =
    let
      val nSlices = length slices
      val page = 4096
      val hdrBytes = 8 + nSlices * 20
      val hdrPages = Int.max (page, ((hdrBytes + page - 1) div page) * page)
      val buf = ByteBuf.new (hdrPages + page * nSlices)
      val () = ByteBuf.pushZeros (buf, hdrPages)
      val meta =
        List.map (fn sl =>
          let
            val m = parse BinfmtLimits.defaults sl
            val () = ByteBuf.padAlign (buf, page)
            val off = ByteBuf.length buf
            val () = ByteBuf.pushBytes (buf, sl)
          in (#cpuType (#header m), #cpuSubType (#header m), off, Word8Vector.length sl) end) slices
      val hBuf = ByteBuf.new hdrBytes
      val () = (
        ByteBuf.pushU32BE (hBuf, 0wxCAFEBABE);
        ByteBuf.pushU32BE (hBuf, Word32.fromInt nSlices);
        List.app (fn (ct, cst, off, sz) => (
          ByteBuf.pushU32BE (hBuf, ct);
          ByteBuf.pushU32BE (hBuf, cst);
          ByteBuf.pushU32BE (hBuf, Word32.fromInt off);
          ByteBuf.pushU32BE (hBuf, Word32.fromInt sz);
          ByteBuf.pushU32BE (hBuf, 0w12) (* 2^12 = 4096 *)
        )) meta
      )
      val hVec = ByteBuf.toVector hBuf
      val () = let fun cp i = if i >= Word8Vector.length hVec then () else (ByteBuf.update (buf, i, Word8Vector.sub (hVec, i)); cp (i + 1)) in cp 0 end
    in ByteBuf.toVector buf end

  (* ---- Apple Ad-Hoc SHA-256 SuperBlob + CodeDirectory Emitter ---- *)

  fun encodeAdhocCodeSignature {identifier : string, imageBytes : Word8Vector.vector} : Word8Vector.vector =
    let
      val pageSz = 4096
      val n = Word8Vector.length imageBytes
      val nPages = if n = 0 then 0 else (n - 1) div pageSz + 1
      val idBytes = Byte.stringToBytes (identifier ^ "\000")
      val cdHdrLen = 88 (* version 0x00020400 CodeDirectory header *)
      val idOff = cdHdrLen
      val hashOff = idOff + Word8Vector.length idBytes
      val cdLen = hashOff + nPages * 32
      val cd = ByteBuf.new cdLen
      val () = (
        ByteBuf.pushU32BE (cd, 0wxFADE0C02); (* CSMAGIC_CODEDIRECTORY *)
        ByteBuf.pushU32BE (cd, Word32.fromInt cdLen);
        ByteBuf.pushU32BE (cd, 0wx00020400); (* version 2.4 *)
        ByteBuf.pushU32BE (cd, 0wx00000002); (* CS_ADHOC *)
        ByteBuf.pushU32BE (cd, Word32.fromInt hashOff);
        ByteBuf.pushU32BE (cd, Word32.fromInt idOff);
        ByteBuf.pushU32BE (cd, 0w0); (* nSpecialSlots *)
        ByteBuf.pushU32BE (cd, Word32.fromInt nPages);
        ByteBuf.pushU32BE (cd, Word32.fromInt n); (* codeLimit *)
        ByteBuf.pushIntByte (cd, 32); (* hashSize = SHA-256 *)
        ByteBuf.pushIntByte (cd, 2);  (* hashType = SHA-256 *)
        ByteBuf.pushIntByte (cd, 0);  (* platform *)
        ByteBuf.pushIntByte (cd, 12); (* pageSize = 2^12 *)
        ByteBuf.pushU32BE (cd, 0w0); (* spare2 *)
        ByteBuf.pushU32BE (cd, 0w0); (* scatterOffset *)
        ByteBuf.pushU32BE (cd, 0w0); (* teamOffset *)
        ByteBuf.pushU32BE (cd, 0w0); (* spare3 *)
        ByteBuf.pushU64BE (cd, zeroInf); (* codeLimit64 *)
        ByteBuf.pushU64BE (cd, zeroInf); (* execSegBase *)
        ByteBuf.pushU64BE (cd, zeroInf); (* execSegLimit *)
        ByteBuf.pushU64BE (cd, zeroInf); (* execSegFlags *)
        ByteBuf.pushBytes (cd, idBytes);
        let
          fun hashPages p =
            if p >= nPages then ()
            else
              let
                val off = p * pageSz
                val take = Int.min (pageSz, n - off)
                val h = Sha256.digestSlice (Word8VectorSlice.slice (imageBytes, off, SOME take))
              in ByteBuf.pushBytes (cd, h); hashPages (p + 1) end
        in hashPages 0 end
      )
      val cdVec = ByteBuf.toVector cd
      val sbLen = 12 + 8 + cdLen
      val sb = ByteBuf.new sbLen
      val () = (
        ByteBuf.pushU32BE (sb, 0wxFADE0CC0); (* CSMAGIC_EMBEDDED_SIGNATURE *)
        ByteBuf.pushU32BE (sb, Word32.fromInt sbLen);
        ByteBuf.pushU32BE (sb, 0w1);
        ByteBuf.pushU32BE (sb, 0w0); (* CSSLOT_CODEDIRECTORY *)
        ByteBuf.pushU32BE (sb, 0w20);
        ByteBuf.pushBytes (sb, cdVec)
      )
    in ByteBuf.toVector sb end
end
