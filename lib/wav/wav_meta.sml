(* Internal WAV metadata chunk codecs: EBU Tech 3285 Broadcast Wave (bext
   v0/v1/v2), cue + LIST/adtl (labl/note/ltxt), smpl, inst, and PEAK
   (docs/plans/lib/audio.md, M7). *)
structure WavMeta =
struct
  type bext = {
    description : string,
    originator : string,
    originatorReference : string,
    originationDate : string,
    originationTime : string,
    timeReference : IntInf.int,
    version : int,
    umid : Word8Vector.vector,
    loudnessValue : int option,
    loudnessRange : int option,
    maxTruePeakLevel : int option,
    maxMomentaryLoudness : int option,
    maxShortTermLoudness : int option,
    codingHistory : string
  }

  type cue_point = {
    id : int,
    position : int,
    dataChunkId : string,
    chunkStart : int,
    blockStart : int,
    sampleOffset : int,
    label : string option,
    note : string option,
    sampleLength : int option
  }

  datatype loop_type = LoopForward | LoopAlternating | LoopBackward | LoopOther of int

  type sampler_loop = {
    id : int,
    loopType : loop_type,
    startFrame : int,
    endFrame : int,
    fraction : int,
    playCount : int
  }

  type sampler = {
    manufacturer : int,
    product : int,
    samplePeriodNs : int,
    midiUnityNote : int,
    midiPitchFraction : Word32.word,
    smpteFormat : int,
    smpteOffset : int,
    loops : sampler_loop list
  }

  type instrument = {
    unshiftedNote : int,
    fineTuneCents : int,
    gainDb : int,
    lowNote : int,
    highNote : int,
    lowVelocity : int,
    highVelocity : int
  }

  type peak_entry = {
    value : real,
    position : int
  }

  type peak = {
    version : int,
    timestamp : Word32.word,
    channels : peak_entry list
  }

  fun subVec (v, s, len) =
    if len <= 0 then Word8Vector.fromList []
    else Word8VectorSlice.vector (Word8VectorSlice.slice (v, s, SOME len))

  fun readFixedAscii (v : Word8Vector.vector, off : int, maxLen : int) : string =
    let
      val n = Int.min (maxLen, Int.max (0, Word8Vector.length v - off))
      fun stop i = if i >= n orelse Word8Vector.sub (v, off + i) = 0wx00 then i else stop (i + 1)
    in Byte.bytesToString (subVec (v, off, stop 0)) end

  fun pushFixedAscii (buf : ByteBuf.t, s : string, width : int) : unit =
    let
      val raw = Byte.stringToBytes s
      val take = Int.min (width, Word8Vector.length raw)
    in
      ByteBuf.pushSlice (buf, Word8VectorSlice.slice (raw, 0, SOME take));
      if take < width then ByteBuf.pushZeros (buf, width - take) else ()
    end

  fun parseBext (v : Word8Vector.vector) : bext option =
    let val n = Word8Vector.length v
    in
      if n < 602 then NONE
      else
        let
          val ver = Binary.getU16LE (v, 346)
          val umid = subVec (v, 348, 64)
          fun optI16 off =
            if ver >= 2 then
              let val x = Binary.getI16LE (v, off)
              in if x = 0x7FFF then NONE else SOME x end
            else NONE
          val hist = if n > 602 then readFixedAscii (v, 602, n - 602) else ""
        in
          SOME {
            description = readFixedAscii (v, 0, 256),
            originator = readFixedAscii (v, 256, 32),
            originatorReference = readFixedAscii (v, 288, 32),
            originationDate = readFixedAscii (v, 320, 10),
            originationTime = readFixedAscii (v, 330, 8),
            timeReference = Binary.getU64LE (v, 338),
            version = ver,
            umid = umid,
            loudnessValue = optI16 412,
            loudnessRange = optI16 414,
            maxTruePeakLevel = optI16 416,
            maxMomentaryLoudness = optI16 418,
            maxShortTermLoudness = optI16 420,
            codingHistory = hist
          }
        end
    end

  fun encodeBext (b : bext) : Riff.raw_chunk =
    let
      val buf = ByteBuf.new (602 + String.size (#codingHistory b) + 2)
      val () = (
        pushFixedAscii (buf, #description b, 256);
        pushFixedAscii (buf, #originator b, 32);
        pushFixedAscii (buf, #originatorReference b, 32);
        pushFixedAscii (buf, #originationDate b, 10);
        pushFixedAscii (buf, #originationTime b, 8);
        ByteBuf.pushU64LE (buf, IntInf.max (IntInf.fromInt 0, #timeReference b));
        ByteBuf.pushU16LE (buf, #version b);
        let
          val u = #umid b
          val take = Int.min (64, Word8Vector.length u)
        in
          ByteBuf.pushSlice (buf, Word8VectorSlice.slice (u, 0, SOME take));
          if take < 64 then ByteBuf.pushZeros (buf, 64 - take) else ()
        end;
        let val undef = if #version b >= 2 then 0x7FFF else 0
        in
          ByteBuf.pushU16LE (buf, Option.getOpt (#loudnessValue b, undef));
          ByteBuf.pushU16LE (buf, Option.getOpt (#loudnessRange b, undef));
          ByteBuf.pushU16LE (buf, Option.getOpt (#maxTruePeakLevel b, undef));
          ByteBuf.pushU16LE (buf, Option.getOpt (#maxMomentaryLoudness b, undef));
          ByteBuf.pushU16LE (buf, Option.getOpt (#maxShortTermLoudness b, undef))
        end;
        ByteBuf.pushZeros (buf, 180);
        if #codingHistory b <> "" then
          (ByteBuf.pushString (buf, #codingHistory b); ByteBuf.pushByte (buf, 0w0))
        else ()
      )
    in {fourcc = "bext", data = ByteBuf.toVector buf} end

  fun parseCueChunk (v : Word8Vector.vector) : cue_point list =
    if Word8Vector.length v < 4 then []
    else
      let
        val cnt = Int.min (4096, Option.getOpt (Binary.u32ToInt (Binary.getU32LE (v, 0)), 0))
        val avail = (Word8Vector.length v - 4) div 24
        val n = Int.min (cnt, avail)
      in
        List.tabulate (n, fn i =>
          let val o1 = 4 + i * 24
          in {
            id = Option.getOpt (Binary.u32ToInt (Binary.getU32LE (v, o1)), i + 1),
            position = Option.getOpt (Binary.u32ToInt (Binary.getU32LE (v, o1 + 4)), 0),
            dataChunkId = Binary.fourcc (v, o1 + 8),
            chunkStart = Option.getOpt (Binary.u32ToInt (Binary.getU32LE (v, o1 + 12)), 0),
            blockStart = Option.getOpt (Binary.u32ToInt (Binary.getU32LE (v, o1 + 16)), 0),
            sampleOffset = Option.getOpt (Binary.u32ToInt (Binary.getU32LE (v, o1 + 20)), 0),
            label = NONE, note = NONE, sampleLength = NONE
          } end)
      end

  fun mergeAdtl (adtlData : Word8Vector.vector, cues : cue_point list) : cue_point list =
    if null cues then []
    else
    let
      val (_, subs) = Riff.parseListChunks Riff.defaultLimits Binary.LittleEndian adtlData
      val buckets = Int.max (16, length subs * 2 + 1)
      type adtl_patch = {
        labl : string option ref,
        note : string option ref,
        ltxtLabel : string option ref,
        sampleLength : int option ref
      }
      val tbl : (int * adtl_patch) list array = Array.array (buckets, [])
      fun findPatch cid =
        let val b = cid mod buckets
        in
          case List.find (fn (k, _) => k = cid) (Array.sub (tbl, b)) of
            SOME (_, p) => SOME p
          | NONE => NONE
        end
      fun getOrCreatePatch cid =
        case findPatch cid of
          SOME p => p
        | NONE =>
            let
              val b = cid mod buckets
              val p : adtl_patch = {labl = ref NONE, note = ref NONE, ltxtLabel = ref NONE, sampleLength = ref NONE}
              val () = Array.update (tbl, b, (cid, p) :: Array.sub (tbl, b))
            in p end
      val () = List.app (fn {fourcc, data} : Riff.raw_chunk =>
        let val n = Word8Vector.length data
        in
          if n < 4 then ()
          else
            let val cid = Option.getOpt (Binary.u32ToInt (Binary.getU32LE (data, 0)), ~1)
            in
              case fourcc of
                "labl" => #labl (getOrCreatePatch cid) := SOME (readFixedAscii (data, 4, n - 4))
              | "note" => #note (getOrCreatePatch cid) := SOME (readFixedAscii (data, 4, n - 4))
              | "ltxt" =>
                  if n >= 20 then
                    let
                      val p = getOrCreatePatch cid
                      val slen = Option.getOpt (Binary.u32ToInt (Binary.getU32LE (data, 4)), 0)
                      val () = #sampleLength p := SOME slen
                    in
                      if n > 20 andalso not (Option.isSome (!(#ltxtLabel p))) then
                        #ltxtLabel p := SOME (readFixedAscii (data, 20, n - 20))
                      else ()
                    end
                  else ()
              | _ => ()
            end
        end) subs
    in
      List.map (fn c =>
        case findPatch (#id c) of
          NONE => c
        | SOME p =>
            let
              val lbl =
                case !(#labl p) of
                  SOME s => SOME s
                | NONE =>
                    (case #label c of
                       SOME s => SOME s
                     | NONE => !(#ltxtLabel p))
              val nt = case !(#note p) of SOME s => SOME s | NONE => #note c
              val sl = case !(#sampleLength p) of SOME s => SOME s | NONE => #sampleLength c
            in {
              id = #id c, position = #position c, dataChunkId = #dataChunkId c,
              chunkStart = #chunkStart c, blockStart = #blockStart c, sampleOffset = #sampleOffset c,
              label = lbl, note = nt, sampleLength = sl
            } end) cues
    end handle _ => cues

  fun encodeCues (cues : cue_point list) : Riff.raw_chunk list =
    if null cues then []
    else
      let
        val cb = ByteBuf.new (4 + length cues * 24)
        val () = ByteBuf.pushU32LE (cb, Word32.fromInt (length cues))
        val () = List.app (fn c => (
          ByteBuf.pushU32LE (cb, Word32.fromInt (#id c));
          ByteBuf.pushU32LE (cb, Word32.fromInt (#position c));
          ByteBuf.pushString (cb, if String.size (#dataChunkId c) = 4 then #dataChunkId c else "data");
          ByteBuf.pushU32LE (cb, Word32.fromInt (#chunkStart c));
          ByteBuf.pushU32LE (cb, Word32.fromInt (#blockStart c));
          ByteBuf.pushU32LE (cb, Word32.fromInt (#sampleOffset c))
        )) cues
        val cueChunk : Riff.raw_chunk = {fourcc = "cue ", data = ByteBuf.toVector cb}
        val adtlSubs =
          List.concat (List.map (fn c =>
            (case #label c of
               NONE => []
             | SOME s =>
                 let val b = ByteBuf.new (5 + String.size s)
                     val () = (ByteBuf.pushU32LE (b, Word32.fromInt (#id c)); ByteBuf.pushString (b, s); ByteBuf.pushByte (b, 0w0))
                 in [{fourcc = "labl", data = ByteBuf.toVector b}] end)
            @ (case #note c of
                 NONE => []
               | SOME s =>
                   let val b = ByteBuf.new (5 + String.size s)
                       val () = (ByteBuf.pushU32LE (b, Word32.fromInt (#id c)); ByteBuf.pushString (b, s); ByteBuf.pushByte (b, 0w0))
                   in [{fourcc = "note", data = ByteBuf.toVector b}] end)
            @ (case #sampleLength c of
                 NONE => []
               | SOME sl =>
                   let val b = ByteBuf.new 24
                       val () = (
                         ByteBuf.pushU32LE (b, Word32.fromInt (#id c));
                         ByteBuf.pushU32LE (b, Word32.fromInt sl);
                         ByteBuf.pushString (b, "rgn ");
                         ByteBuf.pushZeros (b, 8)
                       )
                   in [{fourcc = "ltxt", data = ByteBuf.toVector b}] end)) cues)
      in
        if null adtlSubs then [cueChunk]
        else [cueChunk, Riff.encodeListChunk Binary.LittleEndian ("adtl", adtlSubs)]
      end

  fun parseSmpl (v : Word8Vector.vector) : sampler option =
    if Word8Vector.length v < 36 then NONE
    else
      let
        fun u32i off = Option.getOpt (Binary.u32ToInt (Binary.getU32LE (v, off)), 0)
        val nLoops = Int.min (256, Int.min (u32i 28, (Word8Vector.length v - 36) div 24))
        val loops =
          List.tabulate (nLoops, fn i =>
            let
              val o1 = 36 + i * 24
              val lt =
                case u32i (o1 + 4) of
                  0 => LoopForward | 1 => LoopAlternating | 2 => LoopBackward | k => LoopOther k
            in {
              id = u32i o1, loopType = lt,
              startFrame = u32i (o1 + 8), endFrame = u32i (o1 + 12),
              fraction = u32i (o1 + 16), playCount = u32i (o1 + 20)
            } end)
      in
        SOME {
          manufacturer = u32i 0, product = u32i 4, samplePeriodNs = u32i 8,
          midiUnityNote = u32i 12, midiPitchFraction = Binary.getU32LE (v, 16),
          smpteFormat = u32i 20, smpteOffset = u32i 24, loops = loops
        }
      end

  fun encodeSmpl (s : sampler) : Riff.raw_chunk =
    let
      val b = ByteBuf.new (36 + length (#loops s) * 24)
      fun p32 x = ByteBuf.pushU32LE (b, Word32.fromInt x)
      val () = (
        p32 (#manufacturer s); p32 (#product s); p32 (#samplePeriodNs s);
        p32 (#midiUnityNote s); ByteBuf.pushU32LE (b, #midiPitchFraction s);
        p32 (#smpteFormat s); p32 (#smpteOffset s); p32 (length (#loops s)); p32 0;
        List.app (fn l => (
          p32 (#id l);
          p32 (case #loopType l of LoopForward => 0 | LoopAlternating => 1 | LoopBackward => 2 | LoopOther k => k);
          p32 (#startFrame l); p32 (#endFrame l); p32 (#fraction l); p32 (#playCount l)
        )) (#loops s)
      )
    in {fourcc = "smpl", data = ByteBuf.toVector b} end

  fun parseInst (v : Word8Vector.vector) : instrument option =
    if Word8Vector.length v < 7 then NONE
    else
      SOME {
        unshiftedNote = Binary.getU8 (v, 0),
        fineTuneCents = Binary.getI8 (v, 1),
        gainDb = Binary.getI8 (v, 2),
        lowNote = Binary.getU8 (v, 3),
        highNote = Binary.getU8 (v, 4),
        lowVelocity = Binary.getU8 (v, 5),
        highVelocity = Binary.getU8 (v, 6)
      }

  fun encodeInst (i : instrument) : Riff.raw_chunk =
    let val b = ByteBuf.new 8
        val () = (
          ByteBuf.pushIntByte (b, #unshiftedNote i);
          ByteBuf.pushIntByte (b, #fineTuneCents i);
          ByteBuf.pushIntByte (b, #gainDb i);
          ByteBuf.pushIntByte (b, #lowNote i);
          ByteBuf.pushIntByte (b, #highNote i);
          ByteBuf.pushIntByte (b, #lowVelocity i);
          ByteBuf.pushIntByte (b, #highVelocity i)
        )
    in {fourcc = "inst", data = ByteBuf.toVector b} end

  fun parsePeak (v : Word8Vector.vector) : peak option =
    if Word8Vector.length v < 8 then NONE
    else
      let
        val ver = Option.getOpt (Binary.u32ToInt (Binary.getU32LE (v, 0)), 1)
        val ts = Binary.getU32LE (v, 4)
        val nCh = (Word8Vector.length v - 8) div 8
        val chs =
          List.tabulate (nCh, fn i =>
            let val o1 = 8 + i * 8
            in {
              value = BinaryFloat.getF32LE (v, o1),
              position = Option.getOpt (Binary.u32ToInt (Binary.getU32LE (v, o1 + 4)), 0)
            } end)
      in SOME {version = ver, timestamp = ts, channels = chs} end

  fun encodePeak (p : peak) : Riff.raw_chunk =
    let
      val b = ByteBuf.new (8 + length (#channels p) * 8)
      val () = (
        ByteBuf.pushU32LE (b, Word32.fromInt (#version p));
        ByteBuf.pushU32LE (b, #timestamp p);
        List.app (fn {value, position} =>
          (ByteBuf.pushF32LE (b, value); ByteBuf.pushU32LE (b, Word32.fromInt position))) (#channels p)
      )
    in {fourcc = "PEAK", data = ByteBuf.toVector b} end
end
