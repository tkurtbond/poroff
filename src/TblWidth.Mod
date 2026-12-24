MODULE TblWidth;
(*
 * Translated from C to Oberon-2 for poroff, from the Heirloom
 * Documentation Tools (heirloom-doctools, 2e9b0c6).
 * Portions Copyright (c) 2026 T. Kurt Bond
 *)
(* TblWidth: before a table is written, which parts of each column are
   used, the two bytes that delimit troff's \w and fields, and the troff
   that measures the columns and sets their tab stops in registers.

   Ported from heirloom-doctools' tbl, at 2e9b0c6: tb.c (checkuse),
   tc.c (choochar), t6.c (maktab, wide, filler), under its licence, the
   Regents of the University of California's
   (LICENSE.d/BERKELEY.LICENSE). Its header:

	Copyright (c) 1984, 1986, 1987, 1988, 1989 AT&T
	  All Rights Reserved

	Copyright (c) 1980 Regents of the University of California.
	All rights reserved. The Berkeley software License Agreement
	specifies the terms and conditions for redistribution.

	Copyright (c) 1983, 1984 1985, 1986, 1987, 1988, Sun Microsystems, Inc.
	All Rights Reserved.

	from OpenSolaris "t6.c	1.5	05/06/02 SMI"	 SVr4.0 1.1

	Portions Copyright (c) 2005 Gunnar Ritter, Freiburg i. Br., Germany

   What the C does, which this keeps:
   - The delimiters are the first bytes of two lists that no entry of
     the table holds; bytes from 128 up in entries don't count.
   - Each column is measured twice, its strings first, then, after its
     text blocks' diversions are run, its text blocks, so that a column
     of text blocks is as wide as its widest string.
   Bugs in the C that poroff fixes (docs/user/differences.md):
   - wide() takes a font whose name begins with a byte from 128 up as
     no font (it tests the first byte, a signed char, for > 0). Here a
     font is a font if it has a name.

   Changed by decision (PLAN.md, Phase 4.3, 2026-11-23), as GNU tbl
   does: an entry wider than the k+1 columns it spans widens all of
   them by an equal share of what it needs beyond them. The C divided
   that by k and gave it to all but the last column, which kept the
   width of its own entries. *)

IMPORT RoffOut, S := RoffStrings, In := TblInput, T := TblTable, Tr := TblTroff;

TYPE
  Flags = POINTER TO ARRAY OF BOOLEAN;

VAR
  first, second: ARRAY 80 OF CHAR;  (* the delimiters to choose from *)

PROCEDURE Str(s-: ARRAY OF CHAR);
BEGIN RoffOut.String(s)
END Str;

PROCEDURE Int(n: LONGINT);
BEGIN RoffOut.Int(n)
END Int;

PROCEDURE Ln;
BEGIN RoffOut.Char(0AX)
END Ln;

(* Reg: "\n(" n *)
PROCEDURE Reg(n: INTEGER);
BEGIN Str("\n("); Int(n)
END Reg;

(* IfLess: ".if \n(a<\n(b .nr a \n(b", a set to b if less *)
PROCEDURE IfLess(a, b: INTEGER);
BEGIN
  Str(".if "); Reg(a); RoffOut.Char("<"); Reg(b); Str(" .nr "); Int(a);
  RoffOut.Char(" "); Reg(b); Ln
END IfLess;

(* checkuse: which columns have entries, and which have numbers' left
   and right parts *)
PROCEDURE CheckUse*;
  VAR i, c, k: INTEGER; col, rcol: T.Entry;
