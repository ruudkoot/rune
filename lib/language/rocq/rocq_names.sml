(* Rocq's things in intern tables, a table for each kind.

   Implements: ROCQ_NAMES *)
structure RocqNames :> ROCQ_NAMES =
struct
  type identifier = int
  type modulePath = int
  type kernelName = int
  type constant = int
  type block = int
  type inductive = int
  type constructor = int
  type projection = int
  type projectionUse = int
  type level = int
  type universe = int
  type quality = int
  type sort = int
  type relevance = int
  type binder = int
  type instance = int
  type family = int

  type bound = {number : int, name : identifier, library : Names.name}

  datatype modulePathView =
      Library of Names.name
    | Bound of bound
    | Within of modulePath * identifier

  type kernelNameView = {path : modulePath, label : identifier}
  type globalView = {user : kernelName, canonical : kernelName}
  type inductiveView = {block : block, index : int}
  type constructorView = {inductive : inductive, index : int}
  type projectionView = {inductive : inductive, parameters : int, argument : int}
  type projectionUseView = {projection : projection, unfolded : bool, relevance : relevance}

  datatype levelView =
      SetLevel
    | GlobalLevel of {library : Names.name, process : string, number : int}
    | LevelVariable of int

  type universeView = (level * int) vector

  datatype qualityView =
      QProp
    | QSProp
    | QType
    | QGlobal of {library : Names.name, number : int}
    | QVariable of int
    | QSection of int

  datatype sortView =
      SSProp
    | SProp
    | SSet
    | SType of universe
    | SQuality of quality * universe

  datatype relevanceView =
      Relevant
    | Irrelevant
    | RelevanceOf of quality

  type binderView = {name : identifier option, relevance : relevance}
  type instanceView = {qualities : quality vector, levels : level vector}
  type familyView =
    {inductive : inductive, parameters : int, arguments : int vector, declarations : int vector}

  (* ---- Hashes ---- *)

  fun two (a, b) = Hash.combine (Hash.int a, Hash.int b)
  fun three (a, b, c) = Hash.combine (two (a, b), Hash.int c)
  fun library n = Names.number n
  fun ints (v, h) = Vector.foldl (fn (i, h) => Hash.combine (h, Hash.int i)) h v
  fun flag b = if b then 1 else 0

  structure Identifiers = InternTableFn (struct
    type hash_key = string
    val hash = Hash.string
    fun same (a : string, b) = a = b
  end)
  structure ModulePaths = InternTableFn (struct
    type hash_key = modulePathView
    fun hash p =
      case p of
        Library n => Hash.int (library n)
      | Bound {number, name, library = l} => three (~1 - number, name, library l)
      | Within (p, x) => two (p, x)
    fun same (a : modulePathView, b) = a = b
  end)
  structure KernelNames = InternTableFn (struct
    type hash_key = kernelNameView
    fun hash {path, label} = two (path, label)
    fun same (a : kernelNameView, b) = a = b
  end)
  structure Globals = InternTableFn (struct
    type hash_key = globalView
    fun hash {user, canonical} = two (user, canonical)
    fun same (a : globalView, b) = a = b
  end)
  structure Inductives = InternTableFn (struct
    type hash_key = inductiveView
    fun hash {block, index} = two (block, index)
    fun same (a : inductiveView, b) = a = b
  end)
  structure Constructors = InternTableFn (struct
    type hash_key = constructorView
    fun hash {inductive, index} = two (inductive, index)
    fun same (a : constructorView, b) = a = b
  end)
  structure Projections = InternTableFn (struct
    type hash_key = projectionView
    fun hash {inductive, parameters, argument} = three (inductive, parameters, argument)
    fun same (a : projectionView, b) = a = b
  end)
  structure ProjectionUses = InternTableFn (struct
    type hash_key = projectionUseView
    fun hash {projection, unfolded, relevance} = three (projection, flag unfolded, relevance)
    fun same (a : projectionUseView, b) = a = b
  end)
  structure Levels = InternTableFn (struct
    type hash_key = levelView
    fun hash l =
      case l of
        SetLevel => Hash.seed
      | GlobalLevel {library = l, process, number} =>
          Hash.combine (two (library l, number), Hash.string process)
      | LevelVariable i => Hash.int (~1 - i)
    fun same (a : levelView, b) = a = b
  end)
  structure Universes = InternTableFn (struct
    type hash_key = universeView
    fun hash u = Vector.foldl (fn ((l, n), h) => Hash.combine (h, two (l, n))) Hash.seed u
    fun same (a : universeView, b) = a = b
  end)
  structure Qualities = InternTableFn (struct
    type hash_key = qualityView
    fun hash q =
      case q of
        QProp => Hash.int 0
      | QSProp => Hash.int 1
      | QType => Hash.int 2
      | QGlobal {library = l, number} => three (3, library l, number)
      | QVariable i => two (4, i)
      | QSection i => two (5, i)
    fun same (a : qualityView, b) = a = b
  end)
  structure Sorts = InternTableFn (struct
    type hash_key = sortView
    fun hash s =
      case s of
        SSProp => Hash.int 0
      | SProp => Hash.int 1
      | SSet => Hash.int 2
      | SType u => two (3, u)
      | SQuality (q, u) => three (4, q, u)
    fun same (a : sortView, b) = a = b
  end)
  structure Relevances = InternTableFn (struct
    type hash_key = relevanceView
    fun hash r =
      case r of
        Relevant => Hash.int 0
      | Irrelevant => Hash.int 1
      | RelevanceOf q => two (2, q)
    fun same (a : relevanceView, b) = a = b
  end)
  structure Binders = InternTableFn (struct
    type hash_key = binderView
    fun hash {name, relevance} = two (case name of NONE => ~1 | SOME x => x, relevance)
    fun same (a : binderView, b) = a = b
  end)
  structure Instances = InternTableFn (struct
    type hash_key = instanceView
    fun hash {qualities, levels} = ints (levels, ints (qualities, Hash.int (Vector.length qualities)))
    fun same (a : instanceView, b) = a = b
  end)
  structure Families = InternTableFn (struct
    type hash_key = familyView
    fun hash {inductive, parameters, arguments, declarations} =
      ints (declarations, ints (arguments, two (inductive, parameters)))
    fun same (a : familyView, b) = a = b
  end)

  type tables =
    {paths : Names.names, identifiers : Identifiers.table, modulePaths : ModulePaths.table,
     kernelNames : KernelNames.table, constants : Globals.table, blocks : Globals.table,
     inductives : Inductives.table, constructors : Constructors.table, projections : Projections.table,
     projectionUses : ProjectionUses.table, levels : Levels.table, universes : Universes.table,
     qualities : Qualities.table, sorts : Sorts.table, relevances : Relevances.table,
     binders : Binders.table, instances : Instances.table, families : Families.table}

  structure Identifier = RocqTableFn (type tables = tables
    structure Table = Identifiers fun table (t : tables) = #identifiers t)
  structure ModulePath = RocqTableFn (type tables = tables
    structure Table = ModulePaths fun table (t : tables) = #modulePaths t)
  structure KernelName = RocqTableFn (type tables = tables
    structure Table = KernelNames fun table (t : tables) = #kernelNames t)
  structure Constant = RocqTableFn (type tables = tables
    structure Table = Globals fun table (t : tables) = #constants t)
  structure Block = RocqTableFn (type tables = tables
    structure Table = Globals fun table (t : tables) = #blocks t)
  structure Inductive = RocqTableFn (type tables = tables
    structure Table = Inductives fun table (t : tables) = #inductives t)
  structure Constructor = RocqTableFn (type tables = tables
    structure Table = Constructors fun table (t : tables) = #constructors t)
  structure Projection = RocqTableFn (type tables = tables
    structure Table = Projections fun table (t : tables) = #projections t)
  structure ProjectionUse = RocqTableFn (type tables = tables
    structure Table = ProjectionUses fun table (t : tables) = #projectionUses t)
  structure Level = RocqTableFn (type tables = tables
    structure Table = Levels fun table (t : tables) = #levels t)
  structure Universe = RocqTableFn (type tables = tables
    structure Table = Universes fun table (t : tables) = #universes t)
  structure Quality = RocqTableFn (type tables = tables
    structure Table = Qualities fun table (t : tables) = #qualities t)
  structure Sort = RocqTableFn (type tables = tables
    structure Table = Sorts fun table (t : tables) = #sorts t)
  structure Relevance = RocqTableFn (type tables = tables
    structure Table = Relevances fun table (t : tables) = #relevances t)
  structure Binder = RocqTableFn (type tables = tables
    structure Table = Binders fun table (t : tables) = #binders t)
  structure Instance = RocqTableFn (type tables = tables
    structure Table = Instances fun table (t : tables) = #instances t)
  structure Family = RocqTableFn (type tables = tables
    structure Table = Families fun table (t : tables) = #families t)

  val noInstance = 0
  val plainBinder = 0
  val relevant = 0
  val irrelevant = 1

  fun new () =
    let
      val t : tables =
        {paths = Names.new (), identifiers = Identifiers.new 256, modulePaths = ModulePaths.new 64,
         kernelNames = KernelNames.new 256, constants = Globals.new 256, blocks = Globals.new 64,
         inductives = Inductives.new 64, constructors = Constructors.new 64,
         projections = Projections.new 16, projectionUses = ProjectionUses.new 16,
         levels = Levels.new 64, universes = Universes.new 64, qualities = Qualities.new 8,
         sorts = Sorts.new 64, relevances = Relevances.new 8, binders = Binders.new 256,
         instances = Instances.new 64, families = Families.new 64}
    in
      ignore (Relevance.item (t, Relevant));
      ignore (Relevance.item (t, Irrelevant));
      ignore (Binder.item (t, {name = NONE, relevance = relevant}));
      ignore (Instance.item (t, {qualities = Vector.fromList [], levels = Vector.fromList []}));
      t
    end

  fun paths (t : tables) = #paths t

  datatype cast =
      DefaultCast
    | MachineCast
    | NativeCast

  fun castNumber c =
    case c of
      DefaultCast => 0
    | MachineCast => 1
    | NativeCast => 2

  fun cast i =
    case i of
      0 => DefaultCast
    | 1 => MachineCast
    | 2 => NativeCast
    | _ => raise Subscript

  fun floatBits w =
    (* the exponent all ones, and a fraction that is not 0 *)
    if Word64.andb (w, 0wx7FFFFFFFFFFFFFFF) > 0wx7FF0000000000000 then 0wx7FF8000000000000 else w

  fun pathToString (t, p) =
    let
      fun parts (p, rest) =
        case ModulePath.view (t, p) of
          Library n => Names.toString (paths t, n) :: rest
        | Bound {name, ...} => Identifier.view (t, name) :: rest
        | Within (p, x) => parts (p, Identifier.view (t, x) :: rest)
    in
      String.concatWith "." (parts (p, []))
    end

  fun nameToString (t, n) =
    let val {path, label} = KernelName.view (t, n)
    in pathToString (t, path) ^ "." ^ Identifier.view (t, label)
    end

  fun levelToString (t, l) =
    case Level.view (t, l) of
      SetLevel => "Set"
    | GlobalLevel {library, process, number} =>
        Names.toString (paths t, library) ^ (if process = "" then "" else "." ^ process)
        ^ "." ^ Int.toString number
    | LevelVariable i => "Var " ^ Int.toString i
end
