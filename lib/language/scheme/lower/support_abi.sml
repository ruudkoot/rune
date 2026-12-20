(* Frozen SML support layer loader, ABI symbol index, and cross-unit linker
   (support_abi_sig.sml).

   Implements: SCM_SUPPORT_ABI *)
structure ScmSupportAbi : SCM_SUPPORT_ABI =
struct
  exception SupportError = MidSupport.SupportError

  type symbol = MidSupport.symbol
  type layer = MidSupport.layer

  val empty = MidSupport.empty
  val fromUnits = MidSupport.fromUnits
  val loadFiles = MidSupport.loadFiles
  val loadDir = MidSupport.loadDir
  val merge = MidSupport.merge

  val target = MidSupport.target
  val fingerprint = MidSupport.fingerprint
  val units = MidSupport.units
  val symbols = MidSupport.symbols
  val find = MidSupport.find
  val findWithArity = MidSupport.findWithArity
  val findAll = MidSupport.findAll

  fun formatManifest (l : layer) : string =
    MidSupport.formatManifestFor "rscheme" l

  fun writeManifest (l : layer, path : string) : unit =
    MidSupport.writeManifestFor "rscheme" (l, path)

  fun linkProgram ({supportUnits, evalUnits, schemeUnits, target = tgt} :
                   {supportUnits : Link.unitCode list,
                    evalUnits : Link.unitCode list,
                    schemeUnits : Link.unitCode list,
                    target : string}) : Code.program =
    MidSupport.linkProgram {
      units = supportUnits @ evalUnits @ schemeUnits,
      target = tgt
    }

  fun linkWithSupport ({supportUnits, evalUnits, schemeUnits, target = tgt, out} :
                       {supportUnits : Link.unitCode list,
                        evalUnits : Link.unitCode list,
                        schemeUnits : Link.unitCode list,
                        target : string,
                        out : string}) : unit =
    MidSupport.linkWithSupport {
      units = supportUnits @ evalUnits @ schemeUnits,
      target = tgt,
      out = out
    }
end
