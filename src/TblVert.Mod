MODULE TblVert;
(*
 * Translated from C to Oberon-2 for poroff, from the Heirloom
 * Documentation Tools (heirloom-doctools, 2e9b0c6).
 * Portions Copyright (c) 2026 T. Kurt Bond
 *)
(* TblVert: the troff that draws a table's vertical lines, from the
   mark made where each begins to the row it ends in, meeting the
   horizontal rules above and below.

   Ported from heirloom-doctools' tbl, at 2e9b0c6: tv.c (drawvert),
   under its licence, the Regents of the University of California's
   (LICENSE.d/BERKELEY.LICENSE). Its header:

	Copyright (c) 1984, 1986, 1987, 1988, 1989 AT&T
	  All Rights Reserved

	Copyright (c) 1980 Regents of the University of California.
	All rights reserved. The Berkeley software License Agreement
	specifies the terms and conditions for redistribution.

	Copyright (c) 1983, 1984 1985, 1986, 1987, 1988, Sun Microsystems, Inc.
	All Rights Reserved.

	from OpenSolaris "tv.c	1.5	05/06/02 SMI"	 SVr4.0 1.1

	Portions Copyright (c) 2005 Gunnar Ritter, Freiburg i. Br., Germany

   What the C does, which this keeps:
   - exb, ext and vm (whether to measure in v or in register 35) are
     set, never cleared, in the loop over a double line's two lines,
     so the first line's are still there for the second. It makes no
     difference: each pass sets them from the same rows and column,
     by midbar, fullbot, allh and instead, which change nothing, so
     the second line finds the same values as the first; only epb
     and ept depend on the line, and they are reset for each.

   Bugs in the C that poroff fixes (docs/user/differences.md):
   - Looking for the row a line ends in, the C skips lines of troff
     past the end of the table into what its arrays held from an
     earlier, longer table. Here it stops at the table's end. *)

IMPORT RoffOut, T := TblTable;

PROCEDURE Str(s-: ARRAY OF CHAR);
BEGIN RoffOut.String(s)
END Str;

PROCEDURE Int(n: LONGINT);
BEGIN RoffOut.Int(n)
END Int;

(* Mark: the name of the register that marks where line start's
   vertical lines begin *)
PROCEDURE Mark(start: INTEGER);
BEGIN RoffOut.Char(CHR((T.Linestop(start) + ORD("a") - 1) MOD 100H))
END Mark;

(* drawvert: the vertical line left of column c, lwid lines wide (1 or
   2), from row start to row end *)
PROCEDURE DrawVert*(start, end, c, lwid: INTEGER);
  VAR exb, ext: ARRAY 8 OF CHAR; tp, sl, ln, pos, epb, ept: INTEGER;
    vm: CHAR; ih: INTEGER;
BEGIN
  exb := ""; ext := ""; tp := 0;
  INC(end);
  vm := "v";
  (* register 35 is 1m outside of linesize *)
  WHILE (end < T.nlin) & T.Instead(end) DO INC(end) END;
  FOR ln := 0 TO lwid - 1 DO
    epb := 0; ept := 0;
    pos := 2 * ln - lwid + 1;
    IF pos # tp THEN Str("\h'"); Int(pos - tp); Str("p'") END;
    tp := pos;
    IF end < T.nlin THEN
      IF (T.Fullbot(end) # 0) OR ~T.Instead(end) & T.Allh(end) THEN
        epb := 2
      ELSE
        CASE T.Midbar(end, c) OF
        | ORD("-"): exb := "1v-.5m"
        | ORD("="): exb := "1v-.5m"; epb := 1
        ELSE
        END
      END
    END;
    ih := T.Interh(end, c);
    IF lwid > 1 THEN
      IF ih = T.Thru THEN DEC(epb)
      ELSIF ih = T.Right THEN IF ln = 0 THEN INC(epb) ELSE DEC(epb) END
      ELSIF ih = T.Left THEN IF ln = 1 THEN INC(epb) ELSE DEC(epb) END
      END
    END;
    IF lwid = 1 THEN
      IF ih = T.Thru THEN DEC(epb)
      ELSIF (ih = T.Right) OR (ih = T.Left) THEN INC(epb)
      END
    END;
    IF start > 0 THEN
      sl := start - 1;
      WHILE (sl >= 0) & T.Instead(sl) DO DEC(sl) END;
      IF (sl >= 0) & ((T.Fullbot(sl) # 0) OR T.Allh(sl)) THEN
        ept := 0
      ELSIF sl >= 0 THEN
        CASE T.Midbar(sl, c) OF
        | ORD("-"): ext := ".5m"
        | ORD("="): ext := ".5m"; ept := -1
        ELSE vm := "m"
        END
      ELSE
        ept := -4
      END
    ELSIF (start = 0) & T.Allh(0) THEN
      ept := 0; vm := "m"
    END;
    ih := T.Interh(start, c);
    IF lwid > 1 THEN
      IF ih = T.Thru THEN INC(ept)
      ELSIF ih = T.Left THEN IF ln = 0 THEN INC(ept) ELSE DEC(ept) END
      ELSIF ih = T.Right THEN IF ln = 1 THEN INC(ept) ELSE DEC(ept) END
      END
    ELSIF lwid = 1 THEN
      IF ih = T.Thru THEN INC(ept)
      ELSIF (ih = T.Left) OR (ih = T.Right) THEN DEC(ept)
      END
    END;
    IF exb[0] # 0X THEN Str("\v'"); Str(exb); RoffOut.Char("'") END;
    IF epb # 0 THEN Str("\v'"); Int(epb); Str("p'") END;
    IF T.graphics THEN Str("\v'\n(#Du'")
    ELSE Str("\s\n("); Int(T.LSize)
    END;
    IF T.linsize THEN Str("\v'-\n("); Int(T.LSize); Str("p/6u'") END;
    Str("\h'-\n(#~u'");  (* for the T450's nroff boxes *)
    IF T.graphics THEN Str("\D'l 0 |\n(#") ELSE Str("\L'|\n(#") END;
    Mark(start); Str("u-");
    IF vm = "v" THEN Str("1v") ELSE Str("\n(35u") END;
    IF ext[0] # 0X THEN Str("-("); Str(ext); RoffOut.Char(")") END;
    IF exb[0] # 0X THEN Str("-("); Str(exb); RoffOut.Char(")") END;
    pos := ept - epb;
    IF pos # 0 THEN
      IF pos >= 0 THEN RoffOut.Char("+") END;
      Int(pos); RoffOut.Char("p")
    END;
    (* the string #d is "nl" or ".d", as there is a diversion or not *)
    RoffOut.Char("'");
    IF T.graphics THEN Str("\v'-\n(#Du'") ELSE Str("\s0") END;
    Str("\v'\n(\*(#du-\n(#"); Mark(start); Str("u+");
    IF vm = "v" THEN Str("1v") ELSE Str("\n(35u") END;
    IF ext[0] # 0X THEN RoffOut.Char("+"); Str(ext) END;
    IF ept # 0 THEN
      IF -ept > 0 THEN RoffOut.Char("+") END;
      Int(-ept); RoffOut.Char("p")
    END;
    RoffOut.Char("'");
    IF T.linsize THEN Str("\v'\n("); Int(T.LSize); Str("p/6u'") END
  END
END DrawVert;

END TblVert.
