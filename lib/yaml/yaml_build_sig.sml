(* Validating SML '97 combinators for constructing YAML values, styled nodes,
   anchored graphs, and multi-document streams.

   Every combinator validates UTF-8 scalar text, anchor names, and tag syntax
   so emitted YAML is guaranteed well-formed.

   Area: Data formats *)
signature YAML_BUILD =
sig
  (* ---- Yaml.value combinators ---- *)

  (* The YAML null value. *)
  val null : Yaml.value

  (* `bool b` constructs `Yaml.Bool b`. *)
  val bool : bool -> Yaml.value

  (* `int n` constructs `Yaml.Int (IntInf.fromInt n)`. *)
  val int : int -> Yaml.value

  (* `intInf n` constructs `Yaml.Int n`. *)
  val intInf : IntInf.int -> Yaml.value

  (* `real x` constructs `Yaml.Float x`. *)
  val real : real -> Yaml.value

  (* `str s` constructs a validated UTF-8 `Yaml.String s`.

     Raises: `YamlPos.YamlError` (`Serialization`) if `s` is ill-formed UTF-8. *)
  val str : string -> Yaml.value

  (* `bytes b` constructs `Yaml.Bytes b`. *)
  val bytes : Word8Vector.vector -> Yaml.value

  (* `date d` constructs `Yaml.Timestamp (Yaml.Date d)`. *)
  val date : CivilDate.t -> Yaml.value

  (* `plainDateTime p` constructs `Yaml.Timestamp (Yaml.PlainDateTime p)`. *)
  val plainDateTime : DateTime.plain -> Yaml.value

  (* `zonedDateTime z` constructs `Yaml.Timestamp (Yaml.ZonedDateTime z)`. *)
  val zonedDateTime : {instant : DateTime.instant, offsetSec : int} -> Yaml.value

  (* `seq vs` constructs `Yaml.Seq vs`. *)
  val seq : Yaml.value list -> Yaml.value

  (* `field (k, v)` creates a `(Yaml.String k, v)` mapping entry. *)
  val field : string * Yaml.value -> (Yaml.value * Yaml.value) list

  (* `optField (k, vo)` creates a single mapping entry when `vo = SOME v`, or `[]`. *)
  val optField : string * Yaml.value option -> (Yaml.value * Yaml.value) list

  (* `map entries` builds a `Yaml.Map` by concatenating field lists.

     Example: `case Yaml.getField ("port", YamlBuild.map [YamlBuild.field ("port", YamlBuild.int 8080)]) of SOME v => Yaml.equal (v, Yaml.Int (IntInf.fromInt 8080)) | NONE => false` *)
  val map : (Yaml.value * Yaml.value) list list -> Yaml.value

  (* `mapRaw entries` builds a `Yaml.Map` with arbitrary YAML key values. *)
  val mapRaw : (Yaml.value * Yaml.value) list -> Yaml.value

  (* ---- Styled YamlNode combinators (styles, tags, anchors, aliases) ---- *)

  (* `nPlain s` constructs a plain-style `YamlNode.Scalar`. *)
  val nPlain : string -> YamlNode.node

  (* `nSingle s` constructs a single-quoted `YamlNode.Scalar`. *)
  val nSingle : string -> YamlNode.node

  (* `nDouble s` constructs a double-quoted `YamlNode.Scalar`. *)
  val nDouble : string -> YamlNode.node

  (* `nLiteral chomp s` constructs a literal block (`|`) scalar with chomping `chomp`. *)
  val nLiteral : YamlSchema.chomp -> string -> YamlNode.node

  (* `nFolded chomp s` constructs a folded block (`>`) scalar with chomping `chomp`. *)
  val nFolded : YamlSchema.chomp -> string -> YamlNode.node

  (* `nSeq items` constructs a block-style `YamlNode.Seq`. *)
  val nSeq : YamlNode.node list -> YamlNode.node

  (* `nFlowSeq items` constructs a flow-style (`[...]`) `YamlNode.Seq`. *)
  val nFlowSeq : YamlNode.node list -> YamlNode.node

  (* `nMap entries` constructs a block-style `YamlNode.Map`. *)
  val nMap : (YamlNode.node * YamlNode.node) list -> YamlNode.node

  (* `nFlowMap entries` constructs a flow-style (`{...}`) `YamlNode.Map`. *)
  val nFlowMap : (YamlNode.node * YamlNode.node) list -> YamlNode.node

  (* `nTagged (tag, n)` attaches validated tag URI `tag` to node `n`. *)
  val nTagged : string * YamlNode.node -> YamlNode.node

  (* `nAnchored (name, n)` attaches validated anchor `&name` to node `n`. *)
  val nAnchored : string * YamlNode.node -> YamlNode.node

  (* `nAlias name` constructs a validated `*name` alias node. *)
  val nAlias : string -> YamlNode.node

  (* `nDoc root` wraps `root` in a `YamlNode.document`. *)
  val nDoc : YamlNode.node -> YamlNode.document

  (* `nStream docs` wraps `docs` in a UTF-8 `YamlNode.stream`. *)
  val nStream : YamlNode.document list -> YamlNode.stream
end
