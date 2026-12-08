MODULE TroffInputUtf8Test;
(* Tests of TroffInput's decoding of a file's bytes: Utf8 and Filter,
   as Getch0 uses them. It makes the sequences tools/utf8dump.c makes
   and prints what comes of each the way it does, so its expected
   output is utf8dump's (tools/mkutf8dump), which is what troff's
   getch0 does with them through glibc's mbrtowc in C.UTF-8, apart
   from the stale twc that getch0 tests, fixed (decision 11).

   For each byte: " E<octal>" for illseq's bad sequence (its first
   byte), " W<hex>" for a character above 7FH, " C<hex>" for a
   character kept, " I<octal>" for the message of a byte ifilt changes
   or 7FH, and " D" for one dropped (0, 7FH and IMP, as troff drops
   them when it is neither raw nor starting).

   Part of poroff's tests: BSD 3-Clause (LICENSE). *)

IMPORT SYSTEM, Out, I := TroffInput;

CONST
  Digits = "0123456789ABCDEF";

VAR
  line: ARRAY 4096 OF CHAR;
  len: INTEGER;
  h: LONGINT;
  dec: I.Utf8State;
  set: ARRAY 34 OF INTEGER;
  lead: ARRAY 10 OF INTEGER;
  follow: ARRAY 9 OF INTEGER;

PROCEDURE Put(s-: ARRAY OF CHAR);
VAR k: INTEGER;
BEGIN
  k := 0;
  WHILE s[k] # 0X DO line[len] := s[k]; INC(len); INC(k) END;
  line[len] := 0X
END Put;

PROCEDURE PutC(c: CHAR);
BEGIN
  line[len] := c; INC(len); line[len] := 0X
END PutC;

(* n in base b, at least min digits *)
PROCEDURE PutN(n: LONGINT; b, min: INTEGER);
VAR d: ARRAY 24 OF CHAR; k: INTEGER;
BEGIN
  k := 0;
  REPEAT d[k] := Digits[SHORT(n MOD b)]; n := n DIV b; INC(k)
  UNTIL (n = 0) & (k >= min);
  WHILE k > 0 DO DEC(k); PutC(d[k]) END
END PutN;

(* What getch0 does with the byte b *)
PROCEDURE Byte(b: INTEGER);
VAR k, wc, i: INTEGER; ignored: BOOLEAN;
BEGIN
  k := I.Utf8(dec, b, wc);
  IF k = I.Utf8More THEN RETURN END;
  IF k = I.Utf8Wide THEN Put(" W"); PutN(wc, 16, 1); RETURN END;
  IF k = I.Utf8Bad THEN Put(" E"); PutN(wc, 8, 1) END;
  i := b MOD 80H;
  IF (i >= 20H) & (i < 7FH) THEN Put(" C"); PutN(i, 16, 1); RETURN END;
  i := I.Filter(i, ignored);
  IF ignored THEN Put(" I"); PutN(b MOD 80H, 8, 1) END;
  IF (i = 0) OR (i = 7FH) OR (i = 4) THEN Put(" D")
  ELSE Put(" C"); PutN(i, 16, 1)
  END
END Byte;

(* FNV-1a, 32 bits, over c *)
PROCEDURE Mix(c: INTEGER);
VAR lo: INTEGER;
BEGIN
  lo := SHORT(h MOD 256);
  h := h - lo + SYSTEM.VAL(INTEGER, SYSTEM.VAL(SET, lo) / SYSTEM.VAL(SET, c));
  h := h * 16777619 MOD 100000000H
END Mix;

PROCEDURE Sum;
VAR k: INTEGER;
BEGIN
  FOR k := 0 TO len - 1 DO Mix(ORD(line[k])) END;
  Mix(0AH)
END Sum;

(* the sequence s of n bytes, and a newline *)
PROCEDURE Seq(s-: ARRAY OF INTEGER; n: INTEGER; print: BOOLEAN);
VAR k: INTEGER;
BEGIN
  len := 0; line[0] := 0X;
  FOR k := 0 TO n - 1 DO
    IF k > 0 THEN PutC(".") END;
    PutN(s[k], 16, 2)
  END;
  PutC(":");
  I.ResetUtf8(dec);
  FOR k := 0 TO n - 1 DO Byte(s[k]) END;
  Byte(0AH);
  IF print THEN Out.String(line); Out.Ln ELSE Sum END
END Seq;

PROCEDURE Hex8(n: LONGINT);
BEGIN
  len := 0; PutN(n, 16, 8); Out.String(line)
END Hex8;

PROCEDURE Hex2(n: INTEGER);
BEGIN
  len := 0; PutN(n, 16, 2); Out.String(line)
END Hex2;

PROCEDURE Fill(VAR a: ARRAY OF INTEGER; s-: ARRAY OF CHAR);
VAR k, j, v: INTEGER;
BEGIN
  k := 0; j := 0;
  WHILE s[j] # 0X DO
    v := 0;
    WHILE (s[j] # " ") & (s[j] # 0X) DO
      IF s[j] <= "9" THEN v := v * 16 + ORD(s[j]) - ORD("0")
      ELSE v := v * 16 + ORD(s[j]) - ORD("A") + 10
      END;
      INC(j)
    END;
    a[k] := v; INC(k);
    IF s[j] = " " THEN INC(j) END
  END;
  ASSERT(k = LEN(a))
END Fill;

PROCEDURE Run;
VAR s: ARRAY 6 OF INTEGER; a, b, c, d, e: INTEGER;
BEGIN
  FOR a := 0 TO LEN(set) - 1 DO s[0] := set[a]; Seq(s, 1, TRUE) END;
  FOR a := 0 TO LEN(set) - 1 DO
    FOR b := 0 TO LEN(set) - 1 DO
      s[0] := set[a]; s[1] := set[b]; Seq(s, 2, TRUE)
    END
  END;
  FOR a := 0 TO LEN(set) - 1 DO
    h := 811C9DC5H;
    FOR b := 0 TO LEN(set) - 1 DO
      FOR c := 0 TO LEN(set) - 1 DO
        s[0] := set[a]; s[1] := set[b]; s[2] := set[c]; Seq(s, 3, FALSE)
      END
    END;
    Out.String("3 "); Hex2(set[a]); Out.String(" "); Hex8(h); Out.Ln
  END;
  FOR a := 0 TO LEN(lead) - 1 DO
    FOR b := 0 TO LEN(follow) - 1 DO
      h := 811C9DC5H;
      FOR c := 0 TO LEN(follow) - 1 DO
        FOR d := 0 TO LEN(follow) - 1 DO
          s[0] := lead[a]; s[1] := follow[b]; s[2] := follow[c];
          s[3] := follow[d];
          Seq(s, 4, FALSE);
          FOR e := 0 TO LEN(follow) - 1 DO
            s[4] := follow[e]; Seq(s, 5, FALSE)
          END
        END
      END;
      Out.String("45 "); Hex2(lead[a]); Out.String(" "); Hex2(follow[b]);
      Out.String(" "); Hex8(h); Out.Ln
    END
  END
END Run;

BEGIN
  Fill(set, "0 1 4 9 B 1F 20 41 7E 7F 80 8F 90 9F A0 BF C0 C1 C2 DF E0 E1 ED EF F0 F4 F5 F7 F8 FB FC FD FE FF");
  Fill(lead, "E0 ED F0 F4 F5 F7 F8 FB FC FD");
  Fill(follow, "A 41 80 8F 90 9F A0 BF C3");
  Run
END TroffInputUtf8Test.
