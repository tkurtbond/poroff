MODULE RoffReals;
(* RoffReals: a real number as C's printf writes it with "%g", which
   dpost uses for sizes and scales (a float, which C passes as a double),
   or with "%f", which troff's .wswarn uses for its ratios; and
   strtod's reading of a number, which dpost and troff's .psbb use.

   %g writes the value to 6 significant digits, rounded from its exact
   binary value to the nearest, a tie to the even digit, as glibc does;
   in the style of %e ("1.5e+07", "1e-05") if the exponent is less than
   -4 or 6 or more, else of %f ("12.5", "0.0001"); with trailing zeros,
   and a point with none after it, left out.

   A negative zero is "-0" and a NaN with its sign bit set "-nan", as
   glibc writes them.

   New code, with no C original: BSD 3-Clause (LICENSE). *)

IMPORT SYSTEM, Strings;

CONST
  Precision = 6;
  Two52 = 4503599627370496.0;  (* 2^52 *)
  Two53 = 9007199254740992.0;
  (* more than the most decimal digits m * 5^1126 (the least subnormal,
     m = 2^52) or m * 2^971 has, m < 2^53 *)
  MaxDigits = 1000;
  MaxPrec* = 1100;  (* the most digits Format writes after the point *)

TYPE
  Digits = ARRAY MaxDigits OF INTEGER;  (* little-endian, base 10 *)

PROCEDURE Append(VAR s: ARRAY OF CHAR; VAR i: LONGINT; ch: CHAR);
BEGIN
  IF i < LEN(s) - 1 THEN s[i] := ch; INC(i); s[i] := 0X END
END Append;

PROCEDURE AppendString(VAR s: ARRAY OF CHAR; VAR i: LONGINT; t-: ARRAY OF CHAR);
  VAR j: LONGINT;
BEGIN
  j := 0;
  WHILE t[j] # 0X DO Append(s, i, t[j]); INC(j) END
END AppendString;

(* x, finite and more than 0, exactly in decimal: the digits
   d[0 .. len-1], frac of them after the point.

   The product m * 5^k or m * 2^k is made in limbs of nine decimal
   digits, multiplied by up to 5^13 or 2^30 at a step, and spread into
   digits at the end: a digit at a time and a 5 at a time, it was nearly
   all of pic's time on a graph of grap's (PLAN.md, Phase 14.2). *)
