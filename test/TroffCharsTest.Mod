MODULE TroffCharsTest;
(* Tests of TroffChars against the C: as tools/tchardump, the C
   oracle, does with tdef.h's macros, it makes pseudo-random words
   (xorshift64, shaped so that the codes and flags the predicates test
   come up often), prints the first 300 with what each accessor gives,
   and then a checksum over a million. Its expected output,
   TroffCharsTest.expected, is tchardump's, made on Fedora by
   tools/mktchardump.

   New code, with no C original: BSD 3-Clause (LICENSE). *)

IMPORT SYSTEM, Out, C := TroffChars;

CONST Count = 1000000; Printed = 300;

VAR
  x, h: HUGEINT;  (* the generator's state, and the checksum *)
  codes: ARRAY 8 OF INTEGER;

PROCEDURE Xor(a, b: HUGEINT): HUGEINT;
BEGIN
  RETURN SYSTEM.VAL(HUGEINT,
    SYSTEM.VAL(SYSTEM.SET64, a) / SYSTEM.VAL(SYSTEM.SET64, b))
END Xor;

(* r shifted right by n, as an unsigned word, and masked by m *)
PROCEDURE Field(r: HUGEINT; n: INTEGER; m: HUGEINT): HUGEINT;
BEGIN
  RETURN SYSTEM.VAL(HUGEINT, SYSTEM.VAL(SYSTEM.SET64, SYSTEM.LSH(r, -n))
    * SYSTEM.VAL(SYSTEM.SET64, m))
END Field;

PROCEDURE Next(): HUGEINT;
BEGIN
  x := Xor(x, SYSTEM.LSH(x, 13));
  x := Xor(x, SYSTEM.LSH(x, -7));
  x := Xor(x, SYSTEM.LSH(x, 17));
  RETURN x
END Next;

PROCEDURE Sum(v: HUGEINT);
BEGIN
  h := Xor(SYSTEM.ROT(h, 7), v)
END Sum;

(* w with its bits in m cleared, and those of v set *)
PROCEDURE Put(w, m, v: HUGEINT): HUGEINT;
BEGIN
  RETURN SYSTEM.VAL(HUGEINT, SYSTEM.VAL(SYSTEM.SET64, w)
    - SYSTEM.VAL(SYSTEM.SET64, m) + SYSTEM.VAL(SYSTEM.SET64, v))
END Put;

PROCEDURE Hex(v: HUGEINT);
  VAR i, d: INTEGER;
BEGIN
  FOR i := 60 TO 0 BY -4 DO
    d := SHORT(Field(v, i, 15));
    IF d < 10 THEN Out.Char(CHR(ORD("0") + d))
    ELSE Out.Char(CHR(ORD("a") + d - 10))
    END
  END
END Hex;

(* the predicates' results, one bit each, the first the highest *)
PROCEDURE Flags(w: HUGEINT): HUGEINT;
  VAR f: HUGEINT;

  PROCEDURE Add(b: BOOLEAN);
  BEGIN
    f := f * 2;
    IF b THEN INC(f) END
  END Add;

BEGIN
  f := 0;
  Add(C.IsMot(w)); Add(C.IsVMot(w)); Add(C.IsNMot(w)); Add(C.IsZbit(w));
  Add(C.IsBlbit(w)); Add(C.IsCopy(w)); Add(C.IsAdjSpc(w));
  Add(C.IsAdjMot(w)); Add(C.IsTrans(w)); Add(C.IsLig(w));
  Add(C.IsTail(w)); Add(C.IsSentSp(w)); Add(C.IsDi(w)); Add(C.IsChar(w));
  Add(C.IsXFunc(w, 6));
  RETURN f
END Flags;

PROCEDURE One(print: BOOLEAN);
  VAR r, w, flags: HUGEINT; n, i: INTEGER; v: ARRAY 11 OF HUGEINT;
BEGIN
  r := Next(); w := Next();
  CASE SHORT(Field(r, 0, 7)) OF
  | 0:
  | 1: w := Put(w, 3FFFFFH, Field(r, 8, 7FH))
  | 2: w := Put(w, 3FFFFFH, codes[SHORT(Field(r, 8, 7))])
  | 3: w := C.With(w, C.ZBit)
  | 4: w := C.Without(C.Without(w, C.ZBit), C.Mot)
  | 5: w := C.With(Put(w, 3FFFFFH, Field(r, 8, 1FFFFFH)), C.Mot)
  | 6: w := Field(w, 0, 0FFH)
  | 7: w := C.With(Put(w, 3FFFFFH, 0AH), C.TailBit)
  END;
  n := SHORT(Field(r, 20, 0FFFFFFFH));
  v[0] := w;
  v[1] := C.Sbits(w);
  v[2] := C.Fbits(w);
  v[3] := C.Sfbits(w);
  v[4] := C.Cbits(w);
  v[5] := C.AbsMot(w);
  v[6] := C.SetSbits(w, Field(r, 16, 0FFFFFFH));
  v[7] := C.SetFbits(w, Field(r, 40, 1FFH));
  v[8] := C.SetSfbits(w, Field(r, 20, 7FFFFFFFH));
  v[9] := C.SetCbits(w, Field(r, 3, 3FFFFFH));
  v[10] := C.SAbsMot(n);
  flags := Flags(w);
  FOR i := 0 TO 10 DO Sum(v[i]) END;
  Sum(flags);
  IF print THEN
    Hex(v[0]);
    FOR i := 1 TO 4 DO Out.Char(" "); Out.Int(v[i], 0) END;
    Out.Char(" ");
    FOR i := 14 TO 0 BY -1 DO Out.Char(CHR(ORD("0") + Field(flags, i, 1))) END;
    Out.Char(" "); Out.Int(v[5], 0);
    FOR i := 6 TO 9 DO Out.Char(" "); Hex(v[i]) END;
    Out.Char(" "); Out.Int(n, 0); Out.Char(" "); Hex(v[10]); Out.Ln
  END
END One;

PROCEDURE Run;
  VAR i: LONGINT;
BEGIN
  x := 88172645463325252; h := 0;
  codes[0] := C.Filler; codes[1] := 0AH; codes[2] := C.XFunc;
  codes[3] := 0; codes[4] := 80H; codes[5] := 1FFFFFH; codes[6] := 7FH;
  codes[7] := ORD(" ");
  FOR i := 0 TO Count - 1 DO One(i < Printed) END;
  Out.String("checksum "); Hex(h); Out.Ln
END Run;

BEGIN
  Run
END TroffCharsTest.
