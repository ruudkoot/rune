(* Implements: SDL *)
functor SDLFn (structure Raw : SDL_NATIVE_RAW
               structure Layout : SDL_NATIVE_LAYOUT) :> SDL =
struct
  type rect = {x : int, y : int, width : int, height : int}
  type frect = {x : real, y : real, width : real, height : real}
  datatype event =
      Quit
    | Window of {window : Word32.word, kind : Word32.word, data1 : int, data2 : int}
    | Key of {window : Word32.word, down : bool, repeated : bool, key : Word32.word,
              scan : int, modifiers : Word16.word}
    | Text of {window : Word32.word, text : string}
    | MouseMotion of {window : Word32.word, x : real, y : real, buttons : Word32.word}
    | MouseButton of {window : Word32.word, down : bool, button : int, clicks : int, x : real, y : real}
    | Unknown of Word32.word
  exception Error of {function : string, message : string}
  exception Unsupported of string
  exception Closed
  exception Busy

  datatype handleValue = Handle of {
    owner : ForeignOwner.owner ref,
    children : int ref,
    parent : int ref option,
    locks : int ref,
    pixelScopes : int ref
  }
  type window = handleValue
  type surface = handleValue
  type renderer = handleValue
  type texture = handleValue

  type loadedSession = {
    raw : Raw.session,
    destroyWindow : RuneForeign.resource,
    destroySurface : RuneForeign.resource,
    destroyRenderer : RuneForeign.resource,
    destroyTexture : RuneForeign.resource,
    free : RuneForeign.resource
  }

  val loaded = ref (NONE : loadedSession option)
  val initialized = ref false
  val ready = ref false
  val resources = ref 0
  val queuedText = ref ([] : ForeignMemory.buffer list)

  fun loadedSession () = case !loaded of SOME s => s | NONE => raise Closed
  fun session () = #raw (loadedSession ())
  fun constant name = Layout.constant name
  fun call name arguments = Raw.call (session ()) name arguments
  fun signed n = RuneForeign.Signed (Int64.fromInt n)
  fun unsigned32 (w : Word32.word) = RuneForeign.Unsigned (Word64.fromLarge (Word32.toLarge w))
  fun address p = RuneForeign.Address (SOME p)
  val null = RuneForeign.Address NONE

  fun status (r : RuneForeign.result) =
    let
      val bytes = #bytes r
      val n = String.size bytes
      fun anyNonZero i =
        if i = n then false
        else if String.sub (bytes, i) <> #"\000" then true
        else anyNonZero (i + 1)
    in
      if n >= 1 andalso n <= 16 then anyNonZero 0
      else ForeignBytes.value {signed = false, littleEndian = true, bytes = bytes} <> IntInf.fromInt 0
    end

  fun resultWord64 (r : RuneForeign.result) : Word64.word =
    let
      val bytes = #bytes r
      val n = String.size bytes
      fun loop (i, acc) =
        if i < 0 then acc
        else
          let val b = Word64.fromInt (Char.ord (String.sub (bytes, i)))
          in loop (i - 1, Word64.orb (Word64.<< (acc, 0w8), b)) end
    in
      if n >= 1 andalso n <= 8 then loop (n - 1, 0w0)
      else Word64.fromLargeInt (ForeignBytes.value {signed = false, littleEndian = true, bytes = bytes})
    end

  fun word32 (r : RuneForeign.result) = Word32.fromLarge (Word64.toLarge (resultWord64 r))
  fun word64 (r : RuneForeign.result) = resultWord64 r
  fun release p = RuneForeign.release p

  fun withPointer r body =
    case #pointer (r : RuneForeign.result) of
      NONE => body NONE
    | SOME p =>
        ForeignScope.withScope (fn scope =>
          (ignore (ForeignScope.defer (scope, fn () => release p));
           body (SOME p)))

  fun cString pointer =
    let
      val maxLen = 1048576
      val chunkBytes = 64
      fun decodeChunks chunks =
        ForeignText.decode {
          encoding = ForeignText.Utf8,
          littleEndian = Layout.littleEndian,
          terminated = false,
          bytes = String.concat (rev chunks)
        }
      fun findNul (s, i, n) =
        if i >= n then NONE
        else if String.sub (s, i) = #"\000" then SOME i
        else findNul (s, i + 1, n)
      fun readByte (offset, chunks) =
        if offset >= maxLen then raise Size
        else
          let val byte = RuneForeign.read (pointer, Word64.fromInt offset, 1)
          in
            if byte = "\000" then decodeChunks chunks
            else readByte (offset + 1, byte :: chunks)
          end
      fun readChunk (offset, chunks) =
        if offset >= maxLen then raise Size
        else
          let
            val n = Int.min (chunkBytes, maxLen - offset)
            val chunkOpt =
              SOME (RuneForeign.read (pointer, Word64.fromInt offset, n))
              handle RuneForeign.Error _ => NONE
          in
            case chunkOpt of
              NONE => readByte (offset, chunks)
            | SOME chunk =>
                let val len = String.size chunk
                in
                  case findNul (chunk, 0, len) of
                    SOME nulIdx => decodeChunks (String.substring (chunk, 0, nulIdx) :: chunks)
                  | NONE =>
                      if len = 0 then raise Size
                      else readChunk (offset + len, chunk :: chunks)
                end
          end
    in
      readChunk (0, [])
    end

  fun getError () =
    withPointer (call "SDL_GetError" [])
      (fn NONE => "SDL returned a null error string" | SOME p => cString p)

  fun failed name = raise Error {function = name, message = getError ()}

  fun checked name arguments =
    let val result = call name arguments
    in if status result then () else failed name end

  fun unitCall name arguments = ignore (call name arguments)

  fun encodeCString text =
    let
      val bytes = ForeignText.encode {
        encoding = ForeignText.Utf8,
        littleEndian = Layout.littleEndian,
        terminated = false,
        text = text
      }
      val () = if CharVector.exists (fn c => c = #"\000") bytes then raise Domain else ()
    in
      bytes ^ "\000"
    end

  fun withString text body =
    ForeignMemory.withBytes (encodeCString text) (fn buffer => body (address (ForeignMemory.raw buffer)))

  fun withOptionalString NONE body = body null
    | withOptionalString (SOME text) body = withString text body

  fun withHandle (Handle {owner, ...}) body =
    ForeignOwner.withBorrow (!owner) body
    handle ForeignOwner.Closed => raise Closed
         | ForeignOwner.Busy => raise Busy

  fun depend (Handle {children, ...}) = children

  fun adopt name destructor parent (result : RuneForeign.result) =
    case #pointer result of
      NONE => failed name
    | SOME pointer =>
        let
          val owner =
            ForeignOwner.adopt {
              pointer = pointer,
              destructor = {call = destructor, arguments = fn p => [address p], failure = RuneForeign.NoFailure}
            }
            handle ForeignOwner.AlreadyOwned => (RuneForeign.release pointer; raise ForeignOwner.AlreadyOwned)
                 | e =>
                     ((ignore (RuneForeign.dispose {
                         resource = pointer,
                         call = destructor,
                         arguments = [address pointer],
                         failure = RuneForeign.NoFailure})
                       handle _ => ());
                      raise e)
          val () = Option.app (fn n => n := !n + 1) parent
          val () = resources := !resources + 1
        in
          Handle {owner = ref owner, children = ref 0, parent = parent, locks = ref 0, pixelScopes = ref 0}
        end

  fun destroy (Handle {owner, children, parent, locks, pixelScopes}) =
    if !children <> 0 orelse !locks <> 0 orelse !pixelScopes <> 0 then raise Busy
    else
      (ForeignOwner.close (!owner);
       resources := !resources - 1;
       Option.app (fn n => n := !n - 1) parent)
      handle ForeignOwner.Closed => raise Closed
           | ForeignOwner.Busy => raise Busy

  fun releaseBuffers (bs : ForeignMemory.buffer list) =
    let
      fun loop ([], first) = (case first of NONE => () | SOME e => raise e)
        | loop (b :: rest, first) =
            let
              val next = (ForeignMemory.release b; first)
                handle e => (case first of NONE => SOME e | SOME _ => first)
            in
              loop (rest, next)
            end
    in
      loop (bs, NONE)
    end

  fun releaseQueuedText () =
    let
      val pending = !queuedText
      val () = queuedText := []
    in
      releaseBuffers pending
    end

  fun load libraries =
    let
      val () = case !loaded of NONE => () | SOME _ => raise Busy
      val target = RuneForeign.target ()
      val () =
        if #pointerBytes target = Layout.pointerBytes andalso #littleEndian target = Layout.littleEndian
        then ()
        else raise Unsupported "generated SDL target differs from this runtime"
      val native = Raw.openSession {libraries = libraries}
      val prepared =
        {raw = native,
         destroyWindow = Raw.prepare native "SDL_DestroyWindow",
         destroySurface = Raw.prepare native "SDL_DestroySurface",
         destroyRenderer = Raw.prepare native "SDL_DestroyRenderer",
         destroyTexture = Raw.prepare native "SDL_DestroyTexture",
         free = Raw.prepare native "SDL_free"}
        handle e => ((Raw.closeSession native handle _ => ()); raise e)
    in
      loaded := SOME prepared
    end

  fun unload () =
    let val s = loadedSession ()
    in
      if !resources <> 0 orelse !initialized then raise Busy
      else (releaseQueuedText (); Raw.closeSession (#raw s); loaded := NONE; ready := false)
    end

  fun setMainReady () = if !ready then () else (unitCall "SDL_SetMainReady" []; ready := true)

  fun init flags =
    (setMainReady ();
     checked "SDL_Init" [unsigned32 flags];
     initialized := true)

  fun initSubSystem flags =
    (setMainReady ();
     checked "SDL_InitSubSystem" [unsigned32 flags];
     initialized := true)

  fun quitSubSystem flags =
    let val _ = session ()
    in
      if !resources <> 0 then raise Busy
      else unitCall "SDL_QuitSubSystem" [unsigned32 flags]
    end

  fun quit () =
    let val _ = session ()
    in
      if !resources <> 0 then raise Busy
      else
        (unitCall "SDL_Quit" [];
         initialized := false;
         ready := false;
         releaseQueuedText ())
    end

  fun clearError () = checked "SDL_ClearError" []

  (* Lazily cached target struct layouts and event constants *)
  type rectLayoutInfo = {size : int, x : int, y : int, w : int, h : int, packed : bool}
  val rectLayoutCache = ref (NONE : rectLayoutInfo option)
  fun rectLayout () =
    case !rectLayoutCache of
      SOME info => info
    | NONE =>
        let
          val size = Layout.sizeOf "SDL_Rect"
          val x = Layout.offset ("SDL_Rect", ["x"])
          val y = Layout.offset ("SDL_Rect", ["y"])
          val w = Layout.offset ("SDL_Rect", ["w"])
          val h = Layout.offset ("SDL_Rect", ["h"])
          val info = {size = size, x = x, y = y, w = w, h = h,
                      packed = size = 16 andalso x = 0 andalso y = 4 andalso w = 8 andalso h = 12}
        in
          rectLayoutCache := SOME info;
          info
        end

  val frectLayoutCache = ref (NONE : rectLayoutInfo option)
  fun frectLayout () =
    case !frectLayoutCache of
      SOME info => info
    | NONE =>
        let
          val size = Layout.sizeOf "SDL_FRect"
          val x = Layout.offset ("SDL_FRect", ["x"])
          val y = Layout.offset ("SDL_FRect", ["y"])
          val w = Layout.offset ("SDL_FRect", ["w"])
          val h = Layout.offset ("SDL_FRect", ["h"])
          val info = {size = size, x = x, y = y, w = w, h = h,
                      packed = size = 16 andalso x = 0 andalso y = 4 andalso w = 8 andalso h = 12}
        in
          frectLayoutCache := SOME info;
          info
        end

  type surfaceLayoutInfo = {size : int, w : int, h : int, pitch : int, format : int}
  val surfaceLayoutCache = ref (NONE : surfaceLayoutInfo option)
  fun surfaceLayout () =
    case !surfaceLayoutCache of
      SOME info => info
    | NONE =>
        let
          val info = {
            size = Layout.sizeOf "SDL_Surface",
            w = Layout.offset ("SDL_Surface", ["w"]),
            h = Layout.offset ("SDL_Surface", ["h"]),
            pitch = Layout.offset ("SDL_Surface", ["pitch"]),
            format = Layout.offset ("SDL_Surface", ["format"])
          }
        in
          surfaceLayoutCache := SOME info;
          info
        end

  type eventLayoutInfo = {
    size : int,
    cQuit : Word32.word,
    cWindowFirst : Word32.word,
    cWindowLast : Word32.word,
    cKeyDown : Word32.word,
    cKeyUp : Word32.word,
    cTextInput : Word32.word,
    cMouseMotion : Word32.word,
    cMouseButtonDown : Word32.word,
    cMouseButtonUp : Word32.word,
    offType : int,
    offWindowId : int,
    offWindowData1 : int,
    offWindowData2 : int,
    offKeyWindowId : int,
    offKeyDown : int,
    offKeyRepeat : int,
    offKeyKey : int,
    offKeyScancode : int,
    offKeyMod : int,
    offTextWindowId : int,
    offMotionWindowId : int,
    offMotionX : int,
    offMotionY : int,
    offMotionState : int,
    offButtonWindowId : int,
    offButtonDown : int,
    offButtonButton : int,
    offButtonClicks : int,
    offButtonX : int,
    offButtonY : int
  }
  val eventLayoutCache = ref (NONE : eventLayoutInfo option)
  fun eventLayout () =
    case !eventLayoutCache of
      SOME info => info
    | NONE =>
        let
          fun off path = Layout.offset ("SDL_Event", path)
          fun c name = Word32.fromLargeInt (Layout.constant name)
          val info = {
            size = Layout.sizeOf "SDL_Event",
            cQuit = c "SDL_EVENT_QUIT",
            cWindowFirst = c "SDL_EVENT_WINDOW_FIRST",
            cWindowLast = c "SDL_EVENT_WINDOW_LAST",
            cKeyDown = c "SDL_EVENT_KEY_DOWN",
            cKeyUp = c "SDL_EVENT_KEY_UP",
            cTextInput = c "SDL_EVENT_TEXT_INPUT",
            cMouseMotion = c "SDL_EVENT_MOUSE_MOTION",
            cMouseButtonDown = c "SDL_EVENT_MOUSE_BUTTON_DOWN",
            cMouseButtonUp = c "SDL_EVENT_MOUSE_BUTTON_UP",
            offType = off ["type"],
            offWindowId = off ["window", "windowID"],
            offWindowData1 = off ["window", "data1"],
            offWindowData2 = off ["window", "data2"],
            offKeyWindowId = off ["key", "windowID"],
            offKeyDown = off ["key", "down"],
            offKeyRepeat = off ["key", "repeat"],
            offKeyKey = off ["key", "key"],
            offKeyScancode = off ["key", "scancode"],
            offKeyMod = off ["key", "mod"],
            offTextWindowId = off ["text", "windowID"],
            offMotionWindowId = off ["motion", "windowID"],
            offMotionX = off ["motion", "x"],
            offMotionY = off ["motion", "y"],
            offMotionState = off ["motion", "state"],
            offButtonWindowId = off ["button", "windowID"],
            offButtonDown = off ["button", "down"],
            offButtonButton = off ["button", "button"],
            offButtonClicks = off ["button", "clicks"],
            offButtonX = off ["button", "x"],
            offButtonY = off ["button", "y"]
          }
        in
          eventLayoutCache := SOME info;
          info
        end

  (* Direct target-endian scalar codecs *)
  fun decodeU8At (bytes : string, offset : int) : int =
    Char.ord (String.sub (bytes, offset))

  fun decodeU16At (bytes : string, offset : int) : Word16.word =
    let
      fun byteAt i = Word16.fromInt (Char.ord (String.sub (bytes, offset + i)))
      val (b0, b1) =
        if Layout.littleEndian then (byteAt 0, byteAt 1)
        else (byteAt 1, byteAt 0)
    in
      Word16.orb (b0, Word16.<< (b1, 0w8))
    end

  fun decodeU32At (bytes : string, offset : int) : Word32.word =
    let
      fun byteAt i = Word32.fromInt (Char.ord (String.sub (bytes, offset + i)))
      val (b0, b1, b2, b3) =
        if Layout.littleEndian then (byteAt 0, byteAt 1, byteAt 2, byteAt 3)
        else (byteAt 3, byteAt 2, byteAt 1, byteAt 0)
    in
      Word32.orb (Word32.orb (b0, Word32.<< (b1, 0w8)),
                  Word32.orb (Word32.<< (b2, 0w16), Word32.<< (b3, 0w24)))
    end

  fun decodeI32At (bytes : string, offset : int) : int =
    Word32.toIntX (decodeU32At (bytes, offset))

  fun decodeF32At (bytes : string, offset : int) : real =
    ForeignBytes.real32Value {
      littleEndian = Layout.littleEndian,
      bytes = String.substring (bytes, offset, 4)
    }

  fun encodeU8 (n : int) : string =
    if n < 0 orelse n > 255 then raise Domain
    else String.str (Char.chr n)

  fun encodeU16 (w : Word16.word) : string =
    let
      val b0 = Char.chr (Word16.toInt (Word16.andb (w, 0wxFF)))
      val b1 = Char.chr (Word16.toInt (Word16.>> (w, 0w8)))
    in
      if Layout.littleEndian then String.implode [b0, b1]
      else String.implode [b1, b0]
    end

  fun encodeU32 (w : Word32.word) : string =
    let
      val b0 = Char.chr (Word32.toInt (Word32.andb (w, 0wxFF)))
      val b1 = Char.chr (Word32.toInt (Word32.andb (Word32.>> (w, 0w8), 0wxFF)))
      val b2 = Char.chr (Word32.toInt (Word32.andb (Word32.>> (w, 0w16), 0wxFF)))
      val b3 = Char.chr (Word32.toInt (Word32.>> (w, 0w24)))
    in
      if Layout.littleEndian then String.implode [b0, b1, b2, b3]
      else String.implode [b3, b2, b1, b0]
    end

  fun encodeI32 (n : int) : string =
    let val _ = Int32.fromInt n handle Overflow => raise Domain
    in encodeU32 (Word32.fromInt n) end

  fun encodeF32 (x : real) : string =
    ForeignBytes.real32 {littleEndian = Layout.littleEndian, value = x}

  fun withAllocation size body =
    ForeignScope.withScope (fn scope =>
      let
        val buffer = ForeignMemory.allocate size
        val _ = ForeignScope.defer (scope, fn () => ForeignMemory.release buffer)
      in
        body buffer
      end)

  fun createWindow {title, width, height, flags} =
    let val s = loadedSession ()
    in
      withString title (fn titlePtr =>
        adopt "SDL_CreateWindow" (#destroyWindow s) NONE
          (call "SDL_CreateWindow" [titlePtr, signed width, signed height, RuneForeign.Unsigned flags]))
    end

  val destroyWindow = destroy

  fun getWindowID window =
    withHandle window (fn p =>
      let
        val result = call "SDL_GetWindowID" [address p]
        val value = word32 result
      in
        if value = 0w0 then failed "SDL_GetWindowID" else value
      end)

  fun setWindowTitle (window, title) =
    withHandle window (fn p =>
      withString title (fn text => checked "SDL_SetWindowTitle" [address p, text]))

  fun getWindowSize window =
    withHandle window (fn p =>
      withAllocation 8 (fn b =>
        ForeignScope.withScope (fn scope =>
          let
            val w = ForeignMemory.slice (b, 0, 4)
            val _ = ForeignScope.defer (scope, fn () => ForeignMemory.release w)
            val h = ForeignMemory.slice (b, 4, 4)
            val _ = ForeignScope.defer (scope, fn () => ForeignMemory.release h)
            val () = checked "SDL_GetWindowSize" [address p, address (ForeignMemory.raw w), address (ForeignMemory.raw h)]
            val bytes = ForeignMemory.read (b, 0, 8)
          in
            {width = decodeI32At (bytes, 0), height = decodeI32At (bytes, 4)}
          end)))

  fun setWindowSize (window, w, h) =
    withHandle window (fn p => checked "SDL_SetWindowSize" [address p, signed w, signed h])

  fun setWindowPosition (window, x, y) =
    withHandle window (fn p => checked "SDL_SetWindowPosition" [address p, signed x, signed y])

  fun setHint (name, value) =
    let val _ = session ()
    in
      withString name (fn namePtr =>
        withString value (fn valuePtr => checked "SDL_SetHint" [namePtr, valuePtr]))
    end

  fun windowOperation name window = withHandle window (fn p => checked name [address p])
  val showWindow = windowOperation "SDL_ShowWindow"
  val hideWindow = windowOperation "SDL_HideWindow"
  val startTextInput = windowOperation "SDL_StartTextInput"
  val stopTextInput = windowOperation "SDL_StopTextInput"

  fun decodeEvent (ev : eventLayoutInfo) buffer =
    let
      val bytes = ForeignMemory.read (buffer, 0, #size ev)
      val kind = decodeU32At (bytes, #offType ev)
    in
      if kind = #cQuit ev then Quit
      else if Word32.>= (kind, #cWindowFirst ev) andalso Word32.<= (kind, #cWindowLast ev) then
        Window {
          window = decodeU32At (bytes, #offWindowId ev),
          kind = kind,
          data1 = decodeI32At (bytes, #offWindowData1 ev),
          data2 = decodeI32At (bytes, #offWindowData2 ev)
        }
      else if kind = #cKeyDown ev orelse kind = #cKeyUp ev then
        Key {
          window = decodeU32At (bytes, #offKeyWindowId ev),
          down = decodeU8At (bytes, #offKeyDown ev) <> 0,
          repeated = decodeU8At (bytes, #offKeyRepeat ev) <> 0,
          key = decodeU32At (bytes, #offKeyKey ev),
          scan = decodeI32At (bytes, #offKeyScancode ev),
          modifiers = decodeU16At (bytes, #offKeyMod ev)
        }
      else if kind = #cTextInput ev then
        let
          val windowId = decodeU32At (bytes, #offTextWindowId ev)
          val pointer = call "rf_field_SDL_TextInputEvent_text_get" [address (ForeignMemory.raw buffer)]
          val consumed = ref ([] : ForeignMemory.buffer list)
          fun releaseConsumed () =
            let val bs = !consumed
            in consumed := []; releaseBuffers bs end
        in
          ForeignScope.withScope (fn scope =>
            (ignore (ForeignScope.defer (scope, releaseConsumed));
             withPointer pointer (fn
               NONE => Text {window = windowId, text = ""}
             | SOME p =>
                 let
                   val (matched, pending) =
                     List.partition (fn b => RuneForeign.sameAddress (ForeignMemory.raw b, p)) (!queuedText)
                   val () = (queuedText := pending; consumed := matched)
                 in
                   Text {window = windowId, text = cString p}
                 end)))
        end
      else if kind = #cMouseMotion ev then
        MouseMotion {
          window = decodeU32At (bytes, #offMotionWindowId ev),
          x = decodeF32At (bytes, #offMotionX ev),
          y = decodeF32At (bytes, #offMotionY ev),
          buttons = decodeU32At (bytes, #offMotionState ev)
        }
      else if kind = #cMouseButtonDown ev orelse kind = #cMouseButtonUp ev then
        MouseButton {
          window = decodeU32At (bytes, #offButtonWindowId ev),
          down = decodeU8At (bytes, #offButtonDown ev) <> 0,
          button = decodeU8At (bytes, #offButtonButton ev),
          clicks = decodeU8At (bytes, #offButtonClicks ev),
          x = decodeF32At (bytes, #offButtonX ev),
          y = decodeF32At (bytes, #offButtonY ev)
        }
      else Unknown kind
    end

  fun eventCall name arguments =
    let
      val _ = session ()
      val ev = eventLayout ()
    in
      withAllocation (#size ev) (fn buffer =>
        let val result = call name (address (ForeignMemory.raw buffer) :: arguments)
        in if status result then SOME (decodeEvent ev buffer) else NONE end)
    end

  fun pollEvent () = eventCall "SDL_PollEvent" []
  fun waitEvent () = case eventCall "SDL_WaitEvent" [] of SOME e => e | NONE => failed "SDL_WaitEvent"
  fun waitEventTimeout milliseconds = eventCall "SDL_WaitEventTimeout" [signed milliseconds]

  fun pushEvent value =
    let
      val _ = session ()
      val ev = eventLayout ()
      fun writeAt (buffer, offset, bytes) = ForeignMemory.write (buffer, offset, bytes)
      fun push buffer = checked "SDL_PushEvent" [address (ForeignMemory.raw buffer)]
    in
      case value of
        Quit =>
          withAllocation (#size ev) (fn buffer =>
            (writeAt (buffer, #offType ev, encodeU32 (#cQuit ev));
             push buffer))
      | Window {window, kind = eventKind, data1, data2} =>
          let
            val () =
              if Word32.< (eventKind, #cWindowFirst ev) orelse Word32.> (eventKind, #cWindowLast ev)
              then raise Domain
              else ()
            val bData1 = encodeI32 data1
            val bData2 = encodeI32 data2
          in
            withAllocation (#size ev) (fn buffer =>
              (writeAt (buffer, #offType ev, encodeU32 eventKind);
               writeAt (buffer, #offWindowId ev, encodeU32 window);
               writeAt (buffer, #offWindowData1 ev, bData1);
               writeAt (buffer, #offWindowData2 ev, bData2);
               push buffer))
          end
      | Key {window, down, repeated, key, scan, modifiers} =>
          let val bScan = encodeI32 scan
          in
            withAllocation (#size ev) (fn buffer =>
              (writeAt (buffer, #offType ev, encodeU32 (if down then #cKeyDown ev else #cKeyUp ev));
               writeAt (buffer, #offKeyWindowId ev, encodeU32 window);
               writeAt (buffer, #offKeyDown ev, encodeU8 (if down then 1 else 0));
               writeAt (buffer, #offKeyRepeat ev, encodeU8 (if repeated then 1 else 0));
               writeAt (buffer, #offKeyKey ev, encodeU32 key);
               writeAt (buffer, #offKeyScancode ev, bScan);
               writeAt (buffer, #offKeyMod ev, encodeU16 modifiers);
               push buffer))
          end
      | Text {window, text} =>
          let val cstr = encodeCString text
          in
            withAllocation (#size ev) (fn buffer =>
              ForeignScope.withScope (fn scope =>
                let
                  val native = ForeignMemory.fromBytes cstr
                  val ticket = ForeignScope.defer (scope, fn () => ForeignMemory.release native)
                  val () = writeAt (buffer, #offType ev, encodeU32 (#cTextInput ev))
                  val () = writeAt (buffer, #offTextWindowId ev, encodeU32 window)
                  val () = unitCall "rf_field_SDL_TextInputEvent_text_set"
                    [address (ForeignMemory.raw buffer), address (ForeignMemory.raw native)]
                  val () = push buffer
                  val () = queuedText := native :: !queuedText
                in
                  ForeignScope.cancel ticket
                end))
          end
      | MouseMotion {window, x, y, buttons} =>
          withAllocation (#size ev) (fn buffer =>
            (writeAt (buffer, #offType ev, encodeU32 (#cMouseMotion ev));
             writeAt (buffer, #offMotionWindowId ev, encodeU32 window);
             writeAt (buffer, #offMotionX ev, encodeF32 x);
             writeAt (buffer, #offMotionY ev, encodeF32 y);
             writeAt (buffer, #offMotionState ev, encodeU32 buttons);
             push buffer))
      | MouseButton {window, down, button, clicks, x, y} =>
          let
            val bButton = encodeU8 button
            val bClicks = encodeU8 clicks
          in
            withAllocation (#size ev) (fn buffer =>
              (writeAt (buffer, #offType ev, encodeU32 (if down then #cMouseButtonDown ev else #cMouseButtonUp ev));
               writeAt (buffer, #offButtonWindowId ev, encodeU32 window);
               writeAt (buffer, #offButtonButton ev, bButton);
               writeAt (buffer, #offButtonDown ev, encodeU8 (if down then 1 else 0));
               writeAt (buffer, #offButtonClicks ev, bClicks);
               writeAt (buffer, #offButtonX ev, encodeF32 x);
               writeAt (buffer, #offButtonY ev, encodeF32 y);
               push buffer))
          end
      | Unknown _ => raise Unsupported "pushing an unknown event needs explicit raw SDL_Event storage"
    end

  fun getKeyboardState () =
    let val _ = session ()
    in
      withAllocation 4 (fn count =>
        withPointer (call "SDL_GetKeyboardState" [address (ForeignMemory.raw count)]) (fn
          NONE => failed "SDL_GetKeyboardState"
        | SOME p =>
            let val n = decodeI32At (ForeignMemory.read (count, 0, 4), 0)
            in
              if n < 0 then raise Size
              else
                ForeignScope.withScope (fn scope =>
                  let
                    val b = ForeignMemory.pointer {pointer = p, length = n}
                    val _ = ForeignScope.defer (scope, fn () => ForeignMemory.release b)
                    val bytes = ForeignMemory.read (b, 0, n)
                  in
                    Vector.tabulate (n, fn i => String.sub (bytes, i) <> #"\000")
                  end)
            end))
    end

  fun getMouseState () =
    let val _ = session ()
    in
      withAllocation 8 (fn b =>
        ForeignScope.withScope (fn scope =>
          let
            val x = ForeignMemory.slice (b, 0, 4)
            val _ = ForeignScope.defer (scope, fn () => ForeignMemory.release x)
            val y = ForeignMemory.slice (b, 4, 4)
            val _ = ForeignScope.defer (scope, fn () => ForeignMemory.release y)
            val buttons = word32 (call "SDL_GetMouseState" [address (ForeignMemory.raw x), address (ForeignMemory.raw y)])
            val bytes = ForeignMemory.read (b, 0, 8)
          in
            {buttons = buttons, x = decodeF32At (bytes, 0), y = decodeF32At (bytes, 4)}
          end))
    end

  fun createSurface {width, height, format} =
    let
      val s = loadedSession ()
      val fmtArg =
        if Layout.enumSigned then
          RuneForeign.Signed (Int64.fromLarge (Word32.toLargeIntX format))
        else
          unsigned32 format
    in
      adopt "SDL_CreateSurface" (#destroySurface s) NONE
        (call "SDL_CreateSurface" [signed width, signed height, fmtArg])
    end

  val destroySurface = destroy

  fun lockSurface (surface as Handle {locks, ...}) =
    withHandle surface (fn p => (checked "SDL_LockSurface" [address p]; locks := !locks + 1))

  fun unlockSurface (surface as Handle {locks, pixelScopes, ...}) =
    withHandle surface (fn p =>
      if !locks <= !pixelScopes then raise Busy
      else (unitCall "SDL_UnlockSurface" [address p]; locks := !locks - 1))

  fun withSurfacePixels (surface as Handle {pixelScopes, ...}) body =
    let val () = lockSurface surface
    in
      pixelScopes := !pixelScopes + 1;
      ForeignScope.withScope (fn scope =>
        (ignore (ForeignScope.defer (scope, fn () => (pixelScopes := !pixelScopes - 1; unlockSurface surface)));
         withHandle surface (fn pointer =>
           let
             val {size, w = wOff, h = hOff, pitch = pitchOff, format = fmtOff} = surfaceLayout ()
             val (width, height, pitch, format) =
               ForeignScope.withScope (fn objScope =>
                 let
                   val object = ForeignMemory.pointer {pointer = pointer, length = size}
                   val _ = ForeignScope.defer (objScope, fn () => ForeignMemory.release object)
                   val bytes = ForeignMemory.read (object, 0, size)
                 in
                   (decodeI32At (bytes, wOff),
                    decodeI32At (bytes, hOff),
                    decodeI32At (bytes, pitchOff),
                    decodeU32At (bytes, fmtOff))
                 end)
             val () =
               if Word32.>> (format, 0w28) = 0w1
                  andalso Word32.andb (Word32.>> (format, 0w24), 0wxF) <> 0w0
               then ()
               else raise Unsupported "pixel scopes require an uncompressed SDL pixel format"
             val () = if width >= 0 andalso height >= 0 andalso pitch >= 0 then () else raise Size
             val lengthInf = IntInf.* (IntInf.fromInt pitch, IntInf.fromInt height)
             val length =
               if IntInf.> (lengthInf, IntInf.fromInt Word8Array.maxLen) then raise Size
               else IntInf.toInt lengthInf
             val result = call "rf_field_SDL_Surface_pixels_get" [address pointer]
           in
             withPointer result (fn
               NONE => raise Unsupported "surface has no accessible pixels"
             | SOME p =>
                 ForeignScope.withScope (fn pixelScope =>
                   let
                     val pixels = ForeignMemory.pointer {pointer = p, length = length}
                     val _ = ForeignScope.defer (pixelScope, fn () => ForeignMemory.release pixels)
                     val initial = Byte.stringToBytes (ForeignMemory.read (pixels, 0, length))
                     val array = Word8Array.array (length, 0w0)
                     val () = Word8Array.copyVec {src = initial, dst = array, di = 0}
                     val _ = ForeignScope.defer (pixelScope, fn () =>
                       ForeignMemory.write (pixels, 0, Byte.bytesToString (Word8Array.vector array)))
                   in
                     body {bytes = array, pitch = pitch, width = width, height = height, format = format}
                   end))
           end)))
    end

  fun withRect NONE body = body null
    | withRect (SOME {x, y, width, height} : rect option) body =
        let
          val bx = encodeI32 x
          val by = encodeI32 y
          val bw = encodeI32 width
          val bh = encodeI32 height
          val {size, x = xOff, y = yOff, w = wOff, h = hOff, packed} = rectLayout ()
        in
          withAllocation size (fn b =>
            (if packed then ForeignMemory.write (b, 0, String.concat [bx, by, bw, bh])
             else
               (ForeignMemory.write (b, xOff, bx);
                ForeignMemory.write (b, yOff, by);
                ForeignMemory.write (b, wOff, bw);
                ForeignMemory.write (b, hOff, bh));
             body (address (ForeignMemory.raw b))))
        end

  fun withFRect NONE body = body null
    | withFRect (SOME {x, y, width, height} : frect option) body =
        let
          val bx = encodeF32 x
          val by = encodeF32 y
          val bw = encodeF32 width
          val bh = encodeF32 height
          val {size, x = xOff, y = yOff, w = wOff, h = hOff, packed} = frectLayout ()
        in
          withAllocation size (fn b =>
            (if packed then ForeignMemory.write (b, 0, String.concat [bx, by, bw, bh])
             else
               (ForeignMemory.write (b, xOff, bx);
                ForeignMemory.write (b, yOff, by);
                ForeignMemory.write (b, wOff, bw);
                ForeignMemory.write (b, hOff, bh));
             body (address (ForeignMemory.raw b))))
        end

  fun fillSurfaceRect (surface, rect, color) =
    withHandle surface (fn p =>
      withRect rect (fn rectPtr => checked "SDL_FillSurfaceRect" [address p, rectPtr, unsigned32 color]))

  fun blitSurface {source, sourceRect, destination, destinationRect} =
    withHandle source (fn src =>
      withHandle destination (fn dst =>
        withRect sourceRect (fn sr =>
          withRect destinationRect (fn dr => checked "SDL_BlitSurface" [address src, sr, address dst, dr]))))

  fun createRenderer (window, name) =
    let val s = loadedSession ()
    in
      withHandle window (fn p =>
        withOptionalString name (fn namePtr =>
          adopt "SDL_CreateRenderer" (#destroyRenderer s) (SOME (depend window))
            (call "SDL_CreateRenderer" [address p, namePtr])))
    end

  fun createSoftwareRenderer surface =
    let val s = loadedSession ()
    in
      withHandle surface (fn p =>
        adopt "SDL_CreateSoftwareRenderer" (#destroyRenderer s) (SOME (depend surface))
          (call "SDL_CreateSoftwareRenderer" [address p]))
    end

  val destroyRenderer = destroy

  fun rendererOperation name renderer = withHandle renderer (fn p => checked name [address p])

  fun setRenderDrawColor (renderer, {red, green, blue, alpha}) =
    withHandle renderer (fn p =>
      let
        fun channel n =
          if n < 0 orelse n > 255 then raise Domain
          else RuneForeign.Unsigned (Word64.fromInt n)
      in
        checked "SDL_SetRenderDrawColor"
          [address p, channel red, channel green, channel blue, channel alpha]
      end)

  fun setRenderClipRect (renderer, rect) =
    withHandle renderer (fn p =>
      withRect rect (fn rectPtr => checked "SDL_SetRenderClipRect" [address p, rectPtr]))

  val renderClear = rendererOperation "SDL_RenderClear"

  fun renderPoint (renderer, x, y) =
    withHandle renderer (fn p =>
      checked "SDL_RenderPoint" [address p, RuneForeign.Real x, RuneForeign.Real y])

  fun renderLine (renderer, x1, y1, x2, y2) =
    withHandle renderer (fn p =>
      checked "SDL_RenderLine"
        [address p, RuneForeign.Real x1, RuneForeign.Real y1, RuneForeign.Real x2, RuneForeign.Real y2])

  fun renderRect (renderer, rect) =
    withHandle renderer (fn p =>
      withFRect rect (fn rectPtr => checked "SDL_RenderRect" [address p, rectPtr]))

  fun renderFillRect (renderer, rect) =
    withHandle renderer (fn p =>
      withFRect rect (fn rectPtr => checked "SDL_RenderFillRect" [address p, rectPtr]))

  val renderPresent = rendererOperation "SDL_RenderPresent"

  fun renderReadPixels (renderer, rect) =
    let val s = loadedSession ()
    in
      withHandle renderer (fn p =>
        withRect rect (fn rectPtr =>
          adopt "SDL_RenderReadPixels" (#destroySurface s) NONE
            (call "SDL_RenderReadPixels" [address p, rectPtr])))
    end

  fun createTextureFromSurface (renderer, surface) =
    let val s = loadedSession ()
    in
      withHandle renderer (fn r =>
        withHandle surface (fn surf =>
          adopt "SDL_CreateTextureFromSurface" (#destroyTexture s) (SOME (depend renderer))
            (call "SDL_CreateTextureFromSurface" [address r, address surf])))
    end

  val destroyTexture = destroy

  fun renderTexture (renderer, texture, sourceRect, destinationRect) =
    withHandle renderer (fn r =>
      withHandle texture (fn t =>
        withFRect sourceRect (fn sr =>
          withFRect destinationRect (fn dr =>
            checked "SDL_RenderTexture" [address r, address t, sr, dr]))))

  fun renderDebugText (renderer, x, y, text) =
    withHandle renderer (fn r =>
      withString text (fn textPtr =>
        checked "SDL_RenderDebugText" [address r, RuneForeign.Real x, RuneForeign.Real y, textPtr]))

  fun hasClipboardText () = status (call "SDL_HasClipboardText" [])

  fun getClipboardText () =
    let val freeCall = #free (loadedSession ())
    in
      case #pointer (call "SDL_GetClipboardText" []) of
        NONE => failed "SDL_GetClipboardText"
      | SOME p =>
          let
            val owner =
              ForeignOwner.adopt {
                pointer = p,
                destructor = {call = freeCall, arguments = fn q => [address q], failure = RuneForeign.NoFailure}
              }
              handle ForeignOwner.AlreadyOwned => (RuneForeign.release p; raise ForeignOwner.AlreadyOwned)
                   | e =>
                       ((ignore (RuneForeign.dispose {
                           resource = p,
                           call = freeCall,
                           arguments = [address p],
                           failure = RuneForeign.NoFailure})
                         handle _ => ());
                        raise e)
          in
            ForeignScope.withScope (fn scope =>
              (ignore (ForeignOwner.inScope (scope, owner));
               ForeignOwner.withBorrow owner cString))
          end
    end

  fun setClipboardText text =
    let val _ = session ()
    in withString text (fn textPtr => checked "SDL_SetClipboardText" [textPtr]) end

  fun getTicks () = word64 (call "SDL_GetTicks" [])
  fun getTicksNS () = word64 (call "SDL_GetTicksNS" [])
  fun getPerformanceCounter () = word64 (call "SDL_GetPerformanceCounter" [])
  fun getPerformanceFrequency () = word64 (call "SDL_GetPerformanceFrequency" [])
  fun delay ms = unitCall "SDL_Delay" [unsigned32 ms]
end
