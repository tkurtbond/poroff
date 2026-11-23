MODULE TblRun;
(* TblRun: the troff for a whole table, once it has been read and its
   widths found: the space it needs kept on the page, its centring,
   the macro T# that ends it (its bottom rule and the vertical lines
   down to it, on each page), and its rows.

   Ported from heirloom-doctools' tbl, at 2e9b0c6: t7.c (runout, need,
   deftail), under its licence, the Regents of the University of
   California's (LICENSE.d/BERKELEY.LICENSE). Its header:

	Copyright (c) 1984, 1986, 1987, 1988, 1989 AT&T
	  All Rights Reserved

	Copyright (c) 1980 Regents of the University of California.
	All rights reserved. The Berkeley software License Agreement
	specifies the terms and conditions for redistribution.

	Copyright (c) 1983-1998 by Sun Microsystems, Inc.
	All Rights Reserved.

	from OpenSolaris "t7.c	1.5	05/06/02 SMI"

	Portions Copyright (c) 2005 Gunnar Ritter, Freiburg i. Br., Germany

   What the C does, which this keeps:
   - The registers of the vertical lines are cleared for the first
     MAXHEAD lines only, each named "#" and 'a' - 1 plus its number.

   runout's call of yetmore() is left out: it runs only for a table
   whose rows ran out of room, which the C's test, reversed, never
   finds, and poroff's tables have no fixed size. *)

IMPORT RoffOut, In := TblInput, T := TblTable, Tr := TblTroff,
  L := TblLine, V := TblVert, P := TblPut;

PROCEDURE Str(s-: ARRAY OF CHAR);
BEGIN RoffOut.String(s)
END Str;

PROCEDURE Line(s-: ARRAY OF CHAR);
BEGIN RoffOut.String(s); RoffOut.Char(0AX)
END Line;

PROCEDURE Int(n: LONGINT);
BEGIN RoffOut.Int(n)
END Int;

(* Stop: the name of the register of line i's vertical lines *)
PROCEDURE Stop(i: INTEGER);
BEGIN RoffOut.Char(CHR((T.Linestop(i) + ORD("a") - 1) MOD 100H))
END Stop;

(* need: room on the page for the whole table, if it is to be kept
   together. nroff draws a rule as a line of its own. *)
PROCEDURE Need;
  VAR texlin, horlin, i: INTEGER;
BEGIN
  texlin := 0; horlin := 0;
  FOR i := 0 TO T.nlin - 1 DO
    IF T.Allh(i) THEN INC(horlin)
    ELSIF ~T.Instead(i) THEN INC(texlin)
    END
  END;
  Str(".ie n .ne "); Int(2 * texlin + 2 * horlin + 2); Line("v");
  Str(".el .ne "); Int(texlin + 1); Line("v")
END Need;

(* deftail: the macro T#, the bottom of the table, on each page *)
PROCEDURE DefTail;
  VAR i, c, lf, lwid: INTEGER;
BEGIN
  FOR i := 0 TO T.maxHead - 1 DO
    IF T.Linestop(i) # 0 THEN Str(".nr #"); Stop(i); Line(" 0-1") END
  END;
  Line(".nr #a 0-1");
  Line(".eo");
  Line(".de T# 00");
  Line(".ds #d .d");
  Line(".if \(ts\n(.z\(ts\(ts .ds #d nl");
  Line(".mk ##");
  Line(".nr ## -1v");
  IF T.graphics THEN Tr.SvGraph END;
  Line(".ls 1");
  FOR i := 0 TO T.maxHead - 1 DO
    IF T.Linestop(i) # 0 THEN
      Str(".if \n(#T>=0 .nr #"); Stop(i); Line(" \n(#T")
    END
  END;
  IF T.boxflg OR T.allflg OR T.dboxflg THEN
    (* the bottom of the table *)
    IF ~In.nflm THEN Line(".if \n(T. .vs \n(.vu-\n(.sp") END;
    Str(".if \n(T. ");
    IF T.dboxflg THEN L.DrawLine(T.nlin, 0, T.ncol, ORD("="), TRUE, FALSE)
    ELSE L.DrawLine(T.nlin, 0, T.ncol, ORD("-"), TRUE, FALSE)
    END;
    RoffOut.Char(0AX);
    IF ~In.nflm THEN Line(".if \n(T. .vs") END
  END;
  IF ~(In.utf8 OR In.tlp) THEN
    FOR c := 0 TO T.ncol - 1 DO
      IF T.nlin > 0 THEN
        lf := T.LeftStart(T.nlin - 1, c, lwid);
        IF lf >= 0 THEN
          Str(".if \n(#"); Stop(lf); Line(">=0 .sp -1");
          Str(".if \n(#"); Stop(lf); Str(">=0 ");
          L.Tohcol(c);
          V.DrawVert(lf, T.nlin - 1, c, lwid);
          Line("\h'|\n(TWu'")
        END
      END
    END;
    IF T.boxflg OR T.allflg OR T.dboxflg THEN
      (* the right-hand line *)
      Line(".if \n(#a>=0 .sp -1");
      Str(".if \n(#a>=0 \h'|\n(TWu'");
      IF T.dboxflg THEN V.DrawVert(0, T.nlin - 1, T.ncol, 2)
      ELSE V.DrawVert(0, T.nlin - 1, T.ncol, 1)
      END;
      RoffOut.Char(0AX)
    END
  END;
  Line(".ls");
  Line(".00");
  Line(".ec")
END DefTail;

(* runout: the table *)
PROCEDURE RunOut*;
  VAR i: INTEGER;
BEGIN
  IF (T.boxflg OR T.allflg OR T.dboxflg) & ~T.nokeep THEN Need END;
  IF T.ctrflg THEN
    Line(".nr #I \n(.i");
    Line(".in +(\n(.lu-\n(TWu-\n(.iu)/2u")
  END;
  Str(".fc "); RoffOut.Char(T.F1); RoffOut.Char(" "); RoffOut.Char(T.F2);
  RoffOut.Char(0AX);
  Line(".nr #T 0-1");
  DefTail;
  FOR i := 0 TO T.nlin - 1 DO P.PutLine(i, i) END;
  Line(".fc");
  Line(".nr T. 1");
  Line(".T# 1");
  IF T.ctrflg THEN Line(".in \n(#Iu") END
END RunOut;

END TblRun.
