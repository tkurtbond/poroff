MODULE tbl;
(*
 * Translated from C to Oberon-2 for poroff, from the Heirloom
 * Documentation Tools (heirloom-doctools, 2e9b0c6).
 * Portions Copyright (c) 2026 T. Kurt Bond
 *)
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

   A table given up after an error: the C left it as far as it was
   written, fill mode off, and went on from the next line, so the rest
   of the table was text; its exit status was 0. Here the table's lines
   up to .TE are skipped, fill mode and the line number restored, .TE
   written, and the exit status is 1 (decision of 2026-11-23). *)

IMPORT RoffArgs, RoffDiag, RoffOut, S := RoffStrings, In := TblInput,
  T := TblTable, Tr := TblTroff, Sp := TblSpec, R := TblRead,
  W := TblWidth, Run := TblRun;

(* Skip: a table given up after an error. Its lines up to .TE are
   dropped, unless GetTbl read them; then what it wrote is undone as
   the end of a table does, as far as it can be: fill mode, size,
   spacing and indent, and the line number. The .TE line is written,
   for the macros that pair it with .TS. *)
PROCEDURE Skip;
  VAR line: In.Buffer; n: LONGINT;
BEGIN
  IF T.last = NIL THEN
    line := NIL;
    IF In.Rest(line, n) THEN
      WHILE ~R.IsRequest("TE", line^) & In.Gets1(line, n) DO END;
      IF R.IsRequest("TE", line^) THEN T.last := S.New(line^) END
    END
  END;
  Tr.RstoFill;
  IF (T.last # NIL) & R.IsRequest("TE", T.last^) THEN
    RoffOut.String(".lf "); RoffOut.Int(In.iline - 1); RoffOut.Char(" ");
    RoffOut.String(In.ifile^); RoffOut.Char(0AX);
    RoffOut.String(T.last^); RoffOut.Char(0AX)
  END;
  Tr.RestLine
END Skip;

(* tableput: one table, its .TS line written *)
PROCEDURE TablePut;
BEGIN
  T.last := NIL;  (* set when GetTbl reaches .TE or the end *)
  Tr.SaveLine; Tr.SaveFill; Tr.IfDivert; Tr.CleanFc;
  IF Sp.GetComm() & Sp.GetSpec() & R.GetTbl() THEN
    T.Getstop;
    W.CheckUse;
    IF W.ChooChar() THEN
      W.MakTab;
      Run.RunOut;
      Tr.RstoFill; Tr.EndOff; Tr.RestLine;
      RETURN
    END
  END;
  Skip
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
    IF R.IsRequest("TS", line^) THEN TablePut END
  END;
  IF In.skipped THEN RoffDiag.Exit(1) ELSE RoffDiag.Exit(0) END
END tbl.