BEGIN
  FOR c := 0 TO T.ncol - 1 DO
    T.used[c] := 0; T.lused[c] := 0; T.rused[c] := 0;
    FOR i := 0 TO T.nlin - 1 DO
      IF ~T.Instead(i) & (T.Fullbot(i) = 0) THEN
        k := T.Ctype(i, c);
        col := T.Col(i, c); rcol := T.Rcol(i, c);
        IF (k = ORD("-")) OR (k = ORD("=")) THEN
          (* a rule uses nothing *)
        ELSIF (k = ORD("n")) OR (k = ORD("a")) THEN
          IF T.Real(rcol) THEN T.rused[c] := 1
          ELSIF T.Real(col) THEN T.used[c] := 1
          END;
          IF (rcol # NIL) & T.Real(col) THEN T.lused[c] := 1 END
        ELSIF T.Real(col) THEN
          T.used[c] := 1
        END
      END
    END
  END
END CheckUse;

PROCEDURE Mark(e: T.Entry; VAR had: ARRAY OF BOOLEAN);
  VAR i: LONGINT;
BEGIN
  IF T.Point(e) THEN
    i := 0;
    WHILE e.s[i] # 0X DO
      IF e.s[i] < 80X THEN had[ORD(e.s[i])] := TRUE END;
      INC(i)
    END
  END
END Mark;

PROCEDURE Choose(list-: ARRAY OF CHAR; VAR had: ARRAY OF BOOLEAN): CHAR;
  VAR i: LONGINT;
BEGIN
  i := 0;
  WHILE list[i] # 0X DO
    IF ~had[ORD(list[i])] THEN RETURN list[i] END;
    INC(i)
  END;
  RETURN 0X
END Choose;

(* choochar: F1 and F2, two bytes no entry holds; FALSE, after the
   message, if there are none *)
PROCEDURE ChooChar*(): BOOLEAN;
  VAR had: ARRAY 128 OF BOOLEAN; i, c, k: INTEGER;
BEGIN
  FOR i := 0 TO 127 DO had[i] := FALSE END;
  FOR i := 0 TO T.nlin - 1 DO
    IF ~T.Instead(i) & (T.Fullbot(i) = 0) THEN
      FOR c := 0 TO T.ncol - 1 DO
        k := T.Ctype(i, c);
        IF (k # 0) & (k # ORD("-")) & (k # ORD("=")) THEN
          Mark(T.Col(i, c), had); Mark(T.Rcol(i, c), had)
        END
      END
    END
  END;
  T.F1 := Choose(first, had);
  IF T.F1 # 0X THEN had[ORD(T.F1)] := TRUE END;
  T.F2 := Choose(second, had);
  IF (T.F1 = 0X) OR (T.F2 = 0X) THEN
    In.Error("couldn't find characters to use for delimiters");
    RETURN FALSE
  END;
  RETURN TRUE
END ChooChar;

(* filler: the entry is \R, a character repeated across its column *)
PROCEDURE Filler*(e: T.Entry): BOOLEAN;
BEGIN RETURN T.Point(e) & (e.s[0] = "\") & (e.s[1] = "R")
END Filler;

(* wide: troff's width of entry e in font fn and size sz *)
PROCEDURE Wide*(e: T.Entry; fn-, sz-: ARRAY OF CHAR);
BEGIN
  IF T.Point(e) THEN
    Str("\w"); RoffOut.Char(T.F1);
    Tr.Putfont(fn); Tr.Putsize(sz);
    Str(e.s^);
    IF fn[0] # 0X THEN Tr.Putfont("P") END;
    IF sz[0] # 0X THEN Tr.Putsize("0") END;
    RoffOut.Char(T.F1)
  ELSIF e # NIL THEN
    Tr.Nreg(e.tex, "-")
  END
END Wide;

(* WideOf: wide, for entry e in the font and size of line i's format
   for column c *)
PROCEDURE WideOf(e: T.Entry; i, c: INTEGER);
  VAR fn, sz: S.String;
BEGIN
  fn := T.Font(T.Stynum(i), c); sz := T.Csize(T.Stynum(i), c);
  Wide(e, fn^, sz^)
END WideOf;

(* Measure: an entry's width into TMP, and register r made at least
   that *)
PROCEDURE Measure(e: T.Entry; i, c, r: INTEGER);
BEGIN
  Str(".nr "); Int(T.Tmp); RoffOut.Char(" "); WideOf(e, i, c); Ln;
  IfLess(r, T.Tmp)
END Measure;

PROCEDURE ZeroS1S2;
BEGIN
  Str(".nr "); Int(T.S1); Str(" 0"); Ln; Str(".nr "); Int(T.S2); Str(" 0"); Ln
END ZeroS1S2;

(* Entry: the troff that measures entry (ilin, icol), on pass text (0
   for strings, 1 for text blocks) *)
PROCEDURE Entry(ilin, icol, text: INTEGER; doubled, acase: Flags);
  VAR vforml, il, t: INTEGER; s, r: T.Entry;
BEGIN
  vforml := ilin; il := T.Prev(ilin);
  WHILE (il >= 0) & T.Vspen(T.Col(il, icol)) DO vforml := il; il := T.Prev(il) END;
  IF T.Fspan(vforml, icol) OR Filler(T.Col(ilin, icol)) THEN RETURN END;
  t := T.Ctype(vforml, icol);
  s := T.Col(ilin, icol); r := T.Rcol(ilin, icol);
  IF t = ORD("a") THEN
    acase[icol] := TRUE;
    IF T.IsText(s) & (text = 1) THEN
      IF ~doubled[icol] THEN ZeroS1S2 END;
      doubled[icol] := TRUE;
      Str(".if "); Tr.Nreg(s.tex, "-"); RoffOut.Char(">"); Reg(T.S2);
      Str(" .nr "); Int(T.S2); RoffOut.Char(" "); Tr.Nreg(s.tex, "-"); Ln
    END;
    t := ORD("n")  (* and on, as an "n" *)
  END;
  IF t = ORD("n") THEN
    IF r # NIL THEN
      IF ~doubled[icol] & (text = 0) THEN ZeroS1S2 END;
      doubled[icol] := TRUE;
      IF T.Real(s) & ~T.Vspen(s) THEN
        IF T.IsText(s) # (text = 1) THEN RETURN END;
        Measure(s, vforml, icol, T.S1)
      END;
      IF (text = 0) & T.Real(r) & ~T.Vspen(r) & (T.Barent(r) = 0) THEN
        Str(".nr "); Int(T.Tmp); Str(" \w"); RoffOut.Char(T.F1);
        IF T.Point(r) THEN Str(r.s^) END;
        RoffOut.Char(T.F1); Ln;
        IfLess(T.S2, T.Tmp)
      END;
      RETURN
    END;
    t := ORD("l")  (* and on, as an "l" *)
  END;
  IF (t = ORD("r")) OR (t = ORD("c")) OR (t = ORD("l")) THEN
    IF T.Real(s) & ~T.Vspen(s) THEN
      IF T.IsText(s) # (text = 1) THEN RETURN END;
      Measure(s, vforml, icol, icol + T.CRight)
    END
  END
END Entry;

(* Spanned: an entry that ends at column icol, spanning the k columns
   before it, widens all k+1 evenly by what it needs beyond them *)
PROCEDURE Spanned(icol: INTEGER; doubled: Flags);
  VAR ilin, k, ik: INTEGER; s: T.Entry;
BEGIN
  FOR ilin := 0 TO T.nlin - 1 DO
    k := T.Lspan(ilin, icol);
    IF k # 0 THEN
      s := T.Col(ilin, icol - k);
      IF T.Real(s) & (T.Barent(s) = 0) & ~T.Vspen(s) THEN
        Str(".nr "); Int(T.Tmp); RoffOut.Char(" "); WideOf(s, ilin, icol - k);
        FOR ik := k TO 0 BY -1 DO
          RoffOut.Char("-"); Reg(T.CRight + icol - ik);
          IF ~T.expflg & (ik > 0) THEN
            RoffOut.Char("-"); Int(T.sep[icol - ik]); RoffOut.Char("n")
          END
        END;
        Ln;
        Str(".if "); Reg(T.Tmp); Str(">0 .nr "); Int(T.Tmp); RoffOut.Char(" ");
        Reg(T.Tmp); RoffOut.Char("/"); Int(k + 1); Ln;
        Str(".if "); Reg(T.Tmp); Str("<0 .nr "); Int(T.Tmp); Str(" 0"); Ln;
        FOR ik := 0 TO k DO
          IF doubled[icol - k + ik] THEN
            Str(".nr "); Int(icol - k + ik + T.CMid); Str(" +"); Reg(T.Tmp);
            Str("/2"); Ln
          END;
          Str(".nr "); Int(icol - k + ik + T.CRight); Str(" +"); Reg(T.Tmp); Ln
        END
      END
    END
  END
END Spanned;

(* Column: the troff that finds the width of column icol, in register
   icol+CRIGHT, and of a numeric column's left part, in icol+CMID *)
PROCEDURE Column(icol: INTEGER; doubled, acase: Flags);
  VAR text, ilin, cr, cm: INTEGER;
BEGIN
  cr := icol + T.CRight; cm := icol + T.CMid;
  Str(".nr "); Int(cr); Str(" 0"); Ln;
  FOR text := 0 TO 1 DO
    IF text = 1 THEN
      (* run the text blocks' diversions, to measure them *)
      Tr.WarnOff;
      RoffOut.Char("."); Int(icol + 80); Ln; Str(".rm "); Int(icol + 80); Ln;
      Tr.WarnOn
    END;
    FOR ilin := 0 TO T.nlin - 1 DO
      IF ~T.Instead(ilin) & (T.Fullbot(ilin) = 0) THEN
        Entry(ilin, icol, text, doubled, acase)
      END
    END
  END;
  IF acase[icol] THEN
    Str(".if "); Reg(T.S2); Str(">="); Reg(cr); Str(" .nr "); Int(cr);
    RoffOut.Char(" "); Reg(T.S2); Str("u+2n"); Ln
  END;
  IF doubled[icol] THEN
    Str(".nr "); Int(cm); RoffOut.Char(" "); Reg(T.S1); Ln;
    Str(".nr "); Int(T.Tmp); RoffOut.Char(" "); Reg(cm); RoffOut.Char("+");
    Reg(T.S2); Ln;
    Str(".if "); Reg(T.Tmp); RoffOut.Char(">"); Reg(cr); Str(" .nr "); Int(cr);
    RoffOut.Char(" "); Reg(T.Tmp); Ln;
    Str(".if "); Reg(T.Tmp); RoffOut.Char("<"); Reg(cr); Str(" .nr "); Int(cm);
    Str(" +("); Reg(cr); RoffOut.Char("-"); Reg(T.Tmp); Str(")/2"); Ln
  END;
  IF T.cll[icol][0] # 0X THEN
    Str(".nr "); Int(T.Tmp); RoffOut.Char(" "); Str(T.cll[icol]^);
    RoffOut.Char("n"); Ln;
    IfLess(cr, T.Tmp)
  END;
  Spanned(icol, doubled)
END Column;

(* SumWidths: TMP set to the sum of the columns' widths *)
PROCEDURE SumWidths;
  VAR icol: INTEGER;
BEGIN
  Str(".nr "); Int(T.Tmp); Str(" 0");
  FOR icol := 0 TO T.ncol - 1 DO RoffOut.Char("+"); Reg(icol + T.CRight) END;
  Ln
END SumWidths;

(* maktab: the troff that sets the tab stops of the table: column
   icol from icol+CLEFT to icol+CRIGHT, its numbers' points at
   icol+CMID, and the table's width in TW *)
PROCEDURE MakTab*;
  VAR icol, tsep, n: INTEGER; doubled, acase: Flags; boxed, cramped: BOOLEAN;
BEGIN
  NEW(doubled, T.ncol + 1); NEW(acase, T.ncol + 1);
  FOR icol := 0 TO T.ncol DO doubled[icol] := FALSE; acase[icol] := FALSE END;
  FOR icol := 0 TO T.ncol - 1 DO Column(icol, doubled, acase) END;
  IF T.textflg THEN Tr.UnText END;
  IF T.evenflg THEN
    (* every column as wide as the widest *)
    Str(".nr "); Int(T.Tmp); Str(" 0"); Ln;
    FOR icol := 0 TO T.ncol - 1 DO
      IF T.evenup[icol] # 0 THEN
        Str(".if "); Reg(icol + T.CRight); RoffOut.Char(">"); Reg(T.Tmp);
        Str(" .nr "); Int(T.Tmp); RoffOut.Char(" "); Reg(icol + T.CRight); Ln
      END
    END;
    FOR icol := 0 TO T.ncol - 1 DO
      IF T.evenup[icol] # 0 THEN
        IF doubled[icol] THEN
          (* the point moved in proportion; the 100s keep troff's
             arithmetic from overflowing *)
          Str(".nr "); Int(icol + T.CMid); Str(" (100*"); Reg(icol + T.CMid);
          RoffOut.Char("/"); Reg(icol + T.CRight); Str(")*"); Reg(T.Tmp);
          Str("/100"); Ln
        END;
        Str(".nr "); Int(icol + T.CRight); RoffOut.Char(" "); Reg(T.Tmp); Ln
      END
    END
  END;
  (* the table's width *)
  tsep := 0;
  FOR icol := 0 TO T.ncol - 1 DO tsep := tsep + T.sep[icol] END;
  boxed := T.boxflg OR T.dboxflg OR T.allflg;
  cramped := In.utf8 OR In.tlp;
  IF T.expflg THEN
    SumWidths;
    Str(".nr "); Int(T.Tmp); Str(" \n(.l-\n(.i-"); Reg(T.Tmp);
    IF cramped & boxed THEN Str("-1n") END;
    Ln;
    IF boxed THEN INC(tsep) ELSE DEC(tsep, T.sep[T.ncol - 1]) END;
    Str(".nr "); Int(T.Tmp); RoffOut.Char(" "); Reg(T.Tmp); RoffOut.Char("/");
    Int(tsep); Ln;
    Str(".if "); Reg(T.Tmp); Str("<1n .nr "); Int(T.Tmp); Str(" 1n"); Ln
  ELSIF T.xcolflg # 0 THEN
    SumWidths;
    IF ~boxed THEN n := -1 ELSIF cramped THEN n := 2 ELSE n := 1 END;
    Str(".nr "); Int(T.Tmp); Str(" \n(.l-\n(.i-"); Reg(T.Tmp); RoffOut.Char("-");
    Int(tsep + n); Str("n/"); Int(T.xcolflg); Ln;
    FOR icol := 0 TO T.ncol - 1 DO
      IF T.xcol[icol] # 0 THEN
        Str(".nr "); Int(icol + T.CRight); Str(" +"); Reg(T.Tmp); Ln
      END
    END;
    Str(".nr "); Int(T.Tmp); Str(" 1n"); Ln
  ELSE
    Str(".nr "); Int(T.Tmp); Str(" 1n"); Ln
  END;
  (* the stops, each column after the last and its separation *)
  Str(".nr "); Int(T.CRight - 1); Str(" 0"); Ln;
  IF boxed OR T.left1flg THEN tsep := 1 ELSE tsep := 0 END;
  FOR icol := 0 TO T.ncol - 1 DO
    Str(".nr "); Int(icol + T.CLeft); RoffOut.Char(" "); Reg(icol + T.CRight - 1);
    Str("+("); Int(tsep); RoffOut.Char("*"); Reg(T.Tmp); RoffOut.Char(")"); Ln;
    Str(".nr "); Int(icol + T.CRight); Str(" +"); Reg(icol + T.CLeft); Ln;
    IF doubled[icol] THEN
      Str(".nr "); Int(icol + T.CMid); Str(" +"); Reg(icol + T.CLeft); Ln
    END;
    tsep := T.sep[icol]
  END;
  IF T.rightl # 0 THEN
    Str(".nr "); Int(T.ncol + T.CRight - 1); Str(" ("); Reg(T.ncol + T.CLeft - 1);
    RoffOut.Char("+"); Reg(T.ncol + T.CRight - 2); Str(")/2"); Ln
  END;
  Str(".nr TW "); Reg(T.ncol + T.CRight - 1); Ln;
  IF boxed THEN
    Str(".nr TW +"); Int(T.sep[T.ncol - 1]); RoffOut.Char("*"); Reg(T.Tmp); Ln
  END;
  Str(".if t .if \n(TW>\n(.l .tm Table at line "); Int(In.iline - 1);
  Str(" file "); Str(In.ifile^); Str(" is too wide - \n(TW units"); Ln
END MakTab;

BEGIN
  (* as the C's lists, which begin with the bytes 2, 3, 5, 6 and 7 *)
  first := "#####!%&#/?,:;<=>@`^~_{}+-*ABCDEFGHIJKMNOPQRSTUVWXYZabcdefgjkoqrstwxyz";
  first[0] := 2X; first[1] := 3X; first[2] := 5X; first[3] := 6X; first[4] := 7X;
  second := "#####:_~^`@;,<=>#%&!/?{}+-*ABCDEFGHIJKMNOPQRSTUVWXZabcdefgjkoqrstuwxyz";
  second[0] := 2X; second[1] := 3X; second[2] := 5X; second[3] := 6X; second[4] := 7X
END TblWidth.
