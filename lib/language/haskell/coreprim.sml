(* The primitives of Core, their types written as Core text
   (coreprim_sig.sml). *)
structure CorePrim : CORE_PRIM =
struct
  type prim = {name : string, ty : Core.ty, doc : string}

  (* two arguments of a type, giving another *)
  fun binary (t, r) = "(-> !" ^ t ^ " !" ^ t ^ " " ^ r ^ ")"
  fun unary (t, r) = "(-> !" ^ t ^ " " ^ r ^ ")"
  fun binary' (a, b, r) = "(-> !" ^ a ^ " !" ^ b ^ " " ^ r ^ ")"

  (* the arithmetic and comparisons of a type whose primitives start with p *)
  fun numeric (p, t) =
    List.map (fn (n, d) => (p ^ "_" ^ n, binary (t, t), d))
             [("add", "the sum"), ("sub", "the difference"), ("mul", "the product"),
              ("quot", "the quotient, rounded toward zero; Div for a divisor of 0"),
              ("rem", "the remainder of quot"),
              ("div", "the quotient, rounded down; Div for a divisor of 0"),
              ("mod", "the remainder of div")]
    @ [(p ^ "_neg", unary (t, t), "the negation")]
    @ comparisons (p, t)
  and comparisons (p, t) =
    List.map (fn n => (p ^ "_" ^ n, binary (t, "Bool"), "a comparison")) ["eq", "ne", "lt", "le", "gt", "ge"]

  (* an IO action giving a T: World -> (utuple World T) *)
  fun io t = "(-> World (utuple World " ^ t ^ "))"

  (* the elementary functions, conversions to Int and classes of a
     floating type whose primitives start with p, each of Mid's real
     primitive, its result rounded as `round` says *)
  fun floating (p, t, round) =
    List.map (fn (n, d) => (p ^ "_" ^ n, unary (t, t), d ^ round))
             [("sqrt", "the square root"), ("exp", "e to the power"), ("log", "the natural logarithm"),
              ("sin", "the sine"), ("cos", "the cosine"), ("tan", "the tangent"), ("atan", "the arc tangent"),
              ("sinh", "the hyperbolic sine"), ("cosh", "the hyperbolic cosine"), ("tanh", "the hyperbolic tangent")]
    @ [(p ^ "_atan2", binary (t, t), "the arc tangent of the first over the second, in the quadrant of both" ^ round)]
    @ List.map (fn (n, d) => (p ^ "_" ^ n, unary (t, "Int"), d ^ "; Overflow past Int's range, Domain for a NaN"))
               [("truncate", "the integer toward zero"), ("round", "the nearest integer, an even one at a half"),
                ("ceiling", "the least integer not below"), ("floor", "the greatest integer not above")]
    @ List.map (fn (n, d) => (p ^ "_" ^ n, unary (t, "Bool"), d))
               [("is_nan", "whether it is a NaN"), ("is_infinite", "whether it is an infinity"),
                ("is_negative_zero", "whether it is -0"), ("is_denormalized", "whether it is subnormal")]
    @ [(p ^ "_decode", unary (t, "(utuple !Int !Int)"),
        "m and e of m * 2^e, m with as many bits as the type's mantissa, or 0 and 0 for a zero; Overflow or Domain for an infinity or a NaN"),
       (p ^ "_encode", binary' ("Int", "Int", t), "m * 2^e of m and e, by the Double nearest m" ^ round)]

  (* Int modulo 2^63, and its bits (the haskell2010 roadmap's D21 and D22):
     Mid's primitives of the same names, integer_to_int_wrap Mid's
     intinf_to_int_wrap *)
  val wrapping =
    [("int_add_wrap", binary ("Int", "Int"), "the sum modulo 2^63: its low bits, in two's complement"),
     ("int_sub_wrap", binary ("Int", "Int"), "the difference modulo 2^63"),
     ("int_mul_wrap", binary ("Int", "Int"), "the product modulo 2^63"),
     ("int_quot_wrap", binary ("Int", "Int"), "the quotient, rounded toward zero, modulo 2^63, minBound's by -1 minBound; Div for a divisor of 0"),
     ("int_div_wrap", binary ("Int", "Int"), "the quotient, rounded down, modulo 2^63, minBound's by -1 minBound; Div for a divisor of 0"),
     ("int_neg_wrap", unary ("Int", "Int"), "the negation modulo 2^63: minBound's is minBound"),
     ("int_abs_wrap", unary ("Int", "Int"), "the absolute value modulo 2^63: minBound's is minBound"),
     ("integer_to_int_wrap", unary ("Integer", "Int"), "the Int of an Integer's low bits, modulo 2^63"),
     ("int_andb", binary ("Int", "Int"), "the bitwise and"),
     ("int_orb", binary ("Int", "Int"), "the bitwise or"),
     ("int_xorb", binary ("Int", "Int"), "the bitwise exclusive or"),
     ("int_notb", unary ("Int", "Int"), "the bitwise complement, -1 - i"),
     ("int_lsl", binary ("Int", "Int"), "the first shifted left by the second, modulo 2^63; 0 for a count of 63 or more, or a negative one"),
     ("int_lsr", binary ("Int", "Int"), "the 63 bits of the first shifted right by the second, zeros filling; 0 for a count of 63 or more, or a negative one"),
     ("int_asr", binary ("Int", "Int"), "the first shifted right by the second, its sign filling; 0 or -1 for a count of 63 or more, or a negative one")]


  (* Word and Word64, Mid's word, 63 bits, and Word64.word (the haskell2010
     roadmap's D22): Mid's primitives of the same names, word_eq and
     word64_eq Mid's poly_eq; Int64 a Word64's bits read signed, int64_*
     Mid's of word64_to_int64's *)
  fun wordsOf (p, t, bits) =
    List.map (fn (n, d) => (p ^ "_" ^ n, binary (t, t), d))
             [("add", "the sum modulo " ^ bits), ("sub", "the difference modulo " ^ bits),
              ("mul", "the product modulo " ^ bits), ("div", "the quotient, unsigned; Div for a divisor of 0"),
              ("mod", "the remainder of div"), ("andb", "the bitwise and"), ("orb", "the bitwise or"),
              ("xorb", "the bitwise exclusive or")]
    @ [(p ^ "_neg", unary (t, t), "the negation modulo " ^ bits), (p ^ "_notb", unary (t, t), "the bitwise complement")]
    @ comparisons (p, t)
  val words =
    wordsOf ("word", "Word", "2^63")
    @ [("word_lsl", binary ("Word", "Word"), "the first shifted left by the second, below 63"),
       ("word_lsr", binary ("Word", "Word"), "the first shifted right by the second, zeros filling, below 63"),
       ("word_from_int", unary ("Int", "Word"), "the Word of an Int's 63 bits"),
       ("word_to_int_x", unary ("Word", "Int"), "the Int of a Word's 63 bits, in two's complement")]
    @ wordsOf ("word64", "Word64", "2^64")
    @ [("word64_lsl", binary' ("Word64", "Word", "Word64"), "the first shifted left by the second; 0 for a count of 64 or more"),
       ("word64_lsr", binary' ("Word64", "Word", "Word64"), "the first shifted right by the second, zeros filling; 0 for a count of 64 or more"),
       ("word64_asr", binary' ("Word64", "Word", "Word64"), "the first shifted right by the second, its top bit filling, below 64"),
       ("word64_from_int", unary ("Int", "Word64"), "the Int in two's complement, sign-extended to 64 bits"),
       ("word64_to_int", unary ("Word64", "Int"), "the Int of the same number; Overflow past Int's range"),
       ("word64_to_int_x", unary ("Word64", "Int"), "the Int of the 64 bits read signed; Overflow past Int's range")]
    @ List.map (fn n => ("int64_" ^ n, binary ("Word64", "Bool"), "a comparison of the 64 bits read signed")) ["lt", "le", "gt", "ge"]
    @ List.map (fn (n, d) => ("int64_" ^ n, binary ("Word64", "Word64"), d ^ ", of the 64 bits read signed"))
               [("quot", "the quotient, rounded toward zero; Div for a divisor of 0, Overflow for the least by -1"),
                ("rem", "the remainder of quot; Div for a divisor of 0"),
                ("div", "the quotient, rounded down; Div for a divisor of 0, Overflow for the least by -1"),
                ("mod", "the remainder of div; Div for a divisor of 0")]
  val table =
    numeric ("int", "Int")
    @ wrapping
    @ words
    @ numeric ("integer", "Integer")
    @ [("integer_from_int", unary ("Int", "Integer"), "the Integer of an Int"),
       ("integer_to_int", unary ("Integer", "Int"), "the Int of an Integer; Overflow past Int's range")]
    @ [("char_ord", unary ("Char", "Int"), "the code point"),
       ("char_chr", unary ("Int", "Char"), "the character of a code point; Chr outside 0 to 1114111")]
    @ comparisons ("char", "Char")
    @ List.map (fn (n, d) => ("double_" ^ n, binary ("Double", "Double"), d))
               [("add", "the sum"), ("sub", "the difference"), ("mul", "the product"), ("div", "the quotient")]
    @ [("double_neg", unary ("Double", "Double"), "the negation")]
    @ comparisons ("double", "Double")
    @ [("double_from_int", unary ("Int", "Double"), "the Double nearest an Int"),
       ("double_to_str", unary ("Double", "Str"), "the text Mid's real_to_string gives: 12 digits, ~ for a minus, .0 where there is no point")]
    @ floating ("double", "Double", "")
    @ [("double_pow", binary ("Double", "Double"), "the first to the power of the second, as C's pow")]
    @ List.map (fn (n, d) => ("float_" ^ n, binary ("Float", "Float"), d ^ ", rounded to binary32"))
               [("add", "the sum"), ("sub", "the difference"), ("mul", "the product"), ("div", "the quotient")]
    @ [("float_neg", unary ("Float", "Float"), "the negation")]
    @ comparisons ("float", "Float")
    @ [("float_from_int", unary ("Int", "Float"), "the Double nearest an Int, rounded to binary32"),
       ("float_from_double", unary ("Double", "Float"), "the Double rounded to binary32"),
       ("float_to_double", unary ("Float", "Double"), "the same value, a Double"),
       ("float_to_str", unary ("Float", "Str"), "the text of the value as a Double, as double_to_str gives it")]
    @ floating ("float", "Float", ", rounded to binary32")
    @ [("str_size", unary ("Str", "Int"), "the number of bytes"),
       ("str_byte", binary' ("Str", "Int", "Int"), "the byte at an index, from 0; Subscript outside"),
       ("str_concat", binary ("Str", "Str"), "the bytes of one, then the other's"),
       ("str_from_char", unary ("Char", "Str"), "the bytes of a character in UTF-8"),
       ("str_extract", "(-> !Str !Int !Int Str)", "the bytes from an index, as many as the length; Subscript outside"),
       ("str_eq", binary ("Str", "Bool"), "whether the bytes are the same")]
    @ [("arr_new", "(forall (a) (-> !Int a " ^ io "!(Arr a)" ^ "))", "a new array of so many cells, each holding the value, unforced"),
       ("arr_set", "(forall (a) (-> !(Arr a) !Int a World World))", "puts a value in a cell, unforced; Subscript outside"),
       ("arr_read", "(forall (a) (-> !(Arr a) !Int " ^ io "a" ^ "))", "what a cell holds; Subscript outside"),
       ("arr_get", "(forall (a) (-> !(Arr a) !Int a))", "what a cell of an array no one writes again holds; Subscript outside"),
       ("arr_size", "(forall (a) (-> !(Arr a) Int))", "the number of cells")]
    @ [("con_tag", "(forall (a) (-> !a Int))", "the tag of a value of a data type: its constructor's position among the type's, from 0"),
       ("tag_con", "(forall (a) (-> !Int a))",
        "the constructor of a tag, of a data type whose constructors take no field; a tag of none a case's fault, which no alternative takes")]
    @ [("stable_cast", "(forall (a b) (-> !a b))",
        "the value, unchanged, as one of another type: Foreign.StablePtr's table's, a box of a value at the value's type and at ()'s")]
    @ [("print_str", "(-> !Str World World)", "writes the bytes to standard output"),
       ("print_err", "(-> !Str World World)", "writes the bytes to standard error"),
       ("exit", "(-> !Int World World)", "ends the program with a status, standard output written"),
       ("h_open", "(-> !Str !Int World (utuple World !Int))",
        "opens a file, to read (mode 0), to write from empty (1), to append (2), or to read and write, made where it is not there and kept where it is (3): its handle, or ~1, h_error saying why"),
       ("h_close", "(-> !Int World World)", "closes a handle; nothing for 0 to 2, standard input, output and error"),
       ("h_read", "(-> !Int !Int World (utuple World !Str))",
        "at most so many bytes, waiting for one, and \"\" at the end; an IOError where the read fails"),
       ("h_write", "(-> !Int !Str World (utuple World !Bool))", "writes the bytes: False where it fails, h_error saying why"),
       ("h_flush", "(-> !Int World World)", "writes what a handle holds"),
       ("h_error", "(-> World (utuple World !Str))", "the text of the error of the last h_open or h_write that failed"),
       ("interleave", "(forall (a) (-> " ^ io "a" ^ " " ^ io "a" ^ "))",
        "an action that gives at once a suspension of what the action given gives, which runs it when forced, with a state of its own"),
       ("ref_new", "(forall (a) (-> a " ^ io "!(Ref a)" ^ "))", "a new cell, holding a value it does not force"),
       ("ref_get", "(forall (a) (-> !(Ref a) " ^ io "a" ^ "))", "what a cell holds"),
       ("ref_set", "(forall (a) (-> !(Ref a) a World World))", "puts a value in a cell, unforced"),
       ("real_world", "World", "a state token, for an action run where none is passed"),
       ("sel_mark", "(forall (a b) (-> a b !Int World World))",
        "Wadler's rule (the roadmap's D17, C): the first, a pattern binding's selector of the field the third names of the second, its tuple, marked for the collector, which gives that field of the tuple once the tuple is evaluated")]
    @ [("raise", "(forall (a) (-> !Exn a))", "raises an exception"),
       ("raise_io", "(forall (a) (-> !Exn " ^ io "a" ^ "))", "an action that raises an exception, ioError's"),
       ("exn_error", unary ("Str", "Exn"), "the exception error raises, ErrorCall"),
       ("exn_io", unary ("Str", "Exn"), "an IOError, the one exception catch sees in Haskell 98: a user's, of no file and no handle"),
       ("exn_io_full", "(-> !Int !Str !Str !Int Exn)",
        "an IOError of a kind's code (0 a user's, 1 already exists, 2 does not exist, 3 in use, 4 full, 5 end of file, 6 illegal, 7 permission, 8 other), a text, a file (\"\" for none) and a handle (~1)"),
       ("exn_io_code", unary ("Exn", "Int"), "an IOError's code; 0 for any other exception"),
       ("exn_io_file", unary ("Exn", "Str"), "an IOError's file; \"\" for any other exception"),
       ("exn_io_handle", unary ("Exn", "Int"), "an IOError's handle; ~1 for any other exception"),
       ("exn_pattern", unary ("Str", "Exn"), "the exception of a failed match, PatternMatchFail"),
       ("exn_kind", unary ("Exn", "Int"), "the number of an exception's kind, in exnKinds"),
       ("exn_name", unary ("Exn", "Str"), "the name of an exception's kind"),
       ("exn_message", unary ("Exn", "Str"), "the message an exception holds"),
       ("catch", "(forall (a) (-> " ^ io "a" ^ " (-> !Exn " ^ io "a" ^ ") " ^ io "a" ^ "))",
        "runs an action, and the handler on what it raises: every exception, which the Prelude narrows")]

  (* the families of primitives, each of a file of its own *)
  val families : CorePrimFamily.family list = [CorePrimIo.family, CorePrimSys.family, CorePrimFfi.family]

  val prims =
    List.map (fn (name, ty, doc) => {name = name, ty = CoreText.parseType ty, doc = doc})
             (table @ List.concat (List.map (fn {prims, ...} => List.map (fn {name, ty, doc, ...} => (name, ty, doc)) prims) families))

  fun familyOf name =
    List.foldl (fn (f as {prims, ...} : CorePrimFamily.family, NONE) =>
                     Option.map (fn p => (f, p)) (List.find (fn {name = n, ...} : CorePrimFamily.prim => n = name) prims)
                 | (_, found) => found)
               NONE families

  fun find name = List.find (fn {name = n, ...} => n = name) prims

  local
    val bits = getOpt (Int.precision, 63)
    val modulus = IntInf.pow (IntInf.fromInt 2, bits)
    val half = IntInf.pow (IntInf.fromInt 2, bits - 1)
    fun big (a, b) = (Int.toLarge a, Int.toLarge b)
    (* a count past the bits, a negative one among them *)
    fun out n = n < 0 orelse n >= bits
  in
    fun wrap (i : IntInf.int) : int =
      let val r = IntInf.mod (i, modulus)
      in Int.fromLarge (if IntInf.>= (r, half) then IntInf.- (r, modulus) else r) end
    fun intWrapping name : (int * int -> int) option =
      case name of
        "int_add_wrap" => SOME (wrap o IntInf.+ o big)
      | "int_sub_wrap" => SOME (wrap o IntInf.- o big)
      | "int_mul_wrap" => SOME (wrap o IntInf.* o big)
      | "int_quot_wrap" => SOME (wrap o IntInf.quot o big)
      | "int_div_wrap" => SOME (wrap o IntInf.div o big)
      | "int_neg_wrap" => SOME (fn (a, _) => wrap (IntInf.~ (Int.toLarge a)))
      | "int_abs_wrap" => SOME (fn (a, _) => wrap (IntInf.abs (Int.toLarge a)))
      | "int_andb" => SOME (Int.fromLarge o IntInf.andb o big)
      | "int_orb" => SOME (Int.fromLarge o IntInf.orb o big)
      | "int_xorb" => SOME (Int.fromLarge o IntInf.xorb o big)
      | "int_notb" => SOME (fn (a, _) => ~1 - a)
      | "int_lsl" => SOME (fn (a, n) => if out n then 0 else wrap (IntInf.<< (Int.toLarge a, Word.fromInt n)))
      | "int_lsr" => SOME (fn (a, n) => if out n then 0 else wrap (IntInf.~>> (IntInf.mod (Int.toLarge a, modulus), Word.fromInt n)))
      | "int_asr" => SOME (fn (a, n) => if out n then (if a < 0 then ~1 else 0) else Int.fromLarge (IntInf.~>> (Int.toLarge a, Word.fromInt n)))
      | _ => NONE
  end

  val exnKinds = ["ErrorCall", "IOError", "PatternMatchFail", "NonTermination", "Div", "Overflow", "Subscript", "Chr", "Domain"]
end
