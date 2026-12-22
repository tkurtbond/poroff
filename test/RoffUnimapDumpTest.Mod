MODULE RoffUnimapDumpTest;
(* Tests of RoffUnimap against the C: it prints the names of each code,
   the table, the code Code finds for each entry's name and for names
   not in it, and names added later, as tools/mapdump -u, the C oracle,
   prints them from unimap.c. Its expected output,
   RoffUnimapDumpTest.expected, is mapdump's, made on Fedora by
   tools/mkmapdump.

   New code, with no C original: BSD 3-Clause (LICENSE). *)

IMPORT Out, U := RoffUnimap, S := RoffStrings;

PROCEDURE Hex(n: LONGINT);
  VAR d: ARRAY 8 OF CHAR; k, i: INTEGER;
BEGIN
  k := 0;
  REPEAT
    i := SHORT(n MOD 16);
    IF i < 10 THEN d[k] := CHR(ORD("0") + i) ELSE d[k] := CHR(ORD("A") + i - 10) END;
    INC(k); n := n DIV 16
  UNTIL n = 0;
  WHILE k < 4 DO d[k] := "0"; INC(k) END;
  WHILE k > 0 DO DEC(k); Out.Char(d[k]) END
END Hex;

(* As mapdump's names: c and its names, if it has any *)
PROCEDURE Names(c: LONGINT);
  VAR u: U.Name;
BEGIN
  u := U.Names(c);
  IF u # NIL THEN
    Hex(c);
    WHILE u # NIL DO Out.Char(" "); Out.String(u.name^); u := u.next END;
    Out.Ln
  END
END Names;

PROCEDURE Other(name: ARRAY OF CHAR);
BEGIN
  Out.Char(22X); Out.String(name); Out.Char(22X); Out.Char(" ");
  Out.Int(U.Code(name), 0); Out.Ln
END Other;

PROCEDURE Run;
  VAR c: LONGINT; i: INTEGER; name: S.String;
BEGIN
  Out.String("names"); Out.Ln;
  FOR c := 0 TO U.Max DO Names(c) END;
  Out.String("table"); Out.Ln;
  FOR i := 0 TO U.Count - 1 DO
    U.Entry(i, c, name);
    Out.Int(i, 0); Out.Char(" "); Hex(c); Out.Char(" "); Out.String(name^);
    Out.Char(" "); Out.Int(U.Code(name^), 0); Out.Ln
  END;
  Out.String("others"); Out.Ln;
  Other(""); Other("nosuch"); Other("Mu"); Other("uni00B5"); Other("a");
  Other("exclamdown.sc");
  U.AddUni(00B5H); U.AddUni(0100H); U.AddUni(0); U.AddUni(0FFFFH);
  U.Add(41H, "Aalt"); U.Add(41H, "Aswash"); U.AddUni(0A2H);
  Out.String("added"); Out.Ln;
  Names(0); Names(41H); Names(0A2H); Names(0B5H); Names(100H); Names(101H);
  Names(0FFFFH);
  Out.String("uni00B5 "); Out.Int(U.Code("uni00B5"), 0); Out.Ln
END Run;

BEGIN
  Run
END RoffUnimapDumpTest.
