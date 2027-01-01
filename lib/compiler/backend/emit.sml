(* Serialization of a compiled program to the .rbc bytecode format.
   See docs/bytecode.md for the layout. All multi-byte values are little-endian.
   The output is assembled from 8-bit strings rather than a list of bytes so
   that the emitter is cheap when the compiler itself runs on runevm-stack. *)
structure Emit =
struct
  open Literal Code

  val magic = "RUNE"

  val two64 : IntInf.int = IntInf.pow (IntInf.fromInt 2, 64)
  val b256 : IntInf.int = IntInf.fromInt 256

  fun byteChar (v : int) : char = Char.chr (v mod 256)
  fun u8 (v : int) : string = String.str (byteChar v)

  (* floor division makes this correct for negative values too (two's complement) *)
  fun u32 (v : int) : string =
    String.implode [byteChar v, byteChar (v div 256), byteChar (v div 65536), byteChar (v div 16777216)]

  val i32 = u32

  (* The strings of the opcodes, and of the operands below 256, which are
     most of them (slots, tags, counts), made once: the code of a function
     is the concatenation of such pieces, so that most instructions allocate
     nothing but the cells of the list of pieces. *)
  val byteString : string vector = Vector.tabulate (256, fn i => String.str (Char.chr i))
  val smallU32 : string vector = Vector.tabulate (256, u32)
  fun operand (v : int) : string = if v >= 0 andalso v < 256 then Vector.sub (smallU32, v) else u32 v

  fun i64 (v : IntInf.int) : string =
    let
      val u = IntInf.mod (v, two64)     (* two's complement *)
      fun go (0, _) = []
        | go (n, x) = byteChar (IntInf.toInt (IntInf.rem (x, b256))) :: go (n - 1, IntInf.quot (x, b256))
    in String.implode (go (8, u)) end

  fun str (s : string) : string = u32 (String.size s) ^ s

  (* The line table is the largest thing in the file after the code, so its
     numbers are written as differences, base 128, seven bits at a time with
     the top bit saying that another byte follows (LEB128). A difference that
     can be negative is folded to a natural number first, 2 v or ~2 v - 1,
     so that a small one stays one byte whichever way it goes. *)
  fun uvar (v : int) : string =
    if v < 128 then String.str (byteChar v)
    else String.str (byteChar (128 + v mod 128)) ^ uvar (v div 128)

  (* (its first seven bits apart, since an int may not hold the double) *)
  fun svar (v : int) : string =
    let val (half, sign) = if v >= 0 then (v, 0) else (~ (v + 1), 1)
    in
      if half < 64 then String.str (byteChar (2 * half + sign))
      else String.str (byteChar (128 + 2 * (half mod 64) + sign)) ^ uvar (half div 64)
    end

  (* SML real literal text to C strtod syntax. *)
  fun realText (r : string) = String.map (fn #"~" => #"-" | c => c) r

  fun constBytes (c : Literal.const) : string =
    case c of
      CInt i => u8 0 ^ i64 i
    | CWord w => u8 1 ^ i64 w
    | CInt64 i => u8 5 ^ i64 i
    | CWord64 w => u8 6 ^ i64 w
    | CReal r => u8 2 ^ str (realText r)
    | CString s => u8 3 ^ str s
    | CChar c => u8 4 ^ u8 c

  fun deltaEncodeLines (entries : (int * int * int * int * int) list, state0 : int * int * int * int * int)
      : string * (int * int * int * int * int) =
    let
      fun go ([], st, acc) = (String.concat (List.rev acc), st)
        | go ((pc, fi, ln, cl, inl) :: rest, (pc0, fi0, ln0, cl0, inl0), acc) =
            let
              val chunk =
                uvar (pc - pc0) ^ svar (fi - fi0) ^ svar (ln - ln0) ^ svar (cl - cl0) ^ svar (inl - inl0)
            in
              go (rest, (pc, fi, ln, cl, inl), chunk :: acc)
            end
    in
      go (entries, state0, [])
    end

  fun writeChunks (path : string, chunks : string list) : unit =
    let
      val {dir, file} = OS.Path.splitDirFile path
      val reservation = OS.FileSys.tmpName ()
      val temporary = OS.Path.joinDirFile {dir = dir, file = "." ^ file ^ "." ^ OS.Path.file reservation}
      fun remove p = OS.FileSys.remove p handle _ => ()
      fun clean () = (remove temporary; remove reservation)
      (* bytes, which a text stream of Windows would give a CR before each LF *)
      fun write () =
        let val out = BinIO.openOut temporary
        in
          (List.app (fn s => if s = "" then () else BinIO.output (out, Byte.stringToBytes s)) chunks;
           BinIO.closeOut out)
          handle ex => (BinIO.closeOut out handle _ => (); raise ex)
        end
    in
      (write (); OS.FileSys.rename {old = temporary, new = path}; remove reservation)
      handle ex => (clean (); raise ex)
    end

  val instrSize = itemSize

  (* What follows a program linked from units (rune --units): each unit's
     identity and what it exports, which the VM enters in its table of what
     units export, for a unit loaded into the program later to name
     (Link.lastExports; docs/bytecode.md, The units section); "" where the
     program was not linked from units *)
  val trailer = ref ""
  val () = CompilerState.cellRoot ("Emit.trailer", trailer)
  fun unitsSection (units : (string * (int * int * int) list) list) : string =
    u32 (List.length units)
    ^ String.concat (List.map (fn (identity, xs) =>
                                 str identity ^ u32 (List.length xs)
                                 ^ String.concat (List.map (fn (k, n, i) => u32 k ^ u32 n ^ u32 i) xs))
                              units)

  (* The file as chunks in order: the header, then one chunk per function. *)
  fun serialize (fingerprint : int, p : program) : string list =
    String.concat [magic, u32 Opcodes.rbcVersion, u32 fingerprint] :: sections p
    @ (if !trailer = "" then [] else [!trailer])

  (* What follows a file's version and fingerprint, from its constants to
     its representations: a program's (serialize), and a unit's, after its
     own header (UnitFile). *)
  and sections (p : program) : string list =
    let
      (* layout: function start offsets and label offsets, the latter in an
         array since labels are numbered densely from 0 *)
      val labels : int array = Array.array (#nlabels p, ~1)
      (* where each position begins, in the order the code is laid out *)
      val lineEntries : (int * int * int * int * int) list ref = ref []
      val (starts, codeLen) =
        List.foldl (fn (f : func, (starts, off)) =>
                       let
                         val off' =
                           List.foldl (fn (it, o') =>
                                          (case it of
                                             Lab l => Array.update (labels, l, o')
                                           | Pos (fi, ln, cl, inl) => lineEntries := (o', fi, ln, cl, inl) :: !lineEntries
                                           | _ => ();
                                           o' + instrSize it)) off (#code f)
                       in ((#id f, off) :: starts, off') end) ([], 0) (#funcs p)
      val starts = List.rev starts
      (* The table, as differences from the entry before it. *)
      val (lineTable, _) = deltaEncodeLines (List.rev (!lineEntries), (0, 0, 0, 0, 0))
      val nlines = List.length (!lineEntries)
      fun labelOffset l =
        let val o' = Array.sub (labels, l) in if o' < 0 then Error.bug "unresolved label" else o' end
      fun funcEntry (f : func, (_, off)) = u32 off ^ u32 (#nlocals f) ^ str (#name f)
      (* A function's code is one concatenation of the pieces of its
         instructions, consed from its last instruction back. *)
      fun pieces (it, acc) =
        case it of
          Op (opc, []) => Vector.sub (byteString, opc) :: acc
        | Op (opc, [a]) => Vector.sub (byteString, opc) :: operand a :: acc
        | Op (opc, args) => Vector.sub (byteString, opc) :: List.foldr (fn (a, acc) => operand a :: acc) acc args
        | Ops (opc, args) =>
            Vector.sub (byteString, opc)
            :: List.foldr (fn (I a, acc) => operand a :: acc | (L l, acc) => operand (labelOffset l) :: acc) acc args
        | OpLab (opc, l) => Vector.sub (byteString, opc) :: operand (labelOffset l) :: acc
        | OpLabImm (opc, l, i) => Vector.sub (byteString, opc) :: operand (labelOffset l) :: operand i :: acc
        | Lab _ => acc
        | Pos _ => acc
        | Note _ => acc
      fun codeString (f : func) =
        let
          fun go ([], acc) = acc
            | go (it :: rest, acc) = go (rest, pieces (it, acc))
        in
          String.concat (go (List.rev (#code f), []))
        end
      val header =
        String.concat
          [u32 (List.length (#consts p)), String.concat (List.map constBytes (#consts p)),
           u32 (#nglobals p),
           u32 (List.length (#funcs p)), String.concat (ListPair.map funcEntry (#funcs p, starts)),
           u32 codeLen]
      (* The functions inlined on the way to the positions: their names, each
         once, in the order the frames first name them, and the frames, five
         numbers each -- the name's, the file, line and column called from,
         and the frame that call is in. *)
      val (names, _, nameIdx) =
        List.foldl (fn ((name, _, _, _, _), acc as (ns, n, m)) =>
                      if StringMap.member (m, name) then acc else (name :: ns, n + 1, StringMap.insert (m, name, n)))
                   ([], 0, StringMap.empty) (#inlines p)
      val frames =
        String.concat (List.map (fn (name, f, l, c, parent) =>
                                   uvar (StringMap.lookup (nameIdx, name)) ^ uvar f ^ uvar l ^ uvar c ^ uvar parent)
                                (#inlines p))
      (* The debug section, after the code: the files positions name, then the
         table that says which of them each instruction came from, then the
         functions inlined on the way to them (docs/bytecode.md). *)
      val debug =
        String.concat
          [u32 (List.length (#files p)), String.concat (List.map str (#files p)),
           u32 nlines, u32 (String.size lineTable), lineTable,
           u32 (List.length names), String.concat (List.map str (List.rev names)),
           u32 (List.length (#inlines p)), u32 (String.size frames), frames]
      (* The representations section (docs/bytecode.md): what the register
         target says of each function, or nothing (the stack target's
         program) *)
      val meta =
        if List.all (fn f => not (isSome (#meta f))) (#funcs p) then u32 0
        else
          u32 (List.length (#funcs p))
          ^ String.concat
              (List.map (fn (f : func) =>
                           case #meta f of
                             NONE => Error.bug "a function without its representations"
                           | SOME m =>
                               u32 (#arity m) ^ u32 (List.length (#reps m))
                               ^ String.concat (List.map u8 (#reps m))
                               ^ u32 (List.length (#blocks m))
                               ^ String.concat (List.map (fn (l, ps) => u32 (labelOffset l) ^ u32 (List.length ps)
                                                                        ^ String.concat (List.map u32 ps)) (#blocks m))
                               ^ u32 (List.length (#loops m))
                               ^ String.concat (List.map (fn l => u32 (labelOffset l)) (#loops m)))
                        (#funcs p))
    in
      header :: List.map codeString (#funcs p)
      @ [debug, meta]
    end

  (* The file of a program of the stack bytecode, or with the fingerprint of
     another instruction set (the register bytecode's, Regs). *)
  fun writeFileAs (fingerprint : int, path : string, p : program) : unit =
    writeChunks (path, serialize (fingerprint, p))

  fun writeFile (path : string, p : program) : unit = writeFileAs (Opcodes.fingerprint, path, p)

  (* Shared function table, code chunk, line-entry, and metadata encoder used
     by incremental `.rbc` emission (`EmitBase` in `rlb1.sml`). *)
  fun encodeFuncsAndMeta {nlabels : int, funcs : func list, startOff : int, onError : string -> exn}
      : {funcTableBytes : string, codeChunks : string list, endOff : int,
         lineEntries : (int * int * int * int * int) list,
         hasMeta : bool, metaBytes : string} =
    let
      val labels : int array = Array.array (nlabels, ~1)
      val lineEntriesRev : (int * int * int * int * int) list ref = ref []
      val (startsRev, endOff) =
        List.foldl (fn (f : func, (stAcc, off)) =>
          let
            val off' =
              List.foldl (fn (it, o') =>
                (case it of
                   Lab l => Array.update (labels, l, o')
                 | Pos (fi, ln, cl, inl) => lineEntriesRev := (o', fi, ln, cl, inl) :: !lineEntriesRev
                 | _ => ();
                 o' + instrSize it)) off (#code f)
          in
            ((#id f, off) :: stAcc, off')
          end) ([], startOff) funcs
      val starts = List.rev startsRev
      fun labelOffset l =
        let val o' = Array.sub (labels, l) in
          if o' < 0 then raise onError "unresolved label in prelinked code" else o'
        end
      fun funcEntry (f : func, (_, off)) = u32 off ^ u32 (#nlocals f) ^ str (#name f)
      fun pieces (it, acc) =
        case it of
          Op (opc, []) => Vector.sub (byteString, opc) :: acc
        | Op (opc, [a]) => Vector.sub (byteString, opc) :: operand a :: acc
        | Op (opc, args) => Vector.sub (byteString, opc) :: List.foldr (fn (a, acc) => operand a :: acc) acc args
        | Ops (opc, args) =>
            Vector.sub (byteString, opc)
            :: List.foldr (fn (I a, acc) => operand a :: acc | (L l, acc) => operand (labelOffset l) :: acc) acc args
        | OpLab (opc, l) => Vector.sub (byteString, opc) :: operand (labelOffset l) :: acc
        | OpLabImm (opc, l, i) => Vector.sub (byteString, opc) :: operand (labelOffset l) :: operand i :: acc
        | Lab _ => acc
        | Pos _ => acc
        | Note _ => acc
      fun codeString (f : func) =
        String.concat (List.foldr (fn (it, acc) => pieces (it, acc)) [] (#code f))
      val hasMeta = not (List.all (fn f => not (isSome (#meta f))) funcs)
      fun metaBytesOf (f : func) : string =
        case #meta f of
          NONE => raise onError "missing function meta"
        | SOME m =>
            u32 (#arity m) ^ u32 (List.length (#reps m))
            ^ String.concat (List.map u8 (#reps m))
            ^ u32 (List.length (#blocks m))
            ^ String.concat (List.map (fn (l, ps) =>
                u32 (labelOffset l) ^ u32 (List.length ps) ^ String.concat (List.map u32 ps)) (#blocks m))
            ^ u32 (List.length (#loops m))
            ^ String.concat (List.map (fn l => u32 (labelOffset l)) (#loops m))
    in
      {funcTableBytes = String.concat (ListPair.map funcEntry (funcs, starts)),
       codeChunks = List.map codeString funcs,
       endOff = endOff,
       lineEntries = List.rev (!lineEntriesRev),
       hasMeta = hasMeta,
       metaBytes = if not hasMeta then "" else String.concat (List.map metaBytesOf funcs)}
    end
end
