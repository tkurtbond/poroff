MODULE TblPut;
(*
 * Translated from C to Oberon-2 for poroff, from the Heirloom
 * Documentation Tools (heirloom-doctools, 2e9b0c6).
 * Portions Copyright (c) 2026 T. Kurt Bond
 *)
(* TblPut: the troff for one row of a table: its tab stops, its entries
   in troff's fields, the vertical lines left of each, its rules, and
   its text blocks, put in place after the row.

   Ported from heirloom-doctools' tbl, at 2e9b0c6: t8.c (putline,
   puttext, funnies), t7.c (runtabs, ifline), under its licence, the
   Regents of the University of California's
   (LICENSE.d/BERKELEY.LICENSE). Its header:

	Copyright (c) 1984, 1986, 1987, 1988, 1989 AT&T
	  All Rights Reserved

	Copyright (c) 1980 Regents of the University of California.
	All rights reserved. The Berkeley software License Agreement
	specifies the terms and conditions for redistribution.

	Copyright (c) 1983, 1984 1985, 1986, 1987, 1988, Sun Microsystems, Inc.
	All Rights Reserved.

	from OpenSolaris "t8.c	1.5	05/06/02 SMI"	 SVr4.0 1.1

	Portions Copyright (c) 2005 Gunnar Ritter, Freiburg i. Br., Germany

   What the C does, which this keeps:
   - The row before a vertical span's entry, ip, is kept from column to
     column, but it is the same row for every column of a row.
   Bugs in the C that poroff fixes (docs/user/differences.md):
   - "Data ignored on table line <n>", for an entry in a column of
     rules, is given at .TE's line, and n is the row's index among the
     table's lines, its rules and troff requests counted too. Here it
     is "line <the entry's own>: Data ignored in column <c>" (decisions
     of 2026-11-23).
   - ifline() reads the byte after the end of the entry "\".
   - A vertically spanned number (n or a) moves up to its span by the
     last column's t (cmidx) and back down by its own, so it is placed
     wrongly and the rest of the row is moved up or down. Here each
     column uses its own (decision of 2026-11-23).
   - The font is saved in register 31, ".nr 31 \n(.f", to be set back
     after an entry in a font of its own. The C means to do it for a
     row with such an entry, but tests the font names' addresses, never
     0, so it does it for every row with an entry. Here only a row that
     writes "\f\n(31" does it (decision of 2026-11-23).
   - A text block in a column of rules: the C reports it as "Data
     ignored", and then writes it (or crashes first, as heirloom's
     does): ".nr 37 " unended, as the column has no format letter, the
     next request on the same line, and the block over the next
     column. Here it is ignored as reported, as an entry that isn't a
     block is, and as GNU tbl does (decision of 2026-11-23).
   - A font whose name begins with a byte from 128 up isn't changed
     back after an entry or a text block (the C tests the first byte,
     a signed char, for > 0). Here it is. *)

IMPORT RoffOut, RoffDiag, S := RoffStrings, In := TblInput, T := TblTable,
  Tr := TblTroff, W := TblWidth, L := TblLine, V := TblVert;

