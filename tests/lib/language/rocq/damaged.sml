(* libraries: test/unit digest language/cic language/rocq *)
(* Files that are no .vo of the version that is read, or no longer what Rocq
   wrote: each is refused with a verdict, and those whose digests were made
   right again are refused or read. *)
structure RocqDamagedTest =
struct
  fun bytes f =
    let val s = BinIO.openIn ("tests/rtt/rocq/small/" ^ f)
    in Byte.bytesToString (BinIO.inputAll s) before BinIO.closeIn s
    end

  (* What becomes of a file: `read`, with every proof, or the verdict and why. *)
  fun answer text =
    let
      val tables = RocqVo.tables {shared = false}
      val file = RocqVo.read (tables, {name = "f", text = text})
    in
      ignore (List.tabulate (RocqVo.proofs file, fn i => RocqVo.proof (file, i)));
      "read"
    end
    handle Verdict.Stop (v, why) => Verdict.toString v ^ ": " ^ why

  fun is (what, a, text) = Expect.eq (fn s => s) (what, a, fn () => answer (text ()))

  (* The text with these bytes from `i` on. *)
  fun put (text, i, s) = String.substring (text, 0, i) ^ s ^ String.extract (text, i + String.size s, NONE)

  (* `k` bytes, the highest first. *)
  fun big (k, n) = CharVector.tabulate (k, fn i => Char.chr (Word64.toInt (Word64.andb (0wxFF,
    Word64.>> (n, Word.fromInt (8 * (k - 1 - i)))))))
  fun number (s, at, k) = CharVector.foldl (fn (c, n) => n * 256 + Char.ord c) 0 (String.substring (s, at, k))

  (* The segments as the list at the end has them: where each entry is, and where
     its place, its length and its digest are written. *)
  fun entries text =
    let
      fun go (0, _) = []
        | go (k, at) =
            let val size = number (text, at, 4) val fields = at + 4 + size
            in
              {name = String.substring (text, at + 4, size), at = at, fields = fields,
               start = number (text, fields, 8), length = number (text, fields + 8, 8)} :: go (k - 1, fields + 32)
            end
      val list = number (text, 8, 8)
    in
      go (number (text, list, 4), list + 4)
    end

  (* The text with the digests of the segments that its list has. *)
  fun signed text =
    foldl (fn ({fields, start, length, ...}, t) =>
             let val d = Byte.bytesToString (Md5.digestString (String.substring (t, start, length)))
             in put (put (t, start + length, d), fields + 16, d)
             end)
          text (entries text)

  fun entry (text, name) = valOf (List.find (fn e => #name e = name) (entries text))

  fun versions () =
    let
      val that = bytes "That.vo"
      fun by v = put (that, 4, big (4, v))
      fun declined r = "declined: f: it was written by Rocq " ^ r ^ ", and this reads those of Rocq 9.3.1 (90301) alone"
    in
      is ("as it is", "read", fn () => that);
      is ("Rocq 9.3.0's", declined "9.3.0 (90300)", fn () => by 0w90300);
      is ("Rocq 9.2's", declined "9.2.0 (90200)", fn () => by 0w90200);
      is ("the next", declined "9.3.2 (90302)", fn () => by 0w90302);
      is ("another word at the start", "rejected: f: it is no .vo of Rocq", fn () => put (that, 0, "coq!"));
      is ("nothing", "rejected: f: it is no .vo of Rocq", fn () => "")
    end

  fun containers () =
    let
      val that = bytes "That.vo"
      val list = number (that, 8, 8)
      val {at, fields, ...} = entry (that, "summary")
      val huge = big (8, 0wx1000000000000000)
      val short = "rejected: f: it is cut short, or a length in it is wrong"
    in
      is ("a list that is nowhere", short, fn () => put (that, 8, huge));
      is ("a place below 0", short, fn () => put (that, 8, big (8, 0wxFFFFFFFFFFFFFFF0)));
      is ("a list of 2^32 - 1 segments", "rejected: f: it is cut short", fn () =>
          put (signed that, list, "\000\000\000\009"));
      is ("a name of 2^31 bytes", short, fn () => put (that, at, big (4, 0wx80000000)));
      is ("a segment of 2^60 bytes", short, fn () => put (that, fields + 8, huge));
      is ("a segment at 2^60", short, fn () => put (that, fields, huge));
      is ("a segment that is not known", "declined: f: its segment sammary, which is not known here",
          fn () => put (that, at + 5, "a"));
      is ("bytes at the end", "rejected: f: it has bytes after the list of its segments", fn () => that ^ "x");
      is ("a digest in the list", "rejected: f: its segment summary has one digest at its end and another in the list",
          fn () => put (that, fields + 16, "0123456789abcdef"));
      is ("a byte of a segment", "rejected: f: its segment library is damaged: its digest is not that of its bytes",
          fn () => let val {start, ...} = entry (that, "library") in put (that, start + 40, "\255") end)
    end

  (* The value of the library segment is wrong, and its digest is right. It
     begins with a header of 20 bytes: a word, the length of the rest, and how
     many objects it has and how many words they take. A block of three fields
     follows, whose first is one of seven: `\176`, `\240`. *)
  fun values () =
    let
      val that = bytes "That.vo"
      val {start, length, ...} = entry (that, "library")
      fun library (i, s) = signed (put (that, start + i, s))
      fun wrong (what, at, why, change) =
        is (what, "rejected: f: in its segment library, at byte " ^ Int.toString at ^ ", " ^ why, fn () =>
            library change)
    in
      Expect.that ("the same with its digests made again", signed that = that);
      Expect.that ("its first blocks", String.substring (that, start + 20, 2) = "\176\240");
      wrong ("another of OCaml's formats", 0, "a compressed value", (0, "\132\149\166\189"));
      wrong ("a length of 2^32 - 1", 4, "a length of more than there are bytes", (4, big (4, 0wxFFFFFFFF)));
      wrong ("fewer objects than there are", 0, "a header with 1 objects, and 68 are there", (8, big (4, 0w1)));
      wrong ("a block of 2^54 - 1 fields", 21, "a length of more than there are bytes",
             (20, "\019" ^ big (8, 0wxFFFFFFFFFFFFFC00)));
      wrong ("a string of 2^60 bytes", 21, "a length of more than there are bytes",
             (20, "\021" ^ big (8, 0wx1000000000000000)));
      wrong ("two fields, not three", 20, "a block of tag 0 and size 2 where library is due", (20, "\160"));
      wrong ("another tag", 20, "a block of tag 1 and size 3 where library is due", (20, "\177"));
      wrong ("a number, not a block", 20, "the integer 0 where library is due", (20, "\064"));
      wrong ("five fields, not seven", 21, "a block of tag 0 and size 5 where a constructor is due in library",
             (21, "\208"));
      wrong ("a reference to what is not there", 21, "a reference to an object that is not there", (21, "\004\255"))
    end

  (* Whatever one byte is changed to, a digest or the container shows it. *)
  fun everyByte () =
    let
      val that = bytes "That.vo"
      fun change (i, d) = put (that, i, String.str (Char.chr ((Char.ord (String.sub (that, i)) + d) mod 256)))
      fun go i =
        if i = String.size that then ()
        else
          (app (fn d =>
                  let val a = answer (change (i, d))
                  in
                    if a = "read" then Expect.that ("byte " ^ Int.toString i ^ " changed by " ^ Int.toString d
                                                    ^ " is read", false)
                    else ()
                  end) [1, 128, 255];
           go (i + 1))
      fun cut i =
        if i = String.size that then ()
        else (if answer (String.substring (that, 0, i)) = "read" then Expect.that ("cut at " ^ Int.toString i, false)
              else ();
              cut (i + 1))
    in
      go 0; cut 0
    end

  (* One byte changed, and the digests made right: the file is refused or read,
     and nothing else happens. `step` is how many bytes are passed over. *)
  fun signedBytes (f, step, changes) () =
    let
      val text = bytes f
      val segments = entries text
      val count = ref 0 and read = ref 0
      fun one (i, d) =
        let
          val c = Char.chr ((Char.ord (String.sub (text, i)) + d) mod 256)
          val a = answer (signed (put (text, i, String.str c)))
                  handle e => (Expect.that ("byte " ^ Int.toString i ^ " changed by " ^ Int.toString d ^ ": "
                                            ^ exnName e, false); "")
        in
          count := !count + 1;
          if a = "read" then read := !read + 1 else ()
        end
      fun go (i, stop) = if i >= stop then () else (app (fn d => one (i, d)) changes; go (i + step, stop))
    in
      app (fn {start, length, ...} => go (start, start + length)) segments;
      (* some bytes are of names or are read over, and most are not *)
      Expect.that (Int.toString (!read) ^ " of " ^ Int.toString (!count) ^ " are read",
                   0 < !read andalso !read < !count)
    end

  (* A .vo of these segments, each a name and its bytes. *)
  fun container segments =
    let
      fun go ([], at, pieces, list) = (at, rev pieces, rev list)
        | go ((name, bytes) :: rest, at, pieces, list) =
            let
              val digest = Byte.bytesToString (Md5.digestString bytes)
              fun number (k, n) = big (k, Word64.fromInt n)
            in
              go (rest, at + String.size bytes + 16, digest :: bytes :: pieces,
                  (number (4, String.size name) ^ name ^ number (8, at) ^ number (8, String.size bytes) ^ digest)
                  :: list)
            end
      val (at, pieces, list) = go (segments, 16, [], [])
    in
      String.concat (String.substring (bytes "That.vo", 0, 8) :: big (8, Word64.fromInt at) :: pieces
                     @ big (4, Word64.fromInt (length list)) :: list)
    end

  (* The library That, and a proof: `Prop -> ... -> Prop` with so many arrows. *)
  fun deep n =
    let
      val that = bytes "That.vo"
      (* a product: its binder, without a name and relevant, its type and the rest *)
      val arrow = "\182\160\064\064\148\065"
      (* an array of one proof that is there, with no levels *)
      val value = "\144\144\160" ^ String.concat (List.tabulate (n, fn _ => arrow)) ^ "\148\065" ^ "\144\064"
      (* an object has a word for its header beside those for its fields *)
      val objects = 3 * n + 5
      val words = 4 * n + 3 * n + 2 * n + 2 + 2 + 3 + 2 + 2
      fun number n = big (4, Word64.fromInt n)
      val head = "\132\149\166\190" ^ number (String.size value) ^ number objects ^ number words ^ number words
    in
      container
        (map (fn {name, start, length, ...} =>
                (name, if name = "opaques" then head ^ value else String.substring (that, start, length)))
             (entries that))
    end

  fun depth () =
    let
      val that = bytes "That.vo"
      fun arrows text =
        let
          val tables as {terms, ...} = RocqVo.tables {shared = false}
          fun go (t, n) =
            let val node = TermStore.node (terms, t)
            in if TermStore.kind node = TermKind.Pi then go (TermStore.body (terms, node), n + 1) else n
            end
        in
          case RocqVo.proof (RocqVo.read (tables, {name = "f", text = text}), 0) of
            SOME {proof, ...} => go (proof, 0)
          | NONE => ~1
        end
      fun many (what, n) = Expect.eq Int.toString (what, n, fn () => arrows (deep n))
    in
      is ("the same segments put together again", "read", fn () =>
          container (map (fn {name, start, length, ...} => (name, String.substring (that, start, length)))
                         (entries that)));
      many ("none", 0);
      many ("three", 3);
      many ("50000", 50000);
      is ("210000", "out of resources: f, proof 0: values 200000 deep in one another", fn () => deep 210000)
    end

  fun rewriteRules () =
    is ("a symbol", "declined: f: a symbol of rewrite rules, in turn", fn () => bytes "Rules.vo")

  val suite =
    Test.describe "language/rocq/damaged"
      [Test.it "other versions" versions, Test.it "the container" containers, Test.it "values" values,
       Test.it "every byte and every cut" everyByte,
       Test.it "every byte, with right digests" (signedBytes ("That.vo", 1, [1, 16, 64, 128, 255])),
       Test.it "more, with right digests" (signedBytes ("Kernel.vo", 3989, [1, 128])),
       Test.it "depth" depth, Test.it "rewrite rules" rewriteRules]
end

structure RocqDamagedMain = Main (struct val name = "language/rocq/damaged" val tests = RocqDamagedTest.suite end)
val () = RocqDamagedMain.main ()
