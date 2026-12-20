(* A module's language (the haskell2010 roadmap's M4, *Tracking language
   settings*, D4 to D10; docs/rhc.md, A module's language): rhc's record of
   each module's edition and features, resolved from the command line and
   the module's header, which the stages ask by module and the store keys
   each unit by.

   - `hs/language/cases/NAME`: each case of tests/hs/language/cases, a
     directory with the program's files and `cmd`, the arguments of
     `bin/rhc`, the root among them: what rhc prints, its standard output,
     then its standard error, then `status N`, compiled a unit at a time
     into a store of its own and `--whole`, both at level 2, is the case's
     `expected`, and the two ways print the same (E4's per-module cases,
     with the features in modules of Haskell 2010, since a module of 98
     reads only the editions its header names: D6). Written again with
     --accept.
   - `hs/language/edits/PROGRAM`: E13's edit test made a test: each program
     a module graph edited step by step, a LANGUAGE pragma added, dropped or
     changed, an edition by pragma, an ordinary edit, the command line's
     setting changed; at each step a compile against a store kept from step
     to step (warm) and one with `--no-store` (cold), at level 2: both make
     the same bytecode, or both refuse with the same diagnostics, the units
     of the program the warm compile makes are those the step names (the
     edited module's unit, which its text and its set key, and no unit
     whose reads of it give what they gave), and every unit of the library
     is taken from the snapshot. Two spellings of one set share a unit
     (p10), and a setting no key held would let a unit made under one
     setting serve another, where the cold compile refuses (p04, p05, p06).
     Two spellings of one kind, `*` and Data.Kind's `Type`, give the same
     bytecode, the same interface (`--dump-iface`) and the same Core
     (`--canonical-core`) as the step before, and Main, which reads A's
     interface, is taken (p12, the haskell2010 roadmap's M19g).
   - `hs/language/names`: every name of tests/hs/language/names.tsv, GHC
     9.14.1's 148 and the No form of each of its extensions, given as
     `-XNAME` to `bin/rhc --dump-ast` of a module of Haskell 2010: a name
     supported or inert is taken, turning its canonical name on, or a
     supported No form off; one not supported is refused as such; an
     edition and a marker of Safe Haskell are taken; and a name of no row is
     refused as unknown (D4, D7).
   - `hs/language/resolution`: HsLanguage's resolution and HsHeader,
     compiled alone with tests/hs/language/resolution.sml on lib/test/unit,
     held to GHC's: E13's captures of `:show language`, the modifiers of a
     command line against the edition it names, and E5's probes of
     resolution, each a file of tests/hs/language/probes read after its
     flags (D5).
   - `hs/language/environment`: RHC_LANGUAGE (D3, M28a), the language of
     a command line that names none: `haskell2010` and `haskell98` select
     the edition and the library as --language= does, the flag wins over
     it, an empty one is an unset one, and another word is refused; and
     this run's own is haskell98, bin/rune-test's wrapper's pin, which
     keeps a job that names no language 98's when the default is 2010's,
     and the wrappers of the runner's other entries, which exec its
     bytecode with their caller's environment, set it too (RHC_PIN in the
     Makefile, M28b).
   - `hs/language/prints/NAME`: each module of tests/hs/language/prints,
     whose language its header's pragmas give, printed by `--print` and by
     `--print-layout`, each print compiled to the bytes the module compiles
     to, at level 2: the printers keep the header's pragmas, and with them
     the module's language (D6), which without them would be another; and
     a module not literate by `--print-exact`, which must be its text. *)
