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

  val noBytes = Word8Vector.fromList []
  fun subVec (v, s, len) =
    if len <= 0 orelse s < 0 orelse s >= Word8Vector.length v then Word8Vector.fromList []
    else Word8VectorSlice.vector (Word8VectorSlice.slice (v, s, SOME (Int.min (len, Word8Vector.length v - s))))

  fun readCString (v, off) =
    let val n = Word8Vector.length v
        fun find i = if i >= n orelse Word8Vector.sub (v, i) = 0w0 then i else find (i + 1)
    in if off < 0 orelse off >= n then "" else Byte.bytesToString (subVec (v, off, find off - off)) end

  fun readFixed8 (v, off) =
    let fun stop i = if i >= 8 orelse Word8Vector.sub (v, off + i) = 0w0 then i else stop (i + 1)
    in Byte.bytesToString (subVec (v, off, stop 0)) end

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
            lfanew >= 0 andalso lfanew + 4 <= n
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
    case List.find (fn s =>
      let val sz = Int.max (#virtualSize s, #sizeOfRawData s)
          val startW = #virtualAddress s
          val endW = Word32.+ (startW, Word32.fromInt sz)
      in rva >= startW andalso rva < endW end) secs of
      SOME s =>
        let val delta = Word32.toInt (Word32.- (rva, #virtualAddress s))
        in if delta < #sizeOfRawData s then SOME (#pointerToRawData s + delta) else NONE end
    | NONE => NONE

  fun rvaToOffset (p : pe, rva : Word32.word) = rvaToOffsetInSections (#sections p, rva)

  fun computePeChecksum (v : Word8Vector.vector) : Word32.word =
    let
      val n = Word8Vector.length v
      val cksumOff =
        if isPe v then
          case Binary.u32ToInt (Binary.getU32LE (v, 60)) of SOME l => l + 24 + 64 | NONE => ~1
        else ~1
      fun lp (i, acc : Word32.word) =
        if i >= n then
          let
            val f1 = Word32.+ (Word32.andb (acc, 0wxFFFF), Word32.>> (acc, 0w16))
            val f2 = Word32.+ (Word32.andb (f1, 0wxFFFF), Word32.>> (f1, 0w16))
          in Word32.+ (f2, Word32.fromInt n) end
        else
          let
            val w =
              if i = cksumOff orelse i = cksumOff + 2 then 0w0
              else if i + 1 < n then Word32.fromInt (Binary.getU16LE (v, i))
              else Word32.fromInt (Word8.toInt (Word8Vector.sub (v, i)))
            val sum = Word32.+ (acc, w)
            val folded = Word32.+ (Word32.andb (sum, 0wxFFFF), Word32.>> (sum, 0w16))
          in lp (i + 2, folded) end
    in lp (0, 0w0) end

  fun parse (lim : BinfmtLimits.limits) (v : Word8Vector.vector) : pe =
    let
      val n = Word8Vector.length v
      val () = if n > #maxFileBytes lim then E.fail (E.LimitExceeded, "PE-SIZE", "PE/COFF exceeds maxFileBytes") else ()
      val (isImg, coffOff) =
        if isPe v then
          case Binary.u32ToInt (Binary.getU32LE (v, 60)) of
            SOME l => (true, l + 4)
          | NONE => E.fail (E.InvalidHeader, "PE-LFANEW", "invalid e_lfanew")
        else if isCoff v then (false, 0)
        else E.failAt (E.InvalidMagic, "PE-MAG", SOME 0, "not a PE or COFF file")
      val () = if coffOff + 20 > n then E.fail (E.TruncatedData, "PE-COFFHDR", "truncated COFF header") else ()
      val mach = Binary.getU16LE (v, coffOff)
      val arch = machineToArch mach
      val nSecs = Binary.getU16LE (v, coffOff + 2)
      val ts = Binary.getU32LE (v, coffOff + 4)
      val symPtr = Option.getOpt (Binary.u32ToInt (Binary.getU32LE (v, coffOff + 8)), 0)
      val nSyms = Option.getOpt (Binary.u32ToInt (Binary.getU32LE (v, coffOff + 12)), 0)
      val optSz = Binary.getU16LE (v, coffOff + 16)
      val chars = Binary.getU16LE (v, coffOff + 18)
      val () =
        if nSecs > #maxSections lim then E.fail (E.LimitExceeded, "PE-SECS", "section count exceeds maxSections")
        else if nSyms > #maxSymbols lim then E.fail (E.LimitExceeded, "PE-SYMS", "symbol count exceeds maxSymbols")
        else ()

      val optOff = coffOff + 20
      val (optOpt, kind) =
        if not isImg orelse optSz < 24 then (NONE, CoffObject)
        else
          let
            val () = if optOff + optSz > n then E.fail (E.TruncatedData, "PE-OPTHDR", "truncated PE optional header") else ()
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
              if isPlus andalso optOff + 112 <= n then Int.min (16, Option.getOpt (Binary.u32ToInt (Binary.getU32LE (v, optOff + 108)), 0))
              else if not isPlus andalso optOff + 96 <= n then Int.min (16, Option.getOpt (Binary.u32ToInt (Binary.getU32LE (v, optOff + 92)), 0))
              else 0
            val dds = Vector.tabulate (16, fn i =>
              if i < numDd andalso ddOff + (i + 1) * 8 <= n then
                (Binary.getU32LE (v, ddOff + i * 8), Binary.getU32LE (v, ddOff + i * 8 + 4))
              else (0w0, 0w0))
          in
            (SOME {isPe32Plus = isPlus, entryPointRva = entryRva, imageBase = imgBase,
                   sectionAlignment = secAl, fileAlignment = fileAl, sizeOfImage = szImg,
                   sizeOfHeaders = szHdr, checksum = cksum, subsystem = subsys,
                   dllCharacteristics = dllCh, dataDirectories = dds},
             if isPlus then Pe32Plus else Pe32)
          end

      (* String table sits right after COFF symbol table *)
      val strTabOff = if symPtr > 0 andalso nSyms > 0 then symPtr + nSyms * 18 else 0
      fun readCoffStr off = if strTabOff > 0 andalso strTabOff + off < n then readCString (v, strTabOff + off) else ""

      val secOff = optOff + optSz
      val () = if secOff + nSecs * 40 > n then E.fail (E.TruncatedData, "PE-SECTBL", "truncated PE/COFF section headers") else ()
      val sections : section list =
        List.tabulate (nSecs, fn i =>
          let
            val o1 = secOff + i * 40
            val rawNm = readFixed8 (v, o1)
            val nm =
              if String.isPrefix "/" rawNm then
                case Int.fromString (String.extract (rawNm, 1, NONE)) of SOME so => readCoffStr so | NONE => rawNm
              else rawNm
            val vsz = Option.getOpt (Binary.u32ToInt (Binary.getU32LE (v, o1 + 8)), 0)
            val va = Binary.getU32LE (v, o1 + 12)
            val rsz = Option.getOpt (Binary.u32ToInt (Binary.getU32LE (v, o1 + 16)), 0)
            val rptr = Option.getOpt (Binary.u32ToInt (Binary.getU32LE (v, o1 + 20)), 0)
            val relPtr = Option.getOpt (Binary.u32ToInt (Binary.getU32LE (v, o1 + 24)), 0)
            val sc = Binary.getU32LE (v, o1 + 36)
            (* a count past 16 bits is the first relocation's address, itself counted *)
            val nRel =
              case Binary.getU16LE (v, o1 + 32) of
                65535 => if Word32.andb (sc, scnLnkNrelocOvfl) <> 0w0 andalso relPtr > 0 andalso relPtr + 10 <= n
                         then Option.getOpt (Binary.u32ToInt (Binary.getU32LE (v, relPtr)), 0) else 65535
              | k => k
            val sData = if rptr > 0 andalso rsz > 0 andalso rptr < n then subVec (v, rptr, rsz) else Word8Vector.fromList []
          in {
            index = i + 1, name = nm, virtualSize = vsz, virtualAddress = va,
            sizeOfRawData = rsz, pointerToRawData = rptr, pointerToRelocations = relPtr,
            numberOfRelocations = nRel, characteristics = sc, data = sData
          } end)

      val symbols : symbol list =
        if symPtr <= 0 orelse nSyms <= 0 orelse symPtr + nSyms * 18 > n then []
        else
          let
            fun lp (i, acc) =
              if i >= nSyms then List.rev acc
              else
                let
                  val o1 = symPtr + i * 18
                  val zero = Binary.getU32LE (v, o1)
                  val nm = if zero = 0w0 then readCoffStr (Option.getOpt (Binary.u32ToInt (Binary.getU32LE (v, o1 + 4)), 0)) else readFixed8 (v, o1)
                  val vl = Binary.getU32LE (v, o1 + 8)
                  val sn = Binary.getI16LE (v, o1 + 12)
                  val tp = Binary.getU16LE (v, o1 + 14)
                  val cls = Binary.getU8 (v, o1 + 16)
                  val nAux = Binary.getU8 (v, o1 + 17)
                  val aux = if nAux = 0 then noBytes else subVec (v, o1 + 18, 18 * nAux)
                in lp (i + 1 + nAux, {index = i, name = nm, value = vl, sectionNumber = sn, symType = tp, storageClass = cls, aux = aux} :: acc) end
          in lp (0, []) end

      val nameByIdx = Array.array (if List.null symbols then 0 else nSyms, "")
      val () = List.app (fn s => Array.update (nameByIdx, #index s, #name s)) symbols
      fun symNameByIdx idx = if idx >= 0 andalso idx < Array.length nameByIdx then Array.sub (nameByIdx, idx) else ""

      val relocations =
        List.concat (List.map (fn s =>
          let
            val rp = #pointerToRelocations s
            val nr = #numberOfRelocations s
          in
            if rp <= 0 orelse nr <= 0 orelse nr > (n - rp) div 10 then []
            else
              (* (where the first says how many there are, it is no relocation) *)
              let val first = if Word32.andb (#characteristics s, scnLnkNrelocOvfl) <> 0w0 andalso nr >= 65535 then 1 else 0
              in
              List.tabulate (Int.min (#maxRelocations lim, nr - first), fn i =>
                let
                  val o1 = rp + (i + first) * 10
                  val va = Binary.getU32LE (v, o1)
                  val si = Option.getOpt (Binary.u32ToInt (Binary.getU32LE (v, o1 + 4)), 0)
                  val rt = Binary.getU16LE (v, o1 + 8)
                in {
                  sectionIndex = #index s, virtualAddress = va, symbolIndex = si,
                  symbolName = symNameByIdx si, rawType = rt, kind = relocKindFromCoff (arch, rt)
                } end)
              end
          end) sections)

      (* Parse PE Data Directories: Exports (0), Imports (1), Exceptions (3), BaseReloc (5), Debug (6) *)
      val (imports, exports, baseRelocs, rtFuncs, pdbOpt) =
        case optOpt of
          NONE => ([], [], [], [], NONE)
        | SOME opt =>
            let
              val dds = #dataDirectories opt
              val isPlus = #isPe32Plus opt

              (* Imports: dir 1 *)
              val imps =
                let val (rva, sz) = Vector.sub (dds, 1)
                in
                  if rva = 0w0 orelse sz = 0w0 then []
                  else
                    case rvaToOffsetInSections (sections, rva) of
                      NONE => []
                    | SOME base =>
                        let
                          fun lpDesc (off, acc) =
                            if off + 20 > n then List.rev acc
                            else
                              let
                                val iltRva = Binary.getU32LE (v, off)
                                val nameRva = Binary.getU32LE (v, off + 12)
                                val iatRva = Binary.getU32LE (v, off + 16)
                              in
                                if nameRva = 0w0 andalso iltRva = 0w0 then List.rev acc
                                else
                                  let
                                    val dll = case rvaToOffsetInSections (sections, nameRva) of SOME o2 => readCString (v, o2) | NONE => ""
                                    val thunkRva = if iltRva <> 0w0 then iltRva else iatRva
                                    val fns =
                                      case rvaToOffsetInSections (sections, thunkRva) of
                                        NONE => []
                                      | SOME tOff =>
                                          let
                                            val step = if isPlus then 8 else 4
                                            fun lpT (to, fAcc) =
                                              if to + step > n then List.rev fAcc
                                              else
                                                let val ent = if isPlus then Binary.getU64LE (v, to) else Word32.toLargeInt (Binary.getU32LE (v, to))
                                                in
                                                  if ent = IntInf.fromInt 0 then List.rev fAcc
                                                  else
                                                    let
                                                      val ordFlag = IntInf.pow (IntInf.fromInt 2, if isPlus then 63 else 31)
                                                      val fnName =
                                                        if IntInf.>= (ent, ordFlag) then "#" ^ IntInf.toString (IntInf.mod (ent, IntInf.fromInt 65536))
                                                        else
                                                          case rvaToOffsetInSections (sections, Word32.fromLargeInt ent) of
                                                            SOME ho => if ho + 2 < n then readCString (v, ho + 2) else ""
                                                          | NONE => ""
                                                    in lpT (to + step, fnName :: fAcc) end
                                                end
                                          in lpT (tOff, []) end
                                  in lpDesc (off + 20, {dllName = dll, functions = fns} :: acc) end
                              end
                        in lpDesc (base, []) end
                end

              (* Exports: dir 0 *)
              val exps =
                let val (rva, sz) = Vector.sub (dds, 0)
                in
                  if rva = 0w0 orelse sz = 0w0 then []
                  else
                    case rvaToOffsetInSections (sections, rva) of
                      NONE => []
                    | SOME base =>
                        if base + 40 > n then []
                        else
                          let
                            val ordBase = Option.getOpt (Binary.u32ToInt (Binary.getU32LE (v, base + 16)), 1)
                            val nFuncs = Int.min (65536, Option.getOpt (Binary.u32ToInt (Binary.getU32LE (v, base + 20)), 0))
                            val nNames = Int.min (65536, Option.getOpt (Binary.u32ToInt (Binary.getU32LE (v, base + 24)), 0))
                            val fnTblRva = Binary.getU32LE (v, base + 28)
                            val nmTblRva = Binary.getU32LE (v, base + 32)
                            val ordTblRva = Binary.getU32LE (v, base + 36)
                          in
                            case (rvaToOffsetInSections (sections, fnTblRva), rvaToOffsetInSections (sections, nmTblRva), rvaToOffsetInSections (sections, ordTblRva)) of
                              (SOME fnO, SOME nmO, SOME ordO) =>
                                List.tabulate (nNames, fn i =>
                                  let
                                    val ordIdx = if ordO + i * 2 + 2 <= n then Binary.getU16LE (v, ordO + i * 2) else 0
                                    val fRva = if ordIdx < nFuncs andalso fnO + ordIdx * 4 + 4 <= n then Binary.getU32LE (v, fnO + ordIdx * 4) else 0w0
                                    val nRva = if nmO + i * 4 + 4 <= n then Binary.getU32LE (v, nmO + i * 4) else 0w0
                                    val nm = case rvaToOffsetInSections (sections, nRva) of SOME o2 => SOME (readCString (v, o2)) | NONE => NONE
                                  in {ordinal = ordBase + ordIdx, name = nm, rva = fRva} end)
                            | _ => []
                          end
                end

              (* Base Relocations: dir 5 *)
              val bRels =
                let val (rva, sz) = Vector.sub (dds, 5)
                in
                  if rva = 0w0 orelse sz = 0w0 then []
                  else
                    case rvaToOffsetInSections (sections, rva) of
                      NONE => []
                    | SOME base =>
                        let
                          val stop = Int.min (n, base + Option.getOpt (Binary.u32ToInt sz, 0))
                          fun lpBlk (off, acc) =
                            if off + 8 > stop then List.rev acc
                            else
                              let
                                val pageRva = Binary.getU32LE (v, off)
                                val blkSz = Option.getOpt (Binary.u32ToInt (Binary.getU32LE (v, off + 4)), 0)
                              in
                                if blkSz < 8 orelse off + blkSz > stop then List.rev acc
                                else
                                  let
                                    val cnt = (blkSz - 8) div 2
                                    fun lpE (i, a) =
                                      if i >= cnt then a
                                      else
                                        let val e = Binary.getU16LE (v, off + 8 + i * 2)
                                            val tp = e div 4096 val d = e mod 4096
                                        in lpE (i + 1, if tp = 0 then a else {rva = Word32.+ (pageRva, Word32.fromInt d), relocType = tp} :: a) end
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
                    case rvaToOffsetInSections (sections, rva) of
                      NONE => []
                    | SOME base =>
                        let val cnt = Int.min (65536, Option.getOpt (Binary.u32ToInt sz, 0) div 12)
                        in List.tabulate (cnt, fn i =>
                             let val o1 = base + i * 12
                             in if o1 + 12 <= n then {beginRva = Binary.getU32LE (v, o1), endRva = Binary.getU32LE (v, o1 + 4), unwindInfoRva = Binary.getU32LE (v, o1 + 8)}
                                else {beginRva = 0w0, endRva = 0w0, unwindInfoRva = 0w0} end) end
                end

              (* Debug PDB70: dir 6 *)
              val pdb =
                let val (rva, sz) = Vector.sub (dds, 6)
                in
                  if rva = 0w0 orelse sz = 0w0 then NONE
                  else
                    case rvaToOffsetInSections (sections, rva) of
                      NONE => NONE
                    | SOME base =>
                        let val cnt = Option.getOpt (Binary.u32ToInt sz, 0) div 28
                            fun lp i =
                              if i >= cnt orelse base + (i + 1) * 28 > n then NONE
                              else
                                let val o1 = base + i * 28
                                    val tp = Binary.getU32LE (v, o1 + 12)
                                    val ptr = Option.getOpt (Binary.u32ToInt (Binary.getU32LE (v, o1 + 24)), 0)
                                in
                                  if tp = 0w2 andalso ptr > 0 andalso ptr + 24 <= n andalso Binary.fourcc (v, ptr) = "RSDS" then
                                    SOME {guid = subVec (v, ptr + 4, 16), age = Binary.getU32LE (v, ptr + 20), path = readCString (v, ptr + 24)}
                                  else lp (i + 1)
                                end
                        in lp 0 end
                end
            in (imps, exps, bRels, rtf, pdb) end

      val coff : coff_header = {
        kind = kind, machine = mach, arch = arch, numberOfSections = nSecs,
        timestamp = ts, pointerToSymbolTable = symPtr, numberOfSymbols = nSyms,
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

      fun secNum nm =
        let fun lp (_, []) = 0 | lp (i, s :: ss) = if #name s = nm then i else lp (i + 1, ss)
        in lp (1, sections) end

      (* Ensure every relocation symbol is declared *)
      val allSyms =
        let
          fun addM (r : coff_reloc_spec, acc) =
            if List.exists (fn s => #name s = #symName r) acc then acc
            else acc @ [{name = #symName r, value = 0w0, sectionName = NONE, isFunction = true, isExternal = true}]
        in List.foldl addM symbols relocations end

      fun symIdx nm =
        let fun lp (_, []) = 0 | lp (i, s :: ss) = if #name s = nm then i else lp (i + 1, ss)
        in lp (0, allSyms) end

      val nSecs = length sections
      val buf = ByteBuf.new 1024
      val () = ByteBuf.pushZeros (buf, 20 + nSecs * 40)

      val secMeta =
        List.map (fn s =>
          let
            val () = ByteBuf.padAlign (buf, 4)
            val dataOff = if Word8Vector.length (#data s) > 0 then ByteBuf.length buf else 0
            val () = ByteBuf.pushBytes (buf, #data s)
            val rs = List.filter (fn r => #sectionName r = #name s) relocations
            val relOff = if null rs then 0 else ByteBuf.length buf
            val () = List.app (fn r => (
              ByteBuf.pushU32LE (buf, #offset r);
              ByteBuf.pushU32LE (buf, Word32.fromInt (symIdx (#symName r)));
              ByteBuf.pushU16LE (buf, relocKindToCoff (arch, #kind r))
            )) rs
          in (s, dataOff, relOff, length rs) end) sections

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
      val () = List.app (fn (s, dOff, rOff, nR) =>
        let
          val nmStr = if String.size (#name s) <= 8 then #name s else "/" ^ Int.toString (addStr (#name s))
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
          ByteBuf.pushU32LE (hBuf, #characteristics s)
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
      val relocsOf = Array.array (nsecs, [] : object_reloc list)
      val () = List.app (fn (i, rs) => Array.update (relocsOf, i, Array.sub (relocsOf, i) @ rs)) relocations
      val nfile = if file = "" then 0 else 1 + (size file + 17) div 18
      fun symbolIndex (ToSection i) = nfile + 2 * i
        | symbolIndex (ToSymbol j) = nfile + 2 * nsecs + j
      val buf = ByteBuf.new 65536
      val () = ByteBuf.pushZeros (buf, 20 + 40 * nsecs)
      fun alignFlag n =
        let fun lg (k, m) = if m = n then k else if m >= 8192 then E.fail (E.InvalidHeader, "COFF-ALIGN", "no such alignment") else lg (k + 1, 2 * m)
        in Word32.<< (word (lg (1, 1)), 0w20) end
      (* each section's bytes, its fields given their addends, and its relocations *)
      fun place (i, {name, characteristics, align, contents} : object_section) =
        let
          val rs = Array.sub (relocsOf, i)
          val nr = List.length rs
          val (dataOff, dataSize) =
            case contents of
              NoBits n => (0, n)
            | Bytes v =>
                if Word8Vector.length v = 0 then (0, 0)
                else
                  let
                    val () = ByteBuf.padAlign (buf, 16)
                    val at = ByteBuf.length buf
                  in
                    ByteBuf.pushBytes (buf, v);
                    List.app (fn {offset, rawType, addend, ...} =>
                                let
                                  val n = if arch <> A.X86_64 then 4 else if rawType = 1 then 8 else if rawType = 10 then 2 else 4
                                  fun go (k, a) =
                                    if k = n then ()
                                    else (ByteBuf.update (buf, at + offset + k, Word8.fromInt (IntInf.toInt (IntInf.mod (a, IntInf.fromInt 256))));
                                          go (k + 1, IntInf.div (a, IntInf.fromInt 256)))
                                in go (0, addend) end) rs;
                    (at, Word8Vector.length v)
                  end
          val many = nr >= 65535
          val relOff = if nr = 0 then 0 else ByteBuf.length buf
          fun reloc (offset, sym, typ) =
            (ByteBuf.pushU32LE (buf, word offset); ByteBuf.pushU32LE (buf, word sym); ByteBuf.pushU16LE (buf, typ))
        in
          if many then reloc (nr + 1, 0, 0) else ();
          List.app (fn {offset, rawType, target, ...} => reloc (offset, symbolIndex target, rawType)) rs;
          {name = name, flags = Word32.orb (Word32.orb (characteristics, alignFlag align), if many then scnLnkNrelocOvfl else 0w0),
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
                    pushSymbol (buf, {name = named name, value = word value,
                                      section = case place of Undefined => 0 | Absolute => ~1 | InSection i => i + 1,
                                      function = function, storageClass = if external then 2 else 3, naux = 0})) symbols
      val nsyms = nfile + 2 * nsecs + List.length symbols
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
      val imageEnd = List.foldl (fn (s : image_section, n) => Int.max (n, #rva s + alignUp (#virtualSize s, sectionAlignment)))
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
      fun codes (Push r) = code (0, r, [])
        | codes (Allocate n) = if n <= 128 then code (2, (n - 8) div 8, []) else code (1, 0, [n div 8])
        | codes (SaveXmm (r, k)) = code (8, r, [k div 16])
      val all = List.concat (List.map codes (List.rev ops))
      val n = List.length all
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
         entryRva = sectionAlignment + Word32.toInt entryOffset, subsystem = subsystem, stack = (1048576, 4096), heap = (1048576, 4096),
         directories = [], symbols = (0, 0), sections = List.map #1 laid});
      List.app (fn ({rawSize, ...} : image_section, bytes) =>
                  (ByteBuf.pushBytes (buf, bytes); ByteBuf.pushZeros (buf, rawSize - Word8Vector.length bytes))) laid;
      ByteBuf.setU32LE (buf, lfanew + 24 + 64, computePeChecksum (ByteBuf.toVector buf));
      ByteBuf.toVector buf
    end
end
