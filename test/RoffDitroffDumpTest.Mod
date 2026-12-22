MODULE RoffDitroffDumpTest;
(* Tests of RoffDitroff against the C: it reads each of some ditroff
   files in test/ditroff, and prints each command as tools/ditdump, the
   C oracle, prints what dpost.c's conv does with it, after "file NAME";
   after each file, "status 1" if it ended in an Error, which goes to
   standard error as dpost's error() words it, and "status 0" if not.
   Its expected output and messages, RoffDitroffDumpTest.expected and
   .errors, are ditdump's, made on Fedora by tools/mkditdump. Only files
   on which poroff and the C agree are here; RoffDitroffTest checks what
   RoffDitroff does differently from the C (PLAN.md, Phase 6.1).

   It runs in build/test, and reads ../../test/ditroff. Given files as
   arguments, it reads them instead, each named by its path, to compare
   with ditdump over other ditroff, such as the corpus's (PLAN.md,
   Phase 6.1, chunk 4).

   New code, with no C original: BSD 3-Clause (LICENSE). *)

IMPORT Out, Strings, UnixErrors, RoffArgs, RoffDiag, RoffInput, D := RoffDitroff,
  S := RoffStrings;

CONST
  Tests = "../../test/ditroff/";

(* f as C's printf "%.3f" gives it, for the sizes here *)
PROCEDURE Fixed(f: REAL);
  VAR v, frac: LONGINT;
BEGIN
  IF f < 0 THEN Out.Char("-"); f := -f END;
  v := ENTIER(LONG(f) * 1000 + 0.5D0); frac := v MOD 1000;
  Out.Int(v DIV 1000, 0); Out.Char(".");
  Out.Int(frac DIV 100, 0); Out.Int(frac DIV 10 MOD 10, 0);
  Out.Int(frac MOD 10, 0)
END Fixed;

PROCEDURE Line(name: ARRAY OF CHAR; n: LONGINT);
BEGIN
  Out.String(name); Out.Char(" "); Out.Int(n, 0); Out.Ln
END Line;

(* D as ditdump prints it; DP and Dt print as conv does, with hpos and
   vpos, which only DP changes there, as its stubs don't move *)
PROCEDURE Draw(c: D.Command; VAR hpos, vpos: LONGINT);
  VAR i: LONGINT;

  PROCEDURE Numbers(first: LONGINT);
    VAR i: LONGINT;
  BEGIN
    Out.String("D"); Out.Char(c.fn);
    FOR i := first TO c.nv - 1 DO Out.Char(" "); Out.Int(c.v[i], 0) END;
    Out.Ln
  END Numbers;

  PROCEDURE Point(x, y: LONGINT; what: ARRAY OF CHAR);
  BEGIN
    Out.Int(x, 0); Out.Char(" "); Out.Int(y, 0); Out.String(" neg ");
    Out.String(what); Out.Ln
  END Point;

BEGIN
  CASE c.fn OF
  | "l": Numbers(0)
  | "p":
    i := 0;
    WHILE i < c.nv DO
      Out.String("Dl "); Out.Int(c.v[i], 0); Out.Char(" ");
      Out.Int(c.v[i + 1], 0); Out.Ln; INC(i, 2)
    END
  | "P":
    Out.String("newpath "); Point(hpos, vpos, "moveto");
    i := 0;
    WHILE i < c.nv DO
      INC(hpos, c.v[i]); INC(vpos, c.v[i + 1]);
      Point(hpos, vpos, "lineto"); INC(i, 2)
    END;
    Out.String("closepath fill"); Out.Ln
  | "c", "C", "e", "E", "a", "A", "~", "q": Numbers(0)
  | "t": Line("hgoto", hpos + c.v[0])
  | "F", "f":
  END
END Draw;

(* x as ditdump prints it *)
PROCEDURE Control(c: D.Command);
  VAR i: LONGINT;
BEGIN
  CASE c.sub OF
  | "i": Out.String("init"); Out.Ln
  | "T": Out.String("T "); Out.String(c.arg^); Out.Ln
  | "t": Out.String("trailer"); Out.Ln
  | "p", "s": Out.String("reset "); Out.Char(c.sub); Out.Ln
  | "r": Line("res", c.n)
  | "f":
    Out.String("font "); Out.Int(c.n, 0); Out.Char(" "); Out.String(c.arg^);
    Out.Char(" "); Out.String(c.file^); Out.Char(" "); Out.Int(c.flag, 0);
    Out.Ln
  | "H":
    Out.String("charht "); Out.Int(c.n, 0); Out.Char(" ");
    IF c.n = D.FractSize THEN Fixed(c.f) ELSE Out.String("0.000") END;
    Out.Ln
  | "S": Line("slant", c.n)
  | "X":
    IF S.Equal(c.arg^, "InlinePicture") THEN
      (* as ditdump's inlinepic; dpost's picture is a byte on (PLAN.md,
         Phase 6.1, chunk 3), so only bad ones are here *)
      Out.String("picture "); Out.String(c.file^); Out.Char(" ");
      Out.Int(c.ndata, 0);
      FOR i := 0 TO c.ndata - 1 DO Out.Char(" "); Out.Int(ORD(c.data[i]), 0) END;
      Out.Ln; RETURN
    END;
    Out.String("X "); Out.String(c.arg^); Out.Char("|");
    i := 0;
    WHILE c.text[i] # 0X DO
      IF c.text[i] = 0AX THEN Out.String("\n") ELSE Out.Char(c.text[i]) END;
      INC(i)
    END;
    Out.Ln
  ELSE
  END
END Control;

(* The file at path, after "file name" *)
PROCEDURE DumpFile(name, path: ARRAY OF CHAR);
  VAR r: RoffInput.Reader; err: UnixErrors.Error; d: D.Reader;
    c: D.Command; hpos, vpos: LONGINT;
BEGIN
  hpos := 0; vpos := 0;
  Out.String("file "); Out.String(name); Out.Ln;
  IF ~RoffInput.Open(path, r, err) THEN
    Out.String(err.text); Out.Ln; RETURN
  END;
  d := D.New(r);
  LOOP
    D.Next(d, c);
    CASE c.op OF
    | D.End: Line("page", -1); Out.String("status 0"); Out.Ln; EXIT
    | D.Error:
      RoffDiag.Begin; RoffDiag.String(c.msg^);
      RoffDiag.String(" (line "); RoffDiag.Int(c.line);
      RoffDiag.String(")"); RoffDiag.Ln; RoffDiag.End;
      Out.String("status 1"); Out.Ln; EXIT
    | "c":
      IF c.move THEN Line("hmot", c.n) END;
      Line("put1", ORD(c.ch))
    | "C": Out.String("put1s "); Out.String(c.name^); Out.Ln
    | "N": Line("oput", c.n)
    | "s":
      Out.String("setsize "); Out.Int(c.n, 0); Out.Char(" ");
      IF c.n = D.FractSize THEN Fixed(c.f) ELSE Out.String("0.000") END;
      Out.Ln
    | "f": Line("setfont", c.n)
    | "H": Line("hgoto", c.n)
    | "h": Line("hmot", c.n)
    | "V": Line("vgoto", c.n)
    | "v": Line("vmot", c.n)
    | "p": Line("page", c.n)
    | "w": Out.String("wordspace"); Out.Ln
    | "n": Out.String("newline"); Out.Ln
    | "D": Draw(c, hpos, vpos)
    | "x": Control(c)
    END
  END;
  RoffInput.Close(r)
END DumpFile;

(* test/ditroff's file name *)
PROCEDURE Dump(name: ARRAY OF CHAR);
  VAR path: ARRAY 256 OF CHAR;
BEGIN
  path := Tests; Strings.Append(name, path);
  DumpFile(name, path)
END Dump;

PROCEDURE Run;
  VAR i: INTEGER; a: S.String;
BEGIN
  IF RoffArgs.count > 1 THEN
    FOR i := 1 TO RoffArgs.count - 1 DO
      a := RoffArgs.Get(i); DumpFile(a^, a^)
    END
  ELSE
    Dump("text"); Dump("badchar"); Dump("tab"); Dump("high");
    Dump("draw"); Dump("drawbad"); Dump("drawnl"); Dump("xcmds");
    Dump("xpicbad")
  END
END Run;

BEGIN
  RoffDiag.SetName("ditdump");
  Run
END RoffDitroffDumpTest.
