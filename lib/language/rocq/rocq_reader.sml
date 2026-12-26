(* From the values of a .vo, as `OCamlMarshal` read them and `RocqShapes` held
   them to their types, to terms and declarations.

   An object of the file is made into its term, its name or its context once: the
   note beside it says which number that has. So what the file shares, the store
   shares. Nothing of a segment's memory is needed after its values are made. *)
structure RocqReader =
struct
  structure M = OCamlMarshal
  structure N = RocqNames
  structure D = RocqDecl

  type tables = {terms : TermStore.store, names : N.tables}

  (* How deep one value may be in another. The recursion below is as deep. *)
  val deepest = 200000

  (* An object that is shared is made once if there may be many of it, and else
     each time that it is met; what is made is bounded all the same, by so many
     elements of lists and arrays for each byte. *)
  val elementsOfByte = 64

  (* What the note of an object says that its number is one of. An object that is
     two things, since OCaml may share equal values of any types, has the second
     in a table. *)
  val kinds = 64
  val aTerm = 1
  val anIdentifier = 2
  val aPath = 3
  val aModulePath = 4
  val aKernelName = 5
  val aConstant = 6
  val aBlock = 7
  val anInductive = 8
  val aConstructor = 9
  val aProjection = 10
  val aProjectionUse = 11
  val aLevel = 12
  val aUniverse = 13
  val aQuality = 14
  val aVariable = 15
  val aGlobalQuality = 16
  val aSort = 17
  val aRelevance = 18
  val aBinder = 19
  val anInstance = 20
  val aFamily = 21
  val aContext = 22
  val aUniverseContext = 23
  val aResolver = 24
  val aSubstitution = 25
  val aDischarge = 26
  val aFlags = 27
  val aStrategies = 28

  (* The number of the last resolver, substitution or discharge that was made. *)
  val numbered = ref 0
  fun next () = (numbered := !numbered + 1; !numbered)

  (* What makes values of one memory, whose text has `length` bytes. *)
  type reader =
    {library : M.value -> D.library,
     summary : M.value -> {name : Names.name, requires : (Names.name * string) list},
     proofs : M.value -> int,
     proof : M.value * int -> {proof : D.term, levels : D.levels option} option,
     forget : unit -> unit,
     terms : int array}

  fun reader ({terms, names} : tables, memory : M.memory, length) : reader =
    let
      val paths = N.paths names

      (* ---- The memory ---- *)

      fun part (v, i) = M.field (memory, v, i)
      fun int v = M.int (memory, v)
      fun bool v = M.int (memory, v) = 1
      fun text v = M.string (memory, v)

      val left = ref (elementsOfByte * length + 1000000)
      fun spend n =
        (left := !left - n;
         if !left < 0 then Verdict.exhausted "what the file shares is too much when it is written out" else ())

      val depth = ref 0
      fun deeper f v =
        let
          val () = depth := !depth + 1
          val () =
            if !depth > deepest then Verdict.exhausted ("values " ^ Int.toString deepest ^ " deep in one another")
            else ()
          val x = f v
        in
          depth := !depth - 1;
          x
        end

      (* ---- Numbers of objects ---- *)

      val others : int IntTable.table = IntTable.new 16

      fun remember (kind, v, x) =
        if M.note (memory, v) = 0 then M.setNote (memory, v, kinds * x + kind)
        else IntTable.insert (others, kinds * M.key v + kind, x)

      (* The number that `make` gives for `v`, or gave before. *)
      fun once (kind, make) v =
        let
          val n = M.note (memory, v)
          fun new () = let val x = make v in remember (kind, v, x); x end
        in
          if n mod kinds = kind then n div kinds
          else if n = 0 then new ()
          else
            case IntTable.find (others, kinds * M.key v + kind) of
              SOME x => x
            | NONE => new ()
        end

      (* The same for what has no number of its own. *)
      fun kept (kind, make) =
        let
          val made = DynArray.fromList []
          val number = once (kind, fn v => (DynArray.push (made, make v); DynArray.length made - 1))
        in
          fn v => DynArray.sub (made, number v)
        end

      (* ---- Lists, arrays, sets and maps ---- *)

      fun list f v =
        let
          fun go (v, done) =
            if M.isInt v then rev done else (spend 1; go (part (v, 1), f (part (v, 0)) :: done))
        in
          go (v, [])
        end

      fun vector f v =
        let val n = M.size (memory, v)
        in spend n; Vector.tabulate (n, fn i => f (part (v, i)))
        end

      fun elements f v = Vector.foldr (op ::) [] (vector f v)

      fun option f v = if M.isInt v then NONE else SOME (f (part (v, 0)))

      (* The nodes of a tree in their order, by `f`, where `after` is the number of
         the field with the nodes after one. *)
      fun nodes (f, after) v =
        let
          (* `later` are nodes whose own and whose first field are to come *)
          fun go (v, later, done) =
            if not (M.isInt v) then (spend 1; go (part (v, after), v :: later, done))
            else
              case later of
                [] => done
              | v :: later => go (part (v, 0), later, f v :: done)
        in
          go (v, [], [])
        end

      fun set f = nodes (fn v => f (part (v, 1)), 2)
      fun map' (f, g) = nodes (fn v => (f (part (v, 1)), g (part (v, 2))), 3)
      fun hashedSet f v = List.concat (nodes (fn v => set f (part (v, 2)), 3) v)
      fun hashedMap (f, g) v = List.concat (nodes (fn v => map' (f, g) (part (v, 2)), 3) v)

      (* A number of the file that counts from `first`. *)
      fun counted (what, first, v) =
        let val i = int v
        in if i < first then Verdict.reject (what ^ " of number " ^ Int.toString i) else i - first
        end

      (* ---- Names ---- *)

      fun item (kind, number, nth, make) =
        let val number = once (kind, fn v => number (make v))
        in fn v => nth (names, number v)
        end

      val identifier =
        item (anIdentifier, N.Identifier.number, N.Identifier.nth, fn v => N.Identifier.item (names, text v))

      (* The file has the innermost part first. *)
      val pathNumber =
        once (aPath, fn v =>
          Names.number (List.foldr (fn (x, n) => Names.str (paths, n, x)) Names.anonymous (list text v)))
      fun path v = if M.isInt v then Names.anonymous else Names.nth (paths, pathNumber v)

      fun bound v : N.bound =
        {number = int (part (v, 0)), name = identifier (part (v, 1)), library = path (part (v, 2))}

      fun modulePath v =
        item (aModulePath, N.ModulePath.number, N.ModulePath.nth, deeper (fn v =>
          N.ModulePath.item (names,
            case M.tag (memory, v) of
              0 => N.Library (path (part (v, 0)))
            | 1 => N.Bound (bound (part (v, 0)))
            | _ => N.Within (modulePath (part (v, 0)), identifier (part (v, 1)))))) v

      (* The third field of a name is a hash. *)
      val kernelName =
        item (aKernelName, N.KernelName.number, N.KernelName.nth, fn v =>
          N.KernelName.item (names, {path = modulePath (part (v, 0)), label = identifier (part (v, 1))}))

      fun global v : N.globalView =
        let val user = kernelName (part (v, 0))
        in {user = user, canonical = if M.tag (memory, v) = 0 then user else kernelName (part (v, 1))}
        end

      val constant =
        item (aConstant, N.Constant.number, N.Constant.nth, fn v => N.Constant.item (names, global v))
      val block = item (aBlock, N.Block.number, N.Block.nth, fn v => N.Block.item (names, global v))

      val inductive =
        item (anInductive, N.Inductive.number, N.Inductive.nth, fn v =>
          N.Inductive.item (names,
            {block = block (part (v, 0)), index = counted ("an inductive type", 0, part (v, 1))}))

      val constructor =
        item (aConstructor, N.Constructor.number, N.Constructor.nth, fn v =>
          N.Constructor.item (names,
            {inductive = inductive (part (v, 0)), index = counted ("a constructor", 1, part (v, 1))}))

      val projection =
        item (aProjection, N.Projection.number, N.Projection.nth, fn v =>
          N.Projection.item (names,
            {inductive = inductive (part (v, 0)), parameters = counted ("parameters", 0, part (v, 1)),
             argument = counted ("an argument", 0, part (v, 2))}))

      (* ---- Universes ---- *)

      (* A level is a hash and the level itself. *)
      val level =
        item (aLevel, N.Level.number, N.Level.nth, fn v =>
          let val v = part (v, 1)
          in
            N.Level.item (names,
              if M.isInt v then N.SetLevel
              else if M.tag (memory, v) = 1 then N.LevelVariable (counted ("a level", 0, part (v, 0)))
              else
                let val v = part (v, 0)
                in
                  N.GlobalLevel {library = path (part (v, 0)), process = text (part (v, 1)),
                                 number = int (part (v, 2))}
                end)
          end)

      val universeNumber =
        once (aUniverse, fn v =>
          N.Universe.number (N.Universe.item (names,
            Vector.fromList (list (fn v => (level (part (v, 0)), int (part (v, 1)))) v))))
      fun universe v =
        if M.isInt v then N.Universe.item (names, Vector.fromList [])
        else N.Universe.nth (names, universeNumber v)

      val globalQuality =
        item (aGlobalQuality, N.Quality.number, N.Quality.nth, fn v =>
          N.Quality.item (names, N.QGlobal {library = path (part (v, 0)), number = int (part (v, 1))}))

      val variable =
        item (aVariable, N.Quality.number, N.Quality.nth, fn v =>
          N.Quality.item (names,
            case M.tag (memory, v) of
              0 => N.QVariable (counted ("a quality", 0, part (v, 0)))
            | 1 => N.QSection (counted ("a quality", 0, part (v, 0)))
            | _ => Verdict.decline "a quality variable that was never determined"))

      val quality =
        item (aQuality, N.Quality.number, N.Quality.nth, fn v =>
          case M.tag (memory, v) of
            0 => variable (part (v, 0))
          | 1 => N.Quality.item (names, case int (part (v, 0)) of 0 => N.QProp | 1 => N.QSProp | _ => N.QType)
          | _ => globalQuality (part (v, 0)))

      val sorts = Vector.map (fn s => N.Sort.item (names, s)) (Vector.fromList [N.SSProp, N.SProp, N.SSet])
      val sortNumber =
        once (aSort, fn v =>
          N.Sort.number (N.Sort.item (names,
            case M.tag (memory, v) of
              0 => N.SType (universe (part (v, 0)))
            | 1 => N.SQuality (globalQuality (part (v, 0)), universe (part (v, 1)))
            | _ => N.SQuality (variable (part (v, 0)), universe (part (v, 1))))))
      fun sort v = if M.isInt v then Vector.sub (sorts, int v) else N.Sort.nth (names, sortNumber v)

      val relevanceNumber =
        once (aRelevance, fn v =>
          N.Relevance.number (N.Relevance.item (names, N.RelevanceOf (variable (part (v, 0))))))
      fun relevance v =
        if M.isInt v then (if int v = 0 then N.relevant else N.irrelevant)
        else N.Relevance.nth (names, relevanceNumber v)

      val instance =
        item (anInstance, N.Instance.number, N.Instance.nth, fn v =>
          N.Instance.item (names,
            {qualities = vector quality (part (v, 0)), levels = vector level (part (v, 1))}))

      (* The kind of the first is not looked at by a type of one constructor. *)
      fun elimination v =
        if int (part (v, 1)) = 0 then (quality (part (v, 0)), quality (part (v, 2)))
        else Verdict.decline "a constraint on qualities other than that one is eliminated into the other"
      val eliminations = set elimination

      fun constraint v =
        (level (part (v, 0)), case int (part (v, 1)) of 0 => D.Less | 1 => D.AtMost | _ => D.Equal,
         level (part (v, 2)))
      val constraints = set constraint

      val universeContext =
        kept (aUniverseContext, fn v =>
          let
            val bound = part (v, 0)
            val asked = part (v, 1)
            val names' = vector (option identifier)
          in
            {qualities = names' (part (bound, 0)), levels = names' (part (bound, 1)),
             constraints = {eliminations = eliminations (part (asked, 0)), levels = constraints (part (asked, 1))}}
            : D.universeContext
          end)

      fun levels v : D.levels =
        {levels = hashedSet level (part (v, 0)), constraints = constraints (part (v, 1))}

      (* ---- Terms ---- *)

      val counts = Array.array (21, 0)

      (* The objects whose terms were made since the last `forget`. *)
      val news : M.value list ref = ref []

      val binderNumber =
        once (aBinder, fn v =>
          N.Binder.number (N.Binder.item (names,
            {name = option identifier (part (v, 0)), relevance = relevance (part (v, 1))})))
      fun binder v = N.Binder.nth (names, binderNumber v)
      val binders = vector binderNumber

      val family =
        once (aFamily, fn v =>
          N.Family.number (N.Family.item (names,
            {inductive = inductive (part (v, 0)), parameters = counted ("parameters", 0, part (v, 1)),
             declarations = vector int (part (v, 2)), arguments = vector int (part (v, 3))})))

      val projectionUse =
        once (aProjectionUse, fn v =>
          (* the term, whose projection has whether it is unfolded beside it *)
          let val p = part (v, 0)
          in
            N.ProjectionUse.number (N.ProjectionUse.item (names,
              {projection = projection (part (p, 0)), unfolded = bool (part (p, 1)),
               relevance = relevance (part (v, 1))}))
          end)

      fun instanceNumber v = N.Instance.number (instance v)

      (* A maker of a block raises `Domain` where the parts do not fit. *)
      fun wellMade f = f () handle Domain => Verdict.reject "recursive functions of which some lack a part"

      fun term v =
        let val n = M.note (memory, v)
        in if n mod kinds = aTerm then TermStore.nth (terms, n div kinds) else newTerm v
        end

      and newTerm v =
        case if M.note (memory, v) = 0 then NONE else IntTable.find (others, kinds * M.key v + aTerm) of
          SOME i => TermStore.nth (terms, i)
        | NONE =>
            let
              val t = deeper make v
            in
              remember (aTerm, v, TermStore.number t);
              news := v :: !news;
              Array.update (counts, M.tag (memory, v), Array.sub (counts, M.tag (memory, v)) + 1);
              t
            end

      and make v =
        case M.tag (memory, v) of
          0 => TermStore.var (terms, counted ("a variable", 1, part (v, 0)))
        | 1 => TermStore.named (terms, N.Identifier.number (identifier (part (v, 0))))
        | 4 => TermStore.sort (terms, N.Sort.number (sort (part (v, 0))))
        | 5 =>
            let val how = case int (part (v, 1)) of 0 => N.MachineCast | 1 => N.NativeCast | _ => N.DefaultCast
            in TermStore.cast (terms, N.castNumber how, term (part (v, 0)), term (part (v, 2)))
            end
        | 6 => TermStore.pi (terms, binderNumber (part (v, 0)), term (part (v, 1)), term (part (v, 2)))
        | 7 => TermStore.lam (terms, binderNumber (part (v, 0)), term (part (v, 1)), term (part (v, 2)))
        | 8 =>
            (* the value is before its type *)
            let val value = term (part (v, 1))
            in TermStore.letIn (terms, binderNumber (part (v, 0)), term (part (v, 2)), value, term (part (v, 3)))
            end
        | 9 =>
            let
              val f = term (part (v, 0))
              val arguments = part (v, 1)
            in
              case M.size (memory, arguments) of
                0 => Verdict.decline "an application to nothing"
              | 1 => TermStore.app (terms, f, term (part (arguments, 0)))
              | _ => TermStore.apps (terms, f, vector term arguments)
            end
        | 10 =>
            let val v = part (v, 0)
            in TermStore.const (terms, N.Constant.number (constant (part (v, 0))), instanceNumber (part (v, 1)))
            end
        | 11 =>
            let val v = part (v, 0)
            in TermStore.ind (terms, N.Inductive.number (inductive (part (v, 0))), instanceNumber (part (v, 1)))
            end
        | 12 =>
            let val v = part (v, 0)
            in TermStore.con (terms, N.Constructor.number (constructor (part (v, 0))), instanceNumber (part (v, 1)))
            end
        | 13 =>
            let
              val motive = part (v, 3)
              fun scope v = {binders = binders (part (v, 0)), body = term (part (v, 1))}
            in
              TermStore.cases (terms,
                {family = family (part (v, 0)), instance = instanceNumber (part (v, 1)),
                 params = vector term (part (v, 2)), motive = scope (part (motive, 0)),
                 relevance = N.Relevance.number (relevance (part (motive, 1))),
                 indices = option (vector term) (part (v, 4)), subject = term (part (v, 5)),
                 branches = vector scope (part (v, 6))})
            end
        | 14 =>
            let
              val v = part (v, 0)
              val which = part (v, 0)
              val block = recursive (part (v, 1))
            in
              wellMade (fn () =>
                TermStore.fix (terms, {decreasing = vector int (part (which, 0)), index = int (part (which, 1)),
                                       block = block}))
            end
        | 15 =>
            let
              val v = part (v, 0)
              val block = recursive (part (v, 1))
            in
              wellMade (fn () => TermStore.cofix (terms, {index = int (part (v, 0)), block = block}))
            end
        | 16 =>
            let
              val argument = #argument (N.Projection.view (names, projection (part (part (v, 0), 0))))
            in
              TermStore.proj (terms, projectionUse v, argument, term (part (v, 2)))
            end
        | 17 => TermStore.int (terms, Word64.andb (M.word (memory, part (v, 0)), 0wx7FFFFFFFFFFFFFFF))
        | 18 => TermStore.float (terms, N.floatBits (M.word (memory, part (v, 0))))
        | 19 => TermStore.str (terms, text (part (v, 0)))
        | _ =>
            TermStore.array (terms,
              {instance = instanceNumber (part (v, 0)), elements = vector term (part (v, 1)),
               default = term (part (v, 2)), ty = term (part (v, 3))})

      and recursive v =
        {binders = binders (part (v, 0)), types = vector term (part (v, 1)), bodies = vector term (part (v, 2))}

      (* ---- Contexts ---- *)

      (* The file has the innermost first. *)
      fun declared name v =
        let
          fun go (v, done) =
            if M.isInt v then done
            else
              let
                val d = part (v, 0)
                val name = name (part (d, 0))
                val one =
                  if M.tag (memory, d) = 0 then {name = name, ty = term (part (d, 1)), value = NONE}
                  else {name = name, ty = term (part (d, 2)), value = SOME (term (part (d, 1)))}
              in
                spend 1;
                go (part (v, 1), one :: done)
              end
        in
          go (v, [])
        end

      val someContext = kept (aContext, declared binder)
      fun context v : D.context = if M.isInt v then [] else someContext v

      val sectionContext : M.value -> D.sectionContext =
        declared (fn v => (identifier (part (v, 0)), relevance (part (v, 1))))

      fun universes v =
        if M.isInt v then D.Monomorphic else D.Polymorphic (universeContext (part (v, 0)))

      (* ---- Substitutions and proofs ---- *)

      fun hint v =
        if M.tag (memory, v) = 0 then
          D.Inline (int (part (v, 0)),
                    option (fn v => (term (part (v, 0)), universeContext (part (v, 1)))) (part (v, 1)))
        else D.Equivalent (kernelName (part (v, 0)))

      val resolver =
        kept (aResolver, fn v =>
          {number = next (), path = modulePath (part (v, 0)), paths = map' (modulePath, modulePath) (part (v, 1)),
           hints = hashedMap (kernelName, hint) (part (v, 2))} : D.resolver)

      val someSubstitution =
        kept (aSubstitution, fn v => {number = next (), replaced = map' (modulePath, resolver) v} : D.substitution)
      fun substitution v = if M.isInt v then {number = 0, replaced = []} else someSubstitution v

      fun reuse v : D.reuse = {arguments = list identifier (part (v, 0)), instance = instance (part (v, 1))}

      val discharge =
        kept (aDischarge, fn v =>
          let
            val uses = part (v, 0)
            val over = part (v, 1)
          in
            {number = next (), constants = hashedMap (constant, reuse) (part (uses, 0)),
             blocks = hashedMap (block, reuse) (part (uses, 1)),
             context = sectionContext (part (over, 0)), universes = universeContext (part (over, 1)),
             instance = instance (part (over, 2))} : D.discharge
          end)

      (* In both lists of the file, what is to be done first is last. *)
      fun proofOf v : D.proof =
        {library = path (part (v, 2)), index = int (part (v, 3)), sections = rev (list discharge (part (v, 1))),
         substitutions = rev (list substitution (part (v, 0)))}

      (* ---- Flags ---- *)

      fun strategy v =
        if M.isInt v then (if int v = 0 then D.Expand else D.Last) else D.Level (int (part (v, 0)))
      fun choice (f, v) : 'a D.choice = {others = bool (part (v, 0)), items = set f (part (v, 1))}

      val strategies =
        kept (aStrategies, fn v =>
          {variables = map' (identifier, strategy) (part (v, 0)),
           constants = hashedMap (constant, strategy) (part (v, 1)),
           projections = hashedMap (projection, strategy) (part (v, 2)),
           transparentVariables = choice (identifier, part (v, 3)),
           transparentConstants = choice (constant, part (v, 4)),
           transparentProjections = choice (projection, part (v, 5))} : D.strategies)

      val flags =
        kept (aFlags, fn v =>
          let fun is i = bool (part (v, i))
          in
            {guarded = is 0, positive = is 1, universes = is 2, eliminations = is 3,
             strategies = strategies (part (v, 4)), sharedReduction = is 5, dependencyHeuristic = is 6,
             machine = is 7, native = is 8, indicesMatter = is 9, impredicativeSet = is 10, sprop = is 11,
             uip = is 12} : D.flags
          end)

      (* ---- Constants ---- *)

      val primitives = Vector.fromList
        [D.Int63head0, D.Int63tail0, D.Int63add, D.Int63sub, D.Int63mul, D.Int63div, D.Int63mod, D.Int63divs,
         D.Int63mods, D.Int63lsr, D.Int63lsl, D.Int63asr, D.Int63land, D.Int63lor, D.Int63lxor, D.Int63addc,
         D.Int63subc, D.Int63addCarryC, D.Int63subCarryC, D.Int63mulc, D.Int63diveucl, D.Int63div21,
         D.Int63addMulDiv, D.Int63eq, D.Int63lt, D.Int63le, D.Int63lts, D.Int63les, D.Int63compare,
         D.Int63compares, D.Float64opp, D.Float64abs, D.Float64eq, D.Float64lt, D.Float64le, D.Float64compare,
         D.Float64equal, D.Float64classify, D.Float64add, D.Float64sub, D.Float64mul, D.Float64div,
         D.Float64sqrt, D.Float64ofUint63, D.Float64normfr_mantissa, D.Float64frshiftexp, D.Float64ldshiftexp,
         D.Float64next_up, D.Float64next_down, D.Arraymake, D.Arrayget, D.Arraydefault, D.Arrayset,
         D.Arraycopy, D.Arraylength, D.Stringmake, D.Stringlength, D.Stringget, D.Stringsub, D.Stringcat,
         D.Stringcompare]

      fun definition v =
        case M.tag (memory, v) of
          0 => D.Assumed (option int (part (v, 0)))
        | 1 => D.Defined (term (part (v, 0)))
        | 2 => D.Proved (proofOf (part (v, 0)))
        | 3 =>
            let val i = int (part (v, 0))
            in
              if i < Vector.length primitives then D.Primitive (Vector.sub (primitives, i))
              else Verdict.decline ("the primitive operation of number " ^ Int.toString i)
            end
        | _ => Verdict.decline "a symbol of rewrite rules"

      fun constantBody v : D.constant =
        {sectionInstance = instance (part (v, 1)), definition = definition (part (v, 2)), ty = term (part (v, 3)),
         relevance = relevance (part (v, 4)), universes = universes (part (v, 6)), inlined = bool (part (v, 7)),
         flags = flags (part (v, 8))}

      (* ---- Inductive types ---- *)

      (* Arrays that have to be as long as another, element by element. *)
      fun alike (n, v) =
        if M.size (memory, v) = n then fn i => part (v, i)
        else Verdict.reject "an inductive type that says some things of more constructors or fields than others"

      fun record v =
        if M.isInt v then (if int v = 0 then D.NoRecord else D.PlainRecord)
        else
          let
            val n = M.size (memory, part (v, 1))
            val name = alike (n, part (v, 1))
            val relevant = alike (n, part (v, 2))
            val ty = alike (n, part (v, 3))
          in
            spend n;
            D.PrimitiveRecord
              {binder = identifier (part (v, 0)),
               projections = Vector.tabulate (n, fn i =>
                 {name = identifier (name i), relevance = relevance (relevant i), ty = term (ty i)}),
               eta = case int (part (v, 4)) of 0 => D.AlwaysEta | 1 => D.MaybeEta | _ => D.NoEta}
          end

      fun squash v =
        if M.isInt v then D.NotSquashed
        else
          let val v = part (v, 0)
          in if M.isInt v then D.Squashed else D.SquashedFor (set quality (part (v, 0)))
          end

      fun automaton v : D.automaton =
        let
          fun recursive v =
            if M.isInt v then D.NotRecursive
            else
              let val v = part (v, 0)
              in
                if M.tag (memory, v) = 0 then D.InductiveArgument (inductive (part (v, 0)))
                else D.PrimitiveArgument (constant (part (v, 0)))
              end
        in
          {start = int (part (v, 0)),
           states = vector (fn v => (recursive (part (v, 0)), vector (vector int) (part (v, 1)))) (part (v, 1))}
        end

      fun inductiveBody v : D.inductive =
        let
          val n = M.size (memory, part (v, 5))
          val name = alike (n, part (v, 5))
          val ty = alike (n, part (v, 6))
          val whole = alike (n, part (v, 10))
          val arguments = alike (n, part (v, 11))
          val declarations = alike (n, part (v, 12))
        in
          spend n;
          {name = identifier (part (v, 0)), context = context (part (v, 1)), sort = sort (part (v, 2)),
           arity = term (part (v, 3)), record = record (part (v, 4)), arguments = int (part (v, 7)),
           declarations = int (part (v, 8)), squash = squash (part (v, 9)),
           constructors = Vector.tabulate (n, fn i =>
             {name = identifier (name i), ty = term (ty i), context = context (part (whole i, 0)),
              result = term (part (whole i, 1)), arguments = int (arguments i),
              declarations = int (declarations i)}),
           automaton = automaton (part (v, 13)), relevance = relevance (part (v, 14)),
           needsIndicesNotToMatter = bool (part (v, 15))}
        end

      fun template v : D.template =
        {parameters = list (option sort) (part (v, 0)), sort = sort (part (v, 1)),
         context = universeContext (part (v, 2)), defaults = instance (part (v, 3))}

      fun variance v = case int v of 0 => D.Independent | 1 => D.Covariant | _ => D.Invariant

      fun blockBody v : D.block =
        {types = vector inductiveBody (part (v, 0)),
         finiteness = case int (part (v, 1)) of 0 => D.Finite | 1 => D.CoFinite | _ => D.NonRecursive,
         sectionInstance = instance (part (v, 3)), parameters = int (part (v, 4)), uniform = int (part (v, 5)),
         context = context (part (v, 6)), universes = universes (part (v, 7)),
         template = option template (part (v, 8)), variance = option (vector variance) (part (v, 9)),
         sectionVariance = option (vector variance) (part (v, 10)), matching = option bool (part (v, 11)),
         flags = flags (part (v, 12))}

      (* ---- Modules ---- *)

      fun expression v =
        deeper (fn v =>
          (spend 1;
           case M.tag (memory, v) of
             0 => D.Path (modulePath (part (v, 0)))
           | 1 => D.Apply (expression (part (v, 0)), modulePath (part (v, 1)))
           | _ =>
               let
                 val e = expression (part (v, 0))
                 val w = part (v, 1)
                 val names = list identifier (part (w, 0))
               in
                 if M.tag (memory, w) = 0 then D.WithModule (e, names, modulePath (part (w, 1)))
                 else
                   let val d = part (w, 1)
                   in D.WithDefinition (e, names, term (part (d, 0)), option universeContext (part (d, 1)))
                   end
               end)) v

      fun functorExpression v : D.functorExpression =
        let
          fun go (v, n) =
            if M.tag (memory, v) = 0 then {parameters = n, body = expression (part (v, 0))}
            else (spend 1; go (part (v, 0), n + 1))
        in
          go (v, 0)
        end

      (* `f ()`, with the field's name in the reason of a verdict. *)
      fun within name f =
        f () handle Verdict.Stop (v, why) =>
          raise Verdict.Stop (v, why ^ (if String.isSubstring ", in " why then " of " else ", in ") ^ name)

      fun fields v =
        list (fn v =>
          let
            val name = identifier (part (v, 0))
            val v = part (v, 1)
            val body = part (v, 0)
          in
            (name,
             within (N.Identifier.view (names, name)) (fn () =>
               case M.tag (memory, v) of
                 0 => D.ConstantField (constantBody body)
               | 1 => D.BlockField (blockBody body)
               | 2 => Verdict.decline "rewrite rules"
               | 3 => D.ModuleField (deeper module body)
               | _ => D.TypeField (deeper moduleType body)))
          end) v

      and signature' v =
        deeper (fn v =>
          (spend 1;
           if M.tag (memory, v) = 0 then D.Fields (fields (part (v, 0)))
           else
             D.Functor (N.ModulePath.item (names, N.Bound (bound (part (v, 0)))), moduleType (part (v, 1)),
                        signature' (part (v, 2))))) v

      and module v =
        let
          (* after a constructor that says that this is a module *)
          val i = part (part (v, 0), 0)
          val implementation =
            if M.isInt i then (if int i = 0 then D.Abstract else D.AsSigned)
            else if M.tag (memory, i) = 0 then D.Expression (functorExpression (part (i, 0)))
            else D.Implemented (resolver (part (i, 0)), fields (part (i, 1)))
        in
          D.Module {implementation = implementation, body = signature' (part (v, 1)),
                    written = option functorExpression (part (v, 2)), resolver = resolver (part (v, 3))}
        end

      and moduleType v =
        D.ModuleType {body = signature' (part (v, 1)), written = option functorExpression (part (v, 2)),
                      resolver = resolver (part (v, 3))}

      (* ---- The segments ---- *)

      val requires =
        elements (fn v =>
          let val digest = part (v, 1)
          in
            if M.tag (memory, digest) = 0 then (path (part (v, 0)), text (part (digest, 0)))
            else Verdict.decline "a required library with two digests"
          end)

      fun builtIn v =
        if M.tag (memory, v) = 0 then
          (case int (part (v, 0)) of
             0 => D.BoolType
           | 1 => D.CarryType
           | 2 => D.PairType
           | 3 => D.ComparisonType
           | 4 => D.FloatComparisonType
           | _ => D.FloatClassType) (inductive (part (v, 1)))
        else
          (case int (part (v, 0)) of
             0 => D.Int63Type
           | 1 => D.Float64Type
           | 2 => D.StringType
           | _ => D.ArrayType) (constant (part (v, 1)))

      fun library v : D.library =
        let val v = part (v, 0)
        in
          {name = path (part (v, 0)), body = module (part (v, 1)), levels = levels (part (v, 2)),
           qualities = set globalQuality (part (part (v, 3), 0)), eliminations = eliminations (part (part (v, 3), 1)),
           requires = requires (part (v, 4)), rewriteRules = bool (part (part (v, 5), 0)),
           builtIns = list builtIn (part (v, 6))}
        end

      fun summary v = {name = path (part (v, 0)), requires = requires (part (v, 1))}

      fun proof (v, i) =
        option (fn v =>
          let val more = part (v, 1)
          in
            {proof = term (part (v, 0)),
             levels = if M.tag (memory, more) = 0 then NONE else SOME (levels (part (more, 0)))}
          end) (part (v, i))

      fun forget () =
        (app (fn v =>
           if M.note (memory, v) mod kinds = aTerm then M.setNote (memory, v, 0)
           else ignore (IntTable.remove (others, kinds * M.key v + aTerm))) (!news);
         news := [])
    in
      {library = library, summary = summary, proofs = fn v => M.size (memory, v), proof = proof, forget = forget,
       terms = counts}
    end
end
