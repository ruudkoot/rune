(* 1-byte-chunk-invariant incremental byte pull buffer for streaming parsers
   and archive readers.

   Implements: PULL_BUF *)
structure PullBuf :> PULL_BUF =
struct
  type stream_state = {
    nextChunk : unit -> Word8VectorSlice.slice option,
    maxBytes : IntInf.int option,
    buf : Word8Array.array ref,
    head : int ref,
    tail : int ref,
    pulled : IntInf.int ref,
    consumed : IntInf.int ref,
    eof : bool ref,
    limitExceeded : bool ref
  }

  datatype repr =
      Immutable of {
        vec : Word8Vector.vector,
        len : int,
        pos : int ref
      }
    | Stream of stream_state

  type t = repr

  exception UnexpectedEof of {wanted : int, got : int}
  exception StreamLimitExceeded of {limit : IntInf.int}

  val zero : IntInf.int = IntInf.fromInt 0
  val emptyVec : Word8Vector.vector = Word8Vector.fromList []
  val emptyArr : Word8Array.array = Word8Array.array (0, 0w0)
  val maxArrLen : int = Word8Array.maxLen

  fun checkLimitOpt (maxBytes : IntInf.int option) : unit =
    case maxBytes of
      NONE => ()
    | SOME lim => if IntInf.< (lim, zero) then raise Domain else ()

  fun fromChunks {nextChunk : unit -> Word8VectorSlice.slice option,
                  maxBytes : IntInf.int option} : t =
    let
      val () = checkLimitOpt maxBytes
    in
      Stream {
        nextChunk = nextChunk,
        maxBytes = maxBytes,
        buf = ref emptyArr,
        head = ref 0,
        tail = ref 0,
        pulled = ref zero,
        consumed = ref zero,
        eof = ref false,
        limitExceeded = ref false
      }
    end

  fun fromBytes (v : Word8Vector.vector) : t =
    Immutable {vec = v, len = Word8Vector.length v, pos = ref 0}

  fun fromInstream {instream : BinIO.instream,
                    chunkSize : int,
                    maxBytes : IntInf.int option} : t =
    if chunkSize <= 0 then raise Domain
    else
      let
        val () = checkLimitOpt maxBytes
        val effChunk = Int.min (chunkSize, Word8Vector.maxLen)
        val pulledApprox = ref zero
        val chunkInf = IntInf.fromInt effChunk
        fun nextChunk () =
          let
            val want =
              case maxBytes of
                NONE => effChunk
              | SOME lim =>
                  let val rem = IntInf.- (lim, !pulledApprox)
                  in
                    if IntInf.<= (rem, zero) then 1
                    else if IntInf.< (rem, chunkInf) then IntInf.toInt rem
                    else effChunk
                  end
            val v = BinIO.inputN (instream, want)
            val n = Word8Vector.length v
          in
            if n = 0 then NONE
            else
              (pulledApprox := IntInf.+ (!pulledApprox, IntInf.fromInt n);
               SOME (Word8VectorSlice.full v))
          end
      in
        fromChunks {nextChunk = nextChunk, maxBytes = maxBytes}
      end

  fun available (pb : t) : int =
    case pb of
      Immutable {len, pos, ...} => len - !pos
    | Stream {head, tail, ...} => !tail - !head

  fun totalRead (pb : t) : IntInf.int =
    case pb of
      Immutable {pos, ...} => IntInf.fromInt (!pos)
    | Stream {consumed, ...} => !consumed

  fun growCap (curCap : int, needed : int) : int =
    let
      val start = if curCap < 256 then 256 else curCap
      val halfMax = maxArrLen div 2
      fun loop c =
        if c >= needed then Int.min (c, maxArrLen)
        else if c >= halfMax then maxArrLen
        else loop (c * 2)
    in
      Int.min (loop start, maxArrLen)
    end

  fun appendSlice (bufRef : Word8Array.array ref,
                   headRef : int ref,
                   tailRef : int ref,
                   sl : Word8VectorSlice.slice) : unit =
    let
      val n = Word8VectorSlice.length sl
    in
      if n = 0 then ()
      else
        let
          val arr = !bufRef
          val cap = Word8Array.length arr
          val h = !headRef
          val t = !tailRef
          val avail = t - h
        in
          if n <= cap - t then
            (Word8ArraySlice.copyVec {src = sl, dst = arr, di = t};
             tailRef := t + n)
          else if n > maxArrLen - avail then
            raise Size
          else
            let
              val needed = avail + n
            in
              if h >= avail andalso needed <= cap then
                (if avail > 0 then
                   Word8ArraySlice.copy {
                     src = Word8ArraySlice.slice (arr, h, SOME avail),
                     dst = arr,
                     di = 0
                   }
                 else ();
                 Word8ArraySlice.copyVec {src = sl, dst = arr, di = avail};
                 headRef := 0;
                 tailRef := needed)
              else
                let
                  val newCap = growCap (cap, needed)
                  val nextArr = Word8Array.array (newCap, 0w0)
                in
                  if avail > 0 then
                    Word8ArraySlice.copy {
                      src = Word8ArraySlice.slice (arr, h, SOME avail),
                      dst = nextArr,
                      di = 0
                    }
                  else ();
                  Word8ArraySlice.copyVec {src = sl, dst = nextArr, di = avail};
                  bufRef := nextArr;
                  headRef := 0;
                  tailRef := needed
                end
            end
        end
    end

  fun checkPulledLimit (maxBytes : IntInf.int option,
                        limitExceeded : bool ref,
                        nextPulled : IntInf.int) : unit =
    case maxBytes of
      NONE => ()
    | SOME lim =>
        if IntInf.> (nextPulled, lim) then
          (limitExceeded := true;
           raise StreamLimitExceeded {limit = lim})
        else ()

  fun pullOneStream (st as {nextChunk, maxBytes, buf, head, tail, pulled, eof, limitExceeded, ...} : stream_state) : bool =
    if !limitExceeded then
      (case maxBytes of
         SOME lim => raise StreamLimitExceeded {limit = lim}
       | NONE => false)
    else if !eof then false
    else
      case nextChunk () of
        NONE => (eof := true; false)
      | SOME sl =>
          let
            val n = Word8VectorSlice.length sl
          in
            if n = 0 then pullOneStream st
            else
              let
                val nextPulled = IntInf.+ (!pulled, IntInf.fromInt n)
                val () = checkPulledLimit (maxBytes, limitExceeded, nextPulled)
                val avail = !tail - !head
                val () = if n > maxArrLen - avail then raise Size else ()
              in
                appendSlice (buf, head, tail, sl);
                pulled := nextPulled;
                true
              end
          end

  fun ensure (pb : t, n : int) : int =
    case pb of
      Immutable {len, pos, ...} => len - !pos
    | Stream (st as {head, tail, eof, ...}) =>
        let
          fun loop () =
            let val avail = !tail - !head
            in
              if avail >= n orelse !eof then avail
              else (ignore (pullOneStream st); loop ())
            end
        in
          if n <= 0 then !tail - !head else loop ()
        end

  fun ensureGt (pb : t, i : int) : int =
    case pb of
      Immutable {len, pos, ...} => len - !pos
    | Stream (st as {head, tail, eof, ...}) =>
        let
          fun loop () =
            let val avail = !tail - !head
            in
              if avail > i orelse !eof then avail
              else (ignore (pullOneStream st); loop ())
            end
        in
          loop ()
        end

  fun isEof (pb : t) : bool =
    case pb of
      Immutable {len, pos, ...} => !pos >= len
    | Stream {head, tail, eof, ...} =>
        if !tail - !head > 0 then false
        else if !eof then true
        else (ignore (ensure (pb, 1)); !tail - !head = 0)

  fun peekByte (pb : t, i : int) : Word8.word option =
    if i < 0 then raise Subscript
    else
      case pb of
        Immutable {vec, len, pos} =>
          let val p = !pos
          in
            if i >= len - p then NONE
            else SOME (Word8Vector.sub (vec, p + i))
          end
      | Stream {buf, head, ...} =>
          let
            val have = ensureGt (pb, i)
          in
            if have <= i then NONE
            else SOME (Word8Array.sub (!buf, !head + i))
          end

  fun consume (pb : t, n : int) : Word8Vector.vector =
    if n <= 0 then emptyVec
    else
      case pb of
        Immutable {vec, len, pos} =>
          let
            val p = !pos
            val out =
              if p = 0 andalso n = len then vec
              else Word8VectorSlice.vector (Word8VectorSlice.slice (vec, p, SOME n))
          in
            pos := p + n;
            out
          end
      | Stream {buf, head, tail, consumed, ...} =>
          let
            val h = !head
            val t = !tail
            val out = Word8ArraySlice.vector (Word8ArraySlice.slice (!buf, h, SOME n))
            val nextH = h + n
          in
            if nextH >= t then (head := 0; tail := 0)
            else head := nextH;
            consumed := IntInf.+ (!consumed, IntInf.fromInt n);
            out
          end

  fun takeExact (pb : t, n : int) : Word8Vector.vector =
    if n < 0 then raise Domain
    else if n = 0 then emptyVec
    else
      let
        val have = ensure (pb, n)
      in
        if have < n then raise UnexpectedEof {wanted = n, got = have}
        else consume (pb, n)
      end

  fun takeUpTo (pb : t, n : int) : Word8Vector.vector =
    if n < 0 then raise Domain
    else if n = 0 then emptyVec
    else
      let
        val have = ensure (pb, n)
        val take = Int.min (n, have)
      in
        consume (pb, take)
      end

  fun drop (pb : t, n : IntInf.int) : IntInf.int =
    if IntInf.< (n, zero) then raise Domain
    else if IntInf.<= (n, zero) then zero
    else
      case pb of
        Immutable {len, pos, ...} =>
          let
            val p = !pos
            val rem = len - p
            val remInf = IntInf.fromInt rem
          in
            if IntInf.<= (n, remInf) then
              (pos := p + IntInf.toInt n; n)
            else
              (pos := len; remInf)
          end
      | Stream {nextChunk, maxBytes, buf, head, tail, pulled, consumed, eof, limitExceeded} =>
          let
            val h = !head
            val t = !tail
            val avail = t - h
            val availInf = IntInf.fromInt avail
          in
            if IntInf.<= (n, availInf) then
              let
                val k = IntInf.toInt n
                val nextH = h + k
              in
                if nextH >= t then (head := 0; tail := 0)
                else head := nextH;
                consumed := IntInf.+ (!consumed, n);
                n
              end
            else
              let
                val () = (head := 0; tail := 0)
                val () = consumed := IntInf.+ (!consumed, availInf)
                fun loop (rem : IntInf.int, skipped : IntInf.int) : IntInf.int =
                  if IntInf.<= (rem, zero) then skipped
                  else if !limitExceeded then
                    (case maxBytes of
                       SOME lim => raise StreamLimitExceeded {limit = lim}
                     | NONE => skipped)
                  else if !eof then skipped
                  else
                    case nextChunk () of
                      NONE => (eof := true; skipped)
                    | SOME sl =>
                        let
                          val slLen = Word8VectorSlice.length sl
                        in
                          if slLen = 0 then loop (rem, skipped)
                          else
                            let
                              val slInf = IntInf.fromInt slLen
                              val nextPulled = IntInf.+ (!pulled, slInf)
                              val () = checkPulledLimit (maxBytes, limitExceeded, nextPulled)
                            in
                              if IntInf.<= (slInf, rem) then
                                (pulled := nextPulled;
                                 consumed := IntInf.+ (!consumed, slInf);
                                 loop (IntInf.- (rem, slInf), IntInf.+ (skipped, slInf)))
                              else
                                let
                                  val k = IntInf.toInt rem
                                  val tailSl = Word8VectorSlice.subslice (sl, k, NONE)
                                in
                                  appendSlice (buf, head, tail, tailSl);
                                  pulled := nextPulled;
                                  consumed := IntInf.+ (!consumed, rem);
                                  IntInf.+ (skipped, rem)
                                end
                            end
                        end
              in
                loop (IntInf.- (n, availInf), availInf)
              end
          end
end
