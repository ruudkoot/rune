(* libraries: test/unit binary *)
(* Unit tests for ArchiveIo.concatSources multi-volume concatenation. *)
structure ArchiveConcatTests =
struct
  fun check (msg, b) = Expect.that (msg, b)

  fun testConcatSources () =
    let
      val s1 = ArchiveIo.fromBytes (Byte.stringToBytes "ABC")
      val s2 = ArchiveIo.fromBytes (Byte.stringToBytes "")
      val s3 = ArchiveIo.fromBytes (Byte.stringToBytes "DEFGH")
      val s4 = ArchiveIo.fromBytes (Byte.stringToBytes "IJ")
      val cat = ArchiveIo.concatSources [s1, s2, s3, s4]
    in
      check ("total size 10", ArchiveIo.size cat = IntInf.fromInt 10);
      check ("cross-boundary read 1..8",
             Byte.bytesToString (ArchiveIo.readExact (cat, IntInf.fromInt 1, 8)) = "BCDEFGHI");
      check ("full read",
             Byte.bytesToString (ArchiveIo.readExact (cat, IntInf.fromInt 0, 10)) = "ABCDEFGHIJ");
      check ("read past end clamps cleanly",
             Byte.bytesToString (ArchiveIo.readAt (cat, IntInf.fromInt 7, 10)) = "HIJ");
      ArchiveIo.closeSource cat
    end

  val tests = Test.describe "archive/concat" [Test.it "concat-sources" testConcatSources]
end

structure ArchiveConcatMain = Main (struct val name = "archive/concat" val tests = ArchiveConcatTests.tests end)
val () = ArchiveConcatMain.main ()
