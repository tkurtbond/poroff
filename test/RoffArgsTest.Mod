MODULE RoffArgsTest;
(* Tests of RoffArgs. The makefile runs this as ./RoffArgsTest, with no
   arguments, LC_ALL=C.UTF-8, and ROFFARGS_TEST set to 299 0s and a 7:
   longer than Getenv's first buffer, 64, so it must grow. *)

IMPORT Out, RoffArgs, S := RoffStrings;

VAR failures: INTEGER; s, b: S.String;

PROCEDURE Report(ok: BOOLEAN; name: ARRAY OF CHAR);
BEGIN
  IF ok THEN Out.String("ok   - ") ELSE Out.String("FAIL - "); INC(failures) END;
  Out.String(name); Out.Ln
END Report;

BEGIN
  failures := 0;
  Report(RoffArgs.count = 1, "count");
  s := RoffArgs.Get(0); b := S.Basename(s^);
  Report(S.Equal(b^, "RoffArgsTest"), "Get(0), the program's name");
  s := RoffArgs.Getenv("LC_ALL");
  Report((s # NIL) & S.Equal(s^, "C.UTF-8"), "Getenv");
  Report(RoffArgs.Getenv("ROFFARGS_TEST_NOT_SET") = NIL, "Getenv, not set");
  s := RoffArgs.Getenv("ROFFARGS_TEST");
  Report((s # NIL) & (S.Length(s^) = 300) & (s[0] = "0") & (s[298] = "0")
    & (s[299] = "7"), "Getenv, a long value");
  IF failures # 0 THEN Out.Int(failures, 0); Out.String(" failed"); Out.Ln END
END RoffArgsTest.
