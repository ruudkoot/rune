(* Levels in an intern table, each what it is made of, and lists of them in
   another.

   Implements: LEAN_LEVEL *)
structure LeanLevel :> LEAN_LEVEL =
struct
  type level = int
  type instance = int

  datatype view =
      Zero
    | Succ of level
    | Max of level * level
    | IMax of level * level
    | Param of Names.name

  (* The first number tells the makers apart. *)
  structure Views =
    InternTableFn (struct
                     type hash_key = view
                     fun hash v =
                       case v of
                         Zero => Hash.int 0
                       | Succ l => Hash.combine (Hash.int 1, Hash.int l)
                       | Max (a, b) => Hash.combine (Hash.int 2, Hash.combine (Hash.int a, Hash.int b))
                       | IMax (a, b) => Hash.combine (Hash.int 3, Hash.combine (Hash.int a, Hash.int b))
                       | Param n => Hash.combine (Hash.int 4, Hash.int (Names.number n))
                     fun same (a : view, b) = a = b
                   end)

  structure Lists =
    InternTableFn (struct
                     type hash_key = level vector
                     val hash = Hash.vector Hash.int
                     fun same (a : level vector, b) = a = b
                   end)

  type levels = {views : Views.table, lists : Lists.table}

  val zero = 0
  val none = 0

  fun new () =
    let val t = {views = Views.new 1024, lists = Lists.new 1024}
    in
      ignore (Views.intern (#views t, Zero));
      ignore (Lists.intern (#lists t, Vector.fromList []));
      t
    end

  fun make ({views, ...} : levels, v) = Views.intern (views, v)

  fun succ (t, l) = make (t, Succ l)
  fun max (t, a, b) = make (t, Max (a, b))
  fun imax (t, a, b) = make (t, IMax (a, b))
  fun param (t, n) = make (t, Param n)

  fun view ({views, ...} : levels, l) = Views.get (views, l)
  fun size ({views, ...} : levels) = Views.size views

  fun number l = l
  fun nth (t, i) = if 0 <= i andalso i < size t then i else raise Subscript

  fun instance ({lists, ...} : levels, v) = Lists.intern (lists, v)
  fun levelsOf ({lists, ...} : levels, i) = Lists.get (lists, i)

  fun instanceNumber i = i

  fun nthInstance ({lists, ...} : levels, i) =
    if 0 <= i andalso i < Lists.size lists then i else raise Subscript
end
