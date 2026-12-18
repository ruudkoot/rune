(* The hosts' outputs kept (the testing-time roadmap's M5, D3 A and D6;
   docs/testing.md, Hosts): what a host produced for a test of its suite,
   the matrix's record of a Basis test (Matrix.collect) or a library test's
   build and run (LibHosts.one), kept under a key of everything that output
   depends on, so that a run whose inputs have not changed judges the kept
   output again instead of compiling and running. The judgement is never
   kept: it runs each time, on the output.

   A key is the SHA-256 of what the test names, one line each: this
   format, words (the host's configuration and version, the pin of
   scripts/fetch-hosts.sh, the limits) and files (each a name, from the
   root or from a directory of the run, and the SHA-256 of its bytes): the
   program, the suite's shared files, the harness that runs the host and,
   for xc1, Rune's Basis as the host loads it (E4.4).

   On only where RUNE_HOST_OUTPUTS names a directory (the nightly's host
   jobs, from CI's cache); Rune's own suites keep nothing (D3 A). An entry
   is a directory DIR/KEY whose files a test names; it is written whole,
   under another name first, and its time is set each time a run takes
   it, so that what a run neither took nor kept can go (the stamp of the
   jobs hosts, .github/workflows/nightly.yml). The text of a key is
   written beside the test's output (TEST.output-key, output-key, and the
   configuration's host-outputs.base.text), so that a miss can be told
   from the run before. A run notes what it did under
   RUN/host-outputs/WHAT/, a file for each test: reused, kept, refused (a
   kept output its judgement failed, run again), ran (a miss) and unkept
   (one that ran and was not kept, the file saying why). *)
