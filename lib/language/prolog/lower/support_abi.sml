(* Frozen SML support layer loader, ABI symbol index, and cross-unit linker
   (support_abi_sig.sml).

   Implements: SUPPORT_ABI *)
structure SupportAbi : SUPPORT_ABI =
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

  (* Infer direct CallK/TailCallK arities for local functions in a stack unit
     where `Code.meta` is `NONE`. *)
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

  (* Insert a symbol into a per-name bucket ordered by ascending arity;
     a later unit with the same `(name, arity)` overrides an earlier one. *)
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

  (* A manifest names each unit by its path from the build tree's root
     (`bin/rprolog.support.layer/registers/0000-initial.rbu`): that path from
     the working directory, else the file's name in the layer's directory,
     else the path joined to the layer's directory, as rscheme's twin does.
     `OS.Path.joinDirFile` would raise `InvalidArc` on a path with a `/`. *)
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
        "# rprolog support.abi target=" ^ #target l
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

  fun linkProgram ({supportUnits, prologUnits, target = tgt} :
                   {supportUnits : Link.unitCode list,
                    prologUnits : Link.unitCode list,
                    target : string}) : Code.program =
    let
      val all = supportUnits @ prologUnits
    in
      case tgt of
        "registers" => Link.program (Regs.program, RegCodes.linked, all)
      | "stack" => Link.program (Stack.program, Opcodes.linked, all)
      | _ => raise SupportError ("unknown bytecode target \"" ^ tgt ^ "\" (expected \"registers\" or \"stack\")")
    end

  fun linkWithSupport ({supportUnits, prologUnits, target = tgt, out} :
                       {supportUnits : Link.unitCode list,
                        prologUnits : Link.unitCode list,
                        target : string,
                        out : string}) : unit =
    let
      val fp = fingerprintOfTarget tgt
      val prog = linkProgram {supportUnits = supportUnits, prologUnits = prologUnits, target = tgt}
    in
      Emit.writeFileAs (fp, out, prog)
    end
end
