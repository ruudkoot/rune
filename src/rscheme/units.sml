(* Front-end pipeline, separate compilation (`ScmIface` / `ScmStore`), boot
   environment, ScmInterp execution, and Mid/bytecode compilation for rscheme
   (docs/plans/language/scheme.md, M9, M10, M24).

   Reads Scheme source files and `-e` expressions under the active
   `ScmDialect.config`, resolves `ScmLibrary` dependency graphs with per-unit
   caching in `ScmStore` (`bin/rscheme.layer` snapshots, `--layer`, `--store`,
   `--whole`, `--verify-store`, `--show-units`), expands via `ScmExpand` with
   standard-appropriate boot bindings backed by `ScmCore`/`ScmPrims`, lowers
   through `ScmLetrec` and `ScmAssignConv` with `ScmExpandLint`/`ScmCoreLint`
   validation, runs programs on `ScmInterp` with synchronized I/O primitives,
   and compiles to `.rbc` bytecode via `ScmOpt` -> `ScmToMid` -> `MidPipeline`
   -> `ScmSupportAbi.linkWithSupport` with link-level memoization. *)
structure ScmUnits =
struct
  structure O = ScmOptions
  structure If = ScmIface
  structure St = ScmStore
  structure S = ScmSource
  structure D = ScmDialect
  structure Da = ScmDatum
  structure L = ScmLexer
  structure R = ScmReader
  structure P = ScmPrint
  structure Sc = ScmScopes
  structure Stx = ScmSyntaxObj
  structure Ex = ScmExpand
  structure EL = ScmExpandLint
  structure Lib = ScmLibrary
  structure R6 = ScmR6rsLib
  structure C = ScmCore
  structure CL = ScmCoreLint
  structure CT = ScmCoreText
  structure I = ScmInterp

  exception Error of string

  (* ---- Small deterministic utilities ---- *)

  fun eprint (s : string) : unit = TextIO.output (TextIO.stdErr, s)

  fun readFile (path : string) : string = FileIo.readText path

  fun tryReadFile (path : string) : string option =
    SOME (FileIo.readText path) handle IO.Io _ => NONE

  fun bytesOf (path : string) : string =
    Byte.bytesToString (FileIo.readBytes path)

  fun writeBytes (path : string, data : string) : unit =
    FileIo.writeBytes (path, Byte.stringToBytes data)

  fun fileExists (path : string) : bool =
    (OS.FileSys.access (path, [OS.FileSys.A_READ])) handle OS.SysErr _ => false

  fun dirExists (path : string) : bool =
    (OS.FileSys.isDir path) handle OS.SysErr _ => false

  fun fileReadable (path : string) : bool =
    (not (OS.FileSys.isDir path) andalso OS.FileSys.access (path, [OS.FileSys.A_READ]))
    handle OS.SysErr _ => false

  fun pathJoin (a : string, b : string) : string =
    if a = "" then b else OS.Path.concat (a, b)

  val sortBy = ListSort.sort

  fun findShareDir (opts : O.options, progName : string) : string =
    case #shareDir opts of
      SOME d => d
    | NONE =>
        let
          val baseDir = OS.Path.dir progName
          val candidates = [
            "share/rscheme",
            pathJoin (baseDir, "../share/rscheme"),
            pathJoin (baseDir, "share/rscheme")
          ]
        in
          case List.find dirExists candidates of
            SOME d => d
          | NONE => "share/rscheme"
        end

  fun findSupportDir (opts : O.options, progName : string) : string =
    case #supportDir opts of
      SOME d => d
    | NONE =>
        let
          val baseDir = OS.Path.dir progName
          val candidates = [
            "bin/rscheme.support.layer",
            pathJoin (baseDir, "rscheme.support.layer"),
            pathJoin (baseDir, "../lib/rscheme/support.layer")
          ]
        in
          case List.find (fn d => fileExists (pathJoin (d, "registers/units"))
                                  orelse fileExists (pathJoin (d, "stack/units"))) candidates of
            SOME d => d
          | NONE => "bin/rscheme.support.layer"
        end

  fun findEvalSupportDir (opts : O.options, progName : string) : string option =
    case #evalSupportDir opts of
      SOME d => SOME d
    | NONE =>
        let
          val baseDir = OS.Path.dir progName
          val candidates = [
            "bin/rscheme.eval.layer",
            pathJoin (baseDir, "rscheme.eval.layer"),
            pathJoin (baseDir, "../lib/rscheme/eval.layer")
          ]
        in
          List.find (fn d => fileExists (pathJoin (d, "registers/units"))
                             orelse fileExists (pathJoin (d, "stack/units"))) candidates
        end

  fun findStdlibDir (opts : O.options, progName : string) : string option =
    if #noStdlib opts then NONE
    else
      case #stdlibDir opts of
        SOME d => SOME d
      | NONE =>
          let
            val baseDir = OS.Path.dir progName
            val candidates = [
              "bin/rscheme.stdlib.layer",
              pathJoin (baseDir, "rscheme.stdlib.layer"),
              pathJoin (baseDir, "../lib/rscheme/stdlib.layer")
            ]
          in
            List.find (fn d => fileExists (pathJoin (d, "registers/base_support.rbl"))
                               orelse fileExists (pathJoin (d, "stack/base_support.rbl"))
                               orelse dirExists (pathJoin (d, "ifaces"))) candidates
          end

  fun ensureDir (dir : string) : unit =
    if dir = "" orelse dir = "." orelse dirExists dir then ()
    else
      let val parent = OS.Path.dir dir in
        if parent <> "" andalso parent <> dir then ensureDir parent else ();
        OS.FileSys.mkDir dir handle OS.SysErr _ =>
          if dirExists dir then () else raise Error ("cannot create directory: " ^ dir)
      end

  (* ---- Input sources & standard manifest autoloading ---- *)

  type source_chunk = {file : string, text : string}

  fun canonPath (path : string) : string =
    OS.FileSys.fullPath path handle OS.SysErr _ => path

  fun readInputs (opts : O.options) : source_chunk list =
    let
      val fileChunks = List.map (fn f => {file = f, text = readFile f}) (#files opts)
      val evalChunks = List.map (fn e => {file = "<eval>", text = e}) (#evalExprs opts)
    in
      fileChunks @ evalChunks
    end

  fun parseManifestLines (text : string) : string list =
    let
      val lines = String.tokens (fn c => c = #"\n" orelse c = #"\r") text
      fun keep line =
        let val t = Ascii.trimWith Char.isSpace line in
          if t = "" orelse String.isPrefix "#" t then NONE
          else SOME t
        end
    in
      List.mapPartial keep lines
    end

  fun readManifestChunksFor
      (cfg : D.config, shareRoot : string, excludeFiles : string list)
      : source_chunk list =
    let
      val relOpt =
        case #std cfg of
          D.Ieee1178 => SOME "ieee/manifest"
        | D.R4rs => SOME "r4rs/manifest"
        | D.R5rs => SOME "r5rs/manifest"
        | _ => NONE
    in
      case relOpt of
        NONE => []
      | SOME manifestRel =>
          let
            val manifestPath = pathJoin (shareRoot, manifestRel)
          in
            if not (fileExists manifestPath) then []
            else
              let
                val baseEntries = parseManifestLines (readFile manifestPath)
                val entries =
                  if #std cfg = D.R4rs andalso #r4rsMacros (#exts cfg) then
                    baseEntries @ ["r4rs/macros.scm"]
                  else
                    baseEntries
                val excludeSet =
                  List.foldl (fn (p, s) => StringSet.add (s, canonPath p))
                             StringSet.empty excludeFiles
                val seenRef = ref excludeSet
                fun loadOne rel =
                  let
                    val p = pathJoin (shareRoot, rel)
                    val cp = canonPath p
                  in
                    if StringSet.member (!seenRef, cp) then NONE
                    else if not (fileExists p) then NONE
                    else (seenRef := StringSet.add (!seenRef, cp); SOME {file = p, text = readFile p})
                  end
              in
                List.mapPartial loadOne entries
              end
          end
    end

  fun readManifestChunks (opts : O.options, progName : string) : source_chunk list =
    readManifestChunksFor (O.dialectConfig opts, findShareDir (opts, progName), #files opts)

  fun readProgramChunks (opts : O.options, progName : string) : source_chunk list =
    readManifestChunks (opts, progName) @ readInputs opts

  (* ---- Formatting ScmInterp values via ScmPrint ---- *)

  fun formatInterpValue (std : D.std, mode : P.mode, v0 : I.value) : string =
    let
      exception EScanMark of int * I.value
      val restores : (unit -> unit) list ref = ref []
      fun restoreAll () = List.app (fn f => f ()) (!restores)
      val nextId = ref 0
      val refCounts : int IntMap.map ref = ref IntMap.empty

      fun pairCar ca =
        case !ca of
          I.VOpaque (EScanMark (_, orig)) => orig
        | v => v

      fun pairId ca =
        case !ca of
          I.VOpaque (EScanMark (id, _)) => id
        | _ => ~1

      fun vecElem (arr, i) =
        if i = 0 then
          case Array.sub (arr, 0) of
            I.VOpaque (EScanMark (_, orig)) => orig
          | v => v
        else Array.sub (arr, i)

      fun vecIdOpt arr =
        if Array.length arr = 0 then NONE
        else
          case Array.sub (arr, 0) of
            I.VOpaque (EScanMark (id, _)) => SOME id
          | _ => NONE

      fun scan v =
        case v of
          I.VPair (ca, cd, _) =>
            (case !ca of
               I.VOpaque (EScanMark (id, _)) =>
                 refCounts := IntMap.insert (!refCounts, id,
                   Option.getOpt (IntMap.find (!refCounts, id), 1) + 1)
             | origCar =>
                 let val id = !nextId in
                   nextId := id + 1;
                   refCounts := IntMap.insert (!refCounts, id, 1);
                   ca := I.VOpaque (EScanMark (id, origCar));
                   restores := (fn () => ca := origCar) :: !restores;
                   scan origCar;
                   scan (!cd)
                 end)
        | I.VVec (arr, _) =>
            let val n = Array.length arr in
              if n = 0 then ()
              else
                case Array.sub (arr, 0) of
                  I.VOpaque (EScanMark (id, _)) =>
                    refCounts := IntMap.insert (!refCounts, id,
                      Option.getOpt (IntMap.find (!refCounts, id), 1) + 1)
                | orig0 =>
                    let
                      val id = !nextId
                      fun scanRest i =
                        if i >= n then ()
                        else (scan (Array.sub (arr, i)); scanRest (i + 1))
                    in
                      nextId := id + 1;
                      refCounts := IntMap.insert (!refCounts, id, 1);
                      Array.update (arr, 0, I.VOpaque (EScanMark (id, orig0)));
                      restores := (fn () => Array.update (arr, 0, orig0)) :: !restores;
                      scan orig0;
                      scanRest 1
                    end
            end
        | _ => ()

      val emitted : int IntMap.map ref = ref IntMap.empty
      val nextLbl = ref 0

      fun rvToLit (I.RInt z) = Da.LitExact (Da.ExInt z)
        | rvToLit (I.RRat q) =
            if Rational.isInt q then Da.LitExact (Da.ExInt (Rational.num q))
            else Da.LitExact (Da.ExRat (Rational.num q, Rational.den q))
        | rvToLit (I.RFlo f) = Da.LitInexact f

      fun fmtSimpleDatum d = P.formatDatumFor std mode d

      fun fmt v =
        case v of
          I.VNull => "()"
        | I.VBool b => if b then "#t" else "#f"
        | I.VVoid => "#<void>"
        | I.VEof => "#<eof>"
        | I.VChar c => fmtSimpleDatum (Da.DChar c)
        | I.VSym s => fmtSimpleDatum (Da.DSym s)
        | I.VStr (arr, _) =>
            fmtSimpleDatum (Da.DStr (Utf8.implode (Array.foldr op:: [] arr)))
        | I.VInt z => fmtSimpleDatum (Da.DNum (Da.LitReal (Da.LitExact (Da.ExInt z))))
        | I.VRat q =>
            let val lit =
              if Rational.isInt q then Da.LitExact (Da.ExInt (Rational.num q))
              else Da.LitExact (Da.ExRat (Rational.num q, Rational.den q))
            in
              fmtSimpleDatum (Da.DNum (Da.LitReal lit))
            end
        | I.VFlo f => fmtSimpleDatum (Da.DNum (Da.LitReal (Da.LitInexact f)))
        | I.VComp (re, im) => fmtSimpleDatum (Da.DNum (Da.LitComp (rvToLit re, rvToLit im)))
        | I.VBytes (arr, _) =>
            let val bv = Word8Vector.tabulate (Word8Array.length arr, fn i => Word8Array.sub (arr, i)) in
              fmtSimpleDatum (Da.DBytevec bv)
            end
        | I.VPair (ca, cd, _) =>
            let
              val id = pairId ca
              val cnt = Option.getOpt (IntMap.find (!refCounts, id), 1)
              fun emitPair () =
                let
                  fun tailStr cur =
                    case cur of
                      I.VNull => ")"
                    | I.VPair (ca2, cd2, _) =>
                        let
                          val id2 = pairId ca2
                          val cnt2 = Option.getOpt (IntMap.find (!refCounts, id2), 1)
                        in
                          if cnt2 > 1 andalso Option.isSome (IntMap.find (!emitted, id2)) then
                            " . " ^ fmt cur ^ ")"
                          else if cnt2 > 1 andalso mode = P.WriteShared then
                            " . " ^ fmt cur ^ ")"
                          else
                            " " ^ fmt (pairCar ca2) ^ tailStr (!cd2)
                        end
                    | other => " . " ^ fmt other ^ ")"
                in
                  "(" ^ fmt (pairCar ca) ^ tailStr (!cd)
                end
            in
              if cnt > 1 then
                case IntMap.find (!emitted, id) of
                  SOME lbl => "#" ^ Int.toString lbl ^ "#"
                | NONE =>
                    let val lbl = !nextLbl in
                      nextLbl := lbl + 1;
                      emitted := IntMap.insert (!emitted, id, lbl);
                      "#" ^ Int.toString lbl ^ "=" ^ emitPair ()
                    end
              else emitPair ()
            end
        | I.VVec (arr, _) =>
            (case vecIdOpt arr of
               NONE => "#()"
             | SOME id =>
                 let
                   val cnt = Option.getOpt (IntMap.find (!refCounts, id), 1)
                   val n = Array.length arr
                   fun emitVec () =
                     let
                       val elems = List.tabulate (n, fn i => fmt (vecElem (arr, i)))
                     in
                       "#(" ^ String.concatWith " " elems ^ ")"
                     end
                 in
                   if cnt > 1 then
                     case IntMap.find (!emitted, id) of
                       SOME lbl => "#" ^ Int.toString lbl ^ "#"
                     | NONE =>
                         let val lbl = !nextLbl in
                           nextLbl := lbl + 1;
                           emitted := IntMap.insert (!emitted, id, lbl);
                           "#" ^ Int.toString lbl ^ "=" ^ emitVec ()
                         end
                   else emitVec ()
                 end)
        | _ => I.valueToString v
    in
      ((scan v0; fmt v0) before restoreAll ())
      handle e => (restoreAll (); raise e)
    end

  (* ---- Boot library globals (bridging M4-M8 before M11-M23 stdlibs) ---- *)

  val bootLib : C.lib_ref = {libPath = ["$boot"], name = "rt"}

  datatype boot_impl =
      BootPrim of C.prim_arity
    | BootCore of unit -> C.core_exp

  local
    val sp = C.noSpan
    val nextS = ref 900000
    val nextL = ref 900000
    fun fs () = let val s = !nextS in nextS := s + 1; s end
    fun fl () = let val l = !nextL in nextL := l + 1; l end
    fun lam (nm, ps, body) =
      C.Lam {id = fl (), name = SOME nm, clauses = [(C.Fixed (List.length ps), ps, body)], span = sp}
    fun prim (nm, args) = C.PrimOp (nm, args, sp)
    fun app (f, args) = C.App (f, args, sp)

    fun mkCxr (nm : string, ops : bool list) () : C.core_exp =
      let
        val p = fs ()
        val body = List.foldr (fn (isCar, acc) => prim (if isCar then "car" else "cdr", [acc])) (C.Var p) ops
      in
        lam (nm, [p], body)
      end

    fun mkListRef () : C.core_exp =
      let
        val xs = fs () val k = fs () val go = fs () val l = fs () val i = fs ()
      in
        lam ("list-ref", [xs, k],
          C.LetrecStar ([(go, lam ("list-ref-go", [l, i],
            C.If (prim ("=", [C.Var i, C.Lit (C.CInt 0)]),
              prim ("car", [C.Var l]),
              app (C.Var go, [prim ("cdr", [C.Var l]), prim ("-", [C.Var i, C.Lit (C.CInt 1)])]))))],
            app (C.Var go, [C.Var xs, C.Var k])))
      end

    fun mkListTail () : C.core_exp =
      let
        val xs = fs () val k = fs () val go = fs () val l = fs () val i = fs ()
      in
        lam ("list-tail", [xs, k],
          C.LetrecStar ([(go, lam ("list-tail-go", [l, i],
            C.If (prim ("=", [C.Var i, C.Lit (C.CInt 0)]),
              C.Var l,
              app (C.Var go, [prim ("cdr", [C.Var l]), prim ("-", [C.Var i, C.Lit (C.CInt 1)])]))))],
            app (C.Var go, [C.Var xs, C.Var k])))
      end

    fun mkMem (nm : string, predPrim : string, allowPredArg : bool) () : C.core_exp =
      let
        val x = fs () val lst = fs () val go = fs () val l = fs ()
        val cl2 =
          (C.Fixed 2, [x, lst],
            C.LetrecStar ([(go, lam (nm ^ "-go", [l],
              C.If (prim ("null?", [C.Var l]),
                C.Lit (C.CBool false),
                C.If (prim (predPrim, [C.Var x, prim ("car", [C.Var l])]),
                  C.Var l,
                  app (C.Var go, [prim ("cdr", [C.Var l])])))))],
              app (C.Var go, [C.Var lst])))
        val clauses =
          if allowPredArg then
            let
              val x3 = fs () val lst3 = fs () val eqFn = fs () val go3 = fs () val l3 = fs ()
            in
              [cl2,
               (C.Fixed 3, [x3, lst3, eqFn],
                 C.LetrecStar ([(go3, lam (nm ^ "-pred-go", [l3],
                   C.If (prim ("null?", [C.Var l3]),
                     C.Lit (C.CBool false),
                     C.If (app (C.Var eqFn, [C.Var x3, prim ("car", [C.Var l3])]),
                       C.Var l3,
                       app (C.Var go3, [prim ("cdr", [C.Var l3])])))))],
                   app (C.Var go3, [C.Var lst3])))]
            end
          else [cl2]
      in
        C.Lam {id = fl (), name = SOME nm, clauses = clauses, span = sp}
      end

    fun mkAssoc (nm : string, predPrim : string, allowPredArg : bool) () : C.core_exp =
      let
        val k = fs () val lst = fs () val go = fs () val l = fs () val entry = fs ()
        val cl2 =
          (C.Fixed 2, [k, lst],
            C.LetrecStar ([(go, lam (nm ^ "-go", [l],
              C.If (prim ("null?", [C.Var l]),
                C.Lit (C.CBool false),
                C.Let ([(entry, prim ("car", [C.Var l]))],
                  C.If (prim (predPrim, [C.Var k, prim ("car", [C.Var entry])]),
                    C.Var entry,
                    app (C.Var go, [prim ("cdr", [C.Var l])]))))))],
              app (C.Var go, [C.Var lst])))
        val clauses =
          if allowPredArg then
            let
              val k3 = fs () val lst3 = fs () val eqFn = fs () val go3 = fs () val l3 = fs () val entry3 = fs ()
            in
              [cl2,
               (C.Fixed 3, [k3, lst3, eqFn],
                 C.LetrecStar ([(go3, lam (nm ^ "-pred-go", [l3],
                   C.If (prim ("null?", [C.Var l3]),
                     C.Lit (C.CBool false),
                     C.Let ([(entry3, prim ("car", [C.Var l3]))],
                       C.If (app (C.Var eqFn, [C.Var k3, prim ("car", [C.Var entry3])]),
                         C.Var entry3,
                         app (C.Var go3, [prim ("cdr", [C.Var l3])]))))))],
                   app (C.Var go3, [C.Var lst3])))]
            end
          else [cl2]
      in
        C.Lam {id = fl (), name = SOME nm, clauses = clauses, span = sp}
      end

    fun mkMap () : C.core_exp =
      let
        val f = fs () val xs = fs () val go = fs () val l = fs ()
        val fn2 = fs () val l1 = fs () val rest = fs ()
        val goN = fs () val ls = fs () val cars = fs () val c1 = fs ()
        val cdrs = fs () val c2 = fs () val anyNull = fs () val c3 = fs ()
      in
        C.Lam {
          id = fl (),
          name = SOME "map",
          span = sp,
          clauses = [
            (C.Fixed 2, [f, xs],
              C.LetrecStar ([(go, lam ("map-go", [l],
                C.If (prim ("null?", [C.Var l]),
                  C.Lit C.CNull,
                  prim ("cons", [app (C.Var f, [prim ("car", [C.Var l])]),
                                 app (C.Var go, [prim ("cdr", [C.Var l])])]))))],
                app (C.Var go, [C.Var xs]))),
            (C.AtLeast 2, [fn2, l1, rest],
              C.LetrecStar ([
                (anyNull, lam ("any-null?", [c3],
                  C.If (prim ("null?", [C.Var c3]), C.Lit (C.CBool false),
                    C.If (prim ("null?", [prim ("car", [C.Var c3])]), C.Lit (C.CBool true),
                      app (C.Var anyNull, [prim ("cdr", [C.Var c3])]))))),
                (cars, lam ("map-cars", [c1],
                  C.If (prim ("null?", [C.Var c1]), C.Lit C.CNull,
                    prim ("cons", [prim ("car", [prim ("car", [C.Var c1])]),
                                   app (C.Var cars, [prim ("cdr", [C.Var c1])])])))),
                (cdrs, lam ("map-cdrs", [c2],
                  C.If (prim ("null?", [C.Var c2]), C.Lit C.CNull,
                    prim ("cons", [prim ("cdr", [prim ("car", [C.Var c2])]),
                                   app (C.Var cdrs, [prim ("cdr", [C.Var c2])])])))),
                (goN, lam ("map-n", [ls],
                  C.If (app (C.Var anyNull, [C.Var ls]), C.Lit C.CNull,
                    prim ("cons", [
                      prim ("$apply", [C.Var fn2, app (C.Var cars, [C.Var ls])]),
                      app (C.Var goN, [app (C.Var cdrs, [C.Var ls])])
                    ]))))
              ],
                app (C.Var goN, [prim ("cons", [C.Var l1, C.Var rest])])))
          ]
        }
      end

    fun mkForEach () : C.core_exp =
      let
        val f = fs () val xs = fs () val go = fs () val l = fs ()
        val fn2 = fs () val l1 = fs () val rest = fs ()
        val goN = fs () val ls = fs () val cars = fs () val c1 = fs ()
        val cdrs = fs () val c2 = fs () val anyNull = fs () val c3 = fs ()
      in
        C.Lam {
          id = fl (),
          name = SOME "for-each",
          span = sp,
          clauses = [
            (C.Fixed 2, [f, xs],
              C.LetrecStar ([(go, lam ("for-each-go", [l],
                C.If (prim ("null?", [C.Var l]),
                  C.Lit C.CVoid,
                  C.Begin [
                    app (C.Var f, [prim ("car", [C.Var l])]),
                    app (C.Var go, [prim ("cdr", [C.Var l])])
                  ])))],
                app (C.Var go, [C.Var xs]))),
            (C.AtLeast 2, [fn2, l1, rest],
              C.LetrecStar ([
                (anyNull, lam ("any-null?", [c3],
                  C.If (prim ("null?", [C.Var c3]), C.Lit (C.CBool false),
                    C.If (prim ("null?", [prim ("car", [C.Var c3])]), C.Lit (C.CBool true),
                      app (C.Var anyNull, [prim ("cdr", [C.Var c3])]))))),
                (cars, lam ("fe-cars", [c1],
                  C.If (prim ("null?", [C.Var c1]), C.Lit C.CNull,
                    prim ("cons", [prim ("car", [prim ("car", [C.Var c1])]),
                                   app (C.Var cars, [prim ("cdr", [C.Var c1])])])))),
                (cdrs, lam ("fe-cdrs", [c2],
                  C.If (prim ("null?", [C.Var c2]), C.Lit C.CNull,
                    prim ("cons", [prim ("cdr", [prim ("car", [C.Var c2])]),
                                   app (C.Var cdrs, [prim ("cdr", [C.Var c2])])])))),
                (goN, lam ("fe-n", [ls],
                  C.If (app (C.Var anyNull, [C.Var ls]), C.Lit C.CVoid,
                    C.Begin [
                      prim ("$apply", [C.Var fn2, app (C.Var cars, [C.Var ls])]),
                      app (C.Var goN, [app (C.Var cdrs, [C.Var ls])])
                    ])))
              ],
                app (C.Var goN, [prim ("cons", [C.Var l1, C.Var rest])])))
          ]
        }
      end

    fun mkVecToList () : C.core_exp =
      let
        val v = fs () val go = fs () val i = fs () val acc = fs ()
      in
        lam ("vector->list", [v],
          C.LetrecStar ([(go, lam ("v2l-go", [i, acc],
            C.If (prim ("<", [C.Var i, C.Lit (C.CInt 0)]),
              C.Var acc,
              app (C.Var go, [prim ("-", [C.Var i, C.Lit (C.CInt 1)]),
                              prim ("cons", [prim ("vector-ref", [C.Var v, C.Var i]), C.Var acc])]))))],
            app (C.Var go, [prim ("-", [prim ("vector-length", [C.Var v]), C.Lit (C.CInt 1)]), C.Lit C.CNull])))
      end

    fun mkListToVec () : C.core_exp =
      let
        val xs = fs () val len = fs () val vec = fs () val go = fs () val i = fs () val l = fs ()
      in
        lam ("list->vector", [xs],
          C.Let ([(len, prim ("length", [C.Var xs]))],
            C.Let ([(vec, prim ("make-vector", [C.Var len]))],
              C.LetrecStar ([(go, lam ("l2v-go", [i, l],
                C.If (prim ("null?", [C.Var l]),
                  C.Var vec,
                  C.Begin [
                    prim ("vector-set!", [C.Var vec, C.Var i, prim ("car", [C.Var l])]),
                    app (C.Var go, [prim ("+", [C.Var i, C.Lit (C.CInt 1)]), prim ("cdr", [C.Var l])])
                  ])))],
                app (C.Var go, [C.Lit (C.CInt 0), C.Var xs])))))
      end

    fun mkVecFill () : C.core_exp =
      let
        val v = fs () val fill = fs () val go = fs () val i = fs () val n = fs ()
      in
        lam ("vector-fill!", [v, fill],
          C.Let ([(n, prim ("vector-length", [C.Var v]))],
            C.LetrecStar ([(go, lam ("vfill-go", [i],
              C.If (prim ("<", [C.Var i, C.Var n]),
                C.Begin [
                  prim ("vector-set!", [C.Var v, C.Var i, C.Var fill]),
                  app (C.Var go, [prim ("+", [C.Var i, C.Lit (C.CInt 1)])])
                ],
                C.Lit C.CVoid)))],
              app (C.Var go, [C.Lit (C.CInt 0)]))))
      end

    fun mkStrToList () : C.core_exp =
      let
        val s = fs () val go = fs () val i = fs () val acc = fs ()
      in
        lam ("string->list", [s],
          C.LetrecStar ([(go, lam ("s2l-go", [i, acc],
            C.If (prim ("<", [C.Var i, C.Lit (C.CInt 0)]),
              C.Var acc,
              app (C.Var go, [prim ("-", [C.Var i, C.Lit (C.CInt 1)]),
                              prim ("cons", [prim ("string-ref", [C.Var s, C.Var i]), C.Var acc])]))))],
            app (C.Var go, [prim ("-", [prim ("string-length", [C.Var s]), C.Lit (C.CInt 1)]), C.Lit C.CNull])))
      end

    fun mkListToStr () : C.core_exp =
      let
        val xs = fs () val len = fs () val s = fs () val go = fs () val i = fs () val l = fs ()
      in
        lam ("list->string", [xs],
          C.Let ([(len, prim ("length", [C.Var xs]))],
            C.Let ([(s, prim ("make-string", [C.Var len]))],
              C.LetrecStar ([(go, lam ("l2s-go", [i, l],
                C.If (prim ("null?", [C.Var l]),
                  C.Var s,
                  C.Begin [
                    prim ("string-set!", [C.Var s, C.Var i, prim ("car", [C.Var l])]),
                    app (C.Var go, [prim ("+", [C.Var i, C.Lit (C.CInt 1)]), prim ("cdr", [C.Var l])])
                  ])))],
                app (C.Var go, [C.Lit (C.CInt 0), C.Var xs])))))
      end

    fun mkFilter () : C.core_exp =
      let
        val p = fs () val xs = fs () val go = fs () val l = fs ()
      in
        lam ("filter", [p, xs],
          C.LetrecStar ([(go, lam ("filter-go", [l],
            C.If (prim ("null?", [C.Var l]),
              C.Lit C.CNull,
              C.If (app (C.Var p, [prim ("car", [C.Var l])]),
                prim ("cons", [prim ("car", [C.Var l]), app (C.Var go, [prim ("cdr", [C.Var l])])]),
                app (C.Var go, [prim ("cdr", [C.Var l])])))))],
            app (C.Var go, [C.Var xs])))
      end

    fun mkFind () : C.core_exp =
      let
        val p = fs () val xs = fs () val go = fs () val l = fs ()
      in
        lam ("find", [p, xs],
          C.LetrecStar ([(go, lam ("find-go", [l],
            C.If (prim ("null?", [C.Var l]),
              C.Lit (C.CBool false),
              C.If (app (C.Var p, [prim ("car", [C.Var l])]),
                prim ("car", [C.Var l]),
                app (C.Var go, [prim ("cdr", [C.Var l])])))))],
            app (C.Var go, [C.Var xs])))
      end

    fun mkForAll () : C.core_exp =
      let
        val p = fs () val xs = fs () val go = fs () val l = fs ()
      in
        lam ("for-all", [p, xs],
          C.LetrecStar ([(go, lam ("for-all-go", [l],
            C.If (prim ("null?", [C.Var l]),
              C.Lit (C.CBool true),
              C.If (app (C.Var p, [prim ("car", [C.Var l])]),
                app (C.Var go, [prim ("cdr", [C.Var l])]),
                C.Lit (C.CBool false)))))],
            app (C.Var go, [C.Var xs])))
      end

    fun mkExists () : C.core_exp =
      let
        val p = fs () val xs = fs () val go = fs () val l = fs () val v = fs ()
      in
        lam ("exists", [p, xs],
          C.LetrecStar ([(go, lam ("exists-go", [l],
            C.If (prim ("null?", [C.Var l]),
              C.Lit (C.CBool false),
              C.Let ([(v, app (C.Var p, [prim ("car", [C.Var l])]))],
                C.If (C.Var v, C.Var v, app (C.Var go, [prim ("cdr", [C.Var l])]))))))],
            app (C.Var go, [C.Var xs])))
      end

    fun mkFoldLeft () : C.core_exp =
      let
        val f = fs () val init = fs () val xs = fs () val go = fs () val acc = fs () val l = fs ()
      in
        lam ("fold-left", [f, init, xs],
          C.LetrecStar ([(go, lam ("fold-left-go", [acc, l],
            C.If (prim ("null?", [C.Var l]),
              C.Var acc,
              app (C.Var go, [app (C.Var f, [C.Var acc, prim ("car", [C.Var l])]),
                              prim ("cdr", [C.Var l])]))))],
            app (C.Var go, [C.Var init, C.Var xs])))
      end

    fun mkFoldRight () : C.core_exp =
      let
        val f = fs () val init = fs () val xs = fs () val go = fs () val l = fs ()
      in
        lam ("fold-right", [f, init, xs],
          C.LetrecStar ([(go, lam ("fold-right-go", [l],
            C.If (prim ("null?", [C.Var l]),
              C.Var init,
              app (C.Var f, [prim ("car", [C.Var l]), app (C.Var go, [prim ("cdr", [C.Var l])])]))))],
            app (C.Var go, [C.Var xs])))
      end

    fun mkFxBin (nm : string) () : C.core_exp =
      let val a = fs () val b = fs () in
        lam (nm, [a, b], prim (nm, [C.Var a, C.Var b]))
      end

    fun mkEofObj () : C.core_exp =
      lam ("eof-object", [], C.Lit C.CEof)

    fun mkAssertionViolation () : C.core_exp =
      let
        val who = fs () val msg = fs () val irs = fs ()
      in
        C.Lam {
          id = fl (),
          name = SOME "assertion-violation",
          span = sp,
          clauses = [(C.AtLeast 2, [who, msg, irs],
            C.PrimOp ("error", [C.Var msg, C.Var who, C.Var irs], sp))]
        }
      end

    fun mkPrimWrapper (nm : string, ar : C.prim_arity) : C.core_exp =
      let
        fun clause n =
          let val ps = List.tabulate (n, fn _ => fs ()) in
            (C.Fixed n, ps, prim (nm, List.map C.Var ps))
          end
        val clauses =
          case ar of
            C.PrimExact n => [clause n]
          | C.PrimRange (lo, hi) => List.tabulate (hi - lo + 1, fn i => clause (lo + i))
          | C.PrimAtLeast n =>
              let
                val fixedClauses = List.tabulate (Int.max (1, 5 - n), fn i => clause (n + i))
              in
                fixedClauses
              end
      in
        C.Lam {id = fl (), name = SOME nm, clauses = clauses, span = sp}
      end
  in
    type boot_entry = {slot : int, name : string, impl : boot_impl}

    fun bootEntriesFor (std : D.std) : boot_entry list =
      let
        val common : (string * boot_impl) list = [
          ("display", BootPrim (C.PrimRange (1, 2))),
          ("write", BootPrim (C.PrimRange (1, 2))),
          ("newline", BootPrim (C.PrimRange (0, 1))),
          ("write-char", BootPrim (C.PrimRange (1, 2))),
          ("read-char", BootPrim (C.PrimRange (0, 1))),
          ("peek-char", BootPrim (C.PrimRange (0, 1))),
          ("command-line", BootPrim (C.PrimExact 0)),
          ("caar", BootCore (mkCxr ("caar", [true, true]))),
          ("cadr", BootCore (mkCxr ("cadr", [true, false]))),
          ("cdar", BootCore (mkCxr ("cdar", [false, true]))),
          ("cddr", BootCore (mkCxr ("cddr", [false, false]))),
          ("caaar", BootCore (mkCxr ("caaar", [true, true, true]))),
          ("caadr", BootCore (mkCxr ("caadr", [true, true, false]))),
          ("cadar", BootCore (mkCxr ("cadar", [true, false, true]))),
          ("caddr", BootCore (mkCxr ("caddr", [true, false, false]))),
          ("cdaar", BootCore (mkCxr ("cdaar", [false, true, true]))),
          ("cdadr", BootCore (mkCxr ("cdadr", [false, true, false]))),
          ("cddar", BootCore (mkCxr ("cddar", [false, false, true]))),
          ("cdddr", BootCore (mkCxr ("cdddr", [false, false, false]))),
          ("caaaar", BootCore (mkCxr ("caaaar", [true, true, true, true]))),
          ("caaadr", BootCore (mkCxr ("caaadr", [true, true, true, false]))),
          ("caadar", BootCore (mkCxr ("caadar", [true, true, false, true]))),
          ("caaddr", BootCore (mkCxr ("caaddr", [true, true, false, false]))),
          ("cadaar", BootCore (mkCxr ("cadaar", [true, false, true, true]))),
          ("cadadr", BootCore (mkCxr ("cadadr", [true, false, true, false]))),
          ("caddar", BootCore (mkCxr ("caddar", [true, false, false, true]))),
          ("cadddr", BootCore (mkCxr ("cadddr", [true, false, false, false]))),
          ("cdaaar", BootCore (mkCxr ("cdaaar", [false, true, true, true]))),
          ("cdaadr", BootCore (mkCxr ("cdaadr", [false, true, true, false]))),
          ("cdadar", BootCore (mkCxr ("cdadar", [false, true, false, true]))),
          ("cdaddr", BootCore (mkCxr ("cdaddr", [false, true, false, false]))),
          ("cddaar", BootCore (mkCxr ("cddaar", [false, false, true, true]))),
          ("cddadr", BootCore (mkCxr ("cddadr", [false, false, true, false]))),
          ("cdddar", BootCore (mkCxr ("cdddar", [false, false, false, true]))),
          ("cddddr", BootCore (mkCxr ("cddddr", [false, false, false, false]))),
          ("list-ref", BootCore mkListRef),
          ("list-tail", BootCore mkListTail),
          ("memq", BootCore (mkMem ("memq", "eq?", false))),
          ("memv", BootCore (mkMem ("memv", "eqv?", false))),
          ("member", BootCore (mkMem ("member", "equal?", std = D.R7rsSmall))),
          ("assq", BootCore (mkAssoc ("assq", "eq?", false))),
          ("assv", BootCore (mkAssoc ("assv", "eqv?", false))),
          ("assoc", BootCore (mkAssoc ("assoc", "equal?", std = D.R7rsSmall))),
          ("map", BootCore mkMap),
          ("for-each", BootCore mkForEach),
          ("vector->list", BootCore mkVecToList),
          ("list->vector", BootCore mkListToVec),
          ("vector-fill!", BootCore mkVecFill),
          ("string->list", BootCore mkStrToList),
          ("list->string", BootCore mkListToStr)
        ]
        val extra =
          case std of
            D.R7rsSmall => [
              ("write-shared", BootPrim (C.PrimRange (1, 2))),
              ("write-simple", BootPrim (C.PrimRange (1, 2))),
              ("flush-output-port", BootPrim (C.PrimRange (0, 1))),
              ("eof-object", BootCore mkEofObj),
              ("string->utf8", BootPrim (C.PrimExact 1)),
              ("utf8->string", BootPrim (C.PrimExact 1)),
              ("bytevector-copy", BootPrim (C.PrimRange (1, 3))),
              ("bytevector=?", BootPrim (C.PrimExact 2))
            ]
          | D.R6rs => [
              ("flush-output-port", BootPrim (C.PrimExact 1)),
              ("eof-object", BootCore mkEofObj),
              ("string->utf8", BootPrim (C.PrimExact 1)),
              ("utf8->string", BootPrim (C.PrimExact 1)),
              ("bytevector-copy", BootPrim (C.PrimRange (1, 3))),
              ("bytevector=?", BootPrim (C.PrimExact 2)),
              ("fx+", BootCore (mkFxBin "fx+")),
              ("fx-", BootCore (mkFxBin "fx-")),
              ("fx*", BootCore (mkFxBin "fx*")),
              ("fx=?", BootCore (mkFxBin "fx=?")),
              ("fx<?", BootCore (mkFxBin "fx<?")),
              ("fx>?", BootCore (mkFxBin "fx>?")),
              ("fx<=?", BootCore (mkFxBin "fx<=?")),
              ("fx>=?", BootCore (mkFxBin "fx>=?")),
              ("fold-left", BootCore mkFoldLeft),
              ("fold-right", BootCore mkFoldRight),
              ("for-all", BootCore mkForAll),
              ("exists", BootCore mkExists),
              ("filter", BootCore mkFilter),
              ("find", BootCore mkFind),
              ("assertion-violation", BootCore mkAssertionViolation)
            ]
          | _ => []
        val all = common @ extra
      in
        #1 (List.foldl (fn ((nm, im), (acc, i)) =>
                          (acc @ [{slot = i, name = nm, impl = im}], i + 1))
                       ([], 1) all)
      end

    fun extendExpandEnv (cfg : D.config, env0 : Ex.env) : Ex.env =
      let
        val env1 =
          List.foldl (fn ({slot, name, ...} : boot_entry, e) =>
            Ex.bindGlobal (e, name, 0, ScmScopes.empty, bootLib, slot))
            env0 (bootEntriesFor (#std cfg))
        val evalNames =
          case #std cfg of
            D.Ieee1178 => []
          | D.R4rs => ["load"]
          | D.R5rs => ["eval", "load", "environment", "interaction-environment", "scheme-report-environment", "null-environment"]
          | D.R6rs => ["eval", "load", "environment", "interaction-environment", "scheme-report-environment", "null-environment"]
          | D.R7rsSmall => ["eval", "load", "environment", "interaction-environment", "scheme-report-environment", "null-environment"]
      in
        List.foldl (fn (nm, e) =>
          Ex.bindGlobal (e, nm, 0, ScmScopes.empty, {libPath = ["$boot"], name = nm}, 1))
          env1 evalNames
      end

    fun bootExtraPrims (opts : O.options, progName : string)
        : (string * (I.value list -> I.prim_result)) list =
      let
        val std = #std opts
        fun ok v = I.PrimVal v
        fun err msg = I.PrimRaise (I.VStr (Array.fromList (Utf8.explode msg), false))
        fun doOut (mode : P.mode, v : I.value) : I.prim_result =
          (TextIO.output (TextIO.stdOut, formatInterpValue (std, mode, v));
           ok I.VVoid)
      in
        [
          ("command-line", fn [] =>
            let
              val strs = List.map (fn s => I.VStr (Array.fromList (Utf8.explode s), false))
                                  (progName :: (#programArgs opts))
            in
              ok (List.foldr (fn (x, acc) => I.VPair (ref x, ref acc, true)) I.VNull strs)
            end
          | _ => err "command-line: expected 0 arguments"),
          ("string->utf8", fn [I.VStr (arr, _)] =>
            let
              val s = Utf8.implode (Array.foldr op:: [] arr)
              val wv = Byte.stringToBytes s
              val wa = Word8Array.tabulate (Word8Vector.length wv, fn i => Word8Vector.sub (wv, i))
            in
              ok (I.VBytes (wa, true))
            end
          | _ => err "string->utf8: expected string"),
          ("utf8->string", fn [I.VBytes (arr, _)] =>
            let
              val wv = Word8Vector.tabulate (Word8Array.length arr, fn i => Word8Array.sub (arr, i))
              val cps = Utf8.explode (Byte.bytesToString wv)
            in
              ok (I.VStr (Array.fromList cps, true))
            end
          | _ => err "utf8->string: expected bytevector"),
          ("bytevector-copy", fn [I.VBytes (arr, _)] =>
            let
              val n = Word8Array.length arr
              val out = Word8Array.tabulate (n, fn i => Word8Array.sub (arr, i))
            in
              ok (I.VBytes (out, true))
            end
          | [I.VBytes (arr, _), I.VInt st] =>
            let
              val n = Word8Array.length arr
              val nInf = IntInf.fromInt n
            in
              if st < 0 orelse st > nInf then err "bytevector-copy: start out of range"
              else
                let val i = IntInf.toInt st in
                  ok (I.VBytes (Word8Array.tabulate (n - i, fn k => Word8Array.sub (arr, i + k)), true))
                end
            end
          | [I.VBytes (arr, _), I.VInt st, I.VInt sp] =>
            let
              val n = Word8Array.length arr
              val nInf = IntInf.fromInt n
            in
              if st < 0 orelse sp < st orelse sp > nInf then err "bytevector-copy: bounds out of range"
              else
                let
                  val i = IntInf.toInt st
                  val j = IntInf.toInt sp
                in
                  ok (I.VBytes (Word8Array.tabulate (j - i, fn k => Word8Array.sub (arr, i + k)), true))
                end
            end
          | _ => err "bytevector-copy: invalid arguments"),
          ("bytevector=?", fn [I.VBytes (a, _), I.VBytes (b, _)] =>
            let
              val n = Word8Array.length a
              fun loop i =
                if i >= n then true
                else Word8Array.sub (a, i) = Word8Array.sub (b, i) andalso loop (i + 1)
            in
              ok (I.VBool (n = Word8Array.length b andalso loop 0))
            end
          | _ => err "bytevector=?: expected bytevectors"),
          ("assertion-violation", fn (who :: msg :: _) =>
            err (formatInterpValue (std, P.Display, who) ^ ": " ^ formatInterpValue (std, P.Display, msg))
          | _ => err "assertion-violation: expected at least 2 arguments")
        ]
      end

    val evalBridgeLib : C.lib_ref = {libPath = ["$boot"], name = "eval_bridge"}

    val evalBridgeSpecs : (string * int * string) list = [
      ("eval", 1, "ScmEvalBridge.bridge_eval_proc"),
      ("load", 2, "ScmEvalBridge.bridge_load_proc"),
      ("environment", 3, "ScmEvalBridge.bridge_environment_proc"),
      ("interaction-environment", 4, "ScmEvalBridge.bridge_interaction_environment_proc"),
      ("scheme-report-environment", 5, "ScmEvalBridge.bridge_scheme_report_environment_proc"),
      ("null-environment", 6, "ScmEvalBridge.bridge_null_environment_proc")
    ]

    fun findEvalBridge (nm : string) : (string * int * string) option =
      List.find (fn (n, _, _) => n = nm) evalBridgeSpecs

    fun isEvalGlobalName (nm : string) : bool =
      Option.isSome (findEvalBridge nm)

    fun isEvalReachableProg (prog : C.program) : bool =
      ScmOpt.isEvalReachable prog
      orelse List.exists (fn (lib, _, _) => isEvalGlobalName (#name lib)) (#globals prog)

    (* ---- ScmInterp-mode eval / load / environment support ---- *)

    datatype interp_eval_env = InterpEvalEnv of {
      cfg : D.config,
      expEnv : Ex.env ref,
      vm : I.vm,
      topSlots : int StringMap.map ref,
      nextSlot : int ref
    }

    exception EInterpEvalEnv of interp_eval_env
    exception EInterpEvalProc of I.value list * (I.value -> I.outcome) * C.span -> I.outcome
    exception InterpBridgeUnwind of I.outcome

    val interpEvalDynLib : C.lib_ref = {libPath = ["$eval_interp"], name = "top"}

    fun interpRealValToLit (I.RInt z) = Da.LitExact (Da.ExInt z)
      | interpRealValToLit (I.RRat q) =
          if Rational.isInt q then Da.LitExact (Da.ExInt (Rational.num q))
          else Da.LitExact (Da.ExRat (Rational.num q, Rational.den q))
      | interpRealValToLit (I.RFlo r) = Da.LitInexact r

    fun interpValToDatum (v0 : I.value) : Da.datum option =
      let
        exception EScanMark of int * I.value
        val restores : (unit -> unit) list ref = ref []
        fun restoreAll () = List.app (fn f => f ()) (!restores)
        val counts : int IntMap.map ref = ref IntMap.empty
        val nextId = ref 0

        fun pairCar ca =
          case !ca of
            I.VOpaque (EScanMark (_, orig)) => orig
          | v => v

        fun pairId ca =
          case !ca of
            I.VOpaque (EScanMark (id, _)) => id
          | _ => ~1

        fun vecElem (arr, i) =
          if i = 0 then
            case Array.sub (arr, 0) of
              I.VOpaque (EScanMark (_, orig)) => orig
            | v => v
          else Array.sub (arr, i)

        fun vecIdOpt arr =
          if Array.length arr = 0 then NONE
          else
            case Array.sub (arr, 0) of
              I.VOpaque (EScanMark (id, _)) => SOME id
            | _ => NONE

        fun scan v =
          case v of
            I.VPair (ca, cd, _) =>
              (case !ca of
                 I.VOpaque (EScanMark (id, _)) =>
                   counts := IntMap.insert (!counts, id, getOpt (IntMap.find (!counts, id), 1) + 1)
               | origCar =>
                   let val id = !nextId in
                     nextId := id + 1;
                     counts := IntMap.insert (!counts, id, 1);
                     ca := I.VOpaque (EScanMark (id, origCar));
                     restores := (fn () => ca := origCar) :: !restores;
                     scan origCar;
                     scan (!cd)
                   end)
          | I.VVec (arr, _) =>
              let val n = Array.length arr in
                if n = 0 then ()
                else
                  case Array.sub (arr, 0) of
                    I.VOpaque (EScanMark (id, _)) =>
                      counts := IntMap.insert (!counts, id, getOpt (IntMap.find (!counts, id), 1) + 1)
                  | orig0 =>
                      let
                        val id = !nextId
                        fun scanRest i =
                          if i >= n then ()
                          else (scan (Array.sub (arr, i)); scanRest (i + 1))
                      in
                        nextId := id + 1;
                        counts := IntMap.insert (!counts, id, 1);
                        Array.update (arr, 0, I.VOpaque (EScanMark (id, orig0)));
                        restores := (fn () => Array.update (arr, 0, orig0)) :: !restores;
                        scan orig0;
                        scanRest 1
                      end
              end
          | _ => ()

        val emitted : IntSet.set ref = ref IntSet.empty
        exception BadDatum
        fun emit v =
          case v of
            I.VNull => Da.DNull
          | I.VBool b => Da.DBool b
          | I.VChar c => Da.DChar c
          | I.VSym s => Da.DSym s
          | I.VStr (arr, _) => Da.DStr (Utf8.implode (Array.foldr op:: [] arr))
          | I.VInt z => Da.DNum (Da.LitReal (Da.LitExact (Da.ExInt z)))
          | I.VRat q =>
              if Rational.isInt q then Da.DNum (Da.LitReal (Da.LitExact (Da.ExInt (Rational.num q))))
              else Da.DNum (Da.LitReal (Da.LitExact (Da.ExRat (Rational.num q, Rational.den q))))
          | I.VFlo r => Da.DNum (Da.LitReal (Da.LitInexact r))
          | I.VComp (re, im) => Da.DNum (Da.LitComp (interpRealValToLit re, interpRealValToLit im))
          | I.VBytes (arr, _) =>
              Da.DBytevec (Word8Vector.tabulate (Word8Array.length arr, fn i => Word8Array.sub (arr, i)))
          | I.VPair (ca, cd, _) =>
              let
                val id = pairId ca
                val cnt = getOpt (IntMap.find (!counts, id), 1)
              in
                if cnt > 1 then
                  if IntSet.member (!emitted, id) then Da.DLabelRef id
                  else (emitted := IntSet.add (!emitted, id);
                        Da.DLabelDef (id, Da.DPair (emit (pairCar ca), emit (!cd))))
                else Da.DPair (emit (pairCar ca), emit (!cd))
              end
          | I.VVec (arr, _) =>
              (case vecIdOpt arr of
                 NONE => Da.DVec (Vector.fromList [])
               | SOME id =>
                   let
                     val cnt = getOpt (IntMap.find (!counts, id), 1)
                     val n = Array.length arr
                   in
                     if cnt > 1 then
                       if IntSet.member (!emitted, id) then Da.DLabelRef id
                       else (emitted := IntSet.add (!emitted, id);
                             Da.DLabelDef (id, Da.DVec (Vector.tabulate (n, fn i => emit (vecElem (arr, i))))))
                     else Da.DVec (Vector.tabulate (n, fn i => emit (vecElem (arr, i))))
                   end)
          | _ => raise BadDatum
      in
        (((scan v0; SOME (emit v0)) handle BadDatum => NONE) before restoreAll ())
        handle e => (restoreAll (); raise e)
      end

    type interp_session = {
      vm : I.vm,
      opts : O.options,
      progName : string,
      hooks : I.runtime_hooks,
      extraPrims : (string * (I.value list -> I.prim_result)) list,
      applyOpaque : I.value * I.value list * (I.value -> I.outcome) * C.span -> I.outcome option,
      interactionRef : interp_eval_env option ref,
      outerKStack : (I.value -> I.outcome) list ref
    }

    fun makeInterpApplyOpaque (fnVal : I.value, args : I.value list, k : I.value -> I.outcome, sp : C.span)
        : I.outcome option =
      case fnVal of
        I.VOpaque (EInterpEvalProc f) => SOME (f (args, k, sp))
      | _ => NONE

    fun createInterpSession (opts : O.options, progName : string, prog : C.program) : interp_session =
      let
        val baseHooks = I.defaultRuntimeHooks ()
        val outerKStack : (I.value -> I.outcome) list ref = ref []
        fun peekOuterK () =
          case !outerKStack of
            k :: _ => k
          | [] => (fn v => I.Done v)
        val hooks : I.runtime_hooks = {
          getWinders = #getWinders baseHooks,
          setWinders = #setWinders baseHooks,
          getHandlers = #getHandlers baseHooks,
          setHandlers = #setHandlers baseHooks,
          getParams = #getParams baseHooks,
          setParams = #setParams baseHooks,
          reifyCont = fn {k = kInterp, winders, handlers, params} =>
            let
              val capturedOuterK = peekOuterK ()
              val capturedDepth = List.length (!outerKStack)
              fun kWrapped arg =
                let val curDepth = List.length (!outerKStack) in
                  if curDepth = capturedDepth then
                    kInterp arg
                  else
                    let
                      val savedStack = !outerKStack
                      val () = outerKStack := (if capturedDepth = 0 then [] else List.drop (savedStack, curDepth - capturedDepth) handle Subscript => [])
                      val out = (kInterp arg) handle e => (outerKStack := savedStack; raise e)
                      val res =
                        (case out of
                           I.Done v => if capturedDepth = 0 then I.Done v else capturedOuterK v
                         | other => other)
                        handle e => (outerKStack := savedStack; raise e)
                      val () = outerKStack := savedStack
                    in
                      if curDepth > capturedDepth then
                        raise InterpBridgeUnwind res
                      else
                        res
                    end
                end
            in
              #reifyCont baseHooks {
                k = kWrapped,
                winders = winders,
                handlers = handlers,
                params = params
              }
            end,
          invokeCont = #invokeCont baseHooks,
          liftCont = #liftCont baseHooks
        }
        val extraPrims = bootExtraPrims (opts, progName)
        val vmCfg : I.config = {
          steps = #steps opts,
          debug = I.defaultDebugHooks,
          extraPrims = extraPrims,
          applyOpaque = SOME makeInterpApplyOpaque
        }
        val vm = I.createWithHooks (prog, vmCfg, hooks)
      in
        {
          vm = vm,
          opts = opts,
          progName = progName,
          hooks = hooks,
          extraPrims = extraPrims,
          applyOpaque = makeInterpApplyOpaque,
          interactionRef = ref NONE,
          outerKStack = outerKStack
        }
      end

    fun sessionVm (s : interp_session) : I.vm = #vm s

    fun installBootGlobalsInVm (vm : I.vm, std : D.std, prog : C.program) : unit =
      let
        val entries = bootEntriesFor std
        fun findEntry (slot : int) : boot_entry option =
          List.find (fn e => #slot e = slot) entries
      in
        List.app (fn (lib, slot, _) =>
          if C.libRefEq (lib, bootLib) then
            case findEntry slot of
              NONE => ()
            | SOME {name, impl = BootPrim _, ...} =>
                I.setGlobal (vm, lib, slot, I.VProc (I.PPrim (slot, name)))
            | SOME {name, impl = BootCore mkFn, ...} =>
                (case I.evalExp (vm, mkFn ()) of
                   I.Done v => I.setGlobal (vm, lib, slot, v)
                 | _ => raise Error ("failed to initialize boot binding " ^ name))
          else ()) (#globals prog)
      end

    fun installBootGlobalsInSession (sess : interp_session, prog : C.program) : unit =
      let
        val vm = #vm sess
        val opts = #opts sess
        val std = #std opts
        val cfg = O.dialectConfig opts
        val shareRoot = findShareDir (opts, #progName sess)
        val manifestCache : (string * Stx.stx list) list ref = ref []
        val () = installBootGlobalsInVm (vm, std, prog)

        fun getManifestStxs (mCfg : D.config) : Stx.stx list =
          let val key = D.stdName (#std mCfg) in
            case List.find (fn (k, _) => k = key) (!manifestCache) of
              SOME (_, stxs) => stxs
            | NONE =>
                let
                  val chunks = readManifestChunksFor (mCfg, shareRoot, [])
                  val spns = List.concat (List.map (fn {file, text} => R.readSpanned (mCfg, file, text)) chunks)
                  val stxs = List.map Stx.fromSpanned spns
                  val () = manifestCache := (key, stxs) :: !manifestCache
                in
                  stxs
                end
          end

        fun mkStrVal s = I.VStr (Array.fromList (Utf8.explode s), false)
        fun errVal msg = I.VPair (ref (I.VSym "error"), ref (I.VPair (ref (mkStrVal msg), ref I.VNull, false)), false)

        fun buildInterpEvalEnv (envCfg : D.config, nullOnly : bool) : interp_eval_env =
          let
            val emptyP : C.program = {globals = [], init = C.Lit C.CVoid}
            val evCfg : I.config = {
              steps = #steps opts,
              debug = I.defaultDebugHooks,
              extraPrims = #extraPrims sess,
              applyOpaque = SOME (#applyOpaque sess)
            }
            val evVm = I.createWithHooks (emptyP, evCfg, #hooks sess)
            val expEnv0 =
              if nullOnly then
                let
                  val full0 = Ex.initialEnv envCfg
                  val syntaxNames = [
                    "quote", "lambda", "if", "set!", "begin",
                    "cond", "case", "and", "or", "let", "let*", "letrec",
                    "do", "quasiquote", "unquote", "unquote-splicing",
                    "define", "else", "=>",
                    "define-syntax", "let-syntax", "letrec-syntax",
                    "syntax-rules", "..."
                  ]
                  val bs = Ex.exportBindings (full0, syntaxNames)
                in
                  Ex.importBindings (Ex.emptyEnv envCfg, bs, 0)
                end
              else
                extendExpandEnv (envCfg, Ex.initialEnv envCfg)
            val entries = bootEntriesFor (#std envCfg)
            val () =
              if nullOnly then ()
              else
                List.app (fn {slot, name, impl} : boot_entry =>
                  case impl of
                    BootPrim _ => I.setGlobal (evVm, bootLib, slot, I.VProc (I.PPrim (slot, name)))
                  | BootCore mkFn =>
                      (case I.evalExp (evVm, mkFn ()) of
                         I.Done v => I.setGlobal (evVm, bootLib, slot, v)
                       | _ => ())) entries
            val ee = InterpEvalEnv {
              cfg = envCfg,
              expEnv = ref expEnv0,
              vm = evVm,
              topSlots = ref StringMap.empty,
              nextSlot = ref 1
            }
            val () =
              if nullOnly then ()
              else List.app (fn nm =>
                I.setGlobal (evVm, {libPath = ["$boot"], name = nm}, 1, evalProcFor nm))
                ["eval", "load", "environment", "interaction-environment",
                 "scheme-report-environment", "null-environment"]
            val () =
              if nullOnly then ()
              else if #std envCfg = D.Ieee1178 orelse #std envCfg = D.R4rs orelse #std envCfg = D.R5rs then
                let val mStxs = getManifestStxs envCfg in
                  if null mStxs then ()
                  else ignore (evalStxsInEnv (ee, mStxs, fn v => I.Done v))
                end
              else ()
          in
            ee
          end

        and getInteraction () : interp_eval_env =
          case !(#interactionRef sess) of
            SOME ee => ee
          | NONE =>
              let val ee = buildInterpEvalEnv (cfg, false) in
                #interactionRef sess := SOME ee;
                ee
              end

        and evalStxsInEnv (InterpEvalEnv ee, stxs : Stx.stx list, k : I.value -> I.outcome) : I.outcome =
          let
            datatype step = StepDef of int * Stx.stx | StepForm of Stx.stx
            fun allocSlot (nm, scs) =
              let val key = nm ^ "\000" ^ ScmScopes.encode scs in
                case StringMap.find (!(#topSlots ee), key) of
                  SOME s => s
                | NONE =>
                    let val s = !(#nextSlot ee) in
                      #nextSlot ee := s + 1;
                      #topSlots ee := StringMap.insert (!(#topSlots ee), key, s);
                      s
                    end
              end
            fun parseTopDef (args, dSp) =
              case args of
                [id, rhs] =>
                  if Stx.isIdentifier id then (id, rhs)
                  else
                    (case Stx.syntaxPair id of
                       SOME (fnId, formals) =>
                         if Stx.isIdentifier fnId then
                           (fnId, Stx.makeList ([Stx.makeIdent ("lambda", ScmScopes.empty, dSp), formals, rhs], dSp))
                         else raise Ex.ExpandError (Stx.syntaxSourceSpan fnId, "define: expected identifier")
                     | NONE => raise Ex.ExpandError (Stx.syntaxSourceSpan id, "define: expected identifier"))
              | (sigS :: rhs1 :: rest) =>
                  (case Stx.syntaxPair sigS of
                     SOME (fnId, formals) =>
                       if Stx.isIdentifier fnId then
                         (fnId, Stx.makeList (Stx.makeIdent ("lambda", ScmScopes.empty, dSp) :: formals :: rhs1 :: rest, dSp))
                       else raise Ex.ExpandError (Stx.syntaxSourceSpan fnId, "define: expected identifier")
                   | NONE => raise Ex.ExpandError (dSp, "define: expected 2 arguments"))
              | _ => raise Ex.ExpandError (dSp, "define: malformed syntax")
            fun expandOutermost cur =
              let val (next, did) = Ex.expand1 (!(#expEnv ee), cur) in
                if did then expandOutermost next else cur
              end
            fun isCoreKw (opS, kw) =
              Ex.freeIdentifierEq (!(#expEnv ee), 0, opS, Stx.makeIdent (kw, ScmScopes.empty, S.noSpan))
            fun collectSteps ([], acc) = List.rev acc
              | collectSteps (f :: rest, acc) =
                  let
                    val f' = expandOutermost f
                    val fsp = Stx.syntaxSourceSpan f'
                  in
                    case Stx.syntaxPair f' of
                      SOME (opS, argsS) =>
                        if Stx.isIdentifier opS andalso isCoreKw (opS, "begin") then
                          (case Stx.syntaxList argsS of
                             SOME subs => collectSteps (subs @ rest, acc)
                           | NONE => raise Ex.ExpandError (fsp, "begin: malformed syntax"))
                        else if Stx.isIdentifier opS andalso isCoreKw (opS, "define") then
                          (case Stx.syntaxList argsS of
                             SOME args =>
                               let
                                 val (lhs, rhs) = parseTopDef (args, fsp)
                                 val nm = Option.valOf (Stx.identName lhs)
                                 val scs = Option.valOf (Stx.identScopes lhs)
                                 val slot = allocSlot (nm, scs)
                                 val () =
                                   #expEnv ee :=
                                     Ex.bindGlobal (!(#expEnv ee), nm, 0, scs, interpEvalDynLib, slot)
                               in
                                 collectSteps (rest, StepDef (slot, rhs) :: acc)
                               end
                           | NONE => raise Ex.ExpandError (fsp, "define: malformed syntax"))
                        else collectSteps (rest, StepForm f' :: acc)
                    | NONE => collectSteps (rest, StepForm f' :: acc)
                  end
            fun compileStep (StepDef (slot, rhsStx)) =
                  let
                    val res = Ex.expand (!(#expEnv ee), [rhsStx])
                    val () = #expEnv ee := #env res
                    val p0 = #program res
                    val prog1 : C.program = {
                      globals = (interpEvalDynLib, slot, "top") :: #globals p0,
                      init = C.SetGlobal (interpEvalDynLib, slot, #init p0)
                    }
                  in
                    ScmAssignConv.convertProgram (ScmLetrec.fixProgram prog1)
                  end
              | compileStep (StepForm formStx) =
                  let
                    val res = Ex.expand (!(#expEnv ee), [formStx])
                    val () = #expEnv ee := #env res
                  in
                    ScmAssignConv.convertProgram (ScmLetrec.fixProgram (#program res))
                  end
            fun runSteps ([], lastV) = k lastV
              | runSteps (st :: rest, _) =
                  let
                    val conv = compileStep st
                    fun nextK v = runSteps (rest, v)
                    val okStack = #outerKStack sess
                    val saved = !okStack
                    val () = okStack := nextK :: saved
                    val out =
                      (I.loadProgram (#vm ee, conv))
                      handle InterpBridgeUnwind r => (okStack := saved; raise InterpBridgeUnwind r)
                           | e => (okStack := saved; raise e)
                    val () = okStack := saved
                  in
                    case out of
                      I.Done v => nextK v
                    | other => other
                  end
            val steps = collectSteps (stxs, [])
          in
            if null steps then k I.VVoid
            else (runSteps (steps, I.VVoid) handle InterpBridgeUnwind r => r)
          end
          handle Ex.ExpandError (sp, msg) => I.Uncaught (errVal (Ex.formatError (sp, msg)))

        and evalProcFor (nm : string) : I.value =
          case nm of
            "eval" =>
              I.VOpaque (EInterpEvalProc (fn (args, k, _) =>
                case args of
                  [exprV, I.VOpaque (EInterpEvalEnv ee)] =>
                    (case interpValToDatum exprV of
                       SOME d => evalStxsInEnv (ee, [Stx.fromDatum d], k)
                     | NONE => I.Uncaught (errVal "eval: non-datum expression"))
                | [exprV] =>
                    (case interpValToDatum exprV of
                       SOME d => evalStxsInEnv (getInteraction (), [Stx.fromDatum d], k)
                     | NONE => I.Uncaught (errVal "eval: non-datum expression"))
                | _ => I.Uncaught (errVal "eval: expected 2 arguments")))
          | "load" =>
              I.VOpaque (EInterpEvalProc (fn (args, k, _) =>
                let
                  val (pathV, eeOpt) =
                    case args of
                      [p] => (p, SOME (getInteraction ()))
                    | [p, I.VOpaque (EInterpEvalEnv ee)] => (p, SOME ee)
                    | _ => (I.VVoid, NONE)
                in
                  case (pathV, eeOpt) of
                    (I.VStr (arr, _), SOME (ee as InterpEvalEnv eRec)) =>
                      (let
                         val path = Utf8.implode (Array.foldr op:: [] arr)
                         val text = readFile path
                         val spanned = R.readSpanned (#cfg eRec, path, text)
                         val stxs = List.map Stx.fromSpanned spanned
                       in
                         evalStxsInEnv (ee, stxs, fn _ => k I.VVoid)
                       end
                       handle IO.Io {name, ...} => I.Uncaught (errVal ("load: cannot read file " ^ name))
                            | R.ReadError (sp, msg) => I.Uncaught (errVal (R.formatError (sp, msg))))
                  | _ => I.Uncaught (errVal "load: expected filename string and optional environment")
                end))
          | "environment" =>
              I.VOpaque (EInterpEvalProc (fn (args, k, _) =>
                let
                  fun specR6rs (I.VPair (ca, _, _)) =
                        (case !ca of
                           I.VSym "rnrs" => true
                         | I.VSym "for" => true
                         | I.VSym "only" => true
                         | I.VSym "except" => true
                         | I.VSym "prefix" => true
                         | I.VSym "rename" => true
                         | _ => false)
                    | specR6rs _ = false
                  fun validSpec (I.VPair (ca, _, _)) =
                        (case !ca of I.VSym _ => true | I.VPair _ => true | _ => false)
                    | validSpec _ = false
                in
                  if List.all validSpec args then
                    let
                      val eStd = if List.exists specR6rs args then D.R6rs else D.R7rsSmall
                      val eCfg : D.config = {std = eStd, phasing = D.Explicit, exts = D.emptyExts}
                    in
                      k (I.VOpaque (EInterpEvalEnv (buildInterpEvalEnv (eCfg, false))))
                    end
                  else
                    I.Uncaught (errVal "environment: invalid import specification")
                end))
          | "interaction-environment" =>
              I.VOpaque (EInterpEvalProc (fn (args, k, _) =>
                if null args then k (I.VOpaque (EInterpEvalEnv (getInteraction ())))
                else I.Uncaught (errVal "interaction-environment: expected 0 arguments")))
          | "scheme-report-environment" =>
              I.VOpaque (EInterpEvalProc (fn (args, k, _) =>
                case args of
                  [I.VInt z] =>
                    if z = 5 then
                      let val eCfg : D.config = {std = D.R5rs, phasing = D.Explicit, exts = D.emptyExts} in
                        k (I.VOpaque (EInterpEvalEnv (buildInterpEvalEnv (eCfg, false))))
                      end
                    else I.Uncaught (errVal "scheme-report-environment: expected version 5")
                | _ => I.Uncaught (errVal "scheme-report-environment: expected exact integer 5")))
          | "null-environment" =>
              I.VOpaque (EInterpEvalProc (fn (args, k, _) =>
                case args of
                  [I.VInt z] =>
                    if z = 5 then
                      let val eCfg : D.config = {std = D.R5rs, phasing = D.Explicit, exts = D.emptyExts} in
                        k (I.VOpaque (EInterpEvalEnv (buildInterpEvalEnv (eCfg, true))))
                      end
                    else I.Uncaught (errVal "null-environment: expected version 5")
                | _ => I.Uncaught (errVal "null-environment: expected exact integer 5")))
          | _ => I.VVoid
      in
        List.app (fn (lib, slot, _) =>
          if #libPath lib = ["$boot"] andalso isEvalGlobalName (#name lib) then
            I.setGlobal (vm, lib, slot, evalProcFor (#name lib))
          else ()) (#globals prog)
      end

    fun materializeBootGlobalsForMidWith
        (std : D.std, alreadyOwned : StringSet.set, prog : C.program) : C.program =
      let
        val entries = bootEntriesFor std
        fun findEntry (slot : int) : boot_entry option =
          List.find (fn e => #slot e = slot) entries
        val sets =
          List.mapPartial (fn (lib, slot, _) =>
            let val gk = C.libRefToString lib ^ "#" ^ Int.toString slot in
              if StringSet.member (alreadyOwned, gk) then NONE
              else if C.libRefEq (lib, bootLib) then
                case findEntry slot of
                  NONE => NONE
                | SOME {name, impl = BootPrim ar, ...} =>
                    SOME (C.SetGlobal (lib, slot, mkPrimWrapper (name, ar)))
                | SOME {impl = BootCore mkFn, ...} =>
                    SOME (C.SetGlobal (lib, slot, mkFn ()))
              else if #libPath lib = ["$boot"] then
                case findEvalBridge (#name lib) of
                  SOME (_, bridgeSlot, _) =>
                    SOME (C.SetGlobal (lib, slot, C.App (C.Global (evalBridgeLib, bridgeSlot), [], sp)))
                | NONE => NONE
              else NONE
            end) (#globals prog)
      in
        if null sets then prog
        else {globals = #globals prog, init = C.Begin (sets @ [#init prog])}
      end

    fun materializeBootGlobalsForMid (std : D.std, prog : C.program) : C.program =
      materializeBootGlobalsForMidWith (std, StringSet.empty, prog)
  end

  (* ---- Virtual (rscheme ...) hooks & ScmLibrary integration ---- *)

  fun primExpBinding (nm : string, ar : C.prim_arity) : Ex.exported_binding =
    {name = nm, phase = 0, scopes = ScmScopes.empty, target = Ex.ExpPrim (nm, ar)}

  fun bootGlobalBinding (nm : string) : Ex.exported_binding =
    {name = nm, phase = 0, scopes = ScmScopes.empty,
     target = Ex.ExpGlobal ({libPath = ["$boot"], name = nm}, 1, nm)}

  fun buildRschemeBuiltinLibs (std : D.std) : ScmLibrary.builtin_lib list =
    if std <> D.R7rsSmall then []
    else [
      {name = ["rscheme", "file"],
       version = NONE,
       exports = List.map primExpBinding [
         ("open-input-file", C.PrimExact 1),
         ("open-output-file", C.PrimExact 1),
         ("open-binary-input-file", C.PrimExact 1),
         ("open-binary-output-file", C.PrimExact 1),
         ("file-exists?", C.PrimExact 1),
         ("delete-file", C.PrimExact 1)
       ]},
      {name = ["rscheme", "time"],
       version = NONE,
       exports = List.map primExpBinding [
         ("current-jiffy", C.PrimExact 0),
         ("current-second", C.PrimExact 0),
         ("jiffies-per-second", C.PrimExact 0)
       ]},
      {name = ["rscheme", "process-context"],
       version = NONE,
       exports = List.map primExpBinding [
         ("command-line", C.PrimExact 0),
         ("exit", C.PrimRange (0, 1)),
         ("emergency-exit", C.PrimRange (0, 1)),
         ("get-environment-variable", C.PrimExact 1),
         ("get-environment-variables", C.PrimExact 0)
       ]},
      {name = ["rscheme", "eval"],
       version = NONE,
       exports = [bootGlobalBinding "eval", bootGlobalBinding "environment"]},
      {name = ["rscheme", "load"],
       version = NONE,
       exports = [bootGlobalBinding "load"]},
      {name = ["rscheme", "repl"],
       version = NONE,
       exports = [bootGlobalBinding "interaction-environment"]},
      {name = ["rscheme", "r5rs-env"],
       version = NONE,
       exports = [bootGlobalBinding "scheme-report-environment", bootGlobalBinding "null-environment"]}
    ]

  fun makeLibraryOptions (opts : O.options, progName : string) : ScmLibrary.options =
    {
      dialect = O.dialectConfig opts,
      libDirs = List.map OS.Path.mkCanonical (#libDirs opts),
      shareDir = SOME (St.canonDir (findShareDir (opts, progName))),
      version = Config.version,
      littleEndian = NONE,
      isWindows = NONE,
      builtinLibs = buildRschemeBuiltinLibs (#std opts),
      includeBuiltinDefaults = true,
      defaultEnvWhenNoImport = true
    }

  fun spannedUsesLibrarySystem (spanned : Da.spanned list) : bool =
    let
      fun isLibForm spn =
        case Da.toDatum spn of
          Da.DPair (Da.DSym head, _) =>
            head = "import" orelse head = "define-library"
            orelse head = "library" orelse head = "cond-expand"
        | _ => false
    in
      List.exists isLibForm spanned
    end

  fun combineChunksForLibrary (chunks : source_chunk list) : string * string =
    case chunks of
      [] => ("<empty>", "")
    | [c] => (#file c, #text c)
    | c :: _ => (#file c, String.concatWith "\n" (List.map #text chunks))

  (* ---- Multi-unit separate compilation over ScmLibrary, ScmIface, and ScmStore ---- *)

  fun hexVal (c : char) : int =
    if c >= #"0" andalso c <= #"9" then Char.ord c - Char.ord #"0"
    else if c >= #"a" andalso c <= #"f" then Char.ord c - Char.ord #"a" + 10
    else if c >= #"A" andalso c <= #"F" then Char.ord c - Char.ord #"A" + 10
    else 0

  fun scLibBaseFor (libName : Lib.lib_name) : int =
    let
      val h = Pickle.hash ("scmlib:" ^ Lib.libNameKey libName)
      fun hex5 (i, acc) =
        if i >= 5 then acc
        else hex5 (i + 1, acc * 16 + hexVal (String.sub (h, i)))
      val bucket = hex5 (0, 0)
    in
      1000000 + bucket * 8192
    end

  fun dirOfFile (file : string) : string =
    if file = "" orelse String.isPrefix "<" file then ""
    else OS.Path.dir file

  val ciPrefix = "#!fold-case\n"
  val ciPrefixLen = 12

  fun adjustPosCi ({file, line, col, offset} : S.pos) : S.pos =
    {file = file,
     line = Int.max (1, line - 1),
     col = col,
     offset = Int.max (0, offset - ciPrefixLen)}

  fun adjustSpanCi ({start, stop} : S.span) : S.span =
    if S.isNoSpan {start = start, stop = stop} then S.noSpan
    else {start = adjustPosCi start, stop = adjustPosCi stop}

  fun adjustSpannedCi (Da.Spanned (node, sp)) : Da.spanned =
    let
      val node' =
        case node of
          Da.SPair (a, d) => Da.SPair (adjustSpannedCi a, adjustSpannedCi d)
        | Da.SVec v => Da.SVec (Vector.map adjustSpannedCi v)
        | Da.SLabelDef (id, body) => Da.SLabelDef (id, adjustSpannedCi body)
        | other => other
    in
      Da.Spanned (node', adjustSpanCi sp)
    end

  fun readSpannedFileWith (cfg : D.config, sp : S.span, path : string, ci : bool) : Stx.stx list =
    let
      val text =
        readFile path
        handle IO.Io _ => raise Lib.LibraryError (sp, "cannot open file: " ^ path)
      val spList =
        if ci then
          (List.map adjustSpannedCi (R.readSpanned (cfg, path, ciPrefix ^ text))
           handle R.ReadError (rsp, msg) => raise R.ReadError (adjustSpanCi rsp, msg))
        else
          R.readSpanned (cfg, path, text)
    in
      List.map Stx.fromSpanned spList
    end

  fun resolveIncludePath (libOpts : Lib.options, baseDir : string, sp : S.span, fname : string) : string =
    if fname = "" then raise Lib.LibraryError (sp, "empty include filename")
    else if OS.Path.isAbsolute fname then
      if fileReadable fname then fname
      else raise Lib.LibraryError (sp, "include file not found: " ^ fname)
    else
      let
        val fromBase = if baseDir <> "" then [OS.Path.concat (baseDir, fname)] else []
        val fromLibs = List.map (fn d => OS.Path.concat (d, fname)) (#libDirs libOpts)
        val candidates = fromBase @ fromLibs @ [fname]
      in
        case List.find fileReadable candidates of
          SOME p => p
        | NONE => raise Lib.LibraryError (sp, "include file not found: " ^ fname)
      end

  fun selectCondExpandClause
      (libOpts : Lib.options, evalReq : Lib.feature_req -> bool, sp : S.span, clauses : Stx.stx list)
      : Stx.stx list =
    let
      fun walk [] = raise Lib.LibraryError (sp, "cond-expand: no matching clause")
        | walk (cl :: rest) =
            let val clSp = Stx.syntaxSourceSpan cl in
              case Stx.syntaxList cl of
                SOME (reqS :: body) =>
                  let val req = Lib.parseFeatureReq reqS in
                    case req of
                      Lib.FeatElse =>
                        if not (null rest) then
                          raise Lib.LibraryError (clSp, "cond-expand: else clause must be last")
                        else body
                    | _ =>
                        if evalReq req then body
                        else walk rest
                  end
              | _ => raise Lib.LibraryError (clSp, "cond-expand: malformed clause: " ^ Stx.formatStx cl)
            end
    in
      walk clauses
    end

  fun preprocessBodyFormsWith
      (libOpts : Lib.options,
       hasLib : Lib.lib_name -> bool,
       onInclude : string -> unit,
       baseDir : string,
       allowInclude : bool,
       allowCondExpand : bool,
       forms : Stx.stx list) : Stx.stx list =
    let
      fun shadowedNames (fs : Stx.stx list, acc : StringSet.set) : StringSet.set =
        List.foldl (fn (f, s) =>
          case Stx.syntaxList f of
            SOME (kw :: lhs :: _) =>
              let val kn = Stx.identName kw in
                if kn = SOME "define" orelse kn = SOME "define-syntax" then
                  case Stx.identName lhs of
                    SOME id => StringSet.add (s, id)
                  | NONE =>
                      (case Stx.syntaxPair lhs of
                         SOME (fnId, _) =>
                           (case Stx.identName fnId of SOME id => StringSet.add (s, id) | NONE => s)
                       | NONE => s)
                else if kn = SOME "begin" then
                  (case Stx.syntaxList f of SOME (_ :: sub) => shadowedNames (sub, s) | _ => s)
                else s
              end
          | _ => s) acc fs

      val shadowed = shadowedNames (forms, StringSet.empty)

      fun goForm (curDir : string, s : Stx.stx) : Stx.stx list =
        let val sp = Stx.syntaxSourceSpan s in
          case Stx.syntaxList s of
            SOME (kwS :: args) =>
              (case Stx.identName kwS of
                 SOME "include" =>
                   if allowInclude andalso not (StringSet.member (shadowed, "include")) then
                     List.concat (List.map (fn a =>
                       case Stx.syntaxToDatum a of
                         Da.DStr fname =>
                           let
                             val p = resolveIncludePath (libOpts, curDir, Stx.syntaxSourceSpan a, fname)
                             val () = onInclude p
                             val subDir = dirOfFile p
                             val subForms = readSpannedFileWith (#dialect libOpts, Stx.syntaxSourceSpan a, p, false)
                           in
                             List.concat (List.map (fn sf => goForm (subDir, sf)) subForms)
                           end
                       | _ => raise Lib.LibraryError (Stx.syntaxSourceSpan a, "include: expected string filename")) args)
                   else [s]
               | SOME "include-ci" =>
                   if allowInclude andalso not (StringSet.member (shadowed, "include-ci")) then
                     List.concat (List.map (fn a =>
                       case Stx.syntaxToDatum a of
                         Da.DStr fname =>
                           let
                             val p = resolveIncludePath (libOpts, curDir, Stx.syntaxSourceSpan a, fname)
                             val () = onInclude p
                             val subDir = dirOfFile p
                             val subForms = readSpannedFileWith (#dialect libOpts, Stx.syntaxSourceSpan a, p, true)
                           in
                             List.concat (List.map (fn sf => goForm (subDir, sf)) subForms)
                           end
                       | _ => raise Lib.LibraryError (Stx.syntaxSourceSpan a, "include-ci: expected string filename")) args)
                   else [s]
               | SOME "cond-expand" =>
                   if allowCondExpand andalso not (StringSet.member (shadowed, "cond-expand")) then
                     let val chosen = selectCondExpandClause (libOpts, Lib.evalFeatureReq libOpts hasLib, sp, args) in
                       List.concat (List.map (fn cf => goForm (curDir, cf)) chosen)
                     end
                   else [s]
               | SOME "begin" =>
                   if null args then [s]
                   else
                     let val sub = List.concat (List.map (fn a => goForm (curDir, a)) args) in
                       [Stx.makeList (kwS :: sub, sp)]
                     end
               | _ => [s])
          | _ => [s]
        end
    in
      List.concat (List.map (fn f => goForm (baseDir, f)) forms)
    end

  type origin_key = Lib.lib_name * string

  type resolved_entry = {
    name : Lib.lib_name,
    version : Lib.version option,
    exports : Ex.exported_binding list,
    hiddenExports : Ex.exported_binding list,
    origins : origin_key StringMap.map
  }

  val r7rsCoreBuiltinExportsRef : Ex.exported_binding list option ref = ref NONE

  fun getR7rsCoreBuiltinExports () : Ex.exported_binding list =
    case !r7rsCoreBuiltinExportsRef of
      SOME bs => bs
    | NONE =>
        let
          val bs = Ex.exportBindings (Ex.initialEnv (D.configFor D.R7rsSmall), [])
          val () = r7rsCoreBuiltinExportsRef := SOME bs
        in
          bs
        end

  fun defaultBuiltinLibs (libOpts : Lib.options) : Lib.builtin_lib list =
    if not (#includeBuiltinDefaults libOpts) then []
    else
      case #std (#dialect libOpts) of
        D.R7rsSmall =>
          [{name = ["scheme", "base"], version = NONE, exports = getR7rsCoreBuiltinExports ()},
           {name = ["rscheme", "core"], version = NONE, exports = getR7rsCoreBuiltinExports ()}]
      | D.R6rs => R6.r6rsBuiltinLibs ()
      | _ => []

  fun checkLibraryAllowed (sp : S.span, cfg : D.config, name : Lib.lib_name) : unit =
    if Lib.isLibraryAllowed (cfg, name) then ()
    else
      case #std cfg of
        D.R7rsSmall =>
          (case name of
             "rnrs" :: _ =>
               raise Lib.LibraryError (sp, "R6RS library " ^ Lib.libNameToString name ^ " cannot be imported in r7rs-small mode")
           | ["srfi", nStr] =>
               raise Lib.LibraryError (sp, "library " ^ Lib.libNameToString name ^
                                           " is disabled in strict mode (use --ext=srfi or --ext=srfi-" ^ nStr ^ ")")
           | _ => raise Lib.LibraryError (sp, "library not allowed: " ^ Lib.libNameToString name))
      | D.R6rs =>
          (case name of
             "scheme" :: _ =>
               raise Lib.LibraryError (sp, "R7RS library " ^ Lib.libNameToString name ^ " cannot be imported in r6rs mode")
           | ["srfi", nStr] =>
               raise Lib.LibraryError (sp, "library " ^ Lib.libNameToString name ^
                                           " is disabled in strict mode (use --ext=srfi or --ext=srfi-" ^ nStr ^ ")")
           | _ => raise Lib.LibraryError (sp, "library not allowed: " ^ Lib.libNameToString name))
      | other =>
          raise Lib.LibraryError (sp, "libraries are not supported in " ^ D.stdName other ^ " mode")

  fun isSrfiLibName (name : Lib.lib_name) : int option =
    case name of
      ["srfi", s] =>
        let
          val stripped =
            if String.isPrefix ":" s andalso String.size s > 1 then
              String.extract (s, 1, NONE)
            else s
        in
          case Int.fromString stripped of
            SOME n => if Int.toString n = stripped andalso n >= 0 then SOME n else NONE
          | NONE => NONE
        end
    | _ => NONE

  fun isShareSrfiPath (libOpts : Lib.options, name : Lib.lib_name, path : string) : bool =
    case isSrfiLibName name of
      SOME _ =>
        (case name of
           ["srfi", s] =>
             let
               val ext = if #std (#dialect libOpts) = D.R6rs then ".sls" else ".sld"
               val shareBase = Option.getOpt (#shareDir libOpts, "share/rscheme")
             in
               path = OS.Path.concat (shareBase, OS.Path.concat ("srfi", s ^ ext))
             end
         | _ => false)
    | NONE => false

  fun checkLibraryAllowedWithInternalSrfi (allowSrfi : bool, sp : S.span, cfg : D.config, name : Lib.lib_name) : unit =
    if allowSrfi andalso Option.isSome (isSrfiLibName name) then ()
    else checkLibraryAllowed (sp, cfg, name)

  fun findLibraryFileWithSrfi (libOpts : Lib.options, allowSrfi : bool, name : Lib.lib_name) : string option =
    let
      val cfg = #dialect libOpts
      val std = #std cfg
      val stdOk =
        (std = D.R6rs andalso (case name of "scheme" :: _ => false | _ => true))
        orelse (std = D.R7rsSmall andalso (case name of "rnrs" :: _ => false | _ => true))
    in
      if not stdOk then NONE
      else if Lib.isLibraryAllowed (cfg, name) then
        Lib.findLibraryFile (libOpts, name)
      else if allowSrfi andalso Option.isSome (isSrfiLibName name) then
        (case name of
           ["srfi", s] =>
             let
               val ext = if std = D.R6rs then ".sls" else ".sld"
               val shareBase = Option.getOpt (#shareDir libOpts, "share/rscheme")
               val candidate = OS.Path.concat (shareBase, OS.Path.concat ("srfi", s ^ ext))
             in
               if fileReadable candidate then SOME candidate else NONE
             end
         | _ => NONE)
      else NONE
    end

  fun withExtraSrfi (libOpts : Lib.options, nameOpt : int option) : Lib.options =
    let
      val cfg = #dialect libOpts
      val baseNums = [1, 2, 6, 8, 9, 11, 13, 14, 16, 26, 27, 28, 39, 48, 69, 95, 111, 151]
      val extra = case nameOpt of SOME n => n :: baseNums | NONE => baseNums
      val merged = #srfi (#exts cfg) @ extra
      val cfg' : D.config = {
        std = #std cfg,
        phasing = #phasing cfg,
        exts = {srfi = merged, r4rsMacros = #r4rsMacros (#exts cfg)}
      }
    in
      {
        dialect = cfg',
        libDirs = #libDirs libOpts,
        shareDir = #shareDir libOpts,
        version = #version libOpts,
        littleEndian = #littleEndian libOpts,
        isWindows = #isWindows libOpts,
        builtinLibs = #builtinLibs libOpts,
        includeBuiltinDefaults = #includeBuiltinDefaults libOpts,
        defaultEnvWhenNoImport = #defaultEnvWhenNoImport libOpts
      }
    end

  fun bindingKey (nm : string, ph : int) : string =
    Int.toString ph ^ ":" ^ nm

  fun sameExportTarget (a : Ex.exported_target, b : Ex.exported_target) : bool =
    case (a, b) of
      (Ex.ExpGlobal (l1, s1, _), Ex.ExpGlobal (l2, s2, _)) => s1 = s2 andalso C.libRefEq (l1, l2)
    | (Ex.ExpPrim (n1, _), Ex.ExpPrim (n2, _)) => n1 = n2
    | (Ex.ExpCore k1, Ex.ExpCore k2) => k1 = k2
    | (Ex.ExpMacro {isVarTrans = v1, transformer = t1, ...},
       Ex.ExpMacro {isVarTrans = v2, transformer = t2, ...}) =>
        v1 = v2 andalso If.encodeCore t1 = If.encodeCore t2
    | _ => false

  fun sameImportedBinding
      (prevTgt : Ex.exported_target, prevOrigOpt : origin_key option,
       target : Ex.exported_target, origOpt : origin_key option) : bool =
    case (prevTgt, target) of
      (Ex.ExpCore k1, Ex.ExpCore k2) => k1 = k2
    | (Ex.ExpPrim (p1, _), Ex.ExpPrim (p2, _)) => p1 = p2
    | (Ex.ExpGlobal (l1, s1, _), Ex.ExpGlobal (l2, s2, _)) =>
        s1 = s2 andalso C.libRefEq (l1, l2)
    | _ =>
        case (prevOrigOpt, origOpt) of
          (SOME (l1, n1), SOME (l2, n2)) =>
            n1 = n2 andalso Lib.libNameEq (l1, l2) andalso sameExportTarget (prevTgt, target)
        | _ => sameExportTarget (prevTgt, target)

  fun filterHiddenAgainstPublic
      (publicMap : Ex.exported_target StringMap.map, hidden : Ex.exported_binding list)
      : Ex.exported_binding list =
    List.filter (fn {name, phase, target, ...} =>
      case StringMap.find (publicMap, bindingKey (name, phase)) of
        SOME pubTgt => not (sameExportTarget (pubTgt, target))
      | NONE => true) hidden

  fun collectProgGlobals (e : C.core_exp) : (C.lib_ref * int * string) list =
    let
      val seen : (C.lib_ref * int * string) StringMap.map ref = ref StringMap.empty
      fun add (lib, slot) =
        let val k = C.libRefToString lib ^ "#" ^ Int.toString slot in
          if StringMap.member (!seen, k) then ()
          else seen := StringMap.insert (!seen, k, (lib, slot, #name lib))
        end
      fun walk exp =
        case exp of
          C.Lit _ => ()
        | C.Var _ => ()
        | C.Global (lib, slot) => add (lib, slot)
        | C.SetVar (_, rhs) => walk rhs
        | C.SetGlobal (lib, slot, rhs) => (add (lib, slot); walk rhs)
        | C.Lam {clauses, ...} => List.app (fn (_, _, b) => walk b) clauses
        | C.App (f, args, _) => (walk f; List.app walk args)
        | C.If (c, t, f) => (walk c; walk t; walk f)
        | C.Begin es => List.app walk es
        | C.Let (bs, b) => (List.app (walk o #2) bs; walk b)
        | C.LetrecStar (bs, b) => (List.app (walk o #2) bs; walk b)
        | C.PrimOp (_, args, _) => List.app walk args
        | C.CallCC (f, _) => walk f
        | C.Values es => List.app walk es
        | C.CallWithValues (p, c, _) => (walk p; walk c)
        | C.DynamicWind (b, t, a, _) => (walk b; walk t; walk a)
        | C.WithExnHandler (h, t, _) => (walk h; walk t)
        | C.Raise (ex, _) => walk ex
        | C.RaiseContinuable (ex, _) => walk ex
      val () = walk e
    in
      StringMap.values (!seen)
    end

  fun substPromotedVars (promoted : (C.lib_ref * int * string) IntMap.map, exp : C.core_exp) : C.core_exp =
    let
      fun go (e : C.core_exp) : C.core_exp =
        case e of
          C.Var v =>
            (case IntMap.find (promoted, v) of
               SOME (lib, slot, _) => C.Global (lib, slot)
             | NONE => e)
        | C.SetVar (v, rhs) =>
            let val r = go rhs in
              case IntMap.find (promoted, v) of
                SOME (lib, slot, _) => C.SetGlobal (lib, slot, r)
              | NONE => C.SetVar (v, r)
            end
        | _ => C.mapChildren go e
    in
      go exp
    end

  fun mkSeq [] = C.Lit C.CVoid
    | mkSeq [e] = e
    | mkSeq es =
        let
          fun flat [] = []
            | flat (C.Begin xs :: rest) = flat xs @ flat rest
            | flat (C.Lit C.CVoid :: rest) =
                if null rest then [C.Lit C.CVoid] else flat rest
            | flat (x :: rest) = x :: flat rest
        in
          case flat es of
            [] => C.Lit C.CVoid
          | [x] => x
          | xs => C.Begin xs
        end

  fun rewriteTopProgram (promoted : (C.lib_ref * int * string) IntMap.map, prog : C.program) : C.program =
    if IntMap.isEmpty promoted then prog
    else
      let
        fun subst e = substPromotedVars (promoted, e)
        val newInit =
          case #init prog of
            C.LetrecStar (recBinds, exprSeq) =>
              let
                val unpromoted = List.filter (fn (st, _) => not (IntMap.member (promoted, st))) recBinds
              in
                if null unpromoted then
                  let
                    val setSteps = List.map (fn (st, rhs) =>
                      let val (lib, slot, _) = Option.valOf (IntMap.find (promoted, st)) in
                        C.SetGlobal (lib, slot, subst rhs)
                      end) recBinds
                  in
                    mkSeq (setSteps @ [subst exprSeq])
                  end
                else
                  let
                    val localSlots = List.map (fn (st, _) => (st, C.PrimOp ("$uninit", [], C.noSpan))) unpromoted
                    val allSteps = List.map (fn (st, rhs) =>
                      case IntMap.find (promoted, st) of
                        SOME (lib, slot, _) => C.SetGlobal (lib, slot, subst rhs)
                      | NONE => C.SetVar (st, subst rhs)) recBinds
                  in
                    C.Let (localSlots, mkSeq (allSteps @ [subst exprSeq]))
                  end
              end
          | C.Let (slots, seqExp) =>
              let
                val remaining = List.filter (fn (st, _) => not (IntMap.member (promoted, st))) slots
                val body' = subst seqExp
              in
                if null remaining then body'
                else C.Let (remaining, body')
              end
          | other => subst other
      in
        {globals = collectProgGlobals newInit, init = newInit}
      end

  fun collectTopDefinedNames (env : Ex.env, forms : Stx.stx list) : string list =
    let
      val seen : StringSet.set ref = ref StringSet.empty
      val namesRev : string list ref = ref []
      fun addName nm =
        if StringSet.member (!seen, nm) then ()
        else (seen := StringSet.add (!seen, nm); namesRev := nm :: !namesRev)

      fun extractDefineLhs (args : Stx.stx list) : unit =
        case args of
          lhs :: _ =>
            (case Stx.identName lhs of
               SOME nm => addName nm
             | NONE =>
                 case Stx.syntaxPair lhs of
                   SOME (fnId, _) =>
                     (case Stx.identName fnId of SOME nm => addName nm | NONE => ())
                 | NONE => ())
        | [] => ()

      fun extractDefineValues (args : Stx.stx list) : unit =
        case args of
          formals :: _ =>
            let
              val (req, tail) = Stx.syntaxImproperList formals
              val all = if Stx.isNull tail then req else req @ [tail]
            in
              List.app (fn id =>
                case Stx.identName id of SOME nm => addName nm | NONE => ()) all
            end
        | [] => ()

      fun walk (depth : int, s : Stx.stx) : unit =
        if depth > 64 then ()
        else
          case Stx.syntaxList s of
            SOME (kw :: args) =>
              (case Stx.identName kw of
                 SOME "begin" => List.app (fn sub => walk (depth, sub)) args
               | SOME "define" => extractDefineLhs args
               | SOME "define-values" => extractDefineValues args
               | _ =>
                   let val (s', expanded) = Ex.expand1 (env, s) handle Ex.ExpandError _ => (s, false) in
                     if expanded then walk (depth + 1, s') else ()
                   end)
          | _ => ()

      val () = List.app (fn f => walk (0, f)) forms
    in
      List.rev (!namesRev)
    end

  type lazy_compiled_unit = {
    iface : Lib.lib_iface,
    getProgram : unit -> C.program
  }

  fun initNeededUnitsLazy
      (priorUnits : lazy_compiled_unit list,
       expandDeps : StringSet.set,
       pubBindings : (Ex.exported_binding * int) list,
       depHidden : Ex.exported_binding list,
       env : Ex.env) : Ex.env =
    if null priorUnits then env
    else
      let
        val neededRef : StringSet.set ref = ref expandDeps
        fun addLibPath (lib : C.lib_ref) =
          let val p = #libPath lib in
            if not (null p) andalso p <> ["$expand"] then
              neededRef := StringSet.add (!neededRef, Lib.libNameKey p)
            else ()
          end
        fun addMacroGlobals (Ex.ExpMacro {transformer, ...}) =
              List.app (fn (lib, _, _) => addLibPath lib) (#globals transformer)
          | addMacroGlobals _ = ()
        val () = List.app (fn (b, _) => addMacroGlobals (#target b)) pubBindings
        val () = List.app (fn b => addMacroGlobals (#target b)) depHidden
        val () =
          List.app (fn (u : lazy_compiled_unit) =>
            let val uk = Lib.libNameKey (#name (#iface u)) in
              if StringSet.member (!neededRef, uk) then
                List.app (fn (depNm, _) =>
                  neededRef := StringSet.add (!neededRef, Lib.libNameKey depNm)) (#deps (#iface u))
              else ()
            end) (List.rev priorUnits)
        val needed = !neededRef
      in
        if StringSet.isEmpty needed then env
        else
          List.foldl (fn (u, e) =>
            if StringSet.member (needed, Lib.libNameKey (#name (#iface u))) then
              R6.initUnitInExpandEnv (#getProgram u (), e)
            else e) env priorUnits
      end

  fun initNeededUnitsInEnv
      (priorUnits : Lib.compiled_unit list,
       expandDeps : StringSet.set,
       pubBindings : (Ex.exported_binding * int) list,
       depHidden : Ex.exported_binding list,
       env : Ex.env) : Ex.env =
    initNeededUnitsLazy (
      List.map (fn (u : Lib.compiled_unit) => {iface = #iface u, getProgram = fn () => #program u}) priorUnits,
      expandDeps, pubBindings, depHidden, env)

  fun compileSingleLibraryUnitLazy
      (libOpts : Lib.options,
       hasLib : Lib.lib_name -> bool,
       onInclude : string -> unit,
       priorUnits : lazy_compiled_unit list,
       resolvedMap : resolved_entry StringMap.map,
       lib : Lib.library_def)
      : Lib.compiled_unit * resolved_entry * If.origin_row list =
    let
      val cfg = #dialect libOpts
      val scLib = scLibBaseFor (#name lib)
      val scLibSet = Sc.singleton scLib

      fun shiftSmallScopeDatum (base : int, d : C.const_datum) : C.const_datum =
        case d of
          C.CNull => C.CNull
        | C.CPair (C.CInt z, rest) =>
            let
              val z' =
                let val n = IntInf.toInt z in
                  if n > 0 andalso n < 1000000 then IntInf.fromInt (base + n)
                  else z
                end handle Overflow => z
            in
              C.CPair (C.CInt z', shiftSmallScopeDatum (base, rest))
            end
        | other => other

      fun shiftSmallScopeSet (base : int, ss : Sc.t) : Sc.t =
        Sc.fromList (List.map (fn s => if s > 0 andalso s < 1000000 then base + s else s)
                              (Sc.toList ss))

      fun parseScopeDatum (d : C.const_datum) : Sc.t =
        let
          fun go (C.CNull, acc) = Sc.fromList acc
            | go (C.CPair (C.CInt z, rest), acc) =
                let val s = IntInf.toInt z handle Overflow => 0 in
                  if s > 0 then go (rest, s :: acc) else go (rest, acc)
                end
            | go (_, acc) = Sc.fromList acc
        in
          go (d, [])
        end

      fun isOwnScopeSet (ss : Sc.t) : bool =
        Sc.equal (ss, scLibSet) orelse
        List.exists (fn s => s = scLib orelse (s > 0 andalso s < 1000000)) (Sc.toList ss)

      fun shiftSmallScopesInProg (base : int, {globals, init} : C.program) : C.program =
        let
          fun go (e : C.core_exp) : C.core_exp =
            case e of
              C.App (f as C.Global ({libPath = ["$expand"], ...}, 9),
                     [symArg, C.Lit scDatum, fArg, lArg, cArg], sp) =>
                C.App (f, [go symArg, C.Lit (shiftSmallScopeDatum (base, scDatum)),
                           go fArg, go lArg, go cArg], sp)
            | _ => C.mapChildren go e
        in
          {globals = globals, init = go init}
        end

      fun shiftTargetScopes (base : int, tgt : Ex.exported_target) : Ex.exported_target =
        case tgt of
          Ex.ExpMacro {id, isVarTrans, transformer, scopesUsed} =>
            let
              val scopesUsed' =
                List.map (fn ss =>
                  Sc.fromList (List.map (fn s => if s > 0 andalso s < 1000000 then base + s else s)
                                        (Sc.toList ss))) scopesUsed
            in
              Ex.ExpMacro {
                id = id,
                isVarTrans = isVarTrans,
                transformer = shiftSmallScopesInProg (base, transformer),
                scopesUsed = scopesUsed'
              }
            end
        | other => other

      val pubBindingsRev : (Ex.exported_binding * int) list ref = ref []
      val pubOriginMap : (Ex.exported_target * origin_key option) StringMap.map ref = ref StringMap.empty
      val impOrigins : origin_key StringMap.map ref = ref StringMap.empty
      val hiddenRev : (Ex.exported_binding * int) list ref = ref []
      val depsRev : (Lib.lib_name * Lib.version option) list ref = ref []
      val expandDepsRef : StringSet.set ref = ref StringSet.empty

      fun addDep (nm, ver) =
        if List.exists (fn (n, _) => Lib.libNameEq (n, nm)) (!depsRev) then ()
        else depsRev := (nm, ver) :: !depsRev

      val callerIsShareSrfi = isShareSrfiPath (libOpts, #name lib, #sourceFile lib)

      val () =
        List.app (fn imp =>
          let
            val (depName, verRef, impSp) = Lib.importSetTarget imp
            val () = checkLibraryAllowedWithInternalSrfi (callerIsShareSrfi, impSp, cfg, depName)
            val depKey = Lib.libNameKey depName
            val dep =
              case StringMap.find (resolvedMap, depKey) of
                SOME d => d
              | NONE => raise Lib.LibraryError (impSp, "library not found: " ^ Lib.libNameToString depName)
            val () =
              if Lib.versionMatches (#version dep, verRef) then ()
              else raise Lib.LibraryError (impSp, "library " ^ Lib.libNameToString depName ^ " does not match required version")
            val () = addDep (depName, #version dep)
            val () =
              if #phasing cfg = D.Implicit then
                expandDepsRef := StringSet.add (!expandDepsRef, depKey)
              else ()
            val shifted = Lib.applyImportSet (imp, #exports dep)
            val phaseShiftsSeen : int list ref = ref []
            val () =
              List.app (fn (b as {name, phase, scopes = _, target}, sh) =>
                let
                  val effPhase = phase + sh
                  val k = bindingKey (name, effPhase)
                  val origOpt =
                    case StringMap.find (#origins dep, bindingKey (#name b, phase)) of
                      SOME og => SOME og
                    | NONE => SOME (depName, #name b)
                in
                  if #phasing cfg = D.Implicit orelse sh > 0 orelse
                     (effPhase > 0 andalso (case target of Ex.ExpGlobal _ => true | _ => false))
                  then
                    expandDepsRef := StringSet.add (!expandDepsRef, depKey)
                  else ();
                  if List.exists (fn s => s = sh) (!phaseShiftsSeen) then ()
                  else phaseShiftsSeen := sh :: !phaseShiftsSeen;
                  case StringMap.find (!pubOriginMap, k) of
                    SOME (prevTgt, prevOrigOpt) =>
                      if sameImportedBinding (prevTgt, prevOrigOpt, target, origOpt) then ()
                      else raise Lib.LibraryError (impSp, "conflicting duplicate import for identifier \"" ^ name ^
                                                          "\" in library " ^ Lib.libNameToString (#name lib))
                  | NONE =>
                      (pubOriginMap := StringMap.insert (!pubOriginMap, k, (target, origOpt));
                       (case origOpt of
                          SOME og => impOrigins := StringMap.insert (!impOrigins, k, og)
                        | NONE => ());
                       pubBindingsRev := ({name = name, phase = phase, scopes = Sc.empty, target = target}, sh) :: !pubBindingsRev)
                end) shifted
          in
            List.app (fn sh =>
              List.app (fn hb => hiddenRev := (hb, sh) :: !hiddenRev) (#hiddenExports dep))
              (!phaseShiftsSeen)
          end) (#imports lib)

      val pubBindings = List.rev (!pubBindingsRev)
      val pubTargetMap : Ex.exported_target StringMap.map =
        StringMap.map #1 (!pubOriginMap)
      val depHiddenRaw =
        List.map (fn (hb, sh) =>
          {name = #name hb, phase = #phase hb + sh, scopes = #scopes hb, target = #target hb})
          (List.rev (!hiddenRev))
      val depHidden = filterHiddenAgainstPublic (pubTargetMap, depHiddenRaw)

      fun importWithShifts (env : Ex.env, bs : (Ex.exported_binding * int) list) : Ex.env =
        List.foldl (fn ((b, sh), e) => Ex.importBindings (e, [b], sh)) env bs

      val env0 = initNeededUnitsLazy (priorUnits, !expandDepsRef, pubBindings, depHidden, Ex.emptyEnv cfg)
      val env1 = importWithShifts (env0, pubBindings)
      val env2 = Ex.importBindings (env1, depHidden, 0)

      val isR6 = #isR6rs lib orelse (#std cfg = D.R6rs)
      val allowInc =
        if isR6 then false
        else StringMap.member (pubTargetMap, bindingKey ("include", 0)) orelse
             StringMap.member (pubTargetMap, bindingKey ("begin", 0))
      val allowCE =
        if isR6 then false
        else StringMap.member (pubTargetMap, bindingKey ("cond-expand", 0))
      val baseDir = dirOfFile (#sourceFile lib)
      fun hasLibForLib (nm : Lib.lib_name) : bool =
        hasLib nm orelse
        (callerIsShareSrfi andalso Option.isSome (isSrfiLibName nm) andalso
         Option.isSome (findLibraryFileWithSrfi (libOpts, true, nm)))
      val bodyForms0 =
        if isR6 then #body lib
        else preprocessBodyFormsWith (libOpts, hasLibForLib, onInclude, baseDir, allowInc, allowCE, #body lib)
      val bodyForms = List.map (fn s => Stx.addScope (s, scLib)) bodyForms0

      val () = Ex.setHasLibraryHook hasLibForLib
      val res =
        Ex.expand (env2, bodyForms)
        handle e => (Ex.setHasLibraryHook (fn _ => false); raise e)
      val () = Ex.setHasLibraryHook (fn _ => false)
      val () =
        if isR6 then
          R6.checkR6rsLibraryBodyOrder (env2, pubBindings, bodyForms, #program res)
        else ()

      val allEnvExps = Ex.exportBindings (#env res, [])
      fun findEnvExport (nm : string) : Ex.exported_binding list =
        let
          val rawMatches = List.filter (fn b =>
            #name b = nm andalso
            (isOwnScopeSet (#scopes b) orelse Sc.equal (#scopes b, Sc.empty))) allEnvExps
          val hasOwn = List.exists (fn b => isOwnScopeSet (#scopes b)) rawMatches
          val matches =
            if hasOwn then List.filter (fn b => isOwnScopeSet (#scopes b)) rawMatches
            else rawMatches
          val byPhase : (Ex.exported_binding * bool) IntMap.map ref = ref IntMap.empty
          val () =
            List.app (fn b =>
              let
                val isOwn = isOwnScopeSet (#scopes b)
                val ph = #phase b
              in
                case IntMap.find (!byPhase, ph) of
                  NONE => byPhase := IntMap.insert (!byPhase, ph, (b, isOwn))
                | SOME (_, prevOwn) =>
                    if isOwn andalso not prevOwn then
                      byPhase := IntMap.insert (!byPhase, ph, (b, true))
                    else ()
              end) matches
        in
          List.map #1 (IntMap.values (!byPhase))
        end

      fun probeDefineStamp (nm : string) : int option =
        (case Ex.expandOne (#env res, Stx.makeIdent (nm, scLibSet, S.noSpan)) of
           (C.Var st, _) => SOME st
         | _ => NONE)
        handle Ex.ExpandError _ => NONE

      val seenExtExports : StringSet.set ref = ref StringSet.empty
      val () =
        List.app (fn es =>
          let
            val (ext, sp) =
              case es of
                Lib.ExportId {name, span} => (name, span)
              | Lib.ExportRename {external, span, ...} => (external, span)
          in
            if StringSet.member (!seenExtExports, ext) then
              raise Lib.LibraryError (sp, "duplicate export identifier \"" ^ ext ^ "\" in library " ^ Lib.libNameToString (#name lib))
            else
              seenExtExports := StringSet.add (!seenExtExports, ext)
          end) (#exports lib)

      val nextSlot = ref 0
      fun allocSlot () = let val s = !nextSlot in nextSlot := s + 1; s end

      val promotedMap : (C.lib_ref * int * string) IntMap.map ref = ref IntMap.empty
      val stampByName : (C.lib_ref * int) StringMap.map ref = ref StringMap.empty
      val pubExportsRev : Ex.exported_binding list ref = ref []
      val ownHiddenRev : Ex.exported_binding list ref = ref []
      val outOrigins : origin_key StringMap.map ref = ref StringMap.empty
      val globInfosRev : Lib.exported_global_info list ref = ref []
      val exportedStampsRev : (int * string) list ref = ref []
      val hasMacroExport = ref false
      val reexportedMacro = ref false
      val rawMacroProgsRev : C.program list ref = ref []
      val seenMacroKeys : StringSet.set ref = ref StringSet.empty

      fun ensurePromotedGlobal (internal : string, stamp : int) : C.lib_ref * int =
        case IntMap.find (!promotedMap, stamp) of
          SOME (libRef, slot, _) => (libRef, slot)
        | NONE =>
            let
              val slot = allocSlot ()
              val nameKey =
                if StringMap.member (!stampByName, internal) then
                  internal ^ "#" ^ Int.toString stamp
                else internal
              val libRef : C.lib_ref = {libPath = #name lib, name = nameKey}
            in
              promotedMap := IntMap.insert (!promotedMap, stamp, (libRef, slot, nameKey));
              if not (StringMap.member (!stampByName, internal)) then
                stampByName := StringMap.insert (!stampByName, internal, (libRef, slot))
              else ();
              (libRef, slot)
            end

      val isRnrsBase = isR6 andalso Lib.libNameEq (#name lib, ["rnrs", "base"])
      val rnrsBaseDualPhaseNames = ["syntax-rules", "identifier-syntax", "...", "_", "set!"]

      val () =
        List.app (fn es =>
          let
            val (internal, external, sp) =
              case es of
                Lib.ExportId {name, span} => (name, name, span)
              | Lib.ExportRename {internal, external, span} => (internal, external, span)
          in
            case probeDefineStamp internal of
              SOME st =>
                let
                  val (libRef, slot) = ensurePromotedGlobal (internal, st)
                  val tgt = Ex.ExpGlobal (libRef, slot, internal)
                in
                  exportedStampsRev := (st, internal) :: !exportedStampsRev;
                  pubExportsRev := {name = external, phase = 0, scopes = Sc.empty, target = tgt} :: !pubExportsRev;
                  ownHiddenRev := {name = internal, phase = 0, scopes = scLibSet, target = tgt} :: !ownHiddenRev;
                  outOrigins := StringMap.insert (!outOrigins, bindingKey (external, 0), (#name lib, internal));
                  globInfosRev := {lib = libRef, slot = slot, internalName = internal, externalName = external} :: !globInfosRev
                end
            | NONE =>
                let val found = findEnvExport internal in
                  if null found then
                    raise Lib.LibraryError (sp, "library " ^ Lib.libNameToString (#name lib) ^
                                                ": exported identifier \"" ^ internal ^ "\" is not defined")
                  else
                    let
                      val (effectiveFound, extraBindings) =
                        if isRnrsBase andalso List.exists (fn s => s = external) rnrsBaseDualPhaseNames then
                          let
                            val b0Opt = List.find (fn b => #phase b = 0) found
                            val b1Opt = List.find (fn b => #phase b = 1) found
                          in
                            case b0Opt of
                              SOME b0 =>
                                if isOwnScopeSet (#scopes b0) then
                                  (List.filter (fn b => #phase b <> 1) found,
                                   [{name = #name b0, phase = 1, scopes = #scopes b0, target = #target b0}])
                                else if Option.isSome b1Opt then (found, [])
                                else (found, [{name = #name b0, phase = 1, scopes = #scopes b0, target = #target b0}])
                            | NONE =>
                                case b1Opt of
                                  SOME b1 => (found, [{name = #name b1, phase = 0, scopes = #scopes b1, target = #target b1}])
                                | NONE => (found, [])
                          end
                        else (found, [])
                    in
                      List.app (fn b =>
                        let
                          val isOwnMacro = isOwnScopeSet (#scopes b)
                          val rawTgt = #target b
                          val tgt =
                            if isOwnMacro then shiftTargetScopes (scLib, rawTgt)
                            else rawTgt
                          val ph = #phase b
                          val shiftedScs =
                            if isOwnMacro then shiftSmallScopeSet (scLib, #scopes b)
                            else scLibSet
                          val _ =
                            case rawTgt of
                              Ex.ExpMacro {transformer, ...} =>
                                 (hasMacroExport := true;
                                  if isOwnMacro then
                                    let val mk = Int.toString ph ^ ":" ^ Sc.encode (#scopes b) ^ ":" ^ #name b in
                                      if StringSet.member (!seenMacroKeys, mk) then ()
                                      else (seenMacroKeys := StringSet.add (!seenMacroKeys, mk);
                                            rawMacroProgsRev := transformer :: !rawMacroProgsRev)
                                    end
                                  else reexportedMacro := true)
                            | _ => ()
                          val og =
                            if isOwnMacro then (#name lib, internal)
                            else
                              case StringMap.find (!impOrigins, bindingKey (internal, ph)) of
                                SOME o0 => o0
                              | NONE => (#name lib, internal)
                        in
                          pubExportsRev := {name = external, phase = ph, scopes = Sc.empty, target = tgt} :: !pubExportsRev;
                          ownHiddenRev := {name = internal, phase = ph, scopes = shiftedScs, target = tgt} :: !ownHiddenRev;
                          outOrigins := StringMap.insert (!outOrigins, bindingKey (external, ph), og)
                        end) (effectiveFound @ extraBindings)
                    end
                end
          end) (#exports lib)

      fun containsStxTemplate (e : C.core_exp) : bool =
        case e of
          C.Lit _ => false
        | C.Var _ => false
        | C.Global _ => false
        | C.SetVar (_, r) => containsStxTemplate r
        | C.SetGlobal (_, _, r) => containsStxTemplate r
        | C.Lam {clauses, ...} => List.exists (fn (_, _, b) => containsStxTemplate b) clauses
        | C.App (C.Global ({libPath = ["$expand"], ...}, 9), _, _) => true
        | C.App (f, args, _) => containsStxTemplate f orelse List.exists containsStxTemplate args
        | C.If (c, t, f) => containsStxTemplate c orelse containsStxTemplate t orelse containsStxTemplate f
        | C.Begin es => List.exists containsStxTemplate es
        | C.Let (bs, b) => List.exists (containsStxTemplate o #2) bs orelse containsStxTemplate b
        | C.LetrecStar (bs, b) => List.exists (containsStxTemplate o #2) bs orelse containsStxTemplate b
        | C.PrimOp (_, args, _) => List.exists containsStxTemplate args
        | C.CallCC (f, _) => containsStxTemplate f
        | C.Values es => List.exists containsStxTemplate es
        | C.CallWithValues (p, c, _) => containsStxTemplate p orelse containsStxTemplate c
        | C.DynamicWind (b, t, a, _) => containsStxTemplate b orelse containsStxTemplate t orelse containsStxTemplate a
        | C.WithExnHandler (h, t, _) => containsStxTemplate h orelse containsStxTemplate t
        | C.Raise (ex, _) => containsStxTemplate ex
        | C.RaiseContinuable (ex, _) => containsStxTemplate ex

      val hasBodyStx = containsStxTemplate (#init (#program res))
      val needsDepHidden = ref (!reexportedMacro)

      val () =
        if not (!hasMacroExport) andalso not hasBodyStx then
          ownHiddenRev := []
        else
          let
            val topDefStamps : unit IntMap.map =
              case #init (#program res) of
                C.LetrecStar (recBinds, _) =>
                  List.foldl (fn ((st, _), m) => IntMap.insert (m, st, ())) IntMap.empty recBinds
              | C.Let (slots, _) =>
                  List.foldl (fn ((st, _), m) => IntMap.insert (m, st, ())) IntMap.empty slots
              | _ => IntMap.empty

            val allDefNames = collectTopDefinedNames (#env res, bodyForms)
            val () =
              List.app (fn nm =>
                if StringMap.member (!stampByName, nm) then ()
                else
                  case probeDefineStamp nm of
                    SOME st =>
                      let
                        val (libRef, slot) = ensurePromotedGlobal (nm, st)
                        val tgt = Ex.ExpGlobal (libRef, slot, nm)
                      in
                        ownHiddenRev := {name = nm, phase = 0, scopes = scLibSet, target = tgt} :: !ownHiddenRev
                      end
                  | NONE => ()) allDefNames

            fun findOwnMacroRef (nm : string, scs : Sc.t) : Ex.exported_binding option =
              let
                val best : (Ex.exported_binding * int) option ref = ref NONE
                val () =
                  List.app (fn b =>
                    if #name b = nm andalso isOwnScopeSet (#scopes b) andalso Sc.isSubset (#scopes b, scs) then
                      case #target b of
                        Ex.ExpMacro _ =>
                          let val sz = List.length (Sc.toList (#scopes b)) in
                            case !best of
                              NONE => best := SOME (b, sz)
                            | SOME (_, prevSz) => if sz > prevSz then best := SOME (b, sz) else ()
                          end
                      | _ => ()
                    else ()) allEnvExps
              in
                Option.map #1 (!best)
              end

            val macroRefSyms : StringSet.set ref = ref StringSet.empty

            fun collectDatumSyms (d : C.const_datum) : unit =
              case d of
                C.CSym s => macroRefSyms := StringSet.add (!macroRefSyms, s)
              | C.CPair (a, b) => (collectDatumSyms a; collectDatumSyms b)
              | C.CVec v => Vector.app collectDatumSyms v
              | C.CGraph {nodes, ...} =>
                  Vector.app (fn C.GAtom a => collectDatumSyms a | _ => ()) nodes
              | _ => ()

            fun extractStxRefs (prog : C.program) : (string * Sc.t) list =
              let
                val refsRev : (string * Sc.t) list ref = ref []
                fun go (e : C.core_exp) : C.core_exp =
                  (case e of
                     C.Lit d => collectDatumSyms d
                   | C.App (C.Global ({libPath = ["$expand"], ...}, 9),
                            [C.Lit (C.CSym nm), C.Lit scDatum, _, _, _], _) =>
                       (macroRefSyms := StringSet.add (!macroRefSyms, nm);
                        refsRev := (nm, parseScopeDatum scDatum) :: !refsRev)
                   | _ => ();
                   C.mapChildren go e)
                val _ = go (#init prog)
              in
                List.rev (!refsRev)
              end

            fun scanMacroWorklist [] = ()
              | scanMacroWorklist (prog :: rest) =
                  let
                    val newProgsRev : C.program list ref = ref []
                    val refs = extractStxRefs prog
                    val () =
                      List.app (fn (nm, unshiftedScs) =>
                        case findOwnMacroRef (nm, unshiftedScs) of
                          SOME b =>
                            let
                              val mk = Int.toString (#phase b) ^ ":" ^ Sc.encode (#scopes b) ^ ":" ^ #name b
                            in
                              if StringSet.member (!seenMacroKeys, mk) then ()
                              else
                                (seenMacroKeys := StringSet.add (!seenMacroKeys, mk);
                                 ownHiddenRev := {
                                   name = #name b,
                                   phase = #phase b,
                                   scopes = shiftSmallScopeSet (scLib, #scopes b),
                                   target = shiftTargetScopes (scLib, #target b)
                                 } :: !ownHiddenRev;
                                 case #target b of
                                   Ex.ExpMacro {transformer, ...} =>
                                     newProgsRev := transformer :: !newProgsRev
                                 | _ => ())
                            end
                        | NONE =>
                            let
                              val stOpt =
                                (case Ex.expandOne (#env res, Stx.makeIdent (nm, unshiftedScs, S.noSpan)) of
                                   (C.Var st, _) =>
                                     if IntMap.member (topDefStamps, st) then SOME st else NONE
                                 | _ => NONE)
                                handle Ex.ExpandError _ => NONE
                            in
                              case stOpt of
                                SOME st =>
                                  let
                                    val (libRef, slot) = ensurePromotedGlobal (nm, st)
                                    val shiftedScs = shiftSmallScopeSet (scLib, unshiftedScs)
                                    val tgt = Ex.ExpGlobal (libRef, slot, nm)
                                  in
                                    ownHiddenRev := {
                                      name = nm,
                                      phase = 0,
                                      scopes = shiftedScs,
                                      target = tgt
                                    } :: !ownHiddenRev
                                  end
                              | NONE => ()
                            end) refs
                  in
                    scanMacroWorklist (List.rev (!newProgsRev) @ rest)
                  end

            val startWork =
              if hasBodyStx then #program res :: List.rev (!rawMacroProgsRev)
              else List.rev (!rawMacroProgsRev)
            val () = scanMacroWorklist startWork
            val refSyms = !macroRefSyms
            val () =
              List.app (fn (b, sh) =>
                if StringSet.member (refSyms, #name b) then
                  (case #target b of
                     Ex.ExpMacro _ => needsDepHidden := true
                   | _ => ();
                   ownHiddenRev := {
                     name = #name b,
                     phase = #phase b + sh,
                     scopes = scLibSet,
                     target = #target b
                   } :: !ownHiddenRev)
                else ()) pubBindings
          in
            ()
          end

      val () =
        if isR6 then
          R6.checkR6rsImmutability {
            isLibrary = true,
            libName = #name lib,
            span = #span lib,
            exportedStamps = !exportedStampsRev,
            rawProg = #program res,
            exports = #exports res
          }
        else ()

      val unitProg = rewriteTopProgram (!promotedMap, #program res)
      val () = CL.checkPhase CL.Raw unitProg

      val allHiddenRaw =
        if not (!hasMacroExport) andalso not hasBodyStx then []
        else List.rev (!ownHiddenRev) @ (if !needsDepHidden then depHiddenRaw else [])
      val hiddenSeen : StringSet.set ref = ref StringSet.empty
      val allHidden =
        List.filter (fn {name, phase, scopes, ...} =>
          let val k = Int.toString phase ^ ":" ^ Sc.encode scopes ^ ":" ^ name in
            if StringSet.member (!hiddenSeen, k) then false
            else (hiddenSeen := StringSet.add (!hiddenSeen, k); true)
          end) allHiddenRaw

      val pubExports = List.rev (!pubExportsRev)
      val iface : Lib.lib_iface = {
        name = #name lib,
        version = #version lib,
        std = #std cfg,
        phasing = #phasing cfg,
        deps = List.rev (!depsRev),
        exports = pubExports,
        hiddenExports = allHidden,
        globals = List.rev (!globInfosRev),
        isR6rs = #isR6rs lib
      }
      val unit : Lib.compiled_unit = {iface = iface, program = unitProg}
      val entry : resolved_entry = {
        name = #name lib,
        version = #version lib,
        exports = pubExports,
        hiddenExports = allHidden,
        origins = !outOrigins
      }
      val originRows = StringMap.toList (!outOrigins)
    in
      (unit, entry, originRows)
    end

  datatype unit_code_loc =
      LocFile of string
    | LocBytes of string
    | LocStore of {config : string, key : string}

  fun stdlibSubdirFor (tgt : string, optLvl : int) : string =
    if optLvl >= 2 then tgt ^ "-O2" else tgt

  fun isStdlibCodeSettings {whole : bool} : bool =
    if whole andalso !Pass.level >= 2 then false
    else
      (!Pass.level = 1 orelse !Pass.level = 2)
      andalso not (Option.isSome (!Pass.fuel))
      andalso not (Option.isSome (!Pass.only))
      andalso null (!Pass.also)
      andalso !Target.intBits = 63
      andalso null (MidOptions.settings ())
      (* --native makes its code of the units compiled here (MidNative) *)
      andalso not (!CompilerSettings.native)

  fun unitCodeDigest (coreHash : string, impDigest : string, meta : If.code_meta) : string =
    Pickle.hash (coreHash ^ "\000" ^ impDigest ^ "\000" ^ If.encodeCodeMeta meta)

  fun readLayerUnitPaths (dir : string) : string list =
    let
      val manifest = pathJoin (dir, "units")
      val content = readFile manifest
        handle IO.Io {name, ...} => raise Error ("cannot read support layer manifest " ^ name)
      val lines =
        List.mapPartial (fn l =>
          let val t = Ascii.trimWith Char.isSpace l in
            if t = "" then NONE else SOME t
          end) (String.fields (fn c => c = #"\n") content)
      fun resolve raw =
        if fileExists raw then raw
        else
          let val base = pathJoin (dir, OS.Path.file raw) in
            if fileExists base then base
            else
              let val rel = if OS.Path.isAbsolute raw then raw else pathJoin (dir, raw) in
                if fileExists rel then rel else base
              end
          end
    in
      List.map resolve lines
    end

  fun fastAbiLayerDigest (dir : string) : string =
    let
      val paths = readLayerUnitPaths dir
      fun row p =
        let
          val head = Byte.bytesToString (FileIo.readPrefixBytes (256, p))
          val (fp, self, _) = UnitFile.namedOf head
          val sz = LargeInt.toString (Position.toLarge (OS.FileSys.fileSize p))
        in
          Int.toString fp ^ ":" ^ self ^ ":" ^ sz
        end
        handle UnitFile.Bad _ => Pickle.hash (bytesOf p)
             | Subscript => Pickle.hash (bytesOf p)
    in
      Pickle.hash (String.concatWith "\n" (List.map row paths))
    end

  fun loadAbiLayerFiltered (dir : string, substr : string) : ScmSupportAbi.layer =
    let
      val paths = readLayerUnitPaths dir
      val matched = List.filter (fn p => String.isSubstring substr (OS.Path.file p)) paths
    in
      if null matched then ScmSupportAbi.loadDir dir
      else ScmSupportAbi.loadFiles matched
    end

  val r6IoClosureNames : Lib.lib_name list = [
    ["rnrs", "records", "procedural"],
    ["rnrs", "conditions"],
    ["rnrs", "exceptions"],
    ["rnrs", "base"],
    ["rnrs", "control"],
    ["rnrs", "syntax-case"],
    ["rnrs", "arithmetic", "bitwise"],
    ["rnrs", "bytevectors"],
    ["rnrs", "unicode"],
    ["rnrs", "io", "ports"],
    ["rnrs", "io", "simple"]
  ]

  fun scmOptOptionsForLevel () : ScmOpt.options =
    if !Pass.level = 0 then
      {fixLetrec = true,
       assignConv = true,
       foldConstants = false,
       fuseCallWithValues = false,
       specializePrims = false,
       betaReduce = false,
       analyzeContFree = true,
       knownGlobals = []}
    else
      ScmOpt.defaultOptions

  fun buildEvalImportedProcsFor
      (evalLayer : ScmSupportAbi.layer, alreadyOwnedBoot : StringSet.set, prog : C.program)
      : ScmToMid.imported_proc list =
    let
      val seen : unit StringMap.map ref = ref StringMap.empty
      fun step ((lib, slot, _), acc) =
        if #libPath lib = ["$boot"]
           andalso not (StringSet.member (alreadyOwnedBoot, C.libRefToString lib ^ "#" ^ Int.toString slot))
        then
          case findEvalBridge (#name lib) of
            NONE => acc
          | SOME (nm, bridgeSlot, symName) =>
              if StringMap.member (!seen, nm) then acc
              else
                let
                  val () = seen := StringMap.insert (!seen, nm, ())
                  val key =
                    case ScmSupportAbi.find (evalLayer, symName) of
                      SOME s => #key s
                    | NONE => raise Error ("eval support layer missing symbol: " ^ symName)
                  val ip : ScmToMid.imported_proc = {
                    lib = evalBridgeLib,
                    slot = bridgeSlot,
                    cpsKey = key,
                    directKey = SOME key,
                    arity = C.Fixed 0,
                    contFree = true,
                    total = true
                  }
                in
                  ip :: acc
                end
        else acc
    in
      List.rev (List.foldl step [] (#globals prog))
    end

  fun buildEvalImportedProcs (evalLayer : ScmSupportAbi.layer, prog : C.program) : ScmToMid.imported_proc list =
    buildEvalImportedProcsFor (evalLayer, StringSet.empty, prog)

  fun compileProgramUnitsWithStore
      {opts : O.options, progName : string, libOpts : Lib.options,
       mainFile : string, combinedSrc : string,
       needLinkedCore : bool, needUnitCode : bool}
      : {units : Lib.compiled_unit list,
         mainProgram : C.program,
         linkedProgram : C.program,
         unitInfo : (Lib.lib_name * string * string * unit_code_loc) list,
         allProcs : ScmToMid.exported_proc list,
         allGlobals : ScmToMid.exported_global list,
         alreadyOwnedBoot : StringSet.set,
         anyEvalReachable : bool} =
    let
      val cfg = #dialect libOpts
      val shareRoot = findShareDir (opts, progName)
      val shareCanon = St.canonDir shareRoot
      val rootFile = case #files opts of f :: _ => f | [] => mainFile
      val {storeDir = storeDirOpt, readLayers} =
        StoreCli.resolvePaths {
          storeFor = St.storeFor,
          store = #store opts,
          noStore = #noStore opts,
          layers = #layers opts,
          snapshot = #snapshot opts,
          whole = #whole opts,
          root = rootFile
        }
      val unitConfig = St.unitConfiguration opts
      val unitSettings = St.unitSettings opts
      val layerBaseConfigOpt =
        if null (#libDirs opts) orelse null readLayers then NONE
        else SOME (St.unitConfigurationNoLibDirs opts)
      val statMemo = Option.map (fn d => UnitStore.memoAt (d, unitConfig)) storeDirOpt
      val showUnits = #showUnits opts
      val verify = #verifyStore opts
      val useWhole = #whole opts
      val defaultCode = isStdlibCodeSettings {whole = useWhole}
      val stdlibDirOpt = if useWhole then NONE else findStdlibDir (opts, progName)
      val target = !CompilerSettings.target
      val () = if needUnitCode then StoreCli.setTargetOpcodes target else ()
      val codeFp = if needUnitCode then MidPipeline.fingerprint () else 0

      fun say (unitName : string, status : string) : unit =
        if showUnits then eprint ("rscheme: unit " ^ unitName ^ ": " ^ status ^ "\n") else ()

      fun isShareLibPath (p : string) : bool =
        shareCanon <> "" andalso String.isPrefix (shareCanon ^ "/") (St.canonDir p)

      fun unitIdentityFor (libName : Lib.lib_name) : string =
        "scm:" ^ D.stdName (#std cfg) ^ ":" ^ St.phasingString (#phasing cfg) ^ ":" ^ Lib.libNameToString libName

      fun unitStemFor (libName : Lib.lib_name) : string =
        let
          fun clean s =
            String.translate (fn c =>
              if Char.isAlphaNum c orelse c = #"-" orelse c = #"_" then String.str c
              else "_") s
        in
          clean (D.stdName (#std cfg)) ^ "_" ^ St.phasingString (#phasing cfg) ^ "_" ^
          String.concatWith "_" (List.map clean libName)
        end

      fun rbuHeaderMatches (expectedFp : int, expectedId : string, path : string) : bool =
        let
          val head = Byte.bytesToString (FileIo.readPrefixBytes (512, path))
          val (fp, self, _) = UnitFile.namedOf head
        in
          fp = expectedFp andalso self = expectedId
        end
        handle UnitFile.Bad _ => false | IO.Io _ => false | Subscript => false

      val supRoot = if needUnitCode then findSupportDir (opts, progName) else ""
      val lazySupport : ScmSupportAbi.layer option ref = ref NONE
      val lazySupportDigest : string option ref = ref NONE
      fun getSupportDigest () : string =
        case !lazySupportDigest of
          SOME d => d
        | NONE =>
            let val d = fastAbiLayerDigest (pathJoin (supRoot, target)) in
              lazySupportDigest := SOME d;
              d
            end
      fun getSupportLayer () : ScmSupportAbi.layer =
        case !lazySupport of
          SOME s => s
        | NONE =>
            let val s = loadAbiLayerFiltered (pathJoin (supRoot, target), "scm_support") in
              lazySupport := SOME s;
              s
            end

      val lazyEvalDir : (string option) option ref = ref NONE
      val lazyEvalDigest : string option ref = ref NONE
      val lazyEvalLayer : ScmSupportAbi.layer option ref = ref NONE
      fun resolveEvalDir (required : bool) : string option =
        case !lazyEvalDir of
          SOME dOpt =>
            if required andalso not (Option.isSome dOpt) then
              raise Error "program references eval/load but eval support layer (bin/rscheme.eval.layer) is not available"
            else dOpt
        | NONE =>
            (case findEvalSupportDir (opts, progName) of
               SOME evalRoot =>
                 let val evalDir = pathJoin (evalRoot, target) in
                   if fileExists (pathJoin (evalDir, "units")) then
                     (lazyEvalDir := SOME (SOME evalDir); SOME evalDir)
                   else if required then
                     raise Error ("program references eval/load but eval support layer not found at " ^ evalDir)
                   else (lazyEvalDir := SOME NONE; NONE)
                 end
             | NONE =>
                 if required then
                   raise Error "program references eval/load but eval support layer (bin/rscheme.eval.layer) is not available"
                 else (lazyEvalDir := SOME NONE; NONE))
      fun getEvalDigest (required : bool) : string =
        case !lazyEvalDigest of
          SOME d => d
        | NONE =>
            (case resolveEvalDir required of
               SOME evalDir =>
                 let val d = fastAbiLayerDigest evalDir in
                   lazyEvalDigest := SOME d;
                   d
                 end
             | NONE => (lazyEvalDigest := SOME "none"; "none"))
      fun getEvalLayer (required : bool) : ScmSupportAbi.layer option =
        case !lazyEvalLayer of
          SOME l => SOME l
        | NONE =>
            (case resolveEvalDir required of
               SOME evalDir =>
                 let val el = loadAbiLayerFiltered (evalDir, "scm_eval_bridge") in
                   lazyEvalLayer := SOME el;
                   SOME el
                 end
             | NONE => NONE)

      val fileHashes : string StringMap.map ref = ref StringMap.empty

      fun hashOfFile (path : string) : string =
        case StringMap.find (!fileHashes, path) of
          SOME h => h
        | NONE =>
            let
              val h =
                case statMemo of
                  SOME m => UnitStore.hashBy m (path, "rscheme", fn () => readFile path, Pickle.hash)
                | NONE => Pickle.hash (readFile path)
            in
              fileHashes := StringMap.insert (!fileHashes, path, h);
              h
            end

      fun incUsageKey (libSourceFile : string, incPath : string) : string =
        let val cp = St.canonDir incPath in
          if shareCanon <> "" andalso String.isPrefix (shareCanon ^ "/") cp then
            "$share/" ^ String.extract (cp, String.size shareCanon + 1, NONE)
          else if libSourceFile <> "" andalso not (String.isPrefix "<" libSourceFile) then
            let val libDir = St.canonDir (dirOfFile libSourceFile) in
              if libDir <> "" andalso String.isPrefix (libDir ^ "/") cp then
                "$lib/" ^ String.extract (cp, String.size libDir + 1, NONE)
              else cp
            end
          else cp
        end

      fun resolveIncUsagePath (libSourceFile : string, uk : string) : string =
        if String.isPrefix "$share/" uk then
          pathJoin (shareRoot, String.extract (uk, 7, NONE))
        else if String.isPrefix "$lib/" uk then
          pathJoin (dirOfFile libSourceFile, String.extract (uk, 5, NONE))
        else uk

      fun lookupInStore (k : string, holdsFn : St.head -> UnitStore.verdict)
          : (St.head, St.sections) UnitStore.found option =
        if useWhole then NONE
        else
          let
            fun tryBaseLayers (res : (St.head, St.sections) UnitStore.found) =
              case (res, layerBaseConfigOpt) of
                (UnitStore.Missed _, SOME baseCfg) =>
                  (case St.findIn {layers = readLayers, config = baseCfg, key = k, holds = holdsFn} of
                     UnitStore.Found (e, sum) => UnitStore.FoundBehind (e, sum)
                   | other => other)
              | _ => res
          in
            case storeDirOpt of
              SOME dir =>
                SOME (tryBaseLayers (
                  if verify then St.findVerify {overlay = SOME dir, layers = readLayers, config = unitConfig, key = k, holds = holdsFn}
                  else St.find {overlay = dir, layers = readLayers, config = unitConfig, key = k, holds = holdsFn}))
            | NONE =>
                if null readLayers then NONE
                else SOME (tryBaseLayers (
                  if verify then St.findVerify {overlay = NONE, layers = readLayers, config = unitConfig, key = k, holds = holdsFn}
                  else St.findIn {layers = readLayers, config = unitConfig, key = k, holds = holdsFn}))
          end

      fun keepInStore (k : string, usages : St.usage list, priorStr : string,
                       ifaceBytes : string, coreBytes : string) : string =
        let
          val sections : St.sections = {
            iface = ifaceBytes,
            parts = fn 0 => coreBytes | _ => "",
            count = 1
          }
        in
          case storeDirOpt of
            SOME dir =>
              St.store {
                dir = dir,
                settings = unitSettings,
                config = unitConfig,
                key = k,
                entry = {
                  head = {usages = usages, exports = Pickle.hash ifaceBytes, level = St.lintLevel (), prior = priorStr},
                  sections = sections
                }
              }
          | NONE =>
              Pickle.hash (String.concatWith "\000" [ifaceBytes, coreBytes])
        end

      (* Parse main program *)
      val () =
        if mainFile <> "" andalso not (String.isPrefix "<" mainFile) andalso fileReadable mainFile then
          ignore (hashOfFile mainFile)
        else ()
      val progDef = Lib.parseProgram (libOpts, mainFile, combinedSrc)
      val inlineLibs = #libraries progDef
      val inlineNames = List.map #name inlineLibs

      fun hasLib (nm : Lib.lib_name) : bool =
        Lib.libraryExists (libOpts, inlineNames, nm)

      val inlineMap : Lib.library_def StringMap.map =
        List.foldl (fn (lib, m) =>
          let val k = Lib.libNameKey (#name lib) in
            if StringMap.member (m, k) then
              raise Lib.LibraryError (#span lib, "duplicate library definition: " ^ Lib.libNameToString (#name lib))
            else
              StringMap.insert (m, k, lib)
          end) StringMap.empty inlineLibs

      val explicitBuiltinMap : resolved_entry StringMap.map =
        List.foldl (fn (b : Lib.builtin_lib, m) =>
          let
            val k = Lib.libNameKey (#name b)
            val entry : resolved_entry = {
              name = #name b,
              version = #version b,
              exports = #exports b,
              hiddenExports = [],
              origins = StringMap.empty
            }
          in
            if StringMap.member (m, k) then m
            else StringMap.insert (m, k, entry)
          end) StringMap.empty (#builtinLibs libOpts)

      val defaultBuiltinMap : resolved_entry StringMap.map =
        List.foldl (fn (b : Lib.builtin_lib, m) =>
          let
            val k = Lib.libNameKey (#name b)
            val entry : resolved_entry = {
              name = #name b,
              version = #version b,
              exports = #exports b,
              hiddenExports = [],
              origins = StringMap.empty
            }
          in
            if StringMap.member (m, k) then m
            else StringMap.insert (m, k, entry)
          end) StringMap.empty (defaultBuiltinLibs libOpts)

      datatype lib_node =
          NodeBuiltin of resolved_entry
        | NodeInline of {
            lib : Lib.library_def,
            deps : Lib.lib_name list,
            sourceHashes : (string * string) list
          }
        | NodeDisk of {
            name : Lib.lib_name,
            path : string,
            deps : Lib.lib_name list,
            version : Lib.version option,
            sourceHashes : (string * string) list,
            libDef : Lib.library_def option ref,
            declUsages : St.usage list,
            peeked : (St.entry * string * If.t) option,
            peekedStdlib : (string * If.stdlib_meta) option
          }

      val nodesRef : lib_node StringMap.map ref = ref StringMap.empty
      val parsedFilesCache : Lib.library_def list StringMap.map ref = ref StringMap.empty

      fun getFileLibrariesWithSrfi (allowSrfi : bool, libNameOpt : Lib.lib_name option, path : string)
          : Lib.library_def list =
        let val ck = (if allowSrfi then "1:" else "0:") ^ path in
          case StringMap.find (!parsedFilesCache, ck) of
            SOME libs => libs
          | NONE =>
              let
                val parseOpts =
                  if allowSrfi then
                    withExtraSrfi (libOpts, Option.mapPartial isSrfiLibName libNameOpt)
                  else libOpts
                val libs = Lib.parseFileLibraries (parseOpts, path)
              in
                parsedFilesCache := StringMap.insert (!parsedFilesCache, ck, libs);
                libs
              end
        end

      fun getFileLibraries (path : string) : Lib.library_def list =
        getFileLibrariesWithSrfi (false, NONE, path)

      fun scanDeclUsagesForPath (path : string) : St.usage list =
        if #std cfg <> D.R7rsSmall then []
        else
          let
            val acc : St.usage list ref = ref []
            val seen : StringSet.set ref = ref StringSet.empty
            fun addUsage (uk, uv) =
              if StringSet.member (!seen, uk) then ()
              else (seen := StringSet.add (!seen, uk); acc := (uk, uv) :: !acc)
            fun recordInc p =
              addUsage ("inc " ^ incUsageKey (path, p), hashOfFile p)
            fun recordReq (Lib.FeatLib nm) =
                  addUsage ("haslib " ^ Lib.libNameKey nm, if hasLib nm then "1" else "0")
              | recordReq (Lib.FeatAnd rs) = List.app recordReq rs
              | recordReq (Lib.FeatOr rs) = List.app recordReq rs
              | recordReq (Lib.FeatNot r) = recordReq r
              | recordReq _ = ()
            fun evalReqTracked req =
              (recordReq req; Lib.evalFeatureReq libOpts hasLib req)
            fun scanDecl (incStack, curDir, d) =
              case Stx.syntaxList d of
                SOME (kwS :: args) =>
                  (case Stx.identName kwS of
                     SOME "include" =>
                       List.app (fn a =>
                         case Stx.syntaxToDatum a of
                           Da.DStr fname =>
                             recordInc (resolveIncludePath (libOpts, curDir, Stx.syntaxSourceSpan a, fname))
                         | _ => ()) args
                   | SOME "include-ci" =>
                       List.app (fn a =>
                         case Stx.syntaxToDatum a of
                           Da.DStr fname =>
                             recordInc (resolveIncludePath (libOpts, curDir, Stx.syntaxSourceSpan a, fname))
                         | _ => ()) args
                   | SOME "include-library-declarations" =>
                       List.app (fn a =>
                         case Stx.syntaxToDatum a of
                           Da.DStr fname =>
                             let
                               val p = resolveIncludePath (libOpts, curDir, Stx.syntaxSourceSpan a, fname)
                             in
                               recordInc p;
                               if List.exists (fn x => x = p) incStack then ()
                               else
                                 let
                                   val subDecls = readSpannedFileWith (cfg, Stx.syntaxSourceSpan a, p, false)
                                   val subDir = dirOfFile p
                                 in
                                   List.app (fn sd => scanDecl (p :: incStack, subDir, sd)) subDecls
                                 end
                             end
                         | _ => ()) args
                   | SOME "cond-expand" =>
                       let
                         val chosen =
                           selectCondExpandClause (libOpts, evalReqTracked, Stx.syntaxSourceSpan d, args)
                           handle Lib.LibraryError _ => []
                       in
                         List.app (fn cd => scanDecl (incStack, curDir, cd)) chosen
                       end
                   | _ => ())
              | _ => ()
            val stxs = readSpannedFileWith (cfg, S.noSpan, path, false)
            val baseDir = dirOfFile path
            val () =
              List.app (fn s =>
                case Stx.syntaxList s of
                  SOME (kw :: _ :: decls) =>
                    if Stx.identName kw = SOME "define-library" then
                      List.app (fn d => scanDecl ([], baseDir, d)) decls
                    else ()
                | _ => ()) stxs
          in
            List.rev (!acc)
          end

      fun checkPeekUsage (srcFile : string) (uk : string, uv : string) : bool =
        if String.isPrefix "inc " uk then
          let val p = resolveIncUsagePath (srcFile, String.extract (uk, 4, NONE)) in
            fileReadable p andalso hashOfFile p = uv
          end
        else if String.isPrefix "haslib " uk then
          let
            val lkey = String.extract (uk, 7, NONE)
            (* Reconstruct lib_name from len:part encoding *)
            fun parseKey s =
              let
                val n = String.size s
                fun go (i, acc) =
                  if i >= n then SOME (List.rev acc)
                  else
                    let
                      fun findColon j =
                        if j >= n then NONE
                        else if String.sub (s, j) = #":" then SOME j
                        else findColon (j + 1)
                    in
                      case findColon i of
                        NONE => NONE
                      | SOME c =>
                          case Int.fromString (String.substring (s, i, c - i)) of
                            NONE => NONE
                          | SOME len =>
                              if c + 1 + len > n then NONE
                              else go (c + 1 + len, String.substring (s, c + 1, len) :: acc)
                    end
              in
                go (0, [])
              end
          in
            case parseKey lkey of
              SOME nm => (if hasLib nm then "1" else "0") = uv
            | NONE => false
          end
        else true

      fun peekCachedDiskEntry (libName : Lib.lib_name, path : string, srcHash : string)
          : (St.entry * string * If.t) option =
        if useWhole orelse verify orelse (not (Option.isSome storeDirOpt) andalso null readLayers) then
          NONE
        else
          let
            val k = St.key (Lib.libNameKey libName, [("src", srcHash)])
            val minLvl = St.lintLevel ()
            fun peekHolds ({usages, level, ...} : St.head) : UnitStore.verdict =
              if level < minLvl then UnitStore.Refused "lower lint level"
              else if List.all (checkPeekUsage path) usages then UnitStore.Stands
              else UnitStore.Refused "include or cond-expand usage changed"
            fun tryOne (SOME (UnitStore.Found (e, sum))) =
                  (let val iface = If.decode (#iface (#sections e)) in
                     SOME (e, sum, iface)
                   end handle If.Bad _ => NONE)
              | tryOne (SOME (UnitStore.FoundBehind (e, sum))) =
                  (let val iface = If.decode (#iface (#sections e)) in
                     SOME (e, sum, iface)
                   end handle If.Bad _ => NONE)
              | tryOne _ = NONE
          in
            tryOne (lookupInStore (k, peekHolds))
          end

      fun peekStdlibDiskEntry (libName : Lib.lib_name, path : string, srcHash : string)
          : (string * If.stdlib_meta) option =
        if useWhole orelse verify orelse not (isShareLibPath path) then NONE
        else
          case stdlibDirOpt of
            NONE => NONE
          | SOME stdDir =>
              let
                val cliPath = pathJoin (stdDir, "ifaces/" ^ unitStemFor libName ^ ".cli")
              in
                if not (fileExists cliPath) then NONE
                else
                  let
                    val meta = If.decodeStdlibMeta (bytesOf cliPath)
                    val libIface = #lib (#iface meta)
                    val us = #usages meta
                    val srcOk =
                      case List.find (fn (uk, _) => uk = "src") us of
                        SOME (_, uv) => uv = srcHash
                      | NONE => false
                    val ok =
                      Lib.libNameEq (#name libIface, libName)
                      andalso #std libIface = #std cfg
                      andalso #phasing libIface = #phasing cfg
                      andalso srcOk
                      andalso List.all (fn (uk, uv) =>
                        if uk = "src" then uv = srcHash
                        else if String.isPrefix "dep " uk then true
                        else checkPeekUsage path (uk, uv)) us
                  in
                    if ok then SOME (cliPath, meta) else NONE
                  end
                  handle If.Bad _ => NONE | IO.Io _ => NONE
              end

      val visitedLibs : StringSet.set ref = ref StringSet.empty
      val rootDepNamesRev : Lib.lib_name list ref = ref []

      fun loadLib (allowInternalSrfi : bool, sp : S.span, name : Lib.lib_name) : unit =
        let
          val () = checkLibraryAllowedWithInternalSrfi (allowInternalSrfi, sp, cfg, name)
          val k = Lib.libNameKey name
        in
          if StringSet.member (!visitedLibs, k) then ()
          else
            let val () = visitedLibs := StringSet.add (!visitedLibs, k) in
              case StringMap.find (inlineMap, k) of
                SOME lib =>
                  let
                    val nextAllowSrfi = isShareSrfiPath (libOpts, #name lib, #sourceFile lib)
                    val deps = List.map (#1 o Lib.importSetTarget) (#imports lib)
                    val mainHash =
                      if mainFile <> "" andalso not (String.isPrefix "<" mainFile) andalso fileReadable mainFile then
                        hashOfFile mainFile
                      else Pickle.hash combinedSrc
                    val sHashes = [("inline:" ^ k, mainHash)]
                    val () = nodesRef := StringMap.insert (!nodesRef, k, NodeInline {lib = lib, deps = deps, sourceHashes = sHashes})
                  in
                    List.app (fn imp =>
                      let val (depNm, _, depSp) = Lib.importSetTarget imp in
                        loadLib (nextAllowSrfi, depSp, depNm)
                      end) (#imports lib)
                  end
              | NONE =>
                  case StringMap.find (explicitBuiltinMap, k) of
                    SOME entry =>
                      nodesRef := StringMap.insert (!nodesRef, k, NodeBuiltin entry)
                  | NONE =>
                      case findLibraryFileWithSrfi (libOpts, allowInternalSrfi, name) of
                        SOME path =>
                          let
                            val allowFileSrfi = allowInternalSrfi andalso isShareSrfiPath (libOpts, name, path)
                            val nextAllowSrfi = isShareSrfiPath (libOpts, name, path)
                            val srcHash = hashOfFile path
                            val sHashes = [("src", srcHash)]
                          in
                            case (if needUnitCode then peekStdlibDiskEntry (name, path, srcHash) else NONE) of
                              SOME (cliPath, smeta) =>
                                let
                                  val iface = #iface smeta
                                  val deps = List.map #1 (#deps (#lib iface))
                                  val node = NodeDisk {
                                    name = name,
                                    path = path,
                                    deps = deps,
                                    version = #version (#lib iface),
                                    sourceHashes = sHashes,
                                    libDef = ref NONE,
                                    declUsages = [],
                                    peeked = NONE,
                                    peekedStdlib = SOME (cliPath, smeta)
                                  }
                                in
                                  nodesRef := StringMap.insert (!nodesRef, k, node);
                                  List.app (fn depNm => loadLib (nextAllowSrfi, sp, depNm)) deps
                                end
                            | NONE =>
                                (case peekCachedDiskEntry (name, path, srcHash) of
                                   SOME (e, sum, iface) =>
                                     let
                                       val deps = List.map #1 (#deps (#lib iface))
                                       val node = NodeDisk {
                                         name = name,
                                         path = path,
                                         deps = deps,
                                         version = #version (#lib iface),
                                         sourceHashes = sHashes,
                                         libDef = ref NONE,
                                         declUsages = [],
                                         peeked = SOME (e, sum, iface),
                                         peekedStdlib = peekStdlibDiskEntry (name, path, srcHash)
                                       }
                                     in
                                       nodesRef := StringMap.insert (!nodesRef, k, node);
                                       List.app (fn depNm => loadLib (nextAllowSrfi, sp, depNm)) deps
                                     end
                                 | NONE =>
                                     (case peekStdlibDiskEntry (name, path, srcHash) of
                                        SOME (cliPath, smeta) =>
                                          let
                                            val iface = #iface smeta
                                            val deps = List.map #1 (#deps (#lib iface))
                                            val node = NodeDisk {
                                              name = name,
                                              path = path,
                                              deps = deps,
                                              version = #version (#lib iface),
                                              sourceHashes = sHashes,
                                              libDef = ref NONE,
                                              declUsages = [],
                                              peeked = NONE,
                                              peekedStdlib = SOME (cliPath, smeta)
                                            }
                                          in
                                            nodesRef := StringMap.insert (!nodesRef, k, node);
                                            List.app (fn depNm => loadLib (nextAllowSrfi, sp, depNm)) deps
                                          end
                                      | NONE =>
                                          let
                                            val fileLibs = getFileLibrariesWithSrfi (allowFileSrfi, SOME name, path)
                                            val lib =
                                              case List.find (fn (fl : Lib.library_def) => Lib.libNameEq (#name fl, name)) fileLibs of
                                                SOME fl => fl
                                              | NONE => raise Lib.LibraryError (sp, "file " ^ path ^ " does not define library " ^ Lib.libNameToString name)
                                            val declUsages = scanDeclUsagesForPath path
                                            val deps = List.map (#1 o Lib.importSetTarget) (#imports lib)
                                            val node = NodeDisk {
                                              name = name,
                                              path = path,
                                              deps = deps,
                                              version = #version lib,
                                              sourceHashes = sHashes,
                                              libDef = ref (SOME lib),
                                              declUsages = declUsages,
                                              peeked = NONE,
                                              peekedStdlib = NONE
                                            }
                                          in
                                            nodesRef := StringMap.insert (!nodesRef, k, node);
                                            List.app (fn imp =>
                                              let val (depNm, _, depSp) = Lib.importSetTarget imp in
                                                loadLib (nextAllowSrfi, depSp, depNm)
                                              end) (#imports lib)
                                          end))
                          end
                      | NONE =>
                          case StringMap.find (defaultBuiltinMap, k) of
                            SOME entry =>
                              nodesRef := StringMap.insert (!nodesRef, k, NodeBuiltin entry)
                          | NONE =>
                              raise Lib.LibraryError (sp, "library not found: " ^ Lib.libNameToString name)
            end
        end

      val () =
        List.app (fn imp =>
          let val (depNm, _, depSp) = Lib.importSetTarget imp in
            loadLib (false, depSp, depNm);
            rootDepNamesRev := depNm :: !rootDepNamesRev
          end) (#imports progDef)

      val () =
        List.app (fn (lib : Lib.library_def) =>
          let val k = Lib.libNameKey (#name lib) in
            if StringMap.member (!nodesRef, k) then ()
            else loadLib (false, #span lib, #name lib)
          end) inlineLibs

      (* Topological sort of non-builtin library nodes *)
      val allNodes = !nodesRef
      val stateMap : int StringMap.map ref = ref StringMap.empty
      val sortedKeysRev : string list ref = ref []

      fun formatCycle (stack : Lib.lib_name list, target : Lib.lib_name) : string =
        let
          fun takeUntil ([], acc) = List.rev acc
            | takeUntil (n :: rest, acc) =
                if Lib.libNameEq (n, target) then List.rev (n :: acc)
                else takeUntil (rest, n :: acc)
          val path = takeUntil (stack, [target])
        in
          String.concatWith " -> " (List.map Lib.libNameToString path)
        end

      fun topoVisit (sp : S.span, stack : Lib.lib_name list, name : Lib.lib_name) : unit =
        let val k = Lib.libNameKey name in
          case StringMap.find (!stateMap, k) of
            SOME 2 => ()
          | SOME 1 => raise Lib.LibraryError (sp, "circular library import: " ^ formatCycle (stack, name))
          | _ =>
              case StringMap.find (allNodes, k) of
                NONE => raise Lib.LibraryError (sp, "library not found: " ^ Lib.libNameToString name)
              | SOME (NodeBuiltin _) =>
                  stateMap := StringMap.insert (!stateMap, k, 2)
              | SOME (NodeInline {deps, ...}) =>
                  (stateMap := StringMap.insert (!stateMap, k, 1);
                   List.app (fn d => topoVisit (sp, name :: stack, d)) deps;
                   stateMap := StringMap.insert (!stateMap, k, 2);
                   sortedKeysRev := k :: !sortedKeysRev)
              | SOME (NodeDisk {deps, ...}) =>
                  (stateMap := StringMap.insert (!stateMap, k, 1);
                   List.app (fn d => topoVisit (sp, name :: stack, d)) deps;
                   stateMap := StringMap.insert (!stateMap, k, 2);
                   sortedKeysRev := k :: !sortedKeysRev)
        end

      val roots =
        let val r0 = List.rev (!rootDepNamesRev) in
          if null r0 then List.map #name inlineLibs else r0
        end
      val () = List.app (fn r => topoVisit (S.noSpan, [], r)) roots
      val sortedKeys = List.rev (!sortedKeysRev)

      (* Build or load each library unit in topological order *)
      val priorSetting = St.priorSettingFor opts
      val priorRef : string option ref = ref (SOME (St.priorStart priorSetting))
      val depFps : string StringMap.map ref = ref StringMap.empty
      val resolvedMap : resolved_entry StringMap.map ref =
        ref (StringMap.foldli (fn (k, v, m) => StringMap.insert (m, k, v)) defaultBuiltinMap explicitBuiltinMap)
      val unitsRev : Lib.compiled_unit list ref = ref []
      val lazyUnitsRev : lazy_compiled_unit list ref = ref []
      val unitDepsMap : Lib.lib_name list StringMap.map ref = ref StringMap.empty
      val unitProcsMap : ScmToMid.exported_proc list StringMap.map ref = ref StringMap.empty
      val unitGlobalsMap : ScmToMid.exported_global list StringMap.map ref = ref StringMap.empty
      val bootGlobalsMap : ScmToMid.exported_global StringMap.map ref = ref StringMap.empty
      val stdHitKeys : StringSet.set ref = ref StringSet.empty
      val unitInfoRev : (Lib.lib_name * string * string * unit_code_loc) list ref = ref []
      val anyEvalRef : bool ref = ref false
      val canWriteStore = StoreCli.memoFits {whole = useWhole} andalso Option.isSome storeDirOpt
      val canReadStore = not useWhole andalso (Option.isSome storeDirOpt orelse not (null readLayers))

      fun memoCore (decodeFn : unit -> C.program) : unit -> C.program =
        let val r : C.program option ref = ref NONE in
          fn () =>
            case !r of
              SOME p => p
            | NONE => let val p = decodeFn () in r := SOME p; p end
        end

      fun transDepKeysOf (directDeps : Lib.lib_name list) : string list =
        let
          val seen : StringSet.set ref = ref StringSet.empty
          fun visit nm =
            let val k = Lib.libNameKey nm in
              if StringSet.member (!seen, k) then ()
              else (
                seen := StringSet.add (!seen, k);
                case StringMap.find (!unitDepsMap, k) of
                  SOME ds => List.app visit ds
                | NONE => ()
              )
            end
          val () = List.app visit directDeps
        in
          List.filter (fn k => StringSet.member (!seen, k)) sortedKeys
        end

      fun currentUsageVal (srcFile : string) (uk : string, _ : string) : string =
        if String.isPrefix "dep " uk then
          let val depK = String.extract (uk, 4, NONE) in
            case StringMap.find (!depFps, depK) of
              SOME fp => fp
            | NONE => "-"
          end
        else if String.isPrefix "inc " uk then
          let val p = resolveIncUsagePath (srcFile, String.extract (uk, 4, NONE)) in
            if fileReadable p then hashOfFile p else "-missing-"
          end
        else if String.isPrefix "haslib " uk then
          if checkPeekUsage srcFile (uk, "1") then "1" else "0"
        else "?"

      fun buildOrLoadLibNode (libKey : string) : unit =
        case StringMap.find (allNodes, libKey) of
          NONE => ()
        | SOME (NodeBuiltin _) => ()
        | SOME node =>
            let
              val (libName, srcFile, sHashes, libDefOptRef, baseDeclUsages, peekedOpt, peekedStdOpt) =
                case node of
                  NodeInline {lib, sourceHashes, ...} =>
                    (#name lib, #sourceFile lib, sourceHashes, ref (SOME lib), [], NONE, NONE)
                | NodeDisk {name, path, sourceHashes, libDef, declUsages, peeked, peekedStdlib, ...} =>
                    (name, path, sourceHashes, libDef, declUsages, peeked, peekedStdlib)
                | NodeBuiltin _ => raise Error "unreachable builtin node"

              val unitLabel = Lib.libNameToString libName
              val k = St.key (libKey, sHashes)
              val priorBefore = !priorRef
              val holdsFn =
                St.holdsBy {
                  level = St.lintLevel (),
                  prior = fn () => priorBefore,
                  judge = St.differing (currentUsageVal srcFile)
                }

              val foundOpt =
                case peekedOpt of
                  SOME (e, sum, _) =>
                    (case holdsFn (#head e) of
                       UnitStore.Stands => SOME (UnitStore.Found (e, sum))
                     | UnitStore.StandsBehind => SOME (UnitStore.FoundBehind (e, sum))
                     | UnitStore.Refused _ => lookupInStore (k, holdsFn))
                | NONE => lookupInStore (k, holdsFn)

              fun stdlibCliValid (smeta : If.stdlib_meta) : bool =
                let
                  val libIface = #lib (#iface smeta)
                  val srcHash =
                    case List.find (fn (dk, _) => dk = "src") sHashes of
                      SOME (_, h) => h
                    | NONE => ""
                  val us = #usages smeta
                in
                  Lib.libNameEq (#name libIface, libName)
                  andalso #std libIface = #std cfg
                  andalso #phasing libIface = #phasing cfg
                  andalso List.all (fn (uk, uv) =>
                    if uk = "src" then uv = srcHash
                    else currentUsageVal srcFile (uk, uv) = uv) us
                end

              fun lookupStdlibCli () : (string * If.stdlib_meta) option =
                if useWhole orelse verify orelse not (isShareLibPath srcFile) then NONE
                else
                  case peekedStdOpt of
                    SOME (cliPath, smeta) =>
                      if stdlibCliValid smeta then SOME (cliPath, smeta) else NONE
                  | NONE =>
                      (case stdlibDirOpt of
                         NONE => NONE
                       | SOME stdDir =>
                           let val cliPath = pathJoin (stdDir, "ifaces/" ^ unitStemFor libName ^ ".cli") in
                             if not (fileExists cliPath) then NONE
                             else
                               let val smeta = If.decodeStdlibMeta (bytesOf cliPath) in
                                 if stdlibCliValid smeta then SOME (cliPath, smeta) else NONE
                               end
                               handle If.Bad _ => NONE | IO.Io _ => NONE
                           end)

              fun entryFromIface (iface : If.t) : resolved_entry =
                let
                  val libIface = #lib iface
                  val origMap =
                    List.foldl (fn ((ok, ov), m) => StringMap.insert (m, ok, ov))
                               StringMap.empty (#origins iface)
                in
                  {
                    name = #name libIface,
                    version = #version libIface,
                    exports = #exports libIface,
                    hiddenExports = #hiddenExports libIface,
                    origins = origMap
                  }
                end

              fun takeCachedStore (e : St.entry, sum : string) : If.t * (unit -> C.program) * string * resolved_entry * string =
                let
                  val secs = #sections e
                  val iface =
                    If.decode (#iface secs)
                    handle If.Bad msg => raise Error ("corrupt interface in store for " ^ unitLabel ^ ": " ^ msg)
                  val coreBytes = #parts secs St.corePart
                  val coreHash = Pickle.hash coreBytes
                  val getProg = memoCore (fn () =>
                    let
                      val p = If.decodeCore coreBytes
                        handle If.Bad msg => raise Error ("corrupt ScmCore in store for " ^ unitLabel ^ ": " ^ msg)
                    in
                      if Pass.linting' 2 then CL.checkPhase CL.Raw p else ();
                      p
                    end)
                  val fp = If.fingerprint iface
                  val rEntry = entryFromIface iface
                in
                  depFps := StringMap.insert (!depFps, libKey, fp);
                  priorRef := Option.map (fn p => St.priorNext (p, (libKey, k, sum))) priorBefore;
                  (iface, getProg, coreHash, rEntry, fp)
                end

              fun takeCachedStdlib (cliPath : string, smeta : If.stdlib_meta) : If.t * (unit -> C.program) * string * resolved_entry * string =
                let
                  val iface = #iface smeta
                  val coreHash = #coreHash smeta
                  val getProg = memoCore (fn () =>
                    let
                      val hdr = If.decodeStdlibHeader (bytesOf cliPath)
                        handle If.Bad msg => raise Error ("corrupt stdlib .cli " ^ cliPath ^ ": " ^ msg)
                             | IO.Io _ => raise Error ("missing stdlib .cli " ^ cliPath)
                      val p = If.decodeCore (#coreBytes hdr)
                        handle If.Bad msg => raise Error ("corrupt ScmCore in stdlib .cli for " ^ unitLabel ^ ": " ^ msg)
                    in
                      if Pass.linting' 2 then CL.checkPhase CL.Raw p else ();
                      p
                    end)
                  val fp = If.fingerprint iface
                  val rEntry = entryFromIface iface
                in
                  depFps := StringMap.insert (!depFps, libKey, fp);
                  priorRef := Option.map (fn p => St.priorNext (p, (libKey, k, fp))) priorBefore;
                  (iface, getProg, coreHash, rEntry, fp)
                end

              fun getLibDef () : Lib.library_def =
                case !libDefOptRef of
                  SOME l => l
                | NONE =>
                    let
                      val allowFileSrfi =
                        Option.isSome (isSrfiLibName libName) andalso
                        not (Lib.isLibraryAllowed (cfg, libName)) andalso
                        isShareSrfiPath (libOpts, libName, srcFile)
                      val fileLibs = getFileLibrariesWithSrfi (allowFileSrfi, SOME libName, srcFile)
                      val l =
                        case List.find (fn (fl : Lib.library_def) => Lib.libNameEq (#name fl, libName)) fileLibs of
                          SOME fl => fl
                        | NONE => raise Error ("file " ^ srcFile ^ " no longer defines " ^ unitLabel)
                    in
                      libDefOptRef := SOME l;
                      l
                    end

              fun compileFreshUnit (storedOpt : (St.entry * string) option)
                  : If.t * (unit -> C.program) * string * resolved_entry * string * bool =
                let
                  val lib = getLibDef ()
                  val extraUsages : St.usage list ref = ref baseDeclUsages
                  val extraSeen : StringSet.set ref =
                    ref (List.foldl (fn ((uk, _), s) => StringSet.add (s, uk)) StringSet.empty baseDeclUsages)
                  fun addExtra (uk, uv) =
                    if StringSet.member (!extraSeen, uk) then ()
                    else (extraSeen := StringSet.add (!extraSeen, uk); extraUsages := (uk, uv) :: !extraUsages)
                  fun onInc p = addExtra ("inc " ^ incUsageKey (srcFile, p), hashOfFile p)
                  fun hasLibTracked nm =
                    let val ok = hasLib nm in
                      addExtra ("haslib " ^ Lib.libNameKey nm, if ok then "1" else "0");
                      ok
                    end

                  val (cUnit, rEntry, originRows) =
                    compileSingleLibraryUnitLazy (libOpts, hasLibTracked, onInc, List.rev (!lazyUnitsRev), !resolvedMap, lib)

                  val libIface = #iface cUnit
                  val depUsageList =
                    List.map (fn (depNm, _) =>
                      let val dk = Lib.libNameKey depNm in
                        ("dep " ^ dk, Option.getOpt (StringMap.find (!depFps, dk), "-"))
                      end) (#deps libIface)
                  val depFpRows =
                    List.map (fn (depNm, _) =>
                      let val dk = Lib.libNameKey depNm in
                        (depNm, Option.getOpt (StringMap.find (!depFps, dk), ""))
                      end) (#deps libIface)
                  val allUsages =
                    sortBy (fn ((a, _), (b, _)) => String.compare (a, b)) (depUsageList @ !extraUsages)
                  val evalReach = isEvalReachableProg (#program cUnit)
                  val ifaceRec : If.t = {
                    lib = libIface,
                    evalReachable = evalReach,
                    depFingerprints = depFpRows,
                    origins = sortBy (fn ((a, _), (b, _)) => String.compare (a, b)) originRows,
                    exportedProcs = [],
                    exportedGlobals = []
                  }
                  val ifaceBytes = If.encode ifaceRec
                  val coreBytes = If.encodeCore (#program cUnit)
                  val () =
                    case (verify, storedOpt) of
                      (true, SOME (e, _)) =>
                        let
                          val secs = #sections e
                          val oldCore = #parts secs St.corePart
                        in
                          if #usages (#head e) <> allUsages then
                            raise Error ("--verify-store: unit " ^ unitLabel ^ " differs in usages")
                          else if #iface secs <> ifaceBytes then
                            raise Error ("--verify-store: unit " ^ unitLabel ^ " differs in interface")
                          else if oldCore <> coreBytes then
                            raise Error ("--verify-store: unit " ^ unitLabel ^ " differs in ScmCore IR")
                          else ()
                        end
                    | _ => ()
                  val () =
                    if verify andalso isShareLibPath srcFile then
                      case stdlibDirOpt of
                        NONE => ()
                      | SOME stdDir =>
                          let val cliPath = pathJoin (stdDir, "ifaces/" ^ unitStemFor libName ^ ".cli") in
                            if fileExists cliPath then
                              let
                                val hdrOld =
                                  If.decodeStdlibHeader (bytesOf cliPath)
                                  handle If.Bad msg =>
                                    raise Error ("--verify-store: corrupt stdlib .cli " ^ cliPath ^ ": " ^ msg)
                                val oldIfNoCode : If.t = {
                                  lib = #lib (#iface hdrOld),
                                  evalReachable = #evalReachable (#iface hdrOld),
                                  depFingerprints = #depFingerprints (#iface hdrOld),
                                  origins = #origins (#iface hdrOld),
                                  exportedProcs = [],
                                  exportedGlobals = []
                                }
                              in
                                if If.encode oldIfNoCode <> ifaceBytes then
                                  raise Error ("--verify-store: stdlib .cli interface differs for " ^ unitLabel)
                                else if #coreBytes hdrOld <> coreBytes then
                                  raise Error ("--verify-store: stdlib .cli ScmCore differs for " ^ unitLabel)
                                else ()
                              end
                            else ()
                          end
                    else ()
                  val sum = keepInStore (k, allUsages, getOpt (priorBefore, ""), ifaceBytes, coreBytes)
                  val coreHash = Pickle.hash coreBytes
                  val fp = If.fingerprint ifaceRec
                  val prog = #program cUnit
                in
                  depFps := StringMap.insert (!depFps, libKey, fp);
                  priorRef := Option.map (fn p => St.priorNext (p, (libKey, k, sum))) priorBefore;
                  (ifaceRec, fn () => prog, coreHash, rEntry, fp, true)
                end

              val (iface, getProg, coreHash, rEntry, fp, wasCompiledUnit, stdHdrOpt) =
                case foundOpt of
                  SOME (UnitStore.Found (e, sum)) =>
                    if verify then
                      let val (i, g, ch, r, f, c) = compileFreshUnit (SOME (e, sum)) in
                        (i, g, ch, r, f, c, NONE)
                      end
                    else
                      let val (i, g, ch, r, f) = takeCachedStore (e, sum) in
                        (i, g, ch, r, f, false, lookupStdlibCli ())
                      end
                | SOME (UnitStore.FoundBehind (e, sum)) =>
                    if verify then
                      let val (i, g, ch, r, f, c) = compileFreshUnit (SOME (e, sum)) in
                        (i, g, ch, r, f, c, NONE)
                      end
                    else
                      let val (i, g, ch, r, f) = takeCachedStore (e, sum) in
                        (i, g, ch, r, f, false, lookupStdlibCli ())
                      end
                | _ =>
                    (case lookupStdlibCli () of
                       SOME hdr =>
                         let val (i, g, ch, r, f) = takeCachedStdlib hdr in
                           (i, g, ch, r, f, false, SOME hdr)
                         end
                     | NONE =>
                         let val (i, g, ch, r, f, c) = compileFreshUnit NONE in
                           (i, g, ch, r, f, c, NONE)
                         end)

              val directDeps = List.map #1 (#deps (#lib iface))
              val () = unitDepsMap := StringMap.insert (!unitDepsMap, libKey, directDeps)
              val () = if #evalReachable iface then anyEvalRef := true else ()

              val statusTag =
                if not needUnitCode then
                  if wasCompiledUnit then (if verify then "compiled (verified)" else "compiled")
                  else "cached"
                else
                  let
                    val unitId = unitIdentityFor libName
                    val transKeys = transDepKeysOf directDeps
                    val depProcs =
                      List.concat (List.map (fn dk => Option.getOpt (StringMap.find (!unitProcsMap, dk), [])) transKeys)
                    val depGlobals =
                      List.concat (List.map (fn dk => Option.getOpt (StringMap.find (!unitGlobalsMap, dk), [])) transKeys)
                    val depGlobalKeySet =
                      List.foldl (fn (eg : ScmToMid.exported_global, s) =>
                        StringSet.add (s, C.libRefToString (#lib eg) ^ "#" ^ Int.toString (#slot eg)))
                        StringSet.empty depGlobals
                    val extraBootGlobals =
                      if not (#evalReachable iface) orelse StringMap.isEmpty (!bootGlobalsMap) then []
                      else
                        let
                          val cg = #globals (getProg ())
                          val seen = ref depGlobalKeySet
                        in
                          List.mapPartial (fn (lib, slot, _) =>
                            if #libPath lib = ["$boot"] then
                              let val gk = C.libRefToString lib ^ "#" ^ Int.toString slot in
                                if StringSet.member (!seen, gk) then NONE
                                else
                                  case StringMap.find (!bootGlobalsMap, gk) of
                                    SOME eg => (seen := StringSet.add (!seen, gk); SOME eg)
                                  | NONE => NONE
                              end
                            else NONE) cg
                        end
                    val unitImpGlobals = depGlobals @ extraBootGlobals
                    val alreadyOwned =
                      List.foldl (fn (eg : ScmToMid.exported_global, s) =>
                        StringSet.add (s, C.libRefToString (#lib eg) ^ "#" ^ Int.toString (#slot eg)))
                        StringSet.empty unitImpGlobals
                    val impDigest =
                      Pickle.hash (If.encodeExportedProcs depProcs ^ "\000" ^ If.encodeExportedGlobals unitImpGlobals)

                    val evalDigest =
                      if #evalReachable iface then getEvalDigest true
                      else "none"
                    val supDigest = getSupportDigest ()
                    val codeConfig = St.codeConfiguration (opts, supDigest, evalDigest)
                    val codeSettings = St.codeSettings (opts, supDigest, evalDigest)
                    val codeKey = St.key ("code:" ^ libKey, [("iface", fp), ("core", coreHash), ("imp", impDigest)])

                    (* (nor is there Low to make native code of in a unit's
                       bytecode, --native) *)
                    fun lookupCode () : (If.code_meta * string * string) option =
                      if not canReadStore orelse !CompilerSettings.native then NONE
                      else
                        let
                          val holdsCode = St.holds {level = St.codeLintLevel (), current = fn _ => "?"}
                          val found =
                            if verify then St.lookupInVerify {storeDir = storeDirOpt, readLayers = readLayers, config = codeConfig, key = codeKey, holds = holdsCode}
                            else St.lookupIn {storeDir = storeDirOpt, readLayers = readLayers, config = codeConfig, key = codeKey, holds = holdsCode}
                          fun decodeFound (sections : St.sections) =
                            (let val meta = If.decodeCodeMeta (#iface sections) in
                               SOME (meta, codeConfig, #parts sections St.corePart)
                             end
                             handle If.Bad msg =>
                               if verify then raise Error ("--verify-store: corrupt .rbu metadata in store (" ^ unitLabel ^ "): " ^ msg)
                               else NONE)
                        in
                          case found of
                            UnitStore.Found ({sections, ...}, _) => decodeFound sections
                          | UnitStore.FoundBehind ({sections, ...}, _) => decodeFound sections
                          | UnitStore.Missed why =>
                              if verify andalso StoreCli.isUnexpectedMiss why then
                                raise Error ("--verify-store: unit .rbu " ^ unitLabel ^ ": " ^ why)
                              else NONE
                        end

                    fun saveCode (meta : If.code_meta, uBytes : string) : unit_code_loc =
                      if not canWriteStore then LocBytes uBytes
                      else
                        case storeDirOpt of
                          SOME dir =>
                            (ignore (St.store {
                               dir = dir,
                               settings = codeSettings,
                               config = codeConfig,
                               key = codeKey,
                               entry = {
                                 head = {
                                   usages = [],
                                   exports = Pickle.hash uBytes,
                                   level = St.codeLintLevel (),
                                   prior = ""
                                 },
                                 sections = {
                                   iface = If.encodeCodeMeta meta,
                                   parts = fn _ => uBytes,
                                   count = 1
                                 }
                               }
                             });
                             LocStore {config = codeConfig, key = codeKey})
                        | NONE => LocBytes uBytes

                    val tgtSub = stdlibSubdirFor (target, !Pass.level)

                    fun tryStdlibRbu () : (If.code_meta * unit_code_loc) option =
                      if useWhole orelse not defaultCode orelse not (isShareLibPath srcFile) then NONE
                      else
                        case (stdlibDirOpt, stdHdrOpt) of
                          (SOME stdDir, SOME (_, smeta)) =>
                            let
                              val stem = unitStemFor libName
                              val rbuPath = pathJoin (stdDir, tgtSub ^ "/" ^ stem ^ ".rbu")
                              val metaPath = pathJoin (stdDir, tgtSub ^ "/" ^ stem ^ ".meta")
                              val hIf = #iface smeta
                              val sameDeps =
                                ListPair.all (fn ((dn, dfp), (_, _)) =>
                                  let val dk = Lib.libNameKey dn in
                                    Option.getOpt (StringMap.find (!depFps, dk), "") = dfp
                                  end) (#depFingerprints hIf, #deps (#lib hIf))
                                handle UnequalLengths => false
                              val allDepsStd =
                                List.all (fn dk =>
                                  case StringMap.find (allNodes, dk) of
                                    SOME (NodeBuiltin _) => true
                                  | _ => StringSet.member (!stdHitKeys, dk)) transKeys
                            in
                              if sameDeps
                                 andalso allDepsStd
                                 andalso fileExists rbuPath
                                 andalso fileExists metaPath
                                 andalso rbuHeaderMatches (codeFp, unitId, rbuPath)
                              then
                                (let
                                   val meta = If.decodeCodeMeta (bytesOf metaPath)
                                   val hasBootCollision =
                                     List.exists (fn (eg : ScmToMid.exported_global) =>
                                       #libPath (#lib eg) = ["$boot"]
                                       andalso StringMap.member (!bootGlobalsMap, C.libRefToString (#lib eg) ^ "#" ^ Int.toString (#slot eg)))
                                       (#globals meta)
                                 in
                                   if hasBootCollision then NONE
                                   else (stdHitKeys := StringSet.add (!stdHitKeys, libKey); SOME (meta, LocFile rbuPath))
                                 end
                                 handle If.Bad _ => NONE | IO.Io _ => NONE)
                              else NONE
                            end
                        | _ => NONE

                    fun compileCodeFresh () : If.code_meta * string * string =
                      let
                        val coreProg = getProg ()
                        val midProg0 = materializeBootGlobalsForMidWith (#std opts, alreadyOwned, coreProg)
                        val optOpts = scmOptOptionsForLevel ()
                        val evalSupportOpt =
                          if isEvalReachableProg midProg0 then getEvalLayer true
                          else NONE
                        val evalProcs =
                          case evalSupportOpt of
                            SOME el => buildEvalImportedProcsFor (el, alreadyOwned, midProg0)
                          | NONE => []
                        val toMidOpts : ScmToMid.options = {
                          support = SOME (getSupportLayer ()),
                          evalSupport = evalSupportOpt,
                          optOptions = optOpts,
                          importedProcs = depProcs @ evalProcs,
                          importedGlobals = unitImpGlobals,
                          entry = ScmToMid.EntryLibrary,
                          initRuntime = false
                        }
                        val {unit, procs, globals, evalReachable} =
                          ScmToMid.compileUnit ({identity = unitId, lower = toMidOpts}, midProg0)
                        val meta : If.code_meta = {
                          procs = procs,
                          globals = globals,
                          evalReachable = evalReachable
                        }
                        val uBytes = StoreCli.encodeUnitBytes (codeFp, unit)
                      in
                        (meta, uBytes, If.encodeCodeMeta meta)
                      end

                    val (meta, loc, codeTag) =
                      case (if verify then NONE else lookupCode ()) of
                        SOME (m, cfgHit, _) =>
                          (m, LocStore {config = cfgHit, key = codeKey},
                           if wasCompiledUnit then "compiled" else "cached")
                      | NONE =>
                          (case (if verify then NONE else tryStdlibRbu ()) of
                             SOME (m, locFile) => (m, locFile, "cached")
                           | NONE =>
                               let
                                 val (m, uBytes, metaBytes) = compileCodeFresh ()
                                 val () =
                                   if verify then
                                     case lookupCode () of
                                       SOME (_, _, oldBytes) =>
                                         if uBytes = oldBytes then ()
                                         else raise Error ("--verify-store: unit .rbu differs from store: " ^ unitLabel)
                                     | NONE => ()
                                   else ()
                                 val () =
                                   if verify andalso defaultCode andalso isShareLibPath srcFile then
                                     case stdlibDirOpt of
                                       NONE => ()
                                     | SOME stdDir =>
                                         let
                                           val stem = unitStemFor libName
                                           val rbuPath = pathJoin (stdDir, tgtSub ^ "/" ^ stem ^ ".rbu")
                                           val metaPath = pathJoin (stdDir, tgtSub ^ "/" ^ stem ^ ".meta")
                                         in
                                           if fileExists rbuPath then
                                             if bytesOf rbuPath <> uBytes then
                                               raise Error ("--verify-store: stdlib .rbu differs from fresh compilation: " ^ unitLabel)
                                             else if fileExists metaPath andalso bytesOf metaPath <> metaBytes then
                                               raise Error ("--verify-store: stdlib .meta differs from fresh compilation: " ^ unitLabel)
                                             else ()
                                           else ()
                                         end
                                   else ()
                                 val locOut =
                                   if verify then LocBytes uBytes
                                   else saveCode (m, uBytes)
                               in
                                 (m, locOut,
                                  if verify then "compiled (verified)"
                                  else if wasCompiledUnit then "compiled"
                                  else "cached")
                               end)
                    val codeDig = unitCodeDigest (coreHash, impDigest, meta)
                  in
                    unitProcsMap := StringMap.insert (!unitProcsMap, libKey, #procs meta);
                    unitGlobalsMap := StringMap.insert (!unitGlobalsMap, libKey, #globals meta);
                    List.app (fn (eg : ScmToMid.exported_global) =>
                      if #libPath (#lib eg) = ["$boot"] then
                        bootGlobalsMap := StringMap.insert (!bootGlobalsMap, C.libRefToString (#lib eg) ^ "#" ^ Int.toString (#slot eg), eg)
                      else ()) (#globals meta);
                    if #evalReachable meta then anyEvalRef := true else ();
                    unitInfoRev := (libName, fp, codeDig, loc) :: !unitInfoRev;
                    codeTag
                  end
            in
              say (unitLabel, statusTag);
              resolvedMap := StringMap.insert (!resolvedMap, libKey, rEntry);
              lazyUnitsRev := {iface = #lib iface, getProgram = getProg} :: !lazyUnitsRev;
              if needLinkedCore then
                unitsRev := {iface = #lib iface, program = getProg ()} :: !unitsRev
              else ()
            end

      val () = List.app buildOrLoadLibNode sortedKeys
      val units = List.rev (!unitsRev)
      val lazyUnits = List.rev (!lazyUnitsRev)
      val rMap = !resolvedMap

      (* Expand main top-level program against resolvedMap and units *)
      val pubBindingsRev : (Ex.exported_binding * int) list ref = ref []
      val pubOriginMap : (Ex.exported_target * origin_key option) StringMap.map ref = ref StringMap.empty
      val hiddenRev : (Ex.exported_binding * int) list ref = ref []
      val expandDepsRef : StringSet.set ref = ref StringSet.empty

      val () =
        List.app (fn imp =>
          let
            val (depName, verRef, impSp) = Lib.importSetTarget imp
            val () = checkLibraryAllowed (impSp, cfg, depName)
            val depKey = Lib.libNameKey depName
            val dep =
              case StringMap.find (rMap, depKey) of
                SOME d => d
              | NONE => raise Lib.LibraryError (impSp, "library not found: " ^ Lib.libNameToString depName)
            val () =
              if Lib.versionMatches (#version dep, verRef) then ()
              else raise Lib.LibraryError (impSp, "library " ^ Lib.libNameToString depName ^ " does not match required version")
            val () =
              if #phasing cfg = D.Implicit then
                expandDepsRef := StringSet.add (!expandDepsRef, depKey)
              else ()
            val shifted = Lib.applyImportSet (imp, #exports dep)
            val phaseShiftsSeen : int list ref = ref []
            val () =
              List.app (fn (b as {name, phase, scopes = _, target}, sh) =>
                let
                  val effPhase = phase + sh
                  val k = bindingKey (name, effPhase)
                  val origOpt =
                    case StringMap.find (#origins dep, bindingKey (#name b, phase)) of
                      SOME og => SOME og
                    | NONE => SOME (depName, #name b)
                in
                  if #phasing cfg = D.Implicit orelse sh > 0 orelse
                     (effPhase > 0 andalso (case target of Ex.ExpGlobal _ => true | _ => false))
                  then
                    expandDepsRef := StringSet.add (!expandDepsRef, depKey)
                  else ();
                  if List.exists (fn s => s = sh) (!phaseShiftsSeen) then ()
                  else phaseShiftsSeen := sh :: !phaseShiftsSeen;
                  case StringMap.find (!pubOriginMap, k) of
                    SOME (prevTgt, prevOrigOpt) =>
                      if sameImportedBinding (prevTgt, prevOrigOpt, target, origOpt) then ()
                      else raise Lib.LibraryError (impSp, "conflicting duplicate import for identifier \"" ^ name ^ "\"")
                  | NONE =>
                      (pubOriginMap := StringMap.insert (!pubOriginMap, k, (target, origOpt));
                       pubBindingsRev := ({name = name, phase = phase, scopes = Sc.empty, target = target}, sh) :: !pubBindingsRev)
                end) shifted
          in
            List.app (fn sh =>
              List.app (fn hb => hiddenRev := (hb, sh) :: !hiddenRev) (#hiddenExports dep))
              (!phaseShiftsSeen)
          end) (#imports progDef)

      val pubBindings = List.rev (!pubBindingsRev)
      val pubTargetMap = StringMap.map #1 (!pubOriginMap)
      val depHidden = filterHiddenAgainstPublic (pubTargetMap,
        List.map (fn (hb, sh) =>
          {name = #name hb, phase = #phase hb + sh, scopes = #scopes hb, target = #target hb})
          (List.rev (!hiddenRev)))

      val env0 =
        if #hasExplicitImports progDef then
          let
            val eInit = initNeededUnitsLazy (lazyUnits, !expandDepsRef, pubBindings, depHidden, Ex.emptyEnv cfg)
            val e1 = List.foldl (fn ((b, sh), e) => Ex.importBindings (e, [b], sh)) eInit pubBindings
          in
            Ex.importBindings (e1, depHidden, 0)
          end
        else if #defaultEnvWhenNoImport libOpts then
          Ex.initialEnv cfg
        else
          Ex.emptyEnv cfg

      val isR6 = (#std cfg = D.R6rs)
      val allowInc =
        if isR6 then false
        else if #hasExplicitImports progDef then
          StringMap.member (pubTargetMap, bindingKey ("include", 0)) orelse
          StringMap.member (pubTargetMap, bindingKey ("begin", 0))
        else true
      val allowCE =
        if isR6 then false
        else if #hasExplicitImports progDef then
          StringMap.member (pubTargetMap, bindingKey ("cond-expand", 0))
        else true
      val baseDir = dirOfFile (#sourceFile progDef)
      val bodyForms =
        if isR6 then #body progDef
        else preprocessBodyFormsWith (libOpts, hasLib, fn _ => (), baseDir, allowInc, allowCE, #body progDef)
      val () = Ex.setHasLibraryHook hasLib
      val res =
        Ex.expand (env0, bodyForms)
        handle e => (Ex.setHasLibraryHook (fn _ => false); raise e)
      val () = Ex.setHasLibraryHook (fn _ => false)
      val () =
        if isR6 then
          R6.checkR6rsImmutability {
            isLibrary = false,
            libName = ["<program>"],
            span = #span progDef,
            exportedStamps = [],
            rawProg = #program res,
            exports = #exports res
          }
        else ()
      val filteredExports = List.filter (fn b => #name b <> "\000unit_init") (#exports res)
      val () = EL.checkExpandResult (EL.defaultOptions, {
        program = #program res,
        exports = filteredExports,
        env = #env res,
        maxStamp = #maxStamp res,
        maxLamId = #maxLamId res
      })
      val mainProg = #program res
      val linkedProg =
        if needLinkedCore then Lib.linkUnits (units, mainProg)
        else mainProg
      val () = Option.app UnitStore.memoWrite statMemo

      val allProcs =
        if needUnitCode then
          List.concat (List.map (fn k => Option.getOpt (StringMap.find (!unitProcsMap, k), [])) sortedKeys)
        else []
      val allGlobals =
        if needUnitCode then
          let
            val seen = ref StringSet.empty
            val raw =
              List.concat (List.map (fn k => Option.getOpt (StringMap.find (!unitGlobalsMap, k), [])) sortedKeys)
          in
            List.filter (fn (eg : ScmToMid.exported_global) =>
              let val gk = C.libRefToString (#lib eg) ^ "#" ^ Int.toString (#slot eg) in
                if StringSet.member (!seen, gk) then false
                else (seen := StringSet.add (!seen, gk); true)
              end) raw
          end
        else []
      val ownedBootSet =
        StringMap.foldli (fn (gk, _, s) => StringSet.add (s, gk)) StringSet.empty (!bootGlobalsMap)
      val anyEval = !anyEvalRef orelse isEvalReachableProg mainProg
    in
      {units = units,
       mainProgram = mainProg,
       linkedProgram = linkedProg,
       unitInfo = List.rev (!unitInfoRev),
       allProcs = allProcs,
       allGlobals = allGlobals,
       alreadyOwnedBoot = ownedBootSet,
       anyEvalReachable = anyEval}
    end

  fun compileProgramWithStore
      (opts : O.options, progName : string, libOpts : Lib.options,
       mainFile : string, combinedSrc : string)
      : {units : Lib.compiled_unit list,
         mainProgram : C.program,
         linkedProgram : C.program} =
    let
      val r =
        compileProgramUnitsWithStore {
          opts = opts,
          progName = progName,
          libOpts = libOpts,
          mainFile = mainFile,
          combinedSrc = combinedSrc,
          needLinkedCore = true,
          needUnitCode = false
        }
    in
      {units = #units r, mainProgram = #mainProgram r, linkedProgram = #linkedProgram r}
    end

  (* ---- Expansion, core lowering & validation ---- *)

  fun lowerCoreProgram (rawProg : C.program) : C.program =
    Pass.stage {
      name = "core",
      showIn = NONE,
      show = CT.show,
      check = fn p => if Pass.linting' 0 then CL.checkPhase CL.PostLower p else (),
      size = fn p => String.size (CT.show p)
    } (fn p => ScmAssignConv.convertProgram (ScmLetrec.fixProgram p)) rawProg

  fun expandInputs (opts : O.options, progName : string)
      : {chunks : source_chunk list,
         spanned : Da.spanned list,
         coreProg : C.program} =
    let
      val cfg = O.dialectConfig opts
      val std = #std opts
      val userChunks = readInputs opts
    in
      if std = D.R7rsSmall orelse std = D.R6rs then
        let
          val userSpanned =
            List.concat (List.map (fn {file, text} => R.readSpanned (cfg, file, text)) userChunks)
        in
          if spannedUsesLibrarySystem userSpanned then
            let
              val (mainFile, combinedSrc) = combineChunksForLibrary userChunks
              val libOpts = makeLibraryOptions (opts, progName)
              val res = compileProgramWithStore (opts, progName, libOpts, mainFile, combinedSrc)
              val () =
                if Pass.linting' 0 then
                  List.app (fn (u : Lib.compiled_unit) =>
                    CL.checkPhase CL.Raw (#program u)) (#units res)
                else ()
              val coreProg = lowerCoreProgram (#linkedProgram res)
            in
              {chunks = userChunks, spanned = userSpanned, coreProg = coreProg}
            end
          else
            let
              val stxs = List.map Stx.fromSpanned userSpanned
              val env0 = extendExpandEnv (cfg, Ex.initialEnv cfg)
              val libOpts = makeLibraryOptions (opts, progName)
              val () = Ex.setHasLibraryHook (fn nm => Lib.libraryExists (libOpts, [], nm))
              val expandRes =
                Ex.expand (env0, stxs)
                handle e => (Ex.setHasLibraryHook (fn _ => false); raise e)
              val () = Ex.setHasLibraryHook (fn _ => false)
              val () =
                if Pass.linting' 0 then EL.checkExpandResult (EL.defaultOptions, expandRes)
                else ()
              val coreProg = lowerCoreProgram (#program expandRes)
            in
              {chunks = userChunks, spanned = userSpanned, coreProg = coreProg}
            end
        end
      else
        let
          val manifestChunks = readManifestChunks (opts, progName)
          val allChunks = manifestChunks @ userChunks
          val spanned =
            List.concat (List.map (fn {file, text} => R.readSpanned (cfg, file, text)) allChunks)
          val stxs = List.map Stx.fromSpanned spanned
          val env0 = extendExpandEnv (cfg, Ex.initialEnv cfg)
          val expandRes = Ex.expand (env0, stxs)
          val () =
            if Pass.linting' 0 then EL.checkExpandResult (EL.defaultOptions, expandRes)
            else ()
          val coreProg = lowerCoreProgram (#program expandRes)
        in
          {chunks = allChunks, spanned = spanned, coreProg = coreProg}
        end
    end

  (* ---- Bytecode compilation via ScmOpt -> ScmToMid -> MidPipeline -> ScmSupportAbi ---- *)

  fun baseHeaderDigestMatches (path : string, expectedTarget : string, expectedFp : int, expectedDigest : string) : bool =
    EmitBase.baseHeaderMatches {
      path = path,
      expectedTarget = expectedTarget,
      expectedFingerprint = expectedFp,
      expectedDigest = expectedDigest
    }

  fun writePrelinkedBase
      {baseDigest : string, target : string, units : Link.unitCode list, outPath : string} : unit =
    (CompilerSettings.target := target;
     StoreCli.setTargetOpcodes target;
     LinkBase.writePrelinkedBase {
       baseDigest = baseDigest,
       target = target,
       units = units,
       outPath = outPath
     })
    handle EmitBase.BaseError msg => raise Error msg

  fun linkWithBase
      {basePath : string, tailUnits : Link.unitCode list, target : string, out : string} : unit =
    (CompilerSettings.target := target;
     StoreCli.setTargetOpcodes target;
     LinkBase.linkWithBase {
       basePath = basePath,
       tailUnits = tailUnits,
       target = target,
       out = out
     })
    handle EmitBase.BaseError msg => raise Error msg

  fun selectPrelinkedBase
      {opts : O.options, progName : string, target : string, codeFp : int,
       std : D.std, phasing : D.phasing, useEval : bool,
       supportDigest : string, evalDigest : string,
       unitInfo : (Lib.lib_name * string * string * unit_code_loc) list}
      : {basePath : string, prefixCount : int} option =
    if #whole opts orelse not (isStdlibCodeSettings {whole = #whole opts}) then NONE
    else
      case findStdlibDir (opts, progName) of
        NONE => NONE
      | SOME stdDir =>
          let
            val verify = #verifyStore opts
            val tgtSub = stdlibSubdirFor (target, !Pass.level)
            fun tryCandidate (baseName : string, prefixCount : int, baseDig : string) =
              let val p = pathJoin (stdDir, tgtSub ^ "/" ^ baseName) in
                if not (fileExists p) then NONE
                else if baseHeaderDigestMatches (p, target, codeFp, baseDig) then
                  SOME {basePath = p, prefixCount = prefixCount}
                else if verify then
                  raise Error ("--verify-store: prelinked base header mismatch: " ^ p)
                else NONE
              end
            val langCands =
              if not useEval then
                case (std, unitInfo) of
                  (D.R7rsSmall, (["scheme", "base"], fp0, cd0, _) :: _) =>
                    [("base_r7rs.rbl", 1, Pickle.hash (supportDigest ^ "\nnone\nr7rs:" ^ fp0 ^ ":" ^ cd0))]
                | (D.R6rs, _) =>
                    let
                      fun matchR6Io ([], _, accRev) = SOME (List.rev accRev)
                        | matchR6Io (nm :: nms, (unm, fp, cd, _) :: us, accRev) =
                            if Lib.libNameEq (nm, unm) then
                              matchR6Io (nms, us, (fp ^ ":" ^ cd) :: accRev)
                            else NONE
                        | matchR6Io (_ :: _, [], _) = NONE
                      val ioCands =
                        case matchR6Io (r6IoClosureNames, unitInfo, []) of
                          SOME fpCds =>
                            let
                              val nm = case phasing of D.Explicit => "base_r6rs_io_exp.rbl" | D.Implicit => "base_r6rs_io_imp.rbl"
                              val dig =
                                Pickle.hash (supportDigest ^ "\nnone\nr6rs_io:" ^ St.phasingString phasing ^ ":" ^
                                             String.concatWith "," fpCds)
                            in
                              [(nm, List.length r6IoClosureNames, dig)]
                            end
                        | NONE => []
                      val baseCands =
                        case unitInfo of
                          (["rnrs", "records", "procedural"], fp0, cd0, _) ::
                          (["rnrs", "conditions"], fp1, cd1, _) ::
                          (["rnrs", "exceptions"], fp2, cd2, _) ::
                          (["rnrs", "base"], fp3, cd3, _) :: _ =>
                            let
                              val nm = case phasing of D.Explicit => "base_r6rs_exp.rbl" | D.Implicit => "base_r6rs_imp.rbl"
                              val dig =
                                Pickle.hash (supportDigest ^ "\nnone\nr6rs:" ^ St.phasingString phasing ^ ":" ^
                                             String.concatWith "," [fp0 ^ ":" ^ cd0, fp1 ^ ":" ^ cd1, fp2 ^ ":" ^ cd2, fp3 ^ ":" ^ cd3])
                            in
                              [(nm, 4, dig)]
                            end
                        | _ => []
                    in
                      ioCands @ baseCands
                    end
                | _ => []
              else
                case (std, unitInfo) of
                  (D.R7rsSmall, (["scheme", "base"], fp0, cd0, _) :: _) =>
                    [("base_r7rs_eval.rbl", 1, Pickle.hash (supportDigest ^ "\n" ^ evalDigest ^ "\nr7rs:" ^ fp0 ^ ":" ^ cd0))]
                | _ => []
            val supCand =
              if useEval then
                ("base_support_eval.rbl", 0, Pickle.hash (supportDigest ^ "\n" ^ evalDigest ^ "\nsupport"))
              else
                ("base_support.rbl", 0, Pickle.hash (supportDigest ^ "\nnone\nsupport"))
            fun tryList [] = tryCandidate supCand
              | tryList (c :: cs) =
                  case tryCandidate c of
                    SOME hit => SOME hit
                  | NONE => tryList cs
          in
            tryList langCands
          end

  fun compileToBytecode
      {opts : O.options, progName : string, prog : C.program,
       isExprEntry : bool, out : string} : unit =
    let
      val target = !CompilerSettings.target
      val () = StoreCli.setTargetOpcodes target
      val codeFp = MidPipeline.fingerprint ()

      val supRoot = findSupportDir (opts, progName)
      val supDir = pathJoin (supRoot, target)
      val supportDigest = fastAbiLayerDigest supDir

      val evalNeeded = isEvalReachableProg prog
      val (evalDirOpt, evalDigest) =
        if not evalNeeded then (NONE, "none")
        else
          case findEvalSupportDir (opts, progName) of
            SOME evalRoot =>
              let val evalDir = pathJoin (evalRoot, target) in
                if fileExists (pathJoin (evalDir, "units")) then
                  (SOME evalDir, fastAbiLayerDigest evalDir)
                else
                  raise Error ("program references eval/load but eval support layer not found at " ^ evalDir)
              end
          | NONE =>
              raise Error "program references eval/load but eval support layer (bin/rscheme.eval.layer) is not available"

      val rootFile = case #files opts of f :: _ => f | [] => "."
      val {storeDir, readLayers} =
        StoreCli.resolvePaths {
          storeFor = St.storeFor,
          store = #store opts,
          noStore = #noStore opts,
          layers = #layers opts,
          snapshot = #snapshot opts,
          whole = #whole opts,
          root = rootFile
        }
      val codeConfig = St.codeConfiguration (opts, supportDigest, evalDigest)
      val codeSettings = St.codeSettings (opts, supportDigest, evalDigest)
      val canMemo =
        StoreCli.memoFits {whole = #whole opts}
        andalso (Option.isSome storeDir orelse not (null readLayers))

      val entryTag = if isExprEntry then "print" else "run"
      val linkKey =
        if canMemo orelse #verifyStore opts then
          St.key ("link", [("std", D.stdName (#std opts)),
                           ("entry", entryTag),
                           ("core", Pickle.hash (If.encodeCore prog))])
        else ""

      fun sayLink (what : string) : unit =
        if #showUnits opts then eprint ("rscheme: link: " ^ what ^ "\n") else ()

      fun produce () : unit =
        let
          val supportAbi = loadAbiLayerFiltered (supDir, "scm_support")
          val evalSupportOpt =
            Option.map (fn d => loadAbiLayerFiltered (d, "scm_eval_bridge")) evalDirOpt
          val midProg0 = materializeBootGlobalsForMid (#std opts, prog)
          val optOpts = scmOptOptionsForLevel ()

          val () =
            if Pass.asked (Pass.dumpAfter, "scmopt") then
              let
                val optFn = if !Pass.level >= 2 then ScmOpt.optimizeWhole else ScmOpt.optimize
              in
                ignore (Pass.stage {
                  name = "scmopt",
                  showIn = NONE,
                  show = fn (r : ScmOpt.opt_result) => CT.show (#program r),
                  check = fn _ => (),
                  size = fn (r : ScmOpt.opt_result) => String.size (CT.show (#program r))
                } optFn (optOpts, midProg0))
              end
            else ()

          val evalImportedProcs =
            case evalSupportOpt of
              SOME el => buildEvalImportedProcs (el, prog)
            | NONE => []

          val entryMode =
            if isExprEntry then ScmToMid.EntryPrint
            else ScmToMid.EntryRun

          val toMidOpts : ScmToMid.options = {
            support = SOME supportAbi,
            evalSupport = evalSupportOpt,
            optOptions = optOpts,
            importedProcs = evalImportedProcs,
            importedGlobals = [],
            entry = entryMode,
            initRuntime = true
          }

          val () =
            if Pass.asked (Pass.dumpAfter, "scmtomid") then
              ignore (Pass.stage {
                name = "scmtomid",
                showIn = NONE,
                show = fn (l : ScmToMid.lowered) => MidText.show (#mid l),
                check = fn _ => (),
                size = fn (l : ScmToMid.lowered) => Mid.size (#mid l)
              } ScmToMid.lower (toMidOpts, midProg0))
            else ()

          val {unit, evalReachable, ...} =
            ScmToMid.compileUnit ({identity = "rscheme:main", lower = toMidOpts}, midProg0)
          val baseOpt =
            selectPrelinkedBase {
              opts = opts,
              progName = progName,
              target = target,
              codeFp = codeFp,
              std = #std opts,
              phasing = #phasing opts,
              useEval = evalReachable,
              supportDigest = supportDigest,
              evalDigest = evalDigest,
              unitInfo = []
            }
          fun runFullLink (targetOut : string) : unit =
            let
              val fullSupport = ScmSupportAbi.loadDir supDir
              val supportUnits = ScmSupportAbi.units fullSupport
              val evalUnits =
                if not evalReachable then []
                else
                  case evalDirOpt of
                    SOME ed => StoreCli.filterDeltaEvalUnits (supportUnits, ScmSupportAbi.units (ScmSupportAbi.loadDir ed))
                  | NONE => []
            in
              ScmSupportAbi.linkWithSupport {
                supportUnits = supportUnits,
                evalUnits = evalUnits,
                schemeUnits = [unit],
                target = target,
                out = targetOut
              }
            end
        in
          case baseOpt of
            SOME {basePath, ...} =>
              let
                val () = linkWithBase {basePath = basePath, tailUnits = [unit, MidSupport.ending supDir], target = target, out = out}
              in
                if #verifyStore opts then
                  let
                    val tmpOut = out ^ ".verify.tmp"
                    val () = runFullLink tmpOut
                    val ok = (bytesOf out = bytesOf tmpOut)
                    val () = OS.FileSys.remove tmpOut handle OS.SysErr _ => ()
                  in
                    if ok then ()
                    else raise Error ("--verify-store: prelinked base differs from full link: " ^ basePath)
                  end
                else ()
              end
          | NONE => runFullLink out
        end
    in
      StoreCli.withLinkMemo {
        memoFits = canMemo,
        verify = #verifyStore opts,
        out = out,
        find = fn () =>
          St.lookupLink {
            storeDir = storeDir,
            readLayers = readLayers,
            config = codeConfig,
            key = linkKey,
            lintLevel = St.codeLintLevel (),
            verify = false,
            onVerifyError = Error
          },
        verifyFind = fn () =>
          St.lookupLink {
            storeDir = storeDir,
            readLayers = readLayers,
            config = codeConfig,
            key = linkKey,
            lintLevel = St.codeLintLevel (),
            verify = true,
            onVerifyError = Error
          },
        store = fn bytes =>
          St.storeLink {
            storeDir = storeDir,
            settings = codeSettings,
            config = codeConfig,
            key = linkKey,
            lintLevel = St.codeLintLevel (),
            bytes = bytes
          },
        produce = produce,
        onMismatch = fn () => Error "--verify-store: linked bytecode differs from store entry",
        say = sayLink
      };
      MidNative.write (out, Error)
    end

  fun compileInputToBytecode
      {opts : O.options, progName : string, isExprEntry : bool, out : string} : unit =
    let
      val cfg = O.dialectConfig opts
      val std = #std opts
      val userChunks = readInputs opts
      val useLibraryMode =
        if std = D.R7rsSmall orelse std = D.R6rs then
          let
            val userSpanned =
              List.concat (List.map (fn {file, text} => R.readSpanned (cfg, file, text)) userChunks)
          in
            spannedUsesLibrarySystem userSpanned
          end
        else false
    in
      if not useLibraryMode orelse (#whole opts andalso !Pass.level >= 2) then
        let val built = expandInputs (opts, progName) in
          compileToBytecode {
            opts = opts,
            progName = progName,
            prog = #coreProg built,
            isExprEntry = isExprEntry,
            out = out
          }
        end
      else
        let
          val target = !CompilerSettings.target
          val () = StoreCli.setTargetOpcodes target
          val codeFp = MidPipeline.fingerprint ()
          val supRoot = findSupportDir (opts, progName)
          val supDir = pathJoin (supRoot, target)
          val useWhole = #whole opts
          val verify = #verifyStore opts
          val rootFile = case #files opts of f :: _ => f | [] => "."
          val {storeDir, readLayers} =
            StoreCli.resolvePaths {
              storeFor = St.storeFor,
              store = #store opts,
              noStore = #noStore opts,
              layers = #layers opts,
              snapshot = #snapshot opts,
              whole = useWhole,
              root = rootFile
            }
          val canMemo =
            StoreCli.memoFits {whole = useWhole}
            andalso (Option.isSome storeDir orelse not (null readLayers))

          fun sayLink (what : string) : unit =
            if #showUnits opts then eprint ("rscheme: link: " ^ what ^ "\n") else ()

          val entryTag = if isExprEntry then "print" else "run"
          val entryMode = if isExprEntry then ScmToMid.EntryPrint else ScmToMid.EntryRun

          fun preparePhase () =
            let
              val (mainFile, combinedSrc) = combineChunksForLibrary userChunks
              val libOpts = makeLibraryOptions (opts, progName)
              val res =
                compileProgramUnitsWithStore {
                  opts = opts,
                  progName = progName,
                  libOpts = libOpts,
                  mainFile = mainFile,
                  combinedSrc = combinedSrc,
                  needLinkedCore = false,
                  needUnitCode = true
                }
              val mainProg = lowerCoreProgram (#mainProgram res)
              val unitsDigest =
                if null (#unitInfo res) then "none"
                else Pickle.hash (String.concatWith "\n"
                  (List.map (fn (nm, fp, cd, _) => Lib.libNameKey nm ^ ":" ^ fp ^ ":" ^ cd) (#unitInfo res)))
            in
              {
                mainProgram = mainProg,
                unitInfo = #unitInfo res,
                allProcs = #allProcs res,
                allGlobals = #allGlobals res,
                alreadyOwnedBoot = #alreadyOwnedBoot res,
                anyEvalReachable = #anyEvalReachable res orelse isEvalReachableProg mainProg,
                unitsDigest = unitsDigest
              }
            end

          val {mainProgram = mainProg, unitInfo, allProcs, allGlobals,
               alreadyOwnedBoot, anyEvalReachable = anyEval, unitsDigest} = preparePhase ()

          fun loadLocUnit (loc : unit_code_loc) : Link.unitCode =
            case loc of
              LocFile path =>
                let val (fp, uc) = UnitFile.readFile path in
                  if fp = codeFp then uc
                  else raise Error ("stdlib .rbu fingerprint mismatch: " ^ path)
                end
            | LocBytes b =>
                (case StoreCli.decodeUnitBytes (codeFp, b) of
                   SOME uc => uc
                 | NONE => raise Error "corrupt in-memory .rbu bytes")
            | LocStore {config, key} =>
                let val holdsCode = St.holds {level = St.codeLintLevel (), current = fn _ => "?"} in
                  case St.lookupIn {storeDir = storeDir, readLayers = readLayers, config = config, key = key, holds = holdsCode} of
                    UnitStore.Found ({sections, ...}, _) =>
                      (case StoreCli.decodeUnitBytes (codeFp, #parts sections St.corePart) of
                         SOME uc => uc
                       | NONE => raise Error ("corrupt .rbu in store for key " ^ key))
                  | UnitStore.FoundBehind ({sections, ...}, _) =>
                      (case StoreCli.decodeUnitBytes (codeFp, #parts sections St.corePart) of
                         SOME uc => uc
                       | NONE => raise Error ("corrupt .rbu in store for key " ^ key))
                  | _ => raise Error ("missing .rbu in store for key " ^ key)
                end

          fun lookupLinkWith (codeConfig : string, linkKey : string) : string option =
            if not canMemo orelse verify then NONE
            else
              St.lookupLink {
                storeDir = storeDir,
                readLayers = readLayers,
                config = codeConfig,
                key = linkKey,
                lintLevel = St.codeLintLevel (),
                verify = false,
                onVerifyError = Error
              }

          fun storeLinkWith (codeConfig : string, codeSettings : (string * string) list, linkKey : string, bytes : string) : unit =
            if not (StoreCli.memoFits {whole = useWhole}) then ()
            else
              St.storeLink {
                storeDir = storeDir,
                settings = codeSettings,
                config = codeConfig,
                key = linkKey,
                lintLevel = St.codeLintLevel (),
                bytes = bytes
              }

          datatype link_plan =
              PlanCached of string
            | PlanUseBase of {
                basePath : string,
                prefixCount : int,
                mainUnit : Link.unitCode,
                codeConfig : string,
                codeSettings : (string * string) list,
                linkKey : string,
                verifyFullOpt : {useEval : bool, evalDirOpt : string option} option
              }
            | PlanFullLink of {
                mainUnit : Link.unitCode,
                useEval : bool,
                evalDirOpt : string option,
                codeConfig : string,
                codeSettings : (string * string) list,
                linkKey : string
              }

          (* Encapsulate `supportAbi`, `evalAbiOpt`, and `mainProg` in a dedicated stack frame
             so they become dead before `linkWithBase` reads `base_*.rbl`. Also avoid loading
             all 196 support `.rbu`s unless `PlanFullLink` or `--verify-store` runs. *)
          fun compilePlanPhase () : link_plan =
            let
              val supportDigest = fastAbiLayerDigest supDir
              val (evalDirOpt, evalDigest) =
                if not anyEval then (NONE, "none")
                else
                  case findEvalSupportDir (opts, progName) of
                    SOME evalRoot =>
                      let val evalDir = pathJoin (evalRoot, target) in
                        if fileExists (pathJoin (evalDir, "units")) then
                          (SOME evalDir, fastAbiLayerDigest evalDir)
                        else
                          raise Error ("program references eval/load but eval support layer not found at " ^ evalDir)
                      end
                  | NONE =>
                      raise Error "program references eval/load but eval support layer (bin/rscheme.eval.layer) is not available"
              val codeConfig = St.codeConfigurationWithStdlib (opts, supportDigest, evalDigest, unitsDigest)
              val codeSettings = St.codeSettingsWithStdlib (opts, supportDigest, evalDigest, unitsDigest)
              val linkKey =
                if canMemo orelse verify then
                  St.key ("link", [("std", D.stdName std),
                                   ("phasing", St.phasingString (#phasing opts)),
                                   ("entry", entryTag),
                                   ("units", unitsDigest),
                                   ("core", Pickle.hash (If.encodeCore (If.stripCoreSpansProg mainProg)))])
                else ""
            in
              case lookupLinkWith (codeConfig, linkKey) of
                SOME b => PlanCached b
              | NONE =>
                  let
                    val supportAbi = loadAbiLayerFiltered (supDir, "scm_support")
                    val evalSupportOpt =
                      Option.map (fn d => loadAbiLayerFiltered (d, "scm_eval_bridge")) evalDirOpt
                    val midMain0 = materializeBootGlobalsForMidWith (std, alreadyOwnedBoot, mainProg)
                    val optOpts = scmOptOptionsForLevel ()
                    val () =
                      if Pass.asked (Pass.dumpAfter, "scmopt") then
                        ignore (Pass.stage {
                          name = "scmopt",
                          showIn = NONE,
                          show = fn (r : ScmOpt.opt_result) => CT.show (#program r),
                          check = fn _ => (),
                          size = fn (r : ScmOpt.opt_result) => String.size (CT.show (#program r))
                        } ScmOpt.optimize (optOpts, midMain0))
                      else ()
                    val evalProcs =
                      case evalSupportOpt of
                        SOME el => buildEvalImportedProcsFor (el, alreadyOwnedBoot, midMain0)
                      | NONE => []
                    val toMidOpts : ScmToMid.options = {
                      support = SOME supportAbi,
                      evalSupport = evalSupportOpt,
                      optOptions = optOpts,
                      importedProcs = allProcs @ evalProcs,
                      importedGlobals = allGlobals,
                      entry = entryMode,
                      initRuntime = null unitInfo
                    }
                    val () =
                      if Pass.asked (Pass.dumpAfter, "scmtomid") then
                        ignore (Pass.stage {
                          name = "scmtomid",
                          showIn = NONE,
                          show = fn (l : ScmToMid.lowered) => MidText.show (#mid l),
                          check = fn _ => (),
                          size = fn (l : ScmToMid.lowered) => Mid.size (#mid l)
                        } ScmToMid.lower (toMidOpts, midMain0))
                      else ()
                    val {unit = mainUnit, evalReachable = mainEval, ...} =
                      ScmToMid.compileUnit ({identity = "rscheme:main", lower = toMidOpts}, midMain0)
                    val useEval = anyEval orelse mainEval
                    val baseOpt =
                      selectPrelinkedBase {
                        opts = opts,
                        progName = progName,
                        target = target,
                        codeFp = codeFp,
                        std = std,
                        phasing = #phasing opts,
                        useEval = useEval,
                        supportDigest = supportDigest,
                        evalDigest = evalDigest,
                        unitInfo = unitInfo
                      }
                  in
                    case baseOpt of
                      SOME {basePath, prefixCount} =>
                        PlanUseBase {
                          basePath = basePath,
                          prefixCount = prefixCount,
                          mainUnit = mainUnit,
                          codeConfig = codeConfig,
                          codeSettings = codeSettings,
                          linkKey = linkKey,
                          verifyFullOpt =
                            if verify then
                              SOME {useEval = useEval, evalDirOpt = evalDirOpt}
                            else NONE
                        }
                    | NONE =>
                        PlanFullLink {
                          mainUnit = mainUnit,
                          useEval = useEval,
                          evalDirOpt = evalDirOpt,
                          codeConfig = codeConfig,
                          codeSettings = codeSettings,
                          linkKey = linkKey
                        }
                  end
            end

          val plan = compilePlanPhase ()
        in
          (case plan of
            PlanCached b => (writeBytes (out, b); sayLink "cached")
          | PlanUseBase {basePath, prefixCount, mainUnit, codeConfig, codeSettings, linkKey, verifyFullOpt} =>
              let
                val tailInfo = List.drop (unitInfo, prefixCount)
                val tailSchemeUnits = List.map (fn (_, _, _, loc) => loadLocUnit loc) tailInfo @ [mainUnit]
                val () =
                  linkWithBase {
                    basePath = basePath,
                    tailUnits = tailSchemeUnits @ [MidSupport.ending supDir],
                    target = target,
                    out = out
                  }
                val outBytes = bytesOf out
                val () =
                  case verifyFullOpt of
                    NONE => ()
                  | SOME {useEval, evalDirOpt} =>
                      let
                        val fullSupport = ScmSupportAbi.loadDir supDir
                        val supportUnits = ScmSupportAbi.units fullSupport
                        val evalUnits =
                          if not useEval then []
                          else
                            case evalDirOpt of
                              SOME ed => StoreCli.filterDeltaEvalUnits (supportUnits, ScmSupportAbi.units (ScmSupportAbi.loadDir ed))
                            | NONE => []
                        val fullSchemeUnits = List.map (fn (_, _, _, loc) => loadLocUnit loc) unitInfo @ [mainUnit]
                        val tmpOut = out ^ ".verify.tmp"
                        val () =
                          ScmSupportAbi.linkWithSupport {
                            supportUnits = supportUnits,
                            evalUnits = evalUnits,
                            schemeUnits = fullSchemeUnits,
                            target = target,
                            out = tmpOut
                          }
                        val fullBytes = bytesOf tmpOut
                        val () = OS.FileSys.remove tmpOut handle OS.SysErr _ => ()
                      in
                        if outBytes = fullBytes then ()
                        else raise Error ("--verify-store: prelinked base differs from full link: " ^ basePath)
                      end
                val () =
                  if verify andalso canMemo then
                    case St.lookupLink {
                           storeDir = storeDir,
                           readLayers = readLayers,
                           config = codeConfig,
                           key = linkKey,
                           lintLevel = St.codeLintLevel (),
                           verify = true,
                           onVerifyError = Error
                         } of
                      SOME oldB =>
                        if outBytes = oldB then ()
                        else raise Error "--verify-store: linked bytecode differs from store entry"
                    | NONE => storeLinkWith (codeConfig, codeSettings, linkKey, outBytes)
                  else storeLinkWith (codeConfig, codeSettings, linkKey, outBytes)
              in
                sayLink (if verify then "compiled (verified)" else "compiled")
              end
          | PlanFullLink {mainUnit, useEval, evalDirOpt, codeConfig, codeSettings, linkKey} =>
              let
                val fullSupport = ScmSupportAbi.loadDir supDir
                val supportUnits = ScmSupportAbi.units fullSupport
                val evalUnits =
                  if not useEval then []
                  else
                    case evalDirOpt of
                      SOME ed => StoreCli.filterDeltaEvalUnits (supportUnits, ScmSupportAbi.units (ScmSupportAbi.loadDir ed))
                    | NONE => []
                val schemeUnits = List.map (fn (_, _, _, loc) => loadLocUnit loc) unitInfo @ [mainUnit]
                val () =
                  ScmSupportAbi.linkWithSupport {
                    supportUnits = supportUnits,
                    evalUnits = evalUnits,
                    schemeUnits = schemeUnits,
                    target = target,
                    out = out
                  }
                val outBytes = bytesOf out
                val () =
                  if verify andalso canMemo then
                    case St.lookupLink {
                           storeDir = storeDir,
                           readLayers = readLayers,
                           config = codeConfig,
                           key = linkKey,
                           lintLevel = St.codeLintLevel (),
                           verify = true,
                           onVerifyError = Error
                         } of
                      SOME oldB =>
                        if outBytes = oldB then ()
                        else raise Error "--verify-store: linked bytecode differs from store entry"
                    | NONE => storeLinkWith (codeConfig, codeSettings, linkKey, outBytes)
                  else storeLinkWith (codeConfig, codeSettings, linkKey, outBytes)
              in
                sayLink (if verify then "compiled (verified)" else "compiled")
              end);
          MidNative.write (out, Error)
        end
    end

  fun emitStdlib (opts : O.options, progName : string, outDir : string) : unit =
    let
      val savedTarget = !CompilerSettings.target
      val savedLevel = !Pass.level
      val shareDir = findShareDir (opts, progName)
      val shareCanon = St.canonDir shareDir
      val supRoot = findSupportDir (opts, progName)
      val () = ensureDir outDir
      val ifacesDir = pathJoin (outDir, "ifaces")
      val regDir = pathJoin (outDir, "registers")
      val stackDir = pathJoin (outDir, "stack")
      val reg2Dir = pathJoin (outDir, "registers-O2")
      val stack2Dir = pathJoin (outDir, "stack-O2")
      val () = ensureDir ifacesDir
      val () = ensureDir regDir
      val () = ensureDir stackDir
      val () = ensureDir reg2Dir
      val () = ensureDir stack2Dir

      val supRegDir = pathJoin (supRoot, "registers")
      val supStackDir = pathJoin (supRoot, "stack")
      val supRegAbi = loadAbiLayerFiltered (supRegDir, "scm_support")
      val supStackAbi = loadAbiLayerFiltered (supStackDir, "scm_support")
      val supRegDig = fastAbiLayerDigest supRegDir
      val supStackDig = fastAbiLayerDigest supStackDir

      fun resolveEvalDir (tgt : string) : (string * ScmSupportAbi.layer * string) option =
        case findEvalSupportDir (opts, progName) of
          NONE => NONE
        | SOME evalRoot =>
            let val evalDir = pathJoin (evalRoot, tgt) in
              if fileExists (pathJoin (evalDir, "units")) then
                SOME (evalDir, loadAbiLayerFiltered (evalDir, "scm_eval_bridge"), fastAbiLayerDigest evalDir)
              else NONE
            end

      val evalRegInfoOpt = resolveEvalDir "registers"
      val evalStackInfoOpt = resolveEvalDir "stack"
      val hasEval = Option.isSome evalRegInfoOpt andalso Option.isSome evalStackInfoOpt
      val evalRegOpt = Option.map (fn (_, el, d) => (el, d)) evalRegInfoOpt
      val evalStackOpt = Option.map (fn (_, el, d) => (el, d)) evalStackInfoOpt

      val rbuNamesRev : string list ref = ref []
      val manifestRowsRev : string list ref = ref []

      fun unitIdentity (cfg : D.config, libName : Lib.lib_name) : string =
        "scm:" ^ D.stdName (#std cfg) ^ ":" ^ St.phasingString (#phasing cfg) ^ ":" ^ Lib.libNameToString libName

      fun unitStem (cfg : D.config, libName : Lib.lib_name) : string =
        let
          fun clean s =
            String.translate (fn c =>
              if Char.isAlphaNum c orelse c = #"-" orelse c = #"_" then String.str c
              else "_") s
        in
          clean (D.stdName (#std cfg)) ^ "_" ^ St.phasingString (#phasing cfg) ^ "_" ^
          String.concatWith "_" (List.map clean libName)
        end

      type level_code_info = {
        procs : ScmToMid.exported_proc list,
        globals : ScmToMid.exported_global list,
        codeDig : string
      }

      type emitted_rec = {
        iface : If.t,
        rEntry : resolved_entry,
        program : C.program,
        fp : string,
        stem : string,
        o1 : level_code_info,
        o2 : level_code_info
      }

      val emittedByCfgKey : emitted_rec StringMap.map ref = ref StringMap.empty

      fun cfgKey (cfg : D.config, libKey : string) : string =
        D.stdName (#std cfg) ^ "|" ^ St.phasingString (#phasing cfg) ^ "|" ^ libKey

      fun emitForCfg (cfg : D.config, rootNames : Lib.lib_name list) : unit =
        let
          val libOpts : Lib.options = {
            dialect = cfg,
            libDirs = [],
            shareDir = SOME shareCanon,
            version = Config.version,
            littleEndian = NONE,
            isWindows = NONE,
            builtinLibs = buildRschemeBuiltinLibs (#std cfg),
            includeBuiltinDefaults = true,
            defaultEnvWhenNoImport = true
          }
          val fileHashes : string StringMap.map ref = ref StringMap.empty
          fun hashOfFile (p : string) : string =
            case StringMap.find (!fileHashes, p) of
              SOME h => h
            | NONE =>
                let val h = Pickle.hash (readFile p) in
                  fileHashes := StringMap.insert (!fileHashes, p, h);
                  h
                end
          fun incUsageKey (libSourceFile : string, incPath : string) : string =
            let val cp = St.canonDir incPath in
              if shareCanon <> "" andalso String.isPrefix (shareCanon ^ "/") cp then
                "$share/" ^ String.extract (cp, String.size shareCanon + 1, NONE)
              else if libSourceFile <> "" andalso not (String.isPrefix "<" libSourceFile) then
                let val libDir = St.canonDir (dirOfFile libSourceFile) in
                  if libDir <> "" andalso String.isPrefix (libDir ^ "/") cp then
                    "$lib/" ^ String.extract (cp, String.size libDir + 1, NONE)
                  else cp
                end
              else cp
            end
          fun hasLib (nm : Lib.lib_name) : bool =
            Lib.libraryExists (libOpts, [], nm)

          val explicitBuiltins : resolved_entry StringMap.map =
            List.foldl (fn (b : Lib.builtin_lib, m) =>
              StringMap.insert (m, Lib.libNameKey (#name b), {
                name = #name b, version = #version b, exports = #exports b,
                hiddenExports = [], origins = StringMap.empty
              })) StringMap.empty (#builtinLibs libOpts)
          val defaultBuiltins : resolved_entry StringMap.map =
            List.foldl (fn (b : Lib.builtin_lib, m) =>
              let val k = Lib.libNameKey (#name b) in
                if StringMap.member (m, k) then m
                else StringMap.insert (m, k, {
                  name = #name b, version = #version b, exports = #exports b,
                  hiddenExports = [], origins = StringMap.empty
                })
              end) explicitBuiltins (defaultBuiltinLibs libOpts)

          val libsMap : Lib.library_def StringMap.map ref = ref StringMap.empty
          val visited : StringSet.set ref = ref StringSet.empty
          val parsedCache : Lib.library_def list StringMap.map ref = ref StringMap.empty

          fun getFileLibs (allowSrfi : bool, libNameOpt : Lib.lib_name option, path : string) =
            let val ck = (if allowSrfi then "1:" else "0:") ^ path in
              case StringMap.find (!parsedCache, ck) of
                SOME ls => ls
              | NONE =>
                  let
                    val parseOpts =
                      if allowSrfi then
                        withExtraSrfi (libOpts, Option.mapPartial isSrfiLibName libNameOpt)
                      else libOpts
                    val ls = Lib.parseFileLibraries (parseOpts, path)
                  in
                    parsedCache := StringMap.insert (!parsedCache, ck, ls);
                    ls
                  end
            end

          fun loadRec (allowSrfi : bool, name : Lib.lib_name) : unit =
            let val k = Lib.libNameKey name in
              if StringSet.member (!visited, k) then ()
              else (
                visited := StringSet.add (!visited, k);
                if StringMap.member (explicitBuiltins, k) then ()
                else
                  case findLibraryFileWithSrfi (libOpts, allowSrfi, name) of
                    SOME path =>
                      let
                        val allowFileSrfi = allowSrfi andalso isShareSrfiPath (libOpts, name, path)
                        val nextAllowSrfi = isShareSrfiPath (libOpts, name, path)
                        val ls = getFileLibs (allowFileSrfi, SOME name, path)
                        val lib =
                          case List.find (fn (fl : Lib.library_def) => Lib.libNameEq (#name fl, name)) ls of
                            SOME fl => fl
                          | NONE => raise Error ("emit-stdlib: file " ^ path ^ " does not define " ^ Lib.libNameToString name)
                      in
                        libsMap := StringMap.insert (!libsMap, k, lib);
                        List.app (fn imp =>
                          loadRec (nextAllowSrfi, #1 (Lib.importSetTarget imp))) (#imports lib)
                      end
                  | NONE =>
                      if StringMap.member (defaultBuiltins, k) then ()
                      else raise Error ("emit-stdlib: library not found: " ^ Lib.libNameToString name)
              )
            end

          val () = List.app (fn r => loadRec (false, r)) rootNames

          val stateMap : int StringMap.map ref = ref StringMap.empty
          val sortedKeysRev : string list ref = ref []
          fun topoVisit (name : Lib.lib_name) : unit =
            let val k = Lib.libNameKey name in
              case StringMap.find (!stateMap, k) of
                SOME 2 => ()
              | SOME 1 => raise Error ("emit-stdlib: circular dependency at " ^ Lib.libNameToString name)
              | _ =>
                  case StringMap.find (!libsMap, k) of
                    NONE => stateMap := StringMap.insert (!stateMap, k, 2)
                  | SOME lib =>
                      (stateMap := StringMap.insert (!stateMap, k, 1);
                       List.app (fn imp => topoVisit (#1 (Lib.importSetTarget imp))) (#imports lib);
                       stateMap := StringMap.insert (!stateMap, k, 2);
                       sortedKeysRev := k :: !sortedKeysRev)
            end
          val () = List.app topoVisit rootNames
          val sortedKeys = List.rev (!sortedKeysRev)

          val resolvedMap : resolved_entry StringMap.map ref = ref defaultBuiltins
          val lazyUnitsRev : lazy_compiled_unit list ref = ref []
          val depFps : string StringMap.map ref = ref StringMap.empty
          val unitDepsMap : Lib.lib_name list StringMap.map ref = ref StringMap.empty
          val unitProcsMapO1 : ScmToMid.exported_proc list StringMap.map ref = ref StringMap.empty
          val unitGlobalsMapO1 : ScmToMid.exported_global list StringMap.map ref = ref StringMap.empty
          val bootGlobalsMapO1 : ScmToMid.exported_global StringMap.map ref = ref StringMap.empty
          val unitProcsMapO2 : ScmToMid.exported_proc list StringMap.map ref = ref StringMap.empty
          val unitGlobalsMapO2 : ScmToMid.exported_global list StringMap.map ref = ref StringMap.empty
          val bootGlobalsMapO2 : ScmToMid.exported_global StringMap.map ref = ref StringMap.empty

          fun transDepKeysOf (directDeps : Lib.lib_name list) : string list =
            let
              val seen : StringSet.set ref = ref StringSet.empty
              fun visit nm =
                let val k = Lib.libNameKey nm in
                  if StringSet.member (!seen, k) then ()
                  else (
                    seen := StringSet.add (!seen, k);
                    case StringMap.find (!unitDepsMap, k) of
                      SOME ds => List.app visit ds
                    | NONE => ()
                  )
                end
              val () = List.app visit directDeps
            in
              List.filter (fn k => StringSet.member (!seen, k)) sortedKeys
            end

          fun processOne (libKey : string) : unit =
            case StringMap.find (!libsMap, libKey) of
              NONE => ()
            | SOME lib =>
                let
                  val ck = cfgKey (cfg, libKey)
                in
                  case StringMap.find (!emittedByCfgKey, ck) of
                    SOME prev =>
                      let
                        val iface = #iface prev
                        val directDeps = List.map #1 (#deps (#lib iface))
                        val o1 = #o1 prev
                        val o2 = #o2 prev
                      in
                        unitDepsMap := StringMap.insert (!unitDepsMap, libKey, directDeps);
                        depFps := StringMap.insert (!depFps, libKey, #fp prev);
                        unitProcsMapO1 := StringMap.insert (!unitProcsMapO1, libKey, #procs o1);
                        unitGlobalsMapO1 := StringMap.insert (!unitGlobalsMapO1, libKey, #globals o1);
                        List.app (fn (eg : ScmToMid.exported_global) =>
                          if #libPath (#lib eg) = ["$boot"] then
                            bootGlobalsMapO1 := StringMap.insert (!bootGlobalsMapO1, C.libRefToString (#lib eg) ^ "#" ^ Int.toString (#slot eg), eg)
                          else ()) (#globals o1);
                        unitProcsMapO2 := StringMap.insert (!unitProcsMapO2, libKey, #procs o2);
                        unitGlobalsMapO2 := StringMap.insert (!unitGlobalsMapO2, libKey, #globals o2);
                        List.app (fn (eg : ScmToMid.exported_global) =>
                          if #libPath (#lib eg) = ["$boot"] then
                            bootGlobalsMapO2 := StringMap.insert (!bootGlobalsMapO2, C.libRefToString (#lib eg) ^ "#" ^ Int.toString (#slot eg), eg)
                          else ()) (#globals o2);
                        resolvedMap := StringMap.insert (!resolvedMap, libKey, #rEntry prev);
                        lazyUnitsRev := {iface = #lib iface, getProgram = fn () => #program prev} :: !lazyUnitsRev
                      end
                  | NONE =>
                      let
                        val srcFile = #sourceFile lib
                        val srcHash = hashOfFile srcFile
                        val extraUsages : St.usage list ref = ref [("src", srcHash)]
                        val extraSeen : StringSet.set ref = ref (StringSet.singleton "src")
                        fun addExtra (uk, uv) =
                          if StringSet.member (!extraSeen, uk) then ()
                          else (extraSeen := StringSet.add (!extraSeen, uk); extraUsages := (uk, uv) :: !extraUsages)
                        fun onInc p = addExtra ("inc " ^ incUsageKey (srcFile, p), hashOfFile p)
                        fun hasLibTracked nm =
                          let val ok = hasLib nm in
                            addExtra ("haslib " ^ Lib.libNameKey nm, if ok then "1" else "0");
                            ok
                          end

                        val (cUnit, rEntry, originRows) =
                          compileSingleLibraryUnitLazy (libOpts, hasLibTracked, onInc, List.rev (!lazyUnitsRev), !resolvedMap, lib)

                        val libIface = #iface cUnit
                        val coreProg = #program cUnit
                        val coreHash = Pickle.hash (If.encodeCore coreProg)
                        val evalReach = isEvalReachableProg coreProg
                        val directDeps = List.map #1 (#deps libIface)
                        val () = unitDepsMap := StringMap.insert (!unitDepsMap, libKey, directDeps)
                        val transKeys = transDepKeysOf directDeps
                        val unitId = unitIdentity (cfg, #name lib)
                        val stem = unitStem (cfg, #name lib)

                        fun emitLevel
                            (optLvl : int,
                             regOutDir : string,
                             stackOutDir : string,
                             procsMap : ScmToMid.exported_proc list StringMap.map ref,
                             globalsMap : ScmToMid.exported_global list StringMap.map ref,
                             bootMap : ScmToMid.exported_global StringMap.map ref)
                            : level_code_info =
                          let
                            val depProcs =
                              List.concat (List.map (fn dk => Option.getOpt (StringMap.find (!procsMap, dk), [])) transKeys)
                            val depGlobals =
                              List.concat (List.map (fn dk => Option.getOpt (StringMap.find (!globalsMap, dk), [])) transKeys)
                            val depGlobalKeySet =
                              List.foldl (fn (eg : ScmToMid.exported_global, s) =>
                                StringSet.add (s, C.libRefToString (#lib eg) ^ "#" ^ Int.toString (#slot eg)))
                                StringSet.empty depGlobals
                            val extraBootGlobals =
                              if StringMap.isEmpty (!bootMap) then []
                              else
                                let val seen = ref depGlobalKeySet in
                                  List.mapPartial (fn (lref, slot, _) =>
                                    if #libPath lref = ["$boot"] then
                                      let val gk = C.libRefToString lref ^ "#" ^ Int.toString slot in
                                        if StringSet.member (!seen, gk) then NONE
                                        else
                                          case StringMap.find (!bootMap, gk) of
                                            SOME eg => (seen := StringSet.add (!seen, gk); SOME eg)
                                          | NONE => NONE
                                      end
                                    else NONE) (#globals coreProg)
                                end
                            val unitImpGlobals = depGlobals @ extraBootGlobals
                            val alreadyOwned =
                              List.foldl (fn (eg : ScmToMid.exported_global, s) =>
                                StringSet.add (s, C.libRefToString (#lib eg) ^ "#" ^ Int.toString (#slot eg)))
                                StringSet.empty unitImpGlobals
                            val impDigest =
                              Pickle.hash (If.encodeExportedProcs depProcs ^ "\000" ^ If.encodeExportedGlobals unitImpGlobals)
                            val midProg0 = materializeBootGlobalsForMidWith (#std cfg, alreadyOwned, coreProg)
                            val () = Pass.level := optLvl
                            val optOpts = scmOptOptionsForLevel ()

                            fun emitTargetUnit (tgt : string, tgtDir : string, supLayer : ScmSupportAbi.layer, evalOpt : (ScmSupportAbi.layer * string) option) =
                              let
                                val () = CompilerSettings.target := tgt
                                val () = StoreCli.setTargetOpcodes tgt
                                val fp = MidPipeline.fingerprint ()
                                val evalSupportOpt =
                                  if evalReach then Option.map #1 evalOpt else NONE
                                val evalProcs =
                                  case evalSupportOpt of
                                    SOME el => buildEvalImportedProcsFor (el, alreadyOwned, midProg0)
                                  | NONE => []
                                val toMidOpts : ScmToMid.options = {
                                  support = SOME supLayer,
                                  evalSupport = evalSupportOpt,
                                  optOptions = optOpts,
                                  importedProcs = depProcs @ evalProcs,
                                  importedGlobals = unitImpGlobals,
                                  entry = ScmToMid.EntryLibrary,
                                  initRuntime = false
                                }
                                val {unit, procs, globals, evalReachable = evalR} =
                                  ScmToMid.compileUnit ({identity = unitId, lower = toMidOpts}, midProg0)
                                val meta : If.code_meta = {
                                  procs = procs,
                                  globals = globals,
                                  evalReachable = evalR
                                }
                              in
                                UnitFile.write (pathJoin (tgtDir, stem ^ ".rbu"), fp, unit);
                                writeBytes (pathJoin (tgtDir, stem ^ ".meta"), If.encodeCodeMeta meta);
                                meta
                              end

                            val metaReg = emitTargetUnit ("registers", regOutDir, supRegAbi, evalRegOpt)
                            val _ = emitTargetUnit ("stack", stackOutDir, supStackAbi, evalStackOpt)
                            val codeDig = unitCodeDigest (coreHash, impDigest, metaReg)
                          in
                            procsMap := StringMap.insert (!procsMap, libKey, #procs metaReg);
                            globalsMap := StringMap.insert (!globalsMap, libKey, #globals metaReg);
                            List.app (fn (eg : ScmToMid.exported_global) =>
                              if #libPath (#lib eg) = ["$boot"] then
                                bootMap := StringMap.insert (!bootMap, C.libRefToString (#lib eg) ^ "#" ^ Int.toString (#slot eg), eg)
                              else ()) (#globals metaReg);
                            {procs = #procs metaReg, globals = #globals metaReg, codeDig = codeDig}
                          end

                        val o1Info = emitLevel (1, regDir, stackDir, unitProcsMapO1, unitGlobalsMapO1, bootGlobalsMapO1)
                        val o2Info = emitLevel (2, reg2Dir, stack2Dir, unitProcsMapO2, unitGlobalsMapO2, bootGlobalsMapO2)

                        val depUsageList =
                          List.map (fn (depNm, _) =>
                            let val dk = Lib.libNameKey depNm in
                              ("dep " ^ dk, Option.getOpt (StringMap.find (!depFps, dk), "-"))
                            end) (#deps libIface)
                        val depFpRows =
                          List.map (fn (depNm, _) =>
                            let val dk = Lib.libNameKey depNm in
                              (depNm, Option.getOpt (StringMap.find (!depFps, dk), ""))
                            end) (#deps libIface)
                        val allUsages =
                          sortBy (fn ((a, _), (b, _)) => String.compare (a, b)) (depUsageList @ !extraUsages)
                        val ifaceRec : If.t = {
                          lib = libIface,
                          evalReachable = evalReach,
                          depFingerprints = depFpRows,
                          origins = sortBy (fn ((a, _), (b, _)) => String.compare (a, b)) originRows,
                          exportedProcs = [],
                          exportedGlobals = []
                        }
                        val fp = If.fingerprint ifaceRec
                        val () = writeBytes (pathJoin (ifacesDir, stem ^ ".cli"),
                                             If.encodeStdlibUnit {iface = ifaceRec, usages = allUsages, core = coreProg})
                        val recEntry : emitted_rec = {
                          iface = ifaceRec,
                          rEntry = rEntry,
                          program = coreProg,
                          fp = fp,
                          stem = stem,
                          o1 = o1Info,
                          o2 = o2Info
                        }
                      in
                        rbuNamesRev := (stem ^ ".rbu") :: !rbuNamesRev;
                        manifestRowsRev := (unitId ^ "\t" ^ stem ^ ".cli\t" ^ stem ^ ".rbu") :: !manifestRowsRev;
                        emittedByCfgKey := StringMap.insert (!emittedByCfgKey, ck, recEntry);
                        depFps := StringMap.insert (!depFps, libKey, fp);
                        resolvedMap := StringMap.insert (!resolvedMap, libKey, rEntry);
                        lazyUnitsRev := {iface = libIface, getProgram = fn () => coreProg} :: !lazyUnitsRev
                      end
                end
        in
          List.app processOne sortedKeys
        end

      val r7rsNoEvalLibs = [
        ["scheme", "base"], ["scheme", "case-lambda"], ["scheme", "char"],
        ["scheme", "complex"], ["scheme", "cxr"], ["scheme", "file"],
        ["scheme", "inexact"], ["scheme", "lazy"], ["scheme", "process-context"],
        ["scheme", "read"], ["scheme", "time"], ["scheme", "write"]
      ]
      val r7rsEvalLibs = [
        ["scheme", "eval"], ["scheme", "load"], ["scheme", "repl"], ["scheme", "r5rs"]
      ]
      val r6rsLibs = [
        ["rnrs", "base"], ["rnrs", "unicode"], ["rnrs", "bytevectors"],
        ["rnrs", "lists"], ["rnrs", "sorting"], ["rnrs", "control"],
        ["rnrs", "records", "procedural"], ["rnrs", "records", "inspection"],
        ["rnrs", "records", "syntactic"], ["rnrs", "exceptions"],
        ["rnrs", "conditions"], ["rnrs", "io", "ports"], ["rnrs", "io", "simple"],
        ["rnrs", "files"], ["rnrs", "programs"],
        ["rnrs", "arithmetic", "fixnums"], ["rnrs", "arithmetic", "flonums"],
        ["rnrs", "arithmetic", "bitwise"], ["rnrs", "syntax-case"],
        ["rnrs", "hashtables"], ["rnrs", "enums"], ["rnrs"],
        ["rnrs", "eval"], ["rnrs", "mutable-pairs"],
        ["rnrs", "mutable-strings"], ["rnrs", "r5rs"]
      ]
      val srfiLibs = List.map (fn n => ["srfi", Int.toString n]) O.supportedSrfis

      val cfgR7 = {std = D.R7rsSmall, phasing = D.Explicit, exts = D.emptyExts}
      val cfgR7Srfi = {std = D.R7rsSmall, phasing = D.Explicit, exts = {srfi = O.supportedSrfis, r4rsMacros = false}}
      val cfgR6Exp = {std = D.R6rs, phasing = D.Explicit, exts = D.emptyExts}
      val cfgR6ExpSrfi = {std = D.R6rs, phasing = D.Explicit, exts = {srfi = O.supportedSrfis, r4rsMacros = false}}
      val cfgR6Imp = {std = D.R6rs, phasing = D.Implicit, exts = D.emptyExts}
      val cfgR6ImpSrfi = {std = D.R6rs, phasing = D.Implicit, exts = {srfi = O.supportedSrfis, r4rsMacros = false}}

      fun lookupEmitted (cfg : D.config, libName : Lib.lib_name) : emitted_rec =
        case StringMap.find (!emittedByCfgKey, cfgKey (cfg, Lib.libNameKey libName)) of
          SOME r => r
        | NONE => raise Error ("emit-stdlib: missing emitted unit " ^ Lib.libNameToString libName)

      fun emitTargetBases (optLvl : int, tgt : string, tgtDir : string, supDir : string, supDig : string,
                           evalDirOpt : (string * string) option) : unit =
        let
          val () = Pass.level := optLvl
          val supLayer = ScmSupportAbi.loadDir supDir
          val (supUnits, _) = MidSupport.parted (ScmSupportAbi.units supLayer)   (* the end comes behind the base *)
          fun readRbu (stem : string) : Link.unitCode =
            #2 (UnitFile.readFile (pathJoin (tgtDir, stem ^ ".rbu")))
          fun codeDigOf (r : emitted_rec) : string =
            if optLvl >= 2 then #codeDig (#o2 r) else #codeDig (#o1 r)
          fun fpAndCd (r : emitted_rec) : string =
            #fp r ^ ":" ^ codeDigOf r
          val r7Base = lookupEmitted (cfgR7, ["scheme", "base"])
          val r6ExpClosure =
            List.map (fn nm => lookupEmitted (cfgR6Exp, nm))
                     [["rnrs", "records", "procedural"], ["rnrs", "conditions"], ["rnrs", "exceptions"], ["rnrs", "base"]]
          val r6ImpClosure =
            List.map (fn nm => lookupEmitted (cfgR6Imp, nm))
                     [["rnrs", "records", "procedural"], ["rnrs", "conditions"], ["rnrs", "exceptions"], ["rnrs", "base"]]
          val r6ExpIoClosure = List.map (fn nm => lookupEmitted (cfgR6Exp, nm)) r6IoClosureNames
          val r6ImpIoClosure = List.map (fn nm => lookupEmitted (cfgR6Imp, nm)) r6IoClosureNames
        in
          writePrelinkedBase {
            baseDigest = Pickle.hash (supDig ^ "\nnone\nsupport"),
            target = tgt,
            units = supUnits,
            outPath = pathJoin (tgtDir, "base_support.rbl")
          };
          writePrelinkedBase {
            baseDigest = Pickle.hash (supDig ^ "\nnone\nr7rs:" ^ fpAndCd r7Base),
            target = tgt,
            units = supUnits @ [readRbu (#stem r7Base)],
            outPath = pathJoin (tgtDir, "base_r7rs.rbl")
          };
          writePrelinkedBase {
            baseDigest = Pickle.hash (supDig ^ "\nnone\nr6rs:explicit:" ^ String.concatWith "," (List.map fpAndCd r6ExpClosure)),
            target = tgt,
            units = supUnits @ List.map (readRbu o #stem) r6ExpClosure,
            outPath = pathJoin (tgtDir, "base_r6rs_exp.rbl")
          };
          writePrelinkedBase {
            baseDigest = Pickle.hash (supDig ^ "\nnone\nr6rs:implicit:" ^ String.concatWith "," (List.map fpAndCd r6ImpClosure)),
            target = tgt,
            units = supUnits @ List.map (readRbu o #stem) r6ImpClosure,
            outPath = pathJoin (tgtDir, "base_r6rs_imp.rbl")
          };
          writePrelinkedBase {
            baseDigest = Pickle.hash (supDig ^ "\nnone\nr6rs_io:explicit:" ^ String.concatWith "," (List.map fpAndCd r6ExpIoClosure)),
            target = tgt,
            units = supUnits @ List.map (readRbu o #stem) r6ExpIoClosure,
            outPath = pathJoin (tgtDir, "base_r6rs_io_exp.rbl")
          };
          writePrelinkedBase {
            baseDigest = Pickle.hash (supDig ^ "\nnone\nr6rs_io:implicit:" ^ String.concatWith "," (List.map fpAndCd r6ImpIoClosure)),
            target = tgt,
            units = supUnits @ List.map (readRbu o #stem) r6ImpIoClosure,
            outPath = pathJoin (tgtDir, "base_r6rs_io_imp.rbl")
          };
          case evalDirOpt of
            NONE => ()
          | SOME (evalDir, evalDig) =>
              let
                val evalLayer = ScmSupportAbi.loadDir evalDir
                val evalUnits = StoreCli.filterDeltaEvalUnits (ScmSupportAbi.units supLayer, ScmSupportAbi.units evalLayer)
              in
                writePrelinkedBase {
                  baseDigest = Pickle.hash (supDig ^ "\n" ^ evalDig ^ "\nsupport"),
                  target = tgt,
                  units = supUnits @ evalUnits,
                  outPath = pathJoin (tgtDir, "base_support_eval.rbl")
                };
                writePrelinkedBase {
                  baseDigest = Pickle.hash (supDig ^ "\n" ^ evalDig ^ "\nr7rs:" ^ fpAndCd r7Base),
                  target = tgt,
                  units = supUnits @ evalUnits @ [readRbu (#stem r7Base)],
                  outPath = pathJoin (tgtDir, "base_r7rs_eval.rbl")
                }
              end
        end
    in
      (emitForCfg (cfgR7, if hasEval then r7rsNoEvalLibs @ r7rsEvalLibs else r7rsNoEvalLibs);
       emitForCfg (cfgR7Srfi, r7rsNoEvalLibs @ srfiLibs);
       emitForCfg (cfgR6Exp, r6rsLibs);
       emitForCfg (cfgR6ExpSrfi, r6rsLibs @ srfiLibs);
       emitForCfg (cfgR6Imp, r6rsLibs);
       emitForCfg (cfgR6ImpSrfi, r6rsLibs @ srfiLibs);
       emitTargetBases (1, "registers", regDir, supRegDir, supRegDig, Option.map (fn (d, _, g) => (d, g)) evalRegInfoOpt);
       emitTargetBases (1, "stack", stackDir, supStackDir, supStackDig, Option.map (fn (d, _, g) => (d, g)) evalStackInfoOpt);
       emitTargetBases (2, "registers", reg2Dir, supRegDir, supRegDig, Option.map (fn (d, _, g) => (d, g)) evalRegInfoOpt);
       emitTargetBases (2, "stack", stack2Dir, supStackDir, supStackDig, Option.map (fn (d, _, g) => (d, g)) evalStackInfoOpt);
       Pass.level := savedLevel;
       CompilerSettings.target := savedTarget;
       StoreCli.setTargetOpcodes savedTarget;
       let
         val unitsTxt = String.concat (List.map (fn s => s ^ "\n") (List.rev (!rbuNamesRev)))
         val manifestTxt = String.concat (List.map (fn s => s ^ "\n") (List.rev (!manifestRowsRev)))
       in
         FileIo.writeText (pathJoin (regDir, "units"), unitsTxt);
         FileIo.writeText (pathJoin (stackDir, "units"), unitsTxt);
         FileIo.writeText (pathJoin (reg2Dir, "units"), unitsTxt);
         FileIo.writeText (pathJoin (stack2Dir, "units"), unitsTxt);
         FileIo.writeText (pathJoin (outDir, "stdlib.manifest"), manifestTxt)
       end)
      handle e =>
        (Pass.level := savedLevel;
         CompilerSettings.target := savedTarget;
         StoreCli.setTargetOpcodes savedTarget;
         raise e)
    end
end