structure HostOutputs =
struct
  open Sh

  val format = "rune host outputs 1"

  fun directory () =
    case OS.Process.getEnv "RUNE_HOST_OUTPUTS" of
      SOME d => if d = "" then NONE else SOME (fromRoot d)
    | NONE => NONE
  fun enabled () = isSome (directory ())

  (* the SHA-256 of a file's bytes, in hex; "missing" for none *)
  fun fileDigest path =
    let
      val input = BinIO.openIn path
      fun loop context =
        let val bytes = BinIO.inputN (input, 65536)
        in if Word8Vector.length bytes = 0 then context else loop (Sha256.updateBytes (context, bytes)) end
    in Hex.encodeString (Sha256.finish (loop Sha256.empty)) before BinIO.closeIn input end
    handle IO.Io _ => "missing" | OS.SysErr _ => "missing"

  (* a path as a key names it: from the root, or from a directory of the
     run, `base` its name there, so that a key holds from run to run *)
  fun relative bases path =
    case List.find (fn (dir, _) => String.isPrefix (dir ^ "/") path) bases of
      SOME (dir, name) => name ^ String.extract (path, size dir, NONE)
    | NONE => if String.isPrefix (root ^ "/") path then String.extract (path, size root + 1, NONE) else path

  (* the key of words and of files (a name and the path read); its text
     is written to the file `written` *)
  fun key {words, files} written =
    let val text = String.concat (format :: "\n" :: List.map (fn w => "word " ^ w ^ "\n") words
                                  @ List.map (fn (name, path) => "file " ^ name ^ " " ^ fileDigest path ^ "\n") files)
    in write (written, text); Hex.encodeString (Sha256.finish (Sha256.update (Sha256.empty, text))) end

  (* the files of a directory of the tree, every one below it, sorted *)
  fun tree dir =
    if (OS.FileSys.isLink dir handle OS.SysErr _ => false) then []
    else if isDir dir then List.concat (List.map (fn n => tree (dir ^ "/" ^ n)) (sort (entries dir)))
    else [dir]

  (* the sources that a variable of the Makefile lists, with those of the
     variables it names ($(NAME)), in their order; none where the Makefile
     has no such variable *)
  fun makeVariable name =
    let
      val ls = String.fields (fn c => c = #"\n") (read (fromRoot "Makefile"))
      fun joined (l :: rest) = if String.isSuffix "\\" l then String.substring (l, 0, size l - 1) ^ " " ^ joined rest else l
        | joined [] = ""
      fun body ls = case ls of
            [] => NONE
          | l :: rest =>
              (case String.tokens Char.isSpace (joined [l]) of
                 v :: assign :: _ => if v = name andalso (assign = ":=" orelse assign = "=") then SOME (joined (l :: rest)) else body rest
               | _ => body rest)
    in case body ls of
         NONE => []
       | SOME text =>
           List.concat (List.map (fn t =>
             if String.isPrefix "$(" t andalso String.isSuffix ")" t then makeVariable (String.substring (t, 2, size t - 3))
             else if String.isSuffix ".sml" t then [t] else [])
             (List.drop (String.tokens Char.isSpace text, 2)))
    end

  (* what runs a host, from the root: the runner's files named, those of
     variables of the Makefile (MATRIX_DEPS: bin/rune-matrix's), and the
     runner's library; NONE where a variable lists none, so that no key
     leaves out a file of the harness when the Makefile changes its form *)
  fun harness {files, variables} =
    let
      val listed = List.map makeVariable variables
      fun add (f, acc) = if List.exists (fn g => g = f) acc then acc else f :: acc
      val own = sort (List.foldl add [] (["tests/runner/sh.sml", "tests/runner/children.sml", "tests/runner/windowsdir.sml",
                                          "tests/runner/hosts.sml", "tests/runner/hostoutputs.sml"] @ files @ List.concat listed))
      val library = List.filter (fn p => String.isSuffix ".sml" p orelse String.isSuffix ".build" p) (tree (fromRoot "lib/test/runner"))
    in if List.exists null listed then NONE else SOME (List.map fromRoot own @ library) end

  (* the strings of an SML source, as they are written (escapes as
     written), outside its comments *)
  fun strings text =
    let
      val n = size text
      fun at i = if i < n then String.sub (text, i) else #"\000"
      fun code (i, acc) =
        if i >= n then List.rev acc
        else if at i = #"(" andalso at (i + 1) = #"*" then code (comment (i + 2, 1), acc)
        else if at i = #"\"" then let val j = literal (i + 1) in code (j + 1, String.substring (text, i + 1, Int.min (j, n) - i - 1) :: acc) end
        else code (i + 1, acc)
      and comment (i, 0) = i
        | comment (i, depth) =
          if i >= n then n
          else if at i = #"(" andalso at (i + 1) = #"*" then comment (i + 2, depth + 1)
          else if at i = #"*" andalso at (i + 1) = #")" then comment (i + 2, depth - 1)
          else comment (i + 1, depth)
      and literal i = if i >= n then n else if at i = #"\\" then literal (i + 2) else if at i = #"\"" then i else literal (i + 1)
    in code (0, []) end

  (* the files a program names to read, from the root: each string of its
     source that names a file or directory of the tree from the root, as a
     test runs there (every file below a directory: examples/virtual/table,
     tests/lib/unicode/); a path of two names or more, so that a word such
     as "lib" or "tests" names none, and none outside the tree (from /, or
     through ..). A path a program makes as it runs no string names: a
     library test's are its reads (LibHosts.reads) *)
  fun inTree s =
    String.isSubstring "/" s andalso not (String.isPrefix "/" s)
    andalso not (List.exists (fn n => n = "..") (String.fields (fn c => c = #"/") s))
    andalso OS.Path.mkCanonical s <> "."
  fun named source =
    let val paths = List.filter (fn s => inTree s andalso exists (fromRoot s)) (strings (read source))
    in List.concat (List.map (fn p => tree (fromRoot (OS.Path.mkCanonical p))) paths) end

  (* the version scripts/fetch-hosts.sh installs of a host (its line
     VARIABLE=${VARIABLE:-VERSION}), or the variable's value where it is
     set, as the script takes it *)
  val pins = [("mlton", "MLTON_VERSION"), ("smlnj-legacy", "SMLNJ_VERSION"), ("smlnj32", "SMLNJ_VERSION"),
              ("smlnj-dev", "SMLNJ_DEV_VERSION"), ("polyml", "POLYML_VERSION"), ("mlkit", "MLKIT_VERSION")]
  fun pin host =
    case List.find (fn (h, _) => h = host) pins of
      NONE => ""
    | SOME (_, variable) =>
        case OS.Process.getEnv variable of
          SOME v => if v = "" then pin' variable else v
        | NONE => pin' variable
  and pin' variable =
    let val prefix = variable ^ "=${" ^ variable ^ ":-"
    in case List.find (String.isPrefix prefix) (lines (read (fromRoot "scripts/fetch-hosts.sh"))) of
         SOME l => String.extract (l, size prefix, SOME (size l - size prefix - 1))
       | NONE => ""
    end

  (* the words that name a host: its pin, its program as given and as
     installed (scripts/fetch-hosts.sh's HOST-VERSION directory), MLKit's
     library, and the version it says it is *)
  fun hostWords (h : Hosts.host, version) =
    ["host " ^ #name h, "pin " ^ pin (#name h), "program " ^ #program h,
     "installed " ^ ((OS.FileSys.realPath (#program h)) handle OS.SysErr _ => "missing"),
     "library " ^ (if #name h = "mlkit" then #library h else ""), "version " ^ version]

  fun entry k = Option.map (fn d => d ^ "/" ^ k) (directory ())

  (* what a run did with a test's output, noted under the run *)
  fun noteWhy (what, name, why) =
    if not (enabled ()) then () else
      let val dir = run ^ "/host-outputs/" ^ what
          val file = dir ^ "/" ^ String.translate (fn #"/" => "__" | c => str c) name
      in (mkdirs dir; write (file, why)) handle IO.Io _ => () | OS.SysErr _ => () end
  fun note (what, name) = noteWhy (what, name, "")

  (* the entry kept under a key, with its time set to now, if there is
     one whole *)
  fun find k =
    case entry k of
      NONE => NONE
    | SOME e =>
        if not (exists (e ^ "/complete")) then NONE
        else (OS.FileSys.setTime (e, NONE) handle OS.SysErr _ => (); SOME e)

  fun copy (from, to) =
    let
      val input = BinIO.openIn from
      val bytes = BinIO.inputAll input before BinIO.closeIn input
      val output = BinIO.openOut to
    in BinIO.output (output, bytes); BinIO.closeOut output end

  (* keep files (a name in the entry and the path read) under a key: a
     directory of another name first, then renamed, so that a reader finds
     the entry whole or none; an entry there before is replaced *)
  fun keep (k, files) =
    case entry k of
      NONE => ()
    | SOME e =>
        let
          val tmp = e ^ ".tmp." ^ SysWord.toString (Posix.Process.pidToWord (Posix.ProcEnv.getpid ()))
        in
          (rmTree tmp handle OS.SysErr _ => ();
           mkdirs tmp;
           List.app (fn (name, path) => copy (path, tmp ^ "/" ^ name)) files;
           write (tmp ^ "/complete", k ^ "\n");
           if isDir e then rmTree e else ();
           OS.FileSys.rename {old = tmp, new = e})
          handle e' as IO.Io _ => (rmTree tmp handle OS.SysErr _ => (); say ("host outputs: not kept: " ^ exnText e' ^ "\n"))
               | e' as OS.SysErr _ => (rmTree tmp handle OS.SysErr _ => (); say ("host outputs: not kept: " ^ exnText e' ^ "\n"))
        end
end
