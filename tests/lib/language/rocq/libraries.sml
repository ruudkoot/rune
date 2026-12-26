(* libraries: test/unit digest language/cic language/rocq *)
(* Libraries by their logical names (lib/language/rocq, ROCQ_LIBRARIES), on the
   small files of tests/rtt/rocq/small: This requires That, and Machine Kernel. *)
structure RocqLibrariesTest =
struct
  structure N = RocqNames

  val strings = Expect.eq (fn l => String.concatWith " " (map (fn s => "\"" ^ s ^ "\"") l))

  fun bytes f =
    let val s = BinIO.openIn ("tests/rtt/rocq/small/" ^ f)
    in Byte.bytesToString (BinIO.inputAll s) before BinIO.closeIn s
    end

  (* ---- Where a library may be ---- *)

  fun files () =
    let
      val t = Names.new ()
      fun library parts = foldl (fn (s, n) => Names.str (t, n, s)) Names.anonymous parts
      fun root (d, p) = {directory = d, prefix = p}
      fun files (what, answer, roots, n) =
        strings (what, answer, fn () => RocqLibraries.files (t, map root roots, n))
      val list = library ["Stdlib", "Lists", "List"]
    in
      files ("below its directory", ["/lib/Lists/List.vo"], [("/lib", "Stdlib")], list);
      files ("a prefix of two parts", ["l/List.vo"], [("l", "Stdlib.Lists")], list);
      files ("no prefix", ["all/Stdlib/Lists/List.vo"], [("all", "")], list);
      files ("in the order of the roots", ["b/Lists/List.vo", "a/List.vo", "c/Lists/List.vo"],
             [("b", "Stdlib"), ("a", "Stdlib.Lists"), ("d", "Other"), ("c", "Stdlib")], list);
      files ("part of a part is no prefix", [], [("a", "Std"), ("b", "Stdlib.List")], list);
      files ("the whole name is no prefix", [], [("a", "Stdlib.Lists.List")], list);
      files ("a name that would leave the directory", [], [("a", "")], library ["..", "secret"]);
      files ("this directory", [], [("a", "")], library [".", "x"]);
      files ("a part with a slash", [], [("a", "")], library ["x/../../y"]);
      files ("one for Windows", [], [("a", "")], library ["C:\\x"]);
      files ("an end within a name", [], [("a", "")], library ["x\000y"]);
      files ("a part of nothing", [], [("a", "")], library ["", "x"]);
      files ("a prefix with such a part may be", ["a/x.vo"], [("a", "Mine")], library ["Mine", "x"]);
      files ("a number in the name", [], [("a", "")], Names.num (t, library ["x"], 1));
      files ("no name", [], [("a", "")], Names.anonymous)
    end

  (* ---- Visits ---- *)

  (* A visit of `f` where the files are these: the libraries in the order that
     they came in, or why it ended. *)
  fun visit (files, roots) f =
    let
      val tables as {names, ...} = RocqVo.tables {shared = true}
      val seen = ref []
      fun read f = Option.map #2 (List.find (fn (g, _) => f = g) files)
      fun each {file, library} =
        seen := file ^ " " ^ Names.toString (N.paths names, #name (RocqVo.library library)) :: !seen
    in
      RocqLibraries.visit {tables = tables, roots = roots, read = read, each = each} f;
      rev (!seen)
    end
    handle Verdict.Stop (v, why) => [Verdict.toString v ^ ": " ^ why]

  val small = [{directory = "d", prefix = "Small"}]
  fun small' f = ("d/" ^ f, bytes f)

  fun order () =
    let
      val all = map small' ["This.vo", "That.vo", "Kernel.vo", "Machine.vo"]
      fun is (what, answer, files, roots, f) = strings (what, answer, fn () => visit (files, roots) f)
    in
      is ("one that requires none", ["d/That.vo Small.That"], all, small, "d/That.vo");
      is ("the one that it requires first", ["d/That.vo Small.That", "d/This.vo Small.This"], all, small, "d/This.vo");
      is ("a file from elsewhere", ["d/Kernel.vo Small.Kernel", "x.vo Small.Machine"],
          ("x.vo", bytes "Machine.vo") :: all, small, "x.vo");
      is ("the first root that has it", ["e/That.vo Small.That", "d/This.vo Small.This"],
          ("e/That.vo", bytes "That.vo") :: all,
          [{directory = "n", prefix = "Small"}, {directory = "e", prefix = "Small"},
           {directory = "d", prefix = "Small"}],
          "d/This.vo");
      is ("no such file", ["rejected: d/None.vo: there is no such file"], all, small, "d/None.vo");
      is ("no root for it",
          ["declined: the library Small.That, which Small.This requires, is in none of the directories that are given"],
          all, [{directory = "d", prefix = "Other"}], "d/This.vo");
      is ("its file is not there",
          ["declined: the library Small.That, which Small.This requires, is in none of the directories that are given"],
          [small' "This.vo"], small, "d/This.vo");
      is ("another library in its file", ["rejected: d/That.vo has the library Small.Kernel, not Small.That"],
          [small' "This.vo", ("d/That.vo", bytes "Kernel.vo")], small, "d/This.vo");
      is ("no .vo in its file", ["rejected: d/That.vo: it is no .vo of Rocq"],
          [small' "This.vo", ("d/That.vo", "text")], small, "d/This.vo")
    end

  (* ---- Files that were changed ----

     A .vo is its header, 16 bytes, segments each with its digest, and the list
     of them. `changed f text` has `f` of each segment's name and bytes in its
     place, which has as many bytes, and the digests of these. *)

  fun number (s, at, k) =
    CharVector.foldl (fn (c, n) => n * 256 + Char.ord c) 0 (String.substring (s, at, k))

  fun changed f text =
    let
      val list = number (text, 8, 8)
      fun go (0, _, pieces) = pieces
        | go (k, at, pieces) =
            let
              val size = number (text, at, 4)
              val name = String.substring (text, at + 4, size)
              val at = at + 4 + size
              val start = number (text, at, 8) and length = number (text, at + 8, 8)
              val bytes = f (name, String.substring (text, start, length))
              val digest = Byte.bytesToString (Md5.digestString bytes)
            in
              go (k - 1, at + 32, (start, bytes ^ digest) :: (at + 16, digest) :: pieces)
            end
      fun put ((at, s), text) =
        String.substring (text, 0, at) ^ s ^ String.extract (text, at + String.size s, NONE)
    in
      foldl put text (go (number (text, list, 4), list + 4, []))
    end

  (* A text with each `a` of the pairs made its `b`, which is as long. *)
  fun replace pairs text =
    let
      val size = String.size text
      fun at i (a, _) = i + String.size a <= size andalso String.substring (text, i, String.size a) = a
      fun go (i, done) =
        if i >= size then String.concat (rev done)
        else
          case List.find (at i) pairs of
            SOME (a, b) => go (i + String.size a, b :: done)
          | NONE => go (i + 1, String.str (String.sub (text, i)) :: done)
    in
      go (0, [])
    end

  fun changes () =
    let
      fun renamed f = changed (fn (_, s) => replace [("This", "That"), ("That", "This")] s) (bytes f)
      (* `kind` is a name of the library segment, and that is what the digest is of *)
      fun other f = changed (fn (n, s) => if n = "library" then replace [("kind", "sort")] s else s) (bytes f)
      fun is (what, answer, files, f) = strings (what, answer, fn () => visit (files, small) f)
      fun compiled (a, b) =
        ["rejected: the library " ^ a ^ " was compiled with another version of " ^ b ^ " than the one that is found"]
    in
      Expect.that ("nothing changed", changed #2 (bytes "This.vo") = bytes "This.vo");
      is ("both renamed", compiled ("Small.That", "Small.This"),
          [("d/That.vo", renamed "This.vo"), ("d/This.vo", renamed "That.vo")], "d/That.vo");
      is ("the other version alone", ["d/That.vo Small.That"], [("d/That.vo", other "That.vo")], "d/That.vo");
      is ("another version than it was compiled with",
          compiled ("Small.This", "Small.That"),
          [small' "This.vo", ("d/That.vo", other "That.vo")], "d/This.vo");
      is ("two that require one another", ["rejected: the libraries Small.This and Small.That require one another"],
          [small' "This.vo", ("d/That.vo", renamed "This.vo")], "d/This.vo");
      is ("one that requires itself", ["rejected: the libraries Small.This and Small.This require one another"],
          [("d/This.vo", changed (fn (_, s) => replace [("That", "This")] s) (bytes "This.vo"))], "d/This.vo");
      (let
         (* a file that is another when it is read again *)
         val turns = ref 0
         val tables = RocqVo.tables {shared = true}
         fun read _ = (turns := !turns + 1; SOME (bytes (if !turns = 1 then "That.vo" else "Kernel.vo")))
       in
         Expect.raises ("a file that changes",
                        fn Verdict.Stop (Verdict.Rejected, "d/That.vo changed while it was read") => true | _ => false,
                        fn () => RocqLibraries.visit {tables = tables, roots = small, read = read,
                                                      each = ignore} "d/That.vo")
       end)
    end

  val suite =
    Test.describe "language/rocq/libraries"
      [Test.it "files" files, Test.it "the order of libraries" order, Test.it "files that were changed" changes]
end

structure RocqLibrariesMain = Main (struct val name = "language/rocq/libraries" val tests = RocqLibrariesTest.suite end)
val () = RocqLibrariesMain.main ()
