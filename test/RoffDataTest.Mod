MODULE RoffDataTest;
(* Tests of RoffData, built, as every test is, with the build tree's
   RoffConfig: its directories are under <the tree>/build/lib/poroff,
   laid out as upstream's mk.config lays them out. *)

IMPORT Out, D := RoffData, S := RoffStrings;

VAR failures: INTEGER;

PROCEDURE Report(ok: BOOLEAN; name: ARRAY OF CHAR);
BEGIN
  IF ok THEN Out.String("ok   - ") ELSE Out.String("FAIL - "); INC(failures) END;
  Out.String(name); Out.Ln
END Report;

(* Whether s is libDir and then tail *)
PROCEDURE Under(s: S.String; tail: ARRAY OF CHAR): BOOLEAN;
  VAR t: S.String;
BEGIN
  t := S.Concat(D.libDir^, tail);
  RETURN S.Equal(s^, t^)
END Under;

PROCEDURE EndsWith(s-, tail-: ARRAY OF CHAR): BOOLEAN;
  VAR n, m, i: LONGINT;
BEGIN
  n := S.Length(s); m := S.Length(tail);
  IF m > n THEN RETURN FALSE END;
  i := 0; WHILE (i < m) & (s[n - m + i] = tail[i]) DO INC(i) END;
  RETURN i = m
END EndsWith;

BEGIN
  failures := 0;
  Report((D.libDir[0] = "/") & EndsWith(D.libDir^, "/build/lib/poroff"),
    "libDir, the build tree's");
  Report(Under(D.macDir, "/doctools/tmac"), "macDir");
  Report(Under(D.fontDir, "/doctools/font"), "fontDir");
  Report(Under(D.pstDir, "/doctools/font/devpost/postscript"), "pstDir");
  Report(Under(D.tabDir, "/doctools/nterm"), "tabDir");
  Report(Under(D.hypDir, "/doctools/hyphen"), "hypDir");
  Report(Under(D.refDir, "/reftools"), "refDir");
  IF failures # 0 THEN Out.Int(failures, 0); Out.String(" failed"); Out.Ln END
END RoffDataTest.
