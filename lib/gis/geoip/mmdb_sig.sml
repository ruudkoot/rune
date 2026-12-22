(* Pure Standard ML '97 MaxMind DB (MMDB) v2.0 reader and pointer-deduplicating
   writer over `lib/net/addr` (`IpAddr`, `IpPrefix`, `IpTrie`).

   Supports 24-, 28-, and 32-bit search tree record sizes, IPv4 and IPv6 trees
   (with `::/96` and `::ffff:0:0/96` IPv4-in-IPv6 lookup semantics), all 15 MMDB
   data types, cycle-safe pointer resolution, and bounded pre-allocation checks.

   Area: Geospatial and GIS

   See also: `GEO_IP`, `IP_ADDR`, `IP_TRIE` *)
signature MMDB =
sig
  (* An immutable MaxMind DB v2.0 database handle. *)
  type t

  (* Decoded MMDB data value covering all 15 MMDB v2.0 types (`Pointer` values
     are resolved transparently during decoding and deduplicated on encoding). *)
  datatype value =
      Utf8String of string
    | Double of real
    | Bytes of Word8Vector.vector
    | Uint16 of int
    | Uint32 of Word32.word
    | Map of (string * value) list
    | Int32 of Int32.int
    | Uint64 of Word64.word
    | Uint128 of IntInf.int
    | Array of value list
    | DataCacheContainer
    | EndMarker
    | Boolean of bool
    | Float of real

  (* Metadata header parsed from the MMDB `\xab\xcd\xefMaxMind.com` footer. *)
  type metadata = {
    nodeCount : int,
    recordSize : int,
    ipVersion : int,
    databaseType : string,
    languages : string list,
    binaryFormatMajorVersion : int,
    binaryFormatMinorVersion : int,
    buildEpoch : Word64.word,
    description : (string * string) list
  }

  (* Input specification for building a new MMDB database. *)
  type metadata_spec = {
    ipVersion : int,
    recordSize : int option,
    databaseType : string,
    languages : string list,
    description : (string * string) list,
    buildEpoch : Word64.word option
  }

  (* Maximum pointer indirection depth enforced to prevent cyclic pointer loops (`32`).

     Example: `Mmdb.maxPointerDepth = 32` *)
  val maxPointerDepth : int

  (* `fromBytes bytes` parses an MMDB v2.0 database using `GisLimits.defaults`.

     Raises: `GisError.GisError` on malformed headers, missing metadata, or limit violations.

     Example: `not (isSome (Mmdb.lookup (Mmdb.fromBytes (Mmdb.toBytes (Mmdb.build ({ipVersion = 4, recordSize = SOME 24, databaseType = "Test", languages = ["en"], description = [], buildEpoch = NONE}, []))), IpAddr.loopbackV4)))` *)
  val fromBytes : Word8Vector.vector -> t

  (* `fromBytesWith limits bytes` parses an MMDB v2.0 database enforcing explicit `limits`.

     Raises: `GisError.GisError` with `FormatError` or `LimitExceeded` on invalid input. *)
  val fromBytesWith : GisLimits.limits -> Word8Vector.vector -> t

  (* `fromFile path` reads and parses an MMDB v2.0 file bounded by `GisLimits.defaults`.

     Raises: `GisError.GisError` on format or size limit errors; `IO.Io` on file open failure. *)
  val fromFile : string -> t

  (* `fromFileWith limits path` reads and parses an MMDB file bounded by `limits`.

     Raises: `GisError.GisError` on format or size limit errors; `IO.Io` on file open failure. *)
  val fromFileWith : GisLimits.limits -> string -> t

  (* `toBytes db` serializes `db` into canonical MMDB v2.0 bytes.

     Example: `#ipVersion (Mmdb.metadata (Mmdb.fromBytes (Mmdb.toBytes (Mmdb.build ({ipVersion = 6, recordSize = NONE, databaseType = "T", languages = [], description = [], buildEpoch = NONE}, []))))) = 6` *)
  val toBytes : t -> Word8Vector.vector

  (* `writeFile (path, db)` atomically writes `db` in MMDB v2.0 format to `path`. *)
  val writeFile : string * t -> unit

  (* `metadata db` returns the parsed MMDB metadata header of `db`.

     Example: `#databaseType (Mmdb.metadata (Mmdb.build ({ipVersion = 4, recordSize = SOME 24, databaseType = "GeoLite2-City", languages = ["en"], description = [], buildEpoch = NONE}, []))) = "GeoLite2-City"` *)
  val metadata : t -> metadata

  (* `lookup (db, addr)` finds the data value associated with `addr`, or `NONE` if unmapped.

     Supports IPv4-in-IPv6 (`::/96` and `::ffff:0:0/96`) lookup semantics.

     Raises: `GisError.GisError` if the matched data record is corrupt or exceeds pointer depth.

     Example: `let val pfx = valOf (IpPrefix.fromString "192.0.2.0/24") val db = Mmdb.build ({ipVersion = 6, recordSize = NONE, databaseType = "T", languages = [], description = [], buildEpoch = NONE}, [(pfx, Mmdb.Utf8String "test")]) in case Mmdb.lookup (db, IpAddr.v4 (0w192, 0w0, 0w2, 0w42)) of SOME (Mmdb.Utf8String "test") => true | _ => false end` *)
  val lookup : t * IpAddr.t -> value option

  (* `lookupPrefix (db, addr)` returns the matching network prefix and value for `addr`, or `NONE`.

     Raises: `GisError.GisError` if the matched data record is corrupt or exceeds pointer depth.

     Example: `let val pfx = valOf (IpPrefix.fromString "10.0.0.0/8") val db = Mmdb.build ({ipVersion = 4, recordSize = SOME 24, databaseType = "T", languages = [], description = [], buildEpoch = NONE}, [(pfx, Mmdb.Boolean true)]) in Option.map #1 (Mmdb.lookupPrefix (db, IpAddr.v4 (0w10, 0w1, 0w2, 0w3))) = SOME pfx end` *)
  val lookupPrefix : t * IpAddr.t -> (IpPrefix.t * value) option

  (* `foldNetworks f init db` folds `f (prefix, value, acc)` over all mapped networks in ascending trie order.

     Raises: `GisError.GisError` on malformed search trees or corrupt data records. *)
  val foldNetworks : (IpPrefix.t * value * 'a -> 'a) -> 'a -> t -> 'a

  (* `toIpTrie db` converts all mapped networks in `db` into an immutable `value IpTrie.t`.

     Raises: `GisError.GisError` on malformed search trees or corrupt data records. *)
  val toIpTrie : t -> value IpTrie.t

  (* `fromIpTrie (spec, trie)` builds an MMDB database from `trie` with pointer deduplication.

     Raises: `GisError.GisError` if `spec` is invalid or contains an IPv6 prefix when `ipVersion = 4`. *)
  val fromIpTrie : metadata_spec * value IpTrie.t -> t

  (* `build (spec, entries)` builds an MMDB database from `(prefix, value)` pairs with pointer deduplication.

     Shorter prefixes are overridden by longer prefixes on overlapping sub-ranges.

     Raises: `GisError.GisError` if `spec` is invalid, `recordSize` overflows, or prefixes mismatch `ipVersion`.

     Example: `let val pfx = valOf (IpPrefix.fromString "2001:db8::/32") val db = Mmdb.build ({ipVersion = 6, recordSize = SOME 28, databaseType = "T", languages = ["en"], description = [], buildEpoch = NONE}, [(pfx, Mmdb.Uint16 42)]) in case Mmdb.lookup (db, valOf (IpAddr.fromString "2001:db8::1")) of SOME (Mmdb.Uint16 42) => true | _ => false end` *)
  val build : metadata_spec * (IpPrefix.t * value) list -> t

  (* `equalValue (a, b)` tests deep structural equality of two MMDB values (`Real.==` for floats/doubles).

     Example: `Mmdb.equalValue (Mmdb.Double 1.5, Mmdb.Double 1.5)` *)
  val equalValue : value * value -> bool

  (* `mapFind (key, v)` looks up `key` inside `Map` value `v`, returning `NONE` if absent or not a `Map`.

     Example: `case Mmdb.mapFind ("k", Mmdb.Map [("k", Mmdb.Boolean true)]) of SOME (Mmdb.Boolean true) => true | _ => false` *)
  val mapFind : string * value -> value option
end
