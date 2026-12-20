(* Extract eval-layer unit files not already present in the support layer. *)
structure BuildEvalDelta =
struct
  open BuildCommon

  fun readUnitId (path : string) : string =
    let
      val bytes = FileIo.readBytes path
      val n = Word8Vector.length bytes
      val () = need (n >= 20, "eval-delta: truncated unit file: " ^ path)
      val nameLen = Word32.toInt (Binary.getU32LE (bytes, 16))
      val () = need (nameLen >= 0 andalso 20 + nameLen <= n, "eval-delta: invalid unit id length in " ^ path)
    in
      Byte.unpackStringVec (Word8VectorSlice.slice (bytes, 20, SOME nameLen))
    end

  fun resolveUnit (layerDir : string, line : string) : string =
    if exists line then line
    else
      let val cand = OS.Path.concat (layerDir, line)
      in if exists cand then cand else OS.Path.concat (layerDir, OS.Path.file line) end

  fun readUnitLines (dir : string) : string list =
    List.filter (fn s => s <> "") (List.map trim (lines (read (OS.Path.concat (dir, "units")))))

  fun main [supDir, stgDir, outDir] =
        let
          val supLines = readUnitLines supDir
          val supIds = ListSort.sortUnique String.compare
                         (List.map (fn l => readUnitId (resolveUnit (supDir, l))) supLines)
          val supVec = Vector.fromList supIds
          fun inSupport (id : string) : bool =
            let
              fun go (lo, hi) =
                if lo >= hi then false
                else
                  let val mid = lo + (hi - lo) div 2
                  in case String.compare (id, Vector.sub (supVec, mid)) of
                       LESS => go (lo, mid)
                     | GREATER => go (mid + 1, hi)
                     | EQUAL => true
                  end
            in go (0, Vector.length supVec) end
          val stgLines = readUnitLines stgDir
          val () = mkdirs outDir
          val keptRev =
            List.foldl (fn (line, acc) =>
                          let val src = resolveUnit (stgDir, line)
                          in
                            if inSupport (readUnitId src) then acc
                            else
                              let val base = OS.Path.file src
                              in copy src (OS.Path.concat (outDir, base)); base :: acc end
                          end) [] stgLines
          val kept = List.rev keptRev
          val () = write (OS.Path.concat (outDir, "units"), String.concat (List.map (fn k => k ^ "\n") kept))
          val () = need (not (null kept), "eval-delta: empty eval delta layer")
        in
          0
        end
    | main _ = raise Usage "eval-delta SUPPORT_DIR STAGE_DIR OUT_DIR"
end
