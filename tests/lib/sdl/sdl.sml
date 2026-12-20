(* libraries: test/unit ffi/marshal ffi/runtime sdl *)
(* Unit tests for SDLFn cString chunked FFI reads and bounded-slice fallback (B55). *)
structure SdlTests =
struct
  val check = Expect.that

  val currentText = ref ""
  val currentCap = ref 0

  val noErr : RuneForeign.error = {number = 0, native = 0w0, message = ""}

  structure MockRaw : SDL_NATIVE_RAW =
  struct
    type session = unit
    fun openSession _ = ()
    fun closeSession () = ()
    fun prepare () _ =
      let
        val mem = ForeignMemory.allocate 1
        val res = ForeignMemory.raw mem
      in res end
    fun call () "SDL_GetError" _ =
      let
        val txt = !currentText
        val need = String.size txt + 1
        val allocSize = Int.max (need, !currentCap)
        val buf = ForeignMemory.allocate allocSize
        val () = ForeignMemory.write (buf, 0, txt ^ "\000")
      in
        {bytes = "", pointer = SOME (ForeignMemory.raw buf), error = noErr}
      end
      | call () _ _ = {bytes = "", pointer = NONE, error = noErr}
  end

  structure MockLayout : SDL_NATIVE_LAYOUT =
  struct
    val target = RuneForeign.target ()
    val pointerBytes = #pointerBytes target
    val littleEndian = #littleEndian target
    val enumSigned = true
    fun sizeOf _ = 64
    fun offset (_, _) = 0
    fun constant (_ : string) = IntInf.fromInt 0
  end

  structure S = SDLFn (structure Raw = MockRaw structure Layout = MockLayout)

  fun testCStringChunked () =
    let
      val () = S.load []
      val shortMsg = "short err"
      val () = (currentText := shortMsg; currentCap := 128)
      val gotShort = S.getError ()

      val emptyMsg = ""
      val () = (currentText := emptyMsg; currentCap := 64)
      val gotEmpty = S.getError ()

      (* Exact 64 bytes and multi-chunk (>150 bytes) with UTF-8 across 64-byte chunk boundary *)
      val msg64 = CharVector.tabulate (64, fn i => Char.chr (Char.ord #"a" + (i mod 26)))
      val () = (currentText := msg64; currentCap := 256)
      val got64 = S.getError ()

      val longMsg =
        CharVector.tabulate (62, fn _ => #"x")
        ^ "\195\169\195\169"
        ^ CharVector.tabulate (130, fn i => Char.chr (Char.ord #"0" + (i mod 10)))
      val () = (currentText := longMsg; currentCap := 256)
      val gotLong = S.getError ()

      (* Small allocation (<64 bytes) forcing 64-byte read to raise RuneForeign.Error -> 1-byte fallback *)
      val tightMsg = "tight-11b"
      val () = (currentText := tightMsg; currentCap := String.size tightMsg + 1)
      val gotTight = S.getError ()
      val () = S.unload ()
    in
      check ("B55: cString short error", gotShort = shortMsg);
      check ("B55: cString empty error", gotEmpty = emptyMsg);
      check ("B55: cString exact 64-byte string", got64 = msg64);
      check ("B55: cString >150-byte UTF-8 across 64-byte chunk boundary", gotLong = longMsg);
      check ("B55: cString small bounded buffer falls back to 1-byte reads", gotTight = tightMsg)
    end

  val tests =
    Test.describe "sdl"
      [Test.it "cstring-chunked-b55" testCStringChunked]
end

structure SdlMain = Main (struct val name = "sdl" val tests = SdlTests.tests end)
val () = SdlMain.main ()
