(* Mutable bijective dense integer interning tables.

   Implements: INTERN_TABLE *)
functor InternTableFn (Key : HASH_KEY) :> INTERN_TABLE where type key = Key.hash_key =
struct
  structure Table = HashTableFn (Key)

  type key = Key.hash_key
  type table = {byKey : int Table.table, byId : key option array ref, len : int ref}

  exception NotFound

  fun new hint =
    let
      val cap = Int.min (Array.maxLen, Int.max (8, hint))
    in
      {byKey = Table.new hint, byId = ref (Array.array (cap, NONE)), len = ref 0}
    end

  fun size ({len, ...} : table) = !len

  fun isEmpty ({len, ...} : table) = !len = 0

  fun find ({byKey, ...} : table, k) = Table.find (byKey, k)

  fun lookup ({byKey, ...} : table, k) =
    case Table.find (byKey, k) of
      SOME id => id
    | NONE => raise NotFound

  fun get ({byId, len, ...} : table, id) =
    if id < 0 orelse id >= !len then
      raise Subscript
    else
      case Array.sub (!byId, id) of
        SOME k => k
      | NONE => raise Subscript

  fun ensureById (byId : key option array ref, needed : int) =
    let
      val arr = !byId
      val cur = Array.length arr
    in
      if needed <= cur then
        ()
      else if needed > Array.maxLen then
        raise Size
      else
        let
          fun nextCap c =
            if c >= needed then c
            else if c <= Array.maxLen div 2 then nextCap (c * 2)
            else Array.maxLen
          val newCap = nextCap (Int.max (8, cur))
          val newArr = Array.array (newCap, NONE)
        in
          ArraySlice.copy {src = ArraySlice.slice (arr, 0, SOME cur), dst = newArr, di = 0};
          byId := newArr
        end
    end

  fun intern ({byKey, byId, len} : table, k) =
    case Table.find (byKey, k) of
      SOME id => id
    | NONE =>
        let
          val id = !len
        in
          if id >= Array.maxLen then
            raise Size
          else
            (ensureById (byId, id + 1);
             Table.insert (byKey, k, id);
             Array.update (!byId, id, SOME k);
             len := id + 1;
             id)
        end

  fun toVector ({byId, len, ...} : table) =
    let
      val arr = !byId
      val n = !len
    in
      Vector.tabulate (n, fn i =>
        case Array.sub (arr, i) of
          SOME k => k
        | NONE => raise Subscript)
    end

  fun fromVector v =
    let
      val n = Vector.length v
      val t = new n
      fun loop i =
        if i >= n then t
        else (ignore (intern (t, Vector.sub (v, i))); loop (i + 1))
    in
      loop 0
    end
end

(* Mutable dense string interning tables.

   Implements: INTERN_TABLE where type key = string *)
structure StringIntern :> INTERN_TABLE where type key = string =
  InternTableFn (struct type hash_key = string val hash = Hash.string fun same (a, b) = a = b end)
