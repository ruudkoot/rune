(* Shared bounded-memory streaming chunk feeder and summary helper for
   `tests/runner/*-stream-bound.sml`. *)
structure StreamBound =
struct
  fun makeChunkRefill {
        header : Word8Vector.vector option,
        chunk : Word8Vector.vector,
        footer : Word8Vector.vector option,
        targetBytes : IntInf.int
      } =
    let
      val chunkLen = IntInf.fromInt (Word8Vector.length chunk)
      val targetChunks =
        if IntInf.<= (chunkLen, IntInf.fromInt 0) then 0
        else IntInf.toInt (IntInf.div (IntInf.+ (targetBytes, IntInf.- (chunkLen, IntInf.fromInt 1)), chunkLen))
      val stage = ref (case header of SOME _ => 0 | NONE => 1)
      val sentChunks = ref 0
      val total = ref (IntInf.fromInt 0)
      fun emit v =
        (total := IntInf.+ (!total, IntInf.fromInt (Word8Vector.length v));
         SOME (Word8VectorSlice.full v))
      fun refill () =
        case !stage of
          0 =>
            (stage := 1;
             case header of
               SOME h => emit h
             | NONE => refill ())
        | 1 =>
            if !sentChunks < targetChunks then
              (sentChunks := !sentChunks + 1;
               emit chunk)
            else
              (stage := 2;
               case footer of
                 SOME f => emit f
               | NONE => (stage := 3; NONE))
        | _ => NONE
    in
      {
        refill = refill,
        targetChunks = targetChunks,
        totalBytes = fn () => !total
      }
    end

  fun finish {suite : string, ok : bool, detail : string} : unit =
    let
      val tag = if ok then "PASS" else "FAIL"
    in
      print (tag ^ " " ^ suite ^ ": " ^ detail ^ "\n");
      if ok then () else OS.Process.exit OS.Process.failure
    end
end
