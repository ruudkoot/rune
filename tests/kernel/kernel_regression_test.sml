(* libraries: test/unit collections io json *)
(* Regression tests for kernel.sml defect classes B47, B51, B57. *)
structure KernelRegressionTest =
struct
  val check = Expect.that

  fun testB47SeedToLargeInt () =
    let
      val seed : Word32.word = 0w3339675911
      val expected = valOf (IntInf.fromString "3339675911")
      val wide = Word32.toLargeInt seed
      val v = Json.intInf wide
      val overflowGuard =
        case Int.maxInt of
          SOME m =>
            if IntInf.< (IntInf.fromInt m, wide) then
              ((ignore (Word32.toInt seed); false) handle Overflow => true)
            else
              Word32.toInt seed = IntInf.toInt wide
        | NONE => true
    in
      check ("B47: Word32.toLargeInt preserves full 32-bit unsigned seed",
        wide = expected andalso overflowGuard);
      check ("B47: Word32.toLargeInt encodes seed without Overflow",
        Json.encode v = "3339675911")
    end

  fun testB51QueueFifo () =
    let
      val n = 5000
      fun enqueueAll (i, q) =
        if i >= n then q
        else enqueueAll (i + 1, Queue.enqueue (q, "msg-" ^ Int.toString i))
      val q = enqueueAll (0, Queue.empty)
      fun drain (i, q) =
        case Queue.dequeue q of
          NONE => i = n andalso Queue.isEmpty q
        | SOME (m, q') => m = "msg-" ^ Int.toString i andalso drain (i + 1, q')
    in
      check ("B51: Queue preserves FIFO order for 5000 messages", drain (0, q))
    end

  fun testB57FileIoCleanup () =
    let
      val base = OS.FileSys.tmpName ()
      val () = OS.FileSys.remove base handle OS.SysErr _ => ()
      val dir = base ^ "/sub"
      val file = dir ^ "/kernel.json"
      val () = FileIo.mkdirs dir
      val () = FileIo.writeText (file, "{\"ok\":true}\n")
      val got = FileIo.readText file
      fun loopMissing 0 = true
        | loopMissing k =
            let
              val failed = (ignore (FileIo.readText (base ^ "/missing.json")); false) handle IO.Io _ => true
            in
              failed andalso loopMissing (k - 1)
            end
      val okMissing = loopMissing 300
      val () = FileIo.removeTree base
    in
      check ("B57: FileIo writes and reads text cleanly", got = "{\"ok\":true}\n");
      check ("B57: repeated failed FileIo.readText does not leak descriptors", okMissing)
    end
end

structure KernelRegressionTestMain = Main (struct
  val name = "kernel-regression"
  val tests = Test.describe "kernel-regression"
    [Test.it "b47-word32-tolargeint" KernelRegressionTest.testB47SeedToLargeInt,
     Test.it "b51-queue-fifo" KernelRegressionTest.testB51QueueFifo,
     Test.it "b57-fileio-cleanup" KernelRegressionTest.testB57FileIoCleanup]
end)

val () = KernelRegressionTestMain.main ()
