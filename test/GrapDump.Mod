MODULE GrapDump;
(* What GrapLexDumpTest uses: each graph's tokens printed as
   tools/graplexdump, the C oracle for GrapLex, prints them, one line
   "tok N" for each, with the value the lexer set for the tokens that
   carry one (a number as %g and its 64 bits in hex), and the rest as
   grap writes it (the lines outside the graphs, .lf lines, the
   messages).

   Main reads the scenarios, one a line, "NAME[:OPTION,OPTION...]", as
   tools/mkgraplexdump reads them, and runs each as a child, from
   build/test, as "grap OPTION... document" (GrapMain.Run), so the
   names in .lf lines are the same as the oracle's. The child names
   itself "grap", as the oracle is run, reads grap.defines from the
   tree, and its "pid" is 4242, the oracle's getpid. The parent prints
   "== document [OPTION...]" before each child's output and "status N"
   after it.

   New code, with no C original: BSD 3-Clause (LICENSE). *)

IMPORT SYSTEM, RoffOut, RoffStrings, RoffInput, RoffArgs, RoffReals,
  UnixErrors, UnixProcesses, GrapLex, GrapMain, T := GrapTables;

TYPE
  Str = RoffStrings.String;

(* s quoted, as graplexdump's pstring writes it *)
PROCEDURE Quoted(s: Str);
VAR i: LONGINT;
BEGIN
  RoffOut.Char('"');
  i := 0;
  WHILE s[i] # 0X DO
    IF s[i] = 0AX THEN RoffOut.String("\n")
    ELSIF s[i] = 09X THEN RoffOut.String("\t")
    ELSIF (s[i] = "\") OR (s[i] = '"') THEN
      RoffOut.Char("\"); RoffOut.Char(s[i])
    ELSE RoffOut.Char(s[i])
    END;
    INC(i)
  END;
  RoffOut.Char('"')
END Quoted;

(* x's 64 bits, as 16 hex digits *)
PROCEDURE Bits(x: LONGREAL);
VAR b: HUGEINT; k, d: INTEGER;
BEGIN
  b := SYSTEM.VAL(HUGEINT, x);
  FOR k := 15 TO 0 BY -1 DO
    d := SHORT(ASH(b, -4 * k) MOD 16);
    IF d < 10 THEN RoffOut.Char(CHR(ORD("0") + d))
    ELSE RoffOut.Char(CHR(ORD("a") + d - 10))
    END
  END
END Bits;

(* yyparse's stand-in: the graph's tokens, to its ".G2" or the input's
   end *)
PROCEDURE Dump;
VAR t: INTEGER; g: ARRAY 64 OF CHAR;
BEGIN
  REPEAT
    t := GrapLex.Lex();
    RoffOut.String("tok "); RoffOut.Int(t);
    CASE t OF
    | T.PIC, T.GRAPH, T.THENTOK, T.ELSETOK, T.DOSTR, T.STRING:
      RoffOut.Char(" "); Quoted(GrapLex.lval.p)
    | T.NUMBER:
      RoffReals.G(GrapLex.lval.f, g);
      RoffOut.Char(" "); RoffOut.String(g); RoffOut.Char(" ");
      Bits(GrapLex.lval.f)
    | T.NAME, T.VARNAME, T.DEFNAME:
      RoffOut.Char(" "); Quoted(GrapLex.lval.op.name)
    | T.LINE, T.CIRCLE, T.DRAW, T.NEWTOK, T.PLOT, T.SIDE, T.UP, T.DOWN,
      T.ACROSS, T.HEIGHT, T.WIDTH, T.RADIUS, T.INVIS, T.DOT, T.DASH,
      T.SOLID, T.JUST, T.SIZETOK, T.FROM, T.TOTOK, T.BYTOK, T.AT,
      T.WITHTOK, T.INTOK, T.OUT, T.OFF, GrapLex.Eof:
      RoffOut.Char(" "); RoffOut.Int(GrapLex.lval.i)
    ELSE
      IF (t > 0) & (t < 256) THEN
        RoffOut.Char(" "); RoffOut.Int(GrapLex.lval.i)
      END
    END;
    RoffOut.Ln
  UNTIL t <= 0
END Dump;

(* A child: grap over the options and document of its arguments *)
PROCEDURE Child;
BEGIN
  GrapMain.libDefines := RoffStrings.New("../../data/grap.defines");
  GrapMain.parse := Dump;
  GrapMain.Run("grap", 4242)
END Child;

(* A scenario, "NAME[:OPTION,...]", run as a child, after "== NAME.g
   OPTION ..." and before "status N" *)
PROCEDURE Scenario(self: Str; dir, s: ARRAY OF CHAR);
VAR i, j: INTEGER; name, word: ARRAY 256 OF CHAR;
  cmd: UnixProcesses.Command; p: UnixProcesses.Process;
  err: UnixErrors.Error; path: Str;
BEGIN
  i := 0;
  WHILE (s[i] # 0X) & (s[i] # ":") DO name[i] := s[i]; INC(i) END;
  name[i] := 0X;
  RoffOut.String("== "); RoffOut.String(name); RoffOut.String(".g");
  cmd := UnixProcesses.NewCommand(self^);
  WHILE s[i] # 0X DO
    INC(i); j := 0;
    WHILE (s[i] # 0X) & (s[i] # ",") DO word[j] := s[i]; INC(i); INC(j) END;
    word[j] := 0X;
    RoffOut.Char(" "); RoffOut.String(word);
    UnixProcesses.Add(cmd, word)
  END;
  path := RoffStrings.Concat3(dir, name, ".g");
  UnixProcesses.Add(cmd, path^);
  UnixProcesses.SetInput(cmd, UnixProcesses.null);
  RoffOut.Ln; RoffOut.Flush;
  IF UnixProcesses.Start(cmd, p, err) THEN
    IF UnixProcesses.Wait(p, err) THEN
      IF p.exited THEN RoffOut.String("status ")
      ELSE RoffOut.String("signal ")
      END;
      RoffOut.Int(p.status)
    ELSE RoffOut.String(err.text)
    END
  ELSE RoffOut.String(err.text)
  END;
  RoffOut.Ln
END Scenario;

(* The parent: each scenario of the file scenarios run as a child, in
   turn, its document in dir *)
PROCEDURE Parent(dir, scenarios: ARRAY OF CHAR);
VAR r: RoffInput.Reader; err: UnixErrors.Error; line: Str;
  len: LONGINT; self: Str;
BEGIN
  self := RoffArgs.Get(0);
  ASSERT(RoffInput.Open(scenarios, r, err));
  WHILE RoffInput.ReadLine(r, line, len) DO
    IF (len > 0) & (line[len - 1] = 0AX) THEN DEC(len); line[len] := 0X END;
    IF len > 0 THEN Scenario(self, dir, line^) END
  END;
  RoffInput.Close(r);
  RoffOut.Flush
END Parent;

(* Runs the scenarios of the file scenarios, their documents in dir
   (both from build/test), as children in turn, or, in a child, grap
   over its arguments *)
PROCEDURE Main*(dir, scenarios: ARRAY OF CHAR);
BEGIN
  IF RoffArgs.count > 1 THEN Child ELSE Parent(dir, scenarios) END
END Main;

END GrapDump.
