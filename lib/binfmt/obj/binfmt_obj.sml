(* Unified cross-platform binary reader, debugger lookups, cross-platform
   object builder (ELF/COFF/Mach-O), and mini static linker
   (docs/plans/lib/binfmt.md, M8).

   Implements: BINFMT_OBJ *)
structure BinfmtObj :> BINFMT_OBJ =
struct
  structure E = BinfmtError
  structure A = BinfmtArch

  datatype obj_kind = Object | Executable | SharedLibrary | CoreDump | Archive
  datatype section_kind = Code | ReadOnlyData | Data | Bss | Debug | Metadata | OtherSection

  type section = {name : string, kind : section_kind, addr : IntInf.int, size : IntInf.int, align : int, data : Word8Vector.vector}
  type symbol = {name : string, sectionName : string option, address : IntInf.int, size : IntInf.int, isGlobal : bool, isDefined : bool, isFunction : bool}
  type relocation = {sectionName : string, offset : IntInf.int, symbolName : string, kind : A.reloc_kind, addend : IntInf.int}

  type binary = {
    target : A.target,
    kind : obj_kind,
    entryPoint : IntInf.int option,
    sections : section list,
    symbols : symbol list,
    relocations : relocation list,
    imports : string list,
    exports : string list,
    buildId : Word8Vector.vector option,
    linePrograms : BinfmtDwarf.line_program list,
    ehFrame : {cies : BinfmtDwarf.cie list, fdes : BinfmtDwarf.fde list} option
  }

  type build_section = {name : string, kind : section_kind, align : int, data : Word8Vector.vector}
  type build_symbol = {name : string, sectionName : string option, offset : IntInf.int, size : IntInf.int, isGlobal : bool, isFunction : bool}
  type build_reloc = {sectionName : string, offset : IntInf.int, symName : string, kind : A.reloc_kind, addend : IntInf.int}
  type object_spec = {target : A.target, sections : build_section list, symbols : build_symbol list, relocations : build_reloc list}

  val zeroInf = IntInf.fromInt 0
  val maxIntInf = IntInf.fromInt (Option.getOpt (Int.maxInt, 1073741823))
  val maxU32Inf =
    case IntInf.fromString "4294967295" of
      SOME x => x
    | NONE => IntInf.fromInt 2147483647

  fun clampAlign (x : IntInf.int) : int =
    let val cap = IntInf.fromInt 16777216
    in
      if IntInf.<= (x, IntInf.fromInt 1) then 1
      else if IntInf.> (x, cap) then 16777216
      else IntInf.toInt x
    end

  fun toNonNegInt (kind : E.kind, code : string, msg : string, x : IntInf.int) : int =
    if IntInf.< (x, zeroInf) orelse IntInf.> (x, maxIntInf) then E.fail (kind, code, msg)
    else IntInf.toInt x

  fun toU32Offset (kind : E.kind, code : string, msg : string, x : IntInf.int) : Word32.word =
    if IntInf.< (x, zeroInf) orelse IntInf.> (x, maxU32Inf) then E.fail (kind, code, msg)
    else Word32.fromLargeInt x

  fun hashStr (s : string) : word =
    let
      val n = String.size s
      fun lp (i, h) =
        if i >= n then h
        else lp (i + 1, Word.+ (Word.+ (Word.<< (h, 0w5), h), Word.fromInt (Char.ord (String.sub (s, i)))))
    in lp (0, 0w5381) end

  fun 'a makeStrMap (initCap : int) : {find : string -> 'a option, insert : string * 'a -> unit} =
    let
      val cap0 = Int.max (16, initCap)
      val buckets = ref (Array.array (cap0, [] : (string * 'a) list))
      val count = ref 0
      fun idxOf (arr, k) = Word.toInt (Word.mod (hashStr k, Word.fromInt (Array.length arr)))
      fun rehash () =
        let
          val old = !buckets
          val arr = Array.array (Array.length old * 2, [])
          fun insPair (k, v) =
            let val i = idxOf (arr, k)
            in Array.update (arr, i, (k, v) :: Array.sub (arr, i)) end
          val () = Array.app (List.app insPair) old
        in buckets := arr end
      fun find k =
        let
          val arr = !buckets
          val i = idxOf (arr, k)
          fun lp [] = NONE
            | lp ((k', v) :: rest) = if k' = k then SOME v else lp rest
        in lp (Array.sub (arr, i)) end
      fun insert (k, v) =
        let
          val () = if !count >= Array.length (!buckets) then rehash () else ()
          val arr = !buckets
          val i = idxOf (arr, k)
          fun upd ([], acc) = (count := !count + 1; (k, v) :: acc)
            | upd ((p as (k', _)) :: rest, acc) =
                if k' = k then List.revAppend (acc, (k, v) :: rest)
                else upd (rest, p :: acc)
        in Array.update (arr, i, upd (Array.sub (arr, i), [])) end
    in {find = find, insert = insert} end

  fun classifySecName (nm : string) : section_kind =
    if String.isPrefix ".debug" nm orelse String.isPrefix "__debug" nm then Debug
    else if nm = ".text" orelse String.isPrefix ".text." nm orelse nm = "__text" then Code
    else if nm = ".rodata" orelse String.isPrefix ".rodata." nm orelse nm = ".rdata"
            orelse nm = "__const" orelse nm = "__cstring" then ReadOnlyData
    else if nm = ".data" orelse String.isPrefix ".data." nm orelse nm = "__data" then Data
    else if nm = ".bss" orelse String.isPrefix ".bss." nm orelse nm = "__bss" then Bss
    else if String.isPrefix ".note" nm orelse nm = ".eh_frame" orelse nm = "__eh_frame" then Metadata
    else OtherSection

  fun hasElfFlag (flags : IntInf.int, bit : IntInf.int) : bool =
    IntInf.>= (flags, zeroInf)
    andalso IntInf.mod (IntInf.div (flags, bit), IntInf.fromInt 2) = IntInf.fromInt 1

  fun fromElf (lim : BinfmtLimits.limits) (e : BinfmtElf.elf) : binary =
    let
      val hdr = #header e
      val target : A.target = {format = A.Elf, arch = #arch hdr, width = #width hdr, endian = #endian hdr, os = A.Linux}
      val kind =
        case #elfType hdr of
          BinfmtElf.EtRel => Object | BinfmtElf.EtExec => Executable
        | BinfmtElf.EtDyn => SharedLibrary | BinfmtElf.EtCore => CoreDump | _ => Object
      val secVec = Vector.fromList (#sections e)
      val sections =
        List.mapPartial (fn s =>
          if #shType s = BinfmtElf.shtNull then NONE
          else
            let
              val k =
                if #shType s = BinfmtElf.shtNobits then Bss
                else if hasElfFlag (#flags s, BinfmtElf.shfExecInstr) then Code
                else
                  case classifySecName (#name s) of
                    OtherSection =>
                      if hasElfFlag (#flags s, BinfmtElf.shfAlloc) then
                        if hasElfFlag (#flags s, BinfmtElf.shfWrite) then Data else ReadOnlyData
                      else OtherSection
                  | known => known
              val isComp = hasElfFlag (#flags s, BinfmtElf.shfCompressed)
              val (dat, sz, al) =
                if isComp then
                  (let
                     val hdrOpt = BinfmtElf.compressionHeader (e, s)
                     val decomp = BinfmtElfCompressed.sectionDataDecompressed lim (e, s)
                     val chAlign =
                       case hdrOpt of
                         SOME {addrAlign, ...} => if IntInf.> (addrAlign, zeroInf) then addrAlign else #addrAlign s
                       | NONE => #addrAlign s
                     val newSz =
                       if #shType s = BinfmtElf.shtNobits then #size s
                       else IntInf.fromInt (Word8Vector.length decomp)
                   in (decomp, newSz, clampAlign chAlign) end
                   handle ex as E.Error {kind = E.LimitExceeded, ...} => raise ex
                        | ex as E.Error _ =>
                            if #mode lim = BinfmtLimits.Strict then raise ex
                            else (#data s, #size s, clampAlign (#addrAlign s)))
                else (#data s, #size s, clampAlign (#addrAlign s))
            in SOME {name = #name s, kind = k, addr = #addr s, size = sz, align = al, data = dat} end) (#sections e)

      val rawSyms = if not (null (#symbols e)) then #symbols e else #dynSymbols e
      val symbols =
        List.mapPartial (fn s =>
          if #name s = "" then NONE
          else
            let
              val sh = #shndx s
              val snOpt =
                if sh > 0 andalso sh < 0xFF00 andalso sh < Vector.length secVec then
                  SOME (#name (Vector.sub (secVec, sh)))
                else NONE
            in SOME {
              name = #name s, sectionName = snOpt, address = #value s, size = #size s,
              isGlobal = (#bind s = BinfmtElf.StbGlobal orelse #bind s = BinfmtElf.StbWeak),
              isDefined = (sh <> 0), isFunction = (#symType s = BinfmtElf.SttFunc)
            } end) rawSyms

      val rels =
        List.map (fn r =>
          let
            val ti = #targetSectionIndex r
            val sn =
              if ti > 0 andalso ti < Vector.length secVec then #name (Vector.sub (secVec, ti))
              else ""
          in {sectionName = sn, offset = #offset r, symbolName = #symName r, kind = #kind r, addend = #addend r} end) (#relocations e)

      val addrSz = case #width hdr of A.Bits64 => 8 | A.Bits32 => 4
      val lineProgs =
        case List.find (fn s => #name s = ".debug_line") sections of
          SOME s => (BinfmtDwarf.decodeLineProgram {order = #endian hdr, addressSize = addrSz} (#data s) handle _ => [])
        | NONE => []
      val eh =
        case List.find (fn s => #name s = ".eh_frame") sections of
          SOME s => (SOME (BinfmtDwarf.decodeEhFrame {order = #endian hdr, addressSize = addrSz, sectionVaddr = #addr s} (#data s)) handle _ => NONE)
        | NONE => NONE
    in {
      target = target, kind = kind,
      entryPoint = if #entry hdr <> zeroInf then SOME (#entry hdr) else NONE,
      sections = sections, symbols = symbols, relocations = rels,
      imports = BinfmtElf.neededLibs e,
      exports = List.mapPartial (fn s => if #isGlobal s andalso #isDefined s then SOME (#name s) else NONE) symbols,
      buildId = BinfmtElf.buildId e, linePrograms = lineProgs, ehFrame = eh
    } end

  fun fromPe (p : BinfmtPe.pe) : binary =
    let
      val c = #coff p
      val w =
        case #kind c of
          BinfmtPe.Pe32Plus => A.Bits64
        | BinfmtPe.Pe32 => A.Bits32
        | BinfmtPe.CoffObject =>
            (case #arch c of
               A.X86 => A.Bits32
             | A.Arm => A.Bits32
             | A.RiscV32 => A.Bits32
             | A.PowerPC32 => A.Bits32
             | A.Wasm32 => A.Bits32
             | _ => A.Bits64)
      val target : A.target = {format = A.PeCoff, arch = #arch c, width = w, endian = Binary.LittleEndian, os = A.Windows}
      val kind =
        case #kind c of
          BinfmtPe.CoffObject => Object
        | _ => if ((#characteristics c div 0x2000) mod 2) = 1 then SharedLibrary else Executable
      val imgBase = case #optional p of SOME o1 => #imageBase o1 | NONE => zeroInf
      val entryOpt =
        case #optional p of
          SOME o1 =>
            if #entryPointRva o1 = 0w0 then NONE
            else SOME (IntInf.+ (imgBase, Word32.toLargeInt (#entryPointRva o1)))
        | NONE => NONE
      val peSecs = #sections p
      val peSecVec = Vector.fromList peSecs
      fun findPeSec idx =
        if idx >= 1 andalso idx <= Vector.length peSecVec then
          let val s = Vector.sub (peSecVec, idx - 1)
          in if #index s = idx then SOME s else List.find (fn x => #index x = idx) peSecs end
        else List.find (fn x => #index x = idx) peSecs

      val sections =
        List.map (fn s =>
          let
            val ch = #characteristics s
            val k =
              if Word32.andb (ch, BinfmtPe.scnCntUninitializedData) <> 0w0 then Bss
              else if Word32.andb (ch, BinfmtPe.scnMemExecute) <> 0w0 then Code
              else
                case classifySecName (#name s) of
                  OtherSection =>
                    if Word32.andb (ch, BinfmtPe.scnMemWrite) <> 0w0 then Data
                    else if Word32.andb (ch, BinfmtPe.scnMemRead) <> 0w0 then ReadOnlyData
                    else OtherSection
                | known => known
            val al = Int.max (1, BinfmtPe.sectionAlign ch)
          in {
            name = #name s, kind = k,
            addr = IntInf.+ (imgBase, Word32.toLargeInt (#virtualAddress s)),
            size = IntInf.fromInt (Int.max (#virtualSize s, #sizeOfRawData s)),
            align = al, data = #data s
          } end) peSecs

      val symbols =
        List.map (fn s =>
          let
            val secOpt = if #sectionNumber s > 0 then findPeSec (#sectionNumber s) else NONE
            val secAddr =
              case secOpt of
                SOME sec => IntInf.+ (imgBase, Word32.toLargeInt (#virtualAddress sec))
              | NONE => zeroInf
          in {
            name = #name s,
            sectionName = Option.map #name secOpt,
            address = IntInf.+ (secAddr, Word32.toLargeInt (#value s)),
            size = zeroInf,
            isGlobal = (#storageClass s = 2 orelse #storageClass s = 105),
            isDefined = (#sectionNumber s > 0 orelse #sectionNumber s = ~1),
            isFunction = ((#symType s div 16) mod 16 = 2)
          } end) (#symbols p)

      val rels =
        List.map (fn r => {
          sectionName = Option.getOpt (Option.map #name (findPeSec (#sectionIndex r)), ""),
          offset = Word32.toLargeInt (#virtualAddress r), symbolName = #symbolName r,
          kind = #kind r, addend = zeroInf
        }) (#relocations p)
      val addrSz = case w of A.Bits64 => 8 | A.Bits32 => 4
      val lineProgs =
        case List.find (fn s => #name s = ".debug_line") sections of
          SOME s => (BinfmtDwarf.decodeLineProgram {order = Binary.LittleEndian, addressSize = addrSz} (#data s) handle _ => [])
        | NONE => []
    in {
      target = target, kind = kind, entryPoint = entryOpt, sections = sections, symbols = symbols, relocations = rels,
      imports = List.map #dllName (#imports p),
      exports = List.mapPartial #name (#exports p),
      buildId = Option.map #guid (#pdb p), linePrograms = lineProgs, ehFrame = NONE
    } end

  fun fromMacho (m : BinfmtMacho.macho) : binary =
    let
      val h = #header m
      val target : A.target = {format = A.MachO, arch = #arch h, width = #width h, endian = #endian h, os = A.MacOS}
      val kind =
        case #fileType h of
          BinfmtMacho.MhObject => Object | BinfmtMacho.MhExecute => Executable
        | BinfmtMacho.MhDylib => SharedLibrary | BinfmtMacho.MhBundle => SharedLibrary | _ => Object
      fun machoSecKind (s : BinfmtMacho.section) : section_kind =
        let val secType = Word32.andb (#flags s, 0wxFF)
        in
          if secType = 0w1 orelse secType = 0w12 then Bss
          else if Word32.andb (#flags s, 0wx80000400) <> 0w0 then Code
          else classifySecName (#sectName s)
        end
      val mSecs = #sections m
      val mSecVec = Vector.fromList mSecs
      fun findMachoSec idx =
        if idx >= 1 andalso idx <= Vector.length mSecVec then
          let val s = Vector.sub (mSecVec, idx - 1)
          in if #index s = idx then SOME s else List.find (fn x => #index x = idx) mSecs end
        else List.find (fn x => #index x = idx) mSecs

      val sections =
        List.map (fn s =>
          let val logAl = Int.max (0, Int.min (12, #alignLog2 s))
          in {
            name = #sectName s, kind = machoSecKind s, addr = #addr s, size = #size s,
            align = Word.toInt (Word.<< (0w1, Word.fromInt logAl)), data = #data s
          } end) mSecs

      val symbols =
        List.map (fn s =>
          let val secOpt = if #nSect s > 0 then findMachoSec (#nSect s) else NONE
          in {
            name = #name s, sectionName = Option.map #sectName secOpt,
            address = #value s, size = zeroInf,
            isGlobal = #isExternal s, isDefined = #isDefined s,
            isFunction = (case secOpt of SOME sec => machoSecKind sec = Code | NONE => false)
          } end) (#symbols m)

      val rels =
        List.concat (List.map (fn s =>
          List.map (fn r => {
            sectionName = #sectName s, offset = IntInf.fromInt (#address r),
            symbolName = #symbolName r, kind = #kind r, addend = zeroInf
          }) (#relocations s)) mSecs)
      val addrSz = case #width h of A.Bits64 => 8 | A.Bits32 => 4
      val lineProgs =
        case List.find (fn s => #name s = "__debug_line") sections of
          SOME s => (BinfmtDwarf.decodeLineProgram {order = #endian h, addressSize = addrSz} (#data s) handle _ => [])
        | NONE => []
      val eh =
        case List.find (fn s => #name s = "__eh_frame") sections of
          SOME s => (SOME (BinfmtDwarf.decodeEhFrame {order = #endian h, addressSize = addrSz, sectionVaddr = #addr s} (#data s)) handle _ => NONE)
        | NONE => NONE
    in {
      target = target, kind = kind, entryPoint = #entryOff m, sections = sections, symbols = symbols, relocations = rels,
      imports = #dylibs m,
      exports = List.mapPartial (fn s => if #isGlobal s andalso #isDefined s then SOME (#name s) else NONE) symbols,
      buildId = #uuid m, linePrograms = lineProgs, ehFrame = eh
    } end

  fun parse (lim : BinfmtLimits.limits) (v : Word8Vector.vector) : binary =
    case A.detectFormat v of
      SOME A.Elf => fromElf lim (BinfmtElf.parse lim v)
    | SOME A.PeCoff => fromPe (BinfmtPe.parse lim v)
    | SOME A.MachO => fromMacho (BinfmtMacho.parse lim v)
    | SOME A.MachOFat =>
        (case BinfmtMacho.parseFat lim v of
           sl :: _ => fromMacho (BinfmtMacho.parse lim (#data sl))
         | [] => E.fail (E.InvalidMagic, "OBJ-FAT", "empty Mach-O Fat binary"))
    | SOME A.ArArchive =>
        let
          val ar = BinfmtAr.parse lim v
          val memVec = Vector.fromList (#members ar)
          val nMem = Vector.length memVec
        in {
          target = {format = A.ArArchive, arch = A.X86_64, width = A.Bits64, endian = Binary.LittleEndian, os = A.Linux},
          kind = Archive, entryPoint = NONE,
          sections = List.map (fn m => {name = #name m, kind = OtherSection, addr = zeroInf, size = IntInf.fromInt (Word8Vector.length (#data m)), align = 2, data = #data m}) (#members ar),
          symbols = List.map (fn s =>
            let
              val mi = #memberIndex s
              val secNm = if mi >= 0 andalso mi < nMem then SOME (#name (Vector.sub (memVec, mi))) else NONE
            in {
              name = #symbolName s, sectionName = secNm,
              address = zeroInf, size = zeroInf, isGlobal = true, isDefined = true, isFunction = false
            } end) (#symbols ar),
          relocations = [], imports = [], exports = List.map #symbolName (#symbols ar),
          buildId = NONE, linePrograms = [], ehFrame = NONE
        } end
    | SOME A.Wasm =>
        let val w = BinfmtWasm.parse lim v
        in {
          target = A.wasm32, kind = Object, entryPoint = NONE,
          sections = List.map (fn s => {name = Option.getOpt (#customName s, "sec#" ^ Int.toString (#id s)), kind = if #id s = 10 then Code else OtherSection, addr = zeroInf, size = IntInf.fromInt (Word8Vector.length (#data s)), align = 1, data = #data s}) (#sections w),
          symbols = List.map (fn ls => {name = #name ls, sectionName = NONE, address = zeroInf, size = zeroInf, isGlobal = true, isDefined = (((#flags ls div 16) mod 2) = 0), isFunction = (#kind ls = 0)}) (#linkingSymbols w),
          relocations = [], imports = List.map (fn i => #moduleName i ^ "." ^ #fieldName i) (#imports w),
          exports = List.map #name (#exports w), buildId = NONE, linePrograms = [], ehFrame = NONE
        } end
    | NONE => E.failAt (E.InvalidMagic, "OBJ-MAG", SOME 0, "unrecognized binary file format")

  fun parseFile (lim : BinfmtLimits.limits) (path : string) : binary =
    let
      val maxBytes = #maxFileBytes lim
      val () =
        if maxBytes < 0 then
          E.fail (E.LimitExceeded, "OBJ-SIZE", "negative maxFileBytes limit")
        else ()
      val ins = BinIO.openIn path
      val chunkSize = 65536
      fun readLoop (total, revChunks) =
        let
          val remaining = maxBytes - total
          val want = if remaining >= chunkSize then chunkSize else remaining + 1
          val chunk = BinIO.inputN (ins, want)
          val k = Word8Vector.length chunk
        in
          if k = 0 then Word8Vector.concat (List.rev revChunks)
          else if k > remaining then
            E.fail (E.LimitExceeded, "OBJ-SIZE", "file exceeds maxFileBytes")
          else readLoop (total + k, chunk :: revChunks)
        end
      val v = readLoop (0, []) handle e => (BinIO.closeIn ins; raise e)
      val () = BinIO.closeIn ins
    in parse lim v end

  fun findSection (nm, b : binary) = List.find (fn s => #name s = nm) (#sections b)
  fun findSymbol (nm, b : binary) = List.find (fn s => #name s = nm) (#symbols b)

  fun symbolAtAddress (b : binary, addr : IntInf.int) : symbol option =
    let
      fun betterSized (a : symbol, b0 : symbol) : bool =
        case IntInf.compare (#address a, #address b0) of
          GREATER => true
        | LESS => false
        | EQUAL =>
            (case IntInf.compare (#size a, #size b0) of
               LESS => true
             | GREATER => false
             | EQUAL =>
                 if #isFunction a andalso not (#isFunction b0) then true
                 else if not (#isFunction a) andalso #isFunction b0 then false
                 else #isGlobal a andalso not (#isGlobal b0))
      fun betterUnsized (a : symbol, b0 : symbol) : bool =
        case IntInf.compare (#address a, #address b0) of
          GREATER => true
        | LESS => false
        | EQUAL =>
            if #isFunction a andalso not (#isFunction b0) then true
            else if not (#isFunction a) andalso #isFunction b0 then false
            else #isGlobal a andalso not (#isGlobal b0)
      fun lp ([], bestSized, bestUnsized, maxEnded) =
            (case bestSized of
               SOME s => SOME s
             | NONE =>
                 (case (bestUnsized, maxEnded) of
                    (SOME u, SOME endAddr) =>
                      if IntInf.>= (#address u, endAddr) then SOME u else NONE
                  | (SOME u, NONE) => SOME u
                  | (NONE, _) => NONE))
        | lp (s :: ss, bestSized, bestUnsized, maxEnded) =
            if not (#isDefined s) orelse IntInf.> (#address s, addr) then
              lp (ss, bestSized, bestUnsized, maxEnded)
            else if IntInf.> (#size s, zeroInf) then
              let val sEnd = IntInf.+ (#address s, #size s)
              in
                if IntInf.< (addr, sEnd) then
                  let val bs' =
                        case bestSized of
                          NONE => SOME s
                        | SOME b0 => if betterSized (s, b0) then SOME s else bestSized
                  in lp (ss, bs', bestUnsized, maxEnded) end
                else
                  let val me' =
                        case maxEnded of
                          NONE => SOME sEnd
                        | SOME m => if IntInf.> (sEnd, m) then SOME sEnd else maxEnded
                  in lp (ss, bestSized, bestUnsized, me') end
              end
            else
              let val bu' =
                    case bestUnsized of
                      NONE => SOME s
                    | SOME b0 => if betterUnsized (s, b0) then SOME s else bestUnsized
              in lp (ss, bestSized, bu', maxEnded) end
    in lp (#symbols b, NONE, NONE, NONE) end

  fun sourceLocationAtAddress (b : binary, addr : IntInf.int) =
    BinfmtDwarf.lookupAddress (#linePrograms b, addr)

  (* ---- Cross-Platform Relocatable Object Builder ---- *)

  fun log2Floor n = if n <= 1 then 0 else 1 + log2Floor (n div 2)

  fun buildObject ({target, sections, symbols, relocations} : object_spec) : Word8Vector.vector =
    case #format target of
      A.Elf =>
        let
          val elfSecs = List.map (fn s =>
            let
              val (tp, fl) =
                case #kind s of
                  Code => (BinfmtElf.shtProgbits, IntInf.+ (BinfmtElf.shfAlloc, BinfmtElf.shfExecInstr))
                | ReadOnlyData => (BinfmtElf.shtProgbits, BinfmtElf.shfAlloc)
                | Data => (BinfmtElf.shtProgbits, IntInf.+ (BinfmtElf.shfAlloc, BinfmtElf.shfWrite))
                | Bss => (BinfmtElf.shtNobits, IntInf.+ (BinfmtElf.shfAlloc, BinfmtElf.shfWrite))
                | Debug => (BinfmtElf.shtProgbits, zeroInf)
                | Metadata => (BinfmtElf.shtProgbits, BinfmtElf.shfAlloc)
                | OtherSection => (BinfmtElf.shtProgbits, zeroInf)
            in {name = #name s, shType = tp, flags = fl, addrAlign = IntInf.fromInt (Int.max (1, #align s)), entSize = zeroInf, data = #data s} end) sections
          val elfSyms = List.map (fn s => {
            name = #name s,
            bind = if #isGlobal s then BinfmtElf.StbGlobal else BinfmtElf.StbLocal,
            symType = if #isFunction s then BinfmtElf.SttFunc else BinfmtElf.SttObject,
            visibility = BinfmtElf.StvDefault,
            sectionName = #sectionName s, value = #offset s, size = #size s
          }) symbols
          val elfRels = List.map (fn r => {
            sectionName = #sectionName r, offset = #offset r, symName = #symName r, kind = #kind r, addend = #addend r
          }) relocations
        in BinfmtElf.encodeObject {target = target, sections = elfSecs, symbols = elfSyms, relocations = elfRels} end
    | A.PeCoff =>
        let
          val coffSecs = List.map (fn s =>
            let
              val baseCh =
                case #kind s of
                  Code => Word32.orb (BinfmtPe.scnCntCode, Word32.orb (BinfmtPe.scnMemExecute, BinfmtPe.scnMemRead))
                | ReadOnlyData => Word32.orb (BinfmtPe.scnCntInitializedData, BinfmtPe.scnMemRead)
                | Data => Word32.orb (BinfmtPe.scnCntInitializedData, Word32.orb (BinfmtPe.scnMemRead, BinfmtPe.scnMemWrite))
                | Bss => Word32.orb (BinfmtPe.scnCntUninitializedData, Word32.orb (BinfmtPe.scnMemRead, BinfmtPe.scnMemWrite))
                | _ => Word32.orb (BinfmtPe.scnCntInitializedData, BinfmtPe.scnMemRead)
              val alignCode = Int.min (14, log2Floor (Int.max (1, #align s)) + 1)
              val ch = Word32.orb (baseCh, Word32.<< (Word32.fromInt alignCode, 0w20))
            in {name = #name s, characteristics = ch, data = #data s} end) sections
          val coffSyms = List.map (fn s => {
            name = #name s,
            value = toU32Offset (E.InvalidSymbol, "COFF-SYM-OFF", "COFF symbol offset out of 32-bit range", #offset s),
            sectionName = #sectionName s, isFunction = #isFunction s, isExternal = #isGlobal s
          }) symbols
          val coffRels = List.map (fn r => {
            sectionName = #sectionName r,
            offset = toU32Offset (E.InvalidRelocation, "COFF-REL-OFF", "COFF relocation offset out of 32-bit range", #offset r),
            symName = #symName r, kind = #kind r
          }) relocations
        in BinfmtPe.encodeCoff {arch = #arch target, sections = coffSecs, symbols = coffSyms, relocations = coffRels} end
    | A.MachO =>
        let
          val () =
            if #width target <> A.Bits64 then
              E.fail (E.UnsupportedFormat, "OBJ-MACHO32", "buildObject supports 64-bit Mach-O targets only")
            else ()
          fun machoSegSect (nm, k) =
            case k of
              Code => ("__TEXT", if nm = ".text" then "__text" else nm, 0wx80000400 : Word32.word)
            | ReadOnlyData => ("__TEXT", if nm = ".rodata" then "__const" else nm, 0w0)
            | Data => ("__DATA", if nm = ".data" then "__data" else nm, 0w0)
            | Bss => ("__DATA", if nm = ".bss" then "__bss" else nm, 0w0)
            | Debug => ("__DWARF", if String.isPrefix "." nm then "__" ^ String.extract (nm, 1, NONE) else nm, 0wx02000000)
            | _ => ("__TEXT", nm, 0w0)
          val mSecs = List.map (fn s =>
            let val (sg, sn, fl) = machoSegSect (#name s, #kind s)
            in {sectName = sn, segName = sg, alignLog2 = Int.min (12, log2Floor (Int.max (1, #align s))), flags = fl, data = #data s} end) sections
          val secMap = makeStrMap (length sections + 4)
          val _ = List.foldl (fn (s : build_section, i) =>
            (case #find secMap (#name s) of NONE => #insert secMap (#name s, i) | SOME _ => (); i + 1)) 1 sections
          fun reqSecIdx (kind, code, nm) =
            case #find secMap nm of
              SOME i => i
            | NONE => E.fail (kind, code, "unknown Mach-O section: " ^ nm)
          val mSyms = List.map (fn s => {
            name = if String.isPrefix "_" (#name s) then #name s else "_" ^ #name s,
            sectionIndex = case #sectionName s of SOME sn => reqSecIdx (E.InvalidSymbol, "MACHO-SYM-SEC", sn) | NONE => 0,
            isExternal = #isGlobal s, value = #offset s
          }) symbols
          val mRels = List.map (fn r => {
            sectionIndex = reqSecIdx (E.InvalidRelocation, "MACHO-REL-SEC", #sectionName r),
            address = toNonNegInt (E.InvalidRelocation, "MACHO-REL-OFF", "Mach-O relocation offset out of range", #offset r),
            symName = if String.isPrefix "_" (#symName r) then #symName r else "_" ^ #symName r,
            kind = #kind r
          }) relocations
        in BinfmtMacho.encodeObject64 {arch = #arch target, sections = mSecs, symbols = mSyms, relocations = mRels} end
    | _ => E.fail (E.UnsupportedFormat, "OBJ-BUILD", "buildObject supports ELF, PE/COFF, and Mach-O targets")

  (* ---- Mini Static Linker for ELF64 ---- *)

  fun linkElf64 {target : A.target, baseAddr : IntInf.int, entrySymbol : string, objects : Word8Vector.vector list, archives : Word8Vector.vector list} : Word8Vector.vector =
    let
      val () =
        if #format target <> A.Elf orelse #width target <> A.Bits64 then
          E.fail (E.UnsupportedFormat, "LINK-TARGET", "linkElf64 supports ELF64 targets only")
        else ()

      val parsedArs = Vector.fromList (List.map (BinfmtAr.parse BinfmtLimits.defaults) archives)
      val arMemVecs = Vector.tabulate (Vector.length parsedArs, fn i => Vector.fromList (#members (Vector.sub (parsedArs, i))))
      val arSymMaps =
        Vector.tabulate (Vector.length parsedArs, fn i =>
          let
            val ar = Vector.sub (parsedArs, i)
            val m = makeStrMap (length (#symbols ar) + 4)
            val () = List.app (fn se =>
              case #find m (#symbolName se) of
                NONE => #insert m (#symbolName se, #memberIndex se)
              | SOME _ => ()) (#symbols ar)
          in m end)

      val initialObjs = List.map (BinfmtElf.parse BinfmtLimits.defaults) objects
      val definedSet = makeStrMap 64
      val pulledSet = makeStrMap 32

      fun recordObjSyms (e : BinfmtElf.elf, undefAcc : string list) : string list =
        List.foldl (fn (s : BinfmtElf.symbol, acc) =>
          if #name s = "" orelse #bind s = BinfmtElf.StbLocal then acc
          else if #shndx s <> 0 then (#insert definedSet (#name s, ()); acc)
          else #name s :: acc) undefAcc (#symbols e)

      val initUndef = List.foldl recordObjSyms [entrySymbol] initialObjs

      fun findArchiveMember (u : string) : (int * int * BinfmtAr.member) option =
        let
          val nArs = Vector.length parsedArs
          fun tryAr ai =
            if ai >= nArs then NONE
            else
              case #find (Vector.sub (arSymMaps, ai)) u of
                NONE => tryAr (ai + 1)
              | SOME mi =>
                  let
                    val key = Int.toString ai ^ ":" ^ Int.toString mi
                    val mVec = Vector.sub (arMemVecs, ai)
                  in
                    if mi < 0 orelse mi >= Vector.length mVec then tryAr (ai + 1)
                    else if Option.isSome (#find pulledSet key) then tryAr (ai + 1)
                    else SOME (ai, mi, Vector.sub (mVec, mi))
                  end
        in tryAr 0 end

      fun resolveWorklist ([], pulledRev) = List.rev pulledRev
        | resolveWorklist (u :: rest, pulledRev) =
            if Option.isSome (#find definedSet u) then
              resolveWorklist (rest, pulledRev)
            else
              case findArchiveMember u of
                NONE => resolveWorklist (rest, pulledRev)
              | SOME (ai, mi, mem) =>
                  let
                    val () = #insert pulledSet (Int.toString ai ^ ":" ^ Int.toString mi, ())
                    val newObj = BinfmtElf.parse BinfmtLimits.defaults (#data mem)
                    val moreUndef = recordObjSyms (newObj, rest)
                  in resolveWorklist (moreUndef, newObj :: pulledRev) end

      val pulledObjs = resolveWorklist (initUndef, [])
      val allObjs = Vector.fromList (initialObjs @ pulledObjs)
      val nObjs = Vector.length allObjs

      val textBuf = ByteBuf.new 512
      val roBuf = ByteBuf.new 256
      val dataBuf = ByteBuf.new 256
      val textVaddr = IntInf.+ (baseAddr, IntInf.fromInt 4096)

      fun isTextSec nm = nm = ".text" orelse String.isPrefix ".text." nm
      fun isRodataSec nm = nm = ".rodata" orelse String.isPrefix ".rodata." nm
      fun isDataSec nm = nm = ".data" orelse String.isPrefix ".data." nm

      fun safeSecAlign (x : IntInf.int) : int = Int.min (4096, clampAlign x)

      (* Per-object vector indexed by ELF section index: SOME (kindTag, baseOffInBuf, secSize) *)
      val placeVec : (string * int * int) option vector vector =
        Vector.tabulate (nObjs, fn oi =>
          let
            val e = Vector.sub (allObjs, oi)
            val maxIdx = List.foldl (fn (s : BinfmtElf.section, m) => Int.max (m, #index s)) 0 (#sections e)
            val arr = Array.array (maxIdx + 1, NONE : (string * int * int) option)
            val () = List.app (fn s : BinfmtElf.section =>
              let
                val nm = #name s
                val al = safeSecAlign (#addrAlign s)
                val dat = #data s
                val dlen = Word8Vector.length dat
              in
                if #shType s = BinfmtElf.shtNull orelse #shType s = BinfmtElf.shtNobits then ()
                else if isTextSec nm then
                  (ByteBuf.padAlign (textBuf, al);
                   let val o1 = ByteBuf.length textBuf
                   in ByteBuf.pushBytes (textBuf, dat); Array.update (arr, #index s, SOME (".text", o1, dlen)) end)
                else if isRodataSec nm then
                  (ByteBuf.padAlign (roBuf, al);
                   let val o1 = ByteBuf.length roBuf
                   in ByteBuf.pushBytes (roBuf, dat); Array.update (arr, #index s, SOME (".rodata", o1, dlen)) end)
                else if isDataSec nm then
                  (ByteBuf.padAlign (dataBuf, al);
                   let val o1 = ByteBuf.length dataBuf
                   in ByteBuf.pushBytes (dataBuf, dat); Array.update (arr, #index s, SOME (".data", o1, dlen)) end)
                else ()
              end) (#sections e)
          in Array.vector arr end)

      fun secPlacement (oi : int, si : int) : (string * int * int) option =
        let val pv = Vector.sub (placeVec, oi)
        in if si >= 0 andalso si < Vector.length pv then Vector.sub (pv, si) else NONE end

      val textLen = ByteBuf.length textBuf
      val roLen = ByteBuf.length roBuf
      val roBaseOff = if roLen > 0 then ((4096 + textLen + 15) div 16) * 16 else 4096 + textLen
      val roVaddr = IntInf.+ (baseAddr, IntInf.fromInt roBaseOff)
      val dataLen = ByteBuf.length dataBuf
      val dataBaseOff = if dataLen > 0 then ((roBaseOff + roLen + 4095) div 4096) * 4096 else roBaseOff + roLen
      val dataVaddr = IntInf.+ (baseAddr, IntInf.fromInt dataBaseOff)

      fun vaddrOf (kindStr, off) =
        if kindStr = ".text" then IntInf.+ (textVaddr, IntInf.fromInt off)
        else if kindStr = ".rodata" then IntInf.+ (roVaddr, IntInf.fromInt off)
        else IntInf.+ (dataVaddr, IntInf.fromInt off)

      type resolved_sym = {va : IntInf.int, sec : string option, size : IntInf.int, isWeak : bool, isFunc : bool}
      val globalMap = makeStrMap 64
      val globalOrderRev = ref ([] : string list)

      fun collectGlobals oi =
        if oi >= nObjs then ()
        else
          let
            val e = Vector.sub (allObjs, oi)
            val () = List.app (fn s : BinfmtElf.symbol =>
              if #bind s = BinfmtElf.StbLocal orelse #shndx s = 0 orelse #name s = "" then ()
              else
                let
                  val resolvedOpt =
                    if #shndx s = BinfmtElf.shnAbs then
                      SOME (#value s, NONE)
                    else
                      case secPlacement (oi, #shndx s) of
                        SOME (kStr, baseOff, _) => SOME (IntInf.+ (vaddrOf (kStr, baseOff), #value s), SOME kStr)
                      | NONE => NONE
                in
                  case resolvedOpt of
                    NONE => ()
                  | SOME (va, secOpt) =>
                      let
                        val isWeak = (#bind s = BinfmtElf.StbWeak)
                        val isFunc = (#symType s = BinfmtElf.SttFunc) orelse (secOpt = SOME ".text")
                        val rec' : resolved_sym = {va = va, sec = secOpt, size = #size s, isWeak = isWeak, isFunc = isFunc}
                      in
                        case #find globalMap (#name s) of
                          NONE => (#insert globalMap (#name s, rec'); globalOrderRev := #name s :: !globalOrderRev)
                        | SOME prev =>
                            if #isWeak prev andalso not isWeak then #insert globalMap (#name s, rec')
                            else ()
                      end
                end) (#symbols e)
          in collectGlobals (oi + 1) end
      val () = collectGlobals 0

      fun lookupGlobal nm =
        case #find globalMap nm of
          SOME r => #va r
        | NONE => E.fail (E.InvalidSymbol, "LINK-UNDEF", "undefined symbol: " ^ nm)

      val textArr = Word8Array.tabulate (textLen, fn i => ByteBuf.sub (textBuf, i))
      val roArr = Word8Array.tabulate (roLen, fn i => ByteBuf.sub (roBuf, i))
      val dataArr = Word8Array.tabulate (dataLen, fn i => ByteBuf.sub (dataBuf, i))

      fun patchObj oi =
        if oi >= nObjs then ()
        else
          let
            val e = Vector.sub (allObjs, oi)
            val symVec = Vector.fromList (#symbols e)
            val nSyms = Vector.length symVec
            fun resolveRelocSym (r : BinfmtElf.relocation) : IntInf.int =
              let val si = #symIndex r
              in
                if si >= 0 andalso si < nSyms then
                  let val sym = Vector.sub (symVec, si)
                  in
                    if #bind sym = BinfmtElf.StbLocal andalso #shndx sym <> 0 then
                      if #shndx sym = BinfmtElf.shnAbs then #value sym
                      else
                        case secPlacement (oi, #shndx sym) of
                          SOME (sk, sb, _) => IntInf.+ (vaddrOf (sk, sb), #value sym)
                        | NONE => E.fail (E.InvalidSymbol, "LINK-LOCAL-SEC", "local relocation target section not placed")
                    else if #name sym <> "" then lookupGlobal (#name sym)
                    else if #symName r <> "" then lookupGlobal (#symName r)
                    else E.fail (E.InvalidSymbol, "LINK-UNDEF", "unnamed undefined relocation symbol")
                  end
                else lookupGlobal (#symName r)
              end
            val () = List.app (fn r : BinfmtElf.relocation =>
              case secPlacement (oi, #targetSectionIndex r) of
                NONE => ()
              | SOME (kStr, baseOff, secLen) =>
                  let
                    val relOff = toNonNegInt (E.InvalidRelocation, "LINK-REL-OFF", "relocation offset out of range", #offset r)
                    val () =
                      if relOff >= secLen then
                        E.fail (E.InvalidRelocation, "LINK-REL-OOB", "relocation offset exceeds section size")
                      else ()
                    val patchOff = baseOff + relOff
                    val placeAddr = vaddrOf (kStr, patchOff)
                    val symAddr = resolveRelocSym r
                    val arr = if kStr = ".text" then textArr else if kStr = ".rodata" then roArr else dataArr
                  in
                    A.applyRelocation {
                      buf = arr, offset = patchOff, kind = #kind r,
                      placeAddr = placeAddr, symAddr = symAddr, addend = #addend r, order = #endian target
                    }
                  end) (#relocations e)
          in patchObj (oi + 1) end
      val () = patchObj 0

      val entryAddr = lookupGlobal entrySymbol
      val entryOff = IntInf.- (entryAddr, textVaddr)
      val outSyms =
        List.mapPartial (fn nm =>
          case #find globalMap nm of
            NONE => NONE
          | SOME {va, sec = SOME kStr, size, isWeak, isFunc} =>
              SOME {
                name = nm,
                bind = if isWeak then BinfmtElf.StbWeak else BinfmtElf.StbGlobal,
                symType = if isFunc then BinfmtElf.SttFunc else BinfmtElf.SttObject,
                visibility = BinfmtElf.StvDefault,
                sectionName = SOME kStr, value = va, size = size
              }
          | SOME {sec = NONE, ...} => NONE) (List.rev (!globalOrderRev))
    in
      BinfmtElf.encodeExecutable {
        target = target, baseAddr = baseAddr, entryOffset = entryOff,
        code = Word8Array.vector textArr, rodata = Word8Array.vector roArr,
        data = Word8Array.vector dataArr, symbols = outSyms, extraSections = []
      }
    end
end
