(* Validating YAML creation combinators (docs/plans/lib/yaml.md, M5). *)

(* Implements: YAML_BUILD *)
structure YamlBuild :> YAML_BUILD =
struct
  fun buildError (cat, code, msg) =
    raise YamlPos.YamlError {
      category = cat,
      code = code,
      message = msg,
      span = YamlPos.emptySpan,
      context = NONE
    }

  fun checkUtf8 s =
    if Utf8.isValid s then ()
    else buildError (YamlPos.Serialization, "B101", "string is not valid UTF-8")

  fun checkAnchor name =
    if YamlInternal.isValidAnchorName name then ()
    else buildError (YamlPos.Anchor, "B102", "invalid YAML anchor name: '" ^ name ^ "'")

  fun checkTag tag =
    let
      fun badChar c =
        let val b = Char.ord c in
          b <= 0x20 orelse b = 0x7F orelse c = #"<" orelse c = #">"
        end
    in
      if String.size tag > 0 andalso Utf8.isValid tag
         andalso not (CharVector.exists badChar tag) then ()
      else buildError (YamlPos.Tag, "B103", "invalid YAML tag: '" ^ tag ^ "'")
    end

  val null = Yaml.Null
  fun bool b = Yaml.Bool b
  fun int n = Yaml.Int (IntInf.fromInt n)
  fun intInf n = Yaml.Int n
  fun real x = Yaml.Float x
  fun str s = (checkUtf8 s; Yaml.String s)
  fun bytes b = Yaml.Bytes b
  fun date d = Yaml.Timestamp (Yaml.Date d)
  fun plainDateTime p = Yaml.Timestamp (Yaml.PlainDateTime p)
  fun zonedDateTime z = Yaml.Timestamp (Yaml.ZonedDateTime z)
  fun seq xs = Yaml.Seq xs
  fun field (k, v) = (checkUtf8 k; [(Yaml.String k, v)])
  fun optField (_, NONE) = []
    | optField (k, SOME v) = field (k, v)
  fun map entryLists = Yaml.Map (List.concat entryLists)
  fun mapRaw entries = Yaml.Map entries

  fun mkScalar (style, chomp, s) =
    (checkUtf8 s;
     YamlNode.Scalar {
       anchor = NONE, tag = NONE, value = s, style = style, chomp = chomp,
       plainImplicit = (style = YamlSchema.Plain),
       quotedImplicit = (style <> YamlSchema.Plain),
       span = YamlPos.emptySpan
     })

  fun nPlain s = mkScalar (YamlSchema.Plain, YamlSchema.Clip, s)
  fun nSingle s = mkScalar (YamlSchema.SingleQuoted, YamlSchema.Clip, s)
  fun nDouble s = mkScalar (YamlSchema.DoubleQuoted, YamlSchema.Clip, s)
  fun nLiteral ch s = mkScalar (YamlSchema.Literal, ch, s)
  fun nFolded ch s = mkScalar (YamlSchema.Folded, ch, s)

  fun nSeq items = YamlNode.Seq {anchor = NONE, tag = NONE, style = YamlSchema.Block, items = items, span = YamlPos.emptySpan}
  fun nFlowSeq items = YamlNode.Seq {anchor = NONE, tag = NONE, style = YamlSchema.Flow, items = items, span = YamlPos.emptySpan}

  fun nMap entries =
    YamlNode.Map {
      anchor = NONE, tag = NONE, style = YamlSchema.Block,
      entries = List.map (fn (k, v) => {key = k, value = v}) entries,
      span = YamlPos.emptySpan
    }

  fun nFlowMap entries =
    YamlNode.Map {
      anchor = NONE, tag = NONE, style = YamlSchema.Flow,
      entries = List.map (fn (k, v) => {key = k, value = v}) entries,
      span = YamlPos.emptySpan
    }

  fun nTagged (tg, n) =
    (checkTag tg;
     case n of
       YamlNode.Scalar {anchor, value, style, chomp, span, ...} =>
         YamlNode.Scalar {
           anchor = anchor, tag = SOME tg, value = value, style = style,
           chomp = chomp, plainImplicit = false, quotedImplicit = (tg = "!"),
           span = span
         }
     | YamlNode.Seq {anchor, style, items, span, ...} =>
         YamlNode.Seq {anchor = anchor, tag = SOME tg, style = style, items = items, span = span}
     | YamlNode.Map {anchor, style, entries, span, ...} =>
         YamlNode.Map {anchor = anchor, tag = SOME tg, style = style, entries = entries, span = span}
     | YamlNode.Alias _ =>
         buildError (YamlPos.Tag, "B104", "cannot attach a tag directly to an alias node"))

  fun nAnchored (name, n) =
    (checkAnchor name;
     case n of
       YamlNode.Scalar {tag, value, style, chomp, plainImplicit, quotedImplicit, span, ...} =>
         YamlNode.Scalar {
           anchor = SOME name, tag = tag, value = value, style = style,
           chomp = chomp, plainImplicit = plainImplicit,
           quotedImplicit = quotedImplicit, span = span
         }
     | YamlNode.Seq {tag, style, items, span, ...} =>
         YamlNode.Seq {anchor = SOME name, tag = tag, style = style, items = items, span = span}
     | YamlNode.Map {tag, style, entries, span, ...} =>
         YamlNode.Map {anchor = SOME name, tag = tag, style = style, entries = entries, span = span}
     | YamlNode.Alias _ =>
         buildError (YamlPos.Anchor, "B105", "cannot attach an anchor directly to an alias node"))

  fun nAlias name = (checkAnchor name; YamlNode.Alias {name = name, span = YamlPos.emptySpan})

  fun nDoc root : YamlNode.document = {
    version = NONE, tags = [], explicitStart = false, explicitEnd = false,
    root = root, span = YamlPos.emptySpan
  }

  fun nStream docs : YamlNode.stream = {encoding = Encoding.Utf8, documents = docs}
end
