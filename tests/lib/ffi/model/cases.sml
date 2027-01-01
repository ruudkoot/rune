(* libraries: test/unit json language/c *)
(* What the generator makes of small headers, and what it refuses: each case
   is a header, the policy that selects from it, and the text of the artifacts
   or the message that is to be. Run from the top of the tree. *)
structure ForeignCasesTests =
struct
  fun read path = let val file = TextIO.openIn path in TextIO.inputAll file before TextIO.closeIn file end
  fun target name =
    let val path = "ffi/targets/" ^ name ^ ".json" in ForeignTarget.decode {file = path, text = read path} end
  (* JSON with ' for its quotes *)
  fun json text = String.map (fn #"'" => #"\"" | c => c) text
  fun list values = "[" ^ String.concatWith "," values ^ "]"
  fun names values = list (List.map (fn value => "'" ^ value ^ "'") values)

  (* a selected function; more is what its policy says beyond that *)
  fun function (foreign, name, parameters, result, more) =
    "{'foreign':'" ^ foreign ^ "','name':'" ^ name ^ "','parameters':" ^ list parameters ^ ",'result':{" ^ result
    ^ "},'errors':{'predicate':'none','capture':'none'},'variadic':'reject','unsafeRaw':false" ^ more ^ "}"
  (* a parameter that is a value, and one that is a pointer lent to the call *)
  fun value name ty = "{'name':'" ^ name ^ "','type':'" ^ ty ^ "'}"
  fun lent name direction more =
    "{'name':'" ^ name ^ "','direction':'" ^ direction ^ "','ownership':{'borrowed':'call'},'nullable':false," ^ more ^ "}"
  val nothing = "'type':'unit'"

  type subject = {target : string, header : string, functions : string list, callbacks : string list,
               resources : string list, layouts : string list, fields : ForeignGenerate.field list}
  fun linux (header, functions) : subject =
    {target = "linux-x86_64", header = header, functions = functions, callbacks = [], resources = [], layouts = [], fields = []}
  fun generate ({target = name, header, functions, callbacks, resources, layouts, fields} : subject) =
    let
      val profile = target name
      val policy = ForeignPolicy.decode {file = "case.ffi", text = json
        ("{'version':1,'family':'c','structure':'Case','headers':['case.h'],'libraries':['subject'],'resources':" ^ names resources
         ^ ",'functions':" ^ list functions ^ ",'callbacks':" ^ list callbacks ^ "}")}
      val input = CPreprocess.run {source = {file = "case.h", text = header}, predefined = #predefined profile,
        resolve = fn _ => NONE, width = 64, maxDepth = 16, maxExpansions = 100000}
      val declarations = #declarations (CParse.translationUnit {tokens = #tokens input, predefinedTypes = []})
    in
      ForeignGenerate.emit {policy = policy, profile = profile, declarations = declarations, macros = #macros input,
        layouts = layouts, fields = fields, constants = [], sourceName = fn name => name}
    end

  (* the artifact path of a case has each of the texts *)
  fun makes (given : subject, path, texts) =
    case List.find (fn a : ForeignGenerate.artifact => #path a = path) (generate given) of
      NONE => Expect.that (path ^ " is made", false)
    | SOME {text, ...} =>
        List.app (fn wanted => Expect.that (path ^ " has " ^ wanted, String.isSubstring wanted text)) texts
  (* the case is refused with a message that has the text *)
  fun refuses (given : subject, wanted) =
    let val answer = (ignore (generate given); "generated") handle ForeignModel.Error (_, message) => message
    in Expect.that ("refused with \"" ^ wanted ^ "\": " ^ answer, String.isSubstring wanted answer) end

  val tests = Test.describe "ffi/model/cases"
    [Test.it "a stdcall function whatever its declaration's shape" (fn () =>
       makes ({target = "windows-x86",
               header = "typedef int __stdcall callback(int code);\ntypedef callback *callback_pointer;\n\
                        \int __stdcall direct(int code);\nint plain(int code);\nint enter(callback_pointer action);\n",
               functions = [function ("direct", "direct", [value "code" "int"], "'type':'int'", ""),
                            function ("plain", "plain", [value "code" "int"], "'type':'int'", ""),
                            function ("enter", "enter", [lent "action" "in" "'callback':'callback_pointer'"], "'type':'int'", "")],
               callbacks = ["{'foreign':'callback_pointer','lifetime':'call','thread':'owner-vm-thread','failure':0}"],
               resources = [], layouts = [], fields = []}, "raw.sml",
              ["symbol=\"direct\", abi=1", "symbol=\"plain\", abi=0", "symbol=\"enter\", abi=0"])),
     Test.it "a stdcall callback by the name of its function type" (fn () =>
       makes ({target = "windows-x86",
               header = "typedef int __stdcall callback(int code);\ntypedef callback *callback_pointer;\nint enter(callback_pointer action);\n",
               functions = [function ("enter", "enter", [lent "action" "in" "'callback':'callback_pointer'"], "'type':'int'", "")],
               callbacks = ["{'foreign':'callback_pointer','lifetime':'call','thread':'owner-vm-thread','failure':0}"],
               resources = [], layouts = [], fields = []}, "public.sml", ["RuneForeign.callback{abi=1"])),
     Test.it "a callback of another convention" (fn () =>
       refuses ({target = "linux-x86_64",
                 header = "typedef int (__attribute__((ms_abi)) *callback)(int code);\nint enter(callback action);\n",
                 functions = [function ("enter", "enter", [lent "action" "in" "'callback':'callback'"], "'type':'int'", "")],
                 callbacks = ["{'foreign':'callback','lifetime':'call','thread':'owner-vm-thread','failure':0}"],
                 resources = [], layouts = [], fields = []}, "calling convention")),
     Test.it "a function declared by the name of its type" (fn () =>
       makes ({target = "windows-x86", header = "typedef int __stdcall handler(int code);\nhandler on_exit_code;\n",
               functions = [function ("on_exit_code", "onExit", [value "code" "int"], "'type':'int'", "")],
               callbacks = [], resources = [], layouts = [], fields = []}, "raw.sml", ["symbol=\"on_exit_code\", abi=1"])),
     Test.it "a result as long as an output says after the call" (fn () =>
       makes (linux ("const char *text(int *length);\n",
         [function ("text", "text", [lent "length" "inout" "'type':'int','output':'length'"],
            "'type':'string','ownership':{'borrowed':'static'},'nullable':false,'encoding':'utf8','terminator':false,'length':'length'", "")]),
         "public.sml", ["(SOME(checkedExtent (IntInf.fromInt (output_length))))"])),
     Test.it "a buffer whose length only the call tells" (fn () =>
       refuses (linux ("void fill(unsigned char *buffer, int *length);\n",
         [function ("fill", "fill", [lent "buffer" "out" "'type':{'array':'word8'},'length':'length'",
                                     lent "length" "out" "'type':'int','output':'length'"], nothing, "")]),
         "known only after the call")),
     Test.it "a consuming function that is not the destructor" (fn () =>
       let
         val header = "typedef struct item item;\nitem *make(void);\nvoid drop(item *it);\nvoid give_away(item *it);\n"
         val make = function ("make", "make", [], "'type':{'resource':'item'},'ownership':{'owned':'drop'},'nullable':false", "")
         fun consume name = function (name, "consume", [lent "it" "in" "'type':{'resource':'item'},'consumes':true"], nothing, "")
         fun using name : subject = {target = "linux-x86_64", header = header, functions = [make, consume name], callbacks = [],
                                 resources = ["item"], layouts = [], fields = []}
       in
         makes (using "drop", "public.sml", ["fun consume session value_it"]);
         refuses (using "give_away", "must be the destructor of every owned item")
       end),
     Test.it "a callback's failure cases by the macros of the headers" (fn () =>
       let
         fun using key : subject = {target = "linux-x86_64",
           header = "#define BASE 0x400\n#define MESSAGE(n) (BASE + (n))\n#define CREATED MESSAGE(1)\n\
                    \typedef int (*procedure)(unsigned int code);\nint enter(procedure action);\n",
           functions = [function ("enter", "enter", [lent "action" "in" "'callback':'procedure'"], "'type':'int'", "")],
           callbacks = ["{'foreign':'procedure','lifetime':'call','thread':'owner-vm-thread',\
                        \'failure':{'parameter':'code','cases':{'" ^ key ^ "':-1},'otherwise':0}}"],
           resources = [], layouts = [], fields = []}
       in
         makes (using "CREATED", "public.sml", ["(Word64.fromLargeInt 1025,"]);
         makes (using "MESSAGE(2) + 1", "public.sml", ["(Word64.fromLargeInt 1027,"]);
         refuses (using "DESTROYED", "C expression \"DESTROYED\"")
       end),
     Test.it "names that are infix in the Basis" (fn () =>
       let fun using name = linux ("int div(int a, int b);\n",
             [function ("div", name, [value "a" "int", value "b" "int"], "'type':'int'", "")])
       in
         makes (using "quotient", "raw.sml", ["fun c_div session", "symbol=\"div\""]);
         refuses (using "div", "invalid SML path: div");
         refuses (using "before", "invalid SML path: before")
       end),
     Test.it "fields that are const, or of an anonymous member" (fn () =>
       let fun using path writable : subject = {target = "linux-x86_64",
             header = "typedef struct Box { const int fixed; union { int whole; float part; }; } Box;\nint nothing(void);\n",
             functions = [function ("nothing", "nothing", [], "'type':'int'", "")], callbacks = [], resources = [], layouts = [],
             fields = [{aggregate = "Box", path = path, writable = writable}]}
       in
         makes (using ["whole"] true, "shims.c", ["return runeffi_object->whole;", "runeffi_object->whole = runeffi_value;"]);
         makes (using ["fixed"] false, "shims.c", ["return runeffi_object->fixed;"]);
         refuses (using ["fixed"] true, "a const field has no setter: Box.fixed")
       end),
     Test.it "a structure that is a const result" (fn () =>
       makes (linux ("typedef struct Pair { int x; int y; } Pair;\nconst Pair make(void);\n",
         [function ("make", "make", [], "'type':{'record':{'x':'int','y':'int'}}", "")]),
         "shims.c", ["void rf_call_make(Pair *runeffi_output)"])),
     Test.it "a function and its macro at once" (fn () =>
       refuses (linux ("int twice(int n);\n#define twice(n) ((n) + (n))\n",
         [function ("twice", "first", [value "n" "int"], "'type':'int'", ""),
          function ("twice", "second", [value "n" "int"], "'type':'int'",
                    ",'namespace':'macro','raw':'macroTwice','shim':'int twice(int n)'")]),
         "a function and the macro of its name")),
     Test.it "a layout by its C name" (fn () =>
       makes ({target = "linux-x86_64", header = "typedef struct { int x; int y; } _Rect;\nint nothing(void);\n",
               functions = [function ("nothing", "nothing", [], "'type':'int'", "")], callbacks = [], resources = [],
               layouts = ["_Rect"], fields = []}, "layout.sml",
              ["val sizeof_c__Rect = 8", "(\"sizeof__Rect\", 8)", "(\"offset__Rect_y\", 4)"])),
     Test.it "an output through a pointer to a const pointer" (fn () =>
       let fun using ty = linux ("void find(" ^ ty ^ "out);\n", [function ("find", "find",
             [lent "out" "out" "'type':{'array':'word8'},'length':8"], nothing, "")])
       in
         refuses (using "void *const *", "writes through a const pointer");
         makes (using "void **", "public.sml", ["fun find session"])
       end),
     Test.it "projections that are for an adapter" (fn () =>
       let fun using (direction, ty) = linux ("void use(char *text, int length);\n", [function ("use", "use",
             [lent "text" direction ("'type':'" ^ ty ^ "','encoding':'bytes','length':'length'"), value "length" "int"], nothing, "")])
       in
         refuses (using ("out", "string"), "string outputs are unsupported");
         refuses (using ("in", "bytes"), "bytes arguments are unsupported")
       end),
     Test.it "names that would hide or be no names" (fn () =>
       let
         fun using (header, functions, callbacks, resources, layouts) : subject =
           {target = "linux-x86_64", header = header, functions = functions, callbacks = callbacks, resources = resources,
            layouts = layouts, fields = []}
         val negate = function ("negate", "not", [value "n" "int"], "'type':'int'", "")
       in
         makes (using ("typedef struct { int a$b; } Odd;\nint negate(int n);\n",
                      [function ("negate", "negate", [value "n" "int"], "'type':'int'", "")], [], [], ["Odd"]),
                "layout.sml", ["val c_offset_Odd_ax24_b = 0", "(\"offset_Odd_a$b\", 0)"]);
         refuses (using ("int negate(int n);\n", [negate], [], [], []), "duplicate generated public member: not");
         refuses (using ("typedef void (*action)(int n);\nvoid enter(action a);\n",
                        [function ("enter", "enter", [lent "a" "in" "'callback':'action'"], nothing, "")],
                        ["{'foreign':'action','lifetime':'call','thread':'owner-vm-thread','failure':0}"],
                        ["callback_action"], []),
                  "reserved generated resource type: callback_action")
       end),
     Test.it "one function with its specifiers in two orders" (fn () =>
       makes (linux ("static inline int half(int n);\ninline static int half(int n) { return n / 2; }\n",
         [function ("half", "half", [value "n" "int"], "'type':'int'", "")]), "shims.c", ["return half(runeffi_argument_0);"]))]
end
structure ForeignCasesMain = Main (struct val name = "ffi/model/cases" val tests = ForeignCasesTests.tests end)
val () = ForeignCasesMain.main ()
