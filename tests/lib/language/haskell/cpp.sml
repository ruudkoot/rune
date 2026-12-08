(* libraries: language/cpp *)
(* HsCpp: CPP over lines of Haskell (the haskell2010 roadmap's M20), with
   hand-derived expectations: Haskell's strings, characters, primes,
   comments and gaps read as Haskell reads them; E5's probe P13b (a pragma
   under #if 0 is gone after CPP); the conditions rhc decides, no
   __GLASGOW_HASKELL__ and MIN_VERSION_p false; the kinds of directive
   E3's sixteen samples of the corpora use; a literate file unlit as GHC's
   unlit for CPP (C10: nofib's ray and knights); and a module's text after
   CPP as rhc reads it (HsCpp.program), its lines where the file has them,
   its #warning, its errors, an #include out of the root refused. Run from
   the top of the tree. *)
structure HsCppTests =
struct
  val checks = ref 0
  fun check (name, condition) = (checks := !checks + 1; if condition then () else raise Fail name)
  fun run text = HsCpp.run {file = "M.hs", text = text, predefined = [], resolve = fn _ => NONE}
  fun is (name, text, want) =
    let val got = #text (run text)
    in check (name ^ ": got " ^ String.toString got, got = want) end
  fun lines ls = String.concatWith "\n" ls ^ "\n"

  (* ---- Haskell's own tokens pass ---- *)
  val defs = "#define FOO bar\n#define F(x) (x + x)\n"
  val () = is ("a string", defs ^ "a = \"FOO\" ++ FOO\n", "\n\na = \"FOO\" ++ bar\n")
  val () = is ("primes are a name's", defs ^ "b = foldl' FOO x' FOO'\n", "\n\nb = foldl' bar x' FOO'\n")
  val () = is ("a character", defs ^ "c = 'F' : '\\'' : FOO\n", "\n\nc = 'F' : '\\'' : bar\n")
  val () = is ("a character after a quote in a string", defs ^ "d = \"a'b\" ++ '\"' : FOO\n", "\n\nd = \"a'b\" ++ '\"' : bar\n")
  val () = is ("a line comment", defs ^ "e = FOO -- FOO don't\n", "\n\ne = bar -- FOO don't\n")
  val () = is ("an operator of dashes and more", defs ^ "f = x-->FOO |-- FOO\n", "\n\nf = x-->bar |-- bar\n")
  val () = is ("a nested comment over lines", defs ^ "{- FOO {- FOO -}\n   FOO -} g = FOO\n",
               "\n\n{- FOO {- FOO -}\n   FOO -} g = bar\n")
  val () = is ("a string's gap over lines", defs ^ "h = \"a FOO \\\n  \\b FOO\" ++ FOO\n",
               "\n\nh = \"a FOO \\\n  \\b FOO\" ++ bar\n")
  val () = is ("a pragma's macros expand (P13d)", defs ^ "{-# OPTIONS_GHC FOO #-}\n", "\n\n{-# OPTIONS_GHC bar #-}\n")
  val () = is ("a qualified name, and a number", defs ^ "i = M.FOO ++ FOO.x ++ 0xFOO\n", "\n\ni = M.bar ++ bar.x ++ 0xFOO\n")
  val () = is ("C's comments are Haskell's code", defs ^ "j = x /* FOO */ y // FOO\n", "\n\nj = x /* bar */ y // bar\n")
  val () = is ("arguments as they stand", defs ^ "k = F( 2 ) + F(\"(\")\n", "\n\nk = ( 2  +  2 ) + (\"(\" + \"(\")\n")
  val () = is ("a pragma's close at a line's start passes", "{-# LANGUAGE CPP\n#-}\nmodule M where\n", "{-# LANGUAGE CPP\n#-}\nmodule M where\n")

  (* ---- E5's P13b: a pragma under #if 0 is gone ---- *)
  val p13b = lines ["{-# LANGUAGE CPP #-}", "#if 0", "{-# LANGUAGE TupleSections #-}", "#endif", "module M where",
                    "f :: Int -> (Bool, Int)", "f = (True,)"]
  val () = is ("P13b", p13b, lines ["{-# LANGUAGE CPP #-}", "", "", "", "module M where", "f :: Int -> (Bool, Int)", "f = (True,)"])
  val () = is ("P13a", "{-# LANGUAGE CPP #-}\n#if 1\n{-# LANGUAGE TupleSections #-}\n#endif\n",
               "{-# LANGUAGE CPP #-}\n\n{-# LANGUAGE TupleSections #-}\n\n")

  (* ---- What rhc decides ---- *)
  val () = is ("no __GLASGOW_HASKELL__", "#ifdef __GLASGOW_HASKELL__\nghc\n#else\nother\n#endif\n#if __GLASGOW_HASKELL__ >= 800\nnew\n#endif\n",
               "\n\n\nother\n\n\n\n\n")
  val () = is ("MIN_VERSION_p is false", "#if MIN_VERSION_base(4,8,0)\nnew\n#elif !MIN_VERSION_containers(0,5,0)\nold\n#endif\n",
               "\n\n\nold\n\n")

  (* ---- The directives of E3's samples ---- *)
  (* s01: an old compiler's names *)
  val () = is ("s01's condition", "#if defined(__HASKELL98__) || __HASKELL1__ > 4\nimport Char\n#else\nimport Data.Char\n#endif\n",
               "\n\n\nimport Data.Char\n\n")
  (* s07: a chain of #elif, a macro defined and tested *)
  val () = is ("s07's chain", lines ["#define TRANS_CLOS 1", "#ifndef TRANS_CLOS", "a", "#else", "#if defined(TRANSCL)", "b",
                                     "#elif defined(TRANSCL_NESTED)", "c", "#else", "d", "#endif", "#endif"],
               lines ["", "", "", "", "", "", "", "", "", "d", "", ""])
  (* s08: macros of an unboxed arithmetic, a function-like one among them *)
  val () = is ("s08's macros", lines ["#if defined(__GLASGOW_HASKELL__) && defined(SLEAZY_UNBOXING)", "#define ILIT(x) (x#)",
                                      "#define _ADD_ `plusInt#`", "#else", "#define FAST_INT Int", "#define ILIT(x) (x)",
                                      "#define _ADD_ +", "#endif", "f :: FAST_INT -> FAST_INT", "f n = n _ADD_ ILIT(1)"],
               lines ["", "", "", "", "", "", "", "", "f :: Int -> Int", "f n = n + (1)"])
  (* s12: a renamed class and a function-like macro of two arguments *)
  val () = is ("s12's macros", lines ["#define Text Show", "#define ASSOC(a,b) (a , b)", "instance Text T", "x = [ASSOC(1,2)]"],
               lines ["", "", "instance Show T", "x = [(1 , 2)]"])
  (* s13: line pragmas of C's form *)
  val s13 = run (lines ["#line 1 \"Main.hs\"", "#line 2 \"Main.hs\"", "main = return ()"])
  val () = check ("s13's text", #text s13 = lines ["", "", "main = return ()"])
  val () = check ("s13's places", Vector.map #line (#lines s13) = Vector.fromList [1, 1, 2])
  (* s14: a macro that names a function *)
  val () = is ("s14's macro", "#define p377 toPair\nx = p377 3\n", "\nx = toPair 3\n")

  (* ---- Every line where it stood ---- *)
  val () = check ("the lines' count", Vector.length (#lines (run p13b)) = 7)
  val () = check ("an error's place", (ignore (run "x\n#if\n#endif\n"); false)
                                     handle Cpp.Error ({file, line, ...}, _) => file = "M.hs" andalso line = 2)

  (* ---- C10: a literate file unlit as GHC's unlit, for CPP (HsLiterate.Kept) ---- *)
  fun kept t = HsLiterate.unlitWith HsLiterate.Kept ("M.lhs", t)
  fun spaces n = CharVector.tabulate (n, fn _ => #" ")
  fun refused f = (ignore (f ()); false) handle HsSource.Error _ => true
  (* nofib's parallel/ray: #if lines against program lines *)
  val ray = lines ["> f = x", "#ifdef A", ">   where x = 1", "#else", ">   where x = 2", "#endif"]
  val () = check ("ray's #if against program lines, kept",
                  kept ray = lines ["  f = x", "#ifdef A", "    where x = 1", "#else", "    where x = 2", "#endif"])
  val () = check ("ray's #if against program lines, which the Report's unlit refuses",
                  refused (fn () => HsLiterate.unlit ("M.lhs", ray)))
  (* nofib's spectral/knights: a #define in commentary *)
  val knights = lines ["text", "", "#define fail ioError", "", "> g = fail"]
  val () = check ("a #define in commentary, kept", kept knights = lines [spaces 4, "", "#define fail ioError", "", "  g = fail"])
  val () = check ("#! blanked on any line", kept (lines ["#!/bin/x", "> a = 1", "", "#! b"]) = lines [spaces 8, "  a = 1", "", spaces 4])
  val () = check ("a code block's # lines as they stand",
                  kept (lines ["\\begin{code}", "#if 1", "a = 1", "#endif", "\\end{code}"])
                  = lines [spaces 12, "#if 1", "a = 1", "#endif", spaces 10])
  val () = check ("a # after the line's start is commentary", kept (lines [" #if 1", "", "> a"]) = lines [spaces 6, "", "  a"])
  val () = check ("the file's length", size (kept ray) = size ray andalso size (kept knights) = size knights)
  val () = check ("a line of commentary next to a program line, refused still",
                  refused (fn () => kept (lines ["> a = 1", "text"])))
  val () = check ("Blanked is unlit", HsLiterate.unlitWith HsLiterate.Blanked ("M.lhs", knights) = HsLiterate.unlit ("M.lhs", knights))

  (* ---- HsCpp.program: a module's text after CPP ---- *)
  fun program (file, t) = HsCpp.program {file = file, bytes = t, root = "."}
  fun startOf (s, k) = let fun go (i, l) = if l >= k then i else go (i + 1, if String.sub (s, i) = #"\n" then l + 1 else l)
                       in go (0, 1) end
  val lit = program ("M.lhs", lines ["> {-# LANGUAGE CPP #-}", "#define N 3", "> x = N", "#warning look"])
  val litText = HsSource.bytes (#text lit)
  val () = check ("a literate module's text: unlit as GHC's, then CPP",
                  litText = lines ["  {-# LANGUAGE CPP #-}", "", "  x = 3", ""])
  val () = check ("a #warning at its line", #warnings lit = [{at = startOf (litText, 4), msg = "#warning look"}])
  val () = check ("a position where the file has it", HsSource.position (#text lit, startOf (litText, 3) + 6) = {line = 3, column = 7})
  val moved = program ("M.hs", lines ["a", "#line 10 \"M.hs\"", "b", "#line 7 \"Other.hs\"", "c"])
  val () = check ("#line's lines said where it says",
                  List.map (fn k => #line (HsSource.position (#text moved, startOf (HsSource.bytes (#text moved), k)))) [1, 3, 5]
                  = [1, 10, 11])
  fun errorAt (file, t) = (ignore (program (file, t)); NONE) handle HsSource.Error ({start, ...}, msg) => SOME (start, msg)
  val () = check ("a CPP error at its place in the file", Option.map #1 (errorAt ("M.hs", "x\n#if\n#endif\n")) = SOME 2)
  val () = check ("an absolute #include refused", Option.map #1 (errorAt ("M.hs", "x\n#include \"/etc/hostname\"\n")) = SOME 2)
  val () = check ("an #include outside the root refused", Option.map #1 (errorAt ("M.hs", "#include \"../M.h\"\n")) = SOME 0)
  val () = check ("an #include <...> refused", isSome (errorAt ("M.hs", "#include <stdio.h>\n")))
  val () = check ("a literate file that does not unlit", isSome (errorAt ("M.lhs", lines ["> a = 1", "text"])))

  val () = print ("PASS HsCpp: " ^ Int.toString (!checks) ^ " checks\n")
end
