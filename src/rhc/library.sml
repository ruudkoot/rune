(* rhc's library (the haskell98 roadmap's D36, D37): the Report's 20 modules
   in share/rhc/haskell98, in the Report's own layout, and rhc's runtime
   layer in share/rhc/runtime, which `--share DIR` names (the wrapper bin/rhc
   gives it), what of it a program cannot import, and the two modules the
   Report names and never defines.

   Interim, until the overlay's entries are written (M17, M18; L tells F
   in impl/progress/f.md when a rule can go): the Report's illustrations
   are read as E16 read them (results/E16/norm_libs.py), so that the
   modules parse and their names resolve, each rule keeping the line it is
   on, so that a diagnostic of the library points at the Report's text.
   Each rule, and the entries of share/rhc/haskell98/overlay.tsv that
   replace it:

   - I1. The built-in types' `data` lines are the instances their
     `deriving` clauses name: ov.prelude.unit, ov.prelude.list,
     ov.prelude.tuples.
   - I2. An instance whose body is `...` has an empty body:
     ov.prelude.int, ov.prelude.integer, ov.prelude.float,
     ov.prelude.double, ov.preludeio.ioerror, ov.directory.permissions,
     ov.time.clocktime, ov.random.stdgen, ov.random.instances.
   - I3. A type whose constructors are elided or not given is
     `data T = PrimT`: ov.prelude.char, ov.prelude.io, ov.prelude.int,
     ov.prelude.integer, ov.prelude.float, ov.prelude.double,
     ov.preludeio.ioerror, ov.time.clocktime, ov.random.stdgen.
   - I4. `= ...` is `= primElided`: ov.prelude.seq, ov.prelude.io,
     ov.time.functions, ov.time.decodes.
   - I5. A signature with no binding is a primitive's, `x = primElided`:
     ov.directory.prims (and ov.io.handles, ov.cputime.prims,
     ov.system.prims, ov.random.global, where their names are so given).
   - I6. A module that names primElided imports it from PreludeBuiltin:
     goes with I4 and I5.
   - I7. PreludeBuiltin and UnicodePrims are no files: they are rhc's
     runtime in Core (CoreRuntime), and export the names of the primitives
     the library uses, with primElided; this is the library's form, not an
     interim one (L, M17).
   - I8. Every primitive has the type `forall a. a` (E16 typed the
     library so): the overlay's entries of I4, I5 and I7, which type them.

   A program's own module of any of these names is the program's: a
   module of the library has the identity `haskell98:` and its name.

   A library is a descriptor (the haskell2010 roadmap's D1, D25): its
   names, the stages' (HsLibraryNames: the prefix of its modules'
   identities, and the module of each role a stage names), the language
   its modules are read under whatever the program's, where its files are
   (`sources`), the modules a program cannot import, rhc's leaves, which no
   file holds, and the modules a program may import, which make's snapshot
   imports (`rhc --library-modules`). A program has one, which --language=
   chooses: nothing else in rhc names a library.

   Its files are its sources' under --share, in order: a directory, and the
   modules the library takes of it, every module where it names none; a
   module's first file is the one. So a runtime layer both editions'
   libraries share (D25's B) is a directory each names with the modules it
   takes, and a module there has the identity of the library that reads it
   all the same: no key or identity names a directory, so that moving a
   module between them is a change of the descriptor alone. *)
