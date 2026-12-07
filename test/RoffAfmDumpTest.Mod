MODULE RoffAfmDumpTest;
(* Tests of RoffAfm against the C: it prints AFM fonts as tools/afmdump,
   the C oracle, prints them, and names itself "afmdump" for the
   messages. Its expected output and messages, RoffAfmDumpTest.expected
   and .errors, are afmdump's, made on atla by tools/mkafmdump, which
   runs afmdump (troff's way) and afmdump-dpost (dpost's) as this runs
   them, in the same order. RoffAfmTest checks what RoffAfm does
   differently from the C.

   It runs in build/test, and reads the build tree's data
   (../lib/poroff) and the fonts in test/afm (../../test/afm).

   New code, with no C original: BSD 3-Clause (LICENSE). *)

IMPORT Out, RoffDiag, RoffInput, UnixErrors, Afm := RoffAfm,
  Dev := RoffDev, S := RoffStrings;

CONST
  Data = "../lib/poroff/doctools/font/";
  Tests = "../../test/afm/";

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
    Str("psmaxcode "); Int(codes.max); Ln
  END;
  IF ~full THEN
    Out.String("lines "); Out.Int(lines, 0);
    Out.String(" hash "); Out.Int(hash, 0); Out.Ln
  END
END File;

(* As afmdump (afmdump-dpost if ~troff) begins with desc *)
PROCEDURE Run(desc: ARRAY OF CHAR; troff: BOOLEAN);
  VAR p: S.String;
BEGIN
  p := S.Concat(Data, desc);
  dev := Dev.ReadDesc(p^);
  IF troff THEN codes := Afm.NewCodes() ELSE codes := NIL END;
  Out.String("device "); Out.String(p^);
  Out.String(" nchtab "); Out.Int(dev.nnames + 1, 0); Out.Ln
END Run;

(* the device's font name.afm, in Data/dev *)
PROCEDURE Font(dir, name: ARRAY OF CHAR; spec: INTEGER; f: BOOLEAN);
  VAR p, q: S.String;
BEGIN
  p := S.Concat3(Data, dir, "/"); q := S.Concat3(p^, name, ".afm");
  File(q^, spec, f)
END Font;

PROCEDURE Test(name: ARRAY OF CHAR; spec: INTEGER; f: BOOLEAN);
  VAR p: S.String;
BEGIN
  p := S.Concat(Tests, name); File(p^, spec, f)
END Test;

(* Every one of devps's AFM fonts, R in full if f *)
PROCEDURE All(f: BOOLEAN);
BEGIN
  Font("devps", "R", 0, f);
  Font("devps", "I", 0, FALSE); Font("devps", "B", 0, FALSE);
  Font("devps", "BI", 0, FALSE); Font("devps", "H", 0, FALSE);
  Font("devps", "HI", 0, FALSE); Font("devps", "HB", 0, FALSE);
  Font("devps", "HX", 0, FALSE); Font("devps", "CW", 0, FALSE);
  Font("devps", "CI", 0, FALSE); Font("devps", "CB", 0, FALSE);
  Font("devps", "CX", 0, FALSE); Font("devps", "S", 0, FALSE);
  Font("devps", "S1", 0, FALSE); Font("devps", "ZD", 0, FALSE)
END All;

(* The fonts in test/afm *)
PROCEDURE Tested;
BEGIN
  Test("odd.afm", 0, TRUE);
  Test("odd.afm", 15, TRUE);
  Test("kern.afm", 0, TRUE);
  Test("crlf.afm", 0, TRUE);
  Test("S.afm", 0, TRUE);
  Test("nofont.afm", 0, TRUE);
  Test("none.afm", 0, TRUE)
END Tested;

BEGIN
  RoffDiag.SetName("afmdump");
  Run("devps/DESC", TRUE);
  All(TRUE);
  Font("devps", "R", 15, FALSE); Font("devps", "S", 3, FALSE);
  Font("devps", "ZD", 1032, FALSE);
  Tested;
  Run("devpost/DESC", TRUE);
  All(FALSE);
  Tested;
  Run("devps/DESC", FALSE);
  All(FALSE);
  Font("devps", "S", 3, FALSE);
  Tested;
  Run("devpost/DESC", FALSE);
  All(FALSE);
  Tested
END RoffAfmDumpTest.
