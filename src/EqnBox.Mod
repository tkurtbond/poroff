MODULE EqnBox;
(*
 * Translated from C to Oberon-2 for poroff, from the Heirloom
 * Documentation Tools (heirloom-doctools, 2e9b0c6).
 * Portions Copyright (c) 2026 T. Kurt Bond
 *)
(* EqnBox: eqn's boxes, the strings it builds an equation of in troff's
   registers 11 to 99, with their heights, bases and fonts.

   Ported from heirloom-doctools' eqn/text.c, eqn/eqnbox.c, eqn/size.c
   (size, setsize), eqn/font.c (setfont, font, fatbox), eqn/mark.c,
   eqn/funny.c and eqn/io.c (putout), at 2e9b0c6, under their licence,
   the Regents of the University of California's
   (LICENSE.d/BERKELEY.LICENSE). Their headers:

	Copyright (c) 1984, 1986, 1987, 1988, 1989 AT&T
	  All Rights Reserved

	Copyright (c) 1980 Regents of the University of California.
	All rights reserved. The Berkeley software License Agreement
	specifies the terms and conditions for redistribution.

	Copyright (c) 1983, 1984 1985, 1986, 1987, 1988, Sun Microsystems, Inc.
	All Rights Reserved.

	from OpenSolaris "text.c	1.6	05/06/02 SMI"	 SVr4.0 1.1

	Portions Copyright (c) 2005 Gunnar Ritter, Freiburg i. Br., Germany

	Sccsid @(#)text.c	1.8 (gritter) 1/13/08

	Changes Copyright (c) 2014 Carsten Kunze (carsten.kunze at arcor.de)

   Each action gives the box it makes, the C's yyval.token, as its
   result.

   What the C does, which this keeps: text's trans reads rf, the font
   the last character ended in, so "." keeps the font before it, and a
   box's first font is that of its first character that has one.

   What it fixes (decision 11): trans reads the bytes after a "\" with
   no check for the end of the word, and the loop goes on past its end
   into what an earlier, longer word left in the buffer; here the
   word ends there, and the bytes past it read as 0X. The converted
   text grows rather than overrunning its buffer, which the C checks
   only after each character. *)

IMPORT EqnIo, EqnLex, EqnTables, RoffReals, RoffStrings;

CONST
  Rom = EqnIo.Rom; Op = EqnIo.Op;
  CsSize = 400;  (* CSSIZE: the converted text's length *)

TYPE
  String = EqnIo.String;

VAR
  cs: String;  (* the converted text *)
  csp: INTEGER;  (* its length *)
  word: String;  (* text's word *)
  wordLen: INTEGER;  (* the bytes before its 0X *)
  psp: INTEGER;  (* the next byte of it *)
  lf, rf: INTEGER;  (* the first and last fonts of the word *)

(* rom(c), ital(c), op(c): the font without its OP bit, and the bit *)
PROCEDURE IsRom*(c: INTEGER): BOOLEAN;
BEGIN RETURN c MOD 80H = Rom
END IsRom;

PROCEDURE IsItal*(c: INTEGER): BOOLEAN;
BEGIN RETURN c MOD 80H = EqnIo.ital
END IsItal;

PROCEDURE IsOp*(c: INTEGER): BOOLEAN;
BEGIN RETURN c MOD 100H >= Op
END IsOp;

(* max, the C's macro *)
PROCEDURE Max(x, y: REAL): REAL;
BEGIN
  IF x > y THEN RETURN x ELSE RETURN y END
END Max;

(* --- text --- *)

PROCEDURE Add(c: INTEGER);
  VAR b: String; i: INTEGER;
BEGIN
  IF csp >= LEN(cs^) THEN
    NEW(b, 2 * LEN(cs^));
    FOR i := 0 TO csp - 1 DO b[i] := cs[i] END;
    cs := b
  END;
  cs[csp] := CHR(c MOD 100H); INC(csp)
END Add;

(* p1[psp++], the C's, with nothing read past the word's end *)
PROCEDURE Next(): INTEGER;
  VAR c: INTEGER;
BEGIN
  IF psp < wordLen THEN c := EqnIo.Signed(word[psp]) ELSE c := 0 END;
  INC(psp);
  RETURN c
END Next;

(* p1[psp] *)
PROCEDURE Peek(): INTEGER;
BEGIN
  IF psp < wordLen THEN RETURN EqnIo.Signed(word[psp]) ELSE RETURN 0 END
END Peek;

PROCEDURE Shim(small: BOOLEAN);
BEGIN
  Add(ORD("\"));
  IF small THEN Add(ORD("^")) ELSE Add(ORD("|")) END
END Shim;

PROCEDURE Roman(c: INTEGER);
BEGIN
  Add(ORD("\")); Add(ORD("f")); Add(Rom);
  Add(c);
  Add(ORD("\")); Add(ORD("f")); Add(ORD("P"))
END Roman;

PROCEDURE Name4(c1, c2: INTEGER);
BEGIN
  Add(ORD("\")); Add(ORD("(")); Add(c1); Add(c2)
END Name4;

(* trans: c converted into cs, with the font it leaves *)
PROCEDURE Trans(c: INTEGER): INTEGER;
  VAR f, d: INTEGER; half: BOOLEAN;
BEGIN
  f := Rom; half := FALSE;
  CASE c OF
  | ORD(")"), ORD("0") .. ORD("9"), ORD(":"), ORD(";"), ORD("!"), ORD("%"),
    ORD("("), ORD("["), ORD("]"):
    half := c = ORD(")");
    IF rf = EqnIo.ital THEN Shim(half) END;
    Roman(c)
  | ORD(","):
    Roman(c); Shim(FALSE)
  | ORD("."):
    IF rf = Rom THEN Roman(c) ELSE Add(c) END;
    f := rf
  | ORD("|"):
    IF rf = EqnIo.ital THEN Shim(FALSE) END;
    Shim(FALSE); Roman(c); Shim(FALSE)
  | ORD("="):
    IF rf = EqnIo.ital THEN Shim(FALSE) END;
    Name4(ORD("e"), ORD("q"));
    f := f + Op
  | ORD("+"):
    IF rf = EqnIo.ital THEN Shim(FALSE) END;
    Name4(ORD("p"), ORD("l"));
    f := f + Op
  | ORD(">"), ORD("<"):
    IF rf = EqnIo.ital THEN Shim(FALSE) END;
    IF Peek() = ORD("=") THEN  (* <= >= *)
      Name4(c, ORD("=")); INC(psp)
    ELSE
      Add(c)
    END;
    f := f + Op
  | ORD("-"):
    IF rf = EqnIo.ital THEN Shim(FALSE) END;
    IF Peek() = ORD(">") THEN
      Name4(ORD("-"), ORD(">")); INC(psp)
    ELSE
      Name4(ORD("m"), ORD("i"))
    END;
    f := f + Op
  | ORD("/"):
    IF rf = EqnIo.ital THEN Shim(FALSE) END;
    Name4(ORD("s"), ORD("l"));
    f := f + Op
  | ORD("~"), ORD(" "):
    Shim(FALSE); Shim(FALSE)
  | ORD("^"):
    Shim(FALSE)
  | ORD("\"):  (* troff's: 2 or 3 bytes more *)
    IF rf = EqnIo.ital THEN Shim(FALSE) END;
    Add(c); c := Next(); Add(c); Add(Next());
    IF c = ORD("(") THEN Add(Next()) END;
    IF (c = ORD("*")) & (cs[csp - 1] = "(") THEN
      Add(Next()); Add(Next())
    ELSIF (c = ORD("[")) OR (c = ORD("*")) & (cs[csp - 1] = "[") THEN
      REPEAT
        Add(Next()); d := ORD(cs[csp - 1])
      UNTIL (psp > wordLen) OR (d = ORD(" ")) OR (d = 9) OR (d = 0AH) OR
        (d = ORD("]"));
      IF cs[csp - 1] # "]" THEN DEC(csp); DEC(psp) END
    END
  | ORD("'"):
    Add(ORD("\")); Add(ORD("f"));
    IF rf = EqnIo.ital THEN Add(EqnIo.ital) ELSE Add(Rom) END;
    Name4(ORD("f"), ORD("m"));
    Add(ORD("\")); Add(ORD("f")); Add(ORD("P"));
    IF rf = EqnIo.ital THEN f := EqnIo.ital ELSE f := Rom END
  | ORD("f"), ORD("j"):
    IF EqnIo.ft = EqnIo.ital THEN
      Add(ORD("\")); Add(ORD("^"));
      Add(c);
      IF c = ORD("f") THEN
        Add(ORD("\")); Add(ORD("|"))  (* trying | instead of ^ *)
      END;
      f := EqnIo.ital
    ELSE
      Add(c)
    END
  ELSE
    Add(c);
    IF EqnIo.ft = EqnIo.ital THEN f := EqnIo.ital ELSE f := Rom END
  END;
  RETURN f
END Trans;

(* text: a box of a word, a quoted string, or a space (t, the token);
   a reserved word is its troff, and any other word is converted
   character by character *)
PROCEDURE Text*(t: INTEGER; p1: String): INTEGER;
  VAR r, c: INTEGER; p, res: String;
BEGIN
  r := EqnIo.Oalloc();
  EqnIo.ebase[r] := 0;
  IF EqnIo.neqn THEN EqnIo.eht[r] := 40  (* two half-lines *)
  ELSE EqnIo.eht[r] := EqnIo.Em(1.0, EqnIo.Effps(EqnIo.ps))
  END;
  EqnIo.lfont[r] := Rom; EqnIo.rfont[r] := Rom;
  IF t = EqnTables.QTEXT THEN p := p1
  ELSIF t = EqnTables.SPACE THEN p := RoffStrings.New("\ ")
  ELSIF t = EqnTables.THIN THEN p := RoffStrings.New("\|")
  ELSIF t = EqnTables.TAB THEN p := RoffStrings.New("\t")
  ELSE
    res := EqnLex.Reserved(p1^);
    IF res # NIL THEN p := res
    ELSE
      word := p1; wordLen := SHORT(RoffStrings.Length(p1^));
      lf := 0; rf := 0; csp := 0; psp := 0;
      WHILE psp < wordLen DO
        c := Next();
        rf := Trans(c);
        IF lf = 0 THEN lf := rf END;  (* the first *)
        IF csp > CsSize THEN
          p := EqnIo.Clip(p1^, 25);
          EqnIo.Error(EqnIo.Fatal, "converted token ", p^, "... too long")
        END
      END;
      Add(0); DEC(csp);
      p := cs;
      EqnIo.lfont[r] := lf; EqnIo.rfont[r] := rf
    END
  END;
  IF EqnIo.dbg THEN
    EqnIo.Str(".	"); EqnIo.Int(t); EqnIo.Str("text: S"); EqnIo.Int(r);
    EqnIo.Str(" <- "); EqnIo.Str(p^); EqnIo.Str("; b=");
    EqnIo.Height(EqnIo.ebase[r]); EqnIo.Str(",h="); EqnIo.Height(EqnIo.eht[r]);
    EqnIo.Str(",lf="); EqnIo.Chr(EqnIo.lfont[r]);
    EqnIo.Str(",rf="); EqnIo.Chr(EqnIo.rfont[r]); EqnIo.Ln
  END;
  EqnIo.Str(".ds "); EqnIo.Int(r); EqnIo.Str(' "'); EqnIo.Str(p^); EqnIo.Ln;
  RETURN r
END Text;

(* --- boxes side by side --- *)

(* eqnbox: p2 after p1, in p1; lu, p2 is lined up with the mark *)
PROCEDURE Eqnbox*(p1, p2: INTEGER; lu: BOOLEAN): INTEGER;
  VAR b, h: REAL; sh: ARRAY 4 OF CHAR; t: String;
BEGIN
  b := Max(EqnIo.ebase[p1], EqnIo.ebase[p2]);
  h := RoffReals.Single(b + Max(RoffReals.Single(EqnIo.eht[p1] - EqnIo.ebase[p1]),
    RoffReals.Single(EqnIo.eht[p2] - EqnIo.ebase[p2])));
  EqnIo.eht[p1] := h;
  EqnIo.ebase[p1] := b;
  IF EqnIo.dbg THEN
    EqnIo.Str(".	e:eb: S"); EqnIo.Int(p1); EqnIo.Str(" <- S"); EqnIo.Int(p1);
    EqnIo.Str(" S"); EqnIo.Int(p2); EqnIo.Str("; b="); EqnIo.Height(b);
    EqnIo.Str(", h="); EqnIo.Height(h); EqnIo.Ln
  END;
  IF IsItal(EqnIo.rfont[p1]) & IsRom(EqnIo.lfont[p2]) THEN
    IF IsOp(EqnIo.lfont[p2]) THEN sh := "\|" ELSE sh := "\^" END
  ELSE sh := ""
  END;
  IF lu THEN
    t := EqnIo.Tsize(EqnIo.ps);
    EqnIo.Str(".nr "); EqnIo.Int(p1); EqnIo.Str(" \w'\s"); EqnIo.Str(t^);
    EqnIo.Str("\*("); EqnIo.Int(p1); EqnIo.Str(sh); EqnIo.Str("'"); EqnIo.Ln;
    EqnIo.Str(".ds "); EqnIo.Int(p1); EqnIo.Str(" \h'|\n(97u-\n(");
    EqnIo.Int(p1); EqnIo.Str("u'\*("); EqnIo.Int(p1); EqnIo.Ln
  END;
  EqnIo.Str(".as "); EqnIo.Int(p1); EqnIo.Str(' "'); EqnIo.Str(sh);
  EqnIo.Str("\*("); EqnIo.Int(p2); EqnIo.Ln;
  EqnIo.rfont[p1] := EqnIo.rfont[p2];
  EqnIo.Ofree(p2);
  RETURN p1
END Eqnbox;

(* --- sizes --- *)

(* setsize: the size p says, "+n", "-n" or "n" *)
PROCEDURE Setsize*(p: String);
BEGIN
  IF p[0] = "+" THEN
    EqnIo.ps := SHORT(LONG(EqnIo.ps) + EqnIo.Atof(p^, 1))
  ELSIF p[0] = "-" THEN
    EqnIo.ps := SHORT(LONG(EqnIo.ps) - EqnIo.Atof(p^, 1))
  ELSE
    EqnIo.ps := SHORT(EqnIo.Atof(p^, 0))
  END;
  IF EqnIo.dbg THEN
    EqnIo.Str(".	setsize "); EqnIo.Str(p^); EqnIo.Str("; ps = ");
    EqnIo.Real(EqnIo.ps); EqnIo.Ln
  END
END Setsize;

(* size: p2 at the size ps, the size after it p1 *)
PROCEDURE Size*(p1: REAL; p2: INTEGER): INTEGER;
  VAR a, b: String;
BEGIN
  IF EqnIo.dbg THEN
    a := EqnIo.Tsize(EqnIo.ps); b := EqnIo.Tsize(p1);
    EqnIo.Str(".	b:sb: S"); EqnIo.Int(p2); EqnIo.Str(" <- \s"); EqnIo.Str(a^);
    EqnIo.Str(" S"); EqnIo.Int(p2); EqnIo.Str(" \s"); EqnIo.Str(b^);
    EqnIo.Str("; b="); EqnIo.Height(EqnIo.ebase[p2]);
    EqnIo.Str(", h="); EqnIo.Height(EqnIo.eht[p2]); EqnIo.Ln
  END;
  a := EqnIo.Tsize(EqnIo.Effps(EqnIo.ps)); b := EqnIo.Tsize(EqnIo.Effps(p1));
  EqnIo.Str(".ds "); EqnIo.Int(p2); EqnIo.Str(" \s"); EqnIo.Str(a^);
  EqnIo.Str("\*("); EqnIo.Int(p2); EqnIo.Str("\s"); EqnIo.Str(b^); EqnIo.Ln;
  EqnIo.ps := p1;
  RETURN p2
END Size;

(* --- fonts --- *)

(* setfont: the font ch1 names, "r", "i", "b" or troff's; the font
   before it is the result *)
PROCEDURE Setfont*(ch1: INTEGER): INTEGER;
  VAR old: INTEGER;
BEGIN
  old := EqnIo.ft;
  IF (ch1 = ORD("r")) OR (ch1 = ORD("R")) THEN EqnIo.ft := Rom
  ELSIF (ch1 = ORD("i")) OR (ch1 = ORD("I")) THEN EqnIo.ft := EqnIo.ital
  ELSIF (ch1 = ORD("b")) OR (ch1 = ORD("B")) THEN EqnIo.ft := EqnIo.bld
  ELSE EqnIo.ft := ch1
  END;
  EqnIo.Str(".ft "); EqnIo.Chr(EqnIo.ft); EqnIo.Ln;
  IF EqnIo.dbg THEN
    EqnIo.Str(".	setfont ");
    IF ~EqnIo.neqn THEN EqnIo.Chr(ch1); EqnIo.Str(" ") END;
    EqnIo.Chr(EqnIo.ft); EqnIo.Ln
  END;
  RETURN old
END Setfont;

(* font: p2 in the font ft, the font after it p1 *)
PROCEDURE Font*(p1, p2: INTEGER): INTEGER;
  VAR f: INTEGER;
BEGIN
  IF IsItal(EqnIo.ft) THEN f := EqnIo.ital ELSE f := Rom END;
  EqnIo.lfont[p2] := f; EqnIo.rfont[p2] := f;
  IF EqnIo.dbg THEN
    EqnIo.Str(".	b:fb: S"); EqnIo.Int(p2); EqnIo.Str(" <- \f");
    EqnIo.Chr(EqnIo.ft); EqnIo.Str(" S"); EqnIo.Int(p2); EqnIo.Str(" \f");
    EqnIo.Chr(p1); EqnIo.Str(" b="); EqnIo.Height(EqnIo.ebase[p2]);
    EqnIo.Str(",h="); EqnIo.Height(EqnIo.eht[p2]); EqnIo.Str(",lf=");
    EqnIo.Chr(f); EqnIo.Str(",rf="); EqnIo.Chr(f); EqnIo.Ln
  END;
  EqnIo.Str(".ds "); EqnIo.Int(p2); EqnIo.Str(" \f"); EqnIo.Chr(EqnIo.ft);
  EqnIo.Str("\*("); EqnIo.Int(p2); EqnIo.Str("\f"); EqnIo.Chr(p1); EqnIo.Ln;
  EqnIo.ft := p1;
  EqnIo.Str(".ft "); EqnIo.Chr(EqnIo.ft); EqnIo.Ln;
  RETURN p2
END Font;

(* fatbox: p set twice, the second time 0.05m to the right *)
PROCEDURE Fatbox*(p: INTEGER): INTEGER;
BEGIN
  EqnIo.Nrwid(p, EqnIo.ps, p);
  EqnIo.Str(".ds "); EqnIo.Int(p); EqnIo.Str(" \*("); EqnIo.Int(p);
  EqnIo.Str("\h'-\n("); EqnIo.Int(p); EqnIo.Str("u+0.05m'\*("); EqnIo.Int(p);
  EqnIo.Ln;
  IF EqnIo.dbg THEN
    EqnIo.Str(".	fat "); EqnIo.Int(p); EqnIo.Str(", sh=0.05m"); EqnIo.Ln
  END;
  RETURN p
END Fatbox;

(* --- mark and lineup --- *)

(* mark: p1's place marked in register 97 *)
PROCEDURE Mark*(p1: INTEGER): INTEGER;
BEGIN
  EqnIo.markline := 1;
  EqnIo.Str(".ds "); EqnIo.Int(p1); EqnIo.Str(" \k(97\*("); EqnIo.Int(p1);
  EqnIo.Ln;
  IF EqnIo.dbg THEN EqnIo.Str(".	mark "); EqnIo.Int(p1); EqnIo.Ln END;
  RETURN p1
END Mark;

(* lineup: with p1 0, a box that moves to the mark, in r *)
PROCEDURE Lineup*(p1: INTEGER; VAR r: INTEGER);
BEGIN
  EqnIo.markline := 1;
  IF p1 = 0 THEN
    r := EqnIo.Oalloc();
    EqnIo.Str(".ds "); EqnIo.Int(r); EqnIo.Str(" \h'|\n(97u'"); EqnIo.Ln
  END;
  IF EqnIo.dbg THEN EqnIo.Str(".	lineup "); EqnIo.Int(p1); EqnIo.Ln END
END Lineup;

(* --- sum, prod, union, inter --- *)

PROCEDURE Funny*(n: INTEGER): INTEGER;
  VAR r: INTEGER; f, t: String; ps: REAL;
BEGIN
  r := EqnIo.Oalloc();
  IF n = EqnTables.SUM THEN f := RoffStrings.New("\(*S")
  ELSIF n = EqnTables.UNION THEN f := RoffStrings.New("\(cu")
  ELSIF n = EqnTables.INTER THEN f := RoffStrings.New("\(ca")
  ELSE f := RoffStrings.New("\(*P")
  END;
  IF EqnIo.neqn THEN
    (* a terminal has no larger size: the symbol alone, one line high *)
    EqnIo.Str(".ds "); EqnIo.Int(r); EqnIo.Str(" "); EqnIo.Str(f^); EqnIo.Ln;
    EqnIo.eht[r] := 40; EqnIo.ebase[r] := 0
  ELSE
    ps := EqnIo.ps;
    t := EqnIo.Tsize(ps);
    EqnIo.Str(".ds "); EqnIo.Int(r); EqnIo.Str(" \s"); EqnIo.Str(t^);
    EqnIo.Str("\v'.3m'\s+5"); EqnIo.Str(f^); EqnIo.Str("\s-5\v'-.3m'\s");
    EqnIo.Str(t^); EqnIo.Ln;
    EqnIo.eht[r] := RoffReals.Single(EqnIo.Em(1.0, RoffReals.Single(ps + 5)) - EqnIo.Em(0.2, ps));
    EqnIo.ebase[r] := EqnIo.Em(0.3, ps)
  END;
  IF EqnIo.dbg THEN
    EqnIo.Str(".	funny: S"); EqnIo.Int(r); EqnIo.Str(" <- "); EqnIo.Str(f^);
    EqnIo.Str("; h="); EqnIo.Height(EqnIo.eht[r]); EqnIo.Str(" b=");
    EqnIo.Height(EqnIo.ebase[r]); EqnIo.Ln
  END;
  EqnIo.lfont[r] := Rom; EqnIo.rfont[r] := Rom;
  RETURN r
END Funny;

(* --- the equation --- *)

(* putout: p1 the equation, with the vertical space it needs above and
   below, in the global font and size, and troff's size and font set
   back after it *)
PROCEDURE Putout*(p1: INTEGER);
  VAR before, after: REAL; t: String;
BEGIN
  IF EqnIo.dbg THEN
    EqnIo.Str(".	answer <- S"); EqnIo.Int(p1); EqnIo.Str(", h=");
    EqnIo.Height(EqnIo.eht[p1]); EqnIo.Str(",b="); EqnIo.Height(EqnIo.ebase[p1]);
    EqnIo.Ln
  END;
  EqnIo.eqnht := EqnIo.Trunc(EqnIo.eht[p1]);
  EqnIo.Str(".ds "); EqnIo.Int(p1); EqnIo.Str(" ");
  (* room above for a superscript: 1.2m in troff, a line and a half in
     neqn *)
  IF EqnIo.neqn THEN before := EqnIo.eht[p1] - EqnIo.ebase[p1] - 60
  ELSE
    before := RoffReals.Single(RoffReals.Single(EqnIo.eht[p1] - EqnIo.ebase[p1]) -
      EqnIo.Em(1.2, EqnIo.ps))
  END;
  IF before > 0 THEN
    EqnIo.Str("\x'0-"); EqnIo.Dist(before); EqnIo.Str("'")
  END;
  t := EqnIo.Tsize(EqnIo.gsize);
  EqnIo.Str("\f"); EqnIo.Chr(EqnIo.gfont); EqnIo.Str("\s"); EqnIo.Str(t^);
  EqnIo.Str("\*("); EqnIo.Int(p1);
  IF IsItal(EqnIo.rfont[p1]) THEN EqnIo.Str("\|") END;
  EqnIo.Ln;
  EqnIo.Str(".ie \n(.X=0 .as "); EqnIo.Int(p1); EqnIo.Str(" \s\n(99"); EqnIo.Ln;
  EqnIo.Str(".el .as "); EqnIo.Int(p1); EqnIo.Str(" \s[\n(99]"); EqnIo.Ln;
  EqnIo.Str(".as "); EqnIo.Int(p1); EqnIo.Str(" \f\n(98");
  IF EqnIo.neqn THEN after := EqnIo.ebase[p1] - 20
  ELSE after := RoffReals.Single(EqnIo.ebase[p1] - EqnIo.Em(0.2, EqnIo.ps))
  END;
  IF after > 0 THEN
    EqnIo.Str("\x'"); EqnIo.Dist(after); EqnIo.Str("'")
  END;
  EqnIo.Ln;
  EqnIo.eqnreg := p1
END Putout;

BEGIN
  NEW(cs, CsSize + 20); csp := 0;
  word := NIL; wordLen := 0; psp := 0; lf := 0; rf := 0
END EqnBox.
