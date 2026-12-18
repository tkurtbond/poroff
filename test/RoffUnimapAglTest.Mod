MODULE RoffUnimapAglTest;
(* Tests of RoffUnimap's look-ups through the Adobe Glyph List (More,
   Forms, CodeOf: the user's #1a and #2a, PLAN.md, Phase 17.1). The
   codes expected are the list's (pofonts' OpenTypeAgl) and heirloom's
   table's, which the table's own test, RoffUnimapDumpTest, checks
   against the C. *)

IMPORT Out, S := RoffStrings, U := RoffUnimap;

VAR failures: INTEGER;

PROCEDURE Report(ok: BOOLEAN; name: ARRAY OF CHAR);
BEGIN
  IF ok THEN Out.String("ok   - ") ELSE Out.String("FAIL - "); INC(failures) END;
  Out.String(name); Out.Ln
END Report;

PROCEDURE CodeOf(name: ARRAY OF CHAR; want: LONGINT);
  VAR got: LONGINT;
BEGIN
  got := U.CodeOf(name);
  IF got = want THEN Out.String("ok   - ") ELSE Out.String("FAIL - "); INC(failures) END;
  Out.String("CodeOf "); Out.String(name);
  IF got # want THEN
    Out.String(": "); Out.Int(got, 0); Out.String(", not "); Out.Int(want, 0)
  END;
  Out.Ln
END CodeOf;

(* Whether list l holds name *)
PROCEDURE Has(l: U.Name; name: ARRAY OF CHAR): BOOLEAN;
BEGIN
  WHILE (l # NIL) & ~S.Equal(l.name^, name) DO l := l.next END;
  RETURN l # NIL
END Has;

(* Whether list l is exactly a, then b ("" for none) *)
PROCEDURE Is(l: U.Name; a, b: ARRAY OF CHAR): BOOLEAN;
BEGIN
  IF (l = NIL) OR ~S.Equal(l.name^, a) THEN RETURN FALSE END;
  l := l.next;
  IF b = "" THEN RETURN l = NIL END;
  RETURN (l # NIL) & S.Equal(l.name^, b) & (l.next = NIL)
END Is;

BEGIN
  failures := 0;
  (* the table answers first, so nothing it names changes *)
  CodeOf("hyphen", 2011H);
  CodeOf("Delta", 394H);
  CodeOf("a", -1);  (* ASCII is troff's own, not the list's *)
  (* then the list *)
  CodeOf("adotbelow", 1EA1H);
  CodeOf("Adotbelow", 1EA0H);
  Report(U.Code("adotbelow") = -1, "Code, the table's, has no adotbelow");
  (* then the code a name gives *)
  CodeOf("uni1E9E", 1E9EH);
  CodeOf("u1E9E", 1E9EH);
  CodeOf("u1F600", 1F600H);
  CodeOf("u10FFFF", 10FFFFH);
  CodeOf("u110000", -1);
  CodeOf("uni1e9e", -1);   (* the list's hex digits are upper case *)
  CodeOf("uniD800", -1);   (* a surrogate *)
  CodeOf("u1E9", -1);      (* too short *)
  CodeOf("uni1E9E0", -1);  (* too long *)
  CodeOf("nosuchglyph", -1);
  Report(Has(U.More(1EA1H), "adotbelow"), "More of U+1EA1 has adotbelow");
  Report(U.More(41H) = NIL, "More of an ASCII code is NIL");
  Report(U.More(0E000H) = NIL, "More of a private use code is NIL");
  Report(Is(U.Forms(1E9EH), "uni1E9E", "u1E9E"), "Forms of U+1E9E");
  Report(Is(U.Forms(0A0H), "uni00A0", "u00A0"), "Forms of U+00A0");
  Report(Is(U.Forms(1F600H), "u1F600", ""), "Forms of U+1F600");
  Report(U.Forms(0D800H) = NIL, "Forms of a surrogate is NIL");
  Report(U.Forms(110000H) = NIL, "Forms outside Unicode is NIL");
  IF failures # 0 THEN Out.Int(failures, 0); Out.String(" failed"); Out.Ln END
END RoffUnimapAglTest.
