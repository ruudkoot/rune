(* The linker of Windows executables (pe_link_sig.sml), on BinfmtPe and
   BinfmtAr: objects read, symbols resolved (objects first, archives until
   nothing more is pulled, then the linker's own names and the imports),
   the sections joined in groups and laid out, the relocations applied and
   the file made, its records by BinfmtPe's encoders. An address here is
   the distance from the image's base (an RVA), an int.

   Implements: PE_LINK *)
structure PeLink :> PE_LINK =
struct
  structure P = BinfmtPe
  open LinkBase

  exception Error of string

  type input = {name : string, bytes : Word8Vector.vector, made : bool}
  type import = {name : string, function : bool, dll : string, export : string}
  type table = {entry : string, imports : import list}
  type stats = {objects : int, members : int, relocations : int, imports : int, dlls : int, stubs : int, dropped : int,
                baseRelocations : int, unwindEntries : int, outputBytes : int, textBytes : int, symbols : int, debugBytes : int,
                relocationTypes : (string * int) list}

  (* the base mingw's linker gives a 64-bit console program *)
  val imageBase = IntInf.* (IntInf.fromInt 5, IntInf.pow (IntInf.fromInt 2, 30))

  (* ---- the groups: what the output's sections are made of, in their order ----
     A group is the input sections of one kind, joined; an output section one
     or more of them. The stubs, the import tables and the base relocations
     are the linker's own. *)
  val code = Word32.orb (P.scnCntCode, Word32.orb (P.scnMemExecute, P.scnMemRead))
  val readOnly = Word32.orb (P.scnCntInitializedData, P.scnMemRead)
  val writable = Word32.orb (readOnly, P.scnMemWrite)
  val zeros = Word32.orb (P.scnCntUninitializedData, Word32.orb (P.scnMemRead, P.scnMemWrite))
  val discardable = Word32.orb (readOnly, P.scnMemDiscardable)
  val outputs =
    [(".text", code), (".rdata", readOnly), (".pdata", readOnly), (".xdata", readOnly), (".data", writable), (".idata", readOnly),
     (".CRT", readOnly), (".tls", writable), (".bss", zeros), (".jit", zeros), (".reloc", discardable)]
  val pseudo = ".rdata_runtime_pseudo_reloc"
  val groups =
    [(".text", ".text"), ("stubs", ".text"), (".rdata", ".rdata"), (".ctors", ".rdata"), (".dtors", ".rdata"), (pseudo, ".rdata"),
     (".pdata", ".pdata"), (".xdata", ".xdata"), (".data", ".data"), (".idata", ".idata"), (".CRT", ".CRT"), (".tls", ".tls"),
     (".bss", ".bss"), (".jit", ".jit"), (".reloc", ".reloc")]

  (* What an input section goes to: a group and what orders it there (the
     name's part from its `$` on, sections without one first and otherwise
     in the inputs' order), a debug section, or nothing. *)
  datatype way = Group of string * string | Debug | Nowhere
  fun wayOf (name, flags) =
    let
      fun of' p = name = p orelse String.isPrefix (p ^ "$") name orelse String.isPrefix (p ^ ".") name
      val suffix = Substring.string (#2 (Substring.splitl (fn c => c <> #"$") (Substring.full name)))
      fun set bit = Word32.andb (flags, bit) <> 0w0
    in
      if set P.scnLnkRemove orelse set P.scnLnkInfo then Nowhere
      else if String.isPrefix ".debug_" name then Debug
      else if name = pseudo then Group (pseudo, "")
      else if of' ".CRT" then Group (".CRT", name)
      else if of' ".tls" then Group (".tls", name)
      else if of' ".ctors" then Group (".ctors", name)
      else if of' ".dtors" then Group (".dtors", name)
      else if of' ".idata" orelse of' ".edata" orelse of' ".rsrc" then
        err ("a section " ^ name ^ ", which this linker has no use for (what is imported is in its table)")
      else
        case List.find of' [".text", ".rdata", ".pdata", ".xdata", ".data", ".bss", ".jit"] of
          SOME g => Group (g, suffix)
        | NONE =>
            if set P.scnMemDiscardable then Nowhere
            else if set P.scnCntCode orelse set P.scnMemExecute then Group (".text", suffix)
            else if set P.scnCntUninitializedData then Group (".bss", suffix)
            else if set P.scnMemWrite then Group (".data", suffix)
            else Group (".rdata", suffix)
    end

  (* the names a linker defines: a group's beginning, or its end, or the
     image's (the scripts of mingw's linker) *)
  datatype own = Base | Start of string | Stop of string
  val owned =
    [("__image_base__", Base), ("__ImageBase", Base),
     ("__CTOR_LIST__", Start ".ctors"), ("___CTOR_LIST__", Start ".ctors"),
     ("__DTOR_LIST__", Start ".dtors"), ("___DTOR_LIST__", Start ".dtors"),
     ("__RUNTIME_PSEUDO_RELOC_LIST__", Start pseudo), ("___RUNTIME_PSEUDO_RELOC_LIST__", Start pseudo),
     ("__RUNTIME_PSEUDO_RELOC_LIST_END__", Stop pseudo), ("___RUNTIME_PSEUDO_RELOC_LIST_END__", Stop pseudo),
     ("__data_start__", Start ".data"), ("__data_end__", Stop ".data"),
     ("__bss_start__", Start ".bss"), ("__bss_end__", Stop ".bss"),
     ("___tls_start__", Start ".tls"), ("__tls_start__", Start ".tls"), ("___tls_end__", Stop ".tls"), ("__tls_end__", Stop ".tls")]

  (* x86-64 relocation types: an address of 64 bits, of 32, from the
     image's base, from the field's end (REL32_1 to 5: 1 to 5 bytes past
     it), a section's number, a place in its section *)
  val ADDR64 = 1 val ADDR32 = 2 val ADDR32NB = 3 val REL32 = 4 val REL32_5 = 9 val SECTION = 10 val SECREL = 11
  fun isRelative t = t >= REL32 andalso t <= REL32_5
  fun relocName t =
    if t = ADDR64 then "ADDR64" else if t = ADDR32 then "ADDR32" else if t = ADDR32NB then "ADDR32NB" else if t = REL32 then "REL32"
    else if isRelative t then "REL32_" ^ Int.toString (t - REL32) else if t = SECTION then "SECTION"
    else if t = SECREL then "SECREL" else Int.toString t

  fun table text : table =
    let
      fun line (l, r as {entry, imports}) =
        case String.tokens Char.isSpace l of
          [] => r
        | ["entry", e] => {entry = SOME e, imports = imports}
        | w :: ws =>
            let
              fun import (name, dll, export) =
                {entry = entry, imports = {name = name, function = w = "import", dll = dll, export = export} :: imports}
            in
              if String.isPrefix "#" w orelse w = "digest" then r
              else
                case (w = "import" orelse w = "data", ws) of
                  (true, [name, dll]) => import (name, dll, name)
                | (true, [name, dll, export]) => import (name, dll, export)
                | _ => raise Error ("a line not understood: " ^ l)
            end
      val {entry, imports} = List.foldl line {entry = NONE, imports = []} (String.fields (fn c => c = #"\n") text)
    in
      case entry of NONE => raise Error "no symbol to begin at (entry)" | SOME e => {entry = e, imports = List.rev imports}
    end

  type obj = {name : string, secs : P.section vector, syms : P.symbol option vector, rels : P.relocation list, kept : bool array}

  (* a name: defined in an object (its symbol), undefined, weakly so (the
     symbol that stands in for it where nothing defines it, and whether an
     object asks for more than that, for which the archives are searched),
     imported (its slot, or the function by a stub) or the linker's own *)
  datatype gsym = GObj of int * int | GUndef | GWeak of (int * int) * bool | GSlot of int | GStub of int | GOwn of own
  datatype tgt = TDef of int * int | TSlot of int | TStub of int | TOwn of own | TNone

  val external = 2 val static = 3 val weakExternal = 105

  fun link' {inputs, table = {entry, imports} : table, debug} : Word8Vector.vector * stats =
    let
      (* ------------------------------------------------------------ inputs *)
      val objs = dyn ()
      val gt : gsym StringTable.table = StringTable.new 8192
      val names = dyn ()
      fun obj i : obj = dynSub (objs, i)
      fun symOf (oi, j) : P.symbol =
        let val syms = #syms (obj oi)
        in case if j >= 0 andalso j < Vector.length syms then Vector.sub (syms, j) else NONE of
             SOME s => s
           | NONE => err (#name (obj oi) ^ ": a relocation of no symbol")
        end
      fun setG (name, g) =
        (case StringTable.find (gt, name) of NONE => ignore (dynPush (names, name)) | SOME _ => ();
         StringTable.insert (gt, name, g))
      (* the COMDAT sections kept, by the name each is found by *)
      val comdats : unit StringTable.table = StringTable.new 256
      val dropped = ref 0

      fun addObject (name, bytes, made) =
        let
          val p = P.parse (limits (name, bytes, made)) bytes handle BinfmtError.Error d => err (name ^ ": " ^ BinfmtError.toString d)
          val () = if #kind (#coff p) = P.CoffObject andalso #arch (#coff p) = BinfmtArch.X86_64 then ()
                   else err (name ^ ": not an object of x86-64")
          val secs = Vector.fromList (#sections p)
          val nsecs = Vector.length secs
          val nsymsIn = if List.null (#symbols p) then 0 else #numberOfSymbols (#coff p)
          val syms = Array.array (nsymsIn, NONE)
          val () = List.app (fn s : P.symbol =>
                               if #index s >= 0 andalso #index s < nsymsIn then Array.update (syms, #index s, SOME s)
                               else err (name ^ ": symbol index out of range")) (#symbols p)
          val kept = Array.array (nsecs, true)
          (* the COMDAT sections: each one's own symbol says how it is
             picked, and the first external symbol of it after that is its name *)
          val picks = Array.array (nsecs, NONE : P.selection option)
          val named = Array.array (nsecs, false)
          val () =
            List.app
              (fn s : P.symbol =>
                 let val si = #sectionNumber s - 1
                 in
                   if si < 0 orelse si >= nsecs
                      orelse Word32.andb (#characteristics (Vector.sub (secs, si)), P.scnLnkComdat) = 0w0 then ()
                   else
                     case (Array.sub (picks, si), P.comdat s) of
                       (NONE, SOME pick) => Array.update (picks, si, SOME pick)
                     | (SOME pick, _) =>
                         if Array.sub (named, si) orelse #storageClass s <> external then ()
                         else
                           (Array.update (named, si, true);
                            case pick of
                              P.Associative _ => ()
                            | _ =>
                                if isSome (StringTable.find (comdats, #name s)) then
                                  if pick = P.NoDuplicates then err ("symbol " ^ #name s ^ " defined twice, again in " ^ name)
                                  else (Array.update (kept, si, false); dropped := !dropped + 1)
                                else StringTable.insert (comdats, #name s, ()))
                     | _ => ()
                 end)
              (#symbols p)
          (* a section that goes with another is kept where that is (transitive) *)
          val () =
            let
              fun pass () =
                let val changed = ref false
                in
                  Array.appi (fn (si, SOME (P.Associative n)) =>
                                  if Array.sub (kept, si) andalso n >= 1 andalso n <= nsecs andalso not (Array.sub (kept, n - 1))
                                  then (Array.update (kept, si, false); dropped := !dropped + 1; changed := true) else ()
                               | _ => ()) picks;
                  if !changed then pass () else ()
                end
            in pass () end
          val oi = dynPush (objs, {name = name, secs = secs, syms = Array.vector syms, rels = #relocations p, kept = kept})
        in
          List.app
            (fn s : P.symbol =>
               let val nm = #name s val j = #index s
               in
                 if #storageClass s = weakExternal then
                   (case (P.weakDefault s, StringTable.find (gt, nm)) of
                      (NONE, _) => err (name ^ ": the weak symbol " ^ nm ^ " with no default")
                    | (SOME d, NONE) => setG (nm, GWeak ((oi, d), false))
                    | (SOME d, SOME GUndef) => setG (nm, GWeak ((oi, d), true))
                    | _ => ())
                 else if #storageClass s <> external then ()
                 else if #sectionNumber s = 0 then
                   if #value s <> 0w0 then err (name ^ ": COMMON symbol " ^ nm)
                   else
                     (case StringTable.find (gt, nm) of
                        NONE => setG (nm, GUndef)
                      | SOME (GWeak (d, _)) => setG (nm, GWeak (d, true))
                      | _ => ())
                 else if #sectionNumber s > nsecs then err (name ^ ": symbol " ^ nm ^ " in missing section " ^ Int.toString (#sectionNumber s))
                 else if #sectionNumber s > 0 andalso not (Array.sub (kept, #sectionNumber s - 1)) then ()
                 else
                   case StringTable.find (gt, nm) of
                     SOME (GObj (oi', _)) => err ("symbol " ^ nm ^ " defined in " ^ #name (obj oi') ^ " and " ^ name)
                   | _ => setG (nm, GObj (oi, j))
               end)
            (#symbols p)
        end

      val () = setG (entry, GUndef)
      val archives =
        List.rev (List.foldl (fn ({name, bytes, made} : input, acc) =>
                                if BinfmtAr.isArchive bytes then archive (name, bytes) :: acc else (addObject (name, bytes, made); acc)) [] inputs)
      (* (the linker's own names are not looked for: libgcc has an empty
         __CTOR_LIST__ for linkers that define none) *)
      fun isOwn nm = List.exists (fn (n, _) => n = nm) owned
      val members = pull (archives, fn nm => case StringTable.find (gt, nm) of
                                               SOME GUndef => not (isOwn nm)
                                             | SOME (GWeak (_, wanted)) => wanted
                                             | _ => false, fn (name, bytes) => addObject (name, bytes, false))

      (* what is left undefined: a name of the linker's, an import's slot
         (__imp_NAME) or the import itself, or a weak one's default *)
      val imports = Vector.fromList imports
      val importIx : int StringTable.table = StringTable.new 512
      val () = Vector.appi (fn (k, {name, ...} : import) =>
                              case StringTable.find (importIx, name) of
                                NONE => StringTable.insert (importIx, name, k)
                              | SOME _ => err ("imported twice: " ^ name)) imports
      val missing = ref []
      val () =
        dynApp
          (fn (_, nm) =>
             let
               fun settle none =
                 case List.find (fn (n, _) => n = nm) owned of
                   SOME (_, own) => setG (nm, GOwn own)
                 | NONE =>
                     case (if String.isPrefix "__imp_" nm then StringTable.find (importIx, String.extract (nm, 6, NONE)) else NONE,
                           StringTable.find (importIx, nm)) of
                       (SOME k, _) => setG (nm, GSlot k)
                     | (_, SOME k) =>
                         if #function (Vector.sub (imports, k)) then setG (nm, GStub k)
                         else err ("the data " ^ nm ^ " of a DLL, reached directly (it is __imp_" ^ nm ^ ")")
                     | _ => none ()
             in
               case StringTable.find (gt, nm) of
                 SOME GUndef => settle (fn () => missing := nm :: !missing)
               | SOME (GWeak _) => settle (fn () => ())
               | _ => ()
             end)
          names
      val () = case List.rev (!missing) of
                 [] => ()
               | [nm] => err ("undefined symbol " ^ nm)
               | nms => err ("undefined symbols " ^ String.concatWith ", " nms)

      val nobjs = dynLen objs
      fun targetOf (oi, j) =
        let
          fun go (oi, j, left) =
            let val s = symOf (oi, j)
            in
              if #storageClass s <> external andalso #storageClass s <> weakExternal then TDef (oi, j)
              else
                case StringTable.find (gt, #name s) of
                  SOME (GObj d) => TDef d
                | SOME (GWeak ((o', d), _)) => if left = 0 then err ("the weak symbol " ^ #name s ^ " stands in for itself") else go (o', d, left - 1)
                | SOME (GSlot k) => TSlot k
                | SOME (GStub k) => TStub k
                | SOME (GOwn own) => TOwn own
                | _ => TNone
            end
        in go (oi, j, 16) end

      (* -------------------------------------------------- the groups *)
      val gnames = Vector.fromList (List.map #1 groups)
      val ngroups = Vector.length gnames
      val groupIxTable : int StringTable.table = StringTable.new 32
      val () = Vector.appi (fn (i, nm) => StringTable.insert (groupIxTable, nm, i)) gnames
      fun groupIndex nm = case StringTable.find (groupIxTable, nm) of SOME i => i | NONE => err nm
      val gsize = Array.array (ngroups, 0)
      val galign = Array.array (ngroups, 1)
      val grva = Array.array (ngroups, 0)
      val parts : (string * int * int) list array = Array.array (ngroups, [])   (* its order, object, section; newest first *)
      val debugNames = dyn ()
      val debugParts = dyn ()
      val debugIxTable : int StringTable.table = StringTable.new 32
      fun debugIndex nm =
        case StringTable.find (debugIxTable, nm) of
          SOME k => k
        | NONE =>
            let val k = dynPush (debugNames, nm)
            in ignore (dynPush (debugParts, [] : (int * int) list)); StringTable.insert (debugIxTable, nm, k); k end
      val () =
        dynApp
          (fn (oi, {name, secs, kept, ...} : obj) =>
             Vector.appi
               (fn (si, s : P.section) =>
                  if not (Array.sub (kept, si)) then ()
                  else
                    case wayOf (#name s, #characteristics s) handle Refused m => err (name ^ ": " ^ m) of
                      Group (g, order) => let val k = groupIndex g in Array.update (parts, k, (order, oi, si) :: Array.sub (parts, k)) end
                    | Debug => if debug then let val k = debugIndex (#name s) in dynUpdate (debugParts, k, (oi, si) :: dynSub (debugParts, k)) end
                               else ()
                    | Nowhere => ()) secs)
          objs
      (* each section's place: its group and its offset there; or in a debug section *)
      datatype place = At of int * int | InDebug of int * int | Dropped
      val places = Vector.tabulate (nobjs, fn oi => Array.array (Vector.length (#secs (obj oi)), Dropped))
      fun placeOf (oi, si) = let val a = Vector.sub (places, oi) in if si >= 0 andalso si < Array.length a then Array.sub (a, si) else Dropped end
      fun sectionOf (oi, si) = Vector.sub (#secs (obj oi), si)
      val pdataIx = groupIndex ".pdata"
      val ctorsIx = groupIndex ".ctors" val dtorsIx = groupIndex ".dtors"
      (* the lists of constructors and destructors: a word of ~1, the
         addresses, a word of 0 *)
      val () = List.app (fn k => (Array.update (gsize, k, 8); Array.update (galign, k, 8))) [ctorsIx, dtorsIx]
      val () =
        Array.appi
          (fn (k, ps) =>
             List.app
               (fn (_, oi, si) =>
                  let
                    val s = sectionOf (oi, si)
                    (* .pdata entries are contiguous 12-byte structs (4-byte aligned);
                       .ctors/.dtors are contiguous 8-byte pointers with no null gaps *)
                    val al =
                      if k = pdataIx then 4
                      else if k = ctorsIx orelse k = dtorsIx then 8
                      else P.sectionAlign (#characteristics s)
                    val off = alignUp (Array.sub (gsize, k), al)
                  in
                    if k = pdataIx andalso #sizeOfRawData s mod 12 <> 0
                    then err (#name (obj oi) ^ ": unwind entries of another size") else ();
                    Array.update (Vector.sub (places, oi), si, At (k, off));
                    Array.update (gsize, k, off + #sizeOfRawData s);
                    Array.update (galign, k, Int.max (Array.sub (galign, k), al))
                  end)
               (ListSort.sort (fn ((a, _, _), (b, _, _)) => String.compare (a, b)) (List.rev ps)))
          parts
      val () = List.app (fn k => Array.update (gsize, k, Array.sub (gsize, k) + 8)) [ctorsIx, dtorsIx]
      val ndebug = dynLen debugNames
      val debugIx = List.tabulate (ndebug, fn k => k)
      val debugSize = Array.array (ndebug, 0)
      val () =
        List.app (fn k =>
                    List.app (fn (oi, si) =>
                                let val s = sectionOf (oi, si)
                                    val off = alignUp (Array.sub (debugSize, k), P.sectionAlign (#characteristics s))
                                in Array.update (Vector.sub (places, oi), si, InDebug (k, off));
                                   Array.update (debugSize, k, off + #sizeOfRawData s) end)
                             (List.rev (dynSub (debugParts, k)))) debugIx

      (* ------------------------------------------ what the relocations need *)
      (* the relocations of the sections kept, in order, with where they are *)
      fun appRelocations f =
        dynApp
          (fn (oi, {name, rels, ...} : obj) =>
             List.app
               (fn {sectionIndex, virtualAddress, symbolIndex, rawType, ...} : P.relocation =>
                  let val si = sectionIndex - 1
                  in
                    case placeOf (oi, si) of
                      Dropped => ()
                    | place =>
                        let
                          val offset = toInt ("a relocation's offset", Word32.toLargeInt virtualAddress)
                          val width = if rawType = 0 then 0 else if rawType = ADDR64 then 8 else if rawType = SECTION then 2 else 4
                        in
                          if offset > Word8Vector.length (#data (sectionOf (oi, si))) - width then err (name ^ ": a relocation past its section's end")
                          else f (oi, place, offset, rawType, symbolIndex)
                        end
                  end) rels)
          objs
      val nimports = Vector.length imports
      val used = Array.array (nimports, false)
      val stubOf = Array.array (nimports, ~1)
      val stubs = dyn ()
      val typeCounts = Array.array (SECREL + 1, 0)
      val nrel = ref 0
      fun isFixed (TDef d) = #sectionNumber (symOf d) = ~1
        | isFixed TNone = true
        | isFixed _ = false
      val () =
        appRelocations
          (fn (oi, place, _, typ, j) =>
             if typ = 0 then ()
             else
               (if typ < 0 orelse typ > SECREL then
                  err (#name (obj oi) ^ ": relocation " ^ relocName typ ^ " is not supported, to " ^ #name (symOf (oi, j))) else ();
                nrel := !nrel + 1; Array.update (typeCounts, typ, Array.sub (typeCounts, typ) + 1);
                case (place, targetOf (oi, j)) of
                  (At _, TSlot k) => Array.update (used, k, true)
                | (At _, TStub k) =>
                    (Array.update (used, k, true);
                     if Array.sub (stubOf, k) >= 0 then () else Array.update (stubOf, k, dynPush (stubs, k)))
                | _ => ()))
      val nstubs = dynLen stubs
      val stubsIx = groupIndex "stubs"
      val () = (Array.update (gsize, stubsIx, 8 * nstubs); Array.update (galign, stubsIx, 16))

      (* The import tables: for each DLL, in the order the table has them, a
         record of 20 bytes, and one of zeros; its lookup table and, all of
         them together, the slots (the address tables), 8 bytes a function and
         a zero after them; then each function's name, after a hint of 0, and
         the DLLs'. *)
      val dlls : (string * int list) list =
        let
          val names = dyn ()
          val of' : int list StringTable.table = StringTable.new 32
        in
          Vector.appi (fn (k, {dll, ...} : import) =>
                         if not (Array.sub (used, k)) then ()
                         else case StringTable.find (of', dll) of
                                SOME ks => StringTable.insert (of', dll, k :: ks)
                              | NONE => (ignore (dynPush (names, dll)); StringTable.insert (of', dll, [k]))) imports;
          List.tabulate (dynLen names, fn i => let val dll = dynSub (names, i)
                                               in (dll, List.rev (valOf (StringTable.find (of', dll)))) end)
        end
      val ndlls = List.length dlls
      val nused = List.foldl (fn ((_, ks), n) => n + List.length ks) 0 dlls
      val lookupAt = alignUp (20 * (ndlls + 1), 8)
      val slotsAt = lookupAt + 8 * (nused + ndlls)
      val namesAt = slotsAt + 8 * (nused + ndlls)
      val slotOf = Array.array (nimports, ~1)              (* its slot's offset from the first *)
      val idataIx = groupIndex ".idata"
      (* (the names' bytes are made once, their places from namesAt on) *)
      val importNames = ByteBuf.new 4096
      fun importName (s, hint) =
        (ByteBuf.padAlign (importNames, 2);
         let val at = namesAt + ByteBuf.length importNames
         in if hint then ByteBuf.pushU16LE (importNames, 0) else ();
            ByteBuf.pushString (importNames, s); ByteBuf.pushByte (importNames, 0w0); at
         end)
      val (dllPlaces, _) =
        List.foldl (fn ((dll, ks), (acc, at)) =>
                      let
                        val () = ignore (List.foldl (fn (k, at) => (Array.update (slotOf, k, at); at + 8)) at ks)
                        val nms = List.map (fn k => importName (#export (Vector.sub (imports, k)), true)) ks
                        val dllAt = importName (dll, false)
                      in ({at = at, names = nms, dllAt = dllAt} :: acc, at + 8 * (List.length ks + 1)) end) ([], 0) dlls
      val dllPlaces = List.rev dllPlaces
      val () = if nused = 0 then ()
               else (Array.update (gsize, idataIx, namesAt + ByteBuf.length importNames); Array.update (galign, idataIx, 16))

      (* ----------------------------------------------------------- layout *)
      (* the base relocations' places are found with the addresses, and their
         section, whose size they decide, comes after everything loaded *)
      val relocIx = groupIndex ".reloc"
      val outs = Vector.fromList outputs
      fun groupsOf nm = List.mapPartial (fn (k, (_, o')) => if o' = nm then SOME k else NONE)
                                        (ListPair.zip (List.tabulate (ngroups, fn k => k), groups))
      val isZeros = Vector.map (fn (_, flags) => Word32.andb (flags, P.scnCntUninitializedData) <> 0w0) outs
      val at = ref P.sectionAlignment
      (* an output section's groups placed from an address on, and its size *)
      fun placeGroups (ks, rva) =
        List.foldl (fn (k, size) =>
                      let val off = alignUp (size, Array.sub (galign, k))
                      in Array.update (grva, k, rva + off); if Array.sub (gsize, k) = 0 then size else off + Array.sub (gsize, k) end) 0 ks
      val laid = dyn ()                                    (* name, flags, address, size *)
      val groupOut = Array.array (ngroups, ~1)             (* output section index of each group *)
      fun lay (nm, flags, ks) =
        let val rva = !at
            val size = placeGroups (ks, rva)
        in
          if size = 0 then ()
          else
            let val idx = dynPush (laid, (nm, flags, rva, size))
            in List.app (fn k => Array.update (groupOut, k, idx)) ks;
               at := alignUp (rva + size, P.sectionAlignment)
            end
        end
      val () = Vector.app (fn (nm, flags) => if nm = ".reloc" then () else lay (nm, flags, groupsOf nm)) outs
      val () = reaches (!at)

      fun ownValue own =
        case own of
          Base => 0
        | Start g => Array.sub (grva, groupIndex g)
        | Stop g => let val k = groupIndex g in Array.sub (grva, k) + Array.sub (gsize, k) end
      val slotsRva = Array.sub (grva, idataIx) + slotsAt
      (* a symbol's address, NONE in a section not loaded *)
      fun addressOf (oi, j) =
        let val s = symOf (oi, j)
        in
          case placeOf (oi, #sectionNumber s - 1) of
            At (k, off) => SOME (Array.sub (grva, k) + off + toInt ("a symbol's value", Word32.toLargeInt (#value s)))
          | _ => NONE
        end
      fun valueOf (oi, j, t) =
        case t of
          TDef d => (case addressOf d of
                       SOME v => v
                     | NONE => err (#name (obj oi) ^ ": a relocation to " ^ #name (symOf (oi, j)) ^ ", which is in no section of the executable"))
        | TSlot k => slotsRva + Array.sub (slotOf, k)
        | TStub k => Array.sub (grva, stubsIx) + 8 * Array.sub (stubOf, k)
        | TOwn own => ownValue own
        | TNone => 0

      (* the words that hold an address *)
      val moved = dyn ()
      val () =
        appRelocations
          (fn (oi, At (k, off), offset, typ, j) =>
                if typ = ADDR64 andalso not (isFixed (targetOf (oi, j))) then ignore (dynPush (moved, Array.sub (grva, k) + off + offset)) else ()
            | _ => ())
      val nmoved = dynLen moved
      val baseRelocs = P.encodeBaseRelocations (ListSort.sort Int.compare (List.tabulate (nmoved, fn i => dynSub (moved, i))))
      val () = Array.update (gsize, relocIx, Word8Vector.length baseRelocs)
      val () = lay (".reloc", discardable, [relocIx])
      val nloaded = dynLen laid
      val debugRva = Array.array (ndebug, 0)
      val () = List.app (fn k => if Array.sub (debugSize, k) = 0 then ()
                                 else (Array.update (debugRva, k, !at);
                                       ignore (dynPush (laid, (dynSub (debugNames, k), discardable, !at, Array.sub (debugSize, k))));
                                       at := alignUp (!at + Array.sub (debugSize, k), P.sectionAlignment))) debugIx
      val () = reaches (!at)
      val nsecs = dynLen laid
      (* the file: the headers, then each section that has bytes, in units of 512 *)
      val headers = P.imageHeadersSize nsecs
      val rawOf = Array.array (nsecs, (0, 0))              (* its place in the file and its size there *)
      val fileEnd =
        let
          fun go (i, off) =
            if i = nsecs then off
            else
              let val (_, flags, _, size) = dynSub (laid, i)
                  val raw = if Word32.andb (flags, P.scnCntUninitializedData) <> 0w0 then 0 else alignUp (size, P.fileAlignment)
              in Array.update (rawOf, i, (if raw = 0 then 0 else off, raw)); go (i + 1, off + raw) end
        in go (0, headers) end
      (* an address's section, by number, and its place in the file *)
      fun outputAt rva =
        let fun go i = if i = nsecs then err "an address outside the image"
                       else let val (_, _, start, size) = dynSub (laid, i) in if rva >= start andalso rva < start + Int.max (size, 1) then i else go (i + 1) end
        in go 0 end
      fun fileAt rva = let val i = outputAt rva val (_, _, start, _) = dynSub (laid, i) in #1 (Array.sub (rawOf, i)) + (rva - start) end

      (* ------------------------------------------- the symbols, after it *)
      val strtab = ByteBuf.new 65536
      val () = ByteBuf.pushU32LE (strtab, 0w0)
      fun long s = let val i = ByteBuf.length strtab in ByteBuf.pushString (strtab, s); ByteBuf.pushByte (strtab, 0w0); i end
      val symtab = ByteBuf.new 65536
      val nsyms = ref 0
      fun pushSym (nm, value, section, isFun, class) =
        (nsyms := !nsyms + 1;
         ByteBuf.pushBytes (symtab, P.encodeSymbol {name = if size nm <= 8 then P.Short nm else P.Long (long nm),
                                                    value = Word32.fromInt value, section = section, function = isFun, storageClass = class}))
      (* every symbol of a section loaded, but the sections' own; an
         external one once *)
      val () =
        dynApp
          (fn (oi, {syms, ...} : obj) =>
             Vector.appi
               (fn (_, NONE) => ()
                 | (j, SOME (s : P.symbol)) =>
                     if (#storageClass s = external
                         andalso (case StringTable.find (gt, #name s) of SOME (GObj d) => d = (oi, j) | _ => false))
                        orelse (#storageClass s = static andalso Word8Vector.length (#aux s) = 0)
                     then
                       case addressOf (oi, j) of
                         NONE => ()
                       | SOME v =>
                           let val sec = #sectionNumber s - 1
                               val i = case placeOf (oi, sec) of
                                         At (k, _) => if Array.sub (gsize, k) = 0 then ~1 else Array.sub (groupOut, k)
                                       | _ => ~1
                           in if i < 0 then ()
                              else pushSym (#name s, v - #3 (dynSub (laid, i)), i + 1, #symType s = 0x20, #storageClass s) end
                     else ()) syms)
          objs
      val () = dynApp (fn (i, k) => let val rva = Array.sub (grva, stubsIx) + 8 * i val o' = outputAt rva
                                    in pushSym (#name (Vector.sub (imports, k)), rva - #3 (dynSub (laid, o')), o' + 1, true, external) end) stubs
      val sectionNames = List.tabulate (nsecs, fn i => let val nm = #1 (dynSub (laid, i))
                                                       in if size nm <= 8 then nm else "/" ^ Int.toString (long nm) end)
      val () = ByteBuf.setU32LE (strtab, 0, Word32.fromInt (ByteBuf.length strtab))
      val total = fileEnd + ByteBuf.length symtab + ByteBuf.length strtab

      (* -------------------------------------------------------- contents *)
      val image = Word8Array.array (total, 0w0)
      fun copy (oi, si, off) = let val v = #data (sectionOf (oi, si)) in if Word8Vector.length v = 0 then () else putVec (image, off, v) end
      (* where a group's bytes begin in the file, for one that has bytes *)
      val gfile = Array.tabulate (ngroups, fn k => if Array.sub (gsize, k) = 0 orelse Array.sub (grva, k) = 0 then 0 else fileAt (Array.sub (grva, k)))
      fun hasBytes k = Array.sub (gsize, k) > 0 andalso Array.sub (gfile, k) > 0
      val () =
        Array.appi (fn (k, ps) => List.app (fn (_, oi, si) =>
                                              case placeOf (oi, si) of
                                                At (_, off) =>
                                                  if Word8Vector.length (#data (sectionOf (oi, si))) = 0 then ()
                                                  else if hasBytes k then copy (oi, si, Array.sub (gfile, k) + off)
                                                  else err (#name (obj oi) ^ ": bytes in a section of none")
                                              | _ => ()) ps) parts
      val dfile = Array.tabulate (ndebug, fn k => if Array.sub (debugSize, k) > 0 then fileAt (Array.sub (debugRva, k)) else 0)
      val () = List.app (fn k => List.app (fn (oi, si) => case placeOf (oi, si) of InDebug (_, off) => copy (oi, si, Array.sub (dfile, k) + off) | _ => ())
                                          (dynSub (debugParts, k))) debugIx
      val () = List.app (fn k => put (image, Array.sub (gfile, k), I ~1, 8)) [ctorsIx, dtorsIx]
      (* the stubs: jmp *slot(%rip); xchg %ax,%ax *)
      val () =
        dynApp (fn (i, k) =>
                  let val off = Array.sub (gfile, stubsIx) + 8 * i and rva = Array.sub (grva, stubsIx) + 8 * i
                  in putInt (image, off, 0x25FF, 2); put (image, off + 2, IntInf.- (I (slotsRva + Array.sub (slotOf, k)), I (rva + 6)), 4);
                     putInt (image, off + 6, 0x9066, 2) end) stubs
      (* the import tables *)
      val () =
        if nused = 0 then ()
        else
          let
            val base = Array.sub (gfile, idataIx) and rva = Array.sub (grva, idataIx)
          in
            putVec (image, base + namesAt, ByteBuf.toVector importNames);
            ignore (List.foldl
              (fn ({at, names, dllAt}, record) =>
                 (List.app (fn (o', n) => putInt (image, record + o', n, 4)) [(0, rva + lookupAt + at), (12, rva + dllAt), (16, rva + slotsAt + at)];
                  ignore (List.foldl (fn (n, at) => (putInt (image, base + lookupAt + at, rva + n, 8);
                                                     putInt (image, base + slotsAt + at, rva + n, 8); at + 8)) at names);
                  record + 20)) base dllPlaces)
          end
      val () = if Word8Vector.length baseRelocs = 0 then () else putVec (image, Array.sub (gfile, relocIx), baseRelocs)

      (* the relocations: the field's own number is the addend *)
      val minS32 = IntInf.~ (IntInf.pow (I 2, 31))
      val maxS32 = IntInf.- (IntInf.pow (I 2, 31), I 1)
      val maxU32 = IntInf.- (IntInf.pow (I 2, 32), I 1)
      val maxU16 = I 65535
      fun field (off, n) =
        if n = 8 then Binary.getI64LEArr (image, off)
        else if n = 2 then I (Binary.getU16LEArr (image, off))
        else Word32.toLargeIntX (Binary.getU32LEArr (image, off))
      val () =
        appRelocations
          (fn (oi, place, offset, typ, j) =>
             if typ = 0 then ()
             else
               let
                 val t = targetOf (oi, j)
                 val (off, rva) = case place of
                                    At (k, o') => (Array.sub (gfile, k) + o' + offset, Array.sub (grva, k) + o' + offset)
                                  | InDebug (k, o') => (Array.sub (dfile, k) + o' + offset, Array.sub (debugRva, k) + o' + offset)
                                  | Dropped => err "a relocation of a section dropped"
                 val debugging = case place of InDebug _ => true | _ => false
                 fun refuse why = err (#name (obj oi) ^ ": relocation " ^ relocName typ ^ " to " ^ #name (symOf (oi, j)) ^ " " ^ why)
                 fun s32 v = if IntInf.< (v, minS32) orelse IntInf.> (v, maxS32) then refuse "does not reach" else put (image, off, v, 4)
                 fun w32 v = if IntInf.< (v, minS32) orelse IntInf.> (v, maxU32) then refuse "does not reach" else put (image, off, v, 4)
                 (* what a debug section names: a place in a debug section, an
                    address, or 0 where it is not in the executable *)
                 fun inDebug d = case placeOf (#1 d, #sectionNumber (symOf d) - 1) of
                                   InDebug (_, o') => SOME (o' + toInt ("a symbol's value", Word32.toLargeInt (#value (symOf d))))
                                 | _ => NONE
                 val absolute = case t of TDef d => if #sectionNumber (symOf d) = ~1 then SOME (Word32.toLargeIntX (#value (symOf d))) else NONE | _ => NONE
                 fun address () =                             (* with the base, where it is one *)
                   case absolute of
                     SOME v => v
                   | NONE => (case t of
                                TNone => zero
                              | TDef d => if debugging andalso not (isSome (addressOf d)) then zero
                                          else IntInf.+ (imageBase, I (valueOf (oi, j, t)))
                              | _ => IntInf.+ (imageBase, I (valueOf (oi, j, t))))
               in
                 if typ = ADDR64 then put (image, off, IntInf.+ (address (), field (off, 8)), 8)
                 else if typ = ADDR32 then
                   if debugging orelse isFixed t then w32 (IntInf.+ (address (), field (off, 4))) else refuse "of an address past 32 bits"
                 else if typ = ADDR32NB then w32 (IntInf.+ (I (valueOf (oi, j, t)), field (off, 4)))
                 else if isRelative typ then
                   if isSome absolute then refuse "of a number, not an address"
                   else s32 (IntInf.+ (IntInf.- (I (valueOf (oi, j, t)), IntInf.+ (I rva, I (4 + (typ - REL32)))), field (off, 4)))
                 else
                   (* a section's number, or a place in its section *)
                   let
                     val (section, within) =
                       case (t, case t of TDef d => inDebug d | _ => NONE) of
                         (_, SOME o') => (0, o')
                       | (TDef d, NONE) =>
                           (case (placeOf (#1 d, #sectionNumber (symOf d) - 1), addressOf d) of
                              (At (k, _), SOME v) =>
                                let val i = Array.sub (groupOut, k)
                                in if i < 0 then (if debugging then (0, 0) else refuse "of a section that is not in the executable")
                                   else (i + 1, v - #3 (dynSub (laid, i)))
                                end
                            | _ => if debugging then (0, 0) else refuse "of a section that is not in the executable")
                       | _ => if debugging then (0, 0) else refuse "of what is in no section"
                   in
                     if typ = SECTION then
                       let val v = IntInf.+ (I section, field (off, 2))
                       in if IntInf.< (v, zero) orelse IntInf.> (v, maxU16) then refuse "does not reach" else put (image, off, v, 2) end
                     else w32 (IntInf.+ (I within, field (off, 4)))
                   end
               end)

      (* the unwind entries by where their code begins, as they are searched *)
      val nunwind = Array.sub (gsize, pdataIx) div 12
      val () =
        if nunwind = 0 then ()
        else
          let
            val off = Array.sub (gfile, pdataIx)
            fun entry i = Word8ArraySlice.vector (Word8ArraySlice.slice (image, off + 12 * i, SOME 12))
            val sorted = ListSort.sort (fn ((a, _), (b, _)) => Word32.compare (a, b))
                           (List.tabulate (nunwind, fn i => let val v = entry i in (Binary.getU32LE (v, 0), v) end))
          in ignore (List.foldl (fn ((_, v), at) => (putVec (image, at, v); at + 12)) off sorted) end

      (* ------------------------------------------- the headers *)
      val entryRva = case StringTable.find (gt, entry) of
                       SOME (GObj d) => (case addressOf d of SOME v => v | NONE => err ("the entry " ^ entry ^ " is in no section"))
                     | _ => err ("no entry symbol " ^ entry)
      val directories =
        (if nused = 0 then []
         else [(1, Array.sub (grva, idataIx), 20 * (ndlls + 1)), (12, slotsRva, 8 * (nused + ndlls))])
        @ (if nunwind = 0 then [] else [(3, Array.sub (grva, pdataIx), 12 * nunwind)])
        @ (if nmoved = 0 then [] else [(5, Array.sub (grva, relocIx), Array.sub (gsize, relocIx))])
        @ (case StringTable.find (gt, "_tls_used") of
             SOME (GObj d) => (case addressOf d of SOME v => [(9, v, 40)] | NONE => [])
           | _ => [])
      val () =
        putVec (image, 0, P.encodeImageHeaders
          {arch = BinfmtArch.X86_64,
           (* executable, no line numbers, addresses past 2 GiB; with its relocations or without *)
           characteristics = 0x26 + (if nmoved = 0 then 1 else 0),
           dllCharacteristics = 0x8160, imageBase = imageBase, entryRva = entryRva, subsystem = 3,
           stack = (2097152, 4096), heap = (1048576, 4096), directories = directories, symbols = (fileEnd, !nsyms),
           sections = ListPair.map (fn (i, nm) =>
                                      let val (_, flags, rva, size) = dynSub (laid, i) val (raw, rawSize) = Array.sub (rawOf, i)
                                      in {name = nm, virtualSize = size, rva = rva, rawSize = rawSize, rawOffset = raw, characteristics = flags} end)
                                   (List.tabulate (nsecs, fn i => i), sectionNames)})
      val () = putVec (image, fileEnd, ByteBuf.toVector symtab)
      val () = putVec (image, fileEnd + ByteBuf.length symtab, ByteBuf.toVector strtab)
      val textBytes = if dynLen laid > 0 then (case dynSub (laid, 0) of (".text", _, _, size) => size | _ => 0) else 0
    in
      (Word8Array.vector image,
       {objects = nobjs, members = members, relocations = !nrel, imports = nused, dlls = ndlls, stubs = nstubs, dropped = !dropped,
        baseRelocations = nmoved, unwindEntries = nunwind, outputBytes = total, textBytes = textBytes, symbols = !nsyms,
        debugBytes = List.foldl (fn (i, n) => n + #2 (Array.sub (rawOf, i))) 0 (List.tabulate (nsecs - nloaded, fn k => nloaded + k)),
        relocationTypes = Array.foldri (fn (t, n, l) => if n = 0 then l else (relocName t, n) :: l) [] typeCounts})
    end

  fun link args = link' args handle Refused m => raise Error m | Overflow => raise Error tooLarge   (* an int of 31 bits or 32 *)
end
