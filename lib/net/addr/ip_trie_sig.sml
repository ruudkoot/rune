(* Maps from prefixes to values, with the longest-prefix match of routing
   tables: the most specific prefix that holds an address. For routes,
   tables of the networks of countries or of autonomous systems, and lists
   of blocked networks.

   A map is a value: `insert` and `remove` make a new one and leave the old
   as it was. It is a binary trie whose paths without a branch are one
   node (PATRICIA, D. R. Morrison, 1968), one for each version, so that
   finding a prefix or the prefixes that hold an address takes as many
   steps as there are prefixes on its path, at most the bits of the
   address, whatever the size of the map.

   Area: Networking and protocols

   See also: `IP_PREFIX`, `IP_SET` *)
signature IP_TRIE =
sig
  (* A map from prefixes to values of type `'a`. *)
  type 'a t

  (* The map with no prefix.

     Example: `size empty = 0` *)
  val empty : 'a t

  (* `insert (m, p, v)` is `m` with `p` mapped to `v`, in place of what
     `p` was mapped to before.

     Example: `find (insert (insert (empty, valOf (IpPrefix.fromString "10.0.0.0/8"), 1), valOf (IpPrefix.fromString "10.0.0.0/8"), 2), valOf (IpPrefix.fromString "10.0.0.0/8")) = SOME 2` *)
  val insert : 'a t * IpPrefix.t * 'a -> 'a t

  (* `remove (m, p)` is `m` without `p`, and `m` when it has no `p`.

     Example: `size (remove (insert (empty, valOf (IpPrefix.fromString "::/0"), ()), valOf (IpPrefix.fromString "::/0"))) = 0` *)
  val remove : 'a t * IpPrefix.t -> 'a t

  (* `find (m, p)` is what `p` itself is mapped to, and `NONE` when it is
     not in `m`, whatever prefixes `m` has that hold it.

     Example: `find (insert (empty, valOf (IpPrefix.fromString "10.0.0.0/8"), 1), valOf (IpPrefix.fromString "10.0.0.0/16")) = NONE` *)
  val find : 'a t * IpPrefix.t -> 'a option

  (* `longestMatch (m, a)` is the longest prefix of `m` that holds `a`, with
     what it is mapped to, and `NONE` when none holds it.

     Example: `Option.map #2 (longestMatch (insert (insert (empty, valOf (IpPrefix.fromString "10.0.0.0/8"), "wide"), valOf (IpPrefix.fromString "10.1.0.0/16"), "narrow"), IpAddr.v4 (0w10, 0w1, 0w2, 0w3))) = SOME "narrow"` *)
  val longestMatch : 'a t * IpAddr.t -> (IpPrefix.t * 'a) option

  (* `matches (m, a)` is every prefix of `m` that holds `a`, with what it is
     mapped to, the longest first: the first is `longestMatch (m, a)`.

     Example: `List.map #2 (matches (insert (insert (empty, valOf (IpPrefix.fromString "10.0.0.0/8"), 8), valOf (IpPrefix.fromString "10.1.0.0/16"), 16), IpAddr.v4 (0w10, 0w1, 0w2, 0w3))) = [16, 8]` *)
  val matches : 'a t * IpAddr.t -> (IpPrefix.t * 'a) list

  (* `foldl f init m` folds `f` over the prefixes of `m` and their values
     in the order of `IpPrefix.compare`.

     The IPv4 prefixes come first, and a prefix before the prefixes inside
     it.

     Example: `foldl (fn (p, _, acc) => acc @ [IpPrefix.toString p]) [] (insert (insert (empty, valOf (IpPrefix.fromString "10.1.0.0/16"), ()), valOf (IpPrefix.fromString "10.0.0.0/8"), ())) = ["10.0.0.0/8", "10.1.0.0/16"]` *)
  val foldl : (IpPrefix.t * 'a * 'b -> 'b) -> 'b -> 'a t -> 'b

  (* `size m` is the number of prefixes of `m`.

     Complexity: constant time. *)
  val size : 'a t -> int
end
