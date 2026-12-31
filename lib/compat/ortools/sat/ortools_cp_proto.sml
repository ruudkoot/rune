(* Shallow vendor-isolated Google OR-Tools v10.0 CP-SAT Protobuf facade.

   Implements: ORTOOLS_CP_PROTO *)
structure OrToolsCpProto :> ORTOOLS_CP_PROTO =
struct
  fun exportToFile (opts : {compress : bool}) (path : string, m : OrToolsCpModel.t) : unit =
    CpSatIo.writeModelProto opts (path, OrToolsCpModel.toCpModel m)

  fun importFromFile (lim : CpSatLimits.t) (path : string) : OrToolsCpModel.t =
    OrToolsCpModel.fromCpModel (CpSatIo.readModelProto lim path)

  fun encodeModel (m : OrToolsCpModel.t) : Word8Vector.vector =
    CpSatProto.encodeModel (OrToolsCpModel.toCpModel m)

  fun decodeModel (lim : CpSatLimits.t) (bytes : Word8Vector.vector) : OrToolsCpModel.t =
    OrToolsCpModel.fromCpModel (CpSatProto.decodeModel lim bytes)

  val encodeResponse = CpSatProto.encodeResponse
  val decodeResponse = CpSatProto.decodeResponse
end
