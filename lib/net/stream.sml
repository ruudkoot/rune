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
        val bufCap = if maxBytes >= 65535 then 65536 else maxBytes + 1
        val buffer = Word8Array.array (bufCap, 0w0)
        fun loop (total, acc) =
          let
            val rem = maxBytes - total
            val want = if rem >= 65536 then 65536 else rem + 1
          in
            case read (s, Word8ArraySlice.slice (buffer, 0, SOME want)) of
              0 => Word8Vector.concat (List.rev acc)
            | n =>
                if n > rem then
                  NetError.raiseKind (NetError.LimitExceeded, "readAll", NONE)
                else
                  loop (total + n, Word8ArraySlice.vector (Word8ArraySlice.slice (buffer, 0, SOME n)) :: acc)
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
            in
              if n <= 0 then
                raise NetError.Error {kind = NetError.UnexpectedEnd, operation = "write " ^ name s,
                                      address = NONE, transferred = moved}
              else loop (drop (left, n), moved + n)
            end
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
    val streamRead = read
    datatype reader = R of {stream : stream, size : int, buf : Word8Array.array ref, lo : int ref, hi : int ref,
                            ended : bool ref}

    fun new (s, size) =
      let val size = Int.max (size, 1)
      in R {stream = s, size = size, buf = ref (Word8Array.array (size, 0w0)), lo = ref 0, hi = ref 0, ended = ref false} end

    fun buffered (R {lo, hi, ...}) = !hi - !lo

    (* ensure at least `room` free bytes exist at the end of `buf` *)
    fun ensureRoom (R {buf, lo, hi, ...}, room) =
      let
        val held = !hi - !lo
        val length = Word8Array.length (!buf)
      in
        if length - !hi >= room then ()
        else if held = 0 andalso room <= length then (lo := 0; hi := 0)
        else if length - held >= room then
          (Word8ArraySlice.copy {src = Word8ArraySlice.slice (!buf, !lo, SOME held), dst = !buf, di = 0};
           lo := 0; hi := held)
        else
          let
            val minNeed =
              if room > Word8Array.maxLen - held then raise Size
              else held + room
            val doubled = if length > Word8Array.maxLen div 2 then Word8Array.maxLen else 2 * length
            val newLen = Int.max (minNeed, doubled)
            val target = Word8Array.array (newLen, 0w0)
          in
            if held > 0 then
              Word8ArraySlice.copy {src = Word8ArraySlice.slice (!buf, !lo, SOME held), dst = target, di = 0}
            else ();
            buf := target; lo := 0; hi := held
          end
      end

    (* one more read of the stream into the buffer, ensuring room for at least
       `room` more bytes: false at the end *)
    fun moreRoom (r as R {stream, buf, hi, ended, ...}, room) =
      if !ended then false
      else
        let
          val () = ensureRoom (r, Int.max (room, 1))
          val n = streamRead (stream, Word8ArraySlice.slice (!buf, !hi, NONE))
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
        else if want >= size then streamRead (stream, sl)
        else if moreRoom (r, size) then readR (r, sl)
        else 0
      end
    val read = readR

    fun buildLps (delim : Word8Vector.vector) : int array =
      let
        val d = Word8Vector.length delim
        val lps = Array.array (d, 0)
        fun go (i, len) =
          if i >= d then lps
          else if Word8Vector.sub (delim, i) = Word8Vector.sub (delim, len) then
            (Array.update (lps, i, len + 1); go (i + 1, len + 1))
          else if len > 0 then go (i, Array.sub (lps, len - 1))
          else (Array.update (lps, i, 0); go (i + 1, 0))
      in go (1, 0) end

    (* the place of the first `delim` at or after `from` in what is held *)
    fun findWith (R {buf, lo, hi, ...}, delim, lpsOpt, from) =
      let
        val d = Word8Vector.length delim
        val start = Int.max (!lo, from)
        val stop = !hi
      in
        if d = 0 then SOME start
        else if d = 1 then
          let
            val b0 = Word8Vector.sub (delim, 0)
            fun scan i = if i >= stop then NONE else if Word8Array.sub (!buf, i) = b0 then SOME i else scan (i + 1)
          in scan start end
        else
          case lpsOpt of
            NONE =>
              let
                val b0 = Word8Vector.sub (delim, 0)
                fun matches i =
                  let fun go k = k >= d orelse (Word8Array.sub (!buf, i + k) = Word8Vector.sub (delim, k) andalso go (k + 1))
                  in go 1 end
                fun scan i =
                  if i + d > stop then NONE
                  else if Word8Array.sub (!buf, i) = b0 andalso matches i then SOME i
                  else scan (i + 1)
              in scan start end
          | SOME lps =>
              let
                fun kmp (i, j) =
                  if j >= d then SOME (i - d)
                  else if i >= stop then NONE
                  else if Word8Array.sub (!buf, i) = Word8Vector.sub (delim, j) then kmp (i + 1, j + 1)
                  else if j > 0 then kmp (i, Array.sub (lps, j - 1))
                  else kmp (i + 1, 0)
              in kmp (start, 0) end
      end

    fun limited (R {stream, ...}, what, max) =
      raise NetError.Error {kind = NetError.LimitExceeded, operation = what ^ " " ^ name stream, address = NONE,
                            transferred = max}

    fun until (r as R {stream, size, lo, hi, ...}, delim, max) =
      if max < 0 then raise Domain
      else
        let
          val d = Word8Vector.length delim
          val lpsOpt = if d > 16 then SOME (buildLps delim) else NONE
          fun loop from =
            case findWith (r, delim, lpsOpt, from) of
              SOME i =>
                let val n = i - !lo
                in if n > max then limited (r, "until", max) else SOME (take (r, n)) before lo := !lo + d end
            | NONE =>
                if !hi - !lo - max >= d then limited (r, "until", max)
                else
                  let val next = Int.max (!lo, !hi - d + 1) - !lo
                  in
                    if moreRoom (r, size) then loop (!lo + next)
                    else if !hi = !lo then NONE
                    else unexpected (stream, !hi - !lo)
                  end
        in if d = 0 then SOME (Word8Vector.fromList []) else loop (!lo) end

    fun line (r as R {size = chunkSize, lo, hi, ...}, max) =
      if max < 0 then raise Domain
      else
        let
          val newline = Word8Vector.fromList [0w10]
          fun text v =
            let val s = Byte.bytesToString v
            in
              if String.size s > 0 andalso String.sub (s, String.size s - 1) = #"\r"
              then String.substring (s, 0, String.size s - 1)
              else s
            end
          fun loop from =
            case findWith (r, newline, NONE, from) of
              SOME i =>
                let val n = i - !lo
                in if n > max then limited (r, "line", max) else SOME (text (take (r, n))) before lo := !lo + 1 end
            | NONE =>
                if !hi - !lo > max then limited (r, "line", max)
                else
                  let val scanned = !hi - !lo
                  in
                    if moreRoom (r, chunkSize) then loop (!lo + scanned)
                    else if !hi = !lo then NONE
                    else SOME (text (take (r, !hi - !lo)))
                  end
        in loop (!lo) end

    fun exactly (r as R {stream, lo, hi, ended, ...}, n) =
      if n < 0 then raise Size
      else if n = 0 then Word8Vector.fromList []
      else if !hi - !lo >= n then take (r, n)
      else
        let
          val held = !hi - !lo
          val initChunks = if held > 0 then [take (r, held)] else []
          val () = if !lo = !hi then (lo := 0; hi := 0) else ()
          val scratchCap = Int.min (65536, n - held)
          val scratch = Word8Array.array (scratchCap, 0w0)
          fun loop (got, acc) =
            if got >= n then Word8Vector.concat (List.rev acc)
            else if !ended then unexpected (stream, got)
            else
              let
                val want = Int.min (scratchCap, n - got)
                val k = streamRead (stream, Word8ArraySlice.slice (scratch, 0, SOME want))
              in
                if k = 0 then (ended := true; unexpected (stream, got))
                else
                  let val v = Word8ArraySlice.vector (Word8ArraySlice.slice (scratch, 0, SOME k))
                  in loop (got + k, v :: acc) end
              end
        in loop (held, initChunks) end

    fun peek (r as R {size, buf, lo, hi, ...}, n) =
      if n < 0 then raise Size
      else if n = 0 then Word8Vector.fromList []
      else
        let
          fun loop () =
            let val held = !hi - !lo
            in
              if held >= n then
                Word8ArraySlice.vector (Word8ArraySlice.slice (!buf, !lo, SOME n))
              else
                let val step = Int.min (n - held, Int.max (size, 65536))
                in
                  if moreRoom (r, step) then loop ()
                  else Word8ArraySlice.vector (Word8ArraySlice.slice (!buf, !lo, SOME (!hi - !lo)))
                end
            end
        in loop () end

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
      let val n = !used
      in
        if n = 0 then ()
        else
          let val v = Word8ArraySlice.vector (Word8ArraySlice.slice (buf, 0, SOME n))
          in
            (writeAll (stream, [Word8VectorSlice.full v]); used := 0)
            handle e as NetError.Error {transferred, ...} =>
              let val moved = Int.max (0, Int.min (n, transferred))
              in
                if moved > 0 andalso moved < n then
                  Word8ArraySlice.copy {src = Word8ArraySlice.slice (buf, moved, SOME (n - moved)), dst = buf, di = 0}
                else ();
                used := n - moved;
                raise e
              end
          end
      end
    fun write (w as W {stream, buf, used}, sl) =
      let val n = Word8VectorSlice.length sl
      in
        if n <= Word8Array.length buf - !used then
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