structure HsLanguageJobs =
struct
  open Sh

  val accepting = env ("RUNE_TEST_ACCEPT", "") = "1"
  fun fail s = say ("FAIL " ^ s ^ "\n")

  val dir = "tests/hs/language"
  val out = run ^ "/hs-language"

  fun bytesOf p = (let val i = BinIO.openIn p in Byte.bytesToString (BinIO.inputAll i) before BinIO.closeIn i end)
                  handle IO.Io _ => ""

  (* the files of a directory and its directories, copied *)
  fun copyTree (src, dst) =
    (mkdirs dst;
     List.app (fn n => let val s = src ^ "/" ^ n
                           val d = dst ^ "/" ^ n
                       in if isDir s then copyTree (s, d) else write (d, read s) end)
       (entries src))

  (* bin/rhc in d at level 2, RHC_STORE unset: its status; what it printed
     in LOG.out and LOG.err *)
  fun rhcIn (d, args, log) =
    execEnv (fn e => setEnv ("RUNE_LINT", "2") (unsetEnv ["RHC_STORE"] e))
      {cmd = [fromRoot "bin/rhc"] @ args, dir = SOME d, stdin = "", stdout = log ^ ".out", stderr = log ^ ".err",
       timeout = 900}

  (* ---- the per-module cases ---- *)

  fun caseNames () =
    let val d = fromRoot (dir ^ "/cases")
    in List.filter (fn c => exists (d ^ "/" ^ c ^ "/cmd")) (sort (entries d)) end

  fun caseOne name =
    let
      val src = fromRoot (dir ^ "/cases/" ^ name)
      val d = out ^ "/cases/" ^ name
      val () = (rmTree d; copyTree (src, d))
      val args = String.tokens Char.isSpace (read (d ^ "/cmd"))
      fun way (flags, log) =
        let val status = rhcIn (d, flags @ args, d ^ "/" ^ log)
        in read (d ^ "/" ^ log ^ ".out") ^ read (d ^ "/" ^ log ^ ".err") ^ "status " ^ Int.toString status ^ "\n" end
      val units = way (["--store", "st"], "units")
      val whole = way (["--whole", "--no-store"], "whole")
      val () = write (d ^ "/units.said", units)
      val () = write (d ^ "/whole.said", whole)
      val expected = src ^ "/expected"
    in
      if accepting then write (expected, units)
      else if units <> read expected then
        fail ("hs/language/cases/" ^ name ^ ": by units, not what `expected` says: " ^ difference (d ^ "/units.said", expected))
      else if whole <> units then
        fail ("hs/language/cases/" ^ name ^ ": --whole prints otherwise than by units: " ^
              difference (d ^ "/whole.said", d ^ "/units.said"))
      else ()
    end

  (* ---- the store under edits (E13) ---- *)

  (* An edit of a program's file: a LANGUAGE pragma of these names put at
     its head (a literate file's as a line of code), its first LANGUAGE
     line dropped or made one of these names, or a text replaced. *)
  datatype edit =
      Add of string * string
    | Drop of string
    | Set of string * string
    | Replace of string * string * string

  (* What a step expects: every unit of the program made, those units of the
     program made and every other taken, those made with the bytecode, the
     interfaces and the Core of the step before, or both compiles
     refused. *)
  datatype expect = All | Made of string list | Same of string list | Refused

  type step = {what : string, edits : edit list, flags : string list, expect : expect}

  fun st (what, edits, flags, expect) : step = {what = what, edits = edits, flags = flags, expect = expect}

  val mainA = "module Main (main) where\nimport A\nmain :: IO ()\nmain = print (a 3)\n"
  val aPlain = "module A (a) where\na :: Int -> Int\na n = n * 2\n"
  (* Data.Kind is 2010's library's *)
  val kindLanguage = ["--language=haskell2010"]
  val relaxedA = "{-# LANGUAGE Haskell2010 #-}\nmodule A (f, g) where\nf :: Eq a => a -> Bool\nf x = x == x || g True\n" ^
                 "g :: Ord a => a -> Bool\ng y = y < y || f y\n"

  val programs : (string * (string * string) list * step list) list =
    [("p01-two", [("Main.hs", mainA), ("A.hs", aPlain)],
      [st ("the first compile, into an empty store", [], [], All),
       st ("A: add Haskell2010", [Add ("A.hs", "Haskell2010")], [], Made ["A"]),
       st ("A: its pragma becomes Haskell2010, NPlusKPatterns", [Set ("A.hs", "Haskell2010, NPlusKPatterns")], [], Made ["A"]),
       st ("A: its pragma Haskell2010 again (step 1's text and set)", [Set ("A.hs", "Haskell2010")], [], Made []),
       st ("A: its pragma dropped (step 0's)", [Drop "A.hs"], [], Made []),
       st ("A: add RelaxedPolyRec, which a module of 98 does not read (its text another, its set 98's)",
           [Add ("A.hs", "RelaxedPolyRec")], [], Made ["A"])]),
     ("p02-chain", [("Main.hs", "module Main (main) where\nimport B\nmain :: IO ()\nmain = print (b 3)\n"),
                    ("B.hs", "module B (b) where\nimport A\nb :: Int -> Int\nb n = a n + 1\n"), ("A.hs", aPlain)],
      [st ("the first compile", [], [], All),
       st ("A: add Haskell2010", [Add ("A.hs", "Haskell2010")], [], Made ["A"]),
       st ("B: add Haskell2010", [Add ("B.hs", "Haskell2010")], [], Made ["B"]),
       st ("A: its pragma becomes Haskell2010, NPlusKPatterns", [Set ("A.hs", "Haskell2010, NPlusKPatterns")], [], Made ["A"]),
       st ("B: its pragma dropped (step 0's text)", [Drop "B.hs"], [], Made [])]),
     ("p03-cycle", [("Main.hs", "module Main (main) where\nimport A\nimport C\nmain :: IO ()\nmain = print (a 4, c 1)\n"),
                    ("A.hs", "module A (a) where\nimport {-# SOURCE #-} B (b)\na :: Int -> Int\na n = if n > 0 then b (n - 1) else 0\n"),
                    ("B.hs", "module B (b) where\nimport A (a)\nb :: Int -> Int\nb n = a n + 1\n"),
                    ("C.hs", "module C (c) where\nc :: Int -> Int\nc n = n + 10\n")],
      [st ("the first compile", [], [], All),
       st ("A: add Haskell2010 (one unit, A and B made again together)", [Add ("A.hs", "Haskell2010")], [], Made ["A+B"]),
       st ("B: add Haskell2010", [Add ("B.hs", "Haskell2010")], [], Made ["A+B"]),
       st ("C: add Haskell2010", [Add ("C.hs", "Haskell2010")], [], Made ["C"]),
       st ("A: its pragma dropped (a cycle of a 98 module and a 2010 one)", [Drop "A.hs"], [], Made ["A+B"])]),
     ("p04-npk", [("Main.hs", mainA), ("A.hs", "module A (a) where\na :: Int -> Int\na 0 = 0\na (n+1) = 2 + a n\n")],
      [st ("the first compile", [], [], All),
       st ("A: add Haskell2010, which has no n+k patterns", [Add ("A.hs", "Haskell2010")], [], Refused),
       st ("A: its pragma dropped (step 0's)", [Drop "A.hs"], [], Made []),
       st ("A: add Haskell2010, NPlusKPatterns", [Add ("A.hs", "Haskell2010, NPlusKPatterns")], [], Made ["A"]),
       st ("A: its pragma becomes NoNPlusKPatterns, which a module of 98 does not read",
           [Set ("A.hs", "NoNPlusKPatterns")], [], Made ["A"])]),
     ("p05-dotted", [("Main.hs", "{-# LANGUAGE Haskell2010 #-}\nmodule Main (main) where\nimport Data.Thing (thing)\n" ^
                                 "main :: IO ()\nmain = print thing\n"),
                     ("Data/Thing.hs", "{-# LANGUAGE Haskell2010 #-}\nmodule Data.Thing (thing) where\nthing :: Int\nthing = 42\n")],
      [st ("the first compile: a dotted import of a module of Haskell 2010", [], [], All),
       st ("Main: its pragma dropped, a module of 98, which has no dotted names", [Drop "Main.hs"], [], Refused),
       st ("Main: add Haskell2010 (step 0's)", [Add ("Main.hs", "Haskell2010")], [], Made []),
       st ("command line --dotted-names: Haskell 2010's set the same", [], ["--dotted-names"], Made []),
       st ("Main: its pragma dropped, under --dotted-names", [Drop "Main.hs"], ["--dotted-names"], Made ["Main"]),
       st ("command line as at step 0", [], [], Refused)]),
     ("p06-relaxed", [("Main.hs", "module Main (main) where\nimport A\nmain :: IO ()\nmain = print (f 'c', g (1 :: Int))\n"),
                      ("A.hs", relaxedA)],
      [st ("the first compile: 4.5.1's case in a module of Haskell 2010", [], [], All),
       st ("A: its pragma becomes RelaxedPolyRec, which a module of 98 does not read", [Set ("A.hs", "RelaxedPolyRec")], [],
           Refused),
       st ("A: its pragma Haskell2010 again (step 0's)", [Set ("A.hs", "Haskell2010")], [], Made []),
       st ("A: its pragma dropped, under -XRelaxedPolyRec", [Drop "A.hs"], ["-XRelaxedPolyRec"], Made ["A", "Main"]),
       st ("the same again", [], ["-XRelaxedPolyRec"], Made []),
       st ("the command line without -XRelaxedPolyRec", [], [], Refused)]),
     ("p07-literate", [("Main.hs", mainA), ("A.lhs", "> module A (a) where\n> a :: Int -> Int\n> a n = n * 2\n")],
      [st ("the first compile", [], [], All),
       st ("A: add > {-# LANGUAGE Haskell2010 #-}", [Add ("A.lhs", "Haskell2010")], [], Made ["A"]),
       st ("A: the pragma moved into commentary, which unlit blanks",
           [Replace ("A.lhs", "> {-# LANGUAGE Haskell2010 #-}\n", "{-# LANGUAGE Haskell2010 #-} in commentary\n\n")], [], Made ["A"]),
       st ("A: the pragma code again (step 1's)",
           [Replace ("A.lhs", "{-# LANGUAGE Haskell2010 #-} in commentary\n\n", "> {-# LANGUAGE Haskell2010 #-}\n")], [], Made [])]),
     ("p08-diamond", [("Main.hs", "module Main (main) where\nimport B\nimport C\nmain :: IO ()\nmain = print (b 1 + c 2)\n"),
                      ("B.hs", "module B (b) where\nimport A\nb :: Int -> Int\nb = a\n"),
                      ("C.hs", "module C (c) where\nimport A\nc :: Int -> Int\nc n = a (n + 1)\n"), ("A.hs", aPlain)],
      [st ("the first compile", [], [], All),
       st ("A: add Haskell2010", [Add ("A.hs", "Haskell2010")], [], Made ["A"]),
       st ("A: a's body changed, its type not", [Replace ("A.hs", "a n = n * 2", "a n = n * 3")], [], Made ["A"]),
       st ("A: an export added, which B and C do not read",
           [Replace ("A.hs", "module A (a) where", "module A (a, z) where\nz :: Int\nz = 0")], [], Made ["A"])]),
     ("p09-cmdline", [("Main.hs", mainA), ("A.hs", "{-# LANGUAGE Haskell2010 #-}\n" ^ aPlain)],
      [st ("the first compile", [], [], All),
       st ("command line -XRelaxedPolyRec: A's set of 2010 has it already", [], ["-XRelaxedPolyRec"], Made ["Main"]),
       st ("command line -XNoNPlusKPatterns: so has A's", [], ["-XNoNPlusKPatterns"], Made ["Main"]),
       st ("command line as at step 0", [], [], Made []),
       st ("command line -XHaskell2010: Main's set A's", [], ["-XHaskell2010"], Made ["Main"])]),
     ("p10-spellings", [("Main.hs", mainA), ("A.hs", aPlain)],
      [st ("the first compile, under -XHaskell2010", [], ["-XHaskell2010"], All),
       st ("-XHaskell2010 -XRelaxedPolyRec: the same set", [], ["-XHaskell2010", "-XRelaxedPolyRec"], Made []),
       st ("-XRelaxedPolyRec -XHaskell2010: the edition a base", [], ["-XRelaxedPolyRec", "-XHaskell2010"], Made []),
       st ("-XHaskell2010 -XNoNPlusKPatterns: the same set", [], ["-XHaskell2010", "-XNoNPlusKPatterns"], Made []),
       st ("no flag: Haskell 98's sets, first made here", [], [], Made ["A", "Main"]),
       st ("-XNPlusKPatterns: Haskell 98's own set", [], ["-XNPlusKPatterns"], Made []),
       st ("--dotted-names -XHaskell2010: Haskell 2010's set", [], ["--dotted-names", "-XHaskell2010"], Made [])]),
     ("p11-cpp", [("Main.hs", mainA),
                  ("A.hs", "{-# LANGUAGE Haskell2010, CPP #-}\nmodule A (a) where\n#include \"defs.h\"\n#ifdef VIA_B\n" ^
                           "import B (b)\na :: Int -> Int\na = b\n#else\na :: Int -> Int\na n = n * N\n#endif\n"),
                  ("B.hs", "module B (b) where\nb :: Int -> Int\nb n = n + 100\n"), ("defs.h", "#define N 2\n")],
      [st ("the first compile: A's CPP includes defs.h", [], [], All),
       st ("defs.h: N becomes 3, which A's file does not show", [Replace ("defs.h", "N 2", "N 3")], [], Made ["A"]),
       st ("defs.h: N 2 again (step 0's)", [Replace ("defs.h", "N 3", "N 2")], [], Made []),
       st ("defs.h: VIA_B defined, so that A imports B", [Replace ("defs.h", "N 2\n", "N 2\n#define VIA_B\n")], [],
           Made ["A", "B"]),
       st ("defs.h: VIA_B dropped (step 0's)", [Replace ("defs.h", "#define VIA_B\n", "")], [], Made []),
       st ("command line -XCPP: Main's set has Cpp too, A's the same", [], ["-XCPP"], Made ["Main"])]),
     ("p12-kind-spelling",
      [("Main.hs", "{-# LANGUAGE Haskell2010 #-}\nmodule Main (main) where\nimport A\nmain :: IO ()\n" ^
                   "main = case w of Wrap m -> print m\n"),
       ("A.hs", "{-# LANGUAGE Haskell2010, KindSignatures #-}\nmodule A (Wrap (..), w) where\nimport Data.Kind (Type)\n" ^
                "newtype Wrap (f :: * -> *) a = Wrap (f a)\nw :: Wrap Maybe Int\nw = Wrap (Just 3)\n")],
      [st ("the first compile: A's kind written with `*`, Data.Kind's Type imported", [], kindLanguage, All),
       st ("A: its kind written with Data.Kind's `Type`, the same Core and interface", [Replace ("A.hs", "(f :: * -> *)",
           "(f :: Type -> Type)")], kindLanguage, Same ["A"]),
       st ("A: its kind written with `*` again (step 0's text)", [Replace ("A.hs", "(f :: Type -> Type)", "(f :: * -> *)")],
           kindLanguage, Same [])])]

  fun programNames () = List.map #1 programs

  (* what a name gives a module: its names, or its refusal *)
  datatype outcome = Names of string list | Error of string

  (* the index of `old` in `t`, if it is there *)
  fun indexOf (t, old) =
    let fun go i = if i + size old > size t then NONE else if String.substring (t, i, size old) = old then SOME i else go (i + 1)
    in go 0 end

  fun applyEdit (d, label) e =
    let
      fun f x = d ^ "/" ^ x
      fun isLanguage l = String.isPrefix "{-# LANGUAGE" l orelse String.isPrefix "> {-# LANGUAGE" l
      fun pragma (file, names) = (if String.isSuffix ".lhs" file then "> " else "") ^ "{-# LANGUAGE " ^ names ^ " #-}"
      fun firstLanguage (file, g) =
        let
          val ls = String.fields (fn c => c = #"\n") (read (f file))
          fun go (_, []) = fail ("hs/language/edits/" ^ label ^ ": " ^ file ^ " has no LANGUAGE pragma")
            | go (prior, l :: rest) =
                if isLanguage l then write (f file, String.concatWith "\n" (List.rev prior @ g l @ rest))
                else go (l :: prior, rest)
        in
          go ([], ls)
        end
    in
      case e of
        Add (file, names) => write (f file, pragma (file, names) ^ "\n" ^ read (f file))
      | Drop file => firstLanguage (file, fn _ => [])
      | Set (file, names) => firstLanguage (file, fn _ => [pragma (file, names)])
      | Replace (file, old, new) =>
          let val t = read (f file)
          in
            case indexOf (t, old) of
              SOME i => write (f file, String.substring (t, 0, i) ^ new ^ String.extract (t, i + size old, NONE))
            | NONE => fail ("hs/language/edits/" ^ label ^ ": " ^ file ^ " has no `" ^ old ^ "`")
          end
    end

  (* what --show-units says of each unit: its name and how *)
  fun unitsSaid text =
    List.mapPartial (fn l => if String.isPrefix "rhc: unit " l
                             then case String.tokens (fn c => c = #" " orelse c = #",") (String.extract (l, 10, NONE)) of
                                    n :: how :: _ => SOME (String.substring (n, 0, size n - 1), how)
                                  | _ => NONE
                             else NONE)
      (lines text)

  fun isLibraryUnit n = List.exists (fn c => c = #":") (String.explode (hd (String.fields (fn c => c = #"+") n)))

  fun editsOne name =
    case List.find (fn (n, _, _) => n = name) programs of
      NONE => fail ("hs/language/edits/" ^ name ^ ": no such program")
    | SOME (_, files, steps) =>
        let
          val d = out ^ "/edits/" ^ name
          fun f x = d ^ "/" ^ x
          val () = (rmTree d; mkdirs d)
          val () = List.app (fn (file, text) => (mkdirs (OS.Path.dir (f file)); write (f file, text))) files
          (* a program a step of which expects the step before's bytes
             dumps each step's interfaces and Core *)
          val pins = List.exists (fn {expect = Same _, ...} : step => true | _ => false) steps
          fun step (k, {what, edits, flags, expect} : step) =
            let
              val label = name ^ "/" ^ Int.toString k
              fun no why = fail ("hs/language/edits/" ^ label ^ " (" ^ what ^ "): " ^ why)
              val () = List.app (applyEdit (d, label)) edits
              val n = Int.toString k
              val warm = rhcIn (d, flags @ ["--store", "st", "--show-units", "Main.hs", "-o", "warm" ^ n ^ ".rbc"], f ("warm" ^ n))
              val cold = rhcIn (d, flags @ ["--no-store", "Main.hs", "-o", "cold" ^ n ^ ".rbc"], f ("cold" ^ n))
              val () =
                if pins andalso warm = 0 then
                  (ignore (rhcIn (d, flags @ ["--no-store", "--dump-iface", "Main.hs"], f ("iface" ^ n)));
                   ignore (rhcIn (d, flags @ ["--no-store", "--desugar-only", "--dump-after=desugar", "--canonical-core",
                                              "Main.hs"], f ("core" ^ n))))
                else ()
              val said = unitsSaid (read (f ("warm" ^ n ^ ".err")))
              val (lib, prog) = List.partition (fn (u, _) => isLibraryUnit u) said
              val made = sort (List.map #1 (List.filter (fn (_, how) => how <> "taken") prog))
              fun diags log = String.concatWith "\n" (List.filter (fn l => not (String.isPrefix "rhc: " l)) (lines (read log)))
            in
              if warm = 0 andalso cold = 0 then
                let val (w, c) = (bytesOf (f ("warm" ^ n ^ ".rbc")), bytesOf (f ("cold" ^ n ^ ".rbc")))
                in
                  if size w <= 12 orelse String.extract (w, 12, NONE) <> String.extract (c, 12, NONE) then
                    no "the warm compile's bytecode is not the cold compile's"
                  else ()
                end
              else if warm <> 0 andalso cold <> 0 then
                if diags (f ("warm" ^ n ^ ".err")) <> diags (f ("cold" ^ n ^ ".err")) then
                  no ("both refuse, otherwise: " ^ difference (f ("warm" ^ n ^ ".err"), f ("cold" ^ n ^ ".err")))
                else ()
              else no ("the warm compile ends with status " ^ Int.toString warm ^ " and the cold one with " ^ Int.toString cold ^
                       ": " ^ firstLine (f ("warm" ^ n ^ ".err")) ^ " / " ^ firstLine (f ("cold" ^ n ^ ".err")));
              List.app (fn (u, how) => if how = "taken" then () else no ("the library's unit " ^ u ^ " is " ^ how)) lib;
              case expect of
                All => if List.exists (fn (_, how) => how = "taken") prog then
                         no ("a unit of the program is taken from an empty store: " ^ String.concatWith ", " (List.map #1 prog))
                       else ()
              | Made us =>
                  if warm <> 0 then no ("refused: " ^ firstLine (f ("warm" ^ n ^ ".err")))
                  else if made = sort us then ()
                  else no ("the units made are " ^ String.concatWith ", " made ^ " where " ^ String.concatWith ", " (sort us) ^
                           " are expected")
              | Same us =>
                  let
                    val p = Int.toString (k - 1)
                    fun body x = String.extract (x, Int.min (12, size x), NONE)
                    fun differs (what, a, b) = if a = b then () else no (what ^ " is not the step before's")
                  in
                    if warm <> 0 then no ("refused: " ^ firstLine (f ("warm" ^ n ^ ".err")))
                    else if made <> sort us then
                      no ("the units made are " ^ String.concatWith ", " made ^ " where " ^ String.concatWith ", " (sort us) ^
                          " are expected")
                    else
                      (differs ("the bytecode", body (bytesOf (f ("warm" ^ n ^ ".rbc"))),
                                body (bytesOf (f ("warm" ^ p ^ ".rbc"))));
                       differs ("--dump-iface", read (f ("iface" ^ n ^ ".out")), read (f ("iface" ^ p ^ ".out")));
                       differs ("the Core", read (f ("core" ^ n ^ ".out")), read (f ("core" ^ p ^ ".out"))))
                  end
              | Refused => if warm = 0 then no "compiles, where it is refused" else ()
            end
        in
          ListPair.app step (List.tabulate (length steps, fn i => i), steps)
        end

  (* ---- the closed table (D4, D7) ---- *)

  fun namesJob () =
    let
      val d = out ^ "/names"
      val () = (rmTree d; mkdirs d)
      val () = write (d ^ "/Main.hs", "{-# LANGUAGE Haskell2010 #-}\nmodule Main (main) where\nmain :: IO ()\nmain = return ()\n")
      fun no why = fail ("hs/language/names: " ^ why)
      (* the names the module has under -XNAME, or its refusal *)
      fun under name =
        let
          val log = d ^ "/" ^ name
          val status = rhcIn (d, ["-X" ^ name, "--dump-ast", "--no-spans", "Main.hs"], log)
        in
          if status <> 0 then Error (read (log ^ ".err"))
          else
            case List.find (fn l => String.isPrefix "language " l) (lines (read (log ^ ".out"))) of
              SOME l => (case String.tokens Char.isSpace l of
                           [_, _, ns] => Names (String.fields (fn c => c = #",") ns)
                         | _ => Error ("its dump's language line is `" ^ l ^ "`"))
            | NONE => Error "its dump has no language line"
        end
      fun refused (name, what) =
        case under name of
          Error e => if String.isSubstring what e then () else no ("-X" ^ name ^ " is refused otherwise: " ^ e)
        | Names _ => no ("-X" ^ name ^ " is taken, where it is " ^ what)
      fun taken (name, check) =
        case under name of
          Error e => no ("-X" ^ name ^ " is refused: " ^ e)
        | Names ns => check ns
      fun has (name, c) ns = if List.exists (fn n => n = c) ns then () else no ("-X" ^ name ^ " leaves `" ^ c ^ "` off")
      fun lacks (name, c) ns = if List.exists (fn n => n = c) ns then no ("-X" ^ name ^ " leaves `" ^ c ^ "` on") else ()
      fun one l =
        case String.fields (fn c => c = #"\t") l of
          [name, _, canonical, on, off] =>
            ((case on of
                "S" => taken (name, has (name, canonical))
              | "I" => taken (name, has (name, canonical))
              | "U" => refused (name, if name = "Safe" then "whose checks rhc does not make" else "which rhc does not support")
              | _ => taken (name, fn _ => ()));
             (case off of
                "S" => taken ("No" ^ name, lacks ("No" ^ name, canonical))
              | "I" => taken ("No" ^ name, fn _ => ())
              | "U" => refused ("No" ^ name, "which rhc does not support")
              | _ => refused ("No" ^ name, "which rhc does not know")))
        | _ => no ("a row of names.tsv is not five fields: " ^ l)
      val rows = List.filter (fn l => not (String.isPrefix "#" l) andalso not (String.isPrefix "name\t" l))
                   (lines (read (fromRoot (dir ^ "/names.tsv"))))
    in
      if length rows <> 148 then no ("names.tsv has " ^ Int.toString (length rows) ^ " rows, not GHC 9.14.1's 148") else ();
      List.app one rows;
      refused ("NoSuchExtension", "which rhc does not know")
    end

  (* ---- resolution against GHC's (D5) ---- *)

  fun resolution () =
    let
      val d = out ^ "/resolution"
      val () = (rmTree d; mkdirs d)
      val sources = ["lib/language/haskell/char_sig.sml", "lib/language/haskell/char.sml",
                     "lib/language/haskell/language_sig.sml", "lib/language/haskell/language.sml",
                     "lib/language/haskell/header_sig.sml", "lib/language/haskell/header.sml",
                     "tests/hs/language/resolution.sml"]
      val rbc = d ^ "/resolution.rbc"
      val log = d ^ "/resolution.compile"
      val ran = d ^ "/resolution.out"
    in
      if exec {cmd = [fromRoot "bin/rune", "--library", "test/unit", "--library", "collections", "--library", "unicode"] @ List.map fromRoot sources @ ["-o", rbc],
               dir = NONE, stdin = "", stdout = log, stderr = log, timeout = 600} <> 0
      then fail ("hs/language/resolution: the test does not compile: " ^ firstLine log)
      else if exec {cmd = [fromRoot "bin/runevm", rbc], dir = NONE, stdin = "", stdout = ran, stderr = ran, timeout = 300} = 0
      then ()
      else fail ("hs/language/resolution: " ^ String.concatWith "; " (List.filter (fn l => not (String.isPrefix "PASS " l))
                                                                                  (lines (read ran))))
    end

  (* ---- RHC_LANGUAGE (D3, M28a) ---- *)

  (* the runner's entries whose wrappers exec bin/rune-test.rbc, bin/rune-test's
     and the others', which pass it their caller's environment (M28b) *)
  val pinnedWrappers = ["rune-test", "rune-scenarios", "rune-bench-check", "rune-matrix", "rune-suite", "rune-windows",
                        "rune-terminal", "rune-laws-hosts", "rune-doc-check"]

  (* each of pinnedWrappers' rules in the Makefile prints RHC_PIN before its
     exec, and RHC_PIN sets RHC_LANGUAGE to haskell98: a wrapper that does
     not runs its jobs under rhc's default, 2010's after G3 *)
  fun wrapperPins no =
    let
      val ls = String.fields (fn c => c = #"\n") (read (fromRoot "Makefile"))
      val pin = "RHC_PIN := RHC_LANGUAGE=haskell98\\nexport RHC_LANGUAGE\\n"
      fun targets l =
        if String.isPrefix "#" l orelse String.isPrefix "\t" l then []
        else case String.fields (fn c => c = #":") l of t :: _ :: _ => String.tokens Char.isSpace t | _ => []
      fun recipe (l :: rest) = if String.isPrefix "\t" l then l :: recipe rest else []
        | recipe [] = []
      fun rule _ [] = NONE
        | rule name (l :: rest) = if List.exists (fn t => t = "bin/" ^ name) (targets l) then SOME (recipe rest)
                                  else rule name rest
      fun check name =
        case rule name ls of
          NONE => no ("the Makefile has no rule for bin/" ^ name)
        | SOME r => if List.exists (String.isSubstring "$(RHC_PIN)exec \"$$d/runevm\"") r then ()
                    else no ("bin/" ^ name ^ "'s wrapper does not set RHC_PIN before its exec")
    in
      if List.exists (fn l => l = pin) ls then () else no ("the Makefile's RHC_PIN is not `" ^ pin ^ "`");
      List.app check pinnedWrappers
    end

  fun environmentJob () =
    let
      val d = out ^ "/environment"
      val () = (rmTree d; mkdirs d)
      val () = write (d ^ "/Main.hs", "module Main where\nmain :: IO ()\nmain = return ()\n")
      fun no why = fail ("hs/language/environment: " ^ why)
      (* bin/rhc in d, RHC_STORE unset and RHC_LANGUAGE as `v` gives it
         (NONE: unset): its status, standard output and standard error *)
      fun under (v, args, log) =
        let
          fun withLanguage e =
            let val e = unsetEnv ["RHC_STORE", "RHC_LANGUAGE"] e
            in case v of SOME x => setEnv ("RHC_LANGUAGE", x) e | NONE => e end
          val status = execEnv withLanguage
                         {cmd = [fromRoot "bin/rhc"] @ args, dir = SOME d, stdin = "", stdout = d ^ "/" ^ log ^ ".out",
                          stderr = d ^ "/" ^ log ^ ".err", timeout = 600}
        in (status, read (d ^ "/" ^ log ^ ".out"), read (d ^ "/" ^ log ^ ".err")) end
      (* the edition --dump-language gives Main, and the library's by a
         module of its own, Char or Data.Char *)
      fun edition (v, flags, log) =
        case under (v, flags @ ["--dump-language", "Main.hs"], log) of
          (0, text, _) => (case lines text of
                             l :: _ => (case String.fields (fn c => c = #"\t") l of _ :: e :: _ => e | _ => "`" ^ l ^ "`")
                           | [] => "nothing")
        | (st, _, err) => "status " ^ Int.toString st ^ ": " ^ err
      fun library (v, flags, log) =
        case under (v, flags @ ["--library-modules"], log) of
          (0, text, _) => if List.exists (fn m => m = "Data.Char") (lines text) then "Haskell2010"
                          else if List.exists (fn m => m = "Char") (lines text) then "Haskell98"
                          else "neither's"
        | (st, _, err) => "status " ^ Int.toString st ^ ": " ^ err
      fun want (what, got, expected) = if got = expected then () else no (what ^ ": " ^ got ^ ", not " ^ expected)
    in
      want ("RHC_LANGUAGE=haskell2010's edition", edition (SOME "haskell2010", [], "e2010"), "Haskell2010");
      want ("RHC_LANGUAGE=haskell2010's library", library (SOME "haskell2010", [], "l2010"), "Haskell2010");
      want ("RHC_LANGUAGE=haskell98's edition", edition (SOME "haskell98", [], "e98"), "Haskell98");
      want ("RHC_LANGUAGE=haskell98's library", library (SOME "haskell98", [], "l98"), "Haskell98");
      want ("--language=haskell98 over RHC_LANGUAGE=haskell2010, the edition",
            edition (SOME "haskell2010", ["--language=haskell98"], "f98"), "Haskell98");
      want ("--language=haskell98 over RHC_LANGUAGE=haskell2010, the library",
            library (SOME "haskell2010", ["--language=haskell98"], "fl98"), "Haskell98");
      want ("--language=haskell2010 over RHC_LANGUAGE=haskell98, the edition",
            edition (SOME "haskell98", ["--language=haskell2010"], "f2010"), "Haskell2010");
      want ("--language=haskell2010 over RHC_LANGUAGE=haskell98, the library",
            library (SOME "haskell98", ["--language=haskell2010"], "fl2010"), "Haskell2010");
      want ("an empty RHC_LANGUAGE against an unset one", edition (SOME "", [], "empty"), edition (NONE, [], "unset"));
      (case under (SOME "haskell2011", ["--dump-language", "Main.hs"], "bad") of
         (1, _, err) => if String.isSubstring "RHC_LANGUAGE takes haskell98 or haskell2010: haskell2011" err then ()
                        else no ("RHC_LANGUAGE=haskell2011 is refused otherwise: " ^ err)
       | (st, _, _) => no ("RHC_LANGUAGE=haskell2011: status " ^ Int.toString st ^ ", not 1"));
      want ("this run's RHC_LANGUAGE, bin/rune-test's wrapper's pin", env ("RHC_LANGUAGE", "unset"), "haskell98");
      wrapperPins no
    end

  (* ---- the printers (D6) ---- *)

  fun printNames () =
    let val d = fromRoot (dir ^ "/prints")
    in List.filter (fn c => isDir (d ^ "/" ^ c)) (sort (entries d)) end

  fun printOne name =
    let
      val src = fromRoot (dir ^ "/prints/" ^ name)
      val d = out ^ "/prints/" ^ name
      val () = (rmTree d; mkdirs (d ^ "/module"); mkdirs (d ^ "/print"); mkdirs (d ^ "/print-layout"))
      val file = if exists (src ^ "/Main.lhs") then "Main.lhs" else "Main.hs"
      val () = write (d ^ "/module/" ^ file, read (src ^ "/" ^ file))
      fun no why = fail ("hs/language/prints/" ^ name ^ ": " ^ why)
      fun compile (w, f) =
        rhcIn (d ^ "/" ^ w, ["--no-store", f, "-o", "../" ^ w ^ ".rbc"], d ^ "/" ^ w ^ ".compile") = 0
      fun printed view =
        let val status = rhcIn (d ^ "/module", ["--" ^ view, file], d ^ "/" ^ view ^ ".view")
        in
          if status <> 0 then (no ("--" ^ view ^ " fails: " ^ firstLine (d ^ "/" ^ view ^ ".view.err")); false)
          else (write (d ^ "/" ^ view ^ "/Main.hs", read (d ^ "/" ^ view ^ ".view.out")); true)
        end
    in
      if not (compile ("module", file)) then no ("does not compile: " ^ firstLine (d ^ "/module.compile.err"))
      else
        (List.app (fn view =>
                    if not (printed view) then ()
                    else if not (compile (view, "Main.hs")) then
                      no ("its --" ^ view ^ " does not compile: " ^ firstLine (d ^ "/" ^ view ^ ".compile.err"))
                    else if bytesOf (d ^ "/" ^ view ^ ".rbc") <> bytesOf (d ^ "/module.rbc") then
                      no ("its --" ^ view ^ " compiles to other bytes than the module")
                    else ())
          ["print", "print-layout"];
        (* the exact print, of a module that is not literate: its text *)
        if file <> "Main.hs" then ()
        else if rhcIn (d ^ "/module", ["--print-exact", file], d ^ "/print-exact.view") <> 0 then
          no ("--print-exact fails: " ^ firstLine (d ^ "/print-exact.view.err"))
        else if read (d ^ "/print-exact.view.out") <> read (src ^ "/" ^ file) then
          no "its --print-exact is not its text"
        else ())
    end

  (* ---- the tree ---- *)

  val components = ["component:rhc"]

  fun tree () =
    let
      fun tagged tags t = List.foldl (fn (tag, t) => Test.tag tag t) t tags
      val cases = List.map (fn c => Tools.job ("cases/" ^ c, ["hs-language-case", c], [], 500, 900)) (caseNames ())
      val edits = List.map (fn p => Tools.job ("edits/" ^ p, ["hs-language-edits", p], [], 600, 1800)) (programNames ())
      val prints = List.map (fn p => Tools.job ("prints/" ^ p, ["hs-language-print", p], [], 500, 900)) (printNames ())
      val names = [Tools.job ("names", ["hs-language-names"], [], 500, 1800),
                   Tools.job ("resolution", ["hs-language-resolution"], [], 500, 900),
                   Tools.job ("environment", ["hs-language-environment"], [], 500, 900)]
    in
      tagged (["hs"] @ components)
        (Test.needs ["bin/rhc"]
           (Test.describe "hs/language" (List.map (tagged ["check"]) (cases @ edits @ prints @ names))))
    end

  fun command args =
    case args of
      ["hs-language-case", name] => SOME (fn () => caseOne name)
    | ["hs-language-edits", name] => SOME (fn () => editsOne name)
    | ["hs-language-print", name] => SOME (fn () => printOne name)
    | ["hs-language-names"] => SOME namesJob
    | ["hs-language-resolution"] => SOME resolution
    | ["hs-language-environment"] => SOME environmentJob
    | _ => NONE
end
