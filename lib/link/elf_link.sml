(* The linker (elf_link_sig.sml), from E14's prototype, on BinfmtElf and
   BinfmtAr: inputs read, symbols resolved (objects first, archives until
   nothing more is pulled, then shared objects in order), relocations
   scanned for what they need (GOT slots, PLT stubs, copies, dynamic
   relocations, TLS), the sections laid out in four segments (R: headers
   and dynamic tables; RX: .init .plt .text .fini; R: .rodata .eh_frame; RW:
   .tdata .tbss arrays .data.rel.ro .dynamic .got .data .bss), then what
   is not loaded (the debug sections, .symtab), the relocations applied and
   the file made, its records by BinfmtElf's encoders. Offsets in the file
   are ints (it is one array); addresses, values and addends are IntInf.int.

   Implements: ELF_LINK *)
structure ElfLink :> ELF_LINK =
struct
  structure E = BinfmtElf
  structure A = BinfmtArch

  exception Error of string
  fun err s = raise Error s

  type stats = {objects : int, members : int, sharedObjects : int, relocations : int, pltEntries : int,
                gotSlots : int, copies : int, dynamicRelocations : int, outputBytes : int,
                textBytes : int, symbols : int, debugBytes : int, relocationTypes : (string * int) list}

  val lim = BinfmtLimits.defaults
  val zero = IntInf.fromInt 0
  fun I n = IntInf.fromInt n
  val width = A.Bits64
  val order = Binary.LittleEndian

  fun alignUp (n, a) = if a <= 1 then n else ((n + a - 1) div a) * a
  fun has (flags : IntInf.int, bit : int) = IntInf.mod (IntInf.div (flags, I bit), I 2) = I 1
  (* a size, an alignment or an offset of an input, which must fit an int *)
  fun toInt (what, n) =
    if IntInf.>= (n, zero) andalso IntInf.< (n, I 1073741824) then IntInf.toInt n
    else err (what ^ " out of range: " ^ IntInf.toString n)

  (* a growable vector *)
  fun dyn () = (ref (Array.fromList []), ref 0)
  fun dynPush ((arr, n), x) =
    (if !n >= Array.length (!arr) then
       let val a = Array.array (Int.max (8, 2 * !n), x)
       in Array.copy {src = !arr, dst = a, di = 0}; arr := a end
     else ();
     Array.update (!arr, !n, x); n := !n + 1; !n - 1)
  fun dynSub ((arr, _), i) = Array.sub (!arr, i)
  fun dynLen (_, n) = !n

  (* ---- numbers into bytes, little-endian ---- *)
  fun putInt (a, off, n : int, count) =
    let fun go (i, n) = if i < count then (Word8Array.update (a, off + i, Word8.fromInt n); go (i + 1, n div 256))
                        else ()
    in go (0, n) end
  fun put (a, off, n : IntInf.int, count) =
    if IntInf.>= (n, I ~1073741824) andalso IntInf.< (n, I 1073741824) then putInt (a, off, IntInf.toInt n, count)
    else
      let
        fun go (i, n) =
          if i < count then
            (Word8Array.update (a, off + i, Word8.fromInt (IntInf.toInt (IntInf.mod (n, I 256))));
             go (i + 1, IntInf.div (n, I 256)))
          else ()
      in go (0, n) end
  fun putVec (a, off, v) = Word8Array.copyVec {src = v, dst = a, di = off}

  type rel = {si : int, offset : int, typ : int, sym : int, addend : IntInf.int}
  type obj = {name : string, secs : E.section vector, syms : E.symbol vector, rels : E.relocation list}
  type dso = {path : string, soname : string, syms : E.symbol vector, versym : int vector, vernames : string vector,
              byName : int list StringTable.table, used : bool ref}

  datatype gsym = GObj of int * int | GUndef of bool | GShared of int * int | GLinker

  (* the symbols the linker defines when they are asked for *)
  val linkerSyms = ["_GLOBAL_OFFSET_TABLE_", "__dso_handle", "_DYNAMIC", "__ehdr_start", "__executable_start",
                    "_end", "_edata", "__bss_start", "__init_array_start", "__init_array_end", "__fini_array_start",
                    "__fini_array_end", "__preinit_array_start", "__preinit_array_end", "data_start", "__data_start"]

  (* the output sections in their order, with their segment (0 R, 1 RX, 2 R, 3 RW) *)
  val layout =
    [(".interp", 0), (".hash", 0), (".dynsym", 0), (".dynstr", 0), (".gnu.version", 0), (".gnu.version_r", 0),
     (".rela.dyn", 0),
     (".init", 1), (".plt", 1), (".text", 1), (".fini", 1),
     (".rodata", 2), (".eh_frame", 2),
     (".tdata", 3), (".tbss", 3), (".preinit_array", 3), (".init_array", 3), (".fini_array", 3),
     (".data.rel.ro", 3), (".dynamic", 3), (".got", 3), (".data", 3), (".bss", 3)]

  val shfWrite = 0x1 val shfAlloc = 0x2 val shfExec = 0x4 val shfCompressed = 0x800

  fun outName (name, flags, shType) =
    if not (has (flags, shfAlloc)) then NONE
    else if String.isPrefix ".note" name then NONE
    else if name = ".init" orelse name = ".fini" then SOME name
    else if String.isPrefix ".text" name then SOME ".text"
    else if String.isPrefix ".rodata" name then SOME ".rodata"
    else if name = ".eh_frame" then SOME ".eh_frame"
    else if String.isPrefix ".tdata" name then SOME ".tdata"
    else if String.isPrefix ".tbss" name then SOME ".tbss"
    else if String.isPrefix ".preinit_array" name then SOME ".preinit_array"
    else if String.isPrefix ".init_array" name then SOME ".init_array"
    else if String.isPrefix ".fini_array" name then SOME ".fini_array"
    else if String.isPrefix ".data.rel.ro" name then SOME ".data.rel.ro"
    else if String.isPrefix ".data" name then SOME ".data"
    else if String.isPrefix ".bss" name then SOME ".bss"
    else if shType = E.shtNobits then SOME ".bss"
    else if has (flags, shfExec) then SOME ".text"
    else if has (flags, shfWrite) then SOME ".data"
    else SOME ".rodata"

  (* x86-64 relocation types *)
  val R_64 = 1 val R_PC32 = 2 val R_PLT32 = 4 val R_COPY = 5 val R_GLOB_DAT = 6 val R_GOTPCREL = 9
  val R_32 = 10 val R_32S = 11 val R_GOTTPOFF = 22 val R_TPOFF32 = 23 val R_PC64 = 24
  val R_GOTPCRELX = 41 val R_REX_GOTPCRELX = 42
  val R_DTPOFF64 = 17 val R_DTPOFF32 = 21   (* in debug sections, a thread-local variable's *)
  fun isGot t = t = R_GOTPCREL orelse t = R_GOTPCRELX orelse t = R_REX_GOTPCRELX orelse t = R_GOTTPOFF
  fun relocName t = E.relocTypeName (A.X86_64, t)

  (* a version index with the hidden bit *)
  val hidden = 32768

  fun link {inputs, libDirs, interp, entry, debug, read, exists} : Word8Vector.vector * stats =
    let
      fun readIn p = read p handle IO.Io _ => err ("cannot read " ^ p)
      fun parseElf (name, v) = E.parse lim v handle BinfmtError.Error d => err (name ^ ": " ^ BinfmtError.toString d)

      (* ------------------------------------------------------------ inputs *)
      val objs = dyn ()
      val dsos = dyn ()
      val archives : (string * BinfmtAr.member vector * (string * int) list * bool array) list ref = ref []
      val gt : gsym StringTable.table = StringTable.new 8192
      val names = dyn ()
      val nmembers = ref 0
      fun obj i : obj = dynSub (objs, i)
      fun symOf (i, j) = Vector.sub (#syms (obj i), j)
      fun setG (name, g) =
        (case StringTable.find (gt, name) of NONE => ignore (dynPush (names, name)) | SOME _ => ();
         StringTable.insert (gt, name, g))

      fun addObject (name, elf : E.elf) =
        let
          val secs = Vector.fromList (#sections elf)
          val () = Vector.appi (fn (i, s : E.section) =>
                                  if #index s = i then () else err (name ^ ": sections out of order")) secs
          (* crtn.o has no symbol table *)
          val syms = Vector.fromList (#symbols elf)
          val oi = dynPush (objs, {name = name, secs = secs, syms = syms, rels = #relocations elf})
        in
          Vector.appi
            (fn (j, s : E.symbol) =>
               if j = 0 orelse #bind s = E.StbLocal then ()
               else
                 let val nm = #name s val weak = #bind s = E.StbWeak
                 in
                   if #shndx s = E.shnUndef then
                     (case StringTable.find (gt, nm) of
                        NONE => setG (nm, GUndef weak)
                      | SOME (GUndef w) => if w andalso not weak then setG (nm, GUndef false) else ()
                      | _ => ())
                   else if #shndx s = E.shnCommon then err (name ^ ": COMMON symbol " ^ nm)
                   else
                     (case StringTable.find (gt, nm) of
                        NONE => setG (nm, GObj (oi, j))
                      | SOME (GUndef _) => setG (nm, GObj (oi, j))
                      | SOME (GShared _) => setG (nm, GObj (oi, j))
                      | SOME (GObj (oi', j')) =>
                          if weak then ()
                          else if #bind (symOf (oi', j')) = E.StbWeak then setG (nm, GObj (oi, j))
                          else err ("symbol " ^ nm ^ " defined in " ^ #name (obj oi') ^ " and " ^ name)
                      | SOME GLinker => ())
                 end)
            syms
        end

      fun loadDso (path, elf : E.elf) =
        let
          val syms = Vector.fromList (#dynSymbols elf)
          val () = if Vector.length syms = 0 then err (path ^ ": no .dynsym") else ()
          val versym = E.symbolVersions elf
          val defs = E.versionDefinitions elf
          val maxNdx = List.foldl (fn ({index, ...}, m) => Int.max (index, m)) 1 defs
          val vernames = Vector.tabulate (maxNdx + 1, fn i =>
                           case List.find (fn {index, ...} => index = i) defs of SOME {name, ...} => name | NONE => "")
          val soname = case E.soname elf of SOME s => s | NONE => OS.Path.file path
          val byName : int list StringTable.table = StringTable.new 4096
          val () = Vector.appi (fn (i, s : E.symbol) =>
                                  if i = 0 orelse #shndx s = E.shnUndef orelse #bind s = E.StbLocal then ()
                                  else StringTable.insert (byName, #name s,
                                                           i :: (case StringTable.find (byName, #name s) of
                                                                   SOME l => l | NONE => []))) syms
        in
          ignore (dynPush (dsos, {path = path, soname = soname, syms = syms, versym = versym, vernames = vernames,
                                  byName = byName, used = ref false}))
        end

      (* a GNU ld script: the paths of GROUP ( ... AS_NEEDED ( ... ) ) and INPUT ( ... ) *)
      fun script text =
        let
          val toks = String.tokens (fn c => Char.isSpace c orelse c = #"(" orelse c = #")") text
          fun strip ts = case ts of
                           [] => []
                         | t :: r => if String.isPrefix "/*" t then skip r else t :: strip r
          and skip ts = case ts of [] => [] | t :: r => if String.isSuffix "*/" t then strip r else skip r
        in
          List.filter (fn t => String.isPrefix "/" t) (strip toks)
        end

      fun addInput path =
        if String.isPrefix "-l" path then
          let
            val nm = String.extract (path, 2, NONE)
            val cands = List.concat (List.map (fn d => [d ^ "/lib" ^ nm ^ ".so", d ^ "/lib" ^ nm ^ ".a"]) libDirs)
          in
            case List.find exists cands of
              SOME p => addInput p
            | NONE => err ("cannot find -l" ^ nm)
          end
        else
          let val v = readIn path
          in
            if BinfmtAr.isArchive v then
              let
                val a = BinfmtAr.parse lim v
                        handle BinfmtError.Error d => err (path ^ ": " ^ BinfmtError.toString d)
                val members = Vector.fromList (#members a)
              in
                archives := !archives @ [(path, members,
                                          List.map (fn {symbolName, memberIndex} => (symbolName, memberIndex))
                                                   (#symbols a),
                                          Array.array (Vector.length members, false))]
              end
            else if E.isElf v then
              let val elf = parseElf (path, v)
              in
                case #elfType (#header elf) of
                  E.EtRel => addObject (path, elf)
                | E.EtDyn => loadDso (path, elf)
                | _ => err (path ^ ": not an object or a shared object")
              end
            else List.app addInput (script (Byte.bytesToString v))
          end

      val () = List.app addInput inputs

      (* archives: pull a member for each strong undefined symbol it defines, until none is pulled *)
      fun pull () =
        List.foldl
          (fn ((path, members, index, loaded), changed) =>
             List.foldl
               (fn ((nm, mi), changed) =>
                  case StringTable.find (gt, nm) of
                    SOME (GUndef false) =>
                      if mi < 0 orelse mi >= Vector.length members then err (path ^ ": bad index")
                      else if Array.sub (loaded, mi) then changed
                      else
                        let val m = Vector.sub (members, mi)
                            val name = path ^ "(" ^ #name m ^ ")"
                        in
                          Array.update (loaded, mi, true); nmembers := !nmembers + 1;
                          addObject (name, parseElf (name, #data m)); true
                        end
                  | _ => changed)
               changed index)
          false (!archives)
      fun pullAll () = if pull () then pullAll () else ()
      val () = pullAll ()

      (* the linker's own symbols, then shared objects *)
      fun splitVersion nm =
        case String.fields (fn c => c = #"@") nm of
          [b] => (b, NONE)
        | [b, v] => (b, SOME v)
        | [b, "", v] => (b, SOME v)
        | _ => (nm, NONE)
      fun dsoFind (d : dso, base, ver) =
        case StringTable.find (#byName d, base) of
          NONE => NONE
        | SOME ixs =>
            List.find (fn i =>
                         let val vs = if i < Vector.length (#versym d) then Vector.sub (#versym d, i) else 1
                             val idx = vs mod hidden
                         in case ver of
                              NONE => vs < hidden
                            | SOME v => idx < Vector.length (#vernames d) andalso Vector.sub (#vernames d, idx) = v
                         end) (List.rev ixs)
      val () =
        List.app
          (fn nm =>
             case StringTable.find (gt, nm) of
               SOME (GUndef weak) =>
                 if List.exists (fn l => l = nm) linkerSyms then setG (nm, GLinker)
                 else
                   let
                     val (base, ver) = splitVersion nm
                     fun go i = if i >= dynLen dsos then NONE
                                else case dsoFind (dynSub (dsos, i), base, ver) of
                                       SOME k => SOME (i, k)
                                     | NONE => go (i + 1)
                   in
                     case go 0 of
                       SOME (i, k) => setG (nm, GShared (i, k))
                     | NONE => if weak then () else err ("undefined symbol " ^ nm)
                   end
             | _ => ())
          (List.tabulate (dynLen names, fn i => dynSub (names, i)))

      val nobjs = dynLen objs

      (* -------------------------------------------------- output sections *)
      val outs = Vector.fromList (List.map #1 layout)
      val segs = Vector.fromList (List.map #2 layout)
      val nout = Vector.length outs
      fun outIndex nm = case Vector.findi (fn (_, n) => n = nm) outs of SOME (i, _) => i | NONE => err nm
      fun segOf i = Vector.sub (segs, i)
      val osize = Array.array (nout, 0)
      val oalign = Array.array (nout, 1)
      val ooff = Array.array (nout, 0)       (* the offset in the file and from the base address *)
      val parts : (int * int * int) list array = Array.array (nout, [])   (* obj, section, offset, newest first *)
      (* What of an input's .eh_frame is joined with the others': its
         records but the zeros that end it (crt1.o's), which would end the
         whole for a reader; and, where the next input's would leave a gap
         after them, which reads as such an end, the last record made longer
         by it (zeros there are DW_CFA_nop), as GNU ld makes it. The bytes
         kept with the longer record's, and the place of its length. *)
      fun ehFrame (s : E.section) =
        let
          val v = #data s
          val n = Word8Vector.length v
          fun word at = toInt ("a record of .eh_frame", Word32.toLargeInt (Binary.getU32LE (v, at)))
          fun go (at, last) = if at + 4 > n orelse word at = 0 then (at, last)
                              else let val next = at + 4 + word at
                                   in if next > n then err "a record of .eh_frame is cut short" else go (next, at) end
          val (stop, last) = go (0, 0)
          val whole = alignUp (stop, 8)
        in {kept = stop, size = whole, last = if whole > stop then SOME (last, word last + whole - stop) else NONE} end
      (* each input section's place: output section and offset *)
      val places =
        Vector.tabulate (nobjs, fn oi =>
          Vector.map
            (fn s as {name, shType, flags, size, addrAlign, index, ...} : E.section =>
               case outName (name, flags, shType) of
                 NONE => NONE
               | SOME on =>
                   let
                     val k = outIndex on
                     val al = Int.max (toInt ("an alignment", addrAlign), 1)
                     val off = alignUp (Array.sub (osize, k), al)
                     val size = if on = ".eh_frame" then #size (ehFrame s) else toInt ("a section size", size)
                   in
                     Array.update (osize, k, off + size);
                     Array.update (oalign, k, Int.max (Array.sub (oalign, k), al));
                     Array.update (parts, k, (oi, index, off) :: Array.sub (parts, k));
                     SOME (k, off)
                   end)
            (#secs (obj oi)))
      fun placeOf (oi, si) =
        if si <= 0 orelse si >= 0xff00 orelse si >= Vector.length (Vector.sub (places, oi)) then NONE
        else Vector.sub (Vector.sub (places, oi), si)

      (* the debug sections, which are not loaded: each of the output's, by
         its name, is the inputs' of that name in order, its addresses from
         0; each input section's place in them, as places. An object that
         has them compressed goes without: joined, they would be read as one. *)
      val debugNames = dyn ()
      val debugSize = Array.array (64, 0)
      val debugAlign = Array.array (64, 1)
      val debugParts : (int * int * int) list array = Array.array (64, [])
      fun debugIndex nm =
        case List.find (fn k => dynSub (debugNames, k) = nm) (List.tabulate (dynLen debugNames, fn k => k)) of
          SOME k => k
        | NONE => if dynLen debugNames < Array.length debugSize then dynPush (debugNames, nm)
                  else err "more kinds of debug section than an executable has room for"
      fun isDebug (s : E.section) = String.isPrefix ".debug_" (#name s) andalso not (has (#flags s, shfAlloc))
      val debugPlaces =
        Vector.tabulate (nobjs, fn oi =>
          let val secs = #secs (obj oi)
          in
            if not debug orelse Vector.exists (fn s => isDebug s andalso has (#flags s, shfCompressed)) secs then Vector.fromList []
            else
              Vector.map (fn s as {name, size, addrAlign, index, ...} : E.section =>
                            if not (isDebug s) then NONE
                            else
                              let
                                val k = debugIndex name
                                val al = Int.max (toInt ("an alignment", addrAlign), 1)
                                val off = alignUp (Array.sub (debugSize, k), al)
                              in
                                Array.update (debugSize, k, off + toInt ("a section size", size));
                                Array.update (debugAlign, k, Int.max (Array.sub (debugAlign, k), al));
                                Array.update (debugParts, k, (oi, index, off) :: Array.sub (debugParts, k));
                                SOME (k, off)
                              end) secs
          end)
      val ndebug = dynLen debugNames
      fun debugPlaceOf (oi, si) =
        let val ps = Vector.sub (debugPlaces, oi)
        in if si <= 0 orelse si >= Vector.length ps then NONE else Vector.sub (ps, si) end

      (* .eh_frame ends with a zero terminator; __dso_handle is a word of .data *)
      val ehIx = outIndex ".eh_frame"
      val () = if Array.sub (osize, ehIx) > 0 then Array.update (osize, ehIx, Array.sub (osize, ehIx) + 4) else ()
      val dataIx = outIndex ".data"
      val dsoHandleOff = alignUp (Array.sub (osize, dataIx), 8)
      val () = (Array.update (osize, dataIx, dsoHandleOff + 8);
                Array.update (oalign, dataIx, Int.max (8, Array.sub (oalign, dataIx))))

      (* each object's relocations of the sections it keeps *)
      val relas : rel vector vector =
        Vector.tabulate (nobjs, fn oi =>
          Vector.fromList
            (List.mapPartial
               (fn {targetSectionIndex = si, offset, symIndex, rawType, addend, ...} : E.relocation =>
                  case placeOf (oi, si) of
                    NONE => NONE
                  | SOME _ => SOME {si = si, offset = toInt ("a relocation's offset", offset), typ = rawType,
                                    sym = symIndex, addend = addend})
               (#rels (obj oi))))
      fun appRelas f = Vector.appi (fn (oi, rv) => Vector.app (fn r => f (oi, r)) rv) relas
      (* and of its debug sections *)
      fun appDebugRelas f =
        if ndebug = 0 then ()
        else
          Vector.appi (fn (oi, _) =>
            List.app (fn {targetSectionIndex = si, offset, symIndex, rawType, addend, ...} : E.relocation =>
                        case debugPlaceOf (oi, si) of
                          NONE => ()
                        | SOME place => f (oi, place, {si = si, offset = toInt ("a relocation's offset", offset), typ = rawType,
                                                       sym = symIndex, addend = addend} : rel)) (#rels (obj oi))) debugPlaces

      (* ---------------------------------------- what the relocations need *)
      datatype tgt = TDef of int * int | TShared of int * int * string | TZero | TLink of string
      fun targetOf (oi, j) =
        let val s = symOf (oi, j)
        in
          if #bind s = E.StbLocal then TDef (oi, j)
          else
            case StringTable.find (gt, #name s) of
              SOME (GObj (o', j')) => TDef (o', j')
            | SOME (GShared (d, k)) => TShared (d, k, #name s)
            | SOME (GUndef _) => TZero
            | SOME GLinker => TLink (#name s)
            | NONE => err ("lost symbol " ^ #name s)
        end
      fun keyOf (oi, j, t) =
        case t of
          TDef (o', j') => "d" ^ Int.toString o' ^ ":" ^ Int.toString j'
        | TShared (_, _, nm) => "s" ^ nm
        | TZero => "z" ^ #name (symOf (oi, j))
        | TLink nm => "l" ^ nm

      val gotIx : int StringTable.table = StringTable.new 1024
      val gotSlots = dyn ()            (* (key, target) *)
      val pltIx : int StringTable.table = StringTable.new 1024
      val pltEntries = dyn ()          (* the GOT slot of each *)
      (* dynamic symbols: (name, dso, index in dso, offset in the copy area or ~1) *)
      val dynIx : int StringTable.table = StringTable.new 1024
      val dynSyms = dyn ()
      val copyAt : int StringTable.table = StringTable.new 64     (* dso:value -> offset in the copy area *)
      val copies = dyn ()              (* (dynsym index, offset, size) *)
      val copyArea = ref 0
      val typeCounts : (string * int) list ref = ref []
      val nrel = ref 0
      fun count t =
        let val nm = relocName t
        in typeCounts := (case List.partition (fn (k, _) => k = nm) (!typeCounts) of
                            ([(_, c)], rest) => (nm, c + 1) :: rest
                          | (_, rest) => (nm, 1) :: rest)
        end

      fun dynSym (nm, d, k) =
        case StringTable.find (dynIx, nm) of
          SOME i => i
        | NONE =>
            let val base = #name (Vector.sub (#syms (dynSub (dsos, d)), k))
                val i = dynPush (dynSyms, (base, d, k, ref ~1)) + 1
            in StringTable.insert (dynIx, nm, i); #used (dynSub (dsos, d)) := true; i end
      fun got (key, t) =
        case StringTable.find (gotIx, key) of
          SOME i => i
        | NONE =>
            let val i = dynPush (gotSlots, (key, t))
            in StringTable.insert (gotIx, key, i);
               (case t of TShared (d, k, nm) => ignore (dynSym (nm, d, k)) | _ => ());
               i
            end
      fun plt (key, t) =
        case StringTable.find (pltIx, key) of
          SOME i => i
        | NONE => let val g = got (key, t) val i = dynPush (pltEntries, g) in StringTable.insert (pltIx, key, i); i end
      fun copyKey (d, s : E.symbol) = Int.toString d ^ ":" ^ IntInf.toString (#value s)
      fun copy (d, k, nm) =
        let
          val dd : dso = dynSub (dsos, d)
          val s = Vector.sub (#syms dd, k)
          val key = copyKey (d, s)
        in
          case StringTable.find (copyAt, key) of
            SOME _ => ignore (dynSym (nm, d, k))
          | NONE =>
              let
                val size = toInt ("a copied symbol's size", #size s)
                val al = if size >= 16 then 16 else 8
                val off = alignUp (!copyArea, al)
                val () = copyArea := off + size
                val () = StringTable.insert (copyAt, key, off)
                val i = dynSym (nm, d, k)
                (* the aliases (other names at the address) are exported with it *)
                val () = Vector.appi (fn (k', s' : E.symbol) =>
                                        if k' <> k andalso #value s' = #value s andalso #shndx s' = #shndx s
                                           andalso #shndx s' <> E.shnUndef
                                           andalso k' < Vector.length (#versym dd)
                                           andalso Vector.sub (#versym dd, k') < hidden
                                           andalso #bind s' <> E.StbLocal
                                        then #4 (dynSub (dynSyms, dynSym (#name s', d, k') - 1)) := off
                                        else ()) (#syms dd)
              in
                #4 (dynSub (dynSyms, i - 1)) := off;
                ignore (dynPush (copies, (i, off, size)))
              end
        end

      val hasTls = Array.sub (osize, outIndex ".tdata") + Array.sub (osize, outIndex ".tbss") > 0

      val () =
        appRelas
          (fn (oi, {typ, sym = j, ...} : rel) =>
             let val t = targetOf (oi, j)
             in
               count typ; nrel := !nrel + 1;
               if isGot typ then ignore (got (keyOf (oi, j, t), t))
               else if typ = R_PLT32 then
                 (case t of TShared _ => ignore (plt (keyOf (oi, j, t), t)) | _ => ())
               else if typ = R_PC32 orelse typ = R_32 orelse typ = R_32S orelse typ = R_PC64 then
                 (case t of
                    TShared (d, k, nm) =>
                      let val s = Vector.sub (#syms (dynSub (dsos, d)), k)
                      in if #symType s = E.SttFunc then ignore (plt (keyOf (oi, j, t), t)) else copy (d, k, nm)
                      end
                  | _ => ())
               else if typ = R_64 then
                 (case t of TShared (d, k, nm) => ignore (dynSym (nm, d, k)) | _ => ())
               else if typ = R_TPOFF32 then (if hasTls then () else err "TPOFF32 without TLS")
               else err (#name (obj oi) ^ ": relocation " ^ relocName typ ^ " is not supported")
             end)

      (* ---------------------------------------- the dynamic tables' sizes *)
      val usedDsos = List.filter (fn i => !(#used (dynSub (dsos, i)))) (List.tabulate (dynLen dsos, fn i => i))
      val ndyn = dynLen dynSyms + 1
      (* versions needed: (dso, name) -> index from 2 *)
      val verIx : int StringTable.table = StringTable.new 64
      val verList = dyn ()   (* (dso, name) *)
      fun versionOf (d, k) =
        let val dd : dso = dynSub (dsos, d)
            val idx = (if k < Vector.length (#versym dd) then Vector.sub (#versym dd, k) else 1) mod hidden
        in
          if idx <= 1 orelse idx >= Vector.length (#vernames dd) then 1
          else
            let val nm = Vector.sub (#vernames dd, idx)
                val key = Int.toString d ^ ":" ^ nm
            in case StringTable.find (verIx, key) of
                 SOME i => i
               | NONE => let val i = dynPush (verList, (d, nm)) + 2 in StringTable.insert (verIx, key, i); i end
            end
        end
      val versyms = Vector.tabulate (ndyn, fn i => if i = 0 then 0
                                                   else let val (_, d, k, _) = dynSub (dynSyms, i - 1)
                                                        in versionOf (d, k) end)
      (* .dynstr *)
      val dynstr = ByteBuf.new 4096
      val () = ByteBuf.pushByte (dynstr, 0w0)
      val strIx : int StringTable.table = StringTable.new 1024
      fun dstr s =
        case StringTable.find (strIx, s) of
          SOME i => i
        | NONE => let val i = ByteBuf.length dynstr
                  in ByteBuf.pushString (dynstr, s); ByteBuf.pushByte (dynstr, 0w0); StringTable.insert (strIx, s, i); i end
      val dynNames = Vector.tabulate (ndyn, fn i => if i = 0 then 0 else dstr (#1 (dynSub (dynSyms, i - 1))))
      val neededStr = List.map (fn d => dstr (#soname (dynSub (dsos, d)))) usedDsos
      val verAll = List.tabulate (dynLen verList, fn i => i)
      val verDsos = List.filter (fn d => List.exists (fn i => #1 (dynSub (verList, i)) = d) verAll) usedDsos
      val verNameStr = Vector.tabulate (dynLen verList, fn i => dstr (#2 (dynSub (verList, i))))
      val verNeeds =
        List.map (fn d =>
                    {fileOff = dstr (#soname (dynSub (dsos, d))),
                     versions = List.mapPartial
                                  (fn i => let val (d', nm) = dynSub (verList, i)
                                           in if d' = d then SOME {index = i + 2, flags = 0,
                                                                   nameOff = Vector.sub (verNameStr, i),
                                                                   hash = E.elfHash nm}
                                              else NONE
                                           end) verAll}) verDsos
      val nbucket = Int.max (1, ndyn div 2 + 1)
      val ngot = dynLen gotSlots
      val nplt = dynLen pltEntries
      val ncopy = dynLen copies
      val nglob = List.length (List.filter (fn i => case #2 (dynSub (gotSlots, i)) of TShared _ => true | _ => false)
                                           (List.tabulate (ngot, fn i => i)))
      val nabs = ref 0
      val () = appRelas (fn (oi, {typ, sym = j, ...} : rel) =>
                 if typ = R_64 then (case targetOf (oi, j) of TShared _ => nabs := !nabs + 1 | _ => ()) else ())
      val nrela = nglob + ncopy + !nabs
      val hasInit = case StringTable.find (gt, "_init") of SOME (GObj _) => true | _ => false
      val hasFini = case StringTable.find (gt, "_fini") of SOME (GObj _) => true | _ => false
      fun sz nm = Array.sub (osize, outIndex nm)
      val ndynamic = List.length usedDsos + 10 + 3 (* version *) + (if hasInit then 1 else 0) + (if hasFini then 1 else 0)
                     + (if sz ".init_array" > 0 then 2 else 0) + (if sz ".fini_array" > 0 then 2 else 0)
                     + (if sz ".preinit_array" > 0 then 2 else 0) + 1
      fun setSize (nm, n, al) = (Array.update (osize, outIndex nm, n); Array.update (oalign, outIndex nm, al))
      val () = setSize (".interp", String.size interp + 1, 1)
      val () = setSize (".hash", 4 * (2 + nbucket + ndyn), 8)
      val () = setSize (".dynsym", 24 * ndyn, 8)
      val () = setSize (".dynstr", ByteBuf.length dynstr, 1)
      val () = setSize (".gnu.version", 2 * ndyn, 2)
      val () = setSize (".gnu.version_r", 16 * List.length verDsos + 16 * dynLen verList, 8)
      val () = setSize (".rela.dyn", 24 * nrela, 8)
      val () = setSize (".plt", 8 * nplt, 16)
      val () = setSize (".got", 8 * ngot, 8)
      val () = setSize (".dynamic", 16 * ndynamic, 8)
      val bssIx = outIndex ".bss"
      val copyBase = alignUp (Array.sub (osize, bssIx), 16)
      val () = if ncopy > 0 then (Array.update (osize, bssIx, copyBase + !copyArea);
                                  Array.update (oalign, bssIx, Int.max (16, Array.sub (oalign, bssIx)))) else ()

      (* ----------------------------------------------------------- layout *)
      val present = Vector.tabulate (nout, fn i => Array.sub (osize, i) > 0
                                                  orelse Vector.sub (outs, i) = ".dynamic"
                                                  orelse Vector.sub (outs, i) = ".dynsym")
      val nph = 8 + (if hasTls then 1 else 0)
      val base = 0x400000
      val baseI = I base
      val page = 0x1000
      val headerEnd = 64 + 56 * nph
      val segStart = Array.array (4, 0)
      val segEnd = Array.array (4, 0)      (* file end *)
      val segMemEnd = Array.array (4, 0)
      val off = ref headerEnd
      val tlsStart = ref 0
      val tlsFileEnd = ref 0
      val tlsMemEnd = ref 0
      val tlsAlign = ref 1
      val () =
        List.app
          (fn seg =>
             let
               val () = if seg > 0 then off := alignUp (!off, page) else ()
               val () = Array.update (segStart, seg, if seg = 0 then 0 else !off)
               val memOff = ref (!off)
               val () =
                 Vector.appi
                   (fn (i, nm) =>
                      if segOf i <> seg orelse not (Vector.sub (present, i)) then ()
                      else
                        let val a = alignUp (!memOff, Array.sub (oalign, i))
                        in
                          Array.update (ooff, i, a);
                          if nm = ".tbss" then
                            (tlsMemEnd := a + Array.sub (osize, i);
                             tlsAlign := Int.max (!tlsAlign, Array.sub (oalign, i));
                             if Array.sub (osize, outIndex ".tdata") = 0 then (tlsStart := a; tlsFileEnd := a) else ())
                          else if nm = ".bss" then memOff := a + Array.sub (osize, i)
                          else
                            (if nm = ".tdata" then (tlsStart := a; tlsFileEnd := a + Array.sub (osize, i);
                                                    tlsMemEnd := a + Array.sub (osize, i);
                                                    tlsAlign := Int.max (!tlsAlign, Array.sub (oalign, i))) else ();
                             memOff := a + Array.sub (osize, i);
                             off := !memOff)
                        end)
                   outs
             in
               Array.update (segEnd, seg, !off);
               Array.update (segMemEnd, seg, !memOff)
             end)
          [0, 1, 2, 3]
      val fileEnd = !off
      fun out nm = Array.sub (ooff, outIndex nm)
      fun addrAt o' = IntInf.+ (baseI, I o')
      fun addrOfOut nm = addrAt (out nm)
      val tlsSize = alignUp (!tlsMemEnd - !tlsStart, !tlsAlign)
      (* the section header index of each output section: the present ones from 1 *)
      val shIndex = Vector.tabulate (nout, fn i =>
                      1 + List.length (List.filter (fn k => Vector.sub (present, k)) (List.tabulate (i, fn k => k))))

      (* -------------------------------------------------- symbol values *)
      fun secAddr (oi, si) =
        case placeOf (oi, si) of
          SOME (k, o') => addrAt (Array.sub (ooff, k) + o')
        | NONE => err (#name (obj oi) ^ ": a symbol in a dropped section " ^ Int.toString si)
      fun defValue (oi, j) =
        let val s = symOf (oi, j)
        in
          if #shndx s = E.shnAbs then #value s
          else if #symType s = E.SttSection then secAddr (oi, #shndx s)
          else IntInf.+ (secAddr (oi, #shndx s), #value s)
        end
      val gotAddr = addrOfOut ".got"
      val pltAddr = addrOfOut ".plt"
      fun linkValue nm =
        case nm of
          "_GLOBAL_OFFSET_TABLE_" => gotAddr
        | "__dso_handle" => addrAt (out ".data" + dsoHandleOff)
        | "_DYNAMIC" => addrOfOut ".dynamic"
        | "__ehdr_start" => baseI
        | "__executable_start" => baseI
        | "_end" => addrAt (Array.sub (segMemEnd, 3))
        | "_edata" => addrAt (Array.sub (segEnd, 3))
        | "__bss_start" => addrAt (Array.sub (segEnd, 3))
        | "__init_array_start" => addrOfOut ".init_array"
        | "__init_array_end" => addrAt (out ".init_array" + sz ".init_array")
        | "__fini_array_start" => addrOfOut ".fini_array"
        | "__fini_array_end" => addrAt (out ".fini_array" + sz ".fini_array")
        | "__preinit_array_start" => addrOfOut ".preinit_array"
        | "__preinit_array_end" => addrAt (out ".preinit_array" + sz ".preinit_array")
        | _ => addrOfOut ".data"
      fun copyAddr (d, k) =
        let val s = Vector.sub (#syms (dynSub (dsos, d)), k)
        in case StringTable.find (copyAt, copyKey (d, s)) of
             SOME o' => SOME (addrAt (out ".bss" + copyBase + o'))
           | NONE => NONE
        end
      fun valueOf (oi, j, t) =
        case t of
          TDef (o', j') => defValue (o', j')
        | TZero => zero
        | TLink nm => linkValue nm
        | TShared (d, k, _) =>
            (case copyAddr (d, k) of
               SOME a => a
             | NONE => (case StringTable.find (pltIx, keyOf (oi, j, t)) of
                          SOME p => IntInf.+ (pltAddr, I (8 * p))
                        | NONE => zero))

      (* ------------------------------------- section headers' names *)
      val shstr = ByteBuf.new 512
      val () = ByteBuf.pushByte (shstr, 0w0)
      fun shname s = let val i = ByteBuf.length shstr in ByteBuf.pushString (shstr, s); ByteBuf.pushByte (shstr, 0w0); i end
      val presentIx = List.filter (fn k => Vector.sub (present, k)) (List.tabulate (nout, fn k => k))
      val nsh = 4 + List.length presentIx + ndebug   (* the null one, and .symtab, .strtab and .shstrtab *)
      val shNames = List.map (fn k => shname (Vector.sub (outs, k))) presentIx
      val debugIx = List.tabulate (ndebug, fn k => k)
      val debugNamesAt = List.map (fn k => shname (dynSub (debugNames, k))) debugIx
      val symtabName = shname ".symtab"
      val strtabName = shname ".strtab"
      val shstrName = shname ".shstrtab"

      (* ---- after the segments, what is not loaded: the debug sections, the symbols, the names ---- *)
      val debugOff = Array.array (Array.length debugSize, 0)
      val debugEnd = List.foldl (fn (k, o') =>
                                   let val a = alignUp (o', Array.sub (debugAlign, k))
                                   in Array.update (debugOff, k, a); a + Array.sub (debugSize, k) end) fileEnd debugIx
      (* .symtab: every symbol the inputs define in the sections linked but
         the sections' own, each object's locals, then the others, each once *)
      val symtab = ByteBuf.new 65536
      val strtab = ByteBuf.new 65536
      val () = (ByteBuf.pushZeros (symtab, 24); ByteBuf.pushByte (strtab, 0w0))
      fun pushSym (oi, j, s : E.symbol) =
        let
          fun push (shndx, value) =
            let val at = ByteBuf.length strtab
            in
              ByteBuf.pushString (strtab, #name s); ByteBuf.pushByte (strtab, 0w0);
              ByteBuf.pushBytes (symtab, E.encodeSymbol (width, order)
                {nameOff = at, bind = #bind s, symType = #symType s, visibility = #visibility s, shndx = shndx, value = value,
                 size = #size s})
            end
        in
          if #name s = "" orelse #symType s = E.SttSection then ()
          else if #shndx s = E.shnAbs then push (E.shnAbs, #value s)
          else
            case placeOf (oi, #shndx s) of
              NONE => ()
            | SOME (k, _) =>
                push (Vector.sub (shIndex, k),
                      if #symType s = E.SttTls then IntInf.- (defValue (oi, j), addrAt (!tlsStart)) else defValue (oi, j))
        end
      fun appSyms f = Vector.app (fn oi => Vector.appi (fn (j, s : E.symbol) => f (oi, j, s)) (#syms (obj oi)))
                                 (Vector.tabulate (nobjs, fn oi => oi))
      val () = appSyms (fn (oi, j, s) => if #bind s = E.StbLocal then pushSym (oi, j, s) else ())
      val nlocal = ByteBuf.length symtab div 24
      val () = appSyms (fn (oi, j, s) =>
                          if #bind s = E.StbLocal then ()
                          else case StringTable.find (gt, #name s) of
                                 SOME (GObj (oi', j')) => if oi' = oi andalso j' = j then pushSym (oi, j, s) else ()
                               | _ => ())
      val symtabOff = alignUp (debugEnd, 8)
      val strtabOff = symtabOff + ByteBuf.length symtab
      val shstrOff = strtabOff + ByteBuf.length strtab
      val shoff = alignUp (shstrOff + ByteBuf.length shstr, 8)
      val total = shoff + 64 * nsh

      (* -------------------------------------------------------- contents *)
      val image = Word8Array.array (total, 0w0)
      fun isNoBits i = Vector.sub (outs, i) = ".bss" orelse Vector.sub (outs, i) = ".tbss"
      val () =
        Array.appi
          (fn (k, ps) =>
             if isNoBits k then ()
             else
               List.app (fn (oi, si, o') =>
                           let val s = Vector.sub (#secs (obj oi), si)
                               val at = Array.sub (ooff, k) + o'
                           in
                             if #shType s = E.shtNobits then ()
                             else if k = ehIx then
                               let val {kept, last, ...} = ehFrame s
                               in
                                 Word8ArraySlice.copyVec {src = Word8VectorSlice.slice (#data s, 0, SOME kept), dst = image, di = at};
                                 case last of SOME (off, len) => putInt (image, at + off, len, 4) | NONE => ()
                               end
                             else putVec (image, at, #data s)
                           end) ps)
          parts
      val () =
        List.app (fn k =>
                    List.app (fn (oi, si, o') =>
                                let val s = Vector.sub (#secs (obj oi), si)
                                in if #shType s = E.shtNobits then () else putVec (image, Array.sub (debugOff, k) + o', #data s) end)
                             (Array.sub (debugParts, k))) debugIx
      val () = putVec (image, symtabOff, ByteBuf.toVector symtab)
      val () = putVec (image, strtabOff, ByteBuf.toVector strtab)
      (* __dso_handle holds its own address *)
      val () = put (image, out ".data" + dsoHandleOff, addrAt (out ".data" + dsoHandleOff), 8)

      val rela = ref []    (* (address, type, dynsym, addend), newest first *)
      fun dynRel (at, typ, sym, add) = rela := (at, typ, sym, add) :: !rela

      (* the GOT: a definition's address, or a GLOB_DAT *)
      val () =
        List.app
          (fn i =>
             let val (_, t) = dynSub (gotSlots, i)
                 val at = IntInf.+ (gotAddr, I (8 * i))
                 val v = case t of
                           TDef (o', j') => defValue (o', j')
                         | TLink nm => linkValue nm
                         | TZero => zero
                         | TShared (_, _, nm) =>
                             (dynRel (at, R_GLOB_DAT, valOf (StringTable.find (dynIx, nm)), zero); zero)
             in put (image, out ".got" + 8 * i, v, 8) end)
          (List.tabulate (ngot, fn i => i))
      (* the stubs: jmp *slot(%rip); xchg %ax,%ax *)
      val () =
        List.app
          (fn p =>
             let val g = dynSub (pltEntries, p)
                 val at = out ".plt" + 8 * p
                 val disp = IntInf.- (IntInf.+ (gotAddr, I (8 * g)), IntInf.+ (pltAddr, I (8 * p + 6)))
             in
               putInt (image, at, 0xff, 1); putInt (image, at + 1, 0x25, 1); put (image, at + 2, disp, 4);
               putInt (image, at + 6, 0x66, 1); putInt (image, at + 7, 0x90, 1)
             end)
          (List.tabulate (nplt, fn i => i))
      (* the copies *)
      val () = List.app (fn c => let val (i, o', _) = dynSub (copies, c)
                                 in dynRel (addrAt (out ".bss" + copyBase + o'), R_COPY, i, zero) end)
                        (List.tabulate (ncopy, fn i => i))

      (* the relocations *)
      val min32 = IntInf.~ (IntInf.pow (I 2, 31))
      val max32 = IntInf.- (IntInf.pow (I 2, 31), I 1)
      val maxU32 = IntInf.- (IntInf.pow (I 2, 32), I 1)
      fun apply (oi, {si, offset, typ, sym = j, addend} : rel) =
        let
          val (k, o') = valOf (placeOf (oi, si))
          val at = Array.sub (ooff, k) + o' + offset
          val p = addrAt at
          val t = targetOf (oi, j)
          val s = valueOf (oi, j, t)
          fun w32 (v, signed) =
            if (signed andalso (IntInf.< (v, min32) orelse IntInf.> (v, max32)))
               orelse (not signed andalso (IntInf.< (v, zero) orelse IntInf.> (v, maxU32)))
            then err (#name (obj oi) ^ ": " ^ relocName typ ^ " out of range at " ^ IntInf.toString p)
            else put (image, at, v, 4)
          val sa = IntInf.+ (s, addend)
        in
          if typ = R_64 then
            (case t of
               TShared (_, _, nm) =>
                 (dynRel (p, R_64, valOf (StringTable.find (dynIx, nm)), addend); put (image, at, zero, 8))
             | _ => put (image, at, sa, 8))
          else if typ = R_PC32 orelse typ = R_PLT32 then w32 (IntInf.- (sa, p), true)
          else if typ = R_32 then w32 (sa, false)
          else if typ = R_32S then w32 (sa, true)
          else if typ = R_PC64 then put (image, at, IntInf.- (sa, p), 8)
          else if isGot typ then
            let val g = valOf (StringTable.find (gotIx, keyOf (oi, j, t)))
            in w32 (IntInf.- (IntInf.+ (IntInf.+ (gotAddr, I (8 * g)), addend), p), true) end
          else if typ = R_TPOFF32 then
            w32 (IntInf.+ (IntInf.- (IntInf.- (s, addrAt (!tlsStart)), I tlsSize), addend), true)
          else err ("relocation " ^ relocName typ)
        end
      val () = appRelas apply
      (* the GOT slots of TLS: a static offset *)
      val () =
        appRelas (fn (oi, {typ, sym = j, ...} : rel) =>
          if typ = R_GOTTPOFF then
            let val t = targetOf (oi, j)
                val g = valOf (StringTable.find (gotIx, keyOf (oi, j, t)))
            in put (image, out ".got" + 8 * g, IntInf.- (IntInf.- (valueOf (oi, j, t), addrAt (!tlsStart)), I tlsSize), 8)
            end
          else ())
      (* those of the debug sections: an address, a place in a debug section
         or a thread-local variable's place in its block; 0 for what is not
         in the executable (a dropped section's, a shared object's) *)
      val () =
        appDebugRelas
          (fn (oi, (k, o'), {offset, typ, sym = j, addend, ...} : rel) =>
             let
               val at = Array.sub (debugOff, k) + o' + offset
               fun definedAt (o'', j') =
                 let val s = symOf (o'', j')
                     val v = if #symType s = E.SttSection then zero else #value s
                 in
                   if #shndx s = E.shnAbs then SOME (#value s)
                   else
                     case debugPlaceOf (o'', #shndx s) of
                       SOME (_, d) => SOME (IntInf.+ (I d, v))
                     | NONE => (case placeOf (o'', #shndx s) of SOME _ => SOME (defValue (o'', j')) | NONE => NONE)
                 end
               val value = case targetOf (oi, j) of
                             TDef d => definedAt d
                           | TLink nm => SOME (linkValue nm)
                           | _ => NONE
               val v = case value of SOME s => IntInf.+ (s, addend) | NONE => zero
             in
               count typ; nrel := !nrel + 1;
               if typ = R_64 then put (image, at, v, 8)
               else if typ = R_32 then
                 if IntInf.< (v, zero) orelse IntInf.> (v, maxU32) then err (#name (obj oi) ^ ": R_X86_64_32 out of range in a debug section")
                 else put (image, at, v, 4)
               else if typ = R_DTPOFF64 orelse typ = R_DTPOFF32 then
                 put (image, at, if isSome value then IntInf.- (v, addrAt (!tlsStart)) else zero, if typ = R_DTPOFF64 then 8 else 4)
               else err (#name (obj oi) ^ ": relocation " ^ relocName typ ^ " in a debug section is not supported")
             end)

      (* .interp *)
      val () = putVec (image, out ".interp", Byte.stringToBytes interp)
      (* .dynsym: imports, undefined; a copy defined in .bss *)
      val () =
        List.app
          (fn i =>
             let
               val (_, d, k, copyOff) = dynSub (dynSyms, i - 1)
               val s = Vector.sub (#syms (dynSub (dsos, d)), k)
               val (shndx, value, size) =
                 if !copyOff >= 0 then (Vector.sub (shIndex, bssIx), addrAt (out ".bss" + copyBase + !copyOff), #size s)
                 else (0, zero, zero)
             in
               putVec (image, out ".dynsym" + 24 * i,
                       E.encodeSymbol (width, order)
                         {nameOff = Vector.sub (dynNames, i),
                          bind = if #bind s = E.StbWeak then E.StbWeak else E.StbGlobal,
                          symType = #symType s, visibility = E.StvDefault, shndx = shndx, value = value, size = size})
             end)
          (List.tabulate (ndyn - 1, fn i => i + 1))
      (* .dynstr, .gnu.version, .gnu.version_r, .hash *)
      val () = putVec (image, out ".dynstr", ByteBuf.toVector dynstr)
      val () = putVec (image, out ".gnu.version", E.encodeVersionSymbols order versyms)
      val () = putVec (image, out ".gnu.version_r", E.encodeVersionNeeds order verNeeds)
      val () = putVec (image, out ".hash",
                       E.encodeHashTable order
                         {nbucket = nbucket,
                          names = Vector.tabulate (ndyn, fn i => if i = 0 then "" else #1 (dynSub (dynSyms, i - 1)))})
      (* .rela.dyn: GLOB_DAT, COPY and 64 *)
      val _ = List.foldl (fn ((at, typ, sym, add), o') =>
                             (putVec (image, o', E.encodeRela (width, order)
                                                   {offset = at, symIndex = sym, rawType = typ, addend = add});
                              o' + 24)) (out ".rela.dyn") (List.rev (!rela))
      (* .dynamic *)
      fun dynamicOf (tag, v) = {tag = tag, value = v}
      fun initOf nm = defValue (case StringTable.find (gt, nm) of SOME (GObj x) => x | _ => err nm)
      val dynEntries =
        List.map (fn s => dynamicOf (E.dtNeeded, I s)) neededStr
        @ List.map dynamicOf
            [(E.dtHash, addrOfOut ".hash"), (E.dtStrtab, addrOfOut ".dynstr"), (E.dtSymtab, addrOfOut ".dynsym"),
             (E.dtStrsz, I (ByteBuf.length dynstr)), (E.dtSyment, I 24), (E.dtRela, addrOfOut ".rela.dyn"),
             (E.dtRelasz, I (24 * nrela)), (E.dtRelaent, I 24), (E.dtDebug, zero), (E.dtFlags, I 8),
             (E.dtVersym, addrOfOut ".gnu.version"), (E.dtVerneed, addrOfOut ".gnu.version_r"),
             (E.dtVerneednum, I (List.length verDsos))]
        @ (if hasInit then [dynamicOf (E.dtInit, initOf "_init")] else [])
        @ (if hasFini then [dynamicOf (E.dtFini, initOf "_fini")] else [])
        @ (if sz ".preinit_array" > 0 then
             [dynamicOf (E.dtPreinitArray, addrOfOut ".preinit_array"), dynamicOf (E.dtPreinitArraysz, I (sz ".preinit_array"))]
           else [])
        @ (if sz ".init_array" > 0 then
             [dynamicOf (E.dtInitArray, addrOfOut ".init_array"), dynamicOf (E.dtInitArraysz, I (sz ".init_array"))]
           else [])
        @ (if sz ".fini_array" > 0 then
             [dynamicOf (E.dtFiniArray, addrOfOut ".fini_array"), dynamicOf (E.dtFiniArraysz, I (sz ".fini_array"))]
           else [])
        @ [dynamicOf (E.dtNull, zero)]
      val _ = List.foldl (fn (e, o') => (putVec (image, o', E.encodeDynamicEntry (width, order) e); o' + 16))
                          (out ".dynamic") dynEntries
      (* .eh_frame's terminator is already zero *)

      (* ------------------------------------------- headers and the file *)
      val entryAddr =
        case StringTable.find (gt, entry) of
          SOME (GObj x) => defValue x
        | _ => err ("no entry symbol " ^ entry)
      fun phdr (n, pType, flags, offset, vaddr, filesz, memsz, align) =
        putVec (image, 64 + 56 * n,
                E.encodeProgramHeader (width, order)
                  {pType = pType, flags = flags, offset = I offset, vaddr = vaddr, paddr = vaddr, filesz = I filesz,
                   memsz = I memsz, align = I align})
      val () = phdr (0, E.ptPhdr, E.pfR, 64, addrAt 64, 56 * nph, 56 * nph, 8)
      val () = phdr (1, E.ptInterp, E.pfR, out ".interp", addrOfOut ".interp", String.size interp + 1,
                     String.size interp + 1, 1)
      val () = List.app (fn seg =>
                           phdr (2 + seg, E.ptLoad,
                                 (case seg of 0 => E.pfR | 1 => Word32.orb (E.pfR, E.pfX) | 2 => E.pfR
                                            | _ => Word32.orb (E.pfR, E.pfW)),
                                 Array.sub (segStart, seg), addrAt (Array.sub (segStart, seg)),
                                 Array.sub (segEnd, seg) - Array.sub (segStart, seg),
                                 Array.sub (segMemEnd, seg) - Array.sub (segStart, seg), page)) [0, 1, 2, 3]
      val () = phdr (6, E.ptDynamic, Word32.orb (E.pfR, E.pfW), out ".dynamic", addrOfOut ".dynamic", sz ".dynamic",
                     sz ".dynamic", 8)
      val () = phdr (7, E.ptGnuStack, Word32.orb (E.pfR, E.pfW), 0, zero, 0, 0, 16)
      val () = if hasTls then phdr (8, E.ptTls, E.pfR, !tlsStart, addrAt (!tlsStart), !tlsFileEnd - !tlsStart,
                                    !tlsMemEnd - !tlsStart, !tlsAlign) else ()
      (* section headers, after the image: the present sections, .shstrtab *)
      val () = putVec (image, shstrOff, ByteBuf.toVector shstr)
      fun shTyp nm =
        case nm of
          ".hash" => E.shtHash | ".dynsym" => E.shtDynsym | ".dynstr" => E.shtStrtab
        | ".gnu.version" => E.shtGnuVersym | ".gnu.version_r" => E.shtGnuVerneed | ".rela.dyn" => E.shtRela
        | ".dynamic" => E.shtDynamic | ".bss" => E.shtNobits | ".tbss" => E.shtNobits
        | ".init_array" => E.shtInitArray | ".fini_array" => E.shtFiniArray
        | ".preinit_array" => E.shtPreinitArray | ".eh_frame" => E.shtX86_64Unwind
        | _ => E.shtProgbits
      fun shFlags (nm, seg) =
        IntInf.+ (IntInf.+ (IntInf.+ (E.shfAlloc, if seg = 1 then E.shfExecInstr else zero),
                            if seg = 3 then E.shfWrite else zero),
                  if nm = ".tdata" orelse nm = ".tbss" then E.shfTls else zero)
      val dynstrSh = Vector.sub (shIndex, outIndex ".dynstr")
      val dynsymSh = Vector.sub (shIndex, outIndex ".dynsym")
      fun sh (n, sh) = putVec (image, shoff + 64 * n, E.encodeSectionHeader (width, order) sh)
      val () =
        ListPair.app
          (fn (k, nm) =>
             let val name = Vector.sub (outs, k)
                 val (link, info, ent) =
                   case name of
                     ".hash" => (dynsymSh, 0, 4) | ".dynsym" => (dynstrSh, 1, 24) | ".gnu.version" => (dynsymSh, 0, 2)
                   | ".gnu.version_r" => (dynstrSh, List.length verDsos, 0) | ".rela.dyn" => (dynsymSh, 0, 24)
                   | ".dynamic" => (dynstrSh, 0, 16) | ".got" => (0, 0, 8) | _ => (0, 0, 0)
             in
               sh (Vector.sub (shIndex, k),
                   {nameOff = nm, shType = shTyp name, flags = shFlags (name, segOf k),
                    addr = addrAt (Array.sub (ooff, k)), offset = I (Array.sub (ooff, k)),
                    size = I (Array.sub (osize, k)), link = link, info = info, addrAlign = I (Array.sub (oalign, k)),
                    entSize = I ent})
             end)
          (presentIx, shNames)
      val () =
        ListPair.app (fn (k, nm) =>
                        sh (nsh - 3 - ndebug + k,
                            {nameOff = nm, shType = E.shtProgbits, flags = zero, addr = zero, offset = I (Array.sub (debugOff, k)),
                             size = I (Array.sub (debugSize, k)), link = 0, info = 0, addrAlign = I (Array.sub (debugAlign, k)),
                             entSize = zero})) (debugIx, debugNamesAt)
      val () = sh (nsh - 3, {nameOff = symtabName, shType = E.shtSymtab, flags = zero, addr = zero, offset = I symtabOff,
                             size = I (ByteBuf.length symtab), link = nsh - 2, info = nlocal, addrAlign = I 8, entSize = I 24})
      val () = sh (nsh - 2, {nameOff = strtabName, shType = E.shtStrtab, flags = zero, addr = zero, offset = I strtabOff,
                             size = I (ByteBuf.length strtab), link = 0, info = 0, addrAlign = I 1, entSize = zero})
      val () = sh (nsh - 1, {nameOff = shstrName, shType = E.shtStrtab, flags = zero, addr = zero, offset = I shstrOff,
                             size = I (ByteBuf.length shstr), link = 0, info = 0, addrAlign = I 1, entSize = zero})
      (* the ELF header *)
      val () = putVec (image, 0,
                       E.encodeHeader {width = width, endian = order, osAbi = 0, abiVersion = 0, elfType = E.EtExec,
                                       arch = A.X86_64, machine = 62, entry = entryAddr, phoff = I 64, shoff = I shoff,
                                       flags = 0w0, phnum = nph, shnum = nsh, shstrndx = nsh - 1})
    in
      (Word8Array.vector image,
       {objects = nobjs, members = !nmembers, sharedObjects = List.length usedDsos, relocations = !nrel,
        pltEntries = nplt, gotSlots = ngot, copies = ncopy, dynamicRelocations = nrela, outputBytes = total,
        textBytes = sz ".text", symbols = ByteBuf.length symtab div 24 - 1, debugBytes = debugEnd - fileEnd,
        relocationTypes = !typeCounts})
    end
end
