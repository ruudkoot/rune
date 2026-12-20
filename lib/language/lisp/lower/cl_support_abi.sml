(* Frozen SML support layer loader, `ClVal` ABI binder, and cross-unit linker
   (`cl_support_abi_sig.sml`).

   Implements: CL_SUPPORT_ABI *)
structure ClSupportAbi : CL_SUPPORT_ABI =
struct
  exception SupportError = MidSupport.SupportError

  type symbol = MidSupport.symbol

  type layer = MidSupport.layer

  type cl_types = {
    clOpaqueTy : Ty.ty,
    clRealTy : Ty.ty,
    clFunTy : Ty.ty,
    clTy : Ty.ty
  }

  val tagRealBig = 0
  val tagRealDoubleFloat = 1
  val tagRealFix = 2
  val tagRealRatio = 3
  val tagRealSingleFloat = 4

  val tagFun0 = 0
  val tagFun1 = 1
  val tagFun2 = 2
  val tagFun3 = 3
  val tagFun4 = 4
  val tagFunN = 5
  val tagFunNamed = 6

  val tagValArr = 0
  val tagValBignum = 1
  val tagValChar = 2
  val tagValClos = 3
  val tagValComplex = 4
  val tagValCons = 5
  val tagValDFloat = 6
  val tagValFixnum = 7
  val tagValFun = 8
  val tagValHashTab = 9
  val tagValNil = 10
  val tagValPathname = 11
  val tagValPkg = 12
  val tagValRandomState = 13
  val tagValRat = 14
  val tagValReadtable = 15
  val tagValRestart = 16
  val tagValSFloat = 17
  val tagValStream = 18
  val tagValStruct = 19
  val tagValSym = 20
  val tagValUnbound = 21

  fun registerClTypes () : cl_types =
    let
      val realTy : Ty.ty = MidBuilder.realTy
      val intinfTy : Ty.ty = MidBuilder.intinfTy
      val vectorTy = MidBuilder.vectorTy

      val opqTc = Types.freshTycon ("cl_opaque", 0, false)
      val rnTc = Types.freshTycon ("cl_real", 0, false)
      val fnTc = Types.freshTycon ("cl_fun", 0, false)
      val clTc = Types.freshTycon ("cl_val", 0, false)

      val opqTy = Ty.con (#stamp opqTc, "cl_opaque", [])
      val rnTy = Ty.con (#stamp rnTc, "cl_real", [])
      val fnTy = Ty.con (#stamp fnTc, "cl_fun", [])
      val clTy = Ty.con (#stamp clTc, "cl_val", [])

      val () =
        Ty.bindDatatypeDirect (#stamp opqTc, {
          params = [],
          cons = [(0, "ClOpaque", SOME Ty.int)]
        })
      val () =
        Ty.bindDatatypeDirect (#stamp rnTc, {
          params = [],
          cons = [
            (tagRealBig, "Big", SOME intinfTy),
            (tagRealDoubleFloat, "DoubleFloat", SOME realTy),
            (tagRealFix, "Fix", SOME Ty.int),
            (tagRealRatio, "Ratio", SOME opqTy),
            (tagRealSingleFloat, "SingleFloat", SOME realTy)
          ]
        })
      val () =
        Ty.bindDatatypeDirect (#stamp fnTc, {
          params = [],
          cons = [
            (tagFun0, "Fun0", SOME (Ty.arrow (Ty.unit, clTy))),
            (tagFun1, "Fun1", SOME (Ty.arrow (clTy, clTy))),
            (tagFun2, "Fun2", SOME (Ty.arrow (Ty.tuple [clTy, clTy], clTy))),
            (tagFun3, "Fun3", SOME (Ty.arrow (Ty.tuple [clTy, clTy, clTy], clTy))),
            (tagFun4, "Fun4", SOME (Ty.arrow (Ty.tuple [clTy, clTy, clTy, clTy], clTy))),
            (tagFunN, "FunN", SOME (Ty.arrow (vectorTy clTy, clTy))),
            (tagFunNamed, "FunNamed", SOME (Ty.tuple [Ty.string, fnTy]))
          ]
        })
      val () =
        Ty.bindDatatypeDirect (#stamp clTc, {
          params = [],
          cons = [
            (tagValArr, "Arr", SOME opqTy),
            (tagValBignum, "Bignum", SOME intinfTy),
            (tagValChar, "Char", SOME Ty.int),
            (tagValClos, "Clos", SOME opqTy),
            (tagValComplex, "Complex", SOME (Ty.tuple [rnTy, rnTy])),
            (tagValCons, "Cons", SOME (Ty.tuple [Ty.refTy clTy, Ty.refTy clTy])),
            (tagValDFloat, "DFloat", SOME realTy),
            (tagValFixnum, "Fixnum", SOME Ty.int),
            (tagValFun, "Fun", SOME fnTy),
            (tagValHashTab, "HashTab", SOME opqTy),
            (tagValNil, "Nil", NONE),
            (tagValPathname, "Pathname", SOME opqTy),
            (tagValPkg, "Pkg", SOME opqTy),
            (tagValRandomState, "RandomState", SOME opqTy),
            (tagValRat, "Rat", SOME opqTy),
            (tagValReadtable, "Readtable", SOME opqTy),
            (tagValRestart, "Restart", SOME opqTy),
            (tagValSFloat, "SFloat", SOME realTy),
            (tagValStream, "Stream", SOME opqTy),
            (tagValStruct, "Struct", SOME opqTy),
            (tagValSym, "Sym", SOME opqTy),
            (tagValUnbound, "Unbound", NONE)
          ]
        })
    in
      {clOpaqueTy = opqTy, clRealTy = rnTy, clFunTy = fnTy, clTy = clTy}
    end

  val empty = MidSupport.empty
  val fromUnits = MidSupport.fromUnits
  val merge = MidSupport.merge
  val loadFiles = MidSupport.loadFiles
  val loadDir = MidSupport.loadDir
  val loadBundle = MidSupport.loadBundle
  val target = MidSupport.target
  val fingerprint = MidSupport.fingerprint
  val units = MidSupport.units
  val symbols = MidSupport.symbols
  val findAll = MidSupport.findAll
  val findWithArity = MidSupport.findWithArity
  val find = MidSupport.find
  val formatManifest = MidSupport.formatManifestFor "rlisp"
  val writeManifest = MidSupport.writeManifestFor "rlisp"

  fun linkProgram ({supportUnits, evalUnits, stdlibUnits, lispUnits, target = tgt} :
                   {supportUnits : Link.unitCode list,
                    evalUnits : Link.unitCode list,
                    stdlibUnits : Link.unitCode list,
                    lispUnits : Link.unitCode list,
                    target : string}) : Code.program =
    MidSupport.linkProgram {
      units = supportUnits @ evalUnits @ stdlibUnits @ lispUnits,
      target = tgt
    }

  fun linkWithSupport ({supportUnits, evalUnits, stdlibUnits, lispUnits, target = tgt, out} :
                       {supportUnits : Link.unitCode list,
                        evalUnits : Link.unitCode list,
                        stdlibUnits : Link.unitCode list,
                        lispUnits : Link.unitCode list,
                        target : string,
                        out : string}) : unit =
    MidSupport.linkWithSupport {
      units = supportUnits @ evalUnits @ stdlibUnits @ lispUnits,
      target = tgt,
      out = out
    }
end
