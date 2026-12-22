MODULE TroffRegsTest;
(* Tests of TroffRegs against the C: as tools/regdump, the C oracle,
   does with n4.c's register table and formats, it makes, finds,
   aliases and removes registers, at the top and in two macros' local
   tables, by pseudo-random operations (xorshift64), and formats fixed
   and pseudo-random numbers, printing what each gives and checksums of
   it all, with the differences the user chose in the formats (regdump's
   pfnumb). Its expected output, TroffRegsTest.expected, is regdump's,
   made on Fedora by tools/mkregdump.

   New code, with no C original: BSD 3-Clause (LICENSE). *)

IMPORT SYSTEM, Out, RoffDiag, C := TroffChars, R := TroffRegs;

CONST MaxRq2 = 65536;

VAR
  x, h: HUGEINT;  (* the generator's state, and the checksum *)
  out: ARRAY 4000 OF CHAR; outn: INTEGER;  (* the line being made *)
  la, lb, cur: R.Table;  (* two macros' tables, and the one being read *)
  names: ARRAY 48 OF INTEGER;
  buf: ARRAY 17 OF C.Tchar; bufn: INTEGER;  (* wrc's numbuf *)

PROCEDURE Xor(a, b: HUGEINT): HUGEINT;
BEGIN
  RETURN SYSTEM.VAL(HUGEINT,
    SYSTEM.VAL(SYSTEM.SET64, a) / SYSTEM.VAL(SYSTEM.SET64, b))
END Xor;

PROCEDURE Next(): HUGEINT;
BEGIN
  x := Xor(x, SYSTEM.LSH(x, 13));
  x := Xor(x, SYSTEM.LSH(x, -7));
  x := Xor(x, SYSTEM.LSH(x, 17));
  RETURN x
END Next;

(* r shifted right by n, unsigned, MOD m *)
PROCEDURE Field(r: HUGEINT; n, m: INTEGER): INTEGER;
BEGIN
  IF n = 0 THEN
    RETURN SHORT((SYSTEM.LSH(r, -1) MOD m * 2 + r MOD 2) MOD m)
  ELSE
    RETURN SHORT(SYSTEM.LSH(r, -n) MOD m)
  END
END Field;

PROCEDURE Add(s-: ARRAY OF CHAR);
  VAR i: INTEGER;
BEGIN
  i := 0;
  WHILE (i < LEN(s)) & (s[i] # 0X) DO out[outn] := s[i]; INC(outn); INC(i) END
END Add;

(* n in decimal, as %lld *)
PROCEDURE AddN(n: HUGEINT);
  VAR d: ARRAY 24 OF CHAR; i: INTEGER; q, r: HUGEINT;
BEGIN
  IF n < 0 THEN Add("-") ELSE n := -n END;
  i := 0;
  REPEAT
    q := n DIV 10; r := n - q * 10;
    IF r # 0 THEN INC(q); r := 10 - r END;
    d[i] := CHR(ORD("0") + SHORT(SHORT(r))); INC(i); n := q
  UNTIL n = 0;
  WHILE i > 0 DO DEC(i); out[outn] := d[i]; INC(outn) END
END AddN;

(* n in hex, unsigned, as %llx *)
PROCEDURE AddHex(n: HUGEINT);
  VAR i, d: INTEGER; started: BOOLEAN;
BEGIN
  started := FALSE;
  FOR i := 60 TO 0 BY -4 DO
    d := SHORT(SYSTEM.LSH(n, -i) MOD 16);
    IF (d # 0) OR started OR (i = 0) THEN
      started := TRUE;
      IF d < 10 THEN out[outn] := CHR(ORD("0") + d)
      ELSE out[outn] := CHR(ORD("a") + d - 10)
      END;
      INC(outn)
    END
  END
END AddHex;

(* ends a line: into the checksum, and out if print *)
PROCEDURE End(print: BOOLEAN);
  VAR i: INTEGER;
BEGIN
  FOR i := 0 TO outn - 1 DO h := (h * 31 + ORD(out[i])) MOD 100000000H END;
  out[outn] := 0X;
  IF print THEN Out.String(out); Out.Ln END;
  outn := 0
END End;

PROCEDURE Frame(): R.Table;
BEGIN
  RETURN cur
END Frame;

PROCEDURE Ref(p: R.Reg);
BEGIN
  IF p = NIL THEN Add(" -")
  ELSIF p.table = R.numtab THEN Add(" g"); AddN(p.slot)
  ELSIF p.table = la THEN Add(" l"); AddN(p.slot)
  ELSIF p.table = lb THEN Add(" m"); AddN(p.slot)
  ELSE Add(" ?")
  END
END Ref;

PROCEDURE Table;
  VAR i, n, op, ro, a, f, k: INTEGER; r: HUGEINT; p, q: R.Reg;
BEGIN
  FOR i := 0 TO 24 DO
    names[i] := C.Pair(ORD("a") + i MOD 5, ORD("a") + i DIV 5)
  END;
  FOR i := 25 TO 39 DO names[i] := MaxRq2 + (i - 25) * 128 END;
  names[40] := ORD("%"); names[41] := C.Pair(ORD("n"), ORD("l"));
  names[42] := C.Pair(ORD("$"), ORD("$")); names[43] := C.Pair(ORD("c"), ORD("."));
  names[44] := 0; names[45] := -2; names[46] := ORD("a");
  names[47] := MaxRq2 + 1;
  FOR i := 0 TO 19999 DO
    r := Next();
    op := Field(r, 0, 10);
    n := names[Field(r, 8, 48)];
    AddN(i); Add(" op"); AddN(op); Add(" "); AddN(n);
    CASE op OF
    | 0, 1, 2: Ref(R.FindR(n))
    | 3: Ref(R.UsedR(n))
    | 4:
      a := Field(r, 16, 3); f := Field(r, 20, 3) - 1;
      p := R.Find(n, FALSE, a, f, ro);
      Ref(p); Add(" "); AddN(ro)
    | 5:  (* as caserr removes one *)
      p := R.Find(n, FALSE, 0, -1, ro);
      Ref(p);
      IF p # NIL THEN
        R.Unhash(p);
        IF p.nlink > 0 THEN DEC(p.nlink) END;
        IF p.nlink = 0 THEN R.Clear(p) ELSE p.r := -1 END
      END
    | 6:  (* an alias, in the table of what it names *)
      q := R.FindR(names[Field(r, 16, 48)]);
      Ref(q);
      p := R.FindR(n);
      Ref(p);
      IF (q # NIL) & (p # NIL) & (p.table = q.table) & (p # q) THEN
        R.Link(p, q)
      END
    | 7:  (* an alias of a built-in *)
      p := R.FindR(n);
      Ref(p);
      IF p # NIL THEN p.aln := -1 - Field(r, 16, 5) END
    | 8:
      k := Field(r, 16, 3);
      IF k = 0 THEN cur := NIL ELSIF k = 1 THEN cur := la ELSE cur := lb END;
      Add(" "); AddN(k)
    | 9:  (* a register made by a macro *)
      Ref(R.Find(n, FALSE, 1, 1, ro))
    END;
    Add(" "); AddN(R.numtab.n); Add(" "); AddN(la.n); Add(" "); AddN(lb.n);
    Add(" "); AddN(R.Free());
    End(i < 400)
  END;
  Out.String("table checksum "); Out.Int(h, 0); Out.Ln
END Table;

PROCEDURE Unlimited(c: C.Tchar): INTEGER;
BEGIN
  IF (c > 20H) & (c < 7FH) THEN out[outn] := CHR(SHORT(c)); INC(outn)
  ELSE Add("<"); AddHex(c); Add(">")
  END;
  RETURN 1
END Unlimited;

(* wrc: into numbuf, up to 16 *)
PROCEDURE Wrc(c: C.Tchar): INTEGER;
BEGIN
  IF bufn >= 16 THEN RETURN 0 END;
  buf[bufn] := c; INC(bufn);
  RETURN 1
END Wrc;

PROCEDURE Format(v, form: INTEGER; bits: C.Tchar; print: BOOLEAN);
  VAR n, i: INTEGER;
BEGIN
  AddN(v); Add(" "); AddN(form); Add(" "); AddN(bits); Add(" ");
  n := R.Format(v, form, bits, Unlimited);
  Add(" "); AddN(n); Add(" ");
  bufn := 0;
  n := R.Format(v, form, bits, Wrc);
  buf[bufn] := 0;
  AddN(n);
  i := 0;
  WHILE buf[i] # 0 DO Add(" "); AddN(buf[i]); INC(i) END;
  End(print)
END Format;

(* v % m, as C's: the sign of v *)
PROCEDURE CRem(v, m: INTEGER): INTEGER;
BEGIN
  IF v < 0 THEN RETURN -SHORT((-LONG(v)) MOD m) ELSE RETURN v MOD m END
END CRem;

PROCEDURE Formats;
  VAR
    forms: ARRAY 13 OF INTEGER; values: ARRAY 39 OF INTEGER;
    bitses: ARRAY 3 OF C.Tchar;
    i, j, k, v, form: INTEGER; r: HUGEINT;
BEGIN
  forms[0] := 0; forms[1] := 1; forms[2] := 2; forms[3] := 3; forms[4] := 5;
  forms[5] := 16; forms[6] := 20; forms[7] := ORD("1"); forms[8] := ORD("i");
  forms[9] := ORD("I"); forms[10] := ORD("a"); forms[11] := ORD("A");
  forms[12] := ORD("b");
  values[0] := 0; values[1] := 1; values[2] := -1; values[3] := 9;
  values[4] := 10; values[5] := 26; values[6] := 27; values[7] := 52;
  values[8] := 53; values[9] := 702; values[10] := 703; values[11] := 4;
  values[12] := 5; values[13] := 8; values[14] := 14; values[15] := 40;
  values[16] := 49; values[17] := 90; values[18] := 99; values[19] := 400;
  values[20] := 900; values[21] := 1999; values[22] := 3999;
  values[23] := 4000; values[24] := 9999; values[25] := 10000;
  values[26] := 39999; values[27] := -39999; values[28] := 123456789;
  values[29] := 2147483647; values[30] := -2147483647;
  values[31] := 1000000000; values[32] := 40000; values[33] := 49999;
  values[34] := 50000; values[35] := 99999; values[36] := 100000;
  values[37] := -100000; values[38] := MIN(INTEGER);
  bitses[0] := 0;
  bitses[1] := SYSTEM.LSH(SYSTEM.VAL(HUGEINT, 5), 22)
    + SYSTEM.LSH(SYSTEM.VAL(HUGEINT, 3), 32);
  bitses[2] := MIN(HUGEINT);
  h := 0;
  FOR i := 0 TO LEN(values) - 1 DO
    FOR j := 0 TO LEN(forms) - 1 DO
      v := values[i];
      FOR k := 0 TO 2 DO
        Format(v, forms[j], bitses[k], (k = 0) OR (i < 3) & (j < 3))
      END
    END
  END;
  FOR i := 0 TO 99999 DO
    r := Next();
    form := forms[Field(r, 0, 13)];
    v := SYSTEM.VAL(INTEGER, SHORT(SYSTEM.LSH(r, -16) MOD 100000000H));
    IF (form = ORD("i")) OR (form = ORD("I")) THEN v := CRem(v, 40000)
    ELSIF ODD(SYSTEM.LSH(r, -60)) THEN v := CRem(v, 1000)
    END;
    Format(v, form, bitses[Field(r, 8, 3)], FALSE)
  END;
  Out.String("formats checksum "); Out.Int(h, 0); Out.Ln
END Formats;

BEGIN
  RoffDiag.SetName("troff");
  x := 88172645463325252; h := 0; outn := 0;
  la := R.NewTable(); lb := R.NewTable(); cur := NIL;
  R.frame := Frame;
  Table;
  Formats
END TroffRegsTest.
