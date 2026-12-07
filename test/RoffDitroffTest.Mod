MODULE RoffDitroffTest;
(* Tests of what RoffDitroff does differently from the C (PLAN.md,
   Phase 6.1): a number or character that isn't there is an Error, as
   in grops, where dpost goes on with what an earlier command left
   (choice 1); lines are counted as they are (choice 2); and the reader
   goes on after an Error, as dpost -I does. RoffDitroffDumpTest
   compares the rest with the C. Each test's file is in test/ditroff.

   It runs in build/test, and reads ../../test/ditroff.

   New code, with no C original: BSD 3-Clause (LICENSE). *)

IMPORT Out, Strings, UnixErrors, RoffInput, D := RoffDitroff,
  S := RoffStrings;

CONST
  Tests = "../../test/ditroff/";
  Max = 10;

VAR
  failures: INTEGER;
  c: ARRAY Max OF D.Command;  (* a file's commands, End the last *)
  n: INTEGER;  (* how many *)

PROCEDURE Report(ok: BOOLEAN; name: ARRAY OF CHAR);
BEGIN
  IF ok THEN Out.String("ok   - ") ELSE Out.String("FAIL - "); INC(failures) END;
  Out.String(name); Out.Ln
END Report;

(* Reads the file name's commands into c[0 .. n-1], to End, then one
   more End, as Next gives at every call after the end *)
PROCEDURE Read(name: ARRAY OF CHAR);
  VAR r: RoffInput.Reader; err: UnixErrors.Error; d: D.Reader;
    path: ARRAY 256 OF CHAR;
BEGIN
  path := Tests; Strings.Append(name, path);
  n := 0;
  IF RoffInput.Open(path, r, err) THEN
    d := D.New(r);
    REPEAT D.Next(d, c[n]); INC(n) UNTIL (c[n - 1].op = D.End) OR (n = Max - 1);
    D.Next(d, c[n]); INC(n);
    RoffInput.Close(r)
  ELSE
    Out.String(err.text); Out.Ln
  END
END Read;

(* Whether c[i] is an Error of kind on line, with message msg *)
PROCEDURE Fails(i, kind: INTEGER; line: LONGINT; msg: ARRAY OF CHAR): BOOLEAN;
BEGIN
  RETURN (i < n) & (c[i].op = D.Error) & (c[i].error = kind)
    & (c[i].line = line) & S.Equal(c[i].msg^, msg)
END Fails;

(* Whether c[i] is op with the number v *)
PROCEDURE Is(i: INTEGER; op: CHAR; v: INTEGER): BOOLEAN;
BEGIN
  RETURN (i < n) & (c[i].op = op) & (c[i].n = v)
END Is;

PROCEDURE Ends(i: INTEGER): BOOLEAN;
BEGIN
  RETURN (n = i + 2) & (c[i].op = D.End) & (c[i + 1].op = D.End)
END Ends;

PROCEDURE Run;
  VAR nl: S.String;
BEGIN
  failures := 0;
  Read("noint");
  Report(Fails(0, D.NoInt, 1, "integer argument expected") & Ends(1),
    "H with no number: an Error on H's line, not the next");
  Read("nosign");
  Report(Fails(0, D.NoInt, 1, "integer argument expected") & Ends(1),
    "a sign with no digits is no number");
  Read("noreal");
  Report(Fails(0, D.NoReal, 1, "real argument expected"),
    "s-23 with no size after it");
  Read("nodigit");
  Report(Fails(0, D.NoDigit, 1, "digit expected"),
    "nnc with one digit");
  Read("nochar2");
  Report(Fails(0, D.NoChar, 1, "character expected") & Ends(1),
    "nnc with no character");
  Read("nochar");
  Report(Fails(0, D.NoChar, 1, "character expected") & Ends(1),
    "c with no character");
  Read("lines");
  Report(Is(0, "H", 10)
    & Fails(1, D.BadChar, 3, "unknown input character 121 Q") & Ends(2),
    "a number read across a newline counts it (dpost says line 2)");
  Read("nlchar");
  Report((c[0].op = "c") & (c[0].ch = 0AX) & (c[0].line = 1)
    & Fails(1, D.BadChar, 2, "unknown input character 121 Q"),
    "c's newline counts as a line (dpost says line 1)");
  Read("longname");
  Report((c[0].op = "C") & (S.Length(c[0].name^) = 4095)
    & Is(1, "h", 5) & Ends(2),
    "C's name is cut to 4095 bytes, as sget cuts it, and the rest read");
  Read("after");
  Report(Fails(0, D.BadChar, 1, "unknown input character 121 Q")
    & Is(1, "h", 5) & Ends(2),
    "the commands after an Error are read");
  Read("exp");
  Report((c[0].op = "s") & (c[0].f = 2.0)
    & Fails(1, D.BadChar, 1, "unknown input character 145 e")
    & Fails(2, D.BadChar, 1, "unknown input character 53 +")
    & Is(3, "h", 5),
    "an e with no exponent is given back, with its sign");
  Report((c[4].op = "s") & (c[4].f = 15.0)
    & (c[5].op = "s") & (ABS(c[5].f - 0.025) < 1.0E-6) & Ends(6),
    "an exponent is read");
  Read("dlnomark");
  Report((c[0].op = "D") & (c[0].fn = "l") & (c[0].nv = 2)
    & (c[0].v[0] = 10) & (c[0].v[1] = 20) & (c[0].mark = 0X)
    & Is(1, "H", 5) & Ends(2),
    "Dl dx dy: no third argument, and the next line's H is read");
  Read("dlmark");
  Report((c[0].op = "D") & (c[0].mark = ".") & Ends(1),
    "Dl dx dy, a tab, then .: . is the third argument");
  Read("dpodd");
  Report(Fails(0, D.NoInt, 1, "integer argument expected") & Is(1, "H", 5),
    "a path's x with no y, where dpost drops it");
  Read("dnone");
  Report(Fails(0, D.NoChar, 1, "character expected") & Ends(1),
    "D at the end");
  Read("dlshort");
  Report(Fails(0, D.NoInt, 1, "integer argument expected") & Ends(1),
    "Dl with one number");
  Read("dtlines");
  Report((c[0].op = "D") & (c[0].fn = "t")
    & Fails(1, D.BadChar, 2, "unknown input character 121 Q"),
    "Dt's line is counted once (dpost says line 3)");
  Read("dfline"); nl := S.Concat(" r 1 2", 0AX);
  Report((c[0].op = "D") & (c[0].fn = "F") & S.Equal(c[0].name^, nl^)
    & Is(1, "H", 5) & Ends(2),
    "DF's line is read, its newline with it");
  IF failures # 0 THEN Out.Int(failures, 0); Out.String(" failed"); Out.Ln END
END Run;

BEGIN
  Run
END RoffDitroffTest.