PROCEDURE Exact(x: LONGREAL; VAR d: Digits; VAR len, frac: INTEGER);
  CONST
    Base = 1000000000;  (* 10^9: a limb's digits *)
    MaxLimbs = MaxDigits DIV 9 + 2;
  VAR
    e, k, step, n, i, j: INTEGER; m, mult, v, carry: HUGEINT;
    limb: ARRAY MaxLimbs OF HUGEINT;  (* little-endian, base 10^9 *)
BEGIN
  (* x = m * 2^e exactly, 2^52 <= m < 2^53: halving and doubling are
     exact for these x *)
  e := 0;
  WHILE x >= Two53 DO x := x / 2; INC(e) END;
  WHILE x < Two52 DO x := x * 2; DEC(e) END;
  m := ENTIER(x);

  (* m * 2^-k is m * 5^k / 10^k *)
  n := 0;
  REPEAT limb[n] := m MOD Base; m := m DIV Base; INC(n) UNTIL m = 0;
  IF e >= 0 THEN frac := 0; k := e ELSE frac := -e; k := -e END;
  WHILE k > 0 DO
    (* a limb times mult, plus a carry, stays below 2^63: 10^9 * 5^13
       and 10^9 * 2^30 are both under 1.3 * 10^18 *)
    IF e >= 0 THEN
      step := 30; IF k < step THEN step := k END;
      mult := 1; FOR i := 1 TO step DO mult := mult * 2 END
    ELSE
      step := 13; IF k < step THEN step := k END;
      mult := 1; FOR i := 1 TO step DO mult := mult * 5 END
    END;
    carry := 0;
    FOR i := 0 TO n - 1 DO
      v := limb[i] * mult + carry; limb[i] := v MOD Base; carry := v DIV Base
    END;
    WHILE carry > 0 DO limb[n] := carry MOD Base; carry := carry DIV Base; INC(n) END;
    DEC(k, step)
  END;

  len := 0;
  FOR i := 0 TO n - 1 DO
    v := limb[i];
    FOR j := 1 TO 9 DO d[len] := SHORT(v MOD 10); v := v DIV 10; INC(len) END
  END;
  (* the top limb's leading zeros are no digits *)
  WHILE (len > 1) & (d[len - 1] = 0) DO DEC(len) END
END Exact;

(* the sign, and the words for a NaN and an infinity, as glibc writes
   them; TRUE if x is one of those, written whole *)
PROCEDURE Special(VAR x: LONGREAL; VAR s: ARRAY OF CHAR; VAR i: LONGINT): BOOLEAN;
BEGIN
  i := 0; s[0] := 0X;
  (* the sign bit, for -0 and -nan too *)
  IF SYSTEM.VAL(HUGEINT, x) < 0 THEN Append(s, i, "-"); x := -x END;
  IF x # x THEN AppendString(s, i, "nan"); RETURN TRUE END;
  IF x > MAX(LONGREAL) THEN AppendString(s, i, "inf"); RETURN TRUE END;
  RETURN FALSE
END Special;

(* x stored as a double and read back. On 32-bit x86 poc's reals are
   the x87's, whose registers keep a product or quotient with 64 bits
   of mantissa, not a double's 53, until it is stored, and at -opt 1
   and up a result may never be. Where the C truncates such a result,
   that can decide it: 8757 * (2800 / 8757) is 2799.99... in doubles,
   as the C has it on every host where its doubles are SSE's, but 2800
   in the x87. poc makes SYSTEM.PUT and GET volatile, so the store
   can't be left out, inlined or not (polout's LoutLibc.Double does
   the same in C). *)
PROCEDURE Double*(x: LONGREAL): LONGREAL;
VAR v: LONGREAL;
BEGIN
  SYSTEM.PUT(SYSTEM.ADR(v), x);
  SYSTEM.GET(SYSTEM.ADR(v), x);
  RETURN x
END Double;

(* x stored as a float and read back, as Double does for a double:
   eqn reckons its sizes and heights in C floats, each operation
   rounded to 24 bits where the floats are SSE's, but in the x87 kept
   to 64 until stored *)
PROCEDURE Single*(x: REAL): REAL;
VAR v: REAL;
BEGIN
  SYSTEM.PUT(SYSTEM.ADR(v), x);
  SYSTEM.GET(SYSTEM.ADR(v), x);
  RETURN x
END Single;

(* x as "%g" writes it, in s *)
PROCEDURE G*(x: LONGREAL; VAR s: ARRAY OF CHAR);
  VAR i: LONGINT; d: Digits; len, e, frac, top, k, exp, ndig: INTEGER;
    up, rest: BOOLEAN; kept: ARRAY Precision + 1 OF INTEGER;
BEGIN
  IF Special(x, s, i) THEN RETURN END;
  IF x = 0 THEN Append(s, i, "0"); RETURN END;
  Exact(x, d, len, frac);

  (* the first Precision digits, rounded to the nearest, a tie to even *)
  top := len - 1; exp := top - frac;
  FOR k := 0 TO Precision - 1 DO
    IF top - k >= 0 THEN kept[k] := d[top - k] ELSE kept[k] := 0 END
  END;
  k := top - Precision;  (* the first digit dropped *)
  IF k < 0 THEN up := FALSE
  ELSE
    rest := FALSE;
    FOR e := 0 TO k - 1 DO IF d[e] # 0 THEN rest := TRUE END END;
    up := (d[k] > 5) OR (d[k] = 5) & (rest OR ODD(kept[Precision - 1]))
  END;
  IF up THEN
    k := Precision - 1;
    WHILE (k >= 0) & (kept[k] = 9) DO kept[k] := 0; DEC(k) END;
    IF k >= 0 THEN INC(kept[k])
    ELSE  (* 999999 became 1000000 *)
      kept[0] := 1; INC(exp)
    END
  END;
  ndig := Precision;
  WHILE (ndig > 1) & (kept[ndig - 1] = 0) DO DEC(ndig) END;

  IF (exp < -4) OR (exp >= Precision) THEN
    Append(s, i, CHR(ORD("0") + kept[0]));
    IF ndig > 1 THEN
      Append(s, i, ".");
      FOR k := 1 TO ndig - 1 DO Append(s, i, CHR(ORD("0") + kept[k])) END
    END;
    Append(s, i, "e");
    IF exp < 0 THEN Append(s, i, "-"); exp := -exp ELSE Append(s, i, "+") END;
    IF exp >= 100 THEN Append(s, i, CHR(ORD("0") + exp DIV 100)) END;
    Append(s, i, CHR(ORD("0") + exp DIV 10 MOD 10));
    Append(s, i, CHR(ORD("0") + exp MOD 10))
  ELSIF exp < 0 THEN
    Append(s, i, "0"); Append(s, i, ".");
    FOR k := 1 TO -exp - 1 DO Append(s, i, "0") END;
    FOR k := 0 TO ndig - 1 DO Append(s, i, CHR(ORD("0") + kept[k])) END
  ELSE
    FOR k := 0 TO exp DO
      IF k < ndig THEN Append(s, i, CHR(ORD("0") + kept[k]))
      ELSE Append(s, i, "0")
      END
    END;
    IF ndig > exp + 1 THEN
      Append(s, i, ".");
      FOR k := exp + 1 TO ndig - 1 DO Append(s, i, CHR(ORD("0") + kept[k])) END
    END
  END
END G;

(* x as "%f" writes it, in s: Precision digits after the point,
   rounded from its exact value to the nearest, a tie to the even
   digit, as glibc does *)
PROCEDURE F*(x: LONGREAL; VAR s: ARRAY OF CHAR);
  VAR i: LONGINT; d: Digits; len, frac, k, low: INTEGER; up, rest: BOOLEAN;
BEGIN
  IF Special(x, s, i) THEN RETURN END;
  (* less than 1e-7 is 0.000000, and its digits wouldn't fit *)
  IF x < 1.0D-7 THEN len := 1; frac := 0; d[0] := 0
  ELSE Exact(x, d, len, frac)
  END;
  (* d[low] the last digit kept: zeros up to the point and past it,
     and one more for a carry *)
  low := frac - Precision;
  WHILE len <= frac + 1 DO d[len] := 0; INC(len) END;
  IF low > 0 THEN
    rest := FALSE;
    FOR k := 0 TO low - 2 DO IF d[k] # 0 THEN rest := TRUE END END;
    up := (d[low - 1] > 5) OR (d[low - 1] = 5) & (rest OR ODD(d[low]));
    IF up THEN
      k := low;
      WHILE d[k] = 9 DO d[k] := 0; INC(k) END;
      INC(d[k]);
      IF k = len THEN INC(len) END
    END
  END;
  WHILE (len > frac + 1) & (d[len - 1] = 0) DO DEC(len) END;
  FOR k := len - 1 TO frac BY -1 DO Append(s, i, CHR(ORD("0") + d[k])) END;
  Append(s, i, ".");
  FOR k := frac - 1 TO frac - Precision BY -1 DO
    IF k >= 0 THEN Append(s, i, CHR(ORD("0") + d[k])) ELSE Append(s, i, "0") END
  END
END F;

(* x as printf writes it with "%.<prec>e", "%.<prec>f" or "%.<prec>g"
   (conv "e", "f" or "g"), and with the "#" flag if alt, in s: the
   sign if negative ("-0", "-nan" too), the digits rounded from x's
   exact value to the nearest, a tie to the even digit, as glibc
   rounds them; no padding. A precision below 0 is 6, as printf's
   with none; above MaxPrec, MaxPrec, the zeros after it left out. pic
   writes its numbers so (pltroff.c's "%.3f", sprintf's formats).
   Lower case: the caller makes "%E" and the like with CAP. *)
PROCEDURE Format*(x: LONGREAL; conv: CHAR; prec: INTEGER; alt: BOOLEAN;
  VAR s: ARRAY OF CHAR);
  VAR i: LONGINT; d: Digits; len, frac, top, exp, lo, hi, n, k: INTEGER;
    out: ARRAY 2 * MaxPrec + 400 OF INTEGER; g: BOOLEAN;

  (* the digit of x at 10^e *)
  PROCEDURE Digit(e: INTEGER): INTEGER;
  BEGIN
    e := e + frac;
    IF (e >= 0) & (e < len) THEN RETURN d[e] ELSE RETURN 0 END
  END Digit;

  (* the digits of x at 10^hi down to 10^lo into out[0 .. hi-lo],
     rounded at 10^lo; TRUE if the rounding carried past 10^hi, all of
     out then 0 *)
  PROCEDURE Round(): BOOLEAN;
    VAR k, m: INTEGER; up, rest: BOOLEAN;
  BEGIN
    n := hi - lo + 1;
    FOR k := 0 TO n - 1 DO out[k] := Digit(hi - k) END;
    m := lo - 1 + frac;  (* the first digit dropped, as an index of d *)
    IF m < 0 THEN RETURN FALSE END;
    rest := FALSE;
    FOR k := 0 TO m - 1 DO IF (k < len) & (d[k] # 0) THEN rest := TRUE END END;
    up := (Digit(lo - 1) > 5) OR (Digit(lo - 1) = 5) & (rest OR ODD(out[n - 1]));
    IF ~up THEN RETURN FALSE END;
    k := n - 1;
    WHILE (k >= 0) & (out[k] = 9) DO out[k] := 0; DEC(k) END;
    IF k >= 0 THEN INC(out[k]); RETURN FALSE END;
    RETURN TRUE
  END Round;

  PROCEDURE Put(k: INTEGER);
  BEGIN
    Append(s, i, CHR(ORD("0") + out[k]))
  END Put;

  (* the exponent's part, "e+05" *)
  PROCEDURE Exponent(e: INTEGER);
  BEGIN
    Append(s, i, "e");
    IF e < 0 THEN Append(s, i, "-"); e := -e ELSE Append(s, i, "+") END;
    IF e >= 100 THEN Append(s, i, CHR(ORD("0") + e DIV 100)) END;
    Append(s, i, CHR(ORD("0") + e DIV 10 MOD 10));
    Append(s, i, CHR(ORD("0") + e MOD 10))
  END Exponent;

BEGIN
  IF Special(x, s, i) THEN RETURN END;
  IF prec < 0 THEN prec := 6 ELSIF prec > MaxPrec THEN prec := MaxPrec END;
  IF x = 0 THEN len := 1; frac := 0; d[0] := 0
  ELSE Exact(x, d, len, frac)
  END;
  top := len - 1 - frac;  (* x's first digit is at 10^top *)
  g := conv = "g";
  IF g THEN
    (* prec significant digits, in the style of %e if the exponent
       they have is below -4 or prec or more, else of %f *)
    IF prec = 0 THEN prec := 1 END;
    exp := top; hi := top; lo := top - prec + 1;
    IF Round() THEN INC(exp); out[0] := 1 END;
    IF (exp < -4) OR (exp >= prec) THEN conv := "e" ELSE conv := "f" END;
    IF ~alt THEN  (* trailing zeros left out *)
      WHILE (n > 1) & (out[n - 1] = 0) & ((conv = "e") OR (n > exp + 1)) DO DEC(n) END
    END;
    IF conv = "e" THEN
      Put(0);
      IF (n > 1) OR alt THEN Append(s, i, ".") END;
      FOR k := 1 TO n - 1 DO Put(k) END;
      Exponent(exp)
    ELSIF exp < 0 THEN
      Append(s, i, "0");
      Append(s, i, ".");
      FOR k := 1 TO -exp - 1 DO Append(s, i, "0") END;
      FOR k := 0 TO n - 1 DO Put(k) END
    ELSE
      FOR k := 0 TO exp DO Put(k) END;
      IF (n > exp + 1) OR alt THEN Append(s, i, ".") END;
      FOR k := exp + 1 TO n - 1 DO Put(k) END
    END
  ELSIF conv = "e" THEN
    exp := top; hi := top; lo := top - prec;
    IF Round() THEN INC(exp); out[0] := 1 END;
    Put(0);
    IF (prec > 0) OR alt THEN Append(s, i, ".") END;
    FOR k := 1 TO n - 1 DO Put(k) END;
    Exponent(exp)
  ELSE
    IF top > 0 THEN hi := top ELSE hi := 0 END;
    lo := -prec;
    IF Round() THEN Append(s, i, "1") END;
    FOR k := 0 TO hi DO Put(k) END;
    IF (prec > 0) OR alt THEN Append(s, i, ".") END;
    FOR k := hi + 1 TO n - 1 DO Put(k) END
  END
END Format;

(* strtod's double at s[i], i left after it, or unchanged if there is
   none: blanks, a sign, then digits with a point and an exponent (if
   digits follow its "e"), a hexadecimal one, with "0x", a point and a
   "p" exponent, or "inf", "infinity" or "nan", with "(...)", in any
   case. A decimal numeral of more than 500 bytes is 0. *)
PROCEDURE Strtod*(s-: ARRAY OF CHAR; VAR i: LONGINT): LONGREAL;
  VAR j, k, m, n, e, digits: LONGINT; neg, sticky, point: BOOLEAN; x: LONGREAL;
    bits, r, pow: HUGEINT; shift: LONGINT; buf: ARRAY 512 OF CHAR;

  (* ch's value as a hex digit, or -1 *)
  PROCEDURE Hex(ch: CHAR): INTEGER;
  BEGIN
    IF (ch >= "0") & (ch <= "9") THEN RETURN ORD(ch) - ORD("0")
    ELSIF (CAP(ch) >= "A") & (CAP(ch) <= "F") THEN RETURN ORD(CAP(ch)) - ORD("A") + 10
    ELSE RETURN -1
    END
  END Hex;

  (* whether s[j ..] begins with word, in any case *)
  PROCEDURE Word(word-: ARRAY OF CHAR): BOOLEAN;
    VAR m: LONGINT;
  BEGIN
    m := 0;
    WHILE (word[m] # 0X) & (CAP(s[j + m]) = word[m]) DO INC(m) END;
    RETURN word[m] = 0X
  END Word;

BEGIN
  j := i;
  WHILE (s[j] = " ") OR (s[j] >= 09X) & (s[j] <= 0DX) DO INC(j) END;
  neg := s[j] = "-";
  IF (s[j] = "-") OR (s[j] = "+") THEN INC(j) END;
  IF Word("INFINITY") OR Word("INF") THEN
    IF Word("INFINITY") THEN i := j + 8 ELSE i := j + 3 END;
    x := MAX(LONGREAL) * 2
  ELSIF Word("NAN") THEN
    i := j + 3; bits := 7FF8000000000000H; x := SYSTEM.VAL(LONGREAL, bits);
    (* glibc also takes "nan(" letters, digits and "_" ")" *)
    IF s[i] = "(" THEN
      k := i + 1;
      WHILE (CAP(s[k]) >= "A") & (CAP(s[k]) <= "Z") OR (s[k] >= "0") & (s[k] <= "9")
          OR (s[k] = "_") DO
        INC(k)
      END;
      IF s[k] = ")" THEN i := k + 1 END
    END
  ELSIF (s[j] = "0") & (CAP(s[j + 1]) = "X")
      & ((Hex(s[j + 2]) >= 0) OR (s[j + 2] = ".") & (Hex(s[j + 3]) >= 0)) THEN
    (* a hex float, its mantissa's first 60 bits in bits, with a sticky
       last bit for any digit past them, so rounding it to a double
       rounds once, as strtod does *)
    k := j + 2; bits := 0; n := 0; sticky := FALSE; point := FALSE;
    LOOP
      IF Hex(s[k]) >= 0 THEN
        IF bits < 1000000000000000H THEN
          bits := bits * 16 + Hex(s[k]);
          IF point THEN DEC(n, 4) END
        ELSE
          IF Hex(s[k]) # 0 THEN sticky := TRUE END;
          IF ~point THEN INC(n, 4) END
        END
      ELSIF (s[k] = ".") & ~point THEN point := TRUE
      ELSE EXIT
      END;
      INC(k)
    END;
    IF sticky THEN bits := bits + 1 - bits MOD 2 END;
    (* rounded here to a double's 53 bits, to the nearest, ties to
       even, so that converting it is exact: on 32-bit x86 the x87 can
       keep all of the conversion's bits, past a double's, until a
       later rounding (Phase 6.3, chunk 6) *)
    shift := 0; pow := 1;
    WHILE bits DIV pow >= 20000000000000H DO pow := pow * 2; INC(shift) END;
    IF shift > 0 THEN
      r := bits MOD pow; bits := bits DIV pow;
      IF (r > pow DIV 2) OR (r = pow DIV 2) & ODD(bits) THEN INC(bits) END;
      INC(n, shift)
    END;
    IF (CAP(s[k]) = "P") THEN
      m := k + 1;
      IF (s[m] = "-") OR (s[m] = "+") THEN INC(m) END;
      IF (s[m] >= "0") & (s[m] <= "9") THEN
        e := 0;
        WHILE (s[m] >= "0") & (s[m] <= "9") DO
          IF e < 100000 THEN e := e * 10 + ORD(s[m]) - ORD("0") END;
          INC(m)
        END;
        IF s[k + 1] = "-" THEN e := -e END;
        INC(n, e); k := m
      END
    END;
    i := k; x := bits;
    IF x # 0 THEN
      WHILE (n > 0) & (x <= MAX(LONGREAL)) DO x := x * 2; DEC(n) END;
      WHILE (n < 0) & (x # 0) DO x := x / 2; INC(n) END
    END
  ELSE
    k := j; digits := 0;
    WHILE (s[k] >= "0") & (s[k] <= "9") DO INC(k); INC(digits) END;
    IF s[k] = "." THEN
      INC(k);
      WHILE (s[k] >= "0") & (s[k] <= "9") DO INC(k); INC(digits) END
    END;
    IF digits = 0 THEN RETURN 0 END;
    IF (s[k] = "e") OR (s[k] = "E") THEN
      n := k + 1;
      IF (s[n] = "-") OR (s[n] = "+") THEN INC(n) END;
      IF (s[n] >= "0") & (s[n] <= "9") THEN
        k := n;
        WHILE (s[k] >= "0") & (s[k] <= "9") DO INC(k) END
      END
    END;
    i := k;
    IF k - j > 500 THEN x := 0
    ELSE
      FOR n := j TO k - 1 DO buf[n - j] := s[n] END;
      buf[k - j] := 0X;
      Strings.StrToLongReal(buf, x)
    END
  END;
  IF neg THEN x := -x END;
  RETURN x
END Strtod;

END RoffReals.
