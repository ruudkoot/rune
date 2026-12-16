(* libraries: test/unit *)
(* HsIface (the haskell98 roadmap's M21d): a unit's interface written and
   read back, every form of a module's interface among it: kinds, a kind
   and a type variable linked (written as what they are linked to), types,
   schemes with contexts, a synonym, a class, an instance, a constructor, a
   field, a method, a definition with its parent, a fixity, a constructor
   with a strict field (3.15.2's, which a client's construction is held
   to); and a string with spaces and colons in it. What is read writes the same bytes again,
   and stands for what a client reads alike (HsModIface.canonical); a
   string named twice is in the table once. A Haskell 98 module's
   interface keeps the bytes it had before predicates had several
   arguments (the haskell2010 roadmap's M22), and a predicate of two
   arguments, a class of two parameters and an instance whose head is not
   Haskell 98's read back as written, and a class's functional
   dependencies (M23). *)
structure HsIfaceTests =
struct
  structure T = HsTypes
  structure Mo = HsModules

  fun need (ok, message) = Expect.that (message, ok)

  val starToStar = T.KFun (T.KStar, T.KStar)
  val linkedKind = T.KVar (ref (T.KLink starToStar))
  val a = T.TGen 0
  val listOf = T.TAp (T.TCon "[]", a)
  val linkedTy = T.TMeta (ref (T.Link (T.TCon "Int")))
  fun e (sp, n) = {space = sp, home = "M", name = n} : Mo.entity

  val iface : HsModIface.t =
    {id = "M",
     exports = [e (Mo.Value, "f"), e (Mo.Type, "T"), e (Mo.Value, "a name: with spaces")],
     defs = [{entity = e (Mo.Type, "T"), sort = Mo.TyCon, parent = NONE, arity = 0, span = {file = "M.hs", start = 1, stop = 9}},
             {entity = e (Mo.Value, "MkT"), sort = Mo.Con, parent = SOME (e (Mo.Type, "T")), arity = 1,
              span = {file = "M.hs", start = 10, stop = 14}}],
     fixities = [("v M +++", (HsAst.Infixr, 5)), ("v M <<", (HsAst.Infixl, 9))],
     checked =
       {values = [("v M f", {vars = 1, ctx = [{cls = "t M C", tys = [a]}], ty = T.TAp (T.TAp (T.TCon "->", a), listOf)}),
                  ("v M g", {vars = 0, ctx = [], ty = linkedTy}),
                  ("v M MkU", {vars = 0, ctx = [], ty = T.TAp (T.TAp (T.TCon "->", T.TCon "Int"),
                                                               T.TAp (T.TAp (T.TCon "->", T.TCon "Int"), T.TCon "t M U"))})],
        tycons = [{key = "t M T", kind = linkedKind, params = 1, synonym = NONE, cons = ["v M MkT"], newtype = true},
                  {key = "t M S", kind = T.KStar, params = 0, synonym = SOME (T.TAp (T.TCon "t M T", T.TCon "Int")),
                   cons = [], newtype = false},
                  {key = "t M U", kind = T.KStar, params = 0, synonym = NONE, cons = ["v M MkU"], newtype = false}],
        classes = [{key = "t M C", supers = [{cls = "t Prelude Eq", tys = [a]}], methods = ["v M m"], kinds = [T.KStar],
                    defaults = ["v M m"], fundeps = []}],
        instances = [{id = "t M C@t M T", cls = "t M C", tycon = "t M T", vars = 1, head = HsClasses.simpleHead ("t M T", 1),
                      ctx = [{cls = "t M C", tys = [a]}], derived = false, home = "M", overlap = HsClasses.Exclusive}],
        cons = [("v M MkT", {tycon = "t M T", arity = 1, fields = ["v M unT"], strict = [false]}),
                ("v M MkU", {tycon = "t M U", arity = 2, fields = ["", ""], strict = [true, false]})],
        fields = [("v M unT", {tycon = "t M T", ty = a, cons = [("v M MkT", 0)]})],
        methods = [("v M m", {cls = "t M C", scheme = {vars = 1, ctx = [], ty = T.TAp (T.TAp (T.TCon "->", a), a)}})],
        specified = []}}

  (* the bytes of `iface` as HsIface wrote them before M22, in hex *)
  val iface98 = "07487349666163650418014D016601541361206E616D653A207769746820737061636573044D2E6873034D6B540776204D202B2B2B0676204D203C3C0576204D20660574204D2043022D3E025B5D0576204D206703496E740776204D204D6B550574204D20550574204D20540776204D204D6B540574204D20530C74205072656C7564652045710576204D206D0B74204D20434074204D20540776204D20756E5400000376000174000276000302740002746E0004021276000563737400020204141C0206720A076C12030802010947004141430A470041430B47000C0000430D0E00004141430A430D4141430A430D430F0310462A2A026E011174122A0073414310430D00660F2A006E010E660109011301142A0114011509100201094700660002111002011601660E0F04021717027466011610470001110001140902004141430A47004700"
  fun hex s = String.concat (List.map (fn c => StringCvt.padLeft #"0" 2 (Int.fmt StringCvt.HEX (Char.ord c))) (String.explode s))

  (* a class of two parameters, `class (C a, Monad m) => D a m`, a value
     constrained by it, and an instance at a head of two arguments, `D Int []`,
     OVERLAPPING (M22b); the value's variables specified, which a type
     argument names (M24) *)
  val ifaceN : HsModIface.t =
    {id = "N", exports = [], defs = [], fixities = [],
     checked =
       {values = [("v N h", {vars = 2, ctx = [{cls = "t N D", tys = [a, T.TGen 1]}], ty = T.TAp (T.TGen 1, a)})],
        tycons = [],
        classes = [{key = "t N D", supers = [{cls = "t M C", tys = [a]}, {cls = "t Prelude Monad", tys = [T.TGen 1]}],
                    methods = [], kinds = [T.KStar, starToStar], defaults = [], fundeps = []}],
        instances = [{id = "t N D@{Int,[]}", cls = "t N D", tycon = "", vars = 0, head = [T.TCon "Int", T.TCon "[]"],
                      ctx = [{cls = "t M C", tys = [T.TCon "Int"]}], derived = false, home = "N",
                      overlap = HsClasses.Overlapping}],
        cons = [], fields = [], methods = [], specified = ["v N h"]}}

  (* a class with functional dependencies, `class Monad m => S s m | m -> s`
     and one of three parameters, `class Z a b c | c -> a b, a b -> c`
     (M23) *)
  val ifaceF : HsModIface.t =
    {id = "F", exports = [], defs = [], fixities = [],
     checked =
       {values = [], tycons = [],
        classes = [{key = "t F S", supers = [{cls = "t Prelude Monad", tys = [T.TGen 1]}], methods = [],
                    kinds = [T.KStar, starToStar], defaults = [], fundeps = [([1], [0])]},
                   {key = "t F Z", supers = [], methods = [], kinds = [T.KStar, T.KStar, T.KStar], defaults = [],
                    fundeps = [([2], [0, 1]), ([0, 1], [2])]}],
        instances = [], cons = [], fields = [], methods = [], specified = []}}

  fun roundTrip () =
    let
      val () = need (hex (HsIface.encodeModule iface) = iface98, "a Haskell 98 module's interface keeps its bytes (M22)")
      val textN = HsIface.encodeModule ifaceN
      val backN = HsIface.decodeModule textN
      val () = need (HsIface.encodeModule backN = textN andalso HsModIface.canonical backN = HsModIface.canonical ifaceN,
                     "a predicate of two arguments, a class of two parameters and an instance's head of two read back")
      val () = need (List.map #supers (#classes (#checked backN)) = List.map #supers (#classes (#checked ifaceN))
                     andalso List.map #head (#instances (#checked backN)) = List.map #head (#instances (#checked ifaceN)),
                     "their superclasses and heads as they were")
      val () = need (#specified (#checked backN) = ["v N h"], "a value whose variables are specified marked so (M24)")
      val textF = HsIface.encodeModule ifaceF
      val backF = HsIface.decodeModule textF
      val () = need (HsIface.encodeModule backF = textF andalso HsModIface.canonical backF = HsModIface.canonical ifaceF
                     andalso List.map #fundeps (#classes (#checked backF)) = [[([1], [0])], [([2], [0, 1]), ([0, 1], [2])]],
                     "a class's functional dependencies read back as written (M23)")
      val () = need (HsModIface.canonical ifaceF <> HsModIface.canonical
                                                      {id = "F", exports = [], defs = [], fixities = [],
                                                       checked = {values = [], tycons = [],
                                                                  classes = List.map (fn {key, supers, methods, kinds, defaults, ...} =>
                                                                                        {key = key, supers = supers, methods = methods,
                                                                                         kinds = kinds, defaults = defaults, fundeps = []})
                                                                              (#classes (#checked ifaceF)),
                                                                  instances = [], cons = [], fields = [], methods = [],
                                                                  specified = []}},
                     "and stand in what a client reads of the class")
      val text = HsIface.encodeModule iface
      val back = HsIface.decodeModule text
      val () = need (HsIface.encodeModule back = text, "what is read writes the same bytes again")
      val () = need (HsModIface.canonical back = HsModIface.canonical iface, "and stands for what the interface stood for")
      val () = need (#exports back = #exports iface andalso #defs back = #defs iface andalso #fixities back = #fixities iface,
                     "its exports, definitions and fixities as they were")
      val () = need (List.map (fn (k, {strict, ...}) => (k, strict)) (#cons (#checked back)) =
                       List.map (fn (k, {strict, ...}) => (k, strict)) (#cons (#checked iface)),
                     "a constructor's strict fields read back as written")
      val () = need (List.exists (fn (k, t) => k = "v M MkU" andalso String.isSubstring " !. " t) (HsModIface.canonical back),
                     "and a strict field stands in what a client reads of the type")
      val () = need (List.map #defaults (#classes (#checked back)) = [["v M m"]],
                     "a class's methods with a default read back as written (build-cache-issues.md, 25)")
      val whole = {modules = [iface, back], unfoldings = ["an unfolding\nof two lines"],
                   strictness = [("M.f", "SLb"), ("%w:M.f", "SL"), ("M.g", "")]}
      val again = HsIface.decode (HsIface.encode whole)
      val () = need (HsIface.encode again = HsIface.encode whole andalso #unfoldings again = #unfoldings whole
                     andalso length (#modules again) = 2, "a unit's interface read back as written")
      val () = need (#strictness again = #strictness whole, "its strictness signatures as they were (M24)")
      val () = need (List.all (fn (_, s) => isSome (CoreStrict.read s)) (#strictness again)
                     andalso CoreStrict.read "SLb" = SOME {params = [true, false], bottom = true},
                     "and each one CoreStrict reads")
      (* "t M T" is named by a type, a constructor's tycon, a field's and an
         instance's, in both modules, and written once, its length first *)
      fun count (s, sub) =
        let fun go (i, n) = if i + size sub > size s then n
                            else if String.substring (s, i, size sub) = sub then go (i + 1, n + 1) else go (i + 1, n)
        in go (0, 0) end
      val () = need (count (HsIface.encode whole, "\005t M T") = 1, "a string named many times is written once")
    in () end

  fun refused () =
    let
      fun refuses s = (ignore (HsIface.decode s); false) handle HsIface.Bad _ => true
      val text = HsIface.encode {modules = [iface], unfoldings = [], strictness = []}
      val () = need (refuses (String.substring (text, 0, size text - 3)), "bytes cut short are refused")
      val () = need (refuses ("\009NotIfaces" ^ String.extract (text, 8, NONE)), "bytes of another mark are refused")
      val () = need (refuses (text ^ "\000"), "bytes past the end are refused")
      val unsolved = {id = "M", exports = [], defs = [], fixities = [],
                      checked = {values = [("v M h", {vars = 0, ctx = [], ty = T.TMeta (ref (T.Free {id = 7, level = 0, home = "M"}))})],
                                 tycons = [], classes = [], instances = [], cons = [], fields = [], methods = [],
                                 specified = []}}
      val () = need ((ignore (HsIface.encodeModule unsolved); false) handle HsIface.Bad _ => true,
                     "an unsolved type variable is no interface's")
    in () end
end

structure HsIfaceTestMain = Main (struct
  val name = "language-haskell-hsiface"
  val tests = Test.describe "hsiface" [Test.it "round trip" HsIfaceTests.roundTrip, Test.it "refused" HsIfaceTests.refused]
end)
val () = HsIfaceTestMain.main ()
