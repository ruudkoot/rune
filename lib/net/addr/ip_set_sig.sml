(* Sets of addresses of both versions, kept as the fewest prefixes that
   hold them, with their union, intersection and difference: allowed and
   blocked networks, the addresses a service answers on, what is left of a
   pool.

   A set is a value, and has one form: two sets with the same addresses
   have the same prefixes, so `=` compares sets.

   Area: Networking and protocols

   See also: `IP_PREFIX`, `IP_TRIE` *)
signature IP_SET =
sig
  (* A set of addresses.

     Example: `fromPrefixes (List.mapPartial IpPrefix.fromString ["10.0.0.0/9", "10.128.0.0/9"]) = fromPrefixes (List.mapPartial IpPrefix.fromString ["10.0.0.0/8"])` *)
  eqtype t

  (* The set with no address.

     Example: `isEmpty empty` *)
  val empty : t

  (* `fromPrefixes ps` is the set of the addresses of the prefixes `ps`.

     Example: `List.map IpPrefix.toString (toPrefixes (fromPrefixes (List.mapPartial IpPrefix.fromString ["10.0.1.0/24", "10.0.0.0/24"]))) = ["10.0.0.0/23"]` *)
  val fromPrefixes : IpPrefix.t list -> t

  (* `toPrefixes s` is the fewest prefixes whose addresses are those of `s`,
     in the order of `IpPrefix.compare`.

     It is `IpPrefix.aggregate` of any list of prefixes that makes `s`.

     Example: `toPrefixes empty = []` *)
  val toPrefixes : t -> IpPrefix.t list

  (* `isEmpty s` is whether `s` has no address.

     Example: `not (isEmpty (fromPrefixes (List.mapPartial IpPrefix.fromString ["::/0"])))` *)
  val isEmpty : t -> bool

  (* `member (s, a)` is whether `a` is in `s`.

     Complexity: logarithmic in the number of prefixes of `s`.

     Example: `member (fromPrefixes (List.mapPartial IpPrefix.fromString ["10.0.0.0/8"]), IpAddr.v4 (0w10, 0w9, 0w8, 0w7))` *)
  val member : t * IpAddr.t -> bool

  (* `size s` is the number of addresses of `s`.

     Example: `size (fromPrefixes (List.mapPartial IpPrefix.fromString ["10.0.0.0/8", "::/127"])) = 16777218` *)
  val size : t -> IntInf.int

  (* `union (s, t)` is the addresses in `s` or in `t`.

     Example: `union (fromPrefixes (List.mapPartial IpPrefix.fromString ["10.0.0.0/9"]), fromPrefixes (List.mapPartial IpPrefix.fromString ["10.128.0.0/9"])) = fromPrefixes (List.mapPartial IpPrefix.fromString ["10.0.0.0/8"])` *)
  val union : t * t -> t

  (* `intersection (s, t)` is the addresses in both `s` and `t`.

     Example: `intersection (fromPrefixes (List.mapPartial IpPrefix.fromString ["10.0.0.0/8"]), fromPrefixes (List.mapPartial IpPrefix.fromString ["10.1.0.0/16", "192.0.2.0/24"])) = fromPrefixes (List.mapPartial IpPrefix.fromString ["10.1.0.0/16"])` *)
  val intersection : t * t -> t

  (* `difference (s, t)` is the addresses in `s` and not in `t`.

     Example: `List.map IpPrefix.toString (toPrefixes (difference (fromPrefixes (List.mapPartial IpPrefix.fromString ["10.0.0.0/8"]), fromPrefixes (List.mapPartial IpPrefix.fromString ["10.0.0.0/9", "10.192.0.0/10"])))) = ["10.128.0.0/10"]` *)
  val difference : t * t -> t
end
