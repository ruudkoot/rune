(* Shared frozen SML support layer loader, ABI symbol index, and cross-unit
   linker reused across multi-language front ends targeting Mid.

   Area: Compiler and languages *)
signature MID_SUPPORT =
sig
  (* Raised when a support layer directory, manifest, unit file, or target
     specification is invalid or inconsistent. *)
  exception SupportError of string

  (* An exported SML function entry in a precompiled support layer. *)
  type symbol = {
    name : string,
    key : Link.key,
    arity : int,
    paramReps : int list,
    resultRep : int
  }

  (* Loaded frozen SML support layer with ordered units and symbol index. *)
  type layer

  (* `targetOfFingerprint fp` returns `"registers"` or `"stack"` for `fp`. *)
  val targetOfFingerprint : int -> string

  (* `fingerprintOfTarget tgt` returns the bytecode fingerprint for `tgt`. *)
  val fingerprintOfTarget : string -> int

  (* `empty tgt` creates an empty support layer for bytecode target `tgt`. *)
  val empty : string -> layer

  (* `fromUnits (fp, us)` indexes preloaded `Link.unitCode` units `us` with
     instruction-set fingerprint `fp`. *)
  val fromUnits : int * Link.unitCode list -> layer

  (* `merge (a, b)` combines two layers sharing the same fingerprint. *)
  val merge : layer * layer -> layer

  (* `loadFiles paths` reads `.rbu` unit files at `paths` and indexes them. *)
  val loadFiles : string list -> layer

  (* `loadDir dir` reads the `units` manifest inside `dir`, loads every listed
     `.rbu` file in order, and indexes their exported functions. *)
  val loadDir : string -> layer

  (* `loadBundle spec` loads required `supportDir` and optional `evalDir` /
     `stdlibDir`, verifying fingerprint parity. *)
  val loadBundle : {
    supportDir : string,
    evalDir : string option,
    stdlibDir : string option
  } -> {
    support : layer,
    eval : layer option,
    stdlib : layer option
  }

  (* `target l` returns `"registers"` or `"stack"`. *)
  val target : layer -> string

  (* `fingerprint l` returns the instruction-set fingerprint of `l`. *)
  val fingerprint : layer -> int

  (* `units l` returns the loaded `Link.unitCode` list in link order. *)
  val units : layer -> Link.unitCode list

  (* `symbols l` returns all exported symbols in deterministic unit and
     export order. *)
  val symbols : layer -> symbol list

  (* `find (l, name)` looks up exported ABI symbol `name` (preferring arity 1). *)
  val find : layer * string -> symbol option

  (* `findWithArity (l, name, arity)` looks up exported symbol `name` taking
     `arity` direct parameters. *)
  val findWithArity : layer * string * int -> symbol option

  (* `findAll (l, name)` returns every exported symbol named `name`, ordered by
     ascending arity. *)
  val findAll : layer * string -> symbol list

  (* `formatManifestFor tool l` formats the deterministic plain-text ABI
     manifest headered with `tool`. *)
  val formatManifestFor : string -> layer -> string

  (* `formatManifest l` formats the deterministic ABI manifest. *)
  val formatManifest : layer -> string

  (* `writeManifestFor tool (l, path)` atomically writes `formatManifestFor tool l`
     to `path`. *)
  val writeManifestFor : string -> layer * string -> unit

  (* `writeManifest (l, path)` writes `formatManifest l` to `path`. *)
  val writeManifest : layer * string -> unit

  (* `parted us` is the units of `us` but for the one that ends a program, and
     that one: of a support layer it is `lib/basis/epilogue.sml`, which does what
     is to be done at a program's end.

     A base image that other units are to be linked behind is made of the first,
     and the second comes after those (`ending`). *)
  val parted : Link.unitCode list -> Link.unitCode list * Link.unitCode list

  (* `ending dir` is the unit that ends a program, of the support layer in the
     directory `dir`: the last of what is linked behind a base image. *)
  val ending : string -> Link.unitCode

  (* `linkProgram {units, target}` links `units` for `target` via `Link.program`,
     in their order but for the one that ends a program, which comes last. *)
  val linkProgram : {units : Link.unitCode list, target : string} -> Code.program

  (* `linkWithSupport {units, target, out}` links `units` for `target` and
     writes the linked `.rbc` file to `out`; with `--native`, native code is
     made of the units compiled in this process (`MidNative.linked`). *)
  val linkWithSupport : {units : Link.unitCode list, target : string, out : string} -> unit
