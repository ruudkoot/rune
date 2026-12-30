(* Atomic `TensorBundle` (`"RNN1"` JSON + `.safetensors`) training checkpoint
   persistence for `ParamTree.t` parameters and structured training state.

   Implements: NN_CHECKPOINT *)
structure NnCheckpoint :> NN_CHECKPOINT =
struct
  val bundleSpec : TensorBundle.format_spec = {
    magic = "RNN1",
    version = 1,
    formatName = "NnCheckpoint"
  }

  fun mapTensorErr (opName : string, ex : exn) : 'a =
    case ex of
      TensorError.TensorError {code = TensorError.LimitExceeded, message} =>
        NnError.limitError (opName, message)
    | TensorError.TensorError {code = TensorError.UnsupportedDtype, message} =>
        NnError.unsupportedError (opName, message)
    | TensorError.TensorError {code = TensorError.DtypeMismatch, message} =>
        NnError.dtypeError (opName, message)
    | TensorError.TensorError {message, ...} =>
        NnError.formatError (opName, message)
    | IO.Io e =>
        NnError.ioError (opName, "I/O error on checkpoint: " ^ #name e)
    | _ => raise ex

  fun fileReadable (path : string) : bool =
    OS.FileSys.access (path, [OS.FileSys.A_READ])
    handle OS.SysErr _ => false

  fun jsonDepth (v : Json.value) : int =
    case v of
      Json.Array xs =>
        1 + List.foldl (fn (x, mx) => Int.max (mx, jsonDepth x)) 0 xs
    | Json.Object ms =>
        1 + List.foldl (fn ((_, x), mx) => Int.max (mx, jsonDepth x)) 0 ms
    | _ => 1

  fun save {path : string,
            params : 'a ParamTree.t,
            metadata : (string * Json.value) list,
            epoch : int,
            step : int} : unit =
    let
      val opName = "NnCheckpoint.save"
      val () =
        if path = "" then NnError.argError (opName, "checkpoint path must be non-empty")
        else ()
      val metaJson =
        Json.Object [
          ("format", Json.String "rnn"),
          ("version", Json.int 1),
          ("epoch", Json.int epoch),
          ("step", Json.int step),
          ("metadata", Json.Object metadata)
        ]
      val payload : TensorBundle.payload = {
        meta = metaJson,
        tensors = ParamTree.toDynList params
      }
    in
      TensorBundle.writeAtomic bundleSpec (path, payload)
      handle TensorError.TensorError {code = TensorError.UnsupportedDtype, message} =>
               NnError.unsupportedError (opName, message)
           | TensorError.TensorError {message, ...} =>
               NnError.argError (opName, message)
           | IO.Io e =>
               NnError.ioError (opName, "failed writing checkpoint: " ^ #name e)
    end

  fun parseCheckpointMeta (opName : string, lim : NnLimits.limits, root : Json.value)
    : {epoch : int, step : int, metadata : (string * Json.value) list} =
    let
      val () =
        if jsonDepth root > #maxMetadataDepth lim then
          NnError.limitError (opName, "checkpoint JSON depth exceeds maxMetadataDepth")
        else ()
      val () =
        case Json.getField ("format", root) of
          NONE => ()
        | SOME v =>
            (case Json.toStringVal v of
               SOME "rnn" => ()
             | _ => NnError.formatError (opName, "checkpoint JSON invalid 'format' tag"))
      val () =
        case Json.getField ("version", root) of
          NONE => ()
        | SOME v =>
            (case Json.toInt v of
               SOME 1 => ()
             | _ => NnError.formatError (opName, "checkpoint JSON unsupported version"))
      val epoch =
        case Option.mapPartial Json.toInt (Json.getField ("epoch", root)) of
          SOME e => e
        | NONE => NnError.formatError (opName, "checkpoint JSON missing integer 'epoch'")
      val step =
        case Option.mapPartial Json.toInt (Json.getField ("step", root)) of
          SOME s => s
        | NONE => NnError.formatError (opName, "checkpoint JSON missing integer 'step'")
      val metadata =
        case Option.mapPartial Json.toObject (Json.getField ("metadata", root)) of
          SOME ms =>
            if List.length ms > #maxEntries lim then
              NnError.limitError (opName, "checkpoint metadata entries exceed maxEntries")
            else ms
        | NONE => []
    in
      {epoch = epoch, step = step, metadata = metadata}
    end

  fun loadLegacyPair (opName : string, lim : NnLimits.limits, dt : 'a TensorDtype.dtype, path : string) =
    let
      val jsonText =
        FileIo.readTextBounded (IntInf.fromInt (#maxHeaderBytes lim), path ^ ".json")
        handle FileIo.FileTooLarge _ =>
                 NnError.limitError (opName, "checkpoint metadata JSON exceeds maxHeaderBytes")
             | IO.Io e =>
                 NnError.ioError (opName, "cannot read '" ^ path ^ ".json': " ^ #name e)
      val jLim : JsonConfig.limits = {
        maxDepth = SOME (#maxMetadataDepth lim),
        maxStringBytes = SOME (#maxStringBytes lim),
        maxNumberBytes = SOME 128,
        maxArrayItems = SOME (#maxArrayLen lim),
        maxObjectMembers = SOME (#maxEntries lim),
        maxInputBytes = SOME (#maxHeaderBytes lim),
        maxPatchCopyNodes = SOME (#maxEntries lim)
      }
      val cfg = JsonConfig.withLimits jLim JsonConfig.default
      val root =
        Json.parseWith cfg jsonText
        handle JsonPos.JsonError err =>
          if #category err = JsonPos.Limit then
            NnError.limitError (opName, "checkpoint JSON exceeded limits: " ^ #message err)
          else
            NnError.formatError (opName, "malformed checkpoint JSON: " ^ #message err)
      val {epoch, step, metadata} = parseCheckpointMeta (opName, lim, root)
      val {tensors, ...} =
        TensorSafetensors.readFile (NnLimits.toTensorLimits lim) (path ^ ".safetensors")
        handle ex => mapTensorErr (opName, ex)
    in
      {
        params = ParamTree.fromDynList dt tensors,
        metadata = metadata,
        epoch = epoch,
        step = step
      }
    end

  fun load (lim : NnLimits.limits) (dt : 'a TensorDtype.dtype) (path : string)
    : {params : 'a ParamTree.t,
       metadata : (string * Json.value) list,
       epoch : int,
       step : int} =
    let
      val opName = "NnCheckpoint.load"
      val () =
        if path = "" then NnError.argError (opName, "checkpoint path must be non-empty")
        else ()
    in
      if not (fileReadable path)
         andalso fileReadable (path ^ ".json")
         andalso fileReadable (path ^ ".safetensors") then
        loadLegacyPair (opName, lim, dt, path)
      else
        let
          val tLim = NnLimits.toTensorLimits lim
          val src =
            ByteSource.fromFile path
            handle IO.Io e =>
              NnError.ioError (opName, "cannot open checkpoint '" ^ path ^ "': " ^ #name e)
          val hdr =
            (TensorBundle.inspectSource bundleSpec tLim src
             handle ex => (ByteSource.close src; mapTensorErr (opName, ex)))
          val () = ByteSource.close src
          val () =
            if IntInf.> (#jsonBytes hdr, IntInf.fromInt (#maxHeaderBytes lim)) then
              NnError.limitError (opName, "checkpoint metadata JSON exceeds maxHeaderBytes")
            else ()
          val {meta, tensors} =
            TensorBundle.readFile bundleSpec tLim path
            handle ex => mapTensorErr (opName, ex)
          val {epoch, step, metadata} = parseCheckpointMeta (opName, lim, meta)
        in
          {
            params = ParamTree.fromDynList dt tensors,
            metadata = metadata,
            epoch = epoch,
            step = step
          }
        end
    end
end
