(* Prefixes of addresses, the blocks of Classless Inter-Domain Routing
   (RFC 4632): an address and a length, the bits of the address past the
   length zero. `192.0.2.0/24` is the 256 addresses that begin with the 24
   bits of `192.0.2.0`.

   A prefix has the version of its address: its length is at most 32 for
   IPv4 and at most 128 for IPv6, and the prefixes of the two versions are
   never in one another.

   Area: Networking and protocols

   See also: `IP_ADDR`, `IP_SET`, `IP_TRIE` *)
signature IP_PREFIX =
sig
  (* A prefix. Two are equal when they have the same address and length.

     Example: `fromString "192.0.2.0/24" = make (IpAddr.v4 (0w192, 0w0, 0w2, 0w77), 24)` *)
  eqtype t

  (* ---- Making and taking apart ---- *)

  (* `make (a, n)` is the prefix of length `n` that holds `a`: `a` with its
     bits past the first `n` cleared. It is `NONE` when `n` is negative or
     longer than the address.

     Example: `Option.map toString (make (IpAddr.v4 (0w192, 0w0, 0w2, 0w77), 24)) = SOME "192.0.2.0/24"`

     Example: `make (IpAddr.loopbackV4, 33) = NONE` *)
  val make : IpAddr.t * int -> t option

  (* `network p` is the address of `p`, its first.

     Example: `network (valOf (fromString "10.0.0.0/8")) = IpAddr.v4 (0w10, 0w0, 0w0, 0w0)` *)
  val network : t -> IpAddr.t

  (* `length p` is the number of bits of `p`.

     Example: `length (valOf (fromString "2001:db8::/32")) = 32` *)
  val length : t -> int

  (* `version p` is the version of the address of `p`.

     Example: `version (valOf (fromString "::/0")) = IpAddr.V6` *)
  val version : t -> IpAddr.version

  (* ---- Text ---- *)

  (* `fromString s` is the prefix that the whole of `s` writes, and `NONE`
     when it writes none.

     The text is an address as `IpAddr.fromString` reads it, a `/`, and the
     length in decimal without a leading zero. It is `NONE` when a bit of
     the address past the length is set, since such text more often means
     an address and its network than a network.

     Example: `isSome (fromString "192.0.2.0/24") andalso fromString "192.0.2.1/24" = NONE`

     Example: `fromString "192.0.2.0" = NONE andalso fromString "192.0.2.0/024" = NONE` *)
  val fromString : string -> t option

  (* `fromStringLoose s` is `fromString s`, but clears the bits of the
     address past the length, as `make` does.

     Example: `Option.map toString (fromStringLoose "192.0.2.1/24") = SOME "192.0.2.0/24"` *)
  val fromStringLoose : string -> t option

  (* `toString p` is the address of `p` as `IpAddr.toString` writes it, a
     `/`, and the length.

     Example: `toString (valOf (fromString "2001:DB8::/32")) = "2001:db8::/32"` *)
  val toString : t -> string

  (* ---- Addresses and prefixes inside one another ---- *)

  (* `contains (p, a)` is whether the address `a` is in `p`.

     Example: `contains (valOf (fromString "10.0.0.0/8"), IpAddr.v4 (0w10, 0w1, 0w2, 0w3))`

     Example: `not (contains (valOf (fromString "::/0"), IpAddr.loopbackV4))` *)
  val contains : t * IpAddr.t -> bool

  (* `subsumes (p, q)` is whether every address of `q` is in `p`.

     Example: `subsumes (valOf (fromString "10.0.0.0/8"), valOf (fromString "10.1.0.0/16"))` *)
  val subsumes : t * t -> bool

  (* `overlaps (p, q)` is whether `p` and `q` have an address in common,
     which is when one of them subsumes the other.

     Example: `not (overlaps (valOf (fromString "10.0.0.0/9"), valOf (fromString "10.128.0.0/9")))` *)
  val overlaps : t * t -> bool

  (* `first p` is the first address of `p`, its network.

     Example: `first (valOf (fromString "192.0.2.0/24")) = IpAddr.v4 (0w192, 0w0, 0w2, 0w0)` *)
  val first : t -> IpAddr.t

  (* `last p` is the last address of `p`: its network with every bit past
     the length set.

     Example: `last (valOf (fromString "192.0.2.0/24")) = IpAddr.v4 (0w192, 0w0, 0w2, 0w255)` *)
  val last : t -> IpAddr.t

  (* `netmask p` is the address whose first bits, as many as the length of
     `p`, are set and whose others are not.

     Example: `netmask (valOf (fromString "192.0.0.0/20")) = IpAddr.v4 (0w255, 0w255, 0w240, 0w0)` *)
  val netmask : t -> IpAddr.t

  (* `size p` is the number of addresses of `p`, 2 to the power of the bits
     past its length.

     Example: `size (valOf (fromString "2001:db8::/32")) = IntInf.pow (2, 96)` *)
  val size : t -> IntInf.int

  (* ---- Longer and shorter ---- *)

  (* `split p` is the two halves of `p`, one bit longer, the lower first,
     and `NONE` when `p` is a single address.

     Example: `Option.map (fn (a, b) => (toString a, toString b)) (split (valOf (fromString "10.0.0.0/8"))) = SOME ("10.0.0.0/9", "10.128.0.0/9")` *)
  val split : t -> (t * t) option

  (* `supernet p` is the prefix one bit shorter that holds `p`, and `NONE`
     when `p` has length 0.

     Example: `Option.map toString (supernet (valOf (fromString "10.128.0.0/9"))) = SOME "10.0.0.0/8"` *)
  val supernet : t -> t option

  (* ---- Lists of prefixes ---- *)

  (* `fromRange (lo, hi)` is the fewest prefixes whose addresses are those
     from `lo` to `hi`, both included, in order (RFC 4632, section 3.1).

     It is `[]` when `lo` and `hi` are of different versions, or `lo` comes
     after `hi`: a range of addresses is never empty.

     Example: `List.map toString (fromRange (IpAddr.v4 (0w192, 0w0, 0w2, 0w1), IpAddr.v4 (0w192, 0w0, 0w2, 0w6))) = ["192.0.2.1/32", "192.0.2.2/31", "192.0.2.4/31", "192.0.2.6/32"]` *)
  val fromRange : IpAddr.t * IpAddr.t -> t list

  (* `aggregate ps` is the fewest prefixes whose addresses are those of the
     prefixes `ps`, in the order of `compare` (RFC 4632, section 3.2).

     Prefixes inside others are dropped, and halves of a prefix one bit
     shorter are joined, until there are none left.

     Example: `List.map toString (aggregate (List.mapPartial fromString ["10.0.1.0/24", "10.0.0.0/24", "10.0.0.128/25"])) = ["10.0.0.0/23"]` *)
  val aggregate : t list -> t list

  (* `compare (p, q)` orders prefixes by their networks, as `IpAddr.compare`
     does, then the shorter first.

     A prefix then comes before every prefix inside it, and a list in this
     order is the order of a walk of a tree of prefixes that visits a prefix
     before what is inside it.

     Example: `compare (valOf (fromString "10.0.0.0/8"), valOf (fromString "10.0.0.0/16")) = LESS` *)
  val compare : t * t -> order
end
