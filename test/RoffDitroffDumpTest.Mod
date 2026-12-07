MODULE RoffDitroffDumpTest;
(* Tests of RoffDitroff against the C: it reads each of some ditroff
   files in test/ditroff, and prints each command as tools/ditdump, the
   C oracle, prints what dpost.c's conv does with it, after "file NAME";
   after each file, "status 1" if it ended in an Error, which goes to
   standard error as dpost's error() words it, and "status 0" if not.
   Its expected output and messages, RoffDitroffDumpTest.expected and
   .errors, are ditdump's, made on atla by tools/mkditdump. Only files
   on which poroff and the C agree are here; RoffDitroffTest checks what
   RoffDitroff does differently from the C (PLAN.md, Phase 6.1).

   It runs in build/test, and reads ../../test/ditroff.

   New code, with no C original: BSD 3-Clause (LICENSE). *)

IMPORT Out, Strings, UnixErrors, RoffDiag, RoffInput, D := RoffDitroff;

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

PROCEDURE Dump(name: ARRAY OF CHAR);
  VAR r: RoffInput.Reader; err: UnixErrors.Error; d: D.Reader;
    c: D.Command; path: ARRAY 256 OF CHAR;
BEGIN
  Out.String("file "); Out.String(name); Out.Ln;
  path := Tests; Strings.Append(name, path);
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
    END
  END;
  RoffInput.Close(r)
END Dump;

BEGIN
  RoffDiag.SetName("ditdump");
  Dump("text"); Dump("badchar"); Dump("tab"); Dump("high")
END RoffDitroffDumpTest.
