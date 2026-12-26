(* Names in an intern table, each a pair of the name before and the part.

   Implements: NAMES *)
structure Names :> NAMES =
struct
  type name = int

  datatype view =
      Anonymous
    | Str of name * string
    | Num of name * IntInf.int

  structure Table =
    InternTableFn (struct
                     type hash_key = view
                     fun hash v =
                       case v of
                         Anonymous => Hash.seed
                       | Str (n, s) => Hash.combine (Hash.int n, Hash.string s)
                       | Num (n, i) => Hash.combine (Hash.int (~ n - 1), Hash.string (IntInf.toString i))
                     fun same (a : view, b) = a = b
                   end)

  type names = Table.table

  val anonymous = 0

  fun new () =
    let val t = Table.new 1024
    in ignore (Table.intern (t, Anonymous)); t
    end

  fun str (t, n, s) = Table.intern (t, Str (n, s))

  fun num (t, n, i) =
    if IntInf.< (i, IntInf.fromInt 0) then raise Domain else Table.intern (t, Num (n, i))

  fun view (t, n) = Table.get (t, n)

  fun size t = Table.size t

  fun number n = n

  fun nth (t, i) = if 0 <= i andalso i < size t then i else raise Subscript

  fun plain c = Char.isAlphaNum c orelse c = #"_" orelse c = #"'" orelse Char.ord c > 127

  fun part s =
    if s <> "" andalso not (Char.isDigit (String.sub (s, 0))) andalso CharVector.all plain s then s
    else "\194\171" ^ s ^ "\194\187"

  fun toString (t, n) =
    let
      (* The parts before those of `rest`. *)
      fun parts (n, rest) =
        case view (t, n) of
          Anonymous => rest
        | Str (m, s) => parts (m, part s :: rest)
        | Num (m, i) => parts (m, IntInf.toString i :: rest)
    in
      if n = anonymous then "[anonymous]" else String.concatWith "." (parts (n, []))
    end
end
