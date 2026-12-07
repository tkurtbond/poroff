MODULE RoffOtfTest;
(* Tests of what RoffOtf does differently from the C (PLAN.md, Phase
   5.3; docs/user/differences.md), and of what the oracle can't show:
   what RoffOtf reads from a font it can't load in full, and the reads
   past the end of the file that the C makes (decision 11), which here
   are errors. RoffOtfDumpTest compares the rest with the C.

   It runs in build/test, reads the build tree's devps
   (../lib/poroff), and the fonts in test/otf/hand
   (../../test/otf/hand), made by tools/mkotftests, whose comments say
   what each holds. The values expected were worked out by hand from
   them: devps's res is 72000 and its unitwidth 1, so a font of 1000
   units to the em is read as it is, and one of 2048 scaled by
   1000/2048, truncated.

   New code, with no C original: BSD 3-Clause (LICENSE). *)

IMPORT Out, RoffInput, UnixErrors, Afm := RoffAfm, Dev := RoffDev,
  S := RoffStrings, RoffOtf;

CONST
  Data = "../lib/poroff/doctools/font/";
  Hand = "../../test/otf/hand/";

TYPE
  Buffer = POINTER TO ARRAY OF CHAR;

VAR
  failures: INTEGER;
  reports: INTEGER;
  lastReport: ARRAY 256 OF CHAR;
  ps: Dev.Device;

PROCEDURE Report(ok: BOOLEAN; name: ARRAY OF CHAR);
BEGIN
  IF ok THEN Out.String("ok   - ") ELSE Out.String("FAIL - "); INC(failures) END;
  Out.String(name); Out.Ln
END Report;

PROCEDURE Count(msg-: ARRAY OF CHAR);
BEGIN
  INC(reports); COPY(msg, lastReport)
END Count;

