(* libraries: test/unit *)
(* Values that OCaml 4.14's Marshal.to_string wrote (lib/ocamlmarshal,
   OCAML_MARSHAL): each is in the comment above it, as OCaml has it, and after
   the header its bytes stand as they were written. *)
structure OCamlMarshalTest =
struct
  open OCamlMarshal

  val same = Expect.eq Int.toString
  val reads = Expect.eq (fn s => s)

  (* The bytes of a value of so many objects: a header of 20 bytes, whose sizes
     in words are nonsense, since nothing reads them, and the value. *)
  fun number (0, _) = ""
    | number (k, n) = number (k - 1, n div 256) ^ str (Char.chr (n mod 256))
  fun headed (objects, length, bytes) =
    "\132\149\166\190" ^ number (4, length) ^ number (4, objects) ^ "sizesize" ^ bytes
  fun value (objects, bytes) = headed (objects, String.size bytes, bytes)

  val shapes = OCamlMarshal.shapes
    [("int", Int), ("text", String), ("float", Float), ("floats", FloatArray), ("ints", Array Int),
     ("pair", Tuple [String, String]),
     (* type tree = Leaf | Node of tree * int * tree *)
     ("tree", Sum (1, [[Named "tree", Int, Named "tree"]])),
     (* type t = A | B | C of int * string | D of t list | E of float * float array *)
     ("t", Sum (2, [[Int, String], [List (Named "t")], [Float, FloatArray]])),
     ("ts", List (Named "t")),
     ("options", List (Option Int)),
     ("boxes", Tuple [Int32, Int64, NativeInt, NativeInt]),
     ("bools", Tuple [Enum 2, Enum 2, Enum 1]),
     ("far", Tuple [Array String, String, Array String]),
     ("halves", Tuple [Any, Skipped]),
     ("late", Tuple [Skipped, Any]),
     ("any", Any),
     ("two ways", Tuple [List Int, Option (Tuple [Int, Int])]),
     ("never", Option (Never "a hole"))]

  (* A value in words: the tag and the fields of a block, with `#` and a number
     where an object is met again. *)
  fun show (m, v) =
    let
      val next = ref 1
      fun hex w = "0x" ^ Word64.toString w
      fun go v =
        if isInt v then Int.toString (int (m, v))
        else if note (m, v) > 0 then "#" ^ Int.toString (note (m, v))
        else
          (setNote (m, v, !next);
           next := !next + 1;
           case tag (m, v) of
             252 => "\"" ^ String.toString (string (m, v)) ^ "\""
           | 253 => hex (word (m, v))
           | 254 => "|" ^ String.concatWith " " (List.tabulate (size (m, v), fn i => hex (element (m, v, i)))) ^ "|"
           | 255 => "_" ^ hex (word (m, v))
           | 251 => IntInf.toString (Word64.toLargeIntX (word (m, v)))
           | t => Int.toString t ^ "("
               ^ String.concatWith " " (List.tabulate (size (m, v), fn i => go (field (m, v, i)))) ^ ")")
    in
      go v
    end

  fun reading (name, text) =
    let val {memory, value, stop, objects, skipped} = read (shapes, name) {text = text, start = 0}
    in
      if stop <> String.size text then "stops at " ^ Int.toString stop
      else show (memory, value) ^ " of " ^ Int.toString objects
           ^ (if skipped = 0 then "" else " less " ^ Int.toString skipped)
    end
    handle Malformed (p, why) => Int.toString p ^ ": " ^ why

  fun gives (name, answer, text) = reads (name ^ ": " ^ answer, answer, fn () => reading (name, text))

  (* What every reader of the whole format has to take. *)
  val written =
    [(* 5, 63, 64, -1, -128, 128, -32768, 40000 *)
     ("int", "5 of 0", value (0, "E")),
     ("int", "63 of 0", value (0, "\127")),
     ("int", "64 of 0", value (0, "\000@")),
     ("int", "~1 of 0", value (0, "\000\255")),
     ("int", "~128 of 0", value (0, "\000\128")),
     ("int", "128 of 0", value (0, "\001\000\128")),
     ("int", "~32768 of 0", value (0, "\001\128\000")),
     ("int", "40000 of 0", value (0, "\002\000\000\156@")),
     (* 1 lsl 30, - (1 lsl 31), 1 lsl 31 *)
     ("int", "1073741824 of 0", value (0, "\003\000\000\000\000@\000\000\000")),
     ("int", "~2147483648 of 0", value (0, "\003\255\255\255\255\128\000\000\000")),
     ("int", "2147483648 of 0", value (0, "\003\000\000\000\000\128\000\000\000")),
     (* max_int, min_int, 1 lsl 61, 1 lsl 61 - 1: beyond the integers that are no object *)
     ("int", "4611686018427387903 of 0", value (0, "\003?\255\255\255\255\255\255\255")),
     ("int", "~4611686018427387904 of 0", value (0, "\003\192\000\000\000\000\000\000\000")),
     ("int", "2305843009213693952 of 0", value (0, "\003 \000\000\000\000\000\000\000")),
     ("int", "2305843009213693951 of 0", value (0, "\003\031\255\255\255\255\255\255\255")),
     (* "abc", String.make 32 'x' *)
     ("text", "\"abc\" of 1", value (1, "#abc")),
     ("text", "\"xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx\" of 1", value (1, "\009 xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx")),
     (* Node (Node (Leaf, 1, Leaf), 2, Node (Leaf, 300, Leaf)) *)
     ("tree", "0(0(0 1 0) 2 0(0 300 0)) of 3", value (3, "\176\176@A@B\176@\001\001,@")),
     (* [A; B; C (7, "seven"); D [A]; E (1.5, [|2.5; -0.0|])] *)
     ("ts", "0(0 0(1 0(0(7 \"seven\") 0(1(0(0 0)) 0(2(0x3FF8000000000000 |0x4004000000000000 0x8000000000000000|) 0))))) of 12",
      value (12, "\160@\160A\160\160G%seven\160\145\160@@\160\162\012\000\000\000\000\000\000\248?\014\002\000\000\000\000\000\000\004@\000\000\000\000\000\000\000\128@")),
     (* let s = "shared" in (s, s), and the same with No_sharing *)
     ("pair", "0(\"shared\" #2) of 2", value (2, "\160&shared\004\001")),
     ("pair", "0(\"shared\" \"shared\") of 3", value (0, "\160&shared&shared")),
     (* [None; Some 3] *)
     ("options", "0(0 0(0(3) 0)) of 3", value (3, "\160@\160\144C@")),
     (* [|1; 2; 3|], [|1; 2; 3; 4; 5; 6; 7; 8; 9|], [||] *)
     ("ints", "0(1 2 3) of 1", value (1, "\176ABC")),
     ("ints", "0(1 2 3 4 5 6 7 8 9) of 1", value (1, "\008\000\000$\000ABCDEFGHI")),
     ("ints", "0() of 0", value (0, "\128")),
     (* (-5l, 0x123456789ABCDEFL, 6n, 0x123456789n) *)
     ("boxes", "0(_0xFFFFFFFFFFFFFFFB _0x123456789ABCDEF _0x6 _0x123456789) of 5",
      value (5, "\192\025_i\000\255\255\255\251\025_j\000\001#Eg\137\171\205\239\025_n\000\001\000\000\000\006\025_n\000\002\000\000\000\001#Eg\137")),
     (* 3.14, infinity, ([||] : float array), {Complex.re = 1.0; im = 2.0} *)
     ("float", "0x40091EB851EB851F of 1", value (1, "\012\031\133\235Q\184\030\009@")),
     ("float", "0x7FF0000000000000 of 1", value (1, "\012\000\000\000\000\000\000\240\127")),
     ("floats", "0() of 0", value (0, "\128")),
     ("floats", "|0x3FF0000000000000 0x4000000000000000| of 1",
      value (1, "\014\002\000\000\000\000\000\000\240?\000\000\000\000\000\000\000@")),
     (* (true, false, ()) *)
     ("bools", "0(1 0 0) of 1", value (1, "\176A@@"))]

  (* What this version of OCaml on this machine does not write, by the
     description of the format in its runtime/caml/intext.h. *)
  val other =
    [("floats", "|0x3FF0000000000000| of 1", value (1, "\013\001\063\240\000\000\000\000\000\000")),
     ("float", "0x3FF0000000000000 of 1", value (1, "\011\063\240\000\000\000\000\000\000")),
     (* the lengths of strings, blocks and arrays in eight bytes, and in more bytes than they need *)
     ("text", "\"abc\" of 1", value (1, "\021\000\000\000\000\000\000\000\003abc")),
     ("text", "\"abc\" of 1", value (1, "\009\003abc")),
     ("text", "\"abc\" of 1", value (1, "\010\000\000\000\003abc")),
     ("ints", "0(1) of 1", value (1, "\008\000\000\004\000A")),
     ("ints", "0(1 2) of 1", value (1, "\019\000\000\000\000\000\000\008\000AB")),
     ("floats", "|0x3FF0000000000000| of 1", value (1, "\015\000\000\000\001\063\240\000\000\000\000\000\000")),
     ("floats", "|0x3FF0000000000000| of 1",
      value (1, "\022\000\000\000\000\000\000\000\001\063\240\000\000\000\000\000\000")),
     ("floats", "|0x3FF0000000000000| of 1",
      value (1, "\023\000\000\000\000\000\000\000\001\000\000\000\000\000\000\240\063")),
     (* references of two, four and eight bytes *)
     ("pair", "0(\"a\" #2) of 2", value (2, "\160!a\005\000\001")),
     ("pair", "0(\"a\" #2) of 2", value (2, "\160!a\006\000\000\000\001")),
     ("pair", "0(\"a\" #2) of 2", value (2, "\160!a\020\000\000\000\000\000\000\000\001")),
     (* a header of 32 bytes *)
     ("int", "5 of 0", "\132\149\166\191rest" ^ number (8, 1) ^ number (8, 0) ^ "sizesizeE")]

  val parts =
    [(* what is kept and not looked at, and what is read over, in whose place is 0 *)
     ("any", "0(0(1 0(\"a\" 0)) |0x0|) of 5", value (5, "\160\160A\160!a@\014\001\000\000\000\000\000\000\000\000")),
     ("halves", "0(0(1 2) 0) of 6 less 4", value (6, "\160\160AB\176!a\160@@\012\000\000\000\000\000\000\000\000")),
     ("late", "0(0 \"b\") of 3 less 1", value (3, "\160!a!b")),
     (* a reference from what is read over to what is kept, and the reverse *)
     ("halves", "0(\"a\" 0) of 2", value (2, "\160!a\004\001")),
     ("late", "23: a reference to an object that was read over", value (2, "\160!a\004\001")),
     (* one object of two types: [1; 2] is not Some (1, 2), and [1] with 0 in it can be neither *)
     ("two ways", "26: a reference to an object of another shape where a constructor is due in two ways",
      value (3, "\160\160A\160B@\004\002")),
     ("options", "0(0(1) 0(#2 0)) of 3", value (3, "\160\144A\160\004\002@"))]

  val refused =
    [("int", "0: no value of OCaml's Marshal begins here", ""),
     ("int", "0: no value of OCaml's Marshal begins here", "\132\149\166"),
     ("int", "0: no value of OCaml's Marshal begins here", "\132\149\166\187"
      ^ String.extract (value (0, "E"), 4, NONE)),
     ("int", "0: a compressed value", "\132\149\166\189" ^ String.extract (value (0, "E"), 4, NONE)),
     ("int", "4: the bytes end too soon", "\132\149\166\190\000"),
     ("int", "0: the bytes end too soon", headed (0, 2, "E")),
     ("int", "0: the bytes end too soon", headed (0, 0, "")),
     ("int", "4: a length of more than there are bytes", headed (0, 1000000, "E")),
     ("int", "0: a header with more objects than bytes", headed (2, 1, "E")),
     ("int", "21: bytes after the value", value (0, "EE")),
     ("text", "0: a header with 2 objects, and 1 are there", value (2, "#abc")),
     ("int", "20: the bytes end too soon", value (0, "\000")),
     ("int", "20: an integer of more than 63 bits", value (0, "\003\064\000\000\000\000\000\000\000")),
     ("int", "20: a string where an integer is due", value (1, "#abc")),
     ("text", "20: the integer 5 where text is due", value (0, "E")),
     ("text", "20: the bytes end too soon", value (1, "$abc")),
     ("ints", "20: a block of tag 1 and size 1 where ints is due", value (1, "\145A")),
     ("ints", "22: the bytes end too soon", value (1, "\176A")),
     ("tree", "23: the integer 1 where tree is due in tree", value (1, "\176@AA")),
     ("tree", "20: a block of tag 0 and size 2 where tree is due", value (1, "\160@A")),
     ("bools", "22: the integer 2 where a constructor is due in bools", value (1, "\176AB@")),
     ("ts", "21: a block of tag 3 and size 1 where t is due in ts", value (2, "\160\147@@")),
     ("never", "21: the integer 0, which would be a hole where nothing is due in never", value (1, "\144@")),
     ("boxes", "41: a boxed integer _j where a boxed integer _n is due in boxes",
      value (3, "\192\025_i\000\000\000\000\001\025_j\000\000\000\000\000\000\000\000\001\025_j\000\000\000\000\000\000\000\000\001")),
     ("boxes", "21: a custom block that is no boxed integer", value (1, "\192\025_x\000\000")),
     ("any", "20: a custom block that is no boxed integer", value (1, "\024_i\000")),
     ("pair", "23: a reference to an object that is not there", value (2, "\160!a\004\003")),
     ("pair", "23: a reference to an object that is not there", value (2, "\160!a\004\000")),
     (* let rec l = 1 :: l in l, held to int list and to nothing *)
     ("options", "21: a value that contains itself", value (1, "\160\004\001@")),
     ("any", "22: a value that contains itself", value (1, "\160A\004\001")),
     (* fun x -> x + 1 *)
     ("any", "20: a block of tag 247 and size 2 where any is due",
      value (1, "\008\000\000\008\247\016\000\000)P\174\023V\168\140\173k\216\217j\182\017\140\174\2189\003\000\128\000\000\000\000\000\002")),
     ("any", "20: a function", value (1, "\016")),
     ("any", "20: a byte that begins no value, 26", value (1, "\026")),
     (* lengths of 2 to the 60th, of a string, a block, an array of floats, and what is read over *)
     ("text", "21: a length of more than there are bytes", value (1, "\021\016\000\000\000\000\000\000\000abc")),
     ("ints", "21: a length of more than there are bytes", value (1, "\019\016\000\000\000\000\000\000\000abc")),
     ("floats", "21: a length of more than there are bytes", value (1, "\023\016\000\000\000\000\000\000\000abc")),
     ("late", "22: a length of more than there are bytes", value (1, "\160\019\016\000\000\000\000\000\000\000abc"))]

  fun all cases () = List.app gives cases

  (* `[|0; 1; ...; 69|]` as strings, its first again, and an array of its first
     two: references of more than 63 objects back. *)
  val far = value (73, "\176\008\000\001\024\000!0!1!2!3!4!5!6!7!8!9\"10\"11\"12\"13\"14\"15\"16\"17\"18\"19\"20\"21\"22\"23\"24\"25\"26\"27\"28\"29\"30\"31\"32\"33\"34\"35\"36\"37\"38\"39\"40\"41\"42\"43\"44\"45\"46\"47\"48\"49\"50\"51\"52\"53\"54\"55\"56\"57\"58\"59\"60\"61\"62\"63\"64\"65\"66\"67\"68\"69\004F\160\004G\004F")
  fun farAway () =
    let
      val {memory = m, value = v, ...} = read (shapes, "far") {text = far, start = 0}
      val a = field (m, v, 0)
    in
      same ("the elements", 70, fn () => size (m, a));
      Expect.that ("each is its number",
                   List.all (fn i => string (m, field (m, a, i)) = Int.toString i) (List.tabulate (70, fn i => i)));
      Expect.that ("the first again", field (m, v, 1) = field (m, a, 0));
      Expect.that ("the second again", field (m, field (m, v, 2), 1) = field (m, a, 1))
    end

  (* More than are read into the room that is made at first. *)
  fun manyCells () =
    let
      val n = 5000
      fun strings k = if k = 0 then "" else strings (k div 2) ^ strings (k div 2) ^ (if k mod 2 = 0 then "" else " ")
      val text = value (n + 1, "\008" ^ number (4, 1024 * n) ^ strings n)
      val {memory = m, value = v, objects, ...} = read (OCamlMarshal.shapes [("a", Array String)], "a") {text = text,
                                                                                                         start = 0}
    in
      same ("the objects", n + 1, fn () => objects);
      same ("the elements", n, fn () => size (m, v));
      reads ("the last", "", fn () => string (m, field (m, v, n - 1)))
    end

  (* A list of 200000: the reader has no depth. *)
  fun deep () =
    let
      val n = 200000
      fun twice (s, 0) = s
        | twice (s, k) = twice (s ^ s, k - 1)
      val text = value (n, String.substring (twice ("\160A", 18), 0, 2 * n) ^ "@")
      val {memory = m, value = v, ...} = read (OCamlMarshal.shapes [("l", List Int)], "l") {text = text, start = 0}
      fun length (v, k) = if isInt v then k else length (field (m, v, 1), k + 1)
    in
      same ("the length", n, fn () => length (v, 0))
    end

  (* 3000 blocks in one another, each said to have as many fields as there are
     bytes after it: 22 million in all, for which there is no room before the
     bytes run out. *)
  fun claims () =
    let
      val n = 3000
      fun blocks k = if k = 0 then "" else "\008" ^ number (4, 1024 * (5 * k - 5)) ^ blocks (k - 1)
    in
      reads ("many claims", "0: the bytes end too soon", fn () => reading ("any", value (n, blocks n ^ "@")))
    end

  (* Every value above with each of its bytes changed, in each of these ways, is
     read or is `Malformed`. *)
  fun damaged () =
    let
      fun change (text, i, c) = String.substring (text, 0, i) ^ str c ^ String.extract (text, i + 1, NONE)
      fun try (name, text) = ignore (read (shapes, name) {text = text, start = 0}) handle Malformed _ => ()
      fun each (name, _, text) =
        List.app (fn i =>
          let val c = Char.ord (String.sub (text, i))
          in
            try (name, String.substring (text, 0, i));
            List.app (fn d => try (name, change (text, i, Char.chr ((c + d) mod 256)))) [1, 16, 64, 128, 255, 256 - c,
                                                                                         511 - c]
          end) (List.tabulate (String.size text, fn i => i))
    in
      List.app each written; List.app each other; List.app each parts;
      List.app (fn (_, a, text) => each ("any", a, text)) (written @ parts)
    end

  fun tables () =
    let fun fails (what, why, defs) = Expect.raises (what, fn Fail m => m = "OCamlMarshal.shapes: " ^ why | _ => false,
                                                     fn () => OCamlMarshal.shapes defs)
    in
      fails ("a name of nothing", "b is not defined", [("a", List (Named "b"))]);
      fails ("a name of two", "a is defined twice", [("a", Int), ("a", String)]);
      fails ("a name of itself", "a is defined as itself", [("a", Named "b"), ("b", Named "a")]);
      Expect.raises ("no such name", fn Fail _ => true | _ => false,
                     fn () => read (shapes, "nothing") {text = value (0, "E"), start = 0})
    end

  (* Values one after the other in one text, each from its own place. *)
  fun places () =
    let
      val text = "before" ^ value (0, "E") ^ value (1, "#abc") ^ "after"
      val {stop, ...} = read (shapes, "int") {text = text, start = 6}
      val {memory = m, value = v, stop = last, ...} = read (shapes, "text") {text = text, start = stop}
    in
      same ("the second's place", 27, fn () => stop);
      reads ("the second", "abc", fn () => string (m, v));
      same ("its end", 51, fn () => last);
      Expect.that ("a place before the text", (ignore (read (shapes, "int") {text = text, start = ~1}); false)
                                              handle Malformed _ => true)
    end

  (* `(x, (x, y))`, where `x` and `y` are both `"abc"`, and `x` is one object. *)
  fun keys () =
    let
      val text = value (4, "\160#abc\160\004\002#abc")
      val {memory = m, value = v, ...} =
        read (OCamlMarshal.shapes [("it", Tuple [String, Tuple [String, String]])], "it") {text = text, start = 0}
      val x = field (m, v, 0) and inner = field (m, v, 1)
      val all = map key [v, x, inner, field (m, inner, 1)]
    in
      Expect.that ("from 1 up", List.all (fn k => k > 0) all);
      Expect.that ("four objects",
                   List.all (fn k => length (List.filter (fn j => j = k) all) = 1) all);
      same ("one object in two places", key x, fn () => key (field (m, inner, 0)))
    end

  val suite =
    Test.describe "ocamlmarshal/read"
      [Test.it "what OCaml writes" (all written),
       Test.it "what the format has beside it" (all other),
       Test.it "what is kept, read over and shared" (all parts),
       Test.it "what is refused" (all refused),
       Test.it "references far back" farAway,
       Test.it "more cells than bytes" manyCells,
       Test.it "a long list" deep,
       Test.it "claims of size" claims,
       Test.it "damage" damaged,
       Test.it "tables" tables,
       Test.it "places" places,
       Test.it "keys" keys]
end

structure OCamlMarshalMain = Main (struct val name = "ocamlmarshal/read" val tests = OCamlMarshalTest.suite end)
val () = OCamlMarshalMain.main ()
