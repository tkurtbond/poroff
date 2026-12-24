MODULE TblTable;
(*
 * Translated from C to Oberon-2 for poroff, from the Heirloom
 * Documentation Tools (heirloom-doctools, 2e9b0c6).
 * Portions Copyright (c) 2026 T. Kurt Bond
 *)
(* TblTable: one table as tbl holds it: the global options, the format
   (one row of styles per format line), the data (one row of entries
   per input line), and the questions asked of them: which style an
   entry has, which lines are horizontal rules, where vertical lines
   start.

   Ported from heirloom-doctools' tbl, at 2e9b0c6: t..c and t0.c (the
   variables), t4.c (morecols, moreheads, initspec, inithead), tt.c
   (ctype, fspan, lspan, ctspan, allh, thish), ti.c (interv, interh,
   up1), tu.c (getstop, left, lefdata, next, prev), tv.c (midbar,
   midbcol, barent), t5.c (vspand, vspen), tb.c (real), tc.c (point),
   ts.c (letter), under its licence, the Regents of the University of
   California's (LICENSE.d/BERKELEY.LICENSE). Its header:

	Copyright (c) 1984, 1986, 1987, 1988, 1989 AT&T
	  All Rights Reserved

	Copyright (c) 1980 Regents of the University of California.
	All rights reserved. The Berkeley software License Agreement
	specifies the terms and conditions for redistribution.

	Copyright (c) 1983, 1984 1985, 1986, 1987, 1988, Sun Microsystems, Inc.
	All Rights Reserved.

	from OpenSolaris "t..c	1.5	05/06/02 SMI"	 SVr4.0 1.1

	Portions Copyright (c) 2005 Gunnar Ritter, Freiburg i. Br., Germany

	Portions Copyright (c) 2015 Carsten Kunze

   An entry is an Entry: NIL where the C has a null pointer, a string,
   or a text block, which the C keeps as a small number (its register
   name) in place of the pointer and tells apart by point().

   What the C does, which this keeps:
   - The format's size, MAXHEAD lines by MAXCOL columns, grows by ten
     at a time (or by twice as much, as many times as it needs) and
     never shrinks from one table to the next.

   Bugs in the C that poroff fixes (docs/user/differences.md):
   - Growing the columns, at the tenth, runs initspec on the new ones,
     which also sets xcolflg, the count of x columns, to 0: an x before
     the tenth column is forgotten, and with a later x the spare width
     is shared out as if that were the only one. Here xcolflg is set
     to 0 once, for each table, by GetSpec (decision of 2026-11-23).
   - The per-line arrays (fullbot, instead, ...) are kept from one table
     to the next, and some loops read past the table's last line into
     what an earlier table left there. Here each table starts them
     empty.
   - Entries outside the table (a row with no entries, a column before
     the first or after the last) are read through null or wild
     pointers. Here they are NIL, and a style outside the format is 0. *)

IMPORT S := RoffStrings;

