(* Pure-SML multi-array NumPy `.npz` archive reader and writer backed by
   `lib/zip` with ZIP-bomb and shape-overflow pre-allocation protection.

   Implements: TENSOR_NPZ *)
structure TensorNpz :> TENSOR_NPZ =
struct
  fun mapZipError (Zip.ZipError {kind, entry, message, ...}) : exn =
        let
          val prefix = case entry of SOME e => "npz (" ^ e ^ "): " | NONE => "npz: "
        in
          case kind of
            Zip.OutputLimitExceeded => TensorError.TensorError {code = TensorError.LimitExceeded, message = prefix ^ message}
          | Zip.RatioLimitExceeded => TensorError.TensorError {code = TensorError.LimitExceeded, message = prefix ^ message}
          | Zip.EntryLimitExceeded => TensorError.TensorError {code = TensorError.LimitExceeded, message = prefix ^ message}
          | Zip.CodecLimitExceeded => TensorError.TensorError {code = TensorError.LimitExceeded, message = prefix ^ message}
          | _ => TensorError.TensorError {code = TensorError.InvalidFormat, message = prefix ^ message}
        end
    | mapZipError ex = ex

  fun makeZipReadOpts (lim : TensorError.limits) : Zip.read_options =
    let
      val base = Zip.defaultReadOptions
      val baseLim = #limits base
      val zLim : Zip.limits = {
        maxEntries = SOME (#maxEntries lim),
        maxEntryUncompressed = SOME (#maxBytes lim),
        maxTotalUncompressed = SOME (#maxBytes lim),
        maxCompressionRatio = #maxCompressionRatio baseLim,
        ratioMinBytes = IntInf.min (#ratioMinBytes baseLim, #maxBytes lim),
        maxLzmaDictBytes = #maxLzmaDictBytes baseLim,
        maxZstdWindowBytes = #maxZstdWindowBytes baseLim,
        maxExtraBytes = #maxExtraBytes baseLim,
        maxCommentBytes = #maxCommentBytes baseLim,
        allowOverlappingEntries = false,
        allowDuplicateNames = false,
        allowPrefixBytes = true,
        allowTrailingBytes = true,
        checkLocalCentralConsistency = true,
        iso21320Only = false
      }
    in
      {
        limits = zLim,
        legacyEncoding = #legacyEncoding base,
        utf8Mode = #utf8Mode base,
        codecs = #codecs base
      }
    end

  fun validateLogicalName (name : string) : unit =
    let
      val n = String.size name
      fun hasBadChar () =
        CharVector.exists (fn c => c = #"\000" orelse c = #"\\") name
      fun hasDotDotSeg () =
        List.exists (fn seg => seg = "..") (String.fields (fn c => c = #"/") name)
    in
      if n = 0 then
        TensorError.fail (TensorError.InvalidFormat, "npz: empty tensor name")
      else if String.sub (name, 0) = #"/" orelse hasBadChar () orelse hasDotDotSeg () then
        TensorError.fail (TensorError.InvalidFormat,
          "npz: invalid archive entry name '" ^ name ^ "'")
      else ()
    end

  fun stripNpySuffix (name : string) : string =
    if String.isSuffix ".npy" name then
      let
        val logical = String.substring (name, 0, String.size name - 4)
        val () = validateLogicalName logical
      in
        logical
      end
    else
      TensorError.fail (TensorError.InvalidFormat,
        "npz: archive entry '" ^ name ^ "' does not end with '.npy'")

  fun addNpySuffix (name : string) : string =
    if String.isSuffix ".npy" name then
      let
        val logical = String.substring (name, 0, String.size name - 4)
        val () = validateLogicalName logical
      in
        name
      end
    else
      let
        val () = validateLogicalName name
      in
        name ^ ".npy"
      end

  fun fileEntries (arch : Zip.archive) : Zip.entry list =
    List.filter (fn e => #kind e = ZipFormat.File) (Zip.entries arch)

  fun listNames (lim : TensorError.limits) (bytes : Word8Vector.vector) : string list =
    let
      val () = TensorLimits.validate lim
      val arch =
        Zip.openBytesWith (makeZipReadOpts lim) bytes
        handle ex => raise mapZipError ex
      val names =
        (List.map (fn e => stripNpySuffix (#name e)) (fileEntries arch)
         handle ex => (Zip.close arch; raise mapZipError ex))
      val () = Zip.close arch
    in
      names
    end

  fun decodeArchive (lim : TensorError.limits) (arch : Zip.archive) : (string * DynTensor.t) list =
    let
      val ents = fileEntries arch
      val () =
        if List.length ents > #maxEntries lim then
          TensorError.fail (TensorError.LimitExceeded,
            "npz: entry count exceeds maxEntries " ^ Int.toString (#maxEntries lim))
        else ()
      val totalUncomp =
        List.foldl (fn (e, acc) => IntInf.+ (acc, #uncompressedSize e)) (IntInf.fromInt 0) ents
      val () =
        if IntInf.> (totalUncomp, #maxBytes lim) then
          TensorError.fail (TensorError.LimitExceeded,
            "npz: total uncompressed size " ^ IntInf.toString totalUncomp
            ^ " exceeds maxBytes " ^ IntInf.toString (#maxBytes lim))
        else ()
      val cumElems = ref (IntInf.fromInt 0)
      val cumBytes = ref (IntInf.fromInt 0)
      fun readOne (e : Zip.entry) =
        let
          val logicalName = stripNpySuffix (#name e)
          val () =
            if IntInf.> (#uncompressedSize e, #maxBytes lim) then
              TensorError.fail (TensorError.LimitExceeded,
                "npz: entry '" ^ logicalName ^ "' exceeds maxBytes")
            else ()
          val rawBytes =
            Zip.readEntry (arch, e)
            handle ex => raise mapZipError ex
          val dyn = TensorNpy.decode lim rawBytes
          val () = cumElems := IntInf.+ (!cumElems, IntInf.fromInt (DynTensor.size dyn))
          val () = cumBytes := IntInf.+ (!cumBytes, IntInf.fromInt (Word8Vector.length rawBytes))
          val () =
            if IntInf.> (!cumElems, #maxElements lim) then
              TensorError.fail (TensorError.LimitExceeded,
                "npz: cumulative element count exceeds maxElements")
            else if IntInf.> (!cumBytes, #maxBytes lim) then
              TensorError.fail (TensorError.LimitExceeded,
                "npz: cumulative byte count exceeds maxBytes")
            else ()
        in
          (logicalName, dyn)
        end
    in
      List.map readOne ents
    end

  fun decode (lim : TensorError.limits) (bytes : Word8Vector.vector) : (string * DynTensor.t) list =
    let
      val () = TensorLimits.validate lim
      val arch =
        Zip.openBytesWith (makeZipReadOpts lim) bytes
        handle ex => raise mapZipError ex
      val res = decodeArchive lim arch handle ex => (Zip.close arch; raise ex)
      val () = Zip.close arch
    in
      res
    end

  fun readFile (lim : TensorError.limits) (path : string) : (string * DynTensor.t) list =
    let
      val () = TensorLimits.validate lim
      val arch =
        Zip.openFileWith (makeZipReadOpts lim) path
        handle ex => raise mapZipError ex
      val res = decodeArchive lim arch handle ex => (Zip.close arch; raise ex)
      val () = Zip.close arch
    in
      res
    end

  fun sortStrings (xs : string list) : string list =
    let
      fun merge ([], ys) = ys
        | merge (xs, []) = xs
        | merge (x :: xs', y :: ys') =
            if String.compare (x, y) <> GREATER then x :: merge (xs', y :: ys')
            else y :: merge (x :: xs', ys')
      fun msort [] = []
        | msort [x] = [x]
        | msort ys =
            let val mid = List.length ys div 2
            in merge (msort (List.take (ys, mid)), msort (List.drop (ys, mid))) end
    in
      msort xs
    end

  fun checkNoDuplicateNames (names : string list) : unit =
    let
      val sorted = sortStrings names
      fun scan (a :: (rest as b :: _)) =
            if a = b then
              TensorError.fail (TensorError.InvalidFormat,
                "npz: duplicate tensor name '" ^ a ^ "'")
            else scan rest
        | scan _ = ()
    in
      scan sorted
    end

  fun buildEntrySpecs (named : (string * DynTensor.t) list) : Zip.entry_spec list =
    let
      val entryNames = List.map (fn (nm, _) => addNpySuffix nm) named
      val () = checkNoDuplicateNames entryNames
    in
      ListPair.map (fn (entryName, (_, dyn)) =>
        let
          val npyBytes = TensorNpy.encode dyn
        in
          {header = Zip.makeEntryHeader entryName, data = npyBytes}
        end) (entryNames, named)
    end

  fun writeOpts ({compress : bool} : {compress : bool}) : Zip.write_options =
    let
      val base = Zip.defaultWriteOptions
    in
      {
        defaultMethod = if compress then ZipFormat.Deflate else ZipFormat.Store,
        deflateLevel = #deflateLevel base,
        bzip2BlockSize = #bzip2BlockSize base,
        lzmaProps = #lzmaProps base,
        zstdOptions = #zstdOptions base,
        comment = #comment base,
        prefix = #prefix base,
        forceZip64 = #forceZip64 base,
        useDataDescriptor = #useDataDescriptor base,
        emitExtendedTimestamp = #emitExtendedTimestamp base,
        reproducible = #reproducible base,
        fixedTime = #fixedTime base,
        sortEntries = #sortEntries base,
        rngSeed = #rngSeed base,
        codecs = #codecs base
      }
    end

  fun encode (opts : {compress : bool}) (named : (string * DynTensor.t) list) : Word8Vector.vector =
    Zip.createBytes (writeOpts opts) (buildEntrySpecs named)
    handle ex => raise mapZipError ex

  fun writeFile (opts : {compress : bool}) (path : string, named : (string * DynTensor.t) list) : unit =
    Zip.createFile (writeOpts opts) path (buildEntrySpecs named)
    handle ex => raise mapZipError ex
end
