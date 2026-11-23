MODULE tbl;
(* tbl: a preprocessor for troff and nroff that turns the tables
   between .TS and .TE into troff, copying the rest of its input.

   Ported from heirloom-doctools' tbl, at 2e9b0c6: t1.c (main, tbl),
   t2.c (tableput), under its licence, the Regents of the University
   of California's (LICENSE.d/BERKELEY.LICENSE). Its header:

	Copyright (c) 1984, 1986, 1987, 1988, 1989 AT&T
	  All Rights Reserved

	Copyright (c) 1980 Regents of the University of California.
	All rights reserved. The Berkeley software License Agreement
	specifies the terms and conditions for redistribution.

	Copyright (c) 1983, 1984 1985, 1986, 1987, 1988, Sun Microsystems, Inc.
	All Rights Reserved.

	from OpenSolaris "t1.c	1.5	05/06/02 SMI"	 SVr4.0 1.1

	Portions Copyright (c) 2005 Gunnar Ritter, Freiburg i. Br., Germany

   A table given up after an error is left as far as it was written,
   and tbl goes on after it, as the C does; its exit status is 0. *)

IMPORT RoffArgs, RoffDiag, RoffOut, S := RoffStrings, In := TblInput,
  T := TblTable, Tr := TblTroff, Sp := TblSpec, R := TblRead,
  W := TblWidth, Run := TblRun;

(* tableput: one table, its .TS line written *)
PROCEDURE TablePut;
BEGIN
  Tr.SaveLine; Tr.SaveFill; Tr.IfDivert; Tr.CleanFc;
  IF ~Sp.GetComm() OR ~Sp.GetSpec() OR ~R.GetTbl() THEN RETURN END;
  T.Getstop;
  W.CheckUse;
  IF ~W.ChooChar() THEN RETURN END;
  W.MakTab;
  Run.RunOut;
  Tr.RstoFill; Tr.EndOff; Tr.RestLine
END TablePut;

(* SetName: messages begin with the command's name, as it was run *)
PROCEDURE SetName;
  VAR a: S.String; i, b: LONGINT;
BEGIN
  a := RoffArgs.Get(0);
  b := 0; i := 0;
  WHILE a[i] # 0X DO
    IF a[i] = "/" THEN b := i + 1 END;
    INC(i)
  END;
  a := S.Sub(a^, b, i - b);
  RoffDiag.SetName(a^)
END SetName;

VAR line: In.Buffer; n: LONGINT;

BEGIN
  SetName;
  In.Setinp;
  line := NIL;
  WHILE In.Gets1(line, n) DO
    RoffOut.String(line^); RoffOut.Char(0AX);
    IF R.Cprefix("TS", line^) THEN TablePut END
  END;
  RoffDiag.Exit(0)
END tbl.