end

(* Implements: MID_SUPPORT *)
structure MidSupport :> MID_SUPPORT =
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

  (* A layer's file, as its manifest names it: from the layer's directory,
     or in it whatever directory the name says, as --emit-units writes one,
     from where the compile ran; and only where the layer has none of that
     name, as it is written, from here *)
  fun resolveUnitPath (dir : string, raw : string) : string =
    let
      val base = OS.Path.joinDirFile {dir = dir, file = OS.Path.file raw}
      val rel = if OS.Path.isAbsolute raw then raw else OS.Path.concat (dir, raw)
    in
      getOpt (List.find fileExists [rel, base, raw], base)
    end

  fun readManifestText (manifest : string) : string =
    let val ins = TextIO.openIn manifest in
      (TextIO.inputAll ins before TextIO.closeIn ins)
      handle e => (TextIO.closeIn ins handle _ => (); raise e)
    end
    handle IO.Io {name, ...} => raise SupportError ("cannot read support layer manifest " ^ name)

  (* the unit files that the manifest of a layer names, in order *)
  fun unitPaths (dir : string) : string list =
    let
      val manifest = OS.Path.joinDirFile {dir = dir, file = "units"}
      val content = readManifestText manifest
      val lines =
        List.mapPartial (fn l => let val t = trimLine l in if t = "" then NONE else SOME t end)
                        (String.fields (fn c => c = #"\n") content)
    in List.map (fn l => resolveUnitPath (dir, l)) lines end

  fun loadDir (dir : string) : layer = loadFiles (unitPaths dir)

  (* the library's file that ends a program, as its unit is named *)
  val endingFile = "basis:epilogue.sml"
  fun parted (us : Link.unitCode list) : Link.unitCode list * Link.unitCode list =
    List.partition (fn u => not (String.isPrefix (endingFile ^ "@") (#identity u))) us

  (* the layer was compiled as a program, whose last unit it is *)
  fun ending (dir : string) : Link.unitCode =
    case parted (List.map (#2 o readOneFile) (case unitPaths dir of [] => [] | paths => [List.last paths])) of
      ([], [u]) => u
    | _ => raise SupportError ("support layer " ^ dir ^ " does not end with " ^ endingFile)

  fun loadBundle {supportDir : string, evalDir : string option, stdlibDir : string option} =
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

  fun formatManifestFor (tool : string) (l : layer) : string =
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
        "# " ^ tool ^ " support.abi target=" ^ #target l
        ^ " fingerprint=" ^ Int.toString (#fingerprint l)
        ^ " units=" ^ Int.toString (List.length (#units l)) ^ "\n"
    in
      header ^ String.concat (List.map fmtSym (#allSymbols l))
    end

  fun formatManifest (l : layer) : string = formatManifestFor "mid" l

  fun writeManifestFor (tool : string) (l : layer, path : string) : unit =
    let
      val out = BinIO.openOut path
      val text = formatManifestFor tool l
    in
      (BinIO.output (out, Byte.stringToBytes text); BinIO.closeOut out)
      handle e => (BinIO.closeOut out handle _ => (); raise e)
    end
    handle IO.Io {name, ...} => raise SupportError ("cannot write support manifest " ^ name)

  fun writeManifest (l : layer, path : string) : unit =
    writeManifestFor "mid" (l, path)

  fun linkProgram ({units, target = tgt} : {units : Link.unitCode list, target : string}) : Code.program =
    let val units = op@ (parted units)
    in
      case tgt of
        "registers" => Link.program (Regs.program, RegCodes.linked, units)
      | "stack" => Link.program (Stack.program, Opcodes.linked, units)
      | _ => raise SupportError ("unknown bytecode target \"" ^ tgt ^ "\" (expected \"registers\" or \"stack\")")
    end

  fun linkWithSupport ({units, target = tgt, out} : {units : Link.unitCode list, target : string, out : string}) : unit =
    let
      val fp = fingerprintOfTarget tgt
      val prog = linkProgram {units = units, target = tgt}
    in
      Emit.writeFileAs (fp, out, prog);
      MidNative.linked prog
    end
end
