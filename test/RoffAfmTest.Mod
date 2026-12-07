MODULE RoffAfmTest;
(* Tests of what RoffAfm does differently from the C (PLAN.md, Phase
   5.2; docs/user/differences.md), and of what afmdump can't show.
   RoffAfmDumpTest compares the rest with the C.

   It runs in build/test, reads the build tree's devices
   (../lib/poroff), and makes its fonts in memory.

   New code, with no C original: BSD 3-Clause (LICENSE). *)

IMPORT Out, Afm := RoffAfm, Dev := RoffDev, S := RoffStrings;

CONST
  Data = "../lib/poroff/doctools/font/";

TYPE
  Buffer = POINTER TO ARRAY OF CHAR;

VAR
  failures: INTEGER;
  reports: INTEGER;  (* the messages while Count reports them *)
  lastReport: ARRAY 256 OF CHAR;
  ps, post: Dev.Device;
  buf: Buffer;  (* the font being made *)
  size: LONGINT;
  otfCalls: INTEGER;

PROCEDURE Report(ok: BOOLEAN; name: ARRAY OF CHAR);
BEGIN
  IF ok THEN Out.String("ok   - ") ELSE Out.String("FAIL - "); INC(failures) END;
  Out.String(name); Out.Ln
END Report;

PROCEDURE Count(msg-: ARRAY OF CHAR);
BEGIN
  INC(reports); COPY(msg, lastReport)
END Count;

PROCEDURE Desc(name: ARRAY OF CHAR): Dev.Device;
  VAR p: S.String;
BEGIN
  p := S.Concat(Data, name); RETURN Dev.ReadDesc(p^)
END Desc;

(* Starts a font *)
PROCEDURE Begin;
BEGIN
  NEW(buf, 1024); size := 0
END Begin;

(* Adds s to the font, each "|" in it as a newline *)
PROCEDURE Add(s: ARRAY OF CHAR);
  VAR i, j: LONGINT; t: Buffer;
