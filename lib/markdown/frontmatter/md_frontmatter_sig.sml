(* Typed YAML/TOML/JSON frontmatter bridges, lossless updaters, constructors,
   and JSON AST export over `lib/markdown`.

   Keeps `lib/json`, `lib/yaml`, and `lib/toml` decoupled from core
   `lib/markdown` while providing typed extraction (`yamlFrontmatter`,
   `tomlFrontmatter`, `jsonFrontmatter`), lossless CST updates
   (`updateYamlFrontmatter`, `updateTomlFrontmatter`, `updateJsonFrontmatter`),
   and structured JSON AST export (`toJson`).

   Area: Text and terminals *)
signature MD_FRONTMATTER =
sig
  (* ---- Typed frontmatter extraction ---- *)

  (* `yamlFrontmatter d` parses `d`'s YAML frontmatter into a `Yaml.value`, or
     returns `NONE` when `d` has no YAML frontmatter.

     Raises: `MdPos.MdError` (`Frontmatter`) if the YAML frontmatter is invalid.

     Example: `Option.isSome (MdFrontmatter.yamlFrontmatter (MdDoc.parse "---\ntitle: Hi\n---\n"))` *)
  val yamlFrontmatter : MdDoc.doc -> Yaml.value option

  (* `tomlFrontmatter d` parses `d`'s TOML frontmatter into a `Toml.value`, or
     returns `NONE` when `d` has no TOML frontmatter.

     Raises: `MdPos.MdError` (`Frontmatter`) if the TOML frontmatter is invalid.

     Example: `Option.isSome (MdFrontmatter.tomlFrontmatter (MdDoc.parse "+++\ntitle = \"Hi\"\n+++\n"))` *)
  val tomlFrontmatter : MdDoc.doc -> Toml.value option

  (* `jsonFrontmatter d` parses `d`'s JSON frontmatter into a `Json.value`, or
     returns `NONE` when `d` has no JSON frontmatter.

     Raises: `MdPos.MdError` (`Frontmatter`) if the JSON frontmatter is invalid.

     Example: `Option.isSome (MdFrontmatter.jsonFrontmatter (MdDoc.parse "{\n  \"title\": \"Hi\"\n}\n"))` *)
  val jsonFrontmatter : MdDoc.doc -> Json.value option

  (* ---- Lossless CST frontmatter edits ---- *)

  (* `updateYamlFrontmatter (d, f)` applies lossless `YamlDoc` edit `f` to `d`'s
     `---` YAML frontmatter, preserving frontmatter comments and 100% of body bytes.

     Raises: `MdPos.MdError` (`Frontmatter`) if `d` lacks YAML frontmatter,
     cannot be parsed as YAML, or if the result contains a `---`/`...` delimiter line. *)
  val updateYamlFrontmatter : MdDoc.doc * (YamlDoc.doc -> YamlDoc.doc) -> MdDoc.doc

  (* `updateTomlFrontmatter (d, f)` applies lossless `TomlDoc` edit `f` to `d`'s
     `+++` TOML frontmatter, preserving frontmatter comments and 100% of body bytes.

     Raises: `MdPos.MdError` (`Frontmatter`) if `d` lacks TOML frontmatter,
     cannot be parsed as TOML, or if the result contains a `+++` delimiter line. *)
  val updateTomlFrontmatter : MdDoc.doc * (TomlDoc.doc -> TomlDoc.doc) -> MdDoc.doc

  (* `updateJsonFrontmatter (d, f)` applies lossless `JsonDoc` edit `f` to `d`'s
     `{ ... }` JSON frontmatter, preserving formatting and 100% of body bytes.

     Raises: `MdPos.MdError` (`Frontmatter`) if `d` lacks JSON frontmatter,
     cannot be parsed as JSON, or if the edited root is not a JSON object. *)
  val updateJsonFrontmatter : MdDoc.doc * (JsonDoc.doc -> JsonDoc.doc) -> MdDoc.doc

  (* ---- Frontmatter constructors & JSON AST export ---- *)

  (* `makeYamlFrontmatter v` constructs a YAML frontmatter block from `Yaml.value`.

     Raises: `MdPos.MdError` (`Frontmatter`) if `v` cannot be safely encoded
     without an embedded `---` or `...` delimiter line. *)
  val makeYamlFrontmatter : Yaml.value -> MdAst.frontmatter

  (* `makeTomlFrontmatter v` constructs a TOML frontmatter block from `Toml.value`.

     Raises: `MdPos.MdError` (`Frontmatter`) if `v` is not a `Toml.Table`, fails
     TOML encoding, or would emit an embedded `+++` delimiter line. *)
  val makeTomlFrontmatter : Toml.value -> MdAst.frontmatter

  (* `makeJsonFrontmatter v` constructs a JSON frontmatter block from `Json.value`.

     Raises: `MdPos.MdError` (`Frontmatter`) if `v` is not a `Json.Object` or
     fails RFC 8259 encoding. *)
  val makeJsonFrontmatter : Json.value -> MdAst.frontmatter

  (* `toJson doc` exports `doc` as a structured `Json.value` AST.

     Example: `Json.member ("type", MdFrontmatter.toJson (Md.parse "# Hi\n")) = SOME (Json.String "document")` *)
  val toJson : MdAst.document -> Json.value
end
