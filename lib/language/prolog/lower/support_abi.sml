(* Frozen SML support layer loader, ABI symbol index, and cross-unit linker
   (support_abi_sig.sml).

   Implements: SUPPORT_ABI *)
structure SupportAbi : SUPPORT_ABI =
struct
  exception SupportError = MidSupport.SupportError
  type symbol = MidSupport.symbol
  type layer = MidSupport.layer

  val empty = MidSupport.empty
  val fromUnits = MidSupport.fromUnits
  val loadFiles = MidSupport.loadFiles
  val loadDir = MidSupport.loadDir
  val target = MidSupport.target
  val fingerprint = MidSupport.fingerprint
  val units = MidSupport.units
  val symbols = MidSupport.symbols
  val find = MidSupport.find
  val findWithArity = MidSupport.findWithArity
  val findAll = MidSupport.findAll

  fun formatManifest layer =
    MidSupport.formatManifestFor "rprolog" layer

  fun writeManifest (layer, path) =
    MidSupport.writeManifestFor "rprolog" (layer, path)

  fun linkProgram {supportUnits, prologUnits, target} =
    MidSupport.linkProgram {units = supportUnits @ prologUnits, target = target}

  fun linkWithSupport {supportUnits, prologUnits, target, out} =
    MidSupport.linkWithSupport {units = supportUnits @ prologUnits, target = target, out = out}
end
