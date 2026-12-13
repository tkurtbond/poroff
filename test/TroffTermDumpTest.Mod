MODULE TroffTermDumpTest;
(* Tests of TroffTerm against the C: it reads each table, and prints it
   as tools/termdump, the C oracle, prints ptinit's, then "status N",
   Read's result, as tools/mktermdump gives termdump's exit status after
   each; and names itself "termdump" for the messages. Its expected
   output and messages, TroffTermDumpTest.expected and .errors, are
   termdump's, made on atla by tools/mktermdump. TroffTermTest checks
   what TroffTerm does differently from the C.

   It runs in build/test, and reads the build tree's tables
   (../lib/poroff/doctools/nterm) and those in test/nterm
   (../../test/nterm).

   New code, with no C original: BSD 3-Clause (LICENSE). *)

IMPORT Out, RoffDiag, T := TroffTerm;

CONST
  Data = "../lib/poroff/doctools/nterm/tab.";
  Tests = "../../test/nterm/tab.";

(* s quoted, its bytes outside printable ASCII, " and \ as \ooo *)
PROCEDURE Str(what, s: ARRAY OF CHAR);
  VAR i, c: INTEGER;
BEGIN
  Out.String(what); Out.String(' "');
  i := 0;
  WHILE s[i] # 0X DO
    c := ORD(s[i]);
    IF (c < 32) OR (c > 126) OR (c = 22H) OR (c = 5CH) THEN
      Out.Char("\");
      Out.Char(CHR(ORD("0") + c DIV 64));
      Out.Char(CHR(ORD("0") + c DIV 8 MOD 8));
      Out.Char(CHR(ORD("0") + c MOD 8))
    ELSE
      Out.Char(s[i])
    END;
    INC(i)
  END;
  Out.Char('"'); Out.Ln
END Str;

PROCEDURE Bool(b: BOOLEAN): INTEGER;
BEGIN IF b THEN RETURN 1 ELSE RETURN 0 END
END Bool;

PROCEDURE Num(what: ARRAY OF CHAR; n: LONGINT);
BEGIN
  Out.String(what); Out.Char(" "); Out.Int(n, 0); Out.Ln
END Num;

PROCEDURE Probe(t: T.Table; name: ARRAY OF CHAR);
BEGIN
  Out.String("find "); Out.Int(T.Find(t, name), 0); Out.Char(" ");
  Str("probe", name)
END Probe;

(* As termdump prefix name [utf8] *)
PROCEDURE Table(prefix, name: ARRAY OF CHAR; utf8: BOOLEAN);
  VAR t: T.Table; status, i: INTEGER;
BEGIN
  status := T.Read(prefix, name, utf8, t);
  IF status = 0 THEN
    Out.String("table "); Out.String(prefix); Out.String(name); Out.Ln;
    Out.String("utf8 "); Out.Int(Bool(t.utf8), 0);
    Out.String(" lp "); Out.Int(Bool(t.lp), 0); Out.Ln;
    Num("bset", t.bset); Num("breset", t.breset); Num("Hor", t.hor);
    Num("Vert", t.vert); Num("Newline", t.newline); Num("Char", t.char);
    Num("Em", t.em); Num("Halfline", t.halfline); Num("Adj", t.adj);
    Str("twinit", t.twinit^); Str("twrest", t.twrest^);
    Str("twnl", t.twnl^); Str("hlr", t.hlr^); Str("hlf", t.hlf^);
    Str("flr", t.flr^); Str("bdon", t.bdon^); Str("bdoff", t.bdoff^);
    Str("iton", t.iton^); Str("itoff", t.itoff^);
    Str("ploton", t.ploton^); Str("plotoff", t.plotoff^);
    Str("up", t.up^); Str("down", t.down^); Str("right", t.right^);
    Str("left", t.left^);
    Num("count", t.count);
    FOR i := 0 TO t.count - 1 DO
      Out.Int(i + T.SpecStart, 0);
      Out.String(" width "); Out.Int(t.width[i + T.SpecStart], 0);
      Out.String(" find "); Out.Int(T.Find(t, t.names[i]^), 0);
      Out.Char(" ");
      Str("name", t.names[i]^);
      Str("  code", t.codetab[i]^)
    END;
    Probe(t, "hy"); Probe(t, "em"); Probe(t, "ru"); Probe(t, "\-");
    Probe(t, "fi"); Probe(t, "fl"); Probe(t, "ff"); Probe(t, "Fi");
    Probe(t, "Fl"); Probe(t, "aa"); Probe(t, "ga"); Probe(t, "ul");
    Probe(t, "rn"); Probe(t, "br"); Probe(t, "lh"); Probe(t, "__");
    Probe(t, "nosuch"); Probe(t, "")
  END;
  Out.String("status "); Out.Int(status, 0); Out.Ln
END Table;

BEGIN
  RoffDiag.SetName("termdump");
  Table(Data, "2631", FALSE); Table(Data, "2631-c", FALSE);
  Table(Data, "2631-e", FALSE); Table(Data, "300", FALSE);
  Table(Data, "300-12", FALSE); Table(Data, "300s", FALSE);
  Table(Data, "300s-12", FALSE); Table(Data, "300S", FALSE);
  Table(Data, "300S-12", FALSE); Table(Data, "37", FALSE);
  Table(Data, "382", FALSE); Table(Data, "4000a", FALSE);
  Table(Data, "4000A", FALSE); Table(Data, "450", FALSE);
  Table(Data, "450-12", FALSE); Table(Data, "832", FALSE);
  Table(Data, "8510", FALSE); Table(Data, "lp", FALSE);
  Table(Data, "tn300", FALSE); Table(Data, "utf8", FALSE);
  Table(Data, "X", FALSE);
  Table(Data, "locale", TRUE); Table(Data, "locale", FALSE);
  Table(Tests, "ok", FALSE); Table(Tests, "noend", FALSE);
  Table(Tests, "noeol", FALSE); Table(Tests, "curdled", FALSE);
  Table(Tests, "nulhead", FALSE); Table(Tests, "nulcode", FALSE);
  Table(Tests, "max", FALSE); Table(Tests, "over", FALSE);
  Table(Tests, "overcmt", FALSE); Table(Tests, "lp", FALSE);
  Table(Tests, "utf8", FALSE); Table(Tests, "wide", FALSE);
  Table(Tests, "none", FALSE);
  Table(Tests, "locale", TRUE); Table(Tests, "locale", FALSE)
END TroffTermDumpTest.
