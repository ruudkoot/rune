(* libraries: test/unit random compiler *)
structure CompilerSyntaxTests =
struct
  structure S=CompilerApi.Syntax
  val check=Expect.that
  fun parse text=S.parse {file="edit.sml",text=text,mode="unicode",orPatterns=true,fixity=S.initial}
  fun lossless snapshot=String.concat (List.map #text (S.pieces snapshot))=S.text snapshot
  fun same (left,right)=S.text left=S.text right andalso S.events left=S.events right
    andalso S.pieces left=S.pieces right andalso S.diagnostics left=S.diagnostics right
  fun examples () =
    let val inputs=["", "\239\187\191(* nested (* \206\187 *) comment *)\r\nval x=1\n",
          "val x=\"a\\\n \\b\"\nval y = #\"x\"\n",
          "val x=\"bad\\q\"\nval later=42\n", "(* unterminated (*\nval hidden=1\n",
          "val =\nval later=42\n", "structure S=struct val = val good=1 end\nval later=2\n"]
        val snapshots=List.map parse inputs
        val ()=check ("every input byte is retained",List.all lossless snapshots)
        val ()=check ("valid comments/gaps parse",List.all (null o S.diagnostics) (List.take (snapshots,3)))
        val ()=check ("bad lexemes and syntax have diagnostics",List.all (not o null o S.diagnostics) (List.drop (snapshots,3)))
        val unterminated=List.nth (snapshots,4)
        val ()=check ("comment contents do not become declarations",null (S.events unterminated))
        val latin1=S.parse {file="latin1.sml",text="\239\187\191val x=1\n",mode="unicode=latin1",orPatterns=false,fixity=S.initial}
        val ()=check ("Latin-1 overlays cannot silently discard a Unicode BOM",lossless latin1 andalso not (null (S.diagnostics latin1)))
        fun latin1 text=S.parse {file="latin1.sml",text=text,mode="unicode=latin1",orPatterns=false,fixity=S.initial}
        val ()=check ("Latin-1 raw characters must be representable",List.all (not o null o S.diagnostics o latin1)
          ["val \206\187=1\n","val x=\"\206\187\"\n","(* \206\187 *)\n"])
        val ()=check ("Latin-1 decoded bytes and escaped wide characters remain valid",null (S.diagnostics
          (latin1 "val x=\"\195\169\"\nval y= #\"\\u03BB\"\n")))
        val primTy=parse "type 'a susp = 'a _prim \"susp\"\n"
        val ()=check ("1-arg _prim type syntax parses cleanly",null (S.diagnostics primTy) andalso lossless primTy)
    in check ("later declaration survives recovery",List.exists (fn event:S.event =>
      #kind event="PVar" andalso List.exists (fn value => value="later") (#values event)) (S.events (List.nth (snapshots,5)))) end
  fun reuse () =
    let val original=parse "val x=1\nval y=x+2\nval z=y+3\n"
        val updated=S.edit (original,{start=6,stop=7,text="100",fixity=S.initial})
        val ()=check ("incremental equals fresh with shifted suffix",same (updated,parse (S.text updated)))
        val ()=check ("unchanged declarations reused",#reusedDeclarations (S.work updated)>=1)
        val ()=check ("unchanged token suffix reused",#reusedTokens (S.work updated)>=5)
        val ()=check ("old snapshot retained",S.text original="val x=1\nval y=x+2\nval z=y+3\n")
        val joined=S.edit (original,{start=8,stop=13,text="",fixity=S.initial})
        val ()=check ("declaration-boundary edit matches fresh",same (joined,parse (S.text joined)))
        val nested=parse "structure S=struct val x=1 val y=x+2 val z=y+3 end\n"
        val nestedEdit=S.edit (nested,{start=25,stop=26,text="100",fixity=S.initial})
        val ()=check ("nested declaration edit equals fresh",same (nestedEdit,parse (S.text nestedEdit)))
    in check ("nested declarations reuse",#reusedDeclarations (S.work nestedEdit)>=1) end
  fun fixities () =
    let val left=parse "infix 5 ++\n"
        val right=parse "infixr 5 ++\n"
        fun following fixity=S.parse {file="following.sml",text="val x=1 ++ 2 ++ 3\n",mode="ascii",orPatterns=false,fixity=fixity}
        val first=following (S.fixities left)
        val changed=S.edit (first,{start=0,stop=0,text="",fixity=S.fixities right})
        val ()=check ("cross-file fixity invalidates syntax",S.events first<>S.events changed)
        val ()=check ("cross-file fixity matches fresh",S.events changed=S.events (following (S.fixities right)))
        val ()=check ("fixity affected declaration reparsed",#parsedDeclarations (S.work changed)=1)
        val scoped=parse "local infixr 5 ++ in val a=1 ++ 2 ++ 3 end\nval b=op ++\n"
    in check ("local fixity scope remains valid",null (S.diagnostics scoped)) end
  fun edits () =
    let val seed=ref 19
        fun pick n=(seed:=(!seed*109+89) mod 32749; !seed mod n)
        val alphabet=["val ","x","=","1","\n","(*","*)","\"","\\",";","struct ","end ","infixr 5 ++ "," "]
        fun loop (0,snapshot)=check ("final random edit lossless",lossless snapshot)
          | loop (n,snapshot)=
            let val text=S.text snapshot
                val start=pick (size text+1)
                val stop=start+pick (size text-start+1)
                val replacement=List.nth (alphabet,pick (length alphabet))
                val next=S.edit (snapshot,{start=start,stop=stop,text=replacement,fixity=S.initial})
                val expected=String.substring (text,0,start) ^ replacement ^ String.extract (text,stop,NONE)
                val ()=check ("independent text edit",S.text next=expected)
                val ()=check ("random incremental/fresh syntax",same (next,parse expected))
            in loop (n-1,next) end
    in loop (400,parse "val x=1\nval y=2\n") end
  (* A text typed a character at a time is read as it is afresh, whatever
     its last lexemes were before it was whole. *)
  fun typing () =
    let fun typed text =
          let fun go (i,snapshot) = if i=size text then true else
                let val next=S.edit (snapshot,{start=i,stop=i,text=String.substring (text,i,1),fixity=S.initial})
                in same (next,parse (S.text next)) andalso go (i+1,next) end
          in check ("typed: " ^ text,go (0,parse "")) end
        val ()=List.app typed ["val y = A.x","val y = A.B.C.x","val y = 1.5 val z = 1","val y = 1.0e~5","val y = 0w5",
          "val y = 0wxFF","val {a, ...} = r","val s = \"a\\n\"","val a = b (* x (* y *) *) val c = 1"]
        val both=parse "(* \001 *) (* fine *) (* \226\128\174 *) val x = 1"
        val kinds=List.map #kind (List.filter (fn piece => #kind piece<>"whitespace") (S.pieces both))
        val ()=check ("each faulty comment is reported",length (S.diagnostics both)=2)
    in check ("and no other text with it",List.take (kinds,4)=["error","comment","error","keyword"]) end
  (* What the grammar of the Definition has no phrase for, and beside it what
     it has. *)
  fun grammar () =
    let fun refused text=check ("refused: " ^ text,not (null (S.diagnostics (parse text))))
        fun taken text=check ("taken: " ^ text,null (S.diagnostics (parse text)))
        val ()=List.app refused
          ["val {1, 2} = (3, 4)","val {1 as x, ...} = (3, 4)","val r = {01 = 1}","val r = {0x1 = 1}","val x = #01 (1, 2)",
           "val r = {a = 1,}","type t = {a : int,}","val {a,} = {a = 1}","val {a, ..., } = {a = 1}",
           "datatype t = | A","datatype t = A | B and u = | C","signature S = sig datatype t = | A end",
           "infix ++ fun (x ++ y) a + b = 1","fun (f) x = x","val (a) as b = 1","val (a : int) as b = 1","infix ++ val ++ = 1",
           "structure ++ = struct end","signature ++ = sig end","functor ++ () = struct end","functor F (++ : sig end) = struct end",
           "signature S = sig structure ++ : sig end end"]
    in List.app taken
         ["val {1 = x, 2 = y} = (3, 4)","val r = {10 = 1, a' = 2, ++ = 3}","val x = #2 (1, 2)","val {a, b as c, d : int, e : int as f} = r",
          "val {...} = r","datatype t = A | B of int","infix ++ fun (x ++ y) a = 1","infix ++ fun x ++ y = 1","infix ++ fun op ++ (x, y) = 1",
          "val a as b = 1","val a : int as b = 1","infix ++ val op ++ = 1","nonfix = val x = = (1, 2)"] end
  (* E20's reproducer: a key this long is more than the VM's budget for one `=`,
     which aborts the process, so nothing past the abort reports a failure. *)
  fun largeDeclaration () =
    let fun function i="  fun f" ^ Int.toString i ^ " (x : int) : int =\n    let\n      val a = x * 3 + " ^ Int.toString i ^
          "\n      val b = List.foldl (fn (y, acc) => y + acc) a [a, x, " ^ Int.toString (i mod 100) ^
          "]\n    in\n      if b > 100 then b mod 7 else b + " ^ (if i=0 then "1" else "f" ^ Int.toString (i-1) ^ " a") ^ "\n    end\n"
        val count=4000
        val text="structure Big =\nstruct\n" ^ String.concat (List.tabulate (count,function)) ^ "end\n"
        val original=parse text
        val ()=check ("a large declaration parses",null (S.diagnostics original) andalso lossless original)
        val needle="val a = x * 3 + 2000\n"
        val (prefix,_)=Substring.position needle (Substring.full text)
        val start=Substring.size prefix+size needle-2
        val updated=S.edit (original,{start=start,stop=start+1,text="7",fixity=S.initial})
        val ()=check ("an edit inside it parses",null (S.diagnostics updated))
        val ()=check ("an edit inside it keeps the functions around it",#reusedDeclarations (S.work updated)>=count-1)
        val ()=check ("its text is the edited text",String.isSubstring "val a = x * 3 + 2007\n" (S.text updated))
        val shifted=S.edit (updated,{start=0,stop=0,text="(* above *)\n",fixity=S.initial})
    in check ("an edit above it moves it, whole",null (S.diagnostics shifted) andalso lossless shifted) end
end
structure CompilerSyntaxTestMain=Main (struct
  val name="compiler-syntax"
  val tests=Test.describe "compiler-syntax"
    [Test.it "lossless-and-recovery" CompilerSyntaxTests.examples,
     Test.it "reuse-and-boundaries" CompilerSyntaxTests.reuse,
     Test.it "fixities" CompilerSyntaxTests.fixities,
     Test.it "random-edits" CompilerSyntaxTests.edits,
     Test.it "typing" CompilerSyntaxTests.typing,
     Test.it "grammar" CompilerSyntaxTests.grammar,
     Test.it "large-declaration" CompilerSyntaxTests.largeDeclaration]
end)
val ()=CompilerSyntaxTestMain.main ()
