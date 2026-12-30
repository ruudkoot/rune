(* The linker (elf_link_sig.sml), from E14's prototype, on BinfmtElf and
   BinfmtAr, for the machine its inputs are for (machine, below): inputs read, symbols resolved (objects first, archives until
   nothing more is pulled, then the imports), relocations scanned for what
   they need (GOT slots, PLT stubs, dynamic relocations, TLS), the sections
   laid out in segments (R: headers, notes and dynamic tables; RX: .plt
   .text; R: .rodata .eh_frame_hdr .eh_frame; RW, read-only once relocated:
   .tdata arrays .data.rel.ro .dynamic .got; RW: .data .bss .tbss), the
   relocations applied and the file made, its records by BinfmtElf's
   encoders. Offsets in the file are ints (it is one array); addresses,
   values and addends are IntInf.int.

   Implements: ELF_LINK *)
structure ElfLink :> ELF_LINK =
struct
  structure E = BinfmtElf
  structure A = BinfmtArch

  open LinkBase

  exception Error of string

  type input = {name : string, bytes : Word8Vector.vector, digest : string option, made : bool}
  type import = {name : string, function : bool, version : (string * string) option}

  type table = {interp : string, needed : string list, imports : import list, digest : string option}

  type stats = {objects : int, members : int, relocations : int, relaxed : int, imports : int, pltEntries : int,
                gotSlots : int, dynamicRelocations : int, relativeRelocations : int, frames : int, outputBytes : int,
                textBytes : int, symbols : int, debugBytes : int, relocationTypes : (string * int) list}

  val width = A.Bits64
  val order = Binary.LittleEndian

  fun has (flags : IntInf.int, bit : int) = IntInf.mod (IntInf.div (flags, I bit), I 2) = I 1
  type rel = {si : int, offset : int, typ : int, sym : int, addend : IntInf.int}
  (* What the linker knows of a machine beside ELF's own: what each
     relocation type asks of it, the size of the pages the segments begin
     on, the stubs a call of an import goes through, and the property note
     that says what an object's code keeps to. *)
  datatype use =
      Direct                     (* an address, or a part of one, by a distance or by itself: the thing is the link's own *)
    | Branch                     (* the same of a call or a jump, which a stub may take *)
    | Slot                       (* its slot in the global offset table *)
    | Word                       (* a word of 64 bits that holds an address *)
    | Thread                     (* a thread-local variable's offset from the thread's pointer *)
  (* of the types in the debug sections: an address, one of 32 bits, a
     variable's place in its thread's block *)
  datatype debugUse = Address | Offset | BlockPlace of int
  type machine = {arch : A.arch, number : int, page : int, stub : int, feature : Word32.word, unwind : Word32.word,
                  use : int -> use option, debug : int -> debugUse option,
                  types : {word : int, globDat : int, relative : int}}

  type obj = {name : string, secs : E.section vector, syms : E.symbol vector, rels : E.relocation list}

  (* a name: defined in an object (its symbol), undefined (and only weakly),
     imported, or the global offset table's *)
  datatype gsym = GObj of int * int | GUndef of bool | GImport of int | GGot
  val gotSymbol = "_GLOBAL_OFFSET_TABLE_"

  (* the output sections in their order, with their segment (0 R, 1 RX, 2 R,
     3 RW and read-only once relocated, 4 RW). .tbss, which takes no address
     of its segment's, comes last, but where there is .tdata, which it has to
     follow: where PT_TLS begins with the writable segment, as GNU ld lays
     them out, lldb 18 finds none of that segment's addresses in a process. *)
  fun layout tdata =
    [(".interp", 0), (".note.gnu.property", 0), (".note.gnu.build-id", 0), (".gnu.hash", 0), (".dynsym", 0),
     (".dynstr", 0), (".gnu.version", 0), (".gnu.version_r", 0), (".rela.dyn", 0),
     (".plt", 1), (".text", 1),
     (".rodata", 2), (".eh_frame_hdr", 2), (".eh_frame", 2),
     (".tdata", 3)] @ (if tdata then [(".tbss", 3)] else [])
    @ [(".init_array", 3), (".fini_array", 3), (".data.rel.ro", 3), (".dynamic", 3), (".got", 3),
       (".data", 4), (".bss", 4)] @ (if tdata then [] else [(".tbss", 4)])

  val shfWrite = 0x1 val shfAlloc = 0x2 val shfExec = 0x4 val shfTls = 0x400 val shfCompressed = 0x800

  fun outName (name, flags, shType) =
    let
      fun of' p = String.isPrefix p name
      fun ofDot p = name = p orelse String.isPrefix (p ^ ".") name
    in
      if not (has (flags, shfAlloc)) orelse of' ".note" then NONE
      else if List.exists ofDot [".init", ".fini", ".preinit_array", ".ctors", ".dtors"] then
        err ("a section " ^ name ^ ", which a link without the C start files has no use for")
      else if name = ".eh_frame" then SOME name
      else if of' ".text" then SOME ".text"
      else if of' ".rodata" then SOME ".rodata"
      else if of' ".tdata" then SOME ".tdata"
      else if of' ".tbss" then SOME ".tbss"
      else if of' ".init_array" then SOME ".init_array"
      else if of' ".fini_array" then SOME ".fini_array"
      else if of' ".data.rel.ro" then SOME ".data.rel.ro"
      else if of' ".data" then SOME ".data"
      else if has (flags, shfTls) then SOME (if shType = E.shtNobits then ".tbss" else ".tdata")
      else if shType = E.shtNobits then SOME ".bss"
      else if has (flags, shfExec) then SOME ".text"
      else if has (flags, shfWrite) then SOME ".data"
      else SOME ".rodata"
    end

  (* x86-64 relocation types *)
  val R_64 = 1 val R_PC32 = 2 val R_PLT32 = 4 val R_GLOB_DAT = 6 val R_RELATIVE = 8 val R_GOTPCREL = 9
  val R_TPOFF32 = 23 val R_PC64 = 24 val R_GOTPCRELX = 41 val R_REX_GOTPCRELX = 42
  val R_32 = 10 val R_DTPOFF64 = 17 val R_DTPOFF32 = 21   (* in debug sections alone: an offset, a thread-local variable's *)
  val x86_64 : machine =
    {arch = A.X86_64, number = 62, page = 0x1000, stub = 8, feature = 0wxC0000002 : Word32.word, unwind = E.shtX86_64Unwind,
     use = fn t => if t = R_PC32 orelse t = R_PC64 then SOME Direct
                   else if t = R_PLT32 then SOME Branch
                   else if t = R_GOTPCREL orelse t = R_GOTPCRELX orelse t = R_REX_GOTPCRELX then SOME Slot
                   else if t = R_64 then SOME Word
                   else if t = R_TPOFF32 then SOME Thread
                   else NONE,
     debug = fn t => if t = R_64 then SOME Address else if t = R_32 then SOME Offset
                     else if t = R_DTPOFF64 then SOME (BlockPlace 8) else if t = R_DTPOFF32 then SOME (BlockPlace 4) else NONE,
     types = {word = R_64, globDat = R_GLOB_DAT, relative = R_RELATIVE}}
  (* AArch64's, whose fields A64.relocate fills. A page may have 64 KB there. *)
  val R_AARCH64_TLS_DTPREL64 = 1029
  val aarch64 : machine =
    {arch = A.AArch64, number = 183, page = 0x10000, stub = 16, feature = 0wxC0000000 : Word32.word, unwind = E.shtProgbits,
     use = fn t => (case A64.fixkindOfCode t of
                      SOME A64.CALL26 => SOME Branch
                    | SOME A64.JUMP26 => SOME Branch
                    | SOME A64.ADR_GOT_PAGE => SOME Slot
                    | SOME A64.LD64_GOT_LO12_NC => SOME Slot
                    | SOME A64.TLSLE_ADD_TPREL_HI12 => SOME Thread
                    | SOME A64.TLSLE_ADD_TPREL_LO12_NC => SOME Thread
                    | SOME A64.ABS64 => SOME Word
                    | SOME A64.ABS32 => NONE
                    | SOME _ => SOME Direct
                    | NONE => NONE),
     debug = fn t => if t = A64.fixkindCode A64.ABS64 then SOME Address
                     else if t = A64.fixkindCode A64.ABS32 then SOME Offset
                     else if t = R_AARCH64_TLS_DTPREL64 then SOME (BlockPlace 8) else NONE,
     types = {word = A64.fixkindCode A64.ABS64, globDat = 1025, relative = 1027}}

  (* The build-id's hash: two polynomials modulo 2^32 over the bytes, four
     at a time and then those left with the length, begun from the hash of
     what came before. Uses Word32 explicitly so 31-bit Word hosts match. *)
  fun hash (v, (h : Word32.word, g : Word32.word)) =
    let
      val n = Word8Vector.length v
      fun b i = Word32.fromInt (Word8.toInt (Word8Vector.sub (v, i)))
      fun step (w, h, g) =
        (Word32.+ (Word32.* (h, 0wx01000193), w), Word32.+ (Word32.* (g, 0wx5BD1E995), w))
      fun go (i, h, g) =
        if i <= n - 4 then
          let
            val w = Word32.+ (Word32.+ (b i, Word32.<< (b (i + 1), 0w8)),
                              Word32.+ (Word32.<< (b (i + 2), 0w16), Word32.<< (b (i + 3), 0w24)))
            val (h', g') = step (w, h, g)
          in go (i + 4, h', g') end
        else if i < n then
          let val (h', g') = step (b i, h, g)
          in go (i + 1, h', g') end
        else step (Word32.fromInt n, h, g)
    in go (0, h, g) end

  (* ---- the bytes of notes and unwind tables ---- *)
  fun u32 (v, off) = Binary.getU32LE (v, off)
  fun u32Int (what, v, off) = toInt (what, Word32.toLargeInt (u32 (v, off)))

  (* The features of an object's .note.gnu.property (the psABIs'
     GNU_PROPERTY_X86_FEATURE_1_AND: 1 tracked indirect branches, 2 the
     shadow stack; GNU_PROPERTY_AARCH64_FEATURE_1_AND: 1 branch targets
     marked, 2 signed return addresses), which an executable has where
     every object has them. *)
  val ntGnuProperty = 5
  fun features (featureAnd, secs : E.section vector) =
    case Vector.find (fn s : E.section => #name s = ".note.gnu.property") secs of
      NONE => 0w0 : Word32.word
    | SOME {data, addrAlign, ...} =>
        let
          val n = Word8Vector.length data
          val noteAlign = if addrAlign = I 4 then 4 else 8
          fun isGnu at =
            Word8Vector.sub (data, at) = 0wx47 andalso Word8Vector.sub (data, at + 1) = 0wx4E
            andalso Word8Vector.sub (data, at + 2) = 0wx55 andalso Word8Vector.sub (data, at + 3) = 0w0
          (* a note: its name's size, its description's, its type, "GNU\0", the properties, each at a multiple of 8 *)
          fun properties (at, stop) =
            if stop - at < 8 then 0w0
            else
              let val size = u32Int ("a property's size", data, at + 4)
              in
                if size > stop - at - 8 then 0w0
                else if u32 (data, at) = featureAnd andalso size = 4 then u32 (data, at + 8)
                else
                  let
                    val rem = size mod 8
                    val pad = if rem = 0 then 0 else 8 - rem
                  in if pad > stop - at - 8 - size then 0w0 else properties (at + 8 + size + pad, stop) end
              end
          fun notes at =
            if n - at < 12 then 0w0
            else
              let
                val namesz = u32Int ("a note's name", data, at)
                val descsz = u32Int ("a note's size", data, at + 4)
                val ntyp = u32 (data, at + 8)
              in
                if namesz > n - at - 12 then 0w0
                else
                  let
                    val nameEnd = at + 12 + namesz
                    val rem = (12 + namesz) mod noteAlign
                    val pad = if rem = 0 then 0 else noteAlign - rem
                  in
                    if pad > n - nameEnd then 0w0
                    else
                      let val descAt = nameEnd + pad
                      in
                        if descsz > n - descAt then 0w0
                        else if namesz = 4 andalso ntyp = Word32.fromInt ntGnuProperty andalso isGnu (at + 12) then
                          properties (descAt, descAt + descsz)
                        else
                          let
                            val drem = descsz mod noteAlign
                            val dpad = if drem = 0 then 0 else noteAlign - drem
                          in if dpad > n - descAt - descsz then 0w0 else notes (descAt + descsz + dpad) end
                      end
                  end
              end
        in notes 0 end

  (* The frame descriptions of an object's .eh_frame, each one's offset. The
     search table needs where each begins, which is read as gcc writes it:
     relative to its place, in 32 bits (DW_EH_PE_pcrel | sdata4). *)
  val pcrelSdata4 = 0wx1B : Word8.word
  fun frameOffsets (name, v) =
    let
      val n = Word8Vector.length v
      fun bad why = err (name ^ ": .eh_frame: " ^ why)
      fun byte (i, stop) = if i < stop then Word8Vector.sub (v, i) else bad "cut short"
      fun leb (i, stop) = if Word8.>= (byte (i, stop), 0w128) then leb (i + 1, stop) else i + 1     (* the place after one *)
      fun string (i, stop) = if byte (i, stop) = 0w0 then i else string (i + 1, stop)
      (* a common record: its augmentation names what its data hold, in order *)
      fun common (at, stop) =
        let
          val ver = byte (at + 8, stop)
          val () = if ver = 0w1 orelse ver = 0w3 then ()
                   else bad ("a CIE of version " ^ Int.toString (Word8.toInt ver))
          val z = string (at + 9, stop)
          val aug = Byte.bytesToString (Word8VectorSlice.vector (Word8VectorSlice.slice (v, at + 9, SOME (z - at - 9))))
          val ra = leb (leb (z + 1, stop), stop)
          val data = leb (if ver = 0w1 then ra + 1 else leb (ra, stop), stop)
        in
          if (String.isPrefix "zR" aug orelse String.isPrefix "zSR" aug) andalso byte (data, stop) = pcrelSdata4 then ()
          else bad ("a description of another form (augmentation " ^ aug ^ ")")
        end
      fun go (at, acc) =
        if n - at < 4 then acc
        else
          let val size = u32 (v, at)
          in
            if size = 0w0 then bad "a terminator, which would end those of the inputs after it"
            else if size = Word32.notb 0w0 then bad "a record of 64 bits"
            else
              let val sz = u32Int ("a record's size", v, at)
              in
                if sz > n - at - 4 orelse sz < 4 then bad "cut short"
                else
                  let val next = at + 4 + sz
                  in
                    if u32 (v, at + 4) = 0w0 then (common (at, next); go (next, acc))
                    else if sz < 12 then bad "cut short"
                    else go (next, at :: acc)
                  end
              end
          end
    in List.rev (go (0, [])) end

  fun table' text : table =
    let
      fun bad l = err ("a line not understood: " ^ l)
      fun line (l, r as {interp, needed, imports, digest}) =
        case String.tokens Char.isSpace l of
          [] => r
        | ["interp", p] => {interp = SOME p, needed = needed, imports = imports, digest = digest}
        | ["needed", n] => {interp = interp, needed = n :: needed, imports = imports, digest = digest}
        | ["digest", d] => {interp = interp, needed = needed, imports = imports, digest = SOME d}
        | w :: ws =>
            let
              fun import (name, version) =
                {interp = interp, needed = needed, digest = digest,
                 imports = {name = name, function = w = "func", version = version} :: imports}
            in
              if String.isPrefix "#" w then r
              else if w = "func" orelse w = "data" then
                (case ws of
                   [name] => import (name, NONE)
                 | [name, library, version] => import (name, SOME (library, version))
                 | _ => bad l)
              else bad l
            end
      val {interp, needed, imports, digest} =
        List.foldl line {interp = NONE, needed = [], imports = [], digest = NONE} (String.fields (fn c => c = #"\n") text)
    in
      case interp of
        NONE => err "no dynamic loader (interp)"
      | SOME i => {interp = i, needed = List.rev needed, imports = List.rev imports, digest = digest}
    end

  fun table text = table' text handle Refused m => raise Error m

  fun link' {inputs, table = {interp, needed, imports, ...} : table, entry, debug} : Word8Vector.vector * stats =
    let
      fun parseElf (name, v, made) =
        E.parse (limits (name, v, made)) v handle BinfmtError.Error d => err (name ^ ": " ^ BinfmtError.toString d)

      (* ------------------------------------------------------------ inputs *)
      val objs = dyn ()
      val gt : gsym StringTable.table = StringTable.new 8192
      val names = dyn ()
      fun obj i : obj = dynSub (objs, i)
      fun symOf (i, j) =
        let val syms = #syms (obj i)
        in if j >= 0 andalso j < Vector.length syms then Vector.sub (syms, j)
           else err (#name (obj i) ^ ": a relocation of no symbol")
        end
      fun setG (name, g) =
        (case StringTable.find (gt, name) of NONE => ignore (dynPush (names, name)) | SOME _ => ();
         StringTable.insert (gt, name, g))

      (* the machine, the first object's *)
      val machineOf : machine option ref = ref NONE
      fun addObject (name, elf : E.elf) =
        let
          val () = if #elfType (#header elf) = E.EtRel then () else err (name ^ ": not a relocatable object")
          val () = if #width (#header elf) = width andalso #endian (#header elf) = order then ()
                   else err (name ^ ": not a 64-bit little-endian object")
          val arch = #arch (#header elf)
          val () =
            case !machineOf of
              SOME {arch = a, ...} => if a = arch then () else err (name ^ ": an object for " ^ A.archName arch ^ " among those for " ^ A.archName a)
            | NONE => (case List.find (fn m : machine => #arch m = arch) [x86_64, aarch64] of
                         SOME m => machineOf := SOME m
                       | NONE => err (name ^ ": an object for " ^ A.archName arch ^ ", which this linker does not link for"))
          val secs = Vector.fromList (#sections elf)
          val () = Vector.appi (fn (i, s : E.section) =>
                                  if #index s = i then () else err (name ^ ": sections out of order")) secs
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
                        SOME (GObj (oi', j')) =>
                          if weak then ()
                          else if #bind (symOf (oi', j')) = E.StbWeak then setG (nm, GObj (oi, j))
                          else err ("symbol " ^ nm ^ " defined in " ^ #name (obj oi') ^ " and " ^ name)
                      | _ => setG (nm, GObj (oi, j)))
                 end)
            syms
        end

      val () = setG (entry, GUndef false)
      val archives =
        List.rev (List.foldl (fn ({name, bytes, made, ...} : input, acc) =>
                                if BinfmtAr.isArchive bytes then archive (name, bytes) :: acc
                                else (addObject (name, parseElf (name, bytes, made)); acc)) [] inputs)
      (* a member for each strong undefined symbol it defines, until none is pulled *)
      val members = pull (archives, fn nm => case StringTable.find (gt, nm) of SOME (GUndef false) => true | _ => false,
                          fn (name, bytes) => addObject (name, parseElf (name, bytes, false)))

      (* the imports: a name that is left undefined is one of them, NAME@VERSION
         (an assembler's .symver) one of that version *)
      val imports : import vector = Vector.fromList imports
      val importIx : int StringTable.table = StringTable.new 1024
      val () = Vector.appi (fn (k, {name, ...} : import) =>
                              case StringTable.find (importIx, name) of
                                NONE => StringTable.insert (importIx, name, k)
                              | SOME _ => err ("imported twice: " ^ name)) imports
      fun splitVersion nm =
        case String.fields (fn c => c = #"@") nm of
          [b, v] => (b, SOME v)
        | [b, "", v] => (b, SOME v)
        | _ => (nm, NONE)
      val () =
        dynApp
          (fn (_, nm) =>
             case StringTable.find (gt, nm) of
               SOME (GUndef weak) =>
                 if nm = gotSymbol then setG (nm, GGot)
                 else
                   let val (base, ver) = splitVersion nm
                   in
                     case StringTable.find (importIx, base) of
                       SOME k =>
                         (case (ver, #version (Vector.sub (imports, k))) of
                            (SOME v, SOME (_, v')) => if v = v' then () else err (nm ^ " is imported as " ^ v')
                          | (SOME _, NONE) => err (nm ^ " is imported without a version")
                          | _ => ();
                          setG (nm, GImport k))
                     | NONE => if weak then () else err ("undefined symbol " ^ nm)
                   end
             | _ => ())
          names

      val nobjs = dynLen objs
      val {arch, number, page, stub, feature = featureAnd, unwind, use, debug = debugUse, types} : machine =
        case !machineOf of SOME m => m | NONE => err "nothing to link"
      fun relocName t = if arch = A.AArch64 then (case A64.fixkindOfCode t of SOME k => A64.fixkindName k | NONE => E.relocTypeName (arch, t))
                        else E.relocTypeName (arch, t)
      val feature1 =
        let fun go (i, f) = if i = nobjs then f else go (i + 1, Word32.andb (f, features (featureAnd, #secs (obj i))))
        in if nobjs = 0 then 0w0 else go (0, Word32.notb 0w0) end

      (* -------------------------------------------------- output sections *)
      val layout =
        let fun tdata i = i < nobjs andalso (Vector.exists (fn s : E.section => String.isPrefix ".tdata" (#name s)) (#secs (obj i))
                                             orelse tdata (i + 1))
        in layout (tdata 0) end
      val outs = Vector.fromList (List.map #1 layout)
      val segs = Vector.fromList (List.map #2 layout)
      val nout = Vector.length outs
      val outIx : int StringTable.table = StringTable.new 64
      val () = Vector.appi (fn (i, nm) => StringTable.insert (outIx, nm, i)) outs
      fun outIndex nm = case StringTable.find (outIx, nm) of SOME i => i | NONE => err nm
      fun segOf i = Vector.sub (segs, i)
      val osize = Array.array (nout, 0)
      val oalign = Array.array (nout, 1)
      val ooff = Array.array (nout, 0)       (* the offset in the file, and the address *)
      val parts : (int * int * int) list array = Array.array (nout, [])   (* obj, section, offset, newest first *)
      val ehIx = outIndex ".eh_frame"
      val frames = dyn ()                    (* each frame description's offset in .eh_frame *)
      (* each input section's place: output section and offset *)
      val places =
        Vector.tabulate (nobjs, fn oi =>
          Vector.map
            (fn {name, shType, flags, size, addrAlign, index, data, ...} : E.section =>
               case outName (name, flags, shType) handle Refused m => err (#name (obj oi) ^ ": " ^ m) of
                 NONE => NONE
               | SOME on =>
                   let
                     val k = outIndex on
                     val size = toInt ("a section size", size)
                     val rawAl = toInt ("an alignment", addrAlign)
                     val () = if rawAl = 0 orelse isPow2 rawAl then ()
                              else err (#name (obj oi) ^ ": alignment " ^ Int.toString rawAl ^ " is not a power of two")
                     (* .eh_frame's records follow each other with nothing between, which would end them *)
                     val al = if k = ehIx then 4 else Int.max (rawAl, 1)
                     val off = alignUp (Array.sub (osize, k), al)
                   in
                     Array.update (osize, k, off + size);
                     Array.update (oalign, k, Int.max (Array.sub (oalign, k), al));
                     Array.update (parts, k, (oi, index, off) :: Array.sub (parts, k));
                     if k = ehIx then
                       (if size mod 4 = 0 then () else err (#name (obj oi) ^ ": .eh_frame of an odd size");
                        List.app (fn at => ignore (dynPush (frames, off + at))) (frameOffsets (#name (obj oi), data)))
                     else ();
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
      val debugSize = dyn ()
      val debugAlign = dyn ()
      val debugParts = dyn ()
      val debugIxTable : int StringTable.table = StringTable.new 32
      fun debugIndex nm =
        case StringTable.find (debugIxTable, nm) of
          SOME k => k
        | NONE =>
            let val k = dynPush (debugNames, nm)
            in ignore (dynPush (debugSize, 0)); ignore (dynPush (debugAlign, 1)); ignore (dynPush (debugParts, [] : (int * int * int) list));
               StringTable.insert (debugIxTable, nm, k); k
            end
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
                                val rawAl = toInt ("an alignment", addrAlign)
                                val () = if rawAl = 0 orelse isPow2 rawAl then ()
                                         else err (#name (obj oi) ^ ": alignment " ^ Int.toString rawAl ^ " is not a power of two")
                                val al = Int.max (rawAl, 1)
                                val off = alignUp (dynSub (debugSize, k), al)
                              in
                                dynUpdate (debugSize, k, off + toInt ("a section size", size));
                                dynUpdate (debugAlign, k, Int.max (dynSub (debugAlign, k), al));
                                dynUpdate (debugParts, k, (oi, index, off) :: dynSub (debugParts, k));
                                SOME (k, off)
                              end) secs
          end)
      val ndebug = dynLen debugNames
      fun debugPlaceOf (oi, si) =
        let val ps = Vector.sub (debugPlaces, oi)
        in if si <= 0 orelse si >= Vector.length ps then NONE else Vector.sub (ps, si) end

      (* .eh_frame ends with a zero terminator; its search table: a header of
         twelve bytes, then each description's beginning and place. Of the
         descriptions of an object that begin at one place the last is in the
         table, which what unwinds a running program looks in, and the others
         are for a debugger that reads the section (NativeObject). The room
         they would have had is left at the table's end. *)
      val () = if Array.sub (osize, ehIx) > 0 then Array.update (osize, ehIx, Array.sub (osize, ehIx) + 4) else ()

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
      datatype tgt = TDef of int * int | TImport of int | TZero | TGot
      val targets =
        Vector.tabulate (nobjs, fn oi =>
          Vector.mapi
            (fn (j, s : E.symbol) =>
               if #bind s = E.StbLocal then TDef (oi, j)
               else
                 case StringTable.find (gt, #name s) of
                   SOME (GObj (o', j')) => TDef (o', j')
                 | SOME (GImport k) => TImport k
                 | SOME (GUndef _) => TZero
                 | SOME GGot => TGot
                 | NONE => err ("lost symbol " ^ #name s))
            (#syms (obj oi)))
      fun targetOf (oi, j) =
        let val ts = Vector.sub (targets, oi)
        in if j >= 0 andalso j < Vector.length ts then Vector.sub (ts, j)
           else err (#name (obj oi) ^ ": a relocation of no symbol")
        end

      (* A load of the address of what the link itself places, through a slot
         the compiler could not do without, done directly instead (the
         psABI's relaxations of GOTPCRELX): mov *slot, %r is lea what, %r;
         call *slot is addr32 call what; jmp *slot is jmp what; nop.
         (AArch64's pair of a page and a load from it is left: clang and gcc
         make one for the few of the runtime's own data alone.) *)
      datatype got = Through | Lea | Call | Jmp
      fun gotWay (oi, {si, offset, typ, addend, ...} : rel, t) =
        case t of
          TDef (o', j') =>
            if arch = A.X86_64 andalso (typ = R_GOTPCRELX orelse typ = R_REX_GOTPCRELX) andalso offset >= 2 andalso addend = I ~4
               andalso #shndx (symOf (o', j')) <> E.shnAbs
            then
              let
                val code = #data (Vector.sub (#secs (obj oi), si))
              in
                if offset > Word8Vector.length code - 4 then Through
                else
                  let val opc = Word8Vector.sub (code, offset - 2) and modrm = Word8Vector.sub (code, offset - 1)
                  in
                    if opc = 0wx8B andalso Word8.andb (modrm, 0wxC7) = 0wx05 then Lea
                    else if opc = 0wxFF andalso modrm = 0wx15 then Call
                    else if opc = 0wxFF andalso modrm = 0wx25 then Jmp
                    else Through
                  end
              end
            else Through
        | _ => Through

      val gotSlots = dyn ()                                      (* what each slot holds *)
      val gotOfDef : int StringTable.table = StringTable.new 64  (* a definition's slot, the table's own, or that of what is nowhere *)
      val nimports = Vector.length imports
      val gotOfImport = Array.array (nimports, ~1)
      val pltOfImport = Array.array (nimports, ~1)
      val pltEntries = dyn ()                                    (* the slot each stub jumps by *)
      val dynOfImport = Array.array (nimports, ~1)
      val dynSyms = dyn ()                                       (* the imports used; dynamic symbol 0 is none *)
      fun dynSym k =
        (if Array.sub (dynOfImport, k) >= 0 then () else Array.update (dynOfImport, k, dynPush (dynSyms, k) + 1);
         Array.sub (dynOfImport, k))
      fun defKey t = case t of TDef (o', j') => Int.toString o' ^ ":" ^ Int.toString j' | TGot => "table" | _ => "none"
      fun got t =
        case t of
          TImport k =>
            (if Array.sub (gotOfImport, k) >= 0 then ()
             else (ignore (dynSym k); Array.update (gotOfImport, k, dynPush (gotSlots, t)));
             Array.sub (gotOfImport, k))
        | _ =>
            case StringTable.find (gotOfDef, defKey t) of
              SOME i => i
            | NONE => let val i = dynPush (gotSlots, t) in StringTable.insert (gotOfDef, defKey t, i); i end
      fun plt k =
        if Array.sub (pltOfImport, k) >= 0 then ()
        else Array.update (pltOfImport, k, dynPush (pltEntries, got (TImport k)))
      val typeCounts = Array.array (1100, 0)                     (* by the type's number *)
      val nrel = ref 0
      val nrelaxed = ref 0
      val nabs = ref 0                                           (* words of the image that hold an address *)
      fun fixed t = case t of TZero => true | TDef (o', j') => #shndx (symOf (o', j')) = E.shnAbs | _ => false

      val hasTls = Array.sub (osize, outIndex ".tdata") + Array.sub (osize, outIndex ".tbss") > 0
      val a64Prel64 = A64.fixkindCode A64.PREL64
      fun relocWidth (u, typ) =
        case u of
          Word => 8
        | Direct => if (arch = A.X86_64 andalso typ = R_PC64) orelse (arch = A.AArch64 andalso typ = a64Prel64) then 8 else 4
        | _ => 4
      fun checkBounds (oi, si, offset, width) =
        let val len = Word8Vector.length (#data (Vector.sub (#secs (obj oi), si)))
        in if offset < 0 orelse offset > len - width then err (#name (obj oi) ^ ": a relocation past its section's end") else () end

      val () =
        appRelas
          (fn (oi, r as {si, offset, typ, sym = j, addend} : rel) =>
             let
               val t = targetOf (oi, j)
               fun refuse why = err (#name (obj oi) ^ ": relocation " ^ relocName typ ^ " " ^ why ^ " " ^ #name (symOf (oi, j)))
               val u = case use typ of SOME u => u | NONE => refuse "is not supported, to"
             in
               checkBounds (oi, si, offset, relocWidth (u, typ));
               nrel := !nrel + 1;
               case u of
                 Slot =>
                   (if arch = A.AArch64 andalso addend <> zero then refuse "has a non-zero addend on a GOT slot:" else ();
                    case gotWay (oi, r, t) of Through => ignore (got t) | _ => nrelaxed := !nrelaxed + 1)
               | Branch =>
                   (case t of
                      TImport k => if #function (Vector.sub (imports, k)) then plt k
                                   else refuse "calls what is a shared library's data:"
                    | _ => ())
               | Direct =>
                   (case t of TImport _ => refuse "reaches what is a shared library's directly (compile it with -fPIC):" | _ => ())
               | Word =>
                   (case t of TImport k => ignore (dynSym k) | _ => ();
                    if fixed t then ()
                    else if segOf (#1 (valOf (placeOf (oi, si)))) >= 3 then nabs := !nabs + 1
                    else refuse "of a word that cannot be written, to")
               | Thread =>
                   if not hasTls then refuse "without thread-local storage, to"
                   else
                     (case t of
                        TDef (o', j') =>
                          (case placeOf (o', #shndx (symOf (o', j'))) of
                             SOME (k, _) =>
                               if Vector.sub (outs, k) = ".tdata" orelse Vector.sub (outs, k) = ".tbss" then ()
                               else refuse "to a non-TLS symbol:"
                           | NONE => refuse "to a non-TLS symbol:")
                      | _ => refuse "to a non-TLS symbol:");
               if typ >= 0 andalso typ < Array.length typeCounts then Array.update (typeCounts, typ, Array.sub (typeCounts, typ) + 1) else ()
             end)

      (* ---------------------------------------- the dynamic tables' sizes *)
      val needed =
        let
          val seen : unit StringTable.table = StringTable.new 32
          fun add (l, acc) =
            case StringTable.find (seen, l) of
              SOME () => acc
            | NONE => (StringTable.insert (seen, l, ()); l :: acc)
        in List.rev (List.foldl add [] needed) end
      val ndyn = dynLen dynSyms + 1
      (* the versions needed: (library, version) -> index from 2 *)
      val verIx : int StringTable.table = StringTable.new 64
      val verList = dyn ()
      fun versionOf k =
        case #version (Vector.sub (imports, k) : import) of
          NONE => 1
        | SOME (lib, v) =>
            let val key = lib ^ ":" ^ v
            in case StringTable.find (verIx, key) of
                 SOME i => i
               | NONE => let val i = dynPush (verList, (lib, v)) + 2 in StringTable.insert (verIx, key, i); i end
            end
      val versyms = Vector.tabulate (ndyn, fn i => if i = 0 then 0 else versionOf (dynSub (dynSyms, i - 1)))
      (* .dynstr *)
      val dynstr = ByteBuf.new 4096
      val () = ByteBuf.pushByte (dynstr, 0w0)
      val strIx : int StringTable.table = StringTable.new 1024
      fun dstr s =
        case StringTable.find (strIx, s) of
          SOME i => i
        | NONE => let val i = ByteBuf.length dynstr
                  in ByteBuf.pushString (dynstr, s); ByteBuf.pushByte (dynstr, 0w0); StringTable.insert (strIx, s, i); i end
      val dynNames = Vector.tabulate (ndyn, fn i => if i = 0 then 0
                                                    else dstr (#name (Vector.sub (imports, dynSub (dynSyms, i - 1)))))
      val neededStr = List.map dstr needed
      val verAll = List.tabulate (dynLen verList, fn i => i)
      val verLibs = List.filter (fn l => List.exists (fn i => #1 (dynSub (verList, i)) = l) verAll) needed
      val () = List.app (fn i => let val (l, v) = dynSub (verList, i)
                                 in if List.exists (fn l' => l' = l) needed then ()
                                    else err ("version " ^ v ^ " of a library that is not needed: " ^ l) end) verAll
      val verNeeds =
        List.map (fn l =>
                    {fileOff = dstr l,
                     versions = List.mapPartial
                                  (fn i => let val (l', v) = dynSub (verList, i)
                                           in if l' = l then SOME {index = i + 2, flags = 0, nameOff = dstr v, hash = E.elfHash v}
                                              else NONE
                                           end) verAll}) verLibs
      val ngot = dynLen gotSlots
      val nplt = dynLen pltEntries
      (* the relocations the loader applies: of the slots, and of the words *)
      val nslots =
        let val n = ref 0
        in dynApp (fn (_, t) => case t of
                                  TImport _ => n := !n + 1
                                | _ => if not (fixed t) then n := !n + 1 else ()) gotSlots;
           !n
        end
      val nrela = nslots + !nabs
      val nframes = dynLen frames
      fun sz nm = Array.sub (osize, outIndex nm)
      fun setSize (nm, n, al) = (Array.update (osize, outIndex nm, n); Array.update (oalign, outIndex nm, al))
      val propertySize = if feature1 = 0w0 then 0 else 32
      val buildIdSize = 8
      val () = setSize (".interp", String.size interp + 1, 1)
      val () = setSize (".note.gnu.property", propertySize, 8)
      val () = setSize (".note.gnu.build-id", 16 + buildIdSize, 4)
      val () = setSize (".gnu.hash", 28, 8)
      val () = setSize (".dynsym", 24 * ndyn, 8)
      val () = setSize (".dynstr", ByteBuf.length dynstr, 1)
      val () = setSize (".gnu.version", 2 * ndyn, 2)
      val () = setSize (".gnu.version_r", 16 * List.length verLibs + 16 * dynLen verList, 8)
      val () = setSize (".rela.dyn", 24 * nrela, 8)
      val () = setSize (".plt", stub * nplt, 16)
      val () = setSize (".got", 8 * ngot, 8)
      val () = setSize (".eh_frame_hdr", if nframes = 0 then 0 else 12 + 8 * nframes, 4)
      fun entries (tag, tagsz, nm) = if sz nm > 0 then [(tag, SOME nm, 0), (tagsz, NONE, sz nm)] else []
      (* .dynamic: a tag with a section's address or a number *)
      val dynEntries =
        List.map (fn s => (E.dtNeeded, NONE, s)) neededStr
        @ [(E.dtGnuHash, SOME ".gnu.hash", 0), (E.dtStrtab, SOME ".dynstr", 0), (E.dtSymtab, SOME ".dynsym", 0),
           (E.dtStrsz, NONE, ByteBuf.length dynstr), (E.dtSyment, NONE, 24)]
        @ (if nrela = 0 then [] else [(E.dtRela, SOME ".rela.dyn", 0), (E.dtRelasz, NONE, 24 * nrela), (E.dtRelaent, NONE, 24)])
        @ [(E.dtDebug, NONE, 0),
           (E.dtFlags, NONE, 8),                                              (* DF_BIND_NOW *)
           (E.dtFlags1, NONE, 0x8000001)]                                     (* DF_1_NOW, DF_1_PIE *)
        @ (if List.null verLibs then []
           else [(E.dtVersym, SOME ".gnu.version", 0), (E.dtVerneed, SOME ".gnu.version_r", 0),
                 (E.dtVerneednum, NONE, List.length verLibs)])
        @ entries (E.dtInitArray, E.dtInitArraysz, ".init_array")
        @ entries (E.dtFiniArray, E.dtFiniArraysz, ".fini_array")
      (* (the count of relative relocations, which come first, once they are counted; and the end) *)
      val () = setSize (".dynamic", 16 * (List.length dynEntries + 2), 8)

      (* ----------------------------------------------------------- layout *)
      val () =
        if Array.sub (osize, outIndex ".tdata") > 0 andalso Array.sub (osize, outIndex ".tbss") > 0 then
          Array.update (oalign, outIndex ".tdata", Int.max (Array.sub (oalign, outIndex ".tdata"), Array.sub (oalign, outIndex ".tbss")))
        else ()
      val present = Vector.tabulate (nout, fn i => Array.sub (osize, i) > 0)
      fun presentName nm = Vector.sub (present, outIndex nm)
      val nph = 10 + (if propertySize > 0 then 2 else 0) + (if nframes > 0 then 1 else 0) + (if hasTls then 1 else 0)
      val headerEnd = 64 + 56 * nph
      val nseg = 5
      val segAlign = Array.array (nseg, page)
      val () =
        Vector.appi
          (fn (i, _) =>
             if Vector.sub (present, i) then
               let val s = segOf i
               in Array.update (segAlign, s, Int.max (Array.sub (segAlign, s), Array.sub (oalign, i))) end
             else ()) outs
      val rwAlign = Int.max (Array.sub (segAlign, 3), Array.sub (segAlign, 4))
      val () = Array.update (segAlign, 3, rwAlign)
      val segStart = Array.array (nseg, 0)
      val segEnd = Array.array (nseg, 0)      (* file end *)
      val segMemEnd = Array.array (nseg, 0)
      val off = ref headerEnd
      val tlsStart = ref 0
      val tlsFileEnd = ref 0
      val tlsMemEnd = ref 0
      val tlsAlign = ref 1
      val () =
        List.app
          (fn seg =>
             let
               val () = if seg > 0 then off := alignUp (!off, Array.sub (segAlign, seg)) else ()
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
          [0, 1, 2, 3, 4]
      val () = Array.app reaches segMemEnd
      val () = if hasTls then reaches (!tlsMemEnd) else ()
      val fileEnd = !off
      fun out nm = Array.sub (ooff, outIndex nm)
      (* the addresses are the offsets: the loader picks where the file goes *)
      fun addrAt o' = I o'
      fun addrOfOut nm = addrAt (out nm)
      (* the thread's pointer less where its block begins: at the block's end
         on x86-64 (variant II of the TLS ABI), 16 bytes before it on AArch64
         (variant I), rounded to the block's alignment *)
      val threadBias = if arch = A.AArch64 then ~ (alignUp (16, !tlsAlign)) else alignUp (!tlsMemEnd - !tlsStart, !tlsAlign)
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
      val gotAddr = if ngot > 0 then addrOfOut ".got" else addrAt (Array.sub (segEnd, 3))
      val pltAddr = if nplt > 0 then addrOfOut ".plt" else zero
      fun valueOf t =
        case t of
          TDef d => defValue d
        | TZero => zero
        | TGot => gotAddr
        | TImport k => if Array.sub (pltOfImport, k) >= 0 then IntInf.+ (pltAddr, I (stub * Array.sub (pltOfImport, k)))
                       else zero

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
      val debugOff = Array.array (ndebug, 0)
      val debugEnd = List.foldl (fn (k, o') =>
                                   let val a = alignUp (o', dynSub (debugAlign, k))
                                   in Array.update (debugOff, k, a); a + dynSub (debugSize, k) end) fileEnd debugIx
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
                           in
                             if #shType s = E.shtNobits then ()
                             else putVec (image, Array.sub (ooff, k) + o', #data s)
                           end) ps)
          parts

      val () =
        List.app (fn k =>
                    List.app (fn (oi, si, o') =>
                                let val s = Vector.sub (#secs (obj oi), si)
                                in if #shType s = E.shtNobits then () else putVec (image, Array.sub (debugOff, k) + o', #data s) end)
                             (dynSub (debugParts, k))) debugIx
      val () = putVec (image, symtabOff, ByteBuf.toVector symtab)
      val () = putVec (image, strtabOff, ByteBuf.toVector strtab)

      (* what the loader adds the base to (address, value), and what it looks
         up (address, type, dynamic symbol, addend), newest first *)
      val relative = ref []
      val looked = ref []
      fun addressAt (at, t, v) =
        (if not (fixed t) then relative := (addrAt at, v) :: !relative else (); put (image, at, v, 8))

      (* the slots *)
      val () =
        dynApp
          (fn (i, t) =>
             let val at = out ".got" + 8 * i
             in case t of
                  TImport k => looked := (addrAt at, #globDat types, dynSym k, zero) :: !looked
                | _ => addressAt (at, t, valueOf t)
             end)
          gotSlots
      (* a word of an AArch64 instruction or a datum with a field filled, as
         the kind of the relocation says: at an offset of the file *)
      fun fill (at, kind, w, value) =
        Binary.setU32LE (image, at, A64.relocate (kind, w, addrAt at, value))
        handle A64.Encode why => err why
      (* the stubs: jmp *slot(%rip); xchg %ax,%ax; or adrp x16, slot;
         ldr x17, [x16, #slot]; br x17; nop *)
      val () =
        dynApp
          (fn (p, g) =>
             let val at = out ".plt" + stub * p
                 val slot = IntInf.+ (gotAddr, I (8 * g))
             in
               if arch = A.AArch64 then
                 let fun code i = #1 (A64.encode i)
                 in
                   fill (at, A64.ADR_PREL_PG_HI21, code (A64.Adrp (16, A64.Int 0)), slot);
                   fill (at + 4, A64.LDST64_ABS_LO12_NC, code (A64.Mem (A64.LDRX, 17, A64.Off (16, 0))), slot);
                   Binary.setU32LE (image, at + 8, code (A64.Br 17));
                   Binary.setU32LE (image, at + 12, code A64.Nop)
                 end
               else
                 (putInt (image, at, 0xff, 1); putInt (image, at + 1, 0x25, 1); put (image, at + 2, IntInf.- (slot, addrAt (at + 6)), 4);
                  putInt (image, at + 6, 0x66, 1); putInt (image, at + 7, 0x90, 1))
             end)
          pltEntries

      (* the relocations *)
      val min32 = IntInf.~ (IntInf.pow (I 2, 31))
      val max32 = IntInf.- (IntInf.pow (I 2, 31), I 1)
      fun apply (oi, r as {si, offset, typ, sym = j, addend} : rel) =
        let
          val (k, o') = valOf (placeOf (oi, si))
          val at = Array.sub (ooff, k) + o' + offset
          val t = targetOf (oi, j)
          fun w32 (at, v) =
            if IntInf.< (v, min32) orelse IntInf.> (v, max32) then
              err (#name (obj oi) ^ ": " ^ relocName typ ^ " out of range at " ^ IntInf.toString (addrAt at))
            else put (image, at, v, 4)
          (* the distance of a place, with the addend added, from a field at an offset of the file *)
          fun from (at, v) = w32 (at, IntInf.- (IntInf.+ (v, addend), addrAt at))
          fun slot () = IntInf.+ (gotAddr, I (8 * got t))
          (* a thread-local variable's offset from the thread's pointer *)
          fun threadOffset () = IntInf.+ (IntInf.- (IntInf.- (valueOf t, addrAt (!tlsStart)), I threadBias), addend)
          fun word () =
            case t of
              TImport k => looked := (addrAt at, #word types, dynSym k, addend) :: !looked
            | _ => addressAt (at, t, IntInf.+ (valueOf t, addend))
          fun distance64 () = put (image, at, IntInf.- (IntInf.+ (valueOf t, addend), addrAt at), 8)
          fun field v = Binary.setU32LE (image, at, A64.relocate (valOf (A64.fixkindOfCode typ), Binary.getU32LEArr (image, at), addrAt at, v))
                        handle A64.Encode why => err (#name (obj oi) ^ ": to " ^ #name (symOf (oi, j)) ^ ", " ^ why)
        in
          if arch = A.AArch64 then
            case use typ of
              SOME Word => word ()
            | SOME Slot => field (IntInf.+ (slot (), addend))
            | SOME Thread => field (threadOffset ())
            | _ => if typ = A64.fixkindCode A64.PREL64 then distance64 () else field (IntInf.+ (valueOf t, addend))
          else if typ = R_PC32 orelse typ = R_PLT32 then from (at, valueOf t)
          else if use typ = SOME Slot then
            (case gotWay (oi, r, t) of
               Through => from (at, slot ())
             | Lea => (putInt (image, at - 2, 0x8D, 1); from (at, valueOf t))
             | Call => (putInt (image, at - 2, 0x67, 1); putInt (image, at - 1, 0xE8, 1); from (at, valueOf t))
             | Jmp => (putInt (image, at - 2, 0xE9, 1); from (at - 1, valueOf t); putInt (image, at + 3, 0x90, 1)))
          else if typ = R_64 then word ()
          else if typ = R_PC64 then distance64 ()
          else (* R_TPOFF32 *) w32 (at, threadOffset ())
        end
      val () = appRelas apply
      (* those of the debug sections: an address, a place in a debug section
         or a thread-local variable's place in its block; 0 for what is not
         in the executable (a dropped section's, a shared library's) *)
      val maxU32 = IntInf.- (IntInf.pow (I 2, 32), I 1)
      val () =
        appDebugRelas
          (fn (oi, (k, o'), {si, offset, typ, sym = j, addend} : rel) =>
             let
               val u = case debugUse typ of
                         SOME u => u
                       | NONE => err (#name (obj oi) ^ ": relocation " ^ relocName typ ^ " in a debug section is not supported")
               val rwidth = case u of Address => 8 | Offset => 4 | BlockPlace size => size
               val () = checkBounds (oi, si, offset, rwidth)
               val at = Array.sub (debugOff, k) + o' + offset
               fun definedAt (o'', j') =
                 let val s = symOf (o'', j')
                 in
                   if #shndx s = E.shnAbs then SOME (#value s)
                   else
                     case debugPlaceOf (o'', #shndx s) of
                       SOME (_, d) => SOME (IntInf.+ (I d, if #symType s = E.SttSection then zero else #value s))
                     | NONE => (case placeOf (o'', #shndx s) of SOME _ => SOME (defValue (o'', j')) | NONE => NONE)
                 end
               val value = case targetOf (oi, j) of TDef d => definedAt d | _ => NONE
               val v = case value of SOME s => IntInf.+ (s, addend) | NONE => zero
             in
               if typ >= 0 andalso typ < Array.length typeCounts then Array.update (typeCounts, typ, Array.sub (typeCounts, typ) + 1) else ();
               nrel := !nrel + 1;
               case u of
                 Address => put (image, at, v, 8)
               | Offset =>
                   if IntInf.< (v, zero) orelse IntInf.> (v, maxU32) then err (#name (obj oi) ^ ": " ^ relocName typ ^ " out of range in a debug section")
                   else put (image, at, v, 4)
               | BlockPlace size =>
                   let val d = if isSome value then IntInf.- (v, addrAt (!tlsStart)) else zero
                   in
                     if size = 4 andalso (IntInf.< (d, min32) orelse IntInf.> (d, maxU32)) then
                       err (#name (obj oi) ^ ": " ^ relocName typ ^ " out of range in a debug section")
                     else put (image, at, d, size)
                   end
             end)

      (* .interp *)
      val () = putVec (image, out ".interp", Byte.stringToBytes interp)
      (* .note.gnu.property: what every object of the link keeps to *)
      val () =
        if propertySize = 0 then ()
        else
          let val b = ByteBuf.new 32
          in
            List.app (fn w => ByteBuf.pushU32LE (b, w)) [0w4, 0w16, Word32.fromInt ntGnuProperty];
            ByteBuf.pushString (b, "GNU\000");
            List.app (fn w => ByteBuf.pushU32LE (b, w)) [featureAnd, 0w4, feature1, 0w0];
            putVec (image, out ".note.gnu.property", ByteBuf.toVector b)
          end
      (* .gnu.hash, of what the executable gives the libraries: nothing *)
      val () =
        let val b = ByteBuf.new 28
        in
          (* a bucket, the first symbol that is found by it, a word of the filter and its shift; the word; the bucket *)
          List.app (fn n => ByteBuf.pushU32LE (b, Word32.fromInt n)) [1, ndyn, 1, 0, 0, 0, 0];
          putVec (image, out ".gnu.hash", ByteBuf.toVector b)
        end
      (* .dynsym: the imports, undefined *)
      val () =
        dynApp
          (fn (i, k) =>
             putVec (image, out ".dynsym" + 24 * (i + 1),
                     E.encodeSymbol (width, order)
                       {nameOff = Vector.sub (dynNames, i + 1), bind = E.StbGlobal,
                        symType = if #function (Vector.sub (imports, k)) then E.SttFunc else E.SttObject,
                        visibility = E.StvDefault, shndx = 0, value = zero, size = zero}))
          dynSyms
      (* .dynstr, .gnu.version, .gnu.version_r *)
      val () = putVec (image, out ".dynstr", ByteBuf.toVector dynstr)
      val () = putVec (image, out ".gnu.version", E.encodeVersionSymbols order versyms)
      val () = if List.null verLibs then () else putVec (image, out ".gnu.version_r", E.encodeVersionNeeds order verNeeds)
      (* .rela.dyn: the relative ones first, then those looked up *)
      val nrelative = List.length (!relative)
      val () = if nrelative + List.length (!looked) = nrela then () else err "relocations miscounted"
      fun rela ((at, typ, sym, add), o') =
        (putVec (image, o', E.encodeRela (width, order) {offset = at, symIndex = sym, rawType = typ, addend = add}); o' + 24)
      val _ = List.foldl rela
                (List.foldl (fn ((at, v), o') => rela ((at, #relative types, 0, v), o')) (if nrela > 0 then out ".rela.dyn" else 0)
                            (List.rev (!relative)))
                (List.rev (!looked))
      (* .dynamic *)
      val _ = List.foldl (fn ((tag, sec, n), o') =>
                             (putVec (image, o', E.encodeDynamicEntry (width, order)
                                                   {tag = tag, value = case sec of SOME nm => addrOfOut nm | NONE => I n});
                              o' + 16))
                         (out ".dynamic") (dynEntries @ [(E.dtRelacount, NONE, nrelative), (E.dtNull, NONE, 0)])
      (* .eh_frame_hdr: .eh_frame's place and the count of descriptions, then
         where each begins and its place, by where it begins, as distances
         from the table (.eh_frame's terminator is already zero) *)
      val () =
        if nframes = 0 then ()
        else
          let
            val hdr = out ".eh_frame_hdr" and eh = out ".eh_frame"
            fun s32 at = Word32.toLargeIntX (Binary.getU32LEArr (image, at))
            fun begins at = IntInf.+ (I (at + 8), s32 (at + 8))
            fun lastOnly ((a as (b, _)) :: (rest as (b', _) :: _)) =
                  if b = b' then lastOnly rest else a :: lastOnly rest
              | lastOnly xs = xs
            val table = lastOnly
                          (ListSort.sort (fn ((a, p), (b, q)) => case IntInf.compare (a, b) of EQUAL => Int.compare (p, q) | c => c)
                            (List.tabulate (nframes, fn i => let val at = eh + dynSub (frames, i) in (begins at, at) end)))
            fun putS32 (at, v) =
              if IntInf.< (v, min32) orelse IntInf.> (v, max32) then err ".eh_frame_hdr out of range"
              else put (image, at, v, 4)
          in
            putInt (image, hdr, 1, 1);
            putInt (image, hdr + 1, 0x1B, 1); putInt (image, hdr + 2, 0x03, 1); putInt (image, hdr + 3, 0x3B, 1);
            putS32 (hdr + 4, IntInf.- (I eh, I (hdr + 4)));
            putInt (image, hdr + 8, List.length table, 4);
            ignore (List.foldl (fn ((b, at), o') =>
                                  (putS32 (o', IntInf.- (b, I hdr)); putS32 (o' + 4, IntInf.- (I at, I hdr)); o' + 8))
                               (hdr + 12) table)
          end

      (* ------------------------------------------- headers and the file *)
      val entryAddr =
        case StringTable.find (gt, entry) of
          SOME (GObj x) => defValue x
        | _ => err ("no entry symbol " ^ entry)
      val rw = Word32.orb (E.pfR, E.pfW)
      val phs = ref 0
      fun phdr (pType, flags, offset, filesz, memsz, align) =
        (putVec (image, 64 + 56 * !phs,
                 E.encodeProgramHeader (width, order)
                   {pType = pType, flags = flags, offset = I offset, vaddr = addrAt offset, paddr = addrAt offset,
                    filesz = I filesz, memsz = I memsz, align = I align});
         phs := !phs + 1)
      fun phOut (pType, flags, nm, align) = phdr (pType, flags, out nm, sz nm, sz nm, align)
      val () = phdr (E.ptPhdr, E.pfR, 64, 56 * nph, 56 * nph, 8)
      val () = phOut (E.ptInterp, E.pfR, ".interp", 1)
      (* a segment from one segment's start to another's end *)
      fun load (pType, flags, a, b, align) =
        let val s = Array.sub (segStart, a)
        in phdr (pType, flags, s, Array.sub (segEnd, b) - s, Array.sub (segMemEnd, b) - s, align) end
      val () = load (E.ptLoad, E.pfR, 0, 0, Array.sub (segAlign, 0))
      val () = load (E.ptLoad, Word32.orb (E.pfR, E.pfX), 1, 1, Array.sub (segAlign, 1))
      val () = load (E.ptLoad, E.pfR, 2, 2, Array.sub (segAlign, 2))
      val () = load (E.ptLoad, rw, 3, 4, rwAlign)
      val () = phOut (E.ptDynamic, rw, ".dynamic", 8)
      val () = if propertySize = 0 then ()
               else (phOut (E.ptNote, E.pfR, ".note.gnu.property", 8); phOut (E.ptGnuProperty, E.pfR, ".note.gnu.property", 8))
      val () = phOut (E.ptNote, E.pfR, ".note.gnu.build-id", 4)
      val () = if nframes > 0 then phOut (E.ptGnuEhFrame, E.pfR, ".eh_frame_hdr", 4) else ()
      val () = putVec (image, 64 + 56 * !phs,
                       E.encodeProgramHeader (width, order)
                         {pType = E.ptGnuStack, flags = rw, offset = zero, vaddr = zero, paddr = zero, filesz = zero,
                          memsz = zero, align = I 16})
      val () = phs := !phs + 1
      (* read-only once relocated: to the page the data begin on *)
      val () = let val s = Array.sub (segStart, 3) val n = Array.sub (segStart, 4) - s
               in phdr (E.ptGnuRelro, E.pfR, s, n, n, 1) end
      val () = if hasTls then phdr (E.ptTls, E.pfR, !tlsStart, !tlsFileEnd - !tlsStart, !tlsMemEnd - !tlsStart, !tlsAlign)
               else ()
      val () = if !phs = nph then () else err "program headers miscounted"
      (* section headers, after the image: the present sections, .shstrtab *)
      val () = putVec (image, shstrOff, ByteBuf.toVector shstr)
      fun shTyp nm =
        case nm of
          ".gnu.hash" => E.shtGnuHash | ".dynsym" => E.shtDynsym | ".dynstr" => E.shtStrtab
        | ".gnu.version" => E.shtGnuVersym | ".gnu.version_r" => E.shtGnuVerneed | ".rela.dyn" => E.shtRela
        | ".dynamic" => E.shtDynamic | ".bss" => E.shtNobits | ".tbss" => E.shtNobits
        | ".init_array" => E.shtInitArray | ".fini_array" => E.shtFiniArray
        | ".eh_frame" => unwind
        | _ => if String.isPrefix ".note" nm then E.shtNote else E.shtProgbits
      fun shFlags (nm, seg) =
        IntInf.+ (IntInf.+ (IntInf.+ (E.shfAlloc, if seg = 1 then E.shfExecInstr else zero),
                            if seg >= 3 then E.shfWrite else zero),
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
                     ".gnu.hash" => (dynsymSh, 0, 0) | ".dynsym" => (dynstrSh, 1, 24) | ".gnu.version" => (dynsymSh, 0, 2)
                   | ".gnu.version_r" => (dynstrSh, List.length verLibs, 0) | ".rela.dyn" => (dynsymSh, 0, 24)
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
                             size = I (dynSub (debugSize, k)), link = 0, info = 0, addrAlign = I (dynSub (debugAlign, k)),
                             entSize = zero})) (debugIx, debugNamesAt)
      val () = sh (nsh - 3, {nameOff = symtabName, shType = E.shtSymtab, flags = zero, addr = zero, offset = I symtabOff,
                             size = I (ByteBuf.length symtab), link = nsh - 2, info = nlocal, addrAlign = I 8, entSize = I 24})
      val () = sh (nsh - 2, {nameOff = strtabName, shType = E.shtStrtab, flags = zero, addr = zero, offset = I strtabOff,
                             size = I (ByteBuf.length strtab), link = 0, info = 0, addrAlign = I 1, entSize = zero})
      val () = sh (nsh - 1, {nameOff = shstrName, shType = E.shtStrtab, flags = zero, addr = zero, offset = I shstrOff,
                             size = I (ByteBuf.length shstr), link = 0, info = 0, addrAlign = I 1, entSize = zero})
      (* the ELF header *)
      val () = putVec (image, 0,
                       E.encodeHeader {width = width, endian = order, osAbi = 0, abiVersion = 0,
                                       elfType = E.EtDyn,
                                       arch = arch, machine = number, entry = entryAddr, phoff = I 64, shoff = I shoff,
                                       flags = 0w0, phnum = nph, shnum = nsh, shstrndx = nsh - 1})
      (* .note.gnu.build-id: a hash of what the file is made of, the inputs
         (one that comes with its digest by that), and of its headers, which
         say how. Not of the file, whose larger part is the runtime's, the
         same in every executable. *)
      val () =
        let
          fun table (off, len) = Word8ArraySlice.vector (Word8ArraySlice.slice (image, off, SOME len))
          val hg = List.foldl (fn ({bytes, digest, ...} : input, hg) =>
                                 hash (case digest of SOME d => Byte.stringToBytes d | NONE => bytes, hg)) (0w0 : Word32.word, 0w0 : Word32.word) inputs
          val (h, g) = hash (table (shoff, 64 * nsh), hash (table (0, headerEnd), hg))
          val b = ByteBuf.new buildIdSize
        in
          List.app (fn w => ByteBuf.pushU32LE (b, w)) [h, g];
          putVec (image, out ".note.gnu.build-id", E.encodeNote {name = "GNU", noteType = 0w3, desc = ByteBuf.toVector b})
        end
    in
      (Word8Array.vector image,
       {objects = nobjs, members = members, relocations = !nrel, relaxed = !nrelaxed, imports = ndyn - 1,
        pltEntries = nplt, gotSlots = ngot, dynamicRelocations = nrela, relativeRelocations = nrelative,
        frames = nframes, outputBytes = total, textBytes = sz ".text", symbols = ByteBuf.length symtab div 24 - 1,
        debugBytes = debugEnd - fileEnd, relocationTypes = Array.foldri (fn (t, n, l) => if n = 0 then l else (relocName t, n) :: l) [] typeCounts})
    end

  fun link args = link' args handle Refused m => raise Error m | Overflow => raise Error tooLarge   (* an int of 31 bits or 32 *)
end
