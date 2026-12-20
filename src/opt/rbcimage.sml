(* The program in an image (runtime/image.c), as an .rbc: what runeopt --from-image
   translates, so that the executable resumes the image (docs/native.md,
   Images). An image carries its program whole --
   constants, functions, code, files, line table and the frames of the
   functions inlined -- after the heap, from
   which the string constants are taken; what comes after the program, the
   state of the world, is not read. A constant is written with what the
   bytecode said it is and its 64 bits as the bytecode has them, beside the
   value as the VM lays it out, so nothing here knows that layout but the
   sizes the heap is walked by.

   A real constant is 64 bits in an image and text in an .rbc. It is written
   as C's hexadecimal notation, which strtod reads back to the same bits and
   which is worked out here from the bits with integers alone: the tool never
   turns a real into a number (the portability rules of docs/building.md). *)
structure RbcImage =
struct
  exception Bad of string

  fun fail msg = raise Bad msg

  (* IMAGE_MAGIC of runtime/image.c, with the fingerprint of the instruction set *)
  val format = 17
  val magic = "runevm image " ^ Int.toString format ^ " isa " ^ Opcodes.fingerprintHex ^ "\000"

  (* the format an image of another runevm says it is, as runtime/image.c
     reads it (image_format) *)
  fun formatOf (data : string) : int option =
    let
      val prefix = "runevm image "
      fun digits (i, n) =
        if i < String.size data andalso Char.isDigit (String.sub (data, i)) andalso i - String.size prefix < 6
        then digits (i + 1, 10 * n + (Char.ord (String.sub (data, i)) - Char.ord #"0"))
        else if i > String.size prefix andalso i < String.size data andalso String.sub (data, i) = #" " then SOME n
        else NONE
    in
      if String.isPrefix prefix data then digits (String.size prefix, 0) else NONE
    end
  val big = Rbc.big
  (* an object's length, which an image holds to 2^32 - 2 (runtime/image.c,
     has_escaped): as far as the host's int goes (the lifting-limits
     roadmap's M6; Rbc.big, 2^30 - 1, is what every host has) *)
  val most = case Int.maxInt of SOME m => m | NONE => big

  type reader = {data : string, pos : int ref}

  fun need ({data, pos} : reader, n) =
    if n < 0 orelse n > String.size data - !pos then fail "the image is cut short" else ()

  fun byte ({data, pos} : reader) = Char.ord (String.sub (data, !pos)) before pos := !pos + 1

  fun uN (r, n) : IntInf.int =
    let
      val () = need (r, n)
      val p = !(#pos r)
      fun go (k, acc) =
        if k < 0 then acc
        else go (k - 1, IntInf.+ (IntInf.* (acc, IntInf.fromInt 256),
                                  IntInf.fromInt (Char.ord (String.sub (#data r, p + k)))))
    in
      #pos r := p + n;
      go (n - 1, IntInf.fromInt 0)
    end

  (* a number that has to fit an int: a count, a length, an offset *)
  fun small (r, n) : int =
    let val v = uN (r, n)
    in if IntInf.> (v, IntInf.fromInt big) then fail "a number of the image is too large" else IntInf.toInt v end

  fun u8 r = small (r, 1)
  fun u16 r = small (r, 2)
  fun u32 r = small (r, 4)
  fun u64 r = small (r, 8)

  fun take (r as {data, pos} : reader, n) =
    (need (r, n); String.substring (data, !pos, n) before pos := !pos + n)

  fun str r = take (r, u64 r)

  (* A value: its tag and its 8 bytes. *)
  fun value r = (u8 r, uN (r, 8))

  (* the kinds of a constant (enum ConstKind of runtime/vm.h, which are the
     bytecode's) *)
  val cInt = 0 val cWord = 1 val cReal = 2 val cString = 3 val cChar = 4 val cInt64 = 5 val cWord64 = 6

  (* the heap's rounding of a payload, from the layout the JIT has (X64Layout,
     generated from runtime/value.h's numbers: M3 of docs/plans/heap-layout.md) *)
  fun payloadSize bytes =
    let val a = X64Layout.payloadAlign
        val s = (bytes + a - 1) div a * a
    in if s < X64Layout.payloadMin then X64Layout.payloadMin else s end

  (* The heap: the strings, by their offset from its start. *)
  fun heap (r, used) : string IntMap.map =
    let
      fun go (at, acc) =
        if at >= used then acc
        else
          let
            val kind = u8 r
            val _ = u16 r
            val len = let val v = uN (r, 4)
                      in if IntInf.> (v, IntInf.fromInt most) then fail "an object of the image is too large" else IntInf.toInt v end
            val () = if len > most div 9 then fail "an object of the image is too large" else ()   (* 9 bytes a field *)
            (* a string's bytes; a box's 64 bits (a real or a number the
               word has no immediate for); else the fields, 9 bytes each *)
            val (acc, payload) =
              if kind = X64Layout.K_STRING then (IntMap.insert (acc, at, take (r, len)), len)
              else if kind = X64Layout.K_REAL orelse kind = X64Layout.K_BOX then (ignore (take (r, 8)); (acc, 8))
              else if kind = X64Layout.K_BYTES then (ignore (take (r, len)); (acc, len))
              else if kind = X64Layout.K_REALS then (ignore (take (r, 8 * len)); (acc, 8 * len))
              else (ignore (take (r, 9 * len)); (acc, X64Layout.valueSize * len))
          in
            go (at + X64Layout.headerSize + payloadSize payload, acc)
          end
    in
      go (0, IntMap.empty)
    end

  val two = IntInf.fromInt 2
  fun pow2 n = IntInf.pow (two, n)

  (* The bits of a double as C reads them back: 0x1.<52 bits>p<exponent>,
     0x0.<52 bits>p-1022 below the normal numbers, inf and nan. *)
  fun realText (bits : IntInf.int) : string =
    let
      val negative = IntInf.>= (bits, pow2 63)
      val b = if negative then IntInf.- (bits, pow2 63) else bits
      val exponent = IntInf.toInt (IntInf.div (b, pow2 52))
      val mantissa = IntInf.mod (b, pow2 52)
      val sign = if negative then "-" else ""
      val hex = StringCvt.padLeft #"0" 13 (String.map Char.toLower (IntInf.fmt StringCvt.HEX mantissa))
    in
      if exponent = 2047 then (if IntInf.compare (mantissa, IntInf.fromInt 0) = EQUAL then sign ^ "inf" else "nan")
      else if exponent = 0 then sign ^ "0x0." ^ hex ^ "p-1022"
      else sign ^ "0x1." ^ hex ^ "p" ^ Rbc.minus (Int.toString (exponent - 1023))
    end

  (* The .rbc of the program of an image, whose bytes are given. *)
  fun toRbc (data : string) : string =
    let
      val r = {data = data, pos = ref 0} : reader
      val () = if String.size data >= String.size magic andalso String.substring (data, 0, String.size magic) = magic
               then #pos r := String.size magic
               else case formatOf data of
                      SOME f => if f <> format
                                then fail ("an image of format " ^ Int.toString f ^ ", which this runevm (format "
                                           ^ Int.toString format ^ ") does not read: save it again")
                                else fail "not an image of this runevm-stack"
                    | NONE => fail "not an image of this runevm-stack"
      val _ = u32 r                                   (* the kind *)
      val () = if uN(r,8)>0 then () else fail "bad foreign identity floor in the image"
      val () = List.app (fn _ => ignore (u32 r)) [1, 2, 3, 4, 5, 6, 7, 8]
      val () = List.app (fn _ => ignore (uN (r, 8))) [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12]
      val _ = u32 r                                   (* pc *)
      val _ = u32 r                                   (* io_errno *)
      val _ = str r                                   (* progname *)
      val argc = u32 r
      fun skip 0 = () | skip n = (ignore (str r); skip (n - 1))
      val () = skip argc
      val _ = uN (r, 8)                               (* heap_size *)
      val used = u64 r
      val strings = heap (r, used)
      fun stringAt off =
        case IntMap.find (strings, off) of
          SOME s => s
        | NONE => fail "a constant is not a string of the heap"
      val nconsts = u32 r
      fun consts (0, acc) = List.rev acc
        | consts (n, acc) =
            let
              val kind = u8 r
              val _ = value r                         (* as the VM lays it out *)
              val w = uN (r, 8)
              val c =
                if kind = cInt then Rbc.CInt (Rbc.signed64 w)
                else if kind = cWord then Rbc.CWord w
                else if kind = cInt64 then Rbc.CInt64 (Rbc.signed64 w)
                else if kind = cWord64 then Rbc.CWord64 w
                else if kind = cReal then Rbc.CReal (realText w)
                else if kind = cChar then Rbc.CChar (IntInf.toInt w)
                else if kind = cString then Rbc.CString (stringAt (IntInf.toInt w))
                else fail "a constant of a kind no .rbc has"
            in
              consts (n - 1, c :: acc)
            end
      val cs = consts (nconsts, [])
      val nglobals = u32 r
      val nfuncs = u32 r
      fun funcs (0, acc) = List.rev acc
        | funcs (n, acc) =
            let val offset = u32 r val _ = u32 r val nlocals = u32 r val name = str r
            in funcs (n - 1, (offset, nlocals, name) :: acc) end
      val fs = funcs (nfuncs, [])
      val code = take (r, u32 r)
      val nfiles = u32 r
      fun files (0, acc) = List.rev acc
        | files (n, acc) = files (n - 1, str r :: acc)
      val fls = files (nfiles, [])
      val nlines = u32 r
      fun lines (0, acc) = List.rev acc
        | lines (n, acc) =
            let val pc = u32 r val file = u32 r val line = u32 r val col = u32 r val inl = u32 r
            in lines (n - 1, (pc, file, line, col, inl) :: acc) end
      val ls = lines (nlines, [])
      val ninlines = u32 r
      fun inlines (0, acc) = List.rev acc
        | inlines (n, acc) =
            let val name = str r val file = u32 r val line = u32 r val col = u32 r val parent = u32 r
            in inlines (n - 1, (name, file, line, col, parent) :: acc) end
      val ins = inlines (ninlines, [])
      (* the representations section (docs/bytecode.md), which the stack
         bytecode has none of and runeopt reads none of: passed over *)
      val nmeta = u32 r
      fun skipN (0, f) = () | skipN (n, f) = (f (); skipN (n - 1, f))
      val () = skipN (nmeta, fn () =>
                 let
                   val _ = u32 r
                   val nregs = u32 r
                   val _ = take (r, nregs)
                   val nblocks = u32 r
                   val () = skipN (nblocks, fn () => let val _ = u32 r val nparams = u32 r in skipN (nparams, fn () => ignore (u32 r)) end)
                   val nloops = u32 r
                 in skipN (nloops, fn () => ignore (u32 r)) end)
    in
      Rbc.write {consts = cs, nglobals = nglobals, funcs = fs, code = code, files = fls, lines = ls, inlines = ins}
    end

  fun readFile (path : string) : string =
    let
      val ins = BinIO.openIn path handle IO.Io _ => fail "cannot open the image"
      val data =
        (Byte.bytesToString (BinIO.inputAll ins) before BinIO.closeIn ins)
        handle e => (BinIO.closeIn ins handle _ => (); raise e)
    in
      toRbc data
    end
end