(* The file at path, with a 0X after it; NIL if it can't be read *)
PROCEDURE ReadFile(path: ARRAY OF CHAR; VAR size: LONGINT): Buffer;
  VAR r: RoffInput.Reader; err: UnixErrors.Error; b, t: Buffer; ch: CHAR;
    i: LONGINT;
BEGIN
  IF ~RoffInput.Open(path, r, err) THEN RETURN NIL END;
  NEW(b, 4096); size := 0;
  WHILE RoffInput.Read(r, ch) DO
    IF size + 1 >= LEN(b^) THEN
      NEW(t, 2 * LEN(b^));
      FOR i := 0 TO size - 1 DO t[i] := b[i] END;
      b := t
    END;
    b[size] := ch; INC(size)
  END;
  RoffInput.Close(r);
  b[size] := 0X;
  RETURN b
END ReadFile;

(* Reads test/otf/hand's name, as troff does, troff's name for it rq
   ("" for none): Afm.Get's result, the font in a, and what it
   reported, if anything, in lastReport *)
PROCEDURE Get(name, rq: ARRAY OF CHAR; VAR a: Afm.Font): BOOLEAN;
  VAR p: S.String; b: Buffer; size: LONGINT; ok: BOOLEAN;
BEGIN
  p := S.Concat(Hand, name);
  b := ReadFile(p^, size);
  ASSERT(b # NIL);
  a := Afm.New(p^, p^, 0, ps, Afm.NewCodes());
  IF rq # "" THEN a.namefont := S.New(rq) END;
  reports := 0; lastReport := "";
  ok := Afm.Get(a, b^, size);
  RETURN ok
END Get;

PROCEDURE Heights(a: Afm.Font; x, c, asc, desc: INTEGER): BOOLEAN;
BEGIN
  RETURN (a.xheight = x) & (a.capheight = c) & (a.ascender = asc)
    & (a.descender = desc)
END Heights;

(* What chunk 3 reads, from fonts the C can't load in full yet *)
PROCEDURE Metrics;
  VAR a: Afm.Font; ok: BOOLEAN;
BEGIN
  ok := Get("metrics.otf", "", a);
  Report(a.type = Afm.Otf, "metrics: OpenType");
  Report(a.unitsPerEm = 2048, "metrics: head's units per em");
  Report(Heights(a, 488, 683, 799, -200), "metrics: OS/2's heights, scaled");
  Report(a.fixedPitch, "metrics: post's fixed pitch");
  ok := Get("os2len72.otf", "", a);
  Report(Heights(a, 500, 700, 800, -200),
    "OS/2 of 72 bytes: ascender, not the heights");
  ok := Get("os2len89.otf", "", a);
  Report(Heights(a, 500, 700, 800, -200),
    "OS/2 of 89 bytes: not the heights (B2)");
  ok := Get("os2len90.otf", "", a);
  Report(Heights(a, 450, 650, 800, -200),
    "OS/2 of 90 bytes: the heights, at 86 and 88 (B2)");
  ok := Get("os2v6.otf", "", a);
  Report(Heights(a, 500, 700, 0, 0), "OS/2 version 6: none of it");
  Report(a.fixedPitch, "OS/2 version 6: post read");
  ok := Get("post4.otf", "", a);
  Report(~a.fixedPitch, "post version 4: no fixed pitch")
END Metrics;

(* TrueType fonts' names: build_string, ttfname *)
PROCEDURE Names;
  VAR a: Afm.Font; ok: BOOLEAN;
BEGIN
  ok := Get("psname.ttf", "", a);
  Report(a.type = Afm.Ttf, "psname: TrueType");
  Report((a.fontname # NIL) & (a.fontname^ = "AA\(x\)\\(c)z"),
    "psname: Windows' name first, as build_string makes it");
  ok := Get("macname.ttf", "", a);
  Report((a.fontname # NIL) & (a.fontname^ = "Mac-Name"),
    "macname: Macintosh's name first");
  ok := Get("space.ttf", "", a);
  Report((a.fontname # NIL) & (a.fontname^ = "space.TTF"),
    "space: a name with a space: the file's");
  ok := Get("space.ttf", "TR", a);
  Report((a.fontname # NIL) & (a.fontname^ = "TR.TTF"),
    "space: troff's name for it, if it has one");
  ok := Get("noname.ttf", "", a);
  Report((a.fontname # NIL) & (a.fontname^ = "noname.TTF"),
    "noname: no name table: the file's")
END Names;

(* A read past the end of the file is an error (decision 11) *)
PROCEDURE PastEnd(name, tag: ARRAY OF CHAR);
  VAR a: Afm.Font; ok: BOOLEAN; p, q, m: S.String;
BEGIN
  ok := Get(name, "", a);
  p := S.Concat(Hand, name); q := S.Concat3(p^, ": table ", tag);
  m := S.Concat(q^, " extends past end of file");
  q := S.Concat3(name, ": past the end of ", tag);
  Report(~ok & (reports = 1) & (lastReport = m^), q^)
END PastEnd;

(* CFF's reads the C makes outside the file or its buffers (decision
   11) *)
PROCEDURE Cff;
  VAR a: Afm.Font; ok: BOOLEAN; m: S.String;
BEGIN
  ok := Get("cffnamedec.otf", "", a);
  Report(ok & (a.fontname # NIL) & (a.fontname^ = "") & (a.nchars > 0),
    "cffnamedec: Name's offsets decrease: the name is empty");
  PastEnd("cffnameneg.otf", "CFF ");
  PastEnd("cffcscut.otf", "CFF ");
  ok := Get("cffrealover.otf", "", a);
  m := S.Concat(Hand, "cffrealover.otf: floating point operand too long");
  Report(~ok & (reports = 1) & (lastReport = m^),
    "cffrealover: a real filled by E-: too long")
END Cff;

(* A feature tag with a space: its subtables make one feature, of the
   tag cut at the space, where the C makes one for each *)
PROCEDURE Layout;
  VAR a: Afm.Font; ok: BOOLEAN; f: Afm.Feature;
BEGIN
  ok := Get("layspace.ttf", "", a);
  f := a.features;
  Report(ok & (f # NIL) & (f.name # NIL) & (f.name^ = "sc")
    & (f.npairs = 2) & (f.next = NIL),
    "layspace: a tag with a space: one feature, sc, of both subtables")
END Layout;

PROCEDURE Desc(name: ARRAY OF CHAR): Dev.Device;
  VAR p: S.String;
BEGIN
  p := S.Concat(Data, name); RETURN Dev.ReadDesc(p^)
END Desc;

BEGIN
  ps := Desc("devps/DESC");
  Afm.report := Count;
  Metrics;
  Names;
  PastEnd("headcut.ttf", "head");
  PastEnd("os2cut.otf", "OS/2");
  PastEnd("postcut.otf", "post");
  PastEnd("maxpcut.ttf", "maxp");
  PastEnd("namecut.ttf", "name");
  Cff;
  PastEnd("cmap4cut.ttf", "cmap");
  PastEnd("cmap12cut.ttf", "cmap");
  PastEnd("cmapoff.ttf", "cmap");
  PastEnd("cmapcut10.ttf", "cmap");
  Layout;
  PastEnd("laygsubcut.ttf", "GSUB");
  PastEnd("laygposcut.ttf", "GPOS");
  IF failures > 0 THEN
    Out.Int(failures, 0); Out.String(" failed"); Out.Ln
  END
END RoffOtfTest.
