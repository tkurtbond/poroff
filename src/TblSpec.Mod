MODULE TblSpec;
(*
 * Translated from C to Oberon-2 for poroff, from the Heirloom
 * Documentation Tools (heirloom-doctools, 2e9b0c6).
 * Portions Copyright (c) 2026 T. Kurt Bond
 *)
(* TblSpec: a table's options line ("box, tab(:);") and its format (the
   lines of key letters up to the one ending in a dot).

   Ported from heirloom-doctools' tbl, at 2e9b0c6: t3.c (getcomm,
   backrest), t4.c (getspec, readspec), under its licence, the Regents
   of the University of California's (LICENSE.d/BERKELEY.LICENSE). Its
   header:

	Copyright (c) 1984, 1986, 1987, 1988, 1989 AT&T
	  All Rights Reserved

	Copyright (c) 1980 Regents of the University of California.
	All rights reserved. The Berkeley software License Agreement
	specifies the terms and conditions for redistribution.

	Copyright (c) 1983, 1984 1985, 1986, 1987, 1988, Sun Microsystems, Inc.
	All Rights Reserved.

	from OpenSolaris "t3.c	1.4	05/06/02 SMI"	 SVr4.0 1.1

	Portions Copyright (c) 2005 Gunnar Ritter, Freiburg i. Br., Germany

	Portions Copyright (c) 2015 Carsten Kunze

   What the C does, which this keeps:
   - The options line is the table's first line if it has a ";" in it.
     Options are matched by their start ("boxed" is a misspelling), in
     lower or upper case. Bytes that aren't letters (digits,
     punctuation) are skipped, so "box2", "2box" and "box,center" are
     taken, as in GNU tbl.
     "left" is taken and does nothing, even after "center"; poroff
     warns of it.
   - Without parentheses, a font name has at most two bytes, and ends
     at a digit; within them, at most 100, of which only the first two
     are written (poroff warns of the rest). A size or spacing may
     have a sign and up to 20 bytes in all. A width may have 101
     bytes.

   Bugs in the C that poroff fixes (docs/user/differences.md):
   - The messages about the options line name the line after it, as
     the line has been read whole (TblInput). Here they name the line
     itself (decision of 2026-11-23).
   - The upper case of graphics is spelled GRAPICS, so GRAPHICS is an
     "Illegal option". Here both are taken, GRAPICS with a warning,
     "Misspelled global option GRAPICS taken as GRAPHICS" (decision of
     2026-11-23).
   - evenflg, set by an e in a format, is never reset, so every table
     after one with e writes the evening's ".nr 38 0" (harmless: 38 is
     set again before it is read). Here it is reset for each table
     (decision of 2026-11-23).
   - delim's second byte is not reset from one table to the next
     (harmless: it is read only after the first, which is). Here both
     are reset.
   - "left" has no upper case, so LEFT is an "Illegal option". Here it
     is taken as left (decision of 2026-11-23).
   - A point size over 36 is "unreasonable", and the table is given up.
     Here it is used, with a warning (decision of 2026-11-23).
   - An argument an option can't use is taken without a word: one on
     an option that takes none ("box(x)") is dropped, a tab's or
     decimal point's bytes after the first too, and linesize's goes
     into troff's ".nr" unchecked ("linesize(x)"); tab or
     decimalpoint with none ("tab()", "tab") sets it to byte 1, so
     that tabs separated nothing or numbers were aligned by their last
     digit; delim with one byte opens an equation that never closes,
     and with more than two uses the first two. Here each is an error
     ("Global option box takes no argument", "... takes one character",
     "... takes two characters", "... needs a number": a sign and
     digits), and the table is given up (decisions of 2026-11-23).
     "delim()" or "delim" is still no delimiters.
   - An options line whose parenthesis is not closed: the C reads on
     past the end of the line into whatever is in memory after it, and
     an option value of more than 23 bytes is written past its buffer.
     Here the line ends the value, and the line has an "Illegal
     option".
   - A font name shorter than the one before it in the same column
     kept the end of the earlier one; a size, spacing or width at its
     longest was written past its buffer. Here each is what was given.
   - A column separation before the first key letter is written before
     the start of the array; one of more than 9 digits past the end of
     a buffer. Here the first is ignored, and the second read in full
     (as the C's strtol: a value too large for 64 bits is the largest,
     and it is kept to 32 bits as the C's int keeps it).
   - A format whose last line has no entries (each column a rule or
     "^"): the C gives every data line after the first a row of its
     own before it (a rule, or nothing), and sets those lines by the
     format line after the last, which no one wrote (plain l, roman);
     with "_ ^" it crashes. Here it is an error, "last line of format
     has no entries", and the table is given up, as GNU tbl does for
     one of rules (decisions of 2026-11-23). *)

