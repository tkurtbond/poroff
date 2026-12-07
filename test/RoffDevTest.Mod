MODULE RoffDevTest;
(* Tests of what RoffDev does differently from the C (PLAN.md, Phase
   5.1; docs/user/differences.md), and of what devdump can't show.
   RoffDevDumpTest compares the rest with the C.

   It runs in build/test, and reads the devices in test/dev
   (../../test/dev).

   New code, with no C original: BSD 3-Clause (LICENSE). *)

IMPORT Out, Dev := RoffDev, S := RoffStrings;

CONST
  Tests = "../../test/dev/";

VAR
  failures: INTEGER;
  reports: INTEGER;  (* the messages while Count reports them *)
  lastReport: ARRAY 256 OF CHAR;

(* the device in Tests + name *)
PROCEDURE Desc(name: ARRAY OF CHAR): Dev.Device;
  VAR p: S.String;
BEGIN
  p := S.Concat(Tests, name); RETURN Dev.ReadDesc(p^)
END Desc;

(* the font in Tests + name *)
PROCEDURE Font(name: ARRAY OF CHAR; d: Dev.Device; warn: BOOLEAN): Dev.Font;
  VAR p: S.String;
BEGIN
  p := S.Concat(Tests, name); RETURN Dev.ReadFont(p^, d, warn)
END Font;

PROCEDURE Report(ok: BOOLEAN; name: ARRAY OF CHAR);
BEGIN
  IF ok THEN Out.String("ok   - ") ELSE Out.String("FAIL - "); INC(failures) END;
  Out.String(name); Out.Ln
END Report;

PROCEDURE Count(msg-: ARRAY OF CHAR);
BEGIN
  INC(reports); COPY(msg, lastReport)
END Count;

(* The index of name in d's charset, or -1 *)
PROCEDURE Index(d: Dev.Device; name: ARRAY OF CHAR): INTEGER;
  VAR i: INTEGER;
BEGIN
  i := 0;
  WHILE (i < d.nnames) & ~S.Equal(d.names[i]^, name) DO INC(i) END;
  IF i = d.nnames THEN i := -1 END;
  RETURN i
END Index;

(* What differs from the C, on purpose *)
PROCEDURE Differences;
  VAR d, l: Dev.Device; f: Dev.Font; ok: BOOLEAN; i: INTEGER;
BEGIN
  Dev.report := Count;
  reports := 0;
  d := Desc("devt/DESC");
  Report((d # NIL) & (reports = 7), "devt, with 7 messages");

  (* #1b: whole values; and more than 255 characters *)
  reports := 0;
  f := Font("devt/BIG", d, TRUE);
  Report((f # NIL) & (f.nwfont = 302), "BIG: nwfont 302, not 302 & 0377");
  ok := (f # NIL) & (LEN(f.width^) = 302);
  i := 1;
  WHILE ok & (i <= 300) DO
    ok := (f.width[i] = i + 1000) & (f.kern[i] = i MOD 4)
      & (f.code[i] = i + 256);
    INC(i)
  END;
  Report(ok, "BIG: 300 characters, widths and codes over 255, whole");
  Report((f # NIL) & (f.width[301] = 7) & (f.code[301] = 1234H)
    & (f.fitab[ORD("x") - 32] = 301), "BIG: x at 301, code 0x1234");
  Report(reports = 301, "BIG: c1 ... c300 not in charset, and too big: 301 messages");
  (* #2b: names whole *)
  Report((f # NIL) & (f.name^ = "LongFontName")
    & (f.intname^ = "LongInternalName"), "BIG: long names, whole");

  (* the C's fixed tables: 70 fonts with a name of 12 bytes *)
  reports := 0;
  l := Desc("devl/DESC");
  ok := (l # NIL) & (l.nfonts = 70) & (reports = 0);
  i := 0;
  WHILE ok & (i < 70) DO
    ok := (l.fonts[i].name^ = "LongFontName")
      & (l.fonts[i].fitab[Dev.Ascii] = 1);
    INC(i)
  END;
  Report(ok, "devl: 70 fonts, each LongFontName");

  (* memory bugs: white space after a charset ends it *)
  reports := 0;
  f := Font("devt/EOF1", d, TRUE);
  Report((f # NIL) & (f.nwfont = 6) & (LEN(f.width^) = 3) & (reports = 0)
    & (f.width[2] = 20) & (f.fitab[Dev.Ascii + Index(d, "hy")] = 2),
    "EOF1: blank lines end the charset, with no message");
  (* a line cut short by the end: its missing values are 0 *)
  f := Font("devt/EOF2", d, TRUE);
  Report((f # NIL) & (LEN(f.width^) = 3) & (f.width[2] = 10)
    & (f.kern[2] = 0) & (f.code[2] = 0) & (f.code[1] = 98),
    "EOF2: a line cut short, kern and code 0");
  (* one-byte names outside ASCII are passed over *)
  f := Font("devt/HIGH", d, TRUE);
  ok := f # NIL;
  i := 0;
  WHILE ok & (i < Dev.Ascii + d.nnames) DO
    ok := (i = ORD("a") - 32) & (f.fitab[i] = 3) OR (i # ORD("a") - 32)
      & (f.fitab[i] = 0);
    INC(i)
  END;
  Report(ok & (LEN(f.width^) = 4) & (f.code[1] = 233) & (reports = 0),
    "HIGH: names of 351X and 01X kept in the tables, not in fitab");

  (* #4: no font is kept from the one read before; a font with no name
     or charset isn't read, as in GNU troff *)
  f := Font("devt/R", d, FALSE);
  f := Font("devt/EOF1", d, FALSE);
  Report((f # NIL) & (f.name^ = "E1") & (f.intname^ = ""),
    "EOF1, read after R, has no internal name");
  f := Font("devt/AFM", d, TRUE);
  Report((f # NIL) & (f.name^ = "Q.afm") & (f.nwfont = 0) & (reports = 0),
    "an AFM font needs no charset");
  Report((Font("devt/NONAME", d, FALSE) = NIL)
    & (Font("devt/NOCHARSET", d, FALSE) = NIL) & (reports = 0),
    "no name, or no charset: not read, not reported without warn");
  Report((Font("devt/NONAME", d, TRUE) = NIL) & (reports = 1)
    & (lastReport = "font ../../test/dev/devt/NONAME: name missing"),
    "no name: reported with warn");
  Report((Font("devt/NOCHARSET", d, TRUE) = NIL) & (reports = 2)
    & (lastReport = "font ../../test/dev/devt/NOCHARSET: charset missing"),
    "no charset: reported with warn");
  reports := 0;
  Report(Font("devt/none", d, FALSE) = NIL,
    "a missing font, not reported without warn");
  Report((reports = 0) & (Desc("none/DESC") = NIL)
    & (reports = 1) & (lastReport = "can't open tables for ../../test/dev/none/DESC"),
    "a missing DESC, reported");
  Report(Font("devt", d, TRUE) = NIL,
    "a directory is a font that can't be read");
  Report((reports = 2) & (lastReport = "Can't load font ../../test/dev/devt"),
    "and that is reported with warn")
END Differences;

BEGIN
  failures := 0;
  Differences;
  IF failures # 0 THEN Out.Int(failures, 0); Out.String(" failed"); Out.Ln END
END RoffDevTest.
