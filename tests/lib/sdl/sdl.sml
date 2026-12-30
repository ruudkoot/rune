(* libraries: test/unit ffi/marshal ffi/runtime sdl *)
(* Unit tests for SDLFn: cString chunked reads (B55), signed/unsigned enum ABI,
   keyboard/mouse state leak safety, event codecs & validation, surface pixel
   scopes & lock discipline, rect packing, and lifecycle management. *)
structure SdlTests =
struct
  val check = Expect.that

  val noErr : RuneForeign.error = {number = 0, native = 0w0, message = ""}
  val trueBytes = "\001\000\000\000\000\000\000\000"
  val falseBytes = "\000\000\000\000\000\000\000\000"

  val targetInfo = RuneForeign.target ()
  val targetLE = #littleEndian targetInfo
  val maxI32Inf = IntInf.- (IntInf.<< (IntInf.fromInt 1, 0w31), IntInf.fromInt 1)

  fun encI32 n = ForeignBytes.integer {width = 4, signed = true, littleEndian = targetLE, value = n}
  fun encU32 n = ForeignBytes.integer {width = 4, signed = false, littleEndian = targetLE, value = n}
  fun encU64LE n = ForeignBytes.integer {width = 8, signed = false, littleEndian = true, value = n}
  fun encF32 x = ForeignBytes.real32 {littleEndian = targetLE, value = x}

  fun raisesExn (f, pred) = (ignore (f ()); false) handle e => pred e

  (* ---- Shared mock state for MockRaw ---- *)
  val currentText = ref ""
  val currentCap = ref 0
  val errorNull = ref false
  val setMainReadyCount = ref 0
  val lastCreateSurfaceFmt = ref (NONE : RuneForeign.argument option)
  val pushEventShouldFail = ref false
  val kbdCount = ref 0
  val kbdNull = ref false
  val kbdBytes = ref ""
  val mouseButtons = ref (IntInf.fromInt 0)
  val mouseX = ref 0.0
  val mouseY = ref 0.0
  val clipHas = ref false
  val ticksVal = ref (IntInf.fromInt 0)
  val ticksNsVal = ref (IntInf.fromInt 0)
  val perfCounterVal = ref (IntInf.fromInt 0)
  val perfFreqVal = ref (IntInf.fromInt 0)
  val lastDelay = ref (0w0 : Word64.word)
  val lastRectBytes = ref ""

  (* Queued events in MockRaw: raw 128-byte payload + optional (textRes, len) *)
  val eventQueue = ref ([] : (string * (RuneForeign.resource * int) option) list)
  val pendingTextPtr = ref (NONE : (RuneForeign.resource * int) option)
  val activePolledText = ref (NONE : (RuneForeign.resource * int) option)

  (* Mock surface state for withSurfacePixels / lockSurface tests *)
  val surfaceBufRef = ref (NONE : ForeignMemory.buffer option)
  val pixelsBufRef = ref (NONE : ForeignMemory.buffer option)
  val pixelsNull = ref false
  val surfaceLockCount = ref 0

  fun findNulLen (res : RuneForeign.resource) : int =
    let
      fun loop i =
        if RuneForeign.read (res, Word64.fromInt i, 1) = "\000" then i + 1
        else loop (i + 1)
    in
      loop 0
    end

  fun makeMockRaw () =
    let
      val prepared = ref ([] : ForeignMemory.buffer list)
    in
      {
        openSession = fn _ => (),
        closeSession = fn () =>
          let val bs = !prepared
          in prepared := []; List.app ForeignMemory.release bs end,
        prepare = fn () => fn _ =>
          let
            val mem = ForeignMemory.allocate 1
            val () = prepared := mem :: !prepared
          in
            ForeignMemory.raw mem
          end
      }
    end

  structure MockLayout : SDL_NATIVE_LAYOUT =
  struct
    val pointerBytes = #pointerBytes targetInfo
    val littleEndian = targetLE
    val enumSigned = true
    fun sizeOf "SDL_Event" = 128
      | sizeOf "SDL_Surface" = 48
      | sizeOf "SDL_Rect" = 16
      | sizeOf "SDL_FRect" = 16
      | sizeOf _ = 64
    fun offset ("SDL_Event", ["type"]) = 0
      | offset ("SDL_Event", ["window", "windowID"]) = 16
      | offset ("SDL_Event", ["window", "data1"]) = 20
      | offset ("SDL_Event", ["window", "data2"]) = 24
      | offset ("SDL_Event", ["key", "windowID"]) = 16
      | offset ("SDL_Event", ["key", "scancode"]) = 24
      | offset ("SDL_Event", ["key", "key"]) = 28
      | offset ("SDL_Event", ["key", "mod"]) = 32
      | offset ("SDL_Event", ["key", "down"]) = 36
      | offset ("SDL_Event", ["key", "repeat"]) = 37
      | offset ("SDL_Event", ["text", "windowID"]) = 16
      | offset ("SDL_Event", ["motion", "windowID"]) = 16
      | offset ("SDL_Event", ["motion", "state"]) = 24
      | offset ("SDL_Event", ["motion", "x"]) = 28
      | offset ("SDL_Event", ["motion", "y"]) = 32
      | offset ("SDL_Event", ["button", "windowID"]) = 16
      | offset ("SDL_Event", ["button", "button"]) = 24
      | offset ("SDL_Event", ["button", "down"]) = 25
      | offset ("SDL_Event", ["button", "clicks"]) = 26
      | offset ("SDL_Event", ["button", "x"]) = 28
      | offset ("SDL_Event", ["button", "y"]) = 32
      | offset ("SDL_Surface", ["format"]) = 4
      | offset ("SDL_Surface", ["w"]) = 8
      | offset ("SDL_Surface", ["h"]) = 12
      | offset ("SDL_Surface", ["pitch"]) = 16
      | offset ("SDL_Rect", ["x"]) = 0
      | offset ("SDL_Rect", ["y"]) = 4
      | offset ("SDL_Rect", ["w"]) = 8
      | offset ("SDL_Rect", ["h"]) = 12
      | offset ("SDL_FRect", ["x"]) = 0
      | offset ("SDL_FRect", ["y"]) = 4
      | offset ("SDL_FRect", ["w"]) = 8
      | offset ("SDL_FRect", ["h"]) = 12
      | offset _ = 0
    fun constant "SDL_EVENT_QUIT" = IntInf.fromInt 256
      | constant "SDL_EVENT_WINDOW_FIRST" = IntInf.fromInt 514
      | constant "SDL_EVENT_WINDOW_RESIZED" = IntInf.fromInt 518
      | constant "SDL_EVENT_WINDOW_LAST" = IntInf.fromInt 538
      | constant "SDL_EVENT_KEY_DOWN" = IntInf.fromInt 768
      | constant "SDL_EVENT_KEY_UP" = IntInf.fromInt 769
      | constant "SDL_EVENT_TEXT_INPUT" = IntInf.fromInt 771
      | constant "SDL_EVENT_MOUSE_MOTION" = IntInf.fromInt 1024
      | constant "SDL_EVENT_MOUSE_BUTTON_DOWN" = IntInf.fromInt 1025
      | constant "SDL_EVENT_MOUSE_BUTTON_UP" = IntInf.fromInt 1026
      | constant _ = IntInf.fromInt 0
  end

  structure MockLayoutUnsigned : SDL_NATIVE_LAYOUT =
  struct
    val pointerBytes = MockLayout.pointerBytes
    val littleEndian = MockLayout.littleEndian
    val enumSigned = false
    val sizeOf = MockLayout.sizeOf
    val offset = MockLayout.offset
    val constant = MockLayout.constant
  end

  fun makeRawImpl () =
    let
      val ops = makeMockRaw ()
      fun call () "SDL_GetError" _ =
            if !errorNull then {bytes = "", pointer = NONE, error = noErr}
            else
              let
                val txt = !currentText
                val need = String.size txt + 1
                val allocSize = Int.max (need, !currentCap)
                val buf = ForeignMemory.allocate allocSize
                val () = ForeignMemory.write (buf, 0, txt ^ "\000")
              in
                {bytes = "", pointer = SOME (ForeignMemory.raw buf), error = noErr}
              end
        | call () "SDL_ClearError" _ = {bytes = trueBytes, pointer = NONE, error = noErr}
        | call () "SDL_SetMainReady" _ = (setMainReadyCount := !setMainReadyCount + 1; {bytes = "", pointer = NONE, error = noErr})
        | call () "SDL_Init" _ = {bytes = trueBytes, pointer = NONE, error = noErr}
        | call () "SDL_InitSubSystem" _ = {bytes = trueBytes, pointer = NONE, error = noErr}
        | call () "SDL_QuitSubSystem" _ = {bytes = "", pointer = NONE, error = noErr}
        | call () "SDL_Quit" _ = {bytes = "", pointer = NONE, error = noErr}
        | call () "SDL_SetHint" _ = {bytes = trueBytes, pointer = NONE, error = noErr}
        | call () "SDL_CreateSurface" [_, _, fmt] =
            (lastCreateSurfaceFmt := SOME fmt;
             case !surfaceBufRef of
               SOME b => {bytes = "", pointer = SOME (ForeignMemory.raw b), error = noErr}
             | NONE => {bytes = "", pointer = NONE, error = noErr})
        | call () "SDL_LockSurface" _ =
            (surfaceLockCount := !surfaceLockCount + 1; {bytes = trueBytes, pointer = NONE, error = noErr})
        | call () "SDL_UnlockSurface" _ =
            (surfaceLockCount := !surfaceLockCount - 1; {bytes = "", pointer = NONE, error = noErr})
        | call () "rf_field_SDL_Surface_pixels_get" _ =
            if !pixelsNull then {bytes = "", pointer = NONE, error = noErr}
            else
              (case !pixelsBufRef of
                 NONE => {bytes = "", pointer = NONE, error = noErr}
               | SOME pb =>
                   let val v = ForeignMemory.slice (pb, 0, ForeignMemory.length pb)
                   in {bytes = "", pointer = SOME (ForeignMemory.raw v), error = noErr} end)
        | call () "SDL_FillSurfaceRect" [_, RuneForeign.Address (SOME rectRes), _] =
            (lastRectBytes := RuneForeign.read (rectRes, 0w0, 16);
             {bytes = trueBytes, pointer = NONE, error = noErr})
        | call () "SDL_FillSurfaceRect" _ =
            (lastRectBytes := ""; {bytes = trueBytes, pointer = NONE, error = noErr})
        | call () "rf_field_SDL_TextInputEvent_text_set" [_, RuneForeign.Address (SOME textRes)] =
            (pendingTextPtr := SOME (textRes, findNulLen textRes);
             {bytes = "", pointer = NONE, error = noErr})
        | call () "SDL_PushEvent" [RuneForeign.Address (SOME evRes)] =
            if !pushEventShouldFail then
              (pendingTextPtr := NONE; {bytes = falseBytes, pointer = NONE, error = noErr})
            else
              let
                val raw = RuneForeign.read (evRes, 0w0, 128)
                val tp = !pendingTextPtr
                val () = pendingTextPtr := NONE
                val () = eventQueue := !eventQueue @ [(raw, tp)]
              in
                {bytes = trueBytes, pointer = NONE, error = noErr}
              end
        | call () "SDL_PollEvent" [RuneForeign.Address (SOME evRes)] =
            (case !eventQueue of
               [] => {bytes = falseBytes, pointer = NONE, error = noErr}
             | (raw, tp) :: rest =>
                 (eventQueue := rest;
                  activePolledText := tp;
                  RuneForeign.write (evRes, 0w0, raw);
                  {bytes = trueBytes, pointer = NONE, error = noErr}))
        | call () "rf_field_SDL_TextInputEvent_text_get" _ =
            (case !activePolledText of
               NONE => {bytes = "", pointer = NONE, error = noErr}
             | SOME (res, len) =>
                 let val v = RuneForeign.view (res, 0w0, Word64.fromInt len)
                 in {bytes = "", pointer = SOME v, error = noErr} end)
        | call () "SDL_GetKeyboardState" [RuneForeign.Address (SOME countRes)] =
            (RuneForeign.write (countRes, 0w0, encI32 (IntInf.fromInt (!kbdCount)));
             if !kbdNull then {bytes = "", pointer = NONE, error = noErr}
             else
               let
                 val s = !kbdBytes
                 val buf = ForeignMemory.allocate (Int.max (1, String.size s))
                 val () = if String.size s > 0 then ForeignMemory.write (buf, 0, s) else ()
               in
                 {bytes = "", pointer = SOME (ForeignMemory.raw buf), error = noErr}
               end)
        | call () "SDL_GetMouseState" [RuneForeign.Address (SOME xRes), RuneForeign.Address (SOME yRes)] =
            (RuneForeign.write (xRes, 0w0, encF32 (!mouseX));
             RuneForeign.write (yRes, 0w0, encF32 (!mouseY));
             {bytes = encU64LE (!mouseButtons), pointer = NONE, error = noErr})
        | call () "SDL_HasClipboardText" _ =
            {bytes = if !clipHas then trueBytes else falseBytes, pointer = NONE, error = noErr}
        | call () "SDL_GetTicks" _ = {bytes = encU64LE (!ticksVal), pointer = NONE, error = noErr}
        | call () "SDL_GetTicksNS" _ = {bytes = encU64LE (!ticksNsVal), pointer = NONE, error = noErr}
        | call () "SDL_GetPerformanceCounter" _ = {bytes = encU64LE (!perfCounterVal), pointer = NONE, error = noErr}
        | call () "SDL_GetPerformanceFrequency" _ = {bytes = encU64LE (!perfFreqVal), pointer = NONE, error = noErr}
        | call () "SDL_Delay" [RuneForeign.Unsigned w] =
            (lastDelay := w; {bytes = "", pointer = NONE, error = noErr})
        | call () _ _ = {bytes = falseBytes, pointer = NONE, error = noErr}
    in
      {openSession = #openSession ops, closeSession = #closeSession ops,
       prepare = #prepare ops, call = call}
    end

  structure MockRaw : SDL_NATIVE_RAW =
  struct
    type session = unit
    val impl = makeRawImpl ()
    val openSession = #openSession impl
    val closeSession = #closeSession impl
    val prepare = #prepare impl
    val call = #call impl
  end

  structure MockRawUnsigned : SDL_NATIVE_RAW =
  struct
    type session = unit
    val impl = makeRawImpl ()
    val openSession = #openSession impl
    val closeSession = #closeSession impl
    val prepare = #prepare impl
    val call = #call impl
  end

  structure MockRawSurf : SDL_NATIVE_RAW =
  struct
    type session = unit
    val impl = makeRawImpl ()
    val openSession = #openSession impl
    val closeSession = #closeSession impl
    val prepare = #prepare impl
    val call = #call impl
  end

  structure S = SDLFn (structure Raw = MockRaw structure Layout = MockLayout)
  structure SUnsigned = SDLFn (structure Raw = MockRawUnsigned structure Layout = MockLayoutUnsigned)
  structure SSurf = SDLFn (structure Raw = MockRawSurf structure Layout = MockLayout)

  fun testCStringChunked () =
    let
      val base = RuneForeign.live ()
      val () = (errorNull := false; S.load [])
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

      (* Null error string fallback *)
      val () = errorNull := true
      val gotNull = S.getError ()
      val () = errorNull := false

      (* Invalid UTF-8 raises ForeignText.Error without leaking pointer *)
      val () = (currentText := "\255\254"; currentCap := 64)
      val badUtf8 = raisesExn (fn () => S.getError (), fn ForeignText.Error _ => true | _ => false)

      val () = S.unload ()
    in
      check ("B55: cString short error", gotShort = shortMsg);
      check ("B55: cString empty error", gotEmpty = emptyMsg);
      check ("B55: cString exact 64-byte string", got64 = msg64);
      check ("B55: cString >150-byte UTF-8 across 64-byte chunk boundary", gotLong = longMsg);
      check ("B55: cString small bounded buffer falls back to 1-byte reads", gotTight = tightMsg);
      check ("cString null error string", gotNull = "SDL returned a null error string");
      check ("cString rejects invalid UTF-8", badUtf8);
      check ("cString releases all foreign resources", RuneForeign.live () = base)
    end

  fun testEnumSignedFormat () =
    let
      val base = RuneForeign.live ()
      val () = (surfaceBufRef := NONE; currentText := "mock-fail"; currentCap := 32)
      val () = S.load []
      val () = SUnsigned.load []

      fun checkSigned (fmt, expected) =
        let
          val () = lastCreateSurfaceFmt := NONE
          val raised = raisesExn (fn () => S.createSurface {width = 8, height = 8, format = fmt},
                                  fn S.Error {function = "SDL_CreateSurface", ...} => true | _ => false)
        in
          raised andalso
          (case !lastCreateSurfaceFmt of
             SOME (RuneForeign.Signed v) => v = expected
           | _ => false)
        end

      fun checkUnsigned (fmt, expected) =
        let
          val () = lastCreateSurfaceFmt := NONE
          val raised = raisesExn (fn () => SUnsigned.createSurface {width = 8, height = 8, format = fmt},
                                  fn SUnsigned.Error {function = "SDL_CreateSurface", ...} => true | _ => false)
        in
          raised andalso
          (case !lastCreateSurfaceFmt of
             SOME (RuneForeign.Unsigned w) => w = expected
           | _ => false)
        end

      val minI32 = Int64.fromLarge (IntInf.~ (IntInf.<< (IntInf.fromInt 1, 0w31)))
      val okSignedRgba = checkSigned (0wx16462004, Int64.fromInt 373694468)
      val okSignedHigh = checkSigned (0wx80000000, minI32)
      val okSignedAllOnes = checkSigned (0wxFFFFFFFF, Int64.fromInt ~1)
      val okUnsignedHigh = checkUnsigned (0wx80000000, 0wx80000000)
      val okUnsignedAllOnes = checkUnsigned (0wxFFFFFFFF, 0wxFFFFFFFF)

      val () = S.unload ()
      val () = SUnsigned.unload ()
    in
      check ("enumSigned=true RGBA8888 passes positive Signed", okSignedRgba);
      check ("enumSigned=true 0x80000000 sign-extends to INT32_MIN", okSignedHigh);
      check ("enumSigned=true 0xFFFFFFFF sign-extends to ~1", okSignedAllOnes);
      check ("enumSigned=false 0x80000000 passes Unsigned", okUnsignedHigh);
      check ("enumSigned=false 0xFFFFFFFF passes Unsigned", okUnsignedAllOnes);
      check ("enumSigned test releases all foreign resources", RuneForeign.live () = base)
    end

  fun testKeyboardAndMouse () =
    let
      val base = RuneForeign.live ()
      val () = (errorNull := false; currentText := "kbd-null"; currentCap := 32; S.load [])
      val loadedLive = RuneForeign.live ()

      (* Negative count with live returned pointer must raise Size AND release pointer *)
      val () = (kbdCount := ~1; kbdNull := false; kbdBytes := "\001")
      val negRaises = raisesExn (fn () => S.getKeyboardState (), fn Size => true | _ => false)
      val afterNegLive = RuneForeign.live ()

      (* Valid snapshot *)
      val () = (kbdCount := 4; kbdNull := false; kbdBytes := "\000\001\000\002")
      val snap = S.getKeyboardState ()
      val snapOk = Vector.length snap = 4
        andalso not (Vector.sub (snap, 0)) andalso Vector.sub (snap, 1)
        andalso not (Vector.sub (snap, 2)) andalso Vector.sub (snap, 3)

      (* Null pointer raises Error *)
      val () = (kbdCount := 0; kbdNull := true)
      val nullRaises = raisesExn (fn () => S.getKeyboardState (),
                                  fn S.Error {function = "SDL_GetKeyboardState", ...} => true | _ => false)

      (* Mouse state decodes buttons + float32 coordinates *)
      val () = (mouseButtons := IntInf.fromInt 5; mouseX := ~12.5; mouseY := 42.25)
      val ms = S.getMouseState ()
      val mouseOk = #buttons ms = 0w5 andalso Real.== (#x ms, ~12.5) andalso Real.== (#y ms, 42.25)

      val () = S.unload ()
    in
      check ("getKeyboardState negative count raises Size", negRaises);
      check ("getKeyboardState negative count does not leak pointer", afterNegLive = loadedLive);
      check ("getKeyboardState copies boolean vector", snapOk);
      check ("getKeyboardState null raises Error", nullRaises);
      check ("getMouseState decodes buttons and float32 coords", mouseOk);
      check ("keyboard/mouse test releases all foreign resources", RuneForeign.live () = base)
    end

  fun testEvents () =
    let
      val base = RuneForeign.live ()
      val () = (eventQueue := []; pendingTextPtr := NONE; activePolledText := NONE;
                pushEventShouldFail := false; currentText := "push-fail"; currentCap := 32;
                S.load []; S.init 0w0)

      (* Round-trip all supported event variants *)
      val () = S.pushEvent S.Quit
      val gotQuit = case S.pollEvent () of SOME S.Quit => true | _ => false

      val () = S.pushEvent (S.Window {window = 0w7, kind = 0w518, data1 = ~100, data2 = 250})
      val gotWin =
        case S.pollEvent () of
          SOME (S.Window {window = 0w7, kind = 0w518, data1 = ~100, data2 = 250}) => true
        | _ => false

      val () = S.pushEvent (S.Key {window = 0w3, down = true, repeated = true,
                                   key = 0wx61, scan = 4, modifiers = 0wxC0})
      val gotKey =
        case S.pollEvent () of
          SOME (S.Key {window = 0w3, down = true, repeated = true,
                       key = 0wx61, scan = 4, modifiers = 0wxC0}) => true
        | _ => false

      val () = S.pushEvent (S.MouseMotion {window = 0w2, x = ~3.5, y = 7.25, buttons = 0wx3})
      val gotMotion =
        case S.pollEvent () of
          SOME (S.MouseMotion {window = 0w2, x, y, buttons = 0wx3}) =>
            Real.== (x, ~3.5) andalso Real.== (y, 7.25)
        | _ => false

      val () = S.pushEvent (S.MouseButton {window = 0w2, down = false, button = 3, clicks = 2, x = 1.5, y = 2.5})
      val gotBtn =
        case S.pollEvent () of
          SOME (S.MouseButton {window = 0w2, down = false, button = 3, clicks = 2, x, y}) =>
            Real.== (x, 1.5) andalso Real.== (y, 2.5)
        | _ => false

      (* Text event: verifies VIEW-dependent release order and zero leak *)
      val () = S.pushEvent (S.Text {window = 0w9, text = "hello \206\187"})
      val gotText =
        case S.pollEvent () of
          SOME (S.Text {window = 0w9, text = "hello \206\187"}) => true
        | _ => false

      (* Text event with invalid UTF-8 during poll still releases both view and queued buffer *)
      val () = S.pushEvent (S.Text {window = 0w9, text = "ab"})
      val () =
        case !eventQueue of
          (_, SOME (textRes, _)) :: _ => RuneForeign.write (textRes, 0w0, "\255\254\000")
        | _ => ()
      val badPollText = raisesExn (fn () => S.pollEvent (), fn ForeignText.Error _ => true | _ => false)

      (* Validation errors on pushEvent *)
      val badWinKindLow = raisesExn (fn () => S.pushEvent (S.Window {window = 0w1, kind = 0w256, data1 = 0, data2 = 0}),
                                     fn Domain => true | _ => false)
      val badWinKindHigh = raisesExn (fn () => S.pushEvent (S.Window {window = 0w1, kind = 0w771, data1 = 0, data2 = 0}),
                                      fn Domain => true | _ => false)
      val badBtnNeg = raisesExn (fn () => S.pushEvent (S.MouseButton {window = 0w1, down = true, button = ~1, clicks = 1, x = 0.0, y = 0.0}),
                                 fn Domain => true | _ => false)
      val badBtnHi = raisesExn (fn () => S.pushEvent (S.MouseButton {window = 0w1, down = true, button = 256, clicks = 1, x = 0.0, y = 0.0}),
                                fn Domain => true | _ => false)
      val badClicksHi = raisesExn (fn () => S.pushEvent (S.MouseButton {window = 0w1, down = true, button = 1, clicks = 256, x = 0.0, y = 0.0}),
                                   fn Domain => true | _ => false)
      val badTextNul = raisesExn (fn () => S.pushEvent (S.Text {window = 0w1, text = "a\000b"}),
                                  fn Domain => true | _ => false)
      val badTextUtf8 = raisesExn (fn () => S.pushEvent (S.Text {window = 0w1, text = "\255"}),
                                   fn ForeignText.Error _ => true | _ => false)
      val badUnknown = raisesExn (fn () => S.pushEvent (S.Unknown 0w9999),
                                  fn S.Unsupported _ => true | _ => false)

      val badScanOverflow =
        case Int.maxInt of
          SOME m =>
            if IntInf.> (IntInf.fromInt m, maxI32Inf) then
              raisesExn (fn () => S.pushEvent (S.Key {window = 0w1, down = true, repeated = false,
                                                      key = 0w0, scan = m, modifiers = 0w0}),
                         fn Domain => true | _ => false)
            else true
        | NONE => true

      (* Failed SDL_PushEvent for Text frees allocated buffer immediately *)
      val () = pushEventShouldFail := true
      val pushFailRaises = raisesExn (fn () => S.pushEvent (S.Text {window = 0w1, text = "dropped"}),
                                      fn S.Error {function = "SDL_PushEvent", ...} => true | _ => false)
      val () = pushEventShouldFail := false

      (* Unconsumed Text event is freed by quit () *)
      val () = S.pushEvent (S.Text {window = 0w1, text = "left-for-quit"})
      val () = (eventQueue := []; activePolledText := NONE)
      val () = S.quit ()

      (* Unconsumed Text event pushed without init is freed by unload () *)
      val () = S.pushEvent (S.Text {window = 0w1, text = "left-for-unload"})
      val () = (eventQueue := []; activePolledText := NONE)
      val () = S.unload ()
    in
      check ("events: Quit round-trip", gotQuit);
      check ("events: Window round-trip", gotWin);
      check ("events: Key round-trip", gotKey);
      check ("events: MouseMotion round-trip", gotMotion);
      check ("events: MouseButton round-trip", gotBtn);
      check ("events: Text round-trip", gotText);
      check ("events: invalid UTF-8 Text poll raises ForeignText.Error", badPollText);
      check ("events: Window kind < FIRST raises Domain", badWinKindLow);
      check ("events: Window kind > LAST raises Domain", badWinKindHigh);
      check ("events: MouseButton button < 0 raises Domain", badBtnNeg);
      check ("events: MouseButton button > 255 raises Domain", badBtnHi);
      check ("events: MouseButton clicks > 255 raises Domain", badClicksHi);
      check ("events: Text embedded NUL raises Domain", badTextNul);
      check ("events: Text invalid UTF-8 raises ForeignText.Error", badTextUtf8);
      check ("events: Unknown push raises Unsupported", badUnknown);
      check ("events: Key scancode > INT32_MAX raises Domain", badScanOverflow);
      check ("events: failed pushEvent releases Text buffer", pushFailRaises);
      check ("events: all queued text and foreign resources released", RuneForeign.live () = base)
    end

  fun testSurfacePixelsAndLocks () =
    let
      val base = RuneForeign.live ()
      val surfBuf = ForeignMemory.allocate 48
      val pixBuf = ForeignMemory.allocate 16
      fun writeHeader (fmt, w, h, pitch) =
        (ForeignMemory.write (surfBuf, 4, encU32 fmt);
         ForeignMemory.write (surfBuf, 8, encI32 w);
         ForeignMemory.write (surfBuf, 12, encI32 h);
         ForeignMemory.write (surfBuf, 16, encI32 pitch))
      val rgba8888 = IntInf.fromInt 373694468
      val () = writeHeader (rgba8888, IntInf.fromInt 2, IntInf.fromInt 2, IntInf.fromInt 8)
      val initPix = "\001\002\003\004\005\006\007\008\009\010\011\012\013\014\015\016"
      val () = ForeignMemory.write (pixBuf, 0, initPix)
      val () = (surfaceBufRef := SOME surfBuf; pixelsBufRef := SOME pixBuf;
                pixelsNull := false; surfaceLockCount := 0; SSurf.load [])
      val surf = SSurf.createSurface {width = 2, height = 2, format = 0wx16462004}

      (* Normal read + write-back *)
      val readOk = SSurf.withSurfacePixels surf (fn {bytes, pitch, width, height, format} =>
        let
          val ok = width = 2 andalso height = 2 andalso pitch = 8 andalso format = 0wx16462004
                   andalso Word8Array.length bytes = 16
                   andalso Word8Array.sub (bytes, 0) = 0wx01
                   andalso Word8Array.sub (bytes, 15) = 0wx10
          val () = Word8Array.update (bytes, 0, 0wxAB)
          val () = Word8Array.update (bytes, 15, 0wxCD)
        in ok end)
      val wroteBackOk =
        ForeignMemory.read (pixBuf, 0, 1) = "\171"
        andalso ForeignMemory.read (pixBuf, 15, 1) = "\205"
        andalso !surfaceLockCount = 0

      (* Unmatched unlockSurface inside withSurfacePixels raises Busy immediately; write-back & unlock still succeed *)
      val unlockInsideBusy = SSurf.withSurfacePixels surf (fn {bytes, ...} =>
        let
          val busy = raisesExn (fn () => SSurf.unlockSurface surf, fn SSurf.Busy => true | _ => false)
          val () = Word8Array.update (bytes, 1, 0wx77)
        in busy andalso !surfaceLockCount = 1 end)
      val afterUnlockBusyOk = ForeignMemory.read (pixBuf, 1, 1) = "\119" andalso !surfaceLockCount = 0

      (* Balanced nested lockSurface + unlockSurface inside withSurfacePixels works *)
      val nestedLockOk = SSurf.withSurfacePixels surf (fn _ =>
        (SSurf.lockSurface surf;
         let val c2 = !surfaceLockCount
         in SSurf.unlockSurface surf; c2 = 2 andalso !surfaceLockCount = 1 end))
      val nestedAfterOk = !surfaceLockCount = 0

      (* Exception inside body still writes back and unlocks *)
      val exnPropagated = raisesExn (fn () =>
        SSurf.withSurfacePixels surf (fn {bytes, ...} => (Word8Array.update (bytes, 2, 0wx55); raise Fail "boom")),
        fn Fail "boom" => true | _ => false)
      val exnWroteBack = ForeignMemory.read (pixBuf, 2, 1) = "\085" andalso !surfaceLockCount = 0

      (* FourCC, UNKNOWN (0), and PIXELTYPE_UNKNOWN (0x10000000) rejected with Unsupported *)
      val () = writeHeader (IntInf.fromInt 842094169, IntInf.fromInt 2, IntInf.fromInt 2, IntInf.fromInt 8)
      val fourccRej = raisesExn (fn () => SSurf.withSurfacePixels surf (fn _ => ()),
                                 fn SSurf.Unsupported _ => true | _ => false)
      val () = writeHeader (IntInf.fromInt 0, IntInf.fromInt 2, IntInf.fromInt 2, IntInf.fromInt 8)
      val unknownFmtRej = raisesExn (fn () => SSurf.withSurfacePixels surf (fn _ => ()),
                                     fn SSurf.Unsupported _ => true | _ => false)
      val () = writeHeader (IntInf.fromInt 268435456, IntInf.fromInt 2, IntInf.fromInt 2, IntInf.fromInt 8)
      val zeroTypeRej = raisesExn (fn () => SSurf.withSurfacePixels surf (fn _ => ()),
                                   fn SSurf.Unsupported _ => true | _ => false)
      val fmtLockZero = !surfaceLockCount = 0

      (* Negative geometry and pitch*height overflow rejected with Size *)
      val () = writeHeader (rgba8888, IntInf.fromInt ~1, IntInf.fromInt 2, IntInf.fromInt 8)
      val negGeomRej = raisesExn (fn () => SSurf.withSurfacePixels surf (fn _ => ()),
                                  fn Size => true | _ => false)
      val () = writeHeader (rgba8888, IntInf.fromInt 2, maxI32Inf, maxI32Inf)
      val overflowRej = raisesExn (fn () => SSurf.withSurfacePixels surf (fn _ => ()),
                                   fn Size => true | _ => false)
      val geomLockZero = !surfaceLockCount = 0

      (* NULL pixels rejected with Unsupported *)
      val () = (writeHeader (rgba8888, IntInf.fromInt 2, IntInf.fromInt 2, IntInf.fromInt 8); pixelsNull := true)
      val nullPixRej = raisesExn (fn () => SSurf.withSurfacePixels surf (fn _ => ()),
                                  fn SSurf.Unsupported _ => true | _ => false)
      val () = pixelsNull := false

      (* Zero-size surface works with 0-length array *)
      val () = writeHeader (rgba8888, IntInf.fromInt 0, IntInf.fromInt 0, IntInf.fromInt 0)
      val zeroSizeOk = SSurf.withSurfacePixels surf (fn {bytes, ...} => Word8Array.length bytes = 0)

      (* fillSurfaceRect packed rect encoding and out-of-range coordinate check *)
      val () = SSurf.fillSurfaceRect (surf, SOME {x = ~5, y = 10, width = 20, height = 30}, 0wx11223344)
      val expectedRect = String.concat [encI32 (IntInf.fromInt ~5), encI32 (IntInf.fromInt 10),
                                        encI32 (IntInf.fromInt 20), encI32 (IntInf.fromInt 30)]
      val rectPackedOk = !lastRectBytes = expectedRect
      val rectOverflow =
        case Int.maxInt of
          SOME m =>
            if IntInf.> (IntInf.fromInt m, maxI32Inf) then
              raisesExn (fn () => SSurf.fillSurfaceRect (surf, SOME {x = m, y = 0, width = 1, height = 1}, 0w0),
                         fn Domain => true | _ => false)
            else true
        | NONE => true

      (* Unmatched unlockSurface on unlocked live surface raises Busy *)
      val unlockLiveBusy = raisesExn (fn () => SSurf.unlockSurface surf, fn SSurf.Busy => true | _ => false)

      (* After underlying resource closes, unlockSurface raises Closed (not Busy) *)
      val () = ForeignMemory.release surfBuf
      val unlockClosed = raisesExn (fn () => SSurf.unlockSurface surf, fn SSurf.Closed => true | _ => false)
      val () = ForeignMemory.release pixBuf
      val () = (surfaceBufRef := NONE; pixelsBufRef := NONE)
      val () = MockRawSurf.closeSession ()
    in
      check ("pixels: read & bulk copyVec", readOk);
      check ("pixels: write-back and unlock", wroteBackOk);
      check ("pixels: unmatched unlock inside scope raises Busy", unlockInsideBusy andalso afterUnlockBusyOk);
      check ("pixels: balanced nested lock/unlock inside scope", nestedLockOk andalso nestedAfterOk);
      check ("pixels: exception writes back and unlocks", exnPropagated andalso exnWroteBack);
      check ("pixels: rejects FourCC / UNKNOWN / zero pixeltype", fourccRej andalso unknownFmtRej andalso zeroTypeRej andalso fmtLockZero);
      check ("pixels: rejects negative dims and pitch*height overflow", negGeomRej andalso overflowRej andalso geomLockZero);
      check ("pixels: rejects NULL pixels", nullPixRej andalso !surfaceLockCount = 0);
      check ("pixels: zero-size surface succeeds", zeroSizeOk);
      check ("rect: packed SDL_Rect encoding matches target endianness", rectPackedOk);
      check ("rect: out-of-range coordinate raises Domain", rectOverflow);
      check ("locks: unlockSurface on unlocked live surface raises Busy", unlockLiveBusy);
      check ("locks: unlockSurface on closed surface raises Closed", unlockClosed);
      check ("pixels: all mock resources released", RuneForeign.live () = base)
    end

  fun testLifecycleAndClocks () =
    let
      val base = RuneForeign.live ()
      val closedBefore =
        raisesExn (fn () => S.getError (), fn S.Closed => true | _ => false)
        andalso raisesExn (fn () => S.init 0w0, fn S.Closed => true | _ => false)
        andalso raisesExn (fn () => S.quit (), fn S.Closed => true | _ => false)
        andalso raisesExn (fn () => S.unload (), fn S.Closed => true | _ => false)
        andalso raisesExn (fn () => S.pollEvent (), fn S.Closed => true | _ => false)
        andalso raisesExn (fn () => S.pushEvent S.Quit, fn S.Closed => true | _ => false)
        andalso raisesExn (fn () => S.getKeyboardState (), fn S.Closed => true | _ => false)
        andalso raisesExn (fn () => S.getMouseState (), fn S.Closed => true | _ => false)
        andalso raisesExn (fn () => S.getTicks (), fn S.Closed => true | _ => false)

      val () = (setMainReadyCount := 0; S.load [])
      val doubleLoadBusy = raisesExn (fn () => S.load [], fn S.Busy => true | _ => false)
      val () = S.init 0w32
      val unloadInitBusy = raisesExn (fn () => S.unload (), fn S.Busy => true | _ => false)
      val () = S.quit ()
      (* Second init after quit must call SDL_SetMainReady again *)
      val () = S.init 0w32
      val readyTwice = !setMainReadyCount = 2

      val bigTick = IntInf.+ (IntInf.<< (IntInf.fromInt 1, 0w63), IntInf.fromInt 42)
      val () = (ticksVal := bigTick; ticksNsVal := IntInf.fromInt 123456789;
                perfCounterVal := IntInf.fromInt 987654321; perfFreqVal := IntInf.fromInt 1000000;
                clipHas := true; lastDelay := 0w0)
      val gotTicks = S.getTicks () = Word64.orb (0wx8000000000000000, 0w42)
      val gotTicksNs = S.getTicksNS () = 0w123456789
      val gotPerfC = S.getPerformanceCounter () = 0w987654321
      val gotPerfF = S.getPerformanceFrequency () = 0w1000000
      val gotClipHas = S.hasClipboardText ()
      val () = (S.clearError (); S.setHint ("SDL_TEST", "1"); S.delay 0w77)
      val gotDelay = !lastDelay = 0w77

      val () = S.quit ()
      val () = S.unload ()
    in
      check ("lifecycle: calls before load raise Closed", closedBefore);
      check ("lifecycle: double load raises Busy", doubleLoadBusy);
      check ("lifecycle: unload while initialized raises Busy", unloadInitBusy);
      check ("lifecycle: quit resets ready so re-init calls SetMainReady", readyTwice);
      check ("clocks: 64-bit unsigned results decoded cleanly",
             gotTicks andalso gotTicksNs andalso gotPerfC andalso gotPerfF andalso gotClipHas andalso gotDelay);
      check ("lifecycle: all foreign resources released", RuneForeign.live () = base)
    end

  val tests =
    Test.describe "sdl"
      [Test.it "cstring-chunked-b55" testCStringChunked,
       Test.it "enum-signed-format" testEnumSignedFormat,
       Test.it "keyboard-and-mouse" testKeyboardAndMouse,
       Test.it "events" testEvents,
       Test.it "surface-pixels-and-locks" testSurfacePixelsAndLocks,
       Test.it "lifecycle-and-clocks" testLifecycleAndClocks]
end

structure SdlMain = Main (struct val name = "sdl" val tests = SdlTests.tests end)
val () = SdlMain.main ()
