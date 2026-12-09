(* Implements: CORE_PRIM_FFI *)
structure CorePrimFfi :> CORE_PRIM_FFI =
struct
  structure F = CorePrimFamily
  structure R = RuneForeign

  (* ---- The interpreter's: over RuneForeign's public API (D33's (ii)) ---- *)

  fun failure message = F.IOError (8, "foreign: " ^ message, "", ~1)

  (* f's result, a failure of the bridge an IOError; what a callback raised
     passes through, as the compiled code's call raises it *)
  fun guarded f = f () handle R.Error {message, ...} => raise failure message

  (* the resources Haskell holds, by identity: 0 is none *)
  val slots : R.resource option array ref = ref (Array.array (64, NONE))
  val next = ref 1
  val errno = ref 0
  val program : int option ref = ref NONE

  fun reset () = (slots := Array.array (64, NONE); next := 1; errno := 0; program := NONE)

  fun register r =
    let
      val i = !next
      val () =
        if i < Array.length (!slots) then ()
        else
          let val bigger = Array.array (2 * Array.length (!slots), NONE)
          in Array.copy {src = !slots, dst = bigger, di = 0}; slots := bigger end
    in
      Array.update (!slots, i, SOME r); next := i + 1; i
    end

  fun find i = if i > 0 andalso i < !next then Array.sub (!slots, i) else NONE

  fun resource i = case find i of SOME r => r | NONE => raise failure "invalid foreign resource"

  fun forget i = if i > 0 andalso i < !next then Array.update (!slots, i, NONE) else ()

  (* the identity of an address of a call or a callback, NONE for 0 *)
  fun address 0 = NONE
    | address i = SOME (resource i)

  fun scalar code =
    case code of
      0 => R.Void | 1 => R.SInt8 | 2 => R.UInt8 | 3 => R.SInt16 | 4 => R.UInt16 | 5 => R.SInt32 | 6 => R.UInt32
    | 7 => R.SInt64 | 8 => R.UInt64 | 9 => R.Float32 | 10 => R.Float64 | 11 => R.Pointer
    | _ => raise failure "invalid foreign call specification"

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

  (* an argument of the wire, its code and its word, as RuneForeign has it *)
  fun argument (code, w) =
    case code of
      1 => R.Signed (Int64.fromLarge (Word64.toLargeIntX w)) | 3 => R.Signed (Int64.fromLarge (Word64.toLargeIntX w))
    | 5 => R.Signed (Int64.fromLarge (Word64.toLargeIntX w)) | 7 => R.Signed (Int64.fromLarge (Word64.toLargeIntX w))
    | 2 => R.Unsigned w | 4 => R.Unsigned w | 6 => R.Unsigned w | 8 => R.Unsigned w
    | 9 => R.Real (bitsReal w) | 10 => R.Real (bitsReal w)
    | 11 => R.Address (address (Word64.toInt w))
    | 0 => R.Signed (Int64.fromInt 0)
    | _ => raise failure "invalid foreign call specification"

  fun arguments data =
    if size data mod 9 <> 0 then raise failure "invalid foreign call specification"
    else List.tabulate (size data div 9, fn i => argument (Char.ord (String.sub (data, 9 * i)), wordAt (data, 9 * i + 1)))

  (* a metadata string's ABI, result and arguments *)
  fun metadata m =
    if size m < 2 then raise failure "invalid foreign call specification"
    else (Char.ord (String.sub (m, 0)), Char.ord (String.sub (m, 1)),
          List.map Char.ord (String.explode (String.extract (m, 2, NONE))))

  fun library lib =
    if lib = "" then
      case !program of
        SOME i => resource i
      | NONE => let val r = R.openProgram () in program := SOME (register r); r end
    else R.openLibrary lib

  (* a library other than the program's released where it has not the
     symbol: one that has it stays open, as Rune keeps a library while a
     symbol of it lives *)
  fun lookup (lib, sym) =
    let val l = library lib
    in
      register (R.symbol (l, sym)) handle R.Error _ => ((if lib = "" then () else R.release l); 0)
    end

  fun prepare (f, m) =
    let val (abi, result, args) = metadata m
    in register (R.prepare {symbol = resource f, abi = abi, result = scalar result, arguments = List.map scalar args}) end

  fun invoke (c, data) =
    let val r as {error = {number, ...}, ...} = R.invoke (resource c, arguments data)
    in errno := number; r end

  fun call (c, data) =
    case invoke (c, data) of
      {pointer = SOME p, ...} => register p
    | {bytes, ...} => if size bytes = 8 then wrap (wordAt (bytes, 0)) else 0

  fun callReal (c, data) =
    case invoke (c, data) of
      {bytes, ...} => if size bytes = 8 then bitsReal (wordAt (bytes, 0)) else 0.0

  (* a callback: its arguments encoded for the function, the identities
     of their pointers held only while it runs, and what it gives decoded *)
  fun wrapper (m, d, h) =
    let
      val (abi, result, codes) = metadata m
      fun give bytes = argument (result, if size bytes >= 9 then wordAt (bytes, 1) else 0w0)
      fun function args =
        let
          val held = ref []
          fun wire (code, a) =
            encode (code, case a of
                            R.Signed n => Word64.fromLargeInt (Int64.toLarge n)
                          | R.Unsigned w => w
                          | R.Real r => realBits r
                          | R.Address NONE => 0w0
                          | R.Address (SOME p) => let val i = register p in held := i :: !held; Word64.fromInt i end)
          val data = String.concat (ListPair.map wire (codes, args))
          val given = (h [F.Str data] handle e => (List.app forget (!held); raise e))
        in
          List.app forget (!held);
          case given of
            F.Str bytes => give bytes
          | _ => raise failure "a callback's function gives no bytes"
        end
    in
      register (R.callback {abi = abi, result = scalar result, arguments = List.map scalar codes, function = function,
                            failure = R.Default (give d)})
    end

  fun int v = case v of F.Int i => i | _ => raise failure "an Int is wanted"
  fun str v = case v of F.Str s => s | _ => raise failure "a Str is wanted"
  fun real v = case v of F.Real r => r | _ => raise failure "a Double is wanted"

  fun bad name = raise Fail ("CorePrimFfi: " ^ name ^ " given other arguments")

  (* ---- Mid's text ---- *)

  val W = "Word64.word"
  val RT = "(bool * Word64.word * string * string * int * word)"
  val FT = "(int * Word64.word * Word64.word * string * string) -> " ^ RT
  val P = "((exn option) ref)"
  val CB = "(bool * Word64.word * string * int * word)"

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

  (* the Double whose bits are the eight bytes of s at o *)
  val realAt =
    let
      fun byte k =
        (if k = 0 then [] else [("vfxP" ^ i k, "int", prim ("int_add", ["vfxO", i k], int2))])
        @ [("vfxC" ^ i k, "char", prim ("string_sub", ["vfxS", if k = 0 then "vfxO" else "vfxP" ^ i k], "(string * int) -> char")),
           ("vfxN" ^ i k, "int", prim ("char_ord", ["vfxC" ^ i k], "char -> int")),
           ("vfxW" ^ i k, W, prim ("word64_from_int", ["vfxN" ^ i k], "int -> " ^ W))]
        @ (if k = 0 then []
           else [("vfxL" ^ i k, W, prim ("word64_lsl", ["vfxW" ^ i k, "0w" ^ i (8 * k)], "(" ^ W ^ " * word) -> " ^ W)),
                 ("vfxA" ^ i k, W, prim ("word64_orb", [if k = 1 then "vfxW0" else "vfxA" ^ i (k - 1), "vfxL" ^ i k],
                                        "(" ^ W ^ " * " ^ W ^ ") -> " ^ W))])
    in
      fnText ("gffRealAt", [("vfxS", "string"), ("vfxO", "int")], "real", "ffi_real_at",
              lets (List.concat (List.tabulate (8, byte)), "(return " ^ prim ("real_from_bits", ["vfxA7"], W ^ " -> real") ^ ")"))
    end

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

  (* nine bytes: a type code and the eight of a Double's bits *)
  val encReal =
    let
      fun byte k =
        (if k = 0 then [("vfdM0", W, prim ("word64_andb", ["vfdW", "(0w255 : " ^ W ^ ")"], "(" ^ W ^ " * " ^ W ^ ") -> " ^ W))]
         else [("vfdS" ^ i k, W, prim ("word64_lsr", ["vfdW", "0w" ^ i (8 * k)], "(" ^ W ^ " * word) -> " ^ W)),
               ("vfdM" ^ i k, W, prim ("word64_andb", ["vfdS" ^ i k, "(0w255 : " ^ W ^ ")"], "(" ^ W ^ " * " ^ W ^ ") -> " ^ W))])
        @ [("vfdN" ^ i k, "int", prim ("word64_to_int", ["vfdM" ^ i k], W ^ " -> int")),
           ("vfdH" ^ i k, "char", prim ("int_to_char", ["vfdN" ^ i k], "int -> char")),
           ("vfdU" ^ i k, "unit", prim ("bytes_update", ["vfdB", i (k + 1), "vfdH" ^ i k], "(bytearray * int * char) -> unit"))]
    in
      fnText ("gffEncReal", [("vfdC", "int"), ("vfdR", "real")], "string", "ffi_enc_real",
              lets ([("vfdW", W, prim ("real_to_bits", ["vfdR"], "real -> " ^ W)),
                     ("vfdB", "bytearray", prim ("bytes_new", ["9", "0"], "(int * int) -> bytearray")),
                     ("vfdK", "char", prim ("int_to_char", ["vfdC"], "int -> char")),
                     ("vfdU", "unit", prim ("bytes_update", ["vfdB", "0", "vfdK"], "(bytearray * int * char) -> unit"))]
                    @ List.concat (List.tabulate (8, byte)),
                    "(return " ^ prim ("bytes_extract", ["vfdB", "0", "9"], "(bytearray * int * int) -> string") ^ ")"))
    end

  val toW = "int -> " ^ W
  fun foreign (v, args) = (v, RT, prim ("foreign", args, FT))

  val midText = String.concatWith "\n"
    ["(val gffPending : " ^ P ^ " (return " ^ prim ("ref_new", ["(con0 0 : (exn option))"], "(exn option) -> " ^ P) ^ "))",
     "(val gffErrno : (int ref) (return " ^ prim ("ref_new", ["0"], "int -> (int ref)") ^ "))",
     "(val gffProgram : (int ref) (return " ^ prim ("ref_new", ["0"], "int -> (int ref)") ^ "))",
     "(funs",
     (* an IOError of Rune's text, of the kind other *)
     fnText ("gffError", [("vfmM", "string")], "exn", "ffi_error",
             lets ([("vfmT", "string", prim ("string_concat", ["\"foreign: \"", "vfmM"], "(string * string) -> string")),
                    ("vfmU", "(string * int * string * int)", "(tuple vfmT 8 \"\" ~1)")],
                   "(return (mkexn grtIOError vfmU))")),
     intAt, realAt, encInt, encReal,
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
                   ^ lets ([("vfvJ", W, prim ("word64_from_int", ["vfvB"], toW)),
                            foreign ("vfvR", ["7", "vfvJ", "(0w0 : " ^ W ^ ")", "\"\"", "\"\""])], "(return ())") ^ ")")),
     fnText ("gffLookup", [("vfkL", "string"), ("vfkS", "string")], "int", "ffi_lookup",
             lets ([("vfkB", "int", app ("gffLibrary", ["vfkL"])), ("vfkJ", W, prim ("word64_from_int", ["vfkB"], toW)),
                    foreign ("vfkR", ["2", "vfkJ", "(0w0 : " ^ W ^ ")", "vfkS", "\"\""]), ("vfkK", "bool", "(select 0 vfkR)")],
                   "(if vfkK " ^ lets ([("vfkW", W, "(select 1 vfkR)")], "(return " ^ prim ("word64_to_int", ["vfkW"], W ^ " -> int") ^ ")")
                   ^ " " ^ lets ([("vfkU", "unit", app ("gffLeave", ["vfkL", "vfkB"]))], "(return 0)") ^ ")")),
     fnText ("gffPrepare", [("vfpF", "int"), ("vfpM", "string")], "int", "ffi_prepare",
             "(return " ^ app ("gffId", ["8", "vfpF", "0", "vfpM", "\"\""]) ^ ")"),
     (* a call: the pending exception of the call around it kept, its own
        raised once native control is back (D31); the errno C left kept
        (G28) *)
     fnText ("gffInvoke", [("vfnC", "int"), ("vfnA", "string")], RT, "ffi_invoke",
             lets ([("vfnO", "(exn option)", prim ("ref_get", ["gffPending"], P ^ " -> (exn option)")),
                    ("vfnU", "unit", prim ("ref_set", ["gffPending", "(con0 0 : (exn option))"], "(" ^ P ^ " * (exn option)) -> unit")),
                    ("vfnJ", W, prim ("word64_from_int", ["vfnC"], toW)),
                    foreign ("vfnR", ["9", "vfnJ", "(0w0 : " ^ W ^ ")", "\"\"", "vfnA"]),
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
     fnText ("gffCallReal", [("vfoC", "int"), ("vfoA", "string")], "real", "ffi_call_real",
             lets ([("vfoR", RT, app ("gffInvoke", ["vfoC", "vfoA"])), ("vfoB", "string", "(select 2 vfoR)")],
                   "(return " ^ app ("gffRealAt", ["vfoB", "0"]) ^ ")")),
     fnText ("gffRelease", [("vfzI", "int")], "unit", "ffi_release",
             lets ([("vfzR", RT, app ("gffRequest", ["7", "vfzI", "0", "\"\"", "\"\""]))], "(return ())")),
     fnText ("gffErrnoOf", [("vfyU", "unit")], "int", "ffi_errno", "(return " ^ prim ("ref_get", ["gffErrno"], "(int ref) -> int") ^ ")"),
     (* a callback, the trusted wrapper RuneForeign's callback is: every
        exception the function raises caught and kept for the call around
        it, the failure value given C in its place, and once one is kept no
        more of the program run in that call (D31) *)
     fnText ("gffWrap", [("vfwM", "string"), ("vfwD", "string"), ("vfwF", "(string -> (unit -> string))")], "int", "ffi_wrap",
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
                           "(if vfwO " ^ lets ([("vfwW", W, "(select 1 vfwC)")], "(return " ^ prim ("word64_to_int", ["vfwW"], W ^ " -> int") ^ ")")
                           ^ " " ^ lets ([("vfwY", "string", "(select 2 vfwC)")], raising ("vfwZ", "vfwY")) ^ ")")
                   ^ ")")),
     (* the eight bytes of an Int, a length of RuneForeign's read and view *)
     fnText ("gffLength", [("vfgN", "int")], "string", "ffi_length",
             lets ([("vfgE", "string", app ("gffEncInt", ["0", "vfgN"]))],
                   "(return " ^ prim ("string_extract", ["vfgE", "1", "8"], "(string * int * int) -> string") ^ ")")),
     fnText ("gffAlloc", [("vfhN", "int")], "int", "ffi_alloc", "(return " ^ app ("gffId", ["3", "0", "vfhN", "\"\"", "\"\""]) ^ ")"),
     fnText ("gffRead", [("vfrI", "int"), ("vfrO", "int"), ("vfrN", "int")], "string", "ffi_read",
             lets ([("vfrL", "string", app ("gffLength", ["vfrN"])), ("vfrR", RT, app ("gffRequest", ["4", "vfrI", "vfrO", "vfrL", "\"\""]))],
                   "(return (select 2 vfrR))")),
     fnText ("gffWrite", [("vftI", "int"), ("vftO", "int"), ("vftB", "string")], "unit", "ffi_write",
             lets ([("vftR", RT, app ("gffRequest", ["5", "vftI", "vftO", "\"\"", "vftB"]))], "(return ())")),
     fnText ("gffView", [("vfsI", "int"), ("vfsO", "int"), ("vfsN", "int")], "int", "ffi_view",
             lets ([("vfsL", "string", app ("gffLength", ["vfsN"]))], "(return " ^ app ("gffId", ["6", "vfsI", "vfsO", "vfsL", "\"\""]) ^ ")")),
     (* whether two identities are of one address: null only of null *)
     fnText ("gffSame", [("vfbA", "int"), ("vfbB", "int")], "bool", "ffi_same",
             lets ([("vfbZ", "bool", prim ("poly_eq", ["vfbA", "0"], "(int * int) -> bool")),
                    ("vfbY", "bool", prim ("poly_eq", ["vfbB", "0"], "(int * int) -> bool"))],
                   "(if vfbZ (return vfbY) (if vfbY (return (con0 0 : bool)) "
                   ^ lets ([("vfbN", "int", app ("gffId", ["13", "vfbA", "vfbB", "\"\"", "\"\""])),
                            ("vfbQ", "bool", prim ("poly_eq", ["vfbN", "0"], "(int * int) -> bool"))],
                           "(if vfbQ (return (con0 0 : bool)) (return (con0 1 : bool)))")
                   ^ "))")),
     fnText ("gffLive", [("vfjU", "unit")], "int", "ffi_live", "(return " ^ app ("gffId", ["10", "0", "0", "\"\"", "\"\""]) ^ ")")
     ^ ")\n"]

  (* ---- The primitives ---- *)

  fun p (name, ty, doc, run, mid) = {name = name, ty = ty, doc = doc, run = run, mid = mid}

  val prims : F.prim list =
    [p ("ffi_lookup", "(-> !Str !Str World (utuple World !Int))",
        "the identity of a symbol of a library (\"\": the program's own namespace), 0 where it has none",
        fn [l, s] => guarded (fn () => F.Int (lookup (str l, str s))) | _ => bad "ffi_lookup", "gffLookup"),
     p ("ffi_prepare", "(-> !Int !Str World (utuple World !Int))",
        "a prepared call of a function's identity (a symbol, a pointer, a callback) of a metadata string: ABI, result's code, arguments' codes",
        fn [f, m] => guarded (fn () => F.Int (prepare (int f, str m))) | _ => bad "ffi_prepare", "gffPrepare"),
     p ("ffi_call", "(-> !Int !Str World (utuple World !Int))",
        "a prepared call made with its encoded arguments: an integer's value modulo 2^63, a pointer's identity, 0 for void; a callback's exception raised after it",
        fn [c, a] => guarded (fn () => F.Int (call (int c, str a))) | _ => bad "ffi_call", "gffCall"),
     p ("ffi_call_real", "(-> !Int !Str World (utuple World !Double))",
        "a prepared call made with its encoded arguments, of a floating result",
        fn [c, a] => guarded (fn () => F.Real (callReal (int c, str a))) | _ => bad "ffi_call_real", "gffCallReal"),
     p ("ffi_wrap", "(-> !Str !Str !(-> !Str World (utuple World !Str)) World (utuple World !Int))",
        "a callback of a metadata string, the nine bytes it gives where its function raises, and its function of the encoded arguments to the encoded result",
        fn [m, d, F.Fun h] => guarded (fn () => F.Int (wrapper (str m, str d, h))) | _ => bad "ffi_wrap", "gffWrap"),
     p ("ffi_release", "(-> !Int World World)", "releases an identity: a prepared call, a callback, an allocation, a pointer",
        fn [r] => guarded (fn () => (R.release (resource (int r)); forget (int r); F.Unit)) | _ => bad "ffi_release", "gffRelease"),
     p ("ffi_errno", "(-> World (utuple World !Int))", "the errno the last call left (C's, taken as it returned)",
        fn _ => F.Int (!errno), "gffErrnoOf"),
     p ("ffi_enc_int", "(-> !Int !Int Str)", "an argument of a type code and an Int: nine bytes, the sign extended",
        fn [c, n] => F.Str (encode (int c, Word64.fromLargeInt (Int.toLarge (int n)))) | _ => bad "ffi_enc_int", "gffEncInt"),
     p ("ffi_enc_real", "(-> !Int !Double Str)", "an argument of a type code and a Double: nine bytes",
        fn [c, d] => F.Str (encode (int c, realBits (real d))) | _ => bad "ffi_enc_real", "gffEncReal"),
     p ("ffi_dec_int", "(-> !Str !Int Int)", "the eight bytes at an offset: an Int, modulo 2^63",
        fn [s, k] => F.Int (wrap (wordAt (str s, int k))) | _ => bad "ffi_dec_int", "gffIntAt"),
     p ("ffi_dec_real", "(-> !Str !Int Double)", "the eight bytes at an offset: a Double's bits",
        fn [s, k] => F.Real (bitsReal (wordAt (str s, int k))) | _ => bad "ffi_dec_real", "gffRealAt"),
     p ("ffi_alloc", "(-> !Int World (utuple World !Int))", "zeroed storage of so many bytes, Rune's: its identity",
        fn [n] => guarded (fn () => F.Int (register (R.allocate (Word64.fromInt (int n))))) | _ => bad "ffi_alloc", "gffAlloc"),
     p ("ffi_read", "(-> !Int !Int !Int World (utuple World !Str))", "so many bytes of storage from an offset",
        fn [r, k, n] => guarded (fn () => F.Str (R.read (resource (int r), Word64.fromInt (int k), int n))) | _ => bad "ffi_read",
        "gffRead"),
     p ("ffi_write", "(-> !Int !Int !Str World World)", "writes bytes to storage at an offset",
        fn [r, k, b] => guarded (fn () => (R.write (resource (int r), Word64.fromInt (int k), str b); F.Unit)) | _ => bad "ffi_write",
        "gffWrite"),
     p ("ffi_view", "(-> !Int !Int !Int World (utuple World !Int))", "a view of storage from an offset, of a length: its identity",
        fn [r, k, n] => guarded (fn () => F.Int (register (R.view (resource (int r), Word64.fromInt (int k), Word64.fromInt (int n)))))
         | _ => bad "ffi_view", "gffView"),
     p ("ffi_same", "(-> !Int !Int World (utuple World !Bool))", "whether two identities are of one address; 0 only of 0",
        fn [a, b] => guarded (fn () => F.Bool (case (int a, int b) of
                                                 (0, b') => b' = 0
                                               | (_, 0) => false
                                               | (a', b') => R.sameAddress (resource a', resource b')))
         | _ => bad "ffi_same", "gffSame"),
     p ("ffi_live", "(-> World (utuple World !Int))", "the number of the process's live identities",
        fn _ => guarded (fn () => F.Int (Word64.toInt (R.live ()))), "gffLive")]

  val family : F.family = {name = "ffi", prims = prims, midText = midText}
end
