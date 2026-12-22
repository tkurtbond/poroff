MODULE TroffTermTest;
(* Tests of TroffTerm where it differs from the C, whose results are
   undefined there (decision 11): its reads past the end of a table.
   The expectations were worked out by hand from n10.c's ptinit on
   2026-12-12; TroffTermDumpTest compares the rest with the C. The
   messages go to standard error, compared with TroffTermTest.errors.

   It runs in build/test and reads the tables in test/nterm.

   New code, with no C original: BSD 3-Clause (LICENSE). *)

IMPORT Out, RoffDiag, T := TroffTerm;

CONST Tests = "../../test/nterm/tab.";

VAR t: T.Table; status: INTEGER;

PROCEDURE Check(ok: BOOLEAN; what: ARRAY OF CHAR);
BEGIN
  IF ok THEN Out.String("ok   - ") ELSE Out.String("FAIL - ") END;
  Out.String(what); Out.Ln
END Check;

(* The one entry, aa, of width w and code code *)
PROCEDURE One(name: ARRAY OF CHAR; w: INTEGER; code: ARRAY OF CHAR);
BEGIN
  status := T.Read(Tests, name, FALSE, t);
  Check((status = 0) & (t # NIL), name);
  IF t # NIL THEN
    Check(t.count = 1, "  one entry");
    Check(t.names[0]^ = "aa", "  its name");
    Check(t.width[T.SpecStart] = w, "  its width");
    Check(t.codetab[0]^ = code, "  its code");
    Check(T.Find(t, "aa") = T.SpecStart, "  found")
  END
END One;

PROCEDURE Fails(prefix, name: ARRAY OF CHAR; want: INTEGER);
BEGIN
  status := T.Read(prefix, name, FALSE, t);
  Check((status = want) & (t = NIL), name)
END Fails;

BEGIN
  RoffDiag.SetName("nroff");
  (* the last entry's code ends the file: the C's p++ after it steps
     past the NUL after the buffer, and reads on *)
  One("eof", 1, "a");
  (* a backslash ends the file: the C's getstr copies the NUL after it
     and reads on *)
  One("bslash", 1, "a");
  (* a name ends the file: the C reads the NUL as the width, "\0" - "0",
     and getstr reads past it; here the width is the same, and the code
     empty *)
  One("nowidth", -48, "");
  (* the header stops at "charset": the C's skipstr and getint read
     past the buffer, and with what was there on Fedora took it for a
     table with no entries; poroff finds no "charset" after the header *)
  Fails(Tests, "short", 1);
  (* a directory reads as empty, as the reference's read fails on
     Linux *)
  Fails("../../test/", "nterm", 1)
END TroffTermTest.
