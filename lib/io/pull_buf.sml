(* 1-byte-chunk-invariant incremental byte pull buffer for streaming parsers
   and archive readers.

   Implements: PULL_BUF *)
structure PullBuf :> PULL_BUF =
struct
  type t = {
    nextChunk : unit -> Word8VectorSlice.slice option,
    maxBytes : IntInf.int option,
    front : Word8VectorSlice.slice list ref,
    back : Word8VectorSlice.slice list ref,
    avail : int ref,
    pulled : IntInf.int ref,
    consumed : IntInf.int ref,
    eof : bool ref
  }

  exception UnexpectedEof of {wanted : int, got : int}
  exception StreamLimitExceeded of {limit : IntInf.int}

  val zero : IntInf.int = IntInf.fromInt 0
  val emptyVec : Word8Vector.vector = Word8Vector.fromList []

  fun checkLimitOpt (maxBytes : IntInf.int option) : unit =
    case maxBytes of
      NONE => ()
    | SOME lim => if IntInf.< (lim, zero) then raise Domain else ()

  fun fromChunks {nextChunk : unit -> Word8VectorSlice.slice option,
                  maxBytes : IntInf.int option} : t =
    let
      val () = checkLimitOpt maxBytes
    in
      {nextChunk = nextChunk,
       maxBytes = maxBytes,
       front = ref [],
       back = ref [],
       avail = ref 0,
       pulled = ref zero,
       consumed = ref zero,
       eof = ref false}
    end

  fun fromBytes (v : Word8Vector.vector) : t =
    let
      val n = Word8Vector.length v
      val front = if n = 0 then [] else [Word8VectorSlice.full v]
    in
      {nextChunk = fn () => NONE,
       maxBytes = NONE,
       front = ref front,
       back = ref [],
       avail = ref n,
       pulled = ref (IntInf.fromInt n),
       consumed = ref zero,
       eof = ref true}
    end

  fun fromInstream {instream : BinIO.instream,
                    chunkSize : int,
                    maxBytes : IntInf.int option} : t =
    if chunkSize <= 0 then raise Domain
    else
      let
        val () = checkLimitOpt maxBytes
        val pulledApprox = ref zero
        val chunkInf = IntInf.fromInt chunkSize
        fun nextChunk () =
          let
            val want =
              case maxBytes of
                NONE => chunkSize
              | SOME lim =>
                  let val rem = IntInf.- (lim, !pulledApprox)
                  in
                    if IntInf.<= (rem, zero) then 1
                    else if IntInf.< (rem, chunkInf) then IntInf.toInt rem
                    else chunkSize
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

  fun available (pb : t) : int = !(#avail pb)

  fun totalRead (pb : t) : IntInf.int = !(#consumed pb)

  fun pullOne (pb : t) : bool =
    if !(#eof pb) then false
    else
      case #nextChunk pb () of
        NONE => (#eof pb := true; false)
      | SOME sl =>
          let
            val n = Word8VectorSlice.length sl
          in
            if n = 0 then pullOne pb
            else
              let
                val nextPulled = IntInf.+ (!(#pulled pb), IntInf.fromInt n)
                val () =
                  case #maxBytes pb of
                    NONE => ()
                  | SOME lim =>
                      if IntInf.> (nextPulled, lim) then
                        raise StreamLimitExceeded {limit = lim}
                      else ()
              in
                #pulled pb := nextPulled;
                #avail pb := !(#avail pb) + n;
                #back pb := sl :: !(#back pb);
                true
              end
          end

  fun ensure (pb : t, n : int) : int =
    let
      fun loop () =
        if !(#avail pb) >= n orelse !(#eof pb) then !(#avail pb)
        else (ignore (pullOne pb); loop ())
    in
      if n <= 0 then !(#avail pb) else loop ()
    end

  fun isEof (pb : t) : bool =
    if !(#avail pb) > 0 then false
    else if !(#eof pb) then true
    else (ignore (ensure (pb, 1)); !(#avail pb) = 0)

  fun normalizeFront (pb : t) : Word8VectorSlice.slice list =
    case !(#front pb) of
      [] =>
        (case !(#back pb) of
           [] => []
         | bs =>
             let val fs = List.rev bs
             in #front pb := fs; #back pb := []; fs end)
    | fs => fs

  fun peekByte (pb : t, i : int) : Word8.word option =
    if i < 0 then raise Subscript
    else
      let
        val have = ensure (pb, i + 1)
      in
        if have <= i then NONE
        else
          let
            fun findIn (slices : Word8VectorSlice.slice list, rem : int) : Word8.word option =
              case slices of
                [] => NONE
              | sl :: rest =>
                  let val len = Word8VectorSlice.length sl
                  in
                    if rem < len then SOME (Word8VectorSlice.sub (sl, rem))
                    else findIn (rest, rem - len)
                  end
          in
            case findIn (!(#front pb), i) of
              SOME b => SOME b
            | NONE =>
                let
                  val fs = !(#front pb) @ List.rev (!(#back pb))
                in
                  #front pb := fs;
                  #back pb := [];
                  findIn (fs, i)
                end
          end
      end

  fun consumeExact (pb : t, n : int) : Word8Vector.vector =
    if n <= 0 then emptyVec
    else
      case normalizeFront pb of
        [] => emptyVec
      | sl :: rest =>
          let
            val slLen = Word8VectorSlice.length sl
          in
            if slLen = n then
              (#front pb := rest;
               #avail pb := !(#avail pb) - n;
               #consumed pb := IntInf.+ (!(#consumed pb), IntInf.fromInt n);
               Word8VectorSlice.vector sl)
            else if slLen > n then
              let
                val head = Word8VectorSlice.subslice (sl, 0, SOME n)
                val tail = Word8VectorSlice.subslice (sl, n, NONE)
              in
                #front pb := tail :: rest;
                #avail pb := !(#avail pb) - n;
                #consumed pb := IntInf.+ (!(#consumed pb), IntInf.fromInt n);
                Word8VectorSlice.vector head
              end
            else
              let
                fun collect (slices, rem, acc) =
                  if rem <= 0 then
                    (#front pb := slices;
                     #avail pb := !(#avail pb) - n;
                     #consumed pb := IntInf.+ (!(#consumed pb), IntInf.fromInt n);
                     Word8Vector.concat (List.rev acc))
                  else
                    case slices of
                      [] =>
                        let val next = List.rev (!(#back pb))
                        in #back pb := []; collect (next, rem, acc) end
                    | s :: ss =>
                        let val len = Word8VectorSlice.length s
                        in
                          if len <= rem then
                            collect (ss, rem - len, Word8VectorSlice.vector s :: acc)
                          else
                            let
                              val head = Word8VectorSlice.subslice (s, 0, SOME rem)
                              val tail = Word8VectorSlice.subslice (s, rem, NONE)
                            in
                              #front pb := tail :: ss;
                              #avail pb := !(#avail pb) - n;
                              #consumed pb := IntInf.+ (!(#consumed pb), IntInf.fromInt n);
                              Word8Vector.concat (List.rev (Word8VectorSlice.vector head :: acc))
                            end
                        end
              in
                collect (rest, n - slLen, [Word8VectorSlice.vector sl])
              end
          end

  fun takeExact (pb : t, n : int) : Word8Vector.vector =
    if n < 0 then raise Domain
    else if n = 0 then emptyVec
    else
      let
        val have = ensure (pb, n)
      in
        if have < n then raise UnexpectedEof {wanted = n, got = have}
        else consumeExact (pb, n)
      end

  fun takeUpTo (pb : t, n : int) : Word8Vector.vector =
    if n < 0 then raise Domain
    else if n = 0 then emptyVec
    else
      let
        val have = ensure (pb, n)
        val take = Int.min (n, have)
      in
        consumeExact (pb, take)
      end

  fun drop (pb : t, n : IntInf.int) : IntInf.int =
    if IntInf.< (n, zero) then raise Domain
    else if n = zero then zero
    else
      let
        fun loop (rem : IntInf.int, skipped : IntInf.int) : IntInf.int =
          if IntInf.<= (rem, zero) then skipped
          else
            case normalizeFront pb of
              sl :: rest =>
                let
                  val len = Word8VectorSlice.length sl
                  val lenInf = IntInf.fromInt len
                in
                  if IntInf.<= (lenInf, rem) then
                    (#front pb := rest;
                     #avail pb := !(#avail pb) - len;
                     #consumed pb := IntInf.+ (!(#consumed pb), lenInf);
                     loop (IntInf.- (rem, lenInf), IntInf.+ (skipped, lenInf)))
                  else
                    let
                      val k = IntInf.toInt rem
                      val tail = Word8VectorSlice.subslice (sl, k, NONE)
                    in
                      #front pb := tail :: rest;
                      #avail pb := !(#avail pb) - k;
                      #consumed pb := IntInf.+ (!(#consumed pb), rem);
                      IntInf.+ (skipped, rem)
                    end
                end
            | [] =>
                if pullOne pb then loop (rem, skipped)
                else skipped
      in
        loop (n, zero)
      end
end
