(* The tests of the corpora (tools/corpora/README.md; docs/testing.md, The
   corpora of rtt): the table and the arena's tests in the repository, what a
   test without its corpus is told, the command bin/rune-corpora on small
   sources of its own, and, where they are, the corpora themselves. *)
structure CorporaChecks =
struct
  open Sh
  structure T = CorporaTable

  fun fail why = say ("FAIL " ^ why ^ "\n")
  fun need (ok, why) = if ok then () else fail why

  fun sha256 text = Hex.encode (Sha256.digestString text)
  fun bytesOf f = Byte.bytesToString (FileIo.readBytes f)

  (* ---- the table, and the arena's tests in the repository ---- *)

  val arena = "tests/rtt/arena"

  fun filesUnder dir =
    let fun go rel = List.concat (List.map (fn n => let val r = if rel = "" then n else rel ^ "/" ^ n
                                                    in if isDir (dir ^ "/" ^ r) then go r else [r] end) (entries (dir ^ "/" ^ rel)))
    in sort (go "") end

  (* path, size and SHA-256 of the arena's 400 small tests, and of the 66 that
     larger.tsv lists *)
  fun small () = List.map (fn f => let val text = bytesOf (fromRoot arena ^ "/" ^ f) in (f, size text, sha256 text) end)
                          (List.filter (String.isSuffix ".ndjson") (filesUnder (fromRoot arena)))
  fun larger () =
    List.mapPartial (fn l => if String.isPrefix "#" l then NONE
                             else case String.fields (fn c => c = #"\t") l of
                                    [f, n, sha] => SOME (f, valOf (Int.fromString n), sha)
                                  | _ => (fail (arena ^ "/larger.tsv: " ^ l); NONE))
                    (lines (read (fromRoot arena ^ "/larger.tsv")))

  fun table () =
    let
      val t = Corpora.table ()
      val set = T.get t "arena"
      val out = case List.find (fn out : T.output => #path out = "tests") (#outputs set) of SOME out => out | NONE => raise Fail "the set arena has no tests"
      val here = small () and rest = larger ()
      val all = sortBy (fn ((a, _, _), (b, _, _)) => a < b) (here @ rest)
      val bytes = List.foldl (fn ((_, n, _), sum) => IntInf.+ (IntInf.fromInt n, sum)) (IntInf.fromInt 0) all
      val limit = 102400
    in
      List.app (fn (f, n, _) => need (n <= limit, f ^ " has more than " ^ Int.toString limit ^ " bytes and belongs in larger.tsv")) here;
      List.app (fn (f, n, _) => need (n > limit, f ^ " has no more than " ^ Int.toString limit ^ " bytes and belongs in the repository")) rest;
      List.app (fn (f, _, _) => need (String.isPrefix "good/" f orelse String.isPrefix "bad/" f, f ^ " has no verdict")) all;
      need (length all = getOpt (#files out, 0) andalso SOME bytes = #bytes out
            andalso SOME (sha256 (String.concat (List.map (fn (f, _, sha) => sha ^ "  " ^ f ^ "\n") all))) = #sha256 out,
            arena ^ " and its larger.tsv are not the tests of the table's set arena: a file of theirs was changed, added or lost")
    end

  (* a table of one source and one set, with a member of either changed *)
  fun example (source, set) =
    let
      fun members given = List.filter (fn (n, _) => not (List.exists (fn (m, _) => m = n) given))
      val sha = CharVector.tabulate (64, fn _ => #"a")
      fun set' given = Json.Object (given @ members given
        [("name", Json.String "s"), ("what", Json.String "a set"), ("sources", Json.Array [Json.String "a"]), ("memory", Json.String "1G"),
         ("disk", Json.int 1), ("minutes", Json.int 1), ("build", Json.Array [Json.String "true"]),
         ("outputs", Json.Array [Json.Object [("path", Json.String "o"), ("what", Json.String "an output")]])])
      val source' = Json.Object (source @ members source
        [("what", Json.String "a source"), ("url", Json.String "https://example.org/a"), ("licence", Json.String "none"),
         ("file", Json.String "a.tar"), ("bytes", Json.int 3), ("sha256", Json.String sha)])
    in Json.encode (Json.Object [("sources", Json.Object [("a", source')]), ("needs", Json.Object []), ("sets", Json.Array [set' set])]) end

  (* what is wrong with a table is refused by name *)
  fun refusals () =
    let
      fun refused (label, text, message) =
        (ignore (T.parse text); fail (label ^ " is accepted"))
        handle T.Table why => need (String.isSubstring message why, label ^ ": the message is \"" ^ why ^ "\", without \"" ^ message ^ "\"")
      val str = Json.String
      fun outputs v = [("outputs", Json.Array [Json.Object v])]
      val sha = str (CharVector.tabulate (64, fn _ => #"b"))
    in
      (ignore (T.parse (example ([], []))) handle T.Table why => fail ("the example is refused: " ^ why));
      refused ("text that is not JSON", "{", "");
      refused ("a short checksum", example ([("sha256", str "abc")], []), "is not a SHA-256");
      refused ("a source over http", example ([("url", str "http://example.org/a")], []), "not https");
      refused ("a file outside the store", example ([("file", str "../a")], []), "not one plain word");
      refused ("a branch for a commit", example ([("commit", str "main"), ("sha256", Json.Null)], []), "a \"commit\" or a \"sha256\"");
      refused ("a source that is not there", example ([], [("sources", Json.Array [str "b"])]), "names the source b");
      refused ("a set that needs itself", example ([], [("sets", Json.Array [str "s"])]), "names the set s");
      refused ("a memory without a unit", example ([], [("memory", str "3")]), "is not a size");
      refused ("a set without outputs", example ([], [("outputs", Json.Array [])]), "no output");
      refused ("an output outside the set", example ([], outputs [("path", str "../o"), ("what", str "")]), "not a plain one");
      refused ("a checksum without a size", example ([], outputs [("path", str "o"), ("what", str ""), ("sha256", sha)]), "go together")
    end

  (* ---- what a test without its corpus is told ---- *)

  (* Every state of a set's directory, in a prefix of this test's own, and the
     runner's words for a test that requires it. *)
  fun absent () =
    let
      val dir = run ^ "/corpora-absent"
      val () = (rmTree dir; mkdirs dir)
      val t = T.parse (example ([], [("outputs", Json.Array [Json.Object
                [("path", Json.String "o"), ("what", Json.String "an output"), ("bytes", Json.int 3), ("sha256", Json.String (sha256 "abc"))]])]))
      val s = T.get t "s"
      fun state (label, expected) =
        case (T.state t (dir, s), expected) of
          (T.Ready _, NONE) => ()
        | (T.Absent why, SOME text) => need (String.isSubstring text why, label ^ ": \"" ^ why ^ "\" does not say \"" ^ text ^ "\"")
        | (T.Ready _, SOME _) => fail (label ^ ": the set is taken as here")
        | (T.Absent why, NONE) => fail (label ^ ": the set is not taken as here: " ^ why)
      fun receipt (k, sha) = write (dir ^ "/s/receipt.json", T.receiptText (k, [{path = "o", files = 1, bytes = IntInf.fromInt 3, sha256 = sha}]))
      val () = state ("no directory", SOME "is not in")
      val () = mkdirs (dir ^ "/s")
      val () = state ("no receipt", SOME "no receipt")
      val () = receipt (sha256 "another table", sha256 "abc")
      val () = state ("other pins", SOME "other pins")
      val () = receipt (T.key t s, sha256 "abd")
      val () = state ("other checksums", SOME "other checksums")
      val () = receipt (T.key t s, sha256 "abc")
      val () = state ("no output", SOME "is missing")
      val () = write (dir ^ "/s/o", "abc")
      val () = state ("a set that is here", NONE)
    in () end

  (* What the runner says of a test whose corpus is not here: the probe of its
     capability, and the reason it is skipped for. The runner lists every test
     that there is for the second, 8 s of CPU. *)
  fun skipped () =
    let
      val dir = run ^ "/corpora-skipped"
      val () = (rmTree dir; mkdirs dir)
      fun told arguments =
        let val out = dir ^ "/told"
            val status = Children.exec Subprocess.unlimited (setEnv ("RUNE_CORPORA", dir ^ "/nothing"))
                           {cmd = fromRoot "bin/rune-test" :: arguments, dir = SOME root, stdin = "", stdout = out, stderr = out, timeout = 120}
        in (status, read out) end
      val (status, text) = told ["corpus", "lean"]
      val () = need (status = 1 andalso String.isSubstring "the corpus lean is not in" text
                     andalso String.isSubstring "make corpora CORPORA=lean" text, "bin/rune-test corpus lean says: " ^ text)
      val (_, text) = told ["doctor", "rtt/corpora/arena"]
      val () = need (String.isSubstring "corpus:arena" text andalso String.isSubstring "run: make corpora CORPORA=arena" text,
                     "bin/rune-test doctor rtt/corpora/arena says: " ^ text)
    in () end

  (* ---- the command, on sources of its own ---- *)

  (* A directory with an archive, a repository of one commit and a table of
     them, and the command run with it. *)
  fun fixture label =
    let
      val dir = run ^ "/corpora-" ^ label
      val () = (rmTree dir; mkdirs (dir ^ "/given"))
      fun quietly envf cmd =
        let val status = Children.exec Subprocess.unlimited envf {cmd = cmd, dir = SOME dir, stdin = "", stdout = dir ^ "/log", stderr = dir ^ "/log", timeout = 60}
        in if status = 0 then () else raise Fail (String.concatWith " " cmd ^ ": " ^ read (dir ^ "/log")) end
      val text = "the archive\n"
      val () = write (dir ^ "/given/another-name", text)
      val repository = dir ^ "/given/clone"
      val git = quietly (setEnv ("GIT_CONFIG_GLOBAL", "/dev/null") o setEnv ("GIT_CONFIG_NOSYSTEM", "1") o unsetEnv ["GIT_DIR", "GIT_WORK_TREE", "GIT_INDEX_FILE"])
      val () = git ["git", "init", "-q", repository]
      val () = write (repository ^ "/a.txt", "committed\n")
      val () = git ["git", "-C", repository, "add", "a.txt"]
      val () = git ["git", "-C", repository, "-c", "user.name=t", "-c", "user.email=t@example.org", "commit", "-q", "-m", "one"]
      val () = git ["git", "-C", repository, "rev-parse", "HEAD"]
      val commit = trim (read (dir ^ "/log"))
      val str = Json.String
      fun source fields = Json.Object ([("what", str "a source"), ("licence", str "none")] @ fields)
      fun archive sha = source [("url", str ("file://" ^ dir ^ "/given/another-name")), ("file", str "a.txt"), ("bytes", Json.int (size text)), ("sha256", str sha)]
      val repository' = source [("url", str ("file://" ^ repository)), ("commit", str commit)]
      (* a set of one output, the file `o`, that the shell lines BUILD write *)
      fun set {name, sources, sets, network, build, wanted, needs} =
        Json.Object
          [("name", str name), ("what", str ("the set " ^ name)), ("sources", Json.Array (List.map str sources)), ("sets", Json.Array (List.map str sets)),
           ("needs", Json.Array (List.map str needs)), ("memory", str "200M"), ("disk", Json.int 1), ("minutes", Json.int 1),
           ("network", Json.Array (List.map str network)), ("build", Json.Array (List.map str build)),
           ("outputs", Json.Array [Json.Object ([("path", str "o"), ("what", str "")]
              @ (case wanted of NONE => [] | SOME w => [("bytes", Json.int (size w)), ("sha256", str (sha256 w))]))])]
      fun table (sources, sets) =
        write (dir ^ "/table.json",
               Json.encode (Json.Object [("sources", Json.Object sources),
                                         ("needs", Json.Object [("nothing", Json.Object [("probe", str "false"), ("hint", str "install nothing")])]),
                                         ("sets", Json.Array sets)]))
      fun command envf prefix arguments =
        let
          val out = dir ^ "/out"
          val status = Children.exec Subprocess.unlimited envf
                         {cmd = [fromRoot "bin/rune-corpora", "--table", dir ^ "/table.json", "--prefix", dir ^ "/" ^ prefix] @ arguments,
                          dir = SOME root, stdin = "", stdout = out, stderr = out, timeout = 120}
        in (status, read out) end
    in {dir = dir, text = text, archive = archive, repository = repository', set = set, table = table, command = command} end

  fun says (label, (status, text), expected, parts) =
    (need (status = expected, label ^ ": status " ^ Int.toString status ^ ", not " ^ Int.toString expected ^ ": " ^ text);
     List.app (fn p => need (String.isSubstring p text, label ^ ": it does not say \"" ^ p ^ "\": " ^ text)) parts)

  (* The command without its sandbox: sources by checksum and commit from a
     directory, what it refuses, and that it stops where bwrap is not. *)
  fun fetching () =
    let
      val {dir, text, archive, repository, set, table, command} = fixture "fetching"
      val good = sha256 text
      val one = set {name = "one", sources = ["a", "r"], sets = [], network = [], build = ["true"], wanted = NONE, needs = []}
      val plain = fn e => e
      val () = table ([("a", archive good), ("r", repository)], [one])
      val () = says ("a source that is not here", command plain "p" ["--offline", "fetch", "one"], 1, ["--offline forbids"])
      val () = says ("sources by their checksums", command plain "p" ["--offline", "--archives", dir ^ "/given", "fetch", "one"], 0,
                     ["another-name has its checksum", "clone has its commit"])
      val () = need (read (dir ^ "/p/sources/a.txt") = text andalso exists (dir ^ "/given/another-name"), "the archive was not kept in both places")
      val () = says ("sources that are here", command plain "p" ["--offline", "fetch", "one"], 0, [])
      val () = need (List.all (fn n => not (String.isPrefix ".making-" n)) (entries (dir ^ "/p")), "a private directory was left behind")
      val () = write (dir ^ "/p/sources/a.txt", "changed\n")
      val () = says ("an archive that was changed", command plain "p" ["--offline", "fetch", "one"], 1, ["does not have the checksum"])
      val () = table ([("a", archive (sha256 "other bytes")), ("r", repository)], [one])
      val () = says ("an archive of other bytes", command plain "q" ["--offline", "--archives", dir ^ "/given", "fetch", "one"], 1, ["--offline forbids"])
      val () = says ("a set that the table does not have", command plain "p" ["make", "two"], 1, ["the table has no set two", "its sets: one"])
      val () = says ("a command that is not one", command plain "p" ["mke", "one"], 1, ["usage: rune-corpora"])
      val () = says ("the list", command plain "p" [], 0, ["one", "the set one"])
      val () = says ("the path of a set that is not here", command plain "p" ["path", "one"], 1, ["is not in", "make corpora CORPORA=one"])
      (* a PATH of links to what the wrapper and the command use, without bwrap *)
      val bin = dir ^ "/bin"
      val () = mkdirs bin
      val () = List.app (fn n => case List.find exists ["/usr/bin/" ^ n, "/bin/" ^ n] of
                                   SOME p => Posix.FileSys.symlink {old = p, new = bin ^ "/" ^ n} | NONE => ()) ["sh", "dirname", "chmod", "rm"]
      val () = says ("no bwrap", command (setEnv ("PATH", bin)) "p" ["make", "one"], 1, ["bwrap is not on this machine", "install bubblewrap"])
    in () end

  (* What runs in the sandbox, and what becomes of it. *)
  fun sandbox () =
    let
      val {dir, text, archive, repository, set, table, command} = fixture "sandbox"
      val sources = [("a", archive (sha256 text)), ("r", repository)]
      val plain = setEnv ("RUNE_CORPORA_SECRET", "secret")
      (* the network of this process, by its namespace: a build has another *)
      val namespace = OS.FileSys.readLink "/proc/self/ns/net"
      fun refused line = "if " ^ line ^ " 2> /dev/null; then echo 'the sandbox lets it: " ^ line ^ "'; exit 1; fi"
      val network = ["test \"$(readlink /proc/self/ns/net)\" = '" ^ namespace ^ "'", "test ! -e " ^ quote root]
      val first =
        ["test ! -e " ^ quote root, "test ! -e /home", "test -z \"${RUNE_CORPORA_SECRET:-}\"", "test ! -e /etc/passwd",
         "test \"$(readlink /proc/self/ns/net)\" != '" ^ namespace ^ "'", "test \"$PWD\" = /work", "test \"$OUT\" = /sets/one", "test \"$JOBS\" = 2",
         refused "touch /usr/planted", refused "touch /sources/a.txt", refused "touch /scripts/planted",
         "cat /sources/a.txt r/a.txt > $OUT/o", "test \"$(git -C r remote get-url origin)\" = 'file://" ^ dir ^ "/given/clone'",
         "mkdir closed", "touch closed/file", "chmod 500 closed"]
      val second = [refused "touch /sets/one/planted", "cat /sets/one/o /sets/one/o > $OUT/o"]
      val made = text ^ "committed\n"
      fun sets (build, wanted) =
        [set {name = "one", sources = ["a", "r"], sets = [], network = network, build = build, wanted = wanted, needs = []},
         set {name = "two", sources = [], sets = ["one"], network = [], build = second, wanted = SOME (made ^ made), needs = []},
         set {name = "three", sources = [], sets = [], network = [], build = ["exit 3"], wanted = NONE, needs = []},
         set {name = "four", sources = [], sets = [], network = [], build = ["true"], wanted = NONE, needs = ["nothing"]},
         (* twice the memory that the table gives every set *)
         set {name = "five", sources = [], sets = [], network = [], build = ["head -c 400000000 /dev/zero | tail -c 400000000 > /dev/null", "exit 4"],
              wanted = NONE, needs = []}]
      fun clean prefix = need (List.all (fn n => not (String.isPrefix ".making-" n)) (entries (dir ^ "/" ^ prefix)), "a private directory was left behind in " ^ prefix)
      val () = table (sources, sets (first, SOME made))
      val () = says ("two sets", command plain "p" ["--jobs", "2", "make", "two"], 0, ["one: made in", "two: made in"])
      val () = clean "p"
      val () = need (read (dir ^ "/p/one/o") = made andalso read (dir ^ "/p/two/o") = made ^ made, "the outputs are not those of the build")
      val () = says ("sets that are here", command plain "p" ["--offline", "make", "two"], 0, ["one: here already", "two: here already"])
      val () = says ("a set's path", command plain "p" ["path", "two"], 0, [dir ^ "/p/two\n"])
      val () = says ("sets read again", command plain "p" ["verify"], 0, [sha256 made])
      val () = write (dir ^ "/p/one/o", made ^ "x")
      val () = says ("a set that was changed", command plain "p" ["verify", "one"], 1, ["NOT what was built"])
      (* the same sources in a directory of another name give the same bytes *)
      val () = says ("another directory", command plain "a-longer-name" ["--jobs", "2", "make", "two"], 0, [sha256 (made ^ made)])
      val () = need (read (dir ^ "/a-longer-name/two/SHA256SUMS") = read (dir ^ "/p/two/SHA256SUMS"), "the two builds have other checksums")
      val () = says ("a build that fetches", command plain "offline" ["--offline", "--archives", dir ^ "/given", "make", "one"], 1, ["--offline forbids it"])
      (* what a build does wrong *)
      val () = says ("a build that fails", command plain "p" ["make", "three"], 1, ["three: build failed with status 3", "logs/three.log"])
      val () = need (not (exists (dir ^ "/p/three")), "a build that failed was kept")
      val greedy = command plain "p" ["make", "five"]
      val () = says ("a build that needs more memory", greedy, 1,
                     [if String.isSubstring "nothing caps the build's memory" (#2 greedy) then "status 4" else "more than the table's 200M of memory"])
      val () = says ("a program that is missing", command plain "p" ["make", "four"], 1, ["nothing is missing: install nothing"])
      val () = table (sources, sets (["echo other > $OUT/o"], SOME made))
      val () = says ("a set of other commands", command plain "p" ["path", "one"], 1, ["made from other pins"])
      val () = says ("an output that is not the table's", command plain "p" ["make", "one"], 1, ["is not what the table pins", sha256 "other\n"])
      val () = need (read (dir ^ "/p/one/o") = made ^ "x", "a build that was refused took the place of the one that was there")
      val () = table (sources, sets (["echo other > $OUT/o"], SOME "other\n"))
      val () = says ("a set made again", command plain "p" ["make", "one"], 0, ["one: made in"])
      val () = need (read (dir ^ "/p/one/o") = "other\n", "the set was not made again")
      (* a run that was killed: its directory goes, this process's stays *)
      val pid = SysWord.fmt StringCvt.DEC (Posix.Process.pidToWord (Posix.ProcEnv.getpid ()))
      val () = List.app (fn d => mkdirs (dir ^ "/p/" ^ d)) [".making-one-99999999", ".making-one-" ^ pid]
      val () = says ("a run that was killed", command plain "p" ["make", "three"], 1, ["removing what a run that was stopped left"])
      val () = need (not (exists (dir ^ "/p/.making-one-99999999")) andalso exists (dir ^ "/p/.making-one-" ^ pid),
                     "the wrong one of a killed run's directory and a running one's was removed")
      val () = rmTree (dir ^ "/p/.making-one-" ^ pid)
      val () = clean "p"
    in () end

  (* ---- the corpora ---- *)

  (* the files of the repository are the corpus's, byte for byte, and
     larger.tsv says of the rest what they are *)
  fun arenaCorpus () =
    case Corpora.find "arena" of
      Corpora.Absent why => fail why
    | Corpora.Found dir =>
        let
          val tests = dir ^ "/tests"
          val here = small () and rest = larger ()
          fun same (f, _, sha) = need (exists (tests ^ "/" ^ f) andalso sha256 (bytesOf (tests ^ "/" ^ f)) = sha, f ^ " is not the corpus's")
        in
          List.app same here;
          List.app (fn (f, n, _) => need (exists (tests ^ "/" ^ f) andalso OS.FileSys.fileSize (tests ^ "/" ^ f) = Position.fromInt n, f ^ " has another size in the corpus")) rest;
          need (sort (List.map #1 (here @ rest)) = List.filter (String.isSuffix ".ndjson") (filesUnder tests), "the corpus has other files")
        end

  (* ---- the inventory ---- *)

  fun job (name, args, needs, memory, seconds) =
    Test.needs needs
      (Test.it name {program = fromRoot "bin/rune-test", args = fromRoot "bin/rune-test" :: args, env = NONE, dir = SOME ".", stdin = NONE,
                     timeout = Time.fromSeconds seconds, cap = 0, cpus = 1, memory = memory, pools = [], exclusive = false, after = [],
                     judge = failLines} : Run.command Test.tree)
  fun tagged tags t = List.foldl (fn (tag, t) => Test.tag tag t) t tags
  val campaign = tagged ["nightly", "campaign-only"]

  (* rtt/corpora/verify/SET reads a set that is here, a gigabyte or more, and
     compares it with the table: every set that the table has checksums of *)
  fun verify () =
    List.mapPartial (fn s : T.set =>
        if T.pinned s then
          SOME (Test.tag "measure" (Corpora.requires (#name s) (Test.needs ["bin/rune-corpora"]
            (Test.it (#name s) {program = fromRoot "bin/rune-corpora", args = [fromRoot "bin/rune-corpora", "verify", #name s], env = NONE, dir = SOME ".",
                                stdin = NONE, timeout = Time.fromSeconds 900, cap = 0, cpus = 1, memory = 500, pools = [], exclusive = false,
                                after = [], judge = Run.exitZero} : Run.command Test.tree))))
        else NONE) (#sets (Corpora.table ()))
    handle T.Table _ => []

  fun tree () =
    Components.tag ["rtt"] (tagged ["test-rtt"] (Test.describe "rtt/corpora"
      [campaign (job ("table", ["corpora-table"], [], 300, 60)),
       campaign (job ("absent", ["corpora-absent"], [], 300, 60)),
       campaign (job ("skipped", ["corpora-skipped"], [], 500, 300)),
       campaign (job ("fetching", ["corpora-fetching"], ["bin/rune-corpora"], 300, 120)),
       campaign (Test.requires ["bwrap"] (job ("sandbox", ["corpora-sandbox"], ["bin/rune-corpora"], 500, 300))),
       campaign (Corpora.requires "arena" (job ("arena", ["corpora-arena"], [], 500, 120))),
       Test.describe "verify" (verify ())]))

  val capabilities =
    [{name = "bwrap", probe = "bwrap --unshare-all --ro-bind / / true",
      hint = "install bubblewrap (apt, dnf, pacman: bubblewrap), on a Linux that lets a user make namespaces"}]
    @ Corpora.capabilities ()

  fun command ["corpora-table"] = SOME (fn () => (table (); refusals ()))
    | command ["corpora-absent"] = SOME absent
    | command ["corpora-skipped"] = SOME skipped
    | command ["corpora-fetching"] = SOME fetching
    | command ["corpora-sandbox"] = SOME sandbox
    | command ["corpora-arena"] = SOME arenaCorpus
    | command ["corpus", name] = SOME (fn () => Corpora.main name)
    | command _ = NONE
end
