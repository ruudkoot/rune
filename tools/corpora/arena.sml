(* CorporaArena: the recipe `arena`, which makes the Lean Kernel Arena's
   tests from its repository.

   The arena describes each test in a file tests/NAME.yaml: an export that is
   in the repository (`file`), a Lean file to compile and the declarations of
   it to export (`leanfile`, `export-decls`), a module of a Lake project
   (`dir`, `module`), or a program that writes the export to $OUT (`dir`,
   `run`), or a whole directory of exports (`multiple`). Its own script,
   lka.py, wants elan, the network and three Python packages; this recipe
   does the same with the toolchain of the set lean-tools, and gives the same
   bytes (README.md, The arena).

   Left out are the tests that fetch another repository (`url`), which are
   sets of their own in the table, and `init` and `std`, which the set lean
   has. *)
structure CorporaArena =
struct
  structure P = CorporaProcess

  exception Description of string

  type test = {name : string, verdict : string, lines : string list}

  val libraries = ["init", "std"]

  fun field (n, v) =
    case v of
      Yaml.Map ms => Option.map #2 (List.find (fn (Yaml.String k, _) => k = n | _ => false) ms)
    | _ => NONE
  fun text (n, v) =
    case field (n, v) of
      SOME (Yaml.String s) => SOME s
    | NONE => NONE
    | SOME _ => raise Description ("\"" ^ n ^ "\" is not a string")
  fun flag (n, v) = case field (n, v) of SOME (Yaml.Bool b) => b | _ => false
  fun texts (n, v) =
    case field (n, v) of
      NONE => []
    | SOME (Yaml.Seq vs) => List.map (fn Yaml.String s => s | _ => raise Description ("\"" ^ n ^ "\" holds something other than strings")) vs
    | SOME _ => raise Description ("\"" ^ n ^ "\" is not a list")

  (* a path of the repository, as a word of the shell *)
  fun inRepository p =
    if CorporaTable.plainPath p then "/work/arena/" ^ p else raise Description ("the path " ^ p)

  (* A test that imports all of Lean maps 1.9 GB of compiled files. Where the
     memory for them is short, a disk gives them a page at a time, which took
     up to fourteen minutes a test; read in order first, they are there in
     seconds, and at once where they are in memory. *)
  val readLibraries = "if grep -q 'import Lean' Test.lean; then find /sets/lean-tools/lib/lean -name '*.olean*' -exec cat {} + > /dev/null; fi"

  (* The test that a description makes, as lines for a shell that starts in
     an empty directory; NONE for one that the recipe leaves out. A name in
     `export-decls` that is not there ends the exporter, instead of a message
     and a success, with LEAN_ABORT_ON_PANIC. *)
  fun test (name, v) : test option =
    if isSome (field ("url", v)) orelse List.exists (fn l => l = name) libraries then NONE
    else
      let
        val () = if CorporaTable.plainPath name then () else raise Description "its name"
        val verdict =
          if flag ("multiple", v) then ""
          else case text ("outcome", v) of
                 SOME "accept" => "good"
               | SOME "reject" => "bad"
               | SOME "either" => "either"
               | _ => raise Description "\"outcome\" is not accept, reject or either"
        val out = "$OUT/tests/" ^ (if verdict = "" then "" else verdict ^ "/" ^ name ^ ".ndjson")
        val decls = case texts ("export-decls", v) of [] => "" | ds => " -- " ^ String.concatWith " " (List.map Sh.quote ds)
        fun project dir = ["cp -r " ^ inRepository dir ^ " project", "cd project"]
        val pre = case text ("pre-build", v) of SOME s => [s] | NONE => []
        val lines =
          case (text ("file", v), text ("leanfile", v), text ("module", v), text ("run", v), text ("dir", v)) of
            (SOME f, NONE, NONE, NONE, NONE) => ["cp " ^ inRepository f ^ " \"" ^ out ^ "\""]
          | (NONE, SOME f, NONE, NONE, NONE) =>
              ["cp " ^ inRepository f ^ " Test.lean", "export LEAN_ABORT_ON_PANIC=1", readLibraries, "lean -o Test.olean Test.lean",
               readLibraries, "LEAN_PATH=. leanexport Test" ^ decls ^ " > \"" ^ out ^ "\""]
          | (NONE, NONE, SOME m, NONE, SOME d) =>
              project d @ pre
              @ ["lake build " ^ Sh.quote m, "LEAN_ABORT_ON_PANIC=1 lake env leanexport " ^ Sh.quote m ^ decls ^ " > \"" ^ out ^ "\""]
          | (NONE, NONE, NONE, SOME r, SOME d) =>
              if verdict <> "" then project d @ pre @ ["export OUT=\"" ^ out ^ "\"", r]
              else
                (* it writes good/, bad/ and either/ in $OUT, with a description beside each export *)
                project d @ pre
                @ ["TESTS=$OUT/tests", "export OUT=$PWD/made", "mkdir made", r, "cd made",
                   "find . -name '*.ndjson' | while read -r f; do",
                   "  mkdir -p \"$TESTS/${f%/*}/" ^ name ^ "\"",
                   "  mv \"$f\" \"$TESTS/${f%/*}/" ^ name ^ "/${f##*/}\"",
                   "done"]
          | _ => raise Description "it is of no kind that the recipe knows"
      in SOME {name = name, verdict = verdict, lines = lines} end

  (* the descriptions under a directory, by name, in order *)
  fun descriptions dir =
    let
      fun strip f = String.substring (f, 0, size f - size ".yaml")
    in
      List.map (fn f => (strip f, Yaml.parse (FileIo.readText (dir ^ "/" ^ f))
                                  handle YamlPos.YamlError _ => raise Description (f ^ " is not YAML that can be read")))
               (List.filter (String.isSuffix ".yaml") (CorporaOutputs.filesUnder dir))
    end

  fun number n = StringCvt.padLeft #"0" 3 (Int.toString n)

  (* Write a script for each test and the one that runs them all, JOBS at a
     time, and return the lines that start it. REPOSITORY is the arena's
     checkout, SCRIPTS the directory of /scripts. *)
  fun make {repository, scripts} =
    let
      val tests =
        List.mapPartial (fn (n, v) => test (n, v) handle Description why => P.fail ("the arena's tests/" ^ n ^ ".yaml: " ^ why))
                        (descriptions (repository ^ "/tests"))
        handle Description why => P.fail ("the arena's tests/" ^ why)
      val dir = scripts ^ "/arena"
      val () = Sh.mkdirs dir
      fun write (n, {name, verdict, lines} : test) =
        Sh.write (dir ^ "/" ^ number n,
                  String.concat (List.map (fn l => l ^ "\n")
                    (["# " ^ name, "mkdir -p /work/tests/" ^ number n, "cd /work/tests/" ^ number n]
                     @ (if verdict = "" then [] else ["mkdir -p \"$OUT/tests/" ^ OS.Path.dir (verdict ^ "/" ^ name) ^ "\""])
                     @ lines)))
    in
      ListPair.app write (List.tabulate (length tests, fn n => n), tests);
      ["ls /scripts/arena | xargs -P \"$JOBS\" -I '{}' sh -eu '/scripts/arena/{}'",
       (* what the arena's archive leaves out: a test without a verdict, and
          one of more than 10 MiB *)
       "cd \"$OUT/tests\"",
       "{ find either -name '*.ndjson'; find good bad -name '*.ndjson' -size +10485760c; } | while read -r f; do",
       "  mkdir -p \"$OUT/more/${f%/*}\"",
       "  mv \"$f\" \"$OUT/more/$f\"",
       "done",
       "find . -type d -empty -delete"]
    end
end
