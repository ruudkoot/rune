(* Atomic HuggingFace `.safetensors` + JSON training checkpoint persistence
   for `ParamTree.t` parameters and structured training state.

   Implements: NN_CHECKPOINT *)
structure NnCheckpoint :> NN_CHECKPOINT =
struct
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
      val stBytes =
        TensorSafetensors.encode {
          metadata = [("epoch", Int.toString epoch), ("step", Int.toString step)],
          tensors = ParamTree.toDynList params
        }
        handle TensorError.TensorError {code = TensorError.UnsupportedDtype, message} =>
                 NnError.unsupportedError (opName, message)
             | TensorError.TensorError {message, ...} =>
                 NnError.argError (opName, message)
      val metaJson =
        Json.Object [
          ("epoch", Json.int epoch),
          ("step", Json.int step),
          ("metadata", Json.Object metadata)
        ]
    in
      (FileIo.writeBytesAtomic (path ^ ".safetensors", stBytes);
       Json.writeFile JsonConfig.prettyEmit (path ^ ".json") metaJson)
      handle IO.Io e => NnError.ioError (opName, "failed writing checkpoint: " ^ #name e)
    end

  fun load (lim : NnLimits.limits) (dt : 'a TensorDtype.dtype) (path : string)
    : {params : 'a ParamTree.t,
       metadata : (string * Json.value) list,
       epoch : int,
       step : int} =
    let
      val opName = "NnCheckpoint.load"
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
          NnError.formatError (opName, "malformed checkpoint JSON: " ^ #message err)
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
          SOME ms => ms
        | NONE => []

      val {tensors, ...} =
        TensorSafetensors.readFile (NnLimits.toTensorLimits lim) (path ^ ".safetensors")
        handle TensorError.TensorError {code = TensorError.LimitExceeded, message} =>
                 NnError.limitError (opName, message)
             | TensorError.TensorError {code = TensorError.UnsupportedDtype, message} =>
                 NnError.unsupportedError (opName, message)
             | TensorError.TensorError {message, ...} =>
                 NnError.formatError (opName, message)
             | IO.Io e =>
                 NnError.ioError (opName, "cannot read '" ^ path ^ ".safetensors': " ^ #name e)

      val params = ParamTree.fromDynList dt tensors
    in
      {
        params = params,
        metadata = metadata,
        epoch = epoch,
        step = step
      }
    end
end