BEGIN
  i := 0;
  WHILE (i < LEN(s)) & (s[i] # 0X) DO
    IF size + 1 >= LEN(buf^) THEN
      NEW(t, 2 * LEN(buf^));
      FOR j := 0 TO size - 1 DO t[j] := buf[j] END;
      buf := t
    END;
    IF s[i] = "|" THEN buf[size] := 0AX ELSE buf[size] := s[i] END;
    INC(size); INC(i)
  END;
  buf[size] := 0X
END Add;

PROCEDURE AddInt(n: INTEGER);
  VAR d: ARRAY 16 OF CHAR; s: ARRAY 2 OF CHAR; i: INTEGER;
BEGIN
  IF n < 0 THEN Add("-"); n := -n END;
  i := 0;
  REPEAT d[i] := CHR(ORD("0") + n MOD 10); n := n DIV 10; INC(i) UNTIL n = 0;
  s[1] := 0X;
  WHILE i > 0 DO DEC(i); s[0] := d[i]; Add(s) END
END AddInt;

(* Reads the font made, as troff does (with codes) or dpost *)
PROCEDURE Get(file: ARRAY OF CHAR; d: Dev.Device; codes: Afm.Codes;
    VAR a: Afm.Font): BOOLEAN;
BEGIN
  a := Afm.New(file, file, 0, d, codes);
  RETURN Afm.Get(a, buf^, size)
END Get;

(* the width of the character called name, or MIN(INTEGER) *)
PROCEDURE Width(a: Afm.Font; name: ARRAY OF CHAR): INTEGER;
  VAR np: Afm.Name;
BEGIN
  np := Afm.Find(a, name);
  IF (np = NIL) OR (np.afpos = 0) THEN RETURN MIN(INTEGER) END;
  RETURN a.width[np.afpos]
END Width;

(* #1b: whole values *)
PROCEDURE Whole;
  VAR a: Afm.Font; np, n2: Afm.Name; i: INTEGER; ok: BOOLEAN;
BEGIN
  Begin;
  Add("StartFontMetrics 4.1|FontName Big|StartCharMetrics 300|");
  FOR i := 1 TO 300 DO
    Add("C -1 ; WX "); AddInt(i + 70000); Add(" ; N g"); AddInt(i);
    Add(" ; B -40000 -1 40000 "); AddInt(i * 1000); Add(" ;|")
  END;
  Add("EndCharMetrics|StartKernData|StartKernPairs 1|KPX g1 g2 -40000|");
  Add("EndKernPairs|EndKernData|EndFontMetrics|");
  reports := 0;
  ok := Get("big.afm", ps, Afm.NewCodes(), a);
  Report(ok & (reports = 0), "big: read");
  Report(ok & (a.nwfont = a.nchars) & (a.nwfont > 300),
    "big: nwfont over 255, whole");
  np := Afm.Find(a, "g300");
  Report(ok & (np # NIL) & (a.width[np.afpos] = 70300)
    & (a.box[np.afpos][0] = -40000) & (a.box[np.afpos][3] = 300000)
    & (a.code[np.afpos] = Afm.NoCode),
    "big: widths and boxes beyond 16 bits, whole; no code is -1");
  np := Afm.Find(a, "g1"); n2 := Afm.Find(a, "g2");
  Report(ok & (np # NIL) & (n2 # NIL)
    & (Afm.Kern(a, np.fival[0], n2.fival[0]) = -40000),
    "big: kerning beyond 16 bits, whole");
  Report(ok & (np.fival[0] > 0) & (Afm.Fitab(a, np.fival[0]) = np.afpos),
    "big: fitab's entries past 255");

  (* devpost converts: 1000000 * 10 * 720 overflows an int in the C *)
  Begin;
  Add("StartFontMetrics 4.1|FontName Wide|StartCharMetrics 2|");
  Add("C 65 ; WX 1000000 ; N A ; B 0 0 1 1 ;|");
  Add("C 66 ; WX -1000000 ; N B ; B 0 0 1 1 ;|");
  Add("EndCharMetrics|EndFontMetrics|");
  ok := Get("wide.afm", post, NIL, a);
  Report(ok & (Width(a, "A") = 100000) & (Width(a, "B") = -100000),
    "devpost: 1000000 units is 100000, not overflowed");
  Report((Afm.Unitconv(a, MAX(INTEGER)) = MAX(INTEGER) DIV 10)
    & (Afm.Unitconv(a, MIN(INTEGER)) = -(MAX(INTEGER) DIV 10)),
    "Unitconv: the ends of an int, worked in 64 bits");
  a.unitsPerEm := 1;
  Report((Afm.Unitconv(a, MAX(INTEGER)) = MAX(INTEGER))
    & (Afm.Unitconv(a, MIN(INTEGER)) = MIN(INTEGER)),
    "Unitconv: held at an int's limits")
END Whole;

(* #2b: a name at the end of its line *)
PROCEDURE NameAtEnd;
  VAR a: Afm.Font; np: Afm.Name; ok: BOOLEAN;
BEGIN
  Begin;
  Add("StartFontMetrics 4.1|FontName End|StartCharMetrics 3|");
  Add("C 65 ; WX 700 ; N A|");
  Add("C 66 ; WX 650 ; N B ;|");
  Add("C 67 ; WX 640 ; B 1 2 3 4 ; N C|");
  Add("EndCharMetrics|EndFontMetrics|");
  reports := 0;
  ok := Get("end.afm", ps, NIL, a);
  Report(ok & (reports = 0) & (Width(a, "A") = 700) & (Width(a, "B") = 650)
    & (Width(a, "C") = 640), "a name ends its line, and the next is read");
  np := Afm.Find(a, "C");
  Report(ok & (np # NIL) & (a.box[np.afpos][3] = 4),
    "a box before the name at the end of its line");

  (* the file ends with the name *)
  Begin;
  Add("StartFontMetrics 4.1|FontName End|StartCharMetrics 1|");
  Add("C 65 ; WX 700 ; N A");
  ok := Get("eof.afm", ps, NIL, a);
  Report(ok & (Width(a, "A") = 700), "a name at the end of the file")
END NameAtEnd;

(* #3a: no StartCharMetrics *)
PROCEDURE NoChars;
  VAR a: Afm.Font; ok: BOOLEAN; i, j: INTEGER;
BEGIN
  Begin;
  Add("StartFontMetrics 4.1|FontName NoChars|StartKernData|");
  Add("StartKernPairs 1|KPX A V -80|EndKernPairs|EndKernData|");
  Add("EndFontMetrics|");
  reports := 0;
  ok := Get("nochars.afm", ps, Afm.NewCodes(), a);
  Report(ok & (reports = 1)
    & (lastReport = 'Missing "StartCharMetrics" in nochars.afm'),
    "no StartCharMetrics: read, with a message");
  Report(ok & (a.width # NIL) & (a.nchars >= 1) & (a.nwfont = a.nchars)
    & (Afm.Find(a, "A") = NIL), "no StartCharMetrics: charlib's characters only");
  i := 0; j := 0;
  WHILE ok & (i < a.fichars) DO
    FOR j := 0 TO a.fichars - 1 DO ok := Afm.Kern(a, i, j) = 0 END;
    INC(i)
  END;
  Report(ok, "no StartCharMetrics: the kerning pairs passed over");
  Report(Afm.Enter(a, "Q") # NIL, "no StartCharMetrics: names can be entered");

  Begin;
  Add("StartFontMetrics 4.1|FontName NoChars|EndFontMetrics|");
  ok := Get("nochars.afm", post, NIL, a);
  Report(ok & (reports = 2) & (a.width # NIL), "no StartCharMetrics, dpost's way")
END NoChars;

(* #4b, #5b: paths *)
PROCEDURE Paths;
  VAR p: ARRAY 32 OF CHAR; e, d: S.String;
BEGIN
  p := "/a b/%41/x"; p[3] := 0E9X; p[4] := 09X;
  e := Afm.EncodePath(p); d := Afm.DecodePath(e^);
  Report(e^ = "/a%20%E9%09%2541/x", "EncodePath encodes %, high bytes and blanks");
  Report(d^ = p, "DecodePath(EncodePath(p)) is p");
  d := Afm.DecodePath("%4a%4A%7e%7E");
  Report(d^ = "JJ~~", "DecodePath decodes A to F as 10 to 15");
  d := Afm.DecodePath("%4%zz%");
  Report(d^ = "%4%zz%", "DecodePath leaves a bad % as it is")
END Paths;

PROCEDURE Otf(a: Afm.Font; b-: ARRAY OF CHAR; n: LONGINT): BOOLEAN;
BEGIN
  INC(otfCalls); a.fontname := S.New("FromOtf");
  RETURN (n = 8) & (b[4] = "x")
END Otf;

(* OpenType and TrueType, by their magic numbers *)
PROCEDURE OpenType;
  VAR a: Afm.Font; ok: BOOLEAN;
BEGIN
  reports := 0;
  Begin; Add("OTTOxxxx");
  ok := Get("f.otf", ps, NIL, a);
  Report(~ok & (reports = 1) & (lastReport = "f.otf is OpenType or TrueType"),
    "OpenType, with no reader: not read, reported");
  Begin; Add("true"); Add("xxxx");
  Report(~Get("f.ttf", ps, NIL, a) & (reports = 2), "TrueType (true)");
  Begin; Add("x"); buf[0] := 0X; buf[1] := 1X; buf[2] := 0X; buf[3] := 0X;
  size := 4;
  Report(~Get("f.ttf", ps, NIL, a) & (reports = 3), "TrueType (0 1 0 0)");
  Afm.otf := Otf; otfCalls := 0;
  Begin; Add("OTTOxxxx");
  ok := Get("f.otf", ps, NIL, a);
  Report(ok & (otfCalls = 1) & (a.fontname^ = "FromOtf") & (reports = 3),
    "OpenType, read by the reader set");
  Afm.otf := NIL;
  (* shorter than a magic number *)
  Begin; Add("OT");
  Report(~Get("short.afm", ps, NIL, a) & (reports = 4)
    & (lastReport = 'Missing "FontName" in short.afm'),
    "a file of 2 bytes: no magic number, no FontName");
  Begin;
  Report(~Get("empty.afm", ps, NIL, a) & (reports = 5), "an empty file")
END OpenType;

(* What else afmdump can't show *)
PROCEDURE Other;
  VAR a: Afm.Font; ok: BOOLEAN;
BEGIN
  reports := 0;
  (* counts: below 0 is 0; above the file's size, the size *)
  Begin;
  Add("StartFontMetrics 4.1|FontName Neg|StartCharMetrics -5|");
  Add("C 65 ; WX 700 ; N A ;|EndCharMetrics|EndFontMetrics|");
  ok := Get("neg.afm", ps, NIL, a);
  Report(ok & (reports = 0) & (Width(a, "A") = MIN(INTEGER)),
    "StartCharMetrics -5: no characters read");
  Begin;
  Add("StartFontMetrics 4.1|FontName Huge|StartCharMetrics 2000000000|");
  Add("C 65 ; WX 700 ; N A ;|EndCharMetrics|EndFontMetrics|");
  ok := Get("huge.afm", ps, NIL, a);
  Report(ok & (Width(a, "A") = 700) & (a.fichars < 1000),
    "StartCharMetrics 2000000000: taken as the file's size");
  (* more characters than the count *)
  Begin;
  Add("StartFontMetrics 4.1|FontName Few|StartCharMetrics 1|");
  Add("C 65 ; WX 700 ; N A ;|C 66 ; WX 650 ; N B ;|EndCharMetrics|");
  Add("EndFontMetrics|");
  ok := Get("few.afm", ps, NIL, a);
  Report(ok & (Width(a, "A") = 700) & (Width(a, "B") = MIN(INTEGER)),
    "StartCharMetrics 1: the second character passed over");
  (* a number on the next line, as strtol finds it *)
  Begin;
  Add("StartFontMetrics 4.1|FontName Next|XHeight|  480|EndFontMetrics|");
  ok := Get("next.afm", ps, NIL, a);
  Report(ok & (a.xheight = 480), "XHeight's number on the next line");
  (* the base name and spec *)
  Begin; Add("StartFontMetrics 4.1|FontName B|EndFontMetrics|");
  ok := Get("dir.x/S1.y.afm", post, NIL, a);
  Report(ok & (a.base^ = "S1.y") & (a.spec = 0), "base: the last part, less .afm");
  ok := Get("x/S.afm", post, NIL, a);
  Report(ok & (a.base^ = "S") & (a.spec = Afm.S), "S is a font of symbols");
  ok := Get("S1", ps, NIL, a);
  Report(ok & (a.base^ = "S1") & (a.spec = Afm.S1 + Afm.Punct),
    "S1, with allpunct")
END Other;

(* The tables RoffOtf fills: gid2tr, features, unitab and unimap *)
PROCEDURE OtfTables;
  VAR a: Afm.Font; codes: Afm.Codes; f, g: Afm.Feature; u: Afm.UniChar;
    nchtab, j: INTEGER;
BEGIN
  codes := Afm.NewCodes();
  a := Afm.New("t.otf", "t.otf", 0, ps, codes);
  Afm.Alloc(a, 4);
  NEW(a.gid2tr, 5);
  Afm.AddChar(a, 65, 0, 0, 600, NIL, S.New("A"), 0, 1);
  Afm.AddChar(a, Afm.NoCode, 128 + 5, 0, 500, NIL, S.New("bullet"), 0, 2);
  Afm.AddChar(a, Afm.NoCode, 0, 0, 400, NIL, S.New("uni2603"), 0, 3);
  Afm.AddChar(a, 32, 0, 0, 250, NIL, S.New("space"), 0, 4);
  Afm.Remap(a);
  nchtab := ps.nnames + 1;
  j := Afm.CodeOf(codes, "uni2603") + Dev.Ascii + nchtab;
  Report((a.gid2tr[1].ch1 = 65) & (a.gid2tr[1].ch2 = 0),
    "gid2tr: an ASCII character");
  Report((a.gid2tr[2].ch1 = 0) & (a.gid2tr[2].ch2 = 133),
    "gid2tr: a troff character");
  Report((a.gid2tr[3].ch1 = j + 32 + nchtab + 128) & (a.gid2tr[3].ch2 = 0),
    "gid2tr: a name Remap places, as troff codes it");
  Report(a.gid2tr[4].ch2 = 32, "gid2tr: space");
  (* features: names to a space, found again, in order *)
  f := Afm.AddFeature(a, "liga");
  g := Afm.AddFeature(a, "smcp extra");
  Report((g.name^ = "smcp") & (Afm.AddFeature(a, "smcp") = g)
    & (Afm.AddFeature(a, "liga") = f) & (a.features = f) & (f.next = g)
    & (g.next = NIL), "AddFeature: to the first space, each once, in order");
  FOR j := 1 TO 20 DO Afm.AddPair(f, j, 100 + j) END;
  Report((f.npairs = 20) & (f.pairs[0].ch1 = 1) & (f.pairs[19].ch2 = 120)
    & (g.npairs = 0), "AddPair: in order, past the first block");
  (* unitab and unimap, with c 0 listed as the C lists it *)
  Afm.AddUnitab(a, 65, 41H);
  Afm.AddUnitab(a, 300, 2603H);
  Afm.AddUnitab(a, 0, 2603H);
  Afm.AddUnitab(a, 301, 10000H);
  Report((a.nunitab = 302) & (Afm.Unicode(a, 65) = 41H)
    & (Afm.Unicode(a, 300) = 2603H) & (Afm.Unicode(a, 0) = 2603H)
    & (Afm.Unicode(a, 301) = 10000H) & (Afm.Unicode(a, 302) = 0)
    & (Afm.Unicode(a, 66) = 0), "unitab");
  u := Afm.UniChars(a, 41H);
  Report((u # NIL) & (u.code = 65) & (u.next = NIL), "unimap: one");
  u := Afm.UniChars(a, 2603H);
  Report((u # NIL) & (u.code = 300) & (u.next # NIL) & (u.next.code = 0)
    & (u.next.next = NIL)
    & (Afm.UniChars(a, 10000H) = NIL) & (Afm.UniChars(a, 42H) = NIL),
    "unimap: in order, to FFFF");
  (* dpost's way keeps neither *)
  a := Afm.New("t.otf", "t.otf", 0, ps, NIL);
  Afm.AddUnitab(a, 65, 41H);
  Report((a.nunitab = 0) & (Afm.UniChars(a, 41H) = NIL),
    "unitab and unimap: troff's only")
END OtfTables;

BEGIN
  failures := 0;
  Afm.report := Count;
  ps := Desc("devps/DESC"); post := Desc("devpost/DESC");
  Whole;
  NameAtEnd;
  NoChars;
  Paths;
  OpenType;
  Other;
  OtfTables;
  IF failures # 0 THEN Out.Int(failures, 0); Out.String(" failed"); Out.Ln END
END RoffAfmTest.
