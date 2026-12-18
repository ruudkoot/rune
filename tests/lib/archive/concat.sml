(* libraries: test/unit binary io *)
(* Unit tests for ByteSource.concatSources multi-volume concatenation. *)
structure ArchiveConcatTests =
struct
  fun check (msg, b) = Expect.that (msg, b)

  fun testConcatSources () =
    let
      val s1 = ByteSource.fromBytes (Byte.stringToBytes "ABC")
      val s2 = ByteSource.fromBytes (Byte.stringToBytes "")
      val s3 = ByteSource.fromBytes (Byte.stringToBytes "DEFGH")
      val s4 = ByteSource.fromBytes (Byte.stringToBytes "IJ")
      val cat = ByteSource.concatSources [s1, s2, s3, s4]
    in
      check ("total size 10", ByteSource.size cat = IntInf.fromInt 10);
      check ("cross-boundary read 1..8",
             Byte.bytesToString (ByteSource.readExact (cat, IntInf.fromInt 1, 8)) = "BCDEFGHI");
      check ("full read",
             Byte.bytesToString (ByteSource.readExact (cat, IntInf.fromInt 0, 10)) = "ABCDEFGHIJ");
      check ("read past end clamps cleanly",
             Byte.bytesToString (ByteSource.readAt (cat, IntInf.fromInt 7, 10)) = "HIJ");
      ByteSource.close cat
    end

  val tests = Test.describe "archive/concat" [Test.it "concat-sources" testConcatSources]
end

structure ArchiveConcatMain = Main (struct val name = "archive/concat" val tests = ArchiveConcatTests.tests end)
val () = ArchiveConcatMain.main ()
