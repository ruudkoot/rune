(* libraries: test/unit language/lisp collections binary unicode digest rational math/float random bdd *)
(* Unit and QuickCheck-style lattice law tests for Milestone M12:
   Baker/BDD SUBTYPEP, TYPEP, TYPE-OF, COERCE, UPGRADED-*, DEFTYPE, and
   CLOS/DEFSTRUCT/CONDITION class hierarchy integration in `ClSubtype`. *)
structure ClSubtypeTest =
struct
  structure V = ClVal
  structure E = ClEqual
  structure Sub = ClSubtype
  structure A = ClArray
  structure C = ClControl
  structure Clos = ClClosRt
  structure H = ClHashtab
  structure P = ClPathname
  structure Strm = ClStream

  val check = Expect.that

  fun sym s = V.internCl s
  fun kw s = V.internKw s
  fun lst xs = V.smlToList xs
  fun fix n = V.Fixnum n
  fun big n = V.Bignum (IntInf.fromInt n)
  fun bigInf z = V.Bignum z
  fun rat (n, d) = V.Rat (Rational.make (IntInf.fromInt n, IntInf.fromInt d))
  fun sf r = V.SFloat (V.realToSingle r)
  fun df r = V.DFloat r
  fun cpxFix (a, b) = V.makeComplex (V.Fix a, V.Fix b)
  fun cpxSf (a, b) = V.makeComplex (V.SingleFloat (V.realToSingle a), V.SingleFloat (V.realToSingle b))
  fun cpxDf (a, b) = V.makeComplex (V.DoubleFloat a, V.DoubleFloat b)
  fun ch c = V.Char (Char.ord c)

  fun ts (s : string) : V.cl_val = sym s
  fun tAnd xs = lst (sym "AND" :: xs)
  fun tOr xs = lst (sym "OR" :: xs)
  fun tNot x = lst [sym "NOT", x]
  fun tMem xs = lst (sym "MEMBER" :: xs)
  fun tEql x = lst [sym "EQL", x]
  fun tSat p = lst [sym "SATISFIES", sym p]
  fun tCons (a, b) = lst [sym "CONS", a, b]
  fun tArr (head, el, dims) = lst [sym head, el, dims]
  fun tCpx t = lst [sym "COMPLEX", t]
  fun tRng (head, lo, hi) = lst [sym head, lo, hi]

  fun assertSub (label, t1, t2, expSub, expCert) =
    let
      val (s, c) = Sub.subtypep (t1, t2)
    in
      check (label ^ " got (" ^ Bool.toString s ^ ", " ^ Bool.toString c ^ ")",
             s = expSub andalso c = expCert)
    end

  fun assertEquiv (label, t1, t2) =
    (assertSub (label ^ " (<)", t1, t2, true, true);
     assertSub (label ^ " (>)", t2, t1, true, true))

  fun testNumericIntervalsAndTower () : unit =
    let
      val fixLo = IntInf.~ (Option.valOf (IntInf.fromString "4611686018427387904"))
      val fixHi = Option.valOf (IntInf.fromString "4611686018427387903")
    in
      assertSub ("fixnum <= integer", ts "FIXNUM", ts "INTEGER", true, true);
      assertEquiv ("fixnum == (integer fixLo fixHi)",
        ts "FIXNUM", tRng ("INTEGER", bigInf fixLo, bigInf fixHi));
      assertSub ("bignum <= integer", ts "BIGNUM", ts "INTEGER", true, true);
      assertEquiv ("integer == (or fixnum bignum)",
        ts "INTEGER", tOr [ts "FIXNUM", ts "BIGNUM"]);
      assertEquiv ("(and bignum fixnum) == nil",
        tAnd [ts "BIGNUM", ts "FIXNUM"], ts "NIL");

      assertSub ("(integer 0 10) <= (integer 0 20)",
        tRng ("INTEGER", fix 0, fix 10), tRng ("INTEGER", fix 0, fix 20), true, true);
      assertEquiv ("(and integer (not (integer 0 10))) == (or (integer * -1) (integer 11 *))",
        tAnd [ts "INTEGER", tNot (tRng ("INTEGER", fix 0, fix 10))],
        tOr [tRng ("INTEGER", ts "*", fix ~1), tRng ("INTEGER", fix 11, ts "*")]);
      assertEquiv ("(or (integer * 0) (integer 1 *)) == integer",
        tOr [tRng ("INTEGER", ts "*", fix 0), tRng ("INTEGER", fix 1, ts "*")],
        ts "INTEGER");

      assertEquiv ("(integer (0) (1)) == nil",
        tRng ("INTEGER", lst [fix 0], lst [fix 1]), ts "NIL");
      assertEquiv ("(integer 5 3) == nil",
        tRng ("INTEGER", fix 5, fix 3), ts "NIL");
      assertSub ("(rational (0) (1)) </= integer",
        tRng ("RATIONAL", lst [fix 0], lst [fix 1]), ts "INTEGER", false, true);
      assertEquiv ("(and integer (rational (0) (1))) == nil",
        tAnd [ts "INTEGER", tRng ("RATIONAL", lst [fix 0], lst [fix 1])], ts "NIL");
      assertEquiv ("(and integer (rational 1/2 1/2)) == nil",
        tAnd [ts "INTEGER", tRng ("RATIONAL", rat (1, 2), rat (1, 2))], ts "NIL");
      assertEquiv ("(rational 1 2) split",
        tOr [tRng ("RATIONAL", fix 1, lst [fix 2]), tRng ("RATIONAL", fix 2, fix 2)],
        tRng ("RATIONAL", fix 1, fix 2));

      (* Mod, signed-byte, unsigned-byte, bit *)
      assertEquiv ("bit == (integer 0 1)", ts "BIT", tRng ("INTEGER", fix 0, fix 1));
      assertEquiv ("(mod 8) == (integer 0 7)",
        lst [sym "MOD", fix 8], tRng ("INTEGER", fix 0, fix 7));
      assertEquiv ("(unsigned-byte 8) == (integer 0 255)",
        lst [sym "UNSIGNED-BYTE", fix 8], tRng ("INTEGER", fix 0, fix 255));
      assertEquiv ("(signed-byte 8) == (integer -128 127)",
        lst [sym "SIGNED-BYTE", fix 8], tRng ("INTEGER", fix ~128, fix 127));
      assertEquiv ("unsigned-byte == (integer 0 *)",
        ts "UNSIGNED-BYTE", tRng ("INTEGER", fix 0, ts "*"));

      (* Float tower *)
      assertSub ("single-float </= double-float",
        ts "SINGLE-FLOAT", ts "DOUBLE-FLOAT", false, true);
      assertEquiv ("short-float == single-float", ts "SHORT-FLOAT", ts "SINGLE-FLOAT");
      assertEquiv ("double-float == long-float", ts "DOUBLE-FLOAT", ts "LONG-FLOAT");
      assertEquiv ("float == (or single-float double-float)",
        ts "FLOAT", tOr [ts "SINGLE-FLOAT", ts "DOUBLE-FLOAT"]);
      assertEquiv ("real == (or rational float)",
        ts "REAL", tOr [ts "RATIONAL", ts "FLOAT"]);
      assertEquiv ("(single-float (0.0) (0.0)) == nil",
        tRng ("SINGLE-FLOAT", lst [sf 0.0], lst [sf 0.0]), ts "NIL");
      assertSub ("(eql -0.0f0) <= (single-float 0.0 0.0)",
        tEql (sf ~0.0), tRng ("SINGLE-FLOAT", sf 0.0, sf 0.0), true, true);
      assertEquiv ("(and (single-float 0.0 0.0) (not (eql 0.0))) == (eql -0.0)",
        tAnd [tRng ("SINGLE-FLOAT", sf 0.0, sf 0.0), tNot (tEql (sf 0.0))],
        tEql (sf ~0.0));
      assertSub ("(single-float 0.0 1.0) <= (single-float 0.0 2.0)",
        tRng ("SINGLE-FLOAT", sf 0.0, sf 1.0),
        tRng ("SINGLE-FLOAT", sf 0.0, sf 2.0), true, true);

      (* Complex upgrading *)
      check ("upgradedComplexPartType(fixnum) == rational",
        E.equal (Sub.upgradedComplexPartType (ts "FIXNUM"), ts "RATIONAL"));
      check ("upgradedComplexPartType(short-float) == single-float",
        E.equal (Sub.upgradedComplexPartType (ts "SHORT-FLOAT"), ts "SINGLE-FLOAT"));
      check ("upgradedComplexPartType(long-float) == double-float",
        E.equal (Sub.upgradedComplexPartType (ts "LONG-FLOAT"), ts "DOUBLE-FLOAT"));
      assertEquiv ("(complex fixnum) == (complex rational)",
        tCpx (ts "FIXNUM"), tCpx (ts "RATIONAL"));
      assertSub ("(complex single-float) </= (complex double-float)",
        tCpx (ts "SINGLE-FLOAT"), tCpx (ts "DOUBLE-FLOAT"), false, true);
      assertEquiv ("complex == (or (complex rational) (complex single-float) (complex double-float))",
        ts "COMPLEX",
        tOr [tCpx (ts "RATIONAL"), tCpx (ts "SINGLE-FLOAT"), tCpx (ts "DOUBLE-FLOAT")]);
      assertEquiv ("number == (or real complex)",
        ts "NUMBER", tOr [ts "REAL", ts "COMPLEX"])
    end

  fun testMemberAndEql () : unit =
    (assertEquiv ("(member 1 2 3) == (integer 1 3)",
       tMem [fix 1, fix 2, fix 3], tRng ("INTEGER", fix 1, fix 3));
     assertEquiv ("(and (integer 1 3) (not (eql 2))) == (member 1 3)",
       tAnd [tRng ("INTEGER", fix 1, fix 3), tNot (tEql (fix 2))],
       tMem [fix 1, fix 3]);
     assertEquiv ("(member 0 1) == bit",
       tMem [fix 0, fix 1], ts "BIT");
     assertEquiv ("boolean == (member nil t)",
       ts "BOOLEAN", tMem [ts "NIL", ts "T"]);
     assertEquiv ("(eql nil) == null",
       tEql (ts "NIL"), ts "NULL");
     assertSub ("(member a 1) <= (or symbol fixnum)",
       tMem [kw "A", fix 1], tOr [ts "SYMBOL", ts "FIXNUM"], true, true);
     assertSub ("(member 1.0f0 2.0f0) <= (single-float 1.0 2.0)",
       tMem [sf 1.0, sf 2.0], tRng ("SINGLE-FLOAT", sf 1.0, sf 2.0), true, true);
     assertSub ("(eql #c(1 2)) <= (complex rational)",
       tEql (cpxFix (1, 2)), tCpx (ts "RATIONAL"), true, true);
     assertSub ("(eql 1.0d0) </= (eql 1.0f0)",
       tEql (df 1.0), tEql (sf 1.0), false, true);
     assertEquiv ("(and symbol (not null)) == (and symbol (not (eql nil)))",
       tAnd [ts "SYMBOL", tNot (ts "NULL")],
       tAnd [ts "SYMBOL", tNot (tEql (ts "NIL"))]))

  fun testCharSymConsArray () : unit =
    (assertSub ("standard-char <= base-char", ts "STANDARD-CHAR", ts "BASE-CHAR", true, true);
     assertSub ("base-char <= character", ts "BASE-CHAR", ts "CHARACTER", true, true);
     assertSub ("keyword <= symbol", ts "KEYWORD", ts "SYMBOL", true, true);
     assertEquiv ("(and null keyword) == nil", tAnd [ts "NULL", ts "KEYWORD"], ts "NIL");

     (* Cons *)
     assertSub ("(cons fixnum string) <= (cons integer array)",
       tCons (ts "FIXNUM", ts "STRING"), tCons (ts "INTEGER", ts "ARRAY"), true, true);
     assertEquiv ("(cons nil t) == nil", tCons (ts "NIL", ts "T"), ts "NIL");
     assertEquiv ("(cons t nil) == nil", tCons (ts "T", ts "NIL"), ts "NIL");
     assertEquiv ("(and (cons integer t) (cons t symbol)) == (cons integer symbol)",
       tAnd [tCons (ts "INTEGER", ts "T"), tCons (ts "T", ts "SYMBOL")],
       tCons (ts "INTEGER", ts "SYMBOL"));
     assertEquiv ("(and (cons integer symbol) (not (cons fixnum symbol))) == (cons bignum symbol)",
       tAnd [tCons (ts "INTEGER", ts "SYMBOL"), tNot (tCons (ts "FIXNUM", ts "SYMBOL"))],
       tCons (ts "BIGNUM", ts "SYMBOL"));
     assertEquiv ("list == (or null cons)", ts "LIST", tOr [ts "NULL", ts "CONS"]);

     (* Arrays & upgrading *)
     check ("upgradedArrayElementType(bit) == bit",
       E.equal (Sub.upgradedArrayElementType (ts "BIT"), ts "BIT"));
     check ("upgradedArrayElementType((integer 0 1)) == bit",
       E.equal (Sub.upgradedArrayElementType (tRng ("INTEGER", fix 0, fix 1)), ts "BIT"));
     check ("upgradedArrayElementType((unsigned-byte 8)) == (unsigned-byte 8)",
       E.equal (Sub.upgradedArrayElementType (lst [sym "UNSIGNED-BYTE", fix 8]),
                lst [sym "UNSIGNED-BYTE", fix 8]));
     check ("upgradedArrayElementType(base-char) == character",
       E.equal (Sub.upgradedArrayElementType (ts "BASE-CHAR"), ts "CHARACTER"));
     check ("upgradedArrayElementType(long-float) == double-float",
       E.equal (Sub.upgradedArrayElementType (ts "LONG-FLOAT"), ts "DOUBLE-FLOAT"));
     check ("upgradedArrayElementType(single-float) == t",
       E.equal (Sub.upgradedArrayElementType (ts "SINGLE-FLOAT"), ts "T"));

     assertSub ("simple-string <= string", ts "SIMPLE-STRING", ts "STRING", true, true);
     assertSub ("(simple-array character (3)) <= simple-string",
       tArr ("SIMPLE-ARRAY", ts "CHARACTER", lst [fix 3]), ts "SIMPLE-STRING", true, true);
     assertEquiv ("bit-vector == (array bit (*))",
       ts "BIT-VECTOR", tArr ("ARRAY", ts "BIT", lst [ts "*"]));
     assertEquiv ("simple-vector == (simple-array t (*))",
       ts "SIMPLE-VECTOR", tArr ("SIMPLE-ARRAY", ts "T", lst [ts "*"]));
     assertSub ("(vector bit 5) <= bit-vector",
       lst [sym "VECTOR", ts "BIT", fix 5], ts "BIT-VECTOR", true, true);
     assertSub ("(and (array t 2) (not (array t (2 *)))) <= (array t (* *))",
       tAnd [tArr ("ARRAY", ts "T", fix 2),
             tNot (tArr ("ARRAY", ts "T", lst [fix 2, ts "*"]))],
       tArr ("ARRAY", ts "T", lst [ts "*", ts "*"]), true, true);
     assertEquiv ("(and sequence (not list)) == vector",
       tAnd [ts "SEQUENCE", tNot (ts "LIST")], ts "VECTOR"))

  fun testSatisfiesAndFunctions () : unit =
    (assertSub ("(satisfies oddp) vs integer => (false, false)",
       tSat "ODDP", ts "INTEGER", false, false);
     assertSub ("(and (satisfies oddp) nil) <= nil => (true, true)",
       tAnd [tSat "ODDP", ts "NIL"], ts "NIL", true, true);
     assertSub ("nil <= (satisfies oddp) => (true, true)",
       ts "NIL", tSat "ODDP", true, true);
     assertSub ("t <= (or (satisfies oddp) (not (satisfies oddp))) => (true, true)",
       ts "T", tOr [tSat "ODDP", tNot (tSat "ODDP")], true, true);
     assertSub ("(satisfies oddp) <= (satisfies oddp) => (true, true)",
       tSat "ODDP", tSat "ODDP", true, true);
     assertSub ("(and (satisfies oddp) fixnum) <= integer => (true, true)",
       tAnd [tSat "ODDP", ts "FIXNUM"], ts "INTEGER", true, true);
     assertSub ("(and (satisfies a) (satisfies b)) <= (satisfies a) => (true, true)",
       tAnd [tSat "A", tSat "B"], tSat "A", true, true);
     assertSub ("compiled-function <= function => (true, true)",
       ts "COMPILED-FUNCTION", ts "FUNCTION", true, true);
     assertSub ("(function (fixnum) integer) <= function => (true, true)",
       lst [sym "FUNCTION", lst [ts "FIXNUM"], ts "INTEGER"], ts "FUNCTION", true, true);
     assertSub ("(values fixnum t) <= (values integer t) => (true, true)",
       lst [sym "VALUES", ts "FIXNUM", ts "T"],
       lst [sym "VALUES", ts "INTEGER", ts "T"], true, true);
     assertSub ("(values fixnum) <= (values integer &optional t) => (true, true)",
       lst [sym "VALUES", ts "FIXNUM"],
       lst [sym "VALUES", ts "INTEGER", sym "&OPTIONAL", ts "T"], true, true))

  fun testClassesConditionsAndDeftype () : unit =
    let
      val _ = Sub.clearRegisteredClasses ()
      val sA = sym "TEST-STRUCT-A"
      val sB = sym "TEST-STRUCT-B"
      val sC = sym "TEST-STRUCT-C"
      val cA = sym "TEST-CLOS-A"
      val cB = sym "TEST-CLOS-B"
      val kA = sym "TEST-COND-A"
      val dtSym = sym "POS-EVEN-INT"
      fun symRef (v : V.cl_val) : ClSym.sym = Option.valOf (V.resolveSym v)
    in
      (* Built-in condition hierarchy *)
      assertSub ("simple-error <= error", ts "SIMPLE-ERROR", ts "ERROR", true, true);
      assertSub ("error <= serious-condition", ts "ERROR", ts "SERIOUS-CONDITION", true, true);
      assertSub ("serious-condition <= condition", ts "SERIOUS-CONDITION", ts "CONDITION", true, true);
      assertSub ("error </= warning", ts "ERROR", ts "WARNING", false, true);
      assertSub ("(and error warning) vs nil => (false, false) (MI allowed)",
        tAnd [ts "ERROR", ts "WARNING"], ts "NIL", false, false);

      (* Registered defstruct single-inheritance *)
      Sub.registerClass {name = symRef sA, kind = Sub.ClassStructure, superclasses = [symRef (sym "STRUCTURE-OBJECT")]};
      Sub.registerClass {name = symRef sB, kind = Sub.ClassStructure, superclasses = [symRef sA]};
      Sub.registerClass {name = symRef sC, kind = Sub.ClassStructure, superclasses = [symRef sA]};
      assertSub ("structB <= structA", sB, sA, true, true);
      assertSub ("structB <= structure-object", sB, ts "STRUCTURE-OBJECT", true, true);
      assertEquiv ("sibling structs disjoint: (and structB structC) == nil",
        tAnd [sB, sC], ts "NIL");

      (* Registered CLOS classes *)
      Sub.registerClass {name = symRef cA, kind = Sub.ClassStandard, superclasses = [symRef (sym "STANDARD-OBJECT")]};
      Sub.registerClass {name = symRef cB, kind = Sub.ClassStandard, superclasses = [symRef cA]};
      assertSub ("closB <= closA", cB, cA, true, true);
      assertSub ("closB <= standard-object", cB, ts "STANDARD-OBJECT", true, true);
      assertEquiv ("struct vs clos disjoint", tAnd [sA, cA], ts "NIL");
      assertSub ("funcallable-standard-object <= function",
        ts "FUNCALLABLE-STANDARD-OBJECT", ts "FUNCTION", true, true);
      assertSub ("funcallable-standard-object <= standard-object",
        ts "FUNCALLABLE-STANDARD-OBJECT", ts "STANDARD-OBJECT", true, true);

      (* Registered condition *)
      Sub.registerClass {name = symRef kA, kind = Sub.ClassCondition, superclasses = [symRef (sym "ERROR")]};
      assertSub ("condA <= serious-condition", kA, ts "SERIOUS-CONDITION", true, true);
      Sub.clearRegisteredClasses ();

      (* DEFTYPE *)
      Sub.registerDeftype (symRef dtSym, fn args =>
        let
          val hi = case args of [x] => x | _ => ts "*"
        in
          tRng ("INTEGER", fix 0, hi)
        end);
      assertSub ("deftype pos-even-int(10) <= (integer 0 10)",
        lst [dtSym, fix 10], tRng ("INTEGER", fix 0, fix 10), true, true);
      check ("typep(5, (pos-even-int 10))", Sub.typep (fix 5, lst [dtSym, fix 10]));
      Sub.unregisterDeftype (symRef dtSym)
    end

  fun testTypepTypeOfAndCoerce () : unit =
    let
      val bv = V.Arr (A.makeBitVector [true, false, true])
      val u8 = V.Arr (A.makeArray {
        dims = [2], elemType = V.ElemU8, initialElement = SOME (fix 7),
        initialContents = NONE, fillPtr = NONE, adjustable = false,
        displacedTo = NONE, displacedOffset = 0
      })
      val dfv = V.Arr (A.makeArray {
        dims = [2], elemType = V.ElemDFloat, initialElement = SOME (df 1.5),
        initialContents = NONE, fillPtr = NONE, adjustable = false,
        displacedTo = NONE, displacedOffset = 0
      })
      val s = V.makeString "hi"
      val cond = C.makeSimpleCondition ("SIMPLE-ERROR", "boom", [])
      val ht = V.HashTab (H.makeHashTable {test = V.HtEql, size = 4, rehashSize = 2.0, rehashSizeVal = NONE, rehashThreshold = 0.75})
      val pn = V.Pathname (P.parseNamestring "/tmp/a.txt")
      val st = V.Stream (Strm.makeStringOutputStream ())
      val f = V.Fun (V.Fun1 (fn x => x))
      val pr = V.cons (fix 1, fix 2)

      val samples = [
        (fix 0, ts "BIT"),
        (fix 1, ts "BIT"),
        (fix 42, ts "FIXNUM"),
        (bigInf (Option.valOf (IntInf.fromString "1000000000000000000000")), ts "BIGNUM"),
        (rat (3, 4), ts "RATIO"),
        (sf 1.5, ts "SINGLE-FLOAT"),
        (df 2.5, ts "DOUBLE-FLOAT"),
        (cpxFix (1, 2), tCpx (ts "RATIONAL")),
        (cpxSf (1.0, 2.0), tCpx (ts "SINGLE-FLOAT")),
        (cpxDf (1.0, 2.0), tCpx (ts "DOUBLE-FLOAT")),
        (V.Nil, ts "NULL"),
        (V.tVal, ts "BOOLEAN"),
        (kw "FOO", ts "KEYWORD"),
        (sym "HELLO-WORLD", ts "SYMBOL"),
        (ch #"A", ts "STANDARD-CHAR"),
        (pr, ts "CONS"),
        (s, tArr ("SIMPLE-ARRAY", ts "CHARACTER", lst [fix 2])),
        (bv, tArr ("SIMPLE-ARRAY", ts "BIT", lst [fix 3])),
        (u8, tArr ("SIMPLE-ARRAY", lst [sym "UNSIGNED-BYTE", fix 8], lst [fix 2])),
        (dfv, tArr ("SIMPLE-ARRAY", ts "DOUBLE-FLOAT", lst [fix 2])),
        (cond, ts "SIMPLE-ERROR"),
        (ht, ts "HASH-TABLE"),
        (pn, ts "PATHNAME"),
        (st, ts "STRING-STREAM"),
        (f, ts "FUNCTION")
      ]
    in
      List.app (fn (v, expT) =>
        let
          val gotT = Sub.typeOf v
          val (isSub, cert) = Sub.subtypep (gotT, expT)
        in
          check ("typep(v, typeOf(v))", Sub.typep (v, gotT));
          check ("typeOf(v) <= expected", isSub andalso cert);
          check ("typep(v, expected)", Sub.typep (v, expT))
        end) samples;

      (* Coerce checks *)
      check ("coerce(3, single-float)", E.eql (Sub.coerce (fix 3, ts "SINGLE-FLOAT"), sf 3.0));
      check ("coerce(3, double-float)", E.eql (Sub.coerce (fix 3, ts "DOUBLE-FLOAT"), df 3.0));
      check ("coerce(3, float) is single-float", E.eql (Sub.coerce (fix 3, ts "FLOAT"), sf 3.0));
      check ("coerce(3, complex) = 3", E.eql (Sub.coerce (fix 3, ts "COMPLEX"), fix 3));
      check ("coerce(3, (complex single-float))",
        E.eql (Sub.coerce (fix 3, tCpx (ts "SINGLE-FLOAT")), cpxSf (3.0, 0.0)));
      check ("coerce(#\\a, character)", E.eql (Sub.coerce (ch #"a", ts "CHARACTER"), ch #"a"));
      check ("coerce(\"A\", character)", E.eql (Sub.coerce (V.makeString "A", ts "CHARACTER"), ch #"A"));
      check ("coerce(#(1 2), list)",
        E.equal (Sub.coerce (V.Arr (A.makeVector [fix 1, fix 2]), ts "LIST"), lst [fix 1, fix 2]));
      check ("coerce('(1 2), simple-vector)",
        Sub.typep (Sub.coerce (lst [fix 1, fix 2], ts "SIMPLE-VECTOR"), ts "SIMPLE-VECTOR"));
      check ("coerce('(1 0 1), bit-vector)",
        Sub.typep (Sub.coerce (lst [fix 1, fix 0, fix 1], ts "BIT-VECTOR"), ts "BIT-VECTOR"));
      check ("coerce('(#\\x #\\y), string)",
        E.equal (Sub.coerce (lst [ch #"x", ch #"y"], ts "STRING"), V.makeString "xy"))
    end

  fun testQuickCheckLatticeLaws () : unit =
    let
      val () = ClSupport.rt_init ()
      val () =
        (case V.resolveSym (sym "ODDP") of
           SOME s =>
             ClSym.setSymbolFunction (V.symRegistry, s,
               V.Fun (V.Fun1 (fn x =>
                 case V.valToIntInf x of
                   SOME z =>
                     if IntInf.mod (z, IntInf.fromInt 2) <> IntInf.fromInt 0 then V.tVal
                     else V.Nil
                 | NONE => V.Nil)))
         | NONE => ())
      val corpus = [
        V.Nil, V.tVal, kw "K", sym "SYM",
        fix ~5, fix 0, fix 1, fix 2, fix 10, fix 255,
        bigInf (Option.valOf (IntInf.fromString "90000000000000000000")),
        rat (1, 2), rat (~3, 4),
        sf ~0.0, sf 0.0, sf 1.5, df 2.5,
        cpxFix (1, 2), cpxSf (1.0, 0.0),
        ch #"a", ch #"0",
        V.cons (fix 0, fix 1), V.cons (V.Nil, V.tVal),
        V.makeString "ab", V.Arr (A.makeBitVector [true, false]),
        V.Arr (A.makeVector [fix 1, fix 2])
      ]

      val atoms = [
        ts "NIL", ts "T", ts "NULL", ts "SYMBOL", ts "KEYWORD", ts "BOOLEAN",
        ts "BIT", ts "FIXNUM", ts "BIGNUM", ts "INTEGER", ts "RATIO", ts "RATIONAL",
        ts "SINGLE-FLOAT", ts "DOUBLE-FLOAT", ts "FLOAT", ts "REAL",
        ts "COMPLEX", ts "NUMBER", ts "CHARACTER", ts "STANDARD-CHAR",
        ts "CONS", ts "LIST", ts "STRING", ts "SIMPLE-STRING",
        ts "BIT-VECTOR", ts "VECTOR", ts "SIMPLE-VECTOR", ts "ARRAY", ts "SEQUENCE",
        tRng ("INTEGER", fix 0, fix 10),
        tRng ("INTEGER", lst [fix 0], lst [fix 2]),
        tRng ("INTEGER", ts "*", fix 0),
        tRng ("RATIONAL", rat (0, 1), rat (1, 1)),
        tRng ("SINGLE-FLOAT", sf 0.0, sf 2.0),
        tCpx (ts "RATIONAL"), tCpx (ts "SINGLE-FLOAT"),
        tMem [fix 0, fix 1, fix 2, ts "NIL"],
        tEql (sf ~0.0),
        tCons (ts "INTEGER", ts "T"),
        tArr ("ARRAY", ts "BIT", lst [ts "*"]),
        tSat "ODDP"
      ]
      val nAtoms = List.length atoms

      fun genType (depth : int, g : Random.gen) : V.cl_val * Random.gen =
        if depth <= 0 then
          let val (idx, g1) = Random.int (0, nAtoms - 1) g in
            (List.nth (atoms, idx), g1)
          end
        else
          let val (tag, g1) = Random.int (0, 5) g in
            case tag of
              0 =>
                let val (idx, g2) = Random.int (0, nAtoms - 1) g1 in
                  (List.nth (atoms, idx), g2)
                end
            | 1 =>
                let val (a, g2) = genType (depth - 1, g1) in
                  (tNot a, g2)
                end
            | 2 =>
                let
                  val (a, g2) = genType (depth - 1, g1)
                  val (b, g3) = genType (depth - 1, g2)
                in
                  (tAnd [a, b], g3)
                end
            | 3 =>
                let
                  val (a, g2) = genType (depth - 1, g1)
                  val (b, g3) = genType (depth - 1, g2)
                in
                  (tOr [a, b], g3)
                end
            | 4 =>
                let
                  val (a, g2) = genType (depth - 1, g1)
                  val (b, g3) = genType (depth - 1, g2)
                in
                  (tCons (a, b), g3)
                end
            | _ =>
                let val (idx, g2) = Random.int (0, nAtoms - 1) g1 in
                  (List.nth (atoms, idx), g2)
                end
          end

      fun step (i : int, g : Random.gen) : unit =
        if i >= 120 then ()
        else
          let
            val (a, g1) = genType (2, g)
            val (b, g2) = genType (2, g1)
            val (c, g3) = genType (2, g2)
            val (sab, cab) = Sub.subtypep (a, b)
            val (sbc, cbc) = Sub.subtypep (b, c)
            val (sac, cac) = Sub.subtypep (a, c)
          in
            (* Reflexivity *)
            check ("QC refl", Sub.subtypep (a, a) = (true, true));
            (* Top / Bottom *)
            check ("QC bottom", Sub.subtypep (ts "NIL", a) = (true, true));
            check ("QC top", Sub.subtypep (a, ts "T") = (true, true));
            (* Lattice bounds *)
            check ("QC meet <= A", Sub.subtypep (tAnd [a, b], a) = (true, true));
            check ("QC A <= join", Sub.subtypep (a, tOr [a, b]) = (true, true));
            (* De Morgan *)
            check ("QC DeMorgan1", Sub.subtypep (tNot (tAnd [a, b]), tOr [tNot a, tNot b]) = (true, true));
            check ("QC DeMorgan2", Sub.subtypep (tOr [tNot a, tNot b], tNot (tAnd [a, b])) = (true, true));
            check ("QC DeMorgan3", Sub.subtypep (tNot (tOr [a, b]), tAnd [tNot a, tNot b]) = (true, true));
            (* Contraposition *)
            check ("QC contraposition",
              Sub.subtypep (a, b) = Sub.subtypep (tNot b, tNot a));
            (* Transitivity when both certain and true *)
            (if sab andalso cab andalso sbc andalso cbc then
               check ("QC trans", sac andalso cac)
             else ());
            (* Typep soundness for certain subtypep(a, b) = (true, true) *)
            (if sab andalso cab then
               List.app (fn v =>
                 if Sub.typep (v, a) then check ("QC typep soundness", Sub.typep (v, b))
                 else ()) corpus
             else ());
            step (i + 1, g3)
          end
    in
      step (0, Random.fromSeed 0wx51B7E91234ABCDEF)
    end

  val tests =
    Test.describe "cl-subtypep" [
      Test.it "numeric-intervals-and-tower" testNumericIntervalsAndTower,
      Test.it "member-and-eql" testMemberAndEql,
      Test.it "char-sym-cons-array" testCharSymConsArray,
      Test.it "satisfies-and-functions" testSatisfiesAndFunctions,
      Test.it "classes-conditions-and-deftype" testClassesConditionsAndDeftype,
      Test.it "typep-type-of-and-coerce" testTypepTypeOfAndCoerce,
      Test.it "quickcheck-lattice-laws" testQuickCheckLatticeLaws
    ]
end

structure ClSubtypeMain = Main (struct val name = "cl-subtypep" val tests = ClSubtypeTest.tests end)
val () = ClSubtypeMain.main ()
