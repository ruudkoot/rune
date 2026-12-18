(* Frozen SML support layer loader, `ClVal` ABI binder, and cross-unit linker
   (`cl_support_abi_sig.sml`).

   Implements: CL_SUPPORT_ABI *)
structure ClSupportAbi : CL_SUPPORT_ABI =
struct
  exception SupportError of string

  type symbol = {
    name : string,
    key : Link.key,
    arity : int,
    paramReps : int list,
    resultRep : int
  }

  type layer = {
    target : string,
    fingerprint : int,
    units : Link.unitCode list,
    allSymbols : symbol list,
    byName : symbol list StringMap.map
  }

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
      val realTy : Ty.ty = Ty.con (#stamp Types.realTycon, #name Types.realTycon, [])
      val intinfTy : Ty.ty = Ty.con (#stamp Types.intinfTycon, #name Types.intinfTycon, [])
      fun vectorTy t = Ty.con (#stamp Types.vectorTycon, #name Types.vectorTycon, [t])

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

  fun targetOfFingerprint (fp : int) : string =
    if fp = RegCodes.fingerprint then "registers"
    else if fp = Opcodes.fingerprint then "stack"
    else raise SupportError ("unknown bytecode fingerprint " ^ Int.toString fp)

  fun fingerprintOfTarget (tgt : string) : int =
    case tgt of
      "registers" => RegCodes.fingerprint
    | "stack" => Opcodes.fingerprint
    | _ => raise SupportError ("unknown bytecode target \"" ^ tgt ^ "\" (expected \"registers\" or \"stack\")")

  fun empty (tgt : string) : layer =
    {target = tgt,
     fingerprint = fingerprintOfTarget tgt,
     units = [],
     allSymbols = [],
     byName = StringMap.empty}

  fun inferStackArities (funcs : Code.func vector) : int IntMap.map =
    let
      val nown = Vector.length funcs
      fun note (fid, ar, m) =
        if fid >= 0 andalso fid < nown andalso ar >= 0 then IntMap.insert (m, fid, ar) else m
      fun scanItem (it, m) =
        case it of
          Code.Op (opc, [fid, ar]) =>
            if opc = Opcodes.CALLK orelse opc = Opcodes.TAILCALLK then note (fid, ar, m) else m
        | Code.Ops (opc, [Code.I fid, Code.I ar]) =>
            if opc = Opcodes.CALLK orelse opc = Opcodes.TAILCALLK then note (fid, ar, m) else m
        | _ => m
      fun scanFunc (f : Code.func, m) = List.foldl scanItem m (#code f)
    in
      Vector.foldl scanFunc IntMap.empty funcs
    end

  fun takePrefix (xs : 'a list, n : int) : 'a list =
    if n <= 0 then []
    else
      case xs of
        [] => []
      | x :: rest => x :: takePrefix (rest, n - 1)

  fun insertByArity (sym : symbol, []) : symbol list = [sym]
    | insertByArity (sym, s :: rest) =
        if #arity sym < #arity s then sym :: s :: rest
        else if #arity sym = #arity s then sym :: rest
        else s :: insertByArity (sym, rest)

  fun indexUnit (u : Link.unitCode, (allRev, byName)) =
    let
      val funcs = Vector.fromList (#funcs (#code u))
      val nfuncs = Vector.length funcs
      val hasMeta =
        nfuncs > 0 andalso isSome (#meta (Vector.sub (funcs, 0)))
      val stackArities = if hasMeta then IntMap.empty else inferStackArities funcs
      fun step ((number, index), (accAll, accMap)) =
        if index < 0 orelse index >= nfuncs then (accAll, accMap)
        else
          let
            val f = Vector.sub (funcs, index)
            val fname = #name f
            val (arity, paramReps, resultRep) =
              case #meta f of
                SOME m =>
                  let
                    val ar = #arity m
                    val preps = takePrefix (#reps m, ar)
                  in
                    (ar, preps, #result m)
                  end
              | NONE =>
                  let
                    val ar = case IntMap.find (stackArities, index) of SOME a => a | NONE => 1
                  in
                    (ar, [], 0)
                  end
            val sym : symbol = {
              name = fname,
              key = {unit = #identity u, number = number},
              arity = arity,
              paramReps = paramReps,
              resultRep = resultRep
            }
            val existing = case StringMap.find (accMap, fname) of SOME xs => xs | NONE => []
            val updated = insertByArity (sym, existing)
          in
            (sym :: accAll, StringMap.insert (accMap, fname, updated))
          end
    in
      List.foldl step (allRev, byName) (#exports u)
    end

  fun fromUnits (fp : int, us : Link.unitCode list) : layer =
    let
      val tgt = targetOfFingerprint fp
      val (allRev, byName) = List.foldl indexUnit ([], StringMap.empty) us
    in
      {target = tgt,
       fingerprint = fp,
       units = us,
       allSymbols = List.rev allRev,
       byName = byName}
    end

  fun merge (a : layer, b : layer) : layer =
    if #fingerprint a <> #fingerprint b then
      raise SupportError "cannot merge support layers with different instruction-set fingerprints"
    else
      fromUnits (#fingerprint a, #units a @ #units b)

  fun readOneFile (path : string) : int * Link.unitCode =
    UnitFile.readFile path
    handle UnitFile.Bad msg => raise SupportError ("bad unit file " ^ path ^ ": " ^ msg)
         | IO.Io {name, ...} => raise SupportError ("cannot read unit file " ^ name)

  fun loadFiles (paths : string list) : layer =
    case paths of
      [] => raise SupportError "support layer has no unit files"
    | _ =>
        let
          val loaded = List.map readOneFile paths
          val (fp0, _) = List.hd loaded
          val () =
            if List.all (fn (fp, _) => fp = fp0) loaded then ()
            else raise SupportError "support layer units disagree on instruction-set fingerprint"
        in
          fromUnits (fp0, List.map #2 loaded)
        end

  fun trimLine (s : string) : string = Ascii.trimWith Char.isSpace s

  fun fileExists (p : string) : bool =
    OS.FileSys.access (p, []) handle OS.SysErr _ => false

  fun resolveUnitPath (dir : string, raw : string) : string =
    if fileExists raw then raw
    else
      let
        val base = OS.Path.joinDirFile {dir = dir, file = OS.Path.file raw}
      in
        if fileExists base then base
        else
          let
            val rel = if OS.Path.isAbsolute raw then raw else OS.Path.concat (dir, raw)
          in
            if fileExists rel then rel else base
          end
      end

  fun loadDir (dir : string) : layer =
    let
      val manifest = OS.Path.joinDirFile {dir = dir, file = "units"}
      val content =
        let
          val ins = TextIO.openIn manifest
          val text = TextIO.inputAll ins
          val () = TextIO.closeIn ins
        in text end
        handle IO.Io {name, ...} => raise SupportError ("cannot read support layer manifest " ^ name)
      val lines =
        List.mapPartial (fn l => let val t = trimLine l in if t = "" then NONE else SOME t end)
                        (String.fields (fn c => c = #"\n") content)
      val paths = List.map (fn l => resolveUnitPath (dir, l)) lines
    in
      loadFiles paths
    end

  fun loadBundle {supportDir, evalDir, stdlibDir} =
    let
      val sup = loadDir supportDir
      val fp = #fingerprint sup
      fun loadOpt NONE = NONE
        | loadOpt (SOME d) =
            let val l = loadDir d in
              if #fingerprint l <> fp then
                raise SupportError ("layer " ^ d ^ " fingerprint disagrees with support layer")
              else SOME l
            end
    in
      {support = sup, eval = loadOpt evalDir, stdlib = loadOpt stdlibDir}
    end

  fun target (l : layer) : string = #target l
  fun fingerprint (l : layer) : int = #fingerprint l
  fun units (l : layer) : Link.unitCode list = #units l
  fun symbols (l : layer) : symbol list = #allSymbols l

  fun findAll (l : layer, name : string) : symbol list =
    case StringMap.find (#byName l, name) of
      SOME xs => xs
    | NONE => []

  fun findWithArity (l : layer, name : string, arity : int) : symbol option =
    List.find (fn (s : symbol) => #arity s = arity) (findAll (l, name))

  fun find (l : layer, name : string) : symbol option =
    case findAll (l, name) of
      [] => NONE
    | xs =>
        (case List.find (fn (s : symbol) => #arity s = 1) xs of
           SOME s => SOME s
         | NONE => SOME (List.hd xs))

  fun formatManifest (l : layer) : string =
    let
      fun repStr r = Low.repName (Low.repOfCode r)
      fun fmtSym ({name, key = {unit, number}, arity, paramReps, resultRep} : symbol) =
        String.concatWith "\t" [
          name,
          unit,
          Int.toString number,
          Int.toString arity,
          String.concatWith "," (List.map repStr paramReps),
          repStr resultRep
        ] ^ "\n"
      val header =
        "# rlisp support.abi target=" ^ #target l
        ^ " fingerprint=" ^ Int.toString (#fingerprint l)
        ^ " units=" ^ Int.toString (List.length (#units l)) ^ "\n"
    in
      header ^ String.concat (List.map fmtSym (#allSymbols l))
    end

  fun writeManifest (l : layer, path : string) : unit =
    let
      val out = BinIO.openOut path
      val text = formatManifest l
    in
      (BinIO.output (out, Byte.stringToBytes text); BinIO.closeOut out)
      handle e => (BinIO.closeOut out handle _ => (); raise e)
    end
    handle IO.Io {name, ...} => raise SupportError ("cannot write support manifest " ^ name)

  fun linkProgram ({supportUnits, evalUnits, stdlibUnits, lispUnits, target = tgt} :
                   {supportUnits : Link.unitCode list,
                    evalUnits : Link.unitCode list,
                    stdlibUnits : Link.unitCode list,
                    lispUnits : Link.unitCode list,
                    target : string}) : Code.program =
    let
      val all = supportUnits @ evalUnits @ stdlibUnits @ lispUnits
    in
      case tgt of
        "registers" => Link.program (Regs.program, RegCodes.linked, all)
      | "stack" => Link.program (Stack.program, Opcodes.linked, all)
      | _ => raise SupportError ("unknown bytecode target \"" ^ tgt ^ "\" (expected \"registers\" or \"stack\")")
    end

  fun linkWithSupport ({supportUnits, evalUnits, stdlibUnits, lispUnits, target = tgt, out} :
                       {supportUnits : Link.unitCode list,
                        evalUnits : Link.unitCode list,
                        stdlibUnits : Link.unitCode list,
                        lispUnits : Link.unitCode list,
                        target : string,
                        out : string}) : unit =
    let
      val fp = fingerprintOfTarget tgt
      val prog = linkProgram {
        supportUnits = supportUnits,
        evalUnits = evalUnits,
        stdlibUnits = stdlibUnits,
        lispUnits = lispUnits,
        target = tgt
      }
    in
      Emit.writeFileAs (fp, out, prog)
    end
end