IMPORT RoffOut, RoffDiag, S := RoffStrings, In := TblInput, T := TblTable,
  Tr := TblTroff;

CONST
  NOpts = 29;
  (* what an option sets *)
  OExp = 0; OCtr = 1; OBox = 2; OAll = 3; ODbox = 4; OTab = 5;
  OLinsize = 6; ODecimal = 7; ODelim = 8; OGraphics = 9; ONokeep = 10;
  OLeft = 11;
  OGrapics = 12;  (* the C's misspelling of GRAPHICS, still taken *)
  MaxSize = 20;  (* the C's 20 bytes for a size or spacing *)

VAR
  optName: ARRAY NOpts OF ARRAY 16 OF CHAR;
  optWhat: ARRAY NOpts OF INTEGER;
  oncol: INTEGER;  (* the columns of the table's first format *)

PROCEDURE Ln;
BEGIN RoffOut.Char(0AX)
END Ln;

(* backrest: line[from ..] and a newline, to be read again *)
PROCEDURE Backrest(line-: ARRAY OF CHAR; from: LONGINT);
  VAR e: LONGINT;
BEGIN
  e := from; WHILE line[e] # 0X DO INC(e) END;
  In.Un1getc(0AH);
  WHILE e > from DO DEC(e); In.Un1getc(ORD(line[e])) END
END Backrest;

PROCEDURE Prefix(line-: ARRAY OF CHAR; at: LONGINT; name-: ARRAY OF CHAR): BOOLEAN;
  VAR i: LONGINT;
BEGIN
  i := 0;
  WHILE (name[i] # 0X) & (line[at + i] = name[i]) DO INC(i) END;
  RETURN name[i] = 0X
END Prefix;

(* Where: a warning's start, "<file>: line <n>: ", the message open *)
PROCEDURE Where(n: INTEGER);
BEGIN
  RoffDiag.Start; RoffDiag.String(In.ifile^); RoffDiag.String(": line ");
  RoffDiag.Int(n); RoffDiag.String(": ")
END Where;

(* Warn: "<file>: line <n>: <s>", a message about the options line that
   isn't an error: the table is made. The line has been read whole, so
   it is In.LastLine (the C named the next). *)
PROCEDURE Warn(s-: ARRAY OF CHAR);
BEGIN Where(In.LastLine()); RoffDiag.String(s); RoffDiag.Ln; RoffDiag.End
END Warn;

(* OptWarn: Warn's "Global option <name> <s>", the name as written *)
PROCEDURE OptWarn(name-, s-: ARRAY OF CHAR);
BEGIN
  Where(In.LastLine()); RoffDiag.String("Global option ");
  RoffDiag.String(name); RoffDiag.Char(" "); RoffDiag.String(s);
  RoffDiag.Ln; RoffDiag.End
END OptWarn;

PROCEDURE Set(what: INTEGER; name-: ARRAY OF CHAR; nb: S.String);
BEGIN
  CASE what OF
  | OExp: T.expflg := TRUE
  | OCtr: T.ctrflg := TRUE
  | OBox: T.boxflg := TRUE
  | OAll: T.allflg := TRUE
  | ODbox: T.dboxflg := TRUE
  | OTab:
    T.tab := ORD(nb[0])
  | OLinsize:
    T.linsize := TRUE;
    RoffOut.String(".nr "); RoffOut.Int(T.LSize); RoffOut.Char(" ");
    RoffOut.String(nb^); Ln
  | ODecimal:
    T.decimalpoint := ORD(nb[0])
  | ODelim:
    (* "delim()" or "delim": none, as without the option; BadArg has
       refused any other length but two *)
    IF nb[0] = 0X THEN
      T.delim1 := 0; T.delim2 := 0
    ELSE
      T.delim1 := ORD(nb[0]); T.delim2 := ORD(nb[1])
    END
  | OGraphics: T.graphics := TRUE
  | OGrapics:
    (* the C's only upper case of graphics; a warning, not an error,
       so that tables that use it still work (decision of 2026-11-23) *)
    Warn("Misspelled global option GRAPICS taken as GRAPHICS");
    T.graphics := TRUE
  | ONokeep: T.nokeep := TRUE
  | OLeft:
    (* A table is at the left margin unless centred, and left doesn't
       undo center; the C takes it only so that tables that use it
       still work. Taken, with a warning (decision of 2026-11-23). *)
    OptWarn(name, "does nothing")
  END
END Set;

(* BadArg: an error, and TRUE, if nb is no argument option what can
   take. The C took any argument and used what it could: one on an
   option that takes none was dropped, a tab or decimal point's bytes
   after the first too, and linesize's went into troff's ".nr"
   unchecked; tab or decimalpoint with none, "tab()" or "tab", set it
   to byte 1, so that a table's tabs separated nothing, or its numbers
   were aligned by their last digit; delim with one byte opened an
   equation that never closed, and with more than two used the first
   two. Here each is an error and the table is given up (decisions of
   2026-11-23). An empty one, "box()", is none, and "delim()" or
   "delim" is no delimiters, as without the option. *)
PROCEDURE BadArg(what: INTEGER; name-: ARRAY OF CHAR; nb-: ARRAY OF CHAR): BOOLEAN;
  VAR i: LONGINT; msg: S.String;
BEGIN
  msg := NIL;
  CASE what OF
  | OTab, ODecimal:
    IF (nb[0] = 0X) OR (nb[1] # 0X) THEN
      msg := S.Concat3("Global option ", name, " takes one character")
    END
  | OLinsize:
    (* a point size, with a sign for one relative to the current *)
    i := 0; IF (nb[0] = "+") OR (nb[0] = "-") THEN i := 1 END;
    IF (nb[i] < "0") OR (nb[i] > "9") THEN
      msg := S.Concat3("Global option ", name, " needs a number")
    ELSE
      WHILE (nb[i] >= "0") & (nb[i] <= "9") DO INC(i) END;
      IF nb[i] # 0X THEN
        msg := S.Concat3("Global option ", name, " needs a number")
      END
    END
  | ODelim:
    IF (nb[0] # 0X) & ((nb[1] = 0X) OR (nb[2] # 0X)) THEN
      msg := S.Concat3("Global option ", name, " takes two characters")
    END
  ELSE
    IF nb[0] # 0X THEN
      msg := S.Concat3("Global option ", name, " takes no argument")
    END
  END;
  IF msg # NIL THEN In.ErrorAt(In.LastLine(), msg^) END;
  RETURN msg # NIL
END BadArg;

(* getcomm: the options line, if there is one; FALSE after an error *)
PROCEDURE GetComm*(): BOOLEAN;
  VAR line: In.Buffer; n, p, q: LONGINT; k: INTEGER; nb: S.String;
BEGIN
  T.expflg := FALSE; T.ctrflg := FALSE; T.boxflg := FALSE;
  T.allflg := FALSE; T.dboxflg := FALSE; T.linsize := FALSE;
  T.delim1 := 0; T.delim2 := 0; T.nokeep := FALSE;
  T.evenflg := FALSE;  (* here, not in InitSpec, which .T& runs too *)
  Tr.NewTable;
  T.tab := 9; T.decimalpoint := ORD(".");
  T.graphics := ~In.pr1403 & In.graphicsOpt;
  RoffOut.String(".nr "); RoffOut.Int(T.LSize); RoffOut.String(" \n(.s"); Ln;
  line := NIL;
  IF In.Gets1(line, n) THEN END;  (* at the end, line is what there was *)
  p := 0; WHILE (line[p] # 0X) & (line[p] # ";") DO INC(p) END;
  IF line[p] = 0X THEN Backrest(line^, 0); RETURN TRUE END;
  p := 0;
  WHILE line[p] # ";" DO
    IF line[p] = 0X THEN
      In.ErrorAt(In.LastLine(), "Illegal option"); RETURN FALSE
    END;
    IF T.Letter(ORD(line[p])) THEN
      k := 0; WHILE (k < NOpts) & ~Prefix(line^, p, optName[k]) DO INC(k) END;
      IF k = NOpts THEN
        In.ErrorAt(In.LastLine(), "Illegal option"); RETURN FALSE
      END;
      p := p + S.Length(optName[k]);
      IF T.Letter(ORD(line[p])) THEN
        In.ErrorAt(In.LastLine(), "Misspelled global option"); RETURN FALSE
      END;
      WHILE line[p] = " " DO INC(p) END;
      IF line[p] = "(" THEN
        q := p + 1; WHILE (line[q] # ")") & (line[q] # 0X) DO INC(q) END;
        nb := S.Sub(line^, p + 1, q - p - 1);
        p := q;
        IF line[p] = ")" THEN INC(p) END
      ELSE
        nb := S.New("")
      END;
      IF BadArg(optWhat[k], optName[k], nb^) THEN RETURN FALSE END;
      Set(optWhat[k], optName[k], nb)
    ELSE
      INC(p)
    END
  END;
  Backrest(line^, p + 1);
  RETURN TRUE
END GetComm;

PROCEDURE IsDigit(c: INTEGER): BOOLEAN;
BEGIN RETURN (c >= ORD("0")) & (c <= ORD("9"))
END IsDigit;

(* Append: c to s[0 .. len-1], made larger as it needs to be *)
PROCEDURE Append(VAR s: S.String; VAR len: LONGINT; c: INTEGER);
  VAR ns: S.String; i: LONGINT;
BEGIN
  IF len + 1 >= LEN(s^) THEN
    NEW(ns, 2 * LEN(s^));
    FOR i := 0 TO len - 1 DO ns[i] := s[i] END;
    s := ns
  END;
  s[len] := CHR(c MOD 100H); INC(len); s[len] := 0X
END Append;

PROCEDURE NewBuf(): S.String;
  VAR s: S.String;
BEGIN NEW(s, 32); s[0] := 0X; RETURN s
END NewBuf;

(* a size or spacing: a sign, then digits, up to a blank; FALSE after
   the message if it is longer than MaxSize *)
PROCEDURE ReadSize(VAR s: S.String; VAR c: INTEGER; msg: ARRAY OF CHAR): BOOLEAN;
  VAR len: LONGINT;
BEGIN
  s := NewBuf(); len := 0;
  LOOP
    c := In.Get1char();
    IF (c = 0) OR (c = ORD(" ")) OR (c = T.tab) OR (c = 0AH) THEN EXIT END;
    IF (c = ORD("-")) OR (c = ORD("+")) THEN
      IF len > 0 THEN EXIT END
    ELSIF ~IsDigit(c) THEN
      EXIT
    END;
    Append(s, len, c);
    IF len > MaxSize THEN In.Error(msg); RETURN FALSE END
  END;
  RETURN TRUE
END ReadSize;

(* the font after f: FALSE after the message if its parenthesis isn't
   closed *)
PROCEDURE ReadFont(VAR s: S.String): BOOLEAN;
  VAR len: LONGINT; c, stopc: INTEGER;
BEGIN
  s := NewBuf(); len := 0; stopc := 0;
  LOOP
    IF (len >= T.ClLen) OR (stopc = 0) & (len = 2) THEN EXIT END;
    REPEAT c := In.Get1char() UNTIL (len # 0) OR (c # ORD(" "));
    IF (len = 0) & (c = ORD("(")) THEN stopc := ORD(")"); c := In.Get1char() END;
    IF c = 0 THEN EXIT END;
    IF c = stopc THEN stopc := 0; EXIT END;
    IF (stopc = 0) & ((c = ORD(" ")) OR (c = T.tab)) THEN EXIT END;
    IF (c = ORD(".")) OR (c = 0AH) THEN In.Un1getc(c); EXIT END;
    Append(s, len, c);
    IF IsDigit(c) THEN EXIT END
  END;
  IF (stopc # 0) & (In.Get1char() # stopc) THEN
    In.Error("Nonterminated font name"); RETURN FALSE
  END;
  (* Only a name in parentheses can be longer. The C wrote only its
     first two bytes (\f(xx), the wrong font, silently; troff, in its
     default mode, takes no longer name in the text. The output is
     kept, with a warning (decision of 2026-11-23). *)
  IF len > 2 THEN
    Where(In.iline); RoffDiag.String("font name "); RoffDiag.String(s^);
    RoffDiag.String(" longer than two characters; only ");
    RoffDiag.Char(s[0]); RoffDiag.Char(s[1]); RoffDiag.String(" used");
    RoffDiag.Ln; RoffDiag.End
  END;
  RETURN TRUE
END ReadFont;

(* the width after w: FALSE after the message if it is too long *)
PROCEDURE ReadWidth(VAR s: S.String): BOOLEAN;
  VAR len: LONGINT; c, stopc: INTEGER;
BEGIN
  s := NewBuf(); len := 0; stopc := 0;
  LOOP
    c := In.Get1char();
    IF c = 0 THEN EXIT END;
    IF (len = 0) & (c = ORD(" ")) THEN
      (* skipped *)
    ELSIF (len = 0) & (c = ORD("(")) THEN
      stopc := ORD(")")
    ELSIF (stopc = 0) & ~IsDigit(c) OR (stopc # 0) & (c = stopc) THEN
      EXIT
    ELSE
      IF len > T.ClLen THEN In.Error("column width too long"); RETURN FALSE END;
      Append(s, len, c)
    END
  END;
  IF stopc = 0 THEN In.Un1getc(c) END;
  RETURN TRUE
END ReadWidth;

(* a column separation, its first digit c: as strtol, to the largest
   64-bit value, then as the C's int keeps it *)
PROCEDURE ReadSep(c: INTEGER; icol: INTEGER);
  CONST Max = MAX(LONGINT);
  VAR v: LONGINT; d: INTEGER;
BEGIN
  v := c - ORD("0");
  LOOP
    c := In.Get1char();
    IF ~IsDigit(c) THEN EXIT END;
    d := c - ORD("0");
    IF v > (Max - d) DIV 10 THEN v := Max ELSE v := v * 10 + d END
  END;
  In.Un1getc(c);
  IF icol > 0 THEN
    IF T.sep[icol - 1] > v THEN v := T.sep[icol - 1] END;
    v := v MOD 100000000H;
    IF v >= 80000000H THEN v := v - 100000000H END;
    T.sep[icol - 1] := SHORT(v)
  END
END ReadSep;

(* NoEntries: whether every column of format line h is a rule (_ or =)
   or "^", leaving no entry for the data lines it would be used for. The
   column a "|" at a line's end adds (rightl) holds only that line, so
   it isn't counted; a column a short line leaves out is "l". *)
PROCEDURE NoEntries(h: INTEGER): BOOLEAN;
  VAR c, t: INTEGER;
BEGIN
  FOR c := 0 TO T.ncol - 1 DO
    t := T.Style(h, c);
    IF (t # ORD("-")) & (t # ORD("=")) & (t # ORD("^"))
        & ((T.rightl = 0) OR (c + 1 # T.ncol)) THEN
      RETURN FALSE
    END
  END;
  RETURN TRUE
END NoEntries;

(* readspec: format lines up to the one ending in "."; FALSE after an
   error *)
PROCEDURE ReadSpec*(): BOOLEAN;
  VAR c, icol, sty: INTEGER; sawchar: BOOLEAN; s: S.String;
BEGIN
  sawchar := FALSE; icol := 0;
  LOOP
    c := In.Get1char();
    IF c = 0 THEN EXIT END;
    IF c = ORD(" ") THEN
      (* nothing *)
    ELSIF (c = 0AH) & ~sawchar THEN
      (* nothing *)
    ELSIF (c = 0AH) OR (c = ORD(",")) OR (c = ORD(".")) THEN
      IF icol > T.ncol THEN T.ncol := icol END;
      IF T.Lefline(T.nclin, T.ncol) > 0 THEN INC(T.ncol); INC(T.rightl) END;
      IF sawchar THEN INC(T.nclin) END;
      T.MoreHeads(T.nclin);
      icol := 0;
      IF (T.ncol = 0) OR (T.nclin = 0) THEN
        (* the dot may begin .TE, for tbl.Skip to find *)
        IF c = ORD(".") THEN In.Un1getc(c) END;
        In.Error("no specification"); RETURN FALSE
      END;
      IF c = ORD(".") THEN
        LOOP
          c := In.Get1char();
          IF (c = 0) OR (c = 0AH) THEN EXIT END;
          IF (c # ORD(" ")) & (c # 9) THEN
            In.Error("dot not last character on format line"); RETURN FALSE
          END
        END;
        (* the separation not given: 3, or 1 at the edge *)
        FOR icol := 0 TO T.ncol - 1 DO
          IF T.sep[icol] < 0 THEN
            IF icol + 1 < T.ncol THEN T.sep[icol] := 3 ELSE T.sep[icol] := 1 END
          END
        END;
        IF oncol = 0 THEN
          oncol := T.ncol
        ELSIF oncol + 2 < T.ncol THEN
          In.Error("tried to widen table in T&, not allowed"); RETURN FALSE
        END;
        IF NoEntries(T.nclin - 1) THEN
          (* the line after the dot has been read, so name the dot's *)
          In.ErrorAt(In.LastLine(), "last line of format has no entries");
          RETURN FALSE
        END;
        RETURN TRUE
      END;
      sawchar := FALSE
    ELSIF (c >= ORD("A")) & (c <= ORD("Z")) & (CAP(CHR(c)) = CHR(c))
        & ((c = ORD("C")) OR (c = ORD("S")) OR (c = ORD("R")) OR (c = ORD("N"))
          OR (c = ORD("L")) OR (c = ORD("A")))
      OR (c = ORD("_")) OR (c = ORD("=")) OR (c = ORD("-")) OR (c = ORD("^"))
      OR (c = ORD("c")) OR (c = ORD("s")) OR (c = ORD("n")) OR (c = ORD("r"))
      OR (c = ORD("l")) OR (c = ORD("a")) THEN
      IF (c >= ORD("A")) & (c <= ORD("Z")) THEN c := c + (ORD("a") - ORD("A"))
      ELSIF c = ORD("_") THEN c := ORD("-")
      END;
      T.SetStyle(T.nclin, icol, c);
      IF c = ORD("s") THEN
        IF icol <= 0 THEN In.Error("first column can not be S-type"); RETURN FALSE END;
        sty := T.Style(T.nclin, icol - 1);
        IF sty = ORD("a") THEN
          RoffOut.String(".tm warning: can't span a-type cols, changed to l"); Ln;
          T.SetStyle(T.nclin, icol - 1, ORD("l"))
        ELSIF sty = ORD("n") THEN
          RoffOut.String(".tm warning: can't span n-type cols, changed to c"); Ln;
          T.SetStyle(T.nclin, icol - 1, ORD("c"))
        END
      END;
      INC(icol);
      IF (c = ORD("^")) & (T.nclin <= 0) THEN
        In.Error("first row can not contain vertical span"); RETURN FALSE
      END;
      T.MoreCols(icol);
      sawchar := TRUE
    ELSIF (c = ORD("b")) OR (c = ORD("i")) OR (c = ORD("B")) OR (c = ORD("I")) THEN
      IF sawchar & (icol > 0) THEN
        IF (c = ORD("I")) OR (c = ORD("i")) THEN T.SetFont(T.nclin, icol - 1, "2")
        ELSE T.SetFont(T.nclin, icol - 1, "3")
        END
      END
    ELSIF (c = ORD("t")) OR (c = ORD("T")) THEN
      IF sawchar & (icol > 0) THEN T.SetCtop(T.nclin, icol - 1, 1) END
    ELSIF (c = ORD("d")) OR (c = ORD("D")) THEN
      IF sawchar & (icol > 0) THEN T.SetCtop(T.nclin, icol - 1, -1) END
    ELSIF (c = ORD("f")) OR (c = ORD("F")) THEN
      IF sawchar & (icol > 0) THEN
        IF ~ReadFont(s) THEN RETURN FALSE END;
        T.SetFont(T.nclin, icol - 1, s^)
      END
    ELSIF (c = ORD("p")) OR (c = ORD("P")) THEN
      IF sawchar & (icol > 0) THEN
        IF ~ReadSize(s, c, "point size too large") THEN RETURN FALSE END;
        T.SetCsize(T.nclin, icol - 1, s^);
        (* The C quit here, though troff takes such a size. Here it
           is used, with a warning (decision of 2026-11-23). *)
        IF S.Atoi(s^, 0) > 36 THEN
          Where(In.iline); RoffDiag.String("point size "); RoffDiag.String(s^);
          RoffDiag.String(" unreasonable; used"); RoffDiag.Ln; RoffDiag.End
        END;
        In.Un1getc(c)
      END
    ELSIF (c = ORD("v")) OR (c = ORD("V")) THEN
      IF sawchar & (icol > 0) THEN
        IF ~ReadSize(s, c, "vertical spacing value too large") THEN
          RETURN FALSE
        END;
        T.SetVsize(T.nclin, icol - 1, s^);
        In.Un1getc(c)
      END
    ELSIF (c = ORD("w")) OR (c = ORD("W")) THEN
      IF ~sawchar THEN
        (* the C's compatibility: as if c had been given *)
        T.SetStyle(T.nclin, icol, ORD("c"));
        INC(icol); T.MoreCols(icol);
        sawchar := TRUE
      END;
      IF ~ReadWidth(s) THEN RETURN FALSE END;
      T.SetCll(icol - 1, s^)
    ELSIF (c = ORD("x")) OR (c = ORD("X")) THEN
      IF sawchar & (icol >= 1) THEN
        T.xcol[icol - 1] := 1; INC(T.xcolflg); T.expflg := FALSE
      END
    ELSIF (c = ORD("e")) OR (c = ORD("E")) THEN
      IF sawchar & (icol >= 1) THEN T.evenup[icol - 1] := 1; T.evenflg := TRUE END
    ELSIF IsDigit(c) THEN
      ReadSep(c, icol)
    ELSIF c = ORD("|") THEN
      T.IncLefline(T.nclin, icol);
      IF icol = 0 THEN T.left1flg := TRUE END
    ELSIF c # T.tab THEN
      In.Error("bad table specification character"); RETURN FALSE
    END
  END;
  In.Error("EOF reading table specification");
  RETURN FALSE
END ReadSpec;

(* getspec: the table's format; FALSE after an error *)
PROCEDURE GetSpec*(): BOOLEAN;
  VAR i: INTEGER;
BEGIN
  T.MoreHeads(0); T.MoreCols(0); T.InitSpec(0); T.xcolflg := 0;
  T.nclin := 0; T.ncol := 0; oncol := 0;
  T.left1flg := FALSE; T.rightl := 0;
  IF ~ReadSpec() THEN RETURN FALSE END;
  RoffOut.String(".rm");
  FOR i := 0 TO T.ncol - 1 DO RoffOut.Char(" "); RoffOut.Int(80 + i) END;
  Ln;
  RETURN TRUE
END GetSpec;

PROCEDURE Opt(k: INTEGER; name: ARRAY OF CHAR; what: INTEGER);
BEGIN COPY(name, optName[k]); optWhat[k] := what
END Opt;

BEGIN
  Opt(0, "expand", OExp); Opt(1, "EXPAND", OExp);
  Opt(2, "center", OCtr); Opt(3, "CENTER", OCtr);
  Opt(4, "box", OBox); Opt(5, "BOX", OBox);
  Opt(6, "allbox", OAll); Opt(7, "ALLBOX", OAll);
  Opt(8, "doublebox", ODbox); Opt(9, "DOUBLEBOX", ODbox);
  Opt(10, "frame", OBox); Opt(11, "FRAME", OBox);
  Opt(12, "doubleframe", ODbox); Opt(13, "DOUBLEFRAME", ODbox);
  Opt(14, "tab", OTab); Opt(15, "TAB", OTab);
  Opt(16, "linesize", OLinsize); Opt(17, "LINESIZE", OLinsize);
  Opt(18, "decimalpoint", ODecimal); Opt(19, "DECIMALPOINT", ODecimal);
  Opt(20, "delim", ODelim); Opt(21, "DELIM", ODelim);
  Opt(22, "graphics", OGraphics); Opt(23, "GRAPHICS", OGraphics);
  Opt(24, "GRAPICS", OGrapics);
  Opt(25, "nokeep", ONokeep); Opt(26, "NOKEEP", ONokeep);
  Opt(27, "left", OLeft); Opt(28, "LEFT", OLeft);
  oncol := 0
END TblSpec.
