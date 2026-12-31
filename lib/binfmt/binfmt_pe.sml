(* Complete Windows COFF (.obj) & PE32/PE32+ (.exe/.dll) reader and writer
   (docs/plans/lib/binfmt.md, M4).

   Implements: BINFMT_PE *)
structure BinfmtPe :> BINFMT_PE =
struct
  structure E = BinfmtError
  structure A = BinfmtArch

  datatype pe_kind = CoffObject | Pe32 | Pe32Plus

  type coff_header = {
    kind : pe_kind,
    machine : int,
    arch : A.arch,
    numberOfSections : int,
    timestamp : Word32.word,
    pointerToSymbolTable : int,
    numberOfSymbols : int,
    sizeOfOptionalHeader : int,
    characteristics : int
  }

  type optional_header = {
    isPe32Plus : bool,
    entryPointRva : Word32.word,
    imageBase : IntInf.int,
    sectionAlignment : int,
    fileAlignment : int,
    sizeOfImage : int,
    sizeOfHeaders : int,
    checksum : Word32.word,
    subsystem : int,
    dllCharacteristics : int,
    dataDirectories : (Word32.word * Word32.word) vector
  }

  type section = {
    index : int,
    name : string,
    virtualSize : int,
    virtualAddress : Word32.word,
    sizeOfRawData : int,
    pointerToRawData : int,
    pointerToRelocations : int,
    numberOfRelocations : int,
    characteristics : Word32.word,
    data : Word8Vector.vector
  }

  type symbol = {
    index : int,
    name : string,
    value : Word32.word,
    sectionNumber : int,
    symType : int,
    storageClass : int,
    aux : Word8Vector.vector
  }

  type relocation = {
    sectionIndex : int,
    virtualAddress : Word32.word,
    symbolIndex : int,
    symbolName : string,
    rawType : int,
    kind : A.reloc_kind
  }

  type import_entry = {dllName : string, functions : string list}
  type export_entry = {ordinal : int, name : string option, rva : Word32.word}
  type base_reloc = {rva : Word32.word, relocType : int}
  type runtime_function = {beginRva : Word32.word, endRva : Word32.word, unwindInfoRva : Word32.word}
  type pdb_info = {guid : Word8Vector.vector, age : Word32.word, path : string}

  type pe = {
    coff : coff_header,
    optional : optional_header option,
    sections : section list,
    symbols : symbol list,
    relocations : relocation list,
    imports : import_entry list,
    exports : export_entry list,
    baseRelocs : base_reloc list,
    runtimeFunctions : runtime_function list,
    pdb : pdb_info option
  }

  type coff_section_spec = {name : string, characteristics : Word32.word, data : Word8Vector.vector}
  type coff_symbol_spec = {name : string, value : Word32.word, sectionName : string option, isFunction : bool, isExternal : bool}
  type coff_reloc_spec = {sectionName : string, offset : Word32.word, symName : string, kind : A.reloc_kind}

  val scnCntCode : Word32.word = 0wx00000020
  val scnCntInitializedData : Word32.word = 0wx00000040
  val scnCntUninitializedData : Word32.word = 0wx00000080
  val scnMemExecute : Word32.word = 0wx20000000
  val scnMemRead : Word32.word = 0wx40000000
  val scnMemWrite : Word32.word = 0wx80000000
  val scnLnkComdat : Word32.word = 0wx00001000
  val scnLnkInfo : Word32.word = 0wx00000200
  val scnLnkRemove : Word32.word = 0wx00000800
  val scnMemDiscardable : Word32.word = 0wx02000000
  val scnLnkNrelocOvfl : Word32.word = 0wx01000000

  val zeroInf = IntInf.fromInt 0
  val pow32 = IntInf.pow (IntInf.fromInt 2, 32)
  val maxInt31 = 0x3FFFFFFF
  val noBytes = Word8Vector.fromList []

  fun addFits (a : int, b : int, limit : int) : bool =
    a >= 0 andalso b >= 0 andalso a <= limit andalso b <= limit - a

  fun mulAddFits (base : int, count : int, stride : int, limit : int) : bool =
    base >= 0 andalso base <= limit andalso count >= 0 andalso stride >= 0
    andalso (stride = 0 orelse count <= (limit - base) div stride)

  fun subVec (v, s, len) =
    if len <= 0 orelse s < 0 orelse s >= Word8Vector.length v then Word8Vector.fromList []
    else Word8VectorSlice.vector (Word8VectorSlice.slice (v, s, SOME (Int.min (len, Word8Vector.length v - s))))

  fun readCStringBounded (v : Word8Vector.vector, off : int, limit : int) : string =
    let val hi = Int.min (limit, Word8Vector.length v)
        fun find i = if i >= hi orelse Word8Vector.sub (v, i) = 0w0 then i else find (i + 1)
    in if off < 0 orelse off >= hi then "" else Byte.bytesToString (subVec (v, off, find off - off)) end

  fun readCString (v, off) = readCStringBounded (v, off, Word8Vector.length v)

  fun readFixed8 (v, off) =
    if not (addFits (off, 8, Word8Vector.length v)) then ""
    else
      let fun stop i = if i >= 8 orelse Word8Vector.sub (v, off + i) = 0w0 then i else stop (i + 1)
      in Byte.bytesToString (subVec (v, off, stop 0)) end

  fun parseNonNegDigits (s : string, limit : int) : int option =
    let
      val len = String.size s
      fun lp (i, acc) =
        if i >= len then SOME acc
        else
          let val d = Char.ord (String.sub (s, i)) - 48
          in
            if d < 0 orelse d > 9 then NONE
            else if acc > (limit - d) div 10 then NONE
            else lp (i + 1, acc * 10 + d)
          end
    in if len = 0 then NONE else lp (0, 0) end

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

  fun machineToArch m =
    case m of
      0x8664 => A.X86_64
    | 0x014C => A.X86
    | 0xAA64 => A.AArch64
    | 0x01C4 => A.Arm
    | 0x5064 => A.RiscV64
    | 0x5032 => A.RiscV32
    | _ => A.UnknownArch m

  fun archToMachine A.X86_64 = 0x8664
    | archToMachine A.X86 = 0x014C
    | archToMachine A.AArch64 = 0xAA64
    | archToMachine A.Arm = 0x01C4
    | archToMachine (A.UnknownArch m) = m
    | archToMachine _ = E.fail (E.UnsupportedArch, "PE-ARCH", "unsupported PE/COFF architecture")

  fun relocKindFromCoff (arch : A.arch, raw : int) : A.reloc_kind =
    case (arch, raw) of
      (_, 0) => A.RelNone
    | (A.X86_64, 1) => A.Abs64
    | (A.X86_64, 2) => A.Abs32
    | (A.X86_64, 3) => A.ImageRel32
    | (A.X86_64, 4) => A.PcRel32
    | (A.X86_64, 11) => A.SecRel32
    | (A.X86, 6) => A.Abs32
    | (A.X86, 7) => A.ImageRel32
    | (A.X86, 11) => A.SecRel32
    | (A.X86, 20) => A.PcRel32
    | (A.AArch64, 1) => A.ImageRel32
    | (A.AArch64, 3) => A.AArch64Call26
    | (A.AArch64, 4) => A.AArch64AdrpPage21
    | (A.AArch64, 5) => A.AArch64AddLo12
    | (A.AArch64, 14) => A.Abs64
    | _ => A.RawReloc raw

  fun relocKindToCoff (arch : A.arch, k : A.reloc_kind) : int =
    case (arch, k) of
      (_, A.RelNone) => 0
    | (_, A.RawReloc r) => r
    | (A.X86_64, A.Abs64) => 1
    | (A.X86_64, A.Abs32) => 2
    | (A.X86_64, A.ImageRel32) => 3
    | (A.X86_64, A.PcRel32) => 4
    | (A.X86_64, A.Plt32) => 4
    | (A.X86_64, A.SecRel32) => 11
    | (A.X86, A.Abs32) => 6
    | (A.X86, A.ImageRel32) => 7
    | (A.X86, A.SecRel32) => 11
    | (A.X86, A.PcRel32) => 20
    | (A.X86, A.Plt32) => 20
    | (A.AArch64, A.ImageRel32) => 1
    | (A.AArch64, A.AArch64Call26) => 3
    | (A.AArch64, A.AArch64AdrpPage21) => 4
    | (A.AArch64, A.AArch64AddLo12) => 5
    | (A.AArch64, A.Abs64) => 14
    | _ => E.fail (E.InvalidRelocation, "COFF-RELOC", "cannot map relocation kind for COFF arch")

  fun isPe (v : Word8Vector.vector) : bool =
    let val n = Word8Vector.length v
    in
      if n < 64 orelse Word8Vector.sub (v, 0) <> 0wx4D orelse Word8Vector.sub (v, 1) <> 0wx5A then false
      else
        case Binary.u32ToInt (Binary.getU32LE (v, 60)) of
          SOME lfanew =>
            addFits (lfanew, 4, n)
            andalso Word8Vector.sub (v, lfanew) = 0wx50 andalso Word8Vector.sub (v, lfanew + 1) = 0wx45
            andalso Word8Vector.sub (v, lfanew + 2) = 0w0 andalso Word8Vector.sub (v, lfanew + 3) = 0w0
        | NONE => false
    end

  fun isCoff (v : Word8Vector.vector) : bool =
    if Word8Vector.length v < 20 orelse isPe v then false
    else
      let val m = Binary.getU16LE (v, 0)
      in m = 0x8664 orelse m = 0x014C orelse m = 0xAA64 orelse m = 0x01C4 end

  fun rvaToOffsetInSections (secs : section list, rva : Word32.word) : int option =
    let
      fun matchSec (s : section) =
        let
          val sz = Int.max (#virtualSize s, #sizeOfRawData s)
          val startW = #virtualAddress s
        in
          if sz <= 0 orelse rva < startW then NONE
          else
            case Binary.u32ToInt (Word32.- (rva, startW)) of
              SOME delta =>
                if delta < sz then
                  if delta < #sizeOfRawData s andalso #pointerToRawData s >= 0
                     andalso #pointerToRawData s <= maxInt31 - delta
                  then SOME (SOME (#pointerToRawData s + delta))
                  else SOME NONE
                else NONE
            | NONE => NONE
        end
      fun lp [] = NONE
        | lp (s :: ss) =
            case matchSec s of
              SOME res => res
            | NONE => lp ss
    in lp secs end

  fun rvaToOffset (p : pe, rva : Word32.word) = rvaToOffsetInSections (#sections p, rva)

  fun computePeChecksum (v : Word8Vector.vector) : Word32.word =
    let
      val n = Word8Vector.length v
      val cksumOff =
        if isPe v then
          case Binary.u32ToInt (Binary.getU32LE (v, 60)) of
            SOME l =>
              if addFits (l, 24, n) then
                let val optSz = Binary.getU16LE (v, l + 20)
                in if optSz >= 68 andalso addFits (l + 24, 68, n) then l + 24 + 64 else ~1 end
              else ~1
          | NONE => ~1
        else ~1
      fun byteAt j =
        if j >= n orelse (cksumOff >= 0 andalso j >= cksumOff andalso j < cksumOff + 4) then 0
        else Word8.toInt (Word8Vector.sub (v, j))
      fun lp (i, acc : Word32.word) =
        if i >= n then
          let
            val f1 = Word32.+ (Word32.andb (acc, 0wxFFFF), Word32.>> (acc, 0w16))
            val f2 = Word32.+ (Word32.andb (f1, 0wxFFFF), Word32.>> (f1, 0w16))
          in Word32.+ (f2, Word32.fromInt n) end
        else
          let
            val w =
              if cksumOff < 0 orelse i + 1 < cksumOff orelse i >= cksumOff + 4 then
                if i + 1 < n then Word32.fromInt (Binary.getU16LE (v, i))
                else Word32.fromInt (Word8.toInt (Word8Vector.sub (v, i)))
              else
                Word32.fromInt (byteAt i + byteAt (i + 1) * 256)
            val sum = Word32.+ (acc, w)
            val folded = Word32.+ (Word32.andb (sum, 0wxFFFF), Word32.>> (sum, 0w16))
          in lp (i + 2, folded) end
    in lp (0, 0w0) end

  fun parse (lim : BinfmtLimits.limits) (v : Word8Vector.vector) : pe =
    let
      val n = Word8Vector.length v
      val nInf = IntInf.fromInt n
      val isStrict = (#mode lim = BinfmtLimits.Strict)
      val () = if n > #maxFileBytes lim then E.fail (E.LimitExceeded, "PE-SIZE", "PE/COFF exceeds maxFileBytes") else ()
      val (isImg, coffOff) =
        if isPe v then
          case Binary.u32ToInt (Binary.getU32LE (v, 60)) of
            SOME l => (true, l + 4)
          | NONE => E.fail (E.InvalidHeader, "PE-LFANEW", "invalid e_lfanew")
        else if isCoff v then (false, 0)
        else E.failAt (E.InvalidMagic, "PE-MAG", SOME 0, "not a PE or COFF file")
      val () = if not (addFits (coffOff, 20, n)) then E.fail (E.TruncatedData, "PE-COFFHDR", "truncated COFF header") else ()
      val mach = Binary.getU16LE (v, coffOff)
      val arch = machineToArch mach
      val nSecs = Binary.getU16LE (v, coffOff + 2)
      val ts = Binary.getU32LE (v, coffOff + 4)
      val symPtrOpt = Binary.u32ToInt (Binary.getU32LE (v, coffOff + 8))
      val symPtr = Option.getOpt (symPtrOpt, ~1)
      val nSymsW = Binary.getU32LE (v, coffOff + 12)
      val () =
        if nSecs > #maxSections lim then E.fail (E.LimitExceeded, "PE-SECS", "section count exceeds maxSections")
        else if IntInf.> (Word32.toLargeInt nSymsW, IntInf.fromInt (#maxSymbols lim)) then
          E.fail (E.LimitExceeded, "PE-SYMS", "symbol count exceeds maxSymbols")
        else ()
      val nSyms = IntInf.toInt (Word32.toLargeInt nSymsW)
      val optSz = Binary.getU16LE (v, coffOff + 16)
      val chars = Binary.getU16LE (v, coffOff + 18)

      val optOff = coffOff + 20
      val (optOpt, kind) =
        if not isImg orelse optSz < 24 then (NONE, CoffObject)
        else
          let
            val () = if not (addFits (optOff, optSz, n)) orelse optSz < 72 then
                       E.fail (E.TruncatedData, "PE-OPTHDR", "truncated PE optional header")
                     else ()
            val optEnd = optOff + optSz
            val magic = Binary.getU16LE (v, optOff)
            val isPlus =
              if magic = 0x20B then true
              else if magic = 0x10B then false
              else E.fail (E.InvalidHeader, "PE-OPTMAG", "unknown PE optional header magic")
            val entryRva = Binary.getU32LE (v, optOff + 16)
            val imgBase = if isPlus then Binary.getU64LE (v, optOff + 24) else Word32.toLargeInt (Binary.getU32LE (v, optOff + 28))
            val secAl = Option.getOpt (Binary.u32ToInt (Binary.getU32LE (v, optOff + 32)), 4096)
            val fileAl = Option.getOpt (Binary.u32ToInt (Binary.getU32LE (v, optOff + 36)), 512)
            val szImg = Option.getOpt (Binary.u32ToInt (Binary.getU32LE (v, optOff + 56)), 0)
            val szHdr = Option.getOpt (Binary.u32ToInt (Binary.getU32LE (v, optOff + 60)), 0)
            val cksum = Binary.getU32LE (v, optOff + 64)
            val subsys = Binary.getU16LE (v, optOff + 68)
            val dllCh = Binary.getU16LE (v, optOff + 70)
            val ddOff = optOff + (if isPlus then 112 else 96)
            val numDd =
              if isPlus andalso addFits (optOff, 112, optEnd) then
                (case Binary.u32ToInt (Binary.getU32LE (v, optOff + 108)) of SOME k => Int.min (16, k) | NONE => 16)
              else if not isPlus andalso addFits (optOff, 96, optEnd) then
                (case Binary.u32ToInt (Binary.getU32LE (v, optOff + 92)) of SOME k => Int.min (16, k) | NONE => 16)
              else 0
            val dds = Vector.tabulate (16, fn i =>
              if i < numDd andalso mulAddFits (ddOff, i + 1, 8, optEnd) then
                (Binary.getU32LE (v, ddOff + i * 8), Binary.getU32LE (v, ddOff + i * 8 + 4))
              else (0w0, 0w0))
          in
            (SOME {isPe32Plus = isPlus, entryPointRva = entryRva, imageBase = imgBase,
                   sectionAlignment = secAl, fileAlignment = fileAl, sizeOfImage = szImg,
                   sizeOfHeaders = szHdr, checksum = cksum, subsystem = subsys,
                   dllCharacteristics = dllCh, dataDirectories = dds},
             if isPlus then Pe32Plus else Pe32)
          end

      (* The string table is right after the COFF symbol table, which may
         have no symbol: a section's long name is there all the same *)
      val symTblOk = symPtr > 0 andalso mulAddFits (symPtr, nSyms, 18, n)
      val strTabOff = if symTblOk then symPtr + nSyms * 18 else 0
      val strTabEnd =
        if strTabOff > 0 andalso addFits (strTabOff, 4, n) then
          case Binary.u32ToInt (Binary.getU32LE (v, strTabOff)) of
            SOME sz => if addFits (strTabOff, sz, n) then strTabOff + sz else n
          | NONE => n
        else n
      fun readCoffStr off =
        if strTabOff > 0 andalso off >= 0 andalso off < strTabEnd - strTabOff then
          readCStringBounded (v, strTabOff + off, strTabEnd)
        else ""

      val secOff = optOff + optSz
      val () = if not (mulAddFits (secOff, nSecs, 40, n)) then E.fail (E.TruncatedData, "PE-SECTBL", "truncated PE/COFF section headers") else ()
      val secDataBudget =
        IntInf.min (IntInf.fromInt (#maxFileBytes lim),
                    IntInf.max (IntInf.fromInt 65536, IntInf.* (nInf, IntInf.fromInt 2)))
      val totalSecBytes = ref zeroInf
      val sectionsAndOvfl : (section * bool) list =
        List.tabulate (nSecs, fn i =>
          let
            val o1 = secOff + i * 40
            val rawNm = readFixed8 (v, o1)
            val nm =
              if String.isPrefix "/" rawNm then
                case parseNonNegDigits (String.extract (rawNm, 1, NONE), n) of
                  SOME so => readCoffStr so
                | NONE => rawNm
              else rawNm
            val vsz = Option.getOpt (Binary.u32ToInt (Binary.getU32LE (v, o1 + 8)), 0)
            val va = Binary.getU32LE (v, o1 + 12)
            val rszOpt = Binary.u32ToInt (Binary.getU32LE (v, o1 + 16))
            val rptrOpt = Binary.u32ToInt (Binary.getU32LE (v, o1 + 20))
            val rsz = Option.getOpt (rszOpt, 0)
            val rptr = Option.getOpt (rptrOpt, 0)
            val relPtr = Option.getOpt (Binary.u32ToInt (Binary.getU32LE (v, o1 + 24)), ~1)
            val sc = Binary.getU32LE (v, o1 + 36)
            (* a count past 16 bits is the first relocation's address, itself counted *)
            val rawNRel = Binary.getU16LE (v, o1 + 32)
            val isOvfl = rawNRel = 65535 andalso Word32.andb (sc, scnLnkNrelocOvfl) <> 0w0
            val nRel =
              if isOvfl then
                if relPtr > 0 andalso addFits (relPtr, 10, n) then
                  let val cntW = Binary.getU32LE (v, relPtr)
                  in
                    case Binary.u32ToInt cntW of
                      SOME k => k
                    | NONE =>
                        if isStrict then E.fail (E.LimitExceeded, "PE-RELS", "relocation count exceeds limit")
                        else 0
                  end
                else 0
              else rawNRel
            val sData =
              case (rptrOpt, rszOpt) of
                (SOME rp, SOME rs) =>
                  if rp > 0 andalso rs > 0 andalso rp < n then
                    let
                      val copyLen = Int.min (rs, n - rp)
                      val nextTotal = IntInf.+ (!totalSecBytes, IntInf.fromInt copyLen)
                      val () =
                        if IntInf.> (nextTotal, secDataBudget) then
                          E.fail (E.LimitExceeded, "PE-SECBOMB", "cumulative section bytes exceed limit")
                        else totalSecBytes := nextTotal
                    in subVec (v, rp, copyLen) end
                  else noBytes
              | _ => noBytes
          in ({
            index = i + 1, name = nm, virtualSize = vsz, virtualAddress = va,
            sizeOfRawData = rsz, pointerToRawData = rptr, pointerToRelocations = relPtr,
            numberOfRelocations = nRel, characteristics = sc, data = sData
          }, isOvfl) end)
      val sections = List.map #1 sectionsAndOvfl

      val symbols : symbol list =
        if not symTblOk then []
        else
          let
            fun lp (i, acc) =
              if i >= nSyms then List.rev acc
              else
                let
                  val o1 = symPtr + i * 18
                  val zero = Binary.getU32LE (v, o1)
                  val nm =
                    if zero = 0w0 then
                      case Binary.u32ToInt (Binary.getU32LE (v, o1 + 4)) of
                        SOME so => readCoffStr so
                      | NONE => ""
                    else readFixed8 (v, o1)
                  val vl = Binary.getU32LE (v, o1 + 8)
                  val sn = Binary.getI16LE (v, o1 + 12)
                  val tp = Binary.getU16LE (v, o1 + 14)
                  val cls = Binary.getU8 (v, o1 + 16)
                  val nAux = Binary.getU8 (v, o1 + 17)
                  val availAux = Int.min (nAux, nSyms - i - 1)
                  val aux = if availAux <= 0 then noBytes else subVec (v, o1 + 18, 18 * availAux)
                in lp (i + 1 + nAux, {index = i, name = nm, value = vl, sectionNumber = sn, symType = tp, storageClass = cls, aux = aux} :: acc) end
          in lp (0, []) end

      val nameByIdx = Array.array (if List.null symbols then 0 else nSyms, "")
      val () = List.app (fn s => Array.update (nameByIdx, #index s, #name s)) symbols
      fun symNameByIdx idx = if idx >= 0 andalso idx < Array.length nameByIdx then Array.sub (nameByIdx, idx) else ""

      val remRels = ref (#maxRelocations lim)
      val relocations =
        List.concat (List.map (fn (s, isOvfl) =>
          let
            val rp = #pointerToRelocations s
            val nr = #numberOfRelocations s
            val first = if isOvfl andalso nr >= 1 then 1 else 0
          in
            if rp <= 0 orelse nr <= first orelse not (mulAddFits (rp, nr, 10, n)) then []
            else
              let
                val rawCnt = nr - first
                val cnt =
                  if rawCnt > !remRels then
                    if isStrict then E.fail (E.LimitExceeded, "PE-RELS", "relocation count exceeds maxRelocations")
                    else !remRels
                  else rawCnt
                val () = remRels := !remRels - cnt
              in
                List.tabulate (cnt, fn i =>
                  let
                    val o1 = rp + (i + first) * 10
                    val va = Binary.getU32LE (v, o1)
                    val si = Option.getOpt (Binary.u32ToInt (Binary.getU32LE (v, o1 + 4)), ~1)
                    val rt = Binary.getU16LE (v, o1 + 8)
                  in {
                    sectionIndex = #index s, virtualAddress = va, symbolIndex = si,
                    symbolName = symNameByIdx si, rawType = rt, kind = relocKindFromCoff (arch, rt)
                  } end)
              end
          end) sectionsAndOvfl)

      (* Parse PE Data Directories: Exports (0), Imports (1), Exceptions (3), BaseReloc (5), Debug (6) *)
      val (imports, exports, baseRelocs, rtFuncs, pdbOpt) =
        case optOpt of
          NONE => ([], [], [], [], NONE)
        | SOME opt =>
            let
              val dds = #dataDirectories opt
              val isPlus = #isPe32Plus opt
              fun rvaOff rva =
                case rvaToOffsetInSections (sections, rva) of
                  SOME o1 => if o1 >= 0 andalso o1 < n then SOME o1 else NONE
                | NONE => NONE

              (* Imports: dir 1 *)
              val imps =
                let val (rva, sz) = Vector.sub (dds, 1)
                in
                  if rva = 0w0 orelse sz = 0w0 then []
                  else
                    case rvaOff rva of
                      NONE => []
                    | SOME base =>
                        let
                          val descStop =
                            case Binary.u32ToInt sz of
                              SOME s => if addFits (base, s, n) then base + s else n
                            | NONE => n
                          val step = if isPlus then 8 else 4
                          val ordFlag = IntInf.pow (IntInf.fromInt 2, if isPlus then 63 else 31)
                          val remImpFns = ref (#maxSymbols lim)
                          fun lpDesc (off, dCnt, acc) =
                            if dCnt >= 4096 orelse not (addFits (off, 20, descStop)) then List.rev acc
                            else
                              let
                                val iltRva = Binary.getU32LE (v, off)
                                val nameRva = Binary.getU32LE (v, off + 12)
                                val iatRva = Binary.getU32LE (v, off + 16)
                              in
                                if nameRva = 0w0 andalso iltRva = 0w0 then List.rev acc
                                else
                                  let
                                    val dll = case rvaOff nameRva of SOME o2 => readCString (v, o2) | NONE => ""
                                    val thunkRva = if iltRva <> 0w0 then iltRva else iatRva
                                    val fns =
                                      case rvaOff thunkRva of
                                        NONE => []
                                      | SOME tOff =>
                                          let
                                            fun lpT (to, fAcc) =
                                              if !remImpFns <= 0 orelse not (addFits (to, step, n)) then List.rev fAcc
                                              else
                                                let val ent = if isPlus then Binary.getU64LE (v, to) else Word32.toLargeInt (Binary.getU32LE (v, to))
                                                in
                                                  if ent = zeroInf then List.rev fAcc
                                                  else
                                                    let
                                                      val () = remImpFns := !remImpFns - 1
                                                      val fnName =
                                                        if IntInf.>= (ent, ordFlag) then "#" ^ IntInf.toString (IntInf.mod (ent, IntInf.fromInt 65536))
                                                        else if IntInf.< (ent, pow32) then
                                                          (case rvaOff (Word32.fromLargeInt ent) of
                                                             SOME ho => if addFits (ho, 3, n) then readCString (v, ho + 2) else ""
                                                           | NONE => "")
                                                        else ""
                                                    in lpT (to + step, fnName :: fAcc) end
                                                end
                                          in lpT (tOff, []) end
                                  in lpDesc (off + 20, dCnt + 1, {dllName = dll, functions = fns} :: acc) end
                              end
                        in lpDesc (base, 0, []) end
                end

              (* Exports: dir 0 *)
              val exps =
                let val (rva, sz) = Vector.sub (dds, 0)
                in
                  if rva = 0w0 orelse sz = 0w0 then []
                  else
                    case rvaOff rva of
                      NONE => []
                    | SOME base =>
                        if not (addFits (base, 40, n)) then []
                        else
                          let
                            val expCap = Int.min (65536, #maxSymbols lim)
                            val ordBase = Option.getOpt (Binary.u32ToInt (Binary.getU32LE (v, base + 16)), 1)
                            val nFuncs = Int.min (expCap, Option.getOpt (Binary.u32ToInt (Binary.getU32LE (v, base + 20)), 0))
                            val nNames = Int.min (expCap, Option.getOpt (Binary.u32ToInt (Binary.getU32LE (v, base + 24)), 0))
                            val fnTblRva = Binary.getU32LE (v, base + 28)
                            val nmTblRva = Binary.getU32LE (v, base + 32)
                            val ordTblRva = Binary.getU32LE (v, base + 36)
                          in
                            case (rvaOff fnTblRva, rvaOff nmTblRva, rvaOff ordTblRva) of
                              (SOME fnO, SOME nmO, SOME ordO) =>
                                List.tabulate (nNames, fn i =>
                                  let
                                    val ordIdx = if mulAddFits (ordO, i + 1, 2, n) then Binary.getU16LE (v, ordO + i * 2) else 0
                                    val fRva = if ordIdx < nFuncs andalso mulAddFits (fnO, ordIdx + 1, 4, n) then Binary.getU32LE (v, fnO + ordIdx * 4) else 0w0
                                    val nRva = if mulAddFits (nmO, i + 1, 4, n) then Binary.getU32LE (v, nmO + i * 4) else 0w0
                                    val nm = case rvaOff nRva of SOME o2 => SOME (readCString (v, o2)) | NONE => NONE
                                    val ordNum = if ordBase <= maxInt31 - ordIdx then ordBase + ordIdx else maxInt31
                                  in {ordinal = ordNum, name = nm, rva = fRva} end)
                            | _ => []
                          end
                end

              (* Base Relocations: dir 5 *)
              val bRels =
                let val (rva, sz) = Vector.sub (dds, 5)
                in
                  if rva = 0w0 orelse sz = 0w0 then []
                  else
                    case rvaOff rva of
                      NONE => []
                    | SOME base =>
                        let
                          val stop =
                            case Binary.u32ToInt sz of
                              SOME s => if addFits (base, s, n) then base + s else n
                            | NONE => n
                          val remB = ref (#maxRelocations lim)
                          fun lpBlk (off, acc) =
                            if !remB <= 0 orelse not (addFits (off, 8, stop)) then List.rev acc
                            else
                              let
                                val pageRva = Binary.getU32LE (v, off)
                                val blkSzOpt = Binary.u32ToInt (Binary.getU32LE (v, off + 4))
                              in
                                case blkSzOpt of
                                  NONE => List.rev acc
                                | SOME blkSz =>
                                    if blkSz < 8 orelse not (addFits (off, blkSz, stop)) then List.rev acc
                                    else
                                      let
                                        val cnt = (blkSz - 8) div 2
                                        fun lpE (i, a) =
                                          if i >= cnt orelse !remB <= 0 then a
                                          else
                                            let val e = Binary.getU16LE (v, off + 8 + i * 2)
                                                val tp = e div 4096 val d = e mod 4096
                                            in
                                              if tp = 0 then lpE (i + 1, a)
                                              else (remB := !remB - 1;
                                                    lpE (i + 1, {rva = Word32.+ (pageRva, Word32.fromInt d), relocType = tp} :: a))
                                            end
                                      in lpBlk (off + blkSz, lpE (0, acc)) end
                              end
                        in lpBlk (base, []) end
                end

              (* Exception .pdata: dir 3 *)
              val rtf =
                let val (rva, sz) = Vector.sub (dds, 3)
                in
                  if not isPlus orelse rva = 0w0 orelse sz = 0w0 then []
                  else
                    case rvaOff rva of
                      NONE => []
                    | SOME base =>
                        let
                          val bySz = case Binary.u32ToInt sz of SOME s => s div 12 | NONE => (n - base) div 12
                          val cnt = Int.min (65536, Int.min ((n - base) div 12, bySz))
                        in List.tabulate (cnt, fn i =>
                             let val o1 = base + i * 12
                             in {beginRva = Binary.getU32LE (v, o1), endRva = Binary.getU32LE (v, o1 + 4), unwindInfoRva = Binary.getU32LE (v, o1 + 8)} end) end
                end

              (* Debug PDB70: dir 6 *)
              val pdb =
                let val (rva, sz) = Vector.sub (dds, 6)
                in
                  if rva = 0w0 orelse sz = 0w0 then NONE
                  else
                    case rvaOff rva of
                      NONE => NONE
                    | SOME base =>
                        let
                          val bySz = case Binary.u32ToInt sz of SOME s => s div 28 | NONE => (n - base) div 28
                          val cnt = Int.min (1024, Int.min ((n - base) div 28, bySz))
                          fun lp i =
                            if i >= cnt then NONE
                            else
                              let val o1 = base + i * 28
                                  val tp = Binary.getU32LE (v, o1 + 12)
                                  val szDat = Binary.getU32LE (v, o1 + 16)
                                  val ptrOpt = Binary.u32ToInt (Binary.getU32LE (v, o1 + 24))
                              in
                                case ptrOpt of
                                  SOME ptr =>
                                    if tp = 0w2 andalso ptr > 0 andalso addFits (ptr, 24, n) andalso Binary.fourcc (v, ptr) = "RSDS" then
                                      let
                                        val pdbEnd =
                                          case Binary.u32ToInt szDat of
                                            SOME ds => if addFits (ptr, ds, n) then ptr + ds else n
                                          | NONE => n
                                      in SOME {guid = subVec (v, ptr + 4, 16), age = Binary.getU32LE (v, ptr + 20), path = readCStringBounded (v, ptr + 24, pdbEnd)} end
                                    else lp (i + 1)
                                | NONE => lp (i + 1)
                              end
                        in lp 0 end
                end
            in (imps, exps, bRels, rtf, pdb) end

      val coff : coff_header = {
        kind = kind, machine = mach, arch = arch, numberOfSections = nSecs,
        timestamp = ts, pointerToSymbolTable = Int.max (0, symPtr), numberOfSymbols = nSyms,
        sizeOfOptionalHeader = optSz, characteristics = chars
      }
    in {
      coff = coff, optional = optOpt, sections = sections, symbols = symbols,
      relocations = relocations, imports = imports, exports = exports,
      baseRelocs = baseRelocs, runtimeFunctions = rtFuncs, pdb = pdbOpt
    } end

  (* ---- Linkable Windows COFF .obj Writer ---- *)

  fun encodeCoff {arch : A.arch, sections : coff_section_spec list, symbols : coff_symbol_spec list, relocations : coff_reloc_spec list} : Word8Vector.vector =
    let
      val strBuf = ByteBuf.new 128
      val () = ByteBuf.pushU32LE (strBuf, 0w0) (* size placeholder *)
      fun addStr s =
        let val off = ByteBuf.length strBuf
        in ByteBuf.pushString (strBuf, s); ByteBuf.pushByte (strBuf, 0w0); off end

      val nSecs = length sections
      val {find = findSec, insert = insertSec} = makeStrMap nSecs
      val _ = List.foldl (fn (s : coff_section_spec, i) =>
        (case findSec (#name s) of NONE => insertSec (#name s, i) | SOME _ => (); i + 1)) 1 sections
      fun secNum nm = Option.getOpt (findSec nm, 0)

      (* Ensure every relocation symbol is declared in O(S + R) *)
      val allSyms =
        let
          val {find = hasSym, insert = addSym} = makeStrMap (length symbols + length relocations)
          val () = List.app (fn s : coff_symbol_spec => addSym (#name s, 1)) symbols
          val extraRev =
            List.foldl (fn (r : coff_reloc_spec, acc) =>
              case hasSym (#symName r) of
                SOME _ => acc
              | NONE =>
                  (addSym (#symName r, 1);
                   {name = #symName r, value = 0w0, sectionName = NONE, isFunction = true, isExternal = true} :: acc)) [] relocations
        in symbols @ List.rev extraRev end

      val {find = findSym, insert = insertSym} = makeStrMap (length allSyms)
      val _ = List.foldl (fn (s : coff_symbol_spec, i) =>
        (case findSym (#name s) of NONE => insertSym (#name s, i) | SOME _ => (); i + 1)) 0 allSyms
      fun symIdx nm = Option.getOpt (findSym nm, 0)

      (* Group relocations by section index in O(R) *)
      val relsBySec = Array.array (nSecs + 1, [] : coff_reloc_spec list)
      val () = List.app (fn r : coff_reloc_spec =>
        let val si = secNum (#sectionName r)
        in if si > 0 then Array.update (relsBySec, si, r :: Array.sub (relsBySec, si)) else () end) relocations

      val buf = ByteBuf.new 1024
      val () = ByteBuf.pushZeros (buf, 20 + nSecs * 40)

      val (_, secMetaRev) =
        List.foldl (fn (s : coff_section_spec, (idx, acc)) =>
          let
            val () = ByteBuf.padAlign (buf, 4)
            val dataOff = if Word8Vector.length (#data s) > 0 then ByteBuf.length buf else 0
            val () = ByteBuf.pushBytes (buf, #data s)
            val rs = List.rev (Array.sub (relsBySec, idx))
            val nR = length rs
            val many = nR >= 65535
            val relOff = if nR = 0 then 0 else ByteBuf.length buf
            val () =
              if many then (
                ByteBuf.pushU32LE (buf, Word32.fromInt (nR + 1));
                ByteBuf.pushU32LE (buf, 0w0);
                ByteBuf.pushU16LE (buf, 0)
              ) else ()
            val () = List.app (fn r => (
              ByteBuf.pushU32LE (buf, #offset r);
              ByteBuf.pushU32LE (buf, Word32.fromInt (symIdx (#symName r)));
              ByteBuf.pushU16LE (buf, relocKindToCoff (arch, #kind r))
            )) rs
            val nmField = if String.size (#name s) <= 8 then #name s else "/" ^ Int.toString (addStr (#name s))
            val ch = if many then Word32.orb (#characteristics s, scnLnkNrelocOvfl) else #characteristics s
          in (idx + 1, (s, nmField, ch, dataOff, relOff, Int.min (nR, 65535)) :: acc) end) (1, []) sections
      val secMeta = List.rev secMetaRev

      val symOff = ByteBuf.length buf
      val () = List.app (fn s => (
        if String.size (#name s) <= 8 then
          let val raw = Byte.stringToBytes (#name s)
          in ByteBuf.pushBytes (buf, raw); ByteBuf.pushZeros (buf, 8 - Word8Vector.length raw) end
        else
          (ByteBuf.pushU32LE (buf, 0w0); ByteBuf.pushU32LE (buf, Word32.fromInt (addStr (#name s))));
        ByteBuf.pushU32LE (buf, #value s);
        ByteBuf.pushU16LE (buf, case #sectionName s of NONE => 0 | SOME sn => secNum sn);
        ByteBuf.pushU16LE (buf, if #isFunction s then 0x20 else 0x00);
        ByteBuf.pushIntByte (buf, if #isExternal s then 2 else 3);
        ByteBuf.pushByte (buf, 0w0)
      )) allSyms

      val () = ByteBuf.setU32LE (strBuf, 0, Word32.fromInt (ByteBuf.length strBuf))
      val () = ByteBuf.pushBytes (buf, ByteBuf.toVector strBuf)

      (* Backpatch COFF header + section headers *)
      val hBuf = ByteBuf.new (20 + nSecs * 40)
      val () = (
        ByteBuf.pushU16LE (hBuf, archToMachine arch);
        ByteBuf.pushU16LE (hBuf, nSecs);
        ByteBuf.pushU32LE (hBuf, 0w0);
        ByteBuf.pushU32LE (hBuf, Word32.fromInt symOff);
        ByteBuf.pushU32LE (hBuf, Word32.fromInt (length allSyms));
        ByteBuf.pushU16LE (hBuf, 0);
        ByteBuf.pushU16LE (hBuf, 0)
      )
      val () = List.app (fn (s, nmStr, ch, dOff, rOff, nR) =>
        let
          val raw = Byte.stringToBytes nmStr
          val take = Int.min (8, Word8Vector.length raw)
        in
          ByteBuf.pushSlice (hBuf, Word8VectorSlice.slice (raw, 0, SOME take));
          ByteBuf.pushZeros (hBuf, 8 - take);
          ByteBuf.pushU32LE (hBuf, 0w0);
          ByteBuf.pushU32LE (hBuf, 0w0);
          ByteBuf.pushU32LE (hBuf, Word32.fromInt (Word8Vector.length (#data s)));
          ByteBuf.pushU32LE (hBuf, Word32.fromInt dOff);
          ByteBuf.pushU32LE (hBuf, Word32.fromInt rOff);
          ByteBuf.pushU32LE (hBuf, 0w0);
          ByteBuf.pushU16LE (hBuf, nR);
          ByteBuf.pushU16LE (hBuf, 0);
          ByteBuf.pushU32LE (hBuf, ch)
        end) secMeta

      val hVec = ByteBuf.toVector hBuf
      val () =
        let fun cp i = if i >= Word8Vector.length hVec then () else (ByteBuf.update (buf, i, Word8Vector.sub (hVec, i)); cp (i + 1))
        in cp 0 end
    in ByteBuf.toVector buf end

  (* ---- What a linker reads of an object ---- *)

  fun flagSet (characteristics, bit : Word32.word) = Word32.andb (characteristics, bit) <> 0w0
  (* bits 20 to 23: one more than the alignment's logarithm *)
  fun sectionAlign characteristics =
    case Word32.toInt (Word32.andb (Word32.>> (characteristics, 0w20), 0wxF)) of
      0 => 16
    | k => Word.toInt (Word.<< (0w1, Word.fromInt (k - 1)))

  datatype selection = NoDuplicates | Any | SameSize | ExactMatch | Associative of int | Largest

  (* (a section's auxiliary record: its size, its relocations' and lines'
     counts, a checksum, the section it goes with and the selection) *)
  fun comdat ({storageClass, value, aux, sectionNumber, ...} : symbol) =
    if storageClass <> 3 orelse value <> 0w0 orelse sectionNumber < 1 orelse Word8Vector.length aux < 18 then NONE
    else
      case Word8Vector.sub (aux, 14) of
        0w1 => SOME NoDuplicates
      | 0w2 => SOME Any
      | 0w3 => SOME SameSize
      | 0w4 => SOME ExactMatch
      | 0w5 => SOME (Associative (Binary.getU16LE (aux, 12)))
      | 0w6 => SOME Largest
      | _ => NONE

  fun weakDefault ({storageClass, aux, ...} : symbol) =
    if storageClass <> 105 orelse Word8Vector.length aux < 18 then NONE else Binary.u32ToInt (Binary.getU32LE (aux, 0))

  (* ---- The records of PE32+ and COFF ---- *)

  fun word n = Word32.fromInt n
  datatype symbol_name = Short of string | Long of int

  fun pushName8 (buf, name) =
    if size name > 8 then E.fail (E.InvalidHeader, "PE-NAME", "a name of more than eight characters: " ^ name)
    else (ByteBuf.pushString (buf, name); ByteBuf.pushZeros (buf, 8 - size name))

  fun pushSymbol (buf, {name, value, section, function, storageClass, naux}) =
    ((case name of
        Short s => pushName8 (buf, s)
      | Long off => (ByteBuf.pushU32LE (buf, 0w0); ByteBuf.pushU32LE (buf, word off)));
     ByteBuf.pushU32LE (buf, value);
     ByteBuf.pushU16LE (buf, if section < 0 then section + 65536 else section);
     ByteBuf.pushU16LE (buf, if function then 0x20 else 0);
     ByteBuf.pushIntByte (buf, storageClass);
     ByteBuf.pushIntByte (buf, naux))

  fun encodeSymbol {name, value, section, function, storageClass} =
    let val buf = ByteBuf.new 18
    in pushSymbol (buf, {name = name, value = value, section = section, function = function, storageClass = storageClass, naux = 0});
       ByteBuf.toVector buf
    end

  (* the file header *)
  fun pushFileHeader (buf, {arch, sections, symbols = (symOff, nsyms), optional, characteristics}) =
    (ByteBuf.pushU16LE (buf, archToMachine arch);
     ByteBuf.pushU16LE (buf, sections);
     ByteBuf.pushU32LE (buf, 0w0);
     ByteBuf.pushU32LE (buf, word symOff);
     ByteBuf.pushU32LE (buf, word nsyms);
     ByteBuf.pushU16LE (buf, optional);
     ByteBuf.pushU16LE (buf, characteristics))

  (* ---- Relocatable objects by index ---- *)

  datatype contents = Bytes of Word8Vector.vector | NoBits of int
  type object_section = {name : string, characteristics : Word32.word, align : int, contents : contents}
  datatype sym_place = Undefined | Absolute | InSection of int
  type object_symbol = {name : string, place : sym_place, value : int, function : bool, external : bool}
  datatype reloc_target = ToSymbol of int | ToSection of int
  type object_reloc = {offset : int, rawType : int, target : reloc_target, addend : IntInf.int}

  fun encodeObject {arch, file, sections, symbols, relocations} : Word8Vector.vector =
    let
      val strs = ByteBuf.new 4096
      val () = ByteBuf.pushU32LE (strs, 0w0)
      fun long s = let val off = ByteBuf.length strs in ByteBuf.pushString (strs, s); ByteBuf.pushByte (strs, 0w0); off end
      fun named s = if size s <= 8 then Short s else Long (long s)
      val nsecs = List.length sections
      val nUserSyms = List.length symbols
      val relocChunks = Array.array (nsecs, [] : object_reloc list list)
      val () = List.app (fn (i, rs) =>
                 if i < 0 orelse i >= nsecs then
                   E.fail (E.InvalidRelocation, "COFF-REL-SEC", "relocation section index out of range")
                 else if null rs then ()
                 else Array.update (relocChunks, i, rs :: Array.sub (relocChunks, i))) relocations
      val nfile = if file = "" then 0 else 1 + (size file + 17) div 18
      fun symbolIndex (ToSection i) =
            if i < 0 orelse i >= nsecs then E.fail (E.InvalidRelocation, "COFF-REL-SEC", "relocation target section out of range")
            else nfile + 2 * i
        | symbolIndex (ToSymbol j) =
            if j < 0 orelse j >= nUserSyms then E.fail (E.InvalidRelocation, "COFF-REL-SYM", "relocation target symbol out of range")
            else nfile + 2 * nsecs + j
      val buf = ByteBuf.new 65536
      val () = ByteBuf.pushZeros (buf, 20 + 40 * nsecs)
      fun alignFlag n =
        let fun lg (k, m) = if m = n then k else if m >= 8192 then E.fail (E.InvalidHeader, "COFF-ALIGN", "no such alignment") else lg (k + 1, 2 * m)
        in Word32.<< (word (lg (1, 1)), 0w20) end
      fun relocWidth rawType =
        case arch of
          A.X86_64 => if rawType = 1 then 8 else if rawType = 10 then 2 else 4
        | A.AArch64 => if rawType = 14 then 8 else if rawType = 12 then 2 else 4
        | A.X86 => if rawType = 10 then 2 else 4
        | _ => 4
      (* an addend of the field's width, signed or not, but signed where the
         field is a distance: IMAGE_REL_AMD64_REL32 to REL32_5 *)
      fun addendFits (rawType, w, a) =
        let
          val half = IntInf.pow (IntInf.fromInt 2, 8 * w - 1)
          val top = if arch = A.X86_64 andalso rawType >= 4 andalso rawType <= 9 then half else IntInf.* (IntInf.fromInt 2, half)
        in IntInf.<= (IntInf.~ half, a) andalso IntInf.< (a, top) end
      (* each section's bytes, its fields given their addends, and its relocations *)
      fun place (i, {name, characteristics, align, contents} : object_section) =
        let
          val rs = List.concat (List.rev (Array.sub (relocChunks, i)))
          val nr = List.length rs
          val (dataOff, dataSize) =
            case contents of
              NoBits n =>
                if n < 0 then E.fail (E.InvalidSection, "COFF-NOBITS", "negative uninitialized section size")
                else if nr > 0 then E.fail (E.InvalidRelocation, "COFF-REL-NOBITS", "relocations on uninitialized section")
                else (0, n)
            | Bytes v =>
                let val vLen = Word8Vector.length v
                in
                  if vLen = 0 then
                    if nr > 0 then E.fail (E.InvalidRelocation, "COFF-REL-OOB", "relocation offset out of section bounds")
                    else (0, 0)
                  else
                    let
                      val () = ByteBuf.padAlign (buf, 16)
                      val at = ByteBuf.length buf
                    in
                      ByteBuf.pushBytes (buf, v);
                      List.app (fn {offset, rawType, addend, ...} =>
                                  let
                                    val w = relocWidth rawType
                                    val () =
                                      if not (addFits (offset, w, vLen)) then
                                        E.failAt (E.InvalidRelocation, "COFF-REL-OOB", SOME offset, "relocation offset out of section bounds")
                                      else if not (addendFits (rawType, w, addend)) then
                                        E.failAt (E.RelocationOverflow, "COFF-REL-ADDEND", SOME offset, "relocation addend does not fit its field")
                                      else ()
                                    fun go (k, a) =
                                      if k = w then ()
                                      else (ByteBuf.update (buf, at + offset + k, Word8.fromInt (IntInf.toInt (IntInf.mod (a, IntInf.fromInt 256))));
                                            go (k + 1, IntInf.div (a, IntInf.fromInt 256)))
                                  in go (0, addend) end) rs;
                      (at, vLen)
                    end
                end
          val many = nr >= 65535
          val relOff = if nr = 0 then 0 else ByteBuf.length buf
          fun reloc (offset, sym, typ) =
            (ByteBuf.pushU32LE (buf, word offset); ByteBuf.pushU32LE (buf, word sym); ByteBuf.pushU16LE (buf, typ))
          val clearedAlign = Word32.andb (characteristics, 0wxFF0FFFFF)
        in
          if many then reloc (nr + 1, 0, 0) else ();
          List.app (fn {offset, rawType, target, ...} => reloc (offset, symbolIndex target, rawType)) rs;
          {name = name, flags = Word32.orb (Word32.orb (clearedAlign, alignFlag align), if many then scnLnkNrelocOvfl else 0w0),
           dataOff = dataOff, dataSize = dataSize, relOff = relOff, relocs = Int.min (nr, 65535)}
        end
      val placed = List.rev (#2 (List.foldl (fn (s, (i, acc)) => (i + 1, place (i, s) :: acc)) (0, []) sections))
      val symOff = ByteBuf.length buf
      val () =
        if nfile = 0 then ()
        else
          (pushSymbol (buf, {name = Short ".file", value = 0w0, section = ~2, function = false, storageClass = 103, naux = nfile - 1});
           ByteBuf.pushString (buf, file); ByteBuf.pushZeros (buf, 18 * (nfile - 1) - size file))
      val _ =
        List.foldl (fn ({name, dataSize, relocs, ...}, i) =>
                      (pushSymbol (buf, {name = named name, value = 0w0, section = i, function = false, storageClass = 3, naux = 1});
                       ByteBuf.pushU32LE (buf, word dataSize); ByteBuf.pushU16LE (buf, relocs); ByteBuf.pushZeros (buf, 12);
                       i + 1)) 1 placed
      val () =
        List.app (fn {name, place, value, function, external} =>
                    let
                      val secNum =
                        case place of
                          Undefined => 0
                        | Absolute => ~1
                        | InSection i =>
                            if i < 0 orelse i >= nsecs then E.fail (E.InvalidSymbol, "COFF-SYM-SEC", "symbol section index out of range")
                            else i + 1
                    in
                      pushSymbol (buf, {name = named name, value = word value,
                                        section = secNum,
                                        function = function, storageClass = if external then 2 else 3, naux = 0})
                    end) symbols
      val nsyms = nfile + 2 * nsecs + nUserSyms
      val head = ByteBuf.new (20 + 40 * nsecs)
      val () = pushFileHeader (head, {arch = arch, sections = nsecs, symbols = (symOff, nsyms), optional = 0, characteristics = 0})
      val () =
        List.app (fn {name, flags, dataOff, dataSize, relOff, relocs} =>
                    (pushName8 (head, if size name <= 8 then name else "/" ^ Int.toString (long name));
                     ByteBuf.pushZeros (head, 8);
                     List.app (fn n => ByteBuf.pushU32LE (head, word n)) [dataSize, dataOff, relOff, 0];
                     ByteBuf.pushU16LE (head, relocs); ByteBuf.pushU16LE (head, 0);
                     ByteBuf.pushU32LE (head, flags))) placed
      val () = Word8Vector.appi (fn (k, b) => ByteBuf.update (buf, k, b)) (ByteBuf.toVector head)
    in
      ByteBuf.setU32LE (strs, 0, word (ByteBuf.length strs));
      ByteBuf.pushBytes (buf, ByteBuf.toVector strs);
      ByteBuf.toVector buf
    end

  (* ---- PE32+ images ---- *)

  fun alignUp (v, a) = ((v + a - 1) div a) * a

  type image_section = {name : string, virtualSize : int, rva : int, rawSize : int, rawOffset : int, characteristics : Word32.word}
  type image = {arch : A.arch, characteristics : int, dllCharacteristics : int, imageBase : IntInf.int, entryRva : int,
                subsystem : int, stack : int * int, heap : int * int, directories : (int * int * int) list, symbols : int * int,
                sections : image_section list}

  val fileAlignment = 512
  val sectionAlignment = 4096
  val lfanew = 128
  val optionalSize = 240
  fun imageHeadersSize nsecs = alignUp (lfanew + 4 + 20 + optionalSize + 40 * nsecs, fileAlignment)

  (* The DOS header as linkers write it and its program, which says that it
     is not one: push cs; pop ds; mov dx, 14; mov ah, 9; int 0x21; mov ax,
     0x4C01; int 0x21; and the text. *)
  val dosStub =
    let
      val b = ByteBuf.new lfanew
    in
      List.app (fn n => ByteBuf.pushU16LE (b, n)) [0x5A4D, 0x90, 3, 0, 4, 0, 0xFFFF, 0, 0xB8, 0, 0, 0, 0x40, 0];
      ByteBuf.pushZeros (b, 60 - ByteBuf.length b);
      ByteBuf.pushU32LE (b, word lfanew);
      List.app (fn n => ByteBuf.pushIntByte (b, n)) [0x0E, 0x1F, 0xBA, 0x0E, 0, 0xB4, 0x09, 0xCD, 0x21, 0xB8, 0x01, 0x4C, 0xCD, 0x21];
      ByteBuf.pushString (b, "This program cannot be run in DOS mode.\r\r\n$");
      ByteBuf.pushZeros (b, lfanew - ByteBuf.length b);
      ByteBuf.toVector b
    end

  fun encodeImageHeaders ({arch, characteristics, dllCharacteristics, imageBase, entryRva, subsystem, stack, heap, directories,
                           symbols, sections} : image) : Word8Vector.vector =
    let
      val nsecs = List.length sections
      val headers = imageHeadersSize nsecs
      val buf = ByteBuf.new headers
      fun u16 n = ByteBuf.pushU16LE (buf, n)
      fun u32 n = ByteBuf.pushU32LE (buf, word n)
      fun u64 n = ByteBuf.pushU64LE (buf, IntInf.fromInt n)
      (* the bytes of the sections of one kind, in units of the file *)
      fun total bit =
        List.foldl (fn (s : image_section, n) =>
                      if flagSet (#characteristics s, bit)
                      then n + alignUp (if bit = scnCntUninitializedData then #virtualSize s else #rawSize s, fileAlignment) else n) 0 sections
      val codeAt = case List.find (fn s : image_section => flagSet (#characteristics s, scnCntCode)) sections of SOME s => #rva s | NONE => 0
      val imageEnd = List.foldl (fn (s : image_section, n) => Int.max (n, #rva s + alignUp (Int.max (#virtualSize s, #rawSize s), sectionAlignment)))
                                (alignUp (headers, sectionAlignment)) sections
    in
      ByteBuf.pushBytes (buf, dosStub);
      ByteBuf.pushString (buf, "PE\000\000");
      pushFileHeader (buf, {arch = arch, sections = nsecs, symbols = symbols, optional = optionalSize, characteristics = characteristics});
      u16 0x20B; u16 0;                                             (* PE32+; no linker's version *)
      u32 (total scnCntCode); u32 (total scnCntInitializedData); u32 (total scnCntUninitializedData);
      u32 entryRva; u32 codeAt;
      ByteBuf.pushU64LE (buf, imageBase);
      u32 sectionAlignment; u32 fileAlignment;
      u16 6; u16 0; u16 0; u16 0; u16 6; u16 0; u32 0;             (* of Windows Vista and later *)
      u32 imageEnd; u32 headers; u32 0;
      u16 subsystem; u16 dllCharacteristics;
      List.app (fn (reserve, commit) => (u64 reserve; u64 commit)) [stack, heap];
      u32 0; u32 16;
      List.app (fn k => case List.find (fn (d, _, _) => d = k) directories of
                          SOME (_, rva, size) => (u32 rva; u32 size)
                        | NONE => (u32 0; u32 0)) (List.tabulate (16, fn k => k));
      List.app (fn {name, virtualSize, rva, rawSize, rawOffset, characteristics} =>
                  (pushName8 (buf, name); u32 virtualSize; u32 rva; u32 rawSize; u32 rawOffset; u32 0; u32 0; u32 0;
                   ByteBuf.pushU32LE (buf, characteristics))) sections;
      ByteBuf.padAlign (buf, fileAlignment);
      ByteBuf.toVector buf
    end

  (* a block for each page: its address, the block's size, and for each word
     its kind (10, 64 bits) and place in the page; a block is a multiple of
     four bytes *)
  fun encodeBaseRelocations rvas =
    let
      val buf = ByteBuf.new 4096
      fun blocks [] = ()
        | blocks (rvas as r :: _) =
            let
              val page = r div 4096
              fun split (r :: rs, acc) = if r div 4096 = page then split (rs, r :: acc) else (List.rev acc, r :: rs)
                | split ([], acc) = (List.rev acc, [])
              val (here, rest) = split (rvas, [])
              val n = List.length here
              val padded = n + n mod 2
            in
              ByteBuf.pushU32LE (buf, word (4096 * page)); ByteBuf.pushU32LE (buf, word (8 + 2 * padded));
              List.app (fn r => ByteBuf.pushU16LE (buf, 0xA000 + r mod 4096)) here;
              if padded > n then ByteBuf.pushU16LE (buf, 0) else ();
              blocks rest
            end
    in blocks rvas; ByteBuf.toVector buf end

  datatype unwind_op = Push of int | Allocate of int | SaveXmm of int * int

  (* the codes, the last step of the prologue first, each two bytes (the
     step's end in the prologue, 0 here; the operation and its register or
     size) and what follows of its number *)
  fun encodeUnwindInfo ops =
    let
      fun code (operation, info, more) = 256 * (operation + 16 * info) :: more
      fun codes (Push r) =
            if r < 0 orelse r >= 16 then E.fail (E.InvalidHeader, "PE-UNWIND", "invalid x64 unwind register")
            else code (0, r, [])
        | codes (Allocate n) =
            if n = 0 then []
            else if n < 0 orelse n mod 8 <> 0 then E.fail (E.InvalidHeader, "PE-UNWIND", "unwind stack allocation must be a non-negative multiple of 8")
            else if n <= 128 then code (2, (n - 8) div 8, [])
            else if n div 8 <= 65535 then code (1, 0, [n div 8])
            else code (1, 1, [n mod 65536, n div 65536])
        | codes (SaveXmm (r, k)) =
            if r < 0 orelse r >= 16 then E.fail (E.InvalidHeader, "PE-UNWIND", "invalid x64 XMM register")
            else if k < 0 orelse k mod 16 <> 0 then E.fail (E.InvalidHeader, "PE-UNWIND", "XMM save offset must be a non-negative multiple of 16")
            else if k div 16 <= 65535 then code (8, r, [k div 16])
            else code (9, r, [k mod 65536, k div 65536])
      val all = List.concat (List.map codes (List.rev ops))
      val n = List.length all
      val () = if n > 255 then E.fail (E.InvalidHeader, "PE-UNWIND", "unwind code count exceeds 255") else ()
      val buf = ByteBuf.new (4 + 2 * n + 2)
    in
      List.app (fn k => ByteBuf.pushIntByte (buf, k)) [1, 0, n, 0];
      List.app (fn k => ByteBuf.pushU16LE (buf, k)) all;
      if n mod 2 = 1 then ByteBuf.pushU16LE (buf, 0) else ();
      ByteBuf.toVector buf
    end

  (* ---- PE32+ (.exe) Image Writer ---- *)

  fun encodePe64 {arch, imageBase, entryOffset, subsystem, code, rdata, data} : Word8Vector.vector =
    let
      val entryOffInt =
        case Binary.u32ToInt entryOffset of
          SOME k =>
            if k <= maxInt31 - sectionAlignment then k
            else E.fail (E.InvalidHeader, "PE-ENTRY", "entry offset out of range")
        | NONE => E.fail (E.InvalidHeader, "PE-ENTRY", "entry offset out of range")
      val secsIn =
        [(".text", Word32.orb (scnCntCode, Word32.orb (scnMemExecute, scnMemRead)), code)]
        @ (if Word8Vector.length rdata > 0 then [(".rdata", Word32.orb (scnCntInitializedData, scnMemRead), rdata)] else [])
        @ (if Word8Vector.length data > 0 then [(".data", Word32.orb (scnCntInitializedData, Word32.orb (scnMemRead, scnMemWrite)), data)] else [])
      fun layout ([], _, _, acc) = List.rev acc
        | layout ((name, flags, bytes) :: rest, rva, raw, acc) =
            let
              val size = Word8Vector.length bytes
              val virtualSize = Int.max (1, size)
              val rawSize = alignUp (size, fileAlignment)
            in
              layout (rest, rva + alignUp (virtualSize, sectionAlignment), raw + rawSize,
                      ({name = name, virtualSize = virtualSize, rva = rva, rawSize = rawSize, rawOffset = raw,
                        characteristics = flags}, bytes) :: acc)
            end
      val laid = layout (secsIn, sectionAlignment, imageHeadersSize (List.length secsIn), [])
      val buf = ByteBuf.new 4096
    in
      ByteBuf.pushBytes (buf, encodeImageHeaders
        {arch = arch, characteristics = 0x0022 (* EXECUTABLE_IMAGE | LARGE_ADDRESS_AWARE *),
         dllCharacteristics = 0x8140 (* DYNAMIC_BASE | NX_COMPAT | TERMINAL_SERVER_AWARE *), imageBase = imageBase,
         entryRva = sectionAlignment + entryOffInt, subsystem = subsystem, stack = (1048576, 4096), heap = (1048576, 4096),
         directories = [], symbols = (0, 0), sections = List.map #1 laid});
      List.app (fn ({rawSize, ...} : image_section, bytes) =>
                  (ByteBuf.pushBytes (buf, bytes); ByteBuf.pushZeros (buf, rawSize - Word8Vector.length bytes))) laid;
      ByteBuf.setU32LE (buf, lfanew + 24 + 64, computePeChecksum (ByteBuf.toVector buf));
      ByteBuf.toVector buf
    end
end
