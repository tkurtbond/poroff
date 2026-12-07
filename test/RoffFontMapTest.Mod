MODULE RoffFontMapTest;
(* Tests of what RoffFontMap does differently from the C (PLAN.md,
   Phase 5.4; docs/user/differences.md): a carriage return is a blank,
   so a map with CR LF line ends reads as one with LF ones (#3b).
   RoffFontMapDumpTest compares the rest with the C.

   It runs in build/test, and reads the maps in test/fontmap
   (../../test/fontmap).

   New code, with no C original: BSD 3-Clause (LICENSE). *)

IMPORT Out, M := RoffFontMap, S := RoffStrings;

CONST
  Tests = "../../test/fontmap/";

VAR
  failures: INTEGER;

PROCEDURE Report(ok: BOOLEAN; name: ARRAY OF CHAR);
BEGIN
  IF ok THEN Out.String("ok   - ") ELSE Out.String("FAIL - "); INC(failures) END;
  Out.String(name); Out.Ln
END Report;

PROCEDURE Maps(m: M.Map; from, to: ARRAY OF CHAR): BOOLEAN;
  VAR v: S.String;
BEGIN
  v := M.Get(m, from);
  RETURN (v # NIL) & S.Equal(v^, to)
END Maps;

PROCEDURE Run;
  VAR m: M.Map; p: S.String;
BEGIN
  failures := 0;
  p := S.Concat(Tests, "crlf");
  Report(M.Read(p^, m), "a map with CR LF line ends is read");
  IF m # NIL THEN
    Report(Maps(m, "TR", "R"), "a pair's last name has no CR");
    Report(Maps(m, "HR", "H"), "nor one with a blank before the CR");
    Report(M.Get(m, "H") = NIL, "and an unmapped name maps to nothing")
  END;
  IF failures # 0 THEN Out.Int(failures, 0); Out.String(" failed"); Out.Ln END
END Run;

BEGIN
  Run
END RoffFontMapTest.
