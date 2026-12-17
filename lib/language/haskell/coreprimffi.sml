(* Implements: CORE_PRIM_FFI *)
structure CorePrimFfi :> CORE_PRIM_FFI =
struct
  structure F = CorePrimFamily

  (* ---- The interpreter's: the VM's primitives through rhc's door ---- *)

  type reply = bool * Word64.word * string * string * int * Word32.word
  type door =
    {foreign : int * Word64.word * Word64.word * string * string -> reply,
     callback : string * string * (string -> string) -> bool * Word64.word * string * int * Word32.word,
     peekInt : int * Word64.word -> int,
     peekWord64 : int * Word64.word -> Word64.word,
     peekReal : int * Word64.word -> real,
     pokeInt : int * Word64.word * int -> unit,
     pokeWord64 : int * Word64.word * Word64.word -> unit,
     pokeReal : int * Word64.word * real -> unit,
     peekBytes : Word64.word * int -> string,
     pokeBytes : Word64.word * string -> unit,
     addressOf : Word64.word -> Word64.word,
     adopt : Word64.word -> Word64.word,
     call : Word64.word * string -> reply}

  fun failure message = F.IOError (8, "foreign: " ^ message, "", ~1)

  fun closed _ = raise failure "rhc's interpreter has no door to C (src/rhc/address.sml)"
  val shut : door =
    {foreign = closed, callback = closed, peekInt = closed, peekWord64 = closed, peekReal = closed, pokeInt = closed,
     pokeWord64 = closed, pokeReal = closed, peekBytes = closed, pokeBytes = closed, addressOf = closed,
     adopt = closed, call = closed}
  val door = ref shut
  fun openDoor d = door := d

  (* the errno the last call left; the program's namespace, 0 until it is
     opened; the exception a callback of the call under way raised; the
     identity adopted for the last callback's pointer result; the wrappers'
     addresses and their callbacks' identities *)
  val errno = ref 0
  val program : Word64.word ref = ref 0w0
  val pending : exn option ref = ref NONE
  val held : Word64.word ref = ref 0w0
  val wrappers : (Word64.word * Word64.word) list ref = ref []

  fun reset () = (errno := 0; program := 0w0; pending := NONE; held := 0w0; wrappers := [])

  (* an identity of Core's, an Int, as the VM's word, and back *)
  fun wid i = Word64.fromInt i
  fun idOf w = Word64.toInt w

  (* one request of foreign's: its word and its bytes, or the IOError of
     its failure *)
  fun request (operation, id, auxiliary, metadata, bytes) =
    let val (ok, w, b, message, _, _) = #foreign (!door) (operation, id, auxiliary, metadata, bytes)
    in if ok then (w, b) else raise failure message end

  fun release w = ignore (request (7, w, 0w0, "", ""))

  (* the eight little-endian bytes of a word, and the word of those at an
     offset *)
  fun wordBytes (w : Word64.word) =
    CharVector.tabulate (8, fn i => Char.chr (Word64.toInt (Word64.andb (Word64.>> (w, Word.fromInt (8 * i)), 0w255))))
  fun wordAt (s, offset) =
    List.foldl (fn (i, w) => Word64.orb (Word64.<< (w, 0w8), Word64.fromInt (Char.ord (String.sub (s, offset + i)))))
               0w0 [7, 6, 5, 4, 3, 2, 1, 0]

  fun realBits r = PackWord64Little.subVec (PackReal64Little.toBytes r, 0)
  fun bitsReal w = PackReal64Little.fromBytes (Byte.stringToBytes (wordBytes w))

  (* a word as an Int, modulo 2^63 as Mid's int_lsl makes it *)
  local
    val bits = getOpt (Int.precision, 63)
    val modulus = IntInf.pow (IntInf.fromInt 2, bits)
    val half = IntInf.pow (IntInf.fromInt 2, bits - 1)
  in
    fun wrap (w : Word64.word) : int =
      let val r = IntInf.mod (Word64.toLargeInt w, modulus)
      in Int.fromLarge (if IntInf.>= (r, half) then IntInf.- (r, modulus) else r) end
  end

  fun encode (code, w) = String.str (Char.chr code) ^ wordBytes w

  (* a library: "" the program's own namespace, opened once (G02) *)
  fun library lib =
    if lib = "" then
      (if !program = 0w0 then program := #1 (request (20, 0w0, 0w0, "", "")) else (); !program)
    else #1 (request (1, 0w0, 0w0, lib, ""))

  (* a library other than the program's released where it has not the
     symbol: one that has it stays open, as Rune keeps a library while a
     symbol of it lives *)
  fun lookup (lib, sym) =
    let
      val l = library lib
      val (ok, w, _, _, _, _) = #foreign (!door) (2, l, 0w0, sym, "")
    in
      if ok then idOf w else ((if lib = "" then () else ignore (#foreign (!door) (7, l, 0w0, "", ""))); 0)
    end

  fun prepare (f, m) = idOf (#1 (request (8, wid f, 0w0, m, "")))

  (* a call by addresses: the pending exception of the call around it
     kept, its own raised once C has returned (D31); the errno C left kept
     (G28) *)
  fun invoke (c, data) =
    let
      val outer = !pending
      val () = pending := NONE
      val (ok, w, bytes, message, number, _) = #call (!door) (wid c, data) handle e => (pending := outer; raise e)
      val inner = !pending
    in
      pending := outer;
      errno := number;
      case inner of
        SOME e => raise e
      | NONE => if ok then (w, bytes) else raise failure message
    end

  fun call (c, data) =
    case invoke (c, data) of
      (w, bytes) => if size bytes = 8 then wrap (wordAt (bytes, 0)) else idOf w

  fun callWord (c, data) =
    case invoke (c, data) of
      (w, bytes) => if size bytes = 8 then wordAt (bytes, 0) else w

  fun callReal (c, data) =
    case invoke (c, data) of
      (_, bytes) => if size bytes = 8 then bitsReal (wordAt (bytes, 0)) else 0.0

  (* a callback, the trusted wrapper Rune's is: every exception its
     function raises kept for the call around it, the failure bytes given C
     in its place, and once one is kept no more of the program run in that
     call (D31); its thunk's address, kept with its identity *)
  fun wrapper (m, d, h) =
    let
      fun enter bytes =
        case !pending of
          SOME _ => d ^ "\001"
        | NONE =>
            (case h [F.Str bytes] of
               F.Str r => r ^ "\000"
             | _ => raise failure "a callback's function gives no bytes")
            handle e => (pending := SOME e; d ^ "\001")
      val (ok, id, message, _, _) = #callback (!door) (m, d, enter)
    in
      if ok then
        let val a = #addressOf (!door) id
        in wrappers := (a, id) :: !wrappers; a end
      else raise failure message
    end

  fun freeFunPtr a =
    if a = 0w0 then ()
    else
      case List.partition (fn (x, _) => x = a) (!wrappers) of
        ((_, id) :: _, rest) => (wrappers := rest; release id)
      | ([], _) => raise failure "freeHaskellFunPtr of a function pointer no wrapper made"

  fun address i = if i = 0 then 0w0 else #addressOf (!door) (wid i)
  fun adopt w = if w = 0w0 then 0 else idOf (#adopt (!door) w)

  (* a callback's pointer result, an identity C is given: the one held for
     the result before released, since that callback has returned *)
  fun adoptResult w =
    let
      val () = if !held = 0w0 then () else (ignore (#foreign (!door) (7, !held, 0w0, "", "")); held := 0w0)
      val i = if w = 0w0 then 0w0 else #adopt (!door) w
    in
      held := i; idOf i
    end

  fun int v = case v of F.Int i => i | _ => raise failure "an Int is wanted"
  fun str v = case v of F.Str s => s | _ => raise failure "a Str is wanted"
  fun real v = case v of F.Real r => r | _ => raise failure "a Double is wanted"
  fun word v = case v of F.Word w => w | _ => raise failure "a Word64 is wanted"

  fun bad name = raise Fail ("CorePrimFfi: " ^ name ^ " given other arguments")

  (* ---- Mid's text ---- *)

  val W = "Word64.word"
  val RT = "(bool * Word64.word * string * string * int * word)"
  val FT = "(int * Word64.word * Word64.word * string * string) -> " ^ RT
  val P = "((exn option) ref)"
  val CB = "(bool * Word64.word * string * int * word)"
  val zero = "(0w0 : " ^ W ^ ")"

  (* `(let (v : t) rhs ...)` around body, the parentheses closed *)
  fun lets (bs : (string * string * string) list, body : string) : string =
    String.concat (List.map (fn (v, t, rhs) => "(let (" ^ v ^ " : " ^ t ^ ") " ^ rhs ^ " ") bs)
    ^ body ^ CharVector.tabulate (length bs, fn _ => #")")
  fun prim (name, args, ty) = "(prim " ^ name ^ " " ^ String.concatWith " " args ^ " : " ^ ty ^ ")"
  fun app (f, args) = "(app " ^ f ^ " " ^ String.concatWith " " args ^ ")"
  fun fnText (name, params, result, label, body) =
    "  (fn " ^ name ^ " (" ^ String.concatWith " " (List.map (fn (v, t) => "(" ^ v ^ " : " ^ t ^ ")") params) ^ ") : "
    ^ result ^ " \"" ^ label ^ "\"\n    " ^ body ^ ")"
  fun i n = Int.toString n
  val int2 = "(int * int) -> int"
  val W2 = "(" ^ W ^ " * " ^ W ^ ")"
  fun isZero (v, w) = (v, "bool", prim ("poly_eq", [w, zero], W2 ^ " -> bool"))

  (* raise the IOError of a text of Rune's *)
  fun raising (v, text) = lets ([(v, "exn", app ("gffError", [text]))], "(raise " ^ v ^ ")")

  (* the Int of the eight bytes of s at o: modulo 2^63, by int_lsl *)
  val intAt =
    let
      fun byte k =
        (if k = 0 then [] else [("vfaP" ^ i k, "int", prim ("int_add", ["vfaO", i k], int2))])
        @ [("vfaC" ^ i k, "char", prim ("string_sub", ["vfaS", if k = 0 then "vfaO" else "vfaP" ^ i k], "(string * int) -> char")),
           ("vfaN" ^ i k, "int", prim ("char_ord", ["vfaC" ^ i k], "char -> int"))]
        @ (if k = 0 then []
           else [("vfaM" ^ i k, "int", prim ("int_lsl", ["vfaN" ^ i k, i (8 * k)], int2)),
                 ("vfaA" ^ i k, "int", prim ("int_orb", [if k = 1 then "vfaN0" else "vfaA" ^ i (k - 1), "vfaM" ^ i k], int2))])
    in
      fnText ("gffIntAt", [("vfaS", "string"), ("vfaO", "int")], "int", "ffi_int_at",
              lets (List.concat (List.tabulate (8, byte)), "(return vfaA7)"))
    end

  (* the word of the eight bytes of s at o *)
  val wordAtText =
    let
      fun byte k =
        (if k = 0 then [] else [("vfxP" ^ i k, "int", prim ("int_add", ["vfxO", i k], int2))])
        @ [("vfxC" ^ i k, "char", prim ("string_sub", ["vfxS", if k = 0 then "vfxO" else "vfxP" ^ i k], "(string * int) -> char")),
           ("vfxN" ^ i k, "int", prim ("char_ord", ["vfxC" ^ i k], "char -> int")),
           ("vfxW" ^ i k, W, prim ("word64_from_int", ["vfxN" ^ i k], "int -> " ^ W))]
        @ (if k = 0 then []
           else [("vfxL" ^ i k, W, prim ("word64_lsl", ["vfxW" ^ i k, "0w" ^ i (8 * k)], "(" ^ W ^ " * word) -> " ^ W)),
                 ("vfxA" ^ i k, W, prim ("word64_orb", [if k = 1 then "vfxW0" else "vfxA" ^ i (k - 1), "vfxL" ^ i k], W2 ^ " -> " ^ W))])
    in
      fnText ("gffWordAt", [("vfxS", "string"), ("vfxO", "int")], W, "ffi_word_at",
              lets (List.concat (List.tabulate (8, byte)), "(return vfxA7)"))
    end

  (* the Double whose bits are the eight bytes of s at o *)
  val realAt =
    fnText ("gffRealAt", [("vgrS", "string"), ("vgrO", "int")], "real", "ffi_real_at",
            lets ([("vgrW", W, app ("gffWordAt", ["vgrS", "vgrO"]))], "(return " ^ prim ("real_from_bits", ["vgrW"], W ^ " -> real") ^ ")"))

  (* nine bytes: a type code and the eight of an Int, little-endian, the
     sign extended; where its upper half is all zeros or all ones, as
     every value of a type of 32 bits or fewer has it, the storage is made
     filled with that byte and the lower four written alone *)
  val encInt =
    let
      (* the storage filled with `fill`, the code and the lower `count`
         bytes of the Int written, its variables named with `x` *)
      fun bytes (x, fill, count) =
        let
          fun byte k =
            (if k = 0 then [("vfeM" ^ x ^ "0", "int", prim ("int_andb", ["vfeN", "255"], int2))]
             else [("vfeS" ^ x ^ i k, "int", prim ("int_asr", ["vfeN", i (8 * k)], int2)),
                   ("vfeM" ^ x ^ i k, "int", prim ("int_andb", ["vfeS" ^ x ^ i k, "255"], int2))])
            @ [("vfeH" ^ x ^ i k, "char", prim ("int_to_char", ["vfeM" ^ x ^ i k], "int -> char")),
               ("vfeU" ^ x ^ i k, "unit", prim ("bytes_update", ["vfeB" ^ x, i (k + 1), "vfeH" ^ x ^ i k],
                                               "(bytearray * int * char) -> unit"))]
        in
          lets ([("vfeB" ^ x, "bytearray", prim ("bytes_new", ["9", fill], "(int * int) -> bytearray")),
                 ("vfeK" ^ x, "char", prim ("int_to_char", ["vfeC"], "int -> char")),
                 ("vfeU" ^ x, "unit", prim ("bytes_update", ["vfeB" ^ x, "0", "vfeK" ^ x], "(bytearray * int * char) -> unit"))]
                @ List.concat (List.tabulate (count, byte)),
                "(return " ^ prim ("bytes_extract", ["vfeB" ^ x, "0", "9"], "(bytearray * int * int) -> string") ^ ")")
        end
      fun eq (v, a, b) = (v, "bool", prim ("poly_eq", [a, b], "(int * int) -> bool"))
    in
      fnText ("gffEncInt", [("vfeC", "int"), ("vfeN", "int")], "string", "ffi_enc_int",
              lets ([("vfeT", "int", prim ("int_asr", ["vfeN", "32"], int2)), eq ("vfeZ", "vfeT", "0"), eq ("vfeO", "vfeT", "~1")],
                    "(if vfeZ " ^ bytes ("z", "0", 4) ^ " (if vfeO " ^ bytes ("o", "255", 4) ^ " " ^ bytes ("", "0", 8) ^ "))"))
    end

  (* nine bytes: a type code and the eight of a word *)
  val encWord =
    let
      fun byte k =
        (if k = 0 then [("vfdM0", W, prim ("word64_andb", ["vfdW", "(0w255 : " ^ W ^ ")"], W2 ^ " -> " ^ W))]
         else [("vfdS" ^ i k, W, prim ("word64_lsr", ["vfdW", "0w" ^ i (8 * k)], "(" ^ W ^ " * word) -> " ^ W)),
               ("vfdM" ^ i k, W, prim ("word64_andb", ["vfdS" ^ i k, "(0w255 : " ^ W ^ ")"], W2 ^ " -> " ^ W))])
        @ [("vfdN" ^ i k, "int", prim ("word64_to_int", ["vfdM" ^ i k], W ^ " -> int")),
           ("vfdH" ^ i k, "char", prim ("int_to_char", ["vfdN" ^ i k], "int -> char")),
           ("vfdU" ^ i k, "unit", prim ("bytes_update", ["vfdB", i (k + 1), "vfdH" ^ i k], "(bytearray * int * char) -> unit"))]
    in
      fnText ("gffEncWord", [("vfdC", "int"), ("vfdW", W)], "string", "ffi_enc_word",
              lets ([("vfdB", "bytearray", prim ("bytes_new", ["9", "0"], "(int * int) -> bytearray")),
                     ("vfdK", "char", prim ("int_to_char", ["vfdC"], "int -> char")),
                     ("vfdU", "unit", prim ("bytes_update", ["vfdB", "0", "vfdK"], "(bytearray * int * char) -> unit"))]
                    @ List.concat (List.tabulate (8, byte)),
                    "(return " ^ prim ("bytes_extract", ["vfdB", "0", "9"], "(bytearray * int * int) -> string") ^ ")"))
    end

  (* nine bytes: a type code and the eight of a Double's bits *)
  val encReal =
    fnText ("gffEncReal", [("vgeC", "int"), ("vgeR", "real")], "string", "ffi_enc_real",
            lets ([("vgeW", W, prim ("real_to_bits", ["vgeR"], "real -> " ^ W))], "(return " ^ app ("gffEncWord", ["vgeC", "vgeW"]) ^ ")"))

  val toW = "int -> " ^ W
  fun foreign (v, args) = (v, RT, prim ("foreign", args, FT))
  fun release7 (v, id) = foreign (v, ["7", id, zero, "\"\"", "\"\""])

  val midText = String.concatWith "\n"
    ["(val gffPending : " ^ P ^ " (return " ^ prim ("ref_new", ["(con0 0 : (exn option))"], "(exn option) -> " ^ P) ^ "))",
     "(val gffErrno : (int ref) (return " ^ prim ("ref_new", ["0"], "int -> (int ref)") ^ "))",
     "(val gffProgram : (int ref) (return " ^ prim ("ref_new", ["0"], "int -> (int ref)") ^ "))",
     "(val gffHeld : (" ^ W ^ " ref) (return " ^ prim ("ref_new", [zero], W ^ " -> (" ^ W ^ " ref)") ^ "))",
     "(val gffWrappers : (string ref) (return " ^ prim ("ref_new", ["\"\""], "string -> (string ref)") ^ "))",
     "(funs",
     (* an IOError of Rune's text, of the kind other *)
     fnText ("gffError", [("vfmM", "string")], "exn", "ffi_error",
             lets ([("vfmT", "string", prim ("string_concat", ["\"foreign: \"", "vfmM"], "(string * string) -> string")),
                    ("vfmU", "(string * int * string * int)", "(tuple vfmT 8 \"\" ~1)")],
                   "(return (mkexn grtIOError vfmU))")),
     intAt, wordAtText, realAt, encInt, encWord, encReal,
     (* one request of the bridge, or the IOError of its failure *)
     fnText ("gffRequest", [("vfqO", "int"), ("vfqI", "int"), ("vfqA", "int"), ("vfqM", "string"), ("vfqD", "string")], RT,
             "ffi_request",
             lets ([("vfqJ", W, prim ("word64_from_int", ["vfqI"], toW)), ("vfqB", W, prim ("word64_from_int", ["vfqA"], toW)),
                    foreign ("vfqR", ["vfqO", "vfqJ", "vfqB", "vfqM", "vfqD"]), ("vfqK", "bool", "(select 0 vfqR)")],
                   "(if vfqK (return vfqR) " ^ lets ([("vfqT", "string", "(select 3 vfqR)")], raising ("vfqE", "vfqT")) ^ ")")),
     (* the identity a request gives *)
     fnText ("gffId", [("vfiO", "int"), ("vfiI", "int"), ("vfiA", "int"), ("vfiM", "string"), ("vfiD", "string")], "int", "ffi_id",
             lets ([("vfiR", RT, app ("gffRequest", ["vfiO", "vfiI", "vfiA", "vfiM", "vfiD"])), ("vfiW", W, "(select 1 vfiR)")],
                   "(return " ^ prim ("word64_to_int", ["vfiW"], W ^ " -> int") ^ ")")),
     (* a library: "" the program's own namespace, opened once (G02) *)
     fnText ("gffLibrary", [("vflL", "string")], "int", "ffi_library",
             lets ([("vflE", "bool", prim ("string_eq", ["vflL", "\"\""], "(string * string) -> bool"))],
                   "(if vflE "
                   ^ lets ([("vflP", "int", prim ("ref_get", ["gffProgram"], "(int ref) -> int")),
                            ("vflZ", "bool", prim ("poly_eq", ["vflP", "0"], "(int * int) -> bool"))],
                           "(if vflZ "
                           ^ lets ([("vflN", "int", app ("gffId", ["20", "0", "0", "\"\"", "\"\""])),
                                    ("vflU", "unit", prim ("ref_set", ["gffProgram", "vflN"], "((int ref) * int) -> unit"))],
                                   "(return vflN)")
                           ^ " (return vflP))")
                   ^ " (return " ^ app ("gffId", ["1", "0", "0", "vflL", "\"\""]) ^ "))")),
     (* a library other than the program's released where it has not the
        symbol (gffLookup): one that has it stays open, as Rune keeps a
        library while a symbol of it lives *)
     fnText ("gffLeave", [("vfvL", "string"), ("vfvB", "int")], "unit", "ffi_leave",
             lets ([("vfvE", "bool", prim ("string_eq", ["vfvL", "\"\""], "(string * string) -> bool"))],
                   "(if vfvE (return ()) "
                   ^ lets ([("vfvJ", W, prim ("word64_from_int", ["vfvB"], toW)), release7 ("vfvR", "vfvJ")], "(return ())") ^ ")")),
     fnText ("gffLookup", [("vfkL", "string"), ("vfkS", "string")], "int", "ffi_lookup",
             lets ([("vfkB", "int", app ("gffLibrary", ["vfkL"])), ("vfkJ", W, prim ("word64_from_int", ["vfkB"], toW)),
                    foreign ("vfkR", ["2", "vfkJ", zero, "vfkS", "\"\""]), ("vfkK", "bool", "(select 0 vfkR)")],
                   "(if vfkK " ^ lets ([("vfkW", W, "(select 1 vfkR)")], "(return " ^ prim ("word64_to_int", ["vfkW"], W ^ " -> int") ^ ")")
                   ^ " " ^ lets ([("vfkU", "unit", app ("gffLeave", ["vfkL", "vfkB"]))], "(return 0)") ^ ")")),
     fnText ("gffPrepare", [("vfpF", "int"), ("vfpM", "string")], "int", "ffi_prepare",
             "(return " ^ app ("gffId", ["8", "vfpF", "0", "vfpM", "\"\""]) ^ ")"),
     (* a call by addresses (D29's address_call): the pending exception of
        the call around it kept, its own raised once native control is
        back (D31); the errno C left kept (G28) *)
     fnText ("gffInvoke", [("vfnC", "int"), ("vfnA", "string")], RT, "ffi_invoke",
             lets ([("vfnO", "(exn option)", prim ("ref_get", ["gffPending"], P ^ " -> (exn option)")),
                    ("vfnU", "unit", prim ("ref_set", ["gffPending", "(con0 0 : (exn option))"], "(" ^ P ^ " * (exn option)) -> unit")),
                    ("vfnJ", W, prim ("word64_from_int", ["vfnC"], toW)),
                    ("vfnR", RT, prim ("address_call", ["vfnJ", "vfnA"], "(" ^ W ^ " * string) -> " ^ RT)),
                    ("vfnP", "(exn option)", prim ("ref_get", ["gffPending"], P ^ " -> (exn option)")),
                    ("vfnV", "unit", prim ("ref_set", ["gffPending", "vfnO"], "(" ^ P ^ " * (exn option)) -> unit")),
                    ("vfnN", "int", "(select 4 vfnR)"),
                    ("vfnX", "unit", prim ("ref_set", ["gffErrno", "vfnN"], "((int ref) * int) -> unit"))],
                   "(case vfnP (1 " ^ lets ([("vfnE", "exn", "(decon 1 vfnP : (exn option))")], "(raise vfnE)") ^ ") (else "
                   ^ lets ([("vfnK", "bool", "(select 0 vfnR)")],
                           "(if vfnK (return vfnR) " ^ lets ([("vfnT", "string", "(select 3 vfnR)")], raising ("vfnY", "vfnT")) ^ ")")
                   ^ "))")),
     (* an integer result's eight bytes; where the upper four are all
        zeros or all ones, as a result of 32 bits or fewer has them, the
        lower four alone read *)
     fnText ("gffCall", [("vfcC", "int"), ("vfcA", "string")], "int", "ffi_call",
             lets ([("vfcR", RT, app ("gffInvoke", ["vfcC", "vfcA"])), ("vfcB", "string", "(select 2 vfcR)"),
                    ("vfcN", "int", prim ("string_size", ["vfcB"], "string -> int")),
                    ("vfcQ", "bool", prim ("poly_eq", ["vfcN", "8"], "(int * int) -> bool"))],
                   "(if vfcQ "
                   ^ lets ([("vfcH", "string", prim ("string_extract", ["vfcB", "4", "4"], "(string * int * int) -> string")),
                            ("vfcZ", "bool", prim ("string_eq", ["vfcH", "\"\\000\\000\\000\\000\""], "(string * string) -> bool"))]
                           @ List.concat
                               (List.tabulate (4, fn k =>
                                  [("vfcC" ^ i k, "char", prim ("string_sub", ["vfcB", i k], "(string * int) -> char")),
                                   ("vfcD" ^ i k, "int", prim ("char_ord", ["vfcC" ^ i k], "char -> int"))]
                                  @ (if k = 0 then []
                                     else [("vfcM" ^ i k, "int", prim ("int_lsl", ["vfcD" ^ i k, i (8 * k)], int2)),
                                           ("vfcL" ^ i k, "int", prim ("int_orb", [if k = 1 then "vfcD0" else "vfcL" ^ i (k - 1),
                                                                                  "vfcM" ^ i k], int2))]))),
                           "(if vfcZ (return vfcL3) "
                           ^ lets ([("vfcO", "bool", prim ("string_eq", ["vfcH", "\"\\255\\255\\255\\255\""], "(string * string) -> bool"))],
                                   "(if vfcO (return " ^ prim ("int_sub", ["vfcL3", "4294967296"], int2) ^ ") (return "
                                   ^ app ("gffIntAt", ["vfcB", "0"]) ^ "))")
                           ^ ")")
                   ^ " "
                   ^ lets ([("vfcW", W, "(select 1 vfcR)")], "(return " ^ prim ("word64_to_int", ["vfcW"], W ^ " -> int") ^ ")") ^ ")")),
     (* a result of 64 bits: its eight bytes, or a pointer's address, the
        reply's word *)
     fnText ("gffCallWord", [("vgcC", "int"), ("vgcA", "string")], W, "ffi_call_word",
             lets ([("vgcR", RT, app ("gffInvoke", ["vgcC", "vgcA"])), ("vgcB", "string", "(select 2 vgcR)"),
                    ("vgcN", "int", prim ("string_size", ["vgcB"], "string -> int")),
                    ("vgcQ", "bool", prim ("poly_eq", ["vgcN", "8"], "(int * int) -> bool"))],
                   "(if vgcQ (return " ^ app ("gffWordAt", ["vgcB", "0"]) ^ ") (return (select 1 vgcR)))")),
     fnText ("gffCallReal", [("vfoC", "int"), ("vfoA", "string")], "real", "ffi_call_real",
             lets ([("vfoR", RT, app ("gffInvoke", ["vfoC", "vfoA"])), ("vfoB", "string", "(select 2 vfoR)")],
                   "(return " ^ app ("gffRealAt", ["vfoB", "0"]) ^ ")")),
     fnText ("gffRelease", [("vfzI", "int")], "unit", "ffi_release",
             lets ([("vfzR", RT, app ("gffRequest", ["7", "vfzI", "0", "\"\"", "\"\""]))], "(return ())")),
     fnText ("gffErrnoOf", [("vfyU", "unit")], "int", "ffi_errno", "(return " ^ prim ("ref_get", ["gffErrno"], "(int ref) -> int") ^ ")"),
     (* a callback, the trusted wrapper Rune's is: every exception the
        function raises caught and kept for the call around it, the failure
        value given C in its place, and once one is kept no more of the
        program run in that call (D31); its thunk's address, recorded with
        its identity for gffFreeFunPtr *)
     fnText ("gffWrap", [("vfwM", "string"), ("vfwD", "string"), ("vfwF", "(string -> (unit -> string))")], W, "ffi_wrap",
             lets ([("vfwX", "string", prim ("string_concat", ["vfwD", "\"\\001\""], "(string * string) -> string"))],
                   "(fun (fn vfwT ((vfwI : string)) : string \"ffi_callback\" "
                   ^ lets ([("vfwP", "(exn option)", prim ("ref_get", ["gffPending"], P ^ " -> (exn option)"))],
                           "(case vfwP (1 (return vfwX)) (else (handle vfwE "
                           ^ lets ([("vfwG", "(unit -> string)", app ("vfwF", ["vfwI"])), ("vfwV", "string", app ("vfwG", ["()"]))],
                                   "(return " ^ prim ("string_concat", ["vfwV", "\"\\000\""], "(string * string) -> string") ^ ")")
                           ^ " "
                           ^ lets ([("vfwK", "(exn option)", "(con 1 vfwE : (exn option))"),
                                    ("vfwU", "unit", prim ("ref_set", ["gffPending", "vfwK"], "(" ^ P ^ " * (exn option)) -> unit"))],
                                   "(return vfwX)")
                           ^ ")))")
                   ^ ") "
                   ^ lets ([("vfwC", CB, prim ("foreign_callback", ["vfwM", "vfwD", "vfwT"],
                                               "(string * string * (string -> string)) -> " ^ CB)),
                            ("vfwO", "bool", "(select 0 vfwC)")],
                           "(if vfwO "
                           ^ lets ([("vfwW", W, "(select 1 vfwC)"),
                                    ("vfwA", W, prim ("address_of", ["vfwW"], W ^ " -> " ^ W)),
                                    ("vfwR", "unit", app ("gffRecord", ["vfwA", "vfwW"]))],
                                   "(return vfwA)")
                           ^ " " ^ lets ([("vfwY", "string", "(select 2 vfwC)")], raising ("vfwZ", "vfwY")) ^ ")")
                   ^ ")")),
     (* a wrapper's address and its callback's identity, sixteen bytes,
        added to the table *)
     fnText ("gffRecord", [("vgkA", W), ("vgkI", W)], "unit", "ffi_record",
             lets ([("vgkE", "string", app ("gffEncWord", ["0", "vgkA"])),
                    ("vgkF", "string", app ("gffEncWord", ["0", "vgkI"])),
                    ("vgkG", "string", prim ("string_extract", ["vgkE", "1", "8"], "(string * int * int) -> string")),
                    ("vgkH", "string", prim ("string_extract", ["vgkF", "1", "8"], "(string * int * int) -> string")),
                    ("vgkT", "string", prim ("ref_get", ["gffWrappers"], "(string ref) -> string")),
                    ("vgkJ", "string", prim ("string_concat", ["vgkG", "vgkH"], "(string * string) -> string")),
                    ("vgkK", "string", prim ("string_concat", ["vgkT", "vgkJ"], "(string * string) -> string")),
                    ("vgkU", "unit", prim ("ref_set", ["gffWrappers", "vgkK"], "((string ref) * string) -> unit"))],
                   "(return ())")),
     (* the offset of an address's record in the table from o, ~1 where
        none is *)
     fnText ("gffFind", [("vgnT", "string"), ("vgnW", W), ("vgnO", "int")], "int", "ffi_find",
             lets ([("vgnS", "int", prim ("string_size", ["vgnT"], "string -> int")),
                    ("vgnE", "bool", prim ("int_lt", ["vgnO", "vgnS"], "(int * int) -> bool"))],
                   "(if vgnE "
                   ^ lets ([("vgnA", W, app ("gffWordAt", ["vgnT", "vgnO"])),
                            ("vgnQ", "bool", prim ("poly_eq", ["vgnA", "vgnW"], W2 ^ " -> bool"))],
                           "(if vgnQ (return vgnO) "
                           ^ lets ([("vgnP", "int", prim ("int_add", ["vgnO", "16"], int2))],
                                   "(return " ^ app ("gffFind", ["vgnT", "vgnW", "vgnP"]) ^ ")")
                           ^ ")")
                   ^ " (return ~1))")),
     (* freeHaskellFunPtr: the wrapper's callback released and its record
        taken out; nothing for 0, an IOError for an address no wrapper
        gave *)
     fnText ("gffFreeFunPtr", [("vgfW", W)], "unit", "ffi_free_fun_ptr",
             lets ([isZero ("vgfZ", "vgfW")],
                   "(if vgfZ (return ()) "
                   ^ lets ([("vgfT", "string", prim ("ref_get", ["gffWrappers"], "(string ref) -> string")),
                            ("vgfO", "int", app ("gffFind", ["vgfT", "vgfW", "0"])),
                            ("vgfN", "bool", prim ("int_lt", ["vgfO", "0"], "(int * int) -> bool"))],
                           "(if vgfN " ^ raising ("vgfE", "\"freeHaskellFunPtr of a function pointer no wrapper made\"") ^ " "
                           ^ lets ([("vgfP", "int", prim ("int_add", ["vgfO", "8"], int2)),
                                    ("vgfI", W, app ("gffWordAt", ["vgfT", "vgfP"])),
                                    ("vgfQ", "int", prim ("int_add", ["vgfO", "16"], int2)),
                                    ("vgfS", "int", prim ("string_size", ["vgfT"], "string -> int")),
                                    ("vgfL", "int", prim ("int_sub", ["vgfS", "vgfQ"], int2)),
                                    ("vgfA", "string", prim ("string_extract", ["vgfT", "0", "vgfO"], "(string * int * int) -> string")),
                                    ("vgfB", "string", prim ("string_extract", ["vgfT", "vgfQ", "vgfL"], "(string * int * int) -> string")),
                                    ("vgfC", "string", prim ("string_concat", ["vgfA", "vgfB"], "(string * string) -> string")),
                                    ("vgfU", "unit", prim ("ref_set", ["gffWrappers", "vgfC"], "((string ref) * string) -> unit")),
                                    release7 ("vgfR", "vgfI"),
                                    ("vgfK", "bool", "(select 0 vgfR)")],
                                   "(if vgfK (return ()) " ^ lets ([("vgfY", "string", "(select 3 vgfR)")], raising ("vgfX", "vgfY")) ^ ")")
                           ^ ")")
                   ^ ")")),
     (* an identity's address, 0 of 0 *)
     fnText ("gffAddress", [("vgaI", "int")], W, "ffi_address",
             lets ([("vgaZ", "bool", prim ("poly_eq", ["vgaI", "0"], "(int * int) -> bool"))],
                   "(if vgaZ (return " ^ zero ^ ") "
                   ^ lets ([("vgaJ", W, prim ("word64_from_int", ["vgaI"], toW))], "(return " ^ prim ("address_of", ["vgaJ"], W ^ " -> " ^ W) ^ ")")
                   ^ ")")),
     (* an address's identity, adopted, 0 of 0 *)
     fnText ("gffAdopt", [("vgdW", W)], "int", "ffi_adopt",
             lets ([isZero ("vgdZ", "vgdW")],
                   "(if vgdZ (return 0) "
                   ^ lets ([("vgdI", W, prim ("address_adopt", ["vgdW"], W ^ " -> " ^ W))],
                           "(return " ^ prim ("word64_to_int", ["vgdI"], W ^ " -> int") ^ ")")
                   ^ ")")),
     (* a callback's pointer result, an identity C is given: the one held
        for the result before released, since that callback has returned *)
     fnText ("gffAdoptResult", [("vguW", W)], "int", "ffi_adopt_result",
             lets ([("vguH", W, prim ("ref_get", ["gffHeld"], "(" ^ W ^ " ref) -> " ^ W)), isZero ("vguE", "vguH")],
                   "(if vguE (return " ^ app ("gffHold", ["vguW"]) ^ ") "
                   ^ lets ([release7 ("vguR", "vguH")], "(return " ^ app ("gffHold", ["vguW"]) ^ ")") ^ ")")),
     fnText ("gffHold", [("vghW", W)], "int", "ffi_hold",
             lets ([isZero ("vghZ", "vghW")],
                   "(if vghZ "
                   ^ lets ([("vghU", "unit", prim ("ref_set", ["gffHeld", zero], "((" ^ W ^ " ref) * " ^ W ^ ") -> unit"))], "(return 0)")
                   ^ " "
                   ^ lets ([("vghI", W, prim ("address_adopt", ["vghW"], W ^ " -> " ^ W)),
                            ("vghV", "unit", prim ("ref_set", ["gffHeld", "vghI"], "((" ^ W ^ " ref) * " ^ W ^ ") -> unit"))],
                           "(return " ^ prim ("word64_to_int", ["vghI"], W ^ " -> int") ^ ")")
                   ^ ")")),
     fnText ("gffAlloc", [("vfhN", "int")], "int", "ffi_alloc", "(return " ^ app ("gffId", ["3", "0", "vfhN", "\"\"", "\"\""]) ^ ")"),
     fnText ("gffLive", [("vfjU", "unit")], "int", "ffi_live", "(return " ^ app ("gffId", ["10", "0", "0", "\"\"", "\"\""]) ^ ")"),
     (* D29's peeks and pokes *)
     fnText ("gffPeekInt", [("vgiC", "int"), ("vgiA", W)], "int", "ffi_peek_int",
             "(return " ^ prim ("address_peek_int", ["vgiC", "vgiA"], "(int * " ^ W ^ ") -> int") ^ ")"),
     fnText ("gffPeekWord", [("vgoC", "int"), ("vgoA", W)], W, "ffi_peek_word",
             "(return " ^ prim ("address_peek_word64", ["vgoC", "vgoA"], "(int * " ^ W ^ ") -> " ^ W) ^ ")"),
     fnText ("gffPeekReal", [("vglC", "int"), ("vglA", W)], "real", "ffi_peek_real",
             "(return " ^ prim ("address_peek_real", ["vglC", "vglA"], "(int * " ^ W ^ ") -> real") ^ ")"),
     fnText ("gffPokeInt", [("vgjC", "int"), ("vgjA", W), ("vgjN", "int")], "unit", "ffi_poke_int",
             "(return " ^ prim ("address_poke_int", ["vgjC", "vgjA", "vgjN"], "(int * " ^ W ^ " * int) -> unit") ^ ")"),
     fnText ("gffPokeWord", [("vgpC", "int"), ("vgpA", W), ("vgpN", W)], "unit", "ffi_poke_word",
             "(return " ^ prim ("address_poke_word64", ["vgpC", "vgpA", "vgpN"], "(int * " ^ W ^ " * " ^ W ^ ") -> unit") ^ ")"),
     fnText ("gffPokeReal", [("vgmC", "int"), ("vgmA", W), ("vgmR", "real")], "unit", "ffi_poke_real",
             "(return " ^ prim ("address_poke_real", ["vgmC", "vgmA", "vgmR"], "(int * " ^ W ^ " * real) -> unit") ^ ")"),
     fnText ("gffPeekBytes", [("vgbA", W), ("vgbN", "int")], "string", "ffi_peek_bytes",
             "(return " ^ prim ("address_peek_bytes", ["vgbA", "vgbN"], "(" ^ W ^ " * int) -> string") ^ ")"),
     fnText ("gffPokeBytes", [("vggA", W), ("vggS", "string")], "unit", "ffi_poke_bytes",
             "(return " ^ prim ("address_poke_bytes", ["vggA", "vggS"], "(" ^ W ^ " * string) -> unit") ^ ")")
     ^ ")\n"]

  (* ---- The primitives ---- *)

  fun p (name, ty, doc, run, mid) = {name = name, ty = ty, doc = doc, run = run, mid = mid}

  val prims : F.prim list =
    [p ("ffi_lookup", "(-> !Str !Str World (utuple World !Int))",
        "the identity of a symbol of a library (\"\": the program's own namespace), 0 where it has none",
        fn [l, s] => F.Int (lookup (str l, str s)) | _ => bad "ffi_lookup", "gffLookup"),
     p ("ffi_prepare", "(-> !Int !Str World (utuple World !Int))",
        "a prepared call of a function's identity (a symbol, a pointer adopted) of a metadata string: ABI, result's code, arguments' codes",
        fn [f, m] => F.Int (prepare (int f, str m)) | _ => bad "ffi_prepare", "gffPrepare"),
     p ("ffi_call", "(-> !Int !Str World (utuple World !Int))",
        "a prepared call made by addresses with its encoded arguments: an integer's value modulo 2^63, 0 for void; a callback's exception raised after it",
        fn [c, a] => F.Int (call (int c, str a)) | _ => bad "ffi_call", "gffCall"),
     p ("ffi_call_word", "(-> !Int !Str World (utuple World !Word64))",
        "a prepared call made by addresses with its encoded arguments, of a result of 64 bits: an integer's, or a pointer's address",
        fn [c, a] => F.Word (callWord (int c, str a)) | _ => bad "ffi_call_word", "gffCallWord"),
     p ("ffi_call_real", "(-> !Int !Str World (utuple World !Double))",
        "a prepared call made by addresses with its encoded arguments, of a floating result",
        fn [c, a] => F.Real (callReal (int c, str a)) | _ => bad "ffi_call_real", "gffCallReal"),
     p ("ffi_wrap", "(-> !Str !Str !(-> !Str World (utuple World !Str)) World (utuple World !Word64))",
        "a callback of a metadata string, the nine bytes it gives where its function raises, and its function of the encoded arguments to the encoded result: its thunk's address",
        fn [m, d, F.Fun h] => F.Word (wrapper (str m, str d, h)) | _ => bad "ffi_wrap", "gffWrap"),
     p ("ffi_free_fun_ptr", "(-> !Word64 World World)",
        "releases the callback of a wrapper's address; nothing for 0, an IOError for an address no wrapper gave",
        fn [a] => (freeFunPtr (word a); F.Unit) | _ => bad "ffi_free_fun_ptr", "gffFreeFunPtr"),
     p ("ffi_release", "(-> !Int World World)", "releases an identity: a prepared call, an allocation, a pointer adopted",
        fn [r] => (release (wid (int r)); F.Unit) | _ => bad "ffi_release", "gffRelease"),
     p ("ffi_errno", "(-> World (utuple World !Int))", "the errno the last call left (C's, taken as it returned)",
        fn _ => F.Int (!errno), "gffErrnoOf"),
     p ("ffi_enc_int", "(-> !Int !Int Str)", "an argument of a type code and an Int: nine bytes, the sign extended",
        fn [c, n] => F.Str (encode (int c, Word64.fromLargeInt (Int.toLarge (int n)))) | _ => bad "ffi_enc_int", "gffEncInt"),
     p ("ffi_enc_word", "(-> !Int !Word64 Str)", "an argument of a type code and a Word64: nine bytes",
        fn [c, w] => F.Str (encode (int c, word w)) | _ => bad "ffi_enc_word", "gffEncWord"),
     p ("ffi_enc_real", "(-> !Int !Double Str)", "an argument of a type code and a Double: nine bytes",
        fn [c, d] => F.Str (encode (int c, realBits (real d))) | _ => bad "ffi_enc_real", "gffEncReal"),
     p ("ffi_dec_int", "(-> !Str !Int Int)", "the eight bytes at an offset: an Int, modulo 2^63",
        fn [s, k] => F.Int (wrap (wordAt (str s, int k))) | _ => bad "ffi_dec_int", "gffIntAt"),
     p ("ffi_dec_word", "(-> !Str !Int Word64)", "the eight bytes at an offset: a Word64",
        fn [s, k] => F.Word (wordAt (str s, int k)) | _ => bad "ffi_dec_word", "gffWordAt"),
     p ("ffi_dec_real", "(-> !Str !Int Double)", "the eight bytes at an offset: a Double's bits",
        fn [s, k] => F.Real (bitsReal (wordAt (str s, int k))) | _ => bad "ffi_dec_real", "gffRealAt"),
     p ("ffi_address", "(-> !Int World (utuple World !Word64))", "the address of a live identity of a pointer's kind; 0 of 0",
        fn [r] => F.Word (address (int r)) | _ => bad "ffi_address", "gffAddress"),
     p ("ffi_adopt", "(-> !Word64 World (utuple World !Int))", "an identity of an address, of no extent known, that a call can be prepared on; 0 of 0",
        fn [a] => F.Int (adopt (word a)) | _ => bad "ffi_adopt", "gffAdopt"),
     p ("ffi_adopt_result", "(-> !Word64 World (utuple World !Int))",
        "a callback's pointer result's identity, adopted and held until the next is; 0 of 0",
        fn [a] => F.Int (adoptResult (word a)) | _ => bad "ffi_adopt_result", "gffAdoptResult"),
     p ("ffi_alloc", "(-> !Int World (utuple World !Int))", "zeroed storage of so many bytes, Rune's: its identity",
        fn [n] => F.Int (idOf (#1 (request (3, 0w0, wid (int n), "", "")))) | _ => bad "ffi_alloc", "gffAlloc"),
     p ("ffi_live", "(-> World (utuple World !Int))", "the number of the process's live identities",
        fn _ => F.Int (idOf (#1 (request (10, 0w0, 0w0, "", "")))), "gffLive"),
     p ("ffi_peek_int", "(-> !Int !Word64 World (utuple World !Int))",
        "the integer of a type code of 1 to 6 at an address, sign- or zero-extended (address_peek_int)",
        fn [c, a] => F.Int (#peekInt (!door) (int c, word a)) | _ => bad "ffi_peek_int", "gffPeekInt"),
     p ("ffi_peek_word", "(-> !Int !Word64 World (utuple World !Word64))",
        "the 64 bits of a type code of 7 or 8 at an address, or a pointer (11) (address_peek_word64)",
        fn [c, a] => F.Word (#peekWord64 (!door) (int c, word a)) | _ => bad "ffi_peek_word", "gffPeekWord"),
     p ("ffi_peek_real", "(-> !Int !Word64 World (utuple World !Double))",
        "a float (9), widened, or a double (10) at an address (address_peek_real)",
        fn [c, a] => F.Real (#peekReal (!door) (int c, word a)) | _ => bad "ffi_peek_real", "gffPeekReal"),
     p ("ffi_poke_int", "(-> !Int !Word64 !Int World World)",
        "writes the low bits of an Int at an address as a type code of 1 to 6 says (address_poke_int)",
        fn [c, a, n] => (#pokeInt (!door) (int c, word a, int n); F.Unit) | _ => bad "ffi_poke_int", "gffPokeInt"),
     p ("ffi_poke_word", "(-> !Int !Word64 !Word64 World World)",
        "writes a Word64 at an address as a type code of 7, 8 or 11 says (address_poke_word64)",
        fn [c, a, w] => (#pokeWord64 (!door) (int c, word a, word w); F.Unit) | _ => bad "ffi_poke_word", "gffPokeWord"),
     p ("ffi_poke_real", "(-> !Int !Word64 !Double World World)",
        "writes a Double at an address as a float (9), narrowed, or a double (10) (address_poke_real)",
        fn [c, a, d] => (#pokeReal (!door) (int c, word a, real d); F.Unit) | _ => bad "ffi_poke_real", "gffPokeReal"),
     p ("ffi_peek_bytes", "(-> !Word64 !Int World (utuple World !Str))", "so many bytes at an address (address_peek_bytes)",
        fn [a, n] => F.Str (#peekBytes (!door) (word a, int n)) | _ => bad "ffi_peek_bytes", "gffPeekBytes"),
     p ("ffi_poke_bytes", "(-> !Word64 !Str World World)", "writes bytes at an address (address_poke_bytes)",
        fn [a, s] => (#pokeBytes (!door) (word a, str s); F.Unit) | _ => bad "ffi_poke_bytes", "gffPokeBytes")]

  val family : F.family = {name = "ffi", prims = prims, midText = midText}
end
