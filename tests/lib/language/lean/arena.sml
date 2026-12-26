(* libraries: test/unit language/cic language/lean *)
(* The reader of exports on the arena's small tests of Lean's kernels
   (tests/rtt/arena, its README): each is read to its end, but for those that
   are malformed on purpose, which are refused where they are. Whether what the
   others declare is right is for the kernel. *)
structure LeanArenaTest =
struct
  val arena = "tests/rtt/arena/"

  (* The files below a directory of the arena that are exports. *)
  fun below path =
    let
      val d = OS.FileSys.openDir (arena ^ path)
      fun all found =
        case OS.FileSys.readDir d of
          SOME f =>
            let val f = path ^ "/" ^ f
            in
              if OS.FileSys.isDir (arena ^ f) then all (below f @ found)
              else if String.isSuffix ".ndjson" f then all (f :: found)
              else all found
            end
        | NONE => found
    in
      all [] before OS.FileSys.closeDir d
    end

  (* What is said of a file that is not read to its end. *)
  fun refusal path =
    let
      val f = BinIO.openIn (arena ^ path)
      fun chunks () = Byte.bytesToString (BinIO.inputN (f, 65536))
      fun read e = case LeanExport.next e of SOME _ => read e | NONE => NONE
      val result =
        read (LeanExport.read (LeanExport.tables (), chunks))
        handle Verdict.Stop (v, why) => SOME (path ^ ": " ^ Verdict.toString v ^ ": " ^ why)
    in
      BinIO.closeIn f; result
    end

  val malformed =
    ["bad/other/name-invalid-byte.ndjson: rejected: line 2, column 31: bytes that are not UTF-8",
     "bad/other/name-lone-surrogate.ndjson: rejected: line 2, column 31: a surrogate alone",
     "bad/other/name-utf8-surrogate.ndjson: rejected: line 2, column 31: bytes that are not UTF-8"]

  fun files () =
    let
      val all = below "good" @ below "bad"
      val refused = List.mapPartial refusal all
      fun lacks others s = not (List.exists (fn t => t = s) others)
    in
      Expect.eq Int.toString ("files", 400, fn () => length all);
      Expect.eq (String.concatWith "\n")
        ("refused and not known to be", [], fn () => List.filter (lacks malformed) refused);
      Expect.eq (String.concatWith "\n")
        ("malformed and not refused so", [], fn () => List.filter (lacks refused) malformed)
    end

  val suite = Test.describe "language/lean/arena" [Test.it "read-or-refused" files]
end

structure LeanArenaMain = Main (struct val name = "language/lean/arena" val tests = LeanArenaTest.suite end)
val () = LeanArenaMain.main ()