structure RhcLibrary =
struct
  (* a refusal of the command line's, which rhc says as it says
     RhcOptions.Usage (RhcMain.main): the library's own, as BasisManifest's
     is rune's, since the mutants of names (tests/runner/hsnames.sml) build
     this file with the renamer and not RhcOptions *)
  exception Usage of string

  (* a library: its names, its language, where its sources are, what of
     it a program cannot import, its leaves; `modules`, what a program may
     import of it that the snapshot holds (`--library-modules`), and
     `profiled`, what a program may import of it whose units are the
     profile's (--ffi-profile), which the snapshot does not hold, Foreign.*
     each reaching ForeignProfile (the haskell2010 roadmap's M16) *)
  type descriptor = {names : HsLibraryNames.t, language : HsLanguage.t,
                     sources : {dir : string, modules : string list option} list,
                     hidden : string list, leaves : (string * string list) list, modules : string list,
                     profiled : string list}

  (* the modules no file holds, and what they export *)
  val leaves98 =
    [("PreludeBuiltin",
      ["primAppendFile", "primCatch", "primCharToInt", "primElided", "primError", "primGetChar", "primGetContents",
       "primIOError", "primIntToChar", "primPutChar", "primReadFile", "primUserError", "primWriteFile"]),
     ("UnicodePrims",
      ["primUnicodeIsAlphaNum", "primUnicodeIsLower", "primUnicodeIsPrint", "primUnicodeIsUpper",
       "primUnicodeMaxChar", "primUnicodeToLower", "primUnicodeToUpper"])]

  (* 2010's: 98's, with three more of UnicodePrims for 2010's Data.Char (the
     haskell2010 roadmap's D26, M13): the general category, the title case
     and Unicode's White_Space property *)
  val leaves2010 =
    List.map (fn ("UnicodePrims", _) =>
                   ("UnicodePrims",
                    ["primUnicodeGeneralCategory", "primUnicodeIsAlphaNum", "primUnicodeIsLower", "primUnicodeIsPrint",
                     "primUnicodeIsUpper", "primUnicodeIsWhiteSpace", "primUnicodeMaxChar", "primUnicodeToLower",
                     "primUnicodeToTitle", "primUnicodeToUpper"])
               | l => l)
      leaves98

  (* The runtime layer both libraries take (the haskell2010 roadmap's D25,
     split where the editions differ, M12): PreludeRuntime and PreludeEnum,
     98's files, which every edition's takes, and PreludeRuntime2010, what
     2010's alone has *)
  val runtime = "runtime"
  val runtimeCommon = ["PreludeEnum", "PreludeRuntime"]

  (* Haskell 98's library: the modules a program cannot import are the
     three the Prelude is made of (chapter 8, D36), rhc's two of
     primitives, and rhc's own two of the library, PreludeRuntime and
     PreludeEnum (M17) *)
  val haskell98 : descriptor =
    {names = HsLibraryNames.haskell98, language = HsLanguage.ofEdition HsLanguage.Haskell98,
     sources = [{dir = "haskell98", modules = NONE}, {dir = runtime, modules = SOME runtimeCommon}],
     hidden = ["PreludeList", "PreludeText", "PreludeIO", "PreludeBuiltin", "UnicodePrims", "PreludeRuntime", "PreludeEnum"],
     leaves = leaves98,
     modules = ["Array", "Char", "Complex", "CPUTime", "Directory", "IO", "Ix", "List", "Locale", "Maybe", "Monad",
                "Numeric", "Random", "Ratio", "System", "Time"],
     profiled = []}

  (* the directory of the C ABI's profiles (the haskell2010 roadmap's
     M16b), share/rhc/ffi/LAYOUT, whose module ForeignProfile gives the
     representation of each C type of Foreign.C.Types and the sizes of
     Foreign.Storable's pointers: its source's directory is the profile's
     (`sources`) *)
  val ffi = "ffi"

  (* Haskell 2010's, share/rhc/haskell2010, read under 2010's language:
     its roles' modules are the ones its Prelude's code imports (T10:7543,
     8422; D23). Its modules join `modules` as the roadmap's M12 to M16 write
     them: the four printed modules (M12), the nine continuing ones (M13),
     Data.Bits, Data.Int and Data.Word (M14), Data.String, OverloadedStrings'
     class, which is no module of the Report (M22c), and Data.Kind, the name
     of the kind of types, which is none either (M19g); of the runtime layer
     it takes 2010's part too, hidden as the rest, and of the profile's
     directory ForeignProfile, hidden too (M16b); the 14 modules of Foreign
     (M16) are `profiled`, not `modules`, their units the profile's *)
  val haskell2010 : descriptor =
    {names = {prefix = "haskell2010", prelude = "Prelude", text = "PreludeText", ix = "Data.Ix", ratio = "Data.Ratio",
              builtin = "PreludeBuiltin"},
     language = HsLanguage.ofEdition HsLanguage.Haskell2010,
     sources = [{dir = "haskell2010", modules = NONE}, {dir = runtime, modules = SOME (runtimeCommon @ ["PreludeRuntime2010"])},
                {dir = ffi, modules = SOME ["ForeignProfile"]}],
     hidden = #hidden haskell98 @ ["PreludeRuntime2010", "ForeignProfile"], leaves = leaves2010,
     modules = ["Control.Monad", "Data.Array", "Data.Bits", "Data.Char", "Data.Complex", "Data.Int", "Data.Ix",
                "Data.Kind", "Data.List", "Data.Maybe", "Data.Ratio", "Data.String", "Data.Word", "Numeric", "System.Environment",
                "System.Exit", "System.IO", "System.IO.Error"],
     profiled = ["Foreign", "Foreign.C", "Foreign.C.Error", "Foreign.C.String", "Foreign.C.Types", "Foreign.ForeignPtr",
                 "Foreign.Marshal", "Foreign.Marshal.Alloc", "Foreign.Marshal.Array", "Foreign.Marshal.Error",
                 "Foreign.Marshal.Utils", "Foreign.Ptr", "Foreign.StablePtr", "Foreign.Storable"]}

  (* the program's library *)
  val current = ref haskell2010

  (* the library of the edition `e` *)
  fun ofEdition HsLanguage.Haskell98 = haskell98
    | ofEdition HsLanguage.Haskell2010 = haskell2010

  (* `select e` makes the library of the edition `e` the program's *)
  fun select e = current := ofEdition e

  fun names () = #names (!current)
  fun language () = #language (!current)
  fun modules () = #modules (!current)

  (* the library's name, the prefix of its modules' identities *)
  fun name () = #prefix (names ())

  (* where the libraries are: --share's DIR *)
  val share : string option ref = ref NONE

  fun identity m = HsLibraryNames.identity (names (), m)

  fun isLibrary id = HsLibraryNames.isLibrary (names (), id)

  (* ---- the C ABI's profile (the haskell2010 roadmap's M16b) ---- *)

  (* --ffi-profile=P, Rune's targets' names (docs/ffi/layout.md), each the
     layout of ffi/targets that is its directory under share/rhc/ffi; and
     `native`, the host's, the default *)
  val profiles = [("linux32", "linux-x86"), ("windows32", "windows-x86"), ("windows64", "windows-x86_64"),
                  ("aarch64", "linux-aarch64"), ("ppc64", "linux-ppc64")]
  val profileNames = "native" :: List.map #1 profiles
  val profile = ref "native"

  (* the layouts by the host's facts (RuneForeign.abiFacts): its
     architecture, whether char is signed, and the sizes of char, short,
     int, long, long long, a pointer, wchar_t, float, double and _Bool *)
  val layouts =
    [("linux-x86_64", "x86_64", true, [1, 2, 4, 8, 8, 8, 4, 4, 8, 1]),
     ("windows-x86_64", "x86_64", true, [1, 2, 4, 4, 8, 8, 2, 4, 8, 1]),
     ("linux-x86", "x86", true, [1, 2, 4, 4, 8, 4, 4, 4, 8, 1]),
     ("windows-x86", "x86", true, [1, 2, 4, 4, 8, 4, 2, 4, 8, 1]),
     ("linux-aarch64", "aarch64", false, [1, 2, 4, 8, 8, 8, 4, 4, 8, 1]),
     ("linux-ppc64", "powerpc64", false, [1, 2, 4, 8, 8, 8, 4, 4, 8, 1])]

  (* the host's facts, asked once, and NONE where the VM has none *)
  val hostFacts : {architecture : string, charSigned : bool, sizes : int list} option option ref = ref NONE
  fun host () =
    case !hostFacts of
      SOME f => f
    | NONE =>
        let
          val f =
            SOME (let
                    val {architecture, charSigned, scalars, ...} = RuneForeign.abiFacts ()
                    fun size n = case List.find (fn {name, ...} => name = n) scalars of SOME {size, ...} => size | NONE => 0
                  in
                    {architecture = architecture, charSigned = charSigned,
                     sizes = List.map size ["char", "short", "int", "long", "longLong", "pointer", "wchar", "float",
                                            "double", "bool"]}
                  end)
            handle _ => NONE
        in
          hostFacts := SOME f; f
        end

  (* the profile's layout: a named one's, or the host's where its facts are
     a layout's; NONE where they are none, which only a module that needs
     ForeignProfile refuses (`sources`), so that a 2010 program with no
     Foreign.* compiles on any host *)
  fun layout () =
    case List.find (fn (n, _) => n = !profile) profiles of
      SOME (_, l) => SOME l
    | NONE =>
        Option.mapPartial
          (fn {architecture, charSigned, sizes} =>
              Option.map #1 (List.find (fn (_, a, s, z) => a = architecture andalso s = charSigned andalso z = sizes) layouts))
          (host ())

  (* the refusal of a module that needs ForeignProfile where the host's
     facts are no layout's *)
  fun unprofiled () =
    let
      val facts =
        case host () of
          SOME {architecture, charSigned, sizes} =>
            "its facts, " ^ architecture ^ " with a " ^ (if charSigned then "signed" else "unsigned") ^ " char and " ^
            String.concatWith ", " (ListPair.map (fn (n, z) => n ^ " " ^ Int.toString z)
                                      (["char", "short", "int", "long", "long long", "pointer", "wchar_t", "float",
                                        "double", "_Bool"], sizes)) ^
            " bytes, are none of Rune's targets'"
        | NONE => "the VM gives none of its facts"
    in
      raise Usage ("the C ABI of the host, --ffi-profile=native, is none rhc knows (" ^ facts ^ "), and " ^
                              "Haskell 2010's Foreign.* need one: name one with --ffi-profile=P, one of " ^
                              String.concatWith ", " (List.map #1 profiles))
    end

  (* the library's sources under --share, in the order a module's file is
     looked for: each directory, and whether it holds the library's module
     of a name; the profile's directory, ffi/LAYOUT, ffi where the host's
     facts are no layout's, whose ForeignProfile is then refused *)
  fun sources () : (string * (string -> bool)) list =
    case !share of
      SOME d =>
        List.map (fn {dir, modules} =>
                    let
                      fun takes m = case modules of NONE => true | SOME ms => List.exists (fn x => x = m) ms
                    in
                      if dir <> ffi then (OS.Path.concat (d, dir), takes)
                      else
                        case layout () of
                          SOME l => (OS.Path.concat (OS.Path.concat (d, dir), l), takes)
                        | NONE => (OS.Path.concat (d, dir), fn m => takes m andalso unprofiled ())
                    end)
          (#sources (!current))
    | NONE => []

  fun isHidden m = List.exists (fn h => h = m) (#hidden (!current))

  fun leaves () = #leaves (!current)

  fun isLeaf m = List.exists (fn (l, _) => l = m) (leaves ())

  (* rhc's leaf of the primitives the library names *)
  fun builtin () = #builtin (names ())

  (* the module of a role a stage names by its Haskell 98 name: the
     Prelude, PreludeText, Ix, Ratio, PreludeBuiltin; any other name is
     itself *)
  fun roleModule role =
    let val n = names ()
    in
      case role of
        "Prelude" => #prelude n
      | "PreludeText" => #text n
      | "Ix" => #ix n
      | "Ratio" => #ratio n
      | "PreludeBuiltin" => #builtin n
      | _ => role
    end

  (* ---- the Report's illustrations, read until M17 ---- *)

  fun dropSpace s = Substring.string (Substring.dropl Char.isSpace (Substring.full s))
  fun trimRight s = Substring.string (Substring.dropr Char.isSpace (Substring.full s))
  fun words s = String.tokens Char.isSpace s
  fun isIdChar c = Char.isAlphaNum c orelse c = #"_" orelse c = #"'"

  (* the index of the first `p` in `s` at or after `i` *)
  fun find (s, p, i) =
    if i + size p > size s then NONE
    else if String.substring (s, i, size p) = p then SOME i
    else find (s, p, i + 1)

  fun findLast (s, p) =
    let fun go (i, last) = case find (s, p, i) of SOME j => go (j + 1, SOME j) | NONE => last
    in go (0, NONE) end

  (* the built-in types' lines: the instances their deriving clauses name *)
  val builtins =
    [("data () = () deriving (Eq, Ord, Enum, Bounded)",
      "instance Eq (); instance Ord (); instance Enum (); instance Bounded ()"),
     ("data [a] = [] | a : [a] deriving (Eq, Ord)", "instance Eq a => Eq [a]; instance Ord a => Ord [a]"),
     ("data (a,b) = (a,b) deriving (Eq, Ord, Bounded)",
      "instance (Eq a, Eq b) => Eq (a,b); instance (Ord a, Ord b) => Ord (a,b); \
      \instance (Bounded a, Bounded b) => Bounded (a,b)"),
     ("data (a,b,c) = (a,b,c) deriving (Eq, Ord, Bounded)",
      "instance (Eq a, Eq b, Eq c) => Eq (a,b,c); instance (Ord a, Ord b, Ord c) => Ord (a,b,c); \
      \instance (Bounded a, Bounded b, Bounded c) => Bounded (a,b,c)")]

  (* `instance ... where ...`: the body left out *)
  fun elidedInstance line =
    if not (String.isPrefix "instance" line) then NONE
    else
      case findLast (line, "where") of
        NONE => NONE
      | SOME i =>
          let val rest = dropSpace (String.extract (line, i + 5, NONE))
          in
            if String.isPrefix ".." rest then
              let val after = dropSpace (String.extract (rest, if String.isPrefix "..." rest then 3 else 2, NONE))
              in if after = "" orelse String.isPrefix "--" after then SOME (String.substring (line, 0, i + 5)) else NONE end
            else NONE
          end

  (* `data T a = ...`, or `data T` with no constructors: one of its own *)
  fun elidedData line =
    if not (String.isPrefix "data" line) orelse size line < 5 orelse not (Char.isSpace (String.sub (line, 4))) then NONE
    else
      let
        val s = Substring.dropl Char.isSpace (Substring.extract (line, 4, NONE))
        val (tycon, rest) = Substring.splitl isIdChar s
        fun vars (r, acc) =
          let
            val r' = Substring.dropl Char.isSpace r
            val (v, more) = Substring.splitl isIdChar r'
          in
            if Substring.size v > 0 andalso Char.isLower (Substring.sub (v, 0)) then vars (more, Substring.string v :: acc)
            else (List.rev acc, Substring.string r')
          end
        val (vs, after) = vars (rest, [])
        val t = Substring.string tycon
        val hasDots = isSome (find (line, "...", 0))
        val hasEq = isSome (find (line, "=", 0))
      in
        if t = "" orelse not (Char.isUpper (String.sub (t, 0))) then NONE
        else if (String.isPrefix "=" after andalso hasDots) orelse ((after = "" orelse String.isPrefix "--" after) andalso not hasEq)
        then SOME (String.concatWith " " ("data" :: t :: vs) ^ " = Prim" ^ t)
        else NONE
      end

  (* `= ...`: a primitive's value *)
  fun elidedValue line =
    let
      fun go (i, acc, changed) =
        if i >= size line then (String.concat (List.rev acc), changed)
        else if String.sub (line, i) = #"=" then
          let
            fun skip j = if j < size line andalso Char.isSpace (String.sub (line, j)) then skip (j + 1) else j
            val j = skip (i + 1)
          in
            if j + 3 <= size line andalso String.substring (line, j, 3) = "..." then go (j + 3, "= primElided" :: acc, true)
            else go (i + 1, "=" :: acc, changed)
          end
        else go (i + 1, str (String.sub (line, i)) :: acc, changed)
      val (out, changed) = go (0, [], false)
    in
      if changed then SOME out else NONE
    end

  fun normaliseLine line =
    let val flat = String.concatWith " " (words line)
    in
      case List.find (fn (b, _) => String.isPrefix b flat) builtins of
        SOME (_, instances) => instances
      | NONE =>
          case elidedInstance line of
            SOME l => l
          | NONE =>
              case elidedData line of
                SOME l => l
              | NONE => getOpt (elidedValue line, line)
    end

  (* `normalise bytes` is a module of the library with its illustrations
     read as code, line for line *)
  fun normalise bytes = String.concatWith "\n" (List.map normaliseLine (String.fields (fn c => c = #"\n") bytes))

  fun mentionsElided text = isSome (find (text, "primElided", 0))

  (* ---- the module, read ---- *)

  structure A = HsAst

  fun nameOf (A.Name (_, {name, ...})) = name

  (* A signature with no binding is a primitive's, `x = primElided`; and
     a module that names primElided, in its text (`elidedText`) or so,
     and does not import PreludeBuiltin imports it. *)
  fun primitives (A.Module (a, {name = n, exports, imports, decls}), elidedText : bool) =
    let
      fun bound (A.D (_, x)) =
        case x of
          A.DFun (f, _) => [nameOf (funName f)]
        | A.DPat (p, _) => List.map nameOf (patVars p)
        | _ => []
      and funName (A.F (_, x)) =
        case x of
          A.FPrefix (v, _) => v
        | A.FInfix (_, A.VarOp v, _) => v
        | A.FInfix (_, A.ConOp v, _) => v
        | A.FParen (l, _) => funName l
      and patVars (A.P (_, x)) =
        case x of
          A.PVar v => [v]
        | A.PParen p => patVars p
        | A.PTuple ps => List.concat (List.map patVars ps)
        | _ => []
      val names = List.concat (List.map bound decls)
      val unbound =
        List.concat (List.map (fn A.D (_, A.DSig (vs, _, _)) =>
                                    List.filter (fn v => not (List.exists (fn m => m = nameOf v) names)) vs
                                | _ => []) decls)
      fun var s = A.Name (A.noAnn, {qual = "", name = s})
      val elided = A.E (A.noAnn, A.EVar (var "primElided"))
      val added = List.map (fn v => A.D (A.noAnn, A.DPat (A.P (A.noAnn, A.PVar v), A.Rhs (A.noAnn, A.Plain (elided, NONE))))) unbound
      val importsBuiltin = List.exists (fn A.Import (_, {module = m, ...}) => nameOf m = builtin ()) imports
      val extra =
        if importsBuiltin orelse not (elidedText orelse not (null unbound)) then []
        else [A.Import (A.noAnn, {qualified = false, module = var (builtin ()), as_ = NONE, hiding = false,
                                  spec = SOME [A.Ent (A.noAnn, A.EntVar (var "primElided"))]})]
    in
      A.Module (a, {name = n, exports = exports, imports = imports @ extra, decls = decls @ added})
    end
end