CONST
  ClLen* = 100;  (* the C's CLLEN: the longest font name or width *)
  (* number registers *)
  CRight* = 80; CLeft* = 40; CMid* = 60;
  S1* = 31; S2* = 32; Tmp* = 38; SF* = 35; SL* = 34; LSize* = 33;
  SInd* = 37; SVs* = 36;
  (* where lines meet *)
  Left* = 1; Right* = 2; Thru* = 3; Top* = 1; Bot* = 2;
  ShortLine* = 4;

TYPE
  Entry* = POINTER TO EntryDesc;
  EntryDesc* = RECORD
    s-: S.String;  (* the text, or NIL for a text block *)
    tex-: INTEGER  (* a text block's register name *)
  END;
  Cell* = RECORD col*, rcol*: Entry END;
  Row* = POINTER TO ARRAY OF Cell;
  Ints* = POINTER TO ARRAY OF INTEGER;
  Ints2 = POINTER TO ARRAY OF ARRAY OF INTEGER;
  Strs2 = POINTER TO ARRAY OF ARRAY OF S.String;
  Strs* = POINTER TO ARRAY OF S.String;
  Rows = POINTER TO ARRAY OF Row;

VAR
  (* global options *)
  expflg*, ctrflg*, boxflg*, allflg*, dboxflg*, nokeep*, graphics*,
    linsize*: BOOLEAN;
  tab*, decimalpoint*, delim1*, delim2*: INTEGER;  (* bytes, 0 for none *)
  evenflg*: BOOLEAN;
  xcolflg*: INTEGER;  (* how many x columns *)
  left1flg*: BOOLEAN;
  rightl*: INTEGER;
  textflg*: BOOLEAN;
  F1*, F2*: CHAR;  (* the field delimiters *)
  texname*, texct*, texct2*: INTEGER;

  (* the format *)
  maxHead-, maxCol-: INTEGER;
  nclin*, ncol*, nslin*: INTEGER;
  style, ctop, lefline: Ints2;
  font, csize, vsize: Strs2;
  cll-: Strs;
  xcol*, evenup*, sep*, used*, lused*, rused*, topat*: Ints;

  (* the data *)
  nlin*: INTEGER;
  stynum*, fullbot*, linestop*: Ints;
  srcline*: Ints;  (* the input line each line of the table began on *)
  instead*: Strs;
  table*: Rows;
  last*: S.String;  (* the line after the table *)

PROCEDURE Str*(s-: ARRAY OF CHAR): Entry;
  VAR e: Entry;
BEGIN NEW(e); e.s := S.New(s); e.tex := 0; RETURN e
END Str;

PROCEDURE Text*(name: INTEGER): Entry;
  VAR e: Entry;
BEGIN NEW(e); e.s := NIL; e.tex := name; RETURN e
END Text;

(* point: a string, not a text block *)
PROCEDURE Point*(e: Entry): BOOLEAN;
BEGIN RETURN (e # NIL) & (e.s # NIL)
END Point;

PROCEDURE IsText*(e: Entry): BOOLEAN;
BEGIN RETURN (e # NIL) & (e.s = NIL)
END IsText;

PROCEDURE Empty*(e: Entry): BOOLEAN;
BEGIN RETURN Point(e) & (e.s[0] = 0X)
END Empty;

PROCEDURE Letter*(c: INTEGER): BOOLEAN;
BEGIN RETURN (c >= ORD("a")) & (c <= ORD("z")) OR (c >= ORD("A")) & (c <= ORD("Z"))
END Letter;

(* --- the format --- *)

PROCEDURE NewInts(n: LONGINT; old: Ints): Ints;
  VAR p: Ints; i: LONGINT;
BEGIN
  NEW(p, n);
  FOR i := 0 TO n - 1 DO p[i] := 0 END;
  IF old # NIL THEN
    FOR i := 0 TO LEN(old^) - 1 DO IF i < n THEN p[i] := old[i] END END
  END;
  RETURN p
END NewInts;

(* inithead: format lines shead on in column icol, as no format gave *)
PROCEDURE InitHead(shead, icol: INTEGER);
  VAR i: INTEGER;
BEGIN
  FOR i := shead TO maxHead - 1 DO
    csize[i, icol] := S.New(""); vsize[i, icol] := S.New("");
    font[i, icol] := S.New(""); lefline[i, icol] := 0;
    ctop[i, icol] := 0; style[i, icol] := ORD("l")
  END
END InitHead;

(* initspec: columns scol on. Unlike the C's, it leaves xcolflg alone,
   since it runs too when the columns grow in the middle of a format. *)
PROCEDURE InitSpec*(scol: INTEGER);
  VAR icol: INTEGER;
BEGIN
  FOR icol := scol TO maxCol + 1 DO
    sep[icol] := -1; evenup[icol] := 0; cll[icol] := S.New("");
    xcol[icol] := 0; InitHead(0, icol)
  END
END InitSpec;

(* Resize: the format's arrays to h lines by c columns, two columns
   more than MAXCOL so the column after the last can be asked about *)
PROCEDURE Resize(h, c: INTEGER);
  VAR st, ct, lf: Ints2; fo, cs, vs: Strs2; nc: Strs; i, j: INTEGER;
BEGIN
  NEW(st, h, c + 2); NEW(ct, h, c + 2); NEW(lf, h, c + 2);
  NEW(fo, h, c + 2); NEW(cs, h, c + 2); NEW(vs, h, c + 2);
  FOR i := 0 TO h - 1 DO
    FOR j := 0 TO c + 1 DO
      IF (i < maxHead) & (j < maxCol + 2) & (style # NIL) THEN
        st[i, j] := style[i, j]; ct[i, j] := ctop[i, j];
        lf[i, j] := lefline[i, j]; fo[i, j] := font[i, j];
        cs[i, j] := csize[i, j]; vs[i, j] := vsize[i, j]
      ELSE
        st[i, j] := ORD("l"); ct[i, j] := 0; lf[i, j] := 0;
        fo[i, j] := S.New(""); cs[i, j] := S.New(""); vs[i, j] := S.New("")
      END
    END
  END;
  style := st; ctop := ct; lefline := lf; font := fo; csize := cs; vsize := vs;
  NEW(nc, c + 2);
  FOR j := 0 TO c + 1 DO
    IF (cll # NIL) & (j < maxCol + 2) THEN nc[j] := cll[j] ELSE nc[j] := S.New("") END
  END;
  cll := nc;
  xcol := NewInts(c + 2, xcol); evenup := NewInts(c + 2, evenup);
  sep := NewInts(c + 2, sep); used := NewInts(c + 2, used);
  lused := NewInts(c + 2, lused); rused := NewInts(c + 2, rused);
  topat := NewInts(c + 2, topat)
END Resize;

(* morecols: room for column n *)
PROCEDURE MoreCols*(n: INTEGER);
  VAR inc, old: INTEGER;
BEGIN
  IF n < maxCol THEN RETURN END;
  inc := 10; WHILE maxCol + inc < n DO inc := inc * 2 END;
  old := maxCol;
  Resize(maxHead, maxCol + inc); maxCol := maxCol + inc;
  InitSpec(old)
END MoreCols;

(* moreheads: room for format line n *)
PROCEDURE MoreHeads*(n: INTEGER);
  VAR inc, old, j: INTEGER;
BEGIN
  IF n < maxHead THEN RETURN END;
  inc := 10; WHILE maxHead + inc < n DO inc := inc * 2 END;
  old := maxHead;
  Resize(maxHead + inc, maxCol); maxHead := maxHead + inc;
  FOR j := 0 TO maxCol + 1 DO InitHead(old, j) END
END MoreHeads;

PROCEDURE InHead(h, c: INTEGER): BOOLEAN;
BEGIN RETURN (h >= 0) & (h < maxHead) & (c >= 0) & (c < maxCol + 2)
END InHead;

PROCEDURE Style*(h, c: INTEGER): INTEGER;
BEGIN IF InHead(h, c) THEN RETURN style[h, c] END; RETURN 0
END Style;

PROCEDURE SetStyle*(h, c, v: INTEGER);
BEGIN style[h, c] := v
END SetStyle;

PROCEDURE Ctop*(h, c: INTEGER): INTEGER;
BEGIN IF InHead(h, c) THEN RETURN ctop[h, c] END; RETURN 0
END Ctop;

PROCEDURE SetCtop*(h, c, v: INTEGER);
BEGIN ctop[h, c] := v
END SetCtop;

PROCEDURE Lefline*(h, c: INTEGER): INTEGER;
BEGIN IF InHead(h, c) THEN RETURN lefline[h, c] END; RETURN 0
END Lefline;

PROCEDURE IncLefline*(h, c: INTEGER);
BEGIN INC(lefline[h, c])
END IncLefline;

PROCEDURE Font*(h, c: INTEGER): S.String;
BEGIN IF InHead(h, c) THEN RETURN font[h, c] END; RETURN S.New("")
END Font;

PROCEDURE SetFont*(h, c: INTEGER; s-: ARRAY OF CHAR);
BEGIN font[h, c] := S.New(s)
END SetFont;

PROCEDURE Csize*(h, c: INTEGER): S.String;
BEGIN IF InHead(h, c) THEN RETURN csize[h, c] END; RETURN S.New("")
END Csize;

PROCEDURE SetCsize*(h, c: INTEGER; s-: ARRAY OF CHAR);
BEGIN csize[h, c] := S.New(s)
END SetCsize;

PROCEDURE Vsize*(h, c: INTEGER): S.String;
BEGIN IF InHead(h, c) THEN RETURN vsize[h, c] END; RETURN S.New("")
END Vsize;

PROCEDURE SetVsize*(h, c: INTEGER; s-: ARRAY OF CHAR);
BEGIN vsize[h, c] := S.New(s)
END SetVsize;

PROCEDURE SetCll*(c: INTEGER; s-: ARRAY OF CHAR);
BEGIN cll[c] := S.New(s)
END SetCll;

(* --- the data --- *)

(* NewLines: empty per-line arrays for a new table *)
PROCEDURE NewLines*;
  VAR i: INTEGER;
BEGIN
  nlin := 0;
  stynum := NewInts(16, NIL); fullbot := NewInts(16, NIL);
  linestop := NewInts(16, NIL); srcline := NewInts(16, NIL);
  NEW(instead, 16); NEW(table, 16);
  FOR i := 0 TO 15 DO instead[i] := NIL; table[i] := NIL END
END NewLines;

(* MoreLines: room for line n, and the two after it *)
PROCEDURE MoreLines*(n: INTEGER);
  VAR c, i: LONGINT; ni: Strs; nt: Rows;
BEGIN
  IF n + 3 <= LEN(stynum^) THEN RETURN END;
  c := LEN(stynum^) * 2; WHILE c < n + 3 DO c := c * 2 END;
  stynum := NewInts(c, stynum); fullbot := NewInts(c, fullbot);
  linestop := NewInts(c, linestop); srcline := NewInts(c, srcline);
  NEW(ni, c); NEW(nt, c);
  FOR i := 0 TO c - 1 DO
    IF i < LEN(instead^) THEN ni[i] := instead[i]; nt[i] := table[i]
    ELSE ni[i] := NIL; nt[i] := NIL
    END
  END;
  instead := ni; table := nt
END MoreLines;

PROCEDURE InLine(i: INTEGER): BOOLEAN;
BEGIN RETURN (i >= 0) & (i < LEN(stynum^))
END InLine;

PROCEDURE Instead*(i: INTEGER): BOOLEAN;
BEGIN RETURN InLine(i) & (instead[i] # NIL)
END Instead;

PROCEDURE Fullbot*(i: INTEGER): INTEGER;
BEGIN IF InLine(i) THEN RETURN fullbot[i] END; RETURN 0
END Fullbot;

PROCEDURE Stynum*(i: INTEGER): INTEGER;
BEGIN IF InLine(i) THEN RETURN stynum[i] END; RETURN 0
END Stynum;

PROCEDURE Linestop*(i: INTEGER): INTEGER;
BEGIN IF InLine(i) THEN RETURN linestop[i] END; RETURN 0
END Linestop;

PROCEDURE Col*(i, c: INTEGER): Entry;
BEGIN
  IF InLine(i) & (table[i] # NIL) & (c >= 0) & (c < LEN(table[i]^)) THEN
    RETURN table[i, c].col
  END;
  RETURN NIL
END Col;

PROCEDURE Rcol*(i, c: INTEGER): Entry;
BEGIN
  IF InLine(i) & (table[i] # NIL) & (c >= 0) & (c < LEN(table[i]^)) THEN
    RETURN table[i, c].rcol
  END;
  RETURN NIL
END Rcol;

(* --- questions --- *)

(* real: an entry with something in it *)
PROCEDURE Real*(e: Entry): BOOLEAN;
BEGIN RETURN (e # NIL) & ~Empty(e)
END Real;

(* vspen: the vertical span mark *)
PROCEDURE Vspen*(e: Entry): BOOLEAN;
BEGIN RETURN Point(e) & S.Equal(e.s^, "\^")
END Vspen;

(* ctype: the style of entry (il, ic), 0 for a line of troff or a rule *)
PROCEDURE Ctype*(il, ic: INTEGER): INTEGER;
BEGIN
  IF Instead(il) OR (Fullbot(il) # 0) THEN RETURN 0 END;
  RETURN Style(Stynum(il), ic)
END Ctype;

PROCEDURE Fspan*(i, c: INTEGER): BOOLEAN;
BEGIN INC(c); RETURN (c < ncol) & (Ctype(i, c) = ORD("s"))
END Fspan;

(* lspan: for the last column of a span, how many columns it spans *)
PROCEDURE Lspan*(i, c: INTEGER): INTEGER;
  VAR k: INTEGER;
BEGIN
  IF Ctype(i, c) # ORD("s") THEN RETURN 0 END;
  INC(c);
  IF (c < ncol) & (Ctype(i, c) = ORD("s")) THEN RETURN 0 END;
  k := 0; DEC(c); WHILE Ctype(i, c) = ORD("s") DO INC(k); DEC(c) END;
  RETURN k
END Lspan;

PROCEDURE Ctspan*(i, c: INTEGER): INTEGER;
  VAR k: INTEGER;
BEGIN
  INC(c); k := 1;
  WHILE (c < ncol) & (Ctype(i, c) = ORD("s")) DO INC(k); INC(c) END;
  RETURN k
END Ctspan;

PROCEDURE Next*(i: INTEGER): INTEGER;
BEGIN
  WHILE i + 1 < nlin DO
    INC(i);
    IF (Fullbot(i) = 0) & ~Instead(i) THEN RETURN i END
  END;
  RETURN i
END Next;

PROCEDURE Prev*(i: INTEGER): INTEGER;
BEGIN
  DEC(i);
  WHILE (i >= 0) & ((Fullbot(i) # 0) OR Instead(i)) DO DEC(i) END;
  RETURN i
END Prev;

(* vspand: entry (ir, ij) is part of a vertical span *)
PROCEDURE Vspand*(ir, ij: INTEGER; ifform: BOOLEAN): BOOLEAN;
BEGIN
  IF (ir < 0) OR (ir >= nlin) OR Instead(ir) THEN RETURN FALSE END;
  IF ~ifform & (Ctype(ir, ij) = ORD("^")) THEN RETURN TRUE END;
  IF table[ir] = NIL THEN RETURN FALSE END;
  IF Rcol(ir, ij) # NIL THEN RETURN FALSE END;
  IF Fullbot(ir) # 0 THEN RETURN FALSE END;
  RETURN Vspen(Col(ir, ij))
END Vspand;

(* barent: a rule as an entry ("_", "=", "\_", "\="): "-" or "=";
   1 for no entry or a text block *)
PROCEDURE Barent*(e: Entry): INTEGER;
  VAR k: INTEGER;
BEGIN
  IF ~Point(e) THEN RETURN 1 END;
  k := 0; IF e.s[0] = "\" THEN k := 1 END;
  IF e.s[k] = 0X THEN RETURN 0 END;  (* "\" alone *)
  IF e.s[k + 1] # 0X THEN RETURN 0 END;
  IF e.s[k] = "_" THEN RETURN ORD("-")
  ELSIF e.s[k] = "=" THEN RETURN ORD("=")
  END;
  RETURN 0
END Barent;

(* thish: the rule in entry (i, c): "-", "=", 1 for nothing to say, 0 for
   data *)
PROCEDURE Thish*(i, c: INTEGER): INTEGER;
  VAR t: INTEGER; s: Entry;
BEGIN
  IF (c < 0) OR (i < 0) THEN RETURN 0 END;
  t := Ctype(i, c);
  IF (t = ORD("_")) OR (t = ORD("-")) THEN RETURN ORD("-") END;
  IF t = ORD("=") THEN RETURN t END;
  IF t = ORD("^") THEN RETURN 1 END;
  IF Fullbot(i) # 0 THEN RETURN Fullbot(i) END;
  IF t = ORD("s") THEN RETURN Thish(i, c - 1) END;
  IF t = 0 THEN RETURN 1 END;
  IF t = ORD("a") THEN s := Rcol(i, c) ELSE s := Col(i, c) END;
  IF (s = NIL) OR Empty(s) THEN RETURN 1 END;
  IF Vspen(s) THEN RETURN 1 END;
  t := Barent(s);
  RETURN t
END Thish;

(* allh: every entry of line i a rule, and at least one *)
PROCEDURE Allh*(i: INTEGER): BOOLEAN;
  VAR c, k: INTEGER; one: BOOLEAN;
BEGIN
  IF Fullbot(i) # 0 THEN RETURN TRUE END;
  one := FALSE;
  FOR c := 0 TO ncol - 1 DO
    k := Thish(i, c);
    IF k = 0 THEN RETURN FALSE END;
    IF k # 1 THEN one := TRUE END
  END;
  RETURN one
END Allh;

(* Atop: whether line i has only rules and troff requests above it, so
   that a vertical line begun there begins at the top of the table
   (TblRun.DefTail) *)
PROCEDURE Atop*(i: INTEGER): BOOLEAN;
  VAR j: INTEGER;
BEGIN
  j := 0; WHILE (j < i) & (Allh(j) OR Instead(j)) DO INC(j) END;
  RETURN j = i
END Atop;

(* lefdata: the vertical line left of entry (i, c): 0, 1 or 2 *)
PROCEDURE Lefdata*(i, c: INTEGER): INTEGER;
  VAR ck, k: INTEGER;
BEGIN
  IF i >= nlin THEN i := nlin - 1 END;
  IF Ctype(i, c) = ORD("s") THEN
    ck := c; WHILE Ctype(i, ck) = ORD("s") DO DEC(ck) END;
    IF Thish(i, ck) = 0 THEN RETURN 0 END
  END;
  k := Lefline(Stynum(i), c);
  IF k > 0 THEN RETURN k END;
  IF dboxflg & (c = 0) THEN RETURN 2 END;
  IF allflg THEN RETURN 1 END;
  IF boxflg & (c = 0) THEN RETURN 1 END;
  RETURN 0
END Lefdata;

(* left: the line where the vertical line left of entry (i, c), ending
   there, starts, and its kind in lwid; -1 if none ends there *)
PROCEDURE LeftStart*(i, c: INTEGER; VAR lwid: INTEGER): INTEGER;
  VAR kind, li, lj: INTEGER;
BEGIN
  lwid := 0; li := 0;
  kind := Lefdata(i, c);
  IF kind = 0 THEN RETURN -1 END;
  IF (i + 1 < nlin) & (Lefdata(Next(i), c) = kind) THEN RETURN -1 END;
  WHILE (i >= 0) & (Lefdata(i, c) = kind) DO li := i; i := Prev(li) END;
  IF Prev(li) = -1 THEN li := 0 END;
  lwid := kind;
  FOR lj := i + 1 TO li - 1 DO
    IF Instead(lj) & S.Equal(instead[lj]^, ".TH") THEN RETURN li END
  END;
  FOR lj := i + 1 TO li - 1 DO
    IF Fullbot(lj) # 0 THEN li := lj END
  END;
  RETURN li
END LeftStart;

(* getstop: numbers the lines where vertical lines start *)
PROCEDURE Getstop*;
  VAR i, c, k, junk, stopp: INTEGER; j: LONGINT;
BEGIN
  FOR j := 0 TO LEN(linestop^) - 1 DO linestop[j] := 0 END;
  stopp := 1;
  FOR i := 0 TO nlin - 1 DO
    FOR c := 0 TO ncol - 1 DO
      k := LeftStart(i, c, junk);
      IF (k >= 0) & (linestop[k] = 0) THEN INC(stopp); linestop[k] := stopp END
    END
  END;
  IF boxflg OR allflg OR dboxflg THEN linestop[0] := 1 END
END Getstop;

PROCEDURE Midbcol(i, c: INTEGER): INTEGER;
  VAR ct: INTEGER;
BEGIN
  ct := Ctype(i, c);
  WHILE ct = ORD("s") DO DEC(c); ct := Ctype(i, c) END;
  IF (ct = ORD("-")) OR (ct = ORD("=")) THEN RETURN ct END;
  RETURN Barent(Col(i, c))
END Midbcol;

(* midbar: the rule across entry (i, c), or the one before *)
PROCEDURE Midbar*(i, c: INTEGER): INTEGER;
  VAR k: INTEGER;
BEGIN
  k := Midbcol(i, c);
  IF (k = 0) & (c > 0) THEN k := Midbcol(i, c - 1) END;
  RETURN k
END Midbar;

PROCEDURE Up1(i: INTEGER): INTEGER;
BEGIN
  DEC(i);
  WHILE Instead(i) & (i > 0) DO DEC(i) END;
  RETURN i
END Up1;

(* interv: how vertical lines meet a rule at line i, column c *)
PROCEDURE Interv*(i, c: INTEGER): INTEGER;
  VAR ku, kl: INTEGER;
BEGIN
  IF (c >= ncol) OR (c = 0) THEN
    IF dboxflg THEN
      IF i = 0 THEN RETURN Bot END;
      IF i >= nlin THEN RETURN Top END;
      RETURN Thru
    END;
    IF c >= ncol THEN RETURN 0 END
  END;
  IF i > 0 THEN ku := Lefdata(i - 1, c) ELSE ku := 0 END;
  IF i + 1 >= nlin THEN kl := 0
  ELSIF Allh(i) THEN kl := Lefdata(i + 1, c)
  ELSE kl := Lefdata(i, c)
  END;
  IF (ku = 2) & (kl = 2) THEN RETURN Thru END;
  IF ku = 2 THEN RETURN Top END;
  IF kl = Bot THEN RETURN 2 END;
  RETURN 0
END Interv;

(* interh: how double rules meet a vertical line at line i, column c *)
PROCEDURE Interh*(i, c: INTEGER): INTEGER;
  VAR kl, kr: INTEGER;
BEGIN
  IF (Fullbot(i) = ORD("=")) OR dboxflg & ((i = 0) OR (i >= nlin - 1)) THEN
    IF c = ncol THEN RETURN Left END;
    IF c = 0 THEN RETURN Right END;
    RETURN Thru
  END;
  IF i >= nlin THEN RETURN 0 END;
  IF c > 0 THEN kl := Thish(i, c - 1) ELSE kl := 0 END;
  IF (kl <= 1) & (i > 0) & Allh(Up1(i)) THEN
    IF c > 0 THEN kl := Thish(Up1(i), c - 1) ELSE kl := 0 END
  END;
  kr := Thish(i, c);
  IF (kr <= 1) & (i > 0) & Allh(Up1(i)) THEN
    IF c > 0 THEN kr := Thish(Up1(i), c) ELSE kr := 0 END
  END;
  IF (kl = ORD("=")) & (kr = ORD("=")) THEN RETURN Thru END;
  IF kl = ORD("=") THEN RETURN Left END;
  IF kr = ORD("=") THEN RETURN Right END;
  RETURN 0
END Interh;

BEGIN
  maxHead := 0; maxCol := 0;
  style := NIL; cll := NIL;
  last := S.New("");
  NewLines
END TblTable.
