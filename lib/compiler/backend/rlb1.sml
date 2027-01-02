(* Pre-linked base image (`RLB1`) serialization and incremental `.rbc`
   linking shared by multi-language front ends (`rlisp`, etc.).

   Binary layout helpers (`.rbc` constant bytes, line delta encoding, chunked
   atomic output, and function/metadata encoding) are reused directly from
   `Emit`; representation compatibility helpers (`fits`, `repsIn`, `repName`,
   `endFunction`, `checking`) are reused from `Link`.

   Area: Compiler and languages *)
structure EmitBase =
struct
  structure C = Code

  exception BaseError of string

  type prelinked_base = {
    version : int,
    fingerprint : int,
    target : string,
    digest : string,
    nConsts : int,
    nGlobals : int,
    nFuncs : int,
    codeLen : int,
    files : string list,
    nLines : int,
    lastLineState : int * int * int * int * int,
    inlineNames : string list,
    nInlines : int,
    hasMeta : bool,
    globalReps : int list,
    exports : (string * int) list,
    globals : (string * int) list,
    exportMetas : (int * string * int * int list * int) list,
    constsBytes : string,
    funcTableBytes : string,
    codeBytes : string,
    lineBytes : string,
    framesBytes : string,
    metaBytes : string
  }

  fun baseHeaderMatches
      {path : string, expectedTarget : string, expectedFingerprint : int, expectedDigest : string} : bool =
    let
      val inp = BinIO.openIn path
      val head =
        (Byte.bytesToString (BinIO.inputN (inp, 512)) before BinIO.closeIn inp)
        handle e => (BinIO.closeIn inp handle _ => (); raise e)
      val r = Pickle.reader head
      val bMagic = Pickle.rstring r
      val bVer = Pickle.rint r
      val bFp = Pickle.rint r
      val bTgt = Pickle.rstring r
      val bDig = Pickle.rstring r
    in
      bMagic = "RLB1"
      andalso bVer = Opcodes.rbcVersion
      andalso bFp = expectedFingerprint
      andalso bTgt = expectedTarget
      andalso bDig = expectedDigest
    end
    handle Pickle.Bad _ => false | IO.Io _ => false | Subscript => false | Overflow => false

  fun writePrelinkedBase
      {baseDigest : string, target : string, fingerprint : int, prog : C.program,
       exports : (string * int) list, globals : (string * int) list,
       exportFuncIds : IntSet.set, outPath : string} : unit =
    let
      val allFuncs = #funcs prog
      val nBaseFuncs = Int.max (0, List.length allFuncs - 1)
      val baseFuncs = List.take (allFuncs, nBaseFuncs)
      val baseVec = Vector.fromList baseFuncs
      val {funcTableBytes, codeChunks, endOff = baseCodeLen, lineEntries, hasMeta, metaBytes} =
        Emit.encodeFuncsAndMeta {nlabels = #nlabels prog, funcs = baseFuncs, startOff = 0, onError = BaseError}
      val (baseLineBytes, (lPc, lFi, lLn, lCl, lInl)) = Emit.deltaEncodeLines (lineEntries, (0, 0, 0, 0, 0))
      val baseNLines = List.length lineEntries
      val baseConstsBytes = String.concat (List.map Emit.constBytes (#consts prog))
      val baseNConsts = List.length (#consts prog)
      val baseCodeBytes = String.concat codeChunks
      val (namesRev, _, nameIdx) =
        List.foldl (fn ((name, _, _, _, _), acc as (ns, n, m)) =>
          if StringMap.member (m, name) then acc
          else (name :: ns, n + 1, StringMap.insert (m, name, n)))
          ([], 0, StringMap.empty) (#inlines prog)
      val baseInlineNames = List.rev namesRev
      val baseNInlines = List.length (#inlines prog)
      val baseFramesBytes =
        String.concat (List.map (fn (name, f, l, c, parent) =>
          Emit.uvar (StringMap.lookup (nameIdx, name)) ^ Emit.uvar f ^ Emit.uvar l ^ Emit.uvar c ^ Emit.uvar parent)
          (#inlines prog))
      val exportMetas =
        IntSet.foldr (fn (idx, acc) =>
          if idx >= 0 andalso idx < Vector.length baseVec then
            let val f = Vector.sub (baseVec, idx) in
              case #meta f of
                NONE => acc
              | SOME m => (idx, #name f, #arity m, #reps m, #result m) :: acc
            end
          else acc) [] exportFuncIds
      val w = Pickle.writer ()
    in
      Pickle.string (w, "RLB1");
      Pickle.int (w, Opcodes.rbcVersion);
      Pickle.int (w, fingerprint);
      Pickle.string (w, target);
      Pickle.string (w, baseDigest);
      Pickle.int (w, baseNConsts);
      Pickle.int (w, #nglobals prog);
      Pickle.int (w, nBaseFuncs);
      Pickle.int (w, baseCodeLen);
      Pickle.list Pickle.string (w, #files prog);
      Pickle.int (w, baseNLines);
      Pickle.int (w, lPc);
      Pickle.int (w, lFi);
      Pickle.int (w, lLn);
      Pickle.int (w, lCl);
      Pickle.int (w, lInl);
      Pickle.list Pickle.string (w, baseInlineNames);
      Pickle.int (w, baseNInlines);
      Pickle.bool (w, hasMeta);
      Pickle.list Pickle.int (w, #globalReps prog);
      Pickle.list (fn (w, (k, v)) => (Pickle.string (w, k); Pickle.int (w, v))) (w, exports);
      Pickle.list (fn (w, (k, v)) => (Pickle.string (w, k); Pickle.int (w, v))) (w, globals);
      Pickle.list (fn (w, (idx, nm, ar, rs, res)) =>
        (Pickle.int (w, idx); Pickle.string (w, nm); Pickle.int (w, ar);
         Pickle.list Pickle.int (w, rs); Pickle.int (w, res))) (w, exportMetas);
      Pickle.string (w, baseConstsBytes);
      Pickle.string (w, funcTableBytes);
      Pickle.string (w, baseCodeBytes);
      Pickle.string (w, baseLineBytes);
      Pickle.string (w, baseFramesBytes);
      Pickle.string (w, metaBytes);
      Emit.writeChunks (outPath, [Pickle.contents w])
    end

  fun readPrelinkedBase (path : string) : prelinked_base =
    let
      val inp = BinIO.openIn path
      val raw =
        (Byte.bytesToString (BinIO.inputAll inp) before BinIO.closeIn inp)
        handle e => (BinIO.closeIn inp handle _ => (); raise e)
      val r = Pickle.reader raw
      val bMagic = Pickle.rstring r
      val ver = Pickle.rint r
      val () =
        if bMagic = "RLB1" andalso ver = Opcodes.rbcVersion then ()
        else raise BaseError ("prelinked base header mismatch: " ^ path)
      val fp = Pickle.rint r
      val tgt = Pickle.rstring r
      val dig = Pickle.rstring r
      val nConsts = Pickle.rint r
      val nGlobals = Pickle.rint r
      val nFuncs = Pickle.rint r
      val codeLen = Pickle.rint r
      val files = Pickle.rlist Pickle.rstring r
      val nLines = Pickle.rint r
      val lPc = Pickle.rint r
      val lFi = Pickle.rint r
      val lLn = Pickle.rint r
      val lCl = Pickle.rint r
      val lInl = Pickle.rint r
      val inlineNames = Pickle.rlist Pickle.rstring r
      val nInlines = Pickle.rint r
      val hasMeta = Pickle.rbool r
      val globalReps = Pickle.rlist Pickle.rint r
      val exports = Pickle.rlist (fn r => let val k = Pickle.rstring r in (k, Pickle.rint r) end) r
      val globals = Pickle.rlist (fn r => let val k = Pickle.rstring r in (k, Pickle.rint r) end) r
      val exportMetas =
        Pickle.rlist (fn r =>
          let
            val idx = Pickle.rint r
            val nm = Pickle.rstring r
            val ar = Pickle.rint r
            val rs = Pickle.rlist Pickle.rint r
            val res = Pickle.rint r
          in
            (idx, nm, ar, rs, res)
          end) r
      val constsBytes = Pickle.rstring r
      val funcTableBytes = Pickle.rstring r
      val codeBytes = Pickle.rstring r
      val lineBytes = Pickle.rstring r
      val framesBytes = Pickle.rstring r
      val metaBytes = Pickle.rstring r
    in
      {version = ver,
       fingerprint = fp,
       target = tgt,
       digest = dig,
       nConsts = nConsts,
       nGlobals = nGlobals,
       nFuncs = nFuncs,
       codeLen = codeLen,
       files = files,
       nLines = nLines,
       lastLineState = (lPc, lFi, lLn, lCl, lInl),
       inlineNames = inlineNames,
       nInlines = nInlines,
       hasMeta = hasMeta,
       globalReps = globalReps,
       exports = exports,
       globals = globals,
       exportMetas = exportMetas,
       constsBytes = constsBytes,
       funcTableBytes = funcTableBytes,
       codeBytes = codeBytes,
       lineBytes = lineBytes,
       framesBytes = framesBytes,
       metaBytes = metaBytes}
    end
    handle BaseError msg => raise BaseError msg
         | Pickle.Bad msg => raise BaseError ("corrupt prelinked base " ^ path ^ ": " ^ msg)
         | IO.Io {name, ...} => raise BaseError ("cannot read prelinked base " ^ name)
         | Subscript => raise BaseError ("corrupt prelinked base " ^ path)
         | Overflow => raise BaseError ("corrupt prelinked base " ^ path)

  fun writeWithBase {base : prelinked_base, fingerprint : int, tail : C.program, out : string} : unit =
    let
      val () =
        if #fingerprint base = fingerprint then ()
        else raise BaseError "prelinked base fingerprint mismatch"
      val tailFuncs = #funcs tail
      val {funcTableBytes = tailFuncTableBytes, codeChunks = tailCodeChunks, endOff,
           lineEntries = tailLines, hasMeta = tailHasMeta, metaBytes = tailMetaBytes} =
        Emit.encodeFuncsAndMeta {nlabels = #nlabels tail, funcs = tailFuncs, startOff = #codeLen base, onError = BaseError}
      val (tailLineBytes, _) = Emit.deltaEncodeLines (tailLines, #lastLineState base)
      val tailConstsBytes = String.concat (List.map Emit.constBytes (#consts tail))
      val baseInlineNames = #inlineNames base
      val baseNameIdx0 =
        #2 (List.foldl (fn (nm, (i, m)) => (i + 1, StringMap.insert (m, nm, i)))
                       (0, StringMap.empty) baseInlineNames)
      val (newNamesRev, _, fullNameIdx) =
        List.foldl (fn ((name, _, _, _, _), acc as (ns, n, m)) =>
          if StringMap.member (m, name) then acc
          else (name :: ns, n + 1, StringMap.insert (m, name, n)))
          ([], List.length baseInlineNames, baseNameIdx0) (#inlines tail)
      val newInlineNames = List.rev newNamesRev
      val tailFramesBytes =
        String.concat (List.map (fn (name, f, l, c, parent) =>
          Emit.uvar (StringMap.lookup (fullNameIdx, name)) ^ Emit.uvar f ^ Emit.uvar l ^ Emit.uvar c ^ Emit.uvar parent)
          (#inlines tail))
      (* each function has a meta or none has, a base without a function
         saying nothing of it *)
      val hasMeta = if #nFuncs base = 0 then tailHasMeta else #hasMeta base
      val () = if hasMeta = tailHasMeta then () else raise BaseError "prelinked base of another target"
      val totalConsts = #nConsts base + List.length (#consts tail)
      val totalFuncs = #nFuncs base + List.length tailFuncs
      val baseFiles = #files base
      val newFiles = #files tail
      val totalFiles = List.length baseFiles + List.length newFiles
      val totalLines = #nLines base + List.length tailLines
      val totalLineBytesLen = String.size (#lineBytes base) + String.size tailLineBytes
      val totalNames = List.length baseInlineNames + List.length newInlineNames
      val totalInlines = #nInlines base + List.length (#inlines tail)
      val totalFramesLen = String.size (#framesBytes base) + String.size tailFramesBytes
      val chunks : string list =
        [Emit.magic, Emit.u32 Opcodes.rbcVersion, Emit.u32 fingerprint,
         Emit.u32 totalConsts, #constsBytes base, tailConstsBytes,
         Emit.u32 (#nglobals tail),
         Emit.u32 totalFuncs, #funcTableBytes base, tailFuncTableBytes,
         Emit.u32 endOff,
         #codeBytes base]
        @ tailCodeChunks
        @ [Emit.u32 totalFiles,
           String.concat (List.map Emit.str baseFiles),
           String.concat (List.map Emit.str newFiles),
           Emit.u32 totalLines, Emit.u32 totalLineBytesLen, #lineBytes base, tailLineBytes,
           Emit.u32 totalNames,
           String.concat (List.map Emit.str baseInlineNames),
           String.concat (List.map Emit.str newInlineNames),
           Emit.u32 totalInlines, Emit.u32 totalFramesLen, #framesBytes base, tailFramesBytes,
           if not hasMeta then Emit.u32 0 else Emit.u32 totalFuncs,
           #metaBytes base, tailMetaBytes]
    in
      Emit.writeChunks (out, chunks)
    end
end

structure LinkBase =
struct
  structure C = Code
  structure L = Link
  structure E = EmitBase

  fun targetSpec (tgt : string) : (Low.program -> C.program) * (int * int) list vector * int =
    case tgt of
      "registers" => (Regs.program, RegCodes.linked, RegCodes.fingerprint)
    | "stack" => (Stack.program, Opcodes.linked, Opcodes.fingerprint)
    | _ => raise E.BaseError ("unknown bytecode target \"" ^ tgt ^ "\" (expected \"registers\" or \"stack\")")

  fun keyStr ({unit, number} : L.key) : string =
    unit ^ "\000" ^ Int.toString number

  fun writePrelinkedBase
      {baseDigest : string, target : string, units : L.unitCode list, outPath : string} : unit =
    let
      val (targetFn, linkedVec, fp) = targetSpec target
      val prog = L.program (targetFn, linkedVec, units)
      val allLast = !L.lastExports
      val () = L.lastExports := []
      val exportsRev : (string * int) list ref = ref []
      val globalsRev : (string * int) list ref = ref []
      val exportFuncSet = ref IntSet.empty
      val () =
        List.app (fn (unitId, entries) =>
          List.app (fn (k, num, idx) =>
            if k = 0 andalso num >= 0 then
              (exportsRev := (unitId ^ "\000" ^ Int.toString num, idx) :: !exportsRev;
               exportFuncSet := IntSet.add (!exportFuncSet, idx))
            else if k = 1 then
              globalsRev := (unitId ^ "\000" ^ Int.toString num, idx) :: !globalsRev
            else ()) entries) allLast
    in
      E.writePrelinkedBase {
        baseDigest = baseDigest,
        target = target,
        fingerprint = fp,
        prog = prog,
        exports = List.rev (!exportsRev),
        globals = List.rev (!globalsRev),
        exportFuncIds = !exportFuncSet,
        outPath = outPath
      }
    end

  fun linkWithBase
      {basePath : string, tailUnits : L.unitCode list, target : string, out : string} : unit =
    let
      val (targetFn, linkedVec, fp) = targetSpec target
      val base = E.readPrelinkedBase basePath
      val () =
        if #fingerprint base = fp andalso #target base = target then ()
        else raise E.BaseError ("prelinked base header mismatch: " ^ basePath)
      val units =
        tailUnits @ [{code = L.endFunction targetFn, identity = "", provenance = NONE, globals = [], imports = [], exports = []}]
      val exportedMap : int StringMap.map ref =
        ref (List.foldl (fn ((k, v), m) => StringMap.insert (m, k, v)) StringMap.empty (#exports base))
      val globalMapRef : int StringMap.map ref =
        ref (List.foldl (fn ((k, v), m) => StringMap.insert (m, k, v)) StringMap.empty (#globals base))
      val fbases =
        Vector.fromList (List.rev (#2 (List.foldl (fn (u : L.unitCode, (b, acc)) =>
          (b + List.length (#funcs (#code u)), b :: acc)) (#nFuncs base, []) units)))
      val () =
        ignore (List.foldl (fn (u : L.unitCode, i) =>
          let val fb = Vector.sub (fbases, i) in
            List.app (fn (n, f) =>
              exportedMap := StringMap.insert (!exportedMap, keyStr {unit = #identity u, number = n}, fb + f))
              (#exports u);
            i + 1
          end) 0 units)
      val baseFiles = #files base
      val newFilesRev : string list ref = ref []
      val nfiles = ref (List.length baseFiles)
      val fileIndex : int StringMap.map ref =
        ref (#2 (List.foldl (fn (nm, (i, m)) => (i + 1, StringMap.insert (m, nm, i))) (0, StringMap.empty) baseFiles))
      fun fileIdx name =
        case StringMap.find (!fileIndex, name) of
          SOME i => i
        | NONE =>
            let val i = !nfiles in
              newFilesRev := name :: !newFilesRev;
              nfiles := i + 1;
              fileIndex := StringMap.insert (!fileIndex, name, i);
              i
            end
      val tailInlinesRev : (string * int * int * int * int) list ref = ref []
      val ninlines = ref (#nInlines base)
      val tailConstsRev : Literal.const list ref = ref []
      val nconsts = ref (#nConsts base)
      val nglobals = ref (#nGlobals base)
      val tailGlobalRepsRev : (int * int) list ref = ref []
      val callsRev : (string * L.key * int * int * int list * int) list ref = ref []
      val readsRev : (string * L.key * int * int) list ref = ref []
      val nlabels = ref 0

      fun linkTailUnit (i : int, u : L.unitCode) : C.func list =
        let
          val code = #code u
          val fbase = Vector.sub (fbases, i)
          val nown = List.length (#funcs code)
          val cbase = !nconsts
          val lbase = !nlabels
          val ibase = !ninlines
          val stamps = Array.tabulate (#nglobals code, fn _ => "")
          val () = List.app (fn (k, ix) => Array.update (stamps, ix, keyStr k)) (#globals u)
          val own =
            List.foldl (fn (({unit, ...} : L.key, ix), m) =>
              if unit = #identity u then StringMap.insert (m, Array.sub (stamps, ix), ()) else m)
              StringMap.empty (#globals u)
          val () =
            Array.app (fn st =>
              if StringMap.member (own, st) andalso not (StringMap.member (!globalMapRef, st)) then
                (globalMapRef := StringMap.insert (!globalMapRef, st, !nglobals);
                 nglobals := !nglobals + 1)
              else ()) stamps
          val gMap =
            Array.tabulate (Array.length stamps, fn ix =>
              let val st = Array.sub (stamps, ix) in
                case StringMap.find (!globalMapRef, st) of
                  SOME g => g
                | NONE => raise E.BaseError ("linkWithBase: global not defined before: " ^ st)
              end)
          val () =
            case #globalReps code of
              [] => ()
            | rs =>
                let val rv = Vector.fromList rs in
                  List.app (fn (k : L.key, ix) =>
                    if #unit k = #identity u andalso ix >= 0 andalso ix < Vector.length rv then
                      tailGlobalRepsRev := (Array.sub (gMap, ix), Vector.sub (rv, ix)) :: !tailGlobalRepsRev
                    else ()) (#globals u)
                end
          val impMap = List.foldl (fn ((ix, k), m) => IntMap.insert (m, ix, k)) IntMap.empty (#imports u)
          fun func f =
            if f < nown then fbase + f
            else
              case IntMap.find (impMap, f) of
                SOME (k as {unit, number}) =>
                  if unit = "" andalso number = ~1 then Vector.sub (fbases, i + 1)
                  else
                    (case StringMap.find (!exportedMap, keyStr k) of
                       SOME g => g
                     | NONE => raise E.BaseError ("linkWithBase: missing exported function " ^ unit ^ "#" ^ Int.toString number))
              | NONE => raise E.BaseError ("linkWithBase: missing function import " ^ Int.toString f)
          fun global g = Array.sub (gMap, g)
          val () =
            if not (L.checking ()) then ()
            else
              let val {calls = cs, reads = rs} = #expects code in
                List.app (fn (fid, n, masks, rm) =>
                  if fid < nown then ()
                  else
                    case IntMap.find (impMap, fid) of
                      SOME k => callsRev := (#identity u, k, func fid, n, masks, rm) :: !callsRev
                    | NONE => ()) cs;
                case rs of
                  [] => ()
                | _ =>
                    let val rv = Vector.fromList rs in
                      List.app (fn (k : L.key, ix) =>
                        if #unit k = #identity u orelse ix < 0 orelse ix >= Vector.length rv then ()
                        else
                          let val m = Vector.sub (rv, ix) in
                            if m = 0 then () else readsRev := (#identity u, k, global ix, m) :: !readsRev
                          end) (#globals u)
                    end
              end
          fun renumber (kind, v) =
            case kind of
              0 => func v
            | 1 => global v
            | _ => cbase + v
          fun operands (opc, args : 'a list, get : 'a -> int option, put : 'a * int -> 'a) : 'a list =
            let
              val ks = Vector.sub (linkedVec, opc)
              fun go (_, []) = []
                | go (n, a :: rest) =
                    (case (List.find (fn (p, _) => p = n) ks, get a) of
                       (SOME (_, k), SOME v) => put (a, renumber (k, v))
                     | _ => a) :: go (n + 1, rest)
            in
              go (0, args)
            end
          val files = Vector.fromList (#files code)
          val fMap = Vector.map fileIdx files
          fun file f = if f >= 0 andalso f < Vector.length fMap then Vector.sub (fMap, f) else f
          fun inline j = if j = 0 then 0 else ibase + j
          fun item it =
            case it of
              C.Op (opc, args) => C.Op (opc, operands (opc, args, SOME, fn (_, v) => v))
            | C.Ops (opc, args) =>
                C.Ops (opc, List.map (fn C.I v => C.I v | C.L l => C.L (lbase + l))
                                     (operands (opc, args, fn C.I v => SOME v | C.L _ => NONE, fn (_, v) => C.I v)))
            | C.OpLab (opc, l) => C.OpLab (opc, lbase + l)
            | C.OpLabImm (opc, l, x) => C.OpLabImm (opc, lbase + l, x)
            | C.Lab l => C.Lab (lbase + l)
            | C.Pos (f, line, col, j) => C.Pos (file f, line, col, inline j)
            | C.Note _ => it
          fun metaOpt NONE = NONE
            | metaOpt (SOME {arity, reps, blocks, loops, result, captures} : C.meta option) =
                SOME {arity = arity, reps = reps,
                      blocks = List.map (fn (l, ps) => (lbase + l, ps)) blocks,
                      loops = List.map (fn l => lbase + l) loops,
                      result = result, captures = captures}
          val () =
            List.app (fn (name, f, line, col, parent) =>
              (tailInlinesRev := (name, if line = 0 then f else file f, line, col, inline parent) :: !tailInlinesRev;
               ninlines := !ninlines + 1)) (#inlines code)
          val () =
            List.app (fn c => (tailConstsRev := c :: !tailConstsRev; nconsts := !nconsts + 1)) (#consts code)
          val () = nlabels := lbase + #nlabels code
        in
          List.map (fn ({id, nlocals, code, name, meta} : C.func) =>
            {id = fbase + id, nlocals = nlocals, code = List.map item code, name = name, meta = metaOpt meta}) (#funcs code)
        end

      val tailFuncs =
        List.concat (List.rev (#2 (List.foldl (fn (u, (i, acc)) =>
          (i + 1, linkTailUnit (i, u) :: acc)) (0, []) units)))

      val () =
        if List.null (!callsRev) andalso List.null (!readsRev) then ()
        else Pass.checkAt ("link", 0) (fn () =>
          let
            val baseMetaMap =
              List.foldl (fn ((idx, nm, ar, rs, res), m) =>
                IntMap.insert (m, idx, (nm, ar, rs, res))) IntMap.empty (#exportMetas base)
            val tailMetaMap =
              List.foldl (fn (f : C.func, m) =>
                case #meta f of
                  NONE => m
                | SOME mt => IntMap.insert (m, #id f, (#name f, #arity mt, #reps mt, #result mt))) IntMap.empty tailFuncs
            val baseGlobalReps = #globalReps base
            val grepsArr = Array.array (!nglobals, 0)
            val _ = List.foldl (fn (r, i) => (Array.update (grepsArr, i, r); i + 1)) 0 baseGlobalReps
            val () = List.app (fn (g, r) => Array.update (grepsArr, g, r)) (!tailGlobalRepsRev)
            val wrong : string list ref = ref []
            fun no msg = wrong := msg :: !wrong
            fun named what ({unit, number} : L.key) =
              if unit = "" then "the next unit's top level" else unit ^ "'s " ^ what ^ " " ^ Int.toString number
            fun findMeta g =
              case IntMap.find (baseMetaMap, g) of
                SOME x => SOME x
              | NONE => IntMap.find (tailMetaMap, g)
            fun call (importer, k, g, n, masks, rm) =
              case findMeta g of
                SOME (name, arity, reps, result) =>
                  let
                    val what = importer ^ " calls " ^ name ^ " (" ^ named "function" k ^ ")"
                    val rv = Vector.fromList reps
                  in
                    if n <> arity then no (what ^ " with wrong arity")
                    else
                      (ignore (List.foldl (fn (mask, j) =>
                                            let val q = if j < Vector.length rv then Vector.sub (rv, j) else 0 in
                                              List.app (fn r => if L.fits (r, q) then ()
                                                                else no (what ^ " arg " ^ Int.toString j ^ " rep mismatch"))
                                                       (L.repsIn mask);
                                              j + 1
                                            end) 0 masks);
                       List.app (fn e => if L.fits (result, e) then ()
                                         else no (what ^ " result rep mismatch")) (L.repsIn rm))
                  end
              | NONE => ()
            fun read (importer, k, g, mask) =
              let val q = if g >= 0 andalso g < Array.length grepsArr then Array.sub (grepsArr, g) else 0 in
                List.app (fn r => if L.fits (q, r) then ()
                                  else no (importer ^ " reads " ^ named "global" k ^ " as " ^ L.repName r))
                         (L.repsIn mask)
              end
          in
            List.app call (List.rev (!callsRev));
            if List.null baseGlobalReps andalso List.null (!tailGlobalRepsRev) then ()
            else List.app read (List.rev (!readsRev));
            case List.rev (!wrong) of
              [] => ()
            | ws => raise L.Mismatch (String.concatWith "; " (List.take (ws, Int.min (3, List.length ws))))
          end) ()

      val tailProg : C.program = {
        consts = List.rev (!tailConstsRev),
        nglobals = !nglobals,
        funcs = tailFuncs,
        files = List.rev (!newFilesRev),
        inlines = List.rev (!tailInlinesRev),
        nlabels = !nlabels,
        globalReps = [],
        expects = C.expectsNothing
      }
    in
      E.writeWithBase {base = base, fingerprint = fp, tail = tailProg, out = out}
    end
end
