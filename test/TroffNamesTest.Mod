MODULE TroffNamesTest;
(* Tests of TroffNames against the C: as tools/namedump, the C oracle,
   does with n3.c's _pjw, mapget, mapadd, macname and makerq, it hashes
   and makes fixed names and pseudo-random ones (xorshift64, from a
   small alphabet so that they come again), and prints what each gives.
   Its expected output, TroffNamesTest.expected, is namedump's, made on
   Fedora by tools/mknamedump.

   New code, with no C original: BSD 3-Clause (LICENSE). *)

IMPORT SYSTEM, Out, N := TroffNames;

VAR x: HUGEINT;  (* the generator's state *)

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

(* r MOD m, r taken as unsigned *)
PROCEDURE UMod(r: HUGEINT; m: INTEGER): INTEGER;
BEGIN
  RETURN SHORT((SYSTEM.LSH(r, -1) MOD m * 2 + r MOD 2) MOD m)
END UMod;

(* s, with bytes outside " ".."~" and "\" as \ooo *)
PROCEDURE Put(s-: ARRAY OF CHAR);
  VAR i, c: INTEGER;
BEGIN
  i := 0;
  WHILE (i < LEN(s)) & (s[i] # 0X) DO
    c := ORD(s[i]);
    IF (c >= 20H) & (c <= 7EH) & (c # 5CH) THEN Out.Char(s[i])
    ELSE
      Out.Char("\"); Out.Char(CHR(ORD("0") + c DIV 64));
      Out.Char(CHR(ORD("0") + c DIV 8 MOD 8)); Out.Char(CHR(ORD("0") + c MOD 8))
    END;
    INC(i)
  END
END Put;

PROCEDURE Pjw(s-: ARRAY OF CHAR);
BEGIN
  Out.String("pjw "); Put(s); Out.Char(" "); Out.Int(N.Pjw(s), 0); Out.Ln
END Pjw;

PROCEDURE Make(s-: ARRAY OF CHAR);
BEGIN
  Out.String("make "); Put(s); Out.Char(" "); Out.Int(N.Make(s), 0); Out.Ln
END Make;

PROCEDURE Name(rq: INTEGER);
  VAR s: N.String;
BEGIN
  s := N.Name(rq);
  Out.String("name "); Out.Int(rq, 0); Out.Char(" "); Put(s^); Out.Ln
END Name;

PROCEDURE Find(s-: ARRAY OF CHAR);
BEGIN
  Out.String("find "); Put(s); Out.Char(" "); Out.Int(N.Find(s), 0); Out.Ln
END Find;

PROCEDURE Run;
  CONST alphabet = "abcdeXY._";
  VAR
    high: ARRAY 9 OF CHAR; one: ARRAY 2 OF CHAR; buf: ARRAY 2001 OF CHAR;
    i, j, k, n: INTEGER; h, r: HUGEINT; s: N.String;
BEGIN
  FOR i := 0 TO 7 DO high[i] := CHR(0FFH - i) END; high[8] := 0X;
  one[0] := 80X; one[1] := 0X;
  Pjw(""); Pjw("a"); Pjw("ab"); Pjw("abc"); Pjw("de"); Pjw("xyz");
  Pjw("abcdefghijklmnop"); Pjw(high); Pjw(one); Pjw("ELF hash");
  Pjw("zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz");
  Make("a"); Make("ab"); Make("abc"); Make("de"); Make("xyz");
  Make("abcdefghijklmnop"); Make("ELF hash");
  Make("zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz");
  Make("abc"); Make("xyz");
  Find("abc"); Find("abd");
  FOR i := 1 TO 25 DO Out.String("gen "); Out.Int(N.MakeGen(), 0); Out.Ln END;
  Name(N.MakeGen());
  h := 0;
  FOR i := 0 TO 19999 DO
    r := Next();
    n := 1 + UMod(r, 6);
    FOR j := 0 TO n - 1 DO
      r := SYSTEM.LSH(r, -3);
      buf[j] := alphabet[UMod(r, 9)]
    END;
    buf[n] := 0X;
    k := N.Make(buf);
    h := (h * 31 + k) MOD 100000000H;
    IF i < 200 THEN Make(buf) END
  END;
  Out.String("count "); Out.Int(N.Count(), 0);
  Out.String(" checksum "); Out.Int(h, 0); Out.Ln;
  i := 0;
  WHILE i < N.Count() DO Name(N.MaxRq2 + i); INC(i, 97) END;
  Name(N.MaxRq2 + N.Count() - 1); Name(N.MaxRq2 + N.Count());
  Name(0); Name(ORD("a")); Name(ORD("a") + ORD("b") * 256); Name(0FFFFH);
  Name(8180H); Name(N.MaxRq2 - 1);
  Name(-1);
  N.SetLast("lost");
  Name(-1);
  FOR i := 0 TO 1999 DO buf[i] := "q" END; buf[2000] := 0X;
  N.SetLast(buf);
  s := N.Name(-1);
  Out.String("last "); Out.Int(SHORT(LEN(s^)) - 1, 0); Out.Ln
END Run;

BEGIN
  x := 88172645463325252;
  Run
END TroffNamesTest.