VAR
  once: BOOLEAN;  (* a row has been written, for allflg's rules *)

PROCEDURE Str(s-: ARRAY OF CHAR);
BEGIN RoffOut.String(s)
END Str;

PROCEDURE Int(n: LONGINT);
BEGIN RoffOut.Int(n)
END Int;

PROCEDURE Ln;
BEGIN RoffOut.Char(0AX)
END Ln;

PROCEDURE Ch(n: INTEGER);
BEGIN RoffOut.Char(CHR(n MOD 100H))
END Ch;

(* Reg: "\n(" n "u" *)
PROCEDURE RegU(n: INTEGER);
BEGIN Str("\n("); Int(n); RoffOut.Char("u")
END RegU;

(* ifline: the rule an entry stands for, "_" or "=", alone or after a
   backslash: "-" or "=", else 0 *)
PROCEDURE Ifline*(e: T.Entry): INTEGER;
  VAR k: INTEGER;
BEGIN
  IF ~T.Point(e) OR (e.s[0] = 0X) THEN RETURN 0 END;
  k := 0; IF e.s[0] = "\" THEN k := 1 END;
  IF (e.s[k] = 0X) OR (e.s[k + 1] # 0X) THEN RETURN 0 END;
  IF e.s[k] = "_" THEN RETURN ORD("-")
  ELSIF e.s[k] = "=" THEN RETURN ORD("=")
  END;
  RETURN 0
END Ifline;

(* runtabs: the tab stops of row ldata, in the format of row lform *)
PROCEDURE RunTabs*(lform, ldata: INTEGER);
  VAR c, ct, vforml, lf: INTEGER; split: BOOLEAN;
BEGIN
  Str(".ta ");
  FOR c := 0 TO T.ncol - 1 DO
    vforml := lform; lf := T.Prev(lform);
    WHILE (lf >= 0) & T.Vspen(T.Col(lf, c)) DO vforml := lf; lf := T.Prev(lf) END;
    IF ~T.Fspan(vforml, c) THEN
      ct := T.Ctype(vforml, c);
      split := ((ct = ORD("a")) OR (ct = ORD("n"))) & (T.Rcol(ldata, c) # NIL);
      IF (ct = ORD("n")) OR (ct = ORD("a")) OR (ct = ORD("c"))
          OR (ct = ORD("l")) OR (ct = ORD("r")) THEN
        IF split & (T.lused[c] # 0) THEN RegU(c + T.CMid); RoffOut.Char(" ") END;
        IF split & (T.rused[c] # 0)
            OR ~split & (T.used[c] + T.lused[c] # 0) THEN
          RegU(c + T.CRight); RoffOut.Char(" ")
        END
      ELSIF ct = ORD("s") THEN
        IF T.Lspan(lform, c) # 0 THEN RegU(c + T.CRight); RoffOut.Char(" ") END
      END
    END
  END;
  Ln
END RunTabs;

(* puttext: a string entry in its font and size, the font then restored
   from register 31 *)
PROCEDURE PutText(e: T.Entry; fn-, size-: ARRAY OF CHAR);
BEGIN
  IF T.Point(e) THEN
    Tr.Putfont(fn); Tr.Putsize(size);
    Str(e.s^);
    IF fn[0] # 0X THEN Str("\f\n(31") END;
    IF size[0] # 0X THEN Tr.Putsize("0") END
  END
END PutText;

(* Bar: the vertical line drawn on terminals: |, or a box-drawing
   character *)
PROCEDURE Bar(lwid: INTEGER);
BEGIN
  IF In.tlp THEN RoffOut.Char("|")
  ELSIF lwid = 2 THEN Str("\U'2551'")
  ELSE Str("\U'2502'")
  END
END Bar;

(* funnies: the text blocks of row lin, in the format of row stl, each
   put in its place after the row, and the vertical lines drawn down to
   the lowest of them *)
(* Ignored: whether PutLine, writing row nl (line i) of the table,
   reports column c's entry as "Data ignored", being in a column of
   rules. It follows PutLine's column loop, which see. A text block
   there is dropped too: the C wrote it, after the message, with an
   unended ".nr 37 " and over the next column, if it didn't crash. *)
PROCEDURE Ignored(i, nl, c: INTEGER): BOOLEAN;
  VAR vforml, lf, ct: INTEGER;
BEGIN
  IF (T.rightl # 0) & (c + 1 = T.ncol) THEN RETURN FALSE END;
  vforml := i; lf := T.Prev(nl);
  WHILE (lf >= 0) & T.Vspen(T.Col(lf, c)) DO vforml := lf; lf := T.Prev(lf) END;
  ct := T.Ctype(vforml, c);
  RETURN ((ct = ORD("-")) OR (ct = ORD("="))) & T.Real(T.Col(nl, c))
END Ignored;

PROCEDURE Funnies(stl, lin: INTEGER);
  VAR c, pl, lwid, dv, lf, ct: INTEGER; s: T.Entry; fn: S.String;
BEGIN
  ct := 0; lwid := 0;
  Str(".mk ##"); Ln;  (* where the row is *)
  Str(".nr "); Int(T.S1); Str(" \n(##"); Ln;  (* the lowest so far *)
  FOR c := 0 TO T.ncol - 1 DO
    s := T.Col(lin, c);
    IF T.IsText(s) & ~Ignored(stl, lin, c) THEN
      Str(".sp |\n(##u-1v"); Ln;
      Str(".nr "); Int(T.SInd); RoffOut.Char(" ");
      pl := stl;
      LOOP
        IF pl < 0 THEN EXIT END;
        ct := T.Ctype(pl, c);
        IF T.Letter(ct) THEN EXIT END;
        pl := T.Prev(pl)
      END;
      IF (ct = ORD("n")) OR (ct = ORD("c")) THEN
        Str("(\n("); Int(c + T.CLeft); Str("u+\n("); Int(c - 1 + T.Ctspan(lin, c) + T.CRight);
        Str("u-"); Tr.Nreg(s.tex, "-"); Str("u)/2u"); Ln
      ELSIF ct = ORD("l") THEN RegU(c + T.CLeft); Ln
      ELSIF ct = ORD("a") THEN RegU(c + T.CMid); Ln
      ELSIF ct = ORD("r") THEN
        Str("\n("); Int(c + T.CRight); Str("u-"); Tr.Nreg(s.tex, "-"); RoffOut.Char("u"); Ln
      END;
      Str(".in +"); RegU(T.SInd); Ln;
      fn := T.Font(T.Stynum(stl), c);
      Tr.Putfont(fn^);
      pl := T.Prev(stl);
      IF (stl > 0) & (pl >= 0) & T.Vspen(T.Col(pl, c)) THEN
        Str(".sp |\n(^"); Ch(ORD("a") + c); RoffOut.Char("u"); Ln;
        IF T.Ctop(T.Stynum(stl), c) = 0 THEN
          Str(".nr "); Int(T.Tmp); Str(" \n(#-u-\n(^"); Ch(ORD("a") + c);
          RoffOut.Char("-"); Tr.Nreg(s.tex, "|"); Str("+1v"); Ln;
          Str(".if \n("); Int(T.Tmp); Str(">0 .sp \n("); Int(T.Tmp); Str("u/2u"); Ln
        END
      END;
      IF s.tex < 128 THEN RoffOut.Char("."); Ch(s.tex); RoffOut.Char("+"); Ln
      ELSE Str(".do "); Int(s.tex); RoffOut.Char("+"); Ln
      END;
      Str(".in -"); RegU(T.SInd); Ln;
      IF fn[0] # 0X THEN Tr.Putfont("P") END;
      Str(".mk "); Int(T.S2); Ln;
      Str(".if \n("); Int(T.S2); Str(">\n("); Int(T.S1); Str(" .nr "); Int(T.S1);
      Str(" \n("); Int(T.S2); Ln
    END
  END;
  Str(".sp |"); RegU(T.S1); Ln;
  dv := 0;
  FOR c := 0 TO T.ncol - 1 DO
    IF In.utf8 OR In.tlp THEN
      lwid := T.Lefdata(stl, c);
      IF lwid # 0 THEN
        IF dv = 0 THEN Str(".sp -1"); Ln END;
        INC(dv, 2);
        L.Tohcol(c);
        Str("\L'-(\n("); Int(T.S1); Str("u-\n(##u)"); Bar(lwid); RoffOut.Char("'");
        Str("\v'\n("); Int(T.S1); Str("u-\n(##u'")
      END
    ELSIF stl + 1 < T.nlin THEN
      lf := T.LeftStart(stl, c, lwid);
      IF lf >= 0 THEN
        IF dv = 0 THEN Str(".sp -1"); Ln END;
        INC(dv, 2);
        L.Tohcol(c);
        V.DrawVert(lf, stl, c, lwid)
      END
    END
  END;
  IF (In.utf8 OR In.tlp) & (T.allflg OR T.boxflg OR T.dboxflg) THEN
    IF dv = 0 THEN Str(".sp -1"); Ln END;
    INC(dv);
    Str("\h'|\n(TWu'");
    Str("\L'-(\n("); Int(T.S1); Str("u-\n(##u)"); Bar(lwid); RoffOut.Char("'");
    Str("\v'\n("); Int(T.S1); Str("u-\n(##u'")
  END;
  IF dv # 0 THEN Ln END
END Funnies;

(* Raise: troff's move up or down to the middle of a vertical span
   in column c: sign "-" up, "" down *)
PROCEDURE Raise(sign-: ARRAY OF CHAR; c: INTEGER; cmidx: BOOLEAN);
BEGIN
  Str("\v'"); Str(sign); Str("(\n(\*(#du-\n(^"); Ch(c + ORD("a")); RoffOut.Char("u");
  IF cmidx THEN Str("-((\n(#-u-\n(^"); Ch(c + ORD("a")); Str("u)/2u)") END;
  Str(")'")
END Raise;

(* Needs: .ne for the text blocks of row nl, and whether it has any *)
PROCEDURE Needs(i, nl: INTEGER; VAR ip: INTEGER; VAR watchout: BOOLEAN);
  VAR c, nx: INTEGER; s: T.Entry;
BEGIN
  FOR c := 0 TO T.ncol - 1 DO
    s := T.Col(nl, c);
    IF s = NIL THEN
      (* nothing *)
    ELSIF T.Vspen(s) THEN
      (* the text block a vertical span begins with, below: permute has
         put it in the span's last row, which is never "\^", so the
         search ends there; the tests only make that plain *)
      ip := nl;
      LOOP
        IF ip >= T.nlin THEN EXIT END;
        s := T.Col(ip, c);
        IF ~T.Vspen(s) THEN EXIT END;
        nx := T.Next(ip);
        IF nx = ip THEN EXIT END;
        ip := nx
      END;
      IF T.IsText(s) THEN
        Str(".ne "); Tr.Nreg(s.tex, "|"); Str("u+\n(.Vu"); Ln
      END
    ELSIF T.IsText(s) & ~Ignored(i, nl, c) THEN
      Str(".ne "); Tr.Nreg(s.tex, "|"); Str("u+\n(.Vu"); Ln;
      watchout := TRUE
    END
  END
END Needs;

(* putline: row nl of the table, in the format of row i (the same, but
   for the rows that repeat at the top of each page) *)
(* Restores: whether PutLine, writing row nl (line i) of the table,
   writes column c's entry with PutText in a font of its own, and so
   "\f\n(31" after it, to set back the font saved in register 31. It
   follows PutLine's column loop, which see. *)
PROCEDURE Restores(i, nl, c: INTEGER): BOOLEAN;
  VAR vforml, lf, ct: INTEGER; s: T.Entry; fn: S.String;
BEGIN
  IF (T.rightl # 0) & (c + 1 = T.ncol) THEN RETURN FALSE END;
  vforml := i; lf := T.Prev(nl);
  WHILE (lf >= 0) & T.Vspen(T.Col(lf, c)) DO vforml := lf; lf := T.Prev(lf) END;
  fn := T.Font(T.Stynum(vforml), c);
  IF fn[0] = 0X THEN RETURN FALSE END;
  s := T.Col(nl, c);
  ct := T.Ctype(vforml, c);
  IF ((ct = ORD("n")) OR (ct = ORD("a"))) & (T.Rcol(nl, c) # NIL) THEN
    (* a number split at its point: its left part, then its right *)
    IF (T.lused[c] # 0) & T.Point(s) THEN RETURN TRUE END;
    s := T.Rcol(nl, c);
    IF T.rused[c] = 0 THEN RETURN FALSE END
  ELSIF (ct = ORD("n")) OR (ct = ORD("a")) OR (ct = ORD("c"))
      OR (ct = ORD("r")) OR (ct = ORD("l")) THEN
    IF T.used[c] = 0 THEN RETURN FALSE END
  ELSE
    RETURN FALSE
  END;
  RETURN (Ifline(s) = 0) & ~W.Filler(s) & ~T.Vspen(s) & T.Point(s)
END Restores;

PROCEDURE PutLine*(i, nl: INTEGER);
  VAR c, lf, ct, form, lwid, ip, vct, vforml, rule: INTEGER;
    watchout, vspf, exvspen, cmidx, chfont, split, skip: BOOLEAN;
    k: LONGINT;
    s, prevs: T.Entry; fn, size: S.String;
BEGIN
  ip := -1; cmidx := FALSE; watchout := FALSE; vspf := FALSE; exvspen := FALSE;
  IF T.graphics THEN Tr.SvGraph END;
  IF i = 0 THEN once := FALSE END;
  IF (i = 0) & (T.allflg OR T.boxflg OR T.dboxflg) THEN
    IF T.dboxflg THEN L.FullWide(0, ORD("=")) ELSE L.FullWide(0, ORD("-")) END
  END;
  IF ~T.Instead(nl) & (T.Fullbot(nl) = 0) THEN Needs(i, nl, ip, watchout) END;
  IF T.Linestop(nl) # 0 THEN
    Str(".mk #"); Ch(T.Linestop(nl) + ORD("a") - 1); Ln;
    IF ~T.Atop(nl) THEN  (* the line has begun (TblRun.DefTail) *)
      Str(".nr &"); Ch(T.Linestop(nl) + ORD("a") - 1); Str(" 1"); Ln
    END
  END;
  lf := T.Prev(nl);
  IF T.Instead(nl) THEN Str(T.instead[nl]^); Ln; RETURN END;
  IF T.Fullbot(nl) # 0 THEN
    ct := T.Fullbot(nl);
    IF (ct = ORD("=")) OR (ct = ORD("-")) THEN L.FullWide(nl, ct) END;
    RETURN
  END;
  FOR c := 0 TO T.ncol - 1 DO
    IF T.Vspen(T.Col(nl, c)) THEN vspf := TRUE END;
    IF (lf >= 0) & T.Vspen(T.Col(lf, c)) THEN vspf := TRUE END
  END;
  IF vspf THEN
    Str(".nr #^ \n(\*(#du"); Ln;
    Str(".nr #- \n(#^"); Ln  (* where the row is, from the bottom *)
  END;
  vspf := FALSE;
  (* The C ors in the font names' addresses, never 0, so it saved the
     font for every row; only a row that sets it back needs it. *)
  chfont := FALSE;
  FOR c := 0 TO T.ncol - 1 DO
    IF Restores(i, nl, c) THEN chfont := TRUE END
  END;
  FOR c := 0 TO T.ncol - 1 DO
    s := T.Col(nl, c);
    IF s # NIL THEN
      IF T.IsText(s) & ~Ignored(i, nl, c) THEN
        lf := T.Prev(nl);
        Tr.WarnOff;
        IF (lf >= 0) & T.Vspen(T.Col(lf, c)) THEN
          Str(".if ("); Tr.Nreg(s.tex, "|"); Str("+\n(^"); Ch(ORD("a") + c);
          Str("-1v)>\n(#- .nr #- +("); Tr.Nreg(s.tex, "|"); Str("+\n(^");
          Ch(ORD("a") + c); Str("-\n(#--1v)"); Ln
        ELSE
          Str(".if ("); Tr.Nreg(s.tex, "|"); Str("+\n(#^-1v)>\n(#- .nr #- +(");
          Tr.Nreg(s.tex, "|"); Str("+\n(#^-\n(#--1v)"); Ln
        END
      END
    END
  END;
  Tr.WarnOn;
  IF T.allflg & once THEN L.FullWide(i, ORD("-")) END;
  once := TRUE;
  RunTabs(i, nl);
  IF T.Allh(nl) & ~In.nflm THEN
    Str(".nr "); Int(T.SVs); Str(" \n(.v"); Ln;
    Str(".vs \n(.vu-\n(.sp"); Ln
  END;
  IF chfont THEN Str(".nr "); Int(T.S1); Str(" \n(.f"); Ln END;
  Str(".nr 35 1m"); Ln;
  IF (In.utf8 OR In.tlp) & (T.boxflg OR T.allflg OR T.dboxflg) THEN
    (* the right-hand line *)
    Str("\h'|\n(TWu'");
    IF In.tlp THEN RoffOut.Char("|")
    ELSIF T.dboxflg THEN Str("\U'2551'")
    ELSE Str("\U'2502'")
    END
  END;
  Str("\&");
  vct := 0;
  FOR c := 0 TO T.ncol - 1 DO
    IF In.utf8 OR In.tlp THEN
      IF c > 0 THEN prevs := T.Col(nl, c - 1) ELSE prevs := T.Col(nl, 0) END;
      lwid := T.Lefdata(i, c);
      IF (lwid # 0) & ((Ifline(prevs) = 0) OR (prevs.s[0] = "\")) THEN
        L.Tohcol(c); Bar(lwid); INC(vct, 2)
      END
    ELSIF ~watchout & (i + 1 < T.nlin) THEN
      lf := T.LeftStart(i, c, lwid);
      IF lf >= 0 THEN L.Tohcol(c); V.DrawVert(lf, i, c, lwid); INC(vct, 2) END
    END;
    IF (T.rightl = 0) OR (c + 1 # T.ncol) THEN
      vforml := i; lf := T.Prev(nl);
      WHILE (lf >= 0) & T.Vspen(T.Col(lf, c)) DO vforml := lf; lf := T.Prev(lf) END;
      form := T.Ctype(vforml, c);
      IF form # ORD("s") THEN
        ct := c + T.CLeft;
        IF form = ORD("a") THEN ct := c + T.CMid END;
        IF (form = ORD("n")) & (T.Rcol(nl, c) # NIL) & (T.lused[c] = 0) THEN
          ct := c + T.CMid
        END;
        Str("\h'|"); RegU(ct); RoffOut.Char("'")
      END;
      s := T.Col(nl, c);
      fn := T.Font(T.Stynum(vforml), c);
      size := T.Csize(T.Stynum(vforml), c);
      ct := T.Ctype(vforml, c);
      (* The C sets cmidx only where it writes a whole entry, so a split
         number's move up to its span used the last column's. *)
      cmidx := T.Ctop(T.Stynum(nl), c) = 0;
      form := 0;
      IF ((ct = ORD("n")) OR (ct = ORD("a"))) & (T.Rcol(nl, c) # NIL) THEN
        IF T.lused[c] # 0 THEN
          ip := T.Prev(nl);
          IF (ip >= 0) & T.Vspen(T.Col(ip, c)) & ~exvspen THEN
            Raise("-", c, cmidx); INC(vct); exvspen := TRUE
          END;
          RoffOut.Char(T.F1); RoffOut.Char(T.F2);
          PutText(s, fn^, size^);
          RoffOut.Char(T.F1)
        END;
        s := T.Rcol(nl, c);
        form := 1
      ELSIF (ct = ORD("n")) OR (ct = ORD("a")) OR (ct = ORD("c")) THEN form := 3
      ELSIF ct = ORD("r") THEN form := 2
      ELSIF ct = ORD("l") THEN form := 1
      ELSIF (ct = ORD("-")) OR (ct = ORD("=")) THEN
        IF T.Real(T.Col(nl, c)) THEN
          (* the entry's own line; the C named .TE's, and the row's
             index among the table's lines, rules and requests too *)
          RoffDiag.Start; RoffDiag.String(In.ifile^); RoffDiag.String(": line ");
          RoffDiag.Int(T.srcline[nl]); RoffDiag.String(": Data ignored in column ");
          RoffDiag.Int(c + 1); RoffDiag.Ln; RoffDiag.End
        END;
        L.MakeLine(i, c, ct)
      END;
      IF form # 0 THEN
        skip := FALSE;
        split := ((ct = ORD("a")) OR (ct = ORD("n"))) & (T.Rcol(nl, c) # NIL);
        IF split & (T.rused[c] # 0) OR ~split & (T.used[c] # 0) THEN
          (* form: 1 left, 2 right, 3 centred *)
          rule := Ifline(s);
          IF rule # 0 THEN
            L.MakeLine(i, c, rule); skip := TRUE
          ELSIF W.Filler(s) THEN
            (* the rest of the entry, after the \R, repeated *)
            Str("\l'|"); RegU(c + T.CRight); Str("\&");
            k := 2; WHILE s.s[k] # 0X DO RoffOut.Char(s.s[k]); INC(k) END;
            RoffOut.Char("'"); skip := TRUE
          ELSE
            ip := T.Prev(nl);
            IF (ip >= 0) & T.Vspen(T.Col(ip, c)) & ~exvspen THEN
              Raise("-", c, cmidx); INC(vct)
            END;
            RoffOut.Char(T.F1);
            IF form # 1 THEN RoffOut.Char(T.F2) END;
            IF T.Vspen(s) THEN vspf := TRUE
            ELSIF size[0] = 0X THEN PutText(s, fn^, "")
            ELSE PutText(s, fn^, size^)
            END;
            IF form # 2 THEN RoffOut.Char(T.F2) END;
            RoffOut.Char(T.F1)
          END
        END;
        (* a rule or a filler is all the column has *)
        IF ~skip THEN
          IF ip >= 0 THEN
            IF T.Vspen(T.Col(ip, c)) THEN
              exvspen := (c + 1 < T.ncol) & T.Vspen(T.Col(ip, c + 1))
                & (T.topat[c] = T.topat[c + 1])
                & (cmidx = (T.Ctop(T.Stynum(nl), c + 1) = 0))
                & (T.LeftStart(i, c + 1, lwid) < 0);
              IF ~exvspen THEN Raise("", c, cmidx); INC(vct) END
            ELSE
              exvspen := FALSE
            END
          END;
          (* where gcos needed its lines split *)
          IF vct > 7 THEN Ln; Str(".sp -1"); Ln; Str("\&"); vct := 0 END
        END
      END
    END
  END;
  Ln;
  IF T.Allh(nl) & ~In.nflm THEN Str(".vs \n("); Int(T.SVs); RoffOut.Char("u"); Ln END;
  IF watchout THEN Funnies(i, nl) END;
  IF vspf THEN
    FOR c := 0 TO T.ncol - 1 DO
      IF T.Vspen(T.Col(nl, c)) & ((nl = 0) OR (T.Prev(nl) < 0) OR ~T.Vspen(T.Col(T.Prev(nl), c))) THEN
        Str(".nr ^"); Ch(ORD("a") + c); Str(" \n(#^u"); Ln;
        T.topat[c] := nl
      END
    END
  END
END PutLine;

BEGIN
  once := FALSE
END TblPut.
