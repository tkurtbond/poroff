MODULE TblRead;
(*
 * Translated from C to Oberon-2 for poroff, from the Heirloom
 * Documentation Tools (heirloom-doctools, 2e9b0c6).
 * Portions Copyright (c) 2026 T. Kurt Bond
 *)
(* TblRead: a table's data, the lines from the format to .TE: each line
   one row of entries split at the tab, a line of troff kept as it is,
   a rule ("_" or "=") alone, text blocks read as they come, numeric
   entries split at their decimal point, and vertical spans ("\^")
   moved to the last row they span.

   Ported from heirloom-doctools' tbl, at 2e9b0c6: t5.c (gettbl,
   nodata, oneh, permute), tm.c (maknew, ineqn), ts.c (cprefix), under
   its licence, the Regents of the University of California's
   (LICENSE.d/BERKELEY.LICENSE). Its header:

	Copyright (c) 1984, 1986, 1987, 1988, 1989 AT&T
	  All Rights Reserved

	Copyright (c) 1980 Regents of the University of California.
	All rights reserved. The Berkeley software License Agreement
	specifies the terms and conditions for redistribution.

	Copyright (c) 1983, 1984 1985, 1986, 1987, 1988, Sun Microsystems, Inc.
	All Rights Reserved.

	from OpenSolaris "t5.c	1.5	05/06/02 SMI"	 SVr4.0 1.1

	Portions Copyright (c) 2005 Gunnar Ritter, Freiburg i. Br., Germany

   What the C does, which this keeps:
   - A format line with no entries in it (all rules, or all "^") takes
     a row of its own, and the input line goes in the row after it,
     set by the next format line. The last format line always has an
     entry, as TblSpec refuses a format whose last has none (in the C
     the count went on past it).
   - .T& reads a new format, and is then kept as a line of troff. A
     line beginning with "." and no digit after it is troff.
   - A text block is "T{" at the end of a line; what follows its "T}"
     and a tab goes on in the same row.
   - A numeric entry is split at its last "\&"; else at the last
     decimal point with a digit beside it, not between eqn's
     delimiters; else after its last digit not between them. More
     than 1024 bytes after the split is "numeric field too big".

   Bugs in the C that poroff fixes (docs/user/differences.md):
   - The per-line arrays grow by too little when a row with no entries
     comes at the end of their room, and are written past their end.
     Here they grow as they need to.
   - The row after a row with no entries has no format line number
     until it has entries: a rule there took it from what was in memory
     (an earlier table's). Here it is the format line it comes under.
   - A row with no entries has no entries: where a vertical span reads
     or writes one, the C uses a null pointer. Here it has none to
     read, and nothing is written to it.
   - A decimal point or delimiter given as a byte from 128 up never
     matched: the C compared it as a negative number. Here a byte is a
     byte.

   Changed by decision (PLAN.md, Phase 4.3, 2026-11-23), as GNU tbl
   does: .TS, .TE and .T& are whole names, followed by a blank or the
   end of the line. The C matched a prefix, so ".TEXT" ended a table
   and ".TSX" began one. It also took ".TC" as ".T&", undocumented;
   here ".TC" is a line of troff. *)

IMPORT S := RoffStrings, In := TblInput, T := TblTable, Tr := TblTroff,
  Spec := TblSpec;

