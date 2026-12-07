MODULE RoffDevDumpTest;
(* Tests of RoffDev against the C: it prints devices as tools/devdump,
   the C oracle, prints them, and names itself "devdump" for the
   messages, which devdump prints as troff does. Its expected output and
   messages, RoffDevDumpTest.expected and .errors, are devdump's, made
   on atla by tools/mkdevdump. RoffDevTest checks what RoffDev does
   differently from the C.

   It runs in build/test, and reads the build tree's data
   (../lib/poroff) and the devices in test/dev (../../test/dev).

   New code, with no C original: BSD 3-Clause (LICENSE). *)

IMPORT Out, RoffDiag, Dev := RoffDev, S := RoffStrings;

CONST
  Data = "../lib/poroff/doctools/font/";
  Tests = "../../test/dev/";

VAR
  hash: HUGEINT;

PROCEDURE Mix(v: HUGEINT);
BEGIN
  hash := (hash * 31 + v) MOD 100000000H
END Mix;

PROCEDURE Line(name: ARRAY OF CHAR; v: HUGEINT);
BEGIN
  Out.String(name); Out.Char(" "); Out.Int(v, 0); Out.Ln
END Line;

PROCEDURE Flag(name: ARRAY OF CHAR; b: BOOLEAN);
BEGIN
  IF b THEN Line(name, 1) ELSE Line(name, 0) END
END Flag;

