(* libraries: test/unit random unicode json *)
(* JsonLines: the texts it takes and what they are, those it refuses with the
   place, that the pieces a file comes in make no difference, the text that a
   program reads itself, and that it judges as `Json` does. *)
structure JsonLinesTest =
struct
  structure J = JsonLines

  val that = Expect.that

  (* A value as text, to be read in a failure. *)
  fun show v =
    case v of
      J.Null => "null"
    | J.Bool b => Bool.toString b
    | J.Number s => s
    | J.String s => "\"" ^ String.toString s ^ "\""
    | J.Array vs => "[" ^ String.concatWith "," (map show vs) ^ "]"
    | J.Object ms =>
        "{" ^ String.concatWith "," (map (fn (n, v) => String.toString n ^ ":" ^ show v) ms) ^ "}"

  (* What a file is: its values, each with its line, and where it goes wrong. *)
  fun all f =
    let
      fun go acc =
        (if J.more f then
           let val n = J.line f
           in go (Int.toString n ^ " " ^ show (J.value f) :: acc)
           end
         else rev acc)
        handle J.Error {line, column, why} =>
          rev (String.concat [Int.toString line, ":", Int.toString column, " ", why] :: acc)
    in
      go []
    end

  (* `s` in pieces of `n` bytes. *)
  fun pieces (s, n) =
    let
      val i = ref 0
    in
      fn () =>
        let val k = Int.min (n, size s - !i)
        in String.substring (s, !i, k) before i := !i + k
        end
    end

  fun is (what, text, expected) =
    Expect.eq (String.concatWith "; ") (what, expected, fn () => all (J.fromString text))

  (* One line that is `v`. *)
  fun one (text, v) =
    Expect.eq show (String.toString text, v, fn () => J.value (J.fromString text))

  fun wrong (text, column, why) =
    is (String.toString text, text, ["1:" ^ Int.toString column ^ " " ^ why])

  fun values () =
    (one ("null", J.Null);
     one ("true", J.Bool true);
     one ("false", J.Bool false);
     one (" \t\r[ ] \t\r\n", J.Array []);
     one ("{ }", J.Object []);
     one ("[1,[2],{\"a\":3}]",
          J.Array [J.Number "1", J.Array [J.Number "2"], J.Object [("a", J.Number "3")]]);
     one ("{ \"b\" : 1 , \"a\" : [ true , null ] }",
          J.Object [("b", J.Number "1"), ("a", J.Array [J.Bool true, J.Null])]);
     app (fn s => one (s, J.Number s))
         ["0", "-0", "7", "120", "-12", "0.5", "1.250", "1e5", "1E+5", "1e-05", "-0.0e0",
          "123456789012345678901234567890"])

  fun strings () =
    (one ("\"\"", J.String "");
     one ("\"plain ~ \127\"", J.String "plain ~ \127");
     one ("\"\\\"\\\\\\/\\b\\f\\n\\r\\t\"", J.String "\"\\/\b\f\n\r\t");
     one ("\"a\\nb\\nc\"", J.String "a\nb\nc");
     (* U+0000, U+0041, U+00E9, U+20AC and U+1F600 *)
     one ("\"\\u0000\\u0041\\u00e9\\u20AC\\ud83d\\uDE00\"",
          J.String "\000A\195\169\226\130\172\240\159\152\128");
     one ("\"\195\169\226\130\172\240\159\152\128\"", J.String "\195\169\226\130\172\240\159\152\128");
     (* the ends of what surrogates leave *)
     one ("\"\\ud7ff\\ue000\\uffff\"", J.String "\237\159\191\238\128\128\239\191\191");
     one ("\"\\udbff\\udfff\"", J.String "\244\143\191\191"))

  fun faults () =
    (wrong ("nul", 4, "not a value of JSON");
     wrong ("nulL", 4, "not a value of JSON");
     wrong ("Null", 1, "not a value of JSON");
     wrong ("+1", 1, "not a value of JSON");
     wrong (".5", 1, "not a value of JSON");
     wrong ("01", 2, "more after the value");
     wrong ("1.", 3, "a digit is missing");
     wrong ("1.e5", 3, "a digit is missing");
     wrong ("1e", 3, "a digit is missing");
     wrong ("1e+", 4, "a digit is missing");
     wrong ("-", 2, "a digit is missing");
     wrong ("-a", 2, "a digit is missing");
     wrong ("1 2", 3, "more after the value");
     wrong ("[1,]", 4, "not a value of JSON");
     wrong ("[1 2]", 4, "a comma or a closing bracket is missing");
     wrong ("[1", 3, "a comma or a closing bracket is missing");
     wrong ("[", 2, "not a value of JSON");
     wrong ("[1}", 3, "a comma or a closing bracket is missing");
     wrong ("]", 1, "not a value of JSON");
     wrong ("{\"a\":1,}", 8, "a name is missing");
     wrong ("{a:1}", 2, "a name is missing");
     wrong ("{\"a\" 1}", 6, "a colon is missing");
     wrong ("{\"a\"}", 5, "a colon is missing");
     wrong ("{\"a\":}", 6, "not a value of JSON");
     wrong ("[{\"a\":1,\"b\":2,\"a\":1}]", 2, "an object with a name twice");
     wrong ("{\"a\":1,\"\\u0061\":2}", 1, "an object with a name twice");
     wrong ("/* */ 1", 1, "not a value of JSON");
     wrong ("'a'", 1, "not a value of JSON");
     wrong ("\"abc", 5, "a string without its end");
     wrong ("\"a\tb\"", 3, "a control character in a string");
     wrong ("\"a\000b\"", 3, "a control character in a string");
     wrong ("1\000", 2, "more after the value");
     wrong ("\"a\\x\"", 3, "an escape that JSON has not");
     wrong ("\"\\u12g4\"", 6, "a \\u without four hexadecimal digits");
     wrong ("\"\\u12", 6, "a \\u without four hexadecimal digits");
     wrong ("\239\187\1911", 1, "not a value of JSON"))

  (* Each of these would be a character to a reader that is less careful. *)
  fun characters () =
    let
      fun bytes s = wrong ("\"a" ^ s ^ "\"", 3, "bytes that are not UTF-8")
      fun alone s = wrong ("\"a" ^ s ^ "\"", 3, "a surrogate alone")
    in
      bytes "\128";
      bytes "\255";
      bytes "\195";                     (* a character cut short *)
      bytes "\226\130";
      bytes "\192\175";                 (* `/` in two bytes *)
      bytes "\224\128\175";             (* and in three *)
      bytes "\237\160\128";             (* a surrogate, U+D800 *)
      bytes "\237\160\189\237\184\128"; (* a pair of them, as CESU-8 has it *)
      bytes "\244\144\128\128";         (* U+110000 *)
      alone "\\ud83d";
      alone "\\ude00";
      alone "\\ud83dx";
      alone "\\ud83d\\n";
      alone "\\ud83d\\u0041";
      alone "\\ud83d\\ud83d";
      alone "\\ude00\\ud83d"
    end

  fun lines () =
    (is ("nothing", "", []);
     is ("blank lines alone", "\n \n\t\r\n", []);
     is ("no end at the last line", "1\n2", ["1 1", "2 2"]);
     is ("blank lines between", "1\n\n  \n2\n\n", ["1 1", "4 2"]);
     is ("lines that end in \\r\\n", "1\r\n[2]\r\n", ["1 1", "2 [2]"]);
     is ("an error in the third", "1\n2\n[3,x]\n4\n", ["1 1", "2 2", "3:4 not a value of JSON"]);
     (* a value is on one line *)
     is ("a value over two lines", "[1,\n2]\n", ["1:4 not a value of JSON"]);
     is ("a string over two lines", "\"a\nb\"\n", ["1:3 a control character in a string"]);
     Expect.raises ("a value after the last",
                    fn e => case e of J.Error {line = 2, column = 1, ...} => true | _ => false,
                    fn () => let val f = J.fromString "1\n" in ignore (J.value f); J.value f end))

  fun nested n = String.concat (List.tabulate (n, fn _ => "[")) ^ String.concat (List.tabulate (n, fn _ => "]"))

  fun depth () =
    (that ("512 deep", List.length (all (J.fromString (nested 512))) = 1);
     is ("513 deep", nested 513, ["1:513 values nested too deep"]);
     (* the depth is that of brackets around, not of all there were *)
     that ("many beside each other", List.length (all (J.fromString ("[" ^ String.concatWith "," (List.tabulate (1000, fn _ => "[]")) ^ "]"))) = 1))

  val file =
    String.concat
      ["{\"a\":1,\"b\":[\"x\\u00e9\\ud83d\\ude00\",\"\226\130\172\"]}\n", "\n", "  -12.50e+3 \n",
       "[true,false,null,{\"k\":{}}]\r\n", "\"", String.implode (List.tabulate (300, fn i => Char.chr (97 + i mod 26))), "\"\n",
       "[1,2,3]"]

  (* However the file is cut, it is the same file, and so are its faults. *)
  fun cuts () =
    let
      fun same (what, text) =
        let val whole = all (J.fromString text)
        in
          app (fn n => Expect.eq (String.concatWith "; ")
                         (what ^ " in pieces of " ^ Int.toString n, whole,
                          fn () => all (J.fromChunks (pieces (text, n)))))
              [1, 2, 3, 5, 7, 16, 64, 1000]
        end
    in
      same ("a file", file);
      same ("a file with its end", file ^ "\n");
      same ("a file with a fault", "[1,2]\n{\"a\":[1,2,3,\"\\ud83d\"]}\n3\n");
      same ("a file that was cut", String.substring (file, 0, 200));
      same ("a fault in the last line", "1\n[1,2")
    end

  (* A program that takes the lines `[N]` itself and leaves the others. Where a
     line is cut by the end of what was read, it has to leave that too. *)
  fun own () =
    let
      fun digits (s, i) = if Char.isDigit (String.sub (s, i)) then digits (s, i + 1) else i

      (* How many it took itself, and all there was. *)
      fun read f =
        let
          fun quick () =
            let
              val s = J.text f
              val i = J.start f
              val j = if String.sub (s, i) = #"[" then digits (s, i + 1) else i
            in
              if j > i + 1 andalso String.sub (s, j) = #"]" andalso String.sub (s, j + 1) = #"\n"
              then SOME (String.substring (s, i, j + 1 - i)) before J.next (f, j + 2)
              else NONE
            end
          fun go (taken, acc) =
            let val n = J.line f
            in
              case quick () of
                SOME l => go (taken + 1, Int.toString n ^ " " ^ l :: acc)
              | NONE =>
                  if J.more f then
                    let val n = J.line f
                    in go (taken, Int.toString n ^ " " ^ show (J.value f) :: acc)
                    end
                  else (taken, rev acc)
            end
        in
          go (0, [])
        end

      val text = "[1]\n[22]\n{\"a\":2}\n[333]\n[ 4]\n\n[5]\n[6]"
      val expected = ["1 [1]", "2 [22]", "3 {a:2}", "4 [333]", "5 [4]", "7 [5]", "8 [6]"]
    in
      (* not the one after a blank line, nor the last, which has no end *)
      that ("three lines are taken", #1 (read (J.fromString text)) = 3);
      app (fn n => Expect.eq (String.concatWith "; ")
                     ("in pieces of " ^ Int.toString n, expected,
                      fn () => #2 (read (J.fromChunks (pieces (text, n))))))
          [1, 2, 3, 4, 5, 6, 7, 8, 9, 100]
    end

  (* ---- Beside Json ---- *)

  fun same (a, b) =
    case (a, b) of
      (J.Null, Json.Null) => true
    | (J.Bool a, Json.Bool b) => a = b
    | (J.Number a, Json.Number b) => a = b
    | (J.String a, Json.String b) => a = b
    | (J.Array a, Json.Array b) => ListPair.allEq same (a, b)
    | (J.Object a, Json.Object b) => ListPair.allEq (fn ((m, a), (n, b)) => m = n andalso same (a, b)) (a, b)
    | _ => false

  (* `Json` keeps a name that is there twice, unless it is told not to. *)
  val strict = JsonConfig.withDuplicateKeys JsonConfig.RejectDuplicate JsonConfig.default

  (* What both make of one line: that they agree. *)
  fun agree text =
    let
      val ours = SOME (J.value (J.fromString text)) handle J.Error _ => NONE
      val theirs = SOME (Json.parseWith strict text) handle JsonPos.JsonError _ => NONE
    in
      case (ours, theirs) of
        (SOME a, SOME b) => same (a, b)
      | (NONE, NONE) => true
      | _ => false
    end

  (* Texts with a character changed, taken out or put in, most of which are no
     JSON any more. There is no end of a line among them, which `Json` takes
     for a blank and a file of lines does not. *)
  fun damage () =
    let
      val texts =
        ["{\"a\":[1,-20.5e+3,true],\"b\\u00e9\":\"\226\130\172\\ud83d\\ude00\\n\"}",
         "[null,false,{\"x\":{\"y\":[]}},0.25,\"\\\\\\\"\"]",
         "{\"name\":\"\240\159\152\128\",\"n\":1E-2,\"m\":0}"]
      val marks = "\"\\{}[]:,0123456789eE+-.utrfn \128\191\195\237\240\255\000\t"

      fun changed (text, g) =
        let
          val (i, g) = Random.int (0, size text - 1) g
          val (k, g) = Random.int (0, size marks - 1) g
          val (how, g) = Random.int (0, 2) g
          val c = String.str (String.sub (marks, k))
          val (before', at, rest) =
            (String.substring (text, 0, i), String.substring (text, i, 1), String.extract (text, i + 1, NONE))
        in
          (case how of 0 => before' ^ c ^ rest | 1 => before' ^ rest | _ => before' ^ c ^ at ^ rest, g)
        end

      fun go (0, _, bad) = bad
        | go (n, g, bad) =
            let
              val (t, g) = Random.int (0, List.length texts - 1) g
              val (text, g) = changed (List.nth (texts, t), g)
              val (twice, g) = Random.int (0, 2) g
              val (text, g) = if twice = 0 then changed (text, g) else (text, g)
            in
              go (n - 1, g, if agree text then bad else String.toString text :: bad)
            end
    in
      app (fn t => that ("both read " ^ String.toString t, agree t)) texts;
      Expect.eq (String.concatWith "\n") ("texts of which they judge otherwise", [],
                                          fn () => go (3000, Random.fromSeed 0w20261226, []))
    end

  val suite =
    Test.describe "json/lines"
      [Test.it "values" values,
       Test.it "strings" strings,
       Test.it "faults" faults,
       Test.it "characters" characters,
       Test.it "lines" lines,
       Test.it "depth" depth,
       Test.it "cuts" cuts,
       Test.it "own" own,
       Test.it "damage" damage]
end

structure JsonLinesMain = Main (struct val name = "json/lines" val tests = JsonLinesTest.suite end)
val () = JsonLinesMain.main ()
