(* Implements: NET_STREAM *)
structure NetStream :> NET_STREAM =
struct
  datatype stream = Stream of {name : string,
                               read : Word8ArraySlice.slice -> int,
                               write : Word8VectorSlice.slice list -> int,
                               shutdownWrite : unit -> unit,
                               close : unit -> unit,
                               setReadDeadline : NetDeadline.t -> unit,
                               setWriteDeadline : NetDeadline.t -> unit}

  fun make r = Stream r
  fun name (Stream {name, ...}) = name
  fun read (Stream {read, ...}, sl) = if Word8ArraySlice.length sl = 0 then 0 else read sl
  fun write (Stream {write, ...}, slices) = write slices
  fun shutdownWrite (Stream {shutdownWrite, ...}) = shutdownWrite ()
  fun close (Stream {close, ...}) = close ()
  fun setReadDeadline (Stream {setReadDeadline, ...}, d) = setReadDeadline d
  fun setWriteDeadline (Stream {setWriteDeadline, ...}, d) = setWriteDeadline d

  fun unexpected (s, n) =
    raise NetError.Error {kind = NetError.UnexpectedEnd, operation = "read " ^ name s, address = NONE, transferred = n}

  fun readExactly (s, sl) =
    let
      val total = Word8ArraySlice.length sl
      fun loop k =
        if k >= total then ()
        else
          case read (s, Word8ArraySlice.subslice (sl, k, NONE)) of
            0 => unexpected (s, k)
          | n => loop (k + n)
    in loop 0 end

  fun readAll {maxBytes} s =
    if maxBytes < 0 then raise Domain
    else
      let
        val buffer = Word8Array.array (65536, 0w0)
        fun loop (total, acc) =
          let
            val want = Int.min (65536, maxBytes - total + 1)
          in
            case read (s, Word8ArraySlice.slice (buffer, 0, SOME want)) of
              0 => Word8Vector.concat (List.rev acc)
            | n =>
                let val total' = total + n
                in
                  if total' > maxBytes then
                    NetError.raiseKind (NetError.LimitExceeded, "readAll", NONE)
                  else
                    loop (total', Word8ArraySlice.vector (Word8ArraySlice.slice (buffer, 0, SOME n)) :: acc)
                end
          end
      in loop (0, []) end

  (* the slices after the first n bytes of them *)
  fun drop (slices, 0) = slices
    | drop ([], _) = []
    | drop (sl :: rest, n) =
        let val k = Word8VectorSlice.length sl
        in if n >= k then drop (rest, n - k) else Word8VectorSlice.subslice (sl, n, NONE) :: rest end

  fun writeAll (s, slices) =
    let
      val slices = List.filter (fn sl => Word8VectorSlice.length sl > 0) slices
      fun loop ([], _) = ()
        | loop (left, moved) =
            let val n = write (s, left)
                        handle NetError.Error {kind, operation, address, transferred} =>
                          raise NetError.Error {kind = kind, operation = operation, address = address,
                                                transferred = moved + transferred}
            in loop (drop (left, n), moved + n) end
    in loop (slices, 0) end

  fun writeString (s, text) = writeAll (s, [Word8VectorSlice.full (Byte.stringToBytes text)])

  fun limit (s as Stream r, n) =
    let
      val left = ref n
      fun read' sl =
        if !left <= Position.fromInt 0 then 0
        else
          let
            val want = Word8ArraySlice.length sl
            val want = if Position.< (!left, Position.fromInt want) then Position.toInt (!left) else want
            val got = read (s, Word8ArraySlice.subslice (sl, 0, SOME want))
          in left := Position.- (!left, Position.fromInt got); got end
    in
      Stream {name = #name r, read = read', write = #write r, shutdownWrite = #shutdownWrite r,
              close = #close r, setReadDeadline = #setReadDeadline r, setWriteDeadline = #setWriteDeadline r}
    end

  fun copy (from, to) =
    let
      val buffer = Word8Array.array (65536, 0w0)
      fun loop total =
        case read (from, Word8ArraySlice.full buffer) of
          0 => total
        | n => (writeAll (to, [Word8VectorSlice.full (Word8ArraySlice.vector (Word8ArraySlice.slice (buffer, 0, SOME n)))]);
                loop (Position.+ (total, Position.fromInt n)))
    in loop (Position.fromInt 0) end

  fun scripted pieces =
    let
      val queue = ref (List.map Word8VectorSlice.full pieces)
      val written = ref []
      val closed = ref false
      fun read' sl =
        case !queue of
          [] => 0
        | piece :: rest =>
            let
              val n = Int.min (Word8ArraySlice.length sl, Word8VectorSlice.length piece)
              val (a, i, _) = Word8ArraySlice.base sl
            in
              Word8ArraySlice.copyVec {src = Word8VectorSlice.subslice (piece, 0, SOME n), dst = a, di = i};
              queue := (if n = Word8VectorSlice.length piece then rest else Word8VectorSlice.subslice (piece, n, NONE) :: rest);
              n
            end
      fun write' slices =
        if !closed then NetError.raiseKind (NetError.Closed, "write scripted", NONE)
        else
          let val v = Word8VectorSlice.concat slices
          in written := v :: !written; Word8Vector.length v end
    in
      (Stream {name = "scripted", read = read', write = write', shutdownWrite = fn () => closed := true,
               close = fn () => (closed := true; queue := []), setReadDeadline = fn _ => (),
               setWriteDeadline = fn _ => ()},
       fn () => Word8Vector.concat (List.rev (!written)))
    end

  structure Reader =
  struct
    datatype reader = R of {stream : stream, size : int, buf : Word8Array.array ref, lo : int ref, hi : int ref,
                            ended : bool ref}

    fun new (s, size) =
      let val size = Int.max (size, 1)
      in R {stream = s, size = size, buf = ref (Word8Array.array (size, 0w0)), lo = ref 0, hi = ref 0, ended = ref false} end

    fun buffered (R {lo, hi, ...}) = !hi - !lo

    (* the held bytes moved to the start of a buffer with room for `room` more *)
    fun compact (R {buf, lo, hi, ...}, room) =
      let
        val held = !hi - !lo
        val length = Word8Array.length (!buf)
        val target = if held + room > length then Word8Array.array (Int.max (held + room, 2 * length), 0w0) else !buf
      in
        if !lo > 0 orelse held + room > length then
          (Word8ArraySlice.copy {src = Word8ArraySlice.slice (!buf, !lo, SOME held), dst = target, di = 0};
           buf := target; lo := 0; hi := held)
        else ()
      end

    (* one more read of the stream into the buffer, with room for at least
       `atLeast` held: false at the end *)
    fun more (r as R {stream, size, buf, lo, hi, ended}, atLeast) =
      if !ended then false
      else
        let
          val () = compact (r, Int.max (size, atLeast - (!hi - !lo)))
          val n = read (stream, Word8ArraySlice.slice (!buf, !hi, NONE))
        in if n = 0 then (ended := true; false) else (hi := !hi + n; true) end

    fun take (R {buf, lo, ...}, n) =
      let val v = Word8ArraySlice.vector (Word8ArraySlice.slice (!buf, !lo, SOME n))
      in lo := !lo + n; v end

    fun readR (r as R {stream, size, buf, lo, hi, ...}, sl) =
      let val want = Word8ArraySlice.length sl
      in
        if want = 0 then 0
        else if !hi > !lo then
          let
            val n = Int.min (want, !hi - !lo)
            val (a, i, _) = Word8ArraySlice.base sl
          in
            Word8ArraySlice.copy {src = Word8ArraySlice.slice (!buf, !lo, SOME n), dst = a, di = i};
            lo := !lo + n;
            n
          end
        else if want >= size then read (stream, sl)
        else if more (r, 1) then readR (r, sl)
        else 0
      end
    val read = readR

    (* the place of the first `delim` at or after `from` in what is held *)
    fun find (R {buf, lo, hi, ...}, delim, from) =
      let
        val d = Word8Vector.length delim
        fun matches i =
          let fun go k = k >= d orelse (Word8Array.sub (!buf, i + k) = Word8Vector.sub (delim, k) andalso go (k + 1))
          in go 0 end
        fun scan i = if i + d > !hi then NONE else if matches i then SOME i else scan (i + 1)
      in scan (Int.max (!lo, from)) end

    fun limited (R {stream, ...}, what, max) =
      raise NetError.Error {kind = NetError.LimitExceeded, operation = what ^ " " ^ name stream, address = NONE,
                            transferred = max}

    fun until (r as R {stream, lo, hi, ...}, delim, max) =
      let
        val d = Word8Vector.length delim
        fun loop from =
          case find (r, delim, from) of
            SOME i =>
              let val n = i - !lo
              in if n > max then limited (r, "until", max) else SOME (take (r, n)) before lo := !lo + d end
          | NONE =>
              if !hi - !lo > max + d then limited (r, "until", max)
              else
                let val next = Int.max (!lo, !hi - d + 1) - !lo
                in
                  if more (r, !hi - !lo + 1) then loop (!lo + next)
                  else if !hi = !lo then NONE
                  else unexpected (stream, !hi - !lo)
                end
      in if d = 0 then SOME (Word8Vector.fromList []) else loop (!lo) end

    fun line (r as R {lo, hi, ...}, max) =
      let
        val newline = Word8Vector.fromList [0w10]
        fun text v =
          let val s = Byte.bytesToString v
          in if size s > 0 andalso String.sub (s, size s - 1) = #"\r" then String.substring (s, 0, size s - 1) else s end
        fun loop from =
          case find (r, newline, from) of
            SOME i =>
              let val n = i - !lo
              in if n > max then limited (r, "line", max) else SOME (text (take (r, n))) before lo := !lo + 1 end
          | NONE =>
              if !hi - !lo > max then limited (r, "line", max)
              else
                let val scanned = !hi - !lo
                in
                  if more (r, !hi - !lo + 1) then loop (!lo + scanned)
                  else if !hi = !lo then NONE
                  else SOME (text (take (r, !hi - !lo)))
                end
      in loop (!lo) end

    fun exactly (r as R {stream, lo, hi, ...}, n) =
      let
        fun loop () =
          if !hi - !lo >= n then take (r, n)
          else if more (r, n) then loop ()
          else unexpected (stream, !hi - !lo)
      in if n < 0 then raise Size else loop () end

    fun peek (r as R {buf, lo, hi, ...}, n) =
      let
        fun loop () =
          if !hi - !lo >= n orelse not (more (r, n)) then
            Word8ArraySlice.vector (Word8ArraySlice.slice (!buf, !lo, SOME (Int.min (n, !hi - !lo))))
          else loop ()
      in if n < 0 then raise Size else loop () end

    fun rest (r as R {stream = Stream s, ...}) =
      Stream {name = #name s, read = fn sl => readR (r, sl), write = #write s, shutdownWrite = #shutdownWrite s,
              close = #close s, setReadDeadline = #setReadDeadline s, setWriteDeadline = #setWriteDeadline s}
  end

  structure Writer =
  struct
    datatype writer = W of {stream : stream, buf : Word8Array.array, used : int ref}

    fun new (s, size) = W {stream = s, buf = Word8Array.array (Int.max (size, 1), 0w0), used = ref 0}
    fun buffered (W {used, ...}) = !used
    fun flush (W {stream, buf, used}) =
      if !used = 0 then ()
      else
        let val v = Word8ArraySlice.vector (Word8ArraySlice.slice (buf, 0, SOME (!used)))
        in used := 0; writeAll (stream, [Word8VectorSlice.full v]) end
    fun write (w as W {stream, buf, used}, sl) =
      let val n = Word8VectorSlice.length sl
      in
        if !used + n <= Word8Array.length buf then
          (Word8ArraySlice.copyVec {src = sl, dst = buf, di = !used}; used := !used + n)
        else if n >= Word8Array.length buf then (flush w; writeAll (stream, [sl]))
        else (flush w; Word8ArraySlice.copyVec {src = sl, dst = buf, di = 0}; used := n)
      end
    fun writeString (w, text) = write (w, Word8VectorSlice.full (Byte.stringToBytes text))
  end

  fun toBinIO (s as Stream {name, ...}) =
    let
      val reader =
        BinPrimIO.RD {name = name, chunkSize = 65536,
                      readVec = SOME (fn n =>
                                        let val a = Word8Array.array (Int.max (n, 0), 0w0)
                                            val k = read (s, Word8ArraySlice.full a)
                                        in Word8ArraySlice.vector (Word8ArraySlice.slice (a, 0, SOME k)) end),
                      readArr = SOME (fn sl => read (s, sl)),
                      readVecNB = NONE, readArrNB = NONE, block = NONE, canInput = NONE,
                      avail = fn () => NONE, getPos = NONE, setPos = NONE, endPos = NONE, verifyPos = NONE,
                      close = fn () => close s, ioDesc = NONE}
      val writer =
        BinPrimIO.WR {name = name, chunkSize = 65536,
                      writeVec = SOME (fn sl => write (s, [sl])),
                      writeArr = SOME (fn sl => write (s, [Word8VectorSlice.full (Word8ArraySlice.vector sl)])),
                      writeVecNB = NONE, writeArrNB = NONE, block = NONE, canOutput = NONE,
                      getPos = NONE, setPos = NONE, endPos = NONE, verifyPos = NONE,
                      close = fn () => shutdownWrite s handle NetError.Error _ => (), ioDesc = NONE}
    in
      (BinIO.mkInstream (BinIO.StreamIO.mkInstream (reader, Word8Vector.fromList [])),
       BinIO.mkOutstream (BinIO.StreamIO.mkOutstream (writer, IO.BLOCK_BUF)))
    end

  fun toTextIO (s as Stream {name, ...}) =
    let
      val reader =
        TextPrimIO.RD {name = name, chunkSize = 65536,
                       readVec = SOME (fn n =>
                                         let val a = Word8Array.array (Int.max (n, 0), 0w0)
                                             val k = read (s, Word8ArraySlice.full a)
                                         in Byte.unpackString (Word8ArraySlice.slice (a, 0, SOME k)) end),
                       readArr = NONE, readVecNB = NONE, readArrNB = NONE, block = NONE, canInput = NONE,
                       avail = fn () => NONE, getPos = NONE, setPos = NONE, endPos = NONE, verifyPos = NONE,
                       close = fn () => close s, ioDesc = NONE}
      val writer =
        TextPrimIO.WR {name = name, chunkSize = 65536,
                       writeVec = SOME (fn sl => write (s, [Word8VectorSlice.full (Byte.stringToBytes (CharVectorSlice.vector sl))])),
                       writeArr = NONE, writeVecNB = NONE, writeArrNB = NONE, block = NONE, canOutput = NONE,
                       getPos = NONE, setPos = NONE, endPos = NONE, verifyPos = NONE,
                       close = fn () => shutdownWrite s handle NetError.Error _ => (), ioDesc = NONE}
    in
      (TextIO.mkInstream (TextIO.StreamIO.mkInstream (reader, "")),
       TextIO.mkOutstream (TextIO.StreamIO.mkOutstream (writer, IO.BLOCK_BUF)))
    end
end
