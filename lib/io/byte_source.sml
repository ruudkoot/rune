(* Cross-platform 64-bit random-access read-only byte sources (promoted from
   `lib/archive` `ArchiveIo`).

   Implements: BYTE_SOURCE *)
structure ByteSource :> BYTE_SOURCE =
struct
  type source = {
    totalSize : IntInf.int,
    readAtFn : IntInf.int * int -> Word8Vector.vector,
    closeFn : unit -> unit,
    closed : bool ref
  }

  val zero : IntInf.int = IntInf.fromInt 0
  val emptyVec : Word8Vector.vector = Word8Vector.fromList []

  fun ioErr (name : string, fnName : string, cause : exn) : 'a =
    raise IO.Io {name = name, function = fnName, cause = cause}

  fun concatChunks (acc : Word8Vector.vector list) : Word8Vector.vector =
    case acc of
      [] => emptyVec
    | [only] => only
    | xs => Word8Vector.concat (List.rev xs)

  fun fromBytes (v : Word8Vector.vector) : source =
    let
      val n = Word8Vector.length v
      val nInf = IntInf.fromInt n
      val closed = ref false
      fun readAtFn (off : IntInf.int, len : int) : Word8Vector.vector =
        if !closed then ioErr ("<bytes>", "ByteSource.readAt", IO.ClosedStream)
        else if IntInf.< (off, zero) orelse len < 0 then raise Subscript
        else if IntInf.>= (off, nInf) orelse len = 0 then emptyVec
        else
          let
            val offI = IntInf.toInt off
            val take = Int.min (len, n - offI)
          in
            if offI = 0 andalso take = n then v
            else Word8VectorSlice.vector (Word8VectorSlice.slice (v, offI, SOME take))
          end
    in
      {totalSize = nInf,
       readAtFn = readAtFn,
       closeFn = fn () => closed := true,
       closed = closed}
    end

  fun fromFile (path : string) : source =
    let
      val ins = BinIO.openIn path
      val (rawRd, _) =
        BinIO.StreamIO.getReader (BinIO.getInstream ins)
        handle e => ((BinIO.closeIn ins handle _ => ()); raise e)
      val BinPrimIO.RD rd = BinPrimIO.augmentReader rawRd
      fun failClose cause =
        ((#close rd () handle _ => ());
         ioErr (path, "ByteSource.fromFile", cause))
      val readVec =
        case #readVec rd of
          SOME f => f
        | NONE => failClose IO.BlockingNotSupported
      val setPos =
        case #setPos rd of
          SOME f => f
        | NONE => failClose IO.RandomAccessNotSupported
      val endPos =
        case #endPos rd of
          SOME f => f
        | NONE => failClose IO.RandomAccessNotSupported
      val totalSize =
        IntInf.fromLarge (Position.toLarge (endPos ()))
        handle e => ((#close rd () handle _ => ()); raise e)
      val () =
        if IntInf.< (totalSize, zero) then failClose (Fail "negative file size")
        else ()
      val closed = ref false

      fun readAtFn (off : IntInf.int, len : int) : Word8Vector.vector =
        if !closed then ioErr (path, "ByteSource.readAt", IO.ClosedStream)
        else if IntInf.< (off, zero) orelse len < 0 then raise Subscript
        else if IntInf.>= (off, totalSize) orelse len = 0 then emptyVec
        else
          let
            val avail = IntInf.- (totalSize, off)
            val want =
              if IntInf.< (avail, IntInf.fromInt len) then IntInf.toInt avail else len
            val () = setPos (Position.fromLarge (IntInf.toLarge off))
            fun loop (rem : int, acc : Word8Vector.vector list) : Word8Vector.vector =
              if rem <= 0 then concatChunks acc
              else
                let
                  val req = Int.min (rem, 65536)
                  val chunk = readVec req
                  val got = Word8Vector.length chunk
                in
                  if got = 0 then concatChunks acc
                  else if got > req then
                    let
                      val piece = Word8VectorSlice.vector (Word8VectorSlice.slice (chunk, 0, SOME req))
                    in
                      loop (rem - req, piece :: acc)
                    end
                  else loop (rem - got, chunk :: acc)
                end
          in
            loop (want, [])
          end

      fun closeFn () =
        if !closed then ()
        else (closed := true; #close rd ())
    in
      {totalSize = totalSize,
       readAtFn = readAtFn,
       closeFn = closeFn,
       closed = closed}
    end

  fun fromReader {size : IntInf.int,
                  readAt : IntInf.int * int -> Word8Vector.vector,
                  close : unit -> unit} : source =
    let
      val () = if IntInf.< (size, zero) then raise Subscript else ()
      val closed = ref false
      fun closeFn () =
        if !closed then ()
        else (closed := true; close ())
      fun readAtFn (off : IntInf.int, len : int) : Word8Vector.vector =
        if !closed then ioErr ("<reader>", "ByteSource.readAt", IO.ClosedStream)
        else if IntInf.< (off, zero) orelse len < 0 then raise Subscript
        else if len = 0 orelse IntInf.>= (off, size) then emptyVec
        else
          let
            val avail = IntInf.- (size, off)
            val want =
              if IntInf.< (avail, IntInf.fromInt len) then IntInf.toInt avail else len
            val v = readAt (off, want)
          in
            if Word8Vector.length v > want then
              Word8VectorSlice.vector (Word8VectorSlice.slice (v, 0, SOME want))
            else v
          end
    in
      {totalSize = size,
       readAtFn = readAtFn,
       closeFn = closeFn,
       closed = closed}
    end

  fun concatSources (srcs : source list) : source =
    let
      fun build ([], acc, cur) = (Vector.fromList (List.rev acc), cur)
        | build ((s : source) :: rest, acc, cur) =
            let val sz = #totalSize s
            in build (rest, (cur, sz, s) :: acc, IntInf.+ (cur, sz)) end
      val (vols, totalSz) = build (srcs, [], zero)
      val numVols = Vector.length vols
      val closed = ref false

      fun findVol (off : IntInf.int) : int =
        let
          fun bs (lo : int, hi : int) : int =
            if lo >= hi then lo
            else
              let
                val mid = lo + (hi - lo) div 2
                val (vStart, vLen, _) = Vector.sub (vols, mid)
                val vEnd = IntInf.+ (vStart, vLen)
              in
                if IntInf.<= (vEnd, off) then bs (mid + 1, hi)
                else bs (lo, mid)
              end
        in
          bs (0, numVols - 1)
        end

      fun readAtFn (off : IntInf.int, len : int) : Word8Vector.vector =
        if !closed then ioErr ("<concat>", "ByteSource.readAt", IO.ClosedStream)
        else if IntInf.< (off, zero) orelse len < 0 then raise Subscript
        else if numVols = 0 orelse IntInf.>= (off, totalSz) orelse len = 0 then emptyVec
        else
          let
            fun collect (vi : int, curOff : IntInf.int, rem : int, acc : Word8Vector.vector list)
                : Word8Vector.vector =
              if rem <= 0 orelse vi >= numVols then concatChunks acc
              else
                let
                  val (vStart, vLen, vSrc) = Vector.sub (vols, vi)
                  val localOff = IntInf.- (curOff, vStart)
                  val avail = IntInf.- (vLen, localOff)
                in
                  if IntInf.<= (avail, zero) then
                    collect (vi + 1, IntInf.+ (vStart, vLen), rem, acc)
                  else
                    let
                      val want =
                        if IntInf.< (avail, IntInf.fromInt rem) then IntInf.toInt avail else rem
                      val rawChunk = (#readAtFn vSrc) (localOff, want)
                      val rawLen = Word8Vector.length rawChunk
                      val (chunk, got) =
                        if rawLen > want then
                          (Word8VectorSlice.vector (Word8VectorSlice.slice (rawChunk, 0, SOME want)), want)
                        else (rawChunk, rawLen)
                    in
                      if got = 0 then
                        concatChunks acc
                      else
                        let
                          val gotInf = IntInf.fromInt got
                          val nextOff = IntInf.+ (curOff, gotInf)
                          val nextRem = rem - got
                          val nextVi = if IntInf.< (gotInf, avail) then vi else vi + 1
                        in
                          collect (nextVi, nextOff, nextRem, chunk :: acc)
                        end
                    end
                end
          in
            collect (findVol off, off, len, [])
          end

      fun closeFn () =
        if !closed then ()
        else
          let
            val () = closed := true
            val firstExn : exn option ref = ref NONE
            fun closeOne (_, _, s : source) =
              ((#closeFn s) ()
               handle ex =>
                 case !firstExn of
                   NONE => firstExn := SOME ex
                 | SOME _ => ())
            val () = Vector.app closeOne vols
          in
            case !firstExn of
              NONE => ()
            | SOME ex => raise ex
          end
    in
      {totalSize = totalSz,
       readAtFn = readAtFn,
       closeFn = closeFn,
       closed = closed}
    end

  fun size (src : source) : IntInf.int = #totalSize src

  fun readAt (src : source, off : IntInf.int, len : int) : Word8Vector.vector =
    #readAtFn src (off, len)

  fun readExact (src : source, off : IntInf.int, len : int) : Word8Vector.vector =
    if !(#closed src) then ioErr ("<byte-source>", "ByteSource.readExact", IO.ClosedStream)
    else if IntInf.< (off, zero) orelse len < 0 then raise Subscript
    else if len = 0 then
      (#readAtFn src (off, 0))
    else
      let
        fun loop (curOff : IntInf.int, rem : int, acc : Word8Vector.vector list) =
          if rem <= 0 then concatChunks acc
          else
            let
              val chunk = #readAtFn src (curOff, rem)
              val got = Word8Vector.length chunk
            in
              if got = 0 then
                ioErr ("<byte-source>", "ByteSource.readExact", Fail "unexpected end of source")
              else if got >= rem andalso null acc then
                if got > rem then
                  Word8VectorSlice.vector (Word8VectorSlice.slice (chunk, 0, SOME rem))
                else chunk
              else
                let
                  val take = Int.min (got, rem)
                  val piece =
                    if take < got then
                      Word8VectorSlice.vector (Word8VectorSlice.slice (chunk, 0, SOME take))
                    else chunk
                in
                  loop (IntInf.+ (curOff, IntInf.fromInt take), rem - take, piece :: acc)
                end
            end
      in
        loop (off, len, [])
      end

  fun close (src : source) : unit = #closeFn src ()
end