CONST
  MaxStr = 1024;  (* the C's MAXSTR, the most after a numeric split *)
  Span = "\^";

PROCEDURE IsDigit(c: CHAR): BOOLEAN;
BEGIN RETURN (c >= "0") & (c <= "9")
END IsDigit;

(* cprefix, by whole name: line is the request ctl: ".", blanks, ctl,
   and then a blank or the end. The C took any line that began so,
   ".TEXT" as ".TE". *)
PROCEDURE IsRequest*(ctl-: ARRAY OF CHAR; line-: ARRAY OF CHAR): BOOLEAN;
  VAR i, j: LONGINT;
BEGIN
  IF line[0] # "." THEN RETURN FALSE END;
  j := 1; WHILE (line[j] = " ") OR (line[j] = 9X) DO INC(j) END;
  i := 0;
  WHILE (ctl[i] # 0X) & (line[j] = ctl[i]) DO INC(i); INC(j) END;
  RETURN (ctl[i] = 0X) & ((line[j] = 0X) OR (line[j] = " ") OR (line[j] = 9X))
END IsRequest;

(* nodata: line il's format has no entries *)
PROCEDURE NoData(il: INTEGER): BOOLEAN;
  VAR c, t: INTEGER;
BEGIN
  FOR c := 0 TO T.ncol - 1 DO
    t := T.Ctype(il, c);
    IF (t = ORD("c")) OR (t = ORD("n")) OR (t = ORD("r")) OR (t = ORD("l"))
        OR (t = ORD("s")) OR (t = ORD("a")) THEN
      RETURN FALSE
    END
  END;
  RETURN TRUE
END NoData;

(* oneh: the style of line lin's format if every column has it, else 0 *)
PROCEDURE OneH(lin: INTEGER): INTEGER;
  VAR k, icol: INTEGER;
BEGIN
  k := T.Ctype(lin, 0);
  FOR icol := 1 TO T.ncol - 1 DO
    IF k # T.Ctype(lin, icol) THEN RETURN 0 END
  END;
  RETURN k
END OneH;

(* ineqn: s[at] is between eqn's delimiters *)
PROCEDURE Ineqn(s-: ARRAY OF CHAR; at: LONGINT): BOOLEAN;
  VAR i: LONGINT; ineq: BOOLEAN; c: INTEGER;
BEGIN
  ineq := FALSE; i := 0;
  WHILE s[i] # 0X DO
    IF i = at THEN RETURN ineq END;
    c := ORD(s[i]); INC(i);
    IF ~ineq & (c = T.delim1) THEN ineq := TRUE
    ELSIF ineq & (c = T.delim2) THEN ineq := FALSE
    END
  END;
  RETURN FALSE
END Ineqn;

(* maknew: a numeric entry split in two, col and rcol; rcol NIL if it is
   not a number. FALSE after the message if rcol is too long. *)
PROCEDURE Maknew(s: S.String; VAR col, rcol: T.Entry): BOOLEAN;
  VAR len, i, split: LONGINT; t: S.String;
BEGIN
  len := S.Length(s^);
  split := -1;
  FOR i := 0 TO len - 2 DO
    IF (s[i] = "\") & (s[i + 1] = "&") THEN split := i END
  END;
  IF split < 0 THEN
    FOR i := 0 TO len - 1 DO
      IF (ORD(s[i]) = T.decimalpoint) & ~Ineqn(s^, i)
          & ((i > 0) & IsDigit(s[i - 1]) OR IsDigit(s[i + 1])) THEN
        split := i
      END
    END;
    IF split < 0 THEN
      i := len;
      WHILE (i > 0) & ~(IsDigit(s[i - 1]) & ~Ineqn(s^, i)) DO DEC(i) END;
      IF i = 0 THEN col := T.Str(s^); rcol := NIL; RETURN TRUE END;
      split := i
    END
  END;
  IF len - split > MaxStr THEN In.Error("numeric field too big"); RETURN FALSE END;
  t := S.Sub(s^, 0, split); col := T.Str(t^);
  t := S.Sub(s^, split, len - split); rcol := T.Str(t^);
  RETURN TRUE
END Maknew;

PROCEDURE SetCell(i, c: INTEGER; col, rcol: T.Entry);
BEGIN
  IF (T.table[i] # NIL) & (c < LEN(T.table[i]^)) THEN
    T.table[i, c].col := col; T.table[i, c].rcol := rcol
  END
END SetCell;

(* permute: a vertical span's entry moved to its last row *)
PROCEDURE Permute(): BOOLEAN;
  VAR irow, jcol, is, nx: INTEGER; start, strig: T.Entry;
BEGIN
  FOR jcol := 0 TO T.ncol - 1 DO
    irow := 1;
    WHILE irow < T.nlin DO
      IF T.Vspand(irow, jcol, FALSE) THEN
        is := T.Prev(irow);
        IF is < 0 THEN
          In.Error("Vertical spanning in first row not allowed"); RETURN FALSE
        END;
        start := T.Col(is, jcol); strig := T.Rcol(is, jcol);
        WHILE (irow < T.nlin) & T.Vspand(irow, jcol, FALSE) DO INC(irow) END;
        DEC(irow);
        SetCell(irow, jcol, start, strig);
        WHILE is < irow DO
          SetCell(is, jcol, T.Str(Span), NIL);
          nx := T.Next(is);
          IF nx = is THEN is := irow ELSE is := nx END
        END
      END;
      INC(irow)
    END
  END;
  RETURN TRUE
END Permute;

(* ReadRow: the entries of row nlin from line *)
PROCEDURE ReadRow(line: S.String): BOOLEAN;
  VAR row: T.Row; p, q: LONGINT; icol, nlin: INTEGER; ch: CHAR;
    field, rest: S.String; e, c, r: T.Entry;
BEGIN
  nlin := T.nlin; row := T.table[nlin];
  p := 0; icol := 0;
  LOOP
    IF icol >= T.ncol THEN EXIT END;
    row[icol].rcol := NIL;
    ch := 1X;
    IF (line[p] = "T") & (line[p + 1] = "{") & (line[p + 2] = 0X) THEN
      e := Tr.GetText(nlin, icol, T.Font(T.Stynum(nlin), icol),
        T.Csize(T.Stynum(nlin), icol), rest);
      row[icol].col := e;
      line := rest; p := 0
    ELSE
      q := p; WHILE (line[q] # 0X) & (ORD(line[q]) # T.tab) DO INC(q) END;
      ch := line[q];
      field := S.Sub(line^, p, q - p);
      IF ch # 0X THEN p := q + 1 ELSE p := q END;
      IF T.Ctype(nlin, icol) = ORD("n") THEN
        IF ~Maknew(field, c, r) THEN RETURN FALSE END;
        row[icol].col := c; row[icol].rcol := r
      ELSIF T.Ctype(nlin, icol) = ORD("a") THEN
        row[icol].rcol := T.Str(field^); row[icol].col := T.Str("")
      ELSE
        row[icol].col := T.Str(field^)
      END
    END;
    WHILE (T.Ctype(nlin, icol + 1) = ORD("s")) & (icol + 1 < LEN(row^)) DO
      INC(icol); row[icol].col := T.Str("")
    END;
    IF ch = 0X THEN EXIT END;
    INC(icol)
  END;
  INC(icol);
  WHILE icol < T.ncol + 2 DO
    row[icol].col := T.Str(""); row[icol].rcol := NIL; INC(icol)
  END;
  RETURN TRUE
END ReadRow;

(* gettbl: the data, up to .TE or the end of the input; FALSE after an
   error *)
PROCEDURE GetTbl*(): BOOLEAN;
  VAR line: In.Buffer; n: LONGINT; cur: S.String; ch, nl: INTEGER;
    row: T.Row;
BEGIN
  T.NewLines; T.textflg := FALSE; T.nslin := 0;
  line := NIL;
  LOOP
    IF ~In.Gets1(line, n) THEN T.last := S.New(line^); EXIT END;
    cur := S.New(line^);  (* as the C, up to a NUL *)
    nl := T.nlin;
    T.MoreLines(nl);
    T.stynum[nl] := T.nslin; T.srcline[nl] := In.first;
    IF IsRequest("TE", cur^) THEN T.last := cur; EXIT END;
    IF IsRequest("T&", cur^) THEN
      IF ~Spec.ReadSpec() THEN RETURN FALSE END;
      INC(T.nslin)
    END;
    T.table[nl] := NIL; T.fullbot[nl] := 0;
    IF (cur[0] = ".") & ~IsDigit(cur[1]) THEN
      T.instead[nl] := cur
    ELSE
      T.instead[nl] := NIL;
      IF NoData(nl) THEN
        ch := OneH(nl);
        IF ch # 0 THEN T.fullbot[nl] := ch END;
        INC(nl); T.nlin := nl; INC(T.nslin);
        T.MoreLines(nl);
        T.instead[nl] := NIL; T.fullbot[nl] := 0; T.table[nl] := NIL;
        T.stynum[nl] := T.nslin; T.srcline[nl] := In.first
      END;
      NEW(row, T.ncol + 2); T.table[nl] := row;
      IF (cur[0] = "_") & (cur[1] = 0X) THEN
        T.fullbot[nl] := ORD("-")
      ELSIF (cur[0] = "=") & (cur[1] = 0X) THEN
        T.fullbot[nl] := ORD("=")
      ELSE
        T.stynum[nl] := T.nslin;
        IF T.nslin + 1 < T.nclin - 1 THEN INC(T.nslin) ELSE T.nslin := T.nclin - 1 END;
        IF ~ReadRow(cur) THEN RETURN FALSE END
      END
    END;
    T.nlin := nl + 1
  END;
  IF ~Permute() THEN RETURN FALSE END;
  IF T.textflg THEN Tr.UnText END;
  RETURN TRUE
END GetTbl;

END TblRead.
