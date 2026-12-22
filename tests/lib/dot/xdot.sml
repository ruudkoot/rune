(* libraries: test/unit dot *)
(* Unit tests for DotXdot drawing operations parser and emitter. *)
structure DotXdotTests =
struct
  val check = Expect.that

  fun raisesXdot (f : unit -> 'a) : bool =
    (ignore (f ()); false)
    handle DotError.DotError {code = DotError.XdotError, ...} => true
         | DotError.DotError {code = DotError.LimitExceeded, ...} => true
         | _ => false

  fun testAllOpcodesAndRoundTrip () =
    let
      val stream =
        "c 9 -#fffffe00 C 52 -(27 18 8.11 27 18 32.45 2 0 7 -#ff0000 1 7 -#0000ff) "
        ^ "E 27 18 27 18 e 10 20 5 6 "
        ^ "P 3 0 0 10 0 5 10 p 3 1 1 2 1 2 2 "
        ^ "L 2 0 0 100 50 B 4 0 0 10 20 30 20 40 0 b 4 0 0 5 5 10 5 15 0 "
        ^ "F 14 11 -Times-Roman t 3 T 27 14.3 -1 45.5 11 -hello-world "
        ^ "S 6 -dashed I 10 20 32 32 8 -logo.png "
        ^ "H 19 -https://example.com H 0 0 10 10 4 -/doc"
      val ops = DotXdot.parse stream
      val emitted = DotXdot.toString ops
      val ops2 = DotXdot.parse emitted
    in
      check ("all 15 xdot opcodes parsed (16 ops total)", length ops = 16);
      check ("roundtrip preserves op count", length ops2 = length ops);
      check ("text with hyphen and negative align preserved",
             case List.nth (ops, 11) of
               DotXdot.Text {align = DotXdot.TextLeft, text = "hello-world", ...} => true
             | _ => false);
      check ("fontchar flags preserved",
             case List.nth (ops, 10) of
               DotXdot.FontChar 3 => true
             | _ => false);
      check ("both H hyperlink forms preserved",
             (case List.nth (ops, 14) of DotXdot.Hyperlink {rect = NONE, url = "https://example.com"} => true | _ => false)
             andalso
             (case List.nth (ops, 15) of DotXdot.Hyperlink {rect = SOME _, url = "/doc"} => true | _ => false))
    end

  fun testRejectsMalformed () =
    let
      val bad1 = "T 0 0 0 10 999 -short"
      val bad2 = "P -5 0 0"
      val bad3 = "Z 1 2 3"
      val bad4 = "C 3 +abc"
    in
      check ("rejects truncated sized bytes", raisesXdot (fn () => DotXdot.parse bad1));
      check ("rejects negative point count", raisesXdot (fn () => DotXdot.parse bad2));
      check ("rejects unknown opcode", raisesXdot (fn () => DotXdot.parse bad3));
      check ("rejects missing '-' delimiter", raisesXdot (fn () => DotXdot.parse bad4))
    end

  fun testMultilineAndDotPrintRoundTrip () =
    let
      val ops = [
        DotXdot.Font {size = 11.0, name = "Times-Roman"},
        DotXdot.PenColor "#000000",
        DotXdot.Text {x = 20.0, y = 40.0, align = DotXdot.TextCenter, width = 60.0, text = "Auth\nService"}
      ]
      val xdotStr = DotXdot.toString ops
      val ast : DotAst.graph = {
        strict = false,
        kind = DotAst.DigraphKind,
        id = SOME (DotAst.Ident "G"),
        stmts = [
          DotAst.NodeStmt {
            node = DotAst.simpleNode "auth",
            attrs = [[DotAst.attr ("_ldraw_", DotPrint.quotedText xdotStr)]]
          }
        ]
      }
      val dotText = DotPrint.toString ast
      val ast2 = DotParse.parse dotText
      val extracted =
        case hd (#stmts ast2) of
          DotAst.NodeStmt {attrs = [[{value, ...}]], ...} => DotAst.idValue value
        | _ => ""
      val ops2 = DotXdot.parse extracted
      (* Also verify escaped 0x0A / backslash payloads when read back from DOT strings *)
      val escDot = "digraph E { a [_ldraw_=\"T 0 0 0 50 12 -Auth\\nService T 0 0 0 20 3 -a\\\\b\"]; }"
      val astEsc = DotParse.parse escDot
      val extEsc =
        case hd (#stmts astEsc) of
          DotAst.NodeStmt {attrs = [[{value, ...}]], ...} => DotAst.idValue value
        | _ => ""
      val opsEsc = DotXdot.parse extEsc
    in
      check ("multiline Text splits like dot -Txdot and round-trips through DotPrint/DotParse/DotXdot",
             length ops2 = 4
             andalso (case List.nth (ops2, 2) of
                        DotXdot.Text {text = "Auth", ...} => true | _ => false)
             andalso (case List.nth (ops2, 3) of
                        DotXdot.Text {text = "Service", ...} => true | _ => false));
      check ("escaped newline and backslash inside DOT attribute round-trip through DotXdot.parse",
             length opsEsc = 2
             andalso (case List.nth (opsEsc, 0) of
                        DotXdot.Text {text = "Auth\nService", ...} => true | _ => false)
             andalso (case List.nth (opsEsc, 1) of
                        DotXdot.Text {text = "a\\b", ...} => true | _ => false))
    end

  val tests =
    Test.describe "dot/xdot"
      [Test.it "all-opcodes-and-roundtrip" testAllOpcodesAndRoundTrip,
       Test.it "multiline-and-dot-print-roundtrip" testMultilineAndDotPrintRoundTrip,
       Test.it "rejects-malformed" testRejectsMalformed]
end

structure DotXdotTestsMain =
  Main (struct val name = "dot/xdot" val tests = DotXdotTests.tests end)
val () = DotXdotTestsMain.main ()
