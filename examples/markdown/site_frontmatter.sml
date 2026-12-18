(* Example: Parse Markdown posts with YAML (---) and TOML (+++) frontmatter,
   surgically update metadata via YamlDoc & TomlDoc without disturbing body
   bytes, refresh <!-- TOC -->, and render GFM HTML + CommonMark XML
   (docs/plans/lib/markdown.md, M12). *)
structure MdSiteFrontmatterExample =
struct
  val yamlPost =
    "---\n"
    ^ "# Post frontmatter\n"
    ^ "title: Building Rune Libraries\n"
    ^ "draft: true  # flip on publish\n"
    ^ "tags: [sml, markdown]\n"
    ^ "---\n\n"
    ^ "# Building Rune Libraries\n\n"
    ^ "<!-- TOC -->\n"
    ^ "<!-- /TOC -->\n\n"
    ^ "## Architecture\n\n"
    ^ "Clean acyclic modules with *lossless* CSTs.\n\n"
    ^ "## Verification\n\n"
    ^ "Tested against CommonMark 0.31.2 and GFM 0.29.\n"

  val tomlPost =
    "+++\n"
    ^ "title = \"Zola Release\"\n"
    ^ "draft = true\n"
    ^ "+++\n\n"
    ^ "# Release 1.0\n\n"
    ^ "Everything ships with ~~old bugs~~ new features!\n"

  fun main () =
    let
      val dY0 = MdDoc.parse yamlPost
      val dY1 = MdFrontmatter.updateYamlFrontmatter (dY0, fn yd =>
        YamlDoc.set (yd, YamlPath.parseDot ".draft", Yaml.Bool false))
      val dY2 = MdDoc.updateToc (dY1, 2)

      val dT0 = MdDoc.parse tomlPost
      val dT1 = MdFrontmatter.updateTomlFrontmatter (dT0, fn td =>
        TomlDoc.set (td, TomlPath.parse "draft", Toml.Bool false))
      val html = Md.toHtml (MdDoc.toAst dT1)
      val xml = Md.toCommonMarkXml (MdDoc.toAst dT1)
    in
      print "=== Updated YAML-Frontmatter Post ===\n";
      print (MdDoc.toString dY2);
      print "\n=== Updated TOML-Frontmatter HTML ===\n";
      print html;
      print ("\n=== CommonMark XML bytes: " ^ Int.toString (String.size xml) ^ " ===\n")
    end
end

val () = MdSiteFrontmatterExample.main ()
