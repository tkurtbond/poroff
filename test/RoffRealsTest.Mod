MODULE RoffRealsTest;
(* Tests of RoffReals: what glibc's printf("%g") writes for each value
   (made by a C program on Fedora, 2026-12-07), and printf("%f") (the
   same way, 2026-12-11).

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

(* x as %f *)
PROCEDURE CheckF(x: LONGREAL; want: ARRAY OF CHAR);
  VAR s: ARRAY 400 OF CHAR;
BEGIN
  RoffReals.F(x, s);
  IF S.Equal(s, want) THEN Out.String("ok   - ")
  ELSE Out.String("FAIL - "); INC(failures)
  END;
  Out.String("%f "); Out.String(want);
  IF ~S.Equal(s, want) THEN Out.String(" (got "); Out.String(s); Out.String(")") END;
  Out.Ln
END CheckF;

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
  Check(minusnan, "-nan");
  CheckF(-zero, "-0.000000");
  CheckF(-inf, "-inf");
  CheckF(nan, "nan");
  CheckF(minusnan, "-nan")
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
  CheckF(0, "0.000000");
  CheckF(1, "1.000000");
  CheckF(0.5D0, "0.500000");
  CheckF(2.5D0, "2.500000");
  CheckF(1.0D0/3, "0.333333");
  CheckF(2.0D0/3, "0.666667");
  CheckF(0.0000005D0, "0.000000");
  CheckF(0.0000015D0, "0.000002");
  CheckF(0.0000025D0, "0.000003");
  CheckF(0.00000049D0, "0.000000");
  CheckF(2.5D-7, "0.000000");
  CheckF(1.0D-7, "0.000000");
  CheckF(9.9999995D0, "9.999999");
  CheckF(999999.9999995D0, "999999.999999");
  CheckF(1.0D20, "100000000000000000000.000000");
  CheckF(1.0D-300, "0.000000");
  CheckF(4.9406564584124654D-324, "0.000000");
  CheckF(0.1234565D0, "0.123456");
  CheckF(12.25D0, "12.250000");
  CheckF(-7.75D0, "-7.750000");
  CheckF(1.0000005D0, "1.000001");
  CheckF(123456.789D0, "123456.789000");
  CheckF(0.9999996D0, "1.000000");
  CheckF(1.5D-6, "0.000002");
  CheckF(MAX(LONGREAL), "179769313486231570814527423731704356798070567525844996598917476803157260780028538760589558632766878171540458953514382464234321326889464182768467546703537516986049910576551282076245490090389328944075868508455133942304583236903222948165808559332123348274797826204144723168738177180919299881250404026184124858368.000000");
  IF failures # 0 THEN Out.Int(failures, 0); Out.String(" failed"); Out.Ln END
END RoffRealsTest.
