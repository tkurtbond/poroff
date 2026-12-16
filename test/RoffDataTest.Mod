MODULE RoffDataTest;
(* Tests of RoffData, built, as every test is, with the build tree's
   RoffConfig: its data is under <the tree>/build/share/poroff, laid
   out as upstream's mk.config lays it out, its helpers under
   build/libexec/poroff and refer's index under build/lib/poroff
   (PLAN.md, Phase 17.7), with no prefix to the commands' names. *)

IMPORT Out, D := RoffData, S := RoffStrings;

VAR failures: INTEGER;

PROCEDURE Report(ok: BOOLEAN; name: ARRAY OF CHAR);
BEGIN
  IF ok THEN Out.String("ok   - ") ELSE Out.String("FAIL - "); INC(failures) END;
  Out.String(name); Out.Ln
END Report;

(* Whether s is dir and then tail *)
PROCEDURE Below(s, dir: S.String; tail: ARRAY OF CHAR): BOOLEAN;
  VAR t: S.String;
BEGIN
  t := S.Concat(dir^, tail);
  RETURN S.Equal(s^, t^)
END Below;

(* Whether s is dataDir and then tail *)
PROCEDURE Under(s: S.String; tail: ARRAY OF CHAR): BOOLEAN;
BEGIN
  RETURN Below(s, D.dataDir, tail)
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
  Report((D.dataDir[0] = "/") & EndsWith(D.dataDir^, "/build/share/poroff"),
    "dataDir, the build tree's");
  Report((D.libexecDir[0] = "/")
    & EndsWith(D.libexecDir^, "/build/libexec/poroff"),
    "libexecDir, the build tree's");
  Report((D.indexDir[0] = "/") & EndsWith(D.indexDir^, "/build/lib/poroff"),
    "indexDir, the build tree's");
  Report((D.binDir[0] = "/") & EndsWith(D.binDir^, "/build/bin"),
    "binDir, the build tree's");
  Report(Under(D.macDir, "/tmac"), "macDir");
  Report(Under(D.fontDir, "/font"), "fontDir");
  Report(Under(D.pstDir, "/font/devpost/postscript"), "pstDir");
  Report(Under(D.tabDir, "/nterm"), "tabDir");
  Report(Under(D.hypDir, "/hyphen"), "hypDir");
  Report(Under(D.grapDefs, "/grap.defines"), "grapDefs");
  Report(Under(D.eign, "/eign"), "eign");
  Report(Under(D.vgrindefs, "/vgrindefs"), "vgrindefs");
  Report(Below(D.refDir, D.libexecDir, "/reftools"), "refDir");
  Report(Below(D.refIndex, D.indexDir, "/papers/Ind"), "refIndex");
  Report(Below(D.Command("troff"), D.binDir, "/troff"),
    "Command, with no prefix");
  IF failures # 0 THEN Out.Int(failures, 0); Out.String(" failed"); Out.Ln END
END RoffDataTest.
