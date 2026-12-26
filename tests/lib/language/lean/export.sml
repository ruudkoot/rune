(* libraries: test/unit random collections language/cic language/lean *)
(* The reader of exports (lib/language/lean, LEAN_EXPORT): what it makes of
   each kind of line, what it says of each fault and on which line, that the
   lines it reads fast mean what they mean read slowly, that a reader of the
   file may use the store too, and that no damage does more than end the
   reading with a verdict. *)
structure LeanExportTest =
struct
  structure E = LeanExport
  structure D = LeanDecl
  structure Text = TermTextFn (TermStore)

  val that = Expect.that

  fun lines ls = String.concat (map (fn l => l ^ "\n") ls)

  (* ---- What was read, as text ---- *)

  fun nameText ({names, ...} : E.tables, n) = Names.toString (names, n)

  fun showNames t ns = "[" ^ String.concatWith " " (map (fn n => nameText (t, n)) ns) ^ "]"

  fun flag (name, b) = if b then " " ^ name else ""

  fun showConstant t ({name, params, ty} : D.constant) =
    String.concat [nameText (t, name), showNames t params, " : #", Int.toString (TermStore.number ty)]

  fun showDecl t d =
    let
      val constant = showConstant t
      val names = showNames t
      val int = Int.toString
      fun term v = "#" ^ int (TermStore.number v)
      fun inductive ({constant = c, parameters, indices, all, constructors, nested, recursive, unsafe, flags}
                     : D.inductive) =
        String.concat
          ["type ", constant c, " ", int parameters, " ", int indices, " ", names all, " ",
           names constructors, " ", int nested, flag ("recursive", recursive), flag ("unsafe", unsafe),
           case flags of
             D.Reflexive b => " old" ^ flag ("reflexive", b)
           | D.Features {impredicative, k, projections, eta, largeElim} =>
               " new" ^ flag ("impredicative", impredicative) ^ flag ("k", k)
               ^ flag ("projections", projections) ^ flag ("eta", eta) ^ flag ("large", largeElim)]
      fun constructor ({constant = c, induct, index, parameters, fields, unsafe} : D.constructor) =
        String.concat
          ["ctor ", constant c, " of ", nameText (t, induct), " ", int index, " ", int parameters, " ",
           int fields, flag ("unsafe", unsafe)]
      fun rule ({constructor, fields, value} : D.rule) =
        String.concat ["(", nameText (t, constructor), " ", int fields, " ", term value, ")"]
      fun recursor ({constant = c, all, parameters, indices, motives, minors, rules, k, unsafe} : D.recursor) =
        String.concat
          ["rec ", constant c, " ", names all, " ",
           String.concatWith " " (map int [parameters, indices, motives, minors]), " ",
           String.concat (map rule rules), flag ("k", k), flag ("unsafe", unsafe)]
    in
      case d of
        D.Axiom {constant = c, unsafe} => "axiom " ^ constant c ^ flag ("unsafe", unsafe)
      | D.Definition {constant = c, value, hint, safety, all} =>
          String.concat
            ["def ", constant c, " := ", term value, " ",
             case hint of
               D.Irreducible => "irreducible"
             | D.Abbreviation => "abbreviation"
             | D.Height h => "height 0x" ^ Word32.toString h,
             case safety of D.Safe => " safe " | D.Unsafe => " unsafe " | D.Partial => " partial ",
             names all]
      | D.Theorem {constant = c, value, all} => String.concat ["thm ", constant c, " := ", term value, " ", names all]
      | D.Opaque {constant = c, value, unsafe, all} =>
          String.concat ["opaque ", constant c, " := ", term value, flag ("unsafe", unsafe), " ", names all]
      | D.Quotient {constant = c, quotient} =>
          String.concat
            ["quot ", constant c, " ",
             case quotient of D.QuotType => "type" | D.QuotMk => "mk" | D.QuotLift => "lift" | D.QuotInd => "ind"]
      | D.Inductive {types, constructors, recursors} =>
          String.concatWith "; "
            (map inductive types @ map constructor constructors @ map recursor recursors)
    end

  (* All that the tables hold. *)
  fun showTables (t as {terms, names, levels} : E.tables) =
    let
      fun level i =
        let val n = Int.toString o LeanLevel.number
        in
          case LeanLevel.view (levels, LeanLevel.nth (levels, i)) of
            LeanLevel.Zero => "zero"
          | LeanLevel.Succ l => "succ " ^ n l
          | LeanLevel.Max (a, b) => "max " ^ n a ^ " " ^ n b
          | LeanLevel.IMax (a, b) => "imax " ^ n a ^ " " ^ n b
          | LeanLevel.Param x => "param " ^ nameText (t, x)
        end
    in
      List.tabulate (Names.size names, fn i => nameText (t, Names.nth (names, i)))
      @ List.tabulate (LeanLevel.size levels, level)
      @ List.tabulate (TermStore.size terms, fn i => Text.node (terms, TermStore.nth (terms, i)))
    end

  fun ofString s =
    let val rest = ref s
    in fn () => !rest before rest := ""
    end

  (* `s` in pieces of `n` bytes. *)
  fun pieces (s, n) =
    let val i = ref 0
    in
      fn () =>
        let val k = Int.min (n, size s - !i)
        in String.substring (s, !i, k) before i := !i + k
        end
    end

  (* The declarations of a file, and what it ends with. *)
  fun readAll (t, chunks) =
    let
      val e = E.read (t, chunks)
      fun go acc = case E.next e of SOME d => go (showDecl t d :: acc) | NONE => rev acc
    in
      go []
    end

  (* The whole of what a file is, or the verdict on it. *)
  fun outcome chunks =
    let val t = E.tables ()
    in
      let val ds = readAll (t, chunks) in ds @ showTables t end
      handle Verdict.Stop (v, why) => [Verdict.toString v ^ ": " ^ why]
    end

  val show = String.concatWith "\n"

  (* ---- A file with everything ---- *)

  val meta =
    "{\"meta\":{\"exporter\":{\"name\":\"lean4export\",\"version\":\"3.2.0\"},\"format\":{\"version\":\"3.2.0\"},\"lean\":{\"githash\":\"abc\",\"version\":\"4.38.0-rc1\"}}}"
  val oldMeta =
    "{\"meta\":{\"exporter\":{\"name\":\"lean4export\",\"version\":\"3.1.0\"},\"format\":{\"version\":\"3.1.0\"},\"lean\":{\"githash\":\"abc\",\"version\":\"4.29.0\"}}}"

  (* Names 1 to 6, levels 1 to 4 and expressions 0 to 12. *)
  val parts =
    ["{\"in\":1,\"str\":{\"pre\":0,\"str\":\"N\"}}",
     "{\"in\":2,\"str\":{\"pre\":1,\"str\":\"zero\"}}",
     "{\"in\":3,\"num\":{\"i\":7,\"pre\":1}}",
     "{\"in\":4,\"str\":{\"pre\":0,\"str\":\"u\"}}",
     "{\"in\":5,\"str\":{\"pre\":0,\"str\":\"x\"}}",
     "{\"in\":6,\"str\":{\"pre\":3,\"str\":\"a \\\"b\\\" \206\177\"}}",
     "{\"il\":1,\"succ\":0}",
     "{\"il\":2,\"param\":4}",
     "{\"il\":3,\"max\":[1,2]}",
     "{\"il\":4,\"imax\":[2,1]}",
     "{\"ie\":0,\"sort\":1}",
     "{\"const\":{\"name\":1,\"us\":[]},\"ie\":1}",
     "{\"const\":{\"name\":2,\"us\":[0,3]},\"ie\":2}",
     "{\"bvar\":0,\"ie\":3}",
     "{\"ie\":4,\"lam\":{\"binderInfo\":\"default\",\"body\":3,\"name\":5,\"type\":1}}",
     "{\"forallE\":{\"binderInfo\":\"implicit\",\"body\":0,\"name\":0,\"type\":1},\"ie\":5}",
     "{\"app\":{\"arg\":2,\"fn\":4},\"ie\":6}",
     "{\"ie\":7,\"letE\":{\"body\":3,\"name\":5,\"nondep\":false,\"type\":1,\"value\":2}}",
     "{\"ie\":8,\"proj\":{\"idx\":1,\"struct\":3,\"typeName\":1}}",
     "{\"ie\":9,\"natVal\":\"12345678901234567890\"}",
     "{\"ie\":10,\"strVal\":\"a\\n\\u0000\195\169\"}",
     "{\"byteArrayVal\":\"00ff7e\",\"ie\":11}",
     "{\"ie\":12,\"mdata\":{\"data\":{\"k\":[1]},\"expr\":6}}"]

  val declarations =
    ["{\"axiom\":{\"isUnsafe\":false,\"levelParams\":[4],\"name\":5,\"type\":0}}",
     "{\"def\":{\"all\":[1,2],\"hints\":{\"regular\":4294967295},\"levelParams\":[],\"name\":2,\"safety\":\"safe\",\"type\":1,\"value\":6}}",
     "{\"def\":{\"all\":[],\"hints\":\"abbrev\",\"levelParams\":[4,5],\"name\":3,\"safety\":\"partial\",\"type\":1,\"value\":6}}",
     "{\"def\":{\"all\":[3],\"hints\":\"opaque\",\"levelParams\":[],\"name\":3,\"safety\":\"unsafe\",\"type\":1,\"value\":6}}",
     "{\"thm\":{\"all\":[3],\"levelParams\":[],\"name\":3,\"type\":1,\"value\":12}}",
     "{\"thm\":{\"all\":[3,2],\"levelParams\":[5,4],\"name\":2,\"type\":0,\"value\":7}}",
     "{\"opaque\":{\"all\":[3],\"isUnsafe\":true,\"levelParams\":[],\"name\":3,\"type\":1,\"value\":6}}",
     "{\"quot\":{\"kind\":\"type\",\"levelParams\":[4],\"name\":1,\"type\":0}}",
     "{\"quot\":{\"kind\":\"ctor\",\"levelParams\":[],\"name\":1,\"type\":0}}",
     "{\"quot\":{\"kind\":\"lift\",\"levelParams\":[],\"name\":1,\"type\":0}}",
     "{\"quot\":{\"kind\":\"ind\",\"levelParams\":[],\"name\":1,\"type\":0}}"]

  fun block flags =
    String.concat
      ["{\"inductive\":{\"ctors\":[{\"cidx\":0,\"induct\":1,\"isUnsafe\":false,\"levelParams\":[4],\"name\":2,\"numFields\":3,\"numParams\":2,\"type\":1}],",
       "\"recs\":[{\"all\":[1],\"isUnsafe\":false,\"k\":true,\"levelParams\":[5,4],\"name\":3,\"numIndices\":4,\"numMinors\":5,\"numMotives\":6,\"numParams\":2,\"rules\":[{\"ctor\":2,\"nfields\":3,\"rhs\":4}],\"type\":5}],",
       "\"types\":[{\"all\":[1],\"ctors\":[2],", flags,
       "\"isRec\":true,\"isUnsafe\":false,\"levelParams\":[4],\"name\":1,\"numIndices\":4,\"numNested\":0,\"numParams\":2,\"type\":0}]}}"]

  val newBlock =
    block "\"hasEta\":true,\"hasLargeElim\":false,\"hasProjections\":true,\"isImpredicative\":false,\"isK\":true,"
  val oldBlock = block "\"isReflexive\":true,"

  val whole = meta :: parts @ declarations @ [newBlock]

  (* Worked out by hand from the lines above. The numbers of names, levels and
     terms are the file's own here, since the tables were empty. *)
  val tables =
    ["[anonymous]", "N", "N.zero", "N.7", "u", "x", "N.7.\194\171a \"b\" \206\177\194\187",
     "zero", "succ 0", "param u", "max 1 2", "imax 2 1",
     "sort 1", "const 1 0", "const 2 1", "var 0", "lam 0 #1 #3", "pi 0 #1 #0", "app #4 #2",
     "let 0 #1 #2 #3", "proj 1 1 #3", "nat 12345678901234567890", "str \"a\\n\\^@\\195\\169\"",
     "bytes \"\\^@\\255~\"", "app #4 #2"]

  val declared =
    ["axiom x[u] : #0",
     "def N.zero[] : #1 := #6 height 0xFFFFFFFF safe [N N.zero]",
     "def N.7[u x] : #1 := #6 abbreviation partial []",
     "def N.7[] : #1 := #6 irreducible unsafe [N.7]",
     "thm N.7[] : #1 := #12 [N.7]",
     "thm N.zero[x u] : #0 := #7 [N.7 N.zero]",
     "opaque N.7[] : #1 := #6 unsafe [N.7]",
     "quot N[u] : #0 type",
     "quot N[] : #0 mk",
     "quot N[] : #0 lift",
     "quot N[] : #0 ind"]

  fun blockText flags =
    "type N[u] : #0 2 4 [N] [N.zero] 0 recursive " ^ flags
    ^ "; ctor N.zero[u] : #1 of N 0 2 3; rec N.7[x u] : #5 [N] 2 4 6 5 (N.zero 3 #4) k"

  fun everything () =
    let
      fun is (what, file, expected) = Expect.eq show (what, expected, fn () => outcome (ofString file))
    in
      is ("format 3.2.0", lines whole, declared @ [blockText "new k projections eta"] @ tables);
      is ("format 3.1.0", lines (oldMeta :: parts @ [oldBlock]), blockText "old reflexive" :: tables);
      is ("no line but the first", meta, ["[anonymous]", "zero"]);
      is ("no end at the last line", String.concatWith "\n" whole,
          declared @ [blockText "new k projections eta"] @ tables);
      is ("lines without anything", "\n" ^ String.concatWith "\n \r\n\n" whole,
          declared @ [blockText "new k projections eta"] @ tables);
      let
        val e = E.read (E.tables (), ofString (lines whole))
        val () = Expect.that ("what the first line says",
                              E.origin e = {exporter = "lean4export", exporterVersion = "3.2.0", lean = "4.38.0-rc1",
                                            githash = "abc", format = "3.2.0"})
        val () = that ("counts at first", E.counts e = {names = 1, levels = 1, terms = 0})
        val first = E.next e
        fun rest n =
          case E.next e of
            SOME _ => (Expect.eq Int.toString ("a line", n, fn () => E.line e); rest (n + 1))
          | NONE => that ("all of them", n = 1 + length whole)
      in
        that ("a declaration", isSome first);
        that ("its line", E.line e = 1 + length parts + 1);
        that ("counts then", E.counts e = {names = 7, levels = 5, terms = 13});
        rest (1 + length parts + 2)
      end
    end

  (* ---- Faults ---- *)

  (* What a file is with the line `l` after `parts`, on line 25. *)
  fun after l = outcome (ofString (lines (meta :: parts @ [l])))

  fun wrong (verdict, l, why) =
    Expect.eq show (l, [Verdict.toString verdict ^ ": line 25" ^ why], fn () => after l)

  fun rejected (l, why) = wrong (Verdict.Rejected, l, ": " ^ why)
  fun declined (l, what) = wrong (Verdict.Declined, l, ": " ^ what)

  fun indices () =
    (rejected ("{\"ie\":12,\"sort\":0}", "expression 12 is given where 13 is due");
     rejected ("{\"ie\":14,\"sort\":0}", "expression 14 is given where 13 is due");
     rejected ("{\"ie\":4,\"natVal\":\"1\"}", "expression 4 is given where 13 is due");
     rejected ("{\"app\":{\"arg\":2,\"fn\":4},\"ie\":12}", "expression 12 is given where 13 is due");
     rejected ("{\"ie\":130,\"lam\":{\"binderInfo\":\"default\",\"body\":3,\"name\":5,\"type\":1}}",
               "expression 130 is given where 13 is due");
     rejected ("{\"in\":6,\"str\":{\"pre\":0,\"str\":\"y\"}}", "name 6 is given where 7 is due");
     rejected ("{\"in\":8,\"num\":{\"i\":0,\"pre\":0}}", "name 8 is given where 7 is due");
     rejected ("{\"in\":0,\"num\":{\"i\":0,\"pre\":0}}", "name 0 is given where 7 is due");
     rejected ("{\"il\":4,\"succ\":0}", "level 4 is given where 5 is due");
     rejected ("{\"il\":6,\"succ\":0}", "level 6 is given where 5 is due");
     (* what is not there yet, the line's own number among it *)
     rejected ("{\"app\":{\"arg\":13,\"fn\":4},\"ie\":13}", "there is no expression 13 before this line");
     rejected ("{\"app\":{\"arg\":4,\"fn\":99},\"ie\":13}", "there is no expression 99 before this line");
     rejected ("{\"ie\":13,\"lam\":{\"binderInfo\":\"default\",\"body\":13,\"name\":5,\"type\":1}}",
               "there is no expression 13 before this line");
     rejected ("{\"ie\":13,\"lam\":{\"binderInfo\":\"default\",\"body\":3,\"name\":7,\"type\":1}}",
               "there is no name 7 before this line");
     rejected ("{\"forallE\":{\"binderInfo\":\"default\",\"body\":3,\"name\":5,\"type\":20},\"ie\":13}",
               "there is no expression 20 before this line");
     rejected ("{\"in\":7,\"str\":{\"pre\":7,\"str\":\"y\"}}", "there is no name 7 before this line");
     rejected ("{\"in\":7,\"num\":{\"i\":1,\"pre\":12}}", "there is no name 12 before this line");
     rejected ("{\"il\":5,\"max\":[1,5]}", "there is no level 5 before this line");
     rejected ("{\"il\":5,\"param\":7}", "there is no name 7 before this line");
     rejected ("{\"const\":{\"name\":1,\"us\":[0,5]},\"ie\":13}", "there is no level 5 before this line");
     rejected ("{\"const\":{\"name\":8,\"us\":[]},\"ie\":13}", "there is no name 8 before this line");
     rejected ("{\"ie\":13,\"sort\":5}", "there is no level 5 before this line");
     rejected ("{\"axiom\":{\"isUnsafe\":false,\"levelParams\":[9],\"name\":5,\"type\":0}}",
               "there is no name 9 before this line");
     rejected ("{\"thm\":{\"all\":[3],\"levelParams\":[],\"name\":3,\"type\":1,\"value\":13}}",
               "there is no expression 13 before this line");
     (* 2^32 and 2^64 more than one that is there *)
     rejected ("{\"app\":{\"arg\":4294967298,\"fn\":4},\"ie\":13}", "there is no expression 4294967298 before this line");
     rejected ("{\"app\":{\"arg\":2,\"fn\":4},\"ie\":18446744073709551629}",
               "expression 18446744073709551629 is given where 13 is due");
     rejected ("{\"app\":{\"arg\":-1,\"fn\":4},\"ie\":13}", "the number of an expression is not a natural number");
     rejected ("{\"app\":{\"arg\":2.0,\"fn\":4},\"ie\":13}", "the number of an expression is not a natural number");
     rejected ("{\"app\":{\"arg\":\"2\",\"fn\":4},\"ie\":13}", "the number of an expression is not a natural number"))

  fun members () =
    (rejected ("{\"app\":{\"fn\":4},\"ie\":13}", "app has no arg");
     rejected ("{\"thm\":{\"all\":[3],\"levelParams\":[],\"name\":3,\"type\":1}}", "thm has no value");
     rejected ("{\"opaque\":{\"all\":[3],\"levelParams\":[],\"name\":3,\"type\":1,\"value\":6}}", "opaque has no isUnsafe");
     rejected (oldBlock, "a type has no isImpredicative");
     rejected ("{\"ie\":13,\"letE\":{\"body\":3,\"name\":5,\"type\":1,\"value\":2}}", "letE has no nondep");
     rejected ("{\"app\":[4,2],\"ie\":13}", "app is not an object");
     rejected ("{\"ie\":13,\"letE\":{\"body\":3,\"name\":5,\"nondep\":0,\"type\":1,\"value\":2}}",
               "nondep is neither true nor false");
     rejected ("{\"in\":7,\"str\":{\"pre\":0,\"str\":5}}", "str is not a string");
     rejected ("{\"il\":5,\"max\":[1]}", "max is not of two levels");
     rejected ("{\"il\":5,\"imax\":[1,2,3]}", "imax is not of two levels");
     rejected ("{\"il\":5,\"max\":1}", "max is not an array");
     rejected ("{\"ie\":13,\"natVal\":5}", "natVal is not a string");
     rejected ("{\"ie\":13,\"natVal\":\"\"}", "natVal is not a natural number");
     rejected ("{\"ie\":13,\"natVal\":\"-5\"}", "natVal is not a natural number");
     rejected ("{\"ie\":13,\"natVal\":\"0x5\"}", "natVal is not a natural number");
     rejected ("{\"byteArrayVal\":\"0\",\"ie\":13}", "byteArrayVal has half a byte");
     rejected ("{\"byteArrayVal\":\"0g\",\"ie\":13}", "byteArrayVal is not hexadecimal");
     rejected ("{\"ie\":13,\"mdata\":{\"data\":3,\"expr\":6}}", "data is not an object");
     rejected ("{\"def\":{\"all\":[],\"hints\":{\"regular\":4294967296},\"levelParams\":[],\"name\":2,\"safety\":\"safe\",\"type\":1,\"value\":6}}",
               "regular is not a number of 32 bits");
     rejected ("{\"inductive\":{\"ctors\":[],\"recs\":[],\"types\":[]}}", "an inductive block without a type");
     (* a member that the format does not have, in any place *)
     declined ("{\"app\":{\"arg\":2,\"fn\":4,\"x\":0},\"ie\":13}", "app has a member that is not known: x");
     declined ("{\"axiom\":{\"isUnsafe\":false,\"levelParams\":[4],\"name\":5,\"note\":\"\",\"type\":0}}",
               "axiom has a member that is not known: note");
     declined (block "\"hasEta\":true,\"hasLargeElim\":false,\"hasProjections\":true,\"isImpredicative\":false,\"isK\":true,\"isReflexive\":true,",
               "a type has a member that is not known: isReflexive"))

  fun kinds () =
    (declined ("{\"ie\":13,\"fvar\":3}", "an expression of a kind that is not known: fvar");
     declined ("{\"il\":5,\"mvar\":3}", "a level of a kind that is not known: mvar");
     declined ("{\"in\":7,\"sym\":3}", "a name of a kind that is not known: sym");
     declined ("{\"abbrev\":{}}", "a line of a kind that is not known: abbrev");
     declined ("{\"a\":1,\"b\":2}", "a line of a kind that is not known: a");
     (* kinds of the format in the place of others *)
     rejected ("{\"ie\":13,\"succ\":0}", "an expression that is \"succ\"");
     rejected ("{\"in\":7,\"sort\":0}", "a name that is \"sort\"");
     rejected ("{\"il\":5,\"sort\":0}", "a level that is \"sort\"");
     rejected ("{\"bvar\":0}", "a line that is \"bvar\"");
     rejected ("{\"ie\":13,\"in\":7}", "an expression that is \"in\"");
     rejected ("{\"ie\":13}", "a line that is \"ie\"");
     rejected (meta, "a line that is \"meta\"");
     rejected ("{}", "an empty object");
     rejected ("[]", "not an object");
     rejected ("{\"bvar\":0,\"ie\":13,\"il\":5}", "a line that is \"bvar\"");
     (* words in the place of others *)
     declined ("{\"ie\":13,\"lam\":{\"binderInfo\":\"strict\",\"body\":3,\"name\":5,\"type\":1}}",
               "binderInfo is a word that is not known: strict");
     declined ("{\"quot\":{\"kind\":\"sound\",\"levelParams\":[],\"name\":1,\"type\":0}}", "kind is a word that is not known: sound");
     declined ("{\"def\":{\"all\":[],\"hints\":\"never\",\"levelParams\":[],\"name\":2,\"safety\":\"safe\",\"type\":1,\"value\":6}}",
               "hints is a word that is not known: never");
     declined ("{\"def\":{\"all\":[],\"hints\":\"abbrev\",\"levelParams\":[],\"name\":2,\"safety\":\"meta\",\"type\":1,\"value\":6}}",
               "safety is a word that is not known: meta"))

  fun texts () =
    let
      fun json (l, column, why) = wrong (Verdict.Rejected, l, ", column " ^ Int.toString column ^ ": " ^ why)
    in
      json ("{\"app\":{\"arg\":2,\"fn\":4},\"ie\":13", 32, "a comma or a closing bracket is missing");
      json ("{\"app\":{\"arg\":2,\"fn\":4},\"ie\":13}}", 33, "more after the value");
      json ("{\"app\":{\"arg\":02,\"fn\":4},\"ie\":13}", 16, "a comma or a closing bracket is missing");
      json ("{\"app\":{\"arg\":2,\"arg\":2,\"fn\":4},\"ie\":13}", 8, "an object with a name twice");
      json ("{\"app\":{\"arg\":2,\"fn\":4},\"ie\":13,\"ie\":13}", 1, "an object with a name twice");
      json ("{\"in\":7,\"str\":{\"pre\":0,\"str\":\"\\ud800\"}}", 31, "a surrogate alone");
      json ("{\"in\":7,\"str\":{\"pre\":0,\"str\":\"\237\160\128\"}}", 31, "bytes that are not UTF-8");
      json ("{\"in\":7,\"str\":{\"pre\":0,\"str\":\"\255\"}}", 31, "bytes that are not UTF-8");
      json ("{\"ie\":13,\"strVal\":\"\\udc00\"}", 20, "a surrogate alone");
      json ("lines", 1, "not a value of JSON")
    end

  (* A count is a number of 9 digits at most. A variable and a field are held
     to what the store takes, which is less: 2^29 of them (PACKED_STORE). *)
  fun bounds () =
    (wrong (Verdict.OutOfResources, "{\"bvar\":1000000000,\"ie\":13}", ": bvar is 10^9 or more");
     wrong (Verdict.OutOfResources, "{\"ie\":13,\"proj\":{\"idx\":18446744073709551617,\"struct\":3,\"typeName\":1}}",
            ": idx is 10^9 or more");
     wrong (Verdict.OutOfResources, "{\"bvar\":999999999,\"ie\":13}", ": the store of terms is full");
     wrong (Verdict.OutOfResources, "{\"bvar\":536870912,\"ie\":13}", ": the store of terms is full");
     wrong (Verdict.OutOfResources, "{\"ie\":13,\"proj\":{\"idx\":536870912,\"struct\":3,\"typeName\":1}}",
            ": the store of terms is full");
     Expect.eq show ("the largest variable", ["var 536870911"],
                     fn () => List.drop (after "{\"bvar\":536870911,\"ie\":13}", length tables)))

  fun firstLines () =
    let
      fun is (what, file, verdict) = Expect.eq show (what, [verdict], fn () => outcome (ofString file))
      fun format v = "{\"meta\":{\"exporter\":{\"name\":\"e\",\"version\":\"1\"},\"format\":{\"version\":\"" ^ v ^ "\"},\"lean\":{\"githash\":\"h\",\"version\":\"4\"}}}\n"
    in
      is ("an empty file", "", "rejected: the file is empty");
      is ("a file of blanks", " \n\n", "rejected: the file is empty");
      is ("a file cut in its first line", String.substring (meta, 0, 20),
          "rejected: line 1, column 21: not a value of JSON");
      is ("no first line", lines parts, "rejected: line 1: the first line has no meta");
      is ("a first line without a format",
          "{\"meta\":{\"exporter\":{\"name\":\"e\",\"version\":\"1\"},\"lean\":{\"githash\":\"h\",\"version\":\"4\"}}}\n",
          "rejected: line 1: meta has no format");
      is ("a newer format", format "3.3.0", "declined: line 1: the format is 3.3.0, and 3.1.0 and 3.2.0 are read");
      is ("an older format", format "2.0.0", "declined: line 1: the format is 2.0.0, and 3.1.0 and 3.2.0 are read")
    end

  (* ---- Fast and slow ---- *)

  (* A file of random names, levels and terms, as the exporter writes it, and a
     theorem after every hundred lines. *)
  fun drawFile n g =
    let
      val int = Int.toString
      fun quoted s = "\"" ^ s ^ "\""

      fun line ((names, levels, terms), g) =
        let
          val (k, g) = Random.int (0, 99) g
          val (a, g) = Random.int (0, terms - 1) g
          val (b, g) = Random.int (0, terms - 1) g
          val (x, g) = Random.int (0, names - 1) g
          val (l, g) = Random.int (0, levels - 1) g
          val (info, g) = Random.int (0, 3) g
          fun binder () =
            String.concat ["{\"binderInfo\":", quoted (List.nth (["default", "implicit", "strictImplicit", "instImplicit"], info)),
                           ",\"body\":", int a, ",\"name\":", int x, ",\"type\":", int b, "}"]
          fun term s = (s, (names, levels, terms + 1), g)
          fun name s = (s, (names + 1, levels, terms), g)
          val ie = "\"ie\":" ^ int terms
        in
          if k < 50 then term (String.concat ["{\"app\":{\"arg\":", int a, ",\"fn\":", int b, "},", ie, "}"])
          else if k < 60 then term (String.concat ["{", ie, ",\"lam\":", binder (), "}"])
          else if k < 70 then term (String.concat ["{\"forallE\":", binder (), ",", ie, "}"])
          else if k < 76 then
            term (String.concat ["{\"const\":{\"name\":", int x, ",\"us\":[",
                                 String.concatWith "," (List.tabulate (info, fn i => int (if i = 0 then l else 0))), "]},", ie, "}"])
          else if k < 80 then term (String.concat ["{\"bvar\":", int info, ",", ie, "}"])
          else if k < 88 then
            name (String.concat ["{\"in\":", int names, ",\"str\":{\"pre\":", int x, ",\"str\":",
                                 quoted (List.nth (["a", "Foo_1", "\206\177\226\130\129", "a\\\"b"], info)), "}}"])
          else if k < 94 then
            name (String.concat ["{\"in\":", int names, ",\"num\":{\"i\":", int a, ",\"pre\":", int x, "}}"])
          else if k < 97 then
            (String.concat ["{\"il\":", int levels, ",\"", List.nth (["max", "imax", "max", "imax"], info), "\":[", int l, ",0]}"],
             (names, levels + 1, terms), g)
          else
            (String.concat ["{\"thm\":{\"all\":[", int x, "],\"levelParams\":[],\"name\":", int x, ",\"type\":", int a, ",\"value\":", int b, "}}"],
             (names, levels, terms), g)
        end

      fun go (0, _, g, acc) = (meta :: "{\"ie\":0,\"sort\":0}" :: rev acc, g)
        | go (k, s, g, acc) = let val (l, s, g) = line (s, g) in go (k - 1, s, g, l :: acc) end
    in
      go (n, (1, 1, 1), g, [])
    end

  (* A blank after the first bracket, which is as good to JSON and which the
     exporter does not write: such a line is read slowly. *)
  fun slow l = if String.isPrefix "{" l then "{ " ^ String.extract (l, 1, NONE) else " " ^ l

  fun fastAndSlow () =
    app (fn seed =>
           let val (file, _) = drawFile 2000 (Random.fromSeed seed)
           in
             Expect.eq show ("a file, and the same with blanks", outcome (ofString (lines (map slow file))),
                             fn () => outcome (ofString (lines file)));
             that ("it is read to its end", case outcome (ofString (lines file)) of [_] => false | _ => true)
           end)
        [0w1, 0w2, 0w3]

  fun cuts () =
    let val file = lines whole
    in
      app (fn n => Expect.eq show ("in pieces of " ^ Int.toString n, outcome (ofString file),
                                   fn () => outcome (pieces (file, n))))
          [1, 2, 7, 13, 50, 100, 1000]
    end

  (* ---- A reader that uses the tables too ---- *)

  fun shared () =
    let
      val t as {terms, names, levels} = E.tables ()
      val n = Names.str (names, Names.anonymous, "x")      (* before the file's names *)
      val _ = LeanLevel.succ (levels, LeanLevel.param (levels, n))
      val _ = TermStore.sort (terms, 0)
      fun use () = ignore (TermStore.app (terms, TermStore.nth (terms, 0), TermStore.nth (terms, 0)))
      fun last () = Text.term 9 (terms, TermStore.nth (terms, TermStore.size terms - 1))
      fun file i =
        lines (meta :: parts
               @ [hd declarations,
                  "{\"app\":{\"arg\":2,\"fn\":4},\"ie\":13}",
                  hd declarations,
                  "{\"app\":{\"arg\":13,\"fn\":6},\"ie\":14}",
                  hd declarations,
                  "{ \"app\":{\"arg\":14,\"fn\":" ^ i ^ "},\"ie\":15}",
                  hd declarations])
      val beta = "(app (lam 0 (const " ^ "N 0) (var 0)) (const Z 1))"
      (* the names' numbers are the table's, not the file's *)
      fun named s =
        String.translate
          (fn #"N" => Int.toString (Names.number (Names.str (names, Names.anonymous, "N")))
            | #"Z" => Int.toString (Names.number (Names.str (names, Names.str (names, Names.anonymous, "N"), "zero")))
            | c => str c)
          s
      fun read (e, expected) =
        let
          val d = E.next e
        in
          that ("a declaration", isSome d);
          Expect.eq (fn s => s) ("the last term", named expected, last)
        end
      val e = E.read (t, ofString (file "13"))
    in
      read (e, beta);
      use ();
      read (e, beta);
      use (); use ();
      read (e, "(app " ^ beta ^ " " ^ beta ^ ")");
      (* let go of what was made for a while *)
      let val m = TermStore.mark terms in use (); use (); TermStore.release (terms, m) end;
      read (e, "(app " ^ beta ^ " (app " ^ beta ^ " " ^ beta ^ "))");
      that ("its end", not (isSome (E.next e)));
      that ("the file's terms are counted alone", #terms (E.counts e) = 16);
      (* another file into the same tables *)
      let val e = E.read (t, ofString (file "0"))
      in
        read (e, beta);
        read (e, beta)
      end
    end

  fun sharingStore () =
    Expect.raises ("a store that shares", fn Fail _ => true | _ => false,
                   fn () =>
                     let val t = {terms = TermStore.new {shared = true}, names = Names.new (), levels = LeanLevel.new ()}
                     in readAll (t, ofString (lines (meta :: "{\"bvar\":0,\"ie\":0}" :: ["{\"bvar\":0,\"ie\":1}"])))
                     end)

  (* ---- Damage ---- *)

  (* What a damaged file ends with: the verdict and the line, or its last
     term. An exception other than a verdict goes through and fails the test. *)
  fun verdictOf text =
    let val t = E.tables ()
    in
      (String.concatWith ";" (readAll (t, ofString text)) ^ show (showTables t))
      handle Verdict.Stop (v, why) =>
        let val line = case String.tokens (fn c => c = #":" orelse c = #",") why of l :: _ => l | [] => why
        in Verdict.toString v ^ " " ^ line
        end
    end

  fun damage () =
    let
      val marks = "\"\\{}[]:,0123456789-.eu \000\n\127\128\195\255"

      (* A byte changed, taken out or put in; or a line taken out, put twice or
         moved to the next one's place. *)
      fun changed (file, g) =
        let
          val (at, g) = Random.int (1, length file - 2) g
          val (how, g) = Random.int (0, 8) g
          val l = List.nth (file, at)
          val (i, g) = Random.int (0, size l - 1) g
          val (k, g) = Random.int (0, size marks - 1) g
          val c = str (String.sub (marks, k))
          fun put ls = List.take (file, at) @ ls @ List.drop (file, at + 1)
          val (a, b, z) = (String.substring (l, 0, i), String.substring (l, i, 1), String.extract (l, i + 1, NONE))
        in
          (case how of
             0 => put []
           | 1 => put [l, l]
           | 2 => List.take (file, at) @ [List.nth (file, at + 1), l] @ List.drop (file, at + 2)
           | 3 => put [a ^ z]
           | 4 => put [a ^ b ^ c ^ z]
           | _ => put [a ^ c ^ z],
           g)
        end

      fun go (0, _, _, bad) = bad
        | go (n, file, g, bad) =
            let
              val (d, g) = changed (file, g)
              (* a line that an end was put into is two lines, and the second
                 is not given a blank: both ways have to be the same file *)
              val d = String.fields (fn c => c = #"\n") (String.concatWith "\n" d)
              val fast = verdictOf (String.concatWith "\n" d)
              val slowly = verdictOf (String.concatWith "\n" (map slow d))
            in
              go (n - 1, file, g, if fast = slowly then bad else fast ^ " but slowly " ^ slowly :: bad)
            end

      val (random, g) = drawFile 60 (Random.fromSeed 0w7)
    in
      Expect.eq show ("a file with everything", [], fn () => go (1500, whole, Random.fromSeed 0w20261226, []));
      Expect.eq show ("a file of terms", [], fn () => go (1500, random, g, []))
    end

  (* ---- Which files are exports ---- *)

  fun recognise () =
    let fun is (what, answer, start) = that (what, E.recognise start = answer)
    in
      is ("the exporter's first line", true, "{\"meta\":{\"exporter\":{\"name\":\"lean4export\"");
      is ("blanks before it", true, "\n {");
      is ("an empty file", false, "");
      is ("blanks alone", false, "  \n");
      is ("an array", false, "[{}]");
      is ("a .vo", false, "Coq!\000\001\096\188")
    end

  val suite =
    Test.describe "language/lean/export"
      [Test.it "recognise" recognise,
       Test.it "everything" everything,
       Test.it "indices" indices,
       Test.it "members" members,
       Test.it "kinds" kinds,
       Test.it "texts" texts,
       Test.it "bounds" bounds,
       Test.it "first-lines" firstLines,
       Test.it "fast-and-slow" fastAndSlow,
       Test.it "cuts" cuts,
       Test.it "shared-tables" shared,
       Test.it "sharing-store" sharingStore,
       Test.it "damage" damage]
end

structure LeanExportMain = Main (struct val name = "language/lean/export" val tests = LeanExportTest.suite end)
val () = LeanExportMain.main ()
