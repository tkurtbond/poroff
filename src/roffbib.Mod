MODULE roffbib;
(*
 * Translated from a shell script to Oberon-2 for poroff, from the
 * Heirloom Documentation Tools (heirloom-doctools, 2e9b0c6).
 * Portions Copyright (c) 2026 T. Kurt Bond
 *)
(* roffbib: a bibliographic database set as a bibliography, refer's
   -B through nroff (or troff) with the bib macros.

   Ported from heirloom-doctools' refer/roffbib.sh, at 2e9b0c6, under
   its licence, the Regents of the University of California's
   (LICENSE.d/BERKELEY.LICENSE). Its header:

	Copyright 1988 Sun Microsystems, Inc. All Rights Reserved.
	Use is subject to license terms.

	Copyright (c) 1984, 1986, 1987, 1988, 1989 AT&T
	All Rights Reserved

	Copyright (c) 1980 Regents of the University of California.
	All rights reserved. The Berkeley software License Agreement
	specifies the terms and conditions for redistribution.

	from OpenSolaris "roffbib.sh	1.6	05/06/03 SMI"

	Portions Copyright (c) 2005 Gunnar Ritter, Freiburg i. Br., Germany

	Sccsid @(#)roffbib.sh	1.3 (gritter) 10/22/05

   What roffbib does, as the script:
   - roffbib [options] [database ...]: the options are the arguments
     beginning -, up to the first that doesn't. -o..., -n..., -s...,
     -r..., -T..., -q, -e and -h are given to the formatter; -x drops
     the abstracts (refer's -B"X.ig ]-"); -m mac uses the macros mac
     in place of bib; -Q sets with troff, not nroff; -H header heads
     the bibliography with header, not BIBLIOGRAPHY. Any other is an
     unknown flag, said so, and passed over.
   - ".ds TL header", the header's words parted by single blanks as
     echo parts them, then what refer -a1 -B gives of the databases
     (standard input if none), go to the formatter, run with the flags
     and the macros, both from the commands' directory by their
     installed names (RoffData.Command, the script's @BINDIR@). Its
     status is roffbib's.

   What poroff does differently (PLAN.md, Phase 13.2):
   - refer and the formatter are run with no shell (#2a), so an
     argument is taken as it is: a database or a flag with a blank or
     a shell's special character in it is one argument, and a
     header's words aren't taken as file names to match.
   - "roffbib: unknown flag: ..." is on standard error (#6b), where
     the script's echo puts it on standard output, ahead of the
     bibliography.
   - A command that can't be run gets "roffbib: ", its path and the
     system's message on standard error; the formatter's gives status
     127, as the shell's does. *)

IMPORT S := RoffStrings, RoffArgs, RoffData, RoffDiag,
  UnixErrors, UnixFiles, UnixProcesses;

CONST
  BufSize = 8192;

TYPE
  Strings = POINTER TO ARRAY OF S.String;

VAR
  flags: Strings; nflags: LONGINT;
  abstr, headr, xroff, macro: S.String;

PROCEDURE AddFlag(s: S.String);
  VAR b: Strings; i: LONGINT;
BEGIN
  IF nflags >= LEN(flags^) THEN
    NEW(b, 2 * LEN(flags^));
    FOR i := 0 TO nflags - 1 DO b[i] := flags[i] END;
    flags := b
  END;
  flags[nflags] := s; INC(nflags)
END AddFlag;

PROCEDURE CantRun(VAR err: UnixErrors.Error; what-: ARRAY OF CHAR);
BEGIN
  UnixErrors.SetSystem(err, err.code, what);
  RoffDiag.Start; RoffDiag.String("roffbib: "); RoffDiag.String(err.text);
  RoffDiag.Ln; RoffDiag.End
END CantRun;

(* Writes s[0, n) to fd, all of it, or as much as goes before a
   failure (the formatter gone) *)
PROCEDURE WriteAll(fd: LONGINT; VAR s: ARRAY OF CHAR; n: LONGINT);
  VAR pos, w: LONGINT; err: UnixErrors.Error;
BEGIN
  pos := 0;
  WHILE (pos < n) & UnixFiles.Write(fd, s, pos, n - pos, w, err) & (w > 0) DO
    INC(pos, w)
  END
END WriteAll;

(* ".ds TL" and the header's words, each after one blank, as the
   script's echo writes them *)
PROCEDURE Title(): S.String;
  VAR t, w: S.String; i, j: LONGINT;
BEGIN
  t := S.New(".ds TL"); i := 0;
  LOOP
    WHILE (headr[i] = " ") OR (headr[i] = 09X) OR (headr[i] = 0AX) DO INC(i) END;
    IF headr[i] = 0X THEN EXIT END;
    j := i;
    WHILE (headr[j] # 0X) & (headr[j] # " ") & (headr[j] # 09X) & (headr[j] # 0AX) DO
      INC(j)
    END;
    w := S.Sub(headr^, i, j - i);
    t := S.Concat3(t^, " ", w^);
    i := j
  END;
  RETURN S.Concat(t^, 0AX)
END Title;

(* The title, then refer's output, given to the formatter; its status *)
PROCEDURE Run(first: INTEGER): INTEGER;
  VAR fmt, ref: UnixProcesses.Command; pf, pr: UnixProcesses.Process;
    err: UnixErrors.Error; t, refer: S.String; i: LONGINT; k: INTEGER;
    buf: ARRAY BufSize OF CHAR; n: LONGINT;
BEGIN
  fmt := UnixProcesses.NewCommand(xroff^);
  FOR i := 0 TO nflags - 1 DO UnixProcesses.Add(fmt, flags[i]^) END;
  UnixProcesses.Add(fmt, macro^);
  UnixProcesses.SetInput(fmt, UnixProcesses.pipe);
  IF ~UnixProcesses.Start(fmt, pf, err) THEN
    CantRun(err, xroff^);
    RETURN 127
  END;
  t := Title(); WriteAll(pf.in, t^, S.Length(t^));
  refer := RoffData.Command("refer");
  ref := UnixProcesses.NewCommand(refer^);
  UnixProcesses.Add(ref, "-a1");
  t := S.Concat("-B", abstr^); UnixProcesses.Add(ref, t^);
  (* the script's test "x$1" != x: an empty first name means no names,
     and refer reads standard input *)
  IF first < RoffArgs.count THEN
    t := RoffArgs.Get(first);
    IF t[0] # 0X THEN
      FOR k := first TO RoffArgs.count - 1 DO
        t := RoffArgs.Get(k); UnixProcesses.Add(ref, t^)
      END
    END
  END;
  UnixProcesses.SetOutput(ref, UnixProcesses.pipe);
  IF UnixProcesses.Start(ref, pr, err) THEN
    WHILE UnixFiles.Read(pr.out, buf, 0, BufSize, n, err) & (n > 0) DO
      WriteAll(pf.in, buf, n)
    END;
    IF UnixProcesses.Wait(pr, err) THEN END;
    UnixProcesses.Close(pr)
  ELSE
    CantRun(err, refer^)
  END;
  UnixProcesses.CloseInput(pf);
  k := 1;
  IF UnixProcesses.Wait(pf, err) THEN
    IF pf.exited THEN k := pf.status ELSE k := 128 + pf.status END
  END;
  UnixProcesses.Close(pf);
  RETURN k
END Run;

VAR
  k: INTEGER; a: S.String;

BEGIN
  NEW(flags, 8); nflags := 0;
  abstr := S.New(""); headr := S.New("BIBLIOGRAPHY");
  xroff := RoffData.Command("nroff"); macro := S.New("-mbib");
  k := 1;
  LOOP
    IF k >= RoffArgs.count THEN EXIT END;
    a := RoffArgs.Get(k);
    IF a[0] # "-" THEN EXIT END;
    IF (a[1] = "o") OR (a[1] = "n") OR (a[1] = "s") OR (a[1] = "r") OR (a[1] = "T")
        OR ((a[1] = "q") OR (a[1] = "e") OR (a[1] = "h")) & (a[2] = 0X) THEN
      AddFlag(a)
    ELSIF (a[1] = "x") & (a[2] = 0X) THEN
      abstr := S.New("X.ig ]-")
    ELSIF (a[1] = "m") & (a[2] = 0X) THEN
      INC(k);
      IF k < RoffArgs.count THEN a := RoffArgs.Get(k); macro := S.Concat("-m", a^)
      ELSE macro := S.New("-m")
      END
    ELSIF (a[1] = "Q") & (a[2] = 0X) THEN
      xroff := RoffData.Command("troff")
    ELSIF (a[1] = "H") & (a[2] = 0X) THEN
      INC(k);
      IF k < RoffArgs.count THEN headr := RoffArgs.Get(k)
      ELSE headr := S.New("")
      END
    ELSE
      RoffDiag.Start; RoffDiag.String("roffbib: unknown flag: "); RoffDiag.String(a^);
      RoffDiag.Ln; RoffDiag.End
    END;
    INC(k)
  END;
  RoffDiag.Exit(Run(k))
END roffbib.
