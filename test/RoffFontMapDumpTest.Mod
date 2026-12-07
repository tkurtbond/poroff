MODULE RoffFontMapDumpTest;
(* Tests of RoffFontMap against the C: it reads each map, and prints
   what each of some names maps to, as tools/mapdump -m, the C oracle,
   prints them from fontmap.c, and "status 1" for a map Read refuses, as
   tools/mkmapdump gives mapdump's exit status after each; and names
   itself "mapdump" for the messages. Its expected output and messages,
   RoffFontMapDumpTest.expected and .errors, are mapdump's, made on atla
   by tools/mkmapdump. RoffFontMapTest checks what RoffFontMap does
   differently from the C.

   It runs in build/test, and reads the build tree's data
   (../lib/poroff) and the maps in test/fontmap (../../test/fontmap).

   New code, with no C original: BSD 3-Clause (LICENSE). *)

IMPORT Out, RoffDiag, M := RoffFontMap, S := RoffStrings;

CONST
  Data = "../lib/poroff/doctools/font/";
  Tests = "../../test/fontmap";

(* As mapdump -m dir/name, with mkmapdump's names *)
PROCEDURE Map(dir, name: ARRAY OF CHAR);
  VAR m: M.Map; path: S.String;

  PROCEDURE Get(n: ARRAY OF CHAR);
    VAR v: S.String;
  BEGIN
    Out.String(n); Out.Char(" ");
    v := M.Get(m, n);
    IF v = NIL THEN Out.String(n) ELSE Out.String(v^) END;
    Out.Ln
  END Get;

BEGIN
  path := S.Concat(dir, name);
  IF ~M.Read(path^, m) THEN Out.String("status 1"); Out.Ln; RETURN END;
  Out.String("map "); Out.String(path^); Out.Ln;
  Get("TR"); Get("HR"); Get("A"); Get("B"); Get("C"); Get("D"); Get("CR");
  Get("CW"); Get("Z"); Get("R"); Get("ABI"); Get("ZCMI"); Get("PR");
  Get("nosuch"); Get("");
  Out.String("status 0"); Out.Ln
END Map;

BEGIN
  RoffDiag.SetName("mapdump");
  Map(Data, "devps/FONTMAP"); Map(Data, "devpost/FONTMAP");
  Map(Tests, "/ok"); Map(Tests, "/empty"); Map(Tests, "/comments");
  Map(Tests, "/odd"); Map(Tests, "/lone"); Map(Tests, "/endname");
  Map(Tests, "/endblank"); Map(Tests, "/valhash"); Map(Tests, "/keyhash");
  Map(Tests, "/dup"); Map(Tests, "/nul"); Map(Tests, "/none");
  Map(Tests, "/ok/FONTMAP"); Map(Tests, "")
END RoffFontMapDumpTest.
