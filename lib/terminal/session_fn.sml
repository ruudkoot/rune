(* TerminalSessionFn: terminal session management over a terminal device;
   TerminalSession is it over Device, and a program on another compiler
   applies it to PosixDevice.

   Implements: TERMINAL_SESSION *)
functor TerminalSessionFn (structure Device : DEVICE) :> TERMINAL_SESSION =
struct
  type t = {editing : bool, marking : bool ref, fresh : bool ref, holding : bool ref}

  fun env (name : string) : string =
    case OS.Process.getEnv name of SOME v => v | NONE => ""

  (* the terminals known to take OSC 133's marks; never under Emacs, a dumb
     terminal or a pipe *)
  fun marksTaken () : bool =
    let
      val program = env "TERM_PROGRAM"
    in
      Device.available ()
      andalso env "TERM" <> "dumb"
      andalso env "INSIDE_EMACS" = ""
      andalso (env "WT_SESSION" <> ""
               orelse program = "vscode"
               orelse program = "WezTerm"
               orelse program = "iTerm.app"
               orelse program = "ghostty"
               orelse env "TERM" = "xterm-kitty")
    end

  fun create {editing : bool} : t =
    {editing = editing,
     marking = ref (editing andalso marksTaken ()),
     fresh = ref true,
     holding = ref false}

  fun editing (s : t) : bool = #editing s

  fun marking (s : t) : bool = !(#marking s)

  fun setMarking (s : t, on : bool) : unit = #marking s := on

  fun width (s : t, fallback : int) : int =
    if #editing s then
      let val cols = #columns (Device.size ())
      in if cols > 1 then cols else 80 end
    else Int.max (1, fallback)

  fun sanitizeOsc (s : string) : string =
    let
      val n = String.size s
      fun go (i, acc) =
        if i >= n then String.concat (List.rev acc)
        else
          let val b = Char.ord (String.sub (s, i))
          in
            if b < 0x20 orelse b = 0x7F then go (i + 1, acc)
            else if b < 0x80 then go (i + 1, String.str (String.sub (s, i)) :: acc)
            else
              case Utf8.decode (s, i) of
                SOME (cp, w) =>
                  if cp >= 0x80 andalso cp <= 0x9F then go (i + w, acc)
                  else go (i + w, String.substring (s, i, w) :: acc)
              | NONE => go (i + 1, acc)
          end
    in
      go (0, [])
    end

  fun mark (s : t, code : string) : unit =
    if !(#marking s) then Device.write ("\027]133;" ^ sanitizeOsc code ^ "\027\\") else ()

  fun freshLine (s : t, marker : string) : unit =
    if #editing s andalso not (!(#fresh s)) then
      (#fresh s := true;
       Device.write (marker
                     ^ CharVector.tabulate (Int.max (0, #columns (Device.size ()) - 1), fn _ => #" ")
                     ^ "\r\027[K"))
    else ()

  fun noteRunning (s : t) : unit = #fresh s := false

  fun holding (s : t) : bool = !(#holding s)

  fun noteHolding (s : t, held : bool) : unit = #holding s := held

  fun hold (s : t) : unit =
    if #editing s andalso not (!(#holding s)) then
      ((Device.quiet (); #holding s := true) handle OS.SysErr _ => ())
    else ()

  fun release (s : t) : unit =
    if !(#holding s) then
      ((Device.leave (); #holding s := false) handle OS.SysErr _ => #holding s := false)
    else ()

  fun shellLike (s : t, f : unit -> 'a) : 'a =
    if not (!(#holding s)) then f ()
    else (release s; (f () before hold s) handle e => (hold s; raise e))

  fun wrapStdIn (s : t) : unit =
    let
      val (TextPrimIO.RD {name, chunkSize, readVec, readArr, readVecNB, readArrNB, block, canInput, avail,
                          getPos, setPos, endPos, verifyPos, close, ioDesc}, ahead) =
        TextIO.StreamIO.getReader (TextIO.getInstream TextIO.stdIn)
      val reader =
        TextPrimIO.RD {name = name, chunkSize = chunkSize,
                       readVec = Option.map (fn f => fn n => shellLike (s, fn () => f n)) readVec,
                       readArr = Option.map (fn f => fn a => shellLike (s, fn () => f a)) readArr,
                       readVecNB = readVecNB, readArrNB = readArrNB,
                       block = Option.map (fn f => fn () => shellLike (s, f)) block,
                       canInput = canInput, avail = avail,
                       getPos = getPos, setPos = setPos, endPos = endPos, verifyPos = verifyPos, close = close,
                       ioDesc = ioDesc}
    in
      TextIO.setInstream (TextIO.stdIn, TextIO.StreamIO.mkInstream (reader, ahead))
    end
end