(* a's entry i, or 0 past its end, & 0377 as devdump prints it *)
PROCEDURE At(a: Dev.Ints; i: LONGINT): HUGEINT;
BEGIN
  IF i < LEN(a^) THEN RETURN a[i] MOD 256 ELSE RETURN 0 END
END At;

PROCEDURE TableHash(a: Dev.Ints; n: LONGINT): HUGEINT;
  VAR i: LONGINT;
BEGIN
  hash := 0;
  FOR i := 0 TO n - 1 DO Mix(At(a, i)) END;
  RETURN hash
END TableHash;

PROCEDURE PrintDevice(path: ARRAY OF CHAR; d: Dev.Device);
  VAR i, j: LONGINT;
BEGIN
  Out.String("device "); Out.String(path); Out.Ln;
  Line("res", d.res); Line("hor", d.hor); Line("vert", d.vert);
  Line("unitwidth", d.unitwidth); Line("nfonts", d.nfonts);
  Line("sizescale", d.sizescale); Flag("anysize", d.anysize);
  Flag("allpunct", d.allpunct); Flag("afmfonts", d.afmfonts);
  Line("paperwidth", d.paperwidth); Line("paperlength", d.paperlength);
  Line("biggestfont", d.biggestfont); Line("spare2", d.spare2);
  Flag("lc_ctype", d.lcCtype); Line("encoding", d.encoding);
  Out.String("sizes "); Out.Int(d.nsizes, 0); Out.Char(":");
  FOR i := 0 TO d.nsizes - 1 DO Out.Char(" "); Out.Int(d.sizes[i], 0) END;
  Out.Ln;
  hash := 0;
  FOR i := 0 TO d.nnames - 1 DO
    j := 0;
    WHILE d.names[i][j] # 0X DO Mix(ORD(d.names[i][j])); INC(j) END;
    Mix(0)
  END;
  Out.String("charset "); Out.Int(d.nnames, 0);
  Out.String(" hash "); Out.Int(hash, 0); Out.Ln
END PrintDevice;

PROCEDURE PrintFont(what: ARRAY OF CHAR; d: Dev.Device; f: Dev.Font;
    full: BOOLEAN);
  VAR nw, i: LONGINT; j: HUGEINT; set: INTEGER;
BEGIN
  nw := f.nwfont MOD 256;
  set := 0;
  FOR i := Dev.LFF TO Dev.LFFL DO
    IF i IN f.ligatures THEN INC(set, SHORT(ASH(1, i))) END
  END;
  Out.String("font "); Out.String(what); Out.Ln;
  Out.String("name "); Out.String(f.name^); Out.Ln;
  Out.String("intname "); Out.String(f.intname^); Out.Ln;
  Flag("special", f.special); Line("ligatures", set); Line("nwfont", nw);
  Out.String("hash ");
  Out.Int(TableHash(f.width, nw), 0); Out.Char(" ");
  Out.Int(TableHash(f.kern, nw), 0); Out.Char(" ");
  Out.Int(TableHash(f.code, nw), 0); Out.Char(" ");
  Out.Int(TableHash(f.fitab, Dev.Ascii + d.nnames), 0); Out.Ln;
  IF full THEN
    FOR i := 0 TO nw - 1 DO
      Out.String("width "); Out.Int(i, 0); Out.Char(" ");
      Out.Int(At(f.width, i), 0); Out.Char(" ");
      Out.Int(At(f.kern, i), 0); Out.Char(" ");
      Out.Int(At(f.code, i), 0); Out.Ln
    END;
    FOR i := 0 TO Dev.Ascii + d.nnames - 1 DO
      j := At(f.fitab, i);
      IF j # 0 THEN
        Out.String("fitab ");
        IF i < Dev.Ascii THEN Out.Char(CHR(i + 32))
        ELSE Out.String(d.names[i - Dev.Ascii]^)
        END;
        Out.Char(" "); Out.Int(j, 0); Out.Ln
      END
    END
  END
END PrintFont;

PROCEDURE IntToString(n: INTEGER; VAR s: ARRAY OF CHAR);
  VAR d: ARRAY 16 OF CHAR; i, j: INTEGER;
BEGIN
  i := 0;
  REPEAT d[i] := CHR(ORD("0") + n MOD 10); n := n DIV 10; INC(i) UNTIL n = 0;
  j := 0;
  WHILE i > 0 DO DEC(i); s[j] := d[i]; INC(j) END;
  s[j] := 0X
END IntToString;

(* As devdump DESC full...: full is a set of positions *)
PROCEDURE Dump(dir, name: ARRAY OF CHAR; full: SET);
  VAR d: Dev.Device; i: INTEGER; pos: ARRAY 16 OF CHAR; path: S.String;
BEGIN
  path := S.Concat(dir, name);
  d := Dev.ReadDesc(path^);
  IF d = NIL THEN Out.String("readdesc failed"); Out.Ln; RETURN END;
  PrintDevice(path^, d);
  FOR i := 0 TO d.nfonts - 1 DO
    pos[0] := 0X; IntToString(i + 1, pos);
    PrintFont(pos, d, d.fonts[i], (i + 1) IN full)
  END
END Dump;

(* As devdump -f DESC fonts..., all in Tests *)
PROCEDURE DumpFonts(desc: ARRAY OF CHAR; fonts: ARRAY OF ARRAY OF CHAR);
  VAR d: Dev.Device; f: Dev.Font; i: LONGINT; path: S.String;
BEGIN
  path := S.Concat(Tests, desc);
  d := Dev.ReadDesc(path^);
  IF d = NIL THEN Out.String("readdesc failed"); Out.Ln; RETURN END;
  PrintDevice(path^, d);
  FOR i := 0 TO LEN(fonts) - 1 DO
    path := S.Concat(Tests, fonts[i]);
    f := Dev.ReadFont(path^, d, TRUE);
    IF f = NIL THEN
      Out.String("readfont "); Out.String(path^); Out.String(" failed");
      Out.Ln
    ELSE
      PrintFont(path^, d, f, TRUE)
    END
  END
END DumpFonts;

VAR fonts: ARRAY 2, 32 OF CHAR;

BEGIN
  RoffDiag.SetName("devdump");
  Dump(Data, "devpost/DESC", {1, 10});
  Dump(Data, "devps/DESC", {1});
  Dump(Data, "devpslow/DESC", {});
  Dump(Data, "devpsmed/DESC", {});
  Dump(Data, "devhtml/DESC", {1});
  Dump(Tests, "devt/DESC", {1, 2, 3});
  fonts[0] := "devt/R"; fonts[1] := "devt/S";
  DumpFonts("devt/DESC", fonts);
  Dump(Tests, "devm/DESC", {});
  Dump(Tests, "none/DESC", {});
END RoffDevDumpTest.
