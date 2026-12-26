(* vodump FILE...: what compiled libraries of Rocq hold, as language/rocq reads
   them. It prints what vodump.ml beside it prints, which reads the same files
   with OCaml's Marshal and the types of Rocq's kernel; what the lines are is
   said there. The hashes have to be the same, so that the numbers here follow
   the ones there. *)
structure VoDump =
struct
  structure S = TermStore
  structure N = RocqNames
  structure D = RocqDecl

  (* ---- Hashes ---- *)

  val high = 0x80000000
  fun add (x, h) =
    (h mod high * 48271 + x mod high + 11) mod 2147483647
    + high * ((h div high * 69621 + x div high + 3 * (x mod high) + 7) mod 2147483629)
  fun node tag parts = foldl add (tag + 1000) parts

  val bits = 0x40000000
  fun int n = node 1 [n mod bits, n div bits mod bits, n div bits div bits mod 8]
  fun bool b = int (if b then 1 else 0)
  fun str s = CharVector.foldl (fn (c, h) => add (Char.ord c, h)) (add (String.size s, node 2 [])) s
  fun vector f v = Vector.foldl (fn (x, h) => add (f x, h)) (add (Vector.length v, node 3 [])) v
  fun list f l = foldl (fn (x, h) => add (f x, h)) (add (length l, node 3 [])) l
  fun option f v = case v of NONE => node 4 [] | SOME x => node 5 [f x]
  fun pair (f, g) (x, y) = node 6 [f x, g y]
  fun word64 w =
    node 7 [Word64.toInt (Word64.>> (w, 0w32)), Word64.toInt (Word64.andb (w, 0wxFFFFFFFF))]

  (* The hash of a thing by its number, worked out once. *)
  fun once (number, f) =
    let val known : int IntTable.table = IntTable.new 64
    in
      fn x =>
        case IntTable.find (known, number x) of
          SOME h => h
        | NONE => let val h = f x in IntTable.insert (known, number x, h); h end
    end

  fun primitiveNumber p =
    let
      fun go (i, l) = case l of [] => raise Fail "a primitive" | q :: l => if p = q then i else go (i + 1, l)
    in
      go (0,
        [D.Int63head0, D.Int63tail0, D.Int63add, D.Int63sub, D.Int63mul, D.Int63div, D.Int63mod, D.Int63divs,
         D.Int63mods, D.Int63lsr, D.Int63lsl, D.Int63asr, D.Int63land, D.Int63lor, D.Int63lxor, D.Int63addc,
         D.Int63subc, D.Int63addCarryC, D.Int63subCarryC, D.Int63mulc, D.Int63diveucl, D.Int63div21,
         D.Int63addMulDiv, D.Int63eq, D.Int63lt, D.Int63le, D.Int63lts, D.Int63les, D.Int63compare,
         D.Int63compares, D.Float64opp, D.Float64abs, D.Float64eq, D.Float64lt, D.Float64le, D.Float64compare,
         D.Float64equal, D.Float64classify, D.Float64add, D.Float64sub, D.Float64mul, D.Float64div,
         D.Float64sqrt, D.Float64ofUint63, D.Float64normfr_mantissa, D.Float64frshiftexp, D.Float64ldshiftexp,
         D.Float64next_up, D.Float64next_down, D.Arraymake, D.Arrayget, D.Arraydefault, D.Arrayset,
         D.Arraycopy, D.Arraylength, D.Stringmake, D.Stringlength, D.Stringget, D.Stringsub, D.Stringcat,
         D.Stringcompare])
    end

  val constructors =
    ["Rel", "Var", "Meta", "Evar", "Sort", "Cast", "Prod", "Lambda", "LetIn", "App", "Const", "Ind",
     "Construct", "Case", "Fix", "CoFix", "Proj", "Int", "Float", "String", "Array"]

  fun file f =
    let
      val tables as {terms, names} = RocqVo.tables {shared = false}
      val read = RocqVo.read (tables, {name = f, text = let val s = BinIO.openIn f val v = BinIO.inputAll s
                                                        in BinIO.closeIn s; Byte.bytesToString v end})

      (* ---- Names ---- *)

      val id = once (N.Identifier.number, fn x => str (N.Identifier.view (names, x)))
      val paths = N.paths names
      fun partsOf (n, done) =
        case Names.view (paths, n) of
          Names.Anonymous => done
        | Names.Str (n, s) => partsOf (n, s :: done)
        | Names.Num _ => raise Fail "a path"
      val path = once (Names.number, fn n => list str (partsOf (n, [])))
      fun bound ({number, name, library} : N.bound) = node 10 [int number, id name, path library]
      fun modulePath p =
        case N.ModulePath.view (names, p) of
          N.Library d => node 11 [path d]
        | N.Bound m => node 12 [bound m]
        | N.Within (p, l) => node 13 [modulePath p, id l]
      val modulePath = once (N.ModulePath.number, modulePath)
      val kernelName = once (N.KernelName.number, fn k =>
        let val {path, label} = N.KernelName.view (names, k) in node 14 [modulePath path, id label] end)
      fun global {user, canonical} = node 15 [kernelName user, kernelName canonical]
      val constant = once (N.Constant.number, fn c => global (N.Constant.view (names, c)))
      val block = once (N.Block.number, fn b => global (N.Block.view (names, b)))
      val inductive = once (N.Inductive.number, fn i =>
        let val {block = b, index} = N.Inductive.view (names, i) in node 16 [block b, int index] end)
      val constructor = once (N.Constructor.number, fn c =>
        let val {inductive = i, index} = N.Constructor.view (names, c)
        in node 17 [inductive i, int (index + 1)]
        end)
      val projection = once (N.Projection.number, fn p =>
        let val {inductive = i, parameters, argument} = N.Projection.view (names, p)
        in node 18 [inductive i, int parameters, int argument]
        end)

      (* ---- Universes ---- *)

      val level = once (N.Level.number, fn l =>
        case N.Level.view (names, l) of
          N.SetLevel => node 20 []
        | N.GlobalLevel {library, process, number} => node 21 [path library, str process, int number]
        | N.LevelVariable i => node 22 [int i])
      val universe = once (N.Universe.number, fn u => vector (pair (level, int)) (N.Universe.view (names, u)))
      fun quality q =
        case N.Quality.view (names, q) of
          N.QGlobal {library, number} => node 23 [path library, int number]
        | N.QVariable i => node 24 [int i]
        | N.QSection i => node 25 [int i]
        | N.QProp => node 26 []
        | N.QSProp => node 27 []
        | N.QType => node 28 []
      fun sort s =
        case N.Sort.view (names, s) of
          N.SSProp => node 30 []
        | N.SProp => node 31 []
        | N.SSet => node 32 []
        | N.SType u => node 33 [universe u]
        | N.SQuality (q, u) => node 34 [quality q, universe u]
      fun relevance r =
        case N.Relevance.view (names, r) of
          N.Relevant => node 35 []
        | N.Irrelevant => node 36 []
        | N.RelevanceOf q => node 37 [quality q]
      val instance = once (N.Instance.number, fn u =>
        let val {qualities, levels} = N.Instance.view (names, u)
        in node 38 [vector quality qualities, vector level levels]
        end)
      val eliminations = list (pair (quality, quality))
      fun order k = int (case k of D.Less => 0 | D.AtMost => 1 | D.Equal => 2)
      val constraints = list (fn (a, k, b) => node 39 [level a, order k, level b])
      fun universeContext ({qualities, levels, constraints = c} : D.universeContext) =
        node 40 [vector (option id) qualities, vector (option id) levels, eliminations (#eliminations c),
                 constraints (#levels c)]
      fun levels ({levels, constraints = c} : D.levels) = node 41 [list level levels, constraints c]

      (* ---- Terms ----

         By number, in the order in which they were made: every part of a term
         is before it. *)

      val binder = once (fn x => x, fn x =>
        let val {name, relevance = r} = N.Binder.view (names, N.Binder.nth (names, x))
        in node 45 [option id name, relevance r]
        end)

      val hashes = DynArray.new (1024, 0)
      fun part t = DynArray.sub (hashes, S.number t)
      val terms' = vector part
      val binders = vector binder
      fun recursive ({binders = xs, types, bodies} : S.block) = node 46 [binders xs, terms' types, terms' bodies]
      fun scope ({binders = xs, body} : S.scope) = node 6 [binders xs, part body]

      (* A term's constructor and its hash. *)
      fun look n =
        let
          fun nameOf nth = nth (names, S.name (terms, n))
          fun universesOf () = instance (N.Instance.nth (names, S.instance (terms, n)))
          fun is (i, parts) = (i, node (50 + i) parts)
          fun bound k = is (k, [binder (S.binder (terms, n)), part (S.ty (terms, n)), part (S.body (terms, n))])
        in
          case S.kind n of
            TermKind.Var => is (0, [int (S.index (terms, n) + 1)])
          | TermKind.Named => is (1, [id (nameOf N.Identifier.nth)])
          | TermKind.Sort => is (4, [sort (N.Sort.nth (names, S.universe (terms, n)))])
          | TermKind.Cast =>
              is (5, [part (S.subject (terms, n)),
                      int (case N.cast (S.how (terms, n)) of N.MachineCast => 1 | N.NativeCast => 2 | N.DefaultCast =>
                           0),
                      part (S.ty (terms, n))])
          | TermKind.Pi => bound 6
          | TermKind.Lam => bound 7
          | TermKind.Let =>
              is (8, [binder (S.binder (terms, n)), part (S.value (terms, n)), part (S.ty (terms, n)),
                      part (S.body (terms, n))])
          | TermKind.App =>
              is (9, [part (S.function (terms, n)), vector part (Vector.fromList [S.argument (terms, n)])])
          | TermKind.Apps => is (9, [part (S.function (terms, n)), terms' (S.arguments (terms, n))])
          | TermKind.Const => is (10, [constant (nameOf N.Constant.nth), universesOf ()])
          | TermKind.Ind => is (11, [inductive (nameOf N.Inductive.nth), universesOf ()])
          | TermKind.Con => is (12, [constructor (nameOf N.Constructor.nth), universesOf ()])
          | TermKind.Case =>
              let
                val {family, instance = u, relevance = r, params, motive, indices, subject, branches} =
                  S.match (terms, n)
                val {inductive = i, parameters, arguments, declarations} =
                  N.Family.view (names, N.Family.nth (names, family))
              in
                is (13, [inductive i, int parameters, vector int declarations, vector int arguments,
                         instance (N.Instance.nth (names, u)), terms' params, scope motive,
                         relevance (N.Relevance.nth (names, r)), option terms' indices, part subject,
                         vector scope branches])
              end
          | TermKind.Fix =>
              let val {decreasing, index, block} = S.fixpoint (terms, n)
              in is (14, [vector int decreasing, int index, recursive block])
              end
          | TermKind.CoFix =>
              let val {index, block} = S.cofixpoint (terms, n) in is (15, [int index, recursive block]) end
          | TermKind.Proj =>
              let
                val {projection = p, unfolded, relevance = r} =
                  N.ProjectionUse.view (names, nameOf N.ProjectionUse.nth)
                val {argument, ...} = N.Projection.view (names, p)
              in
                if argument = S.field (terms, n) then () else raise Fail "a projection's field";
                is (16, [projection p, bool unfolded, relevance r, part (S.subject (terms, n))])
              end
          | TermKind.Int => is (17, [word64 (S.word (terms, n))])
          | TermKind.Float => is (18, [word64 (S.word (terms, n))])
          | TermKind.Str => is (19, [str (S.text (terms, n))])
          | TermKind.Array =>
              let val {instance = u, elements, default, ty} = S.elements (terms, n)
              in is (20, [instance (N.Instance.nth (names, u)), terms' elements, part default, part ty])
              end
          | k => raise Fail ("a term of kind " ^ TermKind.toString k)
        end

      (* How often each term is met when all is written out: what `term` was
         asked for, to which `count` adds what is within. *)
      val times = DynArray.new (1024, 0)
      val made = DynArray.new (1024, 0)
      fun lookOn () =
        while DynArray.length hashes < S.size terms do
          let val (i, h) = look (S.node (terms, S.nth (terms, DynArray.length hashes)))
          in DynArray.push (made, i); DynArray.push (hashes, h); DynArray.push (times, 0)
          end
      fun uncounted t = (lookOn (); part t)
      fun term t =
        (lookOn ();
         DynArray.update (times, S.number t, DynArray.sub (times, S.number t) + 1);
         part t)
      fun count () =
        let
          val counts = Array.array (length constructors, 0)
          fun go i =
            if i < 0 then ()
            else
              let
                val n = DynArray.sub (times, i)
                fun more (_, t) = DynArray.update (times, S.number t, DynArray.sub (times, S.number t) + n)
                val k = DynArray.sub (made, i)
              in
                if n = 0 then ()
                else (Array.update (counts, k, Array.sub (counts, k) + n);
                      S.subterms more (terms, S.node (terms, S.nth (terms, i))));
                go (i - 1)
              end
        in
          go (S.size terms - 1);
          counts
        end

      (* ---- Contexts ---- *)

      fun context (name, term) =
        list (fn {name = x, ty, value} =>
                case value of
                  NONE => node 47 [name x, term ty]
                | SOME v => node 48 [name x, term v, term ty])
      val relContext = context (fn x => binder (N.Binder.number x), term)
      fun sectionContext term = context (fn (x, r) => node 45 [id x, relevance r], term)
      fun universes u = case u of D.Monomorphic => node 4 [] | D.Polymorphic c => node 5 [universeContext c]

      (* ---- Substitutions ---- *)

      fun hint h =
        case h of
          D.Inline (i, c) => node 70 [int i, option (pair (uncounted, universeContext)) c]
        | D.Equivalent k => node 71 [kernelName k]
      fun resolver ({path, paths, hints, ...} : D.resolver) =
        node 72 [modulePath path, list (pair (modulePath, modulePath)) paths, list (pair (kernelName, hint)) hints]
      fun substitution ({replaced, ...} : D.substitution) = list (pair (modulePath, resolver)) replaced
      fun reuse ({arguments, instance = u} : D.reuse) = node 6 [list id arguments, instance u]
      fun discharge ({constants, blocks, context, universes, instance = u, ...} : D.discharge) =
        node 73 [list (pair (constant, reuse)) constants, list (pair (block, reuse)) blocks,
                 sectionContext uncounted context, universeContext universes, instance u]

      (* ---- Flags ---- *)

      fun strategy s =
        case s of D.Expand => node 75 [] | D.Level i => node 76 [int i] | D.Last => node 77 []
      fun choice f ({others, items} : 'a D.choice) = node 6 [bool others, list f items]
      fun strategies (s : D.strategies) =
        node 78 [list (pair (id, strategy)) (#variables s), list (pair (constant, strategy)) (#constants s),
                 list (pair (projection, strategy)) (#projections s), choice id (#transparentVariables s),
                 choice constant (#transparentConstants s), choice projection (#transparentProjections s)]
      fun flags (f : D.flags) =
        node 79
          (strategies (#strategies f)
           :: map bool [#guarded f, #positive f, #universes f, #eliminations f, #sharedReduction f,
                        #dependencyHeuristic f, #machine f, #native f, #indicesMatter f, #impredicativeSet f,
                        #sprop f, #uip f])

      (* ---- Declarations ---- *)

      fun hex h = String.map Char.toLower (Int.fmt StringCvt.HEX h)
      fun line (parts, hashes) = print (String.concatWith "\t" (parts @ map hex hashes) ^ "\n")

      fun constantLine (path', c : D.constant) =
        let
          val body =
            case #definition c of
              D.Assumed i => node 80 [option int i]
            | D.Defined t => node 81 [term t]
            | D.Proved {library, index, sections, substitutions} =>
                node 82 [list substitution (rev substitutions), list discharge (rev sections), path library, int index]
            | D.Primitive p => node 83 [int (primitiveNumber p)]
        in
          line (["constant", path'],
            [body, sectionContext term [], instance (#sectionInstance c), term (#ty c), relevance (#relevance c),
             universes (#universes c), bool (#inlined c), flags (#flags c)])
        end

      fun automaton ({start, states} : D.automaton) =
        let
          fun recursive r =
            case r of
              D.NotRecursive => node 85 []
            | D.InductiveArgument i => node 86 [inductive i]
            | D.PrimitiveArgument c => node 87 [constant c]
        in
          node 6 [int start, vector (pair (recursive, vector (vector int))) states]
        end

      fun typeLine (path', t : D.inductive) =
        let
          val record =
            case #record t of
              D.NoRecord => node 88 []
            | D.PlainRecord => node 89 []
            | D.PrimitiveRecord {binder, projections, eta} =>
                node 90 [id binder, vector (id o #name) projections, vector (relevance o #relevance) projections,
                         vector (term o #ty) projections,
                         int (case eta of D.AlwaysEta => 0 | D.MaybeEta => 1 | D.NoEta => 2)]
          val squash =
            case #squash t of
              D.NotSquashed => node 4 []
            | D.Squashed => node 5 [node 91 []]
            | D.SquashedFor qs => node 5 [node 92 [list quality qs]]
          val cs = #constructors t
        in
          line (["type", path' ^ "." ^ N.Identifier.view (names, #name t)],
            [relContext (#context t), sort (#sort t), term (#arity t), record, vector (id o #name) cs,
             vector (term o #ty) cs, int (#arguments t), int (#declarations t), squash,
             vector (fn {context, result, ...} => node 6 [relContext context, term result]) cs,
             vector (int o #arguments) cs, vector (int o #declarations) cs, automaton (#automaton t),
             relevance (#relevance t), bool (#needsIndicesNotToMatter t)])
        end

      fun blockLine (path', b : D.block) =
        let
          fun template ({parameters, sort = s, context, defaults} : D.template) =
            node 93 [list (option sort) parameters, sort s, universeContext context, instance defaults]
          val variance = vector (fn v => int (case v of D.Independent => 0 | D.Covariant => 1 | D.Invariant => 2))
        in
          line (["block", path'],
            [int (Vector.length (#types b)),
             int (case #finiteness b of D.Finite => 0 | D.CoFinite => 1 | D.NonRecursive => 2),
             sectionContext term [], instance (#sectionInstance b), int (#parameters b), int (#uniform b),
             relContext (#context b), universes (#universes b), option template (#template b),
             option variance (#variance b), option variance (#sectionVariance b), option bool (#matching b),
             flags (#flags b)]);
          Vector.app (fn t => typeLine (path', t)) (#types b)
        end

      (* ---- Modules ---- *)

      fun expression e =
        case e of
          D.Path p => node 95 [modulePath p]
        | D.Apply (e, p) => node 96 [expression e, modulePath p]
        | D.WithModule (e, xs, p) => node 97 [expression e, list id xs, modulePath p]
        | D.WithDefinition (e, xs, t, u) =>
            node 98 [expression e, list id xs, term t, option universeContext u]
      fun functorExpression ({parameters, body} : D.functorExpression) = node 99 [int parameters, expression body]

      fun field path (l, f) =
        let val path = path ^ "." ^ N.Identifier.view (names, l)
        in
          case f of
            D.ConstantField c => constantLine (path, c)
          | D.BlockField b => blockLine (path, b)
          | D.ModuleField m => moduleLines (path, m)
          | D.TypeField t => typeLines (path, t)
        end

      and signature' (path, s) =
        case s of
          D.Fields fs => app (field path) fs
        | D.Functor (p, t, s) =>
            (case N.ModulePath.view (names, p) of
               N.Bound (x as {name, ...}) =>
                 (line (["functor", path], [bound x]);
                  typeLines (path ^ "(" ^ N.Identifier.view (names, name) ^ ")", t);
                  signature' (path, s))
             | _ => raise Fail "a functor's parameter")

      and moduleLines (path, D.Module {implementation, body, written, resolver = r}) =
        let
          val made =
            case implementation of
              D.Abstract => node 100 []
            | D.AsSigned => node 101 []
            | D.Expression e => node 102 [functorExpression e]
            | D.Implemented (r, _) => node 103 [resolver r]
        in
          line (["module", path], [made, option functorExpression written, resolver r]);
          case implementation of D.Implemented (_, fs) => app (field (path ^ "{}")) fs | _ => ();
          signature' (path, body)
        end

      and typeLines (path, D.ModuleType {body, written, resolver = r}) =
        (line (["module type", path], [option functorExpression written, resolver r]);
         signature' (path, body))

      (* ---- Files ---- *)

      fun builtIn b =
        let
          fun ofType (n, i) = node 110 [int n, inductive i]
          fun primitive (n, c) = node 111 [int n, constant c]
        in
          case b of
            D.BoolType i => ofType (0, i)
          | D.CarryType i => ofType (1, i)
          | D.PairType i => ofType (2, i)
          | D.ComparisonType i => ofType (3, i)
          | D.FloatComparisonType i => ofType (4, i)
          | D.FloatClassType i => ofType (5, i)
          | D.Int63Type c => primitive (0, c)
          | D.Float64Type c => primitive (1, c)
          | D.StringType c => primitive (2, c)
          | D.ArrayType c => primitive (3, c)
        end

      val library = RocqVo.library read
      val name = Names.toString (paths, #name library)
      val requires = list (pair (path, str))
    in
      line (["library", name],
        [path (#name library), requires (RocqVo.requires read), requires (#requires library),
         levels (#levels library), list quality (#qualities library), eliminations (#eliminations library),
         bool (#rewriteRules library), list builtIn (#builtIns library)]);
      moduleLines (name, #body library);
      ignore (List.tabulate (RocqVo.proofs read, fn i =>
        case RocqVo.proof (read, i) of
          NONE => line (["proof", Int.toString i, "none"], [])
        | SOME {proof, levels = more} =>
            line (["proof", Int.toString i], [term proof, option levels more])));
      let val counts = count ()
      in ignore (foldl (fn (c, i) =>
                        (print (c ^ "\t" ^ Int.toString (Array.sub (counts, i)) ^ "\n"); i + 1)) 0 constructors)
      end
    end

  fun main files =
    app (fn f => file f handle Verdict.Stop (v, why) => print (Verdict.toString v ^ ": " ^ why ^ "\n")) files
end
val () = VoDump.main (CommandLine.arguments ())
