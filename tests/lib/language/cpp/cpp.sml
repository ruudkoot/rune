(* lib/language/cpp: the traditional preprocessor over lines of C, with
   hand-derived expectations: what a directive does, that every line stays
   where it stood, how macros expand as text, the conditions, includes and
   their confinement to a directory, and the errors. Run from the top of
   the tree. *)
structure CppTests =
struct
  val checks = ref 0
  fun check (name, condition) = (checks := !checks + 1; if condition then () else raise Fail name)
  fun lines s = String.fields (fn c => c = #"\n") s
  fun runWith {predefined, resolve, call, maxExpansions} text =
    Cpp.run {source = {file = "t.c", text = text}, predefined = predefined, reader = Cpp.cReader, resolve = resolve,
             call = call, width = 64, maxDepth = 4, maxExpansions = maxExpansions}
  fun run text = runWith {predefined = [], resolve = fn _ => NONE, call = fn _ => NONE, maxExpansions = 1000} text
  fun out text = #text (run text)
  fun is (name, text, want) =
    let val got = out text
    in check (name ^ ": got " ^ String.toString got, got = want) end
  fun fails (name, text) = check (name, (ignore (run text); false) handle Cpp.Error _ => true)
  fun failsWith (name, text, word) =
    check (name, (ignore (run text); false) handle Cpp.Error (_, m) => String.isSubstring word m)

  (* ---- Lines stay where they stood ---- *)
  val () = is ("a directive and a skipped line are empty lines", "a\n#if 0\nb\n#endif\nc\n", "a\n\n\n\nc\n")
  val () = is ("no final newline is kept so", "#define X 1\nX", "\n1")
  val () = check ("the lines' places", Vector.map #line (#lines (run "a\n#if 0\nb\n#endif\nc\n")) = Vector.fromList [1, 2, 3, 4, 5])

  (* ---- Conditionals ---- *)
  val () = is ("#if and #else", "#if 1 + 1 == 2\nyes\n#else\nno\n#endif\n", "\nyes\n\n\n\n")
  val () = is ("#elif", "#if 0\na\n#elif 2 > 1\nb\n#elif 1\nc\n#else\nd\n#endif\n", "\n\n\nb\n\n\n\n\n\n")
  val () = is ("defined, two ways", "#define A\n#if defined(A) && defined B == 0 && !defined ( C )\nyes\n#endif\n", "\n\nyes\n\n")
  val () = is ("a name no macro has is 0", "#if UNKNOWN || UNKNOWN + 1 != 1\nno\n#endif\n", "\n\n\n")
  val () = is ("a macro in a condition", "#define V 3\n#if V * 2 == 6\nyes\n#endif\n", "\n\nyes\n\n")
  val () = is ("#ifdef and #ifndef, words after the name", "#define A 1\n#ifdef A junk\na\n#endif\n#ifndef A\nb\n#endif\n#undef A\n#ifndef A\nc\n#endif\n",
               "\n\na\n\n\n\n\n\n\nc\n\n")
  val () = is ("an inactive group's conditions are not read", "#if 0\n#if 1 / 0\n#elif garbage (\nx\n#endif\n#endif\ny\n", "\n\n\n\n\n\ny\n")
  val () = is ("an #elif after a taken group is not read", "#if 1\na\n#elif 1 / 0\nb\n#endif\n", "\na\n\n\n\n")
  val () = is ("a directive no conditional takes in an inactive group", "#if 0\n#error not read\n#define Z 1\n#endif\nZ\n", "\n\n\n\nZ\n")

  (* ---- Macros, as text ---- *)
  val () = is ("an object-like macro, its body's spaces kept but at its ends", "#define B   x  +  y   \n[B]\n", "\n[x  +  y]\n")
  val () = is ("an empty macro", "#define E\n[E]\n", "\n[]\n")
  val () = is ("not in a string or a character", "#define A z\nA \"A\" 'A' A\n", "\nz \"A\" 'A' z\n")
  val () = is ("not within a longer name", "#define A z\nAB A_ _A A1 1A A\n", "\nAB A_ _A A1 1A z\n")
  val () = is ("a function-like macro, its arguments as they stand", "#define F(x) (x + x)\nF(1) F( 2 ) F (3) F\n",
               "\n(1 + 1) ( 2  +  2 ) (3 + 3) F\n")
  val () = is ("nested parentheses and commas", "#define K(a, b) a-b\nK((1,2),3) K(,)\n", "\n(1,2)-3 -\n")
  val () = is ("no parameters", "#define N() n\nN() N ()\n", "\nn n\n")
  val () = is ("__VA_ARGS__, its arguments as they stand", "#define V(f, ...) f(__VA_ARGS__)\nV(g, 1, 2) V(h)\n", "\ng( 1, 2) h()\n")
  val () = is ("no macro within its own expansion", "#define X X+1\n#define Y Z\n#define Z Y\nX Y\n", "\n\n\nX+1 Y\n")
  val () = is ("read again with the text after it", "#define F(x) [x]\n#define G F\nG(1)\n", "\n\n[1]\n")
  val () = is ("an argument's macros", "#define F(x) [x]\n#define A a\nF(A)\n", "\n\n[a]\n")
  val () = is ("an argument list over lines", "#define G(a, b) a b\nx = G(1,\n  2) + 3\ny\n", "\nx = 1    2 + 3\n\ny\n")
  val () = check ("the lines of an argument list over lines",
                  Vector.map #line (#lines (run "#define G(a, b) a b\nx = G(1,\n  2) + 3\ny\n")) = Vector.fromList [1, 2, 3, 4])
  val () = is ("redefined and undefined", "#define A 1\nA\n#define A 2\nA\n#undef A\nA\n", "\n1\n\n2\n\nA\n")
  val () = is ("__LINE__ and __FILE__", "a\n__LINE__ __FILE__\n", "a\n2 \"t.c\"\n")
  val () = check ("predefined macros",
                  #text (runWith {predefined = [("P", "p"), ("Q(x)", "x*x")], resolve = fn _ => NONE, call = fn _ => NONE,
                                  maxExpansions = 1000} "P Q(3)\n") = "p 3*3\n")
  val () = check ("the macros at the end", #macros (run "#define A\n#define B\n#undef A\n") = ["B"])

  (* ---- Directive lines ---- *)
  val () = is ("a continued directive", "#define L 1 + \\\n  2\nL\n", "\n\n1 +   2\n")
  val () = is ("a comment in a directive, over lines", "#define C 1 /* a\n comment */ + 2\nC\n", "\n\n1  + 2\n")
  val () = is ("a comment in code is the code's", "a /* b */ c\n", "a /* b */ c\n")
  val () = is ("an indented # is no directive", "  #define X 1\nX\n", "  #define X 1\nX\n")
  val () = is ("an unknown directive passes as it stands", "#-}\n#foo bar\n", "#-}\n#foo bar\n")
  val () = is ("a # alone, and #pragma", "#\n# \n#pragma once\nx\n", "\n\n\nx\n")
  val () = check ("#warning", #warnings (run "#warning careful\n") = [({file = "t.c", line = 1, column = 1}, "careful")])
  val () = failsWith ("#error", "#if 1\n#error stop here\n#endif\n", "stop here")
  val () = check ("#line", Vector.map (fn {file, line, ...} => (file, line)) (#lines (run "a\n#line 10 \"f.h\"\nb\nc\n# 20 \"g\"\nd\n"))
                            = Vector.fromList [("t.c", 1), ("t.c", 2), ("f.h", 10), ("f.h", 11), ("f.h", 12), ("g", 20)])

  (* ---- Conditions applying names no macro has ---- *)
  fun withCall text = #text (runWith {predefined = [], resolve = fn _ => NONE,
                                      call = fn ("MIN_VERSION_base", ["4", "8", "0"]) => SOME 1 | ("ZERO", _) => SOME 0 | _ => NONE,
                                      maxExpansions = 1000} text)
  val () = check ("call", withCall "#if MIN_VERSION_base(4,8,0) && !ZERO()\nyes\n#endif\n" = "\nyes\n\n")
  val () = failsWith ("an applied name call does not know", "#if OTHER(1)\n#endif\n", "OTHER")

  (* ---- Includes ---- *)
  fun files {from, name, system} =
    case (name, system) of
      ("a.h", false) => SOME {file = "a.h", text = "#define FROM_A 7\na1\na2\n"}
    | ("loop.h", false) => SOME {file = "loop.h", text = "#include \"loop.h\"\n"}
    | _ => NONE
  val included = runWith {predefined = [], resolve = files, call = fn _ => NONE, maxExpansions = 1000}
                         "x\n#include \"a.h\"\nFROM_A\n"
  val () = check ("an include's lines after its directive's", #text included = "x\n\n\na1\na2\n7\n")
  val () = check ("an include's places", Vector.map (fn {file, line, ...} => (file, line)) (#lines included)
                                         = Vector.fromList [("t.c", 1), ("t.c", 2), ("a.h", 1), ("a.h", 2), ("a.h", 3), ("t.c", 3)])
  val () = check ("an include not found",
                  (ignore (runWith {predefined = [], resolve = files, call = fn _ => NONE, maxExpansions = 1000} "#include <a.h>\n"); false)
                  handle Cpp.Error _ => true)
  val () = check ("includes nested too deep",
                  (ignore (runWith {predefined = [], resolve = files, call = fn _ => NONE, maxExpansions = 1000} "#include \"loop.h\"\n"); false)
                  handle Cpp.Error (_, m) => String.isSubstring "deep" m)
  val () = is ("an include in an inactive group is not read", "#if 0\n#include \"none.h\"\n#endif\n", "\n\n\n")

  (* the confined resolver, over a directory of files written here *)
  val dir = OS.FileSys.tmpName ()
  val () = (OS.FileSys.remove dir handle OS.SysErr _ => ())
  fun mkdir d = OS.FileSys.mkDir d handle OS.SysErr _ => ()
  fun write (f, t) = let val s = TextIO.openOut f in TextIO.output (s, t); TextIO.closeOut s end
  val () = (mkdir dir; mkdir (dir ^ "/prog"); mkdir (dir ^ "/prog/sub"))
  val () = (write (dir ^ "/prog/sub/x.h", "x\n"); write (dir ^ "/prog/y.h", "y\n"); write (dir ^ "/outside.h", "out\n"))
  val confined = Cpp.confined (dir ^ "/prog")
  val main = dir ^ "/prog/sub/Main.hs"
  fun found (name, system) = isSome (confined {from = main, name = name, system = system})
  val () = check ("confined: beside the file", found ("x.h", false))
  val () = check ("confined: up within the directory", found ("../y.h", false))
  val () = check ("confined: out of the directory", not (found ("../../outside.h", false)))
  val () = check ("confined: an absolute name", not (found (dir ^ "/prog/y.h", false)))
  val () = check ("confined: angle brackets", not (found ("x.h", true)))
  val () = check ("confined: no such file", not (found ("z.h", false)))
  val () = check ("confined: the text", case confined {from = main, name = "x.h", system = false} of SOME {text, ...} => text = "x\n" | NONE => false)
  val () = List.app (fn f => OS.FileSys.remove f handle OS.SysErr _ => ())
                    [dir ^ "/prog/sub/x.h", dir ^ "/prog/y.h", dir ^ "/outside.h"]
  val () = List.app (fn d => OS.FileSys.rmDir d handle OS.SysErr _ => ()) [dir ^ "/prog/sub", dir ^ "/prog", dir]

  (* ---- Errors ---- *)
  val () = failsWith ("an #if not closed", "#if 1\nx\n", "not closed")
  val () = failsWith ("#endif without #if", "#endif\n", "without")
  val () = failsWith ("#else after #else", "#if 0\n#else\n#else\n#endif\n", "after #else")
  val () = failsWith ("#elif without #if", "#elif 1\n", "without")
  val () = failsWith ("a macro's name", "#define 1x y\n", "identifier")
  val () = failsWith ("a parameter named twice", "#define F(a, a) a\n", "twice")
  val () = failsWith ("the arguments' number", "#define F(a, b) a\nF(1)\n", "wants 2")
  val () = failsWith ("arguments not closed", "#define F(a) a\nF(1\n", "not closed")
  val () = failsWith ("arguments not closed before a directive", "#define F(a) a\nF(1\n#if 1\n)\n#endif\n", "not closed")
  val () = failsWith ("an empty condition", "#if\n#endif\n", "empty")
  val () = failsWith ("a malformed condition", "#if 1 +\n#endif\n", "")
  val () = failsWith ("defined without a name", "#if defined(1)\n#endif\n", "defined")
  val () = check ("too many expansions",
                  (ignore (runWith {predefined = [], resolve = fn _ => NONE, call = fn _ => NONE, maxExpansions = 3}
                                   "#define A B B\n#define B C C\n#define C c\nA\n"); false)
                  handle Cpp.Error (_, m) => String.isSubstring "expansions" m)
  val () = check ("an error's place",
                  (ignore (run "a\n#if 1\n#error here\n#endif\n"); false) handle Cpp.Error ({file, line, ...}, _) => file = "t.c" andalso line = 3)
  val () = failsWith ("B13: unterminated #line quote", "#line 1 \"\n", "unterminated")
  val () = failsWith ("B13: unterminated #line escaped quote", "#line 1 \"\\\"\n", "unterminated")
  val () = failsWith ("B13: huge #line number", "#line 999999999999999999999999999999 \"f.c\"\n", "out of range")
  val () = failsWith ("B13: unterminated #include quote", "#include \"\n", "#include wants")
  val () = failsWith ("B13: unterminated #include escaped quote", "#include \"\\\"\n", "#include wants")

  val () = print ("PASS language/cpp: " ^ Int.toString (!checks) ^ " checks\n")
end
