MODULE RoffOtfDumpTest;
(* Tests of RoffOtf against the C: it prints OpenType and TrueType
   fonts as tools/afmdump built with otf.c, the C oracle, prints them,
   and names itself "afmdump" for the messages. Its expected output and
   messages, RoffOtfDumpTest.expected and .errors, are the oracle's,
   made on Fedora by tools/mkotfdump, which runs afmdump-otf (troff's
   way) and afmdump-otf-dpost (dpost's) over every font in test/otf, in
   full, in the order of their names, as this runs them. RoffOtfTest
   checks what RoffOtf does differently from the C, and what the oracle
   can't show.

   It runs in build/test, and reads the build tree's data
   (../share/poroff) and the fonts in test/otf (../../test/otf), made by
   tools/mkotftests.

   New code, with no C original: BSD 3-Clause (LICENSE). *)

IMPORT Out, RoffDiag, RoffInput, UnixErrors, Afm := RoffAfm,
  Dev := RoffDev, S := RoffStrings, RoffOtf;

CONST
  Data = "../share/poroff/font/";
  Tests = "../../test/otf/";

TYPE
  Buffer = POINTER TO ARRAY OF CHAR;

VAR
  dev: Dev.Device;  (* this run's *)
  codes: Afm.Codes;  (* this run's, troff's; NIL for dpost's way *)
  full: BOOLEAN;  (* to print the next font in full *)
  hash: HUGEINT;  (* of the lines not printed *)
  lines: INTEGER;
  line: ARRAY 1024 OF CHAR;  (* the line being made *)
  len: INTEGER;

PROCEDURE Str(s-: ARRAY OF CHAR);
  VAR i: LONGINT;
BEGIN
  i := 0;
  WHILE (i < LEN(s)) & (s[i] # 0X) DO line[len] := s[i]; INC(len); INC(i) END
END Str;

PROCEDURE Int(n: HUGEINT);
  VAR d: ARRAY 24 OF CHAR; i: INTEGER;
BEGIN
  IF n < 0 THEN line[len] := "-"; INC(len); n := -n END;
  i := 0;
  REPEAT d[i] := CHR(ORD("0") + SHORT(SHORT(n MOD 10))); n := n DIV 10; INC(i)
  UNTIL n = 0;
  WHILE i > 0 DO DEC(i); line[len] := d[i]; INC(len) END
END Int;

PROCEDURE Sp;
BEGIN
  line[len] := " "; INC(len)
END Sp;

(* a code, or "-" for none *)
PROCEDURE Code(c: INTEGER);
BEGIN
  IF c = Afm.NoCode THEN Str("-") ELSE Int(c) END
END Code;

(* prints the line made, or adds it to the hash, as afmdump's line *)
PROCEDURE Ln;
  VAR i: INTEGER;
BEGIN
  line[len] := 0X;
  IF full THEN
    Out.String(line); Out.Ln
  ELSE
    FOR i := 0 TO len - 1 DO hash := (hash * 31 + ORD(line[i])) MOD 100000000H END;
    hash := (hash * 31 + 10) MOD 100000000H;
    INC(lines)
  END;
  len := 0
END Ln;

(* The file at path, with a 0X after it, as troff reads it; NIL if it
   can't be read *)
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

(* As afmdump-otf prints what otf.c adds: the features, in the order
   made, and unitab and unimap: otfextra *)
PROCEDURE Extra(a: Afm.Font);
  VAR f: Afm.Feature; i: INTEGER; u: Afm.UniChar;
BEGIN
  f := a.features;
  WHILE f # NIL DO
    Str("feature "); Str(f.name^); Sp; Int(f.npairs); Ln;
    FOR i := 0 TO f.npairs - 1 DO
      Str("subst "); Int(f.pairs[i].ch1); Sp; Int(f.pairs[i].ch2); Ln
    END;
    f := f.next
  END;
  FOR i := 0 TO a.nunitab - 1 DO
    IF Afm.Unicode(a, i) # 0 THEN
      Str("unitab "); Int(i); Sp; Int(Afm.Unicode(a, i)); Ln
    END
  END;
  FOR i := 0 TO 65535 DO
    u := Afm.UniChars(a, i);
    IF u # NIL THEN
      Str("unimap "); Int(i);
      WHILE u # NIL DO Sp; Int(u.code); u := u.next END;
      Ln
    END
  END
END Extra;

(* As afmdump does with -s spec, and with -f if f, before path *)
PROCEDURE File(path: ARRAY OF CHAR; spec: INTEGER; f: BOOLEAN);
  VAR a: Afm.Font; b: Buffer; size: LONGINT; np: Afm.Name; i, j, k, sp,
    set: INTEGER;
BEGIN
  Out.String("afm "); Out.String(path); Out.Ln;
  b := ReadFile(path, size);
  IF b = NIL THEN Out.String("can't open"); Out.Ln; RETURN END;
  a := Afm.New(path, path, spec, dev, codes);
  IF ~Afm.Get(a, b^, size) THEN Out.String("afmget failed"); Out.Ln; RETURN END;
  full := f; hash := 0; lines := 0; len := 0;
  Str("fontname "); Str(a.fontname^); Ln;
  IF a.type # Afm.Afm THEN Str("type "); Int(a.type); Ln END;
  set := 0;
  FOR i := Dev.LFF TO Dev.LFFL DO
    IF i IN a.ligatures THEN INC(set, SHORT(ASH(1, i))) END
  END;
  Str("spec "); Int(a.spec); Str(" nchars "); Int(a.nchars);
  Str(" fichars "); Int(a.fichars);
  Str(" nwfont "); Int(a.nwfont MOD 256);  (* as the C keeps it *)
  Str(" ligfont "); Int(set); Ln;
  np := Afm.Find(a, "space");
  IF (np # NIL) & (np.afpos # 0) THEN sp := a.width[np.afpos]
  ELSE sp := a.width[0]
  END;
  Str("xheight "); Int(a.xheight); Str(" capheight "); Int(a.capheight);
  Str(" ascender "); Int(a.ascender); Str(" descender "); Int(a.descender);
  Str(" fixed "); IF a.fixedPitch THEN Int(1) ELSE Int(0) END;
  Str(" space "); Int(sp); Ln;
  FOR i := 0 TO a.nchars - 1 DO
    Str("char "); Int(i); Sp; Int(a.width[i]); Sp; Int(a.kern[i]); Sp;
    Code(a.code[i]); Sp;
    IF a.box[i] # NIL THEN
      FOR k := 0 TO 3 DO Int(a.box[i][k]); Sp END
    ELSE
      Str("- ")
    END;
    IF a.names[i] # NIL THEN Str(a.names[i]^) ELSE Str("-") END;
    Ln
  END;
  FOR i := 0 TO a.fichars - 1 DO
    IF Afm.Fitab(a, i) # 0 THEN
      Str("fitab "); Int(i); Sp; Int(Afm.Fitab(a, i)); Ln
    END
  END;
  FOR i := 1 TO a.nchars - 1 DO
    IF a.names[i] # NIL THEN
      np := Afm.Find(a, a.names[i]^);
      Str("name "); Str(a.names[i]^); Sp; Int(np.afpos); Sp;
      Code(np.fival[0]); Sp; Code(np.fival[1]); Ln
    END
  END;
  IF codes # NIL THEN
    (* the C has no pairs of kerning 0 *)
    FOR i := 0 TO a.fichars - 1 DO
      FOR j := 0 TO a.fichars - 1 DO
        k := Afm.Kern(a, i, j);
        IF k # 0 THEN
          Str("kern "); Int(i); Sp; Int(j); Sp; Int(k); Ln
        END
      END
    END;
    Str("psmaxcode "); Int(codes.max); Ln;
    IF a.type # Afm.Afm THEN Extra(a) END
  END;
  IF ~full THEN
    Out.String("lines "); Out.Int(lines, 0);
    Out.String(" hash "); Out.Int(hash, 0); Out.Ln
  END
END File;

(* As afmdump-otf (afmdump-otf-dpost if ~troff) begins with desc *)
PROCEDURE Run(desc: ARRAY OF CHAR; troff: BOOLEAN);
  VAR p: S.String;
BEGIN
  p := S.Concat(Data, desc);
  dev := Dev.ReadDesc(p^);
  IF troff THEN codes := Afm.NewCodes() ELSE codes := NIL END;
  Out.String("device "); Out.String(p^);
  Out.String(" nchtab "); Out.Int(dev.nnames + 1, 0); Out.Ln
END Run;

PROCEDURE Test(name: ARRAY OF CHAR);
  VAR p: S.String;
BEGIN
  p := S.Concat(Tests, name); File(p^, 0, TRUE)
END Test;

(* The fonts in test/otf, in the order of their names in the C locale,
   as mkotfdump lists them *)
PROCEDURE Tested;
BEGIN
  Test("cff.otf"); Test("cff2048.otf"); Test("cffb0255.otf");
  Test("cffb031.otf"); Test("cffcid.otf"); Test("cffcs0.otf");
  Test("cffcs1.otf"); Test("cffcs2.otf"); Test("cffcsfmt200.otf");
  Test("cffcsfmt3.otf"); Test("cffcsneg.otf"); Test("cffcstrneg.otf");
  Test("cffexpert.otf"); Test("cfffixed.otf"); Test("cffhmtx.otf");
  Test("cffhmtx0.otf"); Test("cffhmtx2.otf"); Test("cffhmtxbig.otf");
  Test("cffhmtxnohhea.otf"); Test("cffnibd.otf");
  Test("cffnochars.otf"); Test("cffnocstr.otf"); Test("cffnohdr.otf");
  Test("cffnohmtx.otf"); Test("cffnoindex.otf");
  Test("cffnoindexoff.otf"); Test("cffnotop.otf");
  Test("cffoffsize0.otf"); Test("cffoffsize5.otf"); Test("cffreal.otf");
  Test("cffrealdots.otf"); Test("cffreale.otf");
  Test("cffreallong.otf"); Test("cffrealminus.otf");
  Test("cffstrdec.otf"); Test("cffsubset.otf"); Test("cfftwo.otf");
  Test("cffv2.otf"); Test("dircut.ttf"); Test("e2.ttf");
  Test("headtwice.otf"); Test("headv2.ttf"); Test("laygpos.otf");
  Test("laygpos.ttf"); Test("laygsub.ttf"); Test("laygsub11.ttf");
  Test("layindex.ttf"); Test("laykern.otf"); Test("laykern.ttf"); Test("laykerncut.ttf");
  Test("laykerngpos.ttf"); Test("laykerngpos1.ttf");
  Test("laykernmore.ttf"); Test("laykernv1.ttf"); Test("layliga.ttf");
  Test("layliga2.ttf"); Test("layliganeg.ttf"); Test("layscript0.ttf");
  Test("laysubst.ttf");
  Test("laywrap.ttf"); Test("nocff.otf");
  Test("nohead.otf"); Test("nomaxp.ttf"); Test("nopost.ttf");
  Test("post4.ttf"); Test("postneg.ttf"); Test("short.ttf");
  Test("toolarge.ttf"); Test("truenohead.ttf"); Test("ttf10.ttf");
  Test("ttf10fixed.ttf"); Test("ttf10glyfcut.ttf");
  Test("ttf10hmtx.ttf"); Test("ttf10loc1.ttf");
  Test("ttf10locacut.ttf"); Test("ttf10many.ttf");
  Test("ttf10nobox.ttf"); Test("ttf10nohmtx.ttf"); Test("ttf20.ttf");
  Test("ttf20big.ttf"); Test("ttf20cut.ttf"); Test("ttf20short.ttf");
  Test("ttf25.ttf"); Test("ttf25big.ttf"); Test("ttf30.ttf");
  Test("ttf30c12.ttf"); Test("ttf30c12clamp.ttf");
  Test("ttf30cmapsmall.ttf");
  Test("ttf30cmapv1.ttf"); Test("ttf30empty.ttf");
  Test("ttf30fmt6.ttf"); Test("ttf30nocmap.ttf");
  Test("ttf30nosub.ttf"); Test("ttf30p0.ttf"); Test("ttf30plat0.ttf");
  Test("ttf30zero.ttf")
END Tested;

BEGIN
  RoffDiag.SetName("afmdump");
  Run("devps/DESC", TRUE);
  Tested;
  Run("devps/DESC", FALSE);
  Tested
END RoffOtfDumpTest.
