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

  fun classifySecName (nm : string) : section_kind =
    if String.isPrefix ".debug" nm orelse String.isPrefix "__debug" nm then Debug
    else if nm = ".text" orelse nm = "__text" then Code
    else if nm = ".rodata" orelse nm = ".rdata" orelse nm = "__const" orelse nm = "__cstring" then ReadOnlyData
    else if nm = ".data" orelse nm = "__data" then Data
    else if nm = ".bss" orelse nm = "__bss" then Bss
    else if String.isPrefix ".note" nm orelse nm = ".eh_frame" orelse nm = "__eh_frame" then Metadata
    else OtherSection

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
                else if IntInf.mod (IntInf.div (#flags s, BinfmtElf.shfExecInstr), IntInf.fromInt 2) = IntInf.fromInt 1 then Code
                else classifySecName (#name s)
              val dat = BinfmtElfCompressed.sectionDataDecompressed lim (e, s) handle _ => #data s
            in SOME {name = #name s, kind = k, addr = #addr s, size = #size s, align = Int.max (1, IntInf.toInt (#addrAlign s)), data = dat} end) (#sections e)

      val rawSyms = if not (null (#symbols e)) then #symbols e else #dynSymbols e
      val symbols =
        List.mapPartial (fn s =>
          if #name s = "" then NONE
          else
            let
              val snOpt = if #shndx s > 0 andalso #shndx s < Vector.length secVec then SOME (#name (Vector.sub (secVec, #shndx s))) else NONE
            in SOME {
              name = #name s, sectionName = snOpt, address = #value s, size = #size s,
              isGlobal = (#bind s = BinfmtElf.StbGlobal orelse #bind s = BinfmtElf.StbWeak),
              isDefined = (#shndx s <> 0), isFunction = (#symType s = BinfmtElf.SttFunc)
            } end) rawSyms

      val rels =
        List.map (fn r =>
          let val sn = if #targetSectionIndex r > 0 andalso #targetSectionIndex r < Vector.length secVec then #name (Vector.sub (secVec, #targetSectionIndex r)) else ""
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
      entryPoint = if #entry hdr <> IntInf.fromInt 0 then SOME (#entry hdr) else NONE,
      sections = sections, symbols = symbols, relocations = rels,
      imports = BinfmtElf.neededLibs e,
      exports = List.mapPartial (fn s => if #isGlobal s andalso #isDefined s then SOME (#name s) else NONE) symbols,
      buildId = BinfmtElf.buildId e, linePrograms = lineProgs, ehFrame = eh
    } end

  fun fromPe (p : BinfmtPe.pe) : binary =
    let
      val c = #coff p
      val w = case #kind c of BinfmtPe.Pe32Plus => A.Bits64 | BinfmtPe.Pe32 => A.Bits32 | BinfmtPe.CoffObject => if #arch c = A.X86 then A.Bits32 else A.Bits64
      val target : A.target = {format = A.PeCoff, arch = #arch c, width = w, endian = Binary.LittleEndian, os = A.Windows}
      val kind =
        case #kind c of
          BinfmtPe.CoffObject => Object
        | _ => if ((#characteristics c div 0x2000) mod 2) = 1 then SharedLibrary else Executable
      val imgBase = case #optional p of SOME o1 => #imageBase o1 | NONE => IntInf.fromInt 0
      val entryOpt = case #optional p of SOME o1 => SOME (IntInf.+ (imgBase, Word32.toLargeInt (#entryPointRva o1))) | NONE => NONE
      val sections =
        List.map (fn s =>
          let val k = if Word32.andb (#characteristics s, BinfmtPe.scnMemExecute) <> 0w0 then Code else classifySecName (#name s)
          in {name = #name s, kind = k, addr = IntInf.+ (imgBase, Word32.toLargeInt (#virtualAddress s)), size = IntInf.fromInt (Int.max (#virtualSize s, #sizeOfRawData s)), align = 16, data = #data s} end) (#sections p)
      fun secNm idx = case List.find (fn s => #index s = idx) (#sections p) of SOME s => SOME (#name s) | NONE => NONE
      val symbols =
        List.map (fn s => {
          name = #name s, sectionName = if #sectionNumber s > 0 then secNm (#sectionNumber s) else NONE,
          address = Word32.toLargeInt (#value s), size = IntInf.fromInt 0,
          isGlobal = (#storageClass s = 2), isDefined = (#sectionNumber s > 0), isFunction = (#symType s = 0x20)
        }) (#symbols p)
      val rels =
        List.map (fn r => {
          sectionName = Option.getOpt (secNm (#sectionIndex r), ""),
          offset = Word32.toLargeInt (#virtualAddress r), symbolName = #symbolName r,
          kind = #kind r, addend = IntInf.fromInt 0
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
      val sections =
        List.map (fn s => {
          name = #sectName s, kind = classifySecName (#sectName s), addr = #addr s, size = #size s,
          align = Word.toInt (Word.<< (0w1, Word.fromInt (Int.min (12, #alignLog2 s)))), data = #data s
        }) (#sections m)
      fun secNm idx = case List.find (fn s => #index s = idx) (#sections m) of SOME s => SOME (#sectName s) | NONE => NONE
      val symbols =
        List.map (fn s => {
          name = #name s, sectionName = if #nSect s > 0 then secNm (#nSect s) else NONE,
          address = #value s, size = IntInf.fromInt 0,
          isGlobal = #isExternal s, isDefined = #isDefined s, isFunction = (#nSect s = 1)
        }) (#symbols m)
      val rels =
        List.concat (List.map (fn s =>
          List.map (fn r => {
            sectionName = #sectName s, offset = IntInf.fromInt (#address r),
            symbolName = #symbolName r, kind = #kind r, addend = IntInf.fromInt 0
          }) (#relocations s)) (#sections m))
      val addrSz = case #width h of A.Bits64 => 8 | A.Bits32 => 4
      val lineProgs =
        case List.find (fn s => #name s = "__debug_line") sections of
          SOME s => (BinfmtDwarf.decodeLineProgram {order = #endian h, addressSize = addrSz} (#data s) handle _ => [])
        | NONE => []
    in {
      target = target, kind = kind, entryPoint = #entryOff m, sections = sections, symbols = symbols, relocations = rels,
      imports = #dylibs m,
      exports = List.mapPartial (fn s => if #isGlobal s andalso #isDefined s then SOME (#name s) else NONE) symbols,
      buildId = #uuid m, linePrograms = lineProgs, ehFrame = NONE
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
        let val ar = BinfmtAr.parse lim v
        in {
          target = {format = A.ArArchive, arch = A.X86_64, width = A.Bits64, endian = Binary.LittleEndian, os = A.Linux},
          kind = Archive, entryPoint = NONE,
          sections = List.map (fn m => {name = #name m, kind = OtherSection, addr = IntInf.fromInt 0, size = IntInf.fromInt (Word8Vector.length (#data m)), align = 2, data = #data m}) (#members ar),
          symbols = List.map (fn s => {name = #symbolName s, sectionName = SOME (#name (List.nth (#members ar, #memberIndex s))), address = IntInf.fromInt 0, size = IntInf.fromInt 0, isGlobal = true, isDefined = true, isFunction = false}) (#symbols ar),
          relocations = [], imports = [], exports = List.map #symbolName (#symbols ar),
          buildId = NONE, linePrograms = [], ehFrame = NONE
        } end
    | SOME A.Wasm =>
        let val w = BinfmtWasm.parse lim v
        in {
          target = A.wasm32, kind = Object, entryPoint = NONE,
          sections = List.map (fn s => {name = Option.getOpt (#customName s, "sec#" ^ Int.toString (#id s)), kind = if #id s = 10 then Code else OtherSection, addr = IntInf.fromInt 0, size = IntInf.fromInt (Word8Vector.length (#data s)), align = 1, data = #data s}) (#sections w),
          symbols = List.map (fn ls => {name = #name ls, sectionName = NONE, address = IntInf.fromInt 0, size = IntInf.fromInt 0, isGlobal = true, isDefined = (((#flags ls div 16) mod 2) = 0), isFunction = (#kind ls = 0)}) (#linkingSymbols w),
          relocations = [], imports = List.map (fn i => #moduleName i ^ "." ^ #fieldName i) (#imports w),
          exports = List.map #name (#exports w), buildId = NONE, linePrograms = [], ehFrame = NONE
        } end
    | NONE => E.failAt (E.InvalidMagic, "OBJ-MAG", SOME 0, "unrecognized binary file format")

  fun parseFile lim path =
    let val ins = BinIO.openIn path
        val v = BinIO.inputAll ins handle e => (BinIO.closeIn ins; raise e)
        val () = BinIO.closeIn ins
    in parse lim v end

  fun findSection (nm, b : binary) = List.find (fn s => #name s = nm) (#sections b)
  fun findSymbol (nm, b : binary) = List.find (fn s => #name s = nm) (#symbols b)

  fun symbolAtAddress (b : binary, addr : IntInf.int) : symbol option =
    let
      fun lp ([], best) = best
        | lp (s :: ss, best) =
            if not (#isDefined s) then lp (ss, best)
            else if IntInf.<= (#address s, addr)
                    andalso (if IntInf.> (#size s, IntInf.fromInt 0) then IntInf.< (addr, IntInf.+ (#address s, #size s)) else true) then
              case best of
                NONE => lp (ss, SOME s)
              | SOME b0 => if IntInf.>= (#address s, #address b0) then lp (ss, SOME s) else lp (ss, best)
            else lp (ss, best)
    in lp (#symbols b, NONE) end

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
                | Debug => (BinfmtElf.shtProgbits, IntInf.fromInt 0)
                | Metadata => (BinfmtElf.shtProgbits, BinfmtElf.shfAlloc)
                | OtherSection => (BinfmtElf.shtProgbits, IntInf.fromInt 0)
            in {name = #name s, shType = tp, flags = fl, addrAlign = IntInf.fromInt (Int.max (1, #align s)), entSize = IntInf.fromInt 0, data = #data s} end) sections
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
              val ch =
                case #kind s of
                  Code => Word32.orb (BinfmtPe.scnCntCode, Word32.orb (BinfmtPe.scnMemExecute, BinfmtPe.scnMemRead))
                | ReadOnlyData => Word32.orb (BinfmtPe.scnCntInitializedData, BinfmtPe.scnMemRead)
                | Data => Word32.orb (BinfmtPe.scnCntInitializedData, Word32.orb (BinfmtPe.scnMemRead, BinfmtPe.scnMemWrite))
                | Bss => Word32.orb (BinfmtPe.scnCntUninitializedData, Word32.orb (BinfmtPe.scnMemRead, BinfmtPe.scnMemWrite))
                | _ => Word32.orb (BinfmtPe.scnCntInitializedData, BinfmtPe.scnMemRead)
            in {name = #name s, characteristics = ch, data = #data s} end) sections
          val coffSyms = List.map (fn s => {
            name = #name s, value = Word32.fromLargeInt (#offset s),
            sectionName = #sectionName s, isFunction = #isFunction s, isExternal = #isGlobal s
          }) symbols
          val coffRels = List.map (fn r => {
            sectionName = #sectionName r, offset = Word32.fromLargeInt (#offset r), symName = #symName r, kind = #kind r
          }) relocations
        in BinfmtPe.encodeCoff {arch = #arch target, sections = coffSecs, symbols = coffSyms, relocations = coffRels} end
    | A.MachO =>
        let
          fun machoSegSect (nm, k) =
            case k of
              Code => ("__TEXT", if nm = ".text" then "__text" else nm, 0wx80000400 : Word32.word)
            | ReadOnlyData => ("__TEXT", if nm = ".rodata" then "__const" else nm, 0w0)
            | Data => ("__DATA", if nm = ".data" then "__data" else nm, 0w0)
            | Debug => ("__DWARF", if String.isPrefix "." nm then "__" ^ String.extract (nm, 1, NONE) else nm, 0wx02000000)
            | _ => ("__TEXT", nm, 0w0)
          val mSecs = List.map (fn s =>
            let val (sg, sn, fl) = machoSegSect (#name s, #kind s)
            in {sectName = sn, segName = sg, alignLog2 = log2Floor (Int.max (1, #align s)), flags = fl, data = #data s} end) sections
          fun secIdx nm =
            let fun lp (_, []) = 0 | lp (i, s :: ss) = if #name s = nm then i else lp (i + 1, ss)
            in lp (1, sections) end
          val mSyms = List.map (fn s => {
            name = if String.isPrefix "_" (#name s) then #name s else "_" ^ #name s,
            sectionIndex = case #sectionName s of SOME sn => secIdx sn | NONE => 0,
            isExternal = #isGlobal s, value = #offset s
          }) symbols
          val mRels = List.map (fn r => {
            sectionIndex = secIdx (#sectionName r), address = IntInf.toInt (#offset r),
            symName = if String.isPrefix "_" (#symName r) then #symName r else "_" ^ #symName r,
            kind = #kind r
          }) relocations
        in BinfmtMacho.encodeObject64 {arch = #arch target, sections = mSecs, symbols = mSyms, relocations = mRels} end
    | _ => E.fail (E.UnsupportedFormat, "OBJ-BUILD", "buildObject supports ELF, PE/COFF, and Mach-O targets")

  (* ---- Mini Static Linker for ELF64 ---- *)

  fun linkElf64 {target : A.target, baseAddr : IntInf.int, entrySymbol : string, objects : Word8Vector.vector list, archives : Word8Vector.vector list} : Word8Vector.vector =
    let
      val parsedArs = List.map (BinfmtAr.parse BinfmtLimits.defaults) archives
      val initialObjs = List.map (BinfmtElf.parse BinfmtLimits.defaults) objects

      (* Pull archive members satisfying any undefined symbols iteratively *)
      fun resolveArchiveLoop (objs : BinfmtElf.elf list, pulledNames : string list) : BinfmtElf.elf list =
        let
          val defined = List.concat (List.map (fn e =>
            List.mapPartial (fn s => if #shndx s <> 0 andalso #name s <> "" then SOME (#name s) else NONE) (#symbols e)) objs)
          val undef = List.concat (List.map (fn e =>
            List.mapPartial (fn s =>
              if #shndx s = 0 andalso #name s <> "" andalso not (List.exists (fn d => d = #name s) defined) then SOME (#name s) else NONE) (#symbols e)) objs)
          fun findMember [] = NONE
            | findMember (u :: us) =
                let
                  fun tryAr [] = findMember us
                    | tryAr (ar :: ars) =
                        case BinfmtAr.findDefiningMember (u, ar) of
                          SOME m =>
                            if List.exists (fn pn => pn = #name m) pulledNames then tryAr ars
                            else SOME (#name m, BinfmtElf.parse BinfmtLimits.defaults (#data m))
                        | NONE => tryAr ars
                in tryAr parsedArs end
        in
          case findMember undef of
            NONE => objs
          | SOME (mn, newObj) => resolveArchiveLoop (objs @ [newObj], mn :: pulledNames)
        end

      val allObjs = resolveArchiveLoop (initialObjs, [])
      val textBuf = ByteBuf.new 512
      val roBuf = ByteBuf.new 256
      val dataBuf = ByteBuf.new 256
      val textVaddr = IntInf.+ (baseAddr, IntInf.fromInt 4096)

      (* Map (objIdx, secIdx) -> (kindTag, baseOffsetInBuf) *)
      val placements = ref ([] : (int * int * string * int) list)
      fun placeObj (oi, e : BinfmtElf.elf) =
        List.app (fn s =>
          if #name s = ".text" then
            (ByteBuf.padAlign (textBuf, Int.max (1, IntInf.toInt (#addrAlign s)));
             let val o1 = ByteBuf.length textBuf
             in ByteBuf.pushBytes (textBuf, #data s); placements := (oi, #index s, ".text", o1) :: !placements end)
          else if #name s = ".rodata" then
            (ByteBuf.padAlign (roBuf, Int.max (1, IntInf.toInt (#addrAlign s)));
             let val o1 = ByteBuf.length roBuf
             in ByteBuf.pushBytes (roBuf, #data s); placements := (oi, #index s, ".rodata", o1) :: !placements end)
          else if #name s = ".data" then
            (ByteBuf.padAlign (dataBuf, Int.max (1, IntInf.toInt (#addrAlign s)));
             let val o1 = ByteBuf.length dataBuf
             in ByteBuf.pushBytes (dataBuf, #data s); placements := (oi, #index s, ".data", o1) :: !placements end)
          else ()) (#sections e)
      val () = List.app placeObj (List.tabulate (length allObjs, fn i => (i, List.nth (allObjs, i))))

      val textLen = ByteBuf.length textBuf
      val roLen = ByteBuf.length roBuf
      val roBaseOff = if roLen > 0 then ((4096 + textLen + 15) div 16) * 16 else 4096 + textLen
      val roVaddr = IntInf.+ (baseAddr, IntInf.fromInt roBaseOff)
      val dataBaseOff = ((roBaseOff + roLen + 4095) div 4096) * 4096
      val dataVaddr = IntInf.+ (baseAddr, IntInf.fromInt dataBaseOff)

      fun secPlacement (oi, si) =
        List.find (fn (o1, s1, _, _) => o1 = oi andalso s1 = si) (!placements)

      fun vaddrOf (kindStr, off) =
        if kindStr = ".text" then IntInf.+ (textVaddr, IntInf.fromInt off)
        else if kindStr = ".rodata" then IntInf.+ (roVaddr, IntInf.fromInt off)
        else IntInf.+ (dataVaddr, IntInf.fromInt off)

      (* Collect global symbol addresses *)
      val symAddrs = ref ([] : (string * IntInf.int * string * IntInf.int) list)
      val () = List.app (fn (oi, e) =>
        List.app (fn s =>
          if #shndx s > 0 andalso #name s <> "" then
            case secPlacement (oi, #shndx s) of
              SOME (_, _, kStr, baseOff) =>
                let val va = IntInf.+ (vaddrOf (kStr, baseOff), #value s)
                in symAddrs := (#name s, va, kStr, #size s) :: !symAddrs end
            | NONE => ()
          else ()) (#symbols e)) (List.tabulate (length allObjs, fn i => (i, List.nth (allObjs, i))))

      fun lookupSym nm =
        case List.find (fn (k, _, _, _) => k = nm) (!symAddrs) of
          SOME (_, va, _, _) => va
        | NONE => E.fail (E.InvalidSymbol, "LINK-UNDEF", "undefined symbol: " ^ nm)

      (* Patch relocations in mutable arrays *)
      val textArr = Word8Array.tabulate (textLen, fn i => ByteBuf.sub (textBuf, i))
      val roArr = Word8Array.tabulate (roLen, fn i => ByteBuf.sub (roBuf, i))
      val dataArr = Word8Array.tabulate (ByteBuf.length dataBuf, fn i => ByteBuf.sub (dataBuf, i))

      val () = List.app (fn (oi, e) =>
        List.app (fn r =>
          case secPlacement (oi, #targetSectionIndex r) of
            NONE => ()
          | SOME (_, _, kStr, baseOff) =>
              let
                val patchOff = baseOff + IntInf.toInt (#offset r)
                val placeAddr = vaddrOf (kStr, patchOff)
                val symAddr = lookupSym (#symName r)
                val arr = if kStr = ".text" then textArr else if kStr = ".rodata" then roArr else dataArr
              in
                A.applyRelocation {
                  buf = arr, offset = patchOff, kind = #kind r,
                  placeAddr = placeAddr, symAddr = symAddr, addend = #addend r, order = #endian target
                }
              end) (#relocations e)) (List.tabulate (length allObjs, fn i => (i, List.nth (allObjs, i))))

      val entryAddr = lookupSym entrySymbol
      val entryOff = IntInf.- (entryAddr, textVaddr)
      val outSyms = List.map (fn (nm, va, kStr, sz) => {
        name = nm, bind = BinfmtElf.StbGlobal,
        symType = if kStr = ".text" then BinfmtElf.SttFunc else BinfmtElf.SttObject,
        visibility = BinfmtElf.StvDefault, sectionName = SOME kStr, value = va, size = sz
      }) (!symAddrs)
    in
      BinfmtElf.encodeExecutable {
        target = target, baseAddr = baseAddr, entryOffset = entryOff,
        code = Word8Array.vector textArr, rodata = Word8Array.vector roArr,
        data = Word8Array.vector dataArr, symbols = outSyms, extraSections = []
      }
    end
end
