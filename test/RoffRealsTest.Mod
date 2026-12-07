MODULE RoffRealsTest;
(* Tests of RoffReals: what glibc's printf("%g") writes for each value
   (made by a C program on atla, 2026-12-07).

   New code, with no C original: BSD 3-Clause (LICENSE). *)

IMPORT SYSTEM, Out, RoffReals, S := RoffStrings;

VAR failures: INTEGER;

PROCEDURE Check(x: LONGREAL; want: ARRAY OF CHAR);
  VAR s: ARRAY 64 OF CHAR;
BEGIN
  RoffReals.G(x, s);
  IF S.Equal(s, want) THEN Out.String("ok   - ")
  ELSE Out.String("FAIL - "); INC(failures)
  END;
  Out.String(want);
  IF ~S.Equal(s, want) THEN Out.String(" (got "); Out.String(s); Out.String(")") END;
  Out.Ln
END Check;

PROCEDURE CheckReal(x: REAL; want: ARRAY OF CHAR);
BEGIN
  Check(x, want)
END CheckReal;

PROCEDURE Specials;
  VAR zero, inf, nan, minusnan: LONGREAL; bits: HUGEINT;
BEGIN
  zero := 0; inf := MAX(LONGREAL) * 2;
  (* the quiet NaNs, made from their bits: inf - inf's sign differs
     between x86 and arm64 *)
  bits := 7FF8000000000000H; nan := SYSTEM.VAL(LONGREAL, bits);
  bits := MIN(HUGEINT) + 7FF8000000000000H;
  minusnan := SYSTEM.VAL(LONGREAL, bits);
  Check(-zero, "-0");
  Check(inf, "inf");
  Check(-inf, "-inf");
  Check(nan, "nan");
  Check(minusnan, "-nan")
END Specials;

BEGIN
  failures := 0;
  Specials;
  Check(0, "0");
  Check(1, "1");
  Check(10.5, "10.5");
  Check(0.5, "0.5");
  Check(2.5, "2.5");
  Check(123456, "123456");
  Check(1234567, "1.23457e+06");
  Check(999999.5, "1e+06");
  Check(9999995, "1e+07");
  Check(0.0001, "0.0001");
  Check(0.00001234, "1.234e-05");
  Check(1.0E-5, "1e-05");
  Check(100000, "100000");
  Check(1.0E6, "1e+06");
  Check(1.0D100, "1e+100");
  Check(1.0D-300, "1e-300");
  Check(4.9406564584124654D-324, "4.94066e-324");
  Check(MAX(LONGREAL), "1.79769e+308");
  Check(0.1, "0.1");
  Check(1.0 / 3, "0.333333");
  Check(2.0 / 3, "0.666667");
  Check(12.25, "12.25");
  Check(-7.75, "-7.75");
  CheckReal(0.1, "0.1");
  CheckReal(10.3, "10.3");
  CheckReal(1.15, "1.15");
  Check(0.000123456789, "0.000123457");
  Check(1234.5678, "1234.57");
  Check(0.000125, "0.000125");
  IF failures # 0 THEN Out.Int(failures, 0); Out.String(" failed"); Out.Ln END
END RoffRealsTest.
